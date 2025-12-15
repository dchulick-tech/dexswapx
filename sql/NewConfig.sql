USE DexSwapx;

SET @environment = 'production';
SET @modified_by = 'acg';

-- ============================================================================
-- COMPLETE SYSTEM CONFIG WITH RUNNER PREFIXES
-- ============================================================================

INSERT IGNORE INTO SystemConfig (ScConfigKey, ScConfigValue, ScConfigType, ScDescription, ScIsSecret, ScEnvironment, ScLastModifiedBy, ScCreatedAt, ScUpdatedAt) VALUES

-- ============================================================================
-- GLOBAL API CONFIGURATION (Baseline for all APIs)
-- ============================================================================
('api_timeout', '30', 'number', 'Global API request timeout in seconds', FALSE, @environment, @modified_by, NOW(), NOW()),
('api_max_retries', '5', 'number', 'Global maximum API retry attempts', FALSE, @environment, @modified_by, NOW(), NOW()),
('api_rate_limit_per_minute', '60', 'number', 'Global API rate limit per minute', FALSE, @environment, @modified_by, NOW(), NOW()),
('api_backoff_base', '0.5', 'number', 'Global API retry backoff base multiplier', FALSE, @environment, @modified_by, NOW(), NOW()),
('api_backoff_jitter', '0.25', 'number', 'Global API retry backoff jitter factor', FALSE, @environment, @modified_by, NOW(), NOW()),
('api_burst_multiplier', '2', 'number', 'Global API burst multiplier for rate limiting', FALSE, @environment, @modified_by, NOW(), NOW()),
('api_cache_enabled', 'true', 'boolean', 'Global API response caching enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('api_cache_ttl_seconds', '10.0', 'number', 'Global API cache TTL in seconds', FALSE, @environment, @modified_by, NOW(), NOW()),
('api_cache_capacity', '256', 'number', 'Global API cache maximum capacity', FALSE, @environment, @modified_by, NOW(), NOW()),
('api_max_concurrency', '10', 'number', 'Global API maximum concurrent requests', FALSE, @environment, @modified_by, NOW(), NOW()),
('api_user_agent', 'DexSwapX/2.0.0', 'string', 'Global API user agent string', FALSE, @environment, @modified_by, NOW(), NOW()),
('api_enable_metrics', 'true', 'boolean', 'Global API metrics collection enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('api_log_requests', 'false', 'boolean', 'Global API request logging enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('api_log_responses', 'false', 'boolean', 'Global API response logging enabled', FALSE, @environment, @modified_by, NOW(), NOW()),

-- ============================================================================
-- NOWNODES (Blockchain RPC) CONFIGURATION
-- ============================================================================
('nn_rpc_url', 'https://ftm-sonic.nownodes.io', 'string', 'NowNodes RPC endpoint URL', FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_api_key', 'e6c6739f-bd94-4c40-9e16-3f22e8f75e3e', 'string', 'NowNodes API key for RPC calls', TRUE, @environment, @modified_by, NOW(), NOW()),
('nn_timeout', '30', 'number', 'NowNodes request timeout in seconds', FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_max_retries', '5', 'number', 'NowNodes maximum retry attempts', FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_max_concurrency', '10', 'number', 'NowNodes maximum concurrent requests', FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_chunk_size', '1280', 'number', 'NowNodes chunk size for batch requests', FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_rate_limit_per_minute', '100', 'number', 'NowNodes rate limit per minute', FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_backoff_base', '0.5', 'number', 'NowNodes retry backoff base multiplier', FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_backoff_jitter', '0.25', 'number', 'NowNodes retry backoff jitter factor', FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_cache_enabled', 'true', 'boolean', 'NowNodes response caching enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_cache_ttl_seconds', '5.0', 'number', 'NowNodes cache TTL in seconds', FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_enabled', 'true', 'boolean', 'NowNodes service enabled', FALSE, @environment, @modified_by, NOW(), NOW()),

-- ============================================================================
-- DEXSCREENER CONFIGURATION
-- ============================================================================
('dex_base_url', 'https://api.dexscreener.com', 'string', 'DexScreener API base URL', FALSE, @environment, @modified_by, NOW(), NOW()),
('dex_chain_id', 'sonic', 'string', 'DexScreener chain identifier', FALSE, @environment, @modified_by, NOW(), NOW()),
('dex_chain_dexid', 'swapx', 'string', 'DexScreener DEX identifier', FALSE, @environment, @modified_by, NOW(), NOW()),
('dex_chain_number', '146', 'number', 'DexScreener blockchain chain number', FALSE, @environment, @modified_by, NOW(), NOW()),
('dex_timeout', '30', 'number', 'DexScreener request timeout in seconds', FALSE, @environment, @modified_by, NOW(), NOW()),
('dex_max_retries', '3', 'number', 'DexScreener maximum retry attempts', FALSE, @environment, @modified_by, NOW(), NOW()),
('dex_rate_limit_per_minute', '30', 'number', 'DexScreener rate limit per minute', FALSE, @environment, @modified_by, NOW(), NOW()),
('dex_backoff_base', '0.5', 'number', 'DexScreener retry backoff base multiplier', FALSE, @environment, @modified_by, NOW(), NOW()),
('dex_backoff_jitter', '0.25', 'number', 'DexScreener retry backoff jitter factor', FALSE, @environment, @modified_by, NOW(), NOW()),
('dex_cache_enabled', 'true', 'boolean', 'DexScreener response caching enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('dex_cache_ttl_seconds', '60.0', 'number', 'DexScreener cache TTL in seconds', FALSE, @environment, @modified_by, NOW(), NOW()),
('dex_enabled', 'true', 'boolean', 'DexScreener service enabled', FALSE, @environment, @modified_by, NOW(), NOW()),

-- ============================================================================
-- LIVECOINWATCH CONFIGURATION
-- ============================================================================
('lcw_base_url', 'https://api.livecoinwatch.com', 'string', 'LiveCoinWatch API base URL', FALSE, @environment, @modified_by, NOW(), NOW()),
('lcw_api_key', '3683ad5e-ad0d-49ab-9669-983576621dbe', 'string', 'LiveCoinWatch API key', TRUE, @environment, @modified_by, NOW(), NOW()),
('lcw_timeout', '120', 'number', 'LiveCoinWatch request timeout in seconds', FALSE, @environment, @modified_by, NOW(), NOW()),
('lcw_max_retries', '3', 'number', 'LiveCoinWatch maximum retry attempts', FALSE, @environment, @modified_by, NOW(), NOW()),
('lcw_rate_limit_per_minute', '20', 'number', 'LiveCoinWatch rate limit per minute', FALSE, @environment, @modified_by, NOW(), NOW()),
('lcw_backoff_base', '0.5', 'number', 'LiveCoinWatch retry backoff base multiplier', FALSE, @environment, @modified_by, NOW(), NOW()),
('lcw_backoff_jitter', '0.25', 'number', 'LiveCoinWatch retry backoff jitter factor', FALSE, @environment, @modified_by, NOW(), NOW()),
('lcw_max_concurrency', '5', 'number', 'LiveCoinWatch maximum concurrent requests', FALSE, @environment, @modified_by, NOW(), NOW()),
('lcw_cache_enabled', 'true', 'boolean', 'LiveCoinWatch response caching enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('lcw_cache_ttl_seconds', '3600.0', 'number', 'LiveCoinWatch cache TTL in seconds', FALSE, @environment, @modified_by, NOW(), NOW()),
('lcw_enabled', 'true', 'boolean', 'LiveCoinWatch service enabled', FALSE, @environment, @modified_by, NOW(), NOW()),

-- ============================================================================
-- POOL RUNNER (pr_) CONFIGURATION
-- ============================================================================
('pr_enabled', 'true', 'boolean', 'Pool runner enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_batch_size', '10', 'number', 'Pool runner batch size for processing tokens/pools', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_cycle_interval', '300', 'number', 'Pool runner cycle interval in seconds', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_continuous_enabled', 'true', 'boolean', 'Pool runner continuous mode enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_continuous_interval', '360', 'number', 'Pool runner continuous mode interval in seconds', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_timeout', '600', 'number', 'Pool runner operation timeout in seconds', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_max_retries', '3', 'number', 'Pool runner maximum retry attempts', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_max_parallel_tokens', '5', 'number', 'Pool runner maximum parallel token processing', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_max_parallel_pools', '3', 'number', 'Pool runner maximum parallel pool processing', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_enable_lcw_sync', 'true', 'boolean', 'Pool runner LiveCoinWatch synchronization enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_enable_dex_sync', 'true', 'boolean', 'Pool runner DexScreener synchronization enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_token_processing_enabled', 'true', 'boolean', 'Pool runner token processing enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_pool_processing_enabled', 'true', 'boolean', 'Pool runner pool processing enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_progress_report_interval', '60', 'number', 'Pool runner progress report interval in seconds', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_dry_run_enabled', 'false', 'boolean', 'Pool runner dry run mode enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_detailed_logging_enabled', 'false', 'boolean', 'Pool runner detailed logging enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_performance_monitoring_enabled', 'true', 'boolean', 'Pool runner performance monitoring enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_max_cycles', '0', 'number', 'Pool runner maximum cycles (0 = unlimited)', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_checkpoint_interval', '50', 'number', 'Pool runner checkpoint interval (every N tokens)', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_dry_run_enabled', 'false', 'boolean', 'System-wide dry run mode (no database writes)', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_health_check_interval', '300', 'number', 'System health check interval in seconds', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_metrics_enabled', 'true', 'boolean', 'System metrics collection enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_debug_enabled', 'false', 'boolean', 'System debug mode enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_logging_level', 'INFO', 'string', 'System logging level (DEBUG, INFO, WARNING, ERROR)', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_logging_file_path', 'logs/dexswapx.log', 'string', 'Log file path for file logging', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_logging_detailed_enabled', 'false', 'boolean', 'Detailed debug logging enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_logging_batch_detailed_enabled', 'false', 'boolean', 'Detailed batch-by-batch logging enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_logging_to_db_enabled', 'false', 'boolean', 'Database logging enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_logging_console_enabled', 'true', 'boolean', 'Console logging enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_logging_file_enabled', 'true', 'boolean', 'File logging enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_logging_max_file_size', '10485760', 'number', 'Maximum log file size in bytes (10MB)', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_logging_buffer_size', '20000', 'number', 'Log buffer size for performance', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_monitoring_performance_enabled', 'true', 'boolean', 'Performance monitoring enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_monitoring_health_checks_enabled', 'true', 'boolean', 'Health checks monitoring enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_monitoring_metrics_interval', '60', 'number', 'Metrics collection interval in seconds', FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_monitoring_show_eta', 'true', 'boolean', 'Show estimated time of arrival in progress reports', FALSE, @environment, @modified_by, NOW(), NOW()),

-- ============================================================================
-- POOL TRANSACTION RUNNER (ptr_) CONFIGURATION  
-- ============================================================================
('ptx_enabled', 'true', 'boolean', 'Pool transaction runner enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_batch_size', '1000', 'number', 'Pool transaction runner wallet batch size', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_cycle_interval', '120', 'number', 'Pool transaction runner cycle interval in seconds', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_continuous_enabled', 'true', 'boolean', 'Pool transaction runner continuous mode enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_timeout', '3600', 'number', 'Pool transaction runner operation timeout in seconds', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_max_retries', '5', 'number', 'Pool transaction runner maximum retry attempts', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_max_parallel_wallets', '5', 'number', 'Pool transaction runner maximum parallel wallet processing', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_wallet_scan_chunk_size', '1280', 'number', 'Pool transaction runner blockchain scanning chunk size', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_max_blocks_per_request', '1000000', 'number', 'Pool transaction runner maximum blocks per RPC request', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_max_logs_per_batch', '50000', 'number', 'Pool transaction runner maximum logs per batch', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_wallet_discovery_enabled', 'true', 'boolean', 'Pool transaction runner wallet discovery enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_transaction_analysis_enabled', 'true', 'boolean', 'Pool transaction runner transaction analysis enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_balance_tracking_enabled', 'true', 'boolean', 'Pool transaction runner balance tracking enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_portfolio_analysis_enabled', 'true', 'boolean', 'Pool transaction runner portfolio analysis enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_checkpoint_interval', '50000', 'number', 'Pool transaction runner checkpoint interval (every N blocks)', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_progress_report_interval', '30', 'number', 'Pool transaction runner progress report interval in seconds', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_dry_run_enabled', 'false', 'boolean', 'Pool transaction runner dry run mode enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_detailed_logging_enabled', 'false', 'boolean', 'Pool transaction runner detailed logging enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_performance_monitoring_enabled', 'true', 'boolean', 'Pool transaction runner performance monitoring enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_resume_enabled', 'true', 'boolean', 'Pool transaction runner resume functionality enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_update_state_every_blocks', '100000', 'number', 'Pool transaction runner update state every N blocks', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_max_cycles', '0', 'number', 'Pool transaction runner maximum cycles (0 = unlimited)', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_dry_run_enabled', 'false', 'boolean', 'System-wide dry run mode (no database writes)', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_health_check_interval', '300', 'number', 'System health check interval in seconds', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_metrics_enabled', 'true', 'boolean', 'System metrics collection enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_debug_enabled', 'false', 'boolean', 'System debug mode enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_logging_level', 'INFO', 'string', 'System logging level (DEBUG, INFO, WARNING, ERROR)', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_logging_file_path', 'logs/dexswapx.log', 'string', 'Log file path for file logging', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_logging_detailed_enabled', 'false', 'boolean', 'Detailed debug logging enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_logging_batch_detailed_enabled', 'false', 'boolean', 'Detailed batch-by-batch logging enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_logging_to_db_enabled', 'false', 'boolean', 'Database logging enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_logging_console_enabled', 'true', 'boolean', 'Console logging enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_logging_file_enabled', 'true', 'boolean', 'File logging enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_logging_max_file_size', '10485760', 'number', 'Maximum log file size in bytes (10MB)', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_logging_buffer_size', '20000', 'number', 'Log buffer size for performance', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_monitoring_performance_enabled', 'true', 'boolean', 'Performance monitoring enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_monitoring_health_checks_enabled', 'true', 'boolean', 'Health checks monitoring enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_monitoring_metrics_interval', '60', 'number', 'Metrics collection interval in seconds', FALSE, @environment, @modified_by, NOW(), NOW()),
('ptx_monitoring_show_eta', 'true', 'boolean', 'Show estimated time of arrival in progress reports', FALSE, @environment, @modified_by, NOW(), NOW()),

-- ============================================================================
-- SYSTEM & DATABASE CONFIGURATION
-- ============================================================================
('blockchain_chain_id', '146', 'number', 'Blockchain chain ID (Sonic)', FALSE, @environment, @modified_by, NOW(), NOW()),
('db_pool_size', '15', 'number', 'Database connection pool size', FALSE, @environment, @modified_by, NOW(), NOW()),
('db_max_overflow', '30', 'number', 'Database connection pool max overflow', FALSE, @environment, @modified_by, NOW(), NOW()),
('db_timeout', '30', 'number', 'Database operation timeout in seconds', FALSE, @environment, @modified_by, NOW(), NOW()),
('db_max_retries', '3', 'number', 'Database operation maximum retry attempts', FALSE, @environment, @modified_by, NOW(), NOW()),
('db_use_stored_procedures', 'true', 'boolean', 'Database stored procedures enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('processing_delay_ms', '100', 'number', 'Processing delay in milliseconds', FALSE, @environment, @modified_by, NOW(), NOW()),
('processing_sync_delay_ms', '10', 'number', 'Sync delay in milliseconds', FALSE, @environment, @modified_by, NOW(), NOW()),

-- ============================================================================
-- VALIDATIONS CONFIGURATION
-- ============================================================================
('validation_address_pattern', "r'^0x[a-fA-F0-9]{40}$'", 'string', 'Ethereum address validation pattern', FALSE, @environment, @modified_by, NOW(), NOW()),
('validation_symbol_pattern', "r'^[A-Za-z0-9_-]{1,100}$'", 'string', 'Token symbol validation pattern', FALSE, @environment, @modified_by, NOW(), NOW()),
('validation_max_address_length', '42', 'number', 'Maximum address length', FALSE, @environment, @modified_by, NOW(), NOW()),
('validation_max_token_name_length', '255', 'number', 'Maximum token name length', FALSE, @environment, @modified_by, NOW(), NOW()),
('validation_max_token_symbol_length', '100', 'number', 'Maximum token symbol length', FALSE, @environment, @modified_by, NOW(), NOW()),
('validation_max_decimals', '77', 'number', 'Maximum token decimals', FALSE, @environment, @modified_by, NOW(), NOW()),

-- ============================================================================
-- Alarm CONFIGURATION
-- ============================================================================
('alarm_interval_seconds', '60', 'number', 'Maximum token decimals', FALSE, @environment, @modified_by, NOW(), NOW()),
('alarm_low_activity_window_m', '15', 'number', 'Maximum token decimals', FALSE, @environment, @modified_by, NOW(), NOW()),
('alarm_low_activity_min_count', '5', 'number', 'Maximum token decimals', FALSE, @environment, @modified_by, NOW(), NOW()),
('alarm_p95_latency_ms', '1200', 'number', 'Maximum token decimals', FALSE, @environment, @modified_by, NOW(), NOW()),
-- ============================================================================
-- FEATURE TOGGLES (Global)
-- ============================================================================
('feature_abi_retrieval_enabled', 'true', 'boolean', 'ABI retrieval feature enabled', FALSE, @environment, @modified_by, NOW(), NOW()),
('feature_caching_enabled', 'true', 'boolean', 'Caching feature enabled globally', FALSE, @environment, @modified_by, NOW(), NOW())

AS new
ON DUPLICATE KEY UPDATE
    ScConfigValue = new.ScConfigValue,
    ScDescription = new.ScDescription,
    ScIsSecret = new.ScIsSecret,
    ScUpdatedAt = NOW();