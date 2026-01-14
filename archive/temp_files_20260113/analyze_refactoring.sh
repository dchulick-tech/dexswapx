#!/bin/bash

echo "=================================="
echo "CODE REFACTORING ANALYSIS"
echo "=================================="

echo ""
echo "=== GetLog Processor Breakdown ==="
FILE="src/dexswapx/processors/getlog_abi_processor.py"

echo "Total lines: $(wc -l < $FILE)"
echo ""
echo "Function distribution:"
grep -n "^    def \|^    async def" $FILE | head -20

echo ""
echo "=== Identify Extract Candidates ==="

echo ""
echo "1. Worker Management Functions:"
grep -n "worker\|slot" $FILE | grep "def " | wc -l
echo "   Functions: ^^"

echo ""
echo "2. Window Processing Functions:"
grep -n "window\|block" $FILE | grep "def " | wc -l
echo "   Functions: ^^"

echo ""
echo "3. Database Functions:"
grep -n "crud\|database\|persist" $FILE | grep "def " | wc -l
echo "   Functions: ^^"

echo ""
echo "4. API/Service Functions:"
grep -n "fetch\|api\|service" $FILE | grep "def " | wc -l
echo "   Functions: ^^"

echo ""
echo "5. Helper/Utility Functions:"
grep -n "_safe\|_validate\|_format" $FILE | grep "def " | wc -l
echo "   Functions: ^^"

echo "=================================="
