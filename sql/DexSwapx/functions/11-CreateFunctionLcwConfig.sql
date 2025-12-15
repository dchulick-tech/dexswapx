-- ============================================================================
-- LIVE COIN WATCH AND CONFIGURATION FUNCTIONS
-- ============================================================================

USE DexSwapx;

DELIMITER $$

-- ============================================================================
-- Live Coin Watch specific functions
-- ============================================================================

-- Get Live Coin Watch price delta function
CREATE FUNCTION fn_get_lcw_price_delta(
    token_key BIGINT UNSIGNED,
    delta_period ENUM('hour', 'day', 'week', 'month', 'quarter', 'year')
) RETURNS DECIMAL(8,6)
READS SQL DATA
DETERMINISTIC
COMMENT 'Get Live Coin Watch price delta for specific period'
BEGIN
    DECLARE delta_value DECIMAL(8,6) DEFAULT 0;
    
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        RETURN 0.0;
    END;
    
    IF token_key IS NULL OR token_key = 0 THEN
        RETURN 0.0;
    END IF;
    
    SELECT 
        CASE delta_period
            WHEN 'hour' THEN COALESCE(TkLcwDeltaHour, 0)
            WHEN 'day' THEN COALESCE(TkLcwDeltaDay, 0)
            WHEN 'week' THEN COALESCE(TkLcwDeltaWeek, 0)
            WHEN 'month' THEN COALESCE(TkLcwDeltaMonth, 0)
            WHEN 'quarter' THEN COALESCE(TkLcwDeltaQuarter, 0)
            WHEN 'year' THEN COALESCE(TkLcwDeltaYear, 0)
            ELSE 0
        END INTO delta_value
    FROM Tokens 
    WHERE TkKey = token_key AND TkIsActive = TRUE;
    
    RETURN COALESCE(delta_value, 0);
END$$

-- ============================================================================
-- System configuration helper functions
-- ============================================================================

-- Get configuration value by key
CREATE FUNCTION fn_get_config(config_key VARCHAR(100)) RETURNS TEXT
READS SQL DATA
DETERMINISTIC
COMMENT 'Get configuration value by key'
BEGIN
    DECLARE config_value TEXT DEFAULT NULL;
    
    SELECT ScConfigValue INTO config_value
    FROM SystemConfig
    WHERE ScConfigKey = config_key
      AND ScEnvironment = 'production'
    LIMIT 1;
    
    RETURN config_value;
END$$

-- Get boolean configuration value by key
CREATE FUNCTION fn_get_config_bool(config_key VARCHAR(100)) RETURNS BOOLEAN
READS SQL DATA
DETERMINISTIC
COMMENT 'Get boolean configuration value by key'
BEGIN
    DECLARE config_value TEXT DEFAULT 'false';
    
    SELECT ScConfigValue INTO config_value
    FROM SystemConfig
    WHERE ScConfigKey = config_key
      AND ScConfigType = 'boolean'
      AND ScEnvironment = 'production'
    LIMIT 1;
    
    RETURN CASE WHEN LOWER(config_value) IN ('true', '1', 'yes', 'on') THEN TRUE ELSE FALSE END;
END$$

-- Get numeric configuration value by key
CREATE FUNCTION fn_get_config_number(config_key VARCHAR(100)) RETURNS DECIMAL(20,8)
READS SQL DATA
DETERMINISTIC
COMMENT 'Get numeric configuration value by key'
BEGIN
    DECLARE config_value TEXT DEFAULT '0';
    
    SELECT ScConfigValue INTO config_value
    FROM SystemConfig
    WHERE ScConfigKey = config_key
      AND ScConfigType = 'number'
      AND ScEnvironment = 'production'
    LIMIT 1;
    
    RETURN CAST(config_value AS DECIMAL(20,8));
END$$

-- ============================================================================
-- Performance and analytics functions
-- ============================================================================

-- Calculate cache hit rate function
CREATE FUNCTION fn_calculate_cache_hit_rate(
    p_operation VARCHAR(100),
    p_hours INT 
) RETURNS DECIMAL(5,2)
READS SQL DATA
DETERMINISTIC
COMMENT 'Calculate cache hit rate for specific operation'
BEGIN
    DECLARE v_avg_hit_rate DECIMAL(5,2) DEFAULT 0.0;
    
    SELECT AVG(PmCacheHitRate) INTO v_avg_hit_rate
    FROM PerformanceMetrics
    WHERE PmOperation = p_operation
      AND PmTimestamp >= DATE_SUB(NOW(), INTERVAL p_hours HOUR)
      AND PmCacheHitRate IS NOT NULL;
    
    RETURN COALESCE(v_avg_hit_rate, 0.0);
END$$

-- Calculate price impact function (for future use)
CREATE FUNCTION fn_calculate_price_impact(
    pool_liquidity DECIMAL(20,2),
    trade_amount DECIMAL(20,2)
) RETURNS DECIMAL(8,6)
READS SQL DATA
DETERMINISTIC
COMMENT 'Calculate estimated price impact for a trade'
BEGIN
    DECLARE price_impact DECIMAL(8,6) DEFAULT 0;
    
    IF pool_liquidity IS NULL OR pool_liquidity <= 0 OR trade_amount IS NULL OR trade_amount <= 0 THEN
        RETURN 0;
    END IF;
    
    -- Simplified price impact calculation
    -- Real implementation would use more sophisticated formulas
    SET price_impact = (trade_amount / pool_liquidity) * 100;
    
    -- Cap at 100%
    IF price_impact > 100 THEN
        SET price_impact = 100;
    END IF;
    
    RETURN price_impact;
END$$

-- Get token price change function
CREATE FUNCTION fn_get_token_price_change(
    token_key BIGINT UNSIGNED,
    timeframe ENUM('1h', '24h', '7d')
) RETURNS DECIMAL(8,4)
READS SQL DATA
DETERMINISTIC
COMMENT 'Get token price change for specific timeframe'
BEGIN
    DECLARE price_change DECIMAL(8,4) DEFAULT 0;
    
    IF token_key IS NULL OR token_key = 0 THEN
        RETURN 0;
    END IF;
    
    SELECT 
        CASE timeframe
            WHEN '1h' THEN COALESCE(TkPriceChange1h, 0)
            WHEN '24h' THEN COALESCE(TkPriceChange24h, 0)
            WHEN '7d' THEN COALESCE(TkPriceChange7d, 0)
            ELSE 0
        END INTO price_change
    FROM Tokens 
    WHERE TkKey = token_key AND TkIsActive = TRUE;
    
    RETURN COALESCE(price_change, 0);
END$$

