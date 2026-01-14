-- ============================================================================
-- CRITICAL MISSING PIECES - Phase 1 Implementation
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
    ElTimestamp DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    
    INDEX idx_component (ElComponent),
    INDEX idx_timestamp (ElTimestamp),
    INDEX idx_severity (ElSeverity)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
COMMENT='Application error log';

-- ============================================================================
-- 2. CHECK POOLS TABLE SCHEMA
-- ============================================================================

-- First, let's see what columns exist
SELECT 
    COLUMN_NAME,
    DATA_TYPE,
    IS_NULLABLE,
    COLUMN_DEFAULT
FROM information_schema.COLUMNS
WHERE TABLE_SCHEMA = 'DexSwapx' 
  AND TABLE_NAME = 'Pools'
ORDER BY ORDINAL_POSITION;

-- ============================================================================
-- 3. FULL ALARM SYSTEM IMPLEMENTATION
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
    SELECT (SUM(RpErrorCount) / NULLIF(SUM(RpTokensProcessed), 0)) * 100 INTO v_error_rate
    FROM RunnerProgress 
    WHERE RpRunnerName = 'pool_runner' 
      AND RpStartedAt > DATE_SUB(NOW(), INTERVAL 1 HOUR);
    
    IF v_error_rate > 10.0 THEN
        INSERT INTO AlarmHistory (AhAdKey, AhSeverity, AhMessage)
        SELECT AdKey, 'warning', CONCAT('High error rate: ', v_error_rate, '%')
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
    
    -- Check 3: Low throughput
    SELECT AVG(PmDurationMs) INTO v_avg_duration
    FROM PerformanceMetrics 
    WHERE PmRunnerName = 'pool_runner' 
      AND PmOperationType = 'batch_process_tokens' 
      AND PmTimestamp > DATE_SUB(NOW(), INTERVAL 1 HOUR);
    
    IF v_avg_duration > 5000.0 THEN
        INSERT INTO AlarmHistory (AhAdKey, AhSeverity, AhMessage)
        SELECT AdKey, 'warning', CONCAT('Low throughput: ', v_avg_duration, 'ms avg')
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
    
    SELECT CONCAT('Checked 4 alarms - error_rate:', v_error_rate, '% stuck:', v_stuck_count) AS Result;
END$$

DELIMITER ;

-- ============================================================================
-- 4. NOTIFICATION CONFIGURATION
-- ============================================================================

INSERT IGNORE INTO SystemConfig (ScConfigKey, ScConfigValue, ScConfigType, ScDescription, ScEnvironment, ScIsActive, ScCreatedAt, ScUpdatedAt)
VALUES
('alert_email_enabled',      'false',                  'boolean', 'Enable email alerts',                        'production', TRUE, NOW(), NOW()),
('alert_email_from',         'alerts@dexswapx.com',    'string',  'Alert email sender address',                 'production', TRUE, NOW(), NOW()),
('alert_email_to',           'admin@example.com',      'string',  'Alert email recipient (comma-separated)',    'production', TRUE, NOW(), NOW()),
('alert_slack_enabled',      'false',                  'boolean', 'Enable Slack alerts',                        'production', TRUE, NOW(), NOW()),
('alert_slack_webhook',      '',                       'string',  'Slack webhook URL',                          'production', TRUE, NOW(), NOW()),
('alert_min_severity',       'warning',                'string',  'Minimum severity to send alerts (info/warning/critical)', 'production', TRUE, NOW(), NOW());

-- ============================================================================
-- 5. RATE LIMIT METRICS TABLE
-- ============================================================================

CREATE TABLE IF NOT EXISTS RateLimitMetrics (
    RlmKey BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    RlmProvider VARCHAR(50) NOT NULL,
    RlmEndpoint VARCHAR(200),
    RlmHitCount INT UNSIGNED DEFAULT 1,
    RlmTimestamp DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    
    INDEX idx_provider_time (RlmProvider, RlmTimestamp),
    INDEX idx_timestamp (RlmTimestamp)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
COMMENT='API rate limit hit tracking';

-- ============================================================================
-- 6. CONNECTION METRICS TABLE
-- ============================================================================

CREATE TABLE IF NOT EXISTS ConnectionMetrics (
    CmKey BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    CmActiveConnections INT UNSIGNED,
    CmIdleConnections INT UNSIGNED,
    CmWaitingQueries INT UNSIGNED,
    CmSlowQueries INT UNSIGNED,
    CmTimestamp DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    
    INDEX idx_timestamp (CmTimestamp)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
COMMENT='Database connection pool metrics';

-- ============================================================================
-- 7. UPDATE EVENT SCHEDULER TO USE NEW ALARM PROCEDURE
-- ============================================================================

DROP EVENT IF EXISTS evt_check_alarms;
CREATE EVENT evt_check_alarms
ON SCHEDULE EVERY 5 MINUTE
DO
    CALL sp_check_alarms_v2();

-- ============================================================================
-- 8. ADD CLEANUP FOR NEW TABLES
-- ============================================================================

DROP PROCEDURE IF EXISTS sp_cleanup_old_metrics;

DELIMITER $$

CREATE PROCEDURE sp_cleanup_old_metrics()
BEGIN
    DECLARE v_retention_days INT;
    
    -- Get retention period from config
    SELECT CAST(ScConfigValue AS UNSIGNED) INTO v_retention_days
    FROM SystemConfig
    WHERE ScConfigKey = 'pr_metrics_retention_days'
    LIMIT 1;
    
    SET v_retention_days = IFNULL(v_retention_days, 30);
    
    -- Delete old pool pair metrics
    DELETE FROM PoolPairMetrics
    WHERE PpmTimestamp < DATE_SUB(NOW(), INTERVAL v_retention_days DAY);
    
    -- Delete old performance metrics
    DELETE FROM PerformanceMetrics
    WHERE PmTimestamp < DATE_SUB(NOW(), INTERVAL v_retention_days DAY);
    
    -- Delete old completed runner progress
    DELETE FROM RunnerProgress
    WHERE RpStatus IN ('completed', 'failed')
      AND RpCompletedAt < DATE_SUB(NOW(), INTERVAL v_retention_days DAY);
    
    -- Delete old error logs
    DELETE FROM ErrorLog
    WHERE ElTimestamp < DATE_SUB(NOW(), INTERVAL v_retention_days DAY);
    
    -- Delete old rate limit metrics
    DELETE FROM RateLimitMetrics
    WHERE RlmTimestamp < DATE_SUB(NOW(), INTERVAL v_retention_days DAY);
    
    -- Delete old connection metrics
    DELETE FROM ConnectionMetrics
    WHERE CmTimestamp < DATE_SUB(NOW(), INTERVAL v_retention_days DAY);
    
    -- Resolve old alarms
    UPDATE AlarmHistory
    SET AhResolvedAt = NOW()
    WHERE AhResolvedAt IS NULL
      AND AhTriggeredAt < DATE_SUB(NOW(), INTERVAL 7 DAY);
      
    SELECT CONCAT(
        'Cleaned up metrics older than ', v_retention_days, ' days',
        '. Resolved alarms older than 7 days.'
    ) AS Result;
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
SELECT 'Updated sp_cleanup_old_metrics()' AS Step5;
SELECT 'Added notification config' AS Step6;
SELECT 'Updated event scheduler' AS Step7;

-- Show Pools table schema for review
SELECT 'Pools Table Schema:' AS Info;
DESCRIBE Pools;
