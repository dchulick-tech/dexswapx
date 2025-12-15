-- Configuration for 1 Million Row Processing (Fresh Start)
-- Optimized based on lessons learned from previous runs:
--   10K run: 254s, 8,652 logs, 34 logs/sec - SUCCESS
--   1M attempt: Failed at 29% due to NowNodes provider + queue saturation
--
-- Key improvements:
--   1. Massive queue (100K) to prevent deadlock
--   2. More workers (32) to handle hot address imbalance
--   3. Aggressive prefetch (32 workers) to stay ahead
--   4. Higher RPC limits for dual provider load

START TRANSACTION;

-- ============================================================================
-- CORE WORKER CONFIGURATION
-- ============================================================================

-- 32 processing workers (was 8)
-- Reason: Top 4 addresses = 57% of logs in previous run
-- More workers = better distribution across address shards
UPDATE SystemConfig SET ScConfigValue='32' WHERE ScConfigKey='fw_worker_count';

-- ============================================================================
-- BLOCK PREFETCH CONFIGURATION
-- ============================================================================

-- CRITICAL: Large queue to prevent deadlock (was 5,000, caused failure)
-- 1M rows = ~460K blocks needed
-- 100K queue = 21.7% buffer with safety margin
UPDATE SystemConfig SET ScConfigValue='100000' WHERE ScConfigKey='fw_block_prefetch_queue_max';

-- 16 prefetch workers per parity = 32 total (was 4 per parity = 8 total)
-- Aggressive block fetching to keep queue full
UPDATE SystemConfig SET ScConfigValue='16' WHERE ScConfigKey='fw_prefetch_workers_per_parity';

-- High warmup ratio for large queue (don't start processing until 90% full)
UPDATE SystemConfig SET ScConfigValue='0.9' WHERE ScConfigKey='fw_prefetch_warmup_ratio';

-- ============================================================================
-- DUAL PROVIDER CONFIGURATION
-- ============================================================================

-- NowNodes for even blocks (restored and working)
UPDATE SystemConfig SET ScConfigValue='nn' WHERE ScConfigKey='fw_rpc_provider_even';

-- Alchemy for odd blocks
UPDATE SystemConfig SET ScConfigValue='ay' WHERE ScConfigKey='fw_rpc_provider_odd';

-- Enable parity-based routing
UPDATE SystemConfig SET ScConfigValue='true' WHERE ScConfigKey='fw_enable_parity_routing';

-- ============================================================================
-- BATCH SIZE CONFIGURATION
-- ============================================================================

-- Fast lane: 5,000 (was 2,000)
-- Larger batches = fewer DB round trips
UPDATE SystemConfig SET ScConfigValue='5000' WHERE ScConfigKey='fw_batch_size';

-- Slow lane: 1,000 (was 500)
UPDATE SystemConfig SET ScConfigValue='1000' WHERE ScConfigKey='fw_batch_size_slow';

-- ============================================================================
-- PROCESSING TIMING
-- ============================================================================

-- 25ms polling delay (was 50ms)
-- Faster for 32 workers
UPDATE SystemConfig SET ScConfigValue='25' WHERE ScConfigKey='fw_processing_delay_ms';

-- ============================================================================
-- RPC CONFIGURATION
-- ============================================================================

-- Max concurrent RPC: 48 (was 24)
-- 32 prefetch workers + 32 processing workers = need headroom
UPDATE SystemConfig SET ScConfigValue='48' WHERE ScConfigKey='fw_max_concurrent_rpc';

-- RPC timeout: 90 seconds (was 45s)
-- More resilience for provider failures
UPDATE SystemConfig SET ScConfigValue='90' WHERE ScConfigKey='fw_rpc_timeout_seconds';

-- Rate limit: 2,000 requests/sec (was 1,000)
-- Aggressive processing for 1M scale
UPDATE SystemConfig SET ScConfigValue='2000' WHERE ScConfigKey='fw_rpc_rate_limit';

-- Burst limit: 200 (was 50)
-- Large bursts during prefetch warmup
UPDATE SystemConfig SET ScConfigValue='200' WHERE ScConfigKey='fw_rpc_burst_limit';

-- ============================================================================
-- BACKPRESSURE CONFIGURATION
-- ============================================================================

-- Trigger backpressure at 95% queue full (95K/100K)
UPDATE SystemConfig SET ScConfigValue='0.95' WHERE ScConfigKey='fw_backpressure_threshold';

-- ============================================================================
-- HEALTH MONITORING
-- ============================================================================

-- Health check every 30 seconds (was 60s)
UPDATE SystemConfig SET ScConfigValue='30' WHERE ScConfigKey='fw_health_check_interval_s';

-- Stats update every 15 seconds (was 30s)
UPDATE SystemConfig SET ScConfigValue='15' WHERE ScConfigKey='fw_stats_update_interval';

-- ============================================================================
-- STALE CLAIM RECOVERY
-- ============================================================================

-- Stale claim timeout: 30 minutes (default, good for stop/restart)
-- Claims older than 30 min are automatically recovered
UPDATE SystemConfig SET ScConfigValue='30' WHERE ScConfigKey='fw_stale_claim_minutes';

COMMIT;

-- ============================================================================
-- VERIFICATION
-- ============================================================================

SELECT
    CONCAT('========== ', 'CONFIGURATION SUMMARY', ' ==========') as info
UNION ALL
SELECT CONCAT('Workers: ', ScConfigValue) FROM SystemConfig WHERE ScConfigKey='fw_worker_count'
UNION ALL
SELECT CONCAT('Prefetch workers (per parity): ', ScConfigValue) FROM SystemConfig WHERE ScConfigKey='fw_prefetch_workers_per_parity'
UNION ALL
SELECT CONCAT('Queue size: ', ScConfigValue) FROM SystemConfig WHERE ScConfigKey='fw_block_prefetch_queue_max'
UNION ALL
SELECT CONCAT('Batch size (fast): ', ScConfigValue) FROM SystemConfig WHERE ScConfigKey='fw_batch_size'
UNION ALL
SELECT CONCAT('Processing delay: ', ScConfigValue, 'ms') FROM SystemConfig WHERE ScConfigKey='fw_processing_delay_ms'
UNION ALL
SELECT CONCAT('Max concurrent RPC: ', ScConfigValue) FROM SystemConfig WHERE ScConfigKey='fw_max_concurrent_rpc'
UNION ALL
SELECT CONCAT('RPC timeout: ', ScConfigValue, 's') FROM SystemConfig WHERE ScConfigKey='fw_rpc_timeout_seconds'
UNION ALL
SELECT CONCAT('Provider (even): ', ScConfigValue) FROM SystemConfig WHERE ScConfigKey='fw_rpc_provider_even'
UNION ALL
SELECT CONCAT('Provider (odd): ', ScConfigValue) FROM SystemConfig WHERE ScConfigKey='fw_rpc_provider_odd'
UNION ALL
SELECT CONCAT('Warmup ratio: ', ScConfigValue) FROM SystemConfig WHERE ScConfigKey='fw_prefetch_warmup_ratio'
UNION ALL
SELECT CONCAT('Backpressure threshold: ', ScConfigValue) FROM SystemConfig WHERE ScConfigKey='fw_backpressure_threshold';

-- ============================================================================
-- DETAILED SETTINGS
-- ============================================================================

SELECT
    ScConfigKey,
    ScConfigValue,
    ScConfigDescription
FROM SystemConfig
WHERE ScConfigKey IN (
    'fw_worker_count',
    'fw_prefetch_workers_per_parity',
    'fw_block_prefetch_queue_max',
    'fw_prefetch_warmup_ratio',
    'fw_batch_size',
    'fw_batch_size_slow',
    'fw_processing_delay_ms',
    'fw_rpc_provider_even',
    'fw_rpc_provider_odd',
    'fw_max_concurrent_rpc',
    'fw_rpc_timeout_seconds',
    'fw_rpc_rate_limit',
    'fw_rpc_burst_limit',
    'fw_backpressure_threshold',
    'fw_health_check_interval_s',
    'fw_stats_update_interval',
    'fw_stale_claim_minutes'
)
ORDER BY ScConfigKey;
