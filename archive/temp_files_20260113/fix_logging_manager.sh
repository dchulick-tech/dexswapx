#!/bin/bash
# Fix type hints in logging_manager.py

cd ~/Wing/Sonic/Dex

echo "════════════════════════════════════════════════════════════"
echo "  Fixing Type Hints"
echo "════════════════════════════════════════════════════════════"
echo ""

FILE="src/dexswapx/core/logging_manager.py"

# Check if already has the import
if grep -q "from __future__ import annotations" "$FILE"; then
    echo "✅ $FILE already has future annotations import"
else
    echo "Adding 'from __future__ import annotations' to $FILE..."
    
    # Create a temporary file with the import added
    echo 'from __future__ import annotations' > /tmp/logging_manager_fixed.py
    cat "$FILE" >> /tmp/logging_manager_fixed.py
    
    # Backup original
    cp "$FILE" "$FILE.backup"
    
    # Replace with fixed version
    mv /tmp/logging_manager_fixed.py "$FILE"
    
    echo "✅ Added future import (backup saved as $FILE.backup)"
fi

echo ""
echo "Testing import..."
cd ~/Wing/Sonic/Dex
export PYTHONPATH="$(pwd)/src"

python3 -c "from dexswapx.core.logging_manager import LoggingManager; print('✅ LoggingManager imports successfully!')"

if [ $? -eq 0 ]; then
    echo ""
    echo "════════════════════════════════════════════════════════════"
    echo "  ✅ FIXED!"
    echo "════════════════════════════════════════════════════════════"
    echo ""
    echo "Now run: ./run_pool_runner.sh"
else
    echo ""
    echo "❌ Still has issues - restoring backup"
    mv "$FILE.backup" "$FILE"
fi
