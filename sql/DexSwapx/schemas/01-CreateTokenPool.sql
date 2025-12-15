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