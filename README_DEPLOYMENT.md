# DEXSWAPX PERFORMANCE MIGRATION
## Automated Deployment Scripts

**Goal:** Unlock 70-140x faster processing for getlog_abi_runner

**Current:** 5-7 days to process 116 addresses (single slot, sequential)
**After Migration:** 1-2 hours to process 116 addresses (14 slots, parallel)

---

## 📦 FILES PROVIDED

### **Deployment Scripts:**
1. `deploy_phase1_multi_slot.sh` - Enable all 14 worker slots (14x speedup) ⭐
2. `deploy_phase2_connection_pool.sh` - Add HTTP connection pooling (+30%)
3. `deploy_phase3_parallel_windows.sh` - Parallel window processing (5x per address)
4. `deploy_all_phases.sh` - Master script to deploy all phases
5. `rollback_all_phases.sh` - Undo all changes safely

### **Documentation:**
6. `MIGRATION_DEPLOYMENT_GUIDE.md` - Detailed guide with troubleshooting
7. `GAP_ANALYSIS_PART1_INVENTORY.md` - Code analysis (47 functions)
8. `GAP_ANALYSIS_PART2_OPTIMIZATIONS.md` - Optimization opportunities

---

## 🚀 QUICK START

### **Option 1: Just Phase 1 (Recommended First)**
```bash
cd ~/Wing/Sonic/Dex
chmod +x deploy_phase1_multi_slot.sh
./deploy_phase1_multi_slot.sh
```

**Result:** 14x faster (5-7 days → 8-12 hours)
**Time:** 30 minutes
**Risk:** Low

---

### **Option 2: All Phases (Maximum Performance)**
```bash
cd ~/Wing/Sonic/Dex
chmod +x deploy_all_phases.sh
./deploy_all_phases.sh
```

**Result:** 70-140x faster (5-7 days → 1-2 hours)
**Time:** 30 min - 3 hours
**Risk:** Medium (test thoroughly!)

---

## 📋 PHASE BREAKDOWN

### **Phase 1: Multi-Slot Assignment** ⭐ CRITICAL
**What it does:** Fixes the bug preventing slots 1-13 from claiming addresses
**Impact:** 14x faster (all 14 slots can work in parallel)
**Files modified:** `getlog_abi_runner_crud.py`
**Deployment time:** 30 minutes
**Reversible:** Yes (automatic backup)

**Changes:**
- 3 SQL queries updated
- Worker/slot assignment logic fixed
- No new dependencies

---

### **Phase 2: Connection Pooling**
**What it does:** Reuses HTTP connections instead of creating new ones
**Impact:** +20-30% faster API calls
**Files created:** `src/dexswapx/utils/connection_pool.py`
**Files modified:** `getlog_abi_service.py`
**Deployment time:** 1 hour
**Reversible:** Yes (automatic backup)

**Changes:**
- Adds aiohttp connection pooling
- Persistent TCP connections
- Automatic retry logic

---

### **Phase 3: Parallel Windows**
**What it does:** Processes 5 block windows concurrently per address
**Impact:** 5x faster per address
**Files created:** `src/dexswapx/utils/parallel_processor.py`
**Files modified:** `getlog_abi_processor.py`
**Deployment time:** 2 hours
**Reversible:** Yes (automatic backup)

**Changes:**
- Concurrent window processing
- Maintains ordered progress updates
- Graceful error handling

---

## 🧪 TESTING PROCEDURE

### **After Each Phase:**

1. **Reset database:**
```bash
./tools/admin/db_reset.sh
```

2. **Small test run:**
```bash
./run_getlog_abi_runner.sh --limit 3 --once --log-level INFO 2>&1 | tee test_output.log
```

3. **Verify success:**

**Phase 1 - Look for:**
```
✅ 20 addresses assigned to NN-00-0
✅ 20 addresses assigned to NN-00-1
✅ 20 addresses assigned to NN-01-0
... (all 14 slots active)
```

**Phase 2 - Look for:**
```
✅ NowNodes connection pool initialized
Connection pool stats: requests=50, avg_time=2.1s
```

**Phase 3 - Look for:**
```
🔄 Processing 5 windows concurrently
✅ Completed 0x1234...: 5000 logs, 100 API calls, 20 windows
```

4. **Monitor progress:**
```bash
watch -n 30 'mysql -u root -p123 DexSwapx -e "SELECT WpsStatus, COUNT(*) FROM WalletProcessingState GROUP BY WpsStatus"'
```

---

## ⚠️ TROUBLESHOOTING

### **Phase 1 Issues:**

**Problem:** Still see "0 addresses assigned to NN-XX-1"
**Solution:** 
- Check the deployment log for errors
- Verify SQL syntax is correct
- Run: `python3 -m py_compile src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py`

**Problem:** "Syntax error in SQL"
**Solution:**
- Rollback: `./rollback_all_phases.sh`
- Check Python version: `python3 --version` (need 3.8+)
- Re-run deployment

---

### **Phase 2 Issues:**

**Problem:** "ModuleNotFoundError: No module named 'aiohttp'"
**Solution:**
```bash
pip install aiohttp --break-system-packages
```

**Problem:** Connection errors or timeouts
**Solution:**
- Verify API key: `mysql -u root -p123 DexSwapx -e "SELECT ScConfigValue FROM SystemConfig WHERE ScConfigKey='nn_api_key'"`
- Check network: `curl -I https://ftm-sonic.nownodes.io`
- Reduce pool size in connection_pool.py (10 → 5)

---

### **Phase 3 Issues:**

**Problem:** Out-of-order progress updates
**Solution:**
- Results are sorted before applying (check logs)
- May need manual integration (see Phase 3 notes)

**Problem:** Too many concurrent requests causing errors
**Solution:**
- Reduce `max_concurrent` from 5 to 3
- Add delay between window batches

---

## 🔄 ROLLBACK PROCEDURE

### **Quick Rollback:**
```bash
./rollback_all_phases.sh
```

This will:
- Restore all backed-up files
- Remove new utility modules
- Return system to pre-migration state

### **Manual Rollback:**

**Phase 1:**
```bash
cp src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py.backup_phase1_* \
   src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py
```

**Phase 2:**
```bash
cp src/dexswapx/services/getlog_abi_service.py.backup_phase2_* \
   src/dexswapx/services/getlog_abi_service.py
rm src/dexswapx/utils/connection_pool.py
```

**Phase 3:**
```bash
cp src/dexswapx/processors/getlog_abi_processor.py.backup_phase3_* \
   src/dexswapx/processors/getlog_abi_processor.py
rm src/dexswapx/utils/parallel_processor.py
```

---

## 📊 EXPECTED PERFORMANCE

### **Baseline (Current):**
- 1 worker slot active
- Sequential window processing
- New HTTP connection per request
- **Time:** 5-7 days for 116 addresses

### **After Phase 1:**
- 14 worker slots active ✅
- Sequential window processing
- New HTTP connection per request
- **Time:** 8-12 hours for 116 addresses (14x faster)

### **After Phase 1+2:**
- 14 worker slots active ✅
- Sequential window processing
- Connection pooling ✅
- **Time:** 6-9 hours for 116 addresses (18x faster)

### **After All Phases:**
- 14 worker slots active ✅
- 5 concurrent windows per slot ✅
- Connection pooling ✅
- **Time:** 1-2 hours for 116 addresses (70-140x faster)

---

## ✅ DEPLOYMENT CHECKLIST

### **Pre-Deployment:**
- [ ] Read this README completely
- [ ] Backup database: `mysqldump DexSwapx > backup.sql`
- [ ] Git commit current state
- [ ] Verify current system working: `./run_getlog_abi_runner.sh --limit 1 --once`

### **Phase 1 Deployment:**
- [ ] Run `./deploy_phase1_multi_slot.sh`
- [ ] Check for "✅ All patches applied successfully!"
- [ ] Test with `--limit 2`
- [ ] Verify all 14 slots active in logs
- [ ] Decision: Proceed or rollback?

### **Phase 2 Deployment:**
- [ ] Run `./deploy_phase2_connection_pool.sh`
- [ ] Check for "✅ NowNodes connection pool initialized"
- [ ] Test with `--limit 3`
- [ ] Monitor connection reuse in logs
- [ ] Decision: Proceed or rollback?

### **Phase 3 Deployment:**
- [ ] Run `./deploy_phase3_parallel_windows.sh`
- [ ] Review manual integration notes
- [ ] Test with `--limit 3`
- [ ] Verify parallel execution
- [ ] Decision: Keep or rollback?

### **Production:**
- [ ] Run full job: `./run_getlog_abi_runner.sh --once`
- [ ] Monitor progress regularly
- [ ] Verify completion of all 116 addresses
- [ ] Check data integrity: `SELECT COUNT(*) FROM GetTxLogs`

---

## 🆘 SUPPORT

If you encounter issues:

1. **Check logs:** `tail -f logs/getlog_*.log`
2. **Test syntax:** `python3 -m py_compile [modified_file]`
3. **Rollback:** `./rollback_all_phases.sh`
4. **Database check:** `mysql -u root -p123 DexSwapx`

---

## 📈 SUCCESS METRICS

### **Phase 1 Success:**
✅ All 14 worker slots showing "addresses assigned"
✅ Database shows 14 distinct WpsAssignedWorkerId values
✅ Processing completing 10-14x faster

### **Phase 2 Success:**
✅ "Connection pool initialized" in logs
✅ Average request time < 3 seconds
✅ Error rate < 5%

### **Phase 3 Success:**
✅ "Processing X windows concurrently" in logs
✅ Address completion < 15 minutes each
✅ All 116 addresses done in < 3 hours

---

**Ready to deploy? Start with Phase 1!**

```bash
chmod +x deploy_phase1_multi_slot.sh
./deploy_phase1_multi_slot.sh
```
