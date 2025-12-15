-- ============================================================================
-- ONE-LINE WALLET EXTRACTION VALIDATION
-- ============================================================================
-- Copy/paste this single query for instant health check
-- Runtime: ~5 seconds
-- ============================================================================

SELECT 
    -- Completion metrics
    COUNT(*) as total_rows,
    SUM(CASE WHEN ScpState = 'completed' THEN 1 ELSE 0 END) as completed,
    ROUND(SUM(CASE WHEN ScpState = 'completed' THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 2) as completion_pct,
    
    -- Wallet extraction metrics
    (SELECT COUNT(DISTINCT WiScpKey) FROM WalletInteractions) as rows_with_wallets,
    (SELECT COUNT(*) FROM WalletInteractions) as total_interactions,
    (SELECT COUNT(DISTINCT WiWallet) FROM WalletInteractions) as unique_wallets,
    ROUND((SELECT COUNT(DISTINCT WiScpKey) FROM WalletInteractions) * 100.0 / 
          SUM(CASE WHEN ScpState = 'completed' THEN 1 ELSE 0 END), 2) as wallet_coverage_pct,
    
    -- Problem detection
    SUM(CASE WHEN ScpState IN ('pending','need_decode','need_fetch_tx','need_tx_proc','need_fetch_trace',
                                'work_decode','work_fetch_tx','work_tx_proc','work_fetch_trace') 
        THEN 1 ELSE 0 END) as stuck_or_working,
    SUM(CASE WHEN ScpState = 'failed' THEN 1 ELSE 0 END) as failed,
    
    -- Overall status
    CASE 
        WHEN SUM(CASE WHEN ScpState IN ('pending','need_decode','need_fetch_tx','need_tx_proc',
                                         'work_decode','work_fetch_tx','work_tx_proc') 
                 THEN 1 ELSE 0 END) > 0 
            THEN '❌ HAS STUCK ROWS'
        WHEN ROUND(SUM(CASE WHEN ScpState = 'completed' THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 2) < 99 
            THEN '⚠️ LOW COMPLETION'
        WHEN (SELECT COUNT(DISTINCT WiScpKey) FROM WalletInteractions) * 100.0 / 
             NULLIF(SUM(CASE WHEN ScpState = 'completed' THEN 1 ELSE 0 END), 0) < 50 
            THEN '⚠️ LOW WALLET RATE'
        WHEN (SELECT COUNT(*) FROM WalletInteractions WHERE WiWallet IS NULL OR LENGTH(WiWallet) != 20) > 0
            THEN '❌ INVALID WALLETS'
        ELSE '✅ HEALTHY'
    END as status
FROM SideCarProcess;


-- ============================================================================
-- EXPECTED OUTPUT (Healthy System)
-- ============================================================================
/*
total_rows | completed | completion_pct | rows_with_wallets | total_interactions | unique_wallets | wallet_coverage_pct | stuck_or_working | failed | status
20000      | 19992     | 99.96         | 16500            | 35000             | 7500          | 82.54              | 0               | 0      | ✅ HEALTHY
*/


-- ============================================================================
-- INTERPRETATION
-- ============================================================================
/*
✅ HEALTHY:
- completion_pct: 99%+
- wallet_coverage_pct: 70%+
- stuck_or_working: 0
- status: ✅ HEALTHY

❌ PROBLEMS:
- stuck_or_working > 0 → Run: SELECT * FROM SideCarProcess WHERE ScpState LIKE 'need_%' OR ScpState LIKE 'work_%';
- completion_pct < 99% → Check failed rows: SELECT * FROM SideCarProcess WHERE ScpState = 'failed';
- wallet_coverage_pct < 50% → Check skipped: SELECT ScpEventName, COUNT(*) FROM SideCarProcess WHERE ScpState='completed' AND ScpSkip=1 GROUP BY ScpEventName;
- status = '❌ INVALID WALLETS' → Run: SELECT * FROM WalletInteractions WHERE WiWallet IS NULL OR LENGTH(WiWallet) != 20;
*/


-- ============================================================================
-- ALTERNATE: COLOR-CODED STATUS REPORT
-- ============================================================================
-- More visual, same information

SELECT 
    '📊 COMPLETION' as category,
    CONCAT(completed, '/', total, ' rows') as metric,
    CONCAT(ROUND(completed * 100.0 / total, 2), '%') as percentage,
    CASE WHEN completed * 100.0 / total >= 99 THEN '✅' ELSE '❌' END as status
FROM (
    SELECT 
        COUNT(*) as total,
        SUM(CASE WHEN ScpState = 'completed' THEN 1 ELSE 0 END) as completed
    FROM SideCarProcess
) c

UNION ALL

SELECT 
    '💼 WALLET EXTRACTION',
    CONCAT(with_wallets, '/', completed, ' rows'),
    CONCAT(ROUND(with_wallets * 100.0 / completed, 2), '%'),
    CASE WHEN with_wallets * 100.0 / completed >= 70 THEN '✅' ELSE '⚠️' END
FROM (
    SELECT 
        (SELECT COUNT(*) FROM SideCarProcess WHERE ScpState = 'completed') as completed,
        (SELECT COUNT(DISTINCT WiScpKey) FROM WalletInteractions) as with_wallets
) w

UNION ALL

SELECT 
    '🔢 TOTAL INTERACTIONS',
    CONCAT(total_int, ' interactions'),
    CONCAT(unique_w, ' unique wallets'),
    CASE WHEN total_int > 0 THEN '✅' ELSE '❌' END
FROM (
    SELECT 
        (SELECT COUNT(*) FROM WalletInteractions) as total_int,
        (SELECT COUNT(DISTINCT WiWallet) FROM WalletInteractions) as unique_w
) i

UNION ALL

SELECT 
    '⚠️ STUCK/WORKING',
    CONCAT(stuck, ' rows'),
    CASE WHEN stuck > 0 THEN 'Review Required' ELSE 'None' END,
    CASE WHEN stuck = 0 THEN '✅' ELSE '❌' END
FROM (
    SELECT SUM(CASE WHEN ScpState NOT IN ('completed','skipped','failed') THEN 1 ELSE 0 END) as stuck
    FROM SideCarProcess
) s

UNION ALL

SELECT 
    '❌ FAILED',
    CONCAT(failed, ' rows'),
    CASE WHEN failed > 0 THEN 'Review Errors' ELSE 'None' END,
    CASE WHEN failed = 0 THEN '✅' WHEN failed < 10 THEN '⚠️' ELSE '❌' END
FROM (
    SELECT SUM(CASE WHEN ScpState = 'failed' THEN 1 ELSE 0 END) as failed
    FROM SideCarProcess
) f;

/*
Expected output:
category              | metric              | percentage            | status
📊 COMPLETION         | 19992/20000 rows   | 99.96%               | ✅
💼 WALLET EXTRACTION  | 16500/19992 rows   | 82.54%               | ✅
🔢 TOTAL INTERACTIONS | 35000 interactions | 7500 unique wallets  | ✅
⚠️ STUCK/WORKING      | 0 rows             | None                 | ✅
❌ FAILED             | 0 rows             | None                 | ✅
*/


-- ============================================================================
-- COPY/PASTE THESE FOR COMMON SCENARIOS
-- ============================================================================

-- If stuck_or_working > 0, find the stuck rows:
-- SELECT ScpKey, ScpState, ScpQueue, ScpGtlAddress, ScpEventName, ScpClaimedBy, ScpClaimedAt 
-- FROM SideCarProcess 
-- WHERE ScpState IN ('need_decode','need_fetch_tx','need_tx_proc','work_decode','work_fetch_tx','work_tx_proc')
-- ORDER BY ScpClaimedAt DESC NULLS FIRST
-- LIMIT 20;

-- If wallet_coverage_pct is low, check why:
-- SELECT ScpSkip, ScpLikelyWallet, ScpHasAddr, COUNT(*) as count
-- FROM SideCarProcess
-- WHERE ScpState = 'completed' AND NOT EXISTS (SELECT 1 FROM WalletInteractions WHERE WiScpKey = ScpKey)
-- GROUP BY ScpSkip, ScpLikelyWallet, ScpHasAddr
-- ORDER BY count DESC;

-- If there are failed rows, check errors:
-- SELECT ScpLastError, COUNT(*) as count, GROUP_CONCAT(DISTINCT ScpKey ORDER BY ScpKey LIMIT 5) as sample_keys
-- FROM SideCarProcess
-- WHERE ScpState = 'failed'
-- GROUP BY ScpLastError
-- ORDER BY count DESC;