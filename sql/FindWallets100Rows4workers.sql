START TRANSACTION;

-- Workers: 4 total
UPDATE SystemConfig SET ScConfigValue='4' WHERE ScConfigKey='fw_worker_count';
UPDATE SystemConfig SET ScConfigValue='4' WHERE ScConfigKey='fw_max_workers';

-- Leave slots as-is (single slot that includes both parities is fine for this scale)
-- If you later shard the enqueuer, change fw_slots to 2 and run two processes with different fw_slot_id.
UPDATE SystemConfig SET ScConfigValue='1' WHERE ScConfigKey='fw_slots';
UPDATE SystemConfig SET ScConfigValue='0' WHERE ScConfigKey='fw_slot_id';

-- Prefetch core: slightly larger batches/queue for ~100 tx scope
UPDATE SystemConfig SET ScConfigValue='10'  WHERE ScConfigKey='fw_block_prefetch_batch_blocks';
UPDATE SystemConfig SET ScConfigValue='200000'  WHERE ScConfigKey='fw_block_prefetch_queue_max';
UPDATE SystemConfig SET ScConfigValue='300' WHERE ScConfigKey='fw_block_prefetch_backoff_ms';
UPDATE SystemConfig SET ScConfigValue='3'   WHERE ScConfigKey='fw_block_prefetch_max_retries';
UPDATE SystemConfig SET ScConfigValue='1'   WHERE ScConfigKey='fw_block_prefetch_enabled';
UPDATE SystemConfig SET ScConfigValue='2' WHERE ScConfigKey='fw_tx_nn_workers';
UPDATE SystemConfig SET ScConfigValue='2' WHERE ScConfigKey='fw_tx_ay_workers';
UPDATE SystemConfig SET ScConfigValue='2' WHERE ScConfigKey='fw_block_prefetch_workers_per_parity';

-- Enqueuer cadence: scan a bit more each tick, slightly quicker cadence
UPDATE SystemConfig SET ScConfigValue='200' WHERE ScConfigKey='fw_block_scan_limit';
UPDATE SystemConfig SET ScConfigValue='200' WHERE ScConfigKey='fw_block_scan_interval_ms';

-- Window & in-progress caps: enough to cover ~100 tx quickly without runaway memory
UPDATE SystemConfig SET ScConfigValue='40' WHERE ScConfigKey='fw_block_prefetch_window';
UPDATE SystemConfig SET ScConfigValue='20' WHERE ScConfigKey='fw_max_inprogress_blocks';
UPDATE SystemConfig SET ScConfigValue='0'  WHERE ScConfigKey='fw_need_tx_backlog_cap';

-- Provider parity & failover (fix typo: 'ay' -> 'al' for Alchemy)
UPDATE SystemConfig SET ScConfigValue='nn'   WHERE ScConfigKey='fw_parity_even';  -- NowNodes
UPDATE SystemConfig SET ScConfigValue='ay'   WHERE ScConfigKey='fw_parity_odd';   -- Alchemy
UPDATE SystemConfig SET ScConfigValue='true' WHERE ScConfigKey='fw_failover_enabled';
UPDATE SystemConfig SET ScConfigValue='5'    WHERE ScConfigKey='fw_provider_cooldown_s';

-- Disable heavy features (they were set to true previously)
UPDATE SystemConfig SET ScConfigValue='false' WHERE ScConfigKey='fw_enable_traces';
UPDATE SystemConfig SET ScConfigValue='false' WHERE ScConfigKey='fw_enable_deep_processing';
UPDATE SystemConfig SET ScConfigValue='false' WHERE ScConfigKey='fw_blockraw_enabled';

-- Logging / metrics: keep DEBUG if you’re still tuning; INFO reduces chatter/overhead
UPDATE SystemConfig SET ScConfigValue='INFO' WHERE ScConfigKey='log_level';
UPDATE SystemConfig SET ScConfigValue='15'   WHERE ScConfigKey='fw_progress_log_interval';
UPDATE SystemConfig SET ScConfigValue='20'   WHERE ScConfigKey='fw_metrics_log_interval_sec';

COMMIT;
