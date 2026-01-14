# 🎯 GETLOG_ABI_RUNNER - IMPLEMENTATION PLAN

**Goal:** Get getlog_abi_runner validated and running (basic validation approach)

**Timeline:** 2-3 hours for basic validation

---

## 🚀 PHASE 1: SETUP & VALIDATION (30 minutes)

### Step 1.1: Install Run Script
```bash
cd ~/Wing/Sonic/Dex
chmod +x run_getlog_abi_runner.sh

# Test basic execution
./run_getlog_abi_runner.sh
```

**Expected:** Show usage/help

---

### Step 1.2: Diagnostic Test
```bash
./run_getlog_abi_runner.sh --diagnose
```

**Expected:** 
- ✅ Configuration loads
- ✅ Database connects
- ✅ All imports work
- ❌ Might show missing dependencies

**If errors occur:**
- Install missing Python packages
- Check API keys in SystemConfig
- Verify database tables exist

---

### Step 1.3: Health Check
```bash
./run_getlog_abi_runner.sh --health-check
```

**Expected:**
- ✅ Config manager: OK
- ✅ Database manager: OK
- ✅ NOWNodes URL: Set
- ✅ NOWNodes API Key: Set (or NOT SET)

---

## 📊 PHASE 2: DRY RUN TESTING (30 minutes)

### Step 2.1: Basic Dry Run
```bash
./run_getlog_abi_runner.sh --dry-run --limit 1 --skip-abi --once
```

**Purpose:** See what WOULD be processed without making changes

**Expected:**
- Shows which address would be processed
- Shows block range
- Shows worker assignment
- NO database writes

**Check output for:**
- Which addresses selected?
- Which provider used?
- What block range?
- Any errors?

---

### Step 2.2: Provider Test
```bash
# Test NOWNodes
./run_getlog_abi_runner.sh --dry-run --provider NN --limit 1 --skip-abi --once

# Test Alchemy
./run_getlog_abi_runner.sh --dry-run --provider AY --limit 1 --skip-abi --once

# Test BOTH
./run_getlog_abi_runner.sh --dry-run --provider BOTH --limit 1 --skip-abi --once
```

**Purpose:** Verify all provider modes work

---

## 🔬 PHASE 3: FIRST REAL RUN (45 minutes)

### Step 3.1: Single Address Test
```bash
# Use a known contract address from your Tokens table
mysql -u root -p DexSwapx -e "SELECT TkAddress, TkSymbol FROM Tokens LIMIT 1;"

# Run with that address
./run_getlog_abi_runner.sh \
    --addresses 0xYOUR_ADDRESS_HERE \
    --skip-abi \
    --once \
    --log-level DEBUG
```

**Expected:**
- Session created in GetLogSessions
- Worker created in GetLogWorkers
- Logs stored in GetTxLogs
- No errors

**Verify in database:**
```sql
SELECT * FROM GetLogSessions ORDER BY GlsKey DESC LIMIT 1;
SELECT * FROM GetLogWorkers ORDER BY GlwKey DESC LIMIT 5;
SELECT COUNT(*) FROM GetTxLogs;
```

---

### Step 3.2: Check Results
```bash
# Check logs
tail -100 logs/getlog_abi_runner/getlog_abi_runner_*.log

# Check database
mysql -u root -p DexSwapx -e "
SELECT 
    'GetLogSessions' AS TableName, COUNT(*) AS Rows FROM GetLogSessions
UNION ALL
SELECT 'GetLogWorkers', COUNT(*) FROM GetLogWorkers
UNION ALL
SELECT 'GetTxLogs', COUNT(*) FROM GetTxLogs
UNION ALL
SELECT 'ContractABIs', COUNT(*) FROM ContractABIs;"
```

**Success Criteria:**
- ✅ Exit code 0
- ✅ At least 1 session created
- ✅ At least 1 worker created
- ✅ Some logs fetched (GetTxLogs > 0)

---

## 🧪 PHASE 4: ABI TESTING (30 minutes)

### Step 4.1: ABI-Only Mode
```bash
./run_getlog_abi_runner.sh --abi-only --limit 3
```

**Purpose:** Test contract ABI fetching from Etherscan

**Expected:**
- Fetches ABIs for first 3 contracts
- Stores in ContractABIs table
- Parses event signatures
- Stores in EventSignatureMap

**Verify:**
```sql
SELECT COUNT(*) FROM ContractABIs;
SELECT COUNT(*) FROM EventSignatureMap;
SELECT * FROM ContractABIs LIMIT 3;
```

---

### Step 4.2: Full Run (with ABI)
```bash
./run_getlog_abi_runner.sh \
    --addresses 0xYOUR_ADDRESS \
    --once \
    --log-level INFO
```

**Expected:**
- Fetches logs
- Fetches ABI
- Maps events
- All tables populated

---

## 📈 PHASE 5: PERFORMANCE BASELINE (30 minutes)

### Step 5.1: Measure Single Address
```bash
time ./run_getlog_abi_runner.sh \
    --addresses 0xYOUR_ADDRESS \
    --skip-abi \
    --once

# Record:
# - Processing time
# - Number of logs fetched
# - Database size
# - Memory usage
```

---

### Step 5.2: Measure Small Batch
```bash
time ./run_getlog_abi_runner.sh \
    --limit 5 \
    --skip-abi \
    --once

# Record same metrics for 5 addresses
```

---

### Step 5.3: Document Baseline
```bash
mysql -u root -p DexSwapx -e "
SELECT 
    COUNT(*) AS TotalLogs,
    COUNT(DISTINCT GtlAddress) AS UniqueAddresses,
    MIN(GtlBlockNumber) AS MinBlock,
    MAX(GtlBlockNumber) AS MaxBlock,
    COUNT(*) / (MAX(GtlBlockNumber) - MIN(GtlBlockNumber) + 1) AS LogsPerBlock
FROM GetTxLogs;"
```

---

## ✅ SUCCESS CHECKLIST

After completing all phases, you should have:

- [x] **Run script works** (`./run_getlog_abi_runner.sh`)
- [x] **Diagnostic passes** (all components healthy)
- [x] **Dry run works** (shows what would be processed)
- [x] **Single address processes** (GetTxLogs populated)
- [x] **ABIs fetch** (ContractABIs populated)
- [x] **Performance baseline** (know how fast it runs)
- [x] **Logs directory** (`logs/getlog_abi_runner/`)
- [x] **Database populated** (all 5 tables have data)

---

## 🚨 COMMON ISSUES & SOLUTIONS

### Issue: Import Errors
```
Solution: Install missing packages
pip install <package> --break-system-packages
```

### Issue: API Key Not Set
```
Solution: Check SystemConfig
mysql -u root -p DexSwapx -e "
SELECT ScConfigKey, ScConfigValue 
FROM SystemConfig 
WHERE ScConfigKey IN ('nn_api_key', 'ay_api_key', 'et_api_key');"
```

### Issue: No Addresses to Process
```
Solution: Check WalletProcessingState table
mysql -u root -p DexSwapx -e "
SELECT COUNT(*) FROM WalletProcessingState WHERE WpsStatus = 'pending';"
```

### Issue: Database Connection Fails
```
Solution: Verify database credentials in .env
cat .env | grep DB_
```

### Issue: Timeout Errors
```
Solution: Increase timeout in config
UPDATE SystemConfig 
SET ScConfigValue = '120' 
WHERE ScConfigKey = 'ga_gather_timeout_sec';
```

---

## 📊 VALIDATION CRITERIA

**Minimum for "Working":**
- ✅ Runs without crashes
- ✅ Processes at least 1 address
- ✅ Stores logs in database
- ✅ Exit code 0

**Good for "Production Ready":**
- ✅ Processes 10+ addresses
- ✅ Handles errors gracefully
- ✅ Performance is acceptable
- ✅ ABIs fetch successfully
- ✅ Worker parallelism works

---

## 🎯 NEXT STEPS AFTER VALIDATION

Once basic validation is complete, decide:

**Option A: Move to simpler runner**
- harvest_wallet_runner (64 lines - much simpler!)
- Come back to getlog_abi later

**Option B: Full production deployment**
- Build comprehensive test suite
- Optimize performance
- Add monitoring/metrics
- Create cron automation
- Full documentation

**Recommendation:** Complete basic validation (Phases 1-5), then move to harvest_wallet_runner. Come back to getlog_abi when you need it for production blockchain indexing.

---

## 🚀 QUICK START

```bash
cd ~/Wing/Sonic/Dex

# 1. Setup
chmod +x run_getlog_abi_runner.sh

# 2. Validate
./run_getlog_abi_runner.sh --diagnose

# 3. Dry run
./run_getlog_abi_runner.sh --dry-run --limit 1 --skip-abi --once

# 4. First real run
./run_getlog_abi_runner.sh --limit 1 --skip-abi --once

# 5. Check results
mysql -u root -p DexSwapx -e "SELECT COUNT(*) FROM GetTxLogs;"
```

**That's it! You'll know if it works in ~15 minutes.**
