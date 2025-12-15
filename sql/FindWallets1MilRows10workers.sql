START TRANSACTION;

-- Workers: 4 total
UPDATE SystemConfig SET ScConfigValue='20' WHERE ScConfigKey='fw_worker_count';
UPDATE SystemConfig SET ScConfigValue='20' WHERE ScConfigKey='fw_max_workers';

-- Leave slots as-is (single slot that includes both parities is fine for this scale)
-- If you later shard the enqueuer, change fw_slots to 2 and run two processes with different fw_slot_id.
UPDATE SystemConfig SET ScConfigValue='1' WHERE ScConfigKey='fw_slots';
UPDATE SystemConfig SET ScConfigValue='0' WHERE ScConfigKey='fw_slot_id';
UPDATE SystemConfig SET ScConfigValue='36000' WHERE ScConfigKey='fw_prefetch_warmup_timeout_s';    
UPDATE SystemConfig SET ScConfigValue='1.0' WHERE ScConfigKey='fw_prefetch_warmup_ratio';
UPDATE SystemConfig SET ScConfigValue='15' WHERE ScConfigKey='fw_tx_nn_workers';
UPDATE SystemConfig SET ScConfigValue='15' WHERE ScConfigKey='fw_tx_ay_workers';
UPDATE SystemConfig SET ScConfigValue='15' WHERE ScConfigKey='fw_block_prefetch_workers_per_parity';

-- Prefetch core: slightly larger batches/queue for ~100 tx scope
UPDATE SystemConfig SET ScConfigValue = '2000000' WHERE ScConfigKey = 'fw_block_prefetch_queue_max';
UPDATE SystemConfig SET ScConfigValue = '100'   WHERE ScConfigKey = 'fw_block_prefetch_batch_blocks';
UPDATE SystemConfig SET ScConfigValue = '500'   WHERE ScConfigKey = 'fw_block_prefetch_backoff_ms';
UPDATE SystemConfig SET ScConfigValue='3'   WHERE ScConfigKey='fw_block_prefetch_max_retries';
UPDATE SystemConfig SET ScConfigValue='1'   WHERE ScConfigKey='fw_block_prefetch_enabled';

UPDATE SystemConfig SET ScConfigValue = '2000000'  WHERE ScConfigKey = 'fw_block_prefetch_window';
UPDATE SystemConfig SET ScConfigValue = '4000'  WHERE ScConfigKey = 'fw_max_inprogress_blocks';

UPDATE SystemConfig SET ScConfigValue = '4000'  WHERE ScConfigKey = 'fw_prefetch_window_blocks';
UPDATE SystemConfig SET ScConfigValue = '4000'  WHERE ScConfigKey = 'fw_blockfetch_max_in_progress';

UPDATE SystemConfig SET ScConfigValue = '20000' WHERE ScConfigKey = 'fw_block_scan_limit';
UPDATE SystemConfig SET ScConfigValue = '500'   WHERE ScConfigKey = 'fw_block_scan_interval_ms';

UPDATE SystemConfig SET ScConfigValue = 'true'    WHERE ScConfigKey = 'fw_backpressure_enabled';
UPDATE SystemConfig SET ScConfigValue = '100000'  WHERE ScConfigKey = 'fw_backpressure_max_need_tx_proc';

UPDATE SystemConfig SET ScConfigValue = '200' WHERE ScConfigKey = 'fw_tx_fetch_batch_size';

UPDATE SystemConfig SET ScConfigValue = '120' WHERE ScConfigKey = 'fw_event_indexer_every_s';
UPDATE SystemConfig SET ScConfigValue = '120' WHERE ScConfigKey = 'fw_func_idx_every_s';
UPDATE SystemConfig SET ScConfigValue = '3.0' WHERE ScConfigKey = 'fw_prefetch_flush_every_s';
COMMIT;
