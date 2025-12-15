-- ============================================================================
-- SQL Validation Queries for Completed Wallet Extraction Rows
-- ============================================================================
-- Purpose: Validate that completed rows actually have wallets extracted
-- No code required - pure SQL verification
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. BASIC COMPLETION CHECK
-- ----------------------------------------------------------------------------
-- Verify overall completion status

SELECT 
    ScpState,
    COUNT(*) as count,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2) as percentage
FROM SideCarProcess
GROUP BY ScpState
ORDER BY 
    CASE ScpState
        WHEN 'completed' THEN 1
        WHEN 'skipped' THEN 2
        WHEN 'failed' THEN 3
        WHEN 'pending' THEN 4
        ELSE 5
    END;

-- Expected output:
-- completed | 19992 | 99.96%
-- need_*    | 0     | 0.00%
-- work_*    | 0     | 0.00%


-- ----------------------------------------------------------------------------
-- 2. COMPLETED ROWS MUST HAVE WALLETS OR VALID SKIP REASON
-- ----------------------------------------------------------------------------
-- Core validation: Completed rows should either have wallets OR be legitimately skipped

SELECT 
    'Completed with Wallets' as validation_check,
    COUNT(*) as count
FROM SideCarProcess scp
WHERE scp.ScpState = 'completed'
  AND EXISTS (
      SELECT 1 
      FROM WalletInteractions wi 
      WHERE wi.WiScpKey = scp.ScpKey
  )

UNION ALL

SELECT 
    'Completed without Wallets (Should be Skipped)' as validation_check,
    COUNT(*) as count
FROM SideCarProcess scp
WHERE scp.ScpState = 'completed'
  AND scp.ScpSkip = 0  -- Not marked as skip
  AND NOT EXISTS (
      SELECT 1 
      FROM WalletInteractions wi 
      WHERE wi.WiScpKey = scp.ScpKey
  );

-- Expected:
-- Completed with Wallets              | 15000-19000 (most rows)
-- Completed without Wallets (Skipped) | 0 (should be ZERO)


-- ----------------------------------------------------------------------------
-- 3. WALLET INTERACTION VALIDATION
-- ----------------------------------------------------------------------------
-- Verify that WalletInteractions table has data for completed rows

SELECT 
    scp.ScpState,
    COUNT(DISTINCT scp.ScpKey) as total_rows,
    COUNT(DISTINCT wi.WiScpKey) as rows_with_wallets,
    COUNT(DISTINCT wi.WiKey) as total_wallet_interactions,
    ROUND(COUNT(DISTINCT wi.WiScpKey) * 100.0 / COUNT(DISTINCT scp.ScpKey), 2) as coverage_pct
FROM SideCarProcess scp
LEFT JOIN WalletInteractions wi ON wi.WiScpKey = scp.ScpKey
WHERE scp.ScpState = 'completed'
GROUP BY scp.ScpState;

-- Expected:
-- completed | 19992 | 15000-19000 | 20000-50000 | 75-95%
-- (Not all completed rows need wallets if legitimately skipped)


-- ----------------------------------------------------------------------------
-- 4. VALIDATE NO PHANTOM COMPLETIONS
-- ----------------------------------------------------------------------------
-- Find completed rows that shouldn't be completed
-- (No decision made, no wallets found, no skip flag)

SELECT 
    scp.ScpKey,
    scp.ScpState,
    scp.ScpDecisionSrc,
    scp.ScpSkip,
    scp.ScpHasAddr,
    scp.ScpLikelyWallet,
    scp.ScpEventName,
    scp.ScpCompletedAt,
    COUNT(wi.WiKey) as wallet_count
FROM SideCarProcess scp
LEFT JOIN WalletInteractions wi ON wi.WiScpKey = scp.ScpKey
WHERE scp.ScpState = 'completed'
  AND scp.ScpDecisionSrc IS NULL  -- No decision made
  AND scp.ScpSkip = 0              -- Not marked for skip
  AND NOT EXISTS (
      SELECT 1 
      FROM WalletInteractions wi2 
      WHERE wi2.WiScpKey = scp.ScpKey
  )
GROUP BY scp.ScpKey, scp.ScpState, scp.ScpDecisionSrc, scp.ScpSkip, 
         scp.ScpHasAddr, scp.ScpLikelyWallet, scp.ScpEventName, scp.ScpCompletedAt;

-- Expected: 0 rows (should be EMPTY)
-- Any results indicate improper completion


-- ----------------------------------------------------------------------------
-- 5. WALLET QUALITY VALIDATION
-- ----------------------------------------------------------------------------
-- Verify wallet interactions have valid data

SELECT 
    'Total Wallet Interactions' as metric,
    COUNT(*) as count
FROM WalletInteractions

UNION ALL

SELECT 
    'Unique Wallets' as metric,
    COUNT(DISTINCT WiWallet) as count
FROM WalletInteractions

UNION ALL

SELECT 
    'Unique Pools' as metric,
    COUNT(DISTINCT WiPool) as count
FROM WalletInteractions

UNION ALL

SELECT 
    'Unique Transactions' as metric,
    COUNT(DISTINCT WiTxHash) as count
FROM WalletInteractions

UNION ALL

SELECT 
    'High Confidence (100)' as metric,
    COUNT(*) as count
FROM WalletInteractions
WHERE WiConfidence = 100

UNION ALL

SELECT 
    'Medium Confidence (80-90)' as metric,
    COUNT(*) as count
FROM WalletInteractions
WHERE WiConfidence BETWEEN 80 AND 90

UNION ALL

SELECT 
    'Low Confidence (<80)' as metric,
    COUNT(*) as count
FROM WalletInteractions
WHERE WiConfidence < 80;


-- ----------------------------------------------------------------------------
-- 6. EVENT-LEVEL VALIDATION
-- ----------------------------------------------------------------------------
-- Validate by event type (Swap/Mint/Burn should have wallets)

SELECT 
    scp.ScpEventName,
    COUNT(DISTINCT scp.ScpKey) as total_completed,
    COUNT(DISTINCT wi.WiScpKey) as with_wallets,
    COUNT(DISTINCT wi.WiKey) as total_interactions,
    ROUND(COUNT(DISTINCT wi.WiScpKey) * 100.0 / COUNT(DISTINCT scp.ScpKey), 2) as wallet_pct
FROM SideCarProcess scp
LEFT JOIN WalletInteractions wi ON wi.WiScpKey = scp.ScpKey
WHERE scp.ScpState = 'completed'
  AND scp.ScpEventName IS NOT NULL
GROUP BY scp.ScpEventName
ORDER BY total_completed DESC
LIMIT 20;

-- Expected high wallet_pct for:
-- Swap, Mint, Burn, Transfer events (should be >90%)


-- ----------------------------------------------------------------------------
-- 7. MISSING WALLETS ANALYSIS
-- ----------------------------------------------------------------------------
-- Find completed rows without wallets (potential issues)

SELECT 
    scp.ScpEventName,
    scp.ScpDecisionSrc,
    scp.ScpSkip,
    scp.ScpHasAddr,
    scp.ScpLikelyWallet,
    scp.ScpNoWalletReason,
    COUNT(*) as count
FROM SideCarProcess scp
WHERE scp.ScpState = 'completed'
  AND NOT EXISTS (
      SELECT 1 
      FROM WalletInteractions wi 
      WHERE wi.WiScpKey = scp.ScpKey
  )
GROUP BY scp.ScpEventName, scp.ScpDecisionSrc, scp.ScpSkip, 
         scp.ScpHasAddr, scp.ScpLikelyWallet, scp.ScpNoWalletReason
ORDER BY count DESC;

-- Review results:
-- - ScpSkip=1: Expected (intentionally skipped)
-- - ScpLikelyWallet=0: Expected (heuristics say no wallet)
-- - ScpHasAddr=0: Expected (event has no address fields)
-- - Others: May indicate issues


-- ----------------------------------------------------------------------------
-- 8. TRANSACTION COVERAGE VALIDATION
-- ----------------------------------------------------------------------------
-- Verify transaction metadata was fetched when needed

SELECT 
    'Rows Needing TX' as metric,
    COUNT(*) as count
FROM SideCarProcess
WHERE ScpState = 'completed'
  AND ScpNeedsTx = 1

UNION ALL

SELECT 
    'TX Metadata Cached' as metric,
    COUNT(DISTINCT ScpGtlTxHashBin) as count
FROM SideCarProcess
WHERE ScpState = 'completed'
  AND ScpNeedsTx = 1
  AND EXISTS (
      SELECT 1 
      FROM Transactions tx 
      WHERE tx.TxHash = ScpGtlTxHashBin
  );

-- Expected: Both counts should be equal


-- ----------------------------------------------------------------------------
-- 9. COMPLETION TIMESTAMP VALIDATION
-- ----------------------------------------------------------------------------
-- Verify completion timestamps are set

SELECT 
    'Completed with Timestamp' as check_type,
    COUNT(*) as count
FROM SideCarProcess
WHERE ScpState = 'completed'
  AND ScpCompletedAt IS NOT NULL

UNION ALL

SELECT 
    'Completed WITHOUT Timestamp' as check_type,
    COUNT(*) as count
FROM SideCarProcess
WHERE ScpState = 'completed'
  AND ScpCompletedAt IS NULL;

-- Expected:
-- Completed with Timestamp    | 19992
-- Completed WITHOUT Timestamp | 0


-- ----------------------------------------------------------------------------
-- 10. CROSS-TABLE CONSISTENCY CHECK
-- ----------------------------------------------------------------------------
-- Verify WalletInteractions references valid SideCarProcess rows

SELECT 
    'Valid WI References' as check_type,
    COUNT(*) as count
FROM WalletInteractions wi
WHERE EXISTS (
    SELECT 1 
    FROM SideCarProcess scp 
    WHERE scp.ScpKey = wi.WiScpKey
)

UNION ALL

SELECT 
    'Invalid WI References (Orphaned)' as check_type,
    COUNT(*) as count
FROM WalletInteractions wi
WHERE NOT EXISTS (
    SELECT 1 
    FROM SideCarProcess scp 
    WHERE scp.ScpKey = wi.WiScpKey
);

-- Expected:
-- Valid WI References          | 20000-50000 (all)
-- Invalid WI References        | 0 (should be ZERO)


-- ----------------------------------------------------------------------------
-- 11. WALLET DEDUPLICATION CHECK
-- ----------------------------------------------------------------------------
-- Verify no duplicate wallet interactions per transaction

SELECT 
    WiWallet,
    WiPool,
    WiTxHash,
    WiRole,
    COUNT(*) as duplicate_count
FROM WalletInteractions
GROUP BY WiWallet, WiPool, WiTxHash, WiRole
HAVING COUNT(*) > 1
ORDER BY duplicate_count DESC
LIMIT 20;

-- Expected: 0 rows (should be EMPTY due to UNIQUE constraint)


-- ----------------------------------------------------------------------------
-- 12. ADDRESS VALIDATION
-- ----------------------------------------------------------------------------
-- Verify wallet addresses are valid (not null, proper format)

SELECT 
    'Total Wallets' as metric,
    COUNT(*) as count
FROM WalletInteractions

UNION ALL

SELECT 
    'NULL Wallets' as metric,
    COUNT(*) as count
FROM WalletInteractions
WHERE WiWallet IS NULL

UNION ALL

SELECT 
    'Invalid Length (not 20 bytes)' as metric,
    COUNT(*) as count
FROM WalletInteractions
WHERE LENGTH(WiWallet) != 20

UNION ALL

SELECT 
    'Zero Address (0x000...000)' as metric,
    COUNT(*) as count
FROM WalletInteractions
WHERE WiWallet = UNHEX('0000000000000000000000000000000000000000');

-- Expected:
-- Total Wallets                | 20000+
-- NULL Wallets                 | 0
-- Invalid Length               | 0
-- Zero Address                 | 0


-- ----------------------------------------------------------------------------
-- 13. COMPREHENSIVE VALIDATION SUMMARY
-- ----------------------------------------------------------------------------
-- Single query with all key metrics

SELECT 
    'Total Rows' as metric,
    COUNT(*) as count,
    NULL as percentage
FROM SideCarProcess

UNION ALL

SELECT 
    'Completed Rows',
    COUNT(*),
    ROUND(COUNT(*) * 100.0 / (SELECT COUNT(*) FROM SideCarProcess), 2)
FROM SideCarProcess
WHERE ScpState = 'completed'

UNION ALL

SELECT 
    'Completed with Wallets',
    COUNT(DISTINCT scp.ScpKey),
    ROUND(COUNT(DISTINCT scp.ScpKey) * 100.0 / (SELECT COUNT(*) FROM SideCarProcess WHERE ScpState='completed'), 2)
FROM SideCarProcess scp
WHERE scp.ScpState = 'completed'
  AND EXISTS (SELECT 1 FROM WalletInteractions wi WHERE wi.WiScpKey = scp.ScpKey)

UNION ALL

SELECT 
    'Total Wallet Interactions',
    COUNT(*),
    NULL
FROM WalletInteractions

UNION ALL

SELECT 
    'Unique Wallets Found',
    COUNT(DISTINCT WiWallet),
    NULL
FROM WalletInteractions

UNION ALL

SELECT 
    'Unique Pools Analyzed',
    COUNT(DISTINCT WiPool),
    NULL
FROM WalletInteractions

UNION ALL

SELECT 
    'Pending/Need Work',
    COUNT(*),
    ROUND(COUNT(*) * 100.0 / (SELECT COUNT(*) FROM SideCarProcess), 2)
FROM SideCarProcess
WHERE ScpState IN ('pending', 'need_decode', 'need_fetch_tx', 'need_tx_proc', 'need_fetch_trace')

UNION ALL

SELECT 
    'Active Work (claimed)',
    COUNT(*),
    ROUND(COUNT(*) * 100.0 / (SELECT COUNT(*) FROM SideCarProcess), 2)
FROM SideCarProcess
WHERE ScpState IN ('work_decode', 'work_fetch_tx', 'work_tx_proc', 'work_fetch_trace')

UNION ALL

SELECT 
    'Skipped Rows',
    COUNT(*),
    ROUND(COUNT(*) * 100.0 / (SELECT COUNT(*) FROM SideCarProcess), 2)
FROM SideCarProcess
WHERE ScpState = 'skipped' OR ScpSkip = 1

UNION ALL

SELECT 
    'Failed Rows',
    COUNT(*),
    ROUND(COUNT(*) * 100.0 / (SELECT COUNT(*) FROM SideCarProcess), 2)
FROM SideCarProcess
WHERE ScpState = 'failed';


-- ============================================================================
-- EXPECTED HEALTHY RESULTS
-- ============================================================================
/*
Metric                          | Count    | Percentage
--------------------------------|----------|------------
Total Rows                      | 20000    | NULL
Completed Rows                  | 19992    | 99.96%
Completed with Wallets          | 15000+   | 75-95%
Total Wallet Interactions       | 30000+   | NULL
Unique Wallets Found            | 5000+    | NULL
Unique Pools Analyzed           | 50+      | NULL
Pending/Need Work               | 0        | 0.00%
Active Work (claimed)           | 0        | 0.00%
Skipped Rows                    | 0-1000   | 0-5%
Failed Rows                     | 0-10     | 0-0.05%

RED FLAGS:
- Pending/Need Work > 0 after completion
- Active Work > 0 after hours of idle
- Failed Rows > 100
- Completed with Wallets < 50%
*/


-- ============================================================================
-- QUICK VALIDATION ONE-LINER
-- ============================================================================
-- Run this single query for quick health check

SELECT 
    CONCAT('Completed: ', completed, ' (', 
           ROUND(completed * 100.0 / total, 2), '%)') as completion_status,
    CONCAT('With Wallets: ', with_wallets, ' (', 
           ROUND(with_wallets * 100.0 / completed, 2), '%)') as wallet_coverage,
    CONCAT('Total Interactions: ', interactions) as total_interactions,
    CONCAT('Stuck/Working: ', stuck) as potential_issues
FROM (
    SELECT 
        COUNT(*) as total,
        SUM(CASE WHEN ScpState = 'completed' THEN 1 ELSE 0 END) as completed,
        SUM(CASE WHEN ScpState = 'completed' 
                 AND EXISTS (SELECT 1 FROM WalletInteractions wi WHERE wi.WiScpKey = ScpKey) 
            THEN 1 ELSE 0 END) as with_wallets,
        (SELECT COUNT(*) FROM WalletInteractions) as interactions,
        SUM(CASE WHEN ScpState NOT IN ('completed', 'skipped', 'failed') THEN 1 ELSE 0 END) as stuck
    FROM SideCarProcess
) summary;

-- Expected output (one row):
-- Completed: 19992 (99.96%) | With Wallets: 15000 (75-95%) | Total Interactions: 30000+ | Stuck/Working: 0