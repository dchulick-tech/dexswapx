START TRANSACTION;

-- 🧠 Worker settings (8 total for 200K rows)
UPDATE SystemConfig SET ScConfigValue='8' WHERE ScConfigKey='fw_worker_count';
UPDATE SystemConfig SET ScConfigValue='8' WHERE ScConfigKey='fw_max_workers';

-- ✅ Keep both parities under one slot (for balanced load)
UPDATE SystemConfig SET ScConfigValue='1' WHERE ScConfigKey='fw_slots';
UPDATE SystemConfig SET ScConfigValue='0' WHERE ScConfigKey='fw_slot_id';

-- ⚙️ Prefetch core (larger windows for 200K scope)
-- Increased block batch and queue depth for higher throughput.
UPDATE SystemConfig SET ScConfigValue='25'  WHERE ScConfigKey='fw_block_prefetch_batch_blocks';
UPDATE SystemConfig SET ScConfigValue='100' WHERE ScConfigKey='fw_block_prefetch_queue_max';
UPDATE SystemConfig SET ScConfigValue='250' WHERE ScConfigKey='fw_block_prefetch_backoff_ms';
UPDATE SystemConfig SET ScConfigValue='4'   WHERE ScConfigKey='fw_block_prefetch_max_retries';
UPDATE SystemConfig SET ScConfigValue='1'   WHERE ScConfigKey='fw_block_prefetch_enabled';

-- 🕒 Enqueuer cadence (scan more per tick; moderate interval)
UPDATE SystemConfig SET ScConfigValue='500' WHERE ScConfigKey='fw_block_scan_limit';
UPDATE SystemConfig SET ScConfigValue='300' WHERE ScConfigKey='fw_block_scan_interval_ms';

-- 🚀 Prefetch window & concurrency caps
-- Allow more inflight blocks since you have more workers and bigger datasets.
UPDATE SystemConfig SET ScConfigValue='100' WHERE ScConfigKey='fw_block_prefetch_window';
UPDATE SystemConfig SET ScConfigValue='50'  WHERE ScConfigKey='fw_max_inprogress_blocks';
UPDATE SystemConfig SET ScConfigValue='0'   WHERE ScConfigKey='fw_need_tx_backlog_cap';

-- 🌐 Provider setup (NowNodes + Alchemy)
UPDATE SystemConfig SET ScConfigValue='nn'   WHERE ScConfigKey='fw_parity_even';  -- NowNodes
UPDATE SystemConfig SET ScConfigValue='ay'   WHERE ScConfigKey='fw_parity_odd';   -- Alchemy
UPDATE SystemConfig SET ScConfigValue='true' WHERE ScConfigKey='fw_failover_enabled';
UPDATE SystemConfig SET ScConfigValue='5'    WHERE ScConfigKey='fw_provider_cooldown_s';

-- 🧩 Feature flags: keep heavy ones off until stable at 8 workers
UPDATE SystemConfig SET ScConfigValue='false' WHERE ScConfigKey='fw_enable_traces';
UPDATE SystemConfig SET ScConfigValue='false' WHERE ScConfigKey='fw_enable_deep_processing';
UPDATE SystemConfig SET ScConfigValue='false' WHERE ScConfigKey='fw_blockraw_enabled';

-- 📊 Logging / Metrics balance
-- INFO mode trims log spam and keeps CPU free for MySQL and RPC threads.
UPDATE SystemConfig SET ScConfigValue='INFO' WHERE ScConfigKey='log_level';
UPDATE SystemConfig SET ScConfigValue='20'   WHERE ScConfigKey='fw_progress_log_interval';
UPDATE SystemConfig SET ScConfigValue='30'   WHERE ScConfigKey='fw_metrics_log_interval_sec';

COMMIT;
