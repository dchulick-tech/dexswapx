#!/bin/bash
# ============================================================================
# Update pool_runner.py on USB with fixed log_error_to_db function
# ============================================================================

USB_PATH="/Volumes/SAMDATA/CALLIDUS/DEFI_DEV/projects/dexswapx_source/src/runners/pool_runner.py"

echo "════════════════════════════════════════════════════════════"
echo "  Updating pool_runner.py on USB"
echo "════════════════════════════════════════════════════════════"
echo ""

# Check if USB is mounted
if [ ! -f "$USB_PATH" ]; then
    echo "❌ Error: USB drive not found at expected path"
    echo "Expected: $USB_PATH"
    exit 1
fi

echo "✅ Found pool_runner.py on USB"
echo ""

# Create backup
cp "$USB_PATH" "${USB_PATH}.backup_$(date +%Y%m%d_%H%M%S)"
echo "✅ Backup created"
echo ""

# Update the function
echo "📝 Updating log_error_to_db function..."

python3 << 'PYTHON_EOF'
import re

USB_PATH = "/Volumes/SAMDATA/CALLIDUS/DEFI_DEV/projects/dexswapx_source/src/runners/pool_runner.py"

# Read the file
with open(USB_PATH, 'r') as f:
    content = f.read()

# New function with correct schema
new_func = '''def log_error_to_db(db, component: str, message: str, stack_trace: str = None, logger=None):
    """Log error to ErrorLog table"""
    try:
        import uuid
        sql = """
            INSERT INTO ErrorLog (ElErrorId, ElErrorType, ElSource, ElSeverity, ElMessage, ElStackTrace)
            VALUES (%s, %s, %s, %s, %s, %s)
        """
        error_id = str(uuid.uuid4())
        db.execute_non_query(sql, (error_id, 'system_error', component, 'high', message, stack_trace))
    except Exception as e:
        if logger:
            logger.debug(f"Could not log error to database: {e}")'''

# Pattern to match the old function
pattern = r'def log_error_to_db\(db, component: str, message: str, stack_trace: str = None, logger=None\):.*?(?=\n\ndef )'

# Replace
new_content = re.sub(pattern, new_func, content, flags=re.DOTALL)

# Write back
with open(USB_PATH, 'w') as f:
    f.write(new_content)

print("✅ Function updated on USB!")
PYTHON_EOF

if [ $? -eq 0 ]; then
    echo ""
    echo "════════════════════════════════════════════════════════════"
    echo "  Changes Applied"
    echo "════════════════════════════════════════════════════════════"
    echo ""
    echo "Updated log_error_to_db() to use:"
    echo "  ✅ ElErrorId (UUID)"
    echo "  ✅ ElErrorType ('system_error')"
    echo "  ✅ ElSource (instead of ElComponent)"
    echo "  ✅ ElSeverity ('high' instead of 'ERROR')"
    echo "  ✅ ElMessage"
    echo "  ✅ ElStackTrace"
    echo ""
    echo "Next steps:"
    echo "  1. Run sync: cd ~/Wing/Sonic/Dex && ./sync_from_usb.sh"
    echo "  2. Run tests: pytest -v"
    echo ""
else
    echo "❌ Error updating file"
    exit 1
fi
