# 💾 DATABASE BACKUP & RESET GUIDE

## 🎯 OVERVIEW

You have 4 scripts to manage database backup and reset:

1. **backup_systemconfig.sh** - Quick SystemConfig backup
2. **reset_database.sh** - Reset all data tables (keeps structure)
3. **restore_systemconfig.sh** - Restore SystemConfig from backup
4. **backup_and_reset_db.sh** - All-in-one: backup, reset, restore

---

## 🚀 RECOMMENDED WORKFLOW

### **Option 1: Quick Reset (RECOMMENDED)**

Use this to reset the database while preserving configuration:

```bash
cd ~/Wing/Sonic/Dex

# Step 1: Backup SystemConfig
chmod +x backup_systemconfig.sh
./backup_systemconfig.sh

# Step 2: Reset database (truncates all data)
chmod +x reset_database.sh
./reset_database.sh

# SystemConfig is automatically preserved!
```

**What happens:**
- ✅ SystemConfig backed up to `backups/SystemConfig_YYYYMMDD_HHMMSS.sql`
- ✅ All data tables truncated (Tokens, Pools, RunnerProgress, etc.)
- ✅ SystemConfig and AlarmDefinitions are **NOT** truncated
- ✅ Database structure remains intact

---

### **Option 2: All-in-One Script**

Interactive script with multiple reset options:

```bash
chmod +x backup_and_reset_db.sh
./backup_and_reset_db.sh
```

**Choose from:**
1. Truncate all data tables (keep structure)
2. Drop and recreate all tables (full reset)
3. Truncate only runner/metrics tables (keep tokens/pools)
4. Cancel

---

## 📊 WHAT GETS RESET

### **Preserved (NOT truncated):**
- ✅ SystemConfig (294 configuration entries)
- ✅ AlarmDefinitions (alarm configurations)
- ✅ Database structure (all tables remain)
- ✅ Stored procedures, triggers, events

### **Reset (truncated):**
- 🔄 RunnerProgress
- 🔄 PerformanceMetrics
- 🔄 PoolPairMetrics
- 🔄 AlarmHistory
- 🔄 ErrorLog
- 🔄 RateLimitMetrics
- 🔄 ConnectionMetrics
- 🔄 Pools
- 🔄 Tokens
- 🔄 PoolTokens
- 🔄 Wallets
- 🔄 WalletTokens
- 🔄 Transactions

---

## 🔄 RESTORE SYSTEMCONFIG

If you need to restore SystemConfig from a backup:

```bash
chmod +x restore_systemconfig.sh
./restore_systemconfig.sh
```

**Features:**
- Lists available backups
- Shows row counts (backup vs current)
- Allows selection of specific backup
- Defaults to latest backup

---

## 📁 BACKUP LOCATION

All backups are saved to: `backups/`

Example:
```
backups/
├── SystemConfig_20251220_225000.sql  (294 rows)
├── SystemConfig_20251219_150000.sql  (294 rows)
└── SystemConfig_20251218_100000.sql  (270 rows)
```

---

## ⚡ QUICK REFERENCE

### Backup SystemConfig:
```bash
./backup_systemconfig.sh
```

### Reset database:
```bash
./reset_database.sh
```

### Restore SystemConfig:
```bash
./restore_systemconfig.sh
```

### All-in-one:
```bash
./backup_and_reset_db.sh
```

---

## 🛡️ SAFETY FEATURES

1. **Confirmation prompts** - Scripts ask before destructive operations
2. **Automatic backups** - SystemConfig backed up before reset
3. **Row count verification** - Shows before/after counts
4. **Backup preservation** - Backups kept in `backups/` directory
5. **Foreign key handling** - Disables/enables FK checks properly

---

## 📝 TYPICAL USE CASES

### **Fresh start for testing:**
```bash
./backup_systemconfig.sh
./reset_database.sh
./run_pool_runner.sh  # Start fresh!
```

### **Reset runner metrics only:**
```bash
./backup_and_reset_db.sh
# Choose option 3: Truncate only runner/metrics tables
```

### **Complete rebuild:**
```bash
./backup_and_reset_db.sh
# Choose option 2: Drop and recreate all tables
# Then run your schema creation scripts
./restore_systemconfig.sh
```

---

## ✅ POST-RESET CHECKLIST

After resetting:

1. ✅ Verify SystemConfig count: `SELECT COUNT(*) FROM SystemConfig;` (should be 294)
2. ✅ Verify AlarmDefinitions: `SELECT COUNT(*) FROM AlarmDefinitions;` (should be 6)
3. ✅ Run pool_runner: `./run_pool_runner.sh`
4. ✅ Check it processes tokens successfully

---

## 🎯 READY TO RESET?

Run the recommended workflow:

```bash
cd ~/Wing/Sonic/Dex
./backup_systemconfig.sh
./reset_database.sh
```

**Your database will be fresh and ready for testing!** 🚀
