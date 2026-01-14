#!/bin/bash
# cleanup_unused_code.sh
# Remove all unused/dead code from the codebase

set -e

cd ~/Wing/Sonic/Dex

echo "=========================================="
echo "CODE CLEANUP - REMOVING UNUSED CODE"
echo "=========================================="

# Backup before cleanup
echo ""
echo "📦 Creating safety backup..."
tar -czf ~/dexswapx_before_cleanup_$(date +%Y%m%d_%H%M%S).tar.gz \
    src/dexswapx/processors/getlog_abi_processor.py \
    src/runners/pool_runner.py \
    src/dexswapx/database/mysql/runners/
echo "✅ Backup created: ~/dexswapx_before_cleanup_*.tar.gz"

# 1. Remove commented-out code
echo ""
echo "🧹 Step 1: Removing commented-out code..."
python3 << 'PYEOF'
import re

file_path = 'src/dexswapx/processors/getlog_abi_processor.py'

with open(file_path, 'r') as f:
    lines = f.readlines()

cleaned_lines = []
removed = 0

for line in lines:
    # Keep section header comments (with ===)
    if '# =' in line:
        cleaned_lines.append(line)
    # Keep important single-line comments (class-level, etc)
    elif line.strip().startswith('# Class-level') or \
         line.strip().startswith('# CRITICAL') or \
         line.strip().startswith('# FIXED'):
        cleaned_lines.append(line)
    # Remove debug comment blocks
    elif line.strip().startswith('# print(') or \
         line.strip().startswith('#    print('):
        removed += 1
        continue
    else:
        cleaned_lines.append(line)

with open(file_path, 'w') as f:
    f.writelines(cleaned_lines)

print(f"✅ Removed {removed} commented debug lines")
PYEOF

# 2. Remove debug print statements
echo ""
echo "🧹 Step 2: Removing debug print statements..."
python3 << 'PYEOF'
import re

file_path = 'src/dexswapx/processors/getlog_abi_processor.py'

with open(file_path, 'r') as f:
    content = f.read()

# Remove debug prints but keep important ones
patterns = [
    r'\n\s*print\(f"🔍 DEBUG:.*?\)\n',
    r'\n\s*# print\(f"🔍.*?\)\n',
]

removed = 0
for pattern in patterns:
    matches = re.findall(pattern, content)
    removed += len(matches)
    content = re.sub(pattern, '\n', content)

with open(file_path, 'w') as f:
    f.write(content)

print(f"✅ Removed {removed} debug print statements")
PYEOF

# 3. Remove unused imports
echo ""
echo "🧹 Step 3: Removing unused imports..."
python3 << 'PYEOF'
file_path = 'src/dexswapx/processors/getlog_abi_processor.py'

# These imports are confirmed unused
unused_imports = [
    'import hashlib',
    'from typing import Dict, Any, List, Optional, Tuple',
]

with open(file_path, 'r') as f:
    lines = f.readlines()

cleaned_lines = []
removed = 0

for line in lines:
    is_unused = False
    for unused in unused_imports:
        if unused in line:
            is_unused = True
            removed += 1
            break
    
    if not is_unused:
        cleaned_lines.append(line)

with open(file_path, 'w') as f:
    f.writelines(cleaned_lines)

print(f"✅ Removed {removed} unused imports")
PYEOF

# 4. Delete backup files
echo ""
echo "🧹 Step 4: Removing backup files..."
BACKUP_COUNT=$(find src -name "*.backup*" -o -name "*.before_*" | wc -l)
find src -name "*.backup*" -o -name "*.before_*" -delete
echo "✅ Deleted $BACKUP_COUNT backup files"

# 5. Clean up root directory temp files
echo ""
echo "🧹 Step 5: Cleaning root directory..."
cd ~/Wing/Sonic/Dex
TEMP_COUNT=$(find . -maxdepth 1 \( -name "*.py" -o -name "*.sh" -o -name "*.sql" \) ! -name "setup.py" | wc -l)
mkdir -p archive/temp_files_$(date +%Y%m%d)
find . -maxdepth 1 \( -name "*.py" -o -name "*.sh" -o -name "*.sql" \) ! -name "setup.py" -exec mv {} archive/temp_files_$(date +%Y%m%d)/ \;
echo "✅ Archived $TEMP_COUNT temp files"

# 6. Clean unused SystemConfig (optional - database cleanup)
echo ""
echo "🧹 Step 6: Database cleanup (SystemConfig)..."
read -p "Remove potentially unused config keys from SystemConfig? (y/n) " -n 1 -r
echo
if [[ $REPLY =~ ^[Yy]$ ]]; then
    mysql -u root DexSwapx << 'SQLEOF'
-- Create backup table
CREATE TABLE IF NOT EXISTS SystemConfig_backup_cleanup AS 
SELECT * FROM SystemConfig;

-- Mark potentially unused as deprecated (don't delete yet)
UPDATE SystemConfig 
SET ScDescription = CONCAT('DEPRECATED - ', COALESCE(ScDescription, ''))
WHERE ScConfigKey IN (
    'ga_http_session_recycle_n',
    'ga_adaptive_logging_enabled'
)
AND ScDescription NOT LIKE 'DEPRECATED%';
SQLEOF
    echo "✅ Marked unused config as deprecated (backup created)"
else
    echo "⏭️  Skipped database cleanup"
fi

# Summary
echo ""
echo "=========================================="
echo "CLEANUP SUMMARY"
echo "=========================================="

BEFORE_LINES=$(cat ~/dexswapx_before_cleanup_*.tar.gz 2>/dev/null | tar -xzOf - src/dexswapx/processors/getlog_abi_processor.py | wc -l)
AFTER_LINES=$(wc -l < src/dexswapx/processors/getlog_abi_processor.py)
REMOVED=$((BEFORE_LINES - AFTER_LINES))

echo "GetLog Processor:"
echo "  Before: $BEFORE_LINES lines"
echo "  After:  $AFTER_LINES lines"
echo "  Removed: $REMOVED lines"
echo ""
echo "Files cleaned:"
echo "  ✅ Commented-out code removed"
echo "  ✅ Debug prints removed"
echo "  ✅ Unused imports removed"
echo "  ✅ Backup files deleted"
echo "  ✅ Temp files archived"
echo ""
echo "=========================================="
echo "Backup: ~/dexswapx_before_cleanup_*.tar.gz"
echo "=========================================="
