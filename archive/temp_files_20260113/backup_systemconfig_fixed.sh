#!/bin/bash
# Backup SystemConfig - FIXED for DexSwapx (case-sensitive)

BACKUP_DIR="backups"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)

mkdir -p "$BACKUP_DIR"

echo "════════════════════════════════════════════════════════════"
echo "  Backing up SystemConfig from DexSwapx"
echo "════════════════════════════════════════════════════════════"
echo ""

# First check how many rows exist
echo "Checking SystemConfig table..."
ROW_COUNT=$(mysql -h localhost -u root -p -N -e "SELECT COUNT(*) FROM DexSwapx.SystemConfig;" 2>/dev/null)

echo "Current SystemConfig has: $ROW_COUNT entries"
echo ""

if [ "$ROW_COUNT" -eq 0 ]; then
    echo "⚠️  WARNING: SystemConfig table is empty!"
    read -p "Continue with backup anyway? (yes/no): " CONFIRM
    if [ "$CONFIRM" != "yes" ]; then
        echo "Cancelled."
        exit 1
    fi
fi

echo "Creating backup..."

mysqldump -h localhost -u root -p \
    --single-transaction \
    --complete-insert \
    --skip-extended-insert \
    DexSwapx SystemConfig > "$BACKUP_DIR/SystemConfig_${TIMESTAMP}.sql"

if [ $? -eq 0 ]; then
    BACKUP_ROWS=$(grep -c "^INSERT INTO" "$BACKUP_DIR/SystemConfig_${TIMESTAMP}.sql" || echo "0")
    FILE_SIZE=$(ls -lh "$BACKUP_DIR/SystemConfig_${TIMESTAMP}.sql" | awk '{print $5}')
    
    echo ""
    echo "════════════════════════════════════════════════════════════"
    echo "  ✅ BACKUP COMPLETE"
    echo "════════════════════════════════════════════════════════════"
    echo ""
    echo "Backed up: $BACKUP_ROWS configuration entries"
    echo "File size: $FILE_SIZE"
    echo "Saved to: $BACKUP_DIR/SystemConfig_${TIMESTAMP}.sql"
    echo ""
    
    if [ "$BACKUP_ROWS" -ne "$ROW_COUNT" ]; then
        echo "⚠️  WARNING: Backup row count ($BACKUP_ROWS) doesn't match table ($ROW_COUNT)"
    fi
else
    echo "❌ Backup failed"
    exit 1
fi
