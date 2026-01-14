# 🚀 COMPLETE DATABASE RESET WITH INITIAL DATA

## 📦 WHAT YOU HAVE

Two files that work together:

1. **initload.sql** - Initial data to load after reset
2. **reset_and_load.sh** - Automated reset + load script

---

## 🎯 ONE-STEP RESET

```bash
cd ~/Wing/Sonic/Dex

# Make sure both files are in the same directory
chmod +x reset_and_load.sh

# Run the complete reset
./reset_and_load.sh
```

**That's it!** The script will:
1. ✅ Backup SystemConfig (294 entries)
2. ✅ Truncate all data tables
3. ✅ Load initial data from initload.sql
4. ✅ Verify everything loaded correctly

---

## 📊 WHAT GETS LOADED

From **initload.sql**:

**Chain Configuration:**
- ✅ ChainConfig: Sonic (chain #146)

**Data Sources:**
- ✅ DexScreener API
- ✅ Live Coin Watch
- ✅ Sonic Network RPC

**Initial Tokens:**
- ✅ 88 tokens (SwapX, USDC, USDT, wS, etc.)

**Wallet Processing:**
- ✅ 94 WalletProcessingState entries

**Function Signatures:**
- ✅ FunctionHeuristics (swap, mint, burn, etc.)

**Alert Rules:**
- ✅ 33 AlertRules (TVL, price, volume, system health)

**Processing Gates:**
- ✅ ProcessingGates (abi_ready)

---

## ✅ WHAT GETS PRESERVED

**Never truncated:**
- ✅ SystemConfig (294 configuration entries)
- ✅ AlarmDefinitions (alarm configurations)

---

## 📋 EXPECTED RESULTS

After running the script:

```
SystemConfig:          294 rows ✅
ChainConfig:             1 row  ✅
DataSources:             3 rows ✅
Tokens:                 88 rows ✅
WalletProcessingState:  94 rows ✅
FunctionHeuristics:     25 rows ✅
AlertRules:             33 rows ✅
AlarmDefinitions:        6 rows ✅
ProcessingGates:         1 row  ✅

RunnerProgress:          0 rows (empty, ready)
PerformanceMetrics:      0 rows (empty, ready)
Pools:                   0 rows (empty, ready)
Transactions:            0 rows (empty, ready)
```

---

## 🔄 THEN RUN POOL RUNNER

After the reset completes:

```bash
# Fix the Python path in run_pool_runner.sh first
sed -i.bak 's|PYTHON_BIN="/usr/bin/python3"|PYTHON_BIN="/Library/Frameworks/Python.framework/Versions/3.11/bin/python3"|' run_pool_runner.sh

# Run the pool runner
./run_pool_runner.sh
```

The pool runner will:
- ✅ Process the 88 initial tokens
- ✅ Find pools for each token
- ✅ Populate Pools table
- ✅ Track metrics
- ✅ Create performance data

---

## 🛡️ SAFETY FEATURES

1. **Checks for initload.sql** - Won't run without it
2. **Backs up SystemConfig** - Saved to `backups/SystemConfig_YYYYMMDD_HHMMSS.sql`
3. **Confirmation prompt** - You must type "yes" to continue
4. **Verification step** - Shows row counts after load
5. **Foreign key handling** - Properly disables/enables FK checks

---

## 📁 FILE LOCATIONS

Both files must be in: `~/Wing/Sonic/Dex/`

```
~/Wing/Sonic/Dex/
├── initload.sql               ← Initial data
├── reset_and_load.sh          ← Reset script
├── run_pool_runner.sh         ← Pool runner
└── backups/                   ← SystemConfig backups
    └── SystemConfig_*.sql
```

---

## ⚡ QUICK START

```bash
cd ~/Wing/Sonic/Dex

# Place both files in this directory
# Then run:

chmod +x reset_and_load.sh
./reset_and_load.sh

# After reset completes:
./run_pool_runner.sh
```

---

## 🎯 SUMMARY

**Old way (manual):**
1. Backup SystemConfig manually
2. Truncate tables one by one
3. Manually load initload.sql
4. Verify each table

**New way (automated):**
```bash
./reset_and_load.sh
```

**One command does everything!** 🚀
