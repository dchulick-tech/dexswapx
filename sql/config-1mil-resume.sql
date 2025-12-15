-- Configuration for 1 Million Row Run (RESUME with NowNodes Restored)
-- Purpose: Complete the remaining 709,475 records (71% remaining)
-- Current state: 290,525 completed, 447K blocked on fetch_tx, 223K failed
-- Missing blocks: 291,959 (63.2%)

START TRANSACTION;

-- ============================================================================
-- DUAL PROVIDER CONFIGURATION (NowNodes Restored)
-- ============================================================================

-- Restore dual-provider setup
UPDATE SystemConfig SET ScConfigValue='nn' WHERE ScConfigKey='fw_rpc_provider_even';
UPDATE SystemConfig SET ScConfigValue='ay' WHERE ScConfigKey='fw_rpc_provider_odd';

-- ============================================================================
-- QUEUE CONFIGURATION: Scale for 1M + recovery
-- ============================================================================

-- Large queue to buffer 292K missing blocks
UPDATE SystemConfig SET ScConfigValue='100000' WHERE ScConfigKey='fw_block_prefetch_queue_max';

-- High warmup ratio for large queue
UPDATE SystemConfig SET ScConfigValue='0.9' WHERE ScConfigKey='fw_prefetch_warmup_ratio';

-- ============================================================================
-- PREFETCH WORKERS: Aggressive fetching to catch up
-- ============================================================================

-- 16 workers per parity = 32 total (was 8 per parity)
UPDATE SystemConfig SET ScConfigValue='16' WHERE ScConfigKey='fw_prefetch_workers_per_parity';

-- ============================================================================
-- PROCESSING WORKERS: Address hot wallet imbalance
-- ============================================================================

-- 32 workers to distribute hot addresses better (was 8)
-- Top 4 addresses = 571K logs (57% of total)
UPDATE SystemConfig SET ScConfigValue='32' WHERE ScConfigKey='fw_worker_count';

-- ============================================================================
-- BATCH SIZES: Optimize throughput
-- ============================================================================

-- Fast lane: Keep at 2000 for high throughput
UPDATE SystemConfig SET ScConfigValue='2000' WHERE ScConfigKey='fw_batch_size';

-- Slow lane: Increase for efficiency
UPDATE SystemConfig SET ScConfigValue='1000' WHERE ScConfigKey='fw_batch_size_slow';

-- ============================================================================
-- PROCESSING TIMING
-- ============================================================================

-- Faster polling for 32 workers
UPDATE SystemConfig SET ScConfigValue='25' WHERE ScConfigKey='fw_processing_delay_ms';

-- ============================================================================
-- RPC CONFIGURATION: Handle dual provider load
-- ============================================================================

-- 32 prefetch workers + worker overhead = 48 concurrent
UPDATE SystemConfig SET ScConfigValue='48' WHERE ScConfigKey='fw_max_concurrent_rpc';

-- Longer timeout for large batch operations
UPDATE SystemConfig SET ScConfigValue='90' WHERE ScConfigKey='fw_rpc_timeout_seconds';

-- Higher rate limit for aggressive fetching
UPDATE SystemConfig SET ScConfigValue='2000' WHERE ScConfigKey='fw_rpc_rate_limit';

-- Large burst for prefetch startup
UPDATE SystemConfig SET ScConfigValue='150' WHERE ScConfigKey='fw_rpc_burst_limit';

-- ============================================================================
-- BACKPRESSURE: Tune for large queue
-- ============================================================================

-- High threshold for 100K queue (95K before backpressure)
UPDATE SystemConfig SET ScConfigValue='0.95' WHERE ScConfigKey='fw_backpressure_threshold';

COMMIT;

-- ============================================================================
-- VERIFICATION
-- ============================================================================

SELECT
    ScConfigKey,
    ScConfigValue,
    ScConfigDescription
FROM SystemConfig
WHERE ScConfigKey LIKE 'fw_%'
ORDER BY ScConfigKey;

-- ============================================================================
-- SUMMARY OF CHANGES
-- ============================================================================
-- Workers: 8 → 32 (4x for hot address distribution)
-- Prefetch workers: 8/parity → 16/parity (32 total)
-- Queue size: 5,000 → 100,000 (20x for 292K missing blocks)
-- Max concurrent RPC: 24 → 48 (2x for dual provider load)
-- RPC timeout: 45s → 90s (more resilience)
-- Batch size: 2,000 (unchanged, proven effective)
-- Processing delay: 50ms → 25ms (faster for 32 workers)

-- ============================================================================
-- EXPECTED PERFORMANCE
-- ============================================================================
-- Blocks to fetch: 291,959
-- Prefetch capacity: 32 workers × 200 blocks/hr = 6,400 blocks/hr
-- Block fetch time: ~46 hours (BUT runs concurrent with processing)
--
-- Logs to process: 709,475 remaining
-- Processing rate: 30-40 logs/sec (based on 10K run)
-- Processing time: ~5-6 hours
--
-- BOTTLENECK: Processing (not prefetch due to concurrent execution)
-- ESTIMATED COMPLETION: 5-6 hours
-- ============================================================================
