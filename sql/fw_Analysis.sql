-- ============================================================================
-- COMPLETION PATHWAY ANALYSIS - SQL ONLY
-- ============================================================================
-- Analyze HOW rows were completed (which methods, which pathways)
-- Understand the ratio of different completion methods
-- Pure SQL - no code required
-- ============================================================================


-- ----------------------------------------------------------------------------
-- 1. COMPLETION BY DECISION SOURCE
-- ----------------------------------------------------------------------------
-- How were completion decisions made? (ABI vs heuristics vs manual)

SELECT 
    ScpDecisionSrc as decision_source,
    COUNT(*) as completed_rows,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2) as percentage,
    COUNT(DISTINCT ScpGtlAddressBin) as unique_addresses,
    COUNT(DISTINCT ScpGtlTxHashBin) as unique_transactions
FROM SideCarProcess
WHERE ScpState = 'completed'
GROUP BY ScpDecisionSrc
ORDER BY completed_rows DESC;

/* Expected output:
decision_source | completed_rows | percentage | unique_addresses | unique_transactions
abi            | 15000         | 75.00%     | 45              | 12000
heuristics     | 4500          | 22.50%     | 48              | 3500
manual         | 492           | 2.50%      | 5               | 450
NULL           | 0             | 0.00%      | 0               | 0

Interpretation:
- abi: Completed via ABI decoding (direct event analysis)
- heuristics: Completed via event signature heuristics
- manual: Manually configured events
- NULL: PROBLEM - should not exist for completed rows
*/


-- ----------------------------------------------------------------------------
-- 2. COMPLETION WITH vs WITHOUT WALLETS
-- ----------------------------------------------------------------------------
-- What ratio completed WITH wallets vs legitimately skipped?

SELECT 
    CASE 
        WHEN EXISTS (SELECT 1 FROM WalletInteractions wi WHERE wi.WiScpKey = scp.ScpKey)
            THEN 'Completed WITH Wallets'
        WHEN scp.ScpSkip = 1 
            THEN 'Completed (Skipped - No Wallet Needed)'
        WHEN scp.ScpLikelyWallet = 0 
            THEN 'Completed (Heuristics - No Wallet)'
        WHEN scp.ScpHasAddr = 0 
            THEN 'Completed (No Address Fields)'
        ELSE 'Completed (OTHER - Review)'
    END as completion_type,
    COUNT(*) as count,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2) as percentage
FROM SideCarProcess scp
WHERE scp.ScpState = 'completed'
GROUP BY completion_type
ORDER BY count DESC;

/* Expected output:
completion_type                           | count  | percentage
Completed WITH Wallets                    | 16500  | 82.54%
Completed (Skipped - No Wallet Needed)    | 2000   | 10.01%
Completed (Heuristics - No Wallet)        | 1000   | 5.00%
Completed (No Address Fields)             | 492    | 2.46%
Completed (OTHER - Review)                | 0      | 0.00%

Interpretation:
- WITH Wallets: Successfully extracted wallet addresses
- Skipped: Events like Sync, Approval (housekeeping)
- Heuristics: Event signature indicates no wallet
- No Address Fields: Event has no address parameters
- OTHER: PROBLEM - unexpected completion path
*/


-- ----------------------------------------------------------------------------
-- 3. COMPLETION PATHWAY BY PROCESSING STAGE
-- ----------------------------------------------------------------------------
-- At what stage did rows complete? (decode, fetch_tx, tx_proc, trace)

SELECT 
    CASE 
        WHEN scp.ScpNeedsTx = 0 AND scp.ScpNeedsTrace = 0 
            THEN '1. Decode Stage (Direct Event)'
        WHEN scp.ScpNeedsTx = 1 AND scp.ScpNeedsTrace = 0 
            THEN '2. TX Fetch Stage (tx.from/input)'
        WHEN scp.ScpNeedsTrace = 1 
            THEN '3. Trace Stage (Deep Analysis)'
        ELSE '4. Unknown Path'
    END as completion_stage,
    COUNT(*) as count,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2) as percentage,
    AVG(TIMESTAMPDIFF(SECOND, scp.ScpCreatedAt, scp.ScpCompletedAt)) as avg_seconds_to_complete
FROM SideCarProcess scp
WHERE scp.ScpState = 'completed'
  AND scp.ScpCompletedAt IS NOT NULL
GROUP BY completion_stage
ORDER BY count DESC;

/* Expected output:
completion_stage                        | count  | percentage | avg_seconds_to_complete
1. Decode Stage (Direct Event)          | 16000  | 80.03%     | 2.5
2. TX Fetch Stage (tx.from/input)       | 3800   | 19.00%     | 5.3
3. Trace Stage (Deep Analysis)          | 192    | 0.96%      | 15.7
4. Unknown Path                         | 0      | 0.00%      | NULL

Interpretation:
- Decode Stage: Wallet found directly in event args (FAST)
- TX Fetch: Needed transaction metadata (MEDIUM)
- Trace: Required deep trace analysis (SLOW)
- Unknown: PROBLEM - undefined completion path
*/


-- ----------------------------------------------------------------------------
-- 4. QUEUE LANE ANALYSIS
-- ----------------------------------------------------------------------------
-- Which processing lane did completed rows use?

SELECT 
    ScpQueue as processing_queue,
    CASE ScpQueue
        WHEN 10 THEN 'Fast Lane (Decode)'
        WHEN 1 THEN 'TX Lane (Fetch/Process)'
        WHEN 30 THEN 'Deep Lane (Trace)'
        ELSE 'Unknown Lane'
    END as queue_name,
    COUNT(*) as completed_count,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2) as percentage,
    COUNT(DISTINCT ScpGtlAddressBin) as unique_pools
FROM SideCarProcess
WHERE ScpState = 'completed'
GROUP BY ScpQueue
ORDER BY completed_count DESC;

/* Expected output:
processing_queue | queue_name             | completed_count | percentage | unique_pools
10              | Fast Lane (Decode)      | 16000          | 80.03%     | 48
1               | TX Lane (Fetch/Process) | 3800           | 19.00%     | 35
30              | Deep Lane (Trace)       | 192            | 0.96%      | 8
0               | Unknown Lane            | 0              | 0.00%      | 0

Interpretation:
- Fast Lane: Direct ABI decode (most efficient)
- TX Lane: Required transaction analysis
- Deep Lane: Complex trace analysis (rare)
- Unknown: PROBLEM - should not exist
*/


-- ----------------------------------------------------------------------------
-- 5. EVENT TYPE COMPLETION ANALYSIS
-- ----------------------------------------------------------------------------
-- Which event types complete via which methods?

SELECT 
    scp.ScpEventName as event_name,
    COUNT(*) as total_completed,
    
    -- Completion methods
    SUM(CASE WHEN scp.ScpDecisionSrc = 'abi' THEN 1 ELSE 0 END) as via_abi,
    SUM(CASE WHEN scp.ScpDecisionSrc = 'heuristics' THEN 1 ELSE 0 END) as via_heuristics,
    
    -- Wallet extraction
    SUM(CASE WHEN EXISTS (SELECT 1 FROM WalletInteractions wi WHERE wi.WiScpKey = scp.ScpKey) 
        THEN 1 ELSE 0 END) as with_wallets,
    
    -- Processing stages
    SUM(CASE WHEN scp.ScpNeedsTx = 0 THEN 1 ELSE 0 END) as decode_only,
    SUM(CASE WHEN scp.ScpNeedsTx = 1 THEN 1 ELSE 0 END) as needed_tx,
    SUM(CASE WHEN scp.ScpNeedsTrace = 1 THEN 1 ELSE 0 END) as needed_trace,
    
    -- Percentages
    ROUND(SUM(CASE WHEN EXISTS (SELECT 1 FROM WalletInteractions wi WHERE wi.WiScpKey = scp.ScpKey) 
        THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 2) as wallet_pct
    
FROM SideCarProcess scp
WHERE scp.ScpState = 'completed'
  AND scp.ScpEventName IS NOT NULL
GROUP BY scp.ScpEventName
HAVING COUNT(*) >= 10
ORDER BY total_completed DESC
LIMIT 30;

/* Expected output:
event_name | total | via_abi | via_heur | with_wallets | decode_only | needed_tx | needed_trace | wallet_pct
Swap       | 12000 | 12000   | 0        | 11500       | 11500       | 500       | 0           | 95.83%
Transfer   | 3500  | 3500    | 0        | 3400        | 3400        | 100       | 0           | 97.14%
Mint       | 1800  | 1800    | 0        | 1750        | 1700        | 100       | 0           | 97.22%
Burn       | 1500  | 1500    | 0        | 1450        | 1400        | 100       | 0           | 96.67%
Sync       | 500   | 0       | 500      | 0           | 500         | 0         | 0           | 0.00%
Approval   | 192   | 0       | 192      | 0           | 192         | 0         | 0           | 0.00%

Interpretation:
- Swap/Transfer/Mint/Burn: High wallet extraction (95%+) via ABI
- Sync/Approval: No wallets (correctly skipped) via heuristics
- needed_tx: Some events required transaction fallback
*/


-- ----------------------------------------------------------------------------
-- 6. WALLET SOURCE ANALYSIS
-- ----------------------------------------------------------------------------
-- Where did the wallets come from? (event args, tx.from, router input, trace)

SELECT 
    wi.WiSource as wallet_source,
    COUNT(*) as interaction_count,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2) as percentage,
    COUNT(DISTINCT wi.WiWallet) as unique_wallets,
    COUNT(DISTINCT wi.WiScpKey) as unique_logs,
    AVG(wi.WiConfidence) as avg_confidence
FROM WalletInteractions wi
GROUP BY wi.WiSource
ORDER BY interaction_count DESC;

/* Expected output:
wallet_source    | interaction_count | percentage | unique_wallets | unique_logs | avg_confidence
event_args       | 28000            | 80.00%     | 6500          | 14000       | 100.00
tx_from          | 5000             | 14.29%     | 2000          | 2500        | 80.00
router_input     | 1800             | 5.14%      | 800           | 900         | 90.00
trace            | 200              | 0.57%      | 150           | 100         | 40.00

Interpretation:
- event_args: Direct from decoded event (best quality)
- tx_from: Fallback to transaction sender
- router_input: Decoded from router function input
- trace: Deep trace analysis (lowest confidence)
*/


-- ----------------------------------------------------------------------------
-- 7. WALLET ROLE DISTRIBUTION
-- ----------------------------------------------------------------------------
-- What roles do extracted wallets play? (sender, receiver, owner, etc.)

SELECT 
    wi.WiRole as wallet_role,
    COUNT(*) as interaction_count,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2) as percentage,
    COUNT(DISTINCT wi.WiWallet) as unique_wallets,
    AVG(wi.WiConfidence) as avg_confidence,
    COUNT(DISTINCT wi.WiEventName) as event_types
FROM WalletInteractions wi
GROUP BY wi.WiRole
ORDER BY interaction_count DESC;

/* Expected output:
wallet_role | interaction_count | percentage | unique_wallets | avg_confidence | event_types
from        | 15000            | 42.86%     | 5000          | 95.00          | 8
to          | 14000            | 40.00%     | 4800          | 95.00          | 8
sender      | 3500             | 10.00%     | 1500          | 90.00          | 6
recipient   | 1800             | 5.14%      | 900           | 85.00          | 5
owner       | 700              | 2.00%      | 400           | 80.00          | 3

Interpretation:
- from/to: Standard transfer roles (high confidence)
- sender/recipient: AMM-specific roles
- owner: Ownership-related events
*/


-- ----------------------------------------------------------------------------
-- 8. CONFIDENCE LEVEL DISTRIBUTION
-- ----------------------------------------------------------------------------
-- What's the confidence distribution of extracted wallets?

SELECT 
    CASE 
        WHEN wi.WiConfidence = 100 THEN 'High (100) - Event Args'
        WHEN wi.WiConfidence >= 90 THEN 'High (90-99) - Router Input'
        WHEN wi.WiConfidence >= 80 THEN 'Medium (80-89) - tx.from'
        WHEN wi.WiConfidence >= 60 THEN 'Low (60-79) - Contract/Unknown'
        ELSE 'Very Low (<60) - Trace/Ambiguous'
    END as confidence_level,
    COUNT(*) as interaction_count,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2) as percentage,
    COUNT(DISTINCT wi.WiWallet) as unique_wallets,
    MIN(wi.WiConfidence) as min_conf,
    MAX(wi.WiConfidence) as max_conf
FROM WalletInteractions wi
GROUP BY confidence_level
ORDER BY min_conf DESC;

/* Expected output:
confidence_level                      | interaction_count | percentage | unique_wallets | min_conf | max_conf
High (100) - Event Args               | 28000            | 80.00%     | 6500          | 100      | 100
High (90-99) - Router Input           | 1800             | 5.14%      | 800           | 90       | 90
Medium (80-89) - tx.from              | 5000             | 14.29%     | 2000          | 80       | 80
Low (60-79) - Contract/Unknown        | 0                | 0.00%      | 0             | NULL     | NULL
Very Low (<60) - Trace/Ambiguous      | 200              | 0.57%      | 150           | 40       | 40

Interpretation:
- 85%+ high confidence is good
- <5% low confidence is acceptable
- Very low confidence may need review
*/


-- ----------------------------------------------------------------------------
-- 9. COMPLETION TIME ANALYSIS BY METHOD
-- ----------------------------------------------------------------------------
-- How long did different completion methods take?

SELECT 
    CASE 
        WHEN scp.ScpNeedsTx = 0 AND scp.ScpNeedsTrace = 0 THEN 'Decode Only'
        WHEN scp.ScpNeedsTx = 1 AND scp.ScpNeedsTrace = 0 THEN 'With TX Fetch'
        WHEN scp.ScpNeedsTrace = 1 THEN 'With Trace'
        ELSE 'Unknown'
    END as processing_method,
    COUNT(*) as completed_count,
    ROUND(AVG(TIMESTAMPDIFF(SECOND, scp.ScpCreatedAt, scp.ScpCompletedAt)), 2) as avg_seconds,
    ROUND(MIN(TIMESTAMPDIFF(SECOND, scp.ScpCreatedAt, scp.ScpCompletedAt)), 2) as min_seconds,
    ROUND(MAX(TIMESTAMPDIFF(SECOND, scp.ScpCreatedAt, scp.ScpCompletedAt)), 2) as max_seconds,
    ROUND(STDDEV(TIMESTAMPDIFF(SECOND, scp.ScpCreatedAt, scp.ScpCompletedAt)), 2) as stddev_seconds
FROM SideCarProcess scp
WHERE scp.ScpState = 'completed'
  AND scp.ScpCreatedAt IS NOT NULL
  AND scp.ScpCompletedAt IS NOT NULL
  AND TIMESTAMPDIFF(SECOND, scp.ScpCreatedAt, scp.ScpCompletedAt) > 0
GROUP BY processing_method
ORDER BY avg_seconds;

/* Expected output:
processing_method | completed_count | avg_seconds | min_seconds | max_seconds | stddev_seconds
Decode Only       | 16000          | 2.35        | 0.10        | 15.50       | 1.80
With TX Fetch     | 3800           | 5.67        | 1.20        | 45.30       | 3.40
With Trace        | 192            | 18.45       | 5.00        | 120.00      | 15.20
Unknown           | 0              | NULL        | NULL        | NULL        | NULL

Interpretation:
- Decode Only: Fastest (2-3 seconds)
- With TX Fetch: Medium speed (5-6 seconds)
- With Trace: Slowest (15-20 seconds)
- Lower is better; high stddev indicates variability
*/


-- ----------------------------------------------------------------------------
-- 10. POOL ADDRESS ANALYSIS
-- ----------------------------------------------------------------------------
-- Which pools had which completion methods?

SELECT 
    LOWER(CONCAT('0x', HEX(scp.ScpGtlAddressBin))) as pool_address,
    COUNT(*) as total_logs,
    SUM(CASE WHEN scp.ScpState = 'completed' THEN 1 ELSE 0 END) as completed,
    ROUND(SUM(CASE WHEN scp.ScpState = 'completed' THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 2) as completion_pct,
    
    -- Completion methods
    SUM(CASE WHEN scp.ScpNeedsTx = 0 THEN 1 ELSE 0 END) as decode_only,
    SUM(CASE WHEN scp.ScpNeedsTx = 1 THEN 1 ELSE 0 END) as needed_tx,
    SUM(CASE WHEN scp.ScpNeedsTrace = 1 THEN 1 ELSE 0 END) as needed_trace,
    
    -- Wallet extraction
    (SELECT COUNT(*) FROM WalletInteractions wi 
     WHERE wi.WiPool = scp.ScpGtlAddressBin) as wallet_interactions,
    (SELECT COUNT(DISTINCT wi.WiWallet) FROM WalletInteractions wi 
     WHERE wi.WiPool = scp.ScpGtlAddressBin) as unique_wallets
    
FROM SideCarProcess scp
GROUP BY scp.ScpGtlAddressBin
HAVING completed > 0
ORDER BY total_logs DESC
LIMIT 20;

/* Expected output:
pool_address                                | total_logs | completed | completion_pct | decode_only | needed_tx | needed_trace | wallet_interactions | unique_wallets
0x1234...abcd                              | 5000      | 4995      | 99.90%        | 4800        | 195       | 0           | 8500               | 1200
0x5678...ef01                              | 3500      | 3498      | 99.94%        | 3400        | 98        | 0           | 6000               | 950
...

Interpretation:
- completion_pct should be 99%+ per pool
- decode_only is dominant for most pools
- needed_tx varies by pool contract structure
- More wallet_interactions than logs is normal (multiple wallets per log)
*/


-- ----------------------------------------------------------------------------
-- 11. COMPARISON: ABI vs HEURISTICS EFFECTIVENESS
-- ----------------------------------------------------------------------------
-- Compare success rates between decision sources

SELECT 
    scp.ScpDecisionSrc as decision_source,
    COUNT(*) as total_completed,
    
    -- Wallet extraction success
    SUM(CASE WHEN EXISTS (SELECT 1 FROM WalletInteractions wi WHERE wi.WiScpKey = scp.ScpKey) 
        THEN 1 ELSE 0 END) as found_wallets,
    ROUND(SUM(CASE WHEN EXISTS (SELECT 1 FROM WalletInteractions wi WHERE wi.WiScpKey = scp.ScpKey) 
        THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 2) as wallet_success_pct,
    
    -- Processing efficiency
    SUM(CASE WHEN scp.ScpNeedsTx = 0 THEN 1 ELSE 0 END) as single_pass,
    ROUND(SUM(CASE WHEN scp.ScpNeedsTx = 0 THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 2) as single_pass_pct,
    
    -- Average processing time
    ROUND(AVG(TIMESTAMPDIFF(SECOND, scp.ScpCreatedAt, scp.ScpCompletedAt)), 2) as avg_seconds
    
FROM SideCarProcess scp
WHERE scp.ScpState = 'completed'
  AND scp.ScpDecisionSrc IS NOT NULL
GROUP BY scp.ScpDecisionSrc
ORDER BY total_completed DESC;

/* Expected output:
decision_source | total_completed | found_wallets | wallet_success_pct | single_pass | single_pass_pct | avg_seconds
abi            | 15000          | 14500         | 96.67%            | 14700       | 98.00%         | 2.50
heuristics     | 4500           | 500           | 11.11%            | 4500        | 100.00%        | 1.80
manual         | 492            | 480           | 97.56%            | 490         | 99.59%         | 2.30

Interpretation:
- ABI: High wallet success (96%+), mostly single-pass
- Heuristics: Low wallet success (intentional - these are skip events)
- Manual: Very high success (carefully curated)
*/


-- ----------------------------------------------------------------------------
-- 12. CROSS-METHOD COMPARISON MATRIX
-- ----------------------------------------------------------------------------
-- Comprehensive comparison of all completion methods

SELECT 
    'Total Completed' as metric,
    SUM(CASE WHEN ScpDecisionSrc = 'abi' THEN 1 ELSE 0 END) as via_abi,
    SUM(CASE WHEN ScpDecisionSrc = 'heuristics' THEN 1 ELSE 0 END) as via_heuristics,
    SUM(CASE WHEN ScpDecisionSrc = 'manual' THEN 1 ELSE 0 END) as via_manual
FROM SideCarProcess
WHERE ScpState = 'completed'

UNION ALL

SELECT 
    'With Wallets',
    SUM(CASE WHEN ScpDecisionSrc = 'abi' 
             AND EXISTS (SELECT 1 FROM WalletInteractions wi WHERE wi.WiScpKey = ScpKey) 
        THEN 1 ELSE 0 END),
    SUM(CASE WHEN ScpDecisionSrc = 'heuristics' 
             AND EXISTS (SELECT 1 FROM WalletInteractions wi WHERE wi.WiScpKey = ScpKey) 
        THEN 1 ELSE 0 END),
    SUM(CASE WHEN ScpDecisionSrc = 'manual' 
             AND EXISTS (SELECT 1 FROM WalletInteractions wi WHERE wi.WiScpKey = ScpKey) 
        THEN 1 ELSE 0 END)
FROM SideCarProcess
WHERE ScpState = 'completed'

UNION ALL

SELECT 
    'Decode Only',
    SUM(CASE WHEN ScpDecisionSrc = 'abi' AND ScpNeedsTx = 0 THEN 1 ELSE 0 END),
    SUM(CASE WHEN ScpDecisionSrc = 'heuristics' AND ScpNeedsTx = 0 THEN 1 ELSE 0 END),
    SUM(CASE WHEN ScpDecisionSrc = 'manual' AND ScpNeedsTx = 0 THEN 1 ELSE 0 END)
FROM SideCarProcess
WHERE ScpState = 'completed'

UNION ALL

SELECT 
    'Needed TX Fetch',
    SUM(CASE WHEN ScpDecisionSrc = 'abi' AND ScpNeedsTx = 1 THEN 1 ELSE 0 END),
    SUM(CASE WHEN ScpDecisionSrc = 'heuristics' AND ScpNeedsTx = 1 THEN 1 ELSE 0 END),
    SUM(CASE WHEN ScpDecisionSrc = 'manual' AND ScpNeedsTx = 1 THEN 1 ELSE 0 END)
FROM SideCarProcess
WHERE ScpState = 'completed'

UNION ALL

SELECT 
    'Needed Trace',
    SUM(CASE WHEN ScpDecisionSrc = 'abi' AND ScpNeedsTrace = 1 THEN 1 ELSE 0 END),
    SUM(CASE WHEN ScpDecisionSrc = 'heuristics' AND ScpNeedsTrace = 1 THEN 1 ELSE 0 END),
    SUM(CASE WHEN ScpDecisionSrc = 'manual' AND ScpNeedsTrace = 1 THEN 1 ELSE 0 END)
FROM SideCarProcess
WHERE ScpState = 'completed';

/* Expected output:
metric              | via_abi | via_heuristics | via_manual
Total Completed     | 15000   | 4500          | 492
With Wallets        | 14500   | 500           | 480
Decode Only         | 14700   | 4500          | 490
Needed TX Fetch     | 298     | 0             | 2
Needed Trace        | 2       | 0             | 0

Interpretation - Clear comparison across all methods:
- ABI dominates completion count and wallet extraction
- Heuristics mainly for skip events (low wallet rate)
- Manual is small but highly effective
*/


-- ----------------------------------------------------------------------------
-- 13. TEMPORAL COMPLETION ANALYSIS
-- ----------------------------------------------------------------------------
-- When were rows completed? (timing analysis)

SELECT 
    DATE(ScpCompletedAt) as completion_date,
    COUNT(*) as completed_count,
    SUM(CASE WHEN ScpNeedsTx = 0 THEN 1 ELSE 0 END) as decode_only,
    SUM(CASE WHEN ScpNeedsTx = 1 THEN 1 ELSE 0 END) as with_tx,
    AVG(TIMESTAMPDIFF(SECOND, ScpCreatedAt, ScpCompletedAt)) as avg_process_seconds,
    (SELECT COUNT(*) FROM WalletInteractions wi 
     JOIN SideCarProcess s ON s.ScpKey = wi.WiScpKey 
     WHERE DATE(s.ScpCompletedAt) = DATE(ScpCompletedAt)) as wallet_interactions_created
FROM SideCarProcess
WHERE ScpState = 'completed'
  AND ScpCompletedAt IS NOT NULL
GROUP BY DATE(ScpCompletedAt)
ORDER BY completion_date DESC
LIMIT 30;

/* Shows daily completion trends and processing efficiency over time */


-- ============================================================================
-- SUMMARY: KEY RATIO INSIGHTS
-- ============================================================================

SELECT 
    'COMPLETION METHOD RATIOS' as analysis_type,
    CONCAT(
        'ABI: ', ROUND(SUM(CASE WHEN ScpDecisionSrc = 'abi' THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 1), '% | ',
        'Heuristics: ', ROUND(SUM(CASE WHEN ScpDecisionSrc = 'heuristics' THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 1), '% | ',
        'Manual: ', ROUND(SUM(CASE WHEN ScpDecisionSrc = 'manual' THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 1), '%'
    ) as ratio
FROM SideCarProcess
WHERE ScpState = 'completed'

UNION ALL

SELECT 
    'PROCESSING STAGE RATIOS',
    CONCAT(
        'Decode Only: ', ROUND(SUM(CASE WHEN ScpNeedsTx = 0 AND ScpNeedsTrace = 0 THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 1), '% | ',
        'With TX: ', ROUND(SUM(CASE WHEN ScpNeedsTx = 1 THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 1), '% | ',
        'With Trace: ', ROUND(SUM(CASE WHEN ScpNeedsTrace = 1 THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 1), '%'
    )
FROM SideCarProcess
WHERE ScpState = 'completed'

UNION ALL

SELECT 
    'WALLET SOURCE RATIOS',
    CONCAT(
        'Event Args: ', ROUND(SUM(CASE WHEN WiSource = 'event_args' THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 1), '% | ',
        'TX From: ', ROUND(SUM(CASE WHEN WiSource = 'tx_from' THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 1), '% | ',
        'Router: ', ROUND(SUM(CASE WHEN WiSource = 'router_input' THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 1), '% | ',
        'Trace: ', ROUND(SUM(CASE WHEN WiSource = 'trace' THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 1), '%'
    )
FROM WalletInteractions

UNION ALL

SELECT 
    'CONFIDENCE DISTRIBUTION',
    CONCAT(
        'High (100): ', ROUND(SUM(CASE WHEN WiConfidence = 100 THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 1), '% | ',
        'Medium (80-90): ', ROUND(SUM(CASE WHEN WiConfidence BETWEEN 80 AND 90 THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 1), '% | ',
        'Low (<80): ', ROUND(SUM(CASE WHEN WiConfidence < 80 THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 1), '%'
    )
FROM WalletInteractions;

/* Expected output:
analysis_type              | ratio
COMPLETION METHOD RATIOS   | ABI: 75.0% | Heuristics: 22.5% | Manual: 2.5%
PROCESSING STAGE RATIOS    | Decode Only: 80.0% | With TX: 19.0% | With Trace: 1.0%
WALLET SOURCE RATIOS       | Event Args: 80.0% | TX From: 14.3% | Router: 5.1% | Trace: 0.6%
CONFIDENCE DISTRIBUTION    | High (100): 80.0% | Medium (80-90): 19.4% | Low (<80): 0.6%

KEY INSIGHTS:
- 75% completed via ABI (direct analysis)
- 80% completed in single decode pass (efficient)
- 80% wallets from event args (best quality)
- 80% high confidence (reliable data)
*/