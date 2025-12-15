-- CORRECTED Configuration for 1 Million Row Processing
-- Fixes: Wrong config key names in previous version

START TRANSACTION;

-- ============================================================================
-- CORE WORKER CONFIGURATION
-- ============================================================================

-- 32 processing workers
UPDATE SystemConfig SET ScConfigValue='32' WHERE ScConfigKey='fw_worker_count';

-- Increase max workers cap (was 8, preventing scale)
UPDATE SystemConfig SET ScConfigValue='32' WHERE ScConfigKey='fw_max_workers';

-- ============================================================================
-- BLOCK PREFETCH CONFIGURATION
-- ============================================================================

-- CRITICAL: Large queue to prevent deadlock
UPDATE SystemConfig SET ScConfigValue='100000' WHERE ScConfigKey='fw_block_prefetch_queue_max';

-- CORRECTED KEY NAME: fw_block_prefetch_workers_per_parity (NOT fw_prefetch_workers_per_parity)
-- 16 prefetch workers per parity = 32 total
UPDATE SystemConfig SET ScConfigValue='16' WHERE ScConfigKey='fw_block_prefetch_workers_per_parity';

-- High warmup ratio
UPDATE SystemConfig SET ScConfigValue='0.9' WHERE ScConfigKey='fw_prefetch_warmup_ratio';

-- ============================================================================
-- TX WORKER CONFIGURATION (IMPORTANT - was only 2 per provider!)
-- ============================================================================

-- Increase TX workers for NowNodes (was 2)
UPDATE SystemConfig SET ScConfigValue='16' WHERE ScConfigKey='fw_tx_nn_workers';

-- Increase TX workers for Alchemy (was 2)
UPDATE SystemConfig SET ScConfigValue='16' WHERE ScConfigKey='fw_tx_ay_workers';

-- ============================================================================
-- DUAL PROVIDER CONFIGURATION
-- ============================================================================

UPDATE SystemConfig SET ScConfigValue='nn' WHERE ScConfigKey='fw_rpc_provider_even';
UPDATE SystemConfig SET ScConfigValue='ay' WHERE ScConfigKey='fw_rpc_provider_odd';
UPDATE SystemConfig SET ScConfigValue='true' WHERE ScConfigKey='fw_enable_parity_routing';

-- ============================================================================
-- BATCH SIZE CONFIGURATION
-- ============================================================================

UPDATE SystemConfig SET ScConfigValue='5000' WHERE ScConfigKey='fw_batch_size';
UPDATE SystemConfig SET ScConfigValue='1000' WHERE ScConfigKey='fw_batch_size_slow';

-- ============================================================================
-- PROCESSING TIMING
-- ============================================================================

UPDATE SystemConfig SET ScConfigValue='25' WHERE ScConfigKey='fw_processing_delay_ms';

-- ============================================================================
-- RPC CONFIGURATION
-- ============================================================================

UPDATE SystemConfig SET ScConfigValue='48' WHERE ScConfigKey='fw_max_concurrent_rpc';
UPDATE SystemConfig SET ScConfigValue='90' WHERE ScConfigKey='fw_rpc_timeout_seconds';
UPDATE SystemConfig SET ScConfigValue='2000' WHERE ScConfigKey='fw_rpc_rate_limit';
UPDATE SystemConfig SET ScConfigValue='200' WHERE ScConfigKey='fw_rpc_burst_limit';

-- ============================================================================
-- BACKPRESSURE CONFIGURATION
-- ============================================================================

UPDATE SystemConfig SET ScConfigValue='0.95' WHERE ScConfigKey='fw_backpressure_threshold';

-- ============================================================================
-- HEALTH MONITORING
-- ============================================================================

UPDATE SystemConfig SET ScConfigValue='30' WHERE ScConfigKey='fw_health_check_interval_s';
UPDATE SystemConfig SET ScConfigValue='15' WHERE ScConfigKey='fw_stats_update_interval';

-- ============================================================================
-- STALE CLAIM RECOVERY
-- ============================================================================

UPDATE SystemConfig SET ScConfigValue='30' WHERE ScConfigKey='fw_stale_claim_minutes';

COMMIT;

-- ============================================================================
-- VERIFICATION
-- ============================================================================

SELECT '========== CONFIGURATION SUMMARY ==========' as '';
SELECT CONCAT('Processing workers: ', ScConfigValue) as '' FROM SystemConfig WHERE ScConfigKey='fw_worker_count';
SELECT CONCAT('Max workers cap: ', ScConfigValue) as '' FROM SystemConfig WHERE ScConfigKey='fw_max_workers';
SELECT CONCAT('Prefetch workers (per parity): ', ScConfigValue) as '' FROM SystemConfig WHERE ScConfigKey='fw_block_prefetch_workers_per_parity';
SELECT CONCAT('TX workers NowNodes: ', ScConfigValue) as '' FROM SystemConfig WHERE ScConfigKey='fw_tx_nn_workers';
SELECT CONCAT('TX workers Alchemy: ', ScConfigValue) as '' FROM SystemConfig WHERE ScConfigKey='fw_tx_ay_workers';
SELECT CONCAT('Queue size: ', ScConfigValue) as '' FROM SystemConfig WHERE ScConfigKey='fw_block_prefetch_queue_max';
SELECT CONCAT('Batch size (fast): ', ScConfigValue) as '' FROM SystemConfig WHERE ScConfigKey='fw_batch_size';
SELECT CONCAT('Max concurrent RPC: ', ScConfigValue) as '' FROM SystemConfig WHERE ScConfigKey='fw_max_concurrent_rpc';
SELECT '' as '';
SELECT '========== EXPECTED WORKERS ==========' as '';
SELECT 'Processing workers: 32' as '';
SELECT 'Prefetch workers: 32 (16 even + 16 odd)' as '';
SELECT 'TX workers: 32 (16 nn + 16 ay)' as '';
SELECT 'TOTAL WORKERS: 96' as '';
