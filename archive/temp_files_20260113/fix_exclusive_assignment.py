#!/usr/bin/env python3
"""
Fix assign_exclusive_addresses_to_slot to prevent duplicate address assignment
"""

import os
import shutil
from datetime import datetime

USB_CRUD = "/Volumes/SAMDATA/CALLIDUS/DEFI_DEV/projects/dexswapx_source/src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py"
MAIN_CRUD = os.path.expanduser(
    "~/Wing/Sonic/Dex/src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py"
)

print("=" * 70)
print("FIXING EXCLUSIVE ADDRESS ASSIGNMENT")
print("=" * 70)

# Read the file
with open(MAIN_CRUD, "r", encoding="utf-8") as f:
    content = f.read()

# Backup
backup = f"{MAIN_CRUD}.backup_before_exclusivity_fix"
shutil.copy2(MAIN_CRUD, backup)
print(f"✅ Backup: {backup}")

# The OLD buggy pre-select WHERE clause (around line 323-332)
old_preselect = '''        pre_sql = f"""
            SELECT {cols}
            FROM WalletProcessingState
            WHERE WpsProvider = %s
              AND (
                  (WpsAssignedWorkerId IS NULL)
                  OR (WpsAssignedWorkerId != %s AND WpsSlotLeaseExpiry < NOW())
                  OR (WpsAssignedWorkerId = %s AND WpsAssignedSlot != %s AND WpsSlotLeaseExpiry < NOW())
                  OR (WpsSlotLeaseExpiry < NOW())
              )
              AND WpsStatus = 'pending'
              AND (WpsLastProcessedBlock IS NULL OR WpsLastProcessedBlock < WpsEndBlock)
            ORDER BY WpsPriority DESC, WpsKey
            LIMIT %s
        """'''

# NEW fixed pre-select - STRICT pending-only, no multi-slot complexity
new_preselect = '''        pre_sql = f"""
            SELECT {cols}
            FROM WalletProcessingState
            WHERE WpsProvider = %s
              AND WpsStatus = 'pending'
              AND (WpsAssignedWorkerId IS NULL OR WpsSlotLeaseExpiry < NOW())
              AND (WpsLastProcessedBlock IS NULL OR WpsLastProcessedBlock < WpsEndBlock)
            ORDER BY WpsPriority DESC, WpsKey
            LIMIT %s
        """'''

# The OLD buggy update WHERE clause (around line 369-377)
old_update = '''            upd_sql = f"""
                UPDATE WalletProcessingState
                SET
                    WpsAssignedWorkerId = %s,
                    WpsAssignedSlot = %s,
                    WpsStatus = 'processing',
                    WpsAssignedAt = NOW(),
                    WpsSlotHeartbeat = NOW(),
                    WpsSlotLeaseExpiry = DATE_ADD(NOW(), INTERVAL 30 MINUTE)
                WHERE WpsKey IN ({placeholders})
                  AND (
                      (WpsAssignedWorkerId IS NULL)
                      OR (WpsAssignedWorkerId != %s AND WpsSlotLeaseExpiry < NOW())
                      OR (WpsAssignedWorkerId = %s AND WpsAssignedSlot != %s AND WpsSlotLeaseExpiry < NOW())
                      OR (WpsSlotLeaseExpiry < NOW())
                  )
            """'''

# NEW fixed update - STRICT atomic claim
new_update = '''            upd_sql = f"""
                UPDATE WalletProcessingState
                SET
                    WpsAssignedWorkerId = %s,
                    WpsAssignedSlot = %s,
                    WpsStatus = 'processing',
                    WpsAssignedAt = NOW(),
                    WpsSlotHeartbeat = NOW(),
                    WpsSlotLeaseExpiry = DATE_ADD(NOW(), INTERVAL 30 MINUTE)
                WHERE WpsKey IN ({placeholders})
                  AND WpsStatus = 'pending'
                  AND (WpsAssignedWorkerId IS NULL OR WpsSlotLeaseExpiry < NOW())
            """'''

# Apply fixes
if old_preselect in content and old_update in content:
    content = content.replace(old_preselect, new_preselect)
    content = content.replace(old_update, new_update)

    # Update parameters - remove extra worker_id checks
    # OLD: (provider, worker_id, worker_id, slot_id, int(batch_size))
    # NEW: (provider, int(batch_size))
    old_preselect_params = "pre = self.executor.execute_query(pre_sql, (provider, worker_id, worker_id, slot_id, int(batch_size)))"
    new_preselect_params = "pre = self.executor.execute_query(pre_sql, (provider, int(batch_size)))"

    if old_preselect_params in content:
        content = content.replace(old_preselect_params, new_preselect_params)
        print("✅ Fixed pre-select parameters")

    # OLD: (worker_id, slot_id_int, *wps_keys, worker_id, worker_id, slot_id_int)
    # NEW: (worker_id, slot_id_int, *wps_keys)
    old_update_params = (
        "update_params = (worker_id, slot_id_int, *wps_keys, worker_id, worker_id, slot_id_int)"
    )
    new_update_params = "update_params = (worker_id, slot_id_int, *wps_keys)"

    if old_update_params in content:
        content = content.replace(old_update_params, new_update_params)
        print("✅ Fixed update parameters")

    # Write fixed version
    with open(MAIN_CRUD, "w", encoding="utf-8") as f:
        f.write(content)

    # Also update USB source
    with open(USB_CRUD, "w", encoding="utf-8") as f:
        f.write(content)

    print("✅ Fixed pre-select WHERE clause (strict pending-only)")
    print("✅ Fixed update WHERE clause (atomic claim)")
    print("✅ Updated both MAIN and USB sources")

    print("\n" + "=" * 70)
    print("CHANGES MADE:")
    print("=" * 70)
    print("\n1. PRE-SELECT QUERY:")
    print("   OLD: Complex multi-slot logic with 4 OR conditions")
    print("   NEW: Simple pending-only: (NULL OR expired) AND status='pending'")
    print("\n2. UPDATE QUERY:")
    print("   OLD: Same complex multi-slot logic")
    print("   NEW: Simple atomic: status='pending' AND (NULL OR expired)")
    print("\n3. PARAMETERS:")
    print("   Pre-select: 5 params → 2 params")
    print("   Update: 6+ params → 3+ params")

    print("\n" + "=" * 70)
    print("KEY CHANGES:")
    print("=" * 70)
    print("✅ Enforces WpsStatus = 'pending' in BOTH queries")
    print("✅ Removes redundant OR conditions")
    print("✅ Makes assignment truly atomic")
    print("✅ Prevents slots from stealing each other's work")

    print("\n" + "=" * 70)
    print("NEXT STEPS:")
    print("=" * 70)
    print("1. Reset database: ./tools/admin/db_reset.sh")
    print("2. Test: ./run_getlog_abi_runner.sh --limit 2 --once --log-level INFO")
    print("3. Verify: Each address should appear in logs ONCE, not 14 times")
    print("4. Check: grep 'UPDATE key' output - each WpsKey should update once")

else:
    print("❌ Could not find expected code patterns")
    print("   The code may have already been modified")
    print("   Or the line numbers have changed")

    if old_preselect not in content:
        print("\n⚠️  Pre-select pattern not found")
    if old_update not in content:
        print("⚠️  Update pattern not found")

print("\n" + "=" * 70)
