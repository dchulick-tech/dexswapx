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
