-- HarvestWallets schema for harvest_wallet_runner.py
CREATE DATABASE IF NOT EXISTS `HarvestWallets`
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_0900_ai_ci;
USE `HarvestWallets`;

-- 1) Blocks (one row per block)
CREATE TABLE IF NOT EXISTS `Blocks` (
  `BlockNumber`        INT UNSIGNED NOT NULL,
  `Hash`               VARBINARY(32) NOT NULL,
  `ParentHash`         VARBINARY(32) NOT NULL,
  `Timestamp`          INT UNSIGNED NOT NULL,
  `Miner`              VARBINARY(20) NULL,
  `GasUsed`            BIGINT UNSIGNED NULL,
  `GasLimit`           BIGINT UNSIGNED NULL,
  `BaseFeePerGas`      BIGINT UNSIGNED NULL,
  `TxCount`            INT UNSIGNED NULL,
  PRIMARY KEY (`BlockNumber`),
  UNIQUE KEY `ux_blocks_hash` (`Hash`),
  KEY `ix_blocks_timestamp` (`Timestamp`)
) ENGINE=InnoDB;

-- 2) Transactions (authoritative tx objects)
CREATE TABLE IF NOT EXISTS `Transactions` (
  `TxHash`                 VARBINARY(32) NOT NULL,
  `BlockNumber`            INT UNSIGNED NOT NULL,
  `TxIndex`                INT UNSIGNED NOT NULL,
  `FromAddress`            VARBINARY(20) NOT NULL,
  `ToAddress`              VARBINARY(20) NULL,          -- null for contract creation
  `ValueWei`               DECIMAL(38,0) NOT NULL DEFAULT 0,
  `Nonce`                  BIGINT UNSIGNED NULL,
  `Gas`                    BIGINT UNSIGNED NULL,
  `GasPrice`               BIGINT UNSIGNED NULL,        -- legacy
  `MaxFeePerGas`           BIGINT UNSIGNED NULL,        -- EIP-1559
  `MaxPriorityFeePerGas`   BIGINT UNSIGNED NULL,        -- EIP-1559
  `Type`                   TINYINT UNSIGNED NULL,       -- tx type (0/1/2…)
  `ChainId`                BIGINT UNSIGNED NULL,
  `Input`                  MEDIUMBLOB NULL,             -- calldata
  PRIMARY KEY (`TxHash`),
  KEY `ix_txs_block_txidx` (`BlockNumber`,`TxIndex`),
  KEY `ix_txs_from_block` (`FromAddress`,`BlockNumber`),
  KEY `ix_txs_to_block`   (`ToAddress`,`BlockNumber`)
) ENGINE=InnoDB;

-- 3) Receipts (status + gas + contractAddress + bloom)
CREATE TABLE IF NOT EXISTS `Receipts` (
  `TxHash`              VARBINARY(32) NOT NULL,
  `BlockNumber`         INT UNSIGNED NOT NULL,
  `TxIndex`             INT UNSIGNED NOT NULL,
  `Status`              TINYINT UNSIGNED NULL,          -- 1 success, 0 failure
  `GasUsed`             BIGINT UNSIGNED NULL,
  `CumulativeGasUsed`   BIGINT UNSIGNED NULL,
  `ContractAddress`     VARBINARY(20) NULL,             -- set on creations
  `EffectiveGasPrice`   BIGINT UNSIGNED NULL,           -- EIP-1559
  `LogsBloom`           BLOB NULL,
  `Root`                VARBINARY(32) NULL,             -- legacy
  PRIMARY KEY (`TxHash`),
  KEY `ix_receipts_block_txidx` (`BlockNumber`,`TxIndex`)
) ENGINE=InnoDB;

-- 4) Logs (all event logs; raw, idempotent)
CREATE TABLE IF NOT EXISTS `Logs` (
  `TxHash`        VARBINARY(32) NOT NULL,
  `LogIndex`      INT UNSIGNED NOT NULL,
  `BlockNumber`   INT UNSIGNED NOT NULL,
  `Address`       VARBINARY(20) NOT NULL,               -- emitter
  `Topic0`        VARBINARY(32) NOT NULL,
  `Topic1`        VARBINARY(32) NULL,
  `Topic2`        VARBINARY(32) NULL,
  `Topic3`        VARBINARY(32) NULL,
  `Data`          MEDIUMBLOB NULL,
  `Removed`       TINYINT UNSIGNED NOT NULL DEFAULT 0,  -- reorg flag
  PRIMARY KEY (`TxHash`,`LogIndex`),
  KEY `ix_logs_block`           (`BlockNumber`),
  KEY `ix_logs_addr_block`      (`Address`,`BlockNumber`),
  KEY `ix_logs_topic0_block`    (`Topic0`,`BlockNumber`),
  KEY `ix_logs_topic1`          (`Topic1`),
  KEY `ix_logs_topic2`          (`Topic2`),
  KEY `ix_logs_topic3`          (`Topic3`)
) ENGINE=InnoDB;

-- 5) Traces (internal calls/value moves; from Alchemy traces)
CREATE TABLE IF NOT EXISTS `Traces` (
  `TxHash`        VARBINARY(32) NOT NULL,
  `TraceIndex`    INT UNSIGNED NOT NULL,                -- flattened index
  `BlockNumber`   INT UNSIGNED NOT NULL,
  `FromAddress`   VARBINARY(20) NOT NULL,
  `ToAddress`     VARBINARY(20) NULL,
  `ValueWei`      DECIMAL(38,0) NOT NULL DEFAULT 0,
  `CallType`      VARCHAR(24) NULL,                     -- call, delegatecall, create, reward...
  `RewardType`    VARCHAR(24) NULL,                     -- if applicable
  `Success`       TINYINT UNSIGNED NULL,
  `Error`         TEXT NULL,
  `Input`         MEDIUMBLOB NULL,
  `Output`        MEDIUMBLOB NULL,
  PRIMARY KEY (`TxHash`,`TraceIndex`),
  KEY `ix_traces_block`       (`BlockNumber`),
  KEY `ix_traces_from_block`  (`FromAddress`,`BlockNumber`),
  KEY `ix_traces_to_block`    (`ToAddress`,`BlockNumber`)
) ENGINE=InnoDB;

-- 6) WalletProcessingState (cursor & basic counters per wallet)
CREATE TABLE IF NOT EXISTS `WalletProcessingState` (
  `WpsAddress`                   VARBINARY(20) NOT NULL,
  `WpsStartBlock`                INT UNSIGNED NOT NULL DEFAULT 1,
  `WpsEndBlock`                  INT UNSIGNED NULL,
  `WpsLastProcessedBlock`        INT UNSIGNED NOT NULL DEFAULT 0,
  `WpsBlocksProcessed`           BIGINT UNSIGNED NOT NULL DEFAULT 0,
  `WpsTotalLogs`                 BIGINT UNSIGNED NOT NULL DEFAULT 0,
  `WpsTotalTx`                   BIGINT UNSIGNED NOT NULL DEFAULT 0,
  `WpsLastBlockProcessedTime`    DATETIME NULL,
  `WpsCreatedAt`                 DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `WpsLastUpdated`               DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`WpsAddress`),
  KEY `ix_wps_lastblock` (`WpsLastProcessedBlock`)
) ENGINE=InnoDB;

