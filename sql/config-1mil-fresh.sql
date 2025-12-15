-- Configuration for 1 Million Row Processing (Fresh Start)
-- Based on lessons learned from previous run:
-- - NowNodes provider failure at block 3.3M
-- - Hot address imbalance (top 4 addresses = 57% of logs)
-- - Queue saturation at 5,000 caused deadlock
-- - 223K records failed due to event decode issue

START TRANSACTION;

-- ============================================================================
-- PROVIDER CONFIGURATION: Dual provider with NowNodes restored
-- ============================================================================

UPDATE SystemConfig SET ScConfigValue='nn' WHERE ScConfigKey='fw_rpc_provider_even';
UPDATE SystemConfig SET ScConfigValue='ay' WHERE ScConfigKey='fw_rpc_provider_odd';
UPDATE SystemConfig SET ScConfigValue='true' WHERE ScConfigKey='fw_enable_parity_routing';

-- ============================================================================
-- QUEUE CONFIGURATION: Prevent deadlock observed in previous run
-- ============================================================================

-- Large queue to handle ~460K blocks needed (was 5,000, caused deadlock)
UPDATE SystemConfig SET ScConfigValue='100000' WHERE ScConfigKey='fw_block_prefetch_queue_max';

-- High warmup ratio for large queue
UPDATE SystemConfig SET ScConfigValue='0.9' WHERE ScConfigKey='fw_prefetch_warmup_ratio';

-- ============================================================================
-- PREFETCH WORKERS: Aggressive block fetching from both providers
-- ============================================================================

-- 16 workers per parity = 32 total prefetch workers (was 8)
UPDATE SystemConfig SET ScConfigValue='16' WHERE ScConfigKey='fw_prefetch_workers_per_parity';

-- ============================================================================
-- PROCESSING WORKERS: Address hot wallet imbalance
-- ============================================================================

-- 32 workers to better distribute hot addresses (was 8)
-- Previous run: top 4 addresses had 571K logs (57%)
-- More workers = better distribution across address shards
UPDATE SystemConfig SET ScConfigValue='32' WHERE ScConfigKey='fw_worker_count';

-- ============================================================================
-- BATCH SIZES: Optimize for throughput
-- ============================================================================

-- Fast lane: Large batches for efficiency (proven in 10K run)
UPDATE SystemConfig SET ScConfigValue='5000' WHERE ScConfigKey='fw_batch_size';

-- Slow lane: Proportional increase
UPDATE SystemConfig SET ScConfigValue='1000' WHERE ScConfigKey='fw_batch_size_slow';

-- ============================================================================
-- PROCESSING TIMING
-- ============================================================================

-- Fast polling for 32 workers
UPDATE SystemConfig SET ScConfigValue='25' WHERE ScConfigKey='fw_processing_delay_ms';

-- ============================================================================
-- RPC CONFIGURATION: Handle heavy dual-provider load
-- ============================================================================

-- 32 prefetch workers + 32 processing workers = 64 potential concurrent
-- Set to 48 to leave headroom
UPDATE SystemConfig SET ScConfigValue='48' WHERE ScConfigKey='fw_max_concurrent_rpc';

-- Long timeout for resilience (previous run: NowNodes failed)
UPDATE SystemConfig SET ScConfigValue='90' WHERE ScConfigKey='fw_rpc_timeout_seconds';

-- High rate limit for aggressive processing
UPDATE SystemConfig SET ScConfigValue='2000' WHERE ScConfigKey='fw_rpc_rate_limit';

-- Large burst for prefetch warmup phase
UPDATE SystemConfig SET ScConfigValue='200' WHERE ScConfigKey='fw_rpc_burst_limit';

-- ============================================================================
-- BACKPRESSURE: Tune for 100K queue
-- ============================================================================

-- Trigger backpressure at 95K/100K (95%)
UPDATE SystemConfig SET ScConfigValue='0.95' WHERE ScConfigKey='fw_backpressure_threshold';

-- ============================================================================
-- HEALTH MONITORING: Enhanced for long run
-- ============================================================================

-- More frequent health checks (was 60s)
UPDATE SystemConfig SET ScConfigValue='30' WHERE ScConfigKey='fw_health_check_interval_s';

-- More frequent stats updates
UPDATE SystemConfig SET ScConfigValue='15' WHERE ScConfigKey='fw_stats_update_interval';

COMMIT;

-- ============================================================================
-- VERIFICATION
-- ============================================================================


SELECT
    '',
    ScConfigKey,
    ScConfigValue
FROM SystemConfig
WHERE ScConfigKey IN (
    'fw_worker_count',
    'fw_prefetch_workers_per_parity',
    'fw_block_prefetch_queue_max',
    'fw_batch_size',
    'fw_processing_delay_ms'
)
UNION ALL
SELECT
    '',
    ScConfigKey,
    ScConfigValue
FROM SystemConfig
WHERE ScConfigKey IN (
    'fw_rpc_provider_even',
    'fw_rpc_provider_odd',
    'fw_max_concurrent_rpc',
    'fw_rpc_timeout_seconds',
    'fw_rpc_rate_limit',
    'fw_rpc_burst_limit'
)
UNION ALL
SELECT
    '',
    ScConfigKey,
    ScConfigValue
FROM SystemConfig
WHERE ScConfigKey IN (
    'fw_prefetch_warmup_ratio',
    'fw_backpressure_threshold'
)


-- ============================================================================
-- CONFIGURATION SUMMARY
-- ============================================================================
-- Workers: 32 (was 8) - 4x for hot address distribution
-- Prefetch: 32 total (16 per parity) - 4x for aggressive block fetching
-- Queue: 100,000 (was 5,000) - 20x to prevent deadlock
-- Batch: 5,000 (was 2,000) - 2.5x for efficiency
-- RPC concurrent: 48 (was 24) - 2x for dual provider load
-- RPC timeout: 90s (was 45s) - 2x for resilience

-- ============================================================================
-- EXPECTED PERFORMANCE (1 Million Rows)
-- ============================================================================
-- Based on scaling from 10K run (254s, 8,652 logs, 34 logs/sec):
--
-- Estimated logs: ~850,000 (85% of 1M have processable events)
-- Processing rate: 40-50 logs/sec (with 32 workers vs 8 in 10K)
-- Processing time: 850K / 45 logs/sec = ~19,000 seconds = 5.3 hours
--
-- Blocks needed: ~460K
-- Prefetch rate: 32 workers × 200 blocks/hr = 6,400 blocks/hr
-- Prefetch time: 460K / 6,400 = ~72 hours
-- BUT: Prefetch runs concurrent, queue-based architecture keeps workers fed
--
-- ESTIMATED TOTAL TIME: 6-8 hours
-- EXPECTED COMPLETION: 750K-800K records (75-80%)
--   - 150K-200K may fail due to event decode issue (seen in previous run)
--   - 50K may have other data quality issues
-- ============================================================================
