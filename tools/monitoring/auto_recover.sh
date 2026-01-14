#!/bin/bash
# tools/monitoring/auto_recover.sh
# Automatically detects and fixes stuck database states
# Run via cron every 15 minutes

set -e

PROJECT_DIR="${PROJECT_DIR:-$HOME/Wing/Sonic/Dex}"
LOG_FILE="$PROJECT_DIR/logs/auto_recover.log"
DB_PASSWORD=$(grep "^password=" ~/.my.cnf | cut -d= -f2)
DB_NAME="DexSwapx"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_message() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

check_stuck_addresses() {
    # Find addresses stuck in processing for > 2 hours
    stuck=$(mysql -u root -p${DB_PASSWORD} $DB_NAME -s -N -e "
    SELECT COUNT(*) 
    FROM WalletProcessingState 
    WHERE WpsStatus = 'processing'
        AND WpsUpdatedAt < DATE_SUB(NOW(), INTERVAL 2 HOUR);
    " 2>/dev/null || echo "0")
    
    echo "$stuck"
}

check_stuck_sessions() {
    # Find GetLog sessions running > 4 hours
    stuck=$(mysql -u root -p${DB_PASSWORD} $DB_NAME -s -N -e "
    SELECT COUNT(*) 
    FROM GetLogSessions 
    WHERE GlsEndTime IS NULL
        AND GlsStartTime < DATE_SUB(NOW(), INTERVAL 4 HOUR);
    " 2>/dev/null || echo "0")
    
    echo "$stuck"
}

recover_addresses() {
    local count=$1
    
    log_message "🔧 Recovering $count stuck addresses..."
    
    mysql -u root -p${DB_PASSWORD} $DB_NAME -e "
    UPDATE WalletProcessingState 
    SET WpsStatus = 'pending',
        WpsUpdatedAt = NOW()
    WHERE WpsStatus = 'processing'
        AND WpsUpdatedAt < DATE_SUB(NOW(), INTERVAL 2 HOUR);
    " 2>/dev/null
    
    if [ $? -eq 0 ]; then
        log_message "✅ Successfully recovered $count addresses"
        return 0
    else
        log_message "❌ Failed to recover addresses"
        return 1
    fi
}

recover_sessions() {
    local count=$1
    
    log_message "🔧 Recovering $count stuck sessions..."
    
    mysql -u root -p${DB_PASSWORD} $DB_NAME -e "
    UPDATE GetLogSessions 
    SET GlsEndTime = NOW()
    WHERE GlsEndTime IS NULL
        AND GlsStartTime < DATE_SUB(NOW(), INTERVAL 4 HOUR);
        
    UPDATE GetLogWorkers
    SET GlwStatus = 'stopped'
    WHERE GlwSessionId IN (
        SELECT GlsSessionId FROM GetLogSessions 
        WHERE GlsEndTime IS NOT NULL
        AND GlsStartTime < DATE_SUB(NOW(), INTERVAL 4 HOUR)
    );
    " 2>/dev/null
    
    if [ $? -eq 0 ]; then
        log_message "✅ Successfully recovered $count sessions"
        return 0
    else
        log_message "❌ Failed to recover sessions"
        return 1
    fi
}

check_disk_space() {
    usage=$(df -h $PROJECT_DIR | tail -1 | awk '{print $5}' | sed 's/%//')
    
    if [ "$usage" -gt 90 ]; then
        log_message "⚠️  Disk usage critical: ${usage}%"
        
        # Clean old logs (> 7 days)
        find $PROJECT_DIR/logs -name "*.log" -mtime +7 -delete
        
        new_usage=$(df -h $PROJECT_DIR | tail -1 | awk '{print $5}' | sed 's/%//')
        log_message "✅ Cleaned logs. Disk usage: ${new_usage}%"
    fi
}

# Main execution
main() {
    # Check stuck addresses
    stuck_addresses=$(check_stuck_addresses)
    if [ "$stuck_addresses" -gt 0 ]; then
        log_message "🚨 Found $stuck_addresses stuck addresses"
        recover_addresses "$stuck_addresses"
    fi
    
    # Check stuck sessions
    stuck_sessions=$(check_stuck_sessions)
    if [ "$stuck_sessions" -gt 0 ]; then
        log_message "🚨 Found $stuck_sessions stuck sessions"
        recover_sessions "$stuck_sessions"
    fi
    
    # Check disk space
    check_disk_space
    
    # Only log if issues found
    if [ "$stuck_addresses" -eq 0 ] && [ "$stuck_sessions" -eq 0 ]; then
        # Silent success (no log spam)
        exit 0
    fi
}

main
