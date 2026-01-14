USE DexSwapx;

-- Pool Runner specific configs
INSERT INTO SystemConfig (ScConfigKey, ScConfigValue, ScConfigType, ScDescription, ScEnvironment) 
VALUES 
    ('pr_enabled', 'true', 'boolean', 'Enable pool runner', 'production'),
    ('pr_interval_sec', '300', 'number', 'Pool runner interval in seconds', 'production'),
    ('pr_batch_size', '10', 'number', 'Pool runner batch size', 'production'),
    ('pr_max_retries', '3', 'number', 'Pool runner max retries', 'production')
ON DUPLICATE KEY UPDATE 
    ScConfigValue = VALUES(ScConfigValue),
    ScUpdatedAt = CURRENT_TIMESTAMP;

-- DexScreener API configs
INSERT INTO SystemConfig (ScConfigKey, ScConfigValue, ScConfigType, ScDescription, ScEnvironment) 
VALUES 
    ('dex_enabled', 'true', 'boolean', 'Enable DexScreener API', 'production'),
    ('dex_api_base_url', 'https://api.dexscreener.com', 'string', 'DexScreener API base URL', 'production'),
    ('dex_timeout_ms', '30000', 'number', 'DexScreener API timeout in milliseconds', 'production')
ON DUPLICATE KEY UPDATE 
    ScConfigValue = VALUES(ScConfigValue),
    ScUpdatedAt = CURRENT_TIMESTAMP;

-- Verify all required keys now exist
SELECT 'Required Configs Check' as status;
SELECT ScConfigKey, ScConfigValue, ScConfigType 
FROM SystemConfig 
WHERE ScConfigKey IN (
    'pr_enabled', 'pr_interval_sec', 'pr_batch_size', 'pr_max_retries',
    'gb_chain_id', 'gb_chain_dexid', 'gb_chain_number',
    'dex_enabled', 'dex_api_base_url', 'dex_timeout_ms'
)
ORDER BY ScConfigKey;
