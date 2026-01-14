# Pool Runner Complete Configuration - Cron-Based Implementation

## 📋 Overview

Complete setup for pool_runner with:
1. **Eliminated Hardcoded Values** - All configuration in SystemConfig
2. **Integrated Metrics Tracking** - Built into pool_runner.py
3. **Hourly Cron Scheduling** - Simple cron job execution
4. **LP Pair Metrics Capture** - Automatic hourly snapshots
5. **Alarms & Monitoring** - Database triggers and stored procedures
6. **Progress Tracking** - RunnerProgress table updates

---

## 🚀 QUICK START (5 Steps)

### **Step 1: Apply SQL Setup**

```bash
cd ~/Wing/Sonic/Dex
mysql -u root -p DexSwapx < setup_pool_runner_complete.sql
```

**What it creates:**
- 18 new pr_ SystemConfig entries
- 5 new tables (PoolPairMetrics, RunnerProgress, PerformanceMetrics, AlarmDefinitions, AlarmHistory)
- 2 triggers (auto-capture pool metrics, auto-mark stale runners)
- 3 stored procedures (check_alarms, cleanup_old_metrics, get_runner_stats)
- 2 scheduled events (daily cleanup, 5-minute alarm checks)
- 4 alarm definitions (error rate, stuck runner, low throughput, no updates)

### **Step 2: Sync Updated pool_runner.py**

```bash
cd ~/Wing/Sonic/Dex
./sync_from_usb.sh
```

**Enhanced pool_runner.py now includes:**
- ✅ RunnerProgress tracking (create/update/complete)
- ✅ PerformanceMetrics logging
- ✅ Checkpoint support
- ✅ Integrated metrics collection
- ✅ No hardcoded values

### **Step 3: Test Manual Run**

```bash
cd ~/Wing/Sonic/Dex
export PYTHONPATH="$(pwd)/src"

# Run with 10 tokens as test
time python3 src/runners/pool_runner.py --once --limit 10 --log-level INFO --log-to-db

# Check results
mysql -u root -p DexSwapx -e "SELECT * FROM RunnerProgress ORDER BY RpStartedAt DESC LIMIT 1;"
```

### **Step 4: Install Cron Wrapper**

```bash
cd ~/Wing/Sonic/Dex

# Copy wrapper script
cp run_pool_runner.sh .
chmod +x run_pool_runner.sh

# Test wrapper manually
./run_pool_runner.sh
```

### **Step 5: Setup Hourly Cron**

```bash
cd ~/Wing/Sonic/Dex
chmod +x setup_cron.sh
./setup_cron.sh
```

**Done!** Pool runner now runs automatically every hour.

---

## 📊 NEW SYSTEMCONFIG ENTRIES

All new pr_ configurations (no hardcoded values):

| Key | Value | Description |
|-----|-------|-------------|
| pr_schedule_enabled | true | Enable hourly scheduling |
| pr_schedule_interval_sec | 3600 | Run every hour (3600s) |
| pr_metrics_enabled | true | Enable metrics collection |
| pr_metrics_retention_days | 30 | Keep 30 days of data |
| pr_metrics_flush_interval | 60 | Flush every 60 seconds |
| pr_track_pair_metrics | true | Track LP pair metrics |
| pr_pair_snapshot_interval | 3600 | Snapshot every hour |
| pr_error_retry_enabled | true | Retry failed tokens |
| pr_error_retry_delay_sec | 300 | Wait 5min before retry |
| pr_error_threshold | 10 | Alarm after 10 errors |
| pr_db_batch_enabled | true | Use batch inserts |
| pr_db_batch_size | 1000 | 1000 records per batch |
| pr_health_check_enabled | true | Enable health checks |
| pr_health_check_interval | 300 | Check every 5 minutes |
| pr_track_progress | true | Track in RunnerProgress |
| pr_checkpoint_interval | 10 | Checkpoint every 10 tokens |
| pr_concurrency | 10 | Process 10 tokens in parallel |

---

## 🗄️ NEW DATABASE TABLES

### **PoolPairMetrics**
Hourly LP pair snapshots captured automatically via trigger:
```sql
CREATE TABLE PoolPairMetrics (
    PpmKey BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    PpmPoKey BIGINT UNSIGNED NOT NULL,
    PpmTimestamp DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PpmPriceUsd DECIMAL(30,10),
    PpmLiquidityUsd DECIMAL(30,2),
    PpmVolume24h DECIMAL(30,2),
    PpmPriceChange24h DECIMAL(10,4),
    PpmTxCount24h INT UNSIGNED,
    ...
);
```

### **RunnerProgress**
Tracks each pool_runner execution:
```sql
CREATE TABLE RunnerProgress (
    RpKey BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    RpRunnerName VARCHAR(50) NOT NULL,
    RpRunId VARCHAR(100) NOT NULL,
    RpStartedAt DATETIME NOT NULL,
    RpCompletedAt DATETIME,
    RpStatus ENUM('running', 'completed', 'failed', 'cancelled'),
    RpTokensProcessed INT UNSIGNED DEFAULT 0,
    RpPairsCreated INT UNSIGNED DEFAULT 0,
    RpPairsUpdated INT UNSIGNED DEFAULT 0,
    RpErrorCount INT UNSIGNED DEFAULT 0,
    ...
);
```

### **PerformanceMetrics**
Operation-level performance tracking:
```sql
CREATE TABLE PerformanceMetrics (
    PmKey BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    PmRunnerName VARCHAR(50) NOT NULL,
    PmRunId VARCHAR(100),
    PmOperationType VARCHAR(100) NOT NULL,
    PmDurationMs BIGINT UNSIGNED NOT NULL,
    PmRecordsProcessed INT UNSIGNED,
    PmSuccessCount INT UNSIGNED DEFAULT 0,
    PmErrorCount INT UNSIGNED DEFAULT 0,
    ...
);
```

### **AlarmDefinitions**
Configurable monitoring alarms:
```sql
CREATE TABLE AlarmDefinitions (
    AdKey INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    AdName VARCHAR(100) NOT NULL UNIQUE,
    AdDescription TEXT,
    AdConditionSql TEXT NOT NULL,
    AdThreshold DECIMAL(10,2),
    AdSeverity ENUM('info', 'warning', 'critical'),
    AdEnabled BOOLEAN DEFAULT TRUE,
    ...
);
```

### **AlarmHistory**
Triggered alarm log:
```sql
CREATE TABLE AlarmHistory (
    AhKey BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    AhAdKey INT UNSIGNED NOT NULL,
    AhTriggeredAt DATETIME NOT NULL,
    AhSeverity ENUM('info', 'warning', 'critical'),
    AhMessage TEXT,
    AhResolvedAt DATETIME,
    ...
);
```

---

## ⚙️ TRIGGERS & AUTOMATION

### **trg_pools_after_update**
Automatically captures pool metrics when pool data changes:
- Fires: AFTER UPDATE on Pools table
- Condition: Only when price, liquidity, or volume changes
- Action: INSERT into PoolPairMetrics
- Controlled by: `pr_track_pair_metrics` config

### **trg_runner_progress_stale**
Auto-marks stuck runners as failed:
- Fires: BEFORE INSERT on RunnerProgress
- Condition: Existing 'running' records >4 hours old
- Action: UPDATE status to 'failed'

---

## 🔧 STORED PROCEDURES

### **sp_check_alarms()**
Checks all enabled alarms and triggers alerts:
```sql
CALL sp_check_alarms();
```
- Runs every 5 minutes via event scheduler
- Evaluates alarm conditions
- Logs to AlarmHistory when thresholds exceeded

### **sp_cleanup_old_metrics()**
Removes old metrics data:
```sql
CALL sp_cleanup_old_metrics();
```
- Runs daily at 2 AM via event scheduler
- Uses `pr_metrics_retention_days` config
- Cleans PoolPairMetrics, PerformanceMetrics, RunnerProgress

### **sp_get_runner_stats(runner_name)**
Returns runner statistics:
```sql
CALL sp_get_runner_stats('pool_runner');
```
- Last 7 days summary
- Total runs, completions, failures
- Average duration, throughput
- Total tokens processed, pairs created

---

## 📈 MONITORING QUERIES

### **Recent Executions**
```sql
SELECT 
    RpRunId,
    RpStatus,
    RpStartedAt,
    RpCompletedAt,
    RpTokensProcessed,
    RpPairsCreated,
    RpPairsUpdated,
    RpErrorCount,
    TIMESTAMPDIFF(SECOND, RpStartedAt, RpCompletedAt) AS DurationSec
FROM RunnerProgress
WHERE RpRunnerName = 'pool_runner'
ORDER BY RpStartedAt DESC
LIMIT 10;
```

### **Hourly Metrics Count**
```sql
SELECT 
    DATE_FORMAT(PpmTimestamp, '%Y-%m-%d %H:00') AS Hour,
    COUNT(*) AS MetricsCount,
    COUNT(DISTINCT PpmPoKey) AS UniquePools
FROM PoolPairMetrics
WHERE PpmTimestamp > DATE_SUB(NOW(), INTERVAL 24 HOUR)
GROUP BY Hour
ORDER BY Hour DESC;
```

### **Performance Trend**
```sql
SELECT 
    DATE_FORMAT(PmTimestamp, '%Y-%m-%d %H:00') AS Hour,
    AVG(PmDurationMs) AS AvgDurationMs,
    SUM(PmRecordsProcessed) AS TotalRecords,
    SUM(PmErrorCount) AS TotalErrors
FROM PerformanceMetrics
WHERE PmRunnerName = 'pool_runner'
  AND PmTimestamp > DATE_SUB(NOW(), INTERVAL 24 HOUR)
GROUP BY Hour
ORDER BY Hour DESC;
```

### **Active Alarms**
```sql
SELECT 
    ad.AdName,
    ad.AdSeverity,
    ah.AhTriggeredAt,
    ah.AhMessage
FROM AlarmHistory ah
JOIN AlarmDefinitions ad ON ad.AdKey = ah.AhAdKey
WHERE ah.AhResolvedAt IS NULL
ORDER BY ah.AhTriggeredAt DESC;
```

---

## 🛠️ CRON MANAGEMENT

### **View Cron Jobs**
```bash
crontab -l
```

### **Edit Cron**
```bash
crontab -e
```

### **Remove Pool Runner Cron**
```bash
crontab -l | grep -v run_pool_runner.sh | crontab -
```

### **View Logs**
```bash
# Latest run log
ls -lt ~/Wing/Sonic/Dex/logs/pool_runner/ | head -5

# Follow cron output
tail -f ~/Wing/Sonic/Dex/logs/pool_runner/cron.log

# View specific run
less ~/Wing/Sonic/Dex/logs/pool_runner/pool_runner_20251220_140000.log
```

### **Manual Run**
```bash
cd ~/Wing/Sonic/Dex
./run_pool_runner.sh
```

---

## ⚙️ CONFIGURATION CHANGES

### **Change Run Frequency**

**Every 30 minutes:**
```bash
# Update cron (runs at :00 and :30 of each hour)
crontab -e
# Change to: 0,30 * * * * /Users/dchulick/Wing/Sonic/Dex/run_pool_runner.sh ...
```

**Every 2 hours:**
```bash
# Update cron (runs at even hours: 00:00, 02:00, 04:00, etc.)
crontab -e
# Change to: 0 */2 * * * /Users/dchulick/Wing/Sonic/Dex/run_pool_runner.sh ...
```

### **Disable Metrics Tracking**
```sql
UPDATE SystemConfig SET ScConfigValue = 'false' WHERE ScConfigKey = 'pr_track_pair_metrics';
```

### **Change Concurrency**
```sql
UPDATE SystemConfig SET ScConfigValue = '15' WHERE ScConfigKey = 'pr_concurrency';
```

### **Adjust Retention**
```sql
UPDATE SystemConfig SET ScConfigValue = '60' WHERE ScConfigKey = 'pr_metrics_retention_days';
```

---

## 🚨 ALARMS CONFIGURED

### **1. High Error Rate**
- Condition: Error rate >10% in last hour
- Severity: WARNING
- Check Interval: 5 minutes

### **2. Stuck Runner**
- Condition: Runner in 'running' state >2 hours
- Severity: CRITICAL
- Check Interval: 10 minutes

### **3. Low Throughput**
- Condition: Average duration >5 seconds per token
- Severity: WARNING
- Check Interval: 5 minutes

### **4. No Recent Updates**
- Condition: No pool updates in last 2 hours
- Severity: CRITICAL
- Check Interval: 10 minutes

---

## ✅ VALIDATION CHECKLIST

After setup, verify:

- [ ] SQL migrations applied (`setup_pool_runner_complete.sql`)
- [ ] 5 new tables created
- [ ] 2 triggers active
- [ ] 3 stored procedures created
- [ ] Event scheduler enabled
- [ ] pool_runner.py updated on USB and local
- [ ] run_pool_runner.sh copied and executable
- [ ] Cron job installed and visible in `crontab -l`
- [ ] Manual test run successful
- [ ] RunnerProgress record created
- [ ] PerformanceMetrics logged
- [ ] No hardcoded values in pool_runner.py
- [ ] Logs directory created

---

## 🎯 EXPECTED BEHAVIOR

### **Hourly Execution**
- Cron triggers at :00 of each hour
- run_pool_runner.sh executes
- pool_runner.py processes all active tokens
- RunnerProgress record created and updated
- PerformanceMetrics logged
- PoolPairMetrics captured via trigger
- Completion logged

### **Metrics Collection**
- Each run creates RunnerProgress entry
- Performance metrics logged per operation
- Pool updates trigger PoolPairMetrics snapshots
- Old metrics auto-deleted after retention period

### **Alarm Monitoring**
- sp_check_alarms() runs every 5 minutes
- Evaluates all enabled alarm conditions
- Triggers logged to AlarmHistory
- Critical alarms require manual resolution

---

## 🆘 TROUBLESHOOTING

### **Cron Not Running**
```bash
# Check cron service (macOS)
sudo launchctl list | grep cron

# Check system log
log show --predicate 'process == "cron"' --last 1h

# Verify cron entry
crontab -l | grep pool_runner
```

### **No Metrics Being Captured**
```sql
-- Check trigger exists
SHOW TRIGGERS WHERE `Table` = 'Pools';

-- Check config
SELECT ScConfigValue FROM SystemConfig WHERE ScConfigKey = 'pr_track_pair_metrics';

-- Test manual insert
INSERT INTO PoolPairMetrics (PpmPoKey, PpmPriceUsd) VALUES (1, 1.23);
```

### **Event Scheduler Not Running**
```sql
-- Check status
SHOW VARIABLES LIKE 'event_scheduler';

-- Enable if OFF
SET GLOBAL event_scheduler = ON;

-- Verify events
SHOW EVENTS;
```

### **High Memory Usage**
```sql
-- Reduce concurrency
UPDATE SystemConfig SET ScConfigValue = '5' WHERE ScConfigKey = 'pr_concurrency';
```

---

## 📝 SUMMARY

✅ **Complete Setup Includes:**
- 18 new SystemConfig entries (zero hardcoded values)
- 5 new database tables for metrics and tracking
- 2 triggers for automatic data capture
- 3 stored procedures for maintenance and monitoring
- 4 alarm definitions for health checks
- Enhanced pool_runner.py with integrated metrics
- Hourly cron execution
- Comprehensive logging and monitoring

**Result:** Fully automated, monitored pool runner capturing LP pair metrics every hour with zero manual intervention!
