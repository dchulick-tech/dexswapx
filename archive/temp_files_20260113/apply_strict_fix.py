#!/usr/bin/env python3
import re

with open("src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py", "r") as f:
    content = f.read()

# Backup
with open("src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py.backup_strict", "w") as f:
    f.write(content)

print("=" * 70)
print("APPLYING STRICT EXCLUSIVITY FIX")
print("=" * 70)

# Fix 1: Pre-select WHERE clause (lines ~323-334)
old_preselect_where = """              AND (
                  (WpsAssignedWorkerId IS NULL)
                  OR (WpsAssignedWorkerId != %s AND WpsSlotLeaseExpiry < NOW())
                  OR (WpsAssignedWorkerId = %s AND WpsAssignedSlot != %s AND WpsSlotLeaseExpiry < NOW())
                  OR (WpsSlotLeaseExpiry < NOW())
              )
              AND WpsStatus = 'pending'"""

new_preselect_where = """              AND WpsStatus = 'pending'
              AND (WpsAssignedWorkerId IS NULL OR WpsSlotLeaseExpiry < NOW())"""

if old_preselect_where in content:
    content = content.replace(old_preselect_where, new_preselect_where)
    print("✅ Fixed pre-select WHERE clause")
else:
    print("❌ Pre-select pattern not found")

# Fix 2: Pre-select parameters (line ~342)
old_params = "pre = self.executor.execute_query(pre_sql, (provider, worker_id, worker_id, slot_id, int(batch_size)))"
new_params = "pre = self.executor.execute_query(pre_sql, (provider, int(batch_size)))"

if old_params in content:
    content = content.replace(old_params, new_params)
    print("✅ Fixed pre-select parameters (5→2)")
else:
    print("⚠️  Pre-select params not found (may already be fixed)")

# Fix 3: Update WHERE clause (search for it)
old_update_where = """                  AND (
                      (WpsAssignedWorkerId IS NULL)
                      OR (WpsAssignedWorkerId != %s AND WpsSlotLeaseExpiry < NOW())
                      OR (WpsAssignedWorkerId = %s AND WpsAssignedSlot != %s AND WpsSlotLeaseExpiry < NOW())
                      OR (WpsSlotLeaseExpiry < NOW())
                  )"""

new_update_where = """                  AND WpsStatus = 'pending'
                  AND (WpsAssignedWorkerId IS NULL OR WpsSlotLeaseExpiry < NOW())"""

if old_update_where in content:
    content = content.replace(old_update_where, new_update_where)
    print("✅ Fixed update WHERE clause")
else:
    print("⚠️  Update WHERE clause pattern not found")

# Fix 4: Update parameters
old_update_params = (
    "update_params = (worker_id, slot_id_int, *wps_keys, worker_id, worker_id, slot_id_int)"
)
new_update_params = "update_params = (worker_id, slot_id_int, *wps_keys)"

if old_update_params in content:
    content = content.replace(old_update_params, new_update_params)
    print("✅ Fixed update parameters (6+→3+)")
else:
    print("⚠️  Update params not found (may already be fixed)")

# Write back
with open("src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py", "w") as f:
    f.write(content)

print("\n" + "=" * 70)
print("CHANGES SUMMARY")
print("=" * 70)
print("Pre-select WHERE: Complex 4-OR → Simple 2-condition")
print("Pre-select params: 5 params → 2 params")
print("Update WHERE: Complex 4-OR → Simple 2-condition")
print("Update params: 6+ params → 3+ params")
print("\nKEY CHANGE: WpsStatus = 'pending' now ENFORCED in both queries")
print("=" * 70)
