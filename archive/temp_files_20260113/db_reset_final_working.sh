#!/bin/bash
# tools/admin/db_reset.sh - DIRECT EXECUTION VERSION
# No MYSQL_CMD variable - execute commands directly

set -e

DB_NAME="DexSwapx"

# Read password from .my.cnf
DB_PASSWORD=$(grep "^password=" ~/.my.cnf | cut -d= -f2)

show_help() {
    cat << EOF
Database Reset Tool - DexSwapX

Usage: ./db_reset.sh [OPTIONS]

OPTIONS:
    --table NAME        Reset specific table (default: WalletProcessingState)
    --all-runners       Reset all runner-related tables
    --getlog            Reset GetLog tables only
    --verify            Just show status, don't reset
    -h, --help          Show this help

EXAMPLES:
    ./db_reset.sh                              # Reset WalletProcessingState
    ./db_reset.sh --table GetLogSessions       # Reset specific table
    ./db_reset.sh --all-runners                # Reset all runner tables
    ./db_reset.sh --verify                     # Check status only

EOF
}

verify_status() {
    echo "=== Database Status ==="
    mysql -u root -p${DB_PASSWORD} $DB_NAME -e "
    SELECT 'WalletProcessingState' as TableName, 
           WpsStatus as Status, 
           COUNT(*) as Count
    FROM WalletProcessingState 
    GROUP BY WpsStatus
    UNION ALL
    SELECT 'GetLogSessions', 
           CASE WHEN GlsEndTime IS NULL THEN 'active' ELSE 'complete' END,
           COUNT(*)
    FROM GetLogSessions
    GROUP BY CASE WHEN GlsEndTime IS NULL THEN 'active' ELSE 'complete' END
    UNION ALL
    SELECT 'GetLogWorkers',
           GlwStatus,
           COUNT(*)
    FROM GetLogWorkers
    GROUP BY GlwStatus
    ORDER BY TableName, Status;
    " 2>/dev/null || {
        echo "❌ Cannot connect to database"
        echo "   Check password in ~/.my.cnf"
        exit 1
    }
}

reset_wallet_processing() {
    echo "Resetting WalletProcessingState..."
    mysql -u root -p${DB_PASSWORD} $DB_NAME -e "
    UPDATE WalletProcessingState 
    SET WpsStatus = 'pending' 
    WHERE WpsStatus = 'processing';
    
    SELECT 'Reset complete' as Status, COUNT(*) as AffectedRows
    FROM WalletProcessingState 
    WHERE WpsStatus = 'pending';
    " 2>/dev/null
}

reset_getlog() {
    echo "Resetting GetLog tables..."
    mysql -u root -p${DB_PASSWORD} $DB_NAME -e "
    UPDATE GetLogSessions SET GlsEndTime = NOW() WHERE GlsEndTime IS NULL;
    UPDATE GetLogWorkers SET GlwStatus = 'stopped';
    DELETE FROM GetTxLogs WHERE GtlSessionId IN (
        SELECT GlsSessionId FROM GetLogSessions WHERE GlsEndTime > DATE_SUB(NOW(), INTERVAL 1 HOUR)
    );
    
    SELECT 'Sessions ended' as Action, COUNT(*) as Count FROM GetLogSessions WHERE GlsEndTime IS NOT NULL
    UNION ALL
    SELECT 'Workers stopped', COUNT(*) FROM GetLogWorkers WHERE GlwStatus = 'stopped'
    UNION ALL
    SELECT 'Logs remaining', COUNT(*) FROM GetTxLogs;
    " 2>/dev/null
}

reset_all_runners() {
    echo "Resetting all runner tables..."
    reset_wallet_processing
    echo ""
    reset_getlog
}

# Parse arguments
case "${1:-}" in
    --verify)
        verify_status
        ;;
    --table)
        if [ -z "$2" ]; then
            echo "Error: --table requires a table name"
            exit 1
        fi
        echo "Resetting $2..."
        mysql -u root -p${DB_PASSWORD} $DB_NAME -e "TRUNCATE TABLE $2;"
        ;;
    --all-runners)
        reset_all_runners
        ;;
    --getlog)
        reset_getlog
        ;;
    -h|--help)
        show_help
        ;;
    "")
        reset_wallet_processing
        ;;
    *)
        echo "Unknown option: $1"
        show_help
        exit 1
        ;;
esac

echo ""
echo "Final status:"
verify_status
