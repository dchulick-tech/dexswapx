#!/bin/bash
set -e

echo "════════════════════════════════════════════════════════════"
echo "  DexSwapX: Sync Files from USB to Local"
echo "════════════════════════════════════════════════════════════"

USB_BASE="/Volumes/SAMDATA/CALLIDUS/DEFI_DEV/projects/dexswapx_source"
LOCAL_BASE="$HOME/Wing/Sonic/Dex"

# Verify USB is mounted
if [ ! -d "$USB_BASE" ]; then
    echo "❌ ERROR: USB drive not found at $USB_BASE"
    exit 1
fi

# Files to sync (relative paths from project root)
FILES=(
    "src/dexswapx/database/mysql/runners/pool_runner_crud.py"
)

# Add more files here as needed:
# "src/dexswapx/services/token_service.py"
# "src/dexswapx/processors/token_processor.py"

echo "📁 Source: $USB_BASE"
echo "📁 Target: $LOCAL_BASE"
echo ""

SUCCESS_COUNT=0
FAIL_COUNT=0

for FILE in "${FILES[@]}"; do
    echo "📄 Syncing: $FILE"
    
    USB_FILE="$USB_BASE/$FILE"
    LOCAL_FILE="$LOCAL_BASE/$FILE"
    
    if [ ! -f "$USB_FILE" ]; then
        echo "   ❌ Not found on USB"
        ((FAIL_COUNT++))
        continue
    fi
    
    # Copy from USB to local
    cp "$USB_FILE" "$LOCAL_FILE"
    echo "   ✓ Copied"
    
    # Verify Python syntax if it's a .py file
    if [[ "$FILE" == *.py ]]; then
        if python3 -m py_compile "$LOCAL_FILE" 2>/dev/null; then
            echo "   ✓ Syntax OK"
        else
            echo "   ❌ Syntax error!"
            ((FAIL_COUNT++))
            continue
        fi
    fi
    
    ((SUCCESS_COUNT++))
done

echo ""
echo "════════════════════════════════════════════════════════════"
echo "  Summary"
echo "════════════════════════════════════════════════════════════"
echo "✅ Success: $SUCCESS_COUNT files"
echo "❌ Failed: $FAIL_COUNT files"
echo ""

if [ $FAIL_COUNT -eq 0 ]; then
    echo "🎉 All files synced successfully!"
    exit 0
else
    echo "⚠️  Some files failed to sync"
    exit 1
fi

