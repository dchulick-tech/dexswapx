-- ============================================================================
-- QUICK SQL VALIDATION - Essential Checks Only
-- ============================================================================
-- Run these 5 queries to validate completed wallet extraction
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. OVERALL COMPLETION STATUS (30 seconds)
-- ----------------------------------------------------------------------------
SELECT 
    ScpState,
    COUNT(*) as count,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2) as pct
FROM SideCarProcess
GROUP BY ScpState
ORDER BY count DESC;

/* Expected:
   completed | 19992 | 99.96%
   pending   | 0     | 0.00%
   
 ❌ RED FLAG: Any pending|need_*|work_* rows > 0
*/


-- ----------------------------------------------------------------------------
-- 2. WALLET EXTRACTION SUCCESS RATE (30 seconds)
-- ----------------------------------------------------------------------------
SELECT 
    COUNT(DISTINCT scp.ScpKey) as total_completed,
    COUNT(DISTINCT wi.WiScpKey) as rows_with_wallets,
    COUNT(wi.WiKey) as total_interactions,
    ROUND(COUNT(DISTINCT wi.WiScpKey) * 100.0 / COUNT(DISTINCT scp.ScpKey), 2) as coverage_pct
FROM SideCarProcess scp
LEFT JOIN WalletInteractions wi ON wi.WiScpKey = scp.ScpKey
WHERE scp.ScpState = 'completed';

/* Expected:
   total_completed | rows_with_wallets | total_interactions | coverage_pct
   19992          | 15000-18000       | 25000-45000       | 75-90%
   
   ❌ RED FLAG: coverage_pct < 50%
*/


-- ----------------------------------------------------------------------------
-- 3. INVALID COMPLETIONS (1 minute)
-- ----------------------------------------------------------------------------
-- Rows marked completed but have NO wallets AND NO valid skip reason
SELECT 
    COUNT(*) as invalid_completions,
    GROUP_CONCAT(DISTINCT ScpEventName) as event_types
FROM SideCarProcess scp
WHERE scp.ScpState = 'completed'
  AND scp.ScpSkip = 0                    -- NOT marked for skip
  AND scp.ScpDecisionSrc IS NOT NULL     -- Decision was made
  AND scp.ScpLikelyWallet != 0           -- Heuristics said wallet possible
  AND NOT EXISTS (
      SELECT 1 FROM WalletInteractions wi WHERE wi.WiScpKey = scp.ScpKey
  );

/* Expected:
   invalid_completions | event_types
   0                  | NULL
   
   ❌ RED FLAG: Any rows found (should be 0)
*/


-- ----------------------------------------------------------------------------
-- 4. DATA QUALITY CHECK (30 seconds)
-- ----------------------------------------------------------------------------
SELECT 
    'Wallet Interactions' as metric,
    COUNT(*) as total,
    COUNT(DISTINCT WiWallet) as unique_wallets,
    COUNT(DISTINCT WiPool) as unique_pools,
    COUNT(DISTINCT WiTxHash) as unique_txs
FROM WalletInteractions

UNION ALL

SELECT 
    'High Confidence (100)',
    COUNT(*),
    NULL,
    NULL,
    NULL
FROM WalletInteractions
WHERE WiConfidence = 100

UNION ALL

SELECT 
    'Invalid/NULL Wallets',
    COUNT(*),
    NULL,
    NULL,
    NULL
FROM WalletInteractions
WHERE WiWallet IS NULL OR LENGTH(WiWallet) != 20;

/* Expected:
   Wallet Interactions     | 25000+ | 5000+ | 50+ | 10000+
   High Confidence (100)   | 20000+ | -     | -   | -
   Invalid/NULL Wallets    | 0      | -     | -   | -
   
   ❌ RED FLAG: Invalid/NULL Wallets > 0
*/


-- ----------------------------------------------------------------------------
-- 5. SINGLE-QUERY HEALTH CHECK (10 seconds)
-- ----------------------------------------------------------------------------
SELECT 
    CONCAT(completed, ' / ', total, ' (', 
           ROUND(completed * 100.0 / total, 2), '%)') as completion,
    CONCAT(with_wallets, ' (', 
           ROUND(with_wallets * 100.0 / completed, 2), '%)') as wallet_coverage,
    interactions as total_wallets,
    unique_wallets as unique_wallets,
    stuck as stuck_rows,
    CASE 
        WHEN stuck > 0 THEN '❌ STUCK ROWS'
        WHEN completed * 100.0 / total < 99 THEN '⚠️ LOW COMPLETION'
        WHEN with_wallets * 100.0 / completed < 50 THEN '⚠️ LOW WALLET RATE'
        ELSE '✅ HEALTHY'
    END as status
FROM (
    SELECT 
        COUNT(*) as total,
        SUM(CASE WHEN ScpState = 'completed' THEN 1 ELSE 0 END) as completed,
        SUM(CASE WHEN ScpState = 'completed' 
                 AND EXISTS (SELECT 1 FROM WalletInteractions wi WHERE wi.WiScpKey = ScpKey) 
            THEN 1 ELSE 0 END) as with_wallets,
        (SELECT COUNT(*) FROM WalletInteractions) as interactions,
        (SELECT COUNT(DISTINCT WiWallet) FROM WalletInteractions) as unique_wallets,
        SUM(CASE WHEN ScpState IN ('pending','need_decode','need_fetch_tx','need_tx_proc',
                                    'work_decode','work_fetch_tx','work_tx_proc') 
            THEN 1 ELSE 0 END) as stuck
    FROM SideCarProcess
) s;

/* Expected:
   completion              | wallet_coverage | total_wallets | unique_wallets | stuck_rows | status
   19992/20000 (99.96%)   | 15000 (75-90%)  | 30000        | 6000          | 0          | ✅ HEALTHY
   
   ❌ RED FLAGS:
   - stuck_rows > 0
   - completion < 99%
   - wallet_coverage < 50%
*/


-- ============================================================================
-- BONUS: PROBLEM DIAGNOSIS
-- ============================================================================
-- Run this only if status is not HEALTHY

SELECT 
    'Issue' as problem_type,
    ScpState,
    ScpQueue,
    COUNT(*) as count,
    GROUP_CONCAT(DISTINCT ScpEventName) as events,
    GROUP_CONCAT(DISTINCT ScpKey ORDER BY ScpKey) as sample_keys
FROM SideCarProcess
WHERE ScpState NOT IN ('completed', 'skipped', 'failed')
GROUP BY ScpState, ScpQueue
ORDER BY count DESC;

/* This shows:
   - Which states have stuck rows
   - What queues they're in
   - Sample keys for investigation
*/


-- ============================================================================
-- INTERPRETATION GUIDE
-- ============================================================================
/*
✅ HEALTHY SYSTEM:
- Completion: 99%+
- Wallet Coverage: 70%+ (depends on pool types)
- Stuck Rows: 0
- Invalid Wallets: 0

⚠️ WARNING SIGNS:
- Completion: 95-99% (minor issues)
- Wallet Coverage: 50-70% (check event types)
- Stuck Rows: 1-10 (may self-heal)

❌ CRITICAL ISSUES:
- Completion: < 95%
- Wallet Coverage: < 50%
- Stuck Rows: > 10
- Invalid Wallets: > 0

COMMON CAUSES:
1. Stuck Rows → Queue mismatch or orphaned work states
2. Low Wallet Coverage → Many skipped events or missing TX data
3. Invalid Completions → Logic bug in finalization
4. Invalid Wallets → Data corruption or filtering issue
*/