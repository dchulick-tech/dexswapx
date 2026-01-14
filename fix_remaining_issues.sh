#!/bin/bash

echo "Fixing remaining code quality issues..."

# Fix pool_runner.py
python3 << 'PYEOF'
with open('src/runners/pool_runner.py', 'r') as f:
    content = f.read()

# Add missing imports at top
if 'from typing import' not in content:
    content = content.replace(
        'import argparse',
        'import argparse\nfrom typing import Optional, List'
    )

# Add TokenProcessor import
if 'from dexswapx.processors.token_processor import TokenProcessor' not in content:
    content = content.replace(
        'from dexswapx.database.config import ConfigManager',
        'from dexswapx.database.config import ConfigManager\nfrom dexswapx.processors.token_processor import TokenProcessor'
    )

with open('src/runners/pool_runner.py', 'w') as f:
    f.write(content)

print("✅ Fixed pool_runner.py imports")
PYEOF

# Fix getlog_abi_processor.py
python3 << 'PYEOF'
with open('src/dexswapx/processors/getlog_abi_processor.py', 'r') as f:
    lines = f.readlines()

# Remove unused import
new_lines = []
for line in lines:
    if 'from dexswapx.core.config_interface import ConfigurationInterface' not in line:
        new_lines.append(line)

with open('src/dexswapx/processors/getlog_abi_processor.py', 'w') as f:
    f.writelines(new_lines)

print("✅ Fixed getlog_abi_processor.py imports")
PYEOF

echo ""
echo "Re-running analysis..."
./analyze_code_quality.sh 2>&1 | grep "Your code has been rated"

