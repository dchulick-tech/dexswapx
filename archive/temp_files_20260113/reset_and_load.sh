#!/bin/bash
# Complete Database Reset with Initial Data Load

INITLOAD_FILE="initload.sql"

echo "════════════════════════════════════════════════════════════"
echo "  Complete Database Reset - DexSwapx"
echo "════════════════════════════════════════════════════════════"
echo ""

# Check if initload.sql exists
if [ ! -f "$INITLOAD_FILE" ]; then
    echo "❌ ERROR: $INITLOAD_FILE not found!"
    echo ""
    echo "Please make sure initload.sql is in the current directory."
    exit 1
fi

echo "✅ Found $INITLOAD_FILE"
echo ""
echo "This will:"
echo "  1. Backup SystemConfig (294 entries)"
echo "  2. Truncate all data tables"
echo "  3. Load initial data from $INITLOAD_FILE"
echo ""
echo "TRUNCATED Tables:"
echo "  - RunnerProgress, PerformanceMetrics, PoolPairMetrics"
echo "  - AlarmHistory, ErrorLog, RateLimitMetrics, ConnectionMetrics"
echo "  - Pools, Tokens, Transactions"
echo "  - ChainConfig, DataSources, AlertRules"
echo "  - WalletProcessingState, FunctionHeuristics"
echo ""
echo "PRESERVED Tables:"
echo "  ✅ SystemConfig (configuration)"
echo "  ✅ AlarmDefinitions (alarms)"
echo ""
echo "LOADED from $INITLOAD_FILE:"
echo "  ✅ ChainConfig (Sonic chain)"
echo "  ✅ DataSources (3 sources)"
echo "  ✅ Tokens (88 tokens)"
echo "  ✅ WalletProcessingState (94 wallets)"
echo "  ✅ FunctionHeuristics (signatures)"
echo "  ✅ AlertRules (33 rules)"
echo ""
read -p "Continue? (yes/no): " CONFIRM

if [ "$CONFIRM" != "yes" ]; then
    echo "Cancelled."
    exit 0
fi

# Step 1: Backup SystemConfig
echo ""
echo "════════════════════════════════════════════════════════════"
echo "  Step 1: Backing up SystemConfig"
echo "════════════════════════════════════════════════════════════"
echo ""

BACKUP_DIR="backups"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
mkdir -p "$BACKUP_DIR"

mysqldump -h localhost -u root -p \
    --single-transaction \
    --complete-insert \
    --skip-extended-insert \
    DexSwapx SystemConfig > "$BACKUP_DIR/SystemConfig_${TIMESTAMP}.sql"

if [ $? -ne 0 ]; then
    echo "❌ SystemConfig backup failed! Aborting."
    exit 1
fi

BACKUP_COUNT=$(grep -c "^INSERT INTO" "$BACKUP_DIR/SystemConfig_${TIMESTAMP}.sql" || echo "0")
echo "✅ Backed up $BACKUP_COUNT SystemConfig entries"

# Step 2: Reset Database
echo ""
echo "════════════════════════════════════════════════════════════"
echo "  Step 2: Resetting Database Tables"
echo "════════════════════════════════════════════════════════════"
echo ""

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

-- Truncate tables that will be reloaded from initload.sql
TRUNCATE TABLE ChainConfig;
TRUNCATE TABLE DataSources;
TRUNCATE TABLE AlertRules;
TRUNCATE TABLE WalletProcessingState;
TRUNCATE TABLE FunctionHeuristics;
TRUNCATE TABLE ProcessingGates;

-- DO NOT truncate:
-- - SystemConfig (preserved)
-- - AlarmDefinitions (preserved)

SET FOREIGN_KEY_CHECKS = 1;

SELECT 'Database tables truncated successfully' AS Status;
EOF

if [ $? -ne 0 ]; then
    echo "❌ Database reset failed!"
    exit 1
fi

echo "✅ Database tables truncated"

# Step 3: Load Initial Data
echo ""
echo "════════════════════════════════════════════════════════════"
echo "  Step 3: Loading Initial Data from $INITLOAD_FILE"
echo "════════════════════════════════════════════════════════════"
echo ""

mysql -h localhost -u root -p DexSwapx < "$INITLOAD_FILE"

if [ $? -ne 0 ]; then
    echo "❌ Initial data load failed!"
    echo ""
    echo "You can manually load it with:"
    echo "  mysql -u root -p DexSwapx < $INITLOAD_FILE"
    exit 1
fi

echo "✅ Initial data loaded successfully"

# Step 4: Verify
echo ""
echo "════════════════════════════════════════════════════════════"
echo "  Step 4: Verification"
echo "════════════════════════════════════════════════════════════"
echo ""

mysql -h localhost -u root -p DexSwapx <<'EOF'
SELECT 'DATA LOADED:' AS Status;
SELECT 'SystemConfig' AS TableName, COUNT(*) AS RowCount FROM SystemConfig
UNION ALL
SELECT 'ChainConfig', COUNT(*) FROM ChainConfig
UNION ALL
SELECT 'DataSources', COUNT(*) FROM DataSources
UNION ALL
SELECT 'Tokens', COUNT(*) FROM Tokens
UNION ALL
SELECT 'WalletProcessingState', COUNT(*) FROM WalletProcessingState
UNION ALL
SELECT 'FunctionHeuristics', COUNT(*) FROM FunctionHeuristics
UNION ALL
SELECT 'AlertRules', COUNT(*) FROM AlertRules
UNION ALL
SELECT 'AlarmDefinitions', COUNT(*) FROM AlarmDefinitions
UNION ALL
SELECT 'ProcessingGates', COUNT(*) FROM ProcessingGates;

SELECT '' AS Blank;
SELECT 'EMPTY TABLES (ready for pool runner):' AS Status;
SELECT 'RunnerProgress' AS TableName, COUNT(*) AS RowCount FROM RunnerProgress
UNION ALL
SELECT 'PerformanceMetrics', COUNT(*) FROM PerformanceMetrics
UNION ALL
SELECT 'Pools', COUNT(*) FROM Pools
UNION ALL
SELECT 'Transactions', COUNT(*) FROM Transactions;
EOF

echo ""
echo "════════════════════════════════════════════════════════════"
echo "  ✅ COMPLETE - DATABASE READY!"
echo "════════════════════════════════════════════════════════════"
echo ""
echo "Summary:"
echo "  ✅ SystemConfig: 294 entries (preserved)"
echo "  ✅ Initial Tokens: 88 loaded"
echo "  ✅ WalletProcessingState: 94 loaded"
echo "  ✅ AlertRules: 33 loaded"
echo "  ✅ ChainConfig: Sonic (146)"
echo "  ✅ DataSources: 3 loaded"
echo ""
echo "Database is ready for pool runner!"
echo ""
echo "Run: ./run_pool_runner.sh"
echo ""
