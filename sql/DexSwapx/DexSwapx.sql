-- FILE: ./schemas/00-CreateDB.sql --
-- ============================================================================
-- DEXSCREENER DATABASE MAIN SCHEMA v1.7.0
-- ============================================================================
-- Main database creation and initialization
-- Author: Enhanced DexScreener Team with Live Coin Watch Integration
-- Date: 2025-08-01
-- ============================================================================

CREATE DATABASE DexSwapx
  DEFAULT CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE DexSwapx;

-- Set session variables for optimal performance
SET SESSION sql_mode = 'STRICT_TRANS_TABLES,NO_ZERO_DATE,NO_ZERO_IN_DATE,ERROR_FOR_DIVISION_BY_ZERO';
SET SESSION time_zone = '+00:00';




-- FILE: ./schemas/01-CreateTokenPool.sql --
-- ============================================================================
-- TOKENS AND POOLS TABLES
-- ============================================================================

USE DexSwapx;

-- ============================================================================
-- TOKENS TABLE
-- ============================================================================

CREATE TABLE Tokens (
    TkKey BIGINT UNSIGNED AUTO_INCREMENT,
    TkAddress VARCHAR(255) NOT NULL COMMENT 'Token contract address (0x...)',
    TkChainId INT UNSIGNED NOT NULL DEFAULT 146 COMMENT 'Blockchain network ID',
    TkName VARCHAR(255) NOT NULL COMMENT 'Token full name',
    TkSymbol VARCHAR(100) NOT NULL COMMENT 'Token symbol',
    TkDecimals TINYINT UNSIGNED DEFAULT 18 COMMENT 'Token decimal places',
    TkLogoUrl TEXT COMMENT 'Token logo image URL (legacy)',
    
    -- Core supply and market data
    TkTotalSupply DECIMAL(64,0) COMMENT 'Token total supply (raw units)',
    TkCirculatingSupply DECIMAL(64,0) COMMENT 'Circulating supply',
    TkMaxSupply DECIMAL(64,0) COMMENT 'Maximum supply',
    TkMarketCap DECIMAL(20,2) COMMENT 'Market capitalization in USD',
    TkPriceUsd DECIMAL(36,18) COMMENT 'Current token price in USD (high precision)',
    
    -- Price change tracking
    TkPriceChange1h DECIMAL(8,4) DEFAULT 0 COMMENT '1h price change percentage',
    TkPriceChange24h DECIMAL(8,4) DEFAULT 0 COMMENT '24h price change percentage',
    TkPriceChange7d DECIMAL(8,4) DEFAULT 0 COMMENT '7d price change percentage',
    
    -- Volume and activity
    TkVolume1h DECIMAL(20,2) DEFAULT 0 COMMENT '1h trading volume in USD',
    TkVolume24h DECIMAL(20,2) DEFAULT 0 COMMENT '24h trading volume in USD',
    TkVolume7d DECIMAL(20,2) DEFAULT 0 COMMENT '7d trading volume in USD',
    TkLiquidity DECIMAL(20,2) DEFAULT 0 COMMENT 'Total liquidity across all pools',
    TkPoolCount INT UNSIGNED DEFAULT 0 COMMENT 'Number of pools containing this token',
    TkTxCount24h INT UNSIGNED DEFAULT 0 COMMENT '24h transaction count',
    TkHolderCount INT UNSIGNED DEFAULT 0 COMMENT 'Number of token holders',
    
    -- Status and verification
    TkIsVerified BOOLEAN DEFAULT FALSE COMMENT 'Whether token is verified',
    TkIsActive BOOLEAN DEFAULT TRUE COMMENT 'Whether token is still active',
	TkIsLcw BOOLEAN DEFAULT TRUE COMMENT 'If the contract is on Live Coin Watch',
    TkIsScam BOOLEAN DEFAULT FALSE COMMENT 'Whether token is flagged as scam',
    TkRiskScore DECIMAL(3,2) DEFAULT 0 COMMENT 'Risk score (0-10)',
    
    -- Live Coin Watch Integration Fields
    TkLcwName VARCHAR(60) COMMENT 'Live Coin name',
    TkLcwRank INT UNSIGNED COMMENT 'Live Coin Watch rank',
    TkLcwAge INT UNSIGNED COMMENT 'Token age in days from Live Coin Watch',
    TkLcwColor VARCHAR(10) COMMENT 'Brand color from Live Coin Watch (hex)',
    TkLcwExchanges INT UNSIGNED DEFAULT 0 COMMENT 'Number of exchanges from LCW',
    TkLcwMarkets INT UNSIGNED DEFAULT 0 COMMENT 'Number of markets from LCW',
    TkLcwPairs INT UNSIGNED DEFAULT 0 COMMENT 'Number of trading pairs from LCW',
    TkLcwCategories JSON COMMENT 'Token categories from LCW (JSON array)',
    TkLcwAllTimeHighUsd DECIMAL(36,18) COMMENT 'All-time high price in USD from LCW',
    TkLcwCirculatingSupply DECIMAL(36,18) COMMENT 'Circulating Supply from LCW',
    TkLcwTotalSupply DECIMAL(36,18) COMMENT 'Total Supply from LCW',
    TkLcwMaxSupply DECIMAL(36,18) COMMENT 'Max Supply from LCW',
    TkLcwRate DECIMAL(36,18) COMMENT 'Current rate from Live Coin Watch',
    TkLcwVolume DECIMAL(20,2) COMMENT 'Volume from Live Coin Watch',
    TkLcwCap DECIMAL(20,2) COMMENT 'Market cap from Live Coin Watch',
    TkLcwLiquidity DECIMAL(20,2) COMMENT 'Liquidity from Live Coin Watch',
    TkLcwCode VARCHAR(60) COMMENT 'Live Coin code',
    
    -- Live Coin Watch Price Delta Fields
    TkLcwDeltaHour DECIMAL(8,6) COMMENT 'Hourly price delta from LCW',
    TkLcwDeltaDay DECIMAL(8,6) COMMENT 'Daily price delta from LCW',
    TkLcwDeltaWeek DECIMAL(8,6) COMMENT 'Weekly price delta from LCW',
    TkLcwDeltaMonth DECIMAL(8,6) COMMENT 'Monthly price delta from LCW',
    TkLcwDeltaQuarter DECIMAL(8,6) COMMENT 'Quarterly price delta from LCW',
    TkLcwDeltaYear DECIMAL(8,6) COMMENT 'Yearly price delta from LCW',
    
    -- Image URLs from Live Coin Watch
    TkLcwPng32 VARCHAR(500) COMMENT 'PNG 32x32 image URL from LCW',
    TkLcwPng64 VARCHAR(500) COMMENT 'PNG 64x64 image URL from LCW',
    TkLcwWebp32 VARCHAR(500) COMMENT 'WebP 32x32 image URL from LCW',
    TkLcwWebp64 VARCHAR(500) COMMENT 'WebP 64x64 image URL from LCW',
    
    -- Live Coin Watch Social Links (JSON format for flexibility)
    TkLcwLinks JSON COMMENT 'Complete social links object from LCW',
    
    -- Sync and update tracking
    TkLcwLastSync TIMESTAMP NULL COMMENT 'Last Live Coin Watch data sync',
    TkLcwSyncStatus ENUM('pending', 'success', 'failed', 'not_found') DEFAULT 'pending' COMMENT 'LCW sync status',
    TkLcwSyncError TEXT COMMENT 'Last sync error message if any',
    
    -- Timestamps
    TkFirstSeenAt TIMESTAMP NULL COMMENT 'When token was first detected',
    TkLastActivityAt TIMESTAMP NULL COMMENT 'Last activity timestamp',
    TkCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    TkUpdatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    PRIMARY KEY (TkKey),
    UNIQUE KEY uk_token_address_chain (TkAddress, TkChainId),
    
    -- Address format validation constraint
    CONSTRAINT chk_token_address_format 
        CHECK (TkAddress REGEXP '^0x[a-fA-F0-9]{40}$' OR TkAddress = ''),
    
    -- Performance indexes
    INDEX idx_tokens_symbol (TkSymbol),
    INDEX idx_tokens_name (TkName(50)),
    INDEX idx_tokens_active_verified (TkIsActive, TkIsVerified),
    INDEX idx_tokens_market_cap (TkMarketCap DESC),
    INDEX idx_tokens_volume_24h (TkVolume24h DESC),
    INDEX idx_tokens_price_change_24h (TkPriceChange24h DESC),
    INDEX idx_tokens_updated (TkUpdatedAt),
    INDEX idx_tokens_chain (TkChainId),
    INDEX idx_tokens_risk_score (TkRiskScore),
    INDEX idx_tokens_address_lookup (TkAddress),
    
    -- Live Coin Watch specific indexes
    INDEX idx_tokens_lcw_rank (TkLcwRank),
    INDEX idx_tokens_lcw_code (TkLcwCode),
    INDEX idx_tokens_lcw_sync_status (TkLcwSyncStatus, TkLcwLastSync),
    INDEX idx_tokens_lcw_ath (TkLcwAllTimeHighUsd DESC),
    INDEX idx_tokens_lcw_age (TkLcwAge),
    INDEX idx_tokens_lcw_exchanges (TkLcwExchanges DESC),
    INDEX idx_tokens_lcw_volume (TkLcwVolume DESC),
    INDEX idx_tokens_lcw_delta_day (TkLcwDeltaDay DESC),
    INDEX idx_tokens_lcw_delta_week (TkLcwDeltaWeek DESC),
    
    -- Composite indexes for common queries
    INDEX idx_tokens_active_volume (TkIsActive, TkVolume24h DESC),
    INDEX idx_tokens_verified_market_cap (TkIsVerified, TkMarketCap DESC),
    INDEX idx_tokens_chain_verified (TkChainId, TkIsVerified, TkMarketCap DESC),
    INDEX idx_tokens_chain_active (TkChainId, TkIsActive),
    INDEX idx_tokens_price_volume_cover (TkIsActive, TkPriceUsd, TkVolume24h, TkMarketCap),
    INDEX idx_tokens_trending (TkIsActive, TkPriceChange24h DESC, TkVolume24h DESC),
    
    -- Live Coin Watch composite indexes
    INDEX idx_tokens_lcw_trending (TkLcwRank, TkLcwDeltaDay DESC, TkLcwVolume DESC),
    INDEX idx_tokens_lcw_active_rank (TkIsActive, TkLcwRank),
    INDEX idx_tokens_lcw_sync_active (TkLcwSyncStatus, TkIsActive, TkLcwLastSync DESC),
    INDEX idx_tokens_lcw_performance (TkLcwDeltaDay DESC, TkLcwDeltaWeek DESC, TkLcwVolume DESC)

) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC
  COMMENT='Enhanced tokens table with comprehensive Live Coin Watch integration';

-- ============================================================================
-- POOLS TABLE - Enhanced with DexScreener Data Storage
-- ============================================================================
CREATE TABLE Pools (
    PoKey BIGINT UNSIGNED AUTO_INCREMENT,
    PoName VARCHAR(255) NOT NULL COMMENT 'Pool display name (e.g., ETH/USDC)',
    PoSlug VARCHAR(100) COMMENT 'URL-friendly pool identifier',
    PoChainId INT UNSIGNED NOT NULL DEFAULT 146 COMMENT 'Blockchain network ID',
    PoToken0 BIGINT UNSIGNED NOT NULL COMMENT 'First token in the pair',
    PoToken1 BIGINT UNSIGNED NOT NULL COMMENT 'Second token in the pair',
    PoPoolAddress VARCHAR(255) NOT NULL COMMENT 'Pool contract address',
    PoPoolAddressClean VARCHAR(255) NOT NULL COMMENT 'Pool contract address',
    
    -- Enhanced DexScreener Integration Fields
    PoDexId VARCHAR(50) COMMENT 'DEX identifier (wagmi, uniswap, etc.)',
    PoDexscreenerUrl VARCHAR(500) COMMENT 'DexScreener URL for this pool',
    PoPriceNative DECIMAL(20,8) COMMENT 'Price in native currency',
    PoFdv DECIMAL(20,2) COMMENT 'Fully Diluted Valuation',
    PoMarketCap DECIMAL(20,2) COMMENT 'Market Capitalization',
    
    -- Enhanced Transaction Data (Buy/Sell Breakdown)
    PoTxBuys5m INT DEFAULT 0 COMMENT '5-minute buy transactions',
    PoTxBuys6h INT DEFAULT 0 COMMENT '6-hour buy transactions',
    PoTxBuys24h INT DEFAULT 0 COMMENT '24-hour buy transactions',
    PoTxSells5m INT DEFAULT 0 COMMENT '5-minute sell transactions',
    PoTxSells6h INT DEFAULT 0 COMMENT '6-hour sell transactions',
    PoTxSells24h INT DEFAULT 0 COMMENT '24-hour sell transactions',

    -- Rich Media and Social Data from DexScreener
    PoImageUrl VARCHAR(500) COMMENT 'Pool/Token image URL',
    PoWebsites JSON COMMENT 'Associated websites JSON array',
    PoSocials JSON COMMENT 'Social media links JSON array',
    
    -- Contract addresses from DexScreener
    PoFarmAddress VARCHAR(255) COMMENT 'Farming/staking contract address',
    PoRouterAddress VARCHAR(255) COMMENT 'Router contract address',
    PoFactoryAddress VARCHAR(255) COMMENT 'Factory contract address',
    
    -- Liquidity and volume metrics
    PoTvl DECIMAL(20,2) DEFAULT 0 COMMENT 'Total Value Locked in USD',
    PoTvlToken0 DECIMAL(64,0) DEFAULT 0 COMMENT 'TVL in token0 raw units',
    PoTvlToken1 DECIMAL(64,0) DEFAULT 0 COMMENT 'TVL in token1 raw units',
    
    -- Enhanced Price Change Tracking
    PoPriceChange5m DECIMAL(10,4) DEFAULT 0 COMMENT '5-minute price change percentage',
    PoPriceChange6h DECIMAL(10,4) DEFAULT 0 COMMENT '6-hour price change percentage',
    PoTvlChange1h DECIMAL(8,4) DEFAULT 0 COMMENT '1h TVL change percentage',
    PoTvlChange24h DECIMAL(8,4) DEFAULT 0 COMMENT '24h TVL change percentage',
    PoTvlChange7d DECIMAL(8,4) DEFAULT 0 COMMENT '7d TVL change percentage',
    
    -- APR/APY metrics
    PoApr DECIMAL(8,4) DEFAULT 0 COMMENT 'Annual Percentage Rate',
    PoApy DECIMAL(8,4) DEFAULT 0 COMMENT 'Annual Percentage Yield (compounded)',
    PoBaseApr DECIMAL(8,4) DEFAULT 0 COMMENT 'Base APR from trading fees',
    PoRewardApr DECIMAL(8,4) DEFAULT 0 COMMENT 'Additional APR from rewards',
    
    -- Enhanced Volume Metrics
    PoVolume5m DECIMAL(20,2) DEFAULT 0 COMMENT '5-minute trading volume in USD',
    PoVolume6h DECIMAL(20,2) DEFAULT 0 COMMENT '6-hour trading volume in USD',
    PoVolume1h DECIMAL(20,2) DEFAULT 0 COMMENT '1h trading volume in USD',
    PoVolume24h DECIMAL(20,2) DEFAULT 0 COMMENT '24h trading volume in USD',
    PoVolume7d DECIMAL(20,2) DEFAULT 0 COMMENT '7d trading volume in USD',
    PoVolume30d DECIMAL(20,2) DEFAULT 0 COMMENT '30d trading volume in USD',
    PoVolumeChange24h DECIMAL(8,4) DEFAULT 0 COMMENT '24h volume change percentage',
    
    -- Fee metrics
    PoFees1h DECIMAL(20,2) DEFAULT 0 COMMENT '1h fees collected in USD',
    PoFees24h DECIMAL(20,2) DEFAULT 0 COMMENT '24h fees collected in USD',
    PoFees7d DECIMAL(20,2) DEFAULT 0 COMMENT '7d fees collected in USD',
    
    -- Liquidity metrics
    PoLiquidity DECIMAL(64,0) DEFAULT 0 COMMENT 'Pool liquidity in raw units',
    PoLiquidityUsd DECIMAL(20,2) DEFAULT 0 COMMENT 'Pool liquidity in USD',
    
    -- Pool configuration
    PoPoolType ENUM('v2', 'v3', 'stable', 'weighted', 'balancer', 'curve') DEFAULT 'v2' COMMENT 'Type of AMM pool',
    PoFeeTier DECIMAL(8,6) DEFAULT 0 COMMENT 'Pool fee tier (e.g., 0.003 for 0.3%)',
    PoTickSpacing INT COMMENT 'Tick spacing for concentrated liquidity',
    PoSqrtPriceX96 DECIMAL(64,0) COMMENT 'Current sqrt price for v3 pools',
    PoTick INT COMMENT 'Current tick for v3 pools',
    
    -- Price information
    PoToken0Price DECIMAL(36,18) COMMENT 'Price of token0 in terms of token1',
    PoToken1Price DECIMAL(36,18) COMMENT 'Price of token1 in terms of token0',
    PoPriceUsdToken0 DECIMAL(36,18) COMMENT 'USD price of token0',
    PoPriceUsdToken1 DECIMAL(36,18) COMMENT 'USD price of token1',
    PoPriceChange1h DECIMAL(8,4) DEFAULT 0 COMMENT '1h price change percentage',
    PoPriceChange24h DECIMAL(8,4) DEFAULT 0 COMMENT '24h price change percentage',
    PoPriceChange7d DECIMAL(8,4) DEFAULT 0 COMMENT '7d price change percentage',
    
    -- Rewards and farming
    PoRewardsTokenID BIGINT UNSIGNED COMMENT 'Primary rewards token',
    PoRewardsPerDay DECIMAL(64,0) DEFAULT 0 COMMENT 'Daily rewards distribution',
    PoRewardsEndDate TIMESTAMP NULL COMMENT 'When rewards program ends',
    
    -- Activity metrics
    PoTotalPositions INT UNSIGNED DEFAULT 0 COMMENT 'Number of active positions',
    PoUniqueDepositors INT UNSIGNED DEFAULT 0 COMMENT 'Number of unique depositors',
    PoTxCount1h INT UNSIGNED DEFAULT 0 COMMENT '1h transaction count',
    PoTxCount24h INT UNSIGNED DEFAULT 0 COMMENT '24h transaction count',
    PoTxCount7d INT UNSIGNED DEFAULT 0 COMMENT '7d transaction count',
    
    -- Status and metadata
    PoIsActive BOOLEAN DEFAULT TRUE COMMENT 'Whether pool is currently active',
    PoIsPaused BOOLEAN DEFAULT FALSE COMMENT 'Whether pool is paused',
    PoIsFarmingEnabled BOOLEAN DEFAULT FALSE COMMENT 'Whether farming rewards are active',
    PoIsFeatured BOOLEAN DEFAULT FALSE COMMENT 'Whether pool is featured/promoted',
    PoIsHot BOOLEAN DEFAULT FALSE COMMENT 'Whether pool is trending/hot',
    PoRiskScore DECIMAL(8,2) DEFAULT 0 COMMENT 'Pool risk score (0-10)',
    PoQualityScore DECIMAL(8,2) DEFAULT 0 COMMENT 'Pool quality score (0-10)',
    
    -- Timestamps
    PoPoolCreatedAt TIMESTAMP NULL COMMENT 'When pool was created on-chain',
    PoFirstDetectedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP COMMENT 'When we first detected this pool',
    PoLastActivityAt TIMESTAMP NULL COMMENT 'Last time there was activity in the pool',
    PoCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    PoUpdatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    
    -- Foreign keys
    FOREIGN KEY (PoToken0) REFERENCES Tokens(TkKey) ON DELETE RESTRICT,
    FOREIGN KEY (PoToken1) REFERENCES Tokens(TkKey) ON DELETE RESTRICT,
    FOREIGN KEY (PoRewardsTokenID) REFERENCES Tokens(TkKey) ON DELETE SET NULL,
    
    PRIMARY KEY (PoKey),
    UNIQUE KEY uk_pool_address_chain (PoPoolAddressClean, PoChainId),
    
    -- Address format validation constraint
    CONSTRAINT chk_pool_address_format 
        CHECK (PoPoolAddressClean REGEXP '^0x[a-fA-F0-9]{40}$' OR PoPoolAddressClean = ''),
    
    -- Comprehensive indexes for DexScreener data
    INDEX idx_pools_tvl (PoTvl DESC),
    INDEX idx_pools_apr (PoApr DESC),
    INDEX idx_pools_volume_24h (PoVolume24h DESC),
    INDEX idx_pools_pool_type (PoPoolType),
    INDEX idx_pools_chain (PoChainId),
    INDEX idx_pools_tokens (PoToken0, PoToken1),
    INDEX idx_pools_updated (PoUpdatedAt),
    INDEX idx_pools_created (PoCreatedAt),
    INDEX idx_pools_address_lookup (PoPoolAddressClean),
    INDEX idx_pools_address_chain (PoPoolAddressClean, PoChainId),
    INDEX idx_pools_dex_id (PoDexId),
    INDEX idx_pools_fdv (PoFdv DESC),
    INDEX idx_pools_market_cap (PoMarketCap DESC),
    INDEX idx_pools_volume_5m (PoVolume5m DESC),
    INDEX idx_pools_volume_6h (PoVolume6h DESC),
    INDEX idx_pools_tx_activity (PoTxBuys24h DESC, PoTxSells24h DESC),
    INDEX idx_pools_price_change_5m (PoPriceChange5m DESC),
    INDEX idx_pools_price_change_6h (PoPriceChange6h DESC),
    INDEX idx_pools_active_tvl (PoIsActive, PoTvl DESC),
    INDEX idx_pools_active_volume (PoIsActive, PoVolume24h DESC),
    INDEX idx_pools_active_apr (PoIsActive, PoApr DESC),
    INDEX idx_pools_featured_tvl (PoIsFeatured, PoTvl DESC),
    INDEX idx_pools_hot_volume (PoIsHot, PoVolume24h DESC),
    INDEX idx_pools_chain_active (PoChainId, PoIsActive),
    INDEX idx_pools_type_active (PoPoolType, PoIsActive),
    INDEX idx_pools_farming_apr (PoIsFarmingEnabled, PoApr DESC),
    INDEX idx_pools_dex_tvl (PoDexId, PoTvl DESC),
    INDEX idx_pools_dex_volume (PoDexId, PoVolume24h DESC),
    INDEX idx_pools_valuation (PoFdv DESC, PoMarketCap DESC),
    INDEX idx_pools_short_term_activity (PoVolume5m DESC, PoPriceChange5m DESC),
    INDEX idx_pools_trending (PoVolumeChange24h DESC, PoVolume24h DESC),
    INDEX idx_pools_gainers (PoPriceChange24h DESC),
    INDEX idx_pools_losers (PoPriceChange24h ASC),
    INDEX idx_pools_new (PoFirstDetectedAt DESC),
    INDEX idx_pools_chain_type_active (PoChainId, PoPoolType, PoIsActive),
    INDEX idx_pools_trending_score (PoVolumeChange24h DESC, PoTvlChange24h DESC, PoVolume24h DESC),
    INDEX idx_pools_quality (PoQualityScore DESC, PoTvl DESC),
    INDEX idx_pools_farming_cover (PoIsFarmingEnabled, PoApr, PoTvl, PoRewardApr),
    INDEX idx_pools_yield_score ((PoApr + PoRewardApr)),
    INDEX idx_pools_new_listings (PoFirstDetectedAt DESC, PoIsActive, PoTvl DESC),
    INDEX idx_pools_farming_active (PoIsFarmingEnabled, PoIsActive, PoRewardApr DESC),
    INDEX idx_pools_search_optimized (PoIsActive, PoChainId, PoTvl DESC, PoVolume24h DESC)

) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC
  COMMENT='Enhanced pools table with comprehensive DexScreener integration';



-- ============================================================================
-- POOL LINKS TABLE (Normalized approach for better querying)
-- ============================================================================

CREATE TABLE PoolLinks (
    PlKey BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY COMMENT 'Link entry ID',
    PlPoolKey BIGINT UNSIGNED NOT NULL COMMENT 'FK to Pools.PoKey',
    PlType ENUM('social', 'website') NOT NULL COMMENT 'Link category: social or website',
    PlPlatform ENUM('website','whitepaper','twitter','reddit','telegram','discord','medium',
                    'instagram','tiktok','youtube','linkedin','twitch','spotify','naver','wechat',
                    'soundcloud','dexscreener', 'docs', 'other') NOT NULL COMMENT 'Specific platform or label',
    PlUrl VARCHAR(255) NOT NULL COMMENT 'External URL',
    PlLabel VARCHAR(100) DEFAULT NULL COMMENT 'Optional label (e.g., "Docs", "Community")',
    PlIsActive BOOLEAN DEFAULT TRUE COMMENT 'Active status',
    PlCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (PlPoolKey) REFERENCES Pools(PoKey) ON DELETE CASCADE
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC
  COMMENT='Enhanced pools table to store the websites and social media';

-- ============================================================================
-- POOL Images TABLE (Normalized approach for better querying)
-- ============================================================================

CREATE TABLE PoolImages (
    PiKey BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY COMMENT 'Image record ID',
    PiPoolKey BIGINT UNSIGNED NOT NULL COMMENT 'FK to Pools.PoKey',
    PiType ENUM('logo', 'header', 'opengraph', 'png32', 'png64', 'webp32', 'webp64', 'other') NOT NULL COMMENT 'Type of image',
    PiUrl VARCHAR(255) NOT NULL COMMENT 'Image URL',
    PiIsActive BOOLEAN DEFAULT TRUE COMMENT 'Is this image active?',
    PiCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (PiPoolKey) REFERENCES Pools(PoKey) ON DELETE CASCADE
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC
  COMMENT='Enhanced pools table to store the images';

-- ============================================================================
-- TOKEN SOCIAL LINKS TABLE (Normalized approach for better querying)
-- ============================================================================
CREATE TABLE TokenSocialLinks (
    TslKey BIGINT UNSIGNED AUTO_INCREMENT,
    TslTkKey BIGINT UNSIGNED NOT NULL COMMENT 'References Tokens.TkKey',
    TslPlatform ENUM('website', 'whitepaper', 'twitter', 'reddit', 'telegram',
                    'discord', 'medium', 'instagram', 'tiktok', 'youtube',
                    'linkedin', 'twitch', 'spotify', 'naver', 'wechat',
                    'soundcloud', 'other') NOT NULL,
    TslUrl VARCHAR(1000) NOT NULL COMMENT 'Social platform URL',
    TslIsActive BOOLEAN DEFAULT TRUE COMMENT 'Whether link is still active',
    TslLastChecked TIMESTAMP NULL COMMENT 'Last time link was verified',
    TslResponseCode INT COMMENT 'Last HTTP response code when checked',
    TslCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    TslUpdatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    PRIMARY KEY (TslKey),

    FOREIGN KEY (TslTkKey) REFERENCES Tokens(TkKey) ON DELETE CASCADE,

    UNIQUE KEY uk_token_social_platform (TslTkKey, TslPlatform),
    INDEX idx_social_links_platform (TslPlatform),
    INDEX idx_social_links_token (TslTkKey),
    INDEX idx_social_links_active (TslIsActive),
    INDEX idx_social_links_last_checked (TslLastChecked DESC)

) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC
  COMMENT='Normalized social media links for tokens';

-- ============================================================================
-- TOKEN IMAGES TABLE (For better image management)
-- ============================================================================
CREATE TABLE TokenImages (
    TiKey BIGINT UNSIGNED AUTO_INCREMENT,
    TiTkKey BIGINT UNSIGNED NOT NULL COMMENT 'References Tokens.TkKey',
    TiImageType ENUM('png32', 'png64', 'webp32', 'webp64', 'svg', 'custom') NOT NULL,
    TiImageUrl VARCHAR(1000) NOT NULL COMMENT 'Image URL',
    TiImageSource ENUM('live_coin_watch', 'dexscreener', 'coingecko', 'coinmarketcap', 'manual') DEFAULT 'live_coin_watch',
    TiIsActive BOOLEAN DEFAULT TRUE COMMENT 'Whether image URL is still active',
    TiLastChecked TIMESTAMP NULL COMMENT 'Last time image URL was verified',
    TiResponseCode INT COMMENT 'Last HTTP response code when checked',
    TiFileSize INT UNSIGNED COMMENT 'Image file size in bytes',
    TiImageHash VARCHAR(64) COMMENT 'Hash of image content for deduplication',
    TiCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    TiUpdatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    PRIMARY KEY (TiKey),

    FOREIGN KEY (TiTkKey) REFERENCES Tokens(TkKey) ON DELETE CASCADE,

    UNIQUE KEY uk_token_image_type_source (TiTkKey, TiImageType, TiImageSource),
    INDEX idx_token_images_token (TiTkKey),
    INDEX idx_token_images_type (TiImageType),
    INDEX idx_token_images_source (TiImageSource),
    INDEX idx_token_images_active (TiIsActive),
    INDEX idx_token_images_hash (TiImageHash)

) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC
  COMMENT='Token image URLs with source tracking and verification';

-- ============================================================================
-- LIVE COIN WATCH DATA HISTORY TABLE (PARTITIONED)
-- ============================================================================
CREATE TABLE LiveCoinWatchData (
    LcwKey BIGINT UNSIGNED AUTO_INCREMENT,
    LcwTkKey BIGINT UNSIGNED NOT NULL COMMENT 'References Tokens.TkKey - referential integrity maintained at application level',
    
    -- Snapshot of Live Coin Watch data at a point in time
    LcwRank INT UNSIGNED,
    LcwAge INT UNSIGNED,
    LcwRate DECIMAL(36,18),
    LcwVolume DECIMAL(20,2),
    LcwCap DECIMAL(20,2),
    LcwLiquidity DECIMAL(20,2),
    LcwExchanges INT UNSIGNED,
    LcwMarkets INT UNSIGNED,
    LcwPairs INT UNSIGNED,
	LcwAllTimeHighUSD DECIMAL(20,2),
	LcwCirculatingSupply DECIMAL(20,2),
	LcwTotalSupply DECIMAL(20,2),
	LcwMaxSupply DECIMAL(20,2),
    
    -- Price delta snapshot
    LcwDeltaHour DECIMAL(8,6),
    LcwDeltaDay DECIMAL(8,6),
    LcwDeltaWeek DECIMAL(8,6),
    LcwDeltaMonth DECIMAL(8,6),
    LcwDeltaQuarter DECIMAL(8,6),
    LcwDeltaYear DECIMAL(8,6),
    
    -- Metadata
    LcwDataSource VARCHAR(100) DEFAULT 'live_coin_watch_api',
    LcwRawData JSON COMMENT 'Complete raw JSON response from LCW API',
    LcwTimestamp TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    
    PRIMARY KEY (LcwKey, LcwTimestamp),
    
    -- NOTE: Foreign keys not supported with partitioning - referential integrity handled at application level
    
    INDEX idx_lcw_data_token_time (LcwTkKey, LcwTimestamp DESC),
    INDEX idx_lcw_data_rank_time (LcwRank, LcwTimestamp DESC),
    INDEX idx_lcw_data_volume_time (LcwVolume DESC, LcwTimestamp DESC),
    INDEX idx_lcw_data_timestamp (LcwTimestamp DESC),
    INDEX idx_lcw_data_token_key (LcwTkKey)
    
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC
  COMMENT='Historical Live Coin Watch data snapshots - partitioned for performance, referential integrity at application level'
  PARTITION BY RANGE (UNIX_TIMESTAMP(LcwTimestamp)) (
    PARTITION p_2024_q4 VALUES LESS THAN (UNIX_TIMESTAMP('2025-01-01')),
    PARTITION p_2025_q1 VALUES LESS THAN (UNIX_TIMESTAMP('2025-04-01')),
    PARTITION p_2025_q2 VALUES LESS THAN (UNIX_TIMESTAMP('2025-07-01')),
    PARTITION p_2025_q3 VALUES LESS THAN (UNIX_TIMESTAMP('2025-10-01')),
    PARTITION p_2025_q4 VALUES LESS THAN (UNIX_TIMESTAMP('2026-01-01')),
    PARTITION p_2026_q1 VALUES LESS THAN (UNIX_TIMESTAMP('2026-04-01')),
    PARTITION p_current VALUES LESS THAN MAXVALUE
  );

-- =====================================================================================
-- WALLET PROCESSING STATE TABLE (Core Processing Tracking)
-- =====================================================================================
CREATE TABLE WalletProcessingState (
    WpsKey BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY COMMENT 'Auto-increment state ID',
    WpsAddress VARCHAR(42) NOT NULL UNIQUE COMMENT 'Wallet address being processed',
    WpsName VARCHAR(100) COMMENT 'Wallet address being processed',
    WpsSymbol VARCHAR(100) COMMENT 'Token/pool symbol',
    WpsChainId INT UNSIGNED NOT NULL DEFAULT 146,
    WpsWalletType ENUM('pool', 'token', 'wallet') NOT NULL DEFAULT 'pool' COMMENT 'Type of address',
    WpsStartBlock BIGINT UNSIGNED NOT NULL DEFAULT 1 COMMENT 'Starting block for processing',
    WpsEndBlock BIGINT UNSIGNED DEFAULT NULL COMMENT 'Ending block for processing (NULL = latest)',
    WpsLastProcessedBlock BIGINT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'Last successfully processed block',
    WpsStatus ENUM('pending', 'processing', 'completed', 'failed', 'partial', 'paused') NOT NULL DEFAULT 'pending' COMMENT 'Current processing status',
    WpsPriority INT UNSIGNED DEFAULT 50 COMMENT 'Processing priority (higher = first)',     
    WpsProvider ENUM('NN','AY') NULL COMMENT 'Assigned data source: NN=NowNodes, AY=Alchemy',   
    WpsSessionId VARCHAR(255) DEFAULT NULL COMMENT 'Session identifier to group related processing operations',
    WpsBlocksProcessed BIGINT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'Total blocks processed',
    WpsAssignedWorkerId VARCHAR(255) NULL COMMENT 'Worker ID that is processing this address',
    WpsTotalLogs BIGINT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'Total number of logs processed',
    WpsApiCallCount BIGINT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'Total number of API calls made',
    WpsProcessingStarted TIMESTAMP NULL DEFAULT NULL COMMENT 'When processing started',
    WpsProcessingCompleted TIMESTAMP NULL DEFAULT NULL COMMENT 'When processing completed',
    WpsLastCheckpoint TIMESTAMP NULL DEFAULT NULL COMMENT 'Last checkpoint timestamp',
    WpsProcessingRate BIGINT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'Total number of API calls made',    
    WpsRetryCount INT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'Number of retry attempts',
    WpsLastError INT UNSIGNED DEFAULT NULL COMMENT 'Number of errors',
    WpsConsecutiveErrors INT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'Number of retry attempts',
    WpsErrorMessage TEXT DEFAULT NULL COMMENT 'Stores the error message if processing fails',  
    WpsCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP COMMENT 'Record creation timestamp',
    WpsAssignedSlot INT DEFAULT NULL COMMENT 'Worker assign slot',
    WpsSlotHeartbeat TIMESTAMP NULL COMMENT 'Worker slot heartbeat',
    WpsSlotLeaseExpiry TIMESTAMP NULL COMMENT 'Worker slot Lease Expiry',
    WpsLastSuccessfulUpdate TIMESTAMP DEFAULT CURRENT_TIMESTAMP COMMENT 'Record creation timestamp',
    WpsLastUpdated TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT 'Record last update timestamp',
    WpsAssignedAt TIMESTAMP NULL COMMENT 'When this address was assigned to a worker',

    -- Indexes for performance
    INDEX idx_wps_status (WpsStatus),
    INDEX ux_wps_address (WpsAddress),
    INDEX idx_wps_last_updated (WpsLastUpdated),
    INDEX idx_wps_last_processed_block (WpsLastProcessedBlock),
    INDEX idx_wps_processing_started (WpsProcessingStarted),
    INDEX idx_wps_retry_count (WpsRetryCount),
    INDEX idx_wps_priority (WpsPriority),
    INDEX idx_wps_blocks_processed (WpsBlocksProcessed),
    INDEX idx_wps_worker_assignment (WpsAssignedWorkerId, WpsAssignedSlot),
    INDEX idx_wps_provider_work (WpsProvider, WpsStatus, WpsSlotLeaseExpiry, WpsPriority, WpsKey),
    INDEX idx_wps_assignment (WpsAssignedWorkerId, WpsAssignedSlot, WpsSlotLeaseExpiry, WpsStatus, WpsKey),
    INDEX idx_wps_provider_status (WpsProvider, WpsStatus, WpsAssignedWorkerId),
    INDEX idx_wps_status_priority (WpsStatus, WpsPriority, WpsLastUpdated)

) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC
COMMENT='Enhanced wallet processing state tracking table - v4.0.0';

-- =====================================================================================
-- Get Logs TABLE (Core Log Storage)
-- =====================================================================================
CREATE TABLE GetTxLogs (
  GtlKey BIGINT UNSIGNED AUTO_INCREMENT,           -- Auto-generated
  GtlBlockNumber INT UNSIGNED NOT NULL,            -- int(block_number, 16) 
  GtlAddress BINARY(20) NOT NULL,                  -- bytes.fromhex(address[2:])
  GtlData BLOB NULL,                               -- bytes.fromhex(data[2:])
  GtlSessionId VARBINARY(64) NULL,                    -- session_id.encode('utf-8')
  GtlTopic0 VARBINARY(32) NULL,                    -- bytes.fromhex(topics[0][2:])
  GtlTopic1 VARBINARY(32) NULL,                    -- bytes.fromhex(topics[1][2:])
  GtlTopic2 VARBINARY(32) NULL,                    -- bytes.fromhex(topics[2][2:])
  GtlTopic3 VARBINARY(32) NULL,                    -- bytes.fromhex(topics[3][2:])
  GtlTxHash VARCHAR(66) NOT NULL,                  -- transactionHash (as string)
  GtlLogIndex INT UNSIGNED NOT NULL,               -- int(logIndex, 16)
  GtlRemoved TINYINT NOT NULL DEFAULT 0,        -- 1 if removed else 0
  GtlCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (GtlKey)
);

-- =====================================================================================
-- =====================================================================================
-- LP PAIR TRANSACTIONS LOGS TABLE (Core Log Storage)
-- =====================================================================================
CREATE TABLE PairTransactionsLogs (
  -- Core identifiers / payload
  PtlKey BIGINT UNSIGNED AUTO_INCREMENT COMMENT 'Auto-increment log ID',
  PtlAddress VARCHAR(42) NOT NULL COMMENT 'Contract address that emitted the log',
  PtlTopics JSON NOT NULL COMMENT 'Array of log topics (indexed parameters)',
  PtlData TEXT NOT NULL COMMENT 'Non-indexed log data',

  -- Block/tx location
  PtlBlockNumber BIGINT UNSIGNED NOT NULL COMMENT 'Block number containing this log',
  PtlTransactionHash VARCHAR(66) NOT NULL COMMENT 'Transaction hash containing this log',
  PtlTransactionIndex INT UNSIGNED NOT NULL COMMENT 'Transaction index in block',
  PtlIndex INT UNSIGNED NOT NULL COMMENT 'Log index within transaction',
  PtlBlockHash VARCHAR(66) NOT NULL COMMENT 'Block hash containing this log',
  PtlRemoved BOOLEAN NOT NULL DEFAULT FALSE COMMENT 'True if log was removed due to chain reorg',
  PtlCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP COMMENT 'Record creation timestamp',

  -- Generated analytics/meta
  PtlTopicCount TINYINT UNSIGNED AS (JSON_LENGTH(PtlTopics)) STORED COMMENT 'Number of topics',
  PtlDataSize INT UNSIGNED AS (CHAR_LENGTH(PtlData)) STORED COMMENT 'Size of data field',

  -- 🔎 Generated topic slices (for fast filtering without JSON_EXTRACT)
  PtlTopic0 CHAR(66)
    GENERATED ALWAYS AS (JSON_UNQUOTE(JSON_EXTRACT(PtlTopics, '$[0]'))) STORED,
  PtlTopic1 CHAR(66)
    GENERATED ALWAYS AS (JSON_UNQUOTE(JSON_EXTRACT(PtlTopics, '$[1]'))) STORED,
  PtlTopic2 CHAR(66)
    GENERATED ALWAYS AS (JSON_UNQUOTE(JSON_EXTRACT(PtlTopics, '$[2]'))) STORED,

  -- Parsing workflow metadata
  PtlParsed BOOLEAN NOT NULL DEFAULT FALSE COMMENT 'Whether this log has been parsed for wallets',
  PtlParsingSessionId VARCHAR(36) DEFAULT NULL COMMENT 'Session ID that parsed this log',
  PtlWalletCount TINYINT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'Number of wallets found in this log',
  PtlParsedAt TIMESTAMP NULL DEFAULT NULL COMMENT 'When this log was parsed',

  -- Constraints
  PRIMARY KEY (PtlKey),
  UNIQUE KEY uk_ptl_tx_log (PtlTransactionHash, PtlIndex),

  -- General indexes
  INDEX idx_log_address (PtlAddress),
  INDEX idx_log_block_number (PtlBlockNumber),
  INDEX idx_log_transaction_hash (PtlTransactionHash),
  INDEX idx_log_block_hash (PtlBlockHash),
  INDEX idx_log_created_at (PtlCreatedAt),
  INDEX idx_log_removed (PtlRemoved),
  INDEX idx_log_topic_count (PtlTopicCount),
  INDEX idx_tl_parsed (PtlParsed),
  INDEX idx_tl_session (PtlParsingSessionId),
  INDEX idx_tl_wallet_count (PtlWalletCount),
  INDEX idx_tl_parsed_at (PtlParsedAt),
  INDEX idx_tl_parsed_status (PtlParsed, PtlParsingSessionId),
  INDEX idx_log_address_block (PtlAddress, PtlBlockNumber),
  INDEX idx_log_block_tx_index (PtlBlockNumber, PtlTransactionIndex, PtlIndex),
  INDEX idx_log_address_created (PtlAddress, PtlCreatedAt),
  INDEX idx_log_block_address_topics (PtlBlockNumber, PtlAddress, PtlTopicCount),
  INDEX idx_log_address_block_range (PtlAddress, PtlBlockNumber, PtlCreatedAt),
  INDEX idx_tl_key_parsed (PtlKey, PtlParsed),

  -- ⚡ Topic-accelerators you wanted (best for scans like: PtlKey > ? AND PtlTopic0 IN (...))
  INDEX idx_ptl_key_topic0 (PtlKey, PtlTopic0),
  INDEX idx_ptl_topic1 (PtlTopic0),
  INDEX idx_ptl_topic2 (PtlTopic1),
  INDEX idx_ptl_topic3 (PtlTopic2)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=COMPRESSED KEY_BLOCK_SIZE=8
  COMMENT='Enhanced blockchain event logs table - v4.0.0';


-- ============================================================================
-- TOKEN PRICE HISTORY TABLE
-- ============================================================================
CREATE TABLE TokenPriceHistory (
    TphKey BIGINT UNSIGNED AUTO_INCREMENT,
    TphTkKey BIGINT UNSIGNED NOT NULL COMMENT 'References Tokens.TkKey - referential integrity maintained at application level',
    TphPrice DECIMAL(36,18) NOT NULL,
    TphVolume DECIMAL(20,2) DEFAULT 0,
    TphMarketCap DECIMAL(20,2) DEFAULT 0,
    TphTimestamp TIMESTAMP NOT NULL,
    TphSource VARCHAR(100),
    TphInterval ENUM('1m', '5m', '15m', '1h', '4h', '1d') NOT NULL DEFAULT '1h',

    PRIMARY KEY (TphKey, TphTimestamp),

    -- NOTE: Foreign keys not supported with partitioning - referential integrity handled at application level

    UNIQUE KEY uk_token_price_interval (TphTkKey, TphTimestamp, TphInterval),
    INDEX idx_token_price_timestamp (TphTkKey, TphTimestamp DESC),
    INDEX idx_token_price_history_chart (TphTkKey, TphInterval, TphTimestamp DESC),
    INDEX idx_token_price_interval (TphInterval, TphTimestamp DESC),
    INDEX idx_token_price_token_key (TphTkKey)

) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC
  COMMENT='Token price history with time-based partitioning - referential integrity at application level'
  PARTITION BY RANGE (UNIX_TIMESTAMP(TphTimestamp)) (
    PARTITION p_old VALUES LESS THAN (UNIX_TIMESTAMP('2024-01-01')),
    PARTITION p_2024_q1 VALUES LESS THAN (UNIX_TIMESTAMP('2024-04-01')),
    PARTITION p_2024_q2 VALUES LESS THAN (UNIX_TIMESTAMP('2024-07-01')),
    PARTITION p_2024_q3 VALUES LESS THAN (UNIX_TIMESTAMP('2024-10-01')),
    PARTITION p_2024_q4 VALUES LESS THAN (UNIX_TIMESTAMP('2025-01-01')),
    PARTITION p_2025_q1 VALUES LESS THAN (UNIX_TIMESTAMP('2025-04-01')),
    PARTITION p_2025_q2 VALUES LESS THAN (UNIX_TIMESTAMP('2025-07-01')),
    PARTITION p_2025_q3 VALUES LESS THAN (UNIX_TIMESTAMP('2025-10-01')),
    PARTITION p_2025_q4 VALUES LESS THAN (UNIX_TIMESTAMP('2026-01-01')),
    PARTITION p_2026_q1 VALUES LESS THAN (UNIX_TIMESTAMP('2026-04-01')),
    PARTITION p_2026_q2 VALUES LESS THAN (UNIX_TIMESTAMP('2026-07-01')),
    PARTITION p_current VALUES LESS THAN MAXVALUE
  );

-- ============================================================================
-- USER POSITIONS TABLE
-- ============================================================================
CREATE TABLE UserPositions (
    UpKey BIGINT UNSIGNED AUTO_INCREMENT,
    UpPoKey BIGINT UNSIGNED NOT NULL,
    UpUserAddress VARCHAR(42) NOT NULL,
    UpPositionID VARCHAR(100),
    UpLiquidity DECIMAL(64,0) DEFAULT 0,
    UpLiquidityUsd DECIMAL(20,2) DEFAULT 0,
    UpToken0Amount DECIMAL(64,0) DEFAULT 0,
    UpToken1Amount DECIMAL(64,0) DEFAULT 0,
    UpTickLower INT,
    UpTickUpper INT,
    UpPriceLower DECIMAL(36,18),
    UpPriceUpper DECIMAL(36,18),
    UpStakedAmount DECIMAL(64,0) DEFAULT 0,
    UpPendingRewards DECIMAL(64,0) DEFAULT 0,
    UpClaimedRewards DECIMAL(64,0) DEFAULT 0,
    UpFeesUsd DECIMAL(20,2) DEFAULT 0,
    UpImpermanentLoss DECIMAL(20,2) DEFAULT 0,
    UpIsActive BOOLEAN DEFAULT TRUE,
    UpOpenedAt TIMESTAMP NULL,
    UpClosedAt TIMESTAMP NULL,
    UpCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UpUpdatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    PRIMARY KEY (UpKey),

    FOREIGN KEY (UpPoKey) REFERENCES Pools(PoKey) ON DELETE CASCADE,

    CONSTRAINT chk_user_address_format
        CHECK (UpUserAddress REGEXP '^0x[a-fA-F0-9]{40}$'),

    UNIQUE KEY uk_user_pool_position (UpUserAddress, UpPoKey, UpPositionID),
    INDEX idx_user_positions_pool (UpPoKey),
    INDEX idx_user_positions_user (UpUserAddress),
    INDEX idx_user_positions_active (UpIsActive),
    INDEX idx_user_positions_liquidity (UpLiquidityUsd DESC)

) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;


-- ============================================================================
-- Daily Poold Stats
-- ============================================================================
CREATE TABLE DailyPoolStats (
    DpsKey BIGINT UNSIGNED AUTO_INCREMENT,
    DpsPoKey BIGINT UNSIGNED NOT NULL,
    DpsStatDate DATE NOT NULL,
    DpsAvgTvl DECIMAL(20,2),
    DpsMinTvl DECIMAL(20,2),
    DpsMaxTvl DECIMAL(20,2),
    DpsAvgApr DECIMAL(8,4),
    DpsMinApr DECIMAL(8,4),
    DpsMaxApr DECIMAL(8,4),
    DpsTotalVolume DECIMAL(20,2),
    DpsTotalFees DECIMAL(20,2),
    DpsTransactionCount INT UNSIGNED,
    DpsUniqueUsers INT UNSIGNED,
    DpsVolatilityScore DECIMAL(8,6),
    DpsLiquidityUtilization DECIMAL(8,6),
    DpsErrorCount INT UNSIGNED DEFAULT 0,
    DpsDataQualityScore DECIMAL(5,2) DEFAULT 10.00,
    DpsCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

    PRIMARY KEY (DpsKey),

    FOREIGN KEY (DpsPoKey) REFERENCES Pools(PoKey) ON DELETE CASCADE,

    UNIQUE KEY uk_pool_stat_date (DpsPoKey, DpsStatDate),
    INDEX idx_daily_stats_date (DpsStatDate DESC),
    INDEX idx_daily_stats_volume (DpsTotalVolume DESC),
    INDEX idx_daily_stats_tvl (DpsAvgTvl DESC),
    INDEX idx_daily_stats_quality (DpsDataQualityScore DESC)

) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;

-- ============================================================================
-- WALLET EXTRACTION SESSIONS TABLE
-- ============================================================================

CREATE TABLE WalletExtractionSessions (
    WesKey BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY COMMENT 'Auto-increment session key',
    WesSessionId VARCHAR(36) NOT NULL UNIQUE COMMENT 'Unique session identifier (UUID)',
    WesSessionName VARCHAR(255) NOT NULL COMMENT 'Human-readable session name',
    WesDescription TEXT COMMENT 'Session description and purpose',
    WesStatus ENUM('pending', 'running', 'paused', 'completed', 'failed', 'cancelled') NOT NULL DEFAULT 'pending' COMMENT 'Session processing status',
    WesStartedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP COMMENT 'When session started',
    WesCompletedAt TIMESTAMP NULL DEFAULT NULL COMMENT 'When session completed',
    WesPausedAt TIMESTAMP NULL DEFAULT NULL COMMENT 'When session was paused',
    
    -- Processing tracking fields
    WesStartTlKey BIGINT UNSIGNED DEFAULT NULL COMMENT 'Starting PairTransactionsLogs key',
    WesEndTlKey BIGINT UNSIGNED DEFAULT NULL COMMENT 'Ending PairTransactionsLogs key (NULL = latest)',
    WesCurrentTlKey BIGINT UNSIGNED DEFAULT NULL COMMENT 'Current PairTransactionsLogs key being processed',
    
    -- Statistics and metrics
    WesLogsProcessed BIGINT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'Number of logs processed in this session',
    WesWalletsFound BIGINT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'Number of wallets found in this session', 
    WesTotalWalletsFound BIGINT UNSIGNED DEFAULT 0 COMMENT 'Total wallets found',
    WesValidWalletsCount BIGINT UNSIGNED DEFAULT 0 COMMENT 'Number of valid wallets found',
    WesOccurrencesCreated BIGINT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'Number of wallet occurrences created',
    WesAbisRetrieved BIGINT UNSIGNED DEFAULT 0 COMMENT 'Number of ABIs retrieved',
    WesErrorCount INT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'Number of errors encountered',
    WesLastError TEXT DEFAULT NULL COMMENT 'Last error message',
    WesProcessingRate DECIMAL(10,2) DEFAULT NULL COMMENT 'Processing rate (logs per second)',
    WesEstimatedCompletion TIMESTAMP NULL DEFAULT NULL COMMENT 'Estimated completion time',

    -- Configuration and metadata
    WesConfiguration JSON DEFAULT NULL COMMENT 'Session configuration data',
    WesFinalStats JSON DEFAULT NULL COMMENT 'Final session statistics',
    WesSessionData JSON DEFAULT NULL COMMENT 'Additional session metadata',
    
    -- Audit fields  
    WesCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP COMMENT 'Record creation timestamp',
    WesUpdatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT 'Record last update timestamp',

    -- Indexes for performance
    INDEX idx_wes_session_id (WesSessionId),
    INDEX idx_wes_session_name (WesSessionName),
    INDEX idx_wes_status (WesStatus),
    INDEX idx_wes_started_at (WesStartedAt DESC),
    INDEX idx_wes_current_key (WesCurrentTlKey),
    INDEX idx_wes_key_range (WesStartTlKey, WesEndTlKey),
    INDEX idx_wes_processing_stats (WesLogsProcessed DESC, WesWalletsFound DESC),
    INDEX idx_wes_completion (WesCompletedAt DESC),
    INDEX idx_wes_active_sessions (WesStatus, WesStartedAt DESC)

) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC
COMMENT='Wallet extraction session tracking for discovering wallets from transaction logs - v4.0.0';


-- =====================================================================================
-- EXTRACTED WALLETS TABLE (Core wallet storage)
-- =====================================================================================

CREATE TABLE ExtractedWallets (
    EwKey BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY COMMENT 'Auto-increment wallet key',
    EwAddress VARCHAR(42) NOT NULL COMMENT 'Wallet address (0x followed by 40 hex chars)',
    EwAddressLower VARCHAR(42) AS (LOWER(EwAddress)) STORED COMMENT 'Lowercase address for faster lookups',
    EwSessionId VARCHAR(36) NOT NULL COMMENT 'Session ID that extracted this wallet',
    
    -- Extraction metadata
    EwExtractionMethod VARCHAR(100) NOT NULL COMMENT 'Method used to extract wallet (e.g., transaction_log_analysis)',
    EwValidationStatus ENUM('valid', 'invalid', 'unknown', 'pending') DEFAULT 'unknown' COMMENT 'Wallet validation status',
    EwExtractedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP COMMENT 'When wallet was extracted',
    EwExtractionData JSON DEFAULT NULL COMMENT 'Extraction metadata and context',
    
    -- Source tracking
    EwFirstSeenPtlKey BIGINT UNSIGNED NOT NULL COMMENT 'First PairTransactionsLogs key where seen',
    EwFirstSeenBlockNumber BIGINT UNSIGNED NOT NULL COMMENT 'First block number where seen',
    EwFirstSeenTransactionHash VARCHAR(66) NOT NULL COMMENT 'First transaction hash where seen',
    EwLastActivityBlock BIGINT UNSIGNED DEFAULT NULL COMMENT 'Last known activity block',
    EwSourceType VARCHAR(50) NOT NULL DEFAULT 'transaction_log' COMMENT 'Source type (transaction_log, manual, etc.)',
    EwSourceDescription TEXT COMMENT 'Description of how wallet was discovered',
    EwEventSignature VARCHAR(66) COMMENT 'Event signature if extracted from specific event',
    
    -- Validation and analysis
    EwConfidenceScore DECIMAL(3,2) DEFAULT 0.50 COMMENT 'Confidence score (0.00-1.00)',
    EwIsActive BOOLEAN DEFAULT TRUE COMMENT 'Whether wallet is active for processing',
    EwAbiRetrieved BOOLEAN DEFAULT FALSE COMMENT 'Whether ABI has been retrieved',
    EwIsVerified BOOLEAN DEFAULT FALSE COMMENT 'Whether wallet has been verified',
    EwTokenType VARCHAR(50) DEFAULT 'unknown' COMMENT 'Type of token/contract if known',
    
    -- Contract details (if applicable)
    EwContractAddress VARCHAR(42) COMMENT 'Contract address if this is a contract wallet',
    EwTokenName VARCHAR(255) COMMENT 'Token name if this is a token contract',
    EwTokenSymbol VARCHAR(100) COMMENT 'Token symbol if this is a token contract',
    
    -- Audit fields
    EwCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP COMMENT 'Record creation timestamp',
    EwUpdatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT 'Record last update timestamp',

    -- Constraints and indexes
    UNIQUE KEY uk_ew_address (EwAddressLower),
    INDEX idx_ew_address (EwAddress),
    INDEX idx_ew_session_id (EwSessionId),
    INDEX idx_ew_extraction_method (EwExtractionMethod),
    INDEX idx_ew_validation_status (EwValidationStatus),
    INDEX idx_ew_first_seen_ptl (EwFirstSeenPtlKey),
    INDEX idx_ew_first_seen_block (EwFirstSeenBlockNumber),
    INDEX idx_ew_source_type (EwSourceType),
    INDEX idx_ew_confidence (EwConfidenceScore DESC),
    INDEX idx_ew_active (EwIsActive),
    INDEX idx_ew_token_type (EwTokenType),
    INDEX idx_ew_extracted_at (EwExtractedAt DESC),
    INDEX idx_ew_contract_address (EwContractAddress),
    INDEX idx_ew_validation_extraction (EwValidationStatus, EwExtractionMethod),
    
    -- Foreign key constraint
    CONSTRAINT fk_ew_session
        FOREIGN KEY (EwSessionId) REFERENCES WalletExtractionSessions(WesSessionId)
        ON DELETE RESTRICT ON UPDATE CASCADE

) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC
COMMENT='Extracted wallet addresses from transaction log analysis - v4.0.0';

-- =====================================================================================
-- WALLET OCCURRENCES (Links wallets to multiple log entries)
-- =====================================================================================

CREATE TABLE WalletOccurrences (
    WoKey BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY COMMENT 'Auto-increment occurrence key',
    WoAddress VARCHAR(42) NOT NULL COMMENT 'Wallet address',
    WoWalletKey BIGINT UNSIGNED,
    WoTlKey BIGINT UNSIGNED,
    WoPoKey BIGINT UNSIGNED,
    WoSourceType VARCHAR(50) NOT NULL DEFAULT 'transaction_log' COMMENT 'Source type where wallet was found',
    WoSourceId BIGINT UNSIGNED COMMENT 'Source record ID (e.g., PtlKey)',
    WoOccurrenceCount INT UNSIGNED DEFAULT 1 COMMENT 'Number of occurrences',
    WoFirstSeen TIMESTAMP DEFAULT CURRENT_TIMESTAMP COMMENT 'First time seen',
    WoLastSeen TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT 'Last time seen',
    WoBlockNumber BIGINT UNSIGNED COMMENT 'Block number where found',
    WoTransactionHash VARCHAR(66) COMMENT 'Transaction hash where found',
    WoConfidenceScore DECIMAL(3,2) DEFAULT 0.50 COMMENT 'Confidence score for this occurrence',
    
    -- Audit fields
    WoCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP COMMENT 'Record creation timestamp',
    WoUpdatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT 'Record last update timestamp',

    -- Constraints and indexes
    UNIQUE KEY uk_wo_address_source (WoAddress, WoSourceType, WoSourceId),
    INDEX idx_wo_address (WoAddress),
    INDEX idx_wo_source_type (WoSourceType),
    INDEX idx_wo_source_id (WoSourceId),
    INDEX idx_wo_block_number (WoBlockNumber),
    INDEX idx_wo_transaction_hash (WoTransactionHash),
    INDEX idx_wo_first_seen (WoFirstSeen DESC),
    INDEX idx_wo_last_seen (WoLastSeen DESC),
    INDEX idx_wo_occurrence_count (WoOccurrenceCount DESC)

) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC
COMMENT='Wallet address occurrence tracking across multiple sources - v4.0.0';

-- =====================================================================================
-- CONTRACT ABI STORAGE
-- =====================================================================================

-- Create ContractABIs table
CREATE TABLE ContractABIs (
    CaKey BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    CaAddress VARCHAR(42) NOT NULL,
    CaAbiJson LONGTEXT,
    CaAbiHash VARCHAR(64),
    CaSource VARCHAR(50) DEFAULT 'etherscan',
    CaIsVerified BOOLEAN DEFAULT FALSE,
    CaVersion VARCHAR(255) NULL,
    CaErrorCount INT NOT NULL DEFAULT 0,
    CaCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    CaUpdatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    -- Constraints
    UNIQUE KEY uk_ca_address (CaAddress),

    -- Indexes
    INDEX idx_ca_updated (CaUpdatedAt),   
    INDEX idx_ca_address (CaAddress),
    INDEX idx_ca_hash (CaAbiHash),
    INDEX idx_ca_verified (CaIsVerified),
    INDEX idx_ca_source (CaSource)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;

-- ============================================================================
-- GET LOG SESSIONS TABLE
-- ============================================================================
CREATE TABLE IF NOT EXISTS GetLogSessions (
    GlsKey BIGINT UNSIGNED AUTO_INCREMENT,
    GlsSessionId VARCHAR(64) NOT NULL,
    GlsHost VARCHAR(255),
    GlsArgsJson JSON,
    GlsStatus ENUM('running', 'stopping', 'completed', 'stopped', 'failed') NOT NULL DEFAULT 'running',
    GlsStartedAt TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    GlsEndedAt TIMESTAMP NULL,
    GlsLastCheckpointAt TIMESTAMP NULL,
    GlsTotalCycles INT UNSIGNED DEFAULT 0,
    GlsTotalProcessed INT UNSIGNED DEFAULT 0,
    GlsTotalErrors INT UNSIGNED DEFAULT 0,
    GlsWorkersCount INT UNSIGNED DEFAULT 0 COMMENT 'Number of active workers in this session',
    GlsUpdatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    GlsCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    
    PRIMARY KEY (GlsKey),
    UNIQUE KEY uk_session_id (GlsSessionId),
    INDEX idx_status_created (GlsStatus, GlsCreatedAt)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================================================
-- GET LOG WORKERS TABLE
-- ============================================================================
CREATE TABLE GetLogWorkers (
    GlwWorkerId VARCHAR(64) PRIMARY KEY,
    GlwSessionId VARCHAR(64) NOT NULL,
    GlwPid INT UNSIGNED,
    GlwConcurrencySlots INT COMMENT 'Number of concurrent processing slots',
    GlwAddressesPerSlot INT COMMENT 'Number of addresses per processing slot',
    GlwProvider ENUM('NN', 'AY') NOT NULL COMMENT 'NowNodes or Alchemy',
    GlwLeaseUntil TIMESTAMP,
    GlwStatus ENUM('active','idle','processing','completed','stopped','failed','cleaned') DEFAULT 'active',
    GlwLastHeartbeatAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    GlwEndedAt TIMESTAMP NULL COMMENT 'Timestamp when worker was terminated/cleaned',
    GlwLastWindowRangeJson JSON,
    GlwRestartCount INT COMMENT 'Number of times this worker has been restarted',
    GlwLogsProcessed BIGINT UNSIGNED DEFAULT 0,
    GlwBlocksProcessed BIGINT UNSIGNED DEFAULT 0,
    GlwApiCallsCount INT UNSIGNED DEFAULT 0,
    GlwActiveSlots JSON,
    GlwCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    GlwUpdatedAt TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    
    FOREIGN KEY (GlwSessionId) REFERENCES GetLogSessions(GlsSessionId) ON DELETE CASCADE,
    INDEX idx_glw_session_status (GlwSessionId, GlwStatus),
    INDEX idx_glw_provider (GlwProvider),
    INDEX idx_glw_lease (GlwLeaseUntil),
    INDEX idx_glw_heartbeat (GlwLastHeartbeatAt)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC
  COMMENT='GetLog ABI worker management and heartbeat tracking';

-- =====================================================================================
-- CONTRACT ABI STORAGE
-- =====================================================================================

CREATE TABLE EventSignatureMap (
  EsKey BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  EsTopic0 CHAR(66),
  EsEventName VARCHAR(128) NOT NULL,
  EsParamTypes JSON NOT NULL,             -- e.g. ["address","uint256","address"]
  EsIndexedMask VARBINARY(32) NOT NULL,    -- bitmask: 1=indexed
  EsAddrPositions JSON NOT NULL,             -- index positions of address params [0,2]
  EsFirstSeenAt DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  EsLastSeenAt DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    -- Constraints
  UNIQUE KEY uk_es_topic0 (EsTopic0)

) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;

-- =====================================================================================
-- LOG PARSING STATE TRACKING
-- =====================================================================================
CREATE TABLE LogParsingState (
    LpsKey BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    LpsSessionId VARCHAR(36) NOT NULL,
    LpsStartTlKey BIGINT NOT NULL,
    LpsCurrentTlKey BIGINT NOT NULL,
    LpsEndTlKey BIGINT,
    LpsStatus ENUM('running', 'completed', 'paused', 'failed') DEFAULT 'running',
    LpsConfig JSON,
    LpsLogsProcessed BIGINT DEFAULT 0,
    LpsWalletsFound BIGINT DEFAULT 0,
    LpsOccurrencesFound BIGINT DEFAULT 0,
    LpsProcessingRate DECIMAL(8,2) DEFAULT 0.00,
    LpsParsingThreads DECIMAL(8,2) DEFAULT 0.00,
    LpsBatchSize BIGINT DEFAULT 0,
    LpsStartedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    LpsCompletedAt TIMESTAMP NULL,
    LpsLastError TEXT,
    LpsUpdatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    -- Constraints
    UNIQUE KEY uk_lps_session (LpsSessionId),

    -- Indexes
    INDEX idx_lps_status (LpsStatus),
    INDEX idx_lps_current (LpsCurrentTlKey),
    INDEX idx_lps_started (LpsStartedAt),
    INDEX idx_lps_completed (LpsCompletedAt)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;

-- =====================================================================================
-- NEW: WALLET VALIDATION TABLE (Track validation results)
-- =====================================================================================
-- ============================================================================
-- WALLET VALIDATION TABLE
-- ============================================================================

CREATE TABLE WalletValidation (
    WvKey BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY COMMENT 'Auto-increment validation key',
    WvAddress VARCHAR(42) NOT NULL COMMENT 'Wallet address being validated',
    WvStatus ENUM('valid', 'invalid', 'unknown', 'pending', 'failed') NOT NULL DEFAULT 'pending' COMMENT 'Validation result status',
    WvValidationMethod VARCHAR(100) NOT NULL COMMENT 'Method used for validation',
    WvValidatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP COMMENT 'When validation was performed',
    WvValidationData JSON DEFAULT NULL COMMENT 'Detailed validation results and metadata',
    WvConfidenceScore DECIMAL(3,2) DEFAULT NULL COMMENT 'Validation confidence score',
    WvValidatorVersion VARCHAR(20) DEFAULT NULL COMMENT 'Version of validator used',
    WvErrorMessage TEXT COMMENT 'Error message if validation failed',
    
    -- Audit fields
    WvCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP COMMENT 'Record creation timestamp',
    WvUpdatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT 'Record last update timestamp',

    -- Constraints and indexes
    UNIQUE KEY uk_wv_address (WvAddress),
    INDEX idx_wv_status (WvStatus),
    INDEX idx_wv_method (WvValidationMethod),
    INDEX idx_wv_validated_at (WvValidatedAt DESC),
    INDEX idx_wv_confidence (WvConfidenceScore DESC),
    INDEX idx_wv_status_method (WvStatus, WvValidationMethod)

) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC
COMMENT='Wallet address validation results and history - v4.0.0';


-- ============================================================================
-- KNOWN CONTRACTS TABLE
-- ============================================================================

CREATE TABLE KnownContracts (
  KcKey BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY COMMENT 'Auto-increment session key',
  KcAddress VARCHAR(42),
  KcType ENUM('router','factory','pair','token','multicall','other') NOT NULL,
  KcSource VARCHAR(64),
  KcNote   VARCHAR(255),
  KcCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

  UNIQUE KEY uk_kc_addres (KcAddress)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;

-- ============================================================================
-- EXCLUDED ADDRESSES 
-- ============================================================================

CREATE TABLE ExcludedAddresses (
  EaKey BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY COMMENT 'Auto-increment session key',
  EaAddress VARCHAR(42),
  EaReason  VARCHAR(128),
  EaCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

  UNIQUE KEY uk_ea_addres (EaAddress)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;


-- ============================================================================
-- WORKER ADRESS ASSIGNMENTS
-- ============================================================================

CREATE TABLE WorkerAddressAssignments (
    WaaKey BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    WaaWorkerId VARCHAR(255) NOT NULL COMMENT 'Worker ID processing this address',
    WaaSessionId VARCHAR(255) NOT NULL COMMENT 'Session ID for tracking',
    WaaConcurrencySlot INT NOT NULL COMMENT 'Slot number within worker',
    WaaWpsKey BIGINT UNSIGNED NOT NULL COMMENT 'Reference to WalletProcessingState',
    WaaStartBlock INT UNSIGNED NOT NULL COMMENT 'Starting block for processing',
    WaaEndBlock INT UNSIGNED NOT NULL COMMENT 'Ending block for processing',
    WaaStatus ENUM('assigned', 'processing', 'completed', 'failed') DEFAULT 'assigned',
    WaaAssignedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    WaaCompletedAt TIMESTAMP NULL,
    WaaErrorMessage TEXT NULL,
    
    -- Foreign keys and indexes
    INDEX idx_waa_worker_slot (WaaWorkerId, WaaConcurrencySlot),
    INDEX idx_waa_status (WaaStatus),
    INDEX idx_waa_wps_key (WaaWpsKey),
    INDEX idx_waa_session (WaaSessionId),
   UNIQUE KEY uk_waa_worker_slot_wps (WaaWorkerId, WaaConcurrencySlot, WaaWpsKey)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC
COMMENT='Enhanced wallet processing state tracking table - v4.0.0';

-- ======================================================================
-- SideCarProcess: sidecar work/state table (1 row per GetTxLogs.GtlKey)
-- ======================================================================

CREATE TABLE SideCarProcess (
  ScpKey              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  ScpGtlKey           BIGINT UNSIGNED NOT NULL,
  ScpSrcGtlKey        BIGINT UNSIGNED NOT NULL,

  ScpGtlAddressBin    BINARY(20) NOT NULL,   -- 20 bytes
  ScpGtlBlockNumber   INT UNSIGNED NOT NULL,
  ScpGtlTxHashBin     BINARY(32) NOT NULL,   -- 32 bytes
  ScpGtlLogIndex      INT UNSIGNED NOT NULL,
  ScpGtlTopic0Bin     BINARY(32) NOT NULL,   -- 32 bytes
  ScpGtlRemoved       TINYINT NOT NULL DEFAULT 0,

  ScpGtlAddress CHAR(42)
      CHARACTER SET ascii COLLATE ascii_bin
      AS (LOWER(CONCAT('0x', HEX(ScpGtlAddressBin)))) VIRTUAL,
  ScpGtlTxHash  CHAR(66)
      CHARACTER SET ascii COLLATE ascii_bin
      AS (LOWER(CONCAT('0x', HEX(ScpGtlTxHashBin)))) VIRTUAL,
  ScpGtlTopic0  CHAR(66)
      CHARACTER SET ascii COLLATE ascii_bin
      AS (LOWER(CONCAT('0x', HEX(ScpGtlTopic0Bin)))) VIRTUAL,
  ScpGtlTopic1Bin VARBINARY(32) NULL,
  ScpGtlTopic2Bin VARBINARY(32) NULL,
  ScpGtlTopic3Bin VARBINARY(32) NULL,

  -- Triage/workflow
  ScpClass            TINYINT UNSIGNED NULL,
  ScpHasAddrField     TINYINT NOT NULL DEFAULT 0,
  ScpQueue            INT UNSIGNED NOT NULL DEFAULT 0,
  ScpState            ENUM('pending','need_decode','need_fetch_tx','need_tx_proc','need_fetch_trace',
                            'work_decode','work_fetch_tx','work_tx_proc','work_fetch_trace',
                            'completed','failed','skipped','stale') NOT NULL DEFAULT 'pending',
  ScpNeedsTrace       TINYINT NOT NULL DEFAULT 0,

  -- Worker claim/retry
  ScpClaimedBy        VARCHAR(64) NULL,
  ScpClaimedAt        TIMESTAMP NULL,
  ScpAttempts         SMALLINT UNSIGNED NOT NULL DEFAULT 0,
  ScpLastError        VARCHAR(255) NULL,

  -- Using the ABI/event Data
  ScpHasAddr        TINYINT(1)  NULL,
  ScpLikelyWallet   TINYINT(1)  NULL,
  ScpNoWalletReason VARCHAR(64) NULL,
  ScpDecisionSrc    ENUM('abi','heuristics','manual'),
  ScpSigVersion     INT UNSIGNED NULL,
  ScpSigEvaluatedAt TIMESTAMP    NULL,
  ScpSkip           TINYINT(1)   NOT NULL DEFAULT 0,
  ScpEventName      VARCHAR(200) NULL, 
  ScpHeuristics     TINYINT      NOT NULL DEFAULT 0,

  -- Using the Transaction/Function Data
  ScpFuncSelector    VARBINARY(4) NULL COMMENT 'Function selector from tx.input (first 4 bytes after 0x)',
  ScpNeedsTx         TINYINT(1) NOT NULL DEFAULT 0 COMMENT '1 if wallet extraction requires tx.input decode',
  ScpRouterCandidate TINYINT(1) NOT NULL DEFAULT 0 COMMENT '1 if log is likely from router/AMM interaction',
  ScpFunctionName    VARCHAR(200) NULL, 

  -- Audit
  ScpCreatedAt        TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  ScpUpdatedAt        TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  ScpCompletedAt      TIMESTAMP NULL,
  ScpProcessedAt      TIMESTAMP NULL,

  PRIMARY KEY (ScpKey),

  UNIQUE KEY uk_scp_tx_log_bin (ScpGtlTxHashBin, ScpGtlLogIndex),

  INDEX idx_scp_src (ScpSrcGtlKey),
  INDEX idx_scp_txhash_bin (ScpGtlTxHashBin),
  INDEX idx_scp_address_bin (ScpGtlAddressBin),
  INDEX idx_scp_address (ScpGtlAddress),
-- Add indexes for topic columns
  INDEX idx_scp_topic0_bin (ScpGtlTopic0Bin),
  INDEX dx_scp_topic1_bin (ScpGtlTopic1Bin),
  INDEX idx_scp_topic2_bin  (ScpGtlTopic2Bin),
  INDEX idx_scp_topic3_bin (ScpGtlTopic3Bin),

  INDEX idx_scp_func_selector (ScpFuncSelector),
  INDEX idx_scp_needs_tx (ScpNeedsTx, ScpState),
  INDEX idx_scp_router (ScpRouterCandidate, ScpState),
  
  -- Keep your lane/claim indexes, but on binary for the hot path
  INDEX idx_scp_skip_state_queue (ScpSkip, ScpState, ScpQueue),
  INDEX idx_scp_worker_activity (ScpClaimedBy, ScpClaimedAt, ScpState),
  INDEX idx_scp_lane_priority (ScpQueue, ScpState, ScpGtlBlockNumber),
  INDEX idx_scp_addr_lane_state_bin
      (ScpGtlAddressBin, ScpQueue, ScpSkip, ScpState, ScpGtlBlockNumber, ScpGtlLogIndex),
  INDEX idx_scp_lane_state (ScpQueue, ScpSkip, ScpState, ScpGtlBlockNumber, ScpGtlLogIndex),
  INDEX idx_scp_state_decision (ScpState, ScpDecisionSrc, ScpKey),
  INDEX scp_claim_v1 (ScpState, ScpQueue, ScpClaimedBy, ScpGtlBlockNumber, ScpKey),
  INDEX scp_need_hashes_v1 (ScpState, ScpGtlBlockNumber, ScpGtlTxHashBin),

  -- Claim helper (unchanged)
  KEY idx_scp_claim (ScpState, ScpClaimedBy, ScpClaimedAt)
) ENGINE=InnoDB ROW_FORMAT=DYNAMIC;


-- ======================================================================
-- KTU: Key Table Unique update EventSignatureFacts and EventHeuristics
-- ======================================================================
CREATE TABLE KTU (
   KtuKey       bigint unsigned NOT NULL AUTO_INCREMENT,
   KtuScpKey    bigint unsigned NOT NULL,
   KtuProcessed tinyint(1) NOT NULL DEFAULT 0,
   KtuEh        TINYINT(1) NOT NULL DEFAULT 0,
   KtuEsf       TINYINT(1) NOT NULL DEFAULT 0,
   PRIMARY KEY (KtuKey),
   UNIQUE KEY uq_ktu_scpkey (KtuScpKey),
   KEY idx_ktu_processed (KtuProcessed)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ======================================================================
-- EventHeuristics: topic0 → triage flags (no RPC)
-- ======================================================================
CREATE TABLE EventHeuristics (
  EhTopic0       VARBINARY(32) PRIMARY KEY,
  EhEventName    VARCHAR(128)   NULL,
  EhHasAddr      TINYINT     NOT NULL,
  EhLikelyWallet TINYINT     NOT NULL,
  EhNote         VARCHAR(128)   NULL,
  EhQueue        TINYINT NOT NULL DEFAULT 20 COMMENT '10=FAST, 20=NORMAL, 30=DEEP' ,
  EhUpdatedAt    TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB ROW_FORMAT=DYNAMIC;

-- ======================================================================
-- DecodedLogs: decoded event args cache
-- ======================================================================
CREATE TABLE DecodedLogs (
  DlKey        BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  DlScpKey BIGINT UNSIGNED NOT NULL,
  DlEventName  VARCHAR(128),
  DlArgsJson   JSON,
  DlHasAddress TINYINT NOT NULL DEFAULT 0,
  DlCreatedAt  TIMESTAMP DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB ROW_FORMAT=DYNAMIC;

-- ======================================================================
-- txTransactions: transaction metadata (tx.from/tx.to/input)
-- ======================================================================
CREATE TABLE Transactions (
  TxKey         BIGINT UNSIGNED AUTO_INCREMENT,
  TxHashBin     BINARY(32),
  TxFrom        BINARY(20) NULL,
  TxTo          BINARY(20) NULL,
  TxInput       LONGBLOB   NULL,
  TxBlockNumber INT UNSIGNED NULL,
  TxIndex       INT UNSIGNED NULL,
  TxStatus      TINYINT    NULL,
  TxCreatedAt   TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (TxKey),
  UNIQUE KEY uq_tx_hash (TxHashBin),                      -- avoids double counting in trigger
  UNIQUE KEY uq_tx_block_index (TxBlockNumber, TxIndex),  -- you named it INDEX before; make it UNIQUE
  INDEX idx_txtx_from  (TxFrom),
  INDEX idx_txtx_to    (TxTo),
  INDEX idx_txtx_block (TxBlockNumber)
) ENGINE=InnoDB ROW_FORMAT=DYNAMIC;


-- ======================================================================
-- adAddressDirectory: cache for EOA vs contract
-- ======================================================================
CREATE TABLE AddressDirectory (
  AdAddress        BINARY(20) PRIMARY KEY,
  AdIsContract     TINYINT  NOT NULL,
  AdLabel          VARCHAR(64) NULL,
  AdFirstSeenBlock INT UNSIGNED NULL,
  AdUpdatedAt      TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB ROW_FORMAT=DYNAMIC;

-- ======================================================================
-- InfraAddresses: known infra (routers/pairs/tokens)
-- ======================================================================
CREATE TABLE InfraAddresses (
  IaAddress   BINARY(20) PRIMARY KEY,
  IaRole      ENUM('router','factory','pair','token','multicall','posmgr','other') NOT NULL,
  IaSource    VARCHAR(64),
  IaNote      VARCHAR(255),
  IaCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB ROW_FORMAT=DYNAMIC;

-- ======================================================================
-- WalletInteractions: final deduped wallet interactions
-- ======================================================================
CREATE TABLE WalletInteractions (
  WiKey        BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  WiWallet     BINARY(20)  NOT NULL,
  WiPool       BINARY(20)  NOT NULL,
  WiTxHash     VARCHAR(66) NOT NULL,
  WiScpKey BIGINT UNSIGNED NOT NULL,
  WiEventName  VARCHAR(128) NOT NULL,
  WiRole       VARCHAR(32)  NOT NULL,
  WiConfidence TINYINT      NOT NULL,
  WiSource     VARCHAR(16)  NOT NULL,
  WiCreatedAt  TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

  UNIQUE KEY uk_wi_wallet_pool_tx (WiWallet, WiPool, WiTxHash, WiRole),
  INDEX idx_wi_wallet (WiWallet),
  INDEX wi_wallet_recent_v1 (WiWallet, WiUpdatedAt),
  INDEX idx_wi_pool   (WiPool),
  INDEX idx_wi_tx     (WiTxHash)
) ENGINE=InnoDB ROW_FORMAT=DYNAMIC;

-- ======================================================================
-- Mirror: optional hot-column mirror (only if raw scans too heavy)
-- ======================================================================
CREATE TABLE Mirror (
  MrGtlKey        BIGINT UNSIGNED PRIMARY KEY,
  MrGtlAddress    BINARY(20)    NOT NULL,
  MrGtlBlockNumber INT UNSIGNED NOT NULL,
  MrGtlTxHash     VARCHAR(66)   NOT NULL,
  MrGtlLogIndex   INT UNSIGNED  NOT NULL,
  MrGtlTopic0     VARBINARY(32) NULL,
  MrGtlRemoved    TINYINT    NOT NULL DEFAULT 0,
  UNIQUE KEY uk_mr_tx_log (MrGtlTxHash, MrGtlLogIndex),
  INDEX idx_mr_addr_block (MrGtlAddress, MrGtlBlockNumber),
  INDEX idx_mr_topic0 (MrGtlTopic0)
) ENGINE=InnoDB ROW_FORMAT=DYNAMIC;

-- ======================================================================
-- Event Signature Facts: 
-- ======================================================================
CREATE TABLE EventSignatureFacts (
  EsfKey              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  EsfTopic0           BINARY(32)  NOT NULL,       -- keccak256(event signature)
  EsfEventName        VARCHAR(128) NULL DEFAULT NULL,
  EsfParamCount       TINYINT UNSIGNED NOT NULL DEFAULT 0,
  EsfIndexedCount     TINYINT UNSIGNED NULL DEFAULT NULL,
  EsfHasAddr          TINYINT(1) NOT NULL DEFAULT 0,          -- 1 if any param.type == 'address'
  EsfLikelyWallet     TINYINT(1) NOT NULL DEFAULT 0,          -- 1 for Transfer/Swap/Mint/Burn (or heuristics)
  EsfAddrParamPosJson JSON        NULL,                       -- e.g., [0,1]
  EsfQueue            SMALLINT UNSIGNED NOT NULL DEFAULT 20,  -- 10 FAST, 20 NORMAL, 30 DEEP, 90 SKIP
  EsfUpdatedAt        TIMESTAMP   NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (EsfKey),                                   
  UNIQUE KEY (EsfTopic0),
  KEY idx_esf_queue (EsfQueue)
) ENGINE=InnoDB;

-- ======================================================================
-- Find Wallet Workers: 
-- ======================================================================
CREATE TABLE FindWalletWorkers (
  FwwKey          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  FwwWhen         TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FwwWorkerId     VARCHAR(32) NOT NULL,
  FwwLane         TINYINT NOT NULL,              -- 10/20/30
  FwwClaimed      INT UNSIGNED NOT NULL,
  FwwDecodedWallets INT UNSIGNED NOT NULL,
  FwwDecodedNoWallets INT UNSIGNED NOT NULL,
  FwwSkipped      INT UNSIGNED NOT NULL,         -- ScpSkip=1 encountered
  FwwAbiMissing   INT UNSIGNED NOT NULL,
  FwwDecodeErrors INT UNSIGNED NOT NULL,
  FwwAvgLatencyMs INT UNSIGNED NOT NULL,
  FwwP95LatencyMs INT UNSIGNED NOT NULL,
  PRIMARY KEY (FwwKey),
  KEY idx_fww_when (FwwWhen),
  KEY idx_fww_worker (FwwWorkerId, FwwWhen)
) ENGINE=InnoDB;

-- =============================================================================
-- FUNCTION HEURISTICS TABLE
-- =============================================================================
-- Stores function signatures and their wallet-extraction characteristics
-- Similar to EventHeuristics but for function selectors
CREATE TABLE IF NOT EXISTS FunctionHeuristics (
    FhKey           BIGINT UNSIGNED AUTO_INCREMENT,
    FhSelector      VARBINARY(4) NOT NULL COMMENT 'First 4 bytes of keccak256(signature)',
    FhName          VARCHAR(128) NOT NULL COMMENT 'Function name only',
    FhSignature     VARCHAR(512) NOT NULL COMMENT 'Full signature: name(type1,type2,...)',
    FhParamCount    TINYINT UNSIGNED NOT NULL DEFAULT 0,
    FhHasRecipient  TINYINT NOT NULL DEFAULT 0 COMMENT '1 if params contain to/recipient/owner',
    FhRecipientPos  JSON NULL COMMENT 'Array of param indices that are recipient addresses',
    -- Helper: first recipient index (quick checks w/o JSON parsing)
    FhRecipientPos0 INT NULL,
    FhIsRouterLike  TINYINT NOT NULL DEFAULT 0 COMMENT '1 if typical router/AMM function',
    FhLikelyWallet  TINYINT NOT NULL DEFAULT 0 COMMENT '1 if function inputs encode wallet addresses',
    FhNote          VARCHAR(255) NULL,
    FhQueue         TINYINT NOT NULL,   
    FhCreatedAt     TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FhUpdatedAt     TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    PRIMARY KEY (FhKey),
    UNIQUE KEY uk_fh_selector (FhSelector),
    INDEX idx_fh_name (FhName),
    INDEX idx_fh_router (FhIsRouterLike),
    INDEX idx_fh_wallet (FhLikelyWallet),
    INDEX idx_fh_recipient (FhHasRecipient),
    INDEX idx_fh_recipient0 (FhRecipientPos0)
) ENGINE=InnoDB ROW_FORMAT=DYNAMIC
COMMENT='Function signature heuristics for wallet extraction';



CREATE TABLE FunctionSignatureFacts (
   FsfKey              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
   FsfSelector4        BINARY(4)  NOT NULL,       -- function selector (keccak256[0:4])
   FsfFuncName         VARCHAR(128) NOT NULL,     -- e.g. "transfer"
   FsfParamCount       TINYINT UNSIGNED NOT NULL, -- number of params in signature
   FsfHasAddr          TINYINT NOT NULL,       -- 1 if any param.type == 'address'
   FsfLikelyWallet     TINYINT NOT NULL,       -- 1 if wallet-related (transfer, swap, mint, etc.)
   FsfAddrParamPosJson JSON NULL,                 -- JSON array of address param positions (e.g., [0,1])
   FsfQueue            TINYINT NOT NULL,          -- processing queue: 10 FAST, 20 NORMAL, 30 DEEP, 90 SKIP
   FsfUpdatedAt        TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
                           ON UPDATE CURRENT_TIMESTAMP,
   PRIMARY KEY (FsfKey),
   UNIQUE KEY uq_fsf_selector (FsfSelector4),
   KEY idx_fsf_queue (FsfQueue)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
-- =============================================================================
-- EVENT-FUNCTION CORRELATION TABLE (OPTIONAL)
-- =============================================================================
-- Maps which functions typically emit which events
-- Enables pre-classification of logs that need tx.input decode

CREATE TABLE IF NOT EXISTS EventFunctionCorrelation (
    EfcKey          BIGINT UNSIGNED AUTO_INCREMENT,
    EfcTopic0       VARBINARY(32) NOT NULL COMMENT 'Event signature (topic0)',
    EfcSelector     VARBINARY(4) NOT NULL COMMENT 'Function selector',
    EfcEmitter      BINARY(20) NULL COMMENT 'Optional contract emitter scope',
    EfcConfidence   TINYINT UNSIGNED NOT NULL DEFAULT 50 COMMENT 'Confidence score 0-100',
    EfcSampleCount  INT UNSIGNED DEFAULT 0 COMMENT 'Number of observations',
    EfcNote         VARCHAR(255) NULL,
    EfcCreatedAt    TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    EfcUpdatedAt    TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    PRIMARY KEY (EfcKey),
    UNIQUE KEY uk_efc_topic_sel_emit (EfcTopic0, EfcSelector, EfcEmitter),
    INDEX idx_efc_topic0 (EfcTopic0),
    INDEX idx_efc_selector (EfcSelector),
    INDEX idx_efc_emitter (EfcEmitter),
    INDEX idx_efc_confidence (EfcConfidence)
) ENGINE=InnoDB ROW_FORMAT=DYNAMIC
COMMENT='Correlation between events and functions for routing optimization';

-- =============================================================================
-- Process Wallet Log
-- =============================================================================
CREATE TABLE ProcessWalletLog (
    PwlKey BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY COMMENT 'Auto-increment state ID',

    PwlAddress VARCHAR(42) NOT NULL UNIQUE COMMENT 'Wallet address being processed',
    PwlName VARCHAR(100) COMMENT 'Friendly label for the wallet',
    PwlChainId INT UNSIGNED NOT NULL DEFAULT 146 COMMENT 'Chain ID (default Sonic)',

    PwlStartBlock BIGINT UNSIGNED NOT NULL DEFAULT 1 COMMENT 'Starting block for log retrieval',
    PwlEndBlock   BIGINT UNSIGNED DEFAULT NULL COMMENT 'Ending block (NULL = latest)',
    PwlLastProcessedBlock BIGINT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'Last successfully processed block',

    PwlStatus ENUM('pending','processing','completed','failed','partial','paused')
        NOT NULL DEFAULT 'pending' COMMENT 'Current processing status',
    PwlPriority INT UNSIGNED DEFAULT 50 COMMENT 'Higher = process sooner',

    PwlProvider ENUM('NN','AY') NULL COMMENT 'Assigned data source: NN=NowNodes, AY=Alchemy',
    PwlSessionId VARCHAR(255) DEFAULT NULL COMMENT 'Session identifier for grouping',
    PwlAssignedWorkerId VARCHAR(255) NULL COMMENT 'Worker handling this wallet',
    PwlAssignedSlot INT DEFAULT NULL COMMENT 'Worker slot assignment',
    PwlSlotHeartbeat TIMESTAMP NULL COMMENT 'Worker slot heartbeat',
    PwlSlotLeaseExpiry TIMESTAMP NULL COMMENT 'Lease expiry',

    PwlBlocksProcessed BIGINT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'Number of blocks processed',
    PwlTotalLogs BIGINT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'Logs retrieved for this wallet',
    PwlApiCallCount BIGINT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'Number of API calls made',

    PwlProcessingStarted TIMESTAMP NULL DEFAULT NULL COMMENT 'When processing started',
    PwlProcessingCompleted TIMESTAMP NULL DEFAULT NULL COMMENT 'When processing finished',
    PwlLastCheckpoint TIMESTAMP NULL DEFAULT NULL COMMENT 'Last checkpoint',
    PwlProcessingRate BIGINT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'Logs per second or blocks per second',

    PwlRetryCount INT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'Retry attempts',
    PwlConsecutiveErrors INT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'Consecutive errors count',
    PwlLastError INT UNSIGNED DEFAULT NULL COMMENT 'Error code if failed',
    PwlErrorMessage TEXT DEFAULT NULL COMMENT 'Last error message',

    PwlCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP COMMENT 'Record creation time',
    PwlLastSuccessfulUpdate TIMESTAMP DEFAULT CURRENT_TIMESTAMP COMMENT 'Last success update',
    PwlLastUpdated TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT 'Last row update',
    PwlAssignedAt TIMESTAMP NULL COMMENT 'When this wallet was assigned to a worker',

    UNIQUE KEY uq_pwl_address (PwlAddress),
    KEY idx_pwl_status_priority (PwlStatus, PwlPriority),
    KEY idx_pwl_lastblock (PwlLastProcessedBlock)
) ENGINE=InnoDB ROW_FORMAT=DYNAMIC;


-- =============================================================================
-- Process Wallet Log
-- =============================================================================
CREATE TABLE WalletLogs (
  WlKey BIGINT UNSIGNED AUTO_INCREMENT,              -- Auto-generated
  WlBlockNumber INT UNSIGNED NOT NULL,               -- int(block_number, 16)
  WlAddress BINARY(20) NOT NULL,                     -- bytes.fromhex(address[2:])
  WlData BLOB NULL,                                  -- bytes.fromhex(data[2:])
  WlSessionId VARBINARY(64) NULL,                    -- session_id.encode('utf-8')
  WlTopic0 VARBINARY(32) NULL,                       -- bytes.fromhex(topics[0][2:])
  WlTopic1 VARBINARY(32) NULL,
  WlTopic2 VARBINARY(32) NULL,
  WlTopic3 VARBINARY(32) NULL,
  WlTxHash VARCHAR(66) NOT NULL,                     -- transactionHash as string
  WlLogIndex INT UNSIGNED NOT NULL,                  -- int(logIndex, 16)
  WlRemoved TINYINT NOT NULL DEFAULT 0,              -- 1 if removed else 0
  WlCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

  PRIMARY KEY (WlKey),
  UNIQUE KEY uq_walletlog (WlTxHash, WlLogIndex),    -- dedupe: one row per log
  KEY idx_wl_block (WlBlockNumber),
  KEY idx_wl_address (WlAddress)
) ENGINE=InnoDB ROW_FORMAT=DYNAMIC;


-- Barrier gate to hold lanes until ABI pre-processing is complete
CREATE TABLE ProcessingGates (
  PgKey       BIGINT UNSIGNED AUTO_INCREMENT,
  PgKeyID     VARCHAR(64) NOT NULL,
  PgKeyValue  VARCHAR(64) NOT NULL,
  PgUpdatedAt DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (PgKey),
  UNIQUE KEY uq_pgid (PgKeyID)
) ENGINE=InnoDB;

CREATE TABLE BlockFetch (
  BfKey       BIGINT UNSIGNED AUTO_INCREMENT,
  BfNumber     INT NOT NULL,                            -- PRIMARY lookup key
  BfParity     TINYINT NOT NULL,                        -- 0=even (NowNodes), 1=odd (Alchemy)
  BfProvider   ENUM('nownodes','alchemy') NOT NULL,
  BfTxExpected INT NULL,                                -- len(txs) from header
  BfTxInserted INT NOT NULL DEFAULT 0,                  -- incremented by trigger on Transactions
  BfReady      TINYINT NOT NULL DEFAULT 0,              -- 1 when all txs inserted
  BfStatus     ENUM('pending','in_progress','ready','failed') NOT NULL DEFAULT 'pending',
  BfLeaseOwner VARCHAR(64) NULL,                        -- worker id
  BfLeaseUntil DATETIME NULL,
  BfErrCode    VARCHAR(64) NULL,
  BfErrMsg     VARCHAR(255) NULL,
  BfCreatedAt  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  BfUpdatedAt  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (BfKey),
  UNIQUE KEY uq_bf_number (BfNumber),
  INDEX idx_status_lease (BfStatus, BfLeaseUntil),
  INDEX idx_ready (BfReady, BfNumber),
  INDEX idx_provider (BfProvider, BfNumber),
  INDEX idx_parity (BfParity, BfNumber)
) ENGINE=InnoDB ROW_FORMAT=DYNAMIC;



CREATE TABLE Blocks (
  -- ---------- Core identity ----------
  BlkKey              BIGINT UNSIGNED AUTO_INCREMENT,
  BlkNumber           INT UNSIGNED NOT NULL,                -- block number (height)
  BlkHashBin          BINARY(32) NOT NULL,                  -- block hash (raw 32-byte)
  BlkParentHashBin    BINARY(32) NOT NULL,                  -- parent hash (link)
  BlkStateRootBin     BINARY(32) NULL,                      -- state root
  BlkTxRootBin        BINARY(32) NULL,                      -- transaction trie root
  BlkReceiptsRootBin  BINARY(32) NULL,                      -- receipts trie root
  BlkMinerBin         BINARY(20) NULL,                      -- miner / validator address
  BlkDifficultyWei    DECIMAL(38,0) NULL,                   -- difficulty
  BlkGasUsed          BIGINT UNSIGNED NULL,                 -- total gas used
  BlkGasLimit         BIGINT UNSIGNED NULL,                 -- gas limit
  BlkBaseFeeWei       DECIMAL(38,0) NULL,                   -- base fee per gas (EIP-1559)
  BlkTimestamp        DATETIME NOT NULL,                    -- UTC timestamp
  BlkTxCount          INT UNSIGNED NOT NULL DEFAULT 0,      -- transaction count
  BlkSizeBytes        INT UNSIGNED NULL,                    -- raw size of block in bytes
  BlkNonceBin         BINARY(8) NULL,                       -- PoW nonce
  BlkSha3UnclesBin    BINARY(32) NULL,                      -- uncles hash
  BlkExtraData        VARBINARY(128) NULL,                  -- extraData field

  -- ---------- Operational / derived ----------
  BlkParity           TINYINT, -- computed: 0 even, 1 odd
  BlkProvider         ENUM('nownodes','alchemy','other') DEFAULT 'nownodes',
  BlkFetchedAt        DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  BlkUpdatedAt        DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
                            ON UPDATE CURRENT_TIMESTAMP,

  -- ---------- Raw JSON payload ----------
  BlkJsonRaw          LONGBLOB NULL,                        -- uncompressed raw JSON
  -- If you prefer compression later, see BlkJsonZstd below
  -- BlkJsonZstd       LONGBLOB NULL,                        -- zstd-compressed JSON

  PRIMARY KEY (BlkKey),
  UNIQUE KEY uq_blk_number (BlkNumber),
  UNIQUE KEY uq_blk_hash (BlkHashBin),
  -- ---------- Indexes ----------
  INDEX idx_blk_ts (BlkTimestamp),
  INDEX idx_blk_parity (BlkParity, BlkNumber),
  INDEX idx_blk_provider (BlkProvider, BlkNumber)
) ENGINE=InnoDB ROW_FORMAT=DYNAMIC;


CREATE TABLE BlockOrder (
  BoKey         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  BoBlockNumber INT UNSIGNED NOT NULL,
  BoCreatedAt   TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (BoKey),
  UNIQUE KEY uq_bo_block (BoBlockNumber)
) ENGINE=InnoDB ROW_FORMAT=DYNAMIC;


-- FILE: ./schemas/02-CreateSystemTable.sql --
-- ============================================================================
-- SYSTEM AND CONFIGURATION TABLES
-- ============================================================================

USE DexSwapx;

-- ============================================================================
-- SYSTEM EVENTS TABLE
-- ============================================================================
CREATE TABLE SystemEvents (
  SeKey INT UNSIGNED AUTO_INCREMENT,
  SeEventType VARCHAR(64) NOT NULL,
  SeDescription TEXT NOT NULL,
  SeSeverity ENUM('info','warning','error','critical') NOT NULL DEFAULT 'info',
  SeStatus ENUM('active','resolved','snoozed') NOT NULL DEFAULT 'active',
  SeDataJson JSON NULL,
  SeNotificationSent TINYINT NOT NULL DEFAULT 0,
  SeProcessingTimeMs INT NULL,
  SeCreatedAt TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  SeRunnerName VARCHAR(64) NULL,
  SeResolvedAt DATETIME NULL,
  SeResolutionMessage VARCHAR(512) NULL,  

  PRIMARY KEY (SeKey),
  INDEX idx_data_setype (SeEventType),
  INDEX idx_data_seseverity (SeSeverity),
  INDEX idx_data_sestatus (SeStatus),
  INDEX idx_data_secreatedat (SeCreatedAt)
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;

-- ============================================================================
-- DATA SOURCES TABLE
-- ============================================================================
CREATE TABLE DataSources (
    DsKey INT UNSIGNED AUTO_INCREMENT,
    DsSourceName VARCHAR(50) NOT NULL UNIQUE,
    DsSourceUrl VARCHAR(255),
    DsChainId INT UNSIGNED,
    DsIsActive BOOLEAN DEFAULT TRUE,
    DsIsHealthy BOOLEAN DEFAULT TRUE,
    DsLastSuccessAt TIMESTAMP NULL,
    DsLastErrorAt TIMESTAMP NULL,
    DsLastErrorMessage TEXT,
    DsSuccessCount INT UNSIGNED DEFAULT 0,
    DsErrorCount INT UNSIGNED DEFAULT 0,
    DsAvgResponseTimeMs INT UNSIGNED,
    DsRateLimitPerMinute INT UNSIGNED DEFAULT 300,
    DsRequestsThisMinute INT UNSIGNED DEFAULT 0,
    DsRateLimitResetAt TIMESTAMP NULL,
    DsFetchIntervalMinutes INT UNSIGNED DEFAULT 5,
    DsTimeoutSeconds INT UNSIGNED DEFAULT 30,
    DsMaxRetries TINYINT UNSIGNED DEFAULT 3,
    DsCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    DsUpdatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    
    PRIMARY KEY (DsKey),
    
    INDEX idx_data_sources_active (DsIsActive),
    INDEX idx_data_sources_healthy (DsIsHealthy),
    INDEX idx_data_sources_chain (DsChainId),
    INDEX idx_data_sources_rate_limit (DsRateLimitResetAt)
    
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;

-- ============================================================================
-- ALERT RULES TABLE
-- ============================================================================
CREATE TABLE AlertRules (
    ArKey INT UNSIGNED AUTO_INCREMENT,
    ArRuleName VARCHAR(100) NOT NULL UNIQUE,
    ArDescription TEXT,
    ArRuleType ENUM('threshold', 'change_percentage', 'anomaly', 'custom', 'address_validation', 'dex_specific', 'lcw_sync') NOT NULL,
    ArMetricName VARCHAR(50) NOT NULL,
    ArThresholdValue DECIMAL(20,8),
    ArComparisonOperator ENUM('>', '<', '>=', '<=', '=', '!='),
    ArChangePercentage DECIMAL(8,4),
    ArChangeTimeframeMinutes INT UNSIGNED,
    ArPoolFilter JSON,
    ArTokenFilter JSON,
    ArIsActive BOOLEAN DEFAULT TRUE,
    ArCooldownMinutes INT UNSIGNED DEFAULT 60,
    ArMaxAlertsPerDay INT UNSIGNED DEFAULT 10,
    ArActions JSON NOT NULL,
    ArLastTriggeredAt TIMESTAMP NULL,
    ArTriggerCount INT UNSIGNED DEFAULT 0,
    ArCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    ArUpdatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    
    PRIMARY KEY (ArKey),
    
    INDEX idx_alert_rules_active (ArIsActive),
    INDEX idx_alert_rules_metric (ArMetricName),
    INDEX idx_alert_rules_type (ArRuleType),
    INDEX idx_alert_rules_cooldown (ArLastTriggeredAt, ArCooldownMinutes)
    
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;

-- ============================================================================
-- ALERT HISTORY TABLE
-- ============================================================================
CREATE TABLE AlertHistory (
    AhKey BIGINT UNSIGNED AUTO_INCREMENT,
    AhRuleID INT UNSIGNED NOT NULL,
    AhPoKey BIGINT UNSIGNED,
    AhAlertTitle VARCHAR(255) NOT NULL,
    AhAlertMessage TEXT NOT NULL,
    AhSeverity ENUM('low', 'medium', 'high', 'critical') DEFAULT 'medium',
    AhTriggerValue DECIMAL(20,8),
    AhPreviousValue DECIMAL(20,8),
    AhThresholdValue DECIMAL(20,8),
    AhAlertData JSON,
    AhStatus ENUM('active', 'acknowledged', 'resolved', 'false_positive') DEFAULT 'active',
    AhResponseTime DECIMAL(10,3) COMMENT 'Time to acknowledge/resolve in seconds',
    AhCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    AhResolvedAt TIMESTAMP NULL,
    
    PRIMARY KEY (AhKey),
    
    FOREIGN KEY (AhRuleID) REFERENCES AlertRules(ArKey) ON DELETE CASCADE,
    FOREIGN KEY (AhPoKey) REFERENCES Pools(PoKey) ON DELETE SET NULL,
    
    INDEX idx_alert_history_rule_created (AhRuleID, AhCreatedAt DESC),
    INDEX idx_alert_history_severity_created (AhSeverity, AhCreatedAt DESC),
    INDEX idx_alert_history_status (AhStatus, AhCreatedAt DESC)
    
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;

-- ============================================================================
-- API RATE LIMITS TABLE
-- ============================================================================
CREATE TABLE ApiRateLimits (
    ArlKey INT UNSIGNED AUTO_INCREMENT,
    ArlApiKey VARCHAR(100) NOT NULL,
    ArlEndpoint VARCHAR(255) NOT NULL,
    ArlRequestCount INT UNSIGNED DEFAULT 0,
    ArlWindowStart TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    ArlWindowSizeMinutes INT UNSIGNED DEFAULT 60,
    ArlMaxRequests INT UNSIGNED DEFAULT 1000,
    ArlIsBlocked BOOLEAN DEFAULT FALSE,
    ArlBlockedUntil TIMESTAMP NULL,
    ArlBlockedReason TEXT,
    ArlSuccessRate DECIMAL(5,2) DEFAULT 100.00,
    ArlAvgResponseTime DECIMAL(10,3),
    ArlCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    ArlUpdatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    PRIMARY KEY (ArlKey),
    UNIQUE KEY uk_api_rate_limit (ArlApiKey, ArlEndpoint),
    INDEX idx_rate_limit_window (ArlWindowStart, ArlApiKey),
    INDEX idx_rate_limit_blocked (ArlIsBlocked, ArlBlockedUntil),
    INDEX idx_rate_limit_performance (ArlSuccessRate DESC, ArlAvgResponseTime ASC)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================================================
-- CHAIN CONFIG TABLE
-- ============================================================================
CREATE TABLE ChainConfig (
    CcKey INT UNSIGNED AUTO_INCREMENT,
    CcChainId INT UNSIGNED NOT NULL UNIQUE,
    CcChainName VARCHAR(50) NOT NULL,
    CcRpcUrl VARCHAR(255) NOT NULL,
    CcBackupRpcUrls JSON,
    CcBlockExplorerUrl VARCHAR(255),
    CcNativeCurrency VARCHAR(10),
    CcDexScreenerSlug VARCHAR(20),
    CcIsActive BOOLEAN DEFAULT TRUE,
    CcGasLimit INT UNSIGNED DEFAULT 500000,
    CcGasPriceGwei INT UNSIGNED DEFAULT 20,
    CcConfirmationBlocks INT UNSIGNED DEFAULT 12,
    CcMaxAddressLength INT UNSIGNED DEFAULT 42,
    CcAddressFormat VARCHAR(50) DEFAULT '^0x[a-fA-F0-9]{40}$',
    CcCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    CcUpdatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    
    PRIMARY KEY (CcKey),
    INDEX idx_chain_config_active (CcIsActive),
    INDEX idx_chain_config_slug (CcDexScreenerSlug)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================================================
-- ERROR LOG TABLE
-- ============================================================================
CREATE TABLE ErrorLog (
    ElKey BIGINT UNSIGNED AUTO_INCREMENT,
    ElErrorId VARCHAR(100) UNIQUE COMMENT 'Unique error identifier for tracking',
    ElErrorType ENUM('api_error', 'database_error', 'scraping_error', 'validation_error', 'system_error', 'address_error', 'rate_limit_error', 'dex_integration_error', 'lcw_sync_error') NOT NULL,
    ElSeverity ENUM('low', 'medium', 'high', 'critical') DEFAULT 'medium',
    ElSource VARCHAR(100) NOT NULL COMMENT 'Module/function that generated the error',
    ElMessage TEXT NOT NULL,
    ElStackTrace TEXT,
    ElErrorData JSON,
    ElContext JSON COMMENT 'Additional context about the error',
    ElOccurrenceCount INT UNSIGNED DEFAULT 1,
    ElFirstOccurredAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    ElLastOccurredAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    ElIsResolved BOOLEAN DEFAULT FALSE,
    ElResolvedAt TIMESTAMP NULL,
    ElResolvedBy VARCHAR(100),
    ElResolutionNotes TEXT,
    ElAutoResolved BOOLEAN DEFAULT FALSE,
    
    PRIMARY KEY (ElKey),
    INDEX idx_error_log_type_severity (ElErrorType, ElSeverity),
    INDEX idx_error_log_source (ElSource),
    INDEX idx_error_log_resolved (ElIsResolved, ElLastOccurredAt DESC),
    INDEX idx_error_log_cleanup (ElLastOccurredAt, ElIsResolved),
    INDEX idx_error_log_id (ElErrorId),
    INDEX idx_error_log_occurrence (ElOccurrenceCount DESC)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================================================
-- PERFORMANCE METRICS TABLE
-- ============================================================================
CREATE TABLE PerformanceMetrics (
    PmKey BIGINT UNSIGNED AUTO_INCREMENT,
    PmOperation VARCHAR(100) NOT NULL,
    PmExecutionTimeMs INT UNSIGNED NOT NULL,
    PmMemoryUsageMb DECIMAL(8,2),
    PmCpuUsagePercent DECIMAL(5,2),
    PmRowsProcessed INT UNSIGNED,
    PmCacheHitRate DECIMAL(5,2),
    PmDatabaseConnections INT UNSIGNED,
    PmApiRequestsCount INT UNSIGNED,
    PmErrorCount INT UNSIGNED DEFAULT 0,
    PmSuccessRate DECIMAL(5,2) DEFAULT 100.00,
    PmAdditionalData JSON,
    PmTimestamp TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    
    PRIMARY KEY (PmKey),
    INDEX idx_perf_metrics_operation (PmOperation, PmTimestamp DESC),
    INDEX idx_perf_metrics_cleanup (PmTimestamp),
    INDEX idx_perf_metrics_performance (PmExecutionTimeMs DESC, PmSuccessRate ASC),
    INDEX idx_perf_metrics_cache (PmCacheHitRate DESC)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================================================
-- Runner Metrics (aka PLATFORM METRICS) TABLE 
-- ============================================================================
CREATE TABLE RunnerMetrics (
    RmKey BIGINT UNSIGNED AUTO_INCREMENT,
    RmDate DATE NOT NULL UNIQUE,
    RmTotalPools INT UNSIGNED DEFAULT 0,
    RmActivePools INT UNSIGNED DEFAULT 0,
    RmTotalTokens INT UNSIGNED DEFAULT 0,
    RmTotalTvl DECIMAL(20,2) DEFAULT 0,
    RmTotalVolume24h DECIMAL(20,2) DEFAULT 0,
    RmTotalFees24h DECIMAL(20,2) DEFAULT 0,
    RmTotalTransactions24h INT UNSIGNED DEFAULT 0,
    RmAvgApr DECIMAL(8,4) DEFAULT 0,
    RmMedianApr DECIMAL(8,4) DEFAULT 0,
    RmUniqueUsers24h INT UNSIGNED DEFAULT 0,
    RmNewPools24h INT UNSIGNED DEFAULT 0,
    RmAddressCleaningCount INT UNSIGNED DEFAULT 0,
    RmErrorsResolved INT UNSIGNED DEFAULT 0,
    RmSystemUptime DECIMAL(5,2) DEFAULT 100.00,
    RmLcwSyncedTokens INT UNSIGNED DEFAULT 0,
    RmLcwSyncSuccess DECIMAL(5,2) DEFAULT 100.00,
    RmTopPoolsByTvl JSON,
    RmTopPoolsByVolume JSON,
    RmTopPoolsByApr JSON,
    RmCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    
    PRIMARY KEY (RmKey),
    
    INDEX idx_platform_metrics_date (RmDate DESC),
    INDEX idx_platform_metrics_tvl (RmTotalTvl DESC)

    
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;

-- ============================================================================
-- SYSTEM CONFIG TABLE WITH LIVE COIN WATCH SETTINGS
-- ============================================================================
CREATE TABLE SystemConfig (
    ScKey INT UNSIGNED AUTO_INCREMENT,
    ScConfigKey VARCHAR(200) NOT NULL UNIQUE,
    ScConfigValue TEXT NOT NULL,
    ScConfigType ENUM('string', 'number', 'boolean', 'json') DEFAULT 'string',
    ScDescription TEXT,
    ScIsSecret BOOLEAN DEFAULT FALSE,
    ScEnvironment VARCHAR(20) DEFAULT 'production',
    ScValidationRule VARCHAR(255),
    ScLastModifiedBy VARCHAR(100),
    ScCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    ScUpdatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    
    PRIMARY KEY (ScKey),
    
    INDEX idx_system_config_key (ScConfigKey),
    INDEX idx_system_config_env (ScEnvironment),
    INDEX idx_system_config_type (ScConfigType)
    
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC
  COMMENT='System configuration settings with type validation and environment support';

-- =====================================================================================
-- PROCESSING PERFORMANCE LOG TABLE
-- =====================================================================================
CREATE TABLE ProcessingPerformanceLog (
  PplKey BIGINT UNSIGNED  AUTO_INCREMENT,
  PplRunnerName VARCHAR(64) NOT NULL,
  PplPhase VARCHAR(64),
  PplItemsTotal INT,
  PplMetric VARCHAR(100) , 
  PplValue DECIMAL(36,18), 
  PplUnit VARCHAR(100) ,
  PplWorkerId VARCHAR(20), 
  PplItemsSucceeded INT,
  PplItemsFailed INT,
  PplDurationMs INT,
  PplStartedAt DATETIME,
  PplEndedAt DATETIME,
  PplSuccess TINYINT,
  PplModule VARCHAR(100) COMMENT 'Module inserting the log',
  PplOperation VARCHAR(100) COMMENT 'reason for the log',
  PplRunId VARCHAR(100) COMMENT 'Process ID',
  PplStep VARCHAR(100),
  PplStatus VARCHAR(100),
  PplNotes VARCHAR(2000),
  PplEntity VARCHAR(100),
  PplEntityKey BIGINT UNSIGNED COMMENT 'Number of logs found in range',
  PplAddress VARCHAR(42) COMMENT 'Wallet address',
  PplBlockStart BIGINT UNSIGNED COMMENT 'Starting block number',
  PplBlockEnd BIGINT UNSIGNED COMMENT 'Ending block number',
  PplLogsFound INT UNSIGNED COMMENT 'Number of logs found in range',
  PplProcessingTimeMs INT UNSIGNED COMMENT 'Processing time in milliseconds',
  PplApiResponseTimeMs INT UNSIGNED COMMENT 'API response time in milliseconds',
  PplProcessingRate DECIMAL(15,4) COMMENT 'Processing rate for this chunk',
  PplTimestamp TIMESTAMP DEFAULT CURRENT_TIMESTAMP COMMENT 'When this chunk was processed',  
  PplExtraJson JSON,
  PplCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  PplUpdatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

  PRIMARY KEY (PplKey)
)COMMENT='Processing performance log for detailed analytics - v4.0.0';

-- =====================================================================================
-- PROCESSING STATISTICS TABLE
-- =====================================================================================
CREATE TABLE ProcessingStatistics (
  PsKey BIGINT UNSIGNED AUTO_INCREMENT COMMENT 'Auto-increment statistics ID',
  PsRunnerName VARCHAR(64) NOT NULL,
  PsStatDate DATE,
  PsHour TINYINT UNSIGNED COMMENT 'Hour of day (0-23) for hourly stats',
  PsItemsTotal INT DEFAULT 0,
  PsItemsSucceeded INT DEFAULT 0,
  PsItemsFailed INT DEFAULT 0,
  PsAvgDurationMs INT DEFAULT 0,
  PsAvgProcessingRate DECIMAL(20,4),
  PsMaxProcessingRate DECIMAL(20,4),
  PsApiCallsPerSecond DECIMAL(20,4),
  PsLogsPerSecond DECIMAL(20,4),
  PsUniqueAddressesProcessed INT DEFAULT 0,
  PsMemoryUsageMB DECIMAL(20,4),
  PsCpuUsagePercent DECIMAL(20,4),
  PsDate DATE NULL COMMENT 'Statistics date',
  PsWalletsProcessed INT UNSIGNED DEFAULT 0 COMMENT 'Number of wallets processed',
  PsLogsProcessed BIGINT UNSIGNED DEFAULT 0 COMMENT 'Number of logs processed',
  PsTransactionsProcessed BIGINT UNSIGNED DEFAULT 0 COMMENT 'Number of transactions processed',
  PsBlocksProcessed BIGINT UNSIGNED DEFAULT 0 COMMENT 'Number of blocks processed',
  PsProcessingTime DECIMAL(10,2) COMMENT 'Total processing time in seconds',
  PsApiCalls BIGINT UNSIGNED DEFAULT 0 COMMENT 'Total API calls made',
  PsErrors INT UNSIGNED DEFAULT 0 COMMENT 'Number of errors encountered',
  PsUpdatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PsCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,  
  PRIMARY KEY (PsKey),
  UNIQUE KEY uk_runner_date_hour (PsRunnerName, PsStatDate, PsHour),
 INDEX idx_runner (PsRunnerName)
) COMMENT='Enhanced daily/hourly processing statistics table - v4.0.0';


-- =====================================================================================
-- PROCESSING Checkpoint TABLE
-- =====================================================================================
CREATE TABLE ProcessingCheckpoints (
    PcKey BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    PcComponent VARCHAR(50) NOT NULL COMMENT 'Component name (wallet_extraction, etc.)',
    PcLastProcessedId BIGINT UNSIGNED NOT NULL COMMENT 'Last processed record ID',
    PcLastProcessedTimestamp TIMESTAMP NULL COMMENT 'Timestamp of last processed record',
    PcTotalProcessed BIGINT UNSIGNED DEFAULT 0 COMMENT 'Total records processed',
    PcValidWalletsFound BIGINT UNSIGNED DEFAULT 0 COMMENT 'Valid wallets found so far',
    PcCheckpointData JSON DEFAULT NULL COMMENT 'Additional checkpoint metadata',
    PcCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    PcUpdatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    UNIQUE KEY uk_pc_component (PcComponent),
    INDEX idx_pc_last_processed_id (PcLastProcessedId),
    INDEX idx_pc_last_processed_timestamp (PcLastProcessedTimestamp),
    INDEX idx_pc_total_processed (PcTotalProcessed),
    INDEX idx_pc_updated (PcUpdatedAt)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
COMMENT='Processing checkpoint tracking for resumable operations';

-- =====================================================================================
-- System Log TABLE
-- =====================================================================================
CREATE TABLE SystemLogs (
  SlKey         BIGINT AUTO_INCREMENT PRIMARY KEY,
  SlLevel       VARCHAR(16) NOT NULL,          -- INFO/WARN/ERROR/DEBUG
  SlLogger      VARCHAR(128) NOT NULL,
  SlMessage     TEXT NOT NULL,
  SlCreatedAt   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  SlExtra       JSON NULL,

  INDEX sl_level_ts (SlLevel, SlCreatedAt)
) ENGINE=InnoDB;

-- =====================================================================================
-- Processing ProgressTABLE
-- =====================================================================================
CREATE TABLE ProcessingProgress (
    PpId INT PRIMARY KEY DEFAULT 1,
    PpTotalRows INT UNSIGNED NOT NULL DEFAULT 0,
    PpProcessedRows INT UNSIGNED NOT NULL DEFAULT 0,
    PpPendingRows INT UNSIGNED NOT NULL DEFAULT 0,
    PpErrorRows INT UNSIGNED NOT NULL DEFAULT 0,
    PpInProgressRows INT UNSIGNED NOT NULL DEFAULT 0,
    PpLastRefreshAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    
    CHECK (PpId = 1)
) ENGINE=InnoDB;




-- FILE: ./functions/10-CreateFunctionUtility.sql --
-- ============================================================================
-- UTILITY FUNCTIONS
-- ============================================================================

USE DexSwapx;

DELIMITER $$

-- ============================================================================
-- Address cleaning and validation functions
-- ============================================================================

-- Enhanced address cleaning function
CREATE FUNCTION fn_clean_address(raw_address VARCHAR(255)) RETURNS VARCHAR(42)
READS SQL DATA
DETERMINISTIC
COMMENT 'Clean and validate blockchain address'
BEGIN
    DECLARE cleaned_address VARCHAR(42) DEFAULT '';
    
    IF raw_address IS NULL OR raw_address = '' THEN
        RETURN '';
    END IF;
    
    SET raw_address = TRIM(raw_address);
    
    IF (LENGTH(raw_address) - LENGTH(REPLACE(raw_address, '0x', ''))) > 2 THEN
        SET cleaned_address = SUBSTRING_INDEX(raw_address, '-', 1);
        IF LENGTH(cleaned_address) > 42 THEN
            SET cleaned_address = SUBSTRING(cleaned_address, 1, 42);
        END IF;
    ELSE
        SET cleaned_address = raw_address;
    END IF;
    
    IF NOT (cleaned_address REGEXP '^0x[a-fA-F0-9]{40}$') THEN
        IF cleaned_address REGEXP '^0x' AND LENGTH(cleaned_address) > 42 THEN
            SET cleaned_address = SUBSTRING(cleaned_address, 1, 42);
        ELSEIF NOT cleaned_address REGEXP '^0x' AND LENGTH(cleaned_address) = 40 THEN
            SET cleaned_address = CONCAT('0x', cleaned_address);
        ELSE
            RETURN '';
        END IF;
    END IF;
    
    SET cleaned_address = LOWER(cleaned_address);
    
    IF LENGTH(cleaned_address) != 42 THEN
        RETURN '';
    END IF;
    
    RETURN cleaned_address;
END$$

-- ============================================================================
-- Validate the Processing Rate
-- ============================================================================
CREATE FUNCTION fn_ValidateProcessingRate(rate DECIMAL(15,4))
RETURNS DECIMAL(15,4)
READS SQL DATA
DETERMINISTIC
BEGIN
    -- Return a reasonable processing rate
    CASE
        WHEN rate IS NULL OR rate < 0 THEN RETURN 0;
        WHEN rate > 10000000 THEN RETURN 10000000; -- Cap at 10M blocks/sec
        ELSE RETURN rate;
    END CASE;
END $$

-- ============================================================================
-- Address validation function
-- ============================================================================
CREATE FUNCTION fn_validate_address(input_address VARCHAR(255))
RETURNS BOOLEAN
READS SQL DATA
DETERMINISTIC
BEGIN
    DECLARE cleaned_address VARCHAR(42);

    -- Handle NULL input
    IF input_address IS NULL THEN
        RETURN FALSE;
    END IF;

    -- Clean the address first
    SET cleaned_address = LOWER(TRIM(input_address));

    -- Ensure it starts with 0x
    IF NOT cleaned_address LIKE '0x%' THEN
        SET cleaned_address = CONCAT('0x', cleaned_address);
    END IF;

    -- Check length (must be exactly 42 characters: 0x + 40 hex chars)
    IF LENGTH(cleaned_address) != 42 THEN
        RETURN FALSE;
    END IF;

    -- Validate hex characters (0-9, a-f only)
    IF cleaned_address NOT REGEXP '^0x[0-9a-f]{40}$' THEN
        RETURN FALSE;
    END IF;

    -- Additional checks for obviously invalid addresses
    IF cleaned_address = '0x0000000000000000000000000000000000000000' THEN
        RETURN FALSE;
    END IF;

    IF cleaned_address = '0xffffffffffffffffffffffffffffffffffffffff' THEN
        RETURN FALSE;
    END IF;

    RETURN TRUE;
END$$

-- ============================================================================
-- Format number function
-- ============================================================================
CREATE FUNCTION fn_format_number(num DECIMAL(20,2)) RETURNS VARCHAR(20)
READS SQL DATA
DETERMINISTIC
COMMENT 'Format number with K, M, B suffixes'
BEGIN
    DECLARE result VARCHAR(20);
    
    IF num IS NULL THEN
        RETURN '0';
    END IF;
    
    IF num < 0 THEN
        SET num = ABS(num);
        SET result = '-';
    ELSE
        SET result = '';
    END IF;
    
    IF num >= 1000000000 THEN
        SET result = CONCAT(result, FORMAT(num / 1000000000, 2), 'B');
    ELSEIF num >= 1000000 THEN
        SET result = CONCAT(result, FORMAT(num / 1000000, 2), 'M');
    ELSEIF num >= 1000 THEN
        SET result = CONCAT(result, FORMAT(num / 1000, 2), 'K');
    ELSE
        SET result = CONCAT(result, FORMAT(num, 2));
    END IF;
    
    RETURN result;
END$$
-- ============================================================================
-- Format social links function
-- ============================================================================
CREATE FUNCTION fn_format_social_links(links_json JSON) RETURNS TEXT
READS SQL DATA
DETERMINISTIC
COMMENT 'Format social links JSON into readable text'
BEGIN
    DECLARE result TEXT DEFAULT '';
    DECLARE platform_url VARCHAR(1000);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        RETURN '';
    END;

    IF links_json IS NULL THEN
        RETURN '';
    END IF;

    -- Extract and format each social platform
    SET platform_url = JSON_UNQUOTE(JSON_EXTRACT(links_json, '$.website'));
    IF platform_url IS NOT NULL AND platform_url != 'null' AND platform_url != '' THEN
        SET result = CONCAT(result, 'Website: ', platform_url, '\n');
    END IF;

    SET platform_url = JSON_UNQUOTE(JSON_EXTRACT(links_json, '$.twitter'));
    IF platform_url IS NOT NULL AND platform_url != 'null' AND platform_url != '' THEN
        SET result = CONCAT(result, 'Twitter: ', platform_url, '\n');
    END IF;

    SET platform_url = JSON_UNQUOTE(JSON_EXTRACT(links_json, '$.telegram'));
    IF platform_url IS NOT NULL AND platform_url != 'null' AND platform_url != '' THEN
        SET result = CONCAT(result, 'Telegram: ', platform_url, '\n');
    END IF;

    SET platform_url = JSON_UNQUOTE(JSON_EXTRACT(links_json, '$.discord'));
    IF platform_url IS NOT NULL AND platform_url != 'null' AND platform_url != '' THEN
        SET result = CONCAT(result, 'Discord: ', platform_url, '\n');
    END IF;

    RETURN TRIM(result);
END$$


DELIMITER ;




-- FILE: ./functions/11-CreateFunctionLcwConfig.sql --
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




-- FILE: ./triggers/20-CreateTrigger.sql --
-- ============================================================================
-- TRIGGER 
-- ============================================================================

USE DexSwapx;

DELIMITER $$
-- =====================================================================================
-- Enhanced pool error detection trigger
-- =====================================================================================
CREATE TRIGGER tr_pools_error_detection
AFTER UPDATE ON Pools
FOR EACH ROW
BEGIN
    -- Detect anomalous APR values
    IF NEW.PoApr > 1000 AND OLD.PoApr < 1000 THEN
        INSERT INTO ErrorLog (ElErrorType, ElSeverity, ElSource, ElMessage, ElErrorData) 
        VALUES ('validation_error', 'high', 'pools_apr_validation', 
                CONCAT('Extremely high APR detected: ', NEW.PoApr, '% for pool ', NEW.PoName),
                JSON_OBJECT('pool_key', NEW.PoKey, 'pool_address', NEW.PoPoolAddressClean, 
                           'old_apr', OLD.PoApr, 'new_apr', NEW.PoApr));
    END IF;
    
    -- Detect TVL anomalies with safe division
    IF NEW.PoTvl > 0 AND OLD.PoTvl > 0 THEN
        IF (NEW.PoTvl / NULLIF(OLD.PoTvl, 0) > 10 OR OLD.PoTvl / NULLIF(NEW.PoTvl, 0) > 10) THEN
            INSERT INTO ErrorLog (ElErrorType, ElSeverity, ElSource, ElMessage, ElErrorData) 
            VALUES ('validation_error', 'medium', 'pools_tvl_validation', 
                    CONCAT('Large TVL change detected for pool ', NEW.PoName),
                    JSON_OBJECT('pool_key', NEW.PoKey, 'pool_address', NEW.PoPoolAddressClean,
                               'old_tvl', OLD.PoTvl, 'new_tvl', NEW.PoTvl));
        END IF;
    END IF;
    
    -- Detect address format changes
    IF NEW.PoPoolAddressClean != OLD.PoPoolAddressClean THEN
        INSERT INTO SystemEvents (SeEventType, SeTitle, SeDescription, SeSeverity, SeDataJson) 
        VALUES ('address_cleaned', 'Pool Address Updated',
                CONCAT('Pool address changed from "', OLD.PoPoolAddressClean, '" to "', NEW.PoPoolAddressClean, '"'),
                'info',
                JSON_OBJECT('old_address', OLD.PoPoolAddressClean, 'new_address', NEW.PoPoolAddressClean));
    END IF;
END$$
-- =====================================================================================
-- Enhanced token metrics update trigger
-- =====================================================================================
CREATE TRIGGER tr_pools_update_token_metrics
AFTER UPDATE ON Pools
FOR EACH ROW
BEGIN
    -- Only proceed if we have valid token IDs and addresses
    IF NEW.PoToken0 IS NOT NULL AND NEW.PoToken0 > 0 AND NEW.PoPoolAddressClean != '' THEN
        -- Update token0 metrics
        UPDATE Tokens SET
            TkVolume24h = COALESCE((
                SELECT SUM(p.PoVolume24h)
                FROM Pools p
                WHERE (p.PoToken0 = NEW.PoToken0 OR p.PoToken1 = NEW.PoToken0)
                  AND p.PoIsActive = TRUE
                  AND p.PoPoolAddressClean != ''
                  AND p.PoVolume24h IS NOT NULL
            ), 0),
            TkLiquidity = COALESCE((
                SELECT SUM(p.PoTvl)
                FROM Pools p
                WHERE (p.PoToken0 = NEW.PoToken0 OR p.PoToken1 = NEW.PoToken0)
                  AND p.PoIsActive = TRUE
                  AND p.PoPoolAddressClean != ''
                  AND p.PoTvl IS NOT NULL
            ), 0),
            TkPoolCount = COALESCE((
                SELECT COUNT(*)
                FROM Pools p
                WHERE (p.PoToken0 = NEW.PoToken0 OR p.PoToken1 = NEW.PoToken0)
                  AND p.PoIsActive = TRUE
                  AND p.PoPoolAddressClean != ''
            ), 0),
            TkUpdatedAt = NOW()
        WHERE TkKey = NEW.PoToken0;
    END IF;
    
    -- Update token1 metrics
    IF NEW.PoToken1 IS NOT NULL AND NEW.PoToken1 > 0 AND NEW.PoPoolAddressClean != '' THEN
        UPDATE Tokens SET
            TkVolume24h = COALESCE((
                SELECT SUM(p.PoVolume24h)
                FROM Pools p
                WHERE (p.PoToken0 = NEW.PoToken1 OR p.PoToken1 = NEW.PoToken1)
                  AND p.PoIsActive = TRUE
                  AND p.PoPoolAddressClean != ''
                  AND p.PoVolume24h IS NOT NULL
            ), 0),
            TkLiquidity = COALESCE((
                SELECT SUM(p.PoTvl)
                FROM Pools p
                WHERE (p.PoToken0 = NEW.PoToken1 OR p.PoToken1 = NEW.PoToken1)
                  AND p.PoIsActive = TRUE
                  AND p.PoPoolAddressClean != ''
                  AND p.PoTvl IS NOT NULL
            ), 0),
            TkPoolCount = COALESCE((
                SELECT COUNT(*)
                FROM Pools p
                WHERE (p.PoToken0 = NEW.PoToken1 OR p.PoToken1 = NEW.PoToken1)
                  AND p.PoIsActive = TRUE
                  AND p.PoPoolAddressClean != ''
            ), 0),
            TkUpdatedAt = NOW()
        WHERE TkKey = NEW.PoToken1;
    END IF;
END$$
-- =====================================================================================
-- Enhanced system events logging trigger
-- =====================================================================================
CREATE TRIGGER tr_pools_log_events
AFTER UPDATE ON Pools
FOR EACH ROW
BEGIN
    -- Log significant TVL changes with safe division
    IF OLD.PoTvl IS NOT NULL AND OLD.PoTvl > 0 AND NEW.PoTvl IS NOT NULL AND NEW.PoPoolAddressClean != '' THEN
        IF (CASE 
                WHEN OLD.PoTvl > 0 THEN ABS(NEW.PoTvl - OLD.PoTvl) / OLD.PoTvl 
                ELSE 0 
            END) > 0.2 THEN
            INSERT INTO SystemEvents (
                SeEventType, SeTitle, SeDescription, SeSeverity, SeDataJson
            ) VALUES (
                'large_tvl_change',
                CONCAT('Large TVL change in ', NEW.PoName),
                CONCAT('TVL changed from ', fn_format_number(OLD.PoTvl), ' to ', fn_format_number(NEW.PoTvl)),
                'warning',
                JSON_OBJECT('pool_address', NEW.PoPoolAddressClean, 'old_tvl', OLD.PoTvl, 'new_tvl', NEW.PoTvl)
            );
        END IF;
    END IF;
    
    -- Log high APR alerts
    IF NEW.PoApr > 100 AND (OLD.PoApr IS NULL OR OLD.PoApr <= 100) AND NEW.PoPoolAddressClean != '' THEN
        INSERT INTO SystemEvents (
            SeEventType, SeTitle, SeDescription, SeSeverity, SeDataJson
        ) VALUES (
            'high_apr_alert',
            CONCAT('High APR detected in ', NEW.PoName),
            CONCAT('APR is ', NEW.PoApr, '%'),
            'warning',
            JSON_OBJECT('pool_address', NEW.PoPoolAddressClean, 'apr', NEW.PoApr)
        );
    END IF;
    
    -- Log pool status changes
    IF NEW.PoIsActive != OLD.PoIsActive THEN
        INSERT INTO SystemEvents (
            SeEventType, SeTitle, SeDescription, SeSeverity, SeDataJson
        ) VALUES (
            CASE WHEN NEW.PoIsActive THEN 'pool_created' ELSE 'pool_removed' END,
            CONCAT('Pool status changed: ', NEW.PoName),
            CONCAT('Pool is now ', CASE WHEN NEW.PoIsActive THEN 'active' ELSE 'inactive' END),
            'info',
            JSON_OBJECT('pool_address', NEW.PoPoolAddressClean, 'is_active', NEW.PoIsActive)
        );
    END IF;
END$$
-- =====================================================================================
-- Enhanced safety triggers for inserts
-- =====================================================================================
CREATE TRIGGER tr_pools_insert_safety
BEFORE INSERT ON Pools
FOR EACH ROW
BEGIN
    -- Clean the address before insert
    SET NEW.PoPoolAddress = fn_clean_address(NEW.PoPoolAddress);
    
    -- Ensure no zero values that could cause division by zero
    IF NEW.PoTvl <= 0 THEN SET NEW.PoTvl = 0.01; END IF;
    IF NEW.PoVolume24h < 0 THEN SET NEW.PoVolume24h = 0; END IF;
    IF NEW.PoLiquidity <= 0 THEN SET NEW.PoLiquidity = GREATEST(NEW.PoTvl, 0.01); END IF;
    IF NEW.PoLiquidityUsd <= 0 THEN SET NEW.PoLiquidityUsd = GREATEST(NEW.PoTvl, 0.01); END IF;
    IF NEW.PoFeeTier <= 0 THEN SET NEW.PoFeeTier = 0.003; END IF;
    
    -- Cap APR at reasonable maximum
    IF NEW.PoApr > 10000 THEN SET NEW.PoApr = 10000; END IF;
    IF NEW.PoApr < 0 THEN SET NEW.PoApr = 0; END IF;
    
    -- Set chain ID if not provided
    IF NEW.PoChainId IS NULL OR NEW.PoChainId = 0 THEN SET NEW.PoChainId = 146; END IF;
END$$
-- =====================================================================================
-- Enhanced safety triggers for updates
-- =====================================================================================
CREATE TRIGGER tr_pools_update_safety
BEFORE UPDATE ON Pools
FOR EACH ROW
BEGIN
    -- Clean the address if it changed
    IF NEW.PoPoolAddress != OLD.PoPoolAddress THEN
        SET NEW.PoPoolAddress = fn_clean_address(NEW.PoPoolAddress);
    END IF;
    
    -- Ensure no zero values that could cause division by zero
    IF NEW.PoTvl <= 0 THEN SET NEW.PoTvl = GREATEST(OLD.PoTvl, 0.01); END IF;
    IF NEW.PoVolume24h < 0 THEN SET NEW.PoVolume24h = 0; END IF;
    IF NEW.PoLiquidity <= 0 THEN SET NEW.PoLiquidity = GREATEST(NEW.PoTvl, 0.01); END IF;
    IF NEW.PoLiquidityUsd <= 0 THEN SET NEW.PoLiquidityUsd = GREATEST(NEW.PoTvl, 0.01); END IF;
    IF NEW.PoFeeTier <= 0 THEN SET NEW.PoFeeTier = COALESCE(OLD.PoFeeTier, 0.003); END IF;
    
    -- Cap APR at reasonable maximum
    IF NEW.PoApr > 10000 THEN SET NEW.PoApr = 10000; END IF;
    IF NEW.PoApr < 0 THEN SET NEW.PoApr = 0; END IF;
END$$
-- =====================================================================================
-- Token address validation trigger
-- =====================================================================================
CREATE TRIGGER tr_tokens_insert_safety
BEFORE INSERT ON Tokens
FOR EACH ROW
BEGIN
    -- Clean the address before insert
    SET NEW.TkAddress = fn_clean_address(NEW.TkAddress);
    
    -- Set chain ID if not provided
    IF NEW.TkChainId IS NULL OR NEW.TkChainId = 0 THEN SET NEW.TkChainId = 146; END IF;
    
    -- Ensure non-negative values
    IF NEW.TkVolume24h < 0 THEN SET NEW.TkVolume24h = 0; END IF;
    IF NEW.TkLiquidity < 0 THEN SET NEW.TkLiquidity = 0; END IF;
    IF NEW.TkPoolCount < 0 THEN SET NEW.TkPoolCount = 0; END IF;
END$$
-- =====================================================================================
-- Token address validation trigger for updates
-- =====================================================================================
CREATE TRIGGER tr_tokens_update_safety
BEFORE UPDATE ON Tokens
FOR EACH ROW
BEGIN
    -- Clean the address if it changed
    IF NEW.TkAddress != OLD.TkAddress THEN
        SET NEW.TkAddress = fn_clean_address(NEW.TkAddress);
    END IF;
    
    -- Ensure non-negative values
    IF NEW.TkVolume24h < 0 THEN SET NEW.TkVolume24h = 0; END IF;
    IF NEW.TkLiquidity < 0 THEN SET NEW.TkLiquidity = 0; END IF;
    IF NEW.TkPoolCount < 0 THEN SET NEW.TkPoolCount = 0; END IF;
END$$
-- =====================================================================================
-- Trigger to update wallet priority based on performance
-- =====================================================================================
CREATE TRIGGER tr_update_wallet_priority
BEFORE UPDATE ON WalletProcessingState
FOR EACH ROW
BEGIN
    -- Cap processing rate to reasonable maximum (10 million blocks/sec)
    IF NEW.WpsProcessingRate > 10000000 THEN
        SET NEW.WpsProcessingRate = 10000000;
    END IF;

    -- Set to 0 if negative (shouldn't happen but safety check)
    IF NEW.WpsProcessingRate < 0 THEN
        SET NEW.WpsProcessingRate = 0;
    END IF;

    -- Update priority based on processing rate and error count
    IF NEW.WpsProcessingRate > 10 AND NEW.WpsConsecutiveErrors = 0 THEN
        SET NEW.WpsPriority = 1; -- High priority for fast, error-free wallets
    ELSEIF NEW.WpsProcessingRate > 5 AND NEW.WpsConsecutiveErrors <= 1 THEN
        SET NEW.WpsPriority = 2; -- Medium-high priority
    ELSEIF NEW.WpsConsecutiveErrors >= 3 THEN
        SET NEW.WpsPriority = 5; -- Low priority for error-prone wallets
    END IF;

    -- Update last successful update timestamp if no errors
    IF NEW.WpsStatus IN ('processing', 'completed') AND NEW.WpsLastError IS NULL THEN
        SET NEW.WpsLastSuccessfulUpdate = CURRENT_TIMESTAMP;
    END IF;

    -- Reset consecutive errors on successful processing
    IF NEW.WpsLastProcessedBlock > OLD.WpsLastProcessedBlock AND NEW.WpsLastError IS NULL THEN
        SET NEW.WpsConsecutiveErrors = 0;
    END IF;

    -- Ensure WpsTotalLogs never decreases unexpectedly (data integrity check)
    -- IF NEW.WpsTotalLogs < OLD.WpsTotalLogs AND NEW.WpsStatus != 'pending' THEN
        -- If logs decreased and we're not resetting, keep the old value
        -- SET NEW.WpsTotalLogs = OLD.WpsTotalLogs;
    -- END IF;
    -- Ensure counters never decrease (hard guard)
    IF NEW.WpsTotalLogs < OLD.WpsTotalLogs THEN
        SET NEW.WpsTotalLogs = OLD.WpsTotalLogs;
    END IF;

    IF NEW.WpsLastProcessedBlock < OLD.WpsLastProcessedBlock THEN
        SET NEW.WpsLastProcessedBlock = OLD.WpsLastProcessedBlock;
    END IF;

END $$
-- =====================================================================================
-- Trigger to update wallet priority based on performance
-- =====================================================================================
CREATE TRIGGER tr_log_processing_performance
AFTER UPDATE ON WalletProcessingState
FOR EACH ROW
BEGIN
    IF COALESCE(NEW.WpsLastProcessedBlock,0) > COALESCE(OLD.WpsLastProcessedBlock,0)
       AND COALESCE(NEW.WpsProcessingRate,0) > 0
    THEN
        INSERT INTO ProcessingPerformanceLog (
            PplRunnerName,
            PplRunId,
            PplAddress,
            PplBlockStart,
            PplBlockEnd,
            PplLogsFound,
            PplProcessingTimeMs,
            PplApiResponseTimeMs,
            PplProcessingRate,
            PplTimestamp
        ) VALUES (
            IFNULL(@PplRunnerName, 'unknown'),
            @PplRunId,
            NEW.WpsAddress,
            COALESCE(OLD.WpsLastProcessedBlock,0) + 1,
            NEW.WpsLastProcessedBlock,
            GREATEST(0, COALESCE(NEW.WpsTotalLogs,0) - COALESCE(OLD.WpsTotalLogs,0)),
            GREATEST(
            1,
            TIMESTAMPDIFF(MICROSECOND, COALESCE(OLD.WpsLastUpdated, NOW()), NEW.WpsLastUpdated) / 1000
            ),
            100,
            NEW.WpsProcessingRate,
            NOW()
        );
    END IF;
END $$

DROP TRIGGER IF EXISTS trg_transactions_after_ins $$

CREATE TRIGGER trg_transactions_after_ins
AFTER INSERT ON Transactions
FOR EACH ROW
BEGIN
  IF NEW.TxBlockNumber IS NOT NULL THEN
    UPDATE BlockFetch
       SET BfTxInserted = BfTxInserted + 1,
           BfReady      = IF(BfTxExpected IS NOT NULL
                             AND (BfTxInserted + 1) >= BfTxExpected, 1, BfReady),
           BfStatus     = IF(BfTxExpected IS NOT NULL
                             AND (BfTxInserted + 1) >= BfTxExpected, 'ready', BfStatus),
           BfUpdatedAt  = CURRENT_TIMESTAMP
     WHERE BfNumber = NEW.TxBlockNumber;
  END IF;
END $$


DROP TRIGGER IF EXISTS trg_transactions_after_upd $$

CREATE TRIGGER trg_transactions_after_upd
AFTER UPDATE ON Transactions
FOR EACH ROW
BEGIN
  IF (OLD.TxBlockNumber IS NULL) AND (NEW.TxBlockNumber IS NOT NULL) THEN
    UPDATE BlockFetch
       SET BfTxInserted = BfTxInserted + 1,
           BfReady      = IF(BfTxExpected IS NOT NULL
                             AND (BfTxInserted + 1) >= BfTxExpected, 1, BfReady),
           BfStatus     = IF(BfTxExpected IS NOT NULL
                             AND (BfTxInserted + 1) >= BfTxExpected, 'ready', BfStatus),
           BfUpdatedAt  = CURRENT_TIMESTAMP
     WHERE BfNumber = NEW.TxBlockNumber;
  END IF;
END $$

DELIMITER ;



-- FILE: ./procedures/30-CreateProcedureMaintenance.sql --
-- ============================================================================
-- MAINTENANCE AND SYSTEM STORED PROCEDURES
-- ============================================================================

USE DexSwapx;

DELIMITER $$

-- ============================================================================
-- sp_load_sidecar_from_gtl - Loads the side car process table step 3 
-- ============================================================================
CREATE PROCEDURE sp_load_sidecar_from_gtl(
    IN p_batch_size BIGINT,
    IN p_start_key  BIGINT,
    IN p_end_key    BIGINT
)
BEGIN
    DECLARE v_min BIGINT; 
    DECLARE v_max BIGINT;
    DECLARE v_last BIGINT; 
    DECLARE v_chunk_end BIGINT;

    -- Establish the key range
    SELECT COALESCE(p_start_key, MIN(GtlKey))
      INTO v_min 
      FROM GetTxLogs
     WHERE GtlTxHash      IS NOT NULL
       AND GtlAddress     IS NOT NULL
       AND GtlBlockNumber IS NOT NULL
       AND GtlLogIndex    IS NOT NULL;

    SELECT COALESCE(p_end_key, MAX(GtlKey))
      INTO v_max 
      FROM GetTxLogs;

    IF v_min IS NULL OR v_max IS NULL OR v_min > v_max THEN
        SELECT 'No eligible rows to load.' AS msg;
    ELSE
        IF p_batch_size IS NULL OR p_batch_size <= 0 THEN 
            SET p_batch_size := 500000; 
        END IF;

        SET @u := @@unique_checks; 
        SET @f := @@foreign_key_checks;
        SET SESSION unique_checks      = 0; 
        SET SESSION foreign_key_checks = 0;

        SET v_last := v_min - 1;

        WHILE v_last < v_max DO
            SET v_chunk_end := LEAST(v_last + p_batch_size, v_max);

            START TRANSACTION;

            INSERT IGNORE INTO SideCarProcess (
                ScpGtlKey,
                ScpGtlAddressBin,
                ScpGtlBlockNumber,
                ScpGtlTxHashBin,
                ScpGtlLogIndex,
                ScpGtlTopic0Bin,
                ScpGtlTopic1Bin,
                ScpGtlTopic2Bin,
                ScpGtlTopic3Bin,
                ScpGtlRemoved,
                ScpState,
                ScpQueue
            )
            SELECT 
                g.GtlKey,
                g.GtlAddress,
                g.GtlBlockNumber,

                /* Normalize GtlTxHash → 32-byte binary */
                CASE
                    WHEN g.GtlTxHash IS NULL THEN NULL

                    -- ASCII "0x..." stored in binary/text (30='0', 78='x')
                    WHEN HEX(g.GtlTxHash) LIKE '3078%' THEN
                        UNHEX(SUBSTRING(CONVERT(g.GtlTxHash USING utf8mb4), 3))

                    -- 64-char hex string without '0x' prefix
                    WHEN CHAR_LENGTH(CONVERT(g.GtlTxHash USING utf8mb4)) = 64 THEN
                        UNHEX(CONVERT(g.GtlTxHash USING utf8mb4))

                    -- Already 32 bytes of binary
                    WHEN LENGTH(g.GtlTxHash) = 32 THEN
                        g.GtlTxHash

                    -- Fallback: store as-is (defensive)
                    ELSE
                        g.GtlTxHash
                END AS ScpGtlTxHashBin,

                g.GtlLogIndex,

                COALESCE(
                    g.GtlTopic0,
                    UNHEX('0000000000000000000000000000000000000000000000000000000000000000')
                ) AS ScpGtlTopic0Bin,

                g.GtlTopic1,
                g.GtlTopic2,
                g.GtlTopic3,

                COALESCE(g.GtlRemoved, 0) AS ScpGtlRemoved,

                'pending' AS ScpState,

                CASE 
                    WHEN g.GtlTopic0 IN (
                        UNHEX('ddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef'),
                        UNHEX('d78ad95fa46c994b6551d0da85fc275fe613ce37657fb8d5e3d130840159d822')
                    ) THEN 10 
                    ELSE 20 
                END AS ScpQueue

            FROM GetTxLogs g
            WHERE g.GtlKey > v_last
              AND g.GtlKey <= v_chunk_end
              AND g.GtlTxHash      IS NOT NULL
              AND g.GtlAddress     IS NOT NULL
              AND g.GtlBlockNumber IS NOT NULL
              AND g.GtlLogIndex    IS NOT NULL
            ORDER BY g.GtlKey;

            COMMIT;
            SET v_last := v_chunk_end;
        END WHILE;

        SET SESSION unique_checks      = @u; 
        SET SESSION foreign_key_checks = @f;

        SELECT '✅ Finished loading SideCarProcess.' AS msg;
    END IF;
END$$

-- ============================================================================
-- Enhanced procedure for DexScreener images (different from LCW)
-- ============================================================================
CREATE PROCEDURE sp_update_token_images_dexscreener(
    IN p_token_key BIGINT UNSIGNED,
    IN p_images_data JSON,
    IN p_source VARCHAR(50)
)
BEGIN
    DECLARE v_image_type VARCHAR(20);
    DECLARE v_image_url VARCHAR(1000);
    DECLARE v_done INT DEFAULT FALSE;
    DECLARE v_keys_json JSON;
    DECLARE v_key_count INT DEFAULT 0;
    DECLARE v_current_index INT DEFAULT 0;
    DECLARE v_current_key VARCHAR(50);
    
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;
    
    START TRANSACTION;
    
    -- Clear existing images for this source
    DELETE FROM TokenImages 
    WHERE TiTkKey = p_token_key AND TiImageSource = p_source;
    
    -- Get all keys from the JSON object
    SET v_keys_json = JSON_KEYS(p_images_data);
    SET v_key_count = JSON_LENGTH(v_keys_json);
    
    -- Loop through each image type
    WHILE v_current_index < v_key_count DO
        SET v_current_key = JSON_UNQUOTE(JSON_EXTRACT(v_keys_json, CONCAT('$[', v_current_index, ']')));
        SET v_image_url = JSON_UNQUOTE(JSON_EXTRACT(p_images_data, CONCAT('$.', v_current_key)));
        
        -- Only insert if URL is valid
        IF v_image_url IS NOT NULL AND v_image_url != '' AND v_image_url != 'null' THEN
            -- Map DexScreener image types to our enum values
            SET v_image_type = CASE 
                WHEN v_current_key IN ('png32', 'logo32') THEN 'png32'
                WHEN v_current_key IN ('png64', 'logo64') THEN 'png64'
                WHEN v_current_key IN ('webp32') THEN 'webp32'
                WHEN v_current_key IN ('webp64') THEN 'webp64'
                WHEN v_current_key IN ('svg', 'logo_svg') THEN 'svg'
                ELSE 'custom'
            END;
            
            INSERT INTO TokenImages (
                TiTkKey, TiImageType, TiImageUrl, TiImageSource,
                TiIsActive, TiCreatedAt, TiUpdatedAt
            ) VALUES (
                p_token_key, v_image_type, v_image_url, p_source,
                TRUE, NOW(), NOW()
            ) ON DUPLICATE KEY UPDATE
                TiImageUrl = VALUES(TiImageUrl),
                TiIsActive = TRUE,
                TiUpdatedAt = NOW();
        END IF;
        
        SET v_current_index = v_current_index + 1;
    END WHILE;
    
    COMMIT;
END$$

-- ============================================================================
-- Enhanced social links procedure with better error handling
-- ============================================================================
CREATE PROCEDURE sp_update_token_social_links_enhanced(
    IN p_token_key BIGINT UNSIGNED,
    IN p_social_data JSON
)
BEGIN
    DECLARE v_platform VARCHAR(50);
    DECLARE v_url VARCHAR(1000);
    DECLARE v_done INT DEFAULT FALSE;
    DECLARE v_keys_json JSON;
    DECLARE v_key_count INT DEFAULT 0;
    DECLARE v_current_index INT DEFAULT 0;
    DECLARE v_current_key VARCHAR(50);
    DECLARE v_platform_enum VARCHAR(50);
    
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;
    
    START TRANSACTION;
    
    -- Clear existing social links for this token
    DELETE FROM TokenSocialLinks WHERE TslTkKey = p_token_key;
    
    -- Get all keys from the JSON object
    SET v_keys_json = JSON_KEYS(p_social_data);
    SET v_key_count = JSON_LENGTH(v_keys_json);
    
    -- Loop through each social platform
    WHILE v_current_index < v_key_count DO
        SET v_current_key = JSON_UNQUOTE(JSON_EXTRACT(v_keys_json, CONCAT('$[', v_current_index, ']')));
        SET v_url = JSON_UNQUOTE(JSON_EXTRACT(p_social_data, CONCAT('$.', v_current_key)));
        
        -- Only process if URL is valid
        IF v_url IS NOT NULL AND v_url != '' AND v_url != 'null' THEN
            -- Map common platform names to our enum values
            SET v_platform_enum = CASE LOWER(v_current_key)
                WHEN 'website' THEN 'website'
                WHEN 'whitepaper' THEN 'whitepaper'
                WHEN 'twitter' THEN 'twitter'
                WHEN 'x' THEN 'twitter'  -- Handle X (formerly Twitter)
                WHEN 'reddit' THEN 'reddit'
                WHEN 'telegram' THEN 'telegram'
                WHEN 'discord' THEN 'discord'
                WHEN 'medium' THEN 'medium'
                WHEN 'instagram' THEN 'instagram'
                WHEN 'tiktok' THEN 'tiktok'
                WHEN 'youtube' THEN 'youtube'
                WHEN 'linkedin' THEN 'linkedin'
                WHEN 'twitch' THEN 'twitch'
                WHEN 'spotify' THEN 'spotify'
                WHEN 'naver' THEN 'naver'
                WHEN 'wechat' THEN 'wechat'
                WHEN 'soundcloud' THEN 'soundcloud'
                WHEN 'github' THEN 'other'  -- Map github to other since it's not in enum
                ELSE 'other'
            END;
            
            INSERT INTO TokenSocialLinks (
                TslTkKey, TslPlatform, TslUrl, TslIsActive, 
                TslCreatedAt, TslUpdatedAt
            ) VALUES (
                p_token_key, v_platform_enum, v_url, TRUE,
                NOW(), NOW()
            ) ON DUPLICATE KEY UPDATE 
                TslUrl = VALUES(TslUrl),
                TslIsActive = TRUE,
                TslUpdatedAt = NOW();
        END IF;
        
        SET v_current_index = v_current_index + 1;
    END WHILE;
    
    COMMIT;
END$$

-- ============================================================================
-- Procedure to get token with all media
-- ============================================================================
CREATE PROCEDURE sp_get_token_with_media(
    IN p_token_address VARCHAR(255)
)
BEGIN
    DECLARE v_token_key BIGINT UNSIGNED;
    
    -- Get token key
    SELECT TkKey INTO v_token_key 
    FROM Tokens 
    WHERE TkAddress = LOWER(p_token_address) AND TkIsActive = TRUE
    LIMIT 1;
    
    IF v_token_key IS NOT NULL THEN
        -- Return token data
        SELECT 
            TkKey, TkAddress, TkName, TkSymbol, TkDecimals,
            TkMarketCap, TkLiquidityUsd, TkVolume24h, TkPriceUsd,
            TkLogoUrl, TkIsVerified, TkCreatedAt, TkUpdatedAt
        FROM Tokens 
        WHERE TkKey = v_token_key;
        
        -- Return social links
        SELECT 
            TslPlatform as platform,
            TslUrl as url,
            TslIsActive as is_active,
            TslLastChecked as last_checked,
            TslResponseCode as response_code,
            TslCreatedAt as created_at,
            TslUpdatedAt as updated_at
        FROM TokenSocialLinks 
        WHERE TslTkKey = v_token_key AND TslIsActive = TRUE
        ORDER BY TslPlatform;
        
        -- Return images
        SELECT 
            TiImageType as image_type,
            TiImageUrl as image_url,
            TiImageSource as image_source,
            TiIsActive as is_active,
            TiLastChecked as last_checked,
            TiResponseCode as response_code,
            TiFileSize as file_size,
            TiImageHash as image_hash,
            TiCreatedAt as created_at,
            TiUpdatedAt as updated_at
        FROM TokenImages 
        WHERE TiTkKey = v_token_key AND TiIsActive = TRUE
        ORDER BY TiImageSource, TiImageType;
    ELSE
        -- Return empty result sets
        SELECT NULL as TkKey WHERE FALSE;
        SELECT NULL as platform WHERE FALSE;
        SELECT NULL as image_type WHERE FALSE;
    END IF;
END$$

-- ============================================================================
-- Procedure for bulk social links verification
-- ============================================================================

CREATE PROCEDURE sp_verify_social_links_batch(
    IN p_batch_size INT
)
BEGIN
    -- All DECLARE statements first
    DECLARE done INT DEFAULT FALSE;
    DECLARE v_link_key BIGINT UNSIGNED;
    DECLARE v_url VARCHAR(1000);
    DECLARE v_count INT DEFAULT 0;

    DECLARE link_cursor CURSOR FOR
        SELECT TslKey, TslUrl
        FROM TokenSocialLinks
        WHERE TslIsActive = TRUE
          AND (TslLastChecked IS NULL OR TslLastChecked < DATE_SUB(NOW(), INTERVAL 7 DAY))
        ORDER BY TslLastChecked ASC
        LIMIT p_batch_size;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET done = TRUE;

    -- Now procedural code can start
    IF p_batch_size IS NULL OR p_batch_size <= 0 THEN
        SET p_batch_size = 100;
    END IF;

    -- Create temporary table for results
    CREATE TEMPORARY TABLE temp_verification_results (
        link_key BIGINT UNSIGNED,
        url VARCHAR(1000),
        needs_check BOOLEAN DEFAULT TRUE
    );

    OPEN link_cursor;

    verification_loop: LOOP
        FETCH link_cursor INTO v_link_key, v_url;
        IF done THEN
            LEAVE verification_loop;
        END IF;

        INSERT INTO temp_verification_results (link_key, url)
        VALUES (v_link_key, v_url);

        SET v_count = v_count + 1;
    END LOOP;

    CLOSE link_cursor;

    -- Return results for application to process
    SELECT link_key, url FROM temp_verification_results;

    -- Update last checked timestamp
    UPDATE TokenSocialLinks
    SET TslLastChecked = NOW()
    WHERE TslKey IN (SELECT link_key FROM temp_verification_results);

    DROP TEMPORARY TABLE temp_verification_results;

    SELECT CONCAT('Queued ', v_count, ' social links for verification') AS result;
END$$

-- ============================================================================
-- Procedure for bulk image verification
-- ============================================================================
CREATE PROCEDURE sp_verify_images_batch(
    IN p_batch_size INT
)
BEGIN
    -- All DECLARE statements must come first
    DECLARE done INT DEFAULT FALSE;
    DECLARE v_image_key BIGINT UNSIGNED;
    DECLARE v_url VARCHAR(1000);
    DECLARE v_count INT DEFAULT 0;

    DECLARE image_cursor CURSOR FOR
        SELECT TiKey, TiImageUrl
        FROM TokenImages
        WHERE TiIsActive = TRUE
          AND (TiLastChecked IS NULL OR TiLastChecked < DATE_SUB(NOW(), INTERVAL 7 DAY))
        ORDER BY TiLastChecked ASC
        LIMIT p_batch_size;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET done = TRUE;

    -- Now procedural logic can start
    IF p_batch_size IS NULL OR p_batch_size <= 0 THEN
        SET p_batch_size = 100;
    END IF;

    -- Create temporary table for results
    CREATE TEMPORARY TABLE temp_image_verification_results (
        image_key BIGINT UNSIGNED,
        url VARCHAR(1000),
        needs_check BOOLEAN DEFAULT TRUE
    );

    OPEN image_cursor;

    verification_loop: LOOP
        FETCH image_cursor INTO v_image_key, v_url;
        IF done THEN
            LEAVE verification_loop;
        END IF;

        INSERT INTO temp_image_verification_results (image_key, url)
        VALUES (v_image_key, v_url);

        SET v_count = v_count + 1;
    END LOOP;

    CLOSE image_cursor;

    -- Return results for application to process
    SELECT image_key, url FROM temp_image_verification_results;

    -- Update last checked timestamp
    UPDATE TokenImages
    SET TiLastChecked = NOW()
    WHERE TiKey IN (SELECT image_key FROM temp_image_verification_results);

    DROP TEMPORARY TABLE temp_image_verification_results;

    SELECT CONCAT('Queued ', v_count, ' images for verification') AS result;
END$$

-- ============================================================================
-- Procedure to get token analytics with media counts
-- ============================================================================
CREATE PROCEDURE sp_get_token_media_analytics()
BEGIN
    SELECT 
        'Token Media Analytics' as report_type,
        NOW() as generated_at;
    
    -- Token counts by social media presence
    SELECT 
        'Social Media Coverage' as metric,
        COUNT(DISTINCT t.TkKey) as total_tokens,
        COUNT(DISTINCT tsl.TslTkKey) as tokens_with_social,
        ROUND(COUNT(DISTINCT tsl.TslTkKey) * 100.0 / COUNT(DISTINCT t.TkKey), 2) as coverage_percentage
    FROM Tokens t
    LEFT JOIN TokenSocialLinks tsl ON t.TkKey = tsl.TslTkKey AND tsl.TslIsActive = TRUE
    WHERE t.TkIsActive = TRUE;
    
    -- Token counts by image presence
    SELECT 
        'Image Coverage' as metric,
        COUNT(DISTINCT t.TkKey) as total_tokens,
        COUNT(DISTINCT ti.TiTkKey) as tokens_with_images,
        ROUND(COUNT(DISTINCT ti.TiTkKey) * 100.0 / COUNT(DISTINCT t.TkKey), 2) as coverage_percentage
    FROM Tokens t
    LEFT JOIN TokenImages ti ON t.TkKey = ti.TiTkKey AND ti.TiIsActive = TRUE
    WHERE t.TkIsActive = TRUE;
    
    -- Social platform distribution
    SELECT 
        TslPlatform as platform,
        COUNT(*) as link_count,
        COUNT(DISTINCT TslTkKey) as unique_tokens
    FROM TokenSocialLinks 
    WHERE TslIsActive = TRUE
    GROUP BY TslPlatform
    ORDER BY link_count DESC;
    
    -- Image source distribution
    SELECT 
        TiImageSource as source,
        TiImageType as type,
        COUNT(*) as image_count,
        COUNT(DISTINCT TiTkKey) as unique_tokens
    FROM TokenImages 
    WHERE TiIsActive = TRUE
    GROUP BY TiImageSource, TiImageType
    ORDER BY TiImageSource, image_count DESC;
END$$


-- ============================================================================
-- System health check procedure
-- ============================================================================
CREATE PROCEDURE sp_system_health_check()
BEGIN
    DECLARE v_active_tokens INT DEFAULT 0;
    DECLARE v_active_pools INT DEFAULT 0;
    DECLARE v_tokens_synced_recently INT DEFAULT 0;
    DECLARE v_tokens_sync_failed INT DEFAULT 0;
    DECLARE v_unresolved_errors INT DEFAULT 0;
    DECLARE v_errors_last_hour INT DEFAULT 0;
    DECLARE v_avg_execution_time DECIMAL(10,3) DEFAULT 0;
    DECLARE v_avg_cache_hit_rate DECIMAL(5,2) DEFAULT 0;
    DECLARE v_lcw_sync_success_rate DECIMAL(5,2) DEFAULT 0;
    DECLARE v_overall_status VARCHAR(20) DEFAULT 'UNKNOWN';
    
    -- Get basic statistics
    SELECT COUNT(*) INTO v_active_tokens FROM Tokens WHERE TkIsActive = TRUE;
    SELECT COUNT(*) INTO v_active_pools FROM Pools WHERE PoIsActive = TRUE;
    
    -- LCW sync health
    SELECT COUNT(*) INTO v_tokens_synced_recently 
    FROM Tokens 
    WHERE TkLcwSyncStatus = 'success' AND TkLcwLastSync >= DATE_SUB(NOW(), INTERVAL 2 HOUR);
    
    SELECT COUNT(*) INTO v_tokens_sync_failed 
    FROM Tokens 
    WHERE TkLcwSyncStatus = 'failed';
    
    -- Error statistics
    SELECT COUNT(*) INTO v_unresolved_errors 
    FROM ErrorLog 
    WHERE ElIsResolved = FALSE;
    
    SELECT COUNT(*) INTO v_errors_last_hour 
    FROM ErrorLog 
    WHERE ElLastOccurredAt >= DATE_SUB(NOW(), INTERVAL 1 HOUR);
    
    -- Performance metrics
    SELECT AVG(PmExecutionTimeMs) INTO v_avg_execution_time 
    FROM PerformanceMetrics 
    WHERE PmTimestamp >= DATE_SUB(NOW(), INTERVAL 1 HOUR);
    
    SELECT AVG(PmCacheHitRate) INTO v_avg_cache_hit_rate 
    FROM PerformanceMetrics 
    WHERE PmTimestamp >= DATE_SUB(NOW(), INTERVAL 1 HOUR) 
      AND PmCacheHitRate IS NOT NULL;
    
    -- LCW Sync success rate
    IF v_active_tokens > 0 THEN
        SET v_lcw_sync_success_rate = (v_tokens_synced_recently * 100.0) / v_active_tokens;
    END IF;
    
    -- Determine overall status
    IF v_unresolved_errors > 50 OR v_errors_last_hour > 20 OR v_lcw_sync_success_rate < 50 THEN
        SET v_overall_status = 'CRITICAL';
    ELSEIF v_unresolved_errors > 10 OR v_errors_last_hour > 5 OR v_lcw_sync_success_rate < 80 THEN
        SET v_overall_status = 'WARNING';
    ELSE
        SET v_overall_status = 'HEALTHY';
    END IF;
    
    -- Return health check results
    SELECT 
        v_overall_status as overall_status,
        v_active_tokens as active_tokens,
        v_active_pools as active_pools,
        v_tokens_synced_recently as tokens_synced_recently,
        v_tokens_sync_failed as tokens_sync_failed,
        v_unresolved_errors as unresolved_errors,
        v_errors_last_hour as errors_last_hour,
        v_avg_execution_time as avg_execution_time_ms,
        v_avg_cache_hit_rate as avg_cache_hit_rate,
        v_lcw_sync_success_rate as lcw_sync_success_rate,
        NOW() as health_check_timestamp;
END$$

-- ============================================================================
-- Enhanced cleanup procedure
-- ============================================================================
CREATE PROCEDURE sp_enhanced_cleanup(
    IN p_days_to_keep INT 
)
BEGIN
    DECLARE v_cutoff_date TIMESTAMP;
    DECLARE v_deleted_events INT DEFAULT 0;
    DECLARE v_deleted_errors INT DEFAULT 0;
    DECLARE v_deleted_performance INT DEFAULT 0;
    DECLARE v_deleted_lcw_data INT DEFAULT 0;
    
    SET v_cutoff_date = DATE_SUB(NOW(), INTERVAL p_days_to_keep DAY);
    
    START TRANSACTION;
    
    -- Clean old system events (keep only last 30 days)
    DELETE FROM SystemEvents 
    WHERE SeCreatedAt < DATE_SUB(NOW(), INTERVAL 30 DAY) 
      AND SeStatus = 'resolved';
    SET v_deleted_events = ROW_COUNT();
    
    -- Clean old resolved errors (keep only last 30 days)
    DELETE FROM ErrorLog 
    WHERE ElLastOccurredAt < DATE_SUB(NOW(), INTERVAL 30 DAY) 
      AND ElIsResolved = TRUE;
    SET v_deleted_errors = ROW_COUNT();
    
    -- Clean old performance metrics (keep only last 7 days)
    DELETE FROM PerformanceMetrics 
    WHERE PmTimestamp < DATE_SUB(NOW(), INTERVAL 7 DAY);
    SET v_deleted_performance = ROW_COUNT();
    
    -- Clean old Live Coin Watch historical data
    DELETE FROM LiveCoinWatchData 
    WHERE LcwTimestamp < v_cutoff_date;
    SET v_deleted_lcw_data = ROW_COUNT();
    
    -- Log cleanup results
    INSERT INTO SystemEvents (SeEventType, SeTitle, SeDescription, SeEventData)
    VALUES ('system_cleanup', 'Enhanced Cleanup Completed', 
            'Automated cleanup completed successfully',
            JSON_OBJECT(
                'events_deleted', v_deleted_events,
                'errors_deleted', v_deleted_errors,
                'performance_deleted', v_deleted_performance,
                'lcw_data_deleted', v_deleted_lcw_data,
                'cutoff_date', v_cutoff_date
            ));
    
    COMMIT;
    
    SELECT 
        v_deleted_events as events_deleted,
        v_deleted_errors as errors_deleted,
        v_deleted_performance as performance_deleted,
        v_deleted_lcw_data as lcw_data_deleted,
        v_cutoff_date as cutoff_date;
END$$

-- ============================================================================
-- Error analysis procedure
-- ============================================================================
CREATE PROCEDURE sp_error_analysis(
    IN p_hours_back INT
)
BEGIN
    -- Apply default manually if NULL or 0
    IF p_hours_back IS NULL OR p_hours_back <= 0 THEN
        SET p_hours_back = 24;
    END IF;

    SELECT 
        ElErrorType,
        ElSeverity,
        ElSource,
        COUNT(*) as error_count,
        COUNT(CASE WHEN ElIsResolved = FALSE THEN 1 END) as unresolved_count,
        MAX(ElLastOccurredAt) as last_occurrence,
        AVG(ElOccurrenceCount) as avg_occurrence_count,
        
        -- Most common error message for this type
        (
            SELECT ElMessage 
            FROM ErrorLog el2 
            WHERE el2.ElErrorType = el.ElErrorType 
              AND el2.ElLastOccurredAt >= DATE_SUB(NOW(), INTERVAL p_hours_back HOUR)
            GROUP BY ElMessage 
            ORDER BY COUNT(*) DESC 
            LIMIT 1
        ) as most_common_message

    FROM ErrorLog el
    WHERE ElLastOccurredAt >= DATE_SUB(NOW(), INTERVAL p_hours_back HOUR)
    GROUP BY ElErrorType, ElSeverity, ElSource
    ORDER BY unresolved_count DESC, error_count DESC;
END$$

-- ============================================================================
-- Validate referential integrity procedure (for partitioned tables)
-- ============================================================================
CREATE PROCEDURE sp_validate_referential_integrity()
BEGIN
    DECLARE v_orphan_count INT DEFAULT 0;
    DECLARE v_total_orphans INT DEFAULT 0;
    
    -- Check LiveCoinWatchData orphans
    SELECT COUNT(*) INTO v_orphan_count
    FROM LiveCoinWatchData lcw
    LEFT JOIN Tokens t ON lcw.LcwTkKey = t.TkKey
    WHERE t.TkKey IS NULL;
    
    IF v_orphan_count > 0 THEN
        SET v_total_orphans = v_total_orphans + v_orphan_count;
        INSERT INTO SystemEvents (SeEventType, SeTitle, SeDescription, SeSeverity)
        VALUES ('data_integrity_warning', 'Orphaned LCW Data Found', 
                CONCAT('Found ', v_orphan_count, ' orphaned LiveCoinWatchData records'), 'warning');
    END IF;
    
    -- Log overall result
    INSERT INTO SystemEvents (SeEventType, SeTitle, SeDescription, SeSeverity)
    VALUES ('data_integrity_check', 'Referential Integrity Check Complete', 
            CONCAT('Total orphaned records found: ', v_total_orphans), 
            CASE WHEN v_total_orphans > 0 THEN 'warning' ELSE 'info' END);
            
    SELECT v_total_orphans as total_orphans;
END$$

-- ============================================================================
-- Clean orphaned records procedure
-- ============================================================================
CREATE PROCEDURE sp_clean_orphaned_records(
    IN p_dry_run BOOLEAN
)
BEGIN
    DECLARE v_deleted_count INT DEFAULT 0;
    DECLARE v_total_deleted INT DEFAULT 0;
    
    START TRANSACTION;
    
    IF NOT p_dry_run THEN
        -- Clean LiveCoinWatchData orphans
        DELETE lcw FROM LiveCoinWatchData lcw
        LEFT JOIN Tokens t ON lcw.LcwTkKey = t.TkKey
        WHERE t.TkKey IS NULL;
        SET v_deleted_count = ROW_COUNT();
        SET v_total_deleted = v_total_deleted + v_deleted_count;
        
        INSERT INTO SystemEvents (SeEventType, SeTitle, SeDescription, SeSeverity)
        VALUES ('orphan_cleanup', 'Orphaned Records Cleaned', 
                CONCAT('Deleted ', v_total_deleted, ' orphaned records'), 'info');
    ELSE
        INSERT INTO SystemEvents (SeEventType, SeTitle, SeDescription, SeSeverity)
        VALUES ('orphan_cleanup', 'Orphan Cleanup Dry Run', 
                'Dry run completed - no records deleted', 'info');
    END IF;
    
    COMMIT;
    
    SELECT v_total_deleted as total_deleted, p_dry_run as was_dry_run;
END$$

-- ============================================================================
-- Update token social links procedure
-- ============================================================================
CREATE PROCEDURE sp_update_token_social_links(
    IN p_token_key BIGINT UNSIGNED,
    IN p_links_json JSON
)
BEGIN
    DECLARE v_platform VARCHAR(50);
    DECLARE v_url VARCHAR(1000);
    DECLARE done INT DEFAULT FALSE;
    
    DECLARE platform_cursor CURSOR FOR
        SELECT 'website', JSON_UNQUOTE(JSON_EXTRACT(p_links_json, '$.website'))
        UNION ALL
        SELECT 'whitepaper', JSON_UNQUOTE(JSON_EXTRACT(p_links_json, '$.whitepaper'))
        UNION ALL
        SELECT 'twitter', JSON_UNQUOTE(JSON_EXTRACT(p_links_json, '$.twitter'))
        UNION ALL
        SELECT 'reddit', JSON_UNQUOTE(JSON_EXTRACT(p_links_json, '$.reddit'))
        UNION ALL
        SELECT 'telegram', JSON_UNQUOTE(JSON_EXTRACT(p_links_json, '$.telegram'))
        UNION ALL
        SELECT 'discord', JSON_UNQUOTE(JSON_EXTRACT(p_links_json, '$.discord'))
        UNION ALL
        SELECT 'medium', JSON_UNQUOTE(JSON_EXTRACT(p_links_json, '$.medium'))
        UNION ALL
        SELECT 'instagram', JSON_UNQUOTE(JSON_EXTRACT(p_links_json, '$.instagram'))
        UNION ALL
        SELECT 'tiktok', JSON_UNQUOTE(JSON_EXTRACT(p_links_json, '$.tiktok'))
        UNION ALL
        SELECT 'youtube', JSON_UNQUOTE(JSON_EXTRACT(p_links_json, '$.youtube'))
        UNION ALL
        SELECT 'linkedin', JSON_UNQUOTE(JSON_EXTRACT(p_links_json, '$.linkedin'))
        UNION ALL
        SELECT 'twitch', JSON_UNQUOTE(JSON_EXTRACT(p_links_json, '$.twitch'))
        UNION ALL
        SELECT 'spotify', JSON_UNQUOTE(JSON_EXTRACT(p_links_json, '$.spotify'))
        UNION ALL
        SELECT 'naver', JSON_UNQUOTE(JSON_EXTRACT(p_links_json, '$.naver'))
        UNION ALL
        SELECT 'wechat', JSON_UNQUOTE(JSON_EXTRACT(p_links_json, '$.wechat'))
        UNION ALL
        SELECT 'soundcloud', JSON_UNQUOTE(JSON_EXTRACT(p_links_json, '$.soundcloud'));
    
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET done = TRUE;
    
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;
    
    START TRANSACTION;
    
    -- Clear existing social links for this token
    DELETE FROM TokenSocialLinks WHERE TslTkKey = p_token_key;
    
    -- Process each social platform
    OPEN platform_cursor;
    read_loop: LOOP
        FETCH platform_cursor INTO v_platform, v_url;
        IF done THEN
            LEAVE read_loop;
        END IF;
        
        -- Only insert if URL is not null and not empty
        IF v_url IS NOT NULL AND v_url != '' AND v_url != 'null' THEN
            INSERT INTO TokenSocialLinks (TslTkKey, TslPlatform, TslUrl)
            VALUES (p_token_key, v_platform, v_url)
            ON DUPLICATE KEY UPDATE 
                TslUrl = v_url,
                TslIsActive = TRUE,
                TslUpdatedAt = NOW();
        END IF;
    END LOOP;
    
    CLOSE platform_cursor;
    COMMIT;
END$$
-- ============================================================================
-- Update token images procedure
-- ============================================================================
CREATE PROCEDURE sp_update_token_images(
    IN p_token_key BIGINT UNSIGNED,
    IN p_lcw_data JSON
)
BEGIN
    DECLARE v_png32 VARCHAR(1000);
    DECLARE v_png64 VARCHAR(1000);
    DECLARE v_webp32 VARCHAR(1000);
    DECLARE v_webp64 VARCHAR(1000);
    
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;
    
    START TRANSACTION;
    
    -- Extract image URLs from LCW data
    SET v_png32 = JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.png32'));
    SET v_png64 = JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.png64'));
    SET v_webp32 = JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.webp32'));
    SET v_webp64 = JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.webp64'));
    
    -- Clear existing Live Coin Watch images for this token
    DELETE FROM TokenImages 
    WHERE TiTkKey = p_token_key AND TiImageSource = 'live_coin_watch';
    
    -- Insert new images if they exist
    IF v_png32 IS NOT NULL AND v_png32 != '' AND v_png32 != 'null' THEN
        INSERT INTO TokenImages (TiTkKey, TiImageType, TiImageUrl, TiImageSource)
        VALUES (p_token_key, 'png32', v_png32, 'live_coin_watch');
    END IF;
    
    IF v_png64 IS NOT NULL AND v_png64 != '' AND v_png64 != 'null' THEN
        INSERT INTO TokenImages (TiTkKey, TiImageType, TiImageUrl, TiImageSource)
        VALUES (p_token_key, 'png64', v_png64, 'live_coin_watch');
    END IF;

    IF v_webp32 IS NOT NULL AND v_webp32 != '' AND v_webp32 != 'null' THEN
        INSERT INTO TokenImages (TiTkKey, TiImageType, TiImageUrl, TiImageSource)
        VALUES (p_token_key, 'webp32', v_webp32, 'live_coin_watch');
    END IF;
    
    IF v_webp64 IS NOT NULL AND v_webp64 != '' AND v_webp64 != 'null' THEN
        INSERT INTO TokenImages (TiTkKey, TiImageType, TiImageUrl, TiImageSource)
        VALUES (p_token_key, 'webp64', v_webp64, 'live_coin_watch');
    END IF;
    
    COMMIT;
END$$

-- ============================================================================
-- Sync token with Live Coin Watch data procedure
-- ============================================================================
CREATE PROCEDURE sp_sync_token_with_lcw(
    IN p_token_key BIGINT UNSIGNED,
    IN p_lcw_data JSON
)
BEGIN
    DECLARE v_sync_successful BOOLEAN DEFAULT FALSE;
    
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        
        -- Log sync failure
        UPDATE Tokens 
        SET TkLcwSyncStatus = 'failed',
            TkLcwSyncError = 'Database error during LCW sync',
            TkLcwLastSync = NOW(),
            TkUpdatedAt = NOW()
        WHERE TkKey = p_token_key;
        
        RESIGNAL;
    END;
    
    START TRANSACTION;
    
    -- Update token with LCW data
    UPDATE Tokens SET
        TkLcwName = JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.name')),
        TkLcwRank = CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.rank')) AS UNSIGNED),
        TkLcwAge = CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.age')) AS UNSIGNED),
        TkLcwColor = JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.color')),
        TkLcwExchanges = CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.exchanges')) AS UNSIGNED),
        TkLcwMarkets = CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.markets')) AS UNSIGNED),
        TkLcwPairs = CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.pairs')) AS UNSIGNED),
        TkLcwAllTimeHighUsd = CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.allTimeHigh')) AS DECIMAL(36,18)),
        TkLcwRate = CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.rate')) AS DECIMAL(36,18)),
        TkLcwVolume = CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.volume')) AS DECIMAL(20,2)),
        TkLcwCap = CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.cap')) AS DECIMAL(20,2)),
        TkLcwLiquidity = CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.liquidity')) AS DECIMAL(20,2)),
        TkLcwCode = JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.code')),
        TkLcwDeltaHour = CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.delta.hour')) AS DECIMAL(8,6)),
        TkLcwDeltaDay = CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.delta.day')) AS DECIMAL(8,6)),
        TkLcwDeltaWeek = CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.delta.week')) AS DECIMAL(8,6)),
        TkLcwDeltaMonth = CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.delta.month')) AS DECIMAL(8,6)),
        TkLcwDeltaQuarter = CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.delta.quarter')) AS DECIMAL(8,6)),
        TkLcwDeltaYear = CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.delta.year')) AS DECIMAL(8,6)),
        TkLcwSyncStatus = 'success',
        TkLcwSyncError = NULL,
        TkLcwLastSync = NOW(),
        TkUpdatedAt = NOW()
    WHERE TkKey = p_token_key;
    
    -- Update social links if present
    CALL sp_update_token_social_links(p_token_key, JSON_EXTRACT(p_lcw_data, '$.links'));
    
    -- Update images if present  
    CALL sp_update_token_images(p_token_key, p_lcw_data);
    
    -- Insert historical LCW data
    INSERT INTO LiveCoinWatchData (
        LcwTkKey, LcwRank, LcwAge, LcwRate, LcwVolume, LcwCap, LcwLiquidity,
        LcwExchanges, LcwMarkets, LcwPairs, LcwAllTimeHighUSD,
        LcwDeltaHour, LcwDeltaDay, LcwDeltaWeek, LcwDeltaMonth, 
        LcwDeltaQuarter, LcwDeltaYear, LcwDataSource, LcwRawData, LcwTimestamp
    ) VALUES (
        p_token_key,
        CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.rank')) AS UNSIGNED),
        CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.age')) AS UNSIGNED),
        CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.rate')) AS DECIMAL(36,18)),
        CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.volume')) AS DECIMAL(20,2)),
        CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.cap')) AS DECIMAL(20,2)),
        CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.liquidity')) AS DECIMAL(20,2)),
        CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.exchanges')) AS UNSIGNED),
        CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.markets')) AS UNSIGNED),
        CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.pairs')) AS UNSIGNED),
        CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.allTimeHigh')) AS DECIMAL(20,2)),
        CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.delta.hour')) AS DECIMAL(8,6)),
        CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.delta.day')) AS DECIMAL(8,6)),
        CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.delta.week')) AS DECIMAL(8,6)),
        CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.delta.month')) AS DECIMAL(8,6)),
        CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.delta.quarter')) AS DECIMAL(8,6)),
        CAST(JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.delta.year')) AS DECIMAL(8,6)),
        'live_coin_watch_api',
        p_lcw_data,
        NOW()
    );
    
    SET v_sync_successful = TRUE;
    COMMIT;
    
    -- Log successful sync
    INSERT INTO SystemEvents (SeEventType, SeTkKey, SeTitle, SeDescription, SeSeverity)
    VALUES ('lcw_sync_completed', p_token_key, 'LCW Sync Successful', 
            'Token successfully synced with Live Coin Watch data', 'info');
    
    SELECT v_sync_successful AS sync_successful;
END$$

-- ============================================================================
-- Batch sync tokens with Live Coin Watch
-- ============================================================================
CREATE PROCEDURE sp_batch_sync_tokens_lcw(
    IN p_batch_size INT,
    IN p_sync_interval_hours INT
)
BEGIN
    DECLARE done INT DEFAULT FALSE;
    DECLARE v_token_key BIGINT UNSIGNED;
    DECLARE v_token_symbol VARCHAR(100);
    DECLARE v_tokens_processed INT DEFAULT 0;
    DECLARE v_tokens_successful INT DEFAULT 0;
    DECLARE v_tokens_failed INT DEFAULT 0;
    
    DECLARE token_cursor CURSOR FOR
        SELECT TkKey, TkSymbol
        FROM Tokens
        WHERE TkIsActive = TRUE
          AND TkIsLcw = TRUE
          AND (TkLcwLastSync IS NULL OR TkLcwLastSync < DATE_SUB(NOW(), INTERVAL p_sync_interval_hours HOUR))
          AND TkLcwSyncStatus != 'not_found'
        ORDER BY COALESCE(TkLcwLastSync, '1970-01-01') ASC
        LIMIT p_batch_size;
    
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET done = TRUE;
    
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        INSERT INTO ErrorLog (ElErrorType, ElSeverity, ElSource, ElMessage)
        VALUES ('lcw_sync_error', 'high', 'sp_batch_sync_tokens_lcw',
                CONCAT('Batch LCW sync failed after processing ', v_tokens_processed, ' tokens'));
        RESIGNAL;
    END;
    
    -- Set defaults
    IF p_batch_size IS NULL OR p_batch_size <= 0 THEN
        SET p_batch_size = 100;
    END IF;
    
    IF p_sync_interval_hours IS NULL OR p_sync_interval_hours <= 0 THEN
        SET p_sync_interval_hours = 2;
    END IF;
    
    -- Log batch start
    INSERT INTO SystemEvents (SeEventType, SeTitle, SeDescription, SeSeverity)
    VALUES ('lcw_sync_started', 'Batch LCW Sync Started',
            CONCAT('Starting batch sync of up to ', p_batch_size, ' tokens'), 'info');
    
    START TRANSACTION;
    
    OPEN token_cursor;
    
    read_loop: LOOP
        FETCH token_cursor INTO v_token_key, v_token_symbol;
        
        IF done THEN
            LEAVE read_loop;
        END IF;
        
        -- Mark token as sync in progress
        UPDATE Tokens 
        SET TkLcwSyncStatus = 'pending', TkUpdatedAt = NOW()
        WHERE TkKey = v_token_key;
        
        SET v_tokens_processed = v_tokens_processed + 1;
        
        -- Note: Actual LCW API call would be handled by application layer
        -- This procedure prepares tokens for sync and updates status
        
    END LOOP;
    
    CLOSE token_cursor;
    
    -- Log batch completion
    INSERT INTO SystemEvents (SeEventType, SeTitle, SeDescription, SeSeverity, SeEventData)
    VALUES ('lcw_sync_started', 'Batch LCW Sync Prepared',
            CONCAT('Prepared ', v_tokens_processed, ' tokens for LCW sync'),
            'info',
            JSON_OBJECT('tokens_prepared', v_tokens_processed, 'batch_size', p_batch_size));
    
    COMMIT;
    
    SELECT v_tokens_processed AS tokens_prepared;
END$$

-- ============================================================================
-- Generate daily platform metrics
-- ============================================================================
CREATE PROCEDURE sp_generate_daily_platform_metrics(
    IN p_target_date DATE
)
BEGIN
    DECLARE v_total_pools INT DEFAULT 0;
    DECLARE v_active_pools INT DEFAULT 0;
    DECLARE v_total_tokens INT DEFAULT 0;
    DECLARE v_total_tvl DECIMAL(20,2) DEFAULT 0;
    DECLARE v_total_volume_24h DECIMAL(20,2) DEFAULT 0;
    DECLARE v_total_fees_24h DECIMAL(20,2) DEFAULT 0;
    DECLARE v_total_transactions_24h INT DEFAULT 0;
    DECLARE v_avg_apr DECIMAL(8,4) DEFAULT 0;
    DECLARE v_median_apr DECIMAL(8,4) DEFAULT 0;
    DECLARE v_new_pools_24h INT DEFAULT 0;
    DECLARE v_lcw_synced_tokens INT DEFAULT 0;
    DECLARE v_lcw_sync_success_rate DECIMAL(5,2) DEFAULT 0;
    
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        INSERT INTO ErrorLog (ElErrorType, ElSeverity, ElSource, ElMessage)
        VALUES ('database_error', 'medium', 'sp_generate_daily_platform_metrics',
                CONCAT('Failed to generate platform metrics for ', p_target_date));
        RESIGNAL;
    END;
    
    -- Set default date if not provided
    IF p_target_date IS NULL THEN
        SET p_target_date = CURDATE();
    END IF;
    
    START TRANSACTION;
    
    -- Calculate pool metrics
    SELECT 
        COUNT(*) INTO v_total_pools
    FROM Pools;
    
    SELECT 
        COUNT(*) INTO v_active_pools
    FROM Pools 
    WHERE PoIsActive = TRUE;
    
    -- Calculate token metrics
    SELECT 
        COUNT(*) INTO v_total_tokens
    FROM Tokens 
    WHERE TkIsActive = TRUE;
    
    -- Calculate TVL and volume
    SELECT 
        COALESCE(SUM(PoTvl), 0),
        COALESCE(SUM(PoVolume24h), 0),
        COALESCE(SUM(PoFees24h), 0),
        COALESCE(SUM(PoTxCount24h), 0),
        COALESCE(AVG(PoApr), 0)
    INTO v_total_tvl, v_total_volume_24h, v_total_fees_24h, v_total_transactions_24h, v_avg_apr
    FROM Pools 
    WHERE PoIsActive = TRUE;
    
    -- Calculate median APR
    SELECT 
        COALESCE(AVG(PoApr), 0) INTO v_median_apr
    FROM (
        SELECT PoApr,
               ROW_NUMBER() OVER (ORDER BY PoApr) as row_num,
               COUNT(*) OVER () as total_count
        FROM Pools 
        WHERE PoIsActive = TRUE AND PoApr > 0
    ) ranked
    WHERE row_num IN (FLOOR((total_count + 1) / 2), CEIL((total_count + 1) / 2));
    
    -- Calculate new pools in last 24h
    SELECT 
        COUNT(*) INTO v_new_pools_24h
    FROM Pools 
    WHERE PoCreatedAt >= DATE_SUB(p_target_date, INTERVAL 1 DAY)
      AND PoCreatedAt < DATE_ADD(p_target_date, INTERVAL 1 DAY);
    
    -- Calculate LCW sync metrics
    SELECT 
        COUNT(CASE WHEN TkLcwSyncStatus = 'success' THEN 1 END) INTO v_lcw_synced_tokens
    FROM Tokens 
    WHERE TkIsActive = TRUE AND TkIsLcw = TRUE;
    
    SET v_lcw_sync_success_rate = 
        CASE 
            WHEN v_total_tokens > 0 THEN (v_lcw_synced_tokens * 100.0) / v_total_tokens
            ELSE 0
        END;
    
    -- Insert or update platform metrics
    INSERT INTO PlatformMetrics (
        PmDate, PmTotalPools, PmActivePools, PmTotalTokens, PmTotalTvl,
        PmTotalVolume24h, PmTotalFees24h, PmTotalTransactions24h,
        PmAvgApr, PmMedianApr, PmNewPools24h, PmLcwSyncedTokens,
        PmLcwSyncSuccess, PmSystemUptime
    ) VALUES (
        p_target_date, v_total_pools, v_active_pools, v_total_tokens, v_total_tvl,
        v_total_volume_24h, v_total_fees_24h, v_total_transactions_24h,
        v_avg_apr, v_median_apr, v_new_pools_24h, v_lcw_synced_tokens,
        v_lcw_sync_success_rate, 100.00
    ) ON DUPLICATE KEY UPDATE
        PmTotalPools = VALUES(PmTotalPools),
        PmActivePools = VALUES(PmActivePools),
        PmTotalTokens = VALUES(PmTotalTokens),
        PmTotalTvl = VALUES(PmTotalTvl),
        PmTotalVolume24h = VALUES(PmTotalVolume24h),
        PmTotalFees24h = VALUES(PmTotalFees24h),
        PmTotalTransactions24h = VALUES(PmTotalTransactions24h),
        PmAvgApr = VALUES(PmAvgApr),
        PmMedianApr = VALUES(PmMedianApr),
        PmNewPools24h = VALUES(PmNewPools24h),
        PmLcwSyncedTokens = VALUES(PmLcwSyncedTokens),
        PmLcwSyncSuccess = VALUES(PmLcwSyncSuccess);
    
    COMMIT;
    
    -- Log metrics generation
    INSERT INTO SystemEvents (SeEventType, SeTitle, SeDescription, SeSeverity, SeEventData)
    VALUES ('data_check', 'Daily Platform Metrics Generated',
            CONCAT('Generated platform metrics for ', p_target_date),
            'info',
            JSON_OBJECT('date', p_target_date, 'total_pools', v_total_pools, 
                       'total_tokens', v_total_tokens, 'total_tvl', v_total_tvl));
    
    SELECT 
        p_target_date AS metrics_date,
        v_total_pools AS total_pools,
        v_active_pools AS active_pools,
        v_total_tokens AS total_tokens,
        v_total_tvl AS total_tvl,
        v_total_volume_24h AS total_volume_24h,
        v_lcw_sync_success_rate AS lcw_sync_success_rate;
END$$

-- =====================================================================================
-- Reset Processing State Procedure
-- =====================================================================================

CREATE PROCEDURE sp_ResetProcessingState(IN p_latest_block BIGINT UNSIGNED)
BEGIN
    DECLARE affected_count INT DEFAULT 0;

    START TRANSACTION;

    UPDATE WalletProcessingState
       SET WpsStatus               = 'pending',
           WpsLastProcessedBlock   = 0,
           WpsLastError            = NULL,
           WpsRetryCount           = 0,
           WpsProcessingStarted    = NULL,
           WpsProcessingCompleted  = NULL,
           WpsLastCheckpoint       = NULL,
           WpsApiCallCount         = 0,
           WpsLastApiCallTime      = NULL,
           WpsConsecutiveErrors    = 0,
           WpsLastSuccessfulUpdate = NULL,
           WpsPriority             = 5,
           WpsEndBlock             = IFNULL(p_latest_block, WpsEndBlock),
           WpsLastUpdated          = CURRENT_TIMESTAMP;


    SET affected_count = ROW_COUNT();

    COMMIT;

    SELECT affected_count AS reset_count, 'Processing state reset successfully' AS message;
END $$


-- =====================================================================================
-- Insert new pool wallets procedure (combined)
-- =====================================================================================
CREATE PROCEDURE sp_InsertNewPoolAddresses()
BEGIN
    INSERT INTO WalletProcessingState 
        (WpsAddress, WpsName, WpsSymbol, WpsStartBlock, WpsEndBlock, WpsStatus, WpsProvider, WpsCreatedAt)
    SELECT 
        p.PoPoolAddress AS WpsAddress,           -- ✅ correct column name from Pools
        PoName       AS WpsSymbol,
        PoName       AS WpsName,
        1            AS WpsStartBlock,
        NULL         AS WpsEndBlock,
        'pending'    AS WpsStatus,
        NULL         AS WpsProvider,
        NOW()        AS WpsCreatedAt
    FROM Pools p
    WHERE p.PoPoolAddress IS NOT NULL
      AND p.PoPoolAddress <> ''
      AND NOT EXISTS (
            SELECT 1
            FROM WalletProcessingState w
            WHERE w.WpsAddress = p.PoPoolAddress
      );

    SELECT ROW_COUNT() AS rows_inserted;
END$$

-- =====================================================================================
-- Insert new token and pool wallets procedure (combined)
-- =====================================================================================
CREATE PROCEDURE sp_InsertNewTokenWallets()
BEGIN
    
    START TRANSACTION;
    
    -- Insert new pools (pool addresses)
    INSERT INTO WalletProcessingState (
        WpsAddress,
        WpsWalletType,
        WpsName,
        WpsSymbol,
        WpsStartBlock,
        WpsStatus,
        WpsPriority
    )
    SELECT
        PoPoolAddress,
        'pool',
        PoName,
        PoName as PoS,
        1,
        'pending',
        100  -- Higher priority than tokens
    FROM Pools
    WHERE NOT EXISTS (
        SELECT 1
        FROM WalletProcessingState wps
        WHERE wps.WpsAddress = Pools.PoPoolAddress
    );
    COMMIT;
    
    -- Return results
END $$

-- =====================================================================================
-- Get Processing Stats Procedure (using only existing columns)
-- =====================================================================================

CREATE PROCEDURE sp_GetProcessingStats()
BEGIN
    -- Wallet processing statistics
    SELECT
        WpsAddress,
        WpsName,
        WpsWalletType,
        WpsStatus,
        WpsLastProcessedBlock,
        WpsTotalLogs,
        WpsBlocksProcessed,
        WpsProcessingRate,
        WpsApiCallCount,
        WpsRetryCount,
        WpsConsecutiveErrors,
        WpsProcessingStarted,
        WpsProcessingCompleted,
        CASE
            WHEN WpsProcessingStarted IS NOT NULL AND WpsProcessingCompleted IS NOT NULL THEN
                TIMESTAMPDIFF(SECOND, WpsProcessingStarted, WpsProcessingCompleted)
            ELSE NULL
        END as total_processing_time_seconds,
        CASE
            WHEN WpsEndBlock IS NOT NULL AND WpsEndBlock > WpsStartBlock THEN
                ROUND(((WpsLastProcessedBlock - WpsStartBlock) / (WpsEndBlock - WpsStartBlock)) * 100, 2)
            ELSE NULL
        END as progress_percentage,
        -- Health score
        CASE
            WHEN WpsConsecutiveErrors = 0 AND WpsProcessingRate > 5 THEN 'excellent'
            WHEN WpsConsecutiveErrors <= 1 AND WpsProcessingRate > 1 THEN 'good'
            WHEN WpsConsecutiveErrors <= 3 AND WpsProcessingRate > 0 THEN 'fair'
            ELSE 'poor'
        END as health_score
    FROM WalletProcessingState
    WHERE WpsAddress = wallet_address;

    -- Performance log for this wallet (last 100 entries)
    SELECT
        PplBlockStart,
        PplBlockEnd,
        PplLogsFound,
        PplProcessingTimeMs,
        PplApiResponseTimeMs,
        PplProcessingRate,
        PplTimestamp
    FROM ProcessingPerformanceLog
    WHERE PplAddress = wallet_address
    ORDER BY PplTimestamp DESC
    LIMIT 100;

    -- Extracted wallets related to this address
    SELECT
        EwAddress,
        EwTokenType,
        EwTokenName,
        EwTokenSymbol,
        EwConfidenceScore,
        EwFirstSeenBlockNumber,
        EwLastActivityBlock,
        COUNT(wo.WoKey) as total_occurrences
    FROM ExtractedWallets ew
    LEFT JOIN WalletOccurrences wo ON ew.EwKey = wo.WoWalletKey
    WHERE ew.EwContractAddress = wallet_address OR ew.EwAddress = wallet_address
    GROUP BY ew.EwKey;
END $$





-- =====================================================================================
-- Get Wallet Performance Procedure
-- =====================================================================================
CREATE PROCEDURE sp_GetWalletPerformance(IN wallet_address VARCHAR(42))
BEGIN
    -- Main wallet performance data
    SELECT
        WpsAddress,
        WpsName,
        WpsWalletType,
        WpsStatus,
        WpsLastProcessedBlock,
        WpsTotalLogs,
        WpsBlocksProcessed,
        WpsProcessingRate,
        WpsApiCallCount,
        WpsRetryCount,
        WpsConsecutiveErrors,
        WpsProcessingStarted,
        WpsProcessingCompleted,
        CASE
            WHEN WpsProcessingStarted IS NOT NULL AND WpsProcessingCompleted IS NOT NULL THEN
                TIMESTAMPDIFF(SECOND, WpsProcessingStarted, WpsProcessingCompleted)
            ELSE NULL
        END as total_processing_time_seconds,
        CASE
            WHEN WpsEndBlock IS NOT NULL AND WpsEndBlock > WpsStartBlock THEN
                ROUND(((WpsLastProcessedBlock - WpsStartBlock) / (WpsEndBlock - WpsStartBlock)) * 100, 2)
            ELSE NULL
        END as progress_percentage,
        -- Health score
        CASE
            WHEN WpsConsecutiveErrors = 0 AND WpsProcessingRate > 5 THEN 'excellent'
            WHEN WpsConsecutiveErrors <= 1 AND WpsProcessingRate > 1 THEN 'good'
            WHEN WpsConsecutiveErrors <= 3 AND WpsProcessingRate > 0 THEN 'fair'
            ELSE 'poor'
        END as health_score
    FROM WalletProcessingState
    WHERE WpsAddress = wallet_address;

    -- Performance log for this wallet (last 100 entries)
    SELECT
        PplBlockStart,
        PplBlockEnd,
        PplLogsFound,
        PplProcessingTimeMs,
        PplApiResponseTimeMs,
        PplProcessingRate,
        PplTimestamp
    FROM ProcessingPerformanceLog
    WHERE PplAddress = wallet_address
    ORDER BY PplTimestamp DESC
    LIMIT 100;
END $$


-- =====================================================================================
-- Get Top Performing Wallets Procedure
-- =====================================================================================
CREATE PROCEDURE sp_GetTopPerformingWallets(IN limit_count INT)
BEGIN
    SELECT
        WpsAddress,
        WpsName,
        WpsWalletType,
        WpsTotalLogs,
        WpsBlocksProcessed,
        WpsLastProcessedBlock,
        WpsApiCallCount,
        WpsProcessingRate,
        WpsStatus,
        WpsRetryCount,
        WpsConsecutiveErrors,
        TIMESTAMPDIFF(SECOND, WpsProcessingStarted, WpsProcessingCompleted) AS processing_duration_seconds,
        CASE
            WHEN WpsApiCallCount > 0 THEN WpsTotalLogs / WpsApiCallCount
            ELSE 0
        END as logs_per_api_call,
        CASE
            WHEN WpsProcessingRate > 10 THEN 'fast'
            WHEN WpsProcessingRate > 5 THEN 'medium'
            WHEN WpsProcessingRate > 0 THEN 'slow'
            ELSE 'unknown'
        END as performance_category,
        -- Health score
        CASE
            WHEN WpsConsecutiveErrors = 0 AND WpsProcessingRate > 5 THEN 'excellent'
            WHEN WpsConsecutiveErrors <= 1 AND WpsProcessingRate > 1 THEN 'good'
            WHEN WpsConsecutiveErrors <= 3 AND WpsProcessingRate > 0 THEN 'fair'
            ELSE 'poor'
        END as health_score
    FROM WalletProcessingState
    WHERE WpsStatus = 'completed'
      AND WpsProcessingStarted IS NOT NULL
      AND WpsProcessingCompleted IS NOT NULL
    ORDER BY WpsProcessingRate DESC, WpsTotalLogs DESC
    LIMIT limit_count;
END $$

-- =====================================================================================
-- Cleanup Old Performance Logs Procedure
-- =====================================================================================
CREATE PROCEDURE sp_CleanupOldPerformanceLogs(IN days_to_keep INT)
BEGIN
    DECLARE affected_count INT DEFAULT 0;

    START TRANSACTION;

    DELETE FROM ProcessingPerformanceLog
    WHERE PplTimestamp < DATE_SUB(NOW(), INTERVAL days_to_keep DAY);

    SET affected_count = ROW_COUNT();

    COMMIT;

    SELECT affected_count as deleted_records, CONCAT('Cleaned up logs older than ', days_to_keep, ' days') as message;
END $$

-- =====================================================================================
-- Get Parsing Statistics Procedure
-- =====================================================================================
CREATE PROCEDURE sp_GetParsingStatistics()
BEGIN
    -- Overall session statistics
    SELECT
        COUNT(*) as total_sessions,
        SUM(CASE WHEN LpsStatus = 'completed' THEN 1 ELSE 0 END) as completed_sessions,
        SUM(CASE WHEN LpsStatus = 'running' THEN 1 ELSE 0 END) as active_sessions,
        SUM(CASE WHEN LpsStatus = 'failed' THEN 1 ELSE 0 END) as failed_sessions,
        SUM(CASE WHEN LpsStatus = 'paused' THEN 1 ELSE 0 END) as paused_sessions,
        SUM(LpsLogsProcessed) as total_logs_processed,
        SUM(LpsWalletsFound) as total_wallets_found,
        SUM(LpsOccurrencesFound) as total_occurrences_found,
        AVG(LpsProcessingRate) as avg_processing_rate,
        MAX(LpsProcessingRate) as max_processing_rate
    FROM LogParsingState;

    -- Wallet extraction statistics
    SELECT
        COUNT(*) as total_unique_wallets,
        COUNT(CASE WHEN EwAbiRetrieved = TRUE THEN 1 END) as wallets_with_abi,
        COUNT(CASE WHEN EwTokenType != 'unknown' THEN 1 END) as identified_token_wallets,
        COUNT(CASE WHEN EwIsVerified = TRUE THEN 1 END) as verified_contracts,
        AVG(EwConfidenceScore) as avg_confidence_score,
        EwTokenType,
        COUNT(*) as count_by_type
    FROM ExtractedWallets
    WHERE EwIsActive = TRUE
    GROUP BY EwTokenType;

    -- Contract ABI statistics
    SELECT
        COUNT(*) as total_abis,
        COUNT(CASE WHEN CaIsVerified = TRUE THEN 1 END) as verified_contracts,
        CaSource,
        COUNT(*) as count_by_source
    FROM ContractABIs
    GROUP BY CaSource;

    -- Wallet occurrences statistics
    SELECT
        COUNT(*) as total_occurrences,
        COUNT(DISTINCT WoWalletKey) as unique_wallets_with_occurrences,
        COUNT(DISTINCT WoTlKey) as unique_logs_with_wallets,
        WoSourceType,
        COUNT(*) as count_by_source_type
    FROM WalletOccurrences
    GROUP BY WoSourceType;
END $$

-- =====================================================================================
-- Resume Parsing Session Procedure
-- =====================================================================================
CREATE PROCEDURE sp_ResumeParsingSession(IN p_session_id VARCHAR(36))
BEGIN
    DECLARE v_current_tlkey BIGINT UNSIGNED;
    DECLARE v_status VARCHAR(20);

    SELECT LpsCurrentTlKey, LpsStatus
    INTO v_current_tlkey, v_status
    FROM LogParsingState
    WHERE LpsSessionId = p_session_id;

    IF v_status IN ('paused', 'failed') THEN
        UPDATE LogParsingState
        SET LpsStatus = 'running',
            LpsLastUpdate = CURRENT_TIMESTAMP
        WHERE LpsSessionId = p_session_id;

        SELECT
            LpsSessionId,
            LpsCurrentTlKey,
            LpsEndTlKey,
            LpsLogsProcessed,
            LpsWalletsFound,
            'Session resumed successfully' as message,
            TRUE as success
        FROM LogParsingState
        WHERE LpsSessionId = p_session_id;
    ELSE
        SELECT
            p_session_id as session_id,
            v_status as current_status,
            'Cannot resume session in current status' as message,
            FALSE as success;
    END IF;
END $$

-- =====================================================================================
-- NEW: Batch Insert Extracted Wallets Procedure
-- =====================================================================================
CREATE PROCEDURE sp_BatchInsertExtractedWallets(
    IN p_wallet_data JSON
)
BEGIN
    DECLARE done INT DEFAULT FALSE;
    DECLARE i INT DEFAULT 0;
    DECLARE wallet_count INT;
    DECLARE inserted_count INT DEFAULT 0;
    DECLARE current_wallet JSON;

    SET wallet_count = JSON_LENGTH(p_wallet_data);

    WHILE i < wallet_count DO
        SET current_wallet = JSON_EXTRACT(p_wallet_data, CONCAT('$[', i, ']'));

        INSERT IGNORE INTO ExtractedWallets (
            EwAddress,
            EwAddressLower,
            EwFirstSeenTlKey,
            EwFirstSeenBlockNumber,
            EwFirstSeenTransactionHash,
            EwSourceType,
            EwSourceDescription,
            EwContractAddress,
            EwEventSignature,
            EwConfidenceScore
        ) VALUES (
            JSON_UNQUOTE(JSON_EXTRACT(current_wallet, '$.address')),
            LOWER(JSON_UNQUOTE(JSON_EXTRACT(current_wallet, '$.address'))),
            JSON_EXTRACT(current_wallet, '$.tlkey'),
            JSON_EXTRACT(current_wallet, '$.block_number'),
            JSON_UNQUOTE(JSON_EXTRACT(current_wallet, '$.transaction_hash')),
            JSON_UNQUOTE(JSON_EXTRACT(current_wallet, '$.source_type')),
            JSON_UNQUOTE(JSON_EXTRACT(current_wallet, '$.description')),
            JSON_UNQUOTE(JSON_EXTRACT(current_wallet, '$.contract_address')),
            JSON_UNQUOTE(JSON_EXTRACT(current_wallet, '$.event_signature')),
            COALESCE(JSON_EXTRACT(current_wallet, '$.confidence_score'), 0.5)
        );

        IF ROW_COUNT() > 0 THEN
            SET inserted_count = inserted_count + 1;
        END IF;

        SET i = i + 1;
    END WHILE;


    SELECT
        wallet_count as total_wallets_processed,
        inserted_count as new_wallets_inserted,
        wallet_count - inserted_count as duplicate_wallets_skipped,
        'Batch insert completed successfully' as message;
END $$
-- =====================================================================================
-- NEW: Get System Health Check Procedure
-- =====================================================================================
CREATE PROCEDURE sp_GetSystemHealthCheck()
BEGIN
    -- Processing health
    SELECT
        'Processing Health' as category,
        COUNT(*) as total_items,
        COUNT(CASE WHEN WpsStatus = 'failed' THEN 1 END) as failed_items,
        COUNT(CASE WHEN WpsConsecutiveErrors > 3 THEN 1 END) as problematic_items,
        AVG(WpsProcessingRate) as avg_performance,
        CASE
            WHEN COUNT(CASE WHEN WpsStatus = 'failed' THEN 1 END) / COUNT(*) > 0.1 THEN 'Critical'
            WHEN COUNT(CASE WHEN WpsConsecutiveErrors > 3 THEN 1 END) / COUNT(*) > 0.05 THEN 'Warning'
            ELSE 'Healthy'
        END as health_status
    FROM WalletProcessingState

    UNION ALL

    -- Parsing health
    SELECT
        'Parsing Health' as category,
        COUNT(*) as total_items,
        COUNT(CASE WHEN LpsStatus = 'failed' THEN 1 END) as failed_items,
        COUNT(CASE WHEN LpsErrorCount > 10 THEN 1 END) as problematic_items,
        AVG(LpsProcessingRate) as avg_performance,
        CASE
            WHEN COUNT(CASE WHEN LpsStatus = 'failed' THEN 1 END) / COUNT(*) > 0.2 THEN 'Critical'
            WHEN COUNT(CASE WHEN LpsErrorCount > 10 THEN 1 END) / COUNT(*) > 0.1 THEN 'Warning'
            ELSE 'Healthy'
        END as health_status
    FROM LogParsingState
    WHERE LpsStartedAt > DATE_SUB(NOW(), INTERVAL 24 HOUR);

    -- Log parsing coverage
    SELECT
        'Log Coverage' as category,
        COUNT(*) as total_logs,
        SUM(CASE WHEN TlParsed = TRUE THEN 1 ELSE 0 END) as parsed_logs,
        NULL as failed_items,
        ROUND((SUM(CASE WHEN TlParsed = TRUE THEN 1 ELSE 0 END) / COUNT(*)) * 100, 2) as coverage_percentage,
        CASE
            WHEN (SUM(CASE WHEN TlParsed = TRUE THEN 1 ELSE 0 END) / COUNT(*)) < 0.5 THEN 'Critical'
            WHEN (SUM(CASE WHEN TlParsed = TRUE THEN 1 ELSE 0 END) / COUNT(*)) < 0.8 THEN 'Warning'
            ELSE 'Healthy'
        END as health_status
    FROM TransactionsLogs;
END $$




-- =====================================================================================
-- Complete Parsing Session Procedure
-- =====================================================================================
CREATE PROCEDURE sp_CompleteParsingSession(
    IN p_session_id VARCHAR(36),
    IN p_status ENUM('completed', 'failed', 'cancelled'),
    IN p_error_message TEXT
)
BEGIN
    UPDATE LogParsingState
    SET LpsStatus = p_status,
        LpsCompletedAt = CURRENT_TIMESTAMP,
        LpsLastError = p_error_message
    WHERE LpsSessionId = p_session_id;

    SELECT
        LpsSessionId,
        LpsStatus,
        LpsLogsProcessed,
        LpsWalletsFound,
        LpsOccurrencesFound,
        LpsAbisRetrieved,
        TIMESTAMPDIFF(SECOND, LpsStartedAt, LpsCompletedAt) as total_duration_seconds,
        'Session completed' as message
    FROM LogParsingState
    WHERE LpsSessionId = p_session_id;
END $$

-- =====================================================================================
-- Update Parsing Progress Procedure
-- =====================================================================================
CREATE PROCEDURE sp_UpdateParsingProgress(
    IN p_session_id VARCHAR(36),
    IN p_current_tlkey BIGINT UNSIGNED,
    IN p_logs_processed BIGINT UNSIGNED,
    IN p_wallets_found BIGINT UNSIGNED,
    IN p_occurrences_found BIGINT UNSIGNED,
    IN p_abis_retrieved BIGINT UNSIGNED,
    IN p_processing_rate DECIMAL(15,4),
    IN p_error_count INT UNSIGNED
)
BEGIN
    UPDATE LogParsingState
    SET LpsCurrentTlKey = p_current_tlkey,
        LpsLogsProcessed = p_logs_processed,
        LpsWalletsFound = p_wallets_found,
        LpsOccurrencesFound = p_occurrences_found,
        LpsAbisRetrieved = p_abis_retrieved,
        LpsProcessingRate = ValidateProcessingRate(p_processing_rate),
        LpsErrorCount = p_error_count,
        LpsLastUpdate = CURRENT_TIMESTAMP
    WHERE LpsSessionId = p_session_id;

    SELECT
        ROW_COUNT() as affected_rows,
        p_session_id as session_id,
        p_current_tlkey as current_tlkey,
        ValidateProcessingRate(p_processing_rate) as validated_rate,
        'Progress updated successfully' as message;
END $$


-- =====================================================================================
-- Start Parsing Session Procedure
-- =====================================================================================
CREATE PROCEDURE sp_StartParsingSession(
    IN p_session_id VARCHAR(36),
    IN p_start_tlkey BIGINT UNSIGNED,
    IN p_end_tlkey BIGINT UNSIGNED,
    IN p_config JSON
)
BEGIN
    DECLARE session_exists INT DEFAULT 0;

    -- Check if session already exists
    SELECT COUNT(*) INTO session_exists
    FROM LogParsingState
    WHERE LpsSessionId = p_session_id;

    IF session_exists > 0 THEN
        SELECT
            p_session_id as session_id,
            'Session already exists' as message,
            FALSE as success;
    ELSE
        INSERT INTO LogParsingState (
            LpsSessionId,
            LpsStartTlKey,
            LpsCurrentTlKey,
            LpsEndTlKey,
            LpsConfig
        ) VALUES (
            p_session_id,
            p_start_tlkey,
            p_start_tlkey,
            p_end_tlkey,
            p_config
        );

        SELECT
            LpsKey,
            LpsSessionId,
            LpsStartTlKey,
            LpsCurrentTlKey,
            LpsEndTlKey,
            'Session started successfully' as message,
            TRUE as success
        FROM LogParsingState
        WHERE LpsSessionId = p_session_id;
    END IF;
END $$


-- =====================================================================================
-- Update Processing Statistics Procedure
-- =====================================================================================
CREATE PROCEDURE sp_UpdateProcessingStatisticsSafe()
BEGIN
    DECLARE wallet_count INT DEFAULT 0;
    DECLARE log_count BIGINT UNSIGNED DEFAULT 0;
    DECLARE block_count BIGINT UNSIGNED DEFAULT 0;
    DECLARE api_count BIGINT UNSIGNED DEFAULT 0;
    DECLARE avg_rate DECIMAL(10,2) DEFAULT 0;
    DECLARE max_rate DECIMAL(10,2) DEFAULT 0;
    DECLARE unique_addresses INT DEFAULT 0;
    DECLARE error_count INT DEFAULT 0;

    -- Check if we have any data first
    SELECT COUNT(*) INTO wallet_count FROM WalletProcessingState;

    IF wallet_count > 0 THEN
        -- Get statistics with safe aggregation
        SELECT
            COALESCE(COUNT(CASE WHEN WpsStatus = 'completed' AND DATE(WpsProcessingCompleted) = CURDATE() THEN 1 END), 0),
            COALESCE(SUM(CASE WHEN DATE(WpsLastUpdated) = CURDATE() THEN WpsTotalLogs ELSE 0 END), 0),
            COALESCE(SUM(CASE WHEN DATE(WpsLastUpdated) = CURDATE() THEN WpsBlocksProcessed ELSE 0 END), 0),
            COALESCE(SUM(CASE WHEN DATE(WpsLastUpdated) = CURDATE() THEN WpsApiCallCount ELSE 0 END), 0),
            COALESCE(AVG(CASE WHEN DATE(WpsLastUpdated) = CURDATE() AND WpsProcessingRate > 0 THEN WpsProcessingRate END), 0),
            COALESCE(MAX(CASE WHEN DATE(WpsLastUpdated) = CURDATE() THEN WpsProcessingRate END), 0),
            COALESCE(COUNT(DISTINCT CASE WHEN DATE(WpsLastUpdated) = CURDATE() THEN WpsAddress END), 0),
            COALESCE(COUNT(CASE WHEN WpsStatus = 'failed' AND DATE(WpsLastUpdated) = CURDATE() THEN 1 END), 0)
        INTO
            wallet_count, log_count, block_count, api_count, avg_rate, max_rate, unique_addresses, error_count
        FROM WalletProcessingState;
    END IF;

    -- Insert or update statistics
    INSERT INTO ProcessingStatistics (
        PsDate,
        PsWalletsProcessed,
        PsLogsProcessed,
        PsBlocksProcessed,
        PsApiCalls,
        PsAvgProcessingRate,
        PsMaxProcessingRate,
        PsUniqueAddressesProcessed,
        PsErrors
    )
    VALUES (
        CURDATE(),
        wallet_count,
        log_count,
        block_count,
        api_count,
        avg_rate,
        max_rate,
        unique_addresses,
        error_count
    )
    ON DUPLICATE KEY UPDATE
        PsWalletsProcessed = VALUES(PsWalletsProcessed),
        PsLogsProcessed = VALUES(PsLogsProcessed),
        PsBlocksProcessed = VALUES(PsBlocksProcessed),
        PsApiCalls = VALUES(PsApiCalls),
        PsAvgProcessingRate = VALUES(PsAvgProcessingRate),
        PsMaxProcessingRate = VALUES(PsMaxProcessingRate),
        PsUniqueAddressesProcessed = VALUES(PsUniqueAddressesProcessed),
        PsErrors = VALUES(PsErrors);

    -- Return detailed results
    SELECT
        ROW_COUNT() as affected_rows,
        CURDATE() as statistics_date,
        wallet_count as wallets_processed,
        log_count as logs_processed,
        block_count as blocks_processed,
        api_count as api_calls,
        avg_rate as avg_processing_rate,
        max_rate as max_processing_rate,
        unique_addresses as unique_addresses_processed,
        error_count as errors,
        'Statistics updated successfully' as message;
END $$

-- =====================================================================================
-- Check Data Consistency Procedure
-- =====================================================================================
CREATE PROCEDURE sp_CheckDataConsistency()
BEGIN
    -- Check for any rows where WpsTotalLogs might have unexpected values
    SELECT
        WpsAddress,
        WpsName,
        WpsStatus,
        WpsTotalLogs,
        WpsLastProcessedBlock,
        WpsLastUpdated,
        'Potential data inconsistency' as issue
    FROM WalletProcessingState
    WHERE WpsTotalLogs > 1000000000  -- Very high log count
       OR (WpsStatus = 'completed' AND WpsTotalLogs = 0)  -- Completed but no logs
       OR (WpsLastProcessedBlock > 0 AND WpsTotalLogs = 0)  -- Processed blocks but no logs
    ORDER BY WpsLastUpdated DESC;

    -- Summary statistics
    SELECT
        COUNT(*) as total_wallets,
        MIN(WpsTotalLogs) as min_logs,
        MAX(WpsTotalLogs) as max_logs,
        AVG(WpsTotalLogs) as avg_logs,
        COUNT(CASE WHEN WpsTotalLogs = 0 THEN 1 END) as zero_log_wallets,
        COUNT(CASE WHEN WpsTotalLogs > 1000000 THEN 1 END) as high_log_wallets
    FROM WalletProcessingState;
END $$

-- =====================================================================================
-- sp_reconcile_wps_totals
-- =====================================================================================
CREATE PROCEDURE sp_reconcile_wps_totals(IN fix BOOLEAN)
BEGIN
  -- Snapshot drift by wallet
  CREATE TEMPORARY TABLE IF NOT EXISTS _wps_drift AS
  SELECT
    W.WpsAddress                             AS addr,
    SUM(W.WpsTotalLogs)                      AS counted,
    (SELECT COUNT(*) FROM PairTransactionsLogs L WHERE L.PtlAddress = W.WpsAddress) AS persisted,
    SUM(W.WpsTotalLogs) -
    (SELECT COUNT(*) FROM PairTransactionsLogs L2 WHERE L2.PtlAddress = W.WpsAddress) AS diff
  FROM WalletProcessingState W
  GROUP BY W.WpsAddress;

  -- Optional fix: set WpsTotalLogs to persisted count
  IF fix THEN
    UPDATE WalletProcessingState W
    JOIN (
      SELECT PtlAddress, COUNT(*) AS c
      FROM PairTransactionsLogs
      GROUP BY PtlAddress
    ) X ON X.PtlAddress = W.WpsAddress
    SET W.WpsTotalLogs = X.c;
  END IF;

  -- Return top offenders for visibility
  SELECT * FROM _wps_drift ORDER BY ABS(diff) DESC LIMIT 100;
END$$


-- =====================================================================================
-- sp_sidecar_eventheuristics_backfill
-- =====================================================================================
CREATE PROCEDURE sp_sidecar_eventheuristics_backfill(
    IN p_chunk_size   INT,        -- rows per UPDATE batch (e.g., 10000)
    IN p_fill_step    BIGINT,     -- ScpKey range step when building KTU (e.g., 1000000)
    IN p_min_key      BIGINT,     -- optional lower bound (NULL = auto)
    IN p_max_key      BIGINT,     -- optional upper bound (NULL = auto)
    IN p_rebuild_ktu  TINYINT     -- 1 = clear & rebuild KTU, 0 = reuse existing
)
main: BEGIN
    DECLARE v_min_key BIGINT;
    DECLARE v_max_key BIGINT;
    DECLARE v_from    BIGINT;
    DECLARE v_to      BIGINT;

    DECLARE v_min_ktukey BIGINT;
    DECLARE v_to_ktukey  BIGINT;

    DECLARE v_updated_eh  INT DEFAULT 0;

    /* Defaults */
    IF p_chunk_size IS NULL OR p_chunk_size < 1000 THEN SET p_chunk_size = 10000; END IF;
    IF p_fill_step  IS NULL OR p_fill_step  < 100000 THEN SET p_fill_step  = 1000000; END IF;

    /* =====================================================================
       1) (Re)build KTU (optional) – stage EH matches only
       ===================================================================== */
    IF p_rebuild_ktu = 1 THEN
        TRUNCATE TABLE KTU;

        IF p_min_key IS NULL OR p_max_key IS NULL THEN
            SELECT MIN(s.ScpKey), MAX(s.ScpKey)
              INTO v_min_key, v_max_key
            FROM SideCarProcess s
            WHERE s.ScpState IN ('pending','error')
              AND s.ScpDecisionSrc IS NULL;
        ELSE
            SET v_min_key = p_min_key;
            SET v_max_key = p_max_key;
        END IF;

        IF v_min_key IS NULL OR v_max_key IS NULL THEN
            SELECT 'No matching SideCarProcess rows to stage.' AS info;
            LEAVE main;
        END IF;

        /* Stage EventHeuristics hits into KTU (mark KtuEh=1) */
        SET v_from = v_min_key;
        fill_loop_eh: WHILE v_from <= v_max_key DO
            SET v_to = LEAST(v_from + p_fill_step - 1, v_max_key);

            INSERT INTO KTU (KtuScpKey, KtuProcessed, KtuEh, KtuEsf)
            SELECT s.ScpKey, 0, 1, 0
              FROM SideCarProcess s
              INNER JOIN EventHeuristics eh
                      ON eh.EhTopic0 = s.ScpGtlTopic0Bin
             WHERE s.ScpState IN ('pending','error')
               AND s.ScpDecisionSrc IS NULL
               AND s.ScpKey BETWEEN v_from AND v_to
            ON DUPLICATE KEY UPDATE
               KtuEh = 1;    -- keep marking EH source

            SET v_from = v_to + 1;
        END WHILE fill_loop_eh;
    END IF;

    /* If nothing unprocessed in KTU, summarize and exit */
    SELECT MIN(KtuKey) INTO v_min_ktukey
      FROM KTU
     WHERE KtuProcessed = 0;

    IF v_min_ktukey IS NULL THEN
        SELECT
          (SELECT COUNT(*) FROM KTU) AS ktu_total,
          (SELECT SUM(KtuEh) FROM KTU) AS ktu_from_eh,
          0 AS updated_from_eh,
          (SELECT COUNT(*) FROM SideCarProcess
            WHERE ScpState IN ('pending','error')
              AND ScpDecisionSrc IS NULL) AS still_pending;
        LEAVE main;
    END IF;

    /* =====================================================================
       2) Apply EventHeuristics to undecided SideCarProcess rows
       ===================================================================== */
    process_loop_eh: WHILE v_min_ktukey IS NOT NULL DO
        SET v_to_ktukey = v_min_ktukey + p_chunk_size - 1;

        UPDATE SideCarProcess s
        INNER JOIN KTU k  ON k.KtuScpKey = s.ScpKey
        INNER JOIN EventHeuristics eh
                ON eh.EhTopic0 = s.ScpGtlTopic0Bin
        SET
          s.ScpQueue          = eh.EhQueue,
          s.ScpHasAddr        = eh.EhHasAddr,
          s.ScpLikelyWallet   = eh.EhLikelyWallet,
          s.ScpEventName      = eh.EhEventName,
          s.ScpDecisionSrc    = 'heuristics',   -- per your enum: ('abi','heuristics','manual')
          s.ScpNoWalletReason = CASE
                                  WHEN eh.EhHasAddr = 0 THEN 'no-address'
                                  WHEN eh.EhLikelyWallet = 0 THEN 'unlikely'
                                  ELSE s.ScpNoWalletReason
                                END,
          s.ScpSigEvaluatedAt = COALESCE(s.ScpSigEvaluatedAt, NOW()),
          s.ScpSkip           = CASE
                                  WHEN (eh.EhHasAddr = 0 OR eh.EhLikelyWallet = 0) THEN 1
                                  ELSE s.ScpSkip
                                END,
          s.ScpUpdatedAt      = NOW()
        WHERE s.ScpState IN ('pending','error')
          AND s.ScpDecisionSrc IS NULL
          AND k.KtuProcessed = 0
          AND k.KtuKey BETWEEN v_min_ktukey AND v_to_ktukey;

        SET v_updated_eh = v_updated_eh + ROW_COUNT();

        UPDATE KTU
           SET KtuProcessed = 1
         WHERE KtuKey BETWEEN v_min_ktukey AND v_to_ktukey
           AND KtuProcessed = 0;

        SELECT MIN(KtuKey) INTO v_min_ktukey
          FROM KTU
         WHERE KtuProcessed = 0
           AND KtuKey > v_to_ktukey;
    END WHILE process_loop_eh;

    /* =====================================================================
       3) Summary
       ===================================================================== */
    SELECT
      (SELECT COUNT(*) FROM KTU) AS ktu_total,
      (SELECT SUM(KtuEh) FROM KTU) AS ktu_from_eh,
      v_updated_eh AS updated_from_eh,
      (SELECT COUNT(*) FROM SideCarProcess
         WHERE ScpState IN ('pending','error')
           AND ScpDecisionSrc IS NULL) AS still_pending;
END main

DELIMITER ;




-- FILE: ./views/50-CreateView.sql --
DELIMITER ;

USE DexSwapx;

-- ============================================================================
-- Wallet Statistics with enhanced metrics
-- ============================================================================
CREATE VIEW vw_WalletStatistics AS
SELECT
    ew.EwAddress,
    ew.EwTokenName,
    ew.EwTokenSymbol,
    ew.EwContractAddress,
    ew.EwFirstSeenBlockNumber,
    ew.EwConfidenceScore,
    ew.EwLastActivityBlock,
    COUNT(wo.WoKey) as total_occurrences,
    COUNT(DISTINCT wo.WoBlockNumber) as unique_blocks,
    COUNT(DISTINCT wo.WoTransactionHash) as unique_transactions,
    MIN(wo.WoBlockNumber) as first_block,
    MAX(wo.WoBlockNumber) as last_block,
    AVG(wo.WoConfidenceScore) as avg_confidence_score,
    ew.EwCreatedAt as first_discovered,
    -- Activity score based on occurrences and recency
    CASE
        WHEN COUNT(wo.WoKey) > 1000 AND MAX(wo.WoBlockNumber) > (SELECT MAX(PtlBlockNumber) - 1000 FROM PairTransactionsLogs) THEN 'very_active'
        WHEN COUNT(wo.WoKey) > 100 AND MAX(wo.WoBlockNumber) > (SELECT MAX(PtlBlockNumber) - 5000 FROM PairTransactionsLogs) THEN 'active'
        WHEN COUNT(wo.WoKey) > 10 THEN 'moderate'
        WHEN COUNT(wo.WoKey) > 0 THEN 'low'
        ELSE 'inactive'
    END as activity_level
FROM ExtractedWallets ew
LEFT JOIN WalletOccurrences wo ON ew.EwKey = wo.WoWalletKey
GROUP BY ew.EwKey, ew.EwAddress, ew.EwTokenName, ew.EwTokenSymbol,
         ew.EwContractAddress, ew.EwFirstSeenBlockNumber, ew.EwConfidenceScore,
         ew.EwLastActivityBlock, ew.EwCreatedAt;

-- ============================================================================
-- Enhanced view for token social summary
-- ============================================================================
CREATE VIEW vw_ParsingProgress AS
SELECT
    lps.LpsSessionId,
    lps.LpsStatus,
    lps.LpsStartTlKey,
    lps.LpsCurrentTlKey,
    lps.LpsEndTlKey,
    lps.LpsLogsProcessed,
    lps.LpsWalletsFound,
    lps.LpsOccurrencesFound,
    lps.LpsProcessingRate,
    lps.LpsParsingThreads,
    lps.LpsBatchSize,
    CASE
        WHEN lps.LpsEndTlKey IS NOT NULL AND lps.LpsEndTlKey > lps.LpsStartTlKey THEN
            ROUND(((lps.LpsCurrentTlKey - lps.LpsStartTlKey) / (lps.LpsEndTlKey - lps.LpsStartTlKey)) * 100, 2)
        ELSE NULL
    END as progress_percentage,
    TIMESTAMPDIFF(SECOND, lps.LpsStartedAt, COALESCE(lps.LpsCompletedAt, NOW())) as elapsed_seconds,
    -- Estimated time remaining
    CASE
        WHEN lps.LpsEndTlKey IS NOT NULL AND lps.LpsProcessingRate > 0 THEN
            ROUND((lps.LpsEndTlKey - lps.LpsCurrentTlKey) / lps.LpsProcessingRate)
        ELSE NULL
    END as estimated_remaining_seconds,
    lps.LpsStartedAt,
    lps.LpsCompletedAt
FROM LogParsingState lps
ORDER BY lps.LpsStartedAt DESC;

-- ============================================================================
-- Contract Analysis with enhanced metrics
-- ============================================================================
CREATE VIEW vw_ContractAnalysis AS
SELECT
    ca.CaAddress,
    ca.CaIsVerified,
    COUNT(DISTINCT ew.EwKey) as unique_wallets_found,
    COUNT(DISTINCT wo.WoKey) as total_occurrences,
    COUNT(DISTINCT tl.PtlBlockNumber) as blocks_with_activity,
    MIN(tl.PtlBlockNumber) as first_activity_block,
    MAX(tl.PtlBlockNumber) as last_activity_block,
    AVG(ew.EwConfidenceScore) as avg_wallet_confidence,
    ca.CaCreatedAt as abi_retrieved_at,
    -- Contract activity score
    CASE
        WHEN COUNT(DISTINCT ew.EwKey) > 100 THEN 'high_activity'
        WHEN COUNT(DISTINCT ew.EwKey) > 10 THEN 'medium_activity'
        WHEN COUNT(DISTINCT ew.EwKey) > 0 THEN 'low_activity'
        ELSE 'no_activity'
    END as activity_level
FROM ContractABIs ca
LEFT JOIN ExtractedWallets ew ON ca.CaAddress = ew.EwContractAddress
LEFT JOIN WalletOccurrences wo ON ew.EwKey = wo.WoWalletKey
LEFT JOIN PairTransactionsLogs tl ON wo.WoTlKey = tl.PtlKey
GROUP BY ca.CaKey, ca.CaAddress, ca.CaIsVerified, ca.CaCreatedAt;



-- ============================================================================
-- Enhanced view for token social summary
-- ============================================================================

CREATE VIEW vw_token_social_summary AS
SELECT 
    t.TkKey,
    t.TkName,
    t.TkSymbol,
    t.TkAddress,
    COUNT(tsl.TslKey) as social_link_count,
    GROUP_CONCAT(
        CONCAT(tsl.TslPlatform, ': ', tsl.TslUrl)
        ORDER BY tsl.TslPlatform
        SEPARATOR '\n'
    ) AS social_links_formatted,
    JSON_OBJECTAGG(
        tsl.TslPlatform, tsl.TslUrl
    ) AS social_links_json
FROM Tokens t
LEFT JOIN TokenSocialLinks tsl ON t.TkKey = tsl.TslTkKey AND tsl.TslIsActive = TRUE
WHERE t.TkIsActive = TRUE
GROUP BY t.TkKey, t.TkName, t.TkSymbol, t.TkAddress;


-- ============================================================================
-- Enhanced view for token images summary
-- ============================================================================
CREATE VIEW vw_token_images_summary AS
SELECT 
    t.TkKey,
    t.TkName,
    t.TkSymbol,
    t.TkAddress,
    COUNT(ti.TiKey) as image_count,
    COUNT(DISTINCT ti.TiImageSource) as source_count,
    GROUP_CONCAT(
        CONCAT(ti.TiImageType, ' (', ti.TiImageSource, '): ', ti.TiImageUrl)
        ORDER BY ti.TiImageSource, ti.TiImageType
        SEPARATOR '\n'
    ) AS images_formatted
FROM Tokens t
LEFT JOIN TokenImages ti ON t.TkKey = ti.TiTkKey AND ti.TiIsActive = TRUE
WHERE t.TkIsActive = TRUE
GROUP BY t.TkKey, t.TkName, t.TkSymbol, t.TkAddress;


-- ============================================================================
-- Token overview with Live Coin Watch data
-- ============================================================================
CREATE VIEW vw_token_complete_profile AS
SELECT 
    t.TkKey,
    t.TkAddress,
    t.TkChainId,
    t.TkName,
    t.TkSymbol,
    t.TkDecimals,
    t.TkTotalSupply,
    t.TkCirculatingSupply,
    t.TkMaxSupply,
    t.TkMarketCap,
    t.TkPriceUsd,
    t.TkPriceChange24h,
    t.TkVolume24h,
    t.TkLiquidity,
    t.TkPoolCount,
    t.TkIsVerified,
    t.TkIsActive,
    
    -- Live Coin Watch data
    t.TkLcwRank,
	t.TkLcwCode,
    t.TkLcwAge,
    t.TkLcwColor,
    t.TkLcwExchanges,
    t.TkLcwMarkets,
    t.TkLcwPairs,
    t.TkLcwCategories,
    t.TkLcwAllTimeHighUsd,
    t.TkLcwRate,
    t.TkLcwVolume,
    t.TkLcwCap,
    t.TkLcwLiquidity,
    t.TkLcwDeltaHour,
    t.TkLcwDeltaDay,
    t.TkLcwDeltaWeek,
    t.TkLcwDeltaMonth,
    t.TkLcwDeltaYear,
    t.TkLcwPng64 as preferred_image_url,
    t.TkLcwLastSync,
    t.TkLcwSyncStatus,
    
    -- Computed fields
    fn_format_social_links(t.TkLcwLinks) as formatted_social_links,
    fn_format_number(t.TkMarketCap) as formatted_market_cap,
    fn_format_number(t.TkVolume24h) as formatted_volume_24h,
    
    -- Social links count
    (SELECT COUNT(*) FROM TokenSocialLinks WHERE TslTkKey = t.TkKey AND TslIsActive = TRUE) as social_links_count,
    
    -- Images count
    (SELECT COUNT(*) FROM TokenImages WHERE TiTkKey = t.TkKey AND TiIsActive = TRUE) as images_count,
    
    t.TkCreatedAt,
    t.TkUpdatedAt
FROM Tokens t
WHERE t.TkIsActive = TRUE;

-- ============================================================================
-- Live Coin Watch data overview
-- ============================================================================
CREATE VIEW vw_live_coin_watch_overview AS
SELECT 
    t.TkKey,
    t.TkSymbol,
    t.TkName,
    t.TkLcwRank,
    t.TkLcwAge,
    t.TkLcwRate,
    t.TkLcwVolume,
    t.TkLcwCap,
    t.TkLcwExchanges,
    t.TkLcwMarkets,
    t.TkLcwDeltaDay,
    t.TkLcwDeltaWeek,
    t.TkLcwLastSync,
    t.TkLcwSyncStatus,
    
    -- Sync health indicators
    CASE 
        WHEN t.TkLcwLastSync IS NULL THEN 'Never Synced'
        WHEN t.TkLcwLastSync < DATE_SUB(NOW(), INTERVAL 2 HOUR) THEN 'Stale'
        WHEN t.TkLcwSyncStatus = 'failed' THEN 'Failed'
        WHEN t.TkLcwSyncStatus = 'not_found' THEN 'Not Found'
        ELSE 'Current'
    END as sync_health,
    
    -- Time since last sync
    TIMESTAMPDIFF(MINUTE, t.TkLcwLastSync, NOW()) as minutes_since_sync,
    
    -- Recent historical data count
    (SELECT COUNT(*) 
     FROM LiveCoinWatchData 
     WHERE LcwTkKey = t.TkKey 
       AND LcwTimestamp >= DATE_SUB(NOW(), INTERVAL 24 HOUR)) as recent_data_points
     
FROM Tokens t
WHERE t.TkIsActive = TRUE
  AND (t.TkLcwRank IS NOT NULL OR t.TkLcwSyncStatus != 'not_found')
ORDER BY t.TkLcwRank ASC;

-- ============================================================================
-- Trending pools view
-- ============================================================================
CREATE VIEW vw_trending_pools AS
SELECT 
    p.PoKey,
    p.PoName,
    p.PoTvl,
    p.PoVolume24h,
    p.PoVolumeChange24h,
    p.PoPriceChange24h,
    p.PoApr,
    p.PoDexId,
    
    -- Trending score calculation
    (
        (COALESCE(p.PoVolumeChange24h, 0) * 0.4) +
        (COALESCE(p.PoPriceChange24h, 0) * 0.3) +
        (COALESCE(p.PoTvlChange24h, 0) * 0.2) +
        (CASE WHEN p.PoVolume24h > 100000 THEN 10 ELSE 0 END) +
        (CASE WHEN p.PoTvl > 500000 THEN 5 ELSE 0 END)
    ) as trending_score,
    
    t0.TkSymbol as token0_symbol,
    t1.TkSymbol as token1_symbol,
    
    p.PoUpdatedAt
FROM Pools p
JOIN Tokens t0 ON p.PoToken0 = t0.TkKey
JOIN Tokens t1 ON p.PoToken1 = t1.TkKey
WHERE p.PoIsActive = TRUE
  AND p.PoVolume24h > 1000
  AND p.PoTvl > 10000
ORDER BY trending_score DESC;

-- ============================================================================
-- Pool performance view
-- ============================================================================
CREATE VIEW vw_pool_performance AS
SELECT 
    p.PoKey,
    p.PoName,
    p.PoTvl,
    p.PoVolume24h,
    p.PoApr,
    
    -- Performance indicators
    CASE 
        WHEN p.PoPriceChange24h > 10 THEN 'Strong Gain'
        WHEN p.PoPriceChange24h > 2 THEN 'Moderate Gain'
        WHEN p.PoPriceChange24h > -2 THEN 'Stable'
        WHEN p.PoPriceChange24h > -10 THEN 'Moderate Loss'
        ELSE 'Strong Loss'
    END as price_performance,
    
    CASE 
        WHEN p.PoVolumeChange24h > 50 THEN 'High Activity'
        WHEN p.PoVolumeChange24h > 10 THEN 'Increased Activity'
        WHEN p.PoVolumeChange24h > -10 THEN 'Normal Activity'
        WHEN p.PoVolumeChange24h > -50 THEN 'Decreased Activity'
        ELSE 'Low Activity'
    END as volume_performance,
    
    -- Risk assessment
    CASE 
        WHEN p.PoRiskScore <= 2 THEN 'Low Risk'
        WHEN p.PoRiskScore <= 5 THEN 'Medium Risk'
        WHEN p.PoRiskScore <= 8 THEN 'High Risk'
        ELSE 'Very High Risk'
    END as risk_category,
    
    -- Quality assessment
    CASE 
        WHEN p.PoQualityScore >= 8 THEN 'Excellent'
        WHEN p.PoQualityScore >= 6 THEN 'Good'
        WHEN p.PoQualityScore >= 4 THEN 'Average'
        WHEN p.PoQualityScore >= 2 THEN 'Poor'
        ELSE 'Very Poor'
    END as quality_category,
    
    p.PoUpdatedAt
FROM Pools p
WHERE p.PoIsActive = TRUE
  AND p.PoTvl > 1000;

-- ============================================================================
-- User portfolio view
-- ============================================================================
CREATE VIEW vw_user_portfolio AS
SELECT 
    up.UpUserAddress,
    COUNT(*) as total_positions,
    SUM(up.UpLiquidityUsd) as total_liquidity_usd,
    SUM(up.UpFeesUsd) as total_fees_earned,
    SUM(up.UpImpermanentLoss) as total_impermanent_loss,
    AVG(p.PoApr) as avg_apr,
    
    -- Most valuable position
    MAX(up.UpLiquidityUsd) as largest_position_usd,
    
    -- Active positions
    COUNT(CASE WHEN up.UpIsActive = TRUE THEN 1 END) as active_positions,
    
    -- Performance
    SUM(up.UpFeesUsd) - SUM(ABS(up.UpImpermanentLoss)) as net_pnl_usd
    
FROM UserPositions up
JOIN Pools p ON up.UpPoKey = p.PoKey
WHERE up.UpIsActive = TRUE
GROUP BY up.UpUserAddress
HAVING total_liquidity_usd > 0
ORDER BY total_liquidity_usd DESC;

-- ============================================================================
-- System health view
-- ============================================================================
CREATE VIEW vw_system_health AS
SELECT 
    -- Overall statistics
    (SELECT COUNT(*) FROM Tokens WHERE TkIsActive = TRUE) as active_tokens,
    (SELECT COUNT(*) FROM Pools WHERE PoIsActive = TRUE) as active_pools,
    (SELECT COUNT(*) FROM Tokens WHERE TkLcwSyncStatus = 'success' AND TkLcwLastSync >= DATE_SUB(NOW(), INTERVAL 2 HOUR)) as tokens_synced_recently,
    (SELECT COUNT(*) FROM Tokens WHERE TkLcwSyncStatus = 'failed') as tokens_sync_failed,
    
    -- Error statistics
    (SELECT COUNT(*) FROM ErrorLog WHERE ElIsResolved = FALSE) as unresolved_errors,
    (SELECT COUNT(*) FROM ErrorLog WHERE ElLastOccurredAt >= DATE_SUB(NOW(), INTERVAL 1 HOUR)) as errors_last_hour,
    
    -- Performance metrics
    (SELECT AVG(PmExecutionTimeMs) FROM PerformanceMetrics WHERE PmTimestamp >= DATE_SUB(NOW(), INTERVAL 1 HOUR)) as avg_execution_time_ms,
    (SELECT AVG(PmCacheHitRate) FROM PerformanceMetrics WHERE PmTimestamp >= DATE_SUB(NOW(), INTERVAL 1 HOUR) AND PmCacheHitRate IS NOT NULL) as avg_cache_hit_rate,
    
    -- LCW Sync health
    ROUND(
        (SELECT COUNT(*) FROM Tokens WHERE TkLcwSyncStatus = 'success' AND TkIsActive = TRUE) * 100.0 /
        NULLIF((SELECT COUNT(*) FROM Tokens WHERE TkIsActive = TRUE), 0),
        2
    ) as lcw_sync_success_rate,
    
    NOW() as health_check_timestamp;

-- ============================================================================
-- Error summary view
-- ============================================================================
CREATE VIEW vw_error_summary AS
SELECT 
    ElErrorType,
    ElSeverity,
    COUNT(*) as error_count,
    COUNT(CASE WHEN ElIsResolved = FALSE THEN 1 END) as unresolved_count,
    MAX(ElLastOccurredAt) as last_occurrence,
    AVG(ElOccurrenceCount) as avg_occurrence_count,
    
    -- Most common error messages
    (SELECT ElMessage 
     FROM ErrorLog el2 
     WHERE el2.ElErrorType = el.ElErrorType 
     GROUP BY ElMessage 
     ORDER BY COUNT(*) DESC 
     LIMIT 1) as most_common_message
     
FROM ErrorLog el
WHERE ElLastOccurredAt >= DATE_SUB(NOW(), INTERVAL 24 HOUR)
GROUP BY ElErrorType, ElSeverity
ORDER BY unresolved_count DESC, error_count DESC;

-- ============================================================================
-- Enhanced metrics summary view
-- ============================================================================
CREATE VIEW vw_enhanced_metrics_summary AS
SELECT 
    DATE(pm.PmTimestamp) as metric_date,
    pm.PmOperation,
    COUNT(*) as execution_count,
    AVG(pm.PmExecutionTimeMs) as avg_execution_time,
    MIN(pm.PmExecutionTimeMs) as min_execution_time,
    MAX(pm.PmExecutionTimeMs) as max_execution_time,
    AVG(pm.PmSuccessRate) as avg_success_rate,
    AVG(pm.PmCacheHitRate) as avg_cache_hit_rate,
    SUM(pm.PmRowsProcessed) as total_rows_processed,
    SUM(pm.PmErrorCount) as total_errors
FROM PerformanceMetrics pm
WHERE pm.PmTimestamp >= DATE_SUB(NOW(), INTERVAL 7 DAY)
GROUP BY DATE(pm.PmTimestamp), pm.PmOperation
ORDER BY metric_date DESC, avg_execution_time DESC;

-- ============================================================================
-- Token overview view
-- ============================================================================
CREATE VIEW vw_token_overview AS
SELECT 
    t.TkKey,
    t.TkSymbol,
    t.TkName,
    t.TkPriceUsd,
    t.TkMarketCap,
    t.TkVolume24h,
    t.TkPriceChange24h,
    t.TkLiquidity,
    
    IFNULL(tp.TkPoolCount, 0) AS TkPoolCount,

    t.TkIsVerified,
    t.TkLcwRank,
    t.TkLcwDeltaDay,
    t.TkLcwSyncStatus,
	t.TkIsActive,
	t.TkAddress, 
    t.TkChainId,

    -- Risk indicators
    CASE 
        WHEN t.TkRiskScore <= 2 THEN 'Low Risk'
        WHEN t.TkRiskScore <= 5 THEN 'Medium Risk'
        WHEN t.TkRiskScore <= 8 THEN 'High Risk'
        ELSE 'Very High Risk'
    END as risk_category,
    
    -- Performance indicators
    CASE 
        WHEN t.TkPriceChange24h > 20 THEN 'Pumping'
        WHEN t.TkPriceChange24h > 5 THEN 'Rising'
        WHEN t.TkPriceChange24h > -5 THEN 'Stable'
        WHEN t.TkPriceChange24h > -20 THEN 'Declining'
        ELSE 'Dumping'
    END as price_trend,
    
    fn_format_number(t.TkMarketCap) as formatted_market_cap,
    fn_format_number(t.TkVolume24h) as formatted_volume_24h,
	
	t.TkCreatedAt,
    t.TkUpdatedAt
FROM Tokens t
LEFT JOIN (
    SELECT TkKey, COUNT(*) AS TkPoolCount
    FROM (
        SELECT PoToken0 AS TkKey FROM Pools
        UNION ALL
        SELECT PoToken1 AS TkKey FROM Pools
    ) AS token_pools
    GROUP BY TkKey
) AS tp ON tp.TkKey = t.TkKey
WHERE t.TkIsActive = TRUE
ORDER BY t.TkMarketCap DESC;


-- ============================================================================
-- Pool overview view
-- ============================================================================
CREATE VIEW vw_pool_overview AS
SELECT
    p.PoKey,
    p.PoName,
    p.PoSlug,
    p.PoChainId,
    p.PoPoolAddressClean AS PoPoolAddress,

    -- Token information
    t0.TkSymbol AS Token0Symbol,
    t0.TkName AS Token0Name,
    t0.TkLogoUrl AS Token0Logo,
    t1.TkSymbol AS Token1Symbol,
    t1.TkName AS Token1Name,
    t1.TkLogoUrl AS Token1Logo,

    -- Pool metrics
    p.PoTvl,
    fn_format_number(p.PoTvl) AS TvlFormatted,
    p.PoTvlChange24h,
    p.PoVolume24h,
    fn_format_number(p.PoVolume24h) AS VolumeFormatted,
    p.PoVolumeChange24h,
    p.PoApr,
    p.PoApy,
    p.PoFees24h,

    -- Price information
    p.PoPriceUsdToken0,
    p.PoPriceUsdToken1,
    p.PoPriceChange24h,

    -- Activity metrics
    p.PoTxCount24h,
    p.PoUniqueDepositors,

    -- Pool configuration
    p.PoPoolType,
    p.PoFeeTier,

    -- Status flags
    p.PoIsActive,
    p.PoIsFeatured,
    p.PoIsHot,
    p.PoIsFarmingEnabled,
    p.PoRiskScore,
    p.PoQualityScore,

    -- Timestamps
    p.PoCreatedAt,
    p.PoUpdatedAt,
    p.PoLastActivityAt

FROM Pools p
JOIN Tokens t0 ON p.PoToken0 = t0.TkKey
JOIN Tokens t1 ON p.PoToken1 = t1.TkKey
WHERE p.PoIsActive = TRUE
  AND t0.TkIsActive = TRUE
  AND t1.TkIsActive = TRUE;

-- ============================================================================
-- Platform overview view
-- ============================================================================
CREATE VIEW vw_platform_overview AS
SELECT
    COUNT(DISTINCT p.PoKey) AS TotalPools,
    COUNT(DISTINCT CASE WHEN p.PoIsActive THEN p.PoKey END) AS ActivePools,
    COUNT(DISTINCT CASE WHEN p.PoPoolAddressClean != '' THEN p.PoKey END) AS ValidAddressPools,

    0 AS TotalTokens,
    0 AS ValidAddressTokens,

    COALESCE(SUM(p.PoTvl), 0) AS TotalTvl,
    fn_format_number(COALESCE(SUM(p.PoTvl), 0)) AS TotalTvlFormatted,
    COALESCE(SUM(p.PoVolume24h), 0) AS TotalVolume24h,
    fn_format_number(COALESCE(SUM(p.PoVolume24h), 0)) AS TotalVolumeFormatted,
    COALESCE(SUM(p.PoFees24h), 0) AS TotalFees24h,
    COALESCE(AVG(p.PoApr), 0) AS AvgApr,

    0 AS UniqueUsers24h,

    (
        SELECT COUNT(*)
        FROM ErrorLog
        WHERE ElLastOccurredAt > DATE_SUB(NOW(), INTERVAL 24 HOUR)
          AND ElSeverity IN ('high', 'critical')
    ) AS CriticalErrors24h,

    (
        SELECT AVG(PmSuccessRate)
        FROM PerformanceMetrics
        WHERE PmTimestamp > DATE_SUB(NOW(), INTERVAL 1 HOUR)
    ) AS SystemSuccessRate,

    (
        SELECT JSON_ARRAYAGG(
            JSON_OBJECT(
                'pool_name', po.PoName,
                'pool_address', po.PoPoolAddressClean,
                'tvl', po.PoTvl,
                'change_24h', po.PoTvlChange24h
            )
        )
        FROM Pools po
        WHERE po.PoIsActive = TRUE
          AND po.PoPoolAddressClean != ''
        ORDER BY po.PoTvl DESC
        LIMIT 5
    ) AS TopPools
FROM Pools p;

-- =====================================================================================
-- Processing Queue View
-- =====================================================================================
CREATE VIEW vw_ProcessingQueue AS
SELECT
    w.WpsAddress,
    w.WpsWalletType,
    w.WpsName,
    w.WpsSymbol,
    w.WpsStatus,
    w.WpsLastProcessedBlock,
    w.WpsTotalLogs,
    w.WpsRetryCount,
    w.WpsLastUpdated,
    w.WpsBlocksProcessed,
    w.WpsProcessingRate,
    w.WpsConsecutiveErrors,
    w.WpsPriority,

    -- Enhanced priority calculation
    CASE
        WHEN w.WpsStatus = 'processing' THEN 1
        WHEN w.WpsStatus = 'partial' AND w.WpsConsecutiveErrors = 0 THEN 2
        WHEN w.WpsStatus = 'pending' AND w.WpsPriority <= 2 THEN 3
        WHEN w.WpsStatus = 'pending' THEN 4
        WHEN w.WpsStatus = 'failed' AND w.WpsRetryCount < 3 AND w.WpsConsecutiveErrors <= 2 THEN 5
        WHEN w.WpsStatus = 'paused' THEN 6
        ELSE 10
    END as calculated_priority,

    -- Performance metrics
    CASE
        WHEN w.WpsProcessingRate > 10 THEN 'fast'
        WHEN w.WpsProcessingRate > 5 THEN 'medium'
        WHEN w.WpsProcessingRate > 0 THEN 'slow'
        ELSE 'unknown'
    END as performance_category,

    -- Progress percentage
    CASE
        WHEN w.WpsEndBlock IS NOT NULL AND w.WpsEndBlock > w.WpsStartBlock THEN
            ROUND(((w.WpsLastProcessedBlock - w.WpsStartBlock) / (w.WpsEndBlock - w.WpsStartBlock)) * 100, 2)
        ELSE NULL
    END as progress_percentage,

    -- Health score based on errors and performance
    CASE
        WHEN w.WpsConsecutiveErrors = 0 AND w.WpsProcessingRate > 5 THEN 'excellent'
        WHEN w.WpsConsecutiveErrors <= 1 AND w.WpsProcessingRate > 1 THEN 'good'
        WHEN w.WpsConsecutiveErrors <= 3 AND w.WpsProcessingRate > 0 THEN 'fair'
        ELSE 'poor'
    END as health_score
FROM WalletProcessingState w
WHERE w.WpsStatus IN ('pending', 'processing', 'partial', 'failed', 'paused')
  AND (w.WpsRetryCount < 3 OR w.WpsStatus != 'failed')
  AND w.WpsConsecutiveErrors < 5
ORDER BY calculated_priority, w.WpsPriority, w.WpsLastUpdated ASC;


-- =====================================================================================
-- Processing Dashboard View
-- =====================================================================================
CREATE VIEW vw_ProcessingDashboard AS
SELECT
    COUNT(*) as total_wallets,
    SUM(CASE WHEN WpsStatus = 'completed' THEN 1 ELSE 0 END) as completed_wallets,
    SUM(CASE WHEN WpsStatus = 'processing' THEN 1 ELSE 0 END) as processing_wallets,
    SUM(CASE WHEN WpsStatus = 'pending' THEN 1 ELSE 0 END) as pending_wallets,
    SUM(CASE WHEN WpsStatus = 'failed' THEN 1 ELSE 0 END) as failed_wallets,
    SUM(CASE WHEN WpsStatus = 'paused' THEN 1 ELSE 0 END) as paused_wallets,
    SUM(WpsTotalLogs) as total_logs_processed,
    SUM(WpsBlocksProcessed) as total_blocks_processed,
    SUM(WpsApiCallCount) as total_api_calls,
    AVG(WpsProcessingRate) as avg_processing_rate,
    MAX(WpsProcessingRate) as max_processing_rate,
    MIN(WpsProcessingStarted) as earliest_start_time,
    MAX(WpsProcessingCompleted) as latest_completion_time,
    COUNT(CASE WHEN WpsConsecutiveErrors > 0 THEN 1 END) as wallets_with_errors,
    AVG(CASE WHEN WpsStatus = 'completed' AND WpsProcessingStarted IS NOT NULL AND WpsProcessingCompleted IS NOT NULL
             THEN TIMESTAMPDIFF(SECOND, WpsProcessingStarted, WpsProcessingCompleted) END) as avg_completion_time_seconds,
    -- Health metrics
    COUNT(CASE WHEN WpsConsecutiveErrors = 0 AND WpsProcessingRate > 5 THEN 1 END) as excellent_health_count,
    COUNT(CASE WHEN WpsConsecutiveErrors <= 1 AND WpsProcessingRate > 1 THEN 1 END) as good_health_count,
    COUNT(CASE WHEN WpsConsecutiveErrors > 3 OR WpsProcessingRate = 0 THEN 1 END) as poor_health_count
FROM WalletProcessingState;




-- FILE: ./data/90-InsertInitialConfig.sql --

USE DexSwapx;

-- ============================================================================
-- CHAIN CONFIGURATIONS
-- ============================================================================
INSERT INTO ChainConfig (CcChainId, CcChainName, CcRpcUrl, CcNativeCurrency, CcDexScreenerSlug, CcIsActive) VALUES
(146, 'Sonic', 'https://rpc.sonic.fantom.network/', 'S', 'sonic', TRUE);

-- ============================================================================
-- DATA SOURCES
-- ============================================================================
INSERT INTO DataSources (DsSourceName, DsSourceUrl, DsChainId, DsIsActive, DsFetchIntervalMinutes) VALUES
('DexScreener API', 'https://api.dexscreener.com/latest', NULL, TRUE, 5),
('Live Coin Watch', 'https://api.livecoinwatch.com', NULL, TRUE, 60),
('Sonic Network RPC', 'https://rpc.sonic.fantom.network/', 146, TRUE, 1);


-- ============================================================================
-- INIT TOKENS
-- ============================================================================
INSERT INTO Tokens (TkAddress, TkName, TkSymbol, TkChainId) VALUES 
('0xA04BC7140c26fc9BB1F36B1A604C7A5a88fb0E70', 'SwapX', 'SWPx', 146),
('0x039e2fB66102314Ce7b64Ce5Ce3E5183bc94aD38', 'Wrapped Sonic', 'wS', 146),
('0x05F0c7Ca7B90e3786603108D42cA8DFd28d72075', 'GEMSx Token', 'GEMSx', 146),
('0x29219dd400f2Bf60E5a23d13Be72B486D4038894', 'USD Coin', 'USDC', 146),
('0x6047828dc181963ba44974801FF68e538dA5eaF9', 'Tether USD', 'USDT', 146),
('0xd3DCe716f3eF535C5Ff8d041c1A41C3bd89b97aE', 'Sonic USD', 'scUSD', 146),
('0x3bcE5CB273F0F148010BbEa2470e7b5df84C7812', 'Sonic ETH', 'scETH', 146),
('0xE5DA20F15420aD15DE0fa650600aFc998bbE3955', 'Staked Sonic', 'stS', 146),
('0x50c42dEAcD8Fc9773493ED674b675bE577f2634b', 'Wrapped Ether', 'WETH', 146),
('0x6202B9f02E30E5e1c62Cc01E4305450E5d83b926', 'xUSD Token', 'xUSD', 146),
('0x16af6b1315471Dc306D47e9CcEfEd6e5996285B6', 'xETH Token', 'xETH', 146),
('0xB88fF15ae5f82c791e637b27337909BcF8065270', 'xBTC Token', 'xBTC', 146),
('0x4D85bA8c3918359c78Ed09581E5bc7578ba932ba', 'Staked scUSD', 'stkscUSD', 146),
('0x9fb76f7ce5FCeAA2C42887ff441D46095E494206', 'Wrapped Staked scUSD', 'wstkscUSD', 146),
('0x871A101Dcf22fE4fE37be7B654098c801CBA1c88', 'Beets Sonic', 'beS', 146),
('0x578Ee1ca3a8E1b54554Da1Bf7C583506C4CD11c6', 'Aave Sonic USDC', 'aSonUSDC', 146),
('0xb1e25689D55734FD3ffFc939c4C3Eb52DFf8A794', 'Opera Sonic', 'OS', 146),
('0x6C5E14A212c1C3e4Baf6f871ac9B1a969918c131', 'Aave Sonic wS', 'aSonwS', 146),
('0xf26Ff70573ddc8a90Bd7865AF8d7d70B8Ff019bC', 'Eggs Token', 'EGGS', 146),
('0x5Bff88cA1442c2496f7E475E9e7786383Bc070c0', 'Staked Frax USD', 'sfrxUSD', 146),
('0x3Ec3849C33291a9eF4c5dB86De593EB4A37fDe45', 'Staked Frax ETH', 'sfrxETH', 146),
('0xf1eF7d2D4C0c881cd634481e0586ed5d2871A74B', 'Pendle', 'PENDLE', 146),
('0x4772D2e014F9fC3a820C444e3313968e9a5C8121', 'Yield USD', 'yUSD', 146),
('0xE5Fb2Ed6832deF99ddE57C0b9d9A56537C89121D', 'MetaStreet USD', 'msUSD', 146),
('0x6c9B3A74ae4779da5Ca999371eE8950e8DB3407f', 'Fly Token', 'FLY', 146),
('0x261DFA2528dfa19011F10B168c856E02baaF0eb6', 'Fox Token', 'FOX', 146),
('0xEdF8b632b537d5993Adb5e2E15882CD791c284cB', 'Fantom Bomb', 'fBOMB', 146),
('0xBC0d0650412EF353D672c0Bbd12eFFF90591B251', 'Fantom Sonic', 'FS', 146),
('0xAaAaaAAac311D0572Bffb4772fe985A750E88805', 'Wrapped Meta USD', 'wmetaUSD', 146),
('0xbbbbbbBBbd0aE69510cE374A86749f8276647B19', 'Wrapped Meta Sonic', 'wmetaS', 146),
('0xCb119265AA1195ea363D7A243aD56c73EA42Eb59', 'Sonic USD', 'sonicUSD', 146),
('0x0555E30da8f98308EdB960aa94C0Db47230d2B9c', 'Wrapped Bitcoin', 'WBTC', 146),
('0xBb30e76d9Bb2CC9631F7fC5Eb8e87B5Aff32bFbd', 'Sonic BTC', 'scBTC', 146),
('0x94B999e05D1361A802aD6690c1b1aE3426A4e1a6', 'Fantom Six', 'fSIX', 146),
('0xF97d438BC03aD0F75B83ce5714c9619880B305bc', 'Fiery Token', 'FIERY', 146),
('0xab478cb1c351253d5b76265826EB72b059432EE4', 'Knight Token', 'KNIGHT', 146),
('0x6706Adb93117C0a7235dCBe639E12ed13fa5752f', 'Shield Token', 'SHIELD', 146),
('0x81F44B5F09E3bb302FA22aabf967D8dE0aFA2a41', 'Good Game', 'GG', 146),
('0x61647882acF21792e577a963D320d51e2c8f6194', 'Origin Token', 'OGN', 146),
('0x31E2eed04a62b232DA964A097D8C171584e3C3Bd', 'Oil Token', 'OIL', 146),
('0x38628cb4cc74cbDFB6dDD877B17c1F60fCAE7C2C', 'Bol Token', 'BOL', 146),
('0x43eDD7f3831b08FE70B7555ddD373C8bF65a9050', 'Frax ETH', 'frxETH', 146),
('0x80Eede496655FB9047dd39d9f418d5483ED600df', 'Frax USD', 'frxuSd', 146),
('0x44E23B1F3f4511b3a7e81077Fd9F2858dF1B7579', 'MetaCLB', 'MCLB', 146),
('0xB3804bF38bD170ef65b4De8536d19a8e3600C0A9', 'Hedgehog', 'HOG', 146),
('0x0e899dA2aD0817ed850ce68f7f489688E4D42D9D', 'Golden Hedgehog', 'GHOG', 146),
('0x78a76316F66224CBaCA6e70acB24D5ee5b2Bd2c7', 'Stable Token', 'STBL', 146),
('0x39838b880BA948C49aaB7253f61Ce1e00C30c014', 'Fantom Multi', 'fMULTI', 146),
('0x64445f0aecC51E94aD52d8AC56b7190e764E561a', 'Wrapped Frax', 'WFRAX', 146),
('0x53f753E4B17F4075D6fa2c6909033d224b81e698', 'Silo Finance', 'Silo', 146),
('0x322e1d5384aa4ED66AeCa770B95686271de61dc3', 'Balancer USDC', 'bUSDC-20', 146),
('0x89F0462e56930CfEa4a481C1b9a0d26fA8BD94E6', 'Barren X', 'BRNx', 146),
('0x79bbF4508B1391af3A0F4B30bb5FC4aa9ab0E07C', 'Anonymous', 'Anon', 146),
('0x53a6aBb52B2F968fA80dF6A894e4f1b1020DA975', 'Delta USD', 'dUSD', 146),
('0x614914B028A7D1fD4Fab1E5a53a3E2dF000bcB0e', 'Delta Sonic', 'dS', 146),
('0x97a10beEbB25e0eBfA55Ca0A7d00E37AFe957DEa', 'STTX Token', 'STTX', 146),
('0x17Af1Df44444AB9091622e4Aa66dB5BB34E51aD5', 'THC Token', 'THC', 146),
('0x7A08Bf5304094CA4C7b4132Ef62b5EDc4a3478B7', 'Eco Token', 'ECO', 146),
('0x56192E94434c4fd3278b4Fa53039293fB00DE3DB', 'TYSG Token', 'TYSG', 146),
('0x486B6Fa0419b33a0c7A6e4698c231D7E2f2D5299', 'Moon Token', 'MOON', 146),
('0xD8794eeE1bC5A883d42c737E653a237adb6aCDcc', 'Shiba Token', 'SHIBA', 146),
('0x7F883dA3B0d77978075f7C9c03E1B9F461CA1B8d', 'Woof Token', 'WOOF', 146),
('0x50Bc6e1DfF8039A4b967c1BF507ba5eA13fa18B6', 'Sonic Dog', 'sDOG', 146),
('0x9fDbC3f8Abc05Fa8f3Ad3C17D2F806c1230c4564', 'Goggles Token', 'GOGLZ', 146),
('0x6fB9897896Fe5D05025Eb43306675727887D0B7c', 'Hedgy Token', 'HEDGY', 146),
('0xf6C0094570D974bC8E09ADfA45190c8aF68521c1', 'Bound Token', 'BOUND', 146);


-- =====================================================================================
-- WALLET PROCESSING STATE DATA FROM CSV (94 records)
-- =====================================================================================
INSERT INTO WalletProcessingState (WpsAddress,WpsName,WpsWalletType,WpsSymbol,WpsStatus,WpsLastProcessedBlock,WpsTotalLogs,WpsStartBlock,WpsRetryCount,WpsPriority) VALUES
('0xa04bc7140c26fc9bb1f36b1a604c7a5a88fb0e70', 'Token SWPx', 'token', 'SWPx', 'pending', 0, 0, 1, 0, 50),
('0xAA30F0977620D4d46B3Bb3Cf0794Fe645d576CA3', 'Token veSWPx', 'token', 'veSWPx', 'pending', 0, 0, 1, 0, 50),
('0xc83f364827b9f0d7b27a9c48b2419e4a14e72f78', 'Token xNFT', 'token', 'xNFT', 'pending', 0, 0, 1, 0, 50),
('0x05f0c7ca7b90e3786603108d42ca8dfd28d72075', 'Token GEMSx', 'token', 'GEMSx', 'pending', 0, 0, 1, 0, 50),
('0xbeca246a76942502f61bfe88f60bbc87dafefe80', 'SwapX / Wrapped Sonic', 'pool', 'SwapX / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0x467865e7ce29e7ed8f362d51fd7141117b234b44', 'SwapX / USDC', 'pool', 'SwapX / USDC', 'pending', 0, 0, 1, 0, 100),
('0x9c2a7bb01951be15fe835886188fa13255ef9486', 'SwapX / Wrapped Ether on Sonic', 'pool', 'SwapX / Wrapped Ether on Sonic', 'pending', 0, 0, 1, 0, 100),
('0x3d67c89ffd3351bdcb6c763444924e61e6771275', 'SwapX / Wrapped BTC', 'pool', 'SwapX / Wrapped BTC', 'pending', 0, 0, 1, 0, 100),
('0x70faf7bbe6aa4efb1762a6cef321ee7db90582fa', 'SwapX / Beets Staked Sonic', 'pool', 'SwapX / Beets Staked Sonic', 'pending', 0, 0, 1, 0, 100),
('0x9cb484fad38d953bc79e2a39bbc93655256f0b16', 'SwapX / Origin Sonic', 'pool', 'SwapX / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0xf5d31549b9a1e5b8228f49542684ee97b707840e', 'SwapX / Wrapped Sonic', 'pool', 'SwapX / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0x550c5ffe85c84fa1fd981f0aefa0473f349cebcb', 'SwapX / Wrapped Sonic', 'pool', 'SwapX / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0xcb30c203dfeea1ec0060085e1fa31f5a2024a9a3', 'BurnX / SwapX', 'pool', 'BurnX / SwapX', 'pending', 0, 0, 1, 0, 100),
('0x5c4b7d607aaf7b5cde9f09b5f03cf3b5c923aeea', 'Wrapped Sonic / USDC', 'pool', 'Wrapped Sonic / USDC', 'pending', 0, 0, 1, 0, 100),
('0xedfa946815c5cdb14bf894aed1542d3049a7be0c', 'SwapX GEMS / Origin Sonic', 'pool', 'SwapX GEMS / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0x5ddbef774488cc68266d5f15bfb08eaa7cd513f9', 'Beets Staked Sonic / USDC', 'pool', 'Beets Staked Sonic / USDC', 'pending', 0, 0, 1, 0, 100),
('0xbcdbed4ac295de3ea173469fdb9cf5fd17ecf214', 'Search for Animera / USDC', 'pool', 'Search for Animera / USDC', 'pending', 0, 0, 1, 0, 100),
('0x84ea9fafd41abaec5a53248f79fa05ada0058a96', 'Origin Sonic / USDC', 'pool', 'Origin Sonic / USDC', 'pending', 0, 0, 1, 0, 100),
('0x3ccee9fd8258e47e16f5274ee539e8bff3d92c38', 'Wrapped BTC / USDC', 'pool', 'Wrapped BTC / USDC', 'pending', 0, 0, 1, 0, 100),
('0x840f694c04f13cacb292fc5278ada34eb94a9671', 'Brunch USD / USDC', 'pool', 'Brunch USD / USDC', 'pending', 0, 0, 1, 0, 100),
('0x0d13400cc7c46d77a43957fe614ba58c827dfde6', 'Tether USD / USDC', 'pool', 'Tether USD / USDC', 'pending', 0, 0, 1, 0, 100),
('0xdd35c88b1754879ef86bbf3a24f81fcca5eb6b5d', 'Sonic USD / USDC', 'pool', 'Sonic USD / USDC', 'pending', 0, 0, 1, 0, 100),
('0xbb8ae5b889243561ac9261f22f592b72250afd1f', 'Sonic USD / USDC', 'pool', 'Sonic USD / USDC', 'pending', 0, 0, 1, 0, 100),
('0x370428430503b3b5970ccaf530cbc71d02c3b61a', 'Sonic USD / Origin Sonic', 'pool', 'Sonic USD / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0x512aa29adde642ad6ca71b8f8214113c0bf8bcbe', 'Sonic USD / Staked Stream USD', 'pool', 'Sonic USD / Staked Stream USD', 'pending', 0, 0, 1, 0, 100),
('0xfc64bd7c84f7dc1387d6e752679a533f22f6f1db', 'Sonic ETH / Wrapped Sonic', 'pool', 'Sonic ETH / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0x77bf14037d3f72c65cbaea92fa3f09f2f8978cbe', 'Frax Ether / Sonic ETH', 'pool', 'Frax Ether / Sonic ETH', 'pending', 0, 0, 1, 0, 100),
('0xd760791b29e7894fb827a94ca433254bb5afb653', 'Beets Staked Sonic / Wrapped Sonic', 'pool', 'Beets Staked Sonic / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0xec4ee7d6988ab06f7a8daaf8c5fdffde6321be68', 'Wrapped Ether on Sonic / USDC', 'pool', 'Wrapped Ether on Sonic / USDC', 'pending', 0, 0, 1, 0, 100),
('0xf58fc088c33ad46113940173cb0da3dd08c4aa88', 'Wrapped Ether on Sonic / Wrapped Sonic', 'pool', 'Wrapped Ether on Sonic / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0xda2fddeb3d654e1f32e2664d8d95c9329e34e5c8', 'Wrapped Ether on Sonic / Sonic ETH', 'pool', 'Wrapped Ether on Sonic / Sonic ETH', 'pending', 0, 0, 1, 0, 100),
('0xa3eb618dd4789f2086deef81c0e2fcb4c2d9b3ba', 'Staked Stream USD / USDC', 'pool', 'Staked Stream USD / USDC', 'pending', 0, 0, 1, 0, 100),
('0xb2532a1ea9486544f1e3720b6aa1651e395609b2', 'Aave Sonic USDC / Staked Stream USD', 'pool', 'Aave Sonic USDC / Staked Stream USD', 'pending', 0, 0, 1, 0, 100),
('0x8c51ddb04f4a6caa42992f43618c4d08bf44b6bf', 'Staked Sonic USD / Sonic USD', 'pool', 'Staked Sonic USD / Sonic USD', 'pending', 0, 0, 1, 0, 100),
('0x151283befa4301619b1ec2bdaa23a2e49b41d8e7', 'Wrapped stkscUSD / Aave Sonic USDC', 'pool', 'Wrapped stkscUSD / Aave Sonic USDC', 'pending', 0, 0, 1, 0, 100),
('0x85279f76f6ce5bb26f721931ba4e3188cd28ad51', 'Silo Finance Borrowable USDC Deposit, SiloId: 20 / Wrapped stkscUSD', 'pool', 'Silo Finance Borrowable USDC Deposit, SiloId: 20 / Wrapped stkscUSD', 'pending', 0, 0, 1, 0, 100),
('0xed08f5cad599e7f523d6b3fd598005b43aa003bb', 'Wrapped stkscUSD / Sonic USD', 'pool', 'Wrapped stkscUSD / Sonic USD', 'pending', 0, 0, 1, 0, 100),
('0x7dcd97092acac4a4e0a47fe26a81435fac23cc5d', 'Staked msUSD / Wrapped stkscUSD', 'pool', 'Staked msUSD / Wrapped stkscUSD', 'pending', 0, 0, 1, 0, 100),
('0x97fe831cc56da84321f404a300e2be81b5bd668a', 'Beefy Sonic / Origin Sonic', 'pool', 'Beefy Sonic / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0x71c59c8a34dd5fae33cf82cebed359f195b3978a', 'Beefy Sonic / USDC', 'pool', 'Beefy Sonic / USDC', 'pending', 0, 0, 1, 0, 100),
('0x18155a5d818f2537dd4205f9e5e8ce6b012cb1cc', 'Aave Sonic USDC / USDC', 'pool', 'Aave Sonic USDC / USDC', 'pending', 0, 0, 1, 0, 100),
('0xa76beaf111bad5dd866fa4835d66b9aa2eb1fdec', 'Origin Sonic / Wrapped Sonic', 'pool', 'Origin Sonic / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0xcfe67b6c7b65c8d038e666b3241a161888b7f2b0', 'Origin Sonic / Wrapped Sonic', 'pool', 'Origin Sonic / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0x798b291c430e58a3a9c62cfac2838297ed60bc25', 'Origin Sonic / Beets Staked Sonic', 'pool', 'Origin Sonic / Beets Staked Sonic', 'pending', 0, 0, 1, 0, 100),
('0x39eb1bc6657048f7132dd97ab3cedaafd2bd1236', 'OriginToken / Origin Sonic', 'pool', 'OriginToken / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0xd1cb1622a50506f0fddf329cb857a0935c7fbbf9', 'GHOG / Origin Sonic', 'pool', 'GHOG / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0x414bd8652882d0f127691e151c589b4518d949bf', 'GOGGLES / Origin Sonic', 'pool', 'GOGGLES / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0xc3a185226d594b56d3e5cf52308d07fe972ca769', 'FIERY / Origin Sonic', 'pool', 'FIERY / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0x25163aff28810de41df601e7f1519000550386fd', 'Rezerve.money / Origin Sonic', 'pool', 'Rezerve.money / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0x784dd93f3c42dcbf88d45e6ad6d3cc20da169a60', 'HOG / Origin Sonic', 'pool', 'HOG / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0x9255f31ef9b35d085ced6fe29f9e077eb1f513c6', 'Staked Frax USD / Origin Sonic', 'pool', 'Staked Frax USD / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0x5a48c7f8e9d21f10ccda9aa9ccd65698899808bc', 'Pendle / Origin Sonic', 'pool', 'Pendle / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0x6feae13b486a225fb2247ccfda40bf8f1dd9d4b1', 'Eggs / Origin Sonic', 'pool', 'Eggs / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0x2ab09e10f75965ccc369c8b86071f351141dc0a1', 'Silo Governance Token / Origin Sonic', 'pool', 'Silo Governance Token / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0x0666b11a59f02781854e778687ce312d6b306ce4', 'BLACKHOLE / Origin Sonic', 'pool', 'BLACKHOLE / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0x10182785566793b2d0c340be7c0954aadc98a874', 'FantomSonicInu / Origin Sonic', 'pool', 'FantomSonicInu / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0xebeec250676833b96505d8e2967215e91c74e477', 'Eggs / Fantom Bomb', 'pool', 'Eggs / Fantom Bomb', 'pending', 0, 0, 1, 0, 100),
('0x7d709a567ba2fdbbb92e94e5fe74b9cbbc590835', 'Staked Frax USD / Frax USD', 'pool', 'Staked Frax USD / Frax USD', 'pending', 0, 0, 1, 0, 100),
('0x07de4ec5fcbc5f0b60f700155c13417d69b548fe', 'Staked Frax USD / USDC', 'pool', 'Staked Frax USD / USDC', 'pending', 0, 0, 1, 0, 100),
('0x8818ad7294962263e7d5fede2fa2e9cfe231ed0d', 'dTRINITY USD / Staked Frax USD', 'pool', 'dTRINITY USD / Staked Frax USD', 'pending', 0, 0, 1, 0, 100),
('0x586c118d62664c5d253272357359a14349219eba', 'Staked Frax Ether / Frax Ether', 'pool', 'Staked Frax Ether / Frax Ether', 'pending', 0, 0, 1, 0, 100),
('0x299490f77551b6b4a16910014b874776fe72dca9', 'Main Street USD / USDC', 'pool', 'Main Street USD / USDC', 'pending', 0, 0, 1, 0, 100),
('0xa346185ed9f61c8067cec9ffeb9d1e1f40268b48', 'Main Street USD / Sonic USD', 'pool', 'Main Street USD / Sonic USD', 'pending', 0, 0, 1, 0, 100),
('0x58663acb260eaa3c2c9813609fcd873db63aca23', 'fly.trade / Beets Staked Sonic', 'pool', 'fly.trade / Beets Staked Sonic', 'pending', 0, 0, 1, 0, 100),
('0x67ca49bb3dc6aaa6617847c105e4934ea187559e', 'Foxify / Wrapped Ether on Sonic', 'pool', 'Foxify / Wrapped Ether on Sonic', 'pending', 0, 0, 1, 0, 100),
('0x8f4de95be00e90e82cf387292ec4263ee4a5d5c9', 'Foxify / USDC', 'pool', 'Foxify / USDC', 'pending', 0, 0, 1, 0, 100),
('0xe47f6e1951cf3abf8f5f4e366054597cc3b8cdf3', 'Fantom Bomb / USDC', 'pool', 'Fantom Bomb / USDC', 'pending', 0, 0, 1, 0, 100),
('0x88d6723d94178804cad66a158e46103f11f25a52', 'Fantom Bomb / Wrapped Sonic', 'pool', 'Fantom Bomb / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0x8452998d652758e344c4aaaa6b50f6430c98d473', 'Wrapped BTC / Wrapped Ether on Sonic', 'pool', 'Wrapped BTC / Wrapped Ether on Sonic', 'pending', 0, 0, 1, 0, 100),
('0xcd531dafd592be3ca9bef79cdb4c0df8a5104b81', 'Sonic BTC / Wrapped Sonic', 'pool', 'Sonic BTC / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0xb96f401f789271bc14ade2229e6189084805c50c', 'Sonic BTC / Wrapped BTC', 'pool', 'Sonic BTC / Wrapped BTC', 'pending', 0, 0, 1, 0, 100),
('0x9d74f2ef561f4ac212424b9c2b8cf1ef026a4ac1', 'Sonic BTC / USDC', 'pool', 'Sonic BTC / USDC', 'pending', 0, 0, 1, 0, 100),
('0x25ae75fa999e00f5b02d01c94dd2b8070565f1e7', 'BLACKHOLE / Beets Staked Sonic', 'pool', 'BLACKHOLE / Beets Staked Sonic', 'pending', 0, 0, 1, 0, 100),
('0x7432d8e46d1e72f7af15247b36909e3eb6319931', 'BLACKHOLE / Wrapped Sonic', 'pool', 'BLACKHOLE / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0x3f74c162e4b2baeba31ac1698feb7c5db3affe4a', 'Frax Ether / Wrapped Frax', 'pool', 'Frax Ether / Wrapped Frax', 'pending', 0, 0, 1, 0, 100),
('0x63a66dd60b0f2812249802477ada8a890a030eca', 'Frax USD / Sonic USD', 'pool', 'Frax USD / Sonic USD', 'pending', 0, 0, 1, 0, 100),
('0xb13f3ba660489f447186518e393b9c96e27af5d5', 'Frax USD / Wrapped Sonic', 'pool', 'Frax USD / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0xe36fd664c99ed50e6c6321bccaf22fbcea1ab43d', 'HOG / USDC', 'pool', 'HOG / USDC', 'pending', 0, 0, 1, 0, 100),
('0x4d864c2cfb4c11a2cee4c2d5cbfa318c7b7e14f8', 'Stability / USDC', 'pool', 'Stability / USDC', 'pending', 0, 0, 1, 0, 100),
('0x1d64b681315839c83bf545b7a041f4e5111bee39', 'FUCKMULTI / Wrapped Sonic', 'pool', 'FUCKMULTI / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0xb73a4d63fa27eb0ded5305c5d4d1ce488edfe2a1', 'HeyAnon / Wrapped Sonic', 'pool', 'HeyAnon / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0x6f7c5f531024216cd8156d0b4e271e0c92a8a4e6', 'HeyAnon / USDC', 'pool', 'HeyAnon / USDC', 'pending', 0, 0, 1, 0, 100),
('0xef7c3a862f08491846443029d9f718672ccb026f', 'HeyAnon / Wrapped Sonic', 'pool', 'HeyAnon / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0xb1c1a961a6619289f035a5ea413f8dcc53433061', 'dTRINITY USD / dTRINITY S', 'pool', 'dTRINITY USD / dTRINITY S', 'pending', 0, 0, 1, 0, 100),
('0x0373eb61c0a7d225b62a9d1db571b39c4952f0f8', 'dTRINITY S / Beets Staked Sonic', 'pool', 'dTRINITY S / Beets Staked Sonic', 'pending', 0, 0, 1, 0, 100),
('0xd6bf90dafbaf0b9f069d4e11091bd619410618c3', 'dTRINITY S / Beets Staked Sonic', 'pool', 'dTRINITY S / Beets Staked Sonic', 'pending', 0, 0, 1, 0, 100),
('0x775e672e00a7845449e238d7de6df1ad578c2d0e', 'Tin Hat Cat / Wrapped Sonic', 'pool', 'Tin Hat Cat / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0x03281b6f11d943157a973cdb6b39b747501bdbba', 'SonicEco / Wrapped Sonic', 'pool', 'SonicEco / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0x24f5cd888057a721f1acd7cba1afa7a8384c3e12', 'ThankYouSonicGod / Wrapped Sonic', 'pool', 'ThankYouSonicGod / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0x8218825e5964e17d872adcefa4c72d73c0d44021', 'Moon Bay / Wrapped Sonic', 'pool', 'Moon Bay / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0x61974f520630b11e2af36e2c92cf0c0920dd487a', 'Muttski / Wrapped Sonic', 'pool', 'Muttski / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0xbf23e7fc58b7094d17fe52ef8bde979aa06b8916', 'sDOG / Wrapped Sonic', 'pool', 'sDOG / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0xe6aa7ca47ddb6203e71d4d1497959da51f87aa98', 'GOGGLES / Wrapped Sonic', 'pool', 'GOGGLES / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0x4e541a6184a60a4f68853f1b4a68c50867cc27da', 'Farm / GOGGLES', 'pool', 'Farm / GOGGLES', 'pending', 0, 0, 1, 0, 100),
('0x36e0c9ee4da91101b6509586b820190015e9114f', 'HEDGY the hedgehog / Wrapped Sonic', 'pool', 'HEDGY the hedgehog / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0xca9391b2fe9fa37595053e0125c442793b9c019a', 'HEDGY the hedgehog / Wrapped Sonic', 'pool', 'HEDGY the hedgehog / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100);

INSERT INTO EventHeuristics (EhTopic0, EhEventName, EhQueue, EhHasAddr, EhLikelyWallet, EhNote) VALUES
(UNHEX('ddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef'), 'Transfer', 10, 1, 1, 'ERC20/ERC721 Transfer event'),
(UNHEX('d78ad95fa46c994b6551d0da85fc275fe613ce37657fb8d5e3d130840159d822'), 'Swap', 10, 1, 1, 'Uniswap V2 Swap event'),
(UNHEX('4c209b5fc8ad50758f13e2e1088ba56a560dff690a1c6fef26394f4c03821c4f'), 'Mint', 10, 1, 1, 'Uniswap V2 Mint (LP add)'),
(UNHEX('dccd412f0b1252819cb1fd330b93224ca42612892bb3f4f789976e6d81936496'), 'Burn', 10, 1, 1, 'Uniswap V2 Burn (LP remove)'),
(UNHEX('e1fffcc4923d04b559f4d29a8bfc6cda04eb5b0d3c460751c2402c5c5cc9109c'), 'Deposit', 10, 1, 1, 'WETH Deposit (wrap ETH)'),
(UNHEX('7fcf532c15f0a6db0bd6d0e038bea71d30d808c7d98cb3bf7268a95bf5081b65'), 'Withdrawal', 10, 1, 1, 'WETH Withdrawal (unwrap to ETH)'),
(UNHEX('8c5be1e5ebec7d5bd14f71427d1e84f3dd0314c0f7b2291e5b200ac8c7c3b925'), 'Approval', 20, 1, 0, 'ERC20 Approval (often contracts)'),
(UNHEX('1c411e9a96e071241c2f21f7726b17ae89e3cab4c78be50e062b03a9fffbbad1'), 'Sync', 20, 0, 0, 'Uniswap V2 Sync (skip for wallets)'),
(UNHEX('0d3648bd0f6ba80134a33ba9275ac585d9d315f0ad8355cddefde31afa28d0e9'), 'PairCreated', 20, 1, 0, 'Uniswap V2 Factory pair creation'),
(UNHEX('c42079f94a6350d7e6235f29174924f928cc2ac818eb64fed8004e115fbcca67'), 'SwapV3', 10, 1, 1, 'Uniswap V3 Swap'),
(UNHEX('7a53080ba414158be7ec69b987b5fb7d07dee101fe85488f0853ae16239d0bde'), 'MintV3', 10, 1, 1, 'Uniswap V3 Mint (LP)'),
(UNHEX('0c396cd989a39f4459b5fa1aed6a9a8dcdbc45908acfd67e028cd568da98982c'), 'BurnV3', 10, 1, 1, 'Uniswap V3 Burn (LP)'),
(UNHEX('70935338e69775456a85ddef226c395fb668b63fa0115f5f20610b388e6ca9c0'), 'CollectV3', 10, 1, 1, 'Uniswap V3 Collect fees'),
(UNHEX('3067048beee31b25b2f1681f88dac838c8bba36af25bfb2b7cf7473a5847e35f'), 'IncreaseLiquidity', 20, 0, 0, 'Uniswap V3 NFT LP increase (need owner)'),
(UNHEX('26f6a048ee9138f2c0ce266f322cb99228e8d619ae2bff30c67f8dcf9d2377b4'), 'DecreaseLiquidity', 20, 0, 0, 'Uniswap V3 NFT LP decrease (need owner)'),
(UNHEX('40d0efd1a53d60ecbf40971b9daf7dc90178c3aadc7aab1765632738fa8b8f01'), 'CollectNFT', 10, 1, 1, 'Uniswap V3 NFT position collect')
ON DUPLICATE KEY UPDATE 
    EhEventName = VALUES(EhEventName),
    EhQueue = VALUES(EhQueue), 
    EhHasAddr = VALUES(EhHasAddr), 
    EhLikelyWallet = VALUES(EhLikelyWallet), 
    EhNote = VALUES(EhNote);


INSERT INTO FunctionHeuristics 
    (FhSelector, FhName, FhSignature, FhParamCount, FhHasRecipient, FhRecipientPos, FhIsRouterLike, FhLikelyWallet, FhNote, FhQueue)
VALUES
    -- Uniswap V2 Router
    (UNHEX('38ed1739'), 'swapExactTokensForTokens', 'swapExactTokensForTokens(uint256,uint256,address[],address,uint256)', 5, 1, '[3]', 1, 1, 'UniswapV2: Swap exact tokens', 20),
    (UNHEX('8803dbee'), 'swapTokensForExactTokens', 'swapTokensForExactTokens(uint256,uint256,address[],address,uint256)', 5, 1, '[3]', 1, 1, 'UniswapV2: Swap for exact tokens', 20),
    (UNHEX('e8e33700'), 'addLiquidity', 'addLiquidity(address,address,uint256,uint256,uint256,uint256,address,uint256)', 8, 1, '[6]', 1, 1, 'UniswapV2: Add liquidity', 20),
    (UNHEX('baa2abde'), 'removeLiquidity', 'removeLiquidity(address,address,uint256,uint256,uint256,address,uint256)', 7, 1, '[5]', 1, 1, 'UniswapV2: Remove liquidity', 20),

    -- Uniswap V3 Router (exact* families)
    (UNHEX('04e45aaf'), 'exactInputSingle', 'exactInputSingle((address,address,uint24,address,uint256,uint256,uint256,uint160))', 1, 1, '[3]', 1, 1, 'V3Router: exactInputSingle (recipient at tuple[3])', 20),
    (UNHEX('b858183f'), 'exactInput', 'exactInput((bytes,address,uint256,uint256))', 1, 1, '[1]', 1, 1, 'V3Router: exactInput (recipient)', 20),
    (UNHEX('f28c0498'), 'exactOutputSingle', 'exactOutputSingle((address,address,uint24,address,uint256,uint256,uint256,uint160))', 1, 1, '[3]', 1, 1, 'V3Router: exactOutputSingle', 20),
    (UNHEX('5023b4df'), 'exactOutput', 'exactOutput((bytes,address,uint256,uint256))', 1, 1, '[1]', 1, 1, 'V3Router: exactOutput', 20),

    -- NonfungiblePositionManager (V3 LP)
    (UNHEX('88316456'), 'mint', 'mint((address,address,uint24,int24,int24,uint256,uint256,uint256,uint256,address,uint256))', 1, 1, '[9]', 1, 1, 'V3 NFPM: mint position', 20),
    (UNHEX('0c49ccbe'), 'increaseLiquidity', 'increaseLiquidity((uint256,uint256,uint256,uint256,uint256,uint256))', 1, 0, NULL, 1, 0, 'V3 NFPM: increaseLiquidity', 20),
    (UNHEX('0b26089c'), 'decreaseLiquidity', 'decreaseLiquidity((uint256,uint128,uint256,uint256,uint256))', 1, 0, NULL, 1, 0, 'V3 NFPM: decreaseLiquidity', 20),
    (UNHEX('fc6f7865'), 'collect', 'collect((uint256,address,uint128,uint128))', 1, 1, '[1]', 1, 1, 'V3 NFPM: collect fees', 20),

    -- Common helper/multicall
    (UNHEX('5ae401dc'), 'multicall', 'multicall(bytes[])', 1, 0, NULL, 1, 0, 'Router facade: multicall', 20),

    -- ERC20 / approvals / permits
    (UNHEX('a9059cbb'), 'transfer', 'transfer(address,uint256)', 2, 1, '[0]', 0, 1, 'ERC20: transfer', 20),
    (UNHEX('23b872dd'), 'transferFrom', 'transferFrom(address,address,uint256)', 3, 1, '[1]', 0, 1, 'ERC20: transferFrom (recipient=to)', 20),
    (UNHEX('095ea7b3'), 'approve', 'approve(address,uint256)', 2, 1, '[0]', 0, 1, 'ERC20: approve (spender can be infra)', 20),
    (UNHEX('d505accf'), 'permit', 'permit(address,address,uint256,uint256,uint8,bytes32,bytes32)', 7, 1, '[1]', 0, 1, 'EIP-2612 permit (spender at idx 1)', 20)
ON DUPLICATE KEY UPDATE
    FhName = VALUES(FhName),
    FhSignature = VALUES(FhSignature),
    FhParamCount = VALUES(FhParamCount),
    FhHasRecipient = VALUES(FhHasRecipient),
    FhRecipientPos = VALUES(FhRecipientPos),
    FhIsRouterLike = VALUES(FhIsRouterLike),
    FhLikelyWallet = VALUES(FhLikelyWallet),
    FhNote = VALUES(FhNote);


INSERT INTO ProcessingGates (PgKeyID, PgKeyValue)
VALUES ('abi_ready','0')
ON DUPLICATE KEY UPDATE PgKeyValue=VALUES(PgKeyValue);


-- FILE: ./data/91-InsertAlertRules.sql --
-- ============================================================================
-- ALERT RULES INITIAL DATA
-- ============================================================================

USE DexSwapx;

-- ============================================================================
-- DEFAULT ALERT RULES
-- ============================================================================
INSERT INTO AlertRules (ArRuleName, ArDescription, ArRuleType, ArMetricName, ArThresholdValue, ArComparisonOperator, ArIsActive, ArActions) VALUES

-- TVL Alerts
('High TVL Alert', 'Alert when pool TVL exceeds $10M', 'threshold', 'PoTvl', 10000000, '>', TRUE, '{"email": true, "slack": false, "webhook": false}'),
('Very High TVL Alert', 'Alert when pool TVL exceeds $50M', 'threshold', 'PoTvl', 50000000, '>', TRUE, '{"email": true, "slack": true, "webhook": true}'),
('Low TVL Warning', 'Warning when pool TVL drops below $1000', 'threshold', 'PoTvl', 1000, '<', TRUE, '{"email": false, "slack": false, "webhook": false}'),

-- Price Movement Alerts
('Price Spike Alert', 'Alert when token price increases >50% in 1h', 'change_percentage', 'TkPriceUsd', 50, '>', TRUE, '{"email": true, "slack": true, "webhook": false}'),
('Major Price Drop', 'Alert when token price drops >30% in 1h', 'change_percentage', 'TkPriceUsd', -30, '<', TRUE, '{"email": true, "slack": true, "webhook": true}'),
('Extreme Price Movement', 'Alert for extreme price movements >100%', 'change_percentage', 'TkPriceUsd', 100, '>', TRUE, '{"email": true, "slack": true, "webhook": true}'),

-- Volume Alerts
('Volume Surge Alert', 'Alert when pool volume increases >200% in 24h', 'change_percentage', 'PoVolume24h', 200, '>', TRUE, '{"email": true, "slack": false, "webhook": false}'),
('High Volume Alert', 'Alert when daily volume exceeds $1M', 'threshold', 'PoVolume24h', 1000000, '>', TRUE, '{"email": false, "slack": true, "webhook": false}'),
('Volume Spike 5min', 'Alert for sudden 5-minute volume spikes', 'threshold', 'PoVolume5m', 100000, '>', TRUE, '{"email": false, "slack": true, "webhook": false}'),

-- APR/Yield Alerts
('High APR Alert', 'Alert when pool APR exceeds 100%', 'threshold', 'PoApr', 100, '>', TRUE, '{"email": true, "slack": false, "webhook": false}'),
('Extreme APR Alert', 'Alert when pool APR exceeds 500% (potential risk)', 'threshold', 'PoApr', 500, '>', TRUE, '{"email": true, "slack": true, "webhook": true}'),
('Suspicious APR', 'Alert for extremely high APR (>1000%)', 'threshold', 'PoApr', 1000, '>', TRUE, '{"email": true, "slack": true, "webhook": true}'),

-- Live Coin Watch Sync Alerts
('LCW Sync Failure', 'Alert when LCW sync fails for >10 tokens', 'threshold', 'lcw_sync_failures', 10, '>', TRUE, '{"email": true, "slack": true, "webhook": false}'),
('LCW Sync Delay', 'Alert when LCW sync is delayed >2 hours', 'threshold', 'lcw_sync_delay_hours', 2, '>', TRUE, '{"email": false, "slack": true, "webhook": false}'),
('LCW Data Stale', 'Alert when significant portion of LCW data is stale', 'threshold', 'lcw_stale_percentage', 30, '>', TRUE, '{"email": true, "slack": false, "webhook": false}'),

-- System Health Alerts
('System Error Rate', 'Alert when error rate exceeds 5%', 'threshold', 'error_rate_percent', 5, '>', TRUE, '{"email": true, "slack": true, "webhook": false}'),
('High Error Count', 'Alert when unresolved errors exceed 50', 'threshold', 'unresolved_errors', 50, '>', TRUE, '{"email": true, "slack": true, "webhook": true}'),
('Performance Degradation', 'Alert when average response time exceeds 5000ms', 'threshold', 'avg_response_time_ms', 5000, '>', TRUE, '{"email": true, "slack": false, "webhook": false}'),
('Low Cache Hit Rate', 'Alert when cache hit rate drops below 80%', 'threshold', 'cache_hit_rate', 80, '<', TRUE, '{"email": false, "slack": true, "webhook": false}'),

-- New Token/Pool Detection
('New High-Value Token', 'Alert when new token with market cap >$10M is detected', 'threshold', 'TkMarketCap', 10000000, '>', TRUE, '{"email": true, "slack": false, "webhook": false}'),
('New High-TVL Pool', 'Alert when new pool with TVL >$1M is detected', 'threshold', 'PoTvl', 1000000, '>', TRUE, '{"email": true, "slack": false, "webhook": false}'),
('Suspicious New Token', 'Alert for new tokens with extreme price movements', 'change_percentage', 'TkPriceChange24h', 500, '>', TRUE, '{"email": true, "slack": true, "webhook": true}'),

-- Transaction Activity Alerts
('High Transaction Activity', 'Alert when pool transactions exceed 1000 in 24h', 'threshold', 'PoTxCount24h', 1000, '>', TRUE, '{"email": false, "slack": false, "webhook": false}'),
('Unusual Buy/Sell Ratio', 'Alert when buy/sell ratio is extremely skewed', 'custom', 'buy_sell_ratio', 10, '>', TRUE, '{"email": false, "slack": true, "webhook": false}'),
('Large Transaction Alert', 'Alert for individual transactions >$100k', 'threshold', 'transaction_amount_usd', 100000, '>', TRUE, '{"email": false, "slack": true, "webhook": false}'),

-- Address Validation Alerts
('Invalid Address Detected', 'Alert when invalid addresses are detected', 'custom', 'invalid_addresses', 1, '>', TRUE, '{"email": false, "slack": true, "webhook": false}'),
('Address Cleaning Required', 'Alert when many addresses need cleaning', 'threshold', 'addresses_to_clean', 100, '>', TRUE, '{"email": false, "slack": false, "webhook": false}'),

-- DEX-Specific Alerts
('New DEX Integration', 'Alert when pools from new DEX are detected', 'custom', 'new_dex_detected', 1, '>', TRUE, '{"email": true, "slack": true, "webhook": false}'),
('DEX Performance Issue', 'Alert when specific DEX shows performance issues', 'custom', 'dex_error_rate', 20, '>', TRUE, '{"email": true, "slack": true, "webhook": false}'),

-- Risk Management Alerts
('High Risk Pool Alert', 'Alert when pool risk score exceeds 8', 'threshold', 'PoRiskScore', 8, '>', TRUE, '{"email": true, "slack": false, "webhook": false}'),
('Low Quality Pool', 'Alert when pool quality score drops below 3', 'threshold', 'PoQualityScore', 3, '<', TRUE, '{"email": false, "slack": false, "webhook": false}'),
('Potential Scam Token', 'Alert for tokens flagged as potential scams', 'threshold', 'TkIsScam', 1, '=', TRUE, '{"email": true, "slack": true, "webhook": true}'),

-- Market Anomaly Alerts
('Flash Crash Detection', 'Alert for rapid, large price drops across multiple tokens', 'anomaly', 'market_crash_indicator', 5, '>', TRUE, '{"email": true, "slack": true, "webhook": true}'),
('Unusual Market Activity', 'Alert for unusual patterns in trading activity', 'anomaly', 'market_anomaly_score', 0.8, '>', TRUE, '{"email": true, "slack": false, "webhook": false}'),
('Liquidity Drain Alert', 'Alert when pool liquidity drops rapidly', 'change_percentage', 'PoLiquidityUsd', -50, '<', TRUE, '{"email": true, "slack": true, "webhook": true}');



-- FILE: ./data/92-InsertSystemConfig.sql --
-- ============================================================================
-- INITIAL CONFIGURATION DATA
-- ============================================================================
USE DexSwapx;

SET @environment = 'production';
SET @modified_by = 'acg';

INSERT IGNORE INTO SystemConfig
(ScConfigKey, ScConfigValue, ScConfigType, ScDescription, ScIsSecret, ScEnvironment, ScLastModifiedBy, ScCreatedAt, ScUpdatedAt)
VALUES
-- =========================
-- ALARMS (al_*)
-- =========================
('al_enabled',                 'true',                      'boolean',   'Enable Alarm/Alert checks',                            FALSE, @environment, @modified_by, NOW(), NOW()),
('al_low_activity_window_min', '15',                        'number',    'Window for low-activity checks (min)',                 FALSE, @environment, @modified_by, NOW(), NOW()),
('al_low_activity_min_count',  '5',                         'number',    'Minimum ops expected in window',                       FALSE, @environment, @modified_by, NOW(), NOW()),
('al_high_latency_p95_ms',     '1200',                      'number',    'p95 duration threshold for alarms (ms)',               FALSE, @environment, @modified_by, NOW(), NOW()),
('al_interval_seconds',        '300',                       'number',    'Alarm interval in seconds',                            FALSE, @environment, @modified_by, NOW(), NOW()),
('al_backoff_ms',              '60',                        'number',    'Back off in milseconds',                               FALSE, @environment, @modified_by, NOW(), NOW()),

-- =========================
-- API Cache TTLs
-- =========================
('api_cache_ttl_pairs_s',       '30',                       'number',    'API cache TTL for get_pairs (seconds)',                FALSE, @environment, @modified_by, NOW(), NOW()),
('api_cache_ttl_quotes_s',      '30',                       'number',    'API cache TTL for get_token_quote (seconds)',          FALSE, @environment, @modified_by, NOW(), NOW()),
('api_cache_ttl_blocks_s',      '5',                        'number',    'API cache TTL for get_block/get_transaction',          FALSE, @environment, @modified_by, NOW(), NOW()),
('api_cache_ttl_logs_s',        '0',                        'number',    'API cache TTL for get_logs',                           FALSE, @environment, @modified_by, NOW(), NOW()),
('api_new_stack_enabled',       'false',                    'boolean',   'Enable new API facade/wrapper stack',                  FALSE, @environment, @modified_by, NOW(), NOW()),

-- =========================
-- PROVIDER: Alchemy (ay_*)
-- =========================
('ay_api_base_url',            'https://sonic-mainnet.g.alchemy.com/v2/', 'string', 'Alchemy API base URL',                      FALSE, @environment, @modified_by, NOW(), NOW()),
('ay_api_key',                 'owZgBGtsfDiQHygqJU1hn',     'string',    'Alchemy API key',                                      TRUE,  @environment, @modified_by, NOW(), NOW()),
('ay_timeout_ms',              '10000',                     'number',    'HTTP timeout for Alchemy calls (ms)',                  FALSE, @environment, @modified_by, NOW(), NOW()),
('ay_qps',                     '10',                        'number',    'Soft QPS ceiling for Alchemy requests',                FALSE, @environment, @modified_by, NOW(), NOW()),
('ay_max_addresses',           '20',                        'number',    'Provider cap addresses eth_getLogs',                   FALSE, @environment, @modified_by, NOW(), NOW()),
('ay_circuit_breaker_enabled', 'true',                      'boolean',   'Enable circuit breaker for Alchemy provider',          FALSE, @environment, @modified_by, NOW(), NOW()),
('ay_max_concurrent_requests', '8',                         'number',    'Maximum concurrent requests to Alchemy',               FALSE, @environment, @modified_by, NOW(), NOW()),
('ay_retry_backoff_ms',        '1500',                      'number',    'Backoff time between Alchemy retry attempts',          FALSE, @environment, @modified_by, NOW(), NOW()),


-- =========================
-- DATABASE (dd_*)
-- =========================
('dd_environment',             'production',                'string',    'Deployment environment name',                          FALSE, @environment, @modified_by, NOW(), NOW()),
('dd_debug_enabled',           'false',                     'boolean',   'Global debug switch',                                  FALSE, @environment, @modified_by, NOW(), NOW()),
('dd_pool_name',               'dexswapx_pool',             'string',    'DB connection pool name',                              FALSE, @environment, @modified_by, NOW(), NOW()),
('dd_pool_size',               '10',                        'number',    'Max pooled connections',                               FALSE, @environment, @modified_by, NOW(), NOW()),
('dd_retry_count',             '5',                         'number',    'Number of retries for transient DB errors',            FALSE, @environment, @modified_by, NOW(), NOW()),
('dd_backoff_base_ms',         '200',                       'number',    'Initial backoff delay in milliseconds',                FALSE, @environment, @modified_by, NOW(), NOW()),
('dd_backoff_max_ms',          '2000',                      'number',    'Maximum backoff delay in milliseconds',                FALSE, @environment, @modified_by, NOW(), NOW()),
('dd_backoff_jitter_ms',       '100',                       'number',    'Random jitter added to backoff delay in milliseconds', FALSE, @environment, @modified_by, NOW(), NOW()),
('dd_query_timeout_s',         '30',                        'number',    'Maximum query execution time in seconds',              FALSE, @environment, @modified_by, NOW(), NOW()),
('dd_innodb_lock_wait_s',      '30',                        'number',    'InnoDB lock wait timeout (session-level) in seconds',  FALSE, @environment, @modified_by, NOW(), NOW()),
('dd_client_read_timeout_s',   '60',                        'number',    'Client read timeout in seconds',                       FALSE, @environment, @modified_by, NOW(), NOW()),
('dd_client_write_timeout_s',  '60',                        'number',    'Client write timeout in seconds',                      FALSE, @environment, @modified_by, NOW(), NOW()),
('dd_batch_chunk_size',        '1000',                      'number',    'Chunk size for executemany batch operations',          FALSE, @environment, @modified_by, NOW(), NOW()),
('dd_connection_pool_size',    '10',                        'number',    'Default connection pool size for DB executors',        FALSE, @environment, @modified_by, NOW(), NOW()),
-- =========================
-- DEXSCREENER (dex_*)
-- =========================
('dex_enabled',                'true',                      'boolean',   'Enable DexScreener integration',                       FALSE, @environment, @modified_by, NOW(), NOW()),
('dex_api_base_url',           'https://api.dexscreener.com', 'string',  'DexScreener API base URL',                             FALSE, @environment, @modified_by, NOW(), NOW()),
('dex_api_key',                'TEEAJMIGQZ5AJ1SP83V98NYM4PVCFFZHKK', 'string',  'DexScreener DEX ID on chain',                   FALSE, @environment, @modified_by, NOW(), NOW()),
('dex_timeout_ms',             '10000',                     'number',    'DexScreener request timeout (ms)',                     FALSE, @environment, @modified_by, NOW(), NOW()),
('dex_max_rps',                '10',                        'number',    'DexScreener max requests/sec',                         FALSE, @environment, @modified_by, NOW(), NOW()),

-- =========================
-- Explorer (ex_*)
-- =========================
('et_api_base_url',            'https://api.etherscan.io/v2/api',     'string', 'Etherscan API base URL',                        FALSE, @environment, @modified_by, NOW(), NOW()),
('et_api_key',                 'TEEAJMIGQZ5AJ1SP83V98NYM4PVCFFZHKK',  'string', 'Etherscan API ID on chain',                     FALSE, @environment, @modified_by, NOW(), NOW()),
('et_abi_cache_enabled',       'true',                   'boolean',   'Enable ABI result caching for Etherscan',                 FALSE, @environment, @modified_by, NOW(), NOW()),
('et_abi_batch_delay_s',       '1',                      'number',    'Delay between ABI requests to respect rate limits',       FALSE, @environment, @modified_by, NOW(), NOW()),
('et_abi_batch_size',          '50',                     'number',    'Delay between ABI requests to respect rate limits',       FALSE, @environment, @modified_by, NOW(), NOW()),
('et_abi_prefetch_limit',      '1000',                   'number',    'Delay between ABI requests to respect rate limits',       FALSE, @environment, @modified_by, NOW(), NOW()),

-- =========================
-- WALLET FINDER PROCESSING (fw_*)
-- =========================
('fw_batch_size_fast',                '1000',            'number',    'Fast lane batch size',                                FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_batch_size_normal',              '500',             'number',    'Normal lane batch size',                              FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_batch_size_deep',                '100',             'number',    'Deep lane batch size',                                FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_rpc_rate_limit',                 '600',             'number',    'RPC calls per minute',                                FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_confidence_threshold',           '.8',              'number',    'Minimum confidence for wallet',                       FALSE, @environment, @modified_by, NOW(), NOW()),

-- Core Processing Settings (from config_validator.py requirements)
('fw_batch_size',                     '1000',            'number',    'Number of transaction logs to process in each batch', FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_processing_delay_ms',            '100',             'number',    'Delay between processing batches in milliseconds',    FALSE, @environment, @modified_by, NOW(), NOW()), 
('fw_checkpoint_update_frequency',    '10',              'number',    'Update checkpoint every N batches',                   FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_min_confidence_threshold',       '0.8',             'number',    'Minimum confidence threshold for wallet validation',  FALSE, @environment, @modified_by, NOW(), NOW()),


('fw_worker_count',                   '10',               'number',    'Number of worker processes',                          FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_max_workers',                    '10',               'number',    'Maximum number of concurrent processing threads',     FALSE, @environment, @modified_by, NOW(), NOW()),

-- RPC and API Settings
('fw_rpc_batch_size',                 '200',             'number',    'Batch size for RPC calls (eth_getCode, etc)',         FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_rpc_timeout_ms',                 '5000',            'number',    'RPC call timeout in milliseconds',                    FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_max_retries',                    '3',               'number',    'Maximum retry attempts for failed operations',        FALSE, @environment, @modified_by, NOW(), NOW()),

-- Fallback Mechanisms
('fw_enable_router_fallback',         'true',            'boolean',   'Enable router input decoding fallback',               FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_enable_tx_fallback',             'true',            'boolean',   'Enable transaction metadata fallback (tx.from)',      FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_enable_deep_processing',         'false',           'boolean',   'Enable deep trace analysis (expensive)',              FALSE, @environment, @modified_by, NOW(), NOW()),

-- Cache Settings
('fw_cache_ttl_seconds',              '3600',            'number',    'Cache TTL for address classifications',               FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_max_cache_size',                 '100000',          'number',    'Maximum number of cached entries',                    FALSE, @environment, @modified_by, NOW(), NOW()),

-- Sync Settings  
('fw_sync_batch_size',                '10000',           'number',    'Batch size for GetTxLogs sync to ScpProcess',         FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_enable_sync_on_startup',         'true',            'boolean',   'Run initial sync on startup',                         FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_enable_classification',          'true',            'boolean',   'Enable automatic event classification',               FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_auto_triage',                    'true',            'boolean',   'Enable automatic lane assignment',                    FALSE, @environment, @modified_by, NOW(), NOW()),

-- Worker Management
('fw_health_check_interval',          '60',              'number',    'Health check interval in seconds',                    FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_stats_update_interval',          '30',              'number',    'Statistics update interval in seconds',               FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_shutdown_timeout',               '60',              'number',    'Graceful shutdown timeout in seconds',                FALSE, @environment, @modified_by, NOW(), NOW()),

-- Provider Integration (use existing nn_ infrastructure)
('fw_primary_provider',               'nn',              'string',    'Primary RPC provider (nn=NowNodes, ay=Alchemy)',      FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_fallback_provider',              'ay',              'string',    'Fallback RPC provider',                               FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_provider_retry_delay_ms',        '1000',            'number',    'Delay between provider retries',                      FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_tx_nn_workers',                  '2',               'number',    'Number of NowNodes TX workers',                       FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_tx_ay_workers',                  '2',               'number',    'Number of Alchemy TX workers',                        FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_block_prefetch_workers_per_parity','2',             'number',    'Number of TX workers',                                FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_claim_timeout_minutes',          '30',              'number',    'Minutes before releasing stuck worker claims',        FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_cleanup_interval_seconds',       '300',             'number',    'Seconds between stuck claim cleanup runs',            FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_idle_shutdown_enabled',          'true',            'boolean',   'Shutdown workers when no work remains',               FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_idle_checks_before_shutdown',    '3',               'number',    'Consecutive idle checks before shutdown',             FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_prefetch_initial_seed_limit',    '1000',            'number',    'Initial prefetch seed',                               FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_prefetch_flush_every_s',         '3.0',             'number',    '3 Seconds to perfrom a flush',                        FALSE, @environment, @modified_by, NOW(), NOW()),

('fw_address_cache_ttl_hours',        '24',              'number',    'Hours to cache EOA/contract classification',          FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_progress_log_interval',          '30',              'number',    'Seconds between progress log messages',               FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_stats_refresh_interval',         '10',              'number',    'Seconds between stats table refresh',                 FALSE, @environment, @modified_by, NOW(), NOW()),


('fw_event_indexer_every_s',          '180',             'number',    'Cadence (seconds) between EventIndexer runs',         FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_event_indexer_abi_fetch_limit',  '500',             'number',    'Max ABI rows fetched per indexer run',                FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_event_indexer_update_chunk',     '100000',          'number',    'Chunk size for SideCarProcess marking',               FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_event_indexer_sync_heuristics',  'true',            'boolean',   'Whether to sync EventSignatureFacts → Heuristics',    FALSE, @environment, @modified_by, NOW(), NOW()),

('fw_func_idx_every_s',               '180',             'number',    'Function indexer interval (s)',                       FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_func_idx_abi_fetch_limit',       '500',             'number',    'ABIs per function indexer run',                       FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_func_idx_update_chunk',          '100000',          'number',    'Sidecar marking chunk',                               FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_func_idx_sync_heuristics',       'true',            'boolean',   'Enable FunctionHeuristics sync',                      FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_func_idx_version',               '1',               'number',    'Function indexer signature version',                  FALSE, @environment, @modified_by, NOW(), NOW()),

('fw_blocks_fetch_s',                 '60',               'number',    'Function indexer signature version',                  FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_blocks_batch_size',              '100',              'number',    'Function indexer signature version',                  FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_blocks_write_chunk_size',        '500',              'number',    'Function indexer signature version',                  FALSE, @environment, @modified_by, NOW(), NOW()),

-- State-specific batch sizes
('fw_batch_size_decode',              '1000',             'number',    'Batch size for event decoding stage (work_decode)',             FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_batch_size_tx_fetch',            '500',              'number',    'Batch size for tx metadata fetch stage (work_fetch_tx)',        FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_batch_size_tx_proc',             '200',              'number',    'Batch size for router input decode stage (work_tx_proc)',       FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_batch_size_trace',               '50',               'number',    'Batch size for trace analysis stage (work_fetch_trace)',        FALSE, @environment, @modified_by, NOW(), NOW()),

-- Processing control
('fw_enable_traces',                  'false',            'boolean',   'Enable trace analysis for wallet extraction (rare, expensive)', FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_trace_budget_hour',              '100',              'number',    'Max trace API calls per hour (rate limiting)',                  FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_parallel_stages',                'true',             'boolean',   'Process multiple pipeline stages in parallel per shard',        FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_prefetch_tx_metadata',           'true',             'boolean',   'Prefetch transaction metadata in bulk for performance',         FALSE, @environment, @modified_by, NOW(), NOW()),

-- State transition settings
('fw_max_decode_retries',             '3',                'number',    'Max retry attempts for failed event decodes',                   FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_stale_claim_minutes',            '30',               'number',    'Minutes before worker claim considered stale',                  FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_skip_low_confidence',            'true',             'boolean',   'Skip instead of emit low-confidence wallet candidates',         FALSE, @environment, @modified_by, NOW(), NOW()),

-- Performance tuning
('fw_decode_timeout_seconds',         '30',               'number',    'Timeout for event decode operations',                           FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_tx_fetch_batch_size',            '100',              'number',    'Number of transactions to fetch in single RPC batch',           FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_router_input_cache_ttl',         '3600',             'number',    'Function selector cache TTL in seconds',                        FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_claim_max_blocks_per_cycle',     '200',              'number',    'Maximum number of blocks to claim per TX worker cycle',         FALSE, @environment, @modified_by, NOW(), NOW()),

-- Monitoring and alerting
('fw_alert_error_rate_threshold',     '10',               'number',    'Alert when error rate exceeds this percentage',                 FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_alert_stale_claim_threshold',    '100',              'number',    'Alert when stale claims exceed this count',                     FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_metrics_log_interval_sec',       '60',               'number',    'Log processing metrics every N seconds',                        FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_initial_sync_limit',             '0',                'number',    'Number of rows to sync, if zero all rows',                      FALSE, @environment, @modified_by, NOW(), NOW()), 

('fw_min_sleep_s',                    '1.0',              'number',  'Minimum idle sleep time in seconds',                              FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_max_sleep_s',                    '15.0',             'number',  'Maximum idle sleep time in seconds',                              FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_idle_sleep_s',                   '3.0',              'number',  'Base idle sleep time in seconds before backoff',                  FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_idle_consecutive_threshold',     '5',                'number',  'Number of consecutive idle cycles before forced maintenance',     FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_idle_jitter_ratio',              '0.25',             'number',  'Fraction of idle sleep used as random jitter',                    FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_cleanup_interval',               '300',              'number',  'Maintenance/cleanup interval in seconds',                         FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_maintenance_metrics_enabled',    'true',             'boolean', 'Emit maintenance summary metrics (normalized, requeued, etc.)',   FALSE, @environment, @modified_by, NOW(), NOW()),

-- ---------- Prefetch Core ----------
('fw_block_prefetch_enabled',        '1',                 'boolean', 'Enable full-block prefetch (includeTxs=true)',                    FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_block_prefetch_queue_max',      '2000',              'number',  'Maximum pending blocks in prefetch queue',                        FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_block_prefetch_batch_blocks',   '50',                'number',  'Number of blocks fetched per JSON-RPC batch',                     FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_block_prefetch_max_retries',    '3',                 'number',  'Maximum retry attempts for failed block fetches',                 FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_block_prefetch_backoff_ms',     '500',               'number',  'Base backoff in milliseconds for prefetch retry loops',           FALSE, @environment, @modified_by, NOW(), NOW()),

('fw_blockfetch_seed_limit',         '5000',              'number',  'Block Fetch seed limit',                                          FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_auto_advance_limit',            '5000',              'number',  'Auto Advance limit',                                              FALSE, @environment, @modified_by, NOW(), NOW()),

-- ---------- Block Enqueuer ----------
('fw_block_scan_limit',              '5000',              'number',  'Maximum distinct blocks scanned from SideCarProcess per cycle',   FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_block_scan_interval_ms',        '750',               'number',  'Delay between block enqueuer scans (milliseconds)',               FALSE, @environment, @modified_by, NOW(), NOW()),

-- ---------- Provider Controls ----------
('fw_provider_nownodes_enabled',     'true',              'boolean', 'Enable NowNodes as even-parity block provider',                   FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_provider_alchemy_enabled',      'true',              'boolean', 'Enable Alchemy as odd-parity block provider',                     FALSE, @environment, @modified_by, NOW(), NOW()),

-- ---------- Optional Block Raw Storage ----------
('fw_blockraw_enabled',              'false',             'boolean', 'Store raw block JSON (compressed) in BlockRaw table',             FALSE, @environment, @modified_by, NOW(), NOW()),

('fw_slots',                         '2',                 'number',  'Total modulo slots for block producer sharding',                  FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_slot_id',                       '0',                 'number',  'This instance slot id (0..fw_slots-1)',                           FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_enq_failed_min',                '5',                 'number',  'Minutes before re-enqueuing failed blocks',                       FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_claim_lease_sec',               '90',                'number',  'Lease duration for claims (seconds)',                             FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_startup_jitter_ms',             '400',               'number',  'Random startup delay per worker (0..N ms)',                       FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_block_prefetch_window',         '500',               'number',  'Rolling window of blocks to cache',                               FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_max_inprogress_blocks',         '1000',              'number',  'Cap of in-progress BlockFetch rows',                              FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_provider_cooldown_ms',          '60000',             'number',  'Cooldown for failing provider',                                   FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_provider_max_alt_retries',      '1',                 'number',  'Alternate provider retries',                                      FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_block_lru_size',                '256',               'number',  'In-proc LRU for recent parsed blocks',                            FALSE, @environment, @modified_by, NOW(), NOW()),

('fw_tx_bulk_chunk_size',            '1000',              'number',  'Chunk size for Transactions.executemany() in prefetcher',         FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_db_session_flush_mode',         '2',                 'number',  'Prefetcher session: innodb_flush_log_at_trx_commit (1|2)',        FALSE, @environment, @modified_by, NOW(), NOW()),

-- ---------- Provider parity & failover ----------
('fw_parity_even',                   'nn',                'string',  'Provider for even blocks (nn=NowNodes, ay=Alchemy)',              FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_parity_odd',                    'ay',                'string',  'Provider for odd blocks (nn=NowNodes, ay=Alchemy)',               FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_failover_enabled',              'true',              'boolean', 'Enable per-batch provider failover on 429/timeout',               FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_provider_cooldown_s',           '60',                'number',  'Cooldown per provider after 429/timeout before reuse',            FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_failover_errors',               '["429","rate limit","timeout","timed out"]', 'json', 'Error substrings that trigger failover',    FALSE, @environment, @modified_by, NOW(), NOW()),

-- ---------- Leases, jitter, SKIP LOCKED ----------
('fw_blockfetch_lease_s',            '90',                'number',  'Lease duration for BlockFetch claims (seconds)',                  FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_tx_worker_lease_s',             '90',                'number',  'Lease duration for SideCarProcess claims (seconds)',              FALSE, @environment, @modified_by, NOW(), NOW()),

-- ---------- Prefetch window & backpressure ----------
('fw_prefetch_window_blocks',        '2000',              'number',  'Keep at most N blocks ahead cached/in-progress',                  FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_blockfetch_max_in_progress',    '2000',              'number',  'Cap on simultaneous in-progress BlockFetch rows',                 FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_backpressure_enabled',          'true',              'boolean', 'Pause prefetch when downstream backlog is high',                  FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_backpressure_max_need_tx_proc', '50000',             'number',  'Max outstanding need_tx_proc before pausing prefetch',            FALSE, @environment, @modified_by, NOW(), NOW()),

-- ---------- Error handling niceties ----------
('fw_retry_on_null_block',           'true',              'boolean', 'Retry a null block once via alternate provider',                  FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_block_prefetch_error_quarantine_s','300',            'number',  'Delay before re-enqueuing blocks after batch failure',            FALSE, @environment, @modified_by, NOW(), NOW()),

('fw_prefetch_warmup_enabled',       'true',              'boolean', 'Enable prefetch warmup gate (Blocks vs BlockOrder)',              FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_prefetch_warmup_ratio',         '0.8',               'number',  'Required BlockOrder→Blocks coverage ratio before start',          FALSE, @environment, @modified_by, NOW(), NOW()),
('fw_prefetch_warmup_timeout_s',     '600',               'number',  'Warmup timeout in seconds before workers are allowed',            FALSE, @environment, @modified_by, NOW(), NOW()),


('event_indexer_version',             '1',                'number',    'Version of event indexing rules',                               FALSE, @environment, @modified_by, NOW(), NOW()),
('event_indexer_last_run_ts',         '0',                'number',    'Last UNIX timestamp indexer ran',                               FALSE, @environment, @modified_by, NOW(), NOW()),

-- GetLogs ABI (ga_*)
-- =========================
-- COST-OPTIMIZED BLOCK SIZING
('ga_block_step',                     '50000',           'number',    'Aggressive starting block window size for cost optim',    FALSE, @environment, @modified_by, NOW(), NOW()),
('ga_min_block_step',                 '1000',            'number',    'Emergency minimum block window (fallback)',               FALSE, @environment, @modified_by, NOW(), NOW()),
('ga_max_block_step',                 '100000',          'number',    'Maximum block window for cost optimization',              FALSE, @environment, @modified_by, NOW(), NOW()),

-- ADAPTIVE STEP-DOWN ALGORITHM
('ga_step_down_factor',               '0.5',             'number',    'Halving factor for block window on failure',              FALSE, @environment, @modified_by, NOW(), NOW()),
('ga_step_up_factor',                 '1.2',             'number',    'Growth factor for block window on success (20%)',         FALSE, @environment, @modified_by, NOW(), NOW()),
('ga_failure_threshold',              '0.7',             'number',    'Success rate threshold to trigger step-down (<70%)',      FALSE, @environment, @modified_by, NOW(), NOW()),
('ga_success_threshold',              '0.95',            'number',    'Success rate threshold to trigger step-up (>95%)',        FALSE, @environment, @modified_by, NOW(), NOW()),

-- FAULT-TOLERANT WORKER CONFIGURATION  
('ga_max_workers',                    '7',               'number',    'Optimal worker count for fault tolerance',                FALSE, @environment, @modified_by, NOW(), NOW()),
('ga_parallel_requests_per_worker',   '2',               'number',    'Concurrent API requests per worker',                      FALSE, @environment, @modified_by, NOW(), NOW()),
('ga_getlog_address_number',          '7',               'number',   'Addresses per eth_getLogs request (safe batch size)',     FALSE, @environment, @modified_by, NOW(), NOW()),
('ga_worker_timeout_sec',             '120',             'number',    'Worker slot timeout',                                     FALSE, @environment, @modified_by, NOW(), NOW()),
('ga_worker_restart_max',             '5',               'number',    'Worker slot lease duration in seconds (30 min)',           FALSE, @environment, @modified_by, NOW(), NOW()),
('ga_slot_lease_seconds',             '1800',            'number',    'Maximum restart attempts per worker',                     FALSE, @environment, @modified_by, NOW(), NOW()),
('ga_provider_weight_nn',             '100',             'number',    'Percentage of addresses assigned to NowNodes',            FALSE, @environment, @modified_by, NOW(), NOW()),
('ga_provider_weight_ay',             '0',               'number',    'Percentage of addresses assigned to Alchemy',             FALSE, @environment, @modified_by, NOW(), NOW()),

-- API REQUEST OPTIMIZATION
('ga_response_timeout_sec',           '45',              'number',    'API response timeout for large requests',                 FALSE, @environment, @modified_by, NOW(), NOW()),
('ga_max_retries',                    '3',               'number',    'Maximum retry attempts for failed API calls',             FALSE, @environment, @modified_by, NOW(), NOW()),
('ga_skip_abi_processing',            'true',            'boolean',   'Skip ABI processing during session setup to speed up startup', FALSE, @environment, @modified_by, NOW(), NOW()),


-- BUFFER OVERFLOW PROTECTION
('ga_insert_chunk_size',              '8000',            'number',    'Maximum rows per database batch insert',                  FALSE, @environment, @modified_by, NOW(), NOW()),
('ga_insert_max_bytes',               '16777216',        'number',    'Maximum bytes per database batch (16MB)',                 FALSE, @environment, @modified_by, NOW(), NOW()),

-- PROVIDER HEALTH AND CIRCUIT BREAKER
('ga_provider_failure_threshold',     '5',               'number',    'Failures before circuit breaker opens',                   FALSE, @environment, @modified_by, NOW(), NOW()),
('ga_provider_health_check_sec',      '300',             'number',    'Provider health check cooldown period (5 min)',           FALSE, @environment, @modified_by, NOW(), NOW()),
('ga_provider_assign_max_rows',       '50000',           'number',    'Provider health check cooldown period (5 min)',           FALSE, @environment, @modified_by, NOW(), NOW()),

-- TIMING AND COORDINATION
('ga_checkpoint_interval_sec',        '30',              'number',    'Worker heartbeat and metrics interval',                   FALSE, @environment, @modified_by, NOW(), NOW()),
('ga_gather_timeout_sec',             '60',              'number',    'Maximum wait for workers during shutdown',                FALSE, @environment, @modified_by, NOW(), NOW()),
('ga_shutdown_grace_ms',              '20000',           'number',    'Graceful shutdown grace period (20 seconds)',             FALSE, @environment, @modified_by, NOW(), NOW()),

-- FAST-FORWARD OPTIMIZATION (KEEP EXISTING EXCELLENT SETTINGS)
('ga_empty_initial_probe',            '200000',          'number',    'Initial jump size for genesis fast-forward',              FALSE, @environment, @modified_by, NOW(), NOW()),
('ga_empty_max_step',                 '500000',          'number',    'Maximum jump size during fast-forward',                   FALSE, @environment, @modified_by, NOW(), NOW()),
('ga_empty_growth_factor',            '2',               'number',    'Growth factor for fast-forward jumps',                    FALSE, @environment, @modified_by, NOW(), NOW()),

-- WORK CLAIMING AND ASSIGNMENT
('ga_wps_claim_batch',                '50',              'number',    'WPS rows to claim per worker cycle',                      FALSE, @environment, @modified_by, NOW(), NOW()),
('ga_provider_assignment_policy',     'hash_weighted',   'string',    'Provider assignment policy (hash_weighted)',              FALSE, @environment, @modified_by, NOW(), NOW()),
('ga_http_session_recycle_n',  'http_session_recycle_n', 'string',    'Percentage of addresses assigned to Alchemy',             FALSE, @environment, @modified_by, NOW(), NOW()),

-- PERFORMANCE METRICS
('ga_metrics_enabled',                'true',            'boolean',   'Enable detailed performance metrics collection',          FALSE, @environment, @modified_by, NOW(), NOW()),
('ga_metrics_retention_days',         '7',               'number',    'Performance metrics retention period',                    FALSE, @environment, @modified_by, NOW(), NOW()),
('ga_adaptive_logging_enabled',       'true',            'boolean',   'Enable adaptive logging based on performance',            FALSE, @environment, @modified_by, NOW(), NOW()),

-- =========================
-- Global (gb_*)
-- =========================
('gb_chain_id',                   'sonic',                  'string',    'Default chain identifier',                             FALSE, @environment, @modified_by, NOW(), NOW()),
('gb_chain_dexid',                'swapx',                  'string',    'Default dex identifier',                               FALSE, @environment, @modified_by, NOW(), NOW()),
('gb_batch_size',                 '10',                     'number',    'Pool Runner batch size',                               FALSE, @environment, @modified_by, NOW(), NOW()),
('gb_chain_number',               '146',                    'number',    'DexScreener DEX ID on chain',                          FALSE, @environment, @modified_by, NOW(), NOW()),

-- =========================
-- LIVE COIN WATCH (lcw_*)
-- =========================
('lcw_enabled',                   'true',                   'boolean',   'Enable LiveCoinWatch enrichment',                      FALSE, @environment, @modified_by, NOW(), NOW()),
('lcw_api_base_url',              'https://api.livecoinwatch.com', 'string','LiveCoinWatch API base URL',                        FALSE, @environment, @modified_by, NOW(), NOW()),
('lcw_enabled_cache',             'true',                      'boolean',   'Enable cache for LCW',                              FALSE, @environment, @modified_by, NOW(), NOW()),
('lcw_api_key',                   '3683ad5e-ad0d-49ab-9669-983576621dbe','string', 'LiveCoinWatch API key',                      TRUE,  @environment, @modified_by, NOW(), NOW()),
('lcw_timeout_ms',                '15000',                  'number',    'LCW request timeout (ms)',                             FALSE, @environment, @modified_by, NOW(), NOW()),
('lcw_max_rps',                   '5',                      'number',    'LCW max requests/sec',                                 FALSE, @environment, @modified_by, NOW(), NOW()),
('lcw_rate_limit_per_minute',     '60',                     'number' ,   'Rate limit per minute',                                FALSE, @environment, @modified_by, NOW(), NOW()),
('lcw_max_retries',               '3',                      'number',    'Retry count for failed wallets/batches',               FALSE, @environment, @modified_by, NOW(), NOW()),
('lcw_cache_capacity',            '256',                    'number',    'Cache Capacity',                                       FALSE, @environment, @modified_by, NOW(), NOW()),
('lcw_backoff_base',              '.5',                     'number',    'Reduce the requesting block to much data',             FALSE, @environment, @modified_by, NOW(), NOW()),
('lcw_backoff_jitter',            '.25',                    'number',    'Backoff Jitter',                                       FALSE, @environment, @modified_by, NOW(), NOW()),
('lcw_cache_ttl_ms',              '10',                     'number',    'Cache ttl in milsec',                                  FALSE, @environment, @modified_by, NOW(), NOW()),
('lcw_sync_delay_ms',             '100',                    'number',    'Sync delay Mil Second',                                FALSE, @environment, @modified_by, NOW(), NOW()),

-- =========================
-- LOGGING (log_*)
-- =========================
('log_level',                     'INFO',                   'string',    'Root log level',                                       FALSE, @environment, @modified_by, NOW(), NOW()),
('log_to_db_enabled',             'true',                   'boolean',   'Write logs to DB ErrorLog/SystemEvents',               FALSE, @environment, @modified_by, NOW(), NOW()),
('log_context_fields',            '{"runner":"auto","host":"auto"}', 'json','Additional context fields',                         FALSE, @environment, @modified_by, NOW(), NOW()),
('log_memory_capacity',           '0',                      'number',    'log memory capacity',                                  FALSE, @environment, @modified_by, NOW(), NOW()),

-- =========================
-- NOWNODES / RPC (nn_*)
-- =========================
('nn_enabled',                    'true',                   'boolean',   'Enable NodeNodes (RPC) access',                         FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_api_base_url',               'https://ftm-sonic.nownodes.io', 'string','NowNodes RPC base URL',                              FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_api_key',                    'e6c6739f-bd94-4c40-9e16-3f22e8f75e3e', 'string', 'NowNodes API key',                           TRUE,  @environment, @modified_by, NOW(), NOW()),
('nn_timeout_ms',                 '200000',                 'number',    'total HTTP timeout per RPC',                            FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_max_rps',                    '15',                     'number',    'RPC max requests/sec',                                  FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_network',                    'sonic',                  'string',    'RPC network name',                                      FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_rate_limit_per_minute',      '60',                     'number' ,   'Rate limit per minute',                                 FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_max_retries',                '2',                      'number',    'Retry count for failed wallets/batches',                FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_max_concurrency',            '10',                     'number',    'max concurrency',                                       FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_chunk_size',                 '100000',                 'number',    'Chunk size api',                                        FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_max_blocks_request',         '50000',                  'number',    'Max block per request',                                 FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_min_blocks_request',         '600',                    'number',    'Min block per request',                                 FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_backoff_base',               '.5',                     'number',    'Reduce the requesting block to much data',              FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_backoff_cap_s',              '30.0',                   'number',    'Reduce the requesting block to much data',              FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_backoff_jitter',             '.25',                    'number',    'Backoff Jitter',                                        FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_cache_ttl_ms',               '10',                     'number',    'Cache ttl in milsec',                                   FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_cache_capacity',             '256',                    'number',    'Cache Capacity',                                        FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_timeout_s',                  '15.0',                   'number',    'Time out is seconds',                                   FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_qps',                        '10',                     'number',    'Soft QPS ceiling for NowNodes requests',                FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_max_addresses',              '20',                     'number',    'Provider cap on addresses per eth_getLogs',             FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_circuit_breaker_enabled',    'true',                   'boolean',   'Enable circuit breaker for NowNodes provider',          FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_max_concurrent_requests',    '10',                     'number',    'Maximum concurrent requests to NowNodes',               FALSE, @environment, @modified_by, NOW(), NOW()),
('nn_retry_backoff_ms',           '1000',                   'number',    'Backoff time between NowNodes retry attempts',          FALSE, @environment, @modified_by, NOW(), NOW()),

-- =========================
-- PERFORMANCE METRICS (pm_*)
-- =========================
('pm_enabled',                    'true',                   'boolean',   'Enable performance metrics persistence',                FALSE, @environment, @modified_by, NOW(), NOW()),
('pm_flush_interval_sec',         '30',                     'number',    'Flush interval for metrics buffer (sec)',               FALSE, @environment, @modified_by, NOW(), NOW()),
('pm_interval_sec',               '30',                     'number',    'Interval (sec)',                                        FALSE, @environment, @modified_by, NOW(), NOW()),

-- =========================
-- RUNNER: POOLS (pr_*)
-- =========================
('pr_enabled',                    'true',                   'boolean',   'Enable pool_runner',                                    FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_batch_size',                 '200',                    'number',    'Pools batch size',                                      FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_loop_sleep_sec',             '60',                     'number',    'Sleep interval between pool cycles (sec)',              FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_detailed_logging_enabled',   'false',                  'boolean',   'Verbose per-pool logging',                              FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_token_limit',                '0',                      'number',    'Optional token limit (0 = unlimited)',                  FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_lcw_enrich_enabled',         'true',                   'boolean',   'Enrich pools/tokens with LCW',                          FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_interval_sec',               '600',                    'number',    'Sleep interval between pool cycles (sec)',              FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_max_retries',                '3',                      'number',    'Retry count for failed wallets/batches',                FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_disable_rate_limit_waits',   'false',                  'boolean',   'Verbose per-pool logging',                              FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_pairs_output_format',        'DTO',                    'string',    'Two output DTO or RAM Dex pairs',                       FALSE, @environment, @modified_by, NOW(), NOW()),
('pr_quotes_output_format',       'DTO',                    'string',    'Two output DTO or RAM LCW quotes',                      FALSE, @environment, @modified_by, NOW(), NOW()),

-- =========================
-- Routing: ordered providers (adapter names lowercased, separated by ">")
-- =========================
('rt_get_pairs',                  'dexscreener>livecoinwatch',  'string', 'Route for get_pairs',                                  FALSE, @environment, @modified_by, NOW(), NOW()),
('rt_get_token_quote',            'livecoinwatch>dexscreener',  'string', 'Route for get_token_quote',                            FALSE, @environment, @modified_by, NOW(), NOW()),
('rt_get_block',                  'nownodes>alchemy>sonic',     'string', 'Route for get_block',                                  FALSE, @environment, @modified_by, NOW(), NOW()),
('rt_get_transaction',            'nownodes>alchemy>sonic',     'string', 'Route for get_transaction',                            FALSE, @environment, @modified_by, NOW(), NOW()),
('rt_get_logs',                   'nownodes>alchemy>sonic',     'string', 'Route for get_logs',                                   FALSE, @environment, @modified_by, NOW(), NOW()),
('rt_get_abi',                    'etherscan>nownodes>sonic',   'string', 'Route for get_ABI',                                    FALSE, @environment, @modified_by, NOW(), NOW()),
('rt_eth_rpc',                    'nownodes>alchemy',           'string', 'Route for eth_call (used by eth_getCode)',             FALSE, @environment, @modified_by, NOW(), NOW()),
('rt_trace_call',                 'alchemy>nownodes>sonic',     'string', 'Route for eth_trace',                                  FALSE, @environment, @modified_by, NOW(), NOW()),

-- =========================
-- VALIDATION (va_*)
-- =========================
('va_enabled',                    'true',                   'boolean',   'Enable data validation layer',                          FALSE, @environment, @modified_by, NOW(), NOW()),
('va_strict_mode_enabled',        'true',                   'boolean',   'Strict validation (fail fast)',                         FALSE, @environment, @modified_by, NOW(), NOW()),

('warn_semaphore_wait_ms',        '2000',                   'number',    'Warn when semaphore wait exceeds this (ms)',            FALSE, @environment, @modified_by, NOW(), NOW()),
('http_session_recycle_n',        '5000',                   'number',    'Recycle per-worker HTTP after N requests',              FALSE, @environment, @modified_by, NOW(), NOW());



-- FILE: ./DexSwapx.sql --



