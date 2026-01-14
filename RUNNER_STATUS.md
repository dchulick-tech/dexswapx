# DexSwapX Runners - Status & Implementation Guide

## RUNNER INVENTORY

### ✅ Completed & Tested
1. **pool_runner** - Token pool data collection
   - Status: PRODUCTION READY
   - Performance: 1.77x optimized (10x concurrency)
   - Features: Metrics, alarms, progress tracking
   - Test Coverage: 0% (needs test suite)

### 🔄 Existing But Not Verified
2. **find_wallet** - Wallet discovery
   - Status: EXISTS (untested)
   - Location: src/runners/find_wallet.py (?)
   - Purpose: Discover wallet addresses

3. **find_logs** - Event log finder
   - Status: EXISTS (untested)
   - Location: src/runners/find_logs.py (?)
   - Purpose: Find blockchain event logs

4. **getlog_abi** - ABI log retrieval
   - Status: EXISTS (untested)
   - Location: src/runners/getlog_abi.py (?)
   - Purpose: Get contract ABIs and logs

### ❌ Missing - Need Implementation
5. **pool_tx_runner** - Pool transaction processor
   - Status: NOT IMPLEMENTED
   - Priority: HIGH
   - Purpose: Process pool transactions
   - Dependencies: pool_runner data

6. **harvest_wallet_impl** - Wallet harvesting
   - Status: NOT IMPLEMENTED  
   - Priority: MEDIUM
   - Purpose: Harvest wallet data

7. **find_logs_impl** - Log implementation
   - Status: NOT IMPLEMENTED
   - Priority: MEDIUM
   - Purpose: Implement log finding logic

---

## RECOMMENDED IMPLEMENTATION ORDER

### Priority 1: Verify Existing Runners (1 week)
Before building new runners, let's verify the existing ones work:

1. **Audit existing runners**
   ```bash
   cd ~/Wing/Sonic/Dex
   find src/runners -name "*.py" -type f
   ls -la src/runners/
   ```

2. **Test each runner**
   - find_wallet
   - find_logs  
   - getlog_abi

3. **Document their purpose and usage**

### Priority 2: Build pool_runner Test Suite (1 week)
Since pool_runner is production-ready:
- Create comprehensive test suite
- Achieve 80% coverage
- Document testing patterns
- Use as template for other runners

### Priority 3: Implement pool_tx_runner (2 weeks)
Most important missing piece:
- Processes transactions for pools
- Tracks volume, fees, swaps
- Critical for analytics

### Priority 4: Implement Missing Runners (2 weeks)
- harvest_wallet_impl
- find_logs_impl

---

## WHICH RUNNER DO YOU WANT FIRST?

### Option A: **Verify Existing Runners** ⭐ RECOMMENDED
- Quickest to value
- Understand what we already have
- May find they're already working

**Next Steps:**
```bash
# 1. List all runners
cd ~/Wing/Sonic/Dex
ls -la src/runners/

# 2. Check their structure
for file in src/runners/*.py; do
    echo "=== $file ==="
    head -50 "$file"
done

# 3. Test one manually
python3 src/runners/find_wallet.py --help
```

### Option B: **Build pool_runner Test Suite**
- Establishes testing patterns
- Ensures production quality
- Template for other runners

### Option C: **Implement pool_tx_runner**
- High value for analytics
- Depends on pool_runner (which is ready)
- Can run alongside pool_runner

### Option D: **Implement Missing Runners**
- harvest_wallet_impl
- find_logs_impl

---

## QUESTIONS TO ANSWER

1. **Which runner is most important for your use case?**
   - Pool transactions?
   - Wallet discovery?
   - Event logs?

2. **Do the existing runners (find_wallet, find_logs, getlog_abi) actually exist?**
   ```bash
   ls -la ~/Wing/Sonic/Dex/src/runners/
   ```

3. **What's the priority order?**
   - Testing first (safe approach)?
   - New features first (faster value)?
   - Mix of both?

---

## MY RECOMMENDATION

**Phase 1: Audit (1 day)**
```bash
# Verify what runners exist
cd ~/Wing/Sonic/Dex
ls -la src/runners/
find src -name "*runner*.py" | head -20

# Check USB backup
ls -la /Volumes/SAMDATA/CALLIDUS/DEFI_DEV/projects/dexswapx_source/src/runners/
```

**Phase 2: Test Suite (1 week)**
- Build comprehensive test suite for pool_runner
- This is your production runner, needs testing
- Creates pattern for all future runners
- Achieves 80%+ coverage

**Phase 3: Next Runner (depends on audit results)**
- If existing runners work → test them
- If pool_tx_runner is needed → build it
- If missing features needed → implement them

---

## DELIVERABLES FOR TEST SUITE

If you choose test suite first, I'll create:

1. **Complete pytest setup**
   - Directory structure
   - conftest.py
   - pytest.ini
   - CI/CD config

2. **Unit tests** (70% of suite)
   - test_pool_runner.py
   - test_token_processor.py
   - test_pool_runner_crud.py
   - test_token_service.py
   - test_pool_service.py
   - test_api_wrapper.py

3. **Integration tests** (25% of suite)
   - test_token_to_pool_flow.py
   - test_parallel_processing.py
   - test_error_handling.py

4. **Database tests**
   - test_triggers.py
   - test_stored_procedures.py
   - test_runner_progress.py

5. **E2E tests** (5% of suite)
   - test_full_run.py
   - test_cron_execution.py

6. **Performance benchmarks**
   - test_throughput.py
   - test_concurrency.py

---

## WHAT'S YOUR CHOICE?

Tell me:
1. **Which runner to work on?** (or audit first?)
2. **Test suite priority?** (before or after next runner?)
3. **Timeline preference?** (thorough vs fast?)

Then I'll create the implementation plan!
