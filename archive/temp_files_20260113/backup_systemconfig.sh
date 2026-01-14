#!/bin/bash
# Quick SystemConfig backup

BACKUP_DIR="backups"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)

mkdir -p "$BACKUP_DIR"

echo "Backing up SystemConfig table..."

mysqldump -h localhost -u root -p \
    --single-transaction \
    --no-create-info \
    --complete-insert \
    DexSwapx SystemConfig > "$BACKUP_DIR/SystemConfig_${TIMESTAMP}.sql"

if [ $? -eq 0 ]; then
    ROW_COUNT=$(grep -c "^INSERT INTO" "$BACKUP_DIR/SystemConfig_${TIMESTAMP}.sql" || echo "0")
    echo "✅ Backed up $ROW_COUNT configuration entries"
    echo "   Saved to: $BACKUP_DIR/SystemConfig_${TIMESTAMP}.sql"
    ls -lh "$BACKUP_DIR/SystemConfig_${TIMESTAMP}.sql"
else
    echo "❌ Backup failed"
    exit 1
fi
