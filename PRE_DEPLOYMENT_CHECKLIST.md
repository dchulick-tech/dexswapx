# Pool Runner Pre-Deployment Checklist & Missing Features

## ✅ COMPLETED

### Database Schema
- [x] RunnerProgress table (tracking executions)
- [x] PerformanceMetrics table (operation timings)
- [x] PoolPairMetrics table (LP pair snapshots)
- [x] AlarmDefinitions table (health check rules)
- [x] AlarmHistory table (triggered alarms log)
- [x] 18 new pr_ SystemConfig entries
- [x] Event scheduler enabled

### Code Features
- [x] Parallel processing (10 concurrent tokens)
- [x] RunnerProgress tracking (basic create/complete)
- [x] LCW optimization (skip disabled tokens)
- [x] Zero hardcoded values (all in SystemConfig)
- [x] Error handling (try/except protection)

### Stored Procedures
- [x] sp_cleanup_old_metrics() - Auto-delete old data
- [x] sp_get_runner_stats() - Runner statistics
- [x] sp_check_alarms() - Alarm monitoring (stub)

### Triggers
- [x] trg_runner_progress_stale - Auto-mark stuck runners as failed

### Event Scheduler
- [x] evt_cleanup_metrics_daily - Runs daily at 2 AM
- [x] evt_check_alarms - Runs every 5 minutes

---

## ❌ MISSING / INCOMPLETE

### 1. Performance Metrics Collection
**Status:** NOT IMPLEMENTED
**Impact:** HIGH - No visibility into operation performance

**Missing:**
- pool_runner.py doesn't log to PerformanceMetrics table
- No API call timing metrics
- No database query performance tracking
- No rate limit hit tracking

**What's needed:**
```python
# In pool_runner.py after batch_process_tokens completes
try:
    duration_ms = int((datetime.now(timezone.utc) - cycle_started_at).total_seconds() * 1000)
    sql = """
        INSERT INTO PerformanceMetrics (
            PmRunnerName, PmRunId, PmOperationType, PmDurationMs,
            PmRecordsProcessed, PmSuccessCount, PmErrorCount
        ) VALUES ('pool_runner', %s, 'batch_process_tokens', %s, %s, %s, %s)
    """
    success_count = total_tokens - error_count
    db.execute_non_query(sql, (run_id, duration_ms, total_tokens, success_count, error_count))
except Exception as e:
    logger.debug(f"Could not log performance metric: {e}")
```

---

### 2. Pool Pair Metrics Trigger
**Status:** SKIPPED DUE TO SCHEMA MISMATCH
**Impact:** HIGH - No automated LP pair metrics capture

**Issue:** 
- Pools table doesn't have PoPriceUsd, PoLiquidityUsd, PoVolume24h columns
- Trigger was removed from SQL setup

**What's needed:**
First, check what columns Pools table actually has:
```sql
DESCRIBE Pools;
```

Then either:
A) Add missing columns to Pools table, OR
B) Create trigger based on existing columns, OR
C) Manual insert in pool_runner after pool updates

**Option A - Add columns to Pools:**
```sql
ALTER TABLE Pools 
ADD COLUMN PoPriceUsd DECIMAL(30,10) AFTER PoUpdatedAt,
ADD COLUMN PoLiquidityUsd DECIMAL(30,2) AFTER PoPriceUsd,
ADD COLUMN PoVolume24h DECIMAL(30,2) AFTER PoLiquidityUsd,
ADD COLUMN PoPriceChange24h DECIMAL(10,4) AFTER PoVolume24h,
ADD COLUMN PoTxCount24h INT UNSIGNED AFTER PoPriceChange24h;
```

**Option B - Manual capture in code:**
Add to token_processor.py after pool creation:
```python
if cfg.get_bool("pr_track_pair_metrics", True):
    try:
        sql = """
            INSERT INTO PoolPairMetrics (
                PpmPoKey, PpmPriceUsd, PpmLiquidityUsd, PpmVolume24h
            ) VALUES (%s, %s, %s, %s)
        """
        db.execute_non_query(sql, (pool_key, price_usd, liquidity_usd, volume_24h))
    except Exception:
        pass
```

---

### 3. Alarm System - Full Implementation
**Status:** STUB ONLY
**Impact:** MEDIUM - Alarms defined but not executing

**Current state:**
- sp_check_alarms() is a placeholder
- No actual SQL execution
- No notifications sent

**What's needed:**
```sql
DELIMITER $$

DROP PROCEDURE IF EXISTS sp_check_alarms$$
CREATE PROCEDURE sp_check_alarms()
BEGIN
    DECLARE done INT DEFAULT FALSE;
    DECLARE v_ad_key INT;
    DECLARE v_name VARCHAR(100);
    DECLARE v_sql TEXT;
    DECLARE v_threshold DECIMAL(10,2);
    DECLARE v_severity ENUM('info', 'warning', 'critical');
    DECLARE v_result DECIMAL(10,2);
    
    DECLARE alarm_cursor CURSOR FOR
        SELECT AdKey, AdName, AdConditionSql, AdThreshold, AdSeverity
        FROM AlarmDefinitions
        WHERE AdEnabled = TRUE;
    
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET done = TRUE;
    
    OPEN alarm_cursor;
    
    alarm_loop: LOOP
        FETCH alarm_cursor INTO v_ad_key, v_name, v_sql, v_threshold, v_severity;
        
        IF done THEN
            LEAVE alarm_loop;
        END IF;
        
        -- Execute alarm SQL and check threshold
        SET @query = v_sql;
        PREPARE stmt FROM @query;
        EXECUTE stmt INTO v_result;
        DEALLOCATE PREPARE stmt;
        
        -- Check if threshold exceeded
        IF v_result > v_threshold THEN
            -- Log to AlarmHistory
            INSERT INTO AlarmHistory (AhAdKey, AhSeverity, AhMessage)
            VALUES (v_ad_key, v_severity, CONCAT(v_name, ': value=', v_result, ' threshold=', v_threshold));
        END IF;
        
    END LOOP;
    
    CLOSE alarm_cursor;
END$$

DELIMITER ;
```

---

### 4. Error Tracking & Retry Mechanism
**Status:** NOT IMPLEMENTED
**Impact:** MEDIUM - Failed tokens not retried

**Missing:**
- No ErrorLog table
- No retry queue
- Failed tokens just skipped

**What's needed:**

**Create ErrorLog table:**
```sql
CREATE TABLE IF NOT EXISTS ErrorLog (
    ElKey BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    ElComponent VARCHAR(100) NOT NULL,
    ElSeverity ENUM('DEBUG', 'INFO', 'WARNING', 'ERROR', 'CRITICAL') DEFAULT 'ERROR',
    ElMessage TEXT NOT NULL,
    ElStackTrace TEXT,
    ElMetadata JSON,
    ElTimestamp DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    
    INDEX idx_component (ElComponent),
    INDEX idx_timestamp (ElTimestamp),
    INDEX idx_severity (ElSeverity)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
COMMENT='Application error log';
```

**Add to pool_runner.py:**
```python
except Exception as e:
    logger.exception("Runner failed: %s", e)
    exit_code = 1
    
    # Log to ErrorLog table
    try:
        import traceback
        sql = """
            INSERT INTO ErrorLog (ElComponent, ElSeverity, ElMessage, ElStackTrace)
            VALUES ('pool_runner', 'ERROR', %s, %s)
        """
        db.execute_non_query(sql, (str(e), traceback.format_exc()))
    except:
        pass
```

---

### 5. Checkpoint & Resume Functionality
**Status:** NOT IMPLEMENTED
**Impact:** LOW - Runner always processes all tokens

**Missing:**
- No checkpoint saving during processing
- No resume from last checkpoint
- Large runs can't be interrupted safely

**What's needed:**
```python
# In token_processor.py batch_process_tokens()
checkpoint_interval = int(cfg.get("pr_checkpoint_interval", 10))

for idx, token in enumerate(tokens):
    # Process token...
    
    # Save checkpoint
    if (idx + 1) % checkpoint_interval == 0:
        try:
            sql = "UPDATE RunnerProgress SET RpTokensProcessed = %s, RpLastCheckpoint = NOW() WHERE RpRunId = %s"
            db.execute_non_query(sql, (idx + 1, run_id))
        except:
            pass
```

---

### 6. Batch Database Operations
**Status:** NOT IMPLEMENTED
**Impact:** MEDIUM - Inefficient individual inserts

**Config exists but not used:**
- pr_db_batch_enabled = true
- pr_db_batch_size = 1000

**What's needed:**
Modify pool_runner_crud.py to batch PoolLinks and PoolImages:
```python
# Instead of individual inserts
for link in links:
    insert_pool_link(link)

# Batch insert
if len(links) > 0:
    values = [(link.url, link.type, pool_key) for link in links]
    sql = "INSERT INTO PoolLinks (PlUrl, PlType, PlPoKey) VALUES (%s, %s, %s)"
    cursor.executemany(sql, values)
```

---

### 7. Health Check Endpoint
**Status:** NOT IMPLEMENTED
**Impact:** LOW - No external monitoring integration

**Missing:**
- No HTTP endpoint for health checks
- Can't integrate with monitoring systems (Datadog, NewRelic, etc.)

**What's needed:**
Create simple Flask/FastAPI endpoint:
```python
# In src/api/health.py
from flask import Flask, jsonify
from dexswapx.database.factory import get_database_manager

app = Flask(__name__)

@app.route('/health')
def health_check():
    try:
        db = get_database_manager()
        # Check last run
        result = db.execute_query(
            "SELECT RpStatus, RpStartedAt FROM RunnerProgress ORDER BY RpStartedAt DESC LIMIT 1",
            None
        )
        
        if result.rows:
            last_run = result.rows[0]
            return jsonify({
                "status": "healthy",
                "last_run": last_run['RpStatus'],
                "last_run_time": str(last_run['RpStartedAt'])
            })
        
        return jsonify({"status": "no_runs"}), 503
    except Exception as e:
        return jsonify({"status": "error", "message": str(e)}), 500
```

---

### 8. Notification System
**Status:** NOT IMPLEMENTED
**Impact:** HIGH - No alerts when things go wrong

**Missing:**
- No email notifications
- No Slack/Discord webhooks
- Alarms trigger but no one is notified

**What's needed:**

**Option A - Email via stored procedure:**
```sql
-- Requires MySQL email plugin or external script
DELIMITER $$

CREATE PROCEDURE sp_send_alarm_email(
    IN alarm_name VARCHAR(100),
    IN severity VARCHAR(20),
    IN message TEXT
)
BEGIN
    -- Call external Python script
    SET @cmd = CONCAT('python3 /path/to/send_email.py "', alarm_name, '" "', severity, '" "', message, '"');
    -- This requires sys_exec UDF or similar
END$$

DELIMITER ;
```

**Option B - Python notification service:**
```python
# In src/notifications/alert_sender.py
import smtplib
from email.mime.text import MIMEText

def send_alarm_email(alarm_name, severity, message):
    cfg = get_config_manager()
    
    msg = MIMEText(f"Alarm: {alarm_name}\nSeverity: {severity}\n\n{message}")
    msg['Subject'] = f'[DexSwapX] {severity.upper()} Alert: {alarm_name}'
    msg['From'] = cfg.get('alert_email_from')
    msg['To'] = cfg.get('alert_email_to')
    
    smtp = smtplib.SMTP(cfg.get('smtp_host'), cfg.get('smtp_port'))
    smtp.send_message(msg)
    smtp.quit()
```

---

### 9. Database Connection Pool Monitoring
**Status:** NOT IMPLEMENTED
**Impact:** LOW - Can't detect connection leaks

**Missing:**
- No pool size tracking
- No connection timeout metrics
- No query slow log

**What's needed:**
```sql
CREATE TABLE IF NOT EXISTS ConnectionMetrics (
    CmKey BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    CmActiveConnections INT UNSIGNED,
    CmIdleConnections INT UNSIGNED,
    CmWaitingQueries INT UNSIGNED,
    CmSlowQueries INT UNSIGNED,
    CmTimestamp DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    
    INDEX idx_timestamp (CmTimestamp)
) ENGINE=InnoDB;
```

---

### 10. Rate Limit Metrics
**Status:** NOT IMPLEMENTED
**Impact:** LOW - Can't optimize API usage

**Missing:**
- No tracking of rate limit hits
- No API call distribution metrics
- Can't identify rate limit bottlenecks

**What's needed:**
```python
# In ApiWrapper
class ApiWrapper:
    def track_rate_limit_hit(self, provider: str):
        try:
            sql = """
                INSERT INTO RateLimitMetrics (RlmProvider, RlmHitCount, RlmTimestamp)
                VALUES (%s, 1, NOW())
                ON DUPLICATE KEY UPDATE RlmHitCount = RlmHitCount + 1
            """
            db.execute_non_query(sql, (provider,))
        except:
            pass
```

---

## 📋 PRIORITIZED IMPLEMENTATION PLAN

### Phase 1: Critical (Before Production)
1. ✅ Performance metrics logging to PerformanceMetrics table
2. ✅ Pool pair metrics capture (manual or trigger)
3. ✅ Full alarm system implementation
4. ✅ Error logging to ErrorLog table
5. ✅ Notification system (email or Slack)

### Phase 2: Important (First Week)
6. ⚠️ Checkpoint/resume functionality
7. ⚠️ Batch database operations
8. ⚠️ Health check endpoint

### Phase 3: Nice to Have (First Month)
9. 📊 Connection pool monitoring
10. 📊 Rate limit metrics tracking
11. 📊 Advanced analytics queries

---

## 🎯 IMMEDIATE ACTION ITEMS

1. **Add PerformanceMetrics logging** (5 minutes)
2. **Check Pools table schema** (1 minute)
3. **Decide on pool metrics strategy** (manual vs trigger)
4. **Implement full sp_check_alarms()** (15 minutes)
5. **Create ErrorLog table** (2 minutes)
6. **Add error logging to pool_runner** (5 minutes)
7. **Setup basic email notifications** (30 minutes)

**Total time to production-ready: ~1-2 hours**

---

## 🚨 PRODUCTION READINESS CHECKLIST

Before enabling cron:
- [ ] Performance metrics logged
- [ ] Pool metrics captured (one way or another)
- [ ] Alarms executing and tested
- [ ] Error logging working
- [ ] At least one notification method working
- [ ] Manual test run successful
- [ ] Database backup strategy in place
- [ ] Runbook documented for common issues

---

## 📝 TESTING RECOMMENDATIONS

```bash
# Test alarm system
mysql -u root -p DexSwapx -e "CALL sp_check_alarms();"

# Check alarm history
mysql -u root -p DexSwapx -e "SELECT * FROM AlarmHistory ORDER BY AhTriggeredAt DESC LIMIT 10;"

# Test performance metrics
# (Run pool_runner, then check)
mysql -u root -p DexSwapx -e "SELECT * FROM PerformanceMetrics ORDER BY PmTimestamp DESC LIMIT 10;"

# Test error logging
# (Force an error, then check)
mysql -u root -p DexSwapx -e "SELECT * FROM ErrorLog ORDER BY ElTimestamp DESC LIMIT 10;"
```
