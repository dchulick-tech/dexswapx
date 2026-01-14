#!/bin/bash
# Backup SystemConfig, Reset Database, and Restore Config

set -e

DB_HOST="localhost"
DB_USER="root"
DB_NAME="DexSwapx"
BACKUP_DIR="backups"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)

echo "════════════════════════════════════════════════════════════"
echo "  Database Reset with SystemConfig Backup"
echo "  Timestamp: $(date)"
echo "════════════════════════════════════════════════════════════"
echo ""

# Create backup directory
mkdir -p "$BACKUP_DIR"

# Step 1: Backup SystemConfig table
echo "Step 1: Backing up SystemConfig table..."
mysqldump -h "$DB_HOST" -u "$DB_USER" -p \
    --single-transaction \
    --no-create-info \
    --complete-insert \
    "$DB_NAME" SystemConfig > "$BACKUP_DIR/SystemConfig_${TIMESTAMP}.sql"

if [ $? -eq 0 ]; then
    echo "✅ SystemConfig backed up to: $BACKUP_DIR/SystemConfig_${TIMESTAMP}.sql"
    
    # Count rows
    ROW_COUNT=$(grep -c "^INSERT INTO" "$BACKUP_DIR/SystemConfig_${TIMESTAMP}.sql" || echo "0")
    echo "   Backed up $ROW_COUNT configuration entries"
else
    echo "❌ Backup failed! Aborting reset."
    exit 1
fi

echo ""
echo "Step 2: What would you like to reset?"
echo ""
echo "Options:"
echo "  1) Truncate all data tables (keep structure, remove data)"
echo "  2) Drop and recreate all tables (full reset)"
echo "  3) Truncate only runner/metrics tables (keep tokens/pools)"
echo "  4) Cancel"
echo ""
read -p "Choose option (1-4): " OPTION

case $OPTION in
    1)
        echo ""
        echo "Truncating all data tables..."
        mysql -h "$DB_HOST" -u "$DB_USER" -p "$DB_NAME" <<EOF
-- Disable foreign key checks
SET FOREIGN_KEY_CHECKS = 0;

-- Truncate data tables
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

-- DO NOT truncate SystemConfig or AlarmDefinitions
-- These will be preserved

-- Re-enable foreign key checks
SET FOREIGN_KEY_CHECKS = 1;

SELECT 'All data tables truncated successfully' AS Status;
EOF
        ;;
        
    2)
        echo ""
        echo "⚠️  WARNING: This will drop ALL tables including structure!"
        read -p "Are you sure? Type 'YES' to confirm: " CONFIRM
        
        if [ "$CONFIRM" != "YES" ]; then
            echo "Cancelled."
            exit 0
        fi
        
        echo "Dropping all tables..."
        mysql -h "$DB_HOST" -u "$DB_USER" -p "$DB_NAME" <<EOF
-- Disable foreign key checks
SET FOREIGN_KEY_CHECKS = 0;

-- Drop all tables
DROP TABLE IF EXISTS RunnerProgress;
DROP TABLE IF EXISTS PerformanceMetrics;
DROP TABLE IF EXISTS PoolPairMetrics;
DROP TABLE IF EXISTS AlarmHistory;
DROP TABLE IF EXISTS AlarmDefinitions;
DROP TABLE IF EXISTS ErrorLog;
DROP TABLE IF EXISTS RateLimitMetrics;
DROP TABLE IF EXISTS ConnectionMetrics;
DROP TABLE IF EXISTS Pools;
DROP TABLE IF EXISTS Tokens;
DROP TABLE IF EXISTS PoolTokens;
DROP TABLE IF EXISTS Wallets;
DROP TABLE IF EXISTS WalletTokens;
DROP TABLE IF EXISTS Transactions;
DROP TABLE IF EXISTS SystemConfig;

SET FOREIGN_KEY_CHECKS = 1;

SELECT 'All tables dropped successfully' AS Status;
EOF
        
        echo ""
        echo "Now you need to recreate the schema."
        echo "Run your schema creation scripts, then restore SystemConfig."
        ;;
        
    3)
        echo ""
        echo "Truncating runner and metrics tables only..."
        mysql -h "$DB_HOST" -u "$DB_USER" -p "$DB_NAME" <<EOF
-- Disable foreign key checks
SET FOREIGN_KEY_CHECKS = 0;

-- Truncate only runner/metrics tables
TRUNCATE TABLE RunnerProgress;
TRUNCATE TABLE PerformanceMetrics;
TRUNCATE TABLE PoolPairMetrics;
TRUNCATE TABLE AlarmHistory;
TRUNCATE TABLE ErrorLog;
TRUNCATE TABLE RateLimitMetrics;
TRUNCATE TABLE ConnectionMetrics;

-- Keep: Tokens, Pools, PoolTokens, Wallets, WalletTokens, Transactions
-- Keep: SystemConfig, AlarmDefinitions

SET FOREIGN_KEY_CHECKS = 1;

SELECT 'Runner and metrics tables truncated' AS Status;
EOF
        ;;
        
    4)
        echo "Cancelled."
        exit 0
        ;;
        
    *)
        echo "Invalid option. Cancelled."
        exit 1
        ;;
esac

if [ $? -eq 0 ]; then
    echo "✅ Database reset completed"
else
    echo "❌ Reset failed"
    exit 1
fi

echo ""
echo "Step 3: Restore SystemConfig..."

if [ "$OPTION" == "2" ]; then
    echo "⚠️  Skipping restore - you need to recreate schema first"
    echo "After recreating schema, run:"
    echo "  mysql -h $DB_HOST -u $DB_USER -p $DB_NAME < $BACKUP_DIR/SystemConfig_${TIMESTAMP}.sql"
else
    # Clear SystemConfig before restore
    mysql -h "$DB_HOST" -u "$DB_USER" -p "$DB_NAME" -e "TRUNCATE TABLE SystemConfig;"
    
    # Restore SystemConfig
    mysql -h "$DB_HOST" -u "$DB_USER" -p "$DB_NAME" < "$BACKUP_DIR/SystemConfig_${TIMESTAMP}.sql"
    
    if [ $? -eq 0 ]; then
        echo "✅ SystemConfig restored"
        
        # Verify
        RESTORED_COUNT=$(mysql -h "$DB_HOST" -u "$DB_USER" -p "$DB_NAME" -N -e "SELECT COUNT(*) FROM SystemConfig;")
        echo "   Restored $RESTORED_COUNT configuration entries"
    else
        echo "❌ Restore failed"
        exit 1
    fi
fi

echo ""
echo "════════════════════════════════════════════════════════════"
echo "  ✅ COMPLETE"
echo "════════════════════════════════════════════════════════════"
echo ""
echo "Backup saved: $BACKUP_DIR/SystemConfig_${TIMESTAMP}.sql"
echo ""
echo "Database is now reset and ready for use!"
echo ""
