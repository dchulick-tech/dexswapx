-- 10 ROWS

START TRANSACTION;

-- Worker model (you’re launching with --workers 2; keep internal caps small too)
UPDATE SystemConfig SET ScConfigValue='2'    WHERE ScConfigKey='fw_worker_count';
UPDATE SystemConfig SET ScConfigValue='2'    WHERE ScConfigKey='fw_max_workers';

-- Prefetch core (small batches/queues so logs are easy to read)
UPDATE SystemConfig SET ScConfigValue='1'    WHERE ScConfigKey='fw_block_prefetch_enabled';
UPDATE SystemConfig SET ScConfigValue='5'    WHERE ScConfigKey='fw_block_prefetch_batch_blocks';
UPDATE SystemConfig SET ScConfigValue='50'   WHERE ScConfigKey='fw_block_prefetch_queue_max';
UPDATE SystemConfig SET ScConfigValue='500'  WHERE ScConfigKey='fw_block_prefetch_backoff_ms';
UPDATE SystemConfig SET ScConfigValue='3'    WHERE ScConfigKey='fw_block_prefetch_max_retries';

-- Enqueuer cadence (find a few blocks quickly, then idle)
UPDATE SystemConfig SET ScConfigValue='100'  WHERE ScConfigKey='fw_block_scan_limit';
UPDATE SystemConfig SET ScConfigValue='250'  WHERE ScConfigKey='fw_block_scan_interval_ms';

-- Prefetch window & in-progress caps (keeps DB lean in the test)
UPDATE SystemConfig SET ScConfigValue='50'   WHERE ScConfigKey='fw_prefetch_window_blocks';
UPDATE SystemConfig SET ScConfigValue='50'   WHERE ScConfigKey='fw_blockfetch_max_in_progress';

-- Provider parity & fast hedging for small run
UPDATE SystemConfig SET ScConfigValue='nn'   WHERE ScConfigKey='fw_parity_even';
UPDATE SystemConfig SET ScConfigValue='ay'   WHERE ScConfigKey='fw_parity_odd';
UPDATE SystemConfig SET ScConfigValue='true' WHERE ScConfigKey='fw_failover_enabled';
UPDATE SystemConfig SET ScConfigValue='10'   WHERE ScConfigKey='fw_provider_cooldown_s';

-- Leases & jitter (quick recovery if a worker crashes)
UPDATE SystemConfig SET ScConfigValue='60'   WHERE ScConfigKey='fw_blockfetch_lease_s';
UPDATE SystemConfig SET ScConfigValue='60'   WHERE ScConfigKey='fw_tx_worker_lease_s';
UPDATE SystemConfig SET ScConfigValue='400'  WHERE ScConfigKey='fw_startup_jitter_ms';

-- Backpressure (make pauses observable in a tiny test)
UPDATE SystemConfig SET ScConfigValue='true' WHERE ScConfigKey='fw_backpressure_enabled';
UPDATE SystemConfig SET ScConfigValue='200'  WHERE ScConfigKey='fw_backpressure_max_need_tx_proc';

-- Bulk writes (smaller chunks for clearer logs)
UPDATE SystemConfig SET ScConfigValue='200'  WHERE ScConfigKey='fw_tx_bulk_chunk_size';
UPDATE SystemConfig SET ScConfigValue='200'  WHERE ScConfigKey='fw_blocks_write_chunk_size';
UPDATE SystemConfig SET ScConfigValue='2'    WHERE ScConfigKey='fw_db_session_flush_mode';

-- Lane batch sizes (keep per-lane work small)
UPDATE SystemConfig SET ScConfigValue='100'  WHERE ScConfigKey='fw_batch_size_decode';
UPDATE SystemConfig SET ScConfigValue='50'   WHERE ScConfigKey='fw_batch_size_tx_proc';
UPDATE SystemConfig SET ScConfigValue='50'   WHERE ScConfigKey='fw_batch_size_trace';

-- Keep expensive features off for smoke
UPDATE SystemConfig SET ScConfigValue='false' WHERE ScConfigKey='fw_enable_traces';
UPDATE SystemConfig SET ScConfigValue='false' WHERE ScConfigKey='fw_enable_deep_processing';
UPDATE SystemConfig SET ScConfigValue='false' WHERE ScConfigKey='fw_blockraw_enabled';

-- Logging & metrics (you also pass --log-file DEBUG; set config too)
UPDATE SystemConfig SET ScConfigValue='DEBUG' WHERE ScConfigKey='log_level';
UPDATE SystemConfig SET ScConfigValue='10'    WHERE ScConfigKey='fw_progress_log_interval';
UPDATE SystemConfig SET ScConfigValue='15'    WHERE ScConfigKey='fw_metrics_log_interval_sec';

COMMIT;
