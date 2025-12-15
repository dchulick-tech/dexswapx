-- ============================================================================
-- FIND WALLET RUNNER - COMPREHENSIVE RUN SNAPSHOT QUERY
-- ============================================================================
-- Run this query before and after each processing run to compare results
-- Save results as "Run 1", "Run 2", etc. for historical comparison
-- ============================================================================
INSERT INTO FindWalletRunSnapshots
SELECT
    -- ========================================================================
    -- RUN METADATA
    -- ========================================================================
    NOW() AS snapshot_timestamp,
    '10 rows 1 worker 2' AS run_label,  -- ✏️ UPDATE THIS FOR EACH RUN (Run 1, Run 2, etc.)


    -- ========================================================================
    -- SOURCE DATA (GetTxLogs)
    -- ========================================================================
    (SELECT COUNT(*) FROM GetTxLogs) AS source_total_logs,
    (SELECT COUNT(DISTINCT GtlAddress) FROM GetTxLogs) AS source_unique_addresses,
    (SELECT COUNT(DISTINCT GtlTxHash) FROM GetTxLogs) AS source_unique_transactions,
    (SELECT MIN(GtlBlockNumber) FROM GetTxLogs) AS source_min_block,
    (SELECT MAX(GtlBlockNumber) FROM GetTxLogs) AS source_max_block,
    (SELECT COUNT(*) FROM GetTxLogs WHERE GtlRemoved = 1) AS source_removed_logs,
    
    -- ========================================================================
    -- SYNC STATUS (SideCarProcess vs GetTxLogs)
    -- ========================================================================
    (SELECT COUNT(*) FROM SideCarProcess) AS scp_total_logs,
    (SELECT COUNT(*) 
     FROM GetTxLogs g 
     LEFT JOIN SideCarProcess s ON s.ScpGtlKey = g.GtlKey 
     WHERE s.ScpKey IS NULL) AS logs_not_synced,
    
    -- ========================================================================
    -- PROCESSING STATE BREAKDOWN (SideCarProcess)
    -- ========================================================================
    -- Pending/Claimable States
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpState = 'pending') AS state_pending,
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpState = 'need_decode') AS state_need_decode,
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpState = 'need_fetch_tx') AS state_need_fetch_tx,
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpState = 'need_tx_proc') AS state_need_tx_proc,
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpState = 'need_fetch_trace') AS state_need_fetch_trace,
    
    -- Active/Work States
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpState = 'work_decode') AS state_work_decode,
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpState = 'work_fetch_tx') AS state_work_fetch_tx,
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpState = 'work_tx_proc') AS state_work_tx_proc,
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpState = 'work_fetch_trace') AS state_work_fetch_trace,
    
    -- Terminal States
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpState = 'completed') AS state_completed,
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpState = 'failed') AS state_failed,
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpState = 'skipped') AS state_skipped,
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpState = 'stale') AS state_stale,
    
    -- Aggregated State Categories
    (SELECT COUNT(*) FROM SideCarProcess 
     WHERE ScpState IN ('pending', 'need_decode', 'need_fetch_tx', 'need_tx_proc', 'need_fetch_trace')) AS total_claimable,
    (SELECT COUNT(*) FROM SideCarProcess 
     WHERE ScpState IN ('work_decode', 'work_fetch_tx', 'work_tx_proc', 'work_fetch_trace')) AS total_in_progress,
    (SELECT COUNT(*) FROM SideCarProcess 
     WHERE ScpState IN ('completed', 'failed', 'skipped', 'stale')) AS total_terminal,
    
    -- ========================================================================
    -- PROCESSING QUEUE DISTRIBUTION
    -- ========================================================================
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpQueue = 10) AS queue_fast_lane,
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpQueue = 20) AS queue_normal_lane,
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpQueue = 30) AS queue_deep_lane,
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpQueue IS NULL) AS queue_unassigned,
    
    -- ========================================================================
    -- DECISION SOURCE TRACKING
    -- ========================================================================
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpDecisionSrc = 'heuristics') AS decision_heuristics,
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpDecisionSrc = 'runtime') AS decision_runtime,
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpDecisionSrc IS NULL) AS decision_unknown,
    
    -- ========================================================================
    -- PROCESSING FLAGS
    -- ========================================================================
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpSkip = 1) AS flag_skip,
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpHasAddr = 1) AS flag_has_addr,
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpLikelyWallet = 1) AS flag_likely_wallet,
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpNeedsTx = 1) AS flag_needs_tx,
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpNeedsTrace = 1) AS flag_needs_trace,
    
    -- ========================================================================
    -- WORKER ACTIVITY
    -- ========================================================================
    (SELECT COUNT(DISTINCT ScpClaimedBy) FROM SideCarProcess WHERE ScpClaimedBy IS NOT NULL) AS active_workers,
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpClaimedBy IS NOT NULL) AS total_claimed_logs,
    (SELECT COUNT(*) FROM SideCarProcess 
     WHERE ScpClaimedAt < DATE_SUB(NOW(), INTERVAL 30 MINUTE) 
     AND ScpState NOT IN ('completed', 'failed', 'skipped', 'stale')) AS stale_claims,
    
    -- ========================================================================
    -- ERROR TRACKING
    -- ========================================================================
    (SELECT COUNT(*) FROM SideCarProcess WHERE ScpLastError IS NOT NULL) AS logs_with_errors,
    (SELECT COUNT(DISTINCT ScpLastError) FROM SideCarProcess WHERE ScpLastError IS NOT NULL) AS unique_error_types,
    (SELECT AVG(ScpAttempts) FROM SideCarProcess WHERE ScpAttempts > 0) AS avg_retry_attempts,
    (SELECT MAX(ScpAttempts) FROM SideCarProcess) AS max_retry_attempts,
    
    -- ========================================================================
    -- DECODED LOGS (DecodedLogs table)
    -- ========================================================================
    (SELECT COUNT(*) FROM DecodedLogs) AS total_decoded_logs,
    (SELECT COUNT(DISTINCT DlEventName) FROM DecodedLogs) AS unique_event_types,
    (SELECT COUNT(*) FROM DecodedLogs WHERE DlHasAddress = 1) AS decoded_with_addresses,
    (SELECT COUNT(*) FROM DecodedLogs WHERE DlHasAddress = 0) AS decoded_without_addresses,
    
    -- ========================================================================
    -- TRANSACTION CACHE (Transactions table)
    -- ========================================================================
    (SELECT COUNT(*) FROM Transactions) AS cached_transactions,
    (SELECT COUNT(DISTINCT TxFrom) FROM Transactions) AS unique_tx_from_addresses,
    (SELECT COUNT(DISTINCT TxTo) FROM Transactions) AS unique_tx_to_addresses,
    (SELECT COUNT(*) FROM Transactions WHERE TxStatus = 1) AS successful_transactions,
    (SELECT COUNT(*) FROM Transactions WHERE TxStatus = 0) AS failed_transactions,
    
    -- ========================================================================
    -- ADDRESS DIRECTORY (AddressDirectory table)
    -- ========================================================================
    (SELECT COUNT(*) FROM AddressDirectory) AS total_classified_addresses,
    (SELECT COUNT(*) FROM AddressDirectory WHERE AdIsContract = 0) AS eoa_addresses,
    (SELECT COUNT(*) FROM AddressDirectory WHERE AdIsContract = 1) AS contract_addresses,
    (SELECT COUNT(*) FROM AddressDirectory WHERE AdLabel IS NOT NULL) AS labeled_addresses,
    
    -- ========================================================================
    -- INFRASTRUCTURE ADDRESSES (InfraAddresses table)
    -- ========================================================================
    (SELECT COUNT(*) FROM InfraAddresses) AS total_infra_addresses,
    (SELECT COUNT(*) FROM InfraAddresses WHERE IaRole = 'router') AS infra_routers,
    (SELECT COUNT(*) FROM InfraAddresses WHERE IaRole = 'factory') AS infra_factories,
    (SELECT COUNT(*) FROM InfraAddresses WHERE IaRole = 'pair') AS infra_pairs,
    (SELECT COUNT(*) FROM InfraAddresses WHERE IaRole = 'token') AS infra_tokens,
    
    -- ========================================================================
    -- WALLET INTERACTIONS (WalletInteractions table) - FINAL RESULTS
    -- ========================================================================
    (SELECT COUNT(*) FROM WalletInteractions) AS total_wallet_interactions,
    (SELECT COUNT(DISTINCT WiWallet) FROM WalletInteractions) AS unique_wallets_found,
    (SELECT COUNT(DISTINCT WiPool) FROM WalletInteractions) AS unique_pools_with_wallets,
    (SELECT COUNT(DISTINCT WiTxHash) FROM WalletInteractions) AS unique_transactions_with_wallets,
    (SELECT COUNT(DISTINCT WiEventName) FROM WalletInteractions) AS unique_event_types_with_wallets,
    
    -- Confidence Score Distribution
    (SELECT COUNT(*) FROM WalletInteractions WHERE WiConfidence = 100) AS confidence_100_exact_match,
    (SELECT COUNT(*) FROM WalletInteractions WHERE WiConfidence >= 90 AND WiConfidence < 100) AS confidence_90_99_router,
    (SELECT COUNT(*) FROM WalletInteractions WHERE WiConfidence >= 80 AND WiConfidence < 90) AS confidence_80_89_tx_from,
    (SELECT COUNT(*) FROM WalletInteractions WHERE WiConfidence >= 60 AND WiConfidence < 80) AS confidence_60_79_medium,
    (SELECT COUNT(*) FROM WalletInteractions WHERE WiConfidence < 60) AS confidence_below_60_low,
    
    -- Source Distribution
    (SELECT COUNT(*) FROM WalletInteractions WHERE WiSource = 'event') AS source_from_event,
    (SELECT COUNT(*) FROM WalletInteractions WHERE WiSource = 'tx_from') AS source_from_tx_from,
    (SELECT COUNT(*) FROM WalletInteractions WHERE WiSource = 'router') AS source_from_router,
    (SELECT COUNT(*) FROM WalletInteractions WHERE WiSource = 'trace') AS source_from_trace,
    
    -- ========================================================================
    -- PROCESSING PERFORMANCE METRICS
    -- ========================================================================
    ROUND((SELECT COUNT(*) FROM SideCarProcess WHERE ScpState = 'completed') * 100.0 / 
          NULLIF((SELECT COUNT(*) FROM SideCarProcess), 0), 2) AS completion_percentage,
    
    ROUND((SELECT COUNT(*) FROM WalletInteractions) * 100.0 / 
          NULLIF((SELECT COUNT(*) FROM DecodedLogs WHERE DlHasAddress = 1), 0), 2) AS wallet_extraction_rate,
    
    ROUND((SELECT COUNT(DISTINCT WiWallet) FROM WalletInteractions) * 100.0 / 
          NULLIF((SELECT COUNT(*) FROM AddressDirectory WHERE AdIsContract = 0), 0), 2) AS eoa_discovery_rate,
    
    -- ========================================================================
    -- CHECKPOINT TRACKING (ProcessingCheckpoints table)
    -- ========================================================================
    (SELECT PcLastProcessedId FROM ProcessingCheckpoints WHERE PcComponent = 'wallet_extraction_sync') AS sync_last_gtl_key,
    (SELECT PcTotalProcessed FROM ProcessingCheckpoints WHERE PcComponent = 'wallet_extraction_sync') AS sync_total_processed,
    (SELECT PcValidWalletsFound FROM ProcessingCheckpoints WHERE PcComponent = 'wallet_extraction_sync') AS sync_wallets_found,
    (SELECT PcLastProcessedTimestamp FROM ProcessingCheckpoints WHERE PcComponent = 'wallet_extraction_sync') AS sync_last_timestamp,
    
    -- ========================================================================
    -- BLOCK RANGE COVERAGE
    -- ========================================================================
    (SELECT MIN(ScpGtlBlockNumber) FROM SideCarProcess) AS scp_min_block,
    (SELECT MAX(ScpGtlBlockNumber) FROM SideCarProcess) AS scp_max_block,
    (SELECT MAX(ScpGtlBlockNumber) - MIN(ScpGtlBlockNumber) + 1 FROM SideCarProcess) AS scp_block_span,
    
    -- ========================================================================
    -- TIMING METRICS (Age of oldest pending work)
    -- ========================================================================
    (SELECT TIMESTAMPDIFF(MINUTE, MIN(ScpCreatedAt), NOW()) 
     FROM SideCarProcess 
     WHERE ScpState IN ('pending', 'need_decode', 'need_fetch_tx', 'need_tx_proc', 'need_fetch_trace')) AS oldest_pending_age_minutes,
    
    (SELECT TIMESTAMPDIFF(MINUTE, MIN(ScpClaimedAt), NOW()) 
     FROM SideCarProcess 
     WHERE ScpClaimedBy IS NOT NULL 
     AND ScpState NOT IN ('completed', 'failed', 'skipped', 'stale')) AS oldest_claimed_age_minutes;
