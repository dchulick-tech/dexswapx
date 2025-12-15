-- Configuration for 100,000 Row Processing
-- Based on 10K results: 254s, 34 logs/sec, 48% wallet hit rate
-- Target: ~25-30 minutes, handle worker imbalance

START TRANSACTION;

-- CORE WORKERS: 16 (was 8)
-- Reason: Worker imbalance in 10K showed Worker 1 at 59%. More workers = better distribution
UPDATE SystemConfig SET ScConfigValue='16' WHERE ScConfigKey='fw_worker_count';

-- PREFETCH QUEUE: 20,000 (was 5,000)
-- Reason: 100K rows → ~50K blocks expected. 20K buffer = 40% capacity for safety
UPDATE SystemConfig SET ScConfigValue='20000' WHERE ScConfigKey='fw_block_prefetch_queue_max';

-- PREFETCH WORKERS PER PARITY: 8 (was 4)
-- Reason: More concurrent RPC fetches to keep 20K queue filled
UPDATE SystemConfig SET ScConfigValue='8' WHERE ScConfigKey='fw_prefetch_workers_per_parity';

-- BATCH SIZE (FAST LANE): 5,000 (was 2,000)
-- Reason: Larger batches = fewer DB round trips. 10K showed good stability with 2K
UPDATE SystemConfig SET ScConfigValue='5000' WHERE ScConfigKey='fw_batch_size';

-- BATCH SIZE (SLOW LANE): 1,000 (was 500)
-- Reason: Scale proportionally with fast lane
UPDATE SystemConfig SET ScConfigValue='1000' WHERE ScConfigKey='fw_batch_size_slow';

-- PROCESSING DELAY: 25ms (was 50ms)
-- Reason: Faster polling for 16 workers with larger batches
UPDATE SystemConfig SET ScConfigValue='25' WHERE ScConfigKey='fw_processing_delay_ms';

-- WARMUP RATIO: 0.85 (was 0.8)
-- Reason: Larger queue benefits from slightly higher warmup threshold
UPDATE SystemConfig SET ScConfigValue='0.85' WHERE ScConfigKey='fw_prefetch_warmup_ratio';

-- RPC TIMEOUT: 45 seconds (was 30)
-- Reason: More workers = more concurrent RPC calls. Allow more time under load
UPDATE SystemConfig SET ScConfigValue='45' WHERE ScConfigKey='fw_rpc_timeout_seconds';

-- MAX CONCURRENT RPC: 24 (was 16)
-- Reason: 8 prefetch workers per parity = 16 total, add 50% headroom
UPDATE SystemConfig SET ScConfigValue='24' WHERE ScConfigKey='fw_max_concurrent_rpc';

-- BACKPRESSURE THRESHOLD: 0.9 (was 0.8)
-- Reason: Larger queue can handle higher fill before backpressure
UPDATE SystemConfig SET ScConfigValue='0.9' WHERE ScConfigKey='fw_backpressure_threshold';

COMMIT;

-- Verify configuration
SELECT
    ScConfigKey,
    ScConfigValue,
    ScConfigDescription
FROM SystemConfig
WHERE ScConfigKey LIKE 'fw_%'
ORDER BY ScConfigKey;
