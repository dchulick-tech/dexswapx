# 📊 GETLOG_ABI_RUNNER - BASELINE ANALYSIS

**Analysis Date:** December 21, 2025  
**Status:** Not Tested - Zero Coverage  
**Complexity:** HIGH (4x larger than pool_runner)

---

## 📁 FILE STRUCTURE & SIZE

| Component | Lines | Size | Status |
|-----------|-------|------|--------|
| **Runner** | 633 | - | ❌ Untested |
| **Processor** | 2,238 | 102K | ❌ Untested |
| **Service** | 1,727 | 71K | ❌ Untested |
| **CRUD** | 2,630 | - | ❌ Untested |
| **TOTAL** | **7,228** | **173K** | **0% Coverage** |

**Comparison to pool_runner:**
- pool_runner: 173 lines (DONE ✅ 83.82% coverage)
- getlog_abi: **7,228 lines** (41.8x larger!)

---

## 🎯 WHAT THIS RUNNER DOES

**Primary Function:** Fetch and store blockchain transaction logs with contract ABIs

### Core Capabilities:

1. **Log Fetching**
   - Fetches transaction logs from Sonic blockchain
   - Supports multiple providers (NOWNodes, Alchemy, or BOTH)
   - Parallel worker-based processing
   - Adaptive block stepping (grows in empty regions)

2. **ABI Management**
   - Fetches contract ABIs from Etherscan
   - Stores ABIs in ContractABIs table
   - Maps event signatures in EventSignatureMap
   - Can run in --abi-only mode

3. **Session Management**
   - Tracks processing sessions in GetLogSessions
   - Manages workers in GetLogWorkers
   - Checkpoint-based recovery
   - Progress tracking per address

4. **Advanced Features**
   - Adaptive block step sizing (1K → 100K)
   - Empty block detection & skipping
   - Failure threshold monitoring
   - Parallel requests per worker
   - Configurable batch sizes

---

## 🗄️ DATABASE TABLES

| Table | Rows | Purpose | Status |
|-------|------|---------|--------|
| **GetLogSessions** | 0 | Track processing sessions | ✅ Ready |
| **GetLogWorkers** | 0 | Worker assignment & progress | ✅ Ready |
| **GetTxLogs** | 0 | Store transaction logs | ✅ Ready |
| **ContractABIs** | 0 | Store contract ABIs | ✅ Ready |
| **EventSignatureMap** | 0 | Event signature mappings | ✅ Ready |

**All tables are empty and ready for first run!**

---

## ⚙️ CONFIGURATION (ga_* prefix)

### Worker Management
```
ga_max_workers: 7              # Maximum parallel workers
ga_getlog_address_number: 7    # Number of addresses to process
ga_parallel_requests_per_worker: 2  # Requests per worker
```

### Block Processing
```
ga_block_step: 50000           # Default block step size
ga_min_block_step: 1000        # Minimum step (when errors occur)
ga_max_block_step: 100000      # Maximum step (in empty regions)
```

### Empty Block Detection
```
ga_empty_initial_probe: 200000  # Initial probe size for empty detection
ga_empty_growth_factor: 2       # Growth factor in empty regions
ga_empty_max_step: 500000       # Max step in empty regions
```

### Performance & Reliability
```
ga_max_retries: 3              # Retry attempts on failure
ga_failure_threshold: 0.7      # Failure rate threshold
ga_gather_timeout_sec: 60      # Timeout for parallel gathering
ga_checkpoint_interval_sec: 30 # Checkpoint frequency
```

### Data Handling
```
ga_insert_chunk_size: 8000     # Batch insert size
ga_insert_max_bytes: 16777216  # Max bytes per insert (16MB)
ga_provider_assign_max_rows: 50000  # Max rows per provider assignment
```

### Monitoring
```
ga_metrics_enabled: true       # Enable performance metrics
ga_metrics_retention_days: 7   # Metrics retention period
ga_adaptive_logging_enabled: true  # Adaptive logging
```

---

## 🏗️ ARCHITECTURE

### Flow Diagram
```
┌─────────────────────────────────────────────────────────────┐
│                  getlog_abi_runner.py                        │
│                   (633 lines - orchestrator)                 │
└────────────────────┬────────────────────────────────────────┘
                     │
         ┌───────────┴───────────┐
         │                       │
         ▼                       ▼
┌──────────────────┐    ┌──────────────────┐
│  GetLogAbiService│    │GetLogAbiProcessor│
│   (1,727 lines)  │◄───┤   (2,238 lines)  │
│                  │    │                  │
│ • NOWNodes API   │    │ • Session mgmt   │
│ • Alchemy API    │    │ • Worker coord   │
│ • Etherscan API  │    │ • Adaptive algo  │
│ • Rate limiting  │    │ • Progress track │
└──────────┬───────┘    └─────────┬────────┘
           │                      │
           └──────────┬───────────┘
                      ▼
           ┌──────────────────────┐
           │ GetLogAbiRunnerCrud  │
           │    (2,630 lines)     │
           │                      │
           │ • GetLogSessions     │
           │ • GetLogWorkers      │
           │ • GetTxLogs          │
           │ • ContractABIs       │
           │ • EventSignatureMap  │
           └──────────────────────┘
```

### Complexity Analysis

**High Complexity Factors:**
1. **Multi-provider coordination** (NN, AY, BOTH)
2. **Worker-based parallelism** (7 workers)
3. **Adaptive algorithms** (block step adjustment)
4. **Session/checkpoint management**
5. **Multiple data stores** (5 tables)
6. **ABI fetching & caching**
7. **Error handling & retries**

---

## 🎯 COMMAND LINE OPTIONS

### Execution Modes
```bash
--once              # Run one cycle and exit
--dry-run           # Show what would be processed
--provider NN|AY|BOTH  # Choose provider(s)
--skip-abi          # Skip ABI processing (faster startup)
--abi-only          # Only fetch ABIs and exit
```

### Processing Controls
```bash
--addresses ADDR1 ADDR2  # Specific addresses only
--from-block N           # Start block
--to-block N            # End block
--limit N               # Max addresses to process
--batch-size N          # Override batch size
```

### Diagnostics
```bash
--health-check      # Run health check
--diagnose          # Run diagnostic tests
--log-level DEBUG   # Set logging level
--log-to-db         # Write logs to database
```

---

## 📊 COMPARISON: pool_runner vs getlog_abi_runner

| Metric | pool_runner | getlog_abi_runner |
|--------|-------------|-------------------|
| **Lines of Code** | 173 | 7,228 (41.8x) |
| **Components** | 1 processor, 1 service | 1 processor, 1 service, 5 tables |
| **External APIs** | DexScreener, LCW | NOWNodes, Alchemy, Etherscan |
| **Parallelism** | Async (10 concurrent) | Workers (7) + parallel requests (2 each) |
| **Complexity** | ⭐⭐ Low | ⭐⭐⭐⭐⭐ Very High |
| **Test Coverage** | 83.82% ✅ | 0% ❌ |
| **Production Ready** | YES ✅ | NO ❌ |
| **Estimated Effort** | 1 day ✅ | 5-7 days ⏳ |

---

## 🚦 CURRENT STATUS

### ✅ What's Ready
- [x] All database tables exist and are empty
- [x] Configuration loaded (20+ ga_* keys)
- [x] Code files exist and compile
- [x] Architecture is well-structured

### ❌ What's Missing
- [ ] No test coverage (0%)
- [ ] Never been run/tested
- [ ] No run script (like run_pool_runner.sh)
- [ ] No logs directory
- [ ] No baseline performance data
- [ ] No documentation
- [ ] Unknown dependencies/issues

---

## 🎯 RECOMMENDED APPROACH

### Phase 1: Understanding & Setup (Day 1)
1. Create run script
2. Test basic execution (--diagnose, --health-check)
3. Identify missing dependencies
4. Document what it actually does

### Phase 2: Basic Testing (Day 2)
1. Test with --dry-run
2. Test with --abi-only
3. Test with single address
4. Verify database writes

### Phase 3: Production Testing (Day 3-4)
1. Test with small address set
2. Test provider switching (NN, AY, BOTH)
3. Test worker parallelism
4. Test session recovery
5. Measure performance

### Phase 4: Optimization (Day 5)
1. Tune block step sizes
2. Optimize worker count
3. Test adaptive algorithms
4. Benchmark different configs

### Phase 5: Productionization (Day 6-7)
1. Create test suite
2. Add monitoring/metrics
3. Create cron automation
4. Documentation
5. Error handling review

---

## ⚠️ RISK FACTORS

**HIGH RISK:**
- Never been executed
- Complex multi-provider logic
- Worker coordination complexity
- Adaptive algorithms untested
- 7,228 lines of untested code

**MEDIUM RISK:**
- API rate limits unknown
- Performance characteristics unknown
- Resource usage unknown
- Database load unknown

**MITIGATION:**
- Start with --dry-run
- Use --skip-abi initially
- Test single address first
- Monitor database size
- Start with 1 worker, scale up

---

## 💡 IMMEDIATE NEXT STEPS

1. **Create run script** (like run_pool_runner.sh)
2. **Test basic execution:**
   ```bash
   ./run_getlog_abi_runner.sh --diagnose
   ./run_getlog_abi_runner.sh --health-check
   ```
3. **Dry run test:**
   ```bash
   ./run_getlog_abi_runner.sh --dry-run --limit 1 --skip-abi --once
   ```
4. **First real run:**
   ```bash
   ./run_getlog_abi_runner.sh --addresses 0xADDRESS --skip-abi --once
   ```

---

## 📈 SUCCESS METRICS

**Baseline Targets:**
- First successful run: Any address processes without errors
- Performance: Unknown (need baseline)
- Coverage: Target 50% (vs pool_runner's 83.82%)
- Stability: Can process 10 addresses without crashes

**Production Targets:**
- Coverage: 70%+
- Performance: Process 100 addresses/hour
- Stability: 24-hour continuous operation
- Error rate: <5%

---

## 🎯 DECISION POINT

**Given the complexity (41.8x larger than pool_runner), we have two options:**

### Option A: Full Implementation (5-7 days)
Build it out like pool_runner with full testing, optimization, production deployment

### Option B: Basic Validation (1-2 days)
Get it running, verify it works, document it, move to simpler runners

**Recommendation:** Start with Option B - basic validation to prove it works, then decide if full implementation is needed now or later.

---

**BOTTOM LINE:** This is a sophisticated, production-grade blockchain indexer. Unlike pool_runner (which was straightforward), this requires careful, methodical testing and validation before production use.
