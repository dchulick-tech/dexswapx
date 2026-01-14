#!/bin/bash
set -e  # Exit on any error

echo "════════════════════════════════════════════════════════════"
echo "  DexSwapX: Sync Fixes from USB to Local"
echo "════════════════════════════════════════════════════════════"
echo ""

# Paths
USB_SOURCE="/Volumes/SAMDATA/CALLIDUS/DEFI_DEV/projects/dexswapx_source"
LOCAL_TARGET="$HOME/Wing/Sonic/Dex"

# Verify USB is mounted
if [ ! -d "$USB_SOURCE" ]; then
    echo "❌ ERROR: USB drive not found at $USB_SOURCE"
    echo "   Please mount the USB drive and try again."
    exit 1
fi

echo "✅ USB drive found: $USB_SOURCE"
echo "✅ Local target: $LOCAL_TARGET"
echo ""

# ────────────────────────────────────────────────────────────────
# FIX 1: Pool Runner CRUD - Foreign Key Bug
# ────────────────────────────────────────────────────────────────
echo "🔧 Fix 1: pool_runner_crud.py - Foreign key bug"
echo "   Issue: Returns affected rows instead of last_insert_id"
echo "   Impact: PoolLinks and PoolImages fail with FK constraint"

USB_FILE="$USB_SOURCE/src/dexswapx/database/mysql/runners/pool_runner_crud.py"
LOCAL_FILE="$LOCAL_TARGET/src/dexswapx/database/mysql/runners/pool_runner_crud.py"

# Backup local file first
if [ -f "$LOCAL_FILE" ]; then
    cp "$LOCAL_FILE" "$LOCAL_FILE.backup_$(date +%Y%m%d_%H%M%S)"
    echo "   ✓ Backed up local file"
fi

# Copy from USB to temp location
cp "$USB_FILE" "/tmp/pool_runner_crud.py.temp"

# Apply the fix to the temp file
sed -i '' '
/po_key = self.e.execute_non_query(sql, vals)/{
    N
    s/po_key = self.e.execute_non_query(sql, vals)\n        return int(po_key)/self.e.execute_non_query(sql, vals)\n        return self.e.last_insert_id()/
}
' "/tmp/pool_runner_crud.py.temp"

# Verify the fix was applied
if grep -q "return self.e.last_insert_id()" "/tmp/pool_runner_crud.py.temp"; then
    echo "   ✓ Fix applied to temp file"
    
    # Copy fixed file to USB (so we have the fixed version)
    cp "/tmp/pool_runner_crud.py.temp" "$USB_FILE"
    echo "   ✓ Updated USB source file"
    
    # Copy fixed file to local
    cp "/tmp/pool_runner_crud.py.temp" "$LOCAL_FILE"
    echo "   ✓ Updated local file"
    
    # Verify Python syntax
    if python3 -m py_compile "$LOCAL_FILE" 2>/dev/null; then
        echo "   ✓ Python syntax verified"
    else
        echo "   ❌ Python syntax error - restoring backup"
        cp "$LOCAL_FILE.backup_$(ls -t $LOCAL_FILE.backup_* | head -1)" "$LOCAL_FILE"
        exit 1
    fi
else
    echo "   ❌ Fix failed to apply"
    exit 1
fi

echo ""

# ────────────────────────────────────────────────────────────────
# Summary
# ────────────────────────────────────────────────────────────────
echo "════════════════════════════════════════════════════════════"
echo "  Summary: All Fixes Applied Successfully"
echo "════════════════════════════════════════════════════════════"
echo ""
echo "Fixed files:"
echo "  1. pool_runner_crud.py (FK bug fix)"
echo ""
echo "Backups created in:"
echo "  $LOCAL_TARGET/src/dexswapx/database/mysql/runners/"
echo ""
echo "Next steps:"
echo "  1. Reset database: mysql -u root -p DexSwapx < sql/reset-pool-runneer.sql"
echo "  2. Run test: python3 src/runners/pool_runner.py --once --limit 10"
echo ""
echo "✅ Ready to test!"

