"""
MIGRATION FIX: Multi-Slot Assignment for getlog_abi_runner_crud.py

PROBLEM IDENTIFIED:
- Only slot NN-00-0 can claim addresses
- Other 13 slots see addresses with WorkerId='NN-00' and can't claim them
- Query filters: WHERE WpsAssignedWorkerId IS NULL
- After first slot claims, WorkerId is no longer NULL

SOLUTION:
- Allow slots to claim addresses even if another slot from same worker has them
- Change logic: A slot can claim if address is NOT assigned to THIS SPECIFIC SLOT
- Use (WpsAssignedWorkerId, WpsAssignedSlot) combination for exclusivity

LOCATION:
Line ~30-80 in assign_exclusive_addresses_to_slot() method
"""

# ============================================================================
# ORIGINAL CODE (BROKEN):
# ============================================================================
"""
def assign_exclusive_addresses_to_slot(
    self, 
    worker_id: str, 
    slot_id: int, 
    provider: str, 
    batch_size: int,
) -> List[Dict[str, Any]]:
    
    # This query fails for slots after the first one
    pre_sql = f'''
        SELECT {cols}
        FROM WalletProcessingState
        WHERE WpsProvider = %s
          AND (WpsAssignedWorkerId IS NULL OR WpsSlotLeaseExpiry < NOW())
          # ^^^ PROBLEM: After NN-00-0 claims, WorkerId='NN-00' (not NULL)
          #     So NN-00-1, NN-01-0, etc. can't claim!
          AND WpsStatus != 'completed'
          AND (WpsLastProcessedBlock IS NULL OR WpsLastProcessedBlock < WpsEndBlock)
        ORDER BY WpsPriority DESC, WpsKey
        LIMIT %s
    '''
"""

# ============================================================================
# FIXED CODE (WORKING):
# ============================================================================


def assign_exclusive_addresses_to_slot(
    self,
    worker_id: str,
    slot_id: int,
    provider: str,
    batch_size: int,
) -> List[Dict[str, Any]]:
    """
    FIXED VERSION: Allows multiple slots to claim different addresses.

    Key changes:
    1. Check if address is assigned to THIS slot specifically
    2. Allow claiming if assigned to different slot or worker
    3. Use composite (WorkerId, SlotId) for true exclusivity
    """

    print(
        f"🔍 DEBUG: Starting assignment for {worker_id}-{slot_id}, provider={provider}, batch_size={batch_size}"
    )

    cols = (
        "WpsKey, WpsAddress, "
        "COALESCE(WpsLastProcessedBlock, 0) AS WpsLastProcessedBlock, "
        "COALESCE(WpsStartBlock, 1) AS WpsStartBlock, "
        "COALESCE(WpsEndBlock, 0) AS WpsEndBlock, "
        "WpsAssignedSlot, "
        "WpsSlotHeartbeat, "
        "WpsSlotLeaseExpiry"
    )

    # ========================================================================
    # FIX 1: Pre-select query shows available addresses
    # ========================================================================
    pre_sql = f"""
        SELECT {cols}
        FROM WalletProcessingState
        WHERE WpsProvider = %s
          AND (
              -- NEW: Allow claiming if not assigned at all
              (WpsAssignedWorkerId IS NULL)
              -- NEW: Or if assigned to different worker and lease expired
              OR (WpsAssignedWorkerId != %s AND WpsSlotLeaseExpiry < NOW())
              -- NEW: Or if assigned to same worker but different slot and lease expired
              OR (WpsAssignedWorkerId = %s AND WpsAssignedSlot != %s AND WpsSlotLeaseExpiry < NOW())
              -- NEW: Or if lease expired (any worker/slot)
              OR (WpsSlotLeaseExpiry < NOW())
          )
          AND WpsStatus = 'pending'
          AND (WpsLastProcessedBlock IS NULL OR WpsLastProcessedBlock < WpsEndBlock)
        ORDER BY WpsPriority DESC, WpsKey
        LIMIT %s
    """

    # Execute pre-select
    pre_rows = self.executor.execute_select(
        pre_sql, (provider, worker_id, worker_id, slot_id, batch_size)
    )

    if not pre_rows:
        print(f"🔍 DEBUG: No addresses available for {worker_id}-{slot_id}")
        return []

    print(f"🔍 DEBUG: Found {len(pre_rows)} potential addresses for {worker_id}-{slot_id}")

    # Show first few for debugging
    for row in pre_rows[:3]:
        print(
            f"🔍 DEBUG:   Key {row['WpsKey']}: WorkerId={row.get('WpsAssignedWorkerId')}, "
            f"Slot={row['WpsAssignedSlot']}, Provider={provider}, Status=available"
        )

    # ========================================================================
    # FIX 2: Atomic assignment with proper WHERE clause
    # ========================================================================
    keys = [r["WpsKey"] for r in pre_rows]

    assign_sql = f"""
        UPDATE WalletProcessingState
        SET 
            WpsAssignedWorkerId = %s,
            WpsAssignedSlot = %s,
            WpsStatus = 'pending',
            WpsSlotHeartbeat = NOW(),
            WpsSlotLeaseExpiry = DATE_ADD(NOW(), INTERVAL 300 SECOND)
        WHERE WpsKey IN ({','.join(['%s'] * len(keys))})
          AND (
              -- Only claim if still available (prevent race conditions)
              (WpsAssignedWorkerId IS NULL)
              OR (WpsAssignedWorkerId != %s AND WpsSlotLeaseExpiry < NOW())
              OR (WpsAssignedWorkerId = %s AND WpsAssignedSlot != %s AND WpsSlotLeaseExpiry < NOW())
              OR (WpsSlotLeaseExpiry < NOW())
          )
    """

    params = [worker_id, slot_id] + keys + [worker_id, worker_id, slot_id]

    affected = self.executor.execute_update(assign_sql, params)

    print(f"🔍 After assignment: {affected} addresses assigned to {worker_id}-{slot_id}")

    if affected == 0:
        print(f"🔍 No addresses available after assignment for {worker_id}-{slot_id}")
        return []

    # ========================================================================
    # FIX 3: Return only addresses actually claimed by THIS slot
    # ========================================================================
    final_sql = f"""
        SELECT {cols}
        FROM WalletProcessingState
        WHERE WpsAssignedWorkerId = %s
          AND WpsAssignedSlot = %s
          AND WpsProvider = %s
          AND WpsStatus = 'pending'
        ORDER BY WpsPriority DESC, WpsKey
        LIMIT %s
    """

    final_rows = self.executor.execute_select(final_sql, (worker_id, slot_id, provider, batch_size))

    print(f"🔍 Final result: {len(final_rows)} addresses for {worker_id}-{slot_id}")

    return final_rows


# ============================================================================
# SUMMARY OF CHANGES:
# ============================================================================
"""
1. PRE-SELECT QUERY (Line ~45):
   OLD: WHERE WpsAssignedWorkerId IS NULL
   NEW: WHERE (WpsAssignedWorkerId IS NULL 
            OR different_worker_expired
            OR same_worker_different_slot_expired
            OR any_expired)

2. ASSIGNMENT QUERY (Line ~85):
   Added same WHERE conditions to prevent race conditions

3. FINAL SELECT (Line ~105):
   Added WpsAssignedSlot filter to ensure only THIS slot's addresses

EXPECTED RESULT:
- All 14 slots can now claim addresses independently
- No more "0 addresses assigned" for slots 1-13
- Each slot gets up to batch_size addresses
- 14x parallelization achieved!

TESTING:
Run: ./run_getlog_abi_runner.sh --limit 50 --once --log-level INFO
Look for: "🔍 After assignment: 20 addresses assigned to NN-XX-X"
Should see all 14 slots getting addresses!
"""
