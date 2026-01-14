#!/bin/bash
# Restore SystemConfig from backup

BACKUP_DIR="backups"

echo "════════════════════════════════════════════════════════════"
echo "  Restore SystemConfig"
echo "════════════════════════════════════════════════════════════"
echo ""

# List available backups
echo "Available SystemConfig backups:"
ls -1t "$BACKUP_DIR"/SystemConfig_*.sql 2>/dev/null | head -10

echo ""
read -p "Enter backup filename (or press Enter for latest): " BACKUP_FILE

if [ -z "$BACKUP_FILE" ]; then
    # Use latest backup
    BACKUP_FILE=$(ls -1t "$BACKUP_DIR"/SystemConfig_*.sql 2>/dev/null | head -1)
    
    if [ -z "$BACKUP_FILE" ]; then
        echo "❌ No backup files found in $BACKUP_DIR/"
        exit 1
    fi
    
    echo "Using latest backup: $BACKUP_FILE"
else
    # Check if full path or just filename
    if [ ! -f "$BACKUP_FILE" ]; then
        BACKUP_FILE="$BACKUP_DIR/$BACKUP_FILE"
    fi
    
    if [ ! -f "$BACKUP_FILE" ]; then
        echo "❌ Backup file not found: $BACKUP_FILE"
        exit 1
    fi
fi

# Count entries in backup
BACKUP_COUNT=$(grep -c "^INSERT INTO" "$BACKUP_FILE" || echo "0")
echo "Backup contains: $BACKUP_COUNT configuration entries"

# Check current count
CURRENT_COUNT=$(mysql -h localhost -u root -p -N -e "SELECT COUNT(*) FROM DexSwapx.SystemConfig;" 2>/dev/null || echo "0")
echo "Current database has: $CURRENT_COUNT entries"

echo ""
read -p "Clear current config and restore from backup? (yes/no): " CONFIRM

if [ "$CONFIRM" != "yes" ]; then
    echo "Cancelled."
    exit 0
fi

echo ""
echo "Restoring SystemConfig..."

# Truncate and restore
mysql -h localhost -u root -p DexSwapx <<EOF
TRUNCATE TABLE SystemConfig;
EOF

mysql -h localhost -u root -p DexSwapx < "$BACKUP_FILE"

if [ $? -eq 0 ]; then
    # Verify
    RESTORED_COUNT=$(mysql -h localhost -u root -p -N -e "SELECT COUNT(*) FROM DexSwapx.SystemConfig;")
    
    echo ""
    echo "✅ SystemConfig restored!"
    echo "   Restored entries: $RESTORED_COUNT"
    echo "   From backup: $BACKUP_FILE"
else
    echo "❌ Restore failed"
    exit 1
fi
