#!/bin/bash

cd ~/Wing/Sonic/Dex

echo "=========================================="
echo "FIXING SYNTAX ERRORS + IMPROVING SCORES"
echo "=========================================="

# Fix pool_processor.py CAREFULLY
python3 << 'PYEOF'
file = 'src/dexswapx/processors/pool_processor.py'

with open(file, 'r') as f:
    lines = f.readlines()

# Add typing import at top if missing
new_lines = []
added_typing = False

for line in lines:
    if not added_typing and line.startswith('import logging'):
        new_lines.append(line)
        new_lines.append('from typing import Any, Dict, List, Optional\n')
        added_typing = True
    else:
        new_lines.append(line)

with open(file, 'w') as f:
    f.writelines(new_lines)

print("✅ Fixed pool_processor.py")
PYEOF

# Fix getlog_abi_processor.py - just remove unused variables
python3 << 'PYEOF'
file = 'src/dexswapx/processors/getlog_abi_processor.py'

with open(file, 'r') as f:
    lines = f.readlines()

new_lines = []
for line in lines:
    # Remove unused variable assignments
    if any(x in line for x in ['sample_keys =', 'address_per_slot =', 
                                'slots_per_worker =', 'per_slot_limit =', 
                                'lease_seconds =']):
        continue
    
    # Fix enhanced_logger -> self.logger
    if 'enhanced_logger' in line:
        line = line.replace('enhanced_logger', 'self.logger')
    
    new_lines.append(line)

with open(file, 'w') as f:
    f.writelines(new_lines)

print("✅ Fixed getlog_abi_processor.py")
PYEOF

# Format with Black
echo ""
echo "Formatting with Black..."
black src/ 2>&1 | grep -E "reformatted|error" | head -5

# Sort imports
echo ""
echo "Sorting imports..."
isort src/ --quiet

# Test scores
echo ""
echo "=========================================="
echo "NEW SCORES:"
echo "=========================================="
./analyze_code_quality.sh 2>&1 | grep "Your code has been rated"

