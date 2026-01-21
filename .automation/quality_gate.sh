#!/bin/bash
# Enforces minimum quality standards

echo "🚪 QUALITY GATE CHECK"
echo "===================="
echo ""

PASSED=0
FAILED=0

# Check 1: Test Coverage >= 88%
echo "1. Test Coverage (minimum: 88%)"
export PYTHONPATH="$(pwd)/src"
COVERAGE=$(pytest tests/unit/ --cov=runners.pool_runner --cov-report=term -q 2>&1 | grep "^TOTAL" | awk '{print $4}' | tr -d '%')
if [ -n "$COVERAGE" ] && (( $(echo "$COVERAGE >= 88" | bc -l 2>/dev/null) )); then
    echo "   ✅ PASS: ${COVERAGE}%"
    ((PASSED++))
else
    echo "   ❌ FAIL: ${COVERAGE}% (need 88%)"
    ((FAILED++))
fi

# Check 2: All Tests Passing
echo ""
echo "2. Test Suite (all must pass)"
if pytest tests/unit/ -q --tb=no &>/dev/null; then
    TEST_COUNT=$(pytest tests/unit/ --collect-only -q 2>&1 | tail -1 | awk '{print $1}')
    echo "   ✅ PASS: ${TEST_COUNT} tests passing"
    ((PASSED++))
else
    echo "   ❌ FAIL: Some tests failing"
    ((FAILED++))
fi

# Check 3: No Syntax Errors
echo ""
echo "3. Syntax Check (no errors)"
if python3 -m py_compile src/runners/pool_runner.py 2>/dev/null; then
    echo "   ✅ PASS: No syntax errors"
    ((PASSED++))
else
    echo "   ❌ FAIL: Syntax errors found"
    ((FAILED++))
fi

# Summary
echo ""
echo "===================="
echo "QUALITY GATE SUMMARY"
echo "===================="
echo "Passed: $PASSED/3"
echo "Failed: $FAILED/3"

if [ $FAILED -eq 0 ]; then
    echo ""
    echo "✅ QUALITY GATE: PASSED"
    echo "Code is ready for commit/deploy"
    exit 0
else
    echo ""
    echo "❌ QUALITY GATE: FAILED"
    echo "Fix issues before committing"
    exit 1
fi
