-- ============================================================================
-- VERIFICATION SCRIPT - Test All New Features
-- ============================================================================
USE DexSwapx;

SELECT '════════════════════════════════════════════════════════════' AS '';
SELECT '  VERIFICATION: Critical Features Installation' AS '';
SELECT '════════════════════════════════════════════════════════════' AS '';

-- ============================================================================
-- 1. CHECK TABLES CREATED
-- ============================================================================

SELECT '
1. TABLES CREATED' AS '';

SELECT 
    TABLE_NAME AS 'Table',
    TABLE_ROWS AS 'Rows',
    ROUND((DATA_LENGTH + INDEX_LENGTH) / 1024 / 1024, 2) AS 'Size_MB',
    CREATE_TIME AS 'Created'
FROM information_schema.TABLES
WHERE TABLE_SCHEMA = 'DexSwapx'
  AND TABLE_NAME IN (
      'ErrorLog', 
      'RateLimitMetrics', 
      'ConnectionMetrics',
      'PerformanceMetrics',
      'RunnerProgress',
      'PoolPairMetrics',
      'AlarmDefinitions',
      'AlarmHistory'
  )
ORDER BY TABLE_NAME;

-- ============================================================================
-- 2. CHECK SYSTEM CONFIG ENTRIES
-- ============================================================================

SELECT '
2. NEW SYSTEM CONFIG ENTRIES' AS '';

SELECT 
    ScConfigKey AS 'Key',
    ScConfigValue AS 'Value',
    ScConfigType AS 'Type',
    ScDescription AS 'Description'
FROM SystemConfig
WHERE ScConfigKey IN (
    'alert_email_enabled',
    'alert_email_from',
    'alert_email_to',
    'alert_slack_enabled',
    'alert_slack_webhook',
    'alert_min_severity',
    'pr_track_pair_metrics'
)
ORDER BY ScConfigKey;

-- ============================================================================
-- 3. CHECK STORED PROCEDURES
-- ============================================================================

SELECT '
3. STORED PROCEDURES' AS '';

SELECT 
    ROUTINE_NAME AS 'Procedure',
    CREATED AS 'Created',
    LAST_ALTERED AS 'Modified'
FROM information_schema.ROUTINES
WHERE ROUTINE_SCHEMA = 'DexSwapx'
  AND ROUTINE_TYPE = 'PROCEDURE'
  AND ROUTINE_NAME IN (
      'sp_check_alarms_v2',
      'sp_cleanup_old_metrics',
      'sp_get_runner_stats'
  )
ORDER BY ROUTINE_NAME;

-- ============================================================================
-- 4. CHECK TRIGGERS
-- ============================================================================

SELECT '
4. TRIGGERS' AS '';

SELECT 
    TRIGGER_NAME AS 'Trigger',
    EVENT_MANIPULATION AS 'Event',
    EVENT_OBJECT_TABLE AS 'Table',
    ACTION_TIMING AS 'Timing'
FROM information_schema.TRIGGERS
WHERE TRIGGER_SCHEMA = 'DexSwapx'
  AND TRIGGER_NAME IN (
      'trg_pools_metrics_capture',
      'trg_runner_progress_stale'
  )
ORDER BY TRIGGER_NAME;

-- ============================================================================
-- 5. CHECK EVENT SCHEDULER
-- ============================================================================

SELECT '
5. SCHEDULED EVENTS' AS '';

SELECT 
    EVENT_NAME AS 'Event',
    EVENT_DEFINITION AS 'Definition',
    INTERVAL_VALUE AS 'Interval',
    INTERVAL_FIELD AS 'Unit',
    STATUS AS 'Status',
    LAST_EXECUTED AS 'Last_Run'
FROM information_schema.EVENTS
WHERE EVENT_SCHEMA = 'DexSwapx'
  AND EVENT_NAME IN (
      'evt_check_alarms',
      'evt_cleanup_metrics_daily'
  )
ORDER BY EVENT_NAME;

-- ============================================================================
-- 6. CHECK RUNNER PROGRESS DATA
-- ============================================================================

SELECT '
6. RECENT RUNNER EXECUTIONS' AS '';

SELECT 
    RpRunId AS 'Run_ID',
    RpStatus AS 'Status',
    RpStartedAt AS 'Started',
    RpCompletedAt AS 'Completed',
    RpTokensProcessed AS 'Tokens',
    RpErrorCount AS 'Errors',
    TIMESTAMPDIFF(SECOND, RpStartedAt, RpCompletedAt) AS 'Duration_Sec'
FROM RunnerProgress
WHERE RpRunnerName = 'pool_runner'
ORDER BY RpStartedAt DESC
LIMIT 5;

-- ============================================================================
-- 7. CHECK PERFORMANCE METRICS
-- ============================================================================

SELECT '
7. PERFORMANCE METRICS' AS '';

SELECT 
    PmOperationType AS 'Operation',
    COUNT(*) AS 'Count',
    ROUND(AVG(PmDurationMs), 0) AS 'Avg_Ms',
    ROUND(MIN(PmDurationMs), 0) AS 'Min_Ms',
    ROUND(MAX(PmDurationMs), 0) AS 'Max_Ms',
    SUM(PmRecordsProcessed) AS 'Total_Records',
    SUM(PmErrorCount) AS 'Total_Errors'
FROM PerformanceMetrics
WHERE PmRunnerName = 'pool_runner'
GROUP BY PmOperationType
ORDER BY COUNT(*) DESC;

-- ============================================================================
-- 8. TEST ALARM SYSTEM
-- ============================================================================

SELECT '
8. TEST ALARM SYSTEM' AS '';

CALL sp_check_alarms_v2();

SELECT 
    ad.AdName AS 'Alarm',
    ad.AdSeverity AS 'Severity',
    COUNT(ah.AhKey) AS 'Trigger_Count',
    MAX(ah.AhTriggeredAt) AS 'Last_Triggered'
FROM AlarmDefinitions ad
LEFT JOIN AlarmHistory ah ON ah.AhAdKey = ad.AdKey
WHERE ad.AdEnabled = TRUE
GROUP BY ad.AdKey, ad.AdName, ad.AdSeverity
ORDER BY ad.AdSeverity DESC, ad.AdName;

-- ============================================================================
-- 9. CHECK ERROR LOGS
-- ============================================================================

SELECT '
9. ERROR LOGS (if any)' AS '';

SELECT 
    ElComponent AS 'Component',
    ElSeverity AS 'Severity',
    LEFT(ElMessage, 100) AS 'Message_Preview',
    ElCreatedAt AS 'Created'
FROM ErrorLog
ORDER BY ElCreatedAt DESC
LIMIT 5;

-- ============================================================================
-- 10. POOL PAIR METRICS
-- ============================================================================

SELECT '
10. POOL PAIR METRICS' AS '';

SELECT 
    COUNT(*) AS 'Total_Metrics',
    COUNT(DISTINCT PpmPoKey) AS 'Unique_Pools',
    MIN(PpmTimestamp) AS 'Earliest',
    MAX(PpmTimestamp) AS 'Latest',
    ROUND(AVG(PpmLiquidityUsd), 2) AS 'Avg_Liquidity_USD',
    ROUND(AVG(PpmVolume24h), 2) AS 'Avg_Volume_24h'
FROM PoolPairMetrics;

-- ============================================================================
-- SUMMARY
-- ============================================================================

SELECT '
════════════════════════════════════════════════════════════' AS '';
SELECT '  VERIFICATION COMPLETE' AS '';
SELECT '════════════════════════════════════════════════════════════' AS '';

SELECT 
    CASE 
        WHEN (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = 'DexSwapx' AND TABLE_NAME = 'ErrorLog') = 1
        THEN '✅ ErrorLog table exists'
        ELSE '❌ ErrorLog table missing'
    END AS 'Check_1';

SELECT 
    CASE 
        WHEN (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = 'DexSwapx' AND ROUTINE_NAME = 'sp_check_alarms_v2') = 1
        THEN '✅ Alarm system installed'
        ELSE '❌ Alarm system missing'
    END AS 'Check_2';

SELECT 
    CASE 
        WHEN (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = 'DexSwapx' AND TRIGGER_NAME = 'trg_pools_metrics_capture') = 1
        THEN '✅ Pool metrics trigger installed'
        ELSE '❌ Pool metrics trigger missing'
    END AS 'Check_3';

SELECT 
    CASE 
        WHEN (SELECT COUNT(*) FROM SystemConfig WHERE ScConfigKey LIKE 'alert_%') >= 5
        THEN '✅ Notification config installed'
        ELSE '❌ Notification config missing'
    END AS 'Check_4';

SELECT 
    CASE 
        WHEN (SELECT COUNT(*) FROM PerformanceMetrics WHERE PmRunnerName = 'pool_runner') > 0
        THEN '✅ Performance metrics being collected'
        ELSE '⚠️  No performance metrics yet (run pool_runner)'
    END AS 'Check_5';
