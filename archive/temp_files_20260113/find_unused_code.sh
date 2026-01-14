#!/bin/bash

echo "=========================================="
echo "UNUSED CODE DETECTION"
echo "=========================================="

echo ""
echo "=== 1. COMMENTED OUT CODE ==="
echo "GetLog Processor:"
grep -c "^    # " src/dexswapx/processors/getlog_abi_processor.py
echo "Commented lines: ^^"

echo ""
echo "Sample commented code:"
grep -n "^    # " src/dexswapx/processors/getlog_abi_processor.py | head -10

echo ""
echo "=== 2. DEBUG PRINT STATEMENTS ==="
echo "GetLog Processor:"
grep -c "print(f\"🔍\|print(f\"DEBUG\|print(f\"❌" src/dexswapx/processors/getlog_abi_processor.py
echo "Debug prints: ^^"

echo ""
echo "Pool Runner:"
grep -c "print(f\"🔍\|print(f\"DEBUG\|print(f\"❌" src/runners/pool_runner.py 2>/dev/null || echo "0"
echo "Debug prints: ^^"

echo ""
echo "=== 3. UNUSED IMPORTS ==="
echo "Checking getlog_abi_processor.py..."
python3 << 'PYEOF'
import re
import sys

with open('src/dexswapx/processors/getlog_abi_processor.py', 'r') as f:
    content = f.read()

# Find all imports
imports = re.findall(r'^(?:from|import)\s+([a-zA-Z_][a-zA-Z0-9_.]*)', content, re.MULTILINE)

# Count usage of each import
for imp in set(imports):
    module_name = imp.split('.')[-1]
    # Count how many times it's used (excluding the import line itself)
    usage_count = len(re.findall(rf'\b{module_name}\b', content)) - 1
    if usage_count == 0:
        print(f"  ⚠️  Unused import: {imp}")
PYEOF

echo ""
echo "=== 4. UNREACHABLE CODE ==="
echo "Checking for code after return/raise..."
grep -A3 "return \|raise " src/dexswapx/processors/getlog_abi_processor.py | grep -v "^--$" | grep -B1 "    [a-z]" | head -20

echo ""
echo "=== 5. DUPLICATE FUNCTIONS ==="
echo "Functions defined more than once:"
grep "^    def \|^    async def" src/dexswapx/processors/getlog_abi_processor.py | \
  sed 's/(.*//' | sort | uniq -d

echo ""
echo "=== 6. DEAD CONFIGURATION ==="
echo "Checking SystemConfig for unused keys..."
mysql -u root DexSwapx << 'SQLEOF'
SELECT 
    sc.ScConfigKey,
    sc.ScConfigValue,
    'Potentially unused' as status
FROM SystemConfig sc
WHERE sc.ScConfigKey LIKE 'ga_%'
AND sc.ScConfigKey NOT IN (
    'ga_block_step',
    'ga_empty_initial_probe', 
    'ga_empty_max_step',
    'ga_getlog_address_number',
    'ga_max_workers',
    'ga_parallel_requests_per_worker',
    'ga_skip_abi_processing'
)
LIMIT 10;
SQLEOF

echo ""
echo "=== 7. BACKUP FILES ==="
echo "Finding backup files that can be deleted:"
find src -name "*.backup*" -o -name "*.before_*" -o -name "*~" | head -10

echo "=========================================="
