#!/bin/bash

echo "=========================================="
echo "PROFESSIONAL CODE QUALITY ANALYSIS"
echo "=========================================="

FILES="src/runners/pool_runner.py src/dexswapx/processors/getlog_abi_processor.py"

echo ""
echo "=== 1. BLACK (Code Formatting) ==="
black --check --diff $FILES 2>&1 | head -50

echo ""
echo "=== 2. PYLINT (Code Quality Score) ==="
for file in $FILES; do
    echo ""
    echo "📝 $file:"
    pylint --score=yes $file 2>&1 | tail -15
done

echo ""
echo "=== 3. FLAKE8 (Style Violations) ==="
flake8 --statistics --max-line-length=100 $FILES 2>&1 | head -30

echo ""
echo "=== 4. MYPY (Type Checking) ==="
mypy $FILES 2>&1 | head -30

echo ""
echo "=== 5. RADON (Complexity) ==="
echo "Cyclomatic Complexity (target: A-B, avoid F):"
radon cc -s $FILES 2>&1 | head -30

echo ""
echo "=== 6. MAINTAINABILITY INDEX ==="
radon mi $FILES

echo "=========================================="
