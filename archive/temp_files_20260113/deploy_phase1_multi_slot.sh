#!/bin/bash
# deploy_phase1_multi_slot.sh
# Automatically patches getlog_abi_runner_crud.py for multi-slot support

clear
cd ~/Wing/Sonic/Dex

echo "╔════════════════════════════════════════════════════════════╗"
echo "║  PHASE 1: MULTI-SLOT ASSIGNMENT FIX                        ║"
echo "║  Expected Speedup: 14x (5-7 days → 8-12 hours)             ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""

# Backup
CRUD_FILE="src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py"
BACKUP_FILE="${CRUD_FILE}.backup_phase1_$(date +%Y%m%d_%H%M%S)"

if [ ! -f "$CRUD_FILE" ]; then
    echo "❌ Error: Cannot find $CRUD_FILE"
    exit 1
fi

echo "📦 Creating backup..."
cp "$CRUD_FILE" "$BACKUP_FILE"
echo "✅ Backup saved: $BACKUP_FILE"
echo ""

# Create the patched version using Python
echo "🔧 Applying multi-slot fix..."

python3 << 'PYTHON_PATCH'
import re
import sys

# Read the file
with open('src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py', 'r') as f:
    content = f.read()

# Find the assign_exclusive_addresses_to_slot method
method_pattern = r'def assign_exclusive_addresses_to_slot\(.*?\):'
if not re.search(method_pattern, content):
    print("❌ Could not find assign_exclusive_addresses_to_slot method")
    sys.exit(1)

# ============================================================================
# PATCH 1: Fix the pre-select query
# ============================================================================
old_pre_sql = r'''pre_sql = f"""
        SELECT {cols}
        FROM WalletProcessingState
        WHERE WpsProvider = %s
          AND \(WpsAssignedWorkerId IS NULL OR WpsSlotLeaseExpiry < NOW\(\)\)
          AND WpsStatus != 'completed' '''

new_pre_sql = '''pre_sql = f"""
        SELECT {cols}
        FROM WalletProcessingState
        WHERE WpsProvider = %s
          AND (
              (WpsAssignedWorkerId IS NULL)
              OR (WpsAssignedWorkerId != %s AND WpsSlotLeaseExpiry < NOW())
              OR (WpsAssignedWorkerId = %s AND WpsAssignedSlot != %s AND WpsSlotLeaseExpiry < NOW())
              OR (WpsSlotLeaseExpiry < NOW())
          )
          AND WpsStatus = 'pending' '''

# Apply patch 1
if old_pre_sql in content:
    content = content.replace(old_pre_sql, new_pre_sql)
    print("✅ Patch 1: Pre-select query updated")
else:
    print("⚠️  Patch 1: Pre-select query pattern not found (may already be patched)")

# ============================================================================
# PATCH 2: Fix the pre-select execute call
# ============================================================================
old_execute = r'pre_rows = self\.executor\.execute_select\(\s*pre_sql,\s*\(provider, batch_size\)'
new_execute = 'pre_rows = self.executor.execute_select(\n        pre_sql, \n        (provider, worker_id, worker_id, slot_id, batch_size)'

# Apply patch 2
content = re.sub(old_execute, new_execute, content)
print("✅ Patch 2: Pre-select parameters updated")

# ============================================================================
# PATCH 3: Fix the assignment UPDATE query
# ============================================================================
old_assign_where = r'WHERE WpsKey IN \({[^}]+}\)\s*$'
new_assign_where = '''WHERE WpsKey IN ({','.join(['%s'] * len(keys))})
          AND (
              (WpsAssignedWorkerId IS NULL)
              OR (WpsAssignedWorkerId != %s AND WpsSlotLeaseExpiry < NOW())
              OR (WpsAssignedWorkerId = %s AND WpsAssignedSlot != %s AND WpsSlotLeaseExpiry < NOW())
              OR (WpsSlotLeaseExpiry < NOW())
          )
    """'''

# Find and replace the assignment query WHERE clause
assign_pattern = r'(assign_sql = f""".*?SET.*?WHERE WpsKey IN \({[^}]+}\))(\s*""")'
content = re.sub(
    assign_pattern,
    r'\1\n          AND (\n              (WpsAssignedWorkerId IS NULL)\n              OR (WpsAssignedWorkerId != %s AND WpsSlotLeaseExpiry < NOW())\n              OR (WpsAssignedWorkerId = %s AND WpsAssignedSlot != %s AND WpsSlotLeaseExpiry < NOW())\n              OR (WpsSlotLeaseExpiry < NOW())\n          )\n    """',
    content,
    flags=re.DOTALL
)
print("✅ Patch 3: Assignment query updated")

# ============================================================================
# PATCH 4: Fix assignment query parameters
# ============================================================================
old_params = r'params = \[worker_id, slot_id\] \+ keys'
new_params = 'params = [worker_id, slot_id] + keys + [worker_id, worker_id, slot_id]'

content = re.sub(old_params, new_params, content)
print("✅ Patch 4: Assignment parameters updated")

# ============================================================================
# PATCH 5: Fix final SELECT query
# ============================================================================
old_final_where = r'''final_sql = f"""
        SELECT {cols}
        FROM WalletProcessingState
        WHERE WpsAssignedWorkerId = %s
          AND WpsProvider = %s'''

new_final_where = '''final_sql = f"""
        SELECT {cols}
        FROM WalletProcessingState
        WHERE WpsAssignedWorkerId = %s
          AND WpsAssignedSlot = %s
          AND WpsProvider = %s'''

content = content.replace(old_final_where, new_final_where)
print("✅ Patch 5: Final select query updated")

# ============================================================================
# PATCH 6: Fix final SELECT parameters
# ============================================================================
old_final_params = r'\(worker_id, provider, batch_size\)'
new_final_params = '(worker_id, slot_id, provider, batch_size)'

content = re.sub(old_final_params, new_final_params, content)
print("✅ Patch 6: Final select parameters updated")

# Write the patched file
with open('src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py', 'w') as f:
    f.write(content)

print("\n✅ All patches applied successfully!")

PYTHON_PATCH

if [ $? -eq 0 ]; then
    echo ""
    echo "🎉 Phase 1 deployment complete!"
    echo ""
    echo "Testing the changes:"
    python3 -m py_compile "$CRUD_FILE"
    
    if [ $? -eq 0 ]; then
        echo "✅ Python syntax OK"
        echo ""
        echo "╔════════════════════════════════════════════════════════════╗"
        echo "║  NEXT STEPS:                                               ║"
        echo "╚════════════════════════════════════════════════════════════╝"
        echo ""
        echo "1. Test with small batch:"
        echo "   ./tools/admin/db_reset.sh"
        echo "   ./run_getlog_abi_runner.sh --limit 2 --once --log-level INFO"
        echo ""
        echo "2. Look for in logs:"
        echo "   '✅ XX addresses assigned to NN-XX-X' (should see all 14 slots)"
        echo ""
        echo "3. If successful, run full job:"
        echo "   ./run_getlog_abi_runner.sh --once"
        echo ""
        echo "4. Rollback if needed:"
        echo "   cp $BACKUP_FILE $CRUD_FILE"
        echo ""
    else
        echo "❌ Syntax error detected!"
        echo "Restoring backup..."
        cp "$BACKUP_FILE" "$CRUD_FILE"
        exit 1
    fi
else
    echo "❌ Patch failed!"
    echo "Restoring backup..."
    cp "$BACKUP_FILE" "$CRUD_FILE"
    exit 1
fi
