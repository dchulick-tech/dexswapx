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

