#!/bin/bash
# tools/admin/health_check.sh - FULLY WORKING VERSION
# UPDATED: Searches for "metrics" instead of "Final metrics"

set -e

DB_NAME="DexSwapx"
PROJECT_DIR="${PROJECT_DIR:-$HOME/Wing/Sonic/Dex}"

# Read password from .my.cnf
DB_PASSWORD=$(grep "^password=" ~/.my.cnf | cut -d= -f2)

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

print_status() {
    local status=$1
    local message=$2
    
    if [ "$status" = "OK" ]; then
        echo -e "${GREEN}✅${NC} $message"
    elif [ "$status" = "WARN" ]; then
        echo -e "${YELLOW}⚠️${NC}  $message"
    else
        echo -e "${RED}❌${NC} $message"
    fi
}

echo "╔════════════════════════════════════════════════╗"
echo "║       DexSwapX Health Check                    ║"
echo "║       $(date '+%Y-%m-%d %H:%M:%S')                    ║"
echo "╚════════════════════════════════════════════════╝"
echo ""

# ===== RUNNER STATUS =====
echo "━━━ RUNNERS ━━━"

# Pool Runner
if crontab -l 2>/dev/null | grep -q "pool_runner"; then
    last_run=$(ls -t $PROJECT_DIR/logs/pool_runner/pool_runner_*.log 2>/dev/null | head -1)
    if [ -n "$last_run" ]; then
        # Check if file was modified in last 2 hours
        if [ -n "$(find "$last_run" -mmin -120 2>/dev/null)" ]; then
            # UPDATED: Search for "Performance metrics" or just "metrics"
            metrics=$(tail -20 "$last_run" | grep "Performance metrics" | tail -1 || echo "")
            if [ -n "$metrics" ]; then
                # Extract success rate from metrics
                success_rate=$(echo "$metrics" | grep -o "overall_success_rate[^}]*" | grep -o "[0-9.]*" | tail -1)
                print_status "OK" "pool_runner: DEPLOYED (active)"
                if [ -n "$success_rate" ]; then
                    echo "   └─ Success Rate: ${success_rate}%"
                fi
            else
                print_status "WARN" "pool_runner: DEPLOYED (running)"
            fi
        else
            print_status "WARN" "pool_runner: DEPLOYED (no recent run)"
        fi
    else
        print_status "WARN" "pool_runner: DEPLOYED (no logs found)"
    fi
else
    print_status "ERROR" "pool_runner: NOT DEPLOYED"
fi

# Other runners
for runner in harvest_wallet getlog_abi find_logs find_wallet; do
    if [ -f "$PROJECT_DIR/src/runners/${runner}_runner.py" ]; then
        if crontab -l 2>/dev/null | grep -q "${runner}_runner"; then
            print_status "OK" "${runner}_runner: DEPLOYED"
        else
            lines=$(wc -l < "$PROJECT_DIR/src/runners/${runner}_runner.py" 2>/dev/null | xargs)
            print_status "WARN" "${runner}_runner: NOT DEPLOYED (${lines} lines)"
        fi
    fi
done

echo ""

# ===== DATABASE STATUS =====
echo "━━━ DATABASE ━━━"

# FIXED: Properly check connection without capturing output
if mysql -u root -p${DB_PASSWORD} $DB_NAME -e "SELECT 1" >/dev/null 2>&1; then
    db_status="OK"
else
    db_status="ERROR"
fi

if [ "$db_status" = "OK" ]; then
    print_status "OK" "MySQL: CONNECTED"
    
    # Table stats
    mysql -u root -p${DB_PASSWORD} $DB_NAME -s -N -e "
    SELECT CONCAT('   ├─ ', TABLE_NAME, ': ', COALESCE(TABLE_ROWS, 0), ' rows')
    FROM information_schema.TABLES 
    WHERE TABLE_SCHEMA = '$DB_NAME'
        AND TABLE_NAME IN ('Pools', 'WalletProcessingState', 'GetTxLogs', 'TokenPairTransactions')
    ORDER BY TABLE_NAME;
    " 2>/dev/null
    
    # Processing status
    echo "   └─ Processing Status:"
    mysql -u root -p${DB_PASSWORD} $DB_NAME -s -N -e "
    SELECT CONCAT('      ├─ Pending: ', COUNT(*))
    FROM WalletProcessingState WHERE WpsStatus = 'pending'
    UNION ALL
    SELECT CONCAT('      └─ Processing: ', COUNT(*))
    FROM WalletProcessingState WHERE WpsStatus = 'processing';
    " 2>/dev/null
else
    print_status "ERROR" "MySQL: Cannot connect"
    echo "   └─ Check password in ~/.my.cnf"
fi

echo ""

# ===== CRON STATUS =====
echo "━━━ CRON JOBS ━━━"

cron_count=$(crontab -l 2>/dev/null | grep -c "_runner.sh" || echo "0")
if [ "$cron_count" -gt 0 ]; then
    print_status "OK" "Cron: $cron_count active jobs"
    crontab -l 2>/dev/null | grep "_runner.sh" | sed 's/^/   └─ /'
else
    print_status "WARN" "Cron: No active jobs"
fi

echo ""

# ===== API KEYS =====
echo "━━━ API KEYS ━━━"

if [ "$db_status" = "OK" ]; then
    api_keys=$(mysql -u root -p${DB_PASSWORD} $DB_NAME -s -N -e "
    SELECT ScConfigKey 
    FROM SystemConfig 
    WHERE ScConfigKey LIKE '%api_key%' 
        AND ScConfigValue IS NOT NULL 
        AND LENGTH(ScConfigValue) > 10;
    " 2>/dev/null | wc -l | xargs)
    
    if [ "$api_keys" -gt 0 ]; then
        print_status "OK" "API Keys: $api_keys configured"
        # Show which keys
        mysql -u root -p${DB_PASSWORD} $DB_NAME -s -N -e "
        SELECT CONCAT('   └─ ', ScConfigKey)
        FROM SystemConfig 
        WHERE ScConfigKey LIKE '%api_key%' 
            AND ScConfigValue IS NOT NULL 
            AND LENGTH(ScConfigValue) > 10
        ORDER BY ScConfigKey;
        " 2>/dev/null
    else
        print_status "ERROR" "API Keys: None found"
    fi
else
    print_status "WARN" "API Keys: Cannot verify (DB connection needed)"
fi

echo ""

# ===== LOGS =====
echo "━━━ RECENT ACTIVITY ━━━"

# Pool runner last 24h
pool_logs=$(find $PROJECT_DIR/logs/pool_runner -name "pool_runner_*.log" -mtime -1 2>/dev/null | wc -l | xargs)
if [ "$pool_logs" -gt 0 ]; then
    print_status "OK" "Pool Runner: $pool_logs runs in last 24h"
    
    # Success rate
    total_runs=$pool_logs
    recent_logs=$(find $PROJECT_DIR/logs/pool_runner -name "pool_runner_*.log" -mtime -1 2>/dev/null)
    failed_runs=$(grep -l "ERROR\|FAILED" $recent_logs 2>/dev/null | wc -l | xargs)
    if [ "$total_runs" -gt 0 ]; then
        success_rate=$(( (total_runs - failed_runs) * 100 / total_runs ))
    else
        success_rate=0
    fi
    
    if [ "$success_rate" -eq 100 ]; then
        echo "   └─ Success Rate: ${success_rate}% ✨"
    elif [ "$success_rate" -ge 90 ]; then
        echo "   └─ Success Rate: ${success_rate}% ⚠️"
    else
        echo "   └─ Success Rate: ${success_rate}% ❌"
    fi
else
    print_status "WARN" "Pool Runner: No runs in last 24h"
fi

echo ""

# ===== DISK USAGE =====
echo "━━━ SYSTEM RESOURCES ━━━"

disk_usage=$(df -h $PROJECT_DIR | tail -1 | awk '{print $5}' | sed 's/%//')
if [ "$disk_usage" -lt 80 ]; then
    print_status "OK" "Disk: ${disk_usage}% used"
elif [ "$disk_usage" -lt 90 ]; then
    print_status "WARN" "Disk: ${disk_usage}% used"
else
    print_status "ERROR" "Disk: ${disk_usage}% used (critical)"
fi

# Log directory size
log_size=$(du -sh $PROJECT_DIR/logs 2>/dev/null | awk '{print $1}')
echo "   └─ Logs: $log_size"

echo ""

# ===== SUMMARY =====
echo "╔════════════════════════════════════════════════╗"
echo "║  Health Check Complete                         ║"
echo "╚════════════════════════════════════════════════╝"

exit 0
