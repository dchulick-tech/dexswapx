-- ======================================================================
-- FindWalletRunner - Table Statistics Query
-- ======================================================================

-- Main source table (from existing schema)
SELECT 'GetTxLogs' AS table_name,
       COUNT(*) AS total_rows,
       COUNT(DISTINCT GtlAddress) AS unique_addresses,
       COUNT(DISTINCT GtlTxHash) AS unique_transactions,
       MIN(GtlBlockNumber) AS min_block,
       MAX(GtlBlockNumber) AS max_block,
       COUNT(CASE WHEN GtlRemoved = 1 THEN 1 END) AS removed_logs,
       COUNT(CASE WHEN GtlTopic0 IS NOT NULL THEN 1 END) AS logs_with_topic0
FROM GetTxLogs;

-- Sidecar processing table
SELECT 'SideCarProcess' AS table_name,
       COUNT(*) AS total_rows,
       COUNT(DISTINCT ScpGtlAddress) AS unique_addresses,
       COUNT(CASE WHEN ScpState = 0 THEN 1 END) AS new_logs,
       COUNT(CASE WHEN ScpState = 1 THEN 1 END) AS triaged_logs,
       COUNT(CASE WHEN ScpState = 2 THEN 1 END) AS decoded_logs,
       COUNT(CASE WHEN ScpState = 4 THEN 1 END) AS completed_logs,
       COUNT(CASE WHEN ScpSkip = 1 THEN 1 END) AS skipped_logs,
       COUNT(CASE WHEN ScpQueue = 10 THEN 1 END) AS fast_lane,
       COUNT(CASE WHEN ScpQueue = 20 THEN 1 END) AS normal_lane,
       COUNT(CASE WHEN ScpQueue = 30 THEN 1 END) AS deep_lane,
       COUNT(CASE WHEN ScpClaimedBy IS NOT NULL THEN 1 END) AS claimed_logs,
       COUNT(CASE WHEN ScpNeedsTrace = 1 THEN 1 END) AS needs_trace
FROM SideCarProcess;

-- Event heuristics classification
SELECT 'EventHeuristics' AS table_name,
       COUNT(*) AS total_events,
       COUNT(CASE WHEN EhQueue = 10 THEN 1 END) AS fast_events,
       COUNT(CASE WHEN EhQueue = 20 THEN 1 END) AS normal_events,
       COUNT(CASE WHEN EhQueue = 30 THEN 1 END) AS deep_events,
       COUNT(CASE WHEN EhQueue = 99 THEN 1 END) AS skip_events,
       COUNT(CASE WHEN EhHasAddr = 1 THEN 1 END) AS has_address_field,
       COUNT(CASE WHEN EhLikelyWallet = 1 THEN 1 END) AS likely_wallet_events
FROM EventHeuristics;

-- Decoded logs cache
SELECT 'dlDecodedLogs' AS table_name,
       COUNT(*) AS total_decoded,
       COUNT(DISTINCT DlEventName) AS unique_events,
       COUNT(CASE WHEN DlHasAddress = 1 THEN 1 END) AS logs_with_addresses,
       COUNT(CASE WHEN DlHasAddress = 0 THEN 1 END) AS logs_without_addresses
FROM DecodedLogs;

-- Transaction metadata cache
SELECT 'txTransactions' AS table_name,
       COUNT(*) AS total_transactions,
       COUNT(DISTINCT TxFrom) AS unique_from_addresses,
       COUNT(DISTINCT TxTo) AS unique_to_addresses,
       COUNT(CASE WHEN TxStatus = 1 THEN 1 END) AS successful_txs,
       COUNT(CASE WHEN TxStatus = 0 THEN 1 END) AS failed_txs,
       COUNT(CASE WHEN TxInput IS NOT NULL AND LENGTH(TxInput) > 10 THEN 1 END) AS txs_with_input
FROM Transactions;

-- Address directory (EOA vs Contract classification)
SELECT 'adAddressDirectory' AS table_name,
       COUNT(*) AS total_addresses,
       COUNT(CASE WHEN AdIsContract = 0 THEN 1 END) AS eoa_addresses,
       COUNT(CASE WHEN AdIsContract = 1 THEN 1 END) AS contract_addresses,
       COUNT(CASE WHEN AdLabel IS NOT NULL THEN 1 END) AS labeled_addresses
FROM AddressDirectory;

-- Infrastructure addresses (routers, pairs, tokens)
SELECT 'iaInfraAddresses' AS table_name,
       COUNT(*) AS total_addresses,
       COUNT(CASE WHEN IaRole = 'router' THEN 1 END) AS routers,
       COUNT(CASE WHEN IaRole = 'factory' THEN 1 END) AS factories,
       COUNT(CASE WHEN IaRole = 'pair' THEN 1 END) AS pairs,
       COUNT(CASE WHEN IaRole = 'token' THEN 1 END) AS tokens,
       COUNT(CASE WHEN IaRole = 'multicall' THEN 1 END) AS multicall,
       COUNT(CASE WHEN IaRole = 'posmgr' THEN 1 END) AS position_managers,
       COUNT(CASE WHEN IaRole = 'other' THEN 1 END) AS other_infra
FROM InfraAddresses;

-- Final wallet interactions results
SELECT 'wiWalletInteractions' AS table_name,
       COUNT(*) AS total_interactions,
       COUNT(DISTINCT WiWallet) AS unique_wallets,
       COUNT(DISTINCT WiPool) AS unique_pools,
       COUNT(DISTINCT WiTxHash) AS unique_transactions,
       COUNT(DISTINCT WiEventName) AS unique_event_types,
       COUNT(CASE WHEN WiConfidence = 100 THEN 1 END) AS high_confidence,
       COUNT(CASE WHEN WiConfidence >= 80 THEN 1 END) AS medium_high_confidence,
       COUNT(CASE WHEN WiConfidence >= 60 THEN 1 END) AS medium_confidence,
       COUNT(CASE WHEN WiConfidence < 60 THEN 1 END) AS low_confidence,
       COUNT(CASE WHEN WiSource = 'event' THEN 1 END) AS from_events,
       COUNT(CASE WHEN WiSource = 'tx_from' THEN 1 END) AS from_tx_from,
       COUNT(CASE WHEN WiSource = 'router' THEN 1 END) AS from_router,
       COUNT(CASE WHEN WiSource = 'trace' THEN 1 END) AS from_trace
FROM WalletInteractions;

-- ======================================================================
-- Summary Rollup Query
-- ======================================================================
SELECT 
    'SUMMARY' AS category,
    (SELECT COUNT(*) FROM GetTxLogs) AS source_logs,
    (SELECT COUNT(*) FROM SideCarProcess) AS processing_logs,
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpState = 4) AS completed_logs,
    (SELECT COUNT(*) FROM DecodedLogs) AS decoded_logs,
    (SELECT COUNT(*) FROM WalletInteractions) AS wallet_interactions,
    (SELECT COUNT(DISTINCT WiWallet) FROM WalletInteractions) AS unique_wallets,
    (SELECT COUNT(*) FROM AddressDirectory WHERE AdIsContract = 0) AS known_eoas,
    (SELECT COUNT(*) FROM InfraAddresses) AS known_infra,
    (SELECT COUNT(*) FROM Transactions) AS cached_transactions,
    ROUND(
        (SELECT COUNT(*) FROM SideCarProcess WHERE ScpState = 4) * 100.0 / 
        NULLIF((SELECT COUNT(*) FROM SideCarProcess), 0), 
        2
    ) AS processing_completion_pct,
    ROUND(
        (SELECT COUNT(*) FROM WalletInteractions) * 100.0 / 
        NULLIF((SELECT COUNT(*) FROM DecodedLogs WHERE DlHasAddress = 1), 0),
        2
    ) AS wallet_extraction_rate;

-- ======================================================================
-- Processing Pipeline Metrics
-- ======================================================================
SELECT 
    'PIPELINE_METRICS' AS category,
    COUNT(*) AS total_logs,
    COUNT(CASE WHEN ScpState = 0 THEN 1 END) AS pending_triage,
    COUNT(CASE WHEN ScpState = 1 THEN 1 END) AS pending_decode,
    COUNT(CASE WHEN ScpState = 2 THEN 1 END) AS pending_emit,
    COUNT(CASE WHEN ScpState = 4 THEN 1 END) AS completed,
    COUNT(CASE WHEN ScpSkip = 1 THEN 1 END) AS skipped,
    COUNT(CASE WHEN ScpQueue = 10 THEN 1 END) AS fast_lane_queue,
    COUNT(CASE WHEN ScpQueue = 20 THEN 1 END) AS normal_lane_queue,
    COUNT(CASE WHEN ScpQueue = 30 THEN 1 END) AS deep_lane_queue,
    COUNT(CASE WHEN ScpClaimedBy IS NOT NULL THEN 1 END) AS currently_claimed,
    AVG(ScpAttempts) AS avg_attempts,
    MAX(ScpAttempts) AS max_attempts
FROM SideCarProcess;

-- ======================================================================
-- Data Quality Metrics
-- ======================================================================
SELECT 
    'DATA_QUALITY' AS category,
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpGtlTopic0 IS NULL) AS logs_without_topic0,
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpGtlRemoved = 1) AS removed_logs,
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpLastError IS NOT NULL) AS logs_with_errors,
    (SELECT COUNT(DISTINCT ScpLastError) FROM SideCarProcess WHERE ScpLastError IS NOT NULL) AS unique_error_types,
    (SELECT COUNT(*) FROM DecodedLogs WHERE dlEventName IS NULL) AS unclassified_events,
    (SELECT COUNT(*) FROM WalletInteractions WHERE WiConfidence < 60) AS low_confidence_wallets,
    (SELECT COUNT(*) FROM AddressDirectory WHERE AdIsContract IS NULL) AS unclassified_addresses
;

-- ======================================================================
-- Performance & Health Indicators
-- ======================================================================
SELECT 
    'HEALTH_INDICATORS' AS category,
    (SELECT TIMESTAMPDIFF(SECOND, MIN(ScpCreatedAt), MAX(ScpCreatedAt)) 
     FROM SideCarProcess) AS processing_time_span_seconds,
    (SELECT AVG(TIMESTAMPDIFF(SECOND, ScpCreatedAt, ScpUpdatedAt)) 
     FROM SideCarProcess 
     WHERE ScpState = 4) AS avg_processing_time_seconds,
    (SELECT COUNT(*) FROM SideCarProcess 
     WHERE ScpClaimedAt < DATE_SUB(NOW(), INTERVAL 5 MINUTE) 
     AND ScpState NOT IN (4)) AS stale_claims,
    (SELECT MAX(GtlBlockNumber) FROM GetTxLogs) AS latest_source_block,
    (SELECT MAX(ScpGtlBlockNumber) FROM SideCarProcess) AS latest_synced_block,
    (SELECT COUNT(DISTINCT GtlKey) FROM GetTxLogs 
     WHERE GtlKey NOT IN (SELECT ScpGtlKey FROM SideCarProcess)) AS unsynced_logs,
    (SELECT COUNT(*) FROM WalletInteractions 
     WHERE WiCreatedAt > DATE_SUB(NOW(), INTERVAL 1 HOUR)) AS recent_wallet_discoveries;

-- ======================================================================
-- Worker Activity Metrics
-- ======================================================================
SELECT 
    COALESCE(ScpClaimedBy, 'UNCLAIMED') AS worker,
    COUNT(*) AS total_claimed,
    COUNT(CASE WHEN ScpState = 4 THEN 1 END) AS completed,
    COUNT(CASE WHEN ScpState < 4 THEN 1 END) AS in_progress,
    COUNT(CASE WHEN ScpLastError IS NOT NULL THEN 1 END) AS errors,
    MIN(ScpClaimedAt) AS first_claim,
    MAX(ScpClaimedAt) AS last_claim,
    AVG(ScpAttempts) AS avg_attempts
FROM SideCarProcess
GROUP BY ScpClaimedBy
ORDER BY total_claimed DESC;

-- ======================================================================
-- Event Type Distribution
-- ======================================================================
SELECT 
    COALESCE(dl.DlEventName, 'UNKNOWN') AS event_name,
    COUNT(*) AS total_occurrences,
    COUNT(CASE WHEN dl.DlHasAddress = 1 THEN 1 END) AS with_addresses,
    COUNT(DISTINCT wi.WiWallet) AS unique_wallets_found,
    COUNT(DISTINCT wi.WiPool) AS unique_pools,
    AVG(wi.WiConfidence) AS avg_confidence
FROM DecodedLogs dl
LEFT JOIN WalletInteractions wi ON dl.DlGtlKey = wi.WiGtlKey
GROUP BY dl.DlEventName
ORDER BY total_occurrences DESC
LIMIT 20;

-- ======================================================================
-- Top Wallet Activity
-- ======================================================================
SELECT 
    LOWER(HEX(WiWallet)) AS wallet_address,
    COUNT(DISTINCT WiPool) AS pools_interacted,
    COUNT(DISTINCT WiTxHash) AS transactions,
    COUNT(*) AS total_interactions,
    GROUP_CONCAT(DISTINCT WiEventName ORDER BY WiEventName) AS event_types,
    AVG(WiConfidence) AS avg_confidence,
    MIN(WiCreatedAt) AS first_interaction,
    MAX(WiCreatedAt) AS last_interaction
FROM wiWalletInteractions
GROUP BY WiWallet
ORDER BY total_interactions DESC
LIMIT 50;

-- ======================================================================
-- Pool Activity Metrics
-- ======================================================================
SELECT 
    LOWER(HEX(WiPool)) AS pool_address,
    COUNT(DISTINCT WiWallet) AS unique_wallets,
    COUNT(DISTINCT WiTxHash) AS transactions,
    COUNT(*) AS total_interactions,
    COUNT(CASE WHEN WiConfidence >= 80 THEN 1 END) AS high_confidence_interactions,
    GROUP_CONCAT(DISTINCT WiEventName ORDER BY WiEventName) AS event_types
FROM wiWalletInteractions
GROUP BY WiPool
ORDER BY unique_wallets DESC
LIMIT 20;