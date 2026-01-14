# 🔧 FIXED DATABASE SCRIPTS

## 🚨 ISSUE FOUND

Your SystemConfig table only has **1 entry** instead of 294!

This needs to be fixed before resetting the database.

---

## 🔍 STEP 1: DIAGNOSE THE PROBLEM

Run the diagnostic script to see what's in SystemConfig:

```bash
chmod +x check_systemconfig.sh
./check_systemconfig.sh
```

This will show:
- How many entries are in SystemConfig
- What keys exist
- Sample data
- Any duplicates

---

## 💾 STEP 2: RESTORE SYSTEMCONFIG (IF NEEDED)

If SystemConfig only has 1 entry, you need to reload it.

### Option A: From USB Backup
```bash
# Check if you have SQL files on USB
ls /Volumes/SAMDATA/CALLIDUS/DEFI_DEV/projects/dexswapx_source/sql/

# Look for files like:
# - system_config_*.sql
# - setup_*.sql
# - config_*.sql

# Load the config file
mysql -u root -p DexSwapx < /Volumes/SAMDATA/path/to/config.sql
```

### Option B: From Local Backup
```bash
# Check for backups
ls -lh backups/SystemConfig_*.sql

# Use the latest one that had 294 entries
mysql -u root -p DexSwapx < backups/SystemConfig_YYYYMMDD_HHMMSS.sql
```

### Option C: From Git History
```bash
# Check git for SQL files
git log --all -- "*.sql" | head -20

# Find and restore from git
git show commit_hash:path/to/config.sql > restore_config.sql
mysql -u root -p DexSwapx < restore_config.sql
```

---

## ✅ STEP 3: VERIFY SYSTEMCONFIG

After restoring:

```bash
mysql -u root -p DexSwapx -e "SELECT COUNT(*) FROM SystemConfig;"
```

**Should show: 294 (or close to it)**

---

## 🔄 STEP 4: BACKUP & RESET (FIXED SCRIPTS)

Once SystemConfig has the correct data:

```bash
# Backup SystemConfig (FIXED for case-sensitive database)
chmod +x backup_systemconfig_fixed.sh
./backup_systemconfig_fixed.sh

# Reset database (FIXED to only touch tables that exist)
chmod +x reset_database_fixed.sh
./reset_database_fixed.sh
```

---

## 📊 WHAT THE FIXED SCRIPTS DO

### backup_systemconfig_fixed.sh
- Uses `DexSwapx` (case-sensitive)
- Shows row count before backup
- Warns if table is empty
- Verifies backup matches table

### reset_database_fixed.sh
- Uses `DexSwapx` (case-sensitive)
- Only truncates tables that exist:
  - RunnerProgress, PerformanceMetrics, PoolPairMetrics
  - AlarmHistory, ErrorLog, RateLimitMetrics, ConnectionMetrics
  - Pools, Tokens, Transactions
- Preserves: SystemConfig, AlarmDefinitions
- Shows row counts after reset

### check_systemconfig.sh
- Shows table structure
- Shows row count
- Shows sample data
- Groups keys by prefix
- Checks for duplicates

---

## 🎯 IMMEDIATE ACTION

Run the diagnostic first:

```bash
chmod +x check_systemconfig.sh
./check_systemconfig.sh
```

Then we'll know what to do next!

---

## 📍 WHERE TO FIND CONFIG FILES

Likely locations:
1. **USB**: `/Volumes/SAMDATA/CALLIDUS/DEFI_DEV/projects/dexswapx_source/sql/`
2. **Local backups**: `~/Wing/Sonic/Dex/backups/`
3. **Git history**: Previous commits with `.sql` files
4. **Project root**: `~/Wing/Sonic/Dex/*.sql`

---

## ⚠️ IMPORTANT

**Do NOT reset the database until SystemConfig has 294 entries!**

Otherwise you'll lose your configuration data.

Run the diagnostic script now! 🔍
