CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_sidecar_eventheuristics_backfill`(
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