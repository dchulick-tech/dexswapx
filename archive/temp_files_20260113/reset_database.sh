#!/bin/bash
# Reset database tables (truncate data, keep structure)

echo "════════════════════════════════════════════════════════════"
echo "  Database Reset"
echo "════════════════════════════════════════════════════════════"
echo ""
echo "This will TRUNCATE all data from tables but keep the structure."
echo "SystemConfig will be preserved (do not truncate)."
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

-- Truncate business data
TRUNCATE TABLE Pools;
TRUNCATE TABLE Tokens;
TRUNCATE TABLE PoolTokens;
TRUNCATE TABLE Wallets;
TRUNCATE TABLE WalletTokens;
TRUNCATE TABLE Transactions;

-- DO NOT truncate:
-- - SystemConfig (configuration data)
-- - AlarmDefinitions (alarm configurations)

SET FOREIGN_KEY_CHECKS = 1;

-- Verify
SELECT 'RunnerProgress' AS TableName, COUNT(*) AS Rows FROM RunnerProgress
UNION ALL
SELECT 'PerformanceMetrics', COUNT(*) FROM PerformanceMetrics
UNION ALL
SELECT 'Pools', COUNT(*) FROM Pools
UNION ALL
SELECT 'Tokens', COUNT(*) FROM Tokens
UNION ALL
SELECT 'SystemConfig', COUNT(*) FROM SystemConfig
UNION ALL
SELECT 'AlarmDefinitions', COUNT(*) FROM AlarmDefinitions;
EOF

if [ $? -eq 0 ]; then
    echo ""
    echo "✅ Database reset complete!"
    echo ""
    echo "Preserved tables:"
    echo "  - SystemConfig (configuration)"
    echo "  - AlarmDefinitions (alarms)"
    echo ""
    echo "Truncated tables:"
    echo "  - RunnerProgress, PerformanceMetrics, PoolPairMetrics"
    echo "  - AlarmHistory, ErrorLog, RateLimitMetrics, ConnectionMetrics"
    echo "  - Pools, Tokens, PoolTokens, Wallets, WalletTokens, Transactions"
else
    echo "❌ Reset failed"
    exit 1
fi
EOF
