#!/bin/bash
# precise_fix.sh - Surgical fix for getlog_abi_processor.py

clear
cd ~/Wing/Sonic/Dex

echo "🔧 Applying precise fix to getlog_abi_processor.py"
echo ""

# Restore clean version
cp src/dexswapx/processors/getlog_abi_processor.py.before_fix src/dexswapx/processors/getlog_abi_processor.py

# Find the exact line number
LINE_NUM=$(grep -n "summary = self.crud.bulk_assign_batches(" src/dexswapx/processors/getlog_abi_processor.py | cut -d: -f1)

if [ -z "$LINE_NUM" ]; then
    echo "❌ Could not find bulk_assign_batches call"
    exit 1
fi

echo "Found bulk_assign_batches at line $LINE_NUM"
echo ""

# Use awk to comment out exactly 13 lines (the bulk_assign call + logger.info)
# and add the new logger line
awk -v start="$LINE_NUM" '
NR == start {
    print "            # DISABLED: Pre-assignment conflicts with atomic assignment"
    print "            # summary = self.crud.bulk_assign_batches("
    skip = 12
    next
}
skip > 0 {
    print "            # " substr($0, 13)
    skip--
    if (skip == 0) {
        print "            self.logger.info(\"✅ Using atomic slot assignment (no pre-assignment)\")"
    }
    next
}
{ print }
' src/dexswapx/processors/getlog_abi_processor.py > /tmp/getlog_fixed.py

# Verify the fix
if [ $? -eq 0 ]; then
    mv /tmp/getlog_fixed.py src/dexswapx/processors/getlog_abi_processor.py
    echo "✅ Fix applied"
    echo ""
    
    # Verify
    echo "Verification:"
    grep -c "_ensure_wps_seeded_from_pools" src/dexswapx/processors/getlog_abi_processor.py
    echo "^^ Should be 2"
    
    grep "Using atomic slot assignment" src/dexswapx/processors/getlog_abi_processor.py > /dev/null
    if [ $? -eq 0 ]; then
        echo "✅ New logging found"
    else
        echo "❌ New logging NOT found"
    fi
    
    # Test syntax
    echo ""
    echo "Testing Python syntax:"
    python3 -m py_compile src/dexswapx/processors/getlog_abi_processor.py 2>&1
    if [ $? -eq 0 ]; then
        echo "✅ Syntax OK"
    else
        echo "❌ Syntax ERROR"
        exit 1
    fi
else
    echo "❌ Fix failed"
    exit 1
fi

echo ""
echo "╔════════════════════════════════════════════════╗"
echo "║  Fix Complete!                                 ║"
echo "╚════════════════════════════════════════════════╝"
echo ""
echo "Next: ./tools/admin/db_reset.sh"
echo "Then: ./run_getlog_abi_runner.sh --limit 1 --once --log-level DEBUG"
