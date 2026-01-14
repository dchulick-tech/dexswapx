#!/bin/bash
# Reset database tables - FIXED with escaped column names

echo "════════════════════════════════════════════════════════════"
echo "  Database Reset - DexSwapx"
echo "════════════════════════════════════════════════════════════"
echo ""
echo "This will TRUNCATE data from the following tables:"
echo ""
echo "Runner/Metrics Tables:"
echo "  - RunnerProgress"
echo "  - PerformanceMetrics"
echo "  - PoolPairMetrics"
echo "  - AlarmHistory"
echo "  - ErrorLog"
echo "  - RateLimitMetrics"
echo "  - ConnectionMetrics"
echo "  - RunnerMetrics"
echo ""
echo "Business Data Tables:"
echo "  - Pools"
echo "  - Tokens"
echo "  - Transactions"
echo ""
echo "PRESERVED (will NOT truncate):"
echo "  ✅ SystemConfig"
echo "  ✅ AlarmDefinitions"
echo ""
read -p "Continue? (yes/no): " CONFIRM

if [ "$CONFIRM" != "yes" ]; then
    echo "Cancelled."
    exit 0
fi

echo ""
echo "Resetting database..."

mysql -h localhost -u root -p DexSwapx <<'EOF'
-- Disable foreign key checks
SET FOREIGN_KEY_CHECKS = 0;

-- Truncate runner/metrics tables
TRUNCATE TABLE RunnerProgress;
TRUNCATE TABLE PerformanceMetrics;
TRUNCATE TABLE PoolPairMetrics;
TRUNCATE TABLE AlarmHistory;
TRUNCATE TABLE ErrorLog;
TRUNCATE TABLE RateLimitMetrics;
TRUNCATE TABLE ConnectionMetrics;
TRUNCATE TABLE RunnerMetrics;

-- Truncate business data
TRUNCATE TABLE Pools;
TRUNCATE TABLE Tokens;
TRUNCATE TABLE Transactions;

-- DO NOT truncate:
-- - SystemConfig (configuration data)
-- - AlarmDefinitions (alarm configurations)

SET FOREIGN_KEY_CHECKS = 1;

-- Verify - show row counts (use backticks for reserved word 'Rows')
SELECT 'AFTER RESET - Row Counts' AS Status;
SELECT 'RunnerProgress' AS TableName, COUNT(*) AS `RowCount` FROM RunnerProgress
UNION ALL
SELECT 'PerformanceMetrics', COUNT(*) FROM PerformanceMetrics
UNION ALL
SELECT 'Pools', COUNT(*) FROM Pools
UNION ALL
SELECT 'Tokens', COUNT(*) FROM Tokens
UNION ALL
SELECT 'Transactions', COUNT(*) FROM Transactions
UNION ALL
SELECT 'SystemConfig (PRESERVED)', COUNT(*) FROM SystemConfig
UNION ALL
SELECT 'AlarmDefinitions (PRESERVED)', COUNT(*) FROM AlarmDefinitions;
EOF

if [ $? -eq 0 ]; then
    echo ""
    echo "════════════════════════════════════════════════════════════"
    echo "  ✅ DATABASE RESET COMPLETE"
    echo "════════════════════════════════════════════════════════════"
    echo ""
    echo "Preserved tables:"
    echo "  ✅ SystemConfig (294 entries)"
    echo "  ✅ AlarmDefinitions (alarms)"
    echo ""
    echo "Database is now clean and ready for pool runner!"
    echo ""
else
    echo "❌ Reset failed"
    exit 1
fi
