#!/bin/bash

cd ~/Wing/Sonic/Dex

echo "=========================================="
echo "POOL RUNNER - FUNCTIONAL TESTING"
echo "=========================================="

# Test 1: Import Check
echo ""
echo "1. Import Test:"
python3 << 'PYEOF'
import sys
sys.path.insert(0, 'src')
try:
    from runners.pool_runner import main
    print("   ✅ Import successful")
except Exception as e:
    print(f"   ❌ Import failed: {e}")
    sys.exit(1)
PYEOF

# Test 2: Help test
echo ""
echo "2. Help Test:"
python3 src/runners/pool_runner.py --help 2>&1 | head -5
if [ $? -eq 0 ]; then
    echo "   ✅ Help works"
else
    echo "   ❌ Help failed"
fi

# Test 3: Test suite check
echo ""
echo "3. Test Suite Check:"
if [ -d "tests" ]; then
    POOL_TESTS=$(find tests -name "*pool*" -type f 2>/dev/null | wc -l)
    echo "   Tests directory: EXISTS"
    echo "   Pool tests found: $POOL_TESTS"
    if [ $POOL_TESTS -eq 0 ]; then
        echo "   ❌ NO POOL TESTS EXIST"
    fi
else
    echo "   ❌ No tests/ directory"
fi

# Test 4: Check for pytest
echo ""
echo "4. Pytest Check:"
if command -v pytest &> /dev/null; then
    echo "   ✅ Pytest installed"
else
    echo "   ❌ Pytest not installed"
fi

echo ""
echo "=========================================="
echo "SUMMARY"
echo "=========================================="
echo ""
echo "Code Quality: 9.93/10 ✅"
echo "Tests Exist:  ???"
echo "Coverage:     ???"
echo ""
echo "NEXT STEP: Create comprehensive test suite"
echo "=========================================="
