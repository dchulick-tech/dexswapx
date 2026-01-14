#!/bin/bash

echo "=========================================="
echo "DETAILED ISSUE BREAKDOWN"
echo "=========================================="

echo ""
echo "=== POOL RUNNER ISSUES (3.59/10) ==="
pylint src/runners/pool_runner.py 2>&1 | grep -E "^\*|^src/runners|^-----|rated"

echo ""
echo "=== GETLOG PROCESSOR ISSUES (5.37/10) ==="
pylint src/dexswapx/processors/getlog_abi_processor.py 2>&1 | grep -E "^\*|^src/dex|^-----|rated" | head -30

echo ""
echo "=========================================="
echo "TOP 5 ISSUES TO FIX:"
echo "=========================================="
echo ""
echo "1. Pool Runner: amain() complexity = 38 (should be <10)"
echo "   Solution: Break into 4-5 smaller functions"
echo ""
echo "2. Pool Runner: 118 statements (should be <50)"
echo "   Solution: Extract database, API, processor setup"
echo ""
echo "3. Missing type hints on function parameters"
echo "   Solution: Add -> return types and parameter types"
echo ""
echo "4. Broad exception catching (catch Exception)"
echo "   Solution: Catch specific exceptions"
echo ""
echo "5. Logging with f-strings (should use %)"
echo "   Solution: logger.info('%s', value) not logger.info(f'{value}')"
echo ""

