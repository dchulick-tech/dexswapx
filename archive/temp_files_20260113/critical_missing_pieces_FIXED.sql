-- ============================================================================
-- CRITICAL MISSING PIECES - Phase 1 Implementation (FIXED)
-- Removed ScIsActive column reference - using ScEnvironment and ScIsSecret instead
-- ============================================================================
USE DexSwapx;

-- ============================================================================
-- 1. ERROR LOG TABLE
-- ============================================================================

CREATE TABLE IF NOT EXISTS ErrorLog (
    ElKey BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    ElComponent VARCHAR(100) NOT NULL,
    ElSeverity ENUM('DEBUG', 'INFO', 'WARNING', 'ERROR', 'CRITICAL') DEFAULT 'ERROR',
    ElMessage TEXT NOT NULL,
    ElStackTrace TEXT,
    ElMetadata JSON,
    ElCreatedAt DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    
    INDEX idx_component (ElComponent),
    INDEX idx_created (ElCreatedAt),
    INDEX idx_severity (ElSeverity)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
COMMENT='Application error log';

-- ============================================================================
-- 2. FULL ALARM SYSTEM IMPLEMENTATION
-- ============================================================================

DELIMITER $$

DROP PROCEDURE IF EXISTS sp_check_alarms_v2$$
CREATE PROCEDURE sp_check_alarms_v2()
BEGIN
    DECLARE v_error_rate DECIMAL(10,2);
    DECLARE v_stuck_count INT;
    DECLARE v_avg_duration DECIMAL(10,2);
    DECLARE v_recent_updates INT;
    
    -- Check 1: High error rate
    SELECT IFNULL((SUM(RpErrorCount) / NULLIF(SUM(RpTokensProcessed), 0)) * 100, 0) INTO v_error_rate
    FROM RunnerProgress 
    WHERE RpRunnerName = 'pool_runner' 
      AND RpStartedAt > DATE_SUB(NOW(), INTERVAL 1 HOUR);
    
    IF v_error_rate > 10.0 THEN
        INSERT INTO AlarmHistory (AhAdKey, AhSeverity, AhMessage)
        SELECT AdKey, 'warning', CONCAT('High error rate: ', ROUND(v_error_rate, 2), '%')
        FROM AlarmDefinitions 
        WHERE AdName = 'pool_runner_high_error_rate' AND AdEnabled = TRUE;
    END IF;
    
    -- Check 2: Stuck runner
    SELECT COUNT(*) INTO v_stuck_count
    FROM RunnerProgress 
    WHERE RpRunnerName = 'pool_runner' 
      AND RpStatus = 'running' 
      AND RpStartedAt < DATE_SUB(NOW(), INTERVAL 2 HOUR);
    
    IF v_stuck_count > 0 THEN
        INSERT INTO AlarmHistory (AhAdKey, AhSeverity, AhMessage)
        SELECT AdKey, 'critical', CONCAT('Runner stuck: ', v_stuck_count, ' processes')
        FROM AlarmDefinitions 
        WHERE AdName = 'pool_runner_stuck' AND AdEnabled = TRUE;
    END IF;
    
    -- Check 3: Low throughput (only if we have data)
    SELECT IFNULL(AVG(PmDurationMs), 0) INTO v_avg_duration
    FROM PerformanceMetrics 
    WHERE PmRunnerName = 'pool_runner' 
      AND PmOperationType = 'batch_process_tokens' 
      AND PmTimestamp > DATE_SUB(NOW(), INTERVAL 1 HOUR);
    
    IF v_avg_duration > 5000.0 THEN
        INSERT INTO AlarmHistory (AhAdKey, AhSeverity, AhMessage)
        SELECT AdKey, 'warning', CONCAT('Low throughput: ', ROUND(v_avg_duration, 0), 'ms avg')
        FROM AlarmDefinitions 
        WHERE AdName = 'pool_runner_low_throughput' AND AdEnabled = TRUE;
    END IF;
    
    -- Check 4: No recent pool updates
    SELECT COUNT(*) INTO v_recent_updates
    FROM Pools 
    WHERE PoUpdatedAt > DATE_SUB(NOW(), INTERVAL 2 HOUR);
    
    IF v_recent_updates = 0 THEN
        INSERT INTO AlarmHistory (AhAdKey, AhSeverity, AhMessage)
        SELECT AdKey, 'critical', 'No pool updates in 2 hours'
        FROM AlarmDefinitions 
        WHERE AdName = 'no_recent_pool_updates' AND AdEnabled = TRUE;
    END IF;
    
    SELECT CONCAT('Checked 4 alarms - error_rate:', ROUND(v_error_rate, 2), '% stuck:', v_stuck_count, ' throughput:', ROUND(v_avg_duration, 0), 'ms updates:', v_recent_updates) AS Result;
END$$

DELIMITER ;

-- ============================================================================
-- 3. NOTIFICATION CONFIGURATION (Fixed - removed ScIsActive)
-- ============================================================================

SET @environment = 'production';
SET @modified_by = 'system';

INSERT IGNORE INTO SystemConfig (ScConfigKey, ScConfigValue, ScConfigType, ScDescription, ScIsSecret, ScEnvironment, ScLastModifiedBy, ScCreatedAt, ScUpdatedAt)
VALUES
('alert_email_enabled',      'false',                  'boolean', 'Enable email alerts',                        FALSE, @environment, @modified_by, NOW(), NOW()),
('alert_email_from',         'alerts@dexswapx.com',    'string',  'Alert email sender address',                 FALSE, @environment, @modified_by, NOW(), NOW()),
('alert_email_to',           'admin@example.com',      'string',  'Alert email recipient (comma-separated)',    FALSE, @environment, @modified_by, NOW(), NOW()),
('alert_slack_enabled',      'false',                  'boolean', 'Enable Slack alerts',                        FALSE, @environment, @modified_by, NOW(), NOW()),
('alert_slack_webhook',      '',                       'string',  'Slack webhook URL',                          TRUE,  @environment, @modified_by, NOW(), NOW()),
('alert_min_severity',       'warning',                'string',  'Minimum severity to send alerts (info/warning/critical)', FALSE, @environment, @modified_by, NOW(), NOW());

-- ============================================================================
-- 4. RATE LIMIT METRICS TABLE
-- ============================================================================

CREATE TABLE IF NOT EXISTS RateLimitMetrics (
    RlmKey BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    RlmProvider VARCHAR(50) NOT NULL,
    RlmEndpoint VARCHAR(200),
    RlmHitCount INT UNSIGNED DEFAULT 1,
    RlmCreatedAt DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    
    INDEX idx_provider_time (RlmProvider, RlmCreatedAt),
    INDEX idx_created (RlmCreatedAt)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
COMMENT='API rate limit hit tracking';

-- ============================================================================
-- 5. CONNECTION METRICS TABLE
-- ============================================================================

CREATE TABLE IF NOT EXISTS ConnectionMetrics (
    CmKey BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    CmActiveConnections INT UNSIGNED,
    CmIdleConnections INT UNSIGNED,
    CmWaitingQueries INT UNSIGNED,
    CmSlowQueries INT UNSIGNED,
    CmCreatedAt DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    
    INDEX idx_created (CmCreatedAt)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
COMMENT='Database connection pool metrics';

-- ============================================================================
-- 6. UPDATE EVENT SCHEDULER TO USE NEW ALARM PROCEDURE
-- ============================================================================

DROP EVENT IF EXISTS evt_check_alarms;
CREATE EVENT evt_check_alarms
ON SCHEDULE EVERY 5 MINUTE
DO
    CALL sp_check_alarms_v2();

-- ============================================================================
-- 7. ENHANCED CLEANUP PROCEDURE
-- ============================================================================

DROP PROCEDURE IF EXISTS sp_cleanup_old_metrics;

DELIMITER $$

CREATE PROCEDURE sp_cleanup_old_metrics()
BEGIN
    DECLARE v_retention_days INT;
    DECLARE v_deleted_pool_metrics INT;
    DECLARE v_deleted_perf_metrics INT;
    DECLARE v_deleted_progress INT;
    DECLARE v_deleted_errors INT;
    DECLARE v_deleted_rate_limit INT;
    DECLARE v_deleted_connections INT;
    DECLARE v_resolved_alarms INT;
    
    -- Get retention period from config
    SELECT CAST(ScConfigValue AS UNSIGNED) INTO v_retention_days
    FROM SystemConfig
    WHERE ScConfigKey = 'pr_metrics_retention_days'
    LIMIT 1;
    
    SET v_retention_days = IFNULL(v_retention_days, 30);
    
    -- Delete old pool pair metrics
    DELETE FROM PoolPairMetrics
    WHERE PpmTimestamp < DATE_SUB(NOW(), INTERVAL v_retention_days DAY);
    SET v_deleted_pool_metrics = ROW_COUNT();
    
    -- Delete old performance metrics
    DELETE FROM PerformanceMetrics
    WHERE PmTimestamp < DATE_SUB(NOW(), INTERVAL v_retention_days DAY);
    SET v_deleted_perf_metrics = ROW_COUNT();
    
    -- Delete old completed runner progress
    DELETE FROM RunnerProgress
    WHERE RpStatus IN ('completed', 'failed')
      AND RpCompletedAt < DATE_SUB(NOW(), INTERVAL v_retention_days DAY);
    SET v_deleted_progress = ROW_COUNT();
    
    -- Delete old error logs
    DELETE FROM ErrorLog
    WHERE ElCreatedAt < DATE_SUB(NOW(), INTERVAL v_retention_days DAY);
    SET v_deleted_errors = ROW_COUNT();
    
    -- Delete old rate limit metrics
    DELETE FROM RateLimitMetrics
    WHERE RlmCreatedAt < DATE_SUB(NOW(), INTERVAL v_retention_days DAY);
    SET v_deleted_rate_limit = ROW_COUNT();
    
    -- Delete old connection metrics
    DELETE FROM ConnectionMetrics
    WHERE CmCreatedAt < DATE_SUB(NOW(), INTERVAL v_retention_days DAY);
    SET v_deleted_connections = ROW_COUNT();
    
    -- Resolve old alarms
    UPDATE AlarmHistory
    SET AhResolvedAt = NOW()
    WHERE AhResolvedAt IS NULL
      AND AhTriggeredAt < DATE_SUB(NOW(), INTERVAL 7 DAY);
    SET v_resolved_alarms = ROW_COUNT();
      
    SELECT CONCAT(
        'Cleaned up metrics older than ', v_retention_days, ' days. ',
        'Deleted: ', v_deleted_pool_metrics, ' pool, ',
        v_deleted_perf_metrics, ' perf, ',
        v_deleted_progress, ' progress, ',
        v_deleted_errors, ' errors, ',
        v_deleted_rate_limit, ' rate_limit, ',
        v_deleted_connections, ' connections. ',
        'Resolved: ', v_resolved_alarms, ' alarms.'
    ) AS Result;
END$$

DELIMITER ;

-- ============================================================================
-- 8. CREATE TRIGGER FOR POOL PAIR METRICS (using existing columns)
-- ============================================================================

-- This trigger captures metrics when key pool fields are updated
DELIMITER $$

DROP TRIGGER IF EXISTS trg_pools_metrics_capture$$
CREATE TRIGGER trg_pools_metrics_capture
AFTER UPDATE ON Pools
FOR EACH ROW
BEGIN
    -- Only capture if significant fields changed and pr_track_pair_metrics is enabled
    IF (NEW.PoLiquidityUsd <> OLD.PoLiquidityUsd OR
        NEW.PoVolume24h <> OLD.PoVolume24h OR
        NEW.PoPriceChange24h <> OLD.PoPriceChange24h OR
        NEW.PoTxCount24h <> OLD.PoTxCount24h) THEN
        
        -- Check if tracking is enabled (default to true if config not found)
        IF (SELECT IFNULL(ScConfigValue, 'true') FROM SystemConfig WHERE ScConfigKey = 'pr_track_pair_metrics' LIMIT 1) = 'true' THEN
            INSERT INTO PoolPairMetrics (
                PpmPoKey,
                PpmPriceUsd,
                PpmLiquidityUsd,
                PpmVolume24h,
                PpmPriceChange24h,
                PpmTxCount24h
            ) VALUES (
                NEW.PoKey,
                NEW.PoPriceUsdToken0,  -- Using available price field
                NEW.PoLiquidityUsd,
                NEW.PoVolume24h,
                NEW.PoPriceChange24h,
                NEW.PoTxCount24h
            );
        END IF;
    END IF;
END$$

DELIMITER ;

-- ============================================================================
-- SUMMARY
-- ============================================================================

SELECT '✅ Critical Phase 1 Setup Complete!' AS Status;
SELECT 'Created ErrorLog table' AS Step1;
SELECT 'Created RateLimitMetrics table' AS Step2;
SELECT 'Created ConnectionMetrics table' AS Step3;
SELECT 'Implemented full sp_check_alarms_v2()' AS Step4;
SELECT 'Updated sp_cleanup_old_metrics() with detailed tracking' AS Step5;
SELECT 'Added notification config (6 new entries)' AS Step6;
SELECT 'Updated event scheduler' AS Step7;
SELECT 'Created trg_pools_metrics_capture trigger' AS Step8;

-- Verify tables were created
SELECT 
    TABLE_NAME, 
    TABLE_ROWS,
    CREATE_TIME
FROM information_schema.TABLES
WHERE TABLE_SCHEMA = 'DexSwapx'
  AND TABLE_NAME IN ('ErrorLog', 'RateLimitMetrics', 'ConnectionMetrics')
ORDER BY TABLE_NAME;
