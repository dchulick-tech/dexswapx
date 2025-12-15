START TRANSACTION;

-- 1. CRITICAL FIX — Match seed limit to queue max
UPDATE SystemConfig SET ScConfigValue = '180' WHERE ScConfigKey = 'fw_prefetch_initial_seed_limit';

-- 2. Queue + scan settings
UPDATE SystemConfig SET ScConfigValue = '90' WHERE ScConfigKey = 'fw_block_prefetch_queue_max';
UPDATE SystemConfig SET ScConfigValue = '2000' WHERE ScConfigKey = 'fw_block_scan_limit';

-- 3. Prefetch window (fine as-is)
UPDATE SystemConfig SET ScConfigValue = '0' WHERE ScConfigKey = 'fw_block_prefetch_window';
UPDATE SystemConfig SET ScConfigValue = '0' WHERE ScConfigKey = 'fw_prefetch_window_blocks';

-- 4. Scan interval
UPDATE SystemConfig SET ScConfigValue = '1000' WHERE ScConfigKey = 'fw_block_scan_interval_ms';

-- 5. Backpressure off
UPDATE SystemConfig SET ScConfigValue = 'false' WHERE ScConfigKey = 'fw_backpressure_enabled';

-- 6. BlockFetch throttling
UPDATE SystemConfig SET ScConfigValue = '90' WHERE ScConfigKey = 'fw_blockfetch_max_in_progress';
UPDATE SystemConfig SET ScConfigValue = '90' WHERE ScConfigKey = 'fw_max_inprogress_blocks';

-- 7. Prefetch worker counts
UPDATE SystemConfig SET ScConfigValue = '2' WHERE ScConfigKey = 'fw_block_prefetch_workers_per_parity';

-- 8. TX workers
UPDATE SystemConfig SET ScConfigValue = '2' WHERE ScConfigKey = 'fw_tx_nn_workers';
UPDATE SystemConfig SET ScConfigValue = '2' WHERE ScConfigKey = 'fw_tx_ay_workers';

-- 9. Batch size
UPDATE SystemConfig SET ScConfigValue = '180' WHERE ScConfigKey = 'fw_block_prefetch_batch_blocks';

-- 10. General worker counts
UPDATE SystemConfig SET ScConfigValue = '4' WHERE ScConfigKey = 'fw_worker_count';
UPDATE SystemConfig SET ScConfigValue = '4' WHERE ScConfigKey = 'fw_max_workers';

COMMIT;
