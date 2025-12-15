USE DexSwapx;

-- DROP TABLE SideCarProcess;
DROP TABLE SideCarProcess;

CREATE TABLE SideCarProcess (
  -- Identity
  ScpKey              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  ScpGtlKey           BIGINT UNSIGNED NOT NULL,   -- 1:1 with GetTxLogs.GtlKey

  -- Core log fields (binary = source of truth)
  ScpGtlAddressBin    BINARY(20) NOT NULL,
  ScpGtlBlockNumber   INT UNSIGNED NOT NULL,
  ScpGtlTxHashBin     BINARY(32) NOT NULL,
  ScpGtlLogIndex      INT UNSIGNED NOT NULL,
  ScpGtlTopic0Bin     BINARY(32) NOT NULL,
  ScpGtlRemoved       TINYINT NOT NULL DEFAULT 0,

  -- Readable virtuals (don’t index unless you filter by strings)
  ScpGtlAddress CHAR(42)
      CHARACTER SET ascii COLLATE ascii_bin
      AS (LOWER(CONCAT('0x', HEX(ScpGtlAddressBin)))) VIRTUAL,
  ScpGtlTxHash  CHAR(66)
      CHARACTER SET ascii COLLATE ascii_bin
      AS (LOWER(CONCAT('0x', HEX(ScpGtlTxHashBin)))) VIRTUAL,
  ScpGtlTopic0  CHAR(66)
      CHARACTER SET ascii COLLATE ascii_bin
      AS (LOWER(CONCAT('0x', HEX(ScpGtlTopic0Bin)))) VIRTUAL,

  -- Optional topics
  ScpGtlTopic1Bin VARBINARY(32) NULL,
  ScpGtlTopic2Bin VARBINARY(32) NULL,
  ScpGtlTopic3Bin VARBINARY(32) NULL,

  -- Triage/workflow
  ScpClass            TINYINT UNSIGNED NULL,
  ScpHasAddrField     TINYINT NOT NULL DEFAULT 0,
  ScpLikelyWallet     TINYINT NOT NULL DEFAULT 0,
  ScpSkip             TINYINT NOT NULL DEFAULT 0,
  ScpQueue            INT UNSIGNED NOT NULL DEFAULT 0,
  ScpState            VARCHAR(16) CHARACTER SET ascii COLLATE ascii_bin NOT NULL DEFAULT 'pending',
  ScpNeedsTrace       TINYINT NOT NULL DEFAULT 0,

  -- Worker claim/retry
  ScpClaimedBy        VARCHAR(64) NULL,
  ScpClaimedAt        TIMESTAMP NULL,
  ScpAttempts         SMALLINT UNSIGNED NOT NULL DEFAULT 0,
  ScpLastError        VARCHAR(255) NULL,

  -- Audit
  ScpCreatedAt        TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  ScpUpdatedAt        TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

  -- Keys & indexes
  PRIMARY KEY (ScpKey),

  -- Dedupe/identity (both are useful)
  UNIQUE KEY uk_scp_gtlkey     (ScpGtlKey),
  UNIQUE KEY uk_scp_txlog_bin  (ScpGtlTxHashBin, ScpGtlLogIndex),

  -- Hot-path indexes
  INDEX idx_scp_lane_state     (ScpQueue, ScpSkip, ScpState, ScpGtlBlockNumber, ScpGtlLogIndex),
  INDEX idx_scp_claim          (ScpState, ScpClaimedBy, ScpClaimedAt),
  INDEX idx_scp_topic0_bin     (ScpGtlTopic0Bin),
  INDEX idx_scp_address_bin    (ScpGtlAddressBin),
  INDEX idx_scp_txhash_bin     (ScpGtlTxHashBin),

  -- Optional (enable if you filter by these)
  INDEX idx_scp_topic1_bin     (ScpGtlTopic1Bin),
  INDEX idx_scp_topic2_bin     (ScpGtlTopic2Bin),
  INDEX idx_scp_topic3_bin     (ScpGtlTopic3Bin)

) ENGINE=InnoDB ROW_FORMAT=DYNAMIC;
