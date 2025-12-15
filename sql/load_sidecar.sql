DELIMITER //

DROP PROCEDURE IF EXISTS sp_load_sidecar_from_gtl//
CREATE PROCEDURE sp_load_sidecar_from_gtl (
    IN p_batch_size BIGINT,
    IN p_start_key  BIGINT,
    IN p_end_key    BIGINT
)
BEGIN
    DECLARE v_min BIGINT; DECLARE v_max BIGINT;
    DECLARE v_last BIGINT; DECLARE v_chunk_end BIGINT;

    SELECT COALESCE(p_start_key, MIN(GtlKey))
      INTO v_min FROM GetTxLogs
     WHERE GtlTxHash IS NOT NULL AND GtlAddress IS NOT NULL
       AND GtlBlockNumber IS NOT NULL AND GtlLogIndex IS NOT NULL;

    SELECT COALESCE(p_end_key, MAX(GtlKey)) INTO v_max FROM GetTxLogs;

    IF v_min IS NULL OR v_max IS NULL OR v_min > v_max THEN
        SELECT 'No eligible rows to load.' AS msg;
    ELSE
        IF p_batch_size IS NULL OR p_batch_size <= 0 THEN SET p_batch_size := 500000; END IF;

        SET @u := @@unique_checks; SET @f := @@foreign_key_checks;
        SET SESSION unique_checks = 0; SET SESSION foreign_key_checks = 0;

        SET v_last := v_min - 1;
        WHILE v_last < v_max DO
            SET v_chunk_end := LEAST(v_last + p_batch_size, v_max);
            START TRANSACTION;
            INSERT IGNORE INTO SideCarProcess (
                ScpGtlKey, ScpGtlAddressBin, ScpGtlBlockNumber,
                ScpGtlTxHashBin, ScpGtlLogIndex, ScpGtlTopic0Bin,
                ScpGtlTopic1Bin, ScpGtlTopic2Bin, ScpGtlTopic3Bin,
                ScpGtlRemoved, ScpState, ScpQueue
            )
            SELECT g.GtlKey, g.GtlAddress, g.GtlBlockNumber,
                   UNHEX(SUBSTR(g.GtlTxHash, 3)), g.GtlLogIndex,
                   COALESCE(g.GtlTopic0, UNHEX('0000000000000000000000000000000000000000000000000000000000000000')),
                   g.GtlTopic1, g.GtlTopic2, g.GtlTopic3,
                   COALESCE(g.GtlRemoved, 0),
                   'pending',
                   CASE WHEN g.GtlTopic0 IN (
                        UNHEX('ddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef'),
                        UNHEX('d78ad95fa46c994b6551d0da85fc275fe613ce37657fb8d5e3d130840159d822')
                   ) THEN 10 ELSE 20 END
            FROM GetTxLogs g
            WHERE g.GtlKey > v_last AND g.GtlKey <= v_chunk_end
              AND g.GtlTxHash IS NOT NULL AND g.GtlAddress IS NOT NULL
              AND g.GtlBlockNumber IS NOT NULL AND g.GtlLogIndex IS NOT NULL
            ORDER BY g.GtlKey;
            COMMIT;
            SET v_last := v_chunk_end;
        END WHILE;

        SET SESSION unique_checks = @u; SET SESSION foreign_key_checks = @f;
        SELECT '✅ Finished loading SideCarProcess.' AS msg;
    END IF;
END//
DELIMITER ;
