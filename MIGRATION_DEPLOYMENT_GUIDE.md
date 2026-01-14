# MIGRATION DEPLOYMENT GUIDE
## Three-Phase Performance Optimization

**Target:** Enable all 14 worker slots, add connection pooling, parallel processing
**Expected Speedup:** 70-140x total (14x × 5x × 1.3x)
**Time to Deploy:** Phase 1: 30 min, Phase 2: 1 hour, Phase 3: 2 hours

---

## PHASE 1: MULTI-SLOT FIX (CRITICAL - 30 minutes)

### **Files to Modify:**
1. `src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py`

### **Location:**
Find the `assign_exclusive_addresses_to_slot()` method (around line 30-80)

### **Changes Required:**

#### **Change 1: Pre-Select Query (Line ~45)**
```python
# FIND THIS:
pre_sql = f"""
    SELECT {cols}
    FROM WalletProcessingState
    WHERE WpsProvider = %s
      AND (WpsAssignedWorkerId IS NULL OR WpsSlotLeaseExpiry < NOW())
      AND WpsStatus != 'completed'
    ...
"""

# REPLACE WITH:
pre_sql = f"""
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
"""

# UPDATE execute_select call:
pre_rows = self.executor.execute_select(
    pre_sql, 
    (provider, worker_id, worker_id, slot_id, batch_size)  # Added 3 params!
)
```

#### **Change 2: Assignment Query (Line ~85)**
```python
# FIND THIS:
assign_sql = f"""
    UPDATE WalletProcessingState
    SET ...
    WHERE WpsKey IN ({...})
"""

# REPLACE WHERE clause with:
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
          (WpsAssignedWorkerId IS NULL)
          OR (WpsAssignedWorkerId != %s AND WpsSlotLeaseExpiry < NOW())
          OR (WpsAssignedWorkerId = %s AND WpsAssignedSlot != %s AND WpsSlotLeaseExpiry < NOW())
          OR (WpsSlotLeaseExpiry < NOW())
      )
"""

# UPDATE params:
params = [worker_id, slot_id] + keys + [worker_id, worker_id, slot_id]
```

#### **Change 3: Final Select Query (Line ~105)**
```python
# ADD WpsAssignedSlot filter:
final_sql = f"""
    SELECT {cols}
    FROM WalletProcessingState
    WHERE WpsAssignedWorkerId = %s
      AND WpsAssignedSlot = %s          # ADD THIS LINE!
      AND WpsProvider = %s
      AND WpsStatus = 'pending'
    ORDER BY WpsPriority DESC, WpsKey
    LIMIT %s
"""

final_rows = self.executor.execute_select(
    final_sql,
    (worker_id, slot_id, provider, batch_size)  # Added slot_id!
)
```

### **Testing Phase 1:**
```bash
clear
cd ~/Wing/Sonic/Dex

# Backup original
cp src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py \
   src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py.backup

# Apply changes (manually edit the file with changes above)

# Test with 2 addresses first
./tools/admin/db_reset.sh
./run_getlog_abi_runner.sh --limit 2 --once --log-level INFO 2>&1 | tee test_phase1.log

# Look for this in output:
grep "addresses assigned to" test_phase1.log

# EXPECTED:
# ✅ 20 addresses assigned to NN-00-0
# ✅ 20 addresses assigned to NN-00-1
# ✅ 20 addresses assigned to NN-01-0
# ... (all 14 slots getting addresses!)

# NOT:
# ❌ 0 addresses assigned to NN-00-1
# ❌ 0 addresses assigned to NN-01-0
```

### **Rollback if Needed:**
```bash
cp src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py.backup \
   src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py
```

---

## PHASE 2: CONNECTION POOLING (1 hour)

### **Files to Create/Modify:**
1. Create: `src/dexswapx/utils/connection_pool.py`
2. Modify: `src/dexswapx/services/getlog_abi_service.py`

### **Step 1: Create Connection Pool Module**
Copy the entire `MIGRATION_PHASE2_connection_pooling.py` content to:
```bash
src/dexswapx/utils/connection_pool.py
```

### **Step 2: Integrate into Service**
In `src/dexswapx/services/getlog_abi_service.py`:

```python
# ADD IMPORT:
from dexswapx.utils.connection_pool import NowNodesConnectionPool

# IN __init__():
def __init__(self, config):
    # ... existing code ...
    
    # ADD THIS:
    self.nn_pool = NowNodesConnectionPool(
        api_key=config.get('nn_api_key'),
        base_url='https://ftm-sonic.nownodes.io',
        pool_size=10
    )

# REPLACE fetch_logs calls:
# OLD:
async with aiohttp.ClientSession() as session:
    async with session.post(url, json=payload) as response:
        result = await response.json()

# NEW:
result = await self.nn_pool.call(
    method='eth_getLogs',
    params=[{
        'address': address,
        'fromBlock': hex(from_block),
        'toBlock': hex(to_block)
    }]
)

# ADD cleanup:
async def cleanup(self):
    """Call on shutdown"""
    await self.nn_pool.close()
```

### **Testing Phase 2:**
```bash
# Run with Phase 1 already applied
./run_getlog_abi_runner.sh --limit 5 --once --log-level INFO

# Monitor for:
# - No new connection overhead warnings
# - Faster API response times
# - Connection reuse in logs
```

---

## PHASE 3: PARALLEL WINDOWS (2 hours)

### **Files to Create/Modify:**
1. Create: `src/dexswapx/utils/parallel_processor.py`
2. Modify: `src/dexswapx/processors/getlog_abi_processor.py`

### **Step 1: Create Parallel Processor Module**
Copy the entire `MIGRATION_PHASE3_parallel_windows.py` content to:
```bash
src/dexswapx/utils/parallel_processor.py
```

### **Step 2: Integrate into Processor**
In `src/dexswapx/processors/getlog_abi_processor.py`:

```python
# ADD IMPORT (top of file):
from dexswapx.utils.parallel_processor import ParallelWindowProcessor

# IN _process_assigned_address_enhanced() method (around line 946):
# REPLACE the while loop with:

async def _process_assigned_address_enhanced(
    self,
    worker_id: str,
    slot_id: int,
    assignment: Dict[str, Any],
) -> bool:
    # ... existing setup code ...
    
    # Fast-forward (already exists from our previous fix)
    try:
        fast_forward_block = await self._apply_fast_forward_optimization(
            address=address,
            start_block=next_block,
            end_block=end_block
        )
        if fast_forward_block > next_block:
            self.logger.info(f"⚡ Fast-forward: {next_block:,} → {fast_forward_block:,}")
            next_block = fast_forward_block
            last_processed = fast_forward_block - 1
    except Exception as e:
        self.logger.debug(f"Fast-forward optimization failed: {e}")
    
    # NEW: Parallel processing
    parallel_processor = ParallelWindowProcessor(
        service=self.service,
        crud=self.crud,
        provider=self.provider,
        max_concurrent=5
    )
    parallel_processor.logger = self.logger
    
    stats = await parallel_processor.process_address_parallel(
        wps_key=wps_key,
        address=address,
        start_block=next_block,
        end_block=end_block,
        window_size=step
    )
    
    self.logger.info(
        f"✅ Completed {address}: "
        f"{stats['logs']} logs, "
        f"{stats['api_calls']} API calls, "
        f"{stats['windows']} windows"
    )
    
    # Mark complete
    self.crud.complete_worker_slot_assignment(worker_id, slot_id, wps_key)
    self.crud.update_wps_completed(wps_key)
    
    return True
```

### **Testing Phase 3:**
```bash
# Run with Phases 1+2 already applied
./run_getlog_abi_runner.sh --limit 3 --once --log-level INFO 2>&1 | tee test_phase3.log

# Monitor for:
grep "windows concurrently" test_phase3.log
# Should see processing 5 windows at once

# Check completion time:
# Before: ~1 hour per address
# After: ~12 minutes per address
```

---

## COMPLETE DEPLOYMENT CHECKLIST

### **Pre-Deployment:**
- [ ] Backup all modified files
- [ ] Git commit current state
- [ ] Database backup: `mysqldump DexSwapx > backup_$(date +%Y%m%d).sql`
- [ ] Test database: `./tools/admin/db_reset.sh`

### **Phase 1 Deployment:**
- [ ] Modify `getlog_abi_runner_crud.py` (3 changes)
- [ ] Test with `--limit 2`
- [ ] Verify all 14 slots active
- [ ] Run full job or rollback

### **Phase 2 Deployment:**
- [ ] Create `connection_pool.py`
- [ ] Modify `getlog_abi_service.py`
- [ ] Test with `--limit 5`
- [ ] Verify connection reuse
- [ ] Monitor for errors

### **Phase 3 Deployment:**
- [ ] Create `parallel_processor.py`
- [ ] Modify `getlog_abi_processor.py`
- [ ] Test with `--limit 3`
- [ ] Verify parallel execution
- [ ] Monitor completion time

### **Post-Deployment:**
- [ ] Run complete job: `./run_getlog_abi_runner.sh --once`
- [ ] Monitor progress: `watch -n 30 'mysql -u root -p123 DexSwapx -e "SELECT WpsStatus, COUNT(*) FROM WalletProcessingState GROUP BY WpsStatus"'`
- [ ] Verify all 116 addresses complete
- [ ] Check GetTxLogs count
- [ ] Git commit successful changes

---

## PERFORMANCE EXPECTATIONS

### **Current (Single Slot):**
- 1 of 14 slots working
- Sequential windows
- New connection per call
- **Est. time: 5-7 days for 116 addresses**

### **After Phase 1 (Multi-Slot):**
- 14 of 14 slots working
- Sequential windows
- New connection per call
- **Est. time: 8-12 hours for 116 addresses** (14x faster)

### **After Phase 2 (+ Connection Pool):**
- 14 of 14 slots working
- Sequential windows
- Reused connections
- **Est. time: 6-9 hours for 116 addresses** (18x faster)

### **After Phase 3 (+ Parallel Windows):**
- 14 of 14 slots working
- 5 concurrent windows per slot
- Reused connections
- **Est. time: 1-2 hours for 116 addresses** (70-140x faster)

---

## TROUBLESHOOTING

### **Phase 1 Issues:**

**Problem:** Still seeing "0 addresses assigned"
**Solution:** 
- Check SQL syntax in all 3 query changes
- Verify parameter counts match placeholders
- Check logs for SQL errors

**Problem:** Addresses claimed by multiple slots
**Solution:**
- Verify WpsAssignedSlot filter in final_sql
- Check that slot_id is passed correctly

### **Phase 2 Issues:**

**Problem:** Connection pool errors
**Solution:**
- Check aiohttp is installed: `pip install aiohttp --break-system-packages`
- Verify API key is correct
- Reduce pool_size from 10 to 5

**Problem:** Slower than before
**Solution:**
- Check network latency
- Verify connections are being reused (check stats)
- May need to adjust keepalive_timeout

### **Phase 3 Issues:**

**Problem:** Out-of-order database updates
**Solution:**
- Verify results are sorted by index before applying
- Check sequential progress updates

**Problem:** Too many concurrent requests
**Solution:**
- Reduce max_concurrent from 5 to 3
- Check NowNodes rate limits
- Add delay between batches

---

## ROLLBACK PROCEDURES

### **Full Rollback:**
```bash
cd ~/Wing/Sonic/Dex
git checkout src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py
git checkout src/dexswapx/processors/getlog_abi_processor.py
git checkout src/dexswapx/services/getlog_abi_service.py
rm src/dexswapx/utils/connection_pool.py
rm src/dexswapx/utils/parallel_processor.py
```

### **Partial Rollback:**
Phase 3 only: Remove parallel_processor.py import and revert processor changes
Phase 2 only: Remove connection_pool.py import and revert service changes
Phase 1 only: Restore getlog_abi_runner_crud.py from backup

---

## SUCCESS METRICS

### **After Phase 1:**
✅ Log line: "addresses assigned to NN-XX-X" shows >0 for all 14 slots
✅ Database: 14 distinct WpsAssignedWorkerId values with different slots
✅ Processing: All slots actively fetching logs

### **After Phase 2:**
✅ Log line: "Connection pool stats" shows requests > 100
✅ Performance: Average request time < 3 seconds
✅ Errors: Error rate < 5%

### **After Phase 3:**
✅ Log line: "Processing 5 windows concurrently"
✅ Performance: Address completion time < 15 minutes
✅ Completion: All 116 addresses done in < 3 hours

---

**Ready to deploy? Start with Phase 1 and test thoroughly before proceeding!**
