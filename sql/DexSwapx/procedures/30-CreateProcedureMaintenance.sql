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

