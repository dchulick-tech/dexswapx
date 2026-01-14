#!/bin/bash

echo "=========================================="
echo "POOL RUNNER - UNUSED CODE ANALYSIS"
echo "=========================================="

POOL_FILE="src/runners/pool_runner.py"
POOL_PROC="src/dexswapx/processors/pool_processor.py"
POOL_CRUD="src/dexswapx/database/mysql/runners/pool_runner_crud.py"

echo ""
echo "=== FILE SIZES ==="
echo "Pool Runner:      $(wc -l < $POOL_FILE 2>/dev/null || echo 0) lines"
echo "Pool Processor:   $(wc -l < $POOL_PROC 2>/dev/null || echo 0) lines"
echo "Pool CRUD:        $(wc -l < $POOL_CRUD 2>/dev/null || echo 0) lines"

echo ""
echo "=== COMMENTED OUT CODE ==="
grep -c "^    # \|^# " $POOL_FILE 2>/dev/null || echo "0"
echo "Pool Runner commented lines: ^^"

grep -c "^    # \|^# " $POOL_PROC 2>/dev/null || echo "0"
echo "Pool Processor commented lines: ^^"

echo ""
echo "Sample commented code:"
grep -n "^    # \|^# " $POOL_FILE 2>/dev/null | head -10

echo ""
echo "=== DEBUG PRINT STATEMENTS ==="
grep -c "print(f\|print(" $POOL_FILE 2>/dev/null || echo "0"
echo "Pool Runner debug prints: ^^"

grep -c "print(f\|print(" $POOL_PROC 2>/dev/null || echo "0"
echo "Pool Processor debug prints: ^^"

echo ""
echo "Sample debug prints:"
grep -n "print(" $POOL_FILE 2>/dev/null | head -5

echo ""
echo "=== UNUSED IMPORTS ==="
python3 << 'PYEOF'
import re
import os

files = [
    'src/runners/pool_runner.py',
    'src/dexswapx/processors/pool_processor.py'
]

for file_path in files:
    if not os.path.exists(file_path):
        print(f"  ⚠️  File not found: {file_path}")
        continue
        
    print(f"\n{file_path}:")
    with open(file_path, 'r') as f:
        content = f.read()
    
    # Find all imports
    imports = re.findall(r'^(?:from|import)\s+([a-zA-Z_][a-zA-Z0-9_.]*)', content, re.MULTILINE)
    
    # Check usage
    for imp in set(imports):
        module_name = imp.split('.')[-1]
        usage_count = len(re.findall(rf'\b{module_name}\b', content)) - 1
        if usage_count == 0:
            print(f"  ⚠️  Unused import: {imp}")
PYEOF

echo ""
echo "=== FUNCTION COMPLEXITY ==="
echo "Pool Runner functions:"
grep -c "^def \|^    def " $POOL_FILE 2>/dev/null || echo "0"

echo ""
echo "Pool Processor functions:"
grep -c "^def \|^    def " $POOL_PROC 2>/dev/null || echo "0"

echo ""
echo "=== DUPLICATE CODE ==="
echo "Checking for duplicate functions..."
if [ -f "$POOL_FILE" ]; then
    grep "^def \|^    def " $POOL_FILE | sed 's/(.*//' | sort | uniq -d
fi

echo ""
echo "=== DEAD CONFIGURATION ==="
mysql -u root DexSwapx << 'SQLEOF'
SELECT 
    ScConfigKey,
    ScConfigValue,
    'Potentially unused' as status
FROM SystemConfig 
WHERE ScConfigKey LIKE 'pr_%'
AND ScConfigKey NOT IN (
    'pr_batch_size',
    'pr_max_workers',
    'pr_provider_weight_nn',
    'pr_provider_weight_ay'
)
LIMIT 10;
SQLEOF

echo ""
echo "=== BACKUP FILES ==="
find src -name "*pool*.backup*" -o -name "*pool*.before_*" 2>/dev/null | head -10

echo "=========================================="
