#!/bin/bash

echo "=================================="
echo "CODE QUALITY ANALYSIS"
echo "=================================="

echo ""
echo "=== 1. CODE COMPLEXITY (McCabe) ==="
# Count functions and classes
echo "Pool Runner:"
grep -c "^def \|^class " src/runners/pool_runner.py 2>/dev/null || echo "0"
grep -c "^    def \|^    async def" src/dexswapx/processors/*pool*.py 2>/dev/null | head -3

echo ""
echo "GetLog Runner:"
grep -c "^def \|^class " src/runners/getlog_abi_runner.py
grep -c "^    def \|^    async def" src/dexswapx/processors/getlog_abi_processor.py

echo ""
echo "=== 2. LINE COUNT ==="
echo "Pool Runner:"
wc -l src/runners/pool_runner.py src/dexswapx/processors/*pool*.py 2>/dev/null | tail -1

echo ""
echo "GetLog Runner:"
wc -l src/runners/getlog_abi_runner.py src/dexswapx/processors/getlog_abi_processor.py

echo ""
echo "=== 3. TYPE HINTS ==="
echo "Pool Runner (type hints):"
grep -c ": str\|: int\|: bool\|: List\|: Dict\|-> " src/runners/pool_runner.py 2>/dev/null || echo "0"

echo ""
echo "GetLog Runner (type hints):"
grep -c ": str\|: int\|: bool\|: List\|: Dict\|-> " src/runners/getlog_abi_runner.py

echo ""
echo "=== 4. DOCSTRINGS ==="
echo "Pool Runner:"
grep -c '"""' src/runners/pool_runner.py 2>/dev/null || echo "0"

echo ""
echo "GetLog Runner:"
grep -c '"""' src/runners/getlog_abi_runner.py

echo ""
echo "=== 5. COMMENTS ==="
echo "Pool Runner:"
grep -c "^    #\|^#" src/runners/pool_runner.py 2>/dev/null || echo "0"

echo ""
echo "GetLog Runner:"
grep -c "^    #\|^#" src/runners/getlog_abi_runner.py

echo "=================================="
