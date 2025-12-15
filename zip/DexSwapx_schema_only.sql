-- MySQL dump 10.13  Distrib 8.0.35, for Linux (x86_64)
--
-- Host: localhost    Database: DexSwapx
-- ------------------------------------------------------
-- Server version	8.0.35

/*!40101 SET @OLD_CHARACTER_SET_CLIENT=@@CHARACTER_SET_CLIENT */;
/*!40101 SET @OLD_CHARACTER_SET_RESULTS=@@CHARACTER_SET_RESULTS */;
/*!40101 SET @OLD_COLLATION_CONNECTION=@@COLLATION_CONNECTION */;
/*!50503 SET NAMES utf8mb4 */;
/*!40103 SET @OLD_TIME_ZONE=@@TIME_ZONE */;
/*!40103 SET TIME_ZONE='+00:00' */;
/*!40014 SET @OLD_UNIQUE_CHECKS=@@UNIQUE_CHECKS, UNIQUE_CHECKS=0 */;
/*!40014 SET @OLD_FOREIGN_KEY_CHECKS=@@FOREIGN_KEY_CHECKS, FOREIGN_KEY_CHECKS=0 */;
/*!40101 SET @OLD_SQL_MODE=@@SQL_MODE, SQL_MODE='NO_AUTO_VALUE_ON_ZERO' */;
/*!40111 SET @OLD_SQL_NOTES=@@SQL_NOTES, SQL_NOTES=0 */;

--
-- Table structure for table `AddressDirectory`
--

DROP TABLE IF EXISTS `AddressDirectory`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `AddressDirectory` (
  `AdAddress` binary(20) NOT NULL,
  `AdIsContract` tinyint NOT NULL,
  `AdLabel` varchar(64) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `AdFirstSeenBlock` int unsigned DEFAULT NULL,
  `AdUpdatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`AdAddress`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `AlertHistory`
--

DROP TABLE IF EXISTS `AlertHistory`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `AlertHistory` (
  `AhKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `AhRuleID` int unsigned NOT NULL,
  `AhPoKey` bigint unsigned DEFAULT NULL,
  `AhAlertTitle` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `AhAlertMessage` text CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `AhSeverity` enum('low','medium','high','critical') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT 'medium',
  `AhTriggerValue` decimal(20,8) DEFAULT NULL,
  `AhPreviousValue` decimal(20,8) DEFAULT NULL,
  `AhThresholdValue` decimal(20,8) DEFAULT NULL,
  `AhAlertData` json DEFAULT NULL,
  `AhStatus` enum('active','acknowledged','resolved','false_positive') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT 'active',
  `AhResponseTime` decimal(10,3) DEFAULT NULL COMMENT 'Time to acknowledge/resolve in seconds',
  `AhCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  `AhResolvedAt` timestamp NULL DEFAULT NULL,
  PRIMARY KEY (`AhKey`),
  KEY `AhPoKey` (`AhPoKey`),
  KEY `idx_alert_history_rule_created` (`AhRuleID`,`AhCreatedAt` DESC),
  KEY `idx_alert_history_severity_created` (`AhSeverity`,`AhCreatedAt` DESC),
  KEY `idx_alert_history_status` (`AhStatus`,`AhCreatedAt` DESC),
  CONSTRAINT `AlertHistory_ibfk_1` FOREIGN KEY (`AhRuleID`) REFERENCES `AlertRules` (`ArKey`) ON DELETE CASCADE,
  CONSTRAINT `AlertHistory_ibfk_2` FOREIGN KEY (`AhPoKey`) REFERENCES `Pools` (`PoKey`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `AlertRules`
--

DROP TABLE IF EXISTS `AlertRules`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `AlertRules` (
  `ArKey` int unsigned NOT NULL AUTO_INCREMENT,
  `ArRuleName` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `ArDescription` text CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci,
  `ArRuleType` enum('threshold','change_percentage','anomaly','custom','address_validation','dex_specific','lcw_sync') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `ArMetricName` varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `ArThresholdValue` decimal(20,8) DEFAULT NULL,
  `ArComparisonOperator` enum('>','<','>=','<=','=','!=') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `ArChangePercentage` decimal(8,4) DEFAULT NULL,
  `ArChangeTimeframeMinutes` int unsigned DEFAULT NULL,
  `ArPoolFilter` json DEFAULT NULL,
  `ArTokenFilter` json DEFAULT NULL,
  `ArIsActive` tinyint(1) DEFAULT '1',
  `ArCooldownMinutes` int unsigned DEFAULT '60',
  `ArMaxAlertsPerDay` int unsigned DEFAULT '10',
  `ArActions` json NOT NULL,
  `ArLastTriggeredAt` timestamp NULL DEFAULT NULL,
  `ArTriggerCount` int unsigned DEFAULT '0',
  `ArCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  `ArUpdatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`ArKey`),
  UNIQUE KEY `ArRuleName` (`ArRuleName`),
  KEY `idx_alert_rules_active` (`ArIsActive`),
  KEY `idx_alert_rules_metric` (`ArMetricName`),
  KEY `idx_alert_rules_type` (`ArRuleType`),
  KEY `idx_alert_rules_cooldown` (`ArLastTriggeredAt`,`ArCooldownMinutes`)
) ENGINE=InnoDB AUTO_INCREMENT=36 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `ApiRateLimits`
--

DROP TABLE IF EXISTS `ApiRateLimits`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ApiRateLimits` (
  `ArlKey` int unsigned NOT NULL AUTO_INCREMENT,
  `ArlApiKey` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `ArlEndpoint` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `ArlRequestCount` int unsigned DEFAULT '0',
  `ArlWindowStart` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  `ArlWindowSizeMinutes` int unsigned DEFAULT '60',
  `ArlMaxRequests` int unsigned DEFAULT '1000',
  `ArlIsBlocked` tinyint(1) DEFAULT '0',
  `ArlBlockedUntil` timestamp NULL DEFAULT NULL,
  `ArlBlockedReason` text CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci,
  `ArlSuccessRate` decimal(5,2) DEFAULT '100.00',
  `ArlAvgResponseTime` decimal(10,3) DEFAULT NULL,
  `ArlCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  `ArlUpdatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`ArlKey`),
  UNIQUE KEY `uk_api_rate_limit` (`ArlApiKey`,`ArlEndpoint`),
  KEY `idx_rate_limit_window` (`ArlWindowStart`,`ArlApiKey`),
  KEY `idx_rate_limit_blocked` (`ArlIsBlocked`,`ArlBlockedUntil`),
  KEY `idx_rate_limit_performance` (`ArlSuccessRate` DESC,`ArlAvgResponseTime`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `BlockFetch`
--

DROP TABLE IF EXISTS `BlockFetch`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `BlockFetch` (
  `BfKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `BfNumber` int unsigned NOT NULL,
  `BfParity` tinyint NOT NULL,
  `BfProvider` enum('nownodes','alchemy') COLLATE utf8mb4_unicode_ci NOT NULL,
  `BfTxExpected` int DEFAULT NULL,
  `BfTxInserted` int NOT NULL DEFAULT '0',
  `BfReady` tinyint NOT NULL DEFAULT '0',
  `BfStatus` enum('pending','in_progress','ready','failed') COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'pending',
  `BfLeaseOwner` varchar(64) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `BfLeaseUntil` datetime DEFAULT NULL,
  `BfErrCode` varchar(64) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `BfErrMsg` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `BfCreatedAt` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `BfUpdatedAt` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`BfKey`),
  UNIQUE KEY `uq_bf_number` (`BfNumber`),
  KEY `idx_status_lease` (`BfStatus`,`BfLeaseUntil`),
  KEY `idx_ready` (`BfReady`,`BfNumber`),
  KEY `idx_provider` (`BfProvider`,`BfNumber`),
  KEY `idx_parity` (`BfParity`,`BfNumber`)
) ENGINE=InnoDB AUTO_INCREMENT=1734948 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `BlockOrder`
--

DROP TABLE IF EXISTS `BlockOrder`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `BlockOrder` (
  `BoKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `BoBlockNumber` int unsigned NOT NULL,
  `BoCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`BoKey`),
  UNIQUE KEY `uq_bo_block` (`BoBlockNumber`)
) ENGINE=InnoDB AUTO_INCREMENT=534281 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `Blocks`
--

DROP TABLE IF EXISTS `Blocks`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `Blocks` (
  `BlkKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `BlkNumber` int unsigned NOT NULL,
  `BlkHashBin` binary(32) NOT NULL,
  `BlkParentHashBin` binary(32) NOT NULL,
  `BlkStateRootBin` binary(32) DEFAULT NULL,
  `BlkTxRootBin` binary(32) DEFAULT NULL,
  `BlkReceiptsRootBin` binary(32) DEFAULT NULL,
  `BlkMinerBin` binary(20) DEFAULT NULL,
  `BlkDifficultyWei` decimal(38,0) DEFAULT NULL,
  `BlkGasUsed` bigint unsigned DEFAULT NULL,
  `BlkGasLimit` bigint unsigned DEFAULT NULL,
  `BlkBaseFeeWei` decimal(38,0) DEFAULT NULL,
  `BlkTimestamp` datetime NOT NULL,
  `BlkTxCount` int unsigned NOT NULL DEFAULT '0',
  `BlkSizeBytes` int unsigned DEFAULT NULL,
  `BlkNonceBin` binary(8) DEFAULT NULL,
  `BlkSha3UnclesBin` binary(32) DEFAULT NULL,
  `BlkExtraData` varbinary(128) DEFAULT NULL,
  `BlkParity` tinyint DEFAULT NULL,
  `BlkProvider` enum('nownodes','alchemy','other') COLLATE utf8mb4_unicode_ci DEFAULT 'nownodes',
  `BlkFetchedAt` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `BlkUpdatedAt` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `BlkJsonRaw` longblob,
  PRIMARY KEY (`BlkKey`),
  UNIQUE KEY `uq_blk_number` (`BlkNumber`),
  UNIQUE KEY `uq_blk_hash` (`BlkHashBin`),
  KEY `idx_blk_ts` (`BlkTimestamp`),
  KEY `idx_blk_parity` (`BlkParity`,`BlkNumber`),
  KEY `idx_blk_provider` (`BlkProvider`,`BlkNumber`)
) ENGINE=InnoDB AUTO_INCREMENT=651472 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `ChainConfig`
--

DROP TABLE IF EXISTS `ChainConfig`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ChainConfig` (
  `CcKey` int unsigned NOT NULL AUTO_INCREMENT,
  `CcChainId` int unsigned NOT NULL,
  `CcChainName` varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `CcRpcUrl` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `CcBackupRpcUrls` json DEFAULT NULL,
  `CcBlockExplorerUrl` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `CcNativeCurrency` varchar(10) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `CcDexScreenerSlug` varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `CcIsActive` tinyint(1) DEFAULT '1',
  `CcGasLimit` int unsigned DEFAULT '500000',
  `CcGasPriceGwei` int unsigned DEFAULT '20',
  `CcConfirmationBlocks` int unsigned DEFAULT '12',
  `CcMaxAddressLength` int unsigned DEFAULT '42',
  `CcAddressFormat` varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT '^0x[a-fA-F0-9]{40}$',
  `CcCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  `CcUpdatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`CcKey`),
  UNIQUE KEY `CcChainId` (`CcChainId`),
  KEY `idx_chain_config_active` (`CcIsActive`),
  KEY `idx_chain_config_slug` (`CcDexScreenerSlug`)
) ENGINE=InnoDB AUTO_INCREMENT=2 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `ContractABIs`
--

DROP TABLE IF EXISTS `ContractABIs`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ContractABIs` (
  `CaKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `CaAddress` varchar(42) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `CaAbiJson` longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci,
  `CaAbiHash` varchar(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `CaSource` varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT 'etherscan',
  `CaIsVerified` tinyint(1) DEFAULT '0',
  `CaVersion` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `CaErrorCount` int NOT NULL DEFAULT '0',
  `CaCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  `CaUpdatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`CaKey`),
  UNIQUE KEY `uk_ca_address` (`CaAddress`),
  KEY `idx_ca_address` (`CaAddress`),
  KEY `idx_ca_hash` (`CaAbiHash`),
  KEY `idx_ca_verified` (`CaIsVerified`),
  KEY `idx_ca_source` (`CaSource`),
  KEY `idx_ca_updated` (`CaUpdatedAt`)
) ENGINE=InnoDB AUTO_INCREMENT=101 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `DailyPoolStats`
--

DROP TABLE IF EXISTS `DailyPoolStats`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `DailyPoolStats` (
  `DpsKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `DpsPoKey` bigint unsigned NOT NULL,
  `DpsStatDate` date NOT NULL,
  `DpsAvgTvl` decimal(20,2) DEFAULT NULL,
  `DpsMinTvl` decimal(20,2) DEFAULT NULL,
  `DpsMaxTvl` decimal(20,2) DEFAULT NULL,
  `DpsAvgApr` decimal(8,4) DEFAULT NULL,
  `DpsMinApr` decimal(8,4) DEFAULT NULL,
  `DpsMaxApr` decimal(8,4) DEFAULT NULL,
  `DpsTotalVolume` decimal(20,2) DEFAULT NULL,
  `DpsTotalFees` decimal(20,2) DEFAULT NULL,
  `DpsTransactionCount` int unsigned DEFAULT NULL,
  `DpsUniqueUsers` int unsigned DEFAULT NULL,
  `DpsVolatilityScore` decimal(8,6) DEFAULT NULL,
  `DpsLiquidityUtilization` decimal(8,6) DEFAULT NULL,
  `DpsErrorCount` int unsigned DEFAULT '0',
  `DpsDataQualityScore` decimal(5,2) DEFAULT '10.00',
  `DpsCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`DpsKey`),
  UNIQUE KEY `uk_pool_stat_date` (`DpsPoKey`,`DpsStatDate`),
  KEY `idx_daily_stats_date` (`DpsStatDate` DESC),
  KEY `idx_daily_stats_volume` (`DpsTotalVolume` DESC),
  KEY `idx_daily_stats_tvl` (`DpsAvgTvl` DESC),
  KEY `idx_daily_stats_quality` (`DpsDataQualityScore` DESC),
  CONSTRAINT `DailyPoolStats_ibfk_1` FOREIGN KEY (`DpsPoKey`) REFERENCES `Pools` (`PoKey`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `DataSources`
--

DROP TABLE IF EXISTS `DataSources`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `DataSources` (
  `DsKey` int unsigned NOT NULL AUTO_INCREMENT,
  `DsSourceName` varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `DsSourceUrl` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `DsChainId` int unsigned DEFAULT NULL,
  `DsIsActive` tinyint(1) DEFAULT '1',
  `DsIsHealthy` tinyint(1) DEFAULT '1',
  `DsLastSuccessAt` timestamp NULL DEFAULT NULL,
  `DsLastErrorAt` timestamp NULL DEFAULT NULL,
  `DsLastErrorMessage` text CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci,
  `DsSuccessCount` int unsigned DEFAULT '0',
  `DsErrorCount` int unsigned DEFAULT '0',
  `DsAvgResponseTimeMs` int unsigned DEFAULT NULL,
  `DsRateLimitPerMinute` int unsigned DEFAULT '300',
  `DsRequestsThisMinute` int unsigned DEFAULT '0',
  `DsRateLimitResetAt` timestamp NULL DEFAULT NULL,
  `DsFetchIntervalMinutes` int unsigned DEFAULT '5',
  `DsTimeoutSeconds` int unsigned DEFAULT '30',
  `DsMaxRetries` tinyint unsigned DEFAULT '3',
  `DsCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  `DsUpdatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`DsKey`),
  UNIQUE KEY `DsSourceName` (`DsSourceName`),
  KEY `idx_data_sources_active` (`DsIsActive`),
  KEY `idx_data_sources_healthy` (`DsIsHealthy`),
  KEY `idx_data_sources_chain` (`DsChainId`),
  KEY `idx_data_sources_rate_limit` (`DsRateLimitResetAt`)
) ENGINE=InnoDB AUTO_INCREMENT=4 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `DecodedLogs`
--

DROP TABLE IF EXISTS `DecodedLogs`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `DecodedLogs` (
  `DlKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `DlScpKey` bigint unsigned NOT NULL,
  `DlEventName` varchar(128) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `DlArgsJson` json DEFAULT NULL,
  `DlHasAddress` tinyint NOT NULL DEFAULT '0',
  `DlCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`DlKey`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `ErrorLog`
--

DROP TABLE IF EXISTS `ErrorLog`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ErrorLog` (
  `ElKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `ElErrorId` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Unique error identifier for tracking',
  `ElErrorType` enum('api_error','database_error','scraping_error','validation_error','system_error','address_error','rate_limit_error','dex_integration_error','lcw_sync_error') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `ElSeverity` enum('low','medium','high','critical') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT 'medium',
  `ElSource` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Module/function that generated the error',
  `ElMessage` text CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `ElStackTrace` text CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci,
  `ElErrorData` json DEFAULT NULL,
  `ElContext` json DEFAULT NULL COMMENT 'Additional context about the error',
  `ElOccurrenceCount` int unsigned DEFAULT '1',
  `ElFirstOccurredAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  `ElLastOccurredAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `ElIsResolved` tinyint(1) DEFAULT '0',
  `ElResolvedAt` timestamp NULL DEFAULT NULL,
  `ElResolvedBy` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `ElResolutionNotes` text CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci,
  `ElAutoResolved` tinyint(1) DEFAULT '0',
  PRIMARY KEY (`ElKey`),
  UNIQUE KEY `ElErrorId` (`ElErrorId`),
  KEY `idx_error_log_type_severity` (`ElErrorType`,`ElSeverity`),
  KEY `idx_error_log_source` (`ElSource`),
  KEY `idx_error_log_resolved` (`ElIsResolved`,`ElLastOccurredAt` DESC),
  KEY `idx_error_log_cleanup` (`ElLastOccurredAt`,`ElIsResolved`),
  KEY `idx_error_log_id` (`ElErrorId`),
  KEY `idx_error_log_occurrence` (`ElOccurrenceCount` DESC)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `EventFunctionCorrelation`
--

DROP TABLE IF EXISTS `EventFunctionCorrelation`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `EventFunctionCorrelation` (
  `EfcKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `EfcTopic0` varbinary(32) NOT NULL COMMENT 'Event signature (topic0)',
  `EfcSelector` varbinary(4) NOT NULL COMMENT 'Function selector',
  `EfcEmitter` binary(20) DEFAULT NULL COMMENT 'Optional contract emitter scope',
  `EfcConfidence` tinyint unsigned NOT NULL DEFAULT '50' COMMENT 'Confidence score 0-100',
  `EfcSampleCount` int unsigned DEFAULT '0' COMMENT 'Number of observations',
  `EfcNote` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `EfcCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  `EfcUpdatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`EfcKey`),
  UNIQUE KEY `uk_efc_topic_sel_emit` (`EfcTopic0`,`EfcSelector`,`EfcEmitter`),
  KEY `idx_efc_topic0` (`EfcTopic0`),
  KEY `idx_efc_selector` (`EfcSelector`),
  KEY `idx_efc_emitter` (`EfcEmitter`),
  KEY `idx_efc_confidence` (`EfcConfidence`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC COMMENT='Correlation between events and functions for routing optimization';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `EventHeuristics`
--

DROP TABLE IF EXISTS `EventHeuristics`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `EventHeuristics` (
  `EhTopic0` varbinary(32) NOT NULL,
  `EhEventName` varchar(128) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `EhHasAddr` tinyint NOT NULL,
  `EhLikelyWallet` tinyint NOT NULL,
  `EhNote` varchar(128) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `EhQueue` tinyint NOT NULL DEFAULT '20' COMMENT '10=FAST, 20=NORMAL, 30=DEEP',
  `EhUpdatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`EhTopic0`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `EventSignatureFacts`
--

DROP TABLE IF EXISTS `EventSignatureFacts`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `EventSignatureFacts` (
  `EsfKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `EsfTopic0` binary(32) NOT NULL,
  `EsfEventName` varchar(128) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `EsfParamCount` tinyint unsigned NOT NULL DEFAULT '0',
  `EsfIndexedCount` tinyint unsigned DEFAULT NULL,
  `EsfHasAddr` tinyint(1) NOT NULL DEFAULT '0',
  `EsfLikelyWallet` tinyint(1) NOT NULL DEFAULT '0',
  `EsfAddrParamPosJson` json DEFAULT NULL,
  `EsfQueue` smallint unsigned NOT NULL DEFAULT '20',
  `EsfUpdatedAt` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`EsfKey`),
  UNIQUE KEY `EsfTopic0` (`EsfTopic0`),
  KEY `idx_esf_queue` (`EsfQueue`)
) ENGINE=InnoDB AUTO_INCREMENT=2085480 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `EventSignatureMap`
--

DROP TABLE IF EXISTS `EventSignatureMap`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `EventSignatureMap` (
  `EsKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `EsTopic0` char(66) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `EsEventName` varchar(128) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `EsParamTypes` json NOT NULL,
  `EsIndexedMask` varbinary(32) NOT NULL,
  `EsAddrPositions` json NOT NULL,
  `EsFirstSeenAt` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `EsLastSeenAt` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`EsKey`),
  UNIQUE KEY `uk_es_topic0` (`EsTopic0`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `ExcludedAddresses`
--

DROP TABLE IF EXISTS `ExcludedAddresses`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ExcludedAddresses` (
  `EaKey` bigint unsigned NOT NULL AUTO_INCREMENT COMMENT 'Auto-increment session key',
  `EaAddress` varchar(42) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `EaReason` varchar(128) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `EaCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`EaKey`),
  UNIQUE KEY `uk_ea_addres` (`EaAddress`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `ExtractedWallets`
--

DROP TABLE IF EXISTS `ExtractedWallets`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ExtractedWallets` (
  `EwKey` bigint unsigned NOT NULL AUTO_INCREMENT COMMENT 'Auto-increment wallet key',
  `EwAddress` varchar(42) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Wallet address (0x followed by 40 hex chars)',
  `EwAddressLower` varchar(42) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci GENERATED ALWAYS AS (lower(`EwAddress`)) STORED COMMENT 'Lowercase address for faster lookups',
  `EwSessionId` varchar(36) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Session ID that extracted this wallet',
  `EwExtractionMethod` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Method used to extract wallet (e.g., transaction_log_analysis)',
  `EwValidationStatus` enum('valid','invalid','unknown','pending') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT 'unknown' COMMENT 'Wallet validation status',
  `EwExtractedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'When wallet was extracted',
  `EwExtractionData` json DEFAULT NULL COMMENT 'Extraction metadata and context',
  `EwFirstSeenPtlKey` bigint unsigned NOT NULL COMMENT 'First PairTransactionsLogs key where seen',
  `EwFirstSeenBlockNumber` bigint unsigned NOT NULL COMMENT 'First block number where seen',
  `EwFirstSeenTransactionHash` varchar(66) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'First transaction hash where seen',
  `EwLastActivityBlock` bigint unsigned DEFAULT NULL COMMENT 'Last known activity block',
  `EwSourceType` varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'transaction_log' COMMENT 'Source type (transaction_log, manual, etc.)',
  `EwSourceDescription` text CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci COMMENT 'Description of how wallet was discovered',
  `EwEventSignature` varchar(66) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Event signature if extracted from specific event',
  `EwConfidenceScore` decimal(3,2) DEFAULT '0.50' COMMENT 'Confidence score (0.00-1.00)',
  `EwIsActive` tinyint(1) DEFAULT '1' COMMENT 'Whether wallet is active for processing',
  `EwAbiRetrieved` tinyint(1) DEFAULT '0' COMMENT 'Whether ABI has been retrieved',
  `EwIsVerified` tinyint(1) DEFAULT '0' COMMENT 'Whether wallet has been verified',
  `EwTokenType` varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT 'unknown' COMMENT 'Type of token/contract if known',
  `EwContractAddress` varchar(42) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Contract address if this is a contract wallet',
  `EwTokenName` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Token name if this is a token contract',
  `EwTokenSymbol` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Token symbol if this is a token contract',
  `EwCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Record creation timestamp',
  `EwUpdatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT 'Record last update timestamp',
  PRIMARY KEY (`EwKey`),
  UNIQUE KEY `uk_ew_address` (`EwAddressLower`),
  KEY `idx_ew_address` (`EwAddress`),
  KEY `idx_ew_session_id` (`EwSessionId`),
  KEY `idx_ew_extraction_method` (`EwExtractionMethod`),
  KEY `idx_ew_validation_status` (`EwValidationStatus`),
  KEY `idx_ew_first_seen_ptl` (`EwFirstSeenPtlKey`),
  KEY `idx_ew_first_seen_block` (`EwFirstSeenBlockNumber`),
  KEY `idx_ew_source_type` (`EwSourceType`),
  KEY `idx_ew_confidence` (`EwConfidenceScore` DESC),
  KEY `idx_ew_active` (`EwIsActive`),
  KEY `idx_ew_token_type` (`EwTokenType`),
  KEY `idx_ew_extracted_at` (`EwExtractedAt` DESC),
  KEY `idx_ew_contract_address` (`EwContractAddress`),
  KEY `idx_ew_validation_extraction` (`EwValidationStatus`,`EwExtractionMethod`),
  CONSTRAINT `fk_ew_session` FOREIGN KEY (`EwSessionId`) REFERENCES `WalletExtractionSessions` (`WesSessionId`) ON DELETE RESTRICT ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC COMMENT='Extracted wallet addresses from transaction log analysis - v4.0.0';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `FindWalletRunSnapshots`
--

DROP TABLE IF EXISTS `FindWalletRunSnapshots`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `FindWalletRunSnapshots` (
  `snapshot_timestamp` datetime NOT NULL,
  `run_label` varchar(18) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NOT NULL DEFAULT '',
  `source_total_logs` bigint DEFAULT NULL,
  `source_unique_addresses` bigint DEFAULT NULL,
  `source_unique_transactions` bigint DEFAULT NULL,
  `source_min_block` bigint unsigned DEFAULT NULL,
  `source_max_block` bigint unsigned DEFAULT NULL,
  `source_removed_logs` bigint DEFAULT NULL,
  `scp_total_logs` bigint DEFAULT NULL,
  `logs_not_synced` bigint DEFAULT NULL,
  `state_pending` bigint DEFAULT NULL,
  `state_need_decode` bigint DEFAULT NULL,
  `state_need_fetch_tx` bigint DEFAULT NULL,
  `state_need_tx_proc` bigint DEFAULT NULL,
  `state_need_fetch_trace` bigint DEFAULT NULL,
  `state_work_decode` bigint DEFAULT NULL,
  `state_work_fetch_tx` bigint DEFAULT NULL,
  `state_work_tx_proc` bigint DEFAULT NULL,
  `state_work_fetch_trace` bigint DEFAULT NULL,
  `state_completed` bigint DEFAULT NULL,
  `state_failed` bigint DEFAULT NULL,
  `state_skipped` bigint DEFAULT NULL,
  `state_stale` bigint DEFAULT NULL,
  `total_claimable` bigint DEFAULT NULL,
  `total_in_progress` bigint DEFAULT NULL,
  `total_terminal` bigint DEFAULT NULL,
  `queue_fast_lane` bigint DEFAULT NULL,
  `queue_normal_lane` bigint DEFAULT NULL,
  `queue_deep_lane` bigint DEFAULT NULL,
  `queue_unassigned` bigint DEFAULT NULL,
  `decision_heuristics` bigint DEFAULT NULL,
  `decision_runtime` bigint DEFAULT NULL,
  `decision_unknown` bigint DEFAULT NULL,
  `flag_skip` bigint DEFAULT NULL,
  `flag_has_addr` bigint DEFAULT NULL,
  `flag_likely_wallet` bigint DEFAULT NULL,
  `flag_needs_tx` bigint DEFAULT NULL,
  `flag_needs_trace` bigint DEFAULT NULL,
  `active_workers` bigint DEFAULT NULL,
  `total_claimed_logs` bigint DEFAULT NULL,
  `stale_claims` bigint DEFAULT NULL,
  `logs_with_errors` bigint DEFAULT NULL,
  `unique_error_types` bigint DEFAULT NULL,
  `avg_retry_attempts` decimal(9,4) DEFAULT NULL,
  `max_retry_attempts` int unsigned DEFAULT NULL,
  `total_decoded_logs` bigint DEFAULT NULL,
  `unique_event_types` bigint DEFAULT NULL,
  `decoded_with_addresses` bigint DEFAULT NULL,
  `decoded_without_addresses` bigint DEFAULT NULL,
  `cached_transactions` bigint DEFAULT NULL,
  `unique_tx_from_addresses` bigint DEFAULT NULL,
  `unique_tx_to_addresses` bigint DEFAULT NULL,
  `successful_transactions` bigint DEFAULT NULL,
  `failed_transactions` bigint DEFAULT NULL,
  `total_classified_addresses` bigint DEFAULT NULL,
  `eoa_addresses` bigint DEFAULT NULL,
  `contract_addresses` bigint DEFAULT NULL,
  `labeled_addresses` bigint DEFAULT NULL,
  `total_infra_addresses` bigint DEFAULT NULL,
  `infra_routers` bigint DEFAULT NULL,
  `infra_factories` bigint DEFAULT NULL,
  `infra_pairs` bigint DEFAULT NULL,
  `infra_tokens` bigint DEFAULT NULL,
  `total_wallet_interactions` bigint DEFAULT NULL,
  `unique_wallets_found` bigint DEFAULT NULL,
  `unique_pools_with_wallets` bigint DEFAULT NULL,
  `unique_transactions_with_wallets` bigint DEFAULT NULL,
  `unique_event_types_with_wallets` bigint DEFAULT NULL,
  `confidence_100_exact_match` bigint DEFAULT NULL,
  `confidence_90_99_router` bigint DEFAULT NULL,
  `confidence_80_89_tx_from` bigint DEFAULT NULL,
  `confidence_60_79_medium` bigint DEFAULT NULL,
  `confidence_below_60_low` bigint DEFAULT NULL,
  `source_from_event` bigint DEFAULT NULL,
  `source_from_tx_from` bigint DEFAULT NULL,
  `source_from_router` bigint DEFAULT NULL,
  `source_from_trace` bigint DEFAULT NULL,
  `completion_percentage` decimal(26,2) DEFAULT NULL,
  `wallet_extraction_rate` decimal(26,2) DEFAULT NULL,
  `eoa_discovery_rate` decimal(26,2) DEFAULT NULL,
  `sync_last_gtl_key` bigint unsigned DEFAULT NULL,
  `sync_total_processed` bigint unsigned DEFAULT NULL,
  `sync_wallets_found` bigint unsigned DEFAULT NULL,
  `sync_last_timestamp` timestamp NULL DEFAULT NULL,
  `scp_min_block` bigint unsigned DEFAULT NULL,
  `scp_max_block` bigint unsigned DEFAULT NULL,
  `scp_block_span` bigint unsigned DEFAULT NULL,
  `oldest_pending_age_minutes` bigint DEFAULT NULL,
  `oldest_claimed_age_minutes` bigint DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `FindWalletWorkers`
--

DROP TABLE IF EXISTS `FindWalletWorkers`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `FindWalletWorkers` (
  `FwwKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `FwwWhen` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `FwwWorkerId` varchar(32) COLLATE utf8mb4_unicode_ci NOT NULL,
  `FwwLane` tinyint NOT NULL,
  `FwwClaimed` int unsigned NOT NULL,
  `FwwDecodedWallets` int unsigned NOT NULL,
  `FwwDecodedNoWallets` int unsigned NOT NULL,
  `FwwSkipped` int unsigned NOT NULL,
  `FwwAbiMissing` int unsigned NOT NULL,
  `FwwDecodeErrors` int unsigned NOT NULL,
  `FwwAvgLatencyMs` int unsigned NOT NULL,
  `FwwP95LatencyMs` int unsigned NOT NULL,
  PRIMARY KEY (`FwwKey`),
  KEY `idx_fww_when` (`FwwWhen`),
  KEY `idx_fww_worker` (`FwwWorkerId`,`FwwWhen`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `FunctionHeuristics`
--

DROP TABLE IF EXISTS `FunctionHeuristics`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `FunctionHeuristics` (
  `FhKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `FhSelector` varbinary(4) NOT NULL COMMENT 'First 4 bytes of keccak256(signature)',
  `FhName` varchar(128) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Function name only',
  `FhSignature` varchar(512) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Full signature: name(type1,type2,...)',
  `FhParamCount` tinyint unsigned NOT NULL DEFAULT '0',
  `FhHasRecipient` tinyint NOT NULL DEFAULT '0' COMMENT '1 if params contain to/recipient/owner',
  `FhRecipientPos` json DEFAULT NULL COMMENT 'Array of param indices that are recipient addresses',
  `FhRecipientPos0` int DEFAULT NULL,
  `FhIsRouterLike` tinyint NOT NULL DEFAULT '0' COMMENT '1 if typical router/AMM function',
  `FhLikelyWallet` tinyint NOT NULL DEFAULT '0' COMMENT '1 if function inputs encode wallet addresses',
  `FhNote` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `FhQueue` tinyint NOT NULL,
  `FhCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  `FhUpdatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`FhKey`),
  UNIQUE KEY `uk_fh_selector` (`FhSelector`),
  KEY `idx_fh_name` (`FhName`),
  KEY `idx_fh_router` (`FhIsRouterLike`),
  KEY `idx_fh_wallet` (`FhLikelyWallet`),
  KEY `idx_fh_recipient` (`FhHasRecipient`),
  KEY `idx_fh_recipient0` (`FhRecipientPos0`)
) ENGINE=InnoDB AUTO_INCREMENT=147 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC COMMENT='Function signature heuristics for wallet extraction';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `FunctionSignatureFacts`
--

DROP TABLE IF EXISTS `FunctionSignatureFacts`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `FunctionSignatureFacts` (
  `FsfKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `FsfSelector4` binary(4) NOT NULL,
  `FsfFuncName` varchar(128) COLLATE utf8mb4_unicode_ci NOT NULL,
  `FsfParamCount` tinyint unsigned NOT NULL,
  `FsfHasAddr` tinyint NOT NULL,
  `FsfLikelyWallet` tinyint NOT NULL,
  `FsfAddrParamPosJson` json DEFAULT NULL,
  `FsfQueue` tinyint NOT NULL,
  `FsfUpdatedAt` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`FsfKey`),
  UNIQUE KEY `uq_fsf_selector` (`FsfSelector4`),
  KEY `idx_fsf_queue` (`FsfQueue`)
) ENGINE=InnoDB AUTO_INCREMENT=14899 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `GetLogSessions`
--

DROP TABLE IF EXISTS `GetLogSessions`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `GetLogSessions` (
  `GlsKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `GlsSessionId` varchar(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `GlsHost` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `GlsArgsJson` json DEFAULT NULL,
  `GlsStatus` enum('running','stopping','completed','stopped','failed') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'running',
  `GlsStartedAt` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `GlsEndedAt` timestamp NULL DEFAULT NULL,
  `GlsLastCheckpointAt` timestamp NULL DEFAULT NULL,
  `GlsTotalCycles` int unsigned DEFAULT '0',
  `GlsTotalProcessed` int unsigned DEFAULT '0',
  `GlsTotalErrors` int unsigned DEFAULT '0',
  `GlsWorkersCount` int unsigned DEFAULT '0' COMMENT 'Number of active workers in this session',
  `GlsUpdatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `GlsCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`GlsKey`),
  UNIQUE KEY `uk_session_id` (`GlsSessionId`),
  KEY `idx_status_created` (`GlsStatus`,`GlsCreatedAt`)
) ENGINE=InnoDB AUTO_INCREMENT=5 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `GetLogWorkers`
--

DROP TABLE IF EXISTS `GetLogWorkers`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `GetLogWorkers` (
  `GlwWorkerId` varchar(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `GlwSessionId` varchar(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `GlwPid` int unsigned DEFAULT NULL,
  `GlwConcurrencySlots` int DEFAULT NULL COMMENT 'Number of concurrent processing slots',
  `GlwAddressesPerSlot` int DEFAULT NULL COMMENT 'Number of addresses per processing slot',
  `GlwProvider` enum('NN','AY') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'NowNodes or Alchemy',
  `GlwLeaseUntil` timestamp NULL DEFAULT NULL,
  `GlwStatus` enum('active','idle','processing','completed','stopped','failed','cleaned') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT 'active',
  `GlwLastHeartbeatAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  `GlwEndedAt` timestamp NULL DEFAULT NULL COMMENT 'Timestamp when worker was terminated/cleaned',
  `GlwLastWindowRangeJson` json DEFAULT NULL,
  `GlwRestartCount` int DEFAULT NULL COMMENT 'Number of times this worker has been restarted',
  `GlwLogsProcessed` bigint unsigned DEFAULT '0',
  `GlwBlocksProcessed` bigint unsigned DEFAULT '0',
  `GlwApiCallsCount` int unsigned DEFAULT '0',
  `GlwActiveSlots` json DEFAULT NULL,
  `GlwCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  `GlwUpdatedAt` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`GlwWorkerId`),
  KEY `idx_glw_session_status` (`GlwSessionId`,`GlwStatus`),
  KEY `idx_glw_provider` (`GlwProvider`),
  KEY `idx_glw_lease` (`GlwLeaseUntil`),
  KEY `idx_glw_heartbeat` (`GlwLastHeartbeatAt`),
  CONSTRAINT `GetLogWorkers_ibfk_1` FOREIGN KEY (`GlwSessionId`) REFERENCES `GetLogSessions` (`GlsSessionId`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC COMMENT='GetLog ABI worker management and heartbeat tracking';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `GetTxLogs`
--

DROP TABLE IF EXISTS `GetTxLogs`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `GetTxLogs` (
  `GtlKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `GtlBlockNumber` int unsigned NOT NULL,
  `GtlAddress` binary(20) NOT NULL,
  `GtlData` blob,
  `GtlSessionId` varbinary(64) DEFAULT NULL,
  `GtlTopic0` varbinary(32) DEFAULT NULL,
  `GtlTopic1` varbinary(32) DEFAULT NULL,
  `GtlTopic2` varbinary(32) DEFAULT NULL,
  `GtlTopic3` varbinary(32) DEFAULT NULL,
  `GtlTxHash` varchar(66) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `GtlLogIndex` int unsigned NOT NULL,
  `GtlRemoved` tinyint NOT NULL DEFAULT '0',
  `GtlCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`GtlKey`)
) ENGINE=InnoDB AUTO_INCREMENT=12813534 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `InfraAddresses`
--

DROP TABLE IF EXISTS `InfraAddresses`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `InfraAddresses` (
  `IaAddress` binary(20) NOT NULL,
  `IaRole` enum('router','factory','pair','token','multicall','posmgr','other') COLLATE utf8mb4_unicode_ci NOT NULL,
  `IaSource` varchar(64) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `IaNote` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `IaCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`IaAddress`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `KTU`
--

DROP TABLE IF EXISTS `KTU`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `KTU` (
  `KtuKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `KtuScpKey` bigint unsigned NOT NULL,
  `KtuProcessed` tinyint(1) NOT NULL DEFAULT '0',
  `KtuEh` tinyint(1) NOT NULL DEFAULT '0',
  `KtuEsf` tinyint(1) NOT NULL DEFAULT '0',
  PRIMARY KEY (`KtuKey`),
  UNIQUE KEY `uq_ktu_scpkey` (`KtuScpKey`),
  KEY `idx_ktu_processed` (`KtuProcessed`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `KnownContracts`
--

DROP TABLE IF EXISTS `KnownContracts`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `KnownContracts` (
  `KcKey` bigint unsigned NOT NULL AUTO_INCREMENT COMMENT 'Auto-increment session key',
  `KcAddress` varchar(42) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `KcType` enum('router','factory','pair','token','multicall','other') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `KcSource` varchar(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `KcNote` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `KcCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`KcKey`),
  UNIQUE KEY `uk_kc_addres` (`KcAddress`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `LiveCoinWatchData`
--

DROP TABLE IF EXISTS `LiveCoinWatchData`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `LiveCoinWatchData` (
  `LcwKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `LcwTkKey` bigint unsigned NOT NULL COMMENT 'References Tokens.TkKey - referential integrity maintained at application level',
  `LcwRank` int unsigned DEFAULT NULL,
  `LcwAge` int unsigned DEFAULT NULL,
  `LcwRate` decimal(36,18) DEFAULT NULL,
  `LcwVolume` decimal(20,2) DEFAULT NULL,
  `LcwCap` decimal(20,2) DEFAULT NULL,
  `LcwLiquidity` decimal(20,2) DEFAULT NULL,
  `LcwExchanges` int unsigned DEFAULT NULL,
  `LcwMarkets` int unsigned DEFAULT NULL,
  `LcwPairs` int unsigned DEFAULT NULL,
  `LcwAllTimeHighUSD` decimal(20,2) DEFAULT NULL,
  `LcwCirculatingSupply` decimal(20,2) DEFAULT NULL,
  `LcwTotalSupply` decimal(20,2) DEFAULT NULL,
  `LcwMaxSupply` decimal(20,2) DEFAULT NULL,
  `LcwDeltaHour` decimal(8,6) DEFAULT NULL,
  `LcwDeltaDay` decimal(8,6) DEFAULT NULL,
  `LcwDeltaWeek` decimal(8,6) DEFAULT NULL,
  `LcwDeltaMonth` decimal(8,6) DEFAULT NULL,
  `LcwDeltaQuarter` decimal(8,6) DEFAULT NULL,
  `LcwDeltaYear` decimal(8,6) DEFAULT NULL,
  `LcwDataSource` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT 'live_coin_watch_api',
  `LcwRawData` json DEFAULT NULL COMMENT 'Complete raw JSON response from LCW API',
  `LcwTimestamp` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`LcwKey`,`LcwTimestamp`),
  KEY `idx_lcw_data_token_time` (`LcwTkKey`,`LcwTimestamp` DESC),
  KEY `idx_lcw_data_rank_time` (`LcwRank`,`LcwTimestamp` DESC),
  KEY `idx_lcw_data_volume_time` (`LcwVolume` DESC,`LcwTimestamp` DESC),
  KEY `idx_lcw_data_timestamp` (`LcwTimestamp` DESC),
  KEY `idx_lcw_data_token_key` (`LcwTkKey`)
) ENGINE=InnoDB AUTO_INCREMENT=5 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC COMMENT='Historical Live Coin Watch data snapshots - partitioned for performance, referential integrity at application level'
/*!50100 PARTITION BY RANGE (unix_timestamp(`LcwTimestamp`))
(PARTITION p_2024_q4 VALUES LESS THAN (1735689600) ENGINE = InnoDB,
 PARTITION p_2025_q1 VALUES LESS THAN (1743465600) ENGINE = InnoDB,
 PARTITION p_2025_q2 VALUES LESS THAN (1751328000) ENGINE = InnoDB,
 PARTITION p_2025_q3 VALUES LESS THAN (1759276800) ENGINE = InnoDB,
 PARTITION p_2025_q4 VALUES LESS THAN (1767225600) ENGINE = InnoDB,
 PARTITION p_2026_q1 VALUES LESS THAN (1775001600) ENGINE = InnoDB,
 PARTITION p_current VALUES LESS THAN MAXVALUE ENGINE = InnoDB) */;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `LogParsingState`
--

DROP TABLE IF EXISTS `LogParsingState`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `LogParsingState` (
  `LpsKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `LpsSessionId` varchar(36) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `LpsStartTlKey` bigint NOT NULL,
  `LpsCurrentTlKey` bigint NOT NULL,
  `LpsEndTlKey` bigint DEFAULT NULL,
  `LpsStatus` enum('running','completed','paused','failed') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT 'running',
  `LpsConfig` json DEFAULT NULL,
  `LpsLogsProcessed` bigint DEFAULT '0',
  `LpsWalletsFound` bigint DEFAULT '0',
  `LpsOccurrencesFound` bigint DEFAULT '0',
  `LpsProcessingRate` decimal(8,2) DEFAULT '0.00',
  `LpsParsingThreads` decimal(8,2) DEFAULT '0.00',
  `LpsBatchSize` bigint DEFAULT '0',
  `LpsStartedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  `LpsCompletedAt` timestamp NULL DEFAULT NULL,
  `LpsLastError` text CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci,
  `LpsUpdatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`LpsKey`),
  UNIQUE KEY `uk_lps_session` (`LpsSessionId`),
  KEY `idx_lps_status` (`LpsStatus`),
  KEY `idx_lps_current` (`LpsCurrentTlKey`),
  KEY `idx_lps_started` (`LpsStartedAt`),
  KEY `idx_lps_completed` (`LpsCompletedAt`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `Mirror`
--

DROP TABLE IF EXISTS `Mirror`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `Mirror` (
  `MrGtlKey` bigint unsigned NOT NULL,
  `MrGtlAddress` binary(20) NOT NULL,
  `MrGtlBlockNumber` int unsigned NOT NULL,
  `MrGtlTxHash` varchar(66) COLLATE utf8mb4_unicode_ci NOT NULL,
  `MrGtlLogIndex` int unsigned NOT NULL,
  `MrGtlTopic0` varbinary(32) DEFAULT NULL,
  `MrGtlRemoved` tinyint NOT NULL DEFAULT '0',
  PRIMARY KEY (`MrGtlKey`),
  UNIQUE KEY `uk_mr_tx_log` (`MrGtlTxHash`,`MrGtlLogIndex`),
  KEY `idx_mr_addr_block` (`MrGtlAddress`,`MrGtlBlockNumber`),
  KEY `idx_mr_topic0` (`MrGtlTopic0`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `PairTransactionsLogs`
--

DROP TABLE IF EXISTS `PairTransactionsLogs`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `PairTransactionsLogs` (
  `PtlKey` bigint unsigned NOT NULL AUTO_INCREMENT COMMENT 'Auto-increment log ID',
  `PtlAddress` varchar(42) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Contract address that emitted the log',
  `PtlTopics` json NOT NULL COMMENT 'Array of log topics (indexed parameters)',
  `PtlData` text CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Non-indexed log data',
  `PtlBlockNumber` bigint unsigned NOT NULL COMMENT 'Block number containing this log',
  `PtlTransactionHash` varchar(66) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Transaction hash containing this log',
  `PtlTransactionIndex` int unsigned NOT NULL COMMENT 'Transaction index in block',
  `PtlIndex` int unsigned NOT NULL COMMENT 'Log index within transaction',
  `PtlBlockHash` varchar(66) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Block hash containing this log',
  `PtlRemoved` tinyint(1) NOT NULL DEFAULT '0' COMMENT 'True if log was removed due to chain reorg',
  `PtlCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Record creation timestamp',
  `PtlTopicCount` tinyint unsigned GENERATED ALWAYS AS (json_length(`PtlTopics`)) STORED COMMENT 'Number of topics',
  `PtlDataSize` int unsigned GENERATED ALWAYS AS (char_length(`PtlData`)) STORED COMMENT 'Size of data field',
  `PtlTopic0` char(66) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci GENERATED ALWAYS AS (json_unquote(json_extract(`PtlTopics`,_utf8mb4'$[0]'))) STORED,
  `PtlTopic1` char(66) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci GENERATED ALWAYS AS (json_unquote(json_extract(`PtlTopics`,_utf8mb4'$[1]'))) STORED,
  `PtlTopic2` char(66) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci GENERATED ALWAYS AS (json_unquote(json_extract(`PtlTopics`,_utf8mb4'$[2]'))) STORED,
  `PtlParsed` tinyint(1) NOT NULL DEFAULT '0' COMMENT 'Whether this log has been parsed for wallets',
  `PtlParsingSessionId` varchar(36) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Session ID that parsed this log',
  `PtlWalletCount` tinyint unsigned NOT NULL DEFAULT '0' COMMENT 'Number of wallets found in this log',
  `PtlParsedAt` timestamp NULL DEFAULT NULL COMMENT 'When this log was parsed',
  PRIMARY KEY (`PtlKey`),
  UNIQUE KEY `uk_ptl_tx_log` (`PtlTransactionHash`,`PtlIndex`),
  KEY `idx_log_address` (`PtlAddress`),
  KEY `idx_log_block_number` (`PtlBlockNumber`),
  KEY `idx_log_transaction_hash` (`PtlTransactionHash`),
  KEY `idx_log_block_hash` (`PtlBlockHash`),
  KEY `idx_log_created_at` (`PtlCreatedAt`),
  KEY `idx_log_removed` (`PtlRemoved`),
  KEY `idx_log_topic_count` (`PtlTopicCount`),
  KEY `idx_tl_parsed` (`PtlParsed`),
  KEY `idx_tl_session` (`PtlParsingSessionId`),
  KEY `idx_tl_wallet_count` (`PtlWalletCount`),
  KEY `idx_tl_parsed_at` (`PtlParsedAt`),
  KEY `idx_tl_parsed_status` (`PtlParsed`,`PtlParsingSessionId`),
  KEY `idx_log_address_block` (`PtlAddress`,`PtlBlockNumber`),
  KEY `idx_log_block_tx_index` (`PtlBlockNumber`,`PtlTransactionIndex`,`PtlIndex`),
  KEY `idx_log_address_created` (`PtlAddress`,`PtlCreatedAt`),
  KEY `idx_log_block_address_topics` (`PtlBlockNumber`,`PtlAddress`,`PtlTopicCount`),
  KEY `idx_log_address_block_range` (`PtlAddress`,`PtlBlockNumber`,`PtlCreatedAt`),
  KEY `idx_tl_key_parsed` (`PtlKey`,`PtlParsed`),
  KEY `idx_ptl_key_topic0` (`PtlKey`,`PtlTopic0`),
  KEY `idx_ptl_topic1` (`PtlTopic0`),
  KEY `idx_ptl_topic2` (`PtlTopic1`),
  KEY `idx_ptl_topic3` (`PtlTopic2`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=COMPRESSED KEY_BLOCK_SIZE=8 COMMENT='Enhanced blockchain event logs table - v4.0.0';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `PerformanceMetrics`
--

DROP TABLE IF EXISTS `PerformanceMetrics`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `PerformanceMetrics` (
  `PmKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `PmOperation` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `PmExecutionTimeMs` int unsigned NOT NULL,
  `PmMemoryUsageMb` decimal(8,2) DEFAULT NULL,
  `PmCpuUsagePercent` decimal(5,2) DEFAULT NULL,
  `PmRowsProcessed` int unsigned DEFAULT NULL,
  `PmCacheHitRate` decimal(5,2) DEFAULT NULL,
  `PmDatabaseConnections` int unsigned DEFAULT NULL,
  `PmApiRequestsCount` int unsigned DEFAULT NULL,
  `PmErrorCount` int unsigned DEFAULT '0',
  `PmSuccessRate` decimal(5,2) DEFAULT '100.00',
  `PmAdditionalData` json DEFAULT NULL,
  `PmTimestamp` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`PmKey`),
  KEY `idx_perf_metrics_operation` (`PmOperation`,`PmTimestamp` DESC),
  KEY `idx_perf_metrics_cleanup` (`PmTimestamp`),
  KEY `idx_perf_metrics_performance` (`PmExecutionTimeMs` DESC,`PmSuccessRate`),
  KEY `idx_perf_metrics_cache` (`PmCacheHitRate` DESC)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `PoolImages`
--

DROP TABLE IF EXISTS `PoolImages`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `PoolImages` (
  `PiKey` bigint unsigned NOT NULL AUTO_INCREMENT COMMENT 'Image record ID',
  `PiPoolKey` bigint unsigned NOT NULL COMMENT 'FK to Pools.PoKey',
  `PiType` enum('logo','header','opengraph','png32','png64','webp32','webp64','other') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Type of image',
  `PiUrl` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Image URL',
  `PiIsActive` tinyint(1) DEFAULT '1' COMMENT 'Is this image active?',
  `PiCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`PiKey`),
  KEY `PiPoolKey` (`PiPoolKey`),
  CONSTRAINT `PoolImages_ibfk_1` FOREIGN KEY (`PiPoolKey`) REFERENCES `Pools` (`PoKey`) ON DELETE CASCADE
) ENGINE=InnoDB AUTO_INCREMENT=109 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC COMMENT='Enhanced pools table to store the images';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `PoolLinks`
--

DROP TABLE IF EXISTS `PoolLinks`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `PoolLinks` (
  `PlKey` bigint unsigned NOT NULL AUTO_INCREMENT COMMENT 'Link entry ID',
  `PlPoolKey` bigint unsigned NOT NULL COMMENT 'FK to Pools.PoKey',
  `PlType` enum('social','website') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Link category: social or website',
  `PlPlatform` enum('website','whitepaper','twitter','reddit','telegram','discord','medium','instagram','tiktok','youtube','linkedin','twitch','spotify','naver','wechat','soundcloud','dexscreener','docs','other') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Specific platform or label',
  `PlUrl` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'External URL',
  `PlLabel` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Optional label (e.g., "Docs", "Community")',
  `PlIsActive` tinyint(1) DEFAULT '1' COMMENT 'Active status',
  `PlCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`PlKey`),
  KEY `PlPoolKey` (`PlPoolKey`),
  CONSTRAINT `PoolLinks_ibfk_1` FOREIGN KEY (`PlPoolKey`) REFERENCES `Pools` (`PoKey`) ON DELETE CASCADE
) ENGINE=InnoDB AUTO_INCREMENT=117 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC COMMENT='Enhanced pools table to store the websites and social media';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `Pools`
--

DROP TABLE IF EXISTS `Pools`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `Pools` (
  `PoKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `PoName` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Pool display name (e.g., ETH/USDC)',
  `PoSlug` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'URL-friendly pool identifier',
  `PoChainId` int unsigned NOT NULL DEFAULT '146' COMMENT 'Blockchain network ID',
  `PoToken0` bigint unsigned NOT NULL COMMENT 'First token in the pair',
  `PoToken1` bigint unsigned NOT NULL COMMENT 'Second token in the pair',
  `PoPoolAddress` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Pool contract address',
  `PoPoolAddressClean` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Pool contract address',
  `PoDexId` varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'DEX identifier (wagmi, uniswap, etc.)',
  `PoDexscreenerUrl` varchar(500) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'DexScreener URL for this pool',
  `PoPriceNative` decimal(20,8) DEFAULT NULL COMMENT 'Price in native currency',
  `PoFdv` decimal(20,2) DEFAULT NULL COMMENT 'Fully Diluted Valuation',
  `PoMarketCap` decimal(20,2) DEFAULT NULL COMMENT 'Market Capitalization',
  `PoTxBuys5m` int DEFAULT '0' COMMENT '5-minute buy transactions',
  `PoTxBuys6h` int DEFAULT '0' COMMENT '6-hour buy transactions',
  `PoTxBuys24h` int DEFAULT '0' COMMENT '24-hour buy transactions',
  `PoTxSells5m` int DEFAULT '0' COMMENT '5-minute sell transactions',
  `PoTxSells6h` int DEFAULT '0' COMMENT '6-hour sell transactions',
  `PoTxSells24h` int DEFAULT '0' COMMENT '24-hour sell transactions',
  `PoImageUrl` varchar(500) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Pool/Token image URL',
  `PoWebsites` json DEFAULT NULL COMMENT 'Associated websites JSON array',
  `PoSocials` json DEFAULT NULL COMMENT 'Social media links JSON array',
  `PoFarmAddress` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Farming/staking contract address',
  `PoRouterAddress` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Router contract address',
  `PoFactoryAddress` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Factory contract address',
  `PoTvl` decimal(20,2) DEFAULT '0.00' COMMENT 'Total Value Locked in USD',
  `PoTvlToken0` decimal(64,0) DEFAULT '0' COMMENT 'TVL in token0 raw units',
  `PoTvlToken1` decimal(64,0) DEFAULT '0' COMMENT 'TVL in token1 raw units',
  `PoPriceChange5m` decimal(10,4) DEFAULT '0.0000' COMMENT '5-minute price change percentage',
  `PoPriceChange6h` decimal(10,4) DEFAULT '0.0000' COMMENT '6-hour price change percentage',
  `PoTvlChange1h` decimal(8,4) DEFAULT '0.0000' COMMENT '1h TVL change percentage',
  `PoTvlChange24h` decimal(8,4) DEFAULT '0.0000' COMMENT '24h TVL change percentage',
  `PoTvlChange7d` decimal(8,4) DEFAULT '0.0000' COMMENT '7d TVL change percentage',
  `PoApr` decimal(8,4) DEFAULT '0.0000' COMMENT 'Annual Percentage Rate',
  `PoApy` decimal(8,4) DEFAULT '0.0000' COMMENT 'Annual Percentage Yield (compounded)',
  `PoBaseApr` decimal(8,4) DEFAULT '0.0000' COMMENT 'Base APR from trading fees',
  `PoRewardApr` decimal(8,4) DEFAULT '0.0000' COMMENT 'Additional APR from rewards',
  `PoVolume5m` decimal(20,2) DEFAULT '0.00' COMMENT '5-minute trading volume in USD',
  `PoVolume6h` decimal(20,2) DEFAULT '0.00' COMMENT '6-hour trading volume in USD',
  `PoVolume1h` decimal(20,2) DEFAULT '0.00' COMMENT '1h trading volume in USD',
  `PoVolume24h` decimal(20,2) DEFAULT '0.00' COMMENT '24h trading volume in USD',
  `PoVolume7d` decimal(20,2) DEFAULT '0.00' COMMENT '7d trading volume in USD',
  `PoVolume30d` decimal(20,2) DEFAULT '0.00' COMMENT '30d trading volume in USD',
  `PoVolumeChange24h` decimal(8,4) DEFAULT '0.0000' COMMENT '24h volume change percentage',
  `PoFees1h` decimal(20,2) DEFAULT '0.00' COMMENT '1h fees collected in USD',
  `PoFees24h` decimal(20,2) DEFAULT '0.00' COMMENT '24h fees collected in USD',
  `PoFees7d` decimal(20,2) DEFAULT '0.00' COMMENT '7d fees collected in USD',
  `PoLiquidity` decimal(64,0) DEFAULT '0' COMMENT 'Pool liquidity in raw units',
  `PoLiquidityUsd` decimal(20,2) DEFAULT '0.00' COMMENT 'Pool liquidity in USD',
  `PoPoolType` enum('v2','v3','stable','weighted','balancer','curve') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT 'v2' COMMENT 'Type of AMM pool',
  `PoFeeTier` decimal(8,6) DEFAULT '0.000000' COMMENT 'Pool fee tier (e.g., 0.003 for 0.3%)',
  `PoTickSpacing` int DEFAULT NULL COMMENT 'Tick spacing for concentrated liquidity',
  `PoSqrtPriceX96` decimal(64,0) DEFAULT NULL COMMENT 'Current sqrt price for v3 pools',
  `PoTick` int DEFAULT NULL COMMENT 'Current tick for v3 pools',
  `PoToken0Price` decimal(36,18) DEFAULT NULL COMMENT 'Price of token0 in terms of token1',
  `PoToken1Price` decimal(36,18) DEFAULT NULL COMMENT 'Price of token1 in terms of token0',
  `PoPriceUsdToken0` decimal(36,18) DEFAULT NULL COMMENT 'USD price of token0',
  `PoPriceUsdToken1` decimal(36,18) DEFAULT NULL COMMENT 'USD price of token1',
  `PoPriceChange1h` decimal(8,4) DEFAULT '0.0000' COMMENT '1h price change percentage',
  `PoPriceChange24h` decimal(8,4) DEFAULT '0.0000' COMMENT '24h price change percentage',
  `PoPriceChange7d` decimal(8,4) DEFAULT '0.0000' COMMENT '7d price change percentage',
  `PoRewardsTokenID` bigint unsigned DEFAULT NULL COMMENT 'Primary rewards token',
  `PoRewardsPerDay` decimal(64,0) DEFAULT '0' COMMENT 'Daily rewards distribution',
  `PoRewardsEndDate` timestamp NULL DEFAULT NULL COMMENT 'When rewards program ends',
  `PoTotalPositions` int unsigned DEFAULT '0' COMMENT 'Number of active positions',
  `PoUniqueDepositors` int unsigned DEFAULT '0' COMMENT 'Number of unique depositors',
  `PoTxCount1h` int unsigned DEFAULT '0' COMMENT '1h transaction count',
  `PoTxCount24h` int unsigned DEFAULT '0' COMMENT '24h transaction count',
  `PoTxCount7d` int unsigned DEFAULT '0' COMMENT '7d transaction count',
  `PoIsActive` tinyint(1) DEFAULT '1' COMMENT 'Whether pool is currently active',
  `PoIsPaused` tinyint(1) DEFAULT '0' COMMENT 'Whether pool is paused',
  `PoIsFarmingEnabled` tinyint(1) DEFAULT '0' COMMENT 'Whether farming rewards are active',
  `PoIsFeatured` tinyint(1) DEFAULT '0' COMMENT 'Whether pool is featured/promoted',
  `PoIsHot` tinyint(1) DEFAULT '0' COMMENT 'Whether pool is trending/hot',
  `PoRiskScore` decimal(8,2) DEFAULT '0.00' COMMENT 'Pool risk score (0-10)',
  `PoQualityScore` decimal(8,2) DEFAULT '0.00' COMMENT 'Pool quality score (0-10)',
  `PoPoolCreatedAt` timestamp NULL DEFAULT NULL COMMENT 'When pool was created on-chain',
  `PoFirstDetectedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'When we first detected this pool',
  `PoLastActivityAt` timestamp NULL DEFAULT NULL COMMENT 'Last time there was activity in the pool',
  `PoCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  `PoUpdatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`PoKey`),
  UNIQUE KEY `uk_pool_address_chain` (`PoPoolAddressClean`,`PoChainId`),
  KEY `PoToken1` (`PoToken1`),
  KEY `PoRewardsTokenID` (`PoRewardsTokenID`),
  KEY `idx_pools_tvl` (`PoTvl` DESC),
  KEY `idx_pools_apr` (`PoApr` DESC),
  KEY `idx_pools_volume_24h` (`PoVolume24h` DESC),
  KEY `idx_pools_pool_type` (`PoPoolType`),
  KEY `idx_pools_chain` (`PoChainId`),
  KEY `idx_pools_tokens` (`PoToken0`,`PoToken1`),
  KEY `idx_pools_updated` (`PoUpdatedAt`),
  KEY `idx_pools_created` (`PoCreatedAt`),
  KEY `idx_pools_address_lookup` (`PoPoolAddressClean`),
  KEY `idx_pools_address_chain` (`PoPoolAddressClean`,`PoChainId`),
  KEY `idx_pools_dex_id` (`PoDexId`),
  KEY `idx_pools_fdv` (`PoFdv` DESC),
  KEY `idx_pools_market_cap` (`PoMarketCap` DESC),
  KEY `idx_pools_volume_5m` (`PoVolume5m` DESC),
  KEY `idx_pools_volume_6h` (`PoVolume6h` DESC),
  KEY `idx_pools_tx_activity` (`PoTxBuys24h` DESC,`PoTxSells24h` DESC),
  KEY `idx_pools_price_change_5m` (`PoPriceChange5m` DESC),
  KEY `idx_pools_price_change_6h` (`PoPriceChange6h` DESC),
  KEY `idx_pools_active_tvl` (`PoIsActive`,`PoTvl` DESC),
  KEY `idx_pools_active_volume` (`PoIsActive`,`PoVolume24h` DESC),
  KEY `idx_pools_active_apr` (`PoIsActive`,`PoApr` DESC),
  KEY `idx_pools_featured_tvl` (`PoIsFeatured`,`PoTvl` DESC),
  KEY `idx_pools_hot_volume` (`PoIsHot`,`PoVolume24h` DESC),
  KEY `idx_pools_chain_active` (`PoChainId`,`PoIsActive`),
  KEY `idx_pools_type_active` (`PoPoolType`,`PoIsActive`),
  KEY `idx_pools_farming_apr` (`PoIsFarmingEnabled`,`PoApr` DESC),
  KEY `idx_pools_dex_tvl` (`PoDexId`,`PoTvl` DESC),
  KEY `idx_pools_dex_volume` (`PoDexId`,`PoVolume24h` DESC),
  KEY `idx_pools_valuation` (`PoFdv` DESC,`PoMarketCap` DESC),
  KEY `idx_pools_short_term_activity` (`PoVolume5m` DESC,`PoPriceChange5m` DESC),
  KEY `idx_pools_trending` (`PoVolumeChange24h` DESC,`PoVolume24h` DESC),
  KEY `idx_pools_gainers` (`PoPriceChange24h` DESC),
  KEY `idx_pools_losers` (`PoPriceChange24h`),
  KEY `idx_pools_new` (`PoFirstDetectedAt` DESC),
  KEY `idx_pools_chain_type_active` (`PoChainId`,`PoPoolType`,`PoIsActive`),
  KEY `idx_pools_trending_score` (`PoVolumeChange24h` DESC,`PoTvlChange24h` DESC,`PoVolume24h` DESC),
  KEY `idx_pools_quality` (`PoQualityScore` DESC,`PoTvl` DESC),
  KEY `idx_pools_farming_cover` (`PoIsFarmingEnabled`,`PoApr`,`PoTvl`,`PoRewardApr`),
  KEY `idx_pools_new_listings` (`PoFirstDetectedAt` DESC,`PoIsActive`,`PoTvl` DESC),
  KEY `idx_pools_farming_active` (`PoIsFarmingEnabled`,`PoIsActive`,`PoRewardApr` DESC),
  KEY `idx_pools_search_optimized` (`PoIsActive`,`PoChainId`,`PoTvl` DESC,`PoVolume24h` DESC),
  KEY `idx_pools_yield_score` (((`PoApr` + `PoRewardApr`))),
  CONSTRAINT `Pools_ibfk_1` FOREIGN KEY (`PoToken0`) REFERENCES `Tokens` (`TkKey`) ON DELETE RESTRICT,
  CONSTRAINT `Pools_ibfk_2` FOREIGN KEY (`PoToken1`) REFERENCES `Tokens` (`TkKey`) ON DELETE RESTRICT,
  CONSTRAINT `Pools_ibfk_3` FOREIGN KEY (`PoRewardsTokenID`) REFERENCES `Tokens` (`TkKey`) ON DELETE SET NULL,
  CONSTRAINT `chk_pool_address_format` CHECK ((regexp_like(`PoPoolAddressClean`,_utf8mb4'^0x[a-fA-F0-9]{40}$') or (`PoPoolAddressClean` = _utf8mb4'')))
) ENGINE=InnoDB AUTO_INCREMENT=62 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC COMMENT='Enhanced pools table with comprehensive DexScreener integration';
/*!40101 SET character_set_client = @saved_cs_client */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
/*!50003 CREATE*/ /*!50017 DEFINER=`root`@`localhost`*/ /*!50003 TRIGGER `tr_pools_insert_safety` BEFORE INSERT ON `Pools` FOR EACH ROW BEGIN
    
    SET NEW.PoPoolAddress = fn_clean_address(NEW.PoPoolAddress);
    
    
    IF NEW.PoTvl <= 0 THEN SET NEW.PoTvl = 0.01; END IF;
    IF NEW.PoVolume24h < 0 THEN SET NEW.PoVolume24h = 0; END IF;
    IF NEW.PoLiquidity <= 0 THEN SET NEW.PoLiquidity = GREATEST(NEW.PoTvl, 0.01); END IF;
    IF NEW.PoLiquidityUsd <= 0 THEN SET NEW.PoLiquidityUsd = GREATEST(NEW.PoTvl, 0.01); END IF;
    IF NEW.PoFeeTier <= 0 THEN SET NEW.PoFeeTier = 0.003; END IF;
    
    
    IF NEW.PoApr > 10000 THEN SET NEW.PoApr = 10000; END IF;
    IF NEW.PoApr < 0 THEN SET NEW.PoApr = 0; END IF;
    
    
    IF NEW.PoChainId IS NULL OR NEW.PoChainId = 0 THEN SET NEW.PoChainId = 146; END IF;
END */;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
/*!50003 CREATE*/ /*!50017 DEFINER=`root`@`localhost`*/ /*!50003 TRIGGER `tr_pools_update_safety` BEFORE UPDATE ON `Pools` FOR EACH ROW BEGIN
    
    IF NEW.PoPoolAddress != OLD.PoPoolAddress THEN
        SET NEW.PoPoolAddress = fn_clean_address(NEW.PoPoolAddress);
    END IF;
    
    
    IF NEW.PoTvl <= 0 THEN SET NEW.PoTvl = GREATEST(OLD.PoTvl, 0.01); END IF;
    IF NEW.PoVolume24h < 0 THEN SET NEW.PoVolume24h = 0; END IF;
    IF NEW.PoLiquidity <= 0 THEN SET NEW.PoLiquidity = GREATEST(NEW.PoTvl, 0.01); END IF;
    IF NEW.PoLiquidityUsd <= 0 THEN SET NEW.PoLiquidityUsd = GREATEST(NEW.PoTvl, 0.01); END IF;
    IF NEW.PoFeeTier <= 0 THEN SET NEW.PoFeeTier = COALESCE(OLD.PoFeeTier, 0.003); END IF;
    
    
    IF NEW.PoApr > 10000 THEN SET NEW.PoApr = 10000; END IF;
    IF NEW.PoApr < 0 THEN SET NEW.PoApr = 0; END IF;
END */;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
/*!50003 CREATE*/ /*!50017 DEFINER=`root`@`localhost`*/ /*!50003 TRIGGER `tr_pools_error_detection` AFTER UPDATE ON `Pools` FOR EACH ROW BEGIN
    
    IF NEW.PoApr > 1000 AND OLD.PoApr < 1000 THEN
        INSERT INTO ErrorLog (ElErrorType, ElSeverity, ElSource, ElMessage, ElErrorData) 
        VALUES ('validation_error', 'high', 'pools_apr_validation', 
                CONCAT('Extremely high APR detected: ', NEW.PoApr, '% for pool ', NEW.PoName),
                JSON_OBJECT('pool_key', NEW.PoKey, 'pool_address', NEW.PoPoolAddressClean, 
                           'old_apr', OLD.PoApr, 'new_apr', NEW.PoApr));
    END IF;
    
    
    IF NEW.PoTvl > 0 AND OLD.PoTvl > 0 THEN
        IF (NEW.PoTvl / NULLIF(OLD.PoTvl, 0) > 10 OR OLD.PoTvl / NULLIF(NEW.PoTvl, 0) > 10) THEN
            INSERT INTO ErrorLog (ElErrorType, ElSeverity, ElSource, ElMessage, ElErrorData) 
            VALUES ('validation_error', 'medium', 'pools_tvl_validation', 
                    CONCAT('Large TVL change detected for pool ', NEW.PoName),
                    JSON_OBJECT('pool_key', NEW.PoKey, 'pool_address', NEW.PoPoolAddressClean,
                               'old_tvl', OLD.PoTvl, 'new_tvl', NEW.PoTvl));
        END IF;
    END IF;
    
    
    IF NEW.PoPoolAddressClean != OLD.PoPoolAddressClean THEN
        INSERT INTO SystemEvents (SeEventType, SeTitle, SeDescription, SeSeverity, SeDataJson) 
        VALUES ('address_cleaned', 'Pool Address Updated',
                CONCAT('Pool address changed from "', OLD.PoPoolAddressClean, '" to "', NEW.PoPoolAddressClean, '"'),
                'info',
                JSON_OBJECT('old_address', OLD.PoPoolAddressClean, 'new_address', NEW.PoPoolAddressClean));
    END IF;
END */;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
/*!50003 CREATE*/ /*!50017 DEFINER=`root`@`localhost`*/ /*!50003 TRIGGER `tr_pools_update_token_metrics` AFTER UPDATE ON `Pools` FOR EACH ROW BEGIN
    
    IF NEW.PoToken0 IS NOT NULL AND NEW.PoToken0 > 0 AND NEW.PoPoolAddressClean != '' THEN
        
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
END */;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
/*!50003 CREATE*/ /*!50017 DEFINER=`root`@`localhost`*/ /*!50003 TRIGGER `tr_pools_log_events` AFTER UPDATE ON `Pools` FOR EACH ROW BEGIN
    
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
END */;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;

--
-- Table structure for table `ProcessWalletLog`
--

DROP TABLE IF EXISTS `ProcessWalletLog`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ProcessWalletLog` (
  `PwlKey` bigint unsigned NOT NULL AUTO_INCREMENT COMMENT 'Auto-increment state ID',
  `PwlAddress` varchar(42) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Wallet address being processed',
  `PwlName` varchar(100) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Friendly label for the wallet',
  `PwlChainId` int unsigned NOT NULL DEFAULT '146' COMMENT 'Chain ID (default Sonic)',
  `PwlStartBlock` bigint unsigned NOT NULL DEFAULT '1' COMMENT 'Starting block for log retrieval',
  `PwlEndBlock` bigint unsigned DEFAULT NULL COMMENT 'Ending block (NULL = latest)',
  `PwlLastProcessedBlock` bigint unsigned NOT NULL DEFAULT '0' COMMENT 'Last successfully processed block',
  `PwlStatus` enum('pending','processing','completed','failed','partial','paused') COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'pending' COMMENT 'Current processing status',
  `PwlPriority` int unsigned DEFAULT '50' COMMENT 'Higher = process sooner',
  `PwlProvider` enum('NN','AY') COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Assigned data source: NN=NowNodes, AY=Alchemy',
  `PwlSessionId` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Session identifier for grouping',
  `PwlAssignedWorkerId` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Worker handling this wallet',
  `PwlAssignedSlot` int DEFAULT NULL COMMENT 'Worker slot assignment',
  `PwlSlotHeartbeat` timestamp NULL DEFAULT NULL COMMENT 'Worker slot heartbeat',
  `PwlSlotLeaseExpiry` timestamp NULL DEFAULT NULL COMMENT 'Lease expiry',
  `PwlBlocksProcessed` bigint unsigned NOT NULL DEFAULT '0' COMMENT 'Number of blocks processed',
  `PwlTotalLogs` bigint unsigned NOT NULL DEFAULT '0' COMMENT 'Logs retrieved for this wallet',
  `PwlApiCallCount` bigint unsigned NOT NULL DEFAULT '0' COMMENT 'Number of API calls made',
  `PwlProcessingStarted` timestamp NULL DEFAULT NULL COMMENT 'When processing started',
  `PwlProcessingCompleted` timestamp NULL DEFAULT NULL COMMENT 'When processing finished',
  `PwlLastCheckpoint` timestamp NULL DEFAULT NULL COMMENT 'Last checkpoint',
  `PwlProcessingRate` bigint unsigned NOT NULL DEFAULT '0' COMMENT 'Logs per second or blocks per second',
  `PwlRetryCount` int unsigned NOT NULL DEFAULT '0' COMMENT 'Retry attempts',
  `PwlConsecutiveErrors` int unsigned NOT NULL DEFAULT '0' COMMENT 'Consecutive errors count',
  `PwlLastError` int unsigned DEFAULT NULL COMMENT 'Error code if failed',
  `PwlErrorMessage` text COLLATE utf8mb4_unicode_ci COMMENT 'Last error message',
  `PwlCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Record creation time',
  `PwlLastSuccessfulUpdate` timestamp NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Last success update',
  `PwlLastUpdated` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT 'Last row update',
  `PwlAssignedAt` timestamp NULL DEFAULT NULL COMMENT 'When this wallet was assigned to a worker',
  PRIMARY KEY (`PwlKey`),
  UNIQUE KEY `PwlAddress` (`PwlAddress`),
  UNIQUE KEY `uq_pwl_address` (`PwlAddress`),
  KEY `idx_pwl_status_priority` (`PwlStatus`,`PwlPriority`),
  KEY `idx_pwl_lastblock` (`PwlLastProcessedBlock`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `ProcessingCheckpoints`
--

DROP TABLE IF EXISTS `ProcessingCheckpoints`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ProcessingCheckpoints` (
  `PcKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `PcComponent` varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Component name (wallet_extraction, etc.)',
  `PcLastProcessedId` bigint unsigned NOT NULL COMMENT 'Last processed record ID',
  `PcLastProcessedTimestamp` timestamp NULL DEFAULT NULL COMMENT 'Timestamp of last processed record',
  `PcTotalProcessed` bigint unsigned DEFAULT '0' COMMENT 'Total records processed',
  `PcValidWalletsFound` bigint unsigned DEFAULT '0' COMMENT 'Valid wallets found so far',
  `PcCheckpointData` json DEFAULT NULL COMMENT 'Additional checkpoint metadata',
  `PcCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  `PcUpdatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`PcKey`),
  UNIQUE KEY `uk_pc_component` (`PcComponent`),
  KEY `idx_pc_last_processed_id` (`PcLastProcessedId`),
  KEY `idx_pc_last_processed_timestamp` (`PcLastProcessedTimestamp`),
  KEY `idx_pc_total_processed` (`PcTotalProcessed`),
  KEY `idx_pc_updated` (`PcUpdatedAt`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='Processing checkpoint tracking for resumable operations';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `ProcessingGates`
--

DROP TABLE IF EXISTS `ProcessingGates`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ProcessingGates` (
  `PgKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `PgKeyID` varchar(64) COLLATE utf8mb4_unicode_ci NOT NULL,
  `PgKeyValue` varchar(64) COLLATE utf8mb4_unicode_ci NOT NULL,
  `PgUpdatedAt` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`PgKey`),
  UNIQUE KEY `uq_pgid` (`PgKeyID`)
) ENGINE=InnoDB AUTO_INCREMENT=3 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `ProcessingPerformanceLog`
--

DROP TABLE IF EXISTS `ProcessingPerformanceLog`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ProcessingPerformanceLog` (
  `PplKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `PplRunnerName` varchar(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `PplPhase` varchar(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `PplItemsTotal` int DEFAULT NULL,
  `PplMetric` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `PplValue` decimal(36,18) DEFAULT NULL,
  `PplUnit` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `PplWorkerId` varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `PplItemsSucceeded` int DEFAULT NULL,
  `PplItemsFailed` int DEFAULT NULL,
  `PplDurationMs` int DEFAULT NULL,
  `PplStartedAt` datetime DEFAULT NULL,
  `PplEndedAt` datetime DEFAULT NULL,
  `PplSuccess` tinyint DEFAULT NULL,
  `PplModule` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Module inserting the log',
  `PplOperation` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'reason for the log',
  `PplRunId` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Process ID',
  `PplStep` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `PplStatus` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `PplNotes` varchar(2000) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `PplEntity` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `PplEntityKey` bigint unsigned DEFAULT NULL COMMENT 'Number of logs found in range',
  `PplAddress` varchar(42) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Wallet address',
  `PplBlockStart` bigint unsigned DEFAULT NULL COMMENT 'Starting block number',
  `PplBlockEnd` bigint unsigned DEFAULT NULL COMMENT 'Ending block number',
  `PplLogsFound` int unsigned DEFAULT NULL COMMENT 'Number of logs found in range',
  `PplProcessingTimeMs` int unsigned DEFAULT NULL COMMENT 'Processing time in milliseconds',
  `PplApiResponseTimeMs` int unsigned DEFAULT NULL COMMENT 'API response time in milliseconds',
  `PplProcessingRate` decimal(15,4) DEFAULT NULL COMMENT 'Processing rate for this chunk',
  `PplTimestamp` timestamp NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'When this chunk was processed',
  `PplExtraJson` json DEFAULT NULL,
  `PplCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  `PplUpdatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`PplKey`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='Processing performance log for detailed analytics - v4.0.0';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `ProcessingProgress`
--

DROP TABLE IF EXISTS `ProcessingProgress`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ProcessingProgress` (
  `PpId` int NOT NULL DEFAULT '1',
  `PpTotalRows` int unsigned NOT NULL DEFAULT '0',
  `PpProcessedRows` int unsigned NOT NULL DEFAULT '0',
  `PpPendingRows` int unsigned NOT NULL DEFAULT '0',
  `PpErrorRows` int unsigned NOT NULL DEFAULT '0',
  `PpInProgressRows` int unsigned NOT NULL DEFAULT '0',
  `PpLastRefreshAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`PpId`),
  CONSTRAINT `ProcessingProgress_chk_1` CHECK ((`PpId` = 1))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `ProcessingStatistics`
--

DROP TABLE IF EXISTS `ProcessingStatistics`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ProcessingStatistics` (
  `PsKey` bigint unsigned NOT NULL AUTO_INCREMENT COMMENT 'Auto-increment statistics ID',
  `PsRunnerName` varchar(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `PsStatDate` date DEFAULT NULL,
  `PsHour` tinyint unsigned DEFAULT NULL COMMENT 'Hour of day (0-23) for hourly stats',
  `PsItemsTotal` int DEFAULT '0',
  `PsItemsSucceeded` int DEFAULT '0',
  `PsItemsFailed` int DEFAULT '0',
  `PsAvgDurationMs` int DEFAULT '0',
  `PsAvgProcessingRate` decimal(20,4) DEFAULT NULL,
  `PsMaxProcessingRate` decimal(20,4) DEFAULT NULL,
  `PsApiCallsPerSecond` decimal(20,4) DEFAULT NULL,
  `PsLogsPerSecond` decimal(20,4) DEFAULT NULL,
  `PsUniqueAddressesProcessed` int DEFAULT '0',
  `PsMemoryUsageMB` decimal(20,4) DEFAULT NULL,
  `PsCpuUsagePercent` decimal(20,4) DEFAULT NULL,
  `PsDate` date DEFAULT NULL COMMENT 'Statistics date',
  `PsWalletsProcessed` int unsigned DEFAULT '0' COMMENT 'Number of wallets processed',
  `PsLogsProcessed` bigint unsigned DEFAULT '0' COMMENT 'Number of logs processed',
  `PsTransactionsProcessed` bigint unsigned DEFAULT '0' COMMENT 'Number of transactions processed',
  `PsBlocksProcessed` bigint unsigned DEFAULT '0' COMMENT 'Number of blocks processed',
  `PsProcessingTime` decimal(10,2) DEFAULT NULL COMMENT 'Total processing time in seconds',
  `PsApiCalls` bigint unsigned DEFAULT '0' COMMENT 'Total API calls made',
  `PsErrors` int unsigned DEFAULT '0' COMMENT 'Number of errors encountered',
  `PsUpdatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `PsCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`PsKey`),
  UNIQUE KEY `uk_runner_date_hour` (`PsRunnerName`,`PsStatDate`,`PsHour`),
  KEY `idx_runner` (`PsRunnerName`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='Enhanced daily/hourly processing statistics table - v4.0.0';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `ReevalWalletHeuristics_20251016`
--

DROP TABLE IF EXISTS `ReevalWalletHeuristics_20251016`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ReevalWalletHeuristics_20251016` (
  `ScpKey` int unsigned NOT NULL,
  PRIMARY KEY (`ScpKey`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `RunnerMetrics`
--

DROP TABLE IF EXISTS `RunnerMetrics`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `RunnerMetrics` (
  `RmKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `RmDate` date NOT NULL,
  `RmTotalPools` int unsigned DEFAULT '0',
  `RmActivePools` int unsigned DEFAULT '0',
  `RmTotalTokens` int unsigned DEFAULT '0',
  `RmTotalTvl` decimal(20,2) DEFAULT '0.00',
  `RmTotalVolume24h` decimal(20,2) DEFAULT '0.00',
  `RmTotalFees24h` decimal(20,2) DEFAULT '0.00',
  `RmTotalTransactions24h` int unsigned DEFAULT '0',
  `RmAvgApr` decimal(8,4) DEFAULT '0.0000',
  `RmMedianApr` decimal(8,4) DEFAULT '0.0000',
  `RmUniqueUsers24h` int unsigned DEFAULT '0',
  `RmNewPools24h` int unsigned DEFAULT '0',
  `RmAddressCleaningCount` int unsigned DEFAULT '0',
  `RmErrorsResolved` int unsigned DEFAULT '0',
  `RmSystemUptime` decimal(5,2) DEFAULT '100.00',
  `RmLcwSyncedTokens` int unsigned DEFAULT '0',
  `RmLcwSyncSuccess` decimal(5,2) DEFAULT '100.00',
  `RmTopPoolsByTvl` json DEFAULT NULL,
  `RmTopPoolsByVolume` json DEFAULT NULL,
  `RmTopPoolsByApr` json DEFAULT NULL,
  `RmCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`RmKey`),
  UNIQUE KEY `RmDate` (`RmDate`),
  KEY `idx_platform_metrics_date` (`RmDate` DESC),
  KEY `idx_platform_metrics_tvl` (`RmTotalTvl` DESC)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `SideCarProcess`
--

DROP TABLE IF EXISTS `SideCarProcess`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `SideCarProcess` (
  `ScpKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `ScpGtlKey` bigint unsigned NOT NULL,
  `ScpGtlAddressBin` binary(20) NOT NULL,
  `ScpGtlBlockNumber` int unsigned NOT NULL,
  `ScpGtlTxHashBin` binary(32) NOT NULL,
  `ScpGtlLogIndex` int unsigned NOT NULL,
  `ScpGtlTopic0Bin` binary(32) NOT NULL,
  `ScpHasAddr` tinyint(1) DEFAULT NULL,
  `ScpGtlRemoved` tinyint NOT NULL DEFAULT '0',
  `ScpGtlAddress` char(42) CHARACTER SET ascii COLLATE ascii_bin GENERATED ALWAYS AS (lower(concat(_utf8mb4'0x',hex(`ScpGtlAddressBin`)))) VIRTUAL,
  `ScpGtlTxHash` char(66) CHARACTER SET ascii COLLATE ascii_bin GENERATED ALWAYS AS (lower(concat(_utf8mb4'0x',hex(`ScpGtlTxHashBin`)))) VIRTUAL,
  `ScpGtlTopic0` char(66) CHARACTER SET ascii COLLATE ascii_bin GENERATED ALWAYS AS (lower(concat(_utf8mb4'0x',hex(`ScpGtlTopic0Bin`)))) VIRTUAL,
  `ScpGtlTopic1Bin` varbinary(32) DEFAULT NULL,
  `ScpGtlTopic2Bin` varbinary(32) DEFAULT NULL,
  `ScpGtlTopic3Bin` varbinary(32) DEFAULT NULL,
  `ScpClass` tinyint unsigned DEFAULT NULL,
  `ScpHasAddrField` tinyint NOT NULL DEFAULT '0',
  `ScpLikelyWallet` tinyint NOT NULL DEFAULT '0',
  `ScpNoWalletReason` varchar(64) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `ScpDecisionSrc` enum('abi','heuristics','manual') COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `ScpSigVersion` int unsigned DEFAULT NULL,
  `ScpSigEvaluatedAt` timestamp NULL DEFAULT NULL,
  `ScpEventName` varchar(200) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Event associated with getlog',
  `ScpSkip` tinyint NOT NULL DEFAULT '0',
  `ScpFunctionName` varchar(200) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Function associated with trascation hash',
  `ScpRouterCandidate` tinyint(1) NOT NULL DEFAULT '0' COMMENT '1 if log is likely from router/AMM interaction',
  `ScpNeedsTx` tinyint(1) NOT NULL DEFAULT '0' COMMENT '1 if wallet extraction requires tx.input decode',
  `ScpFuncSelector` varbinary(4) DEFAULT NULL COMMENT 'Function selector from tx.input (first 4 bytes after 0x)',
  `ScpQueue` int unsigned NOT NULL DEFAULT '0',
  `ScpState` enum('pending','need_decode','need_fetch_tx','need_tx_proc','need_fetch_trace','work_decode','work_fetch_tx','work_tx_proc','work_fetch_trace','completed','failed','skipped','stale') COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'pending',
  `ScpNeedsTrace` tinyint NOT NULL DEFAULT '0',
  `ScpClaimedBy` varchar(64) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `ScpClaimedAt` timestamp NULL DEFAULT NULL,
  `ScpAttempts` smallint unsigned NOT NULL DEFAULT '0',
  `ScpLastError` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `ScpProcessedAt` timestamp NULL DEFAULT NULL,
  `ScpCompletedAt` timestamp NULL DEFAULT NULL,
  `ScpCreatedAt` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `ScpUpdatedAt` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `ScpHeuristics` tinyint NOT NULL DEFAULT '0' COMMENT '0=pending heuristics backfill; 1=applied from EventHeuristics',
  PRIMARY KEY (`ScpKey`),
  UNIQUE KEY `uk_scp_gtlkey` (`ScpGtlKey`),
  UNIQUE KEY `uk_scp_txlog_bin` (`ScpGtlTxHashBin`,`ScpGtlLogIndex`),
  KEY `idx_scp_lane_state` (`ScpQueue`,`ScpSkip`,`ScpState`,`ScpGtlBlockNumber`,`ScpGtlLogIndex`),
  KEY `idx_scp_claim` (`ScpState`,`ScpClaimedBy`,`ScpClaimedAt`),
  KEY `idx_scp_topic0_bin` (`ScpGtlTopic0Bin`),
  KEY `idx_scp_address_bin` (`ScpGtlAddressBin`),
  KEY `idx_scp_txhash_bin` (`ScpGtlTxHashBin`),
  KEY `idx_scp_topic1_bin` (`ScpGtlTopic1Bin`),
  KEY `idx_scp_topic2_bin` (`ScpGtlTopic2Bin`),
  KEY `idx_scp_topic3_bin` (`ScpGtlTopic3Bin`),
  KEY `idx_scp_state_decision` (`ScpState`,`ScpDecisionSrc`,`ScpKey`),
  KEY `idx_scp_skip_state_queue` (`ScpSkip`,`ScpState`,`ScpQueue`),
  KEY `idx_scp_func_selector` (`ScpFuncSelector`),
  KEY `idx_scp_needs_tx` (`ScpNeedsTx`,`ScpState`),
  KEY `idx_scp_router` (`ScpRouterCandidate`,`ScpState`),
  KEY `scp_claim_v1` (`ScpState`,`ScpQueue`,`ScpClaimedBy`,`ScpGtlBlockNumber`,`ScpKey`),
  KEY `scp_need_hashes_v1` (`ScpState`,`ScpGtlBlockNumber`,`ScpGtlTxHashBin`)
) ENGINE=InnoDB AUTO_INCREMENT=1000001 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `SystemConfig`
--

DROP TABLE IF EXISTS `SystemConfig`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `SystemConfig` (
  `ScKey` int unsigned NOT NULL AUTO_INCREMENT,
  `ScConfigKey` varchar(200) COLLATE utf8mb4_unicode_ci NOT NULL,
  `ScConfigValue` text COLLATE utf8mb4_unicode_ci NOT NULL,
  `ScConfigType` enum('string','number','boolean','json') COLLATE utf8mb4_unicode_ci DEFAULT 'string',
  `ScDescription` text COLLATE utf8mb4_unicode_ci,
  `ScIsSecret` tinyint(1) DEFAULT '0',
  `ScEnvironment` varchar(20) COLLATE utf8mb4_unicode_ci DEFAULT 'production',
  `ScValidationRule` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `ScLastModifiedBy` varchar(100) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `ScCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  `ScUpdatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`ScKey`),
  UNIQUE KEY `ScConfigKey` (`ScConfigKey`),
  KEY `idx_system_config_key` (`ScConfigKey`),
  KEY `idx_system_config_env` (`ScEnvironment`),
  KEY `idx_system_config_type` (`ScConfigType`)
) ENGINE=InnoDB AUTO_INCREMENT=5037 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC COMMENT='System configuration settings with type validation and environment support';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `SystemEvents`
--

DROP TABLE IF EXISTS `SystemEvents`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `SystemEvents` (
  `SeKey` int unsigned NOT NULL AUTO_INCREMENT,
  `SeEventType` varchar(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `SeDescription` text CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `SeSeverity` enum('info','warning','error','critical') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'info',
  `SeStatus` enum('active','resolved','snoozed') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'active',
  `SeDataJson` json DEFAULT NULL,
  `SeNotificationSent` tinyint NOT NULL DEFAULT '0',
  `SeProcessingTimeMs` int DEFAULT NULL,
  `SeCreatedAt` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `SeRunnerName` varchar(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `SeResolvedAt` datetime DEFAULT NULL,
  `SeResolutionMessage` varchar(512) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  PRIMARY KEY (`SeKey`),
  KEY `idx_data_setype` (`SeEventType`),
  KEY `idx_data_seseverity` (`SeSeverity`),
  KEY `idx_data_sestatus` (`SeStatus`),
  KEY `idx_data_secreatedat` (`SeCreatedAt`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `SystemLogs`
--

DROP TABLE IF EXISTS `SystemLogs`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `SystemLogs` (
  `SlKey` bigint NOT NULL AUTO_INCREMENT,
  `SlLevel` varchar(16) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `SlLogger` varchar(128) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `SlMessage` text CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `SlCreatedAt` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `SlExtra` json DEFAULT NULL,
  PRIMARY KEY (`SlKey`),
  KEY `sl_level_ts` (`SlLevel`,`SlCreatedAt`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `TokenImages`
--

DROP TABLE IF EXISTS `TokenImages`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `TokenImages` (
  `TiKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `TiTkKey` bigint unsigned NOT NULL COMMENT 'References Tokens.TkKey',
  `TiImageType` enum('png32','png64','webp32','webp64','svg','custom') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `TiImageUrl` varchar(1000) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Image URL',
  `TiImageSource` enum('live_coin_watch','dexscreener','coingecko','coinmarketcap','manual') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT 'live_coin_watch',
  `TiIsActive` tinyint(1) DEFAULT '1' COMMENT 'Whether image URL is still active',
  `TiLastChecked` timestamp NULL DEFAULT NULL COMMENT 'Last time image URL was verified',
  `TiResponseCode` int DEFAULT NULL COMMENT 'Last HTTP response code when checked',
  `TiFileSize` int unsigned DEFAULT NULL COMMENT 'Image file size in bytes',
  `TiImageHash` varchar(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Hash of image content for deduplication',
  `TiCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  `TiUpdatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`TiKey`),
  UNIQUE KEY `uk_token_image_type_source` (`TiTkKey`,`TiImageType`,`TiImageSource`),
  KEY `idx_token_images_token` (`TiTkKey`),
  KEY `idx_token_images_type` (`TiImageType`),
  KEY `idx_token_images_source` (`TiImageSource`),
  KEY `idx_token_images_active` (`TiIsActive`),
  KEY `idx_token_images_hash` (`TiImageHash`),
  CONSTRAINT `TokenImages_ibfk_1` FOREIGN KEY (`TiTkKey`) REFERENCES `Tokens` (`TkKey`) ON DELETE CASCADE
) ENGINE=InnoDB AUTO_INCREMENT=17 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC COMMENT='Token image URLs with source tracking and verification';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `TokenPriceHistory`
--

DROP TABLE IF EXISTS `TokenPriceHistory`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `TokenPriceHistory` (
  `TphKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `TphTkKey` bigint unsigned NOT NULL COMMENT 'References Tokens.TkKey - referential integrity maintained at application level',
  `TphPrice` decimal(36,18) NOT NULL,
  `TphVolume` decimal(20,2) DEFAULT '0.00',
  `TphMarketCap` decimal(20,2) DEFAULT '0.00',
  `TphTimestamp` timestamp NOT NULL,
  `TphSource` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `TphInterval` enum('1m','5m','15m','1h','4h','1d') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT '1h',
  PRIMARY KEY (`TphKey`,`TphTimestamp`),
  UNIQUE KEY `uk_token_price_interval` (`TphTkKey`,`TphTimestamp`,`TphInterval`),
  KEY `idx_token_price_timestamp` (`TphTkKey`,`TphTimestamp` DESC),
  KEY `idx_token_price_history_chart` (`TphTkKey`,`TphInterval`,`TphTimestamp` DESC),
  KEY `idx_token_price_interval` (`TphInterval`,`TphTimestamp` DESC),
  KEY `idx_token_price_token_key` (`TphTkKey`)
) ENGINE=InnoDB AUTO_INCREMENT=46 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC COMMENT='Token price history with time-based partitioning - referential integrity at application level'
/*!50100 PARTITION BY RANGE (unix_timestamp(`TphTimestamp`))
(PARTITION p_old VALUES LESS THAN (1704067200) ENGINE = InnoDB,
 PARTITION p_2024_q1 VALUES LESS THAN (1711929600) ENGINE = InnoDB,
 PARTITION p_2024_q2 VALUES LESS THAN (1719792000) ENGINE = InnoDB,
 PARTITION p_2024_q3 VALUES LESS THAN (1727740800) ENGINE = InnoDB,
 PARTITION p_2024_q4 VALUES LESS THAN (1735689600) ENGINE = InnoDB,
 PARTITION p_2025_q1 VALUES LESS THAN (1743465600) ENGINE = InnoDB,
 PARTITION p_2025_q2 VALUES LESS THAN (1751328000) ENGINE = InnoDB,
 PARTITION p_2025_q3 VALUES LESS THAN (1759276800) ENGINE = InnoDB,
 PARTITION p_2025_q4 VALUES LESS THAN (1767225600) ENGINE = InnoDB,
 PARTITION p_2026_q1 VALUES LESS THAN (1775001600) ENGINE = InnoDB,
 PARTITION p_2026_q2 VALUES LESS THAN (1782864000) ENGINE = InnoDB,
 PARTITION p_current VALUES LESS THAN MAXVALUE ENGINE = InnoDB) */;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `TokenSocialLinks`
--

DROP TABLE IF EXISTS `TokenSocialLinks`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `TokenSocialLinks` (
  `TslKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `TslTkKey` bigint unsigned NOT NULL COMMENT 'References Tokens.TkKey',
  `TslPlatform` enum('website','whitepaper','twitter','reddit','telegram','discord','medium','instagram','tiktok','youtube','linkedin','twitch','spotify','naver','wechat','soundcloud','other') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `TslUrl` varchar(1000) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Social platform URL',
  `TslIsActive` tinyint(1) DEFAULT '1' COMMENT 'Whether link is still active',
  `TslLastChecked` timestamp NULL DEFAULT NULL COMMENT 'Last time link was verified',
  `TslResponseCode` int DEFAULT NULL COMMENT 'Last HTTP response code when checked',
  `TslCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  `TslUpdatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`TslKey`),
  UNIQUE KEY `uk_token_social_platform` (`TslTkKey`,`TslPlatform`),
  KEY `idx_social_links_platform` (`TslPlatform`),
  KEY `idx_social_links_token` (`TslTkKey`),
  KEY `idx_social_links_active` (`TslIsActive`),
  KEY `idx_social_links_last_checked` (`TslLastChecked` DESC),
  CONSTRAINT `TokenSocialLinks_ibfk_1` FOREIGN KEY (`TslTkKey`) REFERENCES `Tokens` (`TkKey`) ON DELETE CASCADE
) ENGINE=InnoDB AUTO_INCREMENT=22 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC COMMENT='Normalized social media links for tokens';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `Tokens`
--

DROP TABLE IF EXISTS `Tokens`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `Tokens` (
  `TkKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `TkAddress` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Token contract address (0x...)',
  `TkChainId` int unsigned NOT NULL DEFAULT '146' COMMENT 'Blockchain network ID',
  `TkName` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Token full name',
  `TkSymbol` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Token symbol',
  `TkDecimals` tinyint unsigned DEFAULT '18' COMMENT 'Token decimal places',
  `TkLogoUrl` text CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci COMMENT 'Token logo image URL (legacy)',
  `TkTotalSupply` decimal(64,0) DEFAULT NULL COMMENT 'Token total supply (raw units)',
  `TkCirculatingSupply` decimal(64,0) DEFAULT NULL COMMENT 'Circulating supply',
  `TkMaxSupply` decimal(64,0) DEFAULT NULL COMMENT 'Maximum supply',
  `TkMarketCap` decimal(20,2) DEFAULT NULL COMMENT 'Market capitalization in USD',
  `TkPriceUsd` decimal(36,18) DEFAULT NULL COMMENT 'Current token price in USD (high precision)',
  `TkPriceChange1h` decimal(8,4) DEFAULT '0.0000' COMMENT '1h price change percentage',
  `TkPriceChange24h` decimal(8,4) DEFAULT '0.0000' COMMENT '24h price change percentage',
  `TkPriceChange7d` decimal(8,4) DEFAULT '0.0000' COMMENT '7d price change percentage',
  `TkVolume1h` decimal(20,2) DEFAULT '0.00' COMMENT '1h trading volume in USD',
  `TkVolume24h` decimal(20,2) DEFAULT '0.00' COMMENT '24h trading volume in USD',
  `TkVolume7d` decimal(20,2) DEFAULT '0.00' COMMENT '7d trading volume in USD',
  `TkLiquidity` decimal(20,2) DEFAULT '0.00' COMMENT 'Total liquidity across all pools',
  `TkPoolCount` int unsigned DEFAULT '0' COMMENT 'Number of pools containing this token',
  `TkTxCount24h` int unsigned DEFAULT '0' COMMENT '24h transaction count',
  `TkHolderCount` int unsigned DEFAULT '0' COMMENT 'Number of token holders',
  `TkIsVerified` tinyint(1) DEFAULT '0' COMMENT 'Whether token is verified',
  `TkIsActive` tinyint(1) DEFAULT '1' COMMENT 'Whether token is still active',
  `TkIsLcw` tinyint(1) DEFAULT '1' COMMENT 'If the contract is on Live Coin Watch',
  `TkIsScam` tinyint(1) DEFAULT '0' COMMENT 'Whether token is flagged as scam',
  `TkRiskScore` decimal(3,2) DEFAULT '0.00' COMMENT 'Risk score (0-10)',
  `TkLcwName` varchar(60) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Live Coin name',
  `TkLcwRank` int unsigned DEFAULT NULL COMMENT 'Live Coin Watch rank',
  `TkLcwAge` int unsigned DEFAULT NULL COMMENT 'Token age in days from Live Coin Watch',
  `TkLcwColor` varchar(10) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Brand color from Live Coin Watch (hex)',
  `TkLcwExchanges` int unsigned DEFAULT '0' COMMENT 'Number of exchanges from LCW',
  `TkLcwMarkets` int unsigned DEFAULT '0' COMMENT 'Number of markets from LCW',
  `TkLcwPairs` int unsigned DEFAULT '0' COMMENT 'Number of trading pairs from LCW',
  `TkLcwCategories` json DEFAULT NULL COMMENT 'Token categories from LCW (JSON array)',
  `TkLcwAllTimeHighUsd` decimal(36,18) DEFAULT NULL COMMENT 'All-time high price in USD from LCW',
  `TkLcwCirculatingSupply` decimal(36,18) DEFAULT NULL COMMENT 'Circulating Supply from LCW',
  `TkLcwTotalSupply` decimal(36,18) DEFAULT NULL COMMENT 'Total Supply from LCW',
  `TkLcwMaxSupply` decimal(36,18) DEFAULT NULL COMMENT 'Max Supply from LCW',
  `TkLcwRate` decimal(36,18) DEFAULT NULL COMMENT 'Current rate from Live Coin Watch',
  `TkLcwVolume` decimal(20,2) DEFAULT NULL COMMENT 'Volume from Live Coin Watch',
  `TkLcwCap` decimal(20,2) DEFAULT NULL COMMENT 'Market cap from Live Coin Watch',
  `TkLcwLiquidity` decimal(20,2) DEFAULT NULL COMMENT 'Liquidity from Live Coin Watch',
  `TkLcwCode` varchar(60) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Live Coin code',
  `TkLcwDeltaHour` decimal(8,6) DEFAULT NULL COMMENT 'Hourly price delta from LCW',
  `TkLcwDeltaDay` decimal(8,6) DEFAULT NULL COMMENT 'Daily price delta from LCW',
  `TkLcwDeltaWeek` decimal(8,6) DEFAULT NULL COMMENT 'Weekly price delta from LCW',
  `TkLcwDeltaMonth` decimal(8,6) DEFAULT NULL COMMENT 'Monthly price delta from LCW',
  `TkLcwDeltaQuarter` decimal(8,6) DEFAULT NULL COMMENT 'Quarterly price delta from LCW',
  `TkLcwDeltaYear` decimal(8,6) DEFAULT NULL COMMENT 'Yearly price delta from LCW',
  `TkLcwPng32` varchar(500) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'PNG 32x32 image URL from LCW',
  `TkLcwPng64` varchar(500) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'PNG 64x64 image URL from LCW',
  `TkLcwWebp32` varchar(500) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'WebP 32x32 image URL from LCW',
  `TkLcwWebp64` varchar(500) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'WebP 64x64 image URL from LCW',
  `TkLcwLinks` json DEFAULT NULL COMMENT 'Complete social links object from LCW',
  `TkLcwLastSync` timestamp NULL DEFAULT NULL COMMENT 'Last Live Coin Watch data sync',
  `TkLcwSyncStatus` enum('pending','success','failed','not_found') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT 'pending' COMMENT 'LCW sync status',
  `TkLcwSyncError` text CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci COMMENT 'Last sync error message if any',
  `TkFirstSeenAt` timestamp NULL DEFAULT NULL COMMENT 'When token was first detected',
  `TkLastActivityAt` timestamp NULL DEFAULT NULL COMMENT 'Last activity timestamp',
  `TkCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  `TkUpdatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`TkKey`),
  UNIQUE KEY `uk_token_address_chain` (`TkAddress`,`TkChainId`),
  KEY `idx_tokens_symbol` (`TkSymbol`),
  KEY `idx_tokens_name` (`TkName`(50)),
  KEY `idx_tokens_active_verified` (`TkIsActive`,`TkIsVerified`),
  KEY `idx_tokens_market_cap` (`TkMarketCap` DESC),
  KEY `idx_tokens_volume_24h` (`TkVolume24h` DESC),
  KEY `idx_tokens_price_change_24h` (`TkPriceChange24h` DESC),
  KEY `idx_tokens_updated` (`TkUpdatedAt`),
  KEY `idx_tokens_chain` (`TkChainId`),
  KEY `idx_tokens_risk_score` (`TkRiskScore`),
  KEY `idx_tokens_address_lookup` (`TkAddress`),
  KEY `idx_tokens_lcw_rank` (`TkLcwRank`),
  KEY `idx_tokens_lcw_code` (`TkLcwCode`),
  KEY `idx_tokens_lcw_sync_status` (`TkLcwSyncStatus`,`TkLcwLastSync`),
  KEY `idx_tokens_lcw_ath` (`TkLcwAllTimeHighUsd` DESC),
  KEY `idx_tokens_lcw_age` (`TkLcwAge`),
  KEY `idx_tokens_lcw_exchanges` (`TkLcwExchanges` DESC),
  KEY `idx_tokens_lcw_volume` (`TkLcwVolume` DESC),
  KEY `idx_tokens_lcw_delta_day` (`TkLcwDeltaDay` DESC),
  KEY `idx_tokens_lcw_delta_week` (`TkLcwDeltaWeek` DESC),
  KEY `idx_tokens_active_volume` (`TkIsActive`,`TkVolume24h` DESC),
  KEY `idx_tokens_verified_market_cap` (`TkIsVerified`,`TkMarketCap` DESC),
  KEY `idx_tokens_chain_verified` (`TkChainId`,`TkIsVerified`,`TkMarketCap` DESC),
  KEY `idx_tokens_chain_active` (`TkChainId`,`TkIsActive`),
  KEY `idx_tokens_price_volume_cover` (`TkIsActive`,`TkPriceUsd`,`TkVolume24h`,`TkMarketCap`),
  KEY `idx_tokens_trending` (`TkIsActive`,`TkPriceChange24h` DESC,`TkVolume24h` DESC),
  KEY `idx_tokens_lcw_trending` (`TkLcwRank`,`TkLcwDeltaDay` DESC,`TkLcwVolume` DESC),
  KEY `idx_tokens_lcw_active_rank` (`TkIsActive`,`TkLcwRank`),
  KEY `idx_tokens_lcw_sync_active` (`TkLcwSyncStatus`,`TkIsActive`,`TkLcwLastSync` DESC),
  KEY `idx_tokens_lcw_performance` (`TkLcwDeltaDay` DESC,`TkLcwDeltaWeek` DESC,`TkLcwVolume` DESC),
  CONSTRAINT `chk_token_address_format` CHECK ((regexp_like(`TkAddress`,_utf8mb4'^0x[a-fA-F0-9]{40}$') or (`TkAddress` = _utf8mb4'')))
) ENGINE=InnoDB AUTO_INCREMENT=67 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC COMMENT='Enhanced tokens table with comprehensive Live Coin Watch integration';
/*!40101 SET character_set_client = @saved_cs_client */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
/*!50003 CREATE*/ /*!50017 DEFINER=`root`@`localhost`*/ /*!50003 TRIGGER `tr_tokens_insert_safety` BEFORE INSERT ON `Tokens` FOR EACH ROW BEGIN
    
    SET NEW.TkAddress = fn_clean_address(NEW.TkAddress);
    
    
    IF NEW.TkChainId IS NULL OR NEW.TkChainId = 0 THEN SET NEW.TkChainId = 146; END IF;
    
    
    IF NEW.TkVolume24h < 0 THEN SET NEW.TkVolume24h = 0; END IF;
    IF NEW.TkLiquidity < 0 THEN SET NEW.TkLiquidity = 0; END IF;
    IF NEW.TkPoolCount < 0 THEN SET NEW.TkPoolCount = 0; END IF;
END */;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
/*!50003 CREATE*/ /*!50017 DEFINER=`root`@`localhost`*/ /*!50003 TRIGGER `tr_tokens_update_safety` BEFORE UPDATE ON `Tokens` FOR EACH ROW BEGIN
    
    IF NEW.TkAddress != OLD.TkAddress THEN
        SET NEW.TkAddress = fn_clean_address(NEW.TkAddress);
    END IF;
    
    
    IF NEW.TkVolume24h < 0 THEN SET NEW.TkVolume24h = 0; END IF;
    IF NEW.TkLiquidity < 0 THEN SET NEW.TkLiquidity = 0; END IF;
    IF NEW.TkPoolCount < 0 THEN SET NEW.TkPoolCount = 0; END IF;
END */;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;

--
-- Table structure for table `Transactions`
--

DROP TABLE IF EXISTS `Transactions`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `Transactions` (
  `TxKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `TxHashBin` binary(32) DEFAULT NULL,
  `TxFrom` binary(20) DEFAULT NULL,
  `TxTo` binary(20) DEFAULT NULL,
  `TxInput` longblob,
  `TxBlockNumber` int unsigned DEFAULT NULL,
  `TxIndex` int unsigned DEFAULT NULL,
  `TxStatus` tinyint DEFAULT NULL,
  `TxCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`TxKey`),
  UNIQUE KEY `uq_tx_hash` (`TxHashBin`),
  UNIQUE KEY `uq_tx_block_index` (`TxBlockNumber`,`TxIndex`),
  KEY `idx_txtx_from` (`TxFrom`),
  KEY `idx_txtx_to` (`TxTo`),
  KEY `idx_txtx_block` (`TxBlockNumber`)
) ENGINE=InnoDB AUTO_INCREMENT=3850055 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;
/*!40101 SET character_set_client = @saved_cs_client */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
/*!50003 CREATE*/ /*!50017 DEFINER=`root`@`localhost`*/ /*!50003 TRIGGER `trg_transactions_after_ins` AFTER INSERT ON `Transactions` FOR EACH ROW BEGIN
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
END */;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
/*!50003 CREATE*/ /*!50017 DEFINER=`root`@`localhost`*/ /*!50003 TRIGGER `trg_transactions_after_upd` AFTER UPDATE ON `Transactions` FOR EACH ROW BEGIN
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
END */;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;

--
-- Table structure for table `UserPositions`
--

DROP TABLE IF EXISTS `UserPositions`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `UserPositions` (
  `UpKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `UpPoKey` bigint unsigned NOT NULL,
  `UpUserAddress` varchar(42) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
  `UpPositionID` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `UpLiquidity` decimal(64,0) DEFAULT '0',
  `UpLiquidityUsd` decimal(20,2) DEFAULT '0.00',
  `UpToken0Amount` decimal(64,0) DEFAULT '0',
  `UpToken1Amount` decimal(64,0) DEFAULT '0',
  `UpTickLower` int DEFAULT NULL,
  `UpTickUpper` int DEFAULT NULL,
  `UpPriceLower` decimal(36,18) DEFAULT NULL,
  `UpPriceUpper` decimal(36,18) DEFAULT NULL,
  `UpStakedAmount` decimal(64,0) DEFAULT '0',
  `UpPendingRewards` decimal(64,0) DEFAULT '0',
  `UpClaimedRewards` decimal(64,0) DEFAULT '0',
  `UpFeesUsd` decimal(20,2) DEFAULT '0.00',
  `UpImpermanentLoss` decimal(20,2) DEFAULT '0.00',
  `UpIsActive` tinyint(1) DEFAULT '1',
  `UpOpenedAt` timestamp NULL DEFAULT NULL,
  `UpClosedAt` timestamp NULL DEFAULT NULL,
  `UpCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  `UpUpdatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`UpKey`),
  UNIQUE KEY `uk_user_pool_position` (`UpUserAddress`,`UpPoKey`,`UpPositionID`),
  KEY `idx_user_positions_pool` (`UpPoKey`),
  KEY `idx_user_positions_user` (`UpUserAddress`),
  KEY `idx_user_positions_active` (`UpIsActive`),
  KEY `idx_user_positions_liquidity` (`UpLiquidityUsd` DESC),
  CONSTRAINT `UserPositions_ibfk_1` FOREIGN KEY (`UpPoKey`) REFERENCES `Pools` (`PoKey`) ON DELETE CASCADE,
  CONSTRAINT `chk_user_address_format` CHECK (regexp_like(`UpUserAddress`,_utf8mb4'^0x[a-fA-F0-9]{40}$'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `VerifyCompleted_20251016`
--

DROP TABLE IF EXISTS `VerifyCompleted_20251016`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `VerifyCompleted_20251016` (
  `ScpKey` int unsigned NOT NULL,
  PRIMARY KEY (`ScpKey`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `WalletExtractionSessions`
--

DROP TABLE IF EXISTS `WalletExtractionSessions`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `WalletExtractionSessions` (
  `WesKey` bigint unsigned NOT NULL AUTO_INCREMENT COMMENT 'Auto-increment session key',
  `WesSessionId` varchar(36) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Unique session identifier (UUID)',
  `WesSessionName` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Human-readable session name',
  `WesDescription` text CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci COMMENT 'Session description and purpose',
  `WesStatus` enum('pending','running','paused','completed','failed','cancelled') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'pending' COMMENT 'Session processing status',
  `WesStartedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'When session started',
  `WesCompletedAt` timestamp NULL DEFAULT NULL COMMENT 'When session completed',
  `WesPausedAt` timestamp NULL DEFAULT NULL COMMENT 'When session was paused',
  `WesStartTlKey` bigint unsigned DEFAULT NULL COMMENT 'Starting PairTransactionsLogs key',
  `WesEndTlKey` bigint unsigned DEFAULT NULL COMMENT 'Ending PairTransactionsLogs key (NULL = latest)',
  `WesCurrentTlKey` bigint unsigned DEFAULT NULL COMMENT 'Current PairTransactionsLogs key being processed',
  `WesLogsProcessed` bigint unsigned NOT NULL DEFAULT '0' COMMENT 'Number of logs processed in this session',
  `WesWalletsFound` bigint unsigned NOT NULL DEFAULT '0' COMMENT 'Number of wallets found in this session',
  `WesTotalWalletsFound` bigint unsigned DEFAULT '0' COMMENT 'Total wallets found',
  `WesValidWalletsCount` bigint unsigned DEFAULT '0' COMMENT 'Number of valid wallets found',
  `WesOccurrencesCreated` bigint unsigned NOT NULL DEFAULT '0' COMMENT 'Number of wallet occurrences created',
  `WesAbisRetrieved` bigint unsigned DEFAULT '0' COMMENT 'Number of ABIs retrieved',
  `WesErrorCount` int unsigned NOT NULL DEFAULT '0' COMMENT 'Number of errors encountered',
  `WesLastError` text CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci COMMENT 'Last error message',
  `WesProcessingRate` decimal(10,2) DEFAULT NULL COMMENT 'Processing rate (logs per second)',
  `WesEstimatedCompletion` timestamp NULL DEFAULT NULL COMMENT 'Estimated completion time',
  `WesConfiguration` json DEFAULT NULL COMMENT 'Session configuration data',
  `WesFinalStats` json DEFAULT NULL COMMENT 'Final session statistics',
  `WesSessionData` json DEFAULT NULL COMMENT 'Additional session metadata',
  `WesCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Record creation timestamp',
  `WesUpdatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT 'Record last update timestamp',
  PRIMARY KEY (`WesKey`),
  UNIQUE KEY `WesSessionId` (`WesSessionId`),
  KEY `idx_wes_session_id` (`WesSessionId`),
  KEY `idx_wes_session_name` (`WesSessionName`),
  KEY `idx_wes_status` (`WesStatus`),
  KEY `idx_wes_started_at` (`WesStartedAt` DESC),
  KEY `idx_wes_current_key` (`WesCurrentTlKey`),
  KEY `idx_wes_key_range` (`WesStartTlKey`,`WesEndTlKey`),
  KEY `idx_wes_processing_stats` (`WesLogsProcessed` DESC,`WesWalletsFound` DESC),
  KEY `idx_wes_completion` (`WesCompletedAt` DESC),
  KEY `idx_wes_active_sessions` (`WesStatus`,`WesStartedAt` DESC)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC COMMENT='Wallet extraction session tracking for discovering wallets from transaction logs - v4.0.0';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `WalletInteractions`
--

DROP TABLE IF EXISTS `WalletInteractions`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `WalletInteractions` (
  `WiKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `WiWallet` binary(20) NOT NULL,
  `WiPool` binary(20) NOT NULL,
  `WiTxHash` varchar(66) COLLATE utf8mb4_unicode_ci NOT NULL,
  `WiScpKey` bigint unsigned NOT NULL,
  `WiEventName` varchar(128) COLLATE utf8mb4_unicode_ci NOT NULL,
  `WiRole` varchar(32) COLLATE utf8mb4_unicode_ci NOT NULL,
  `WiConfidence` tinyint NOT NULL,
  `WiSource` varchar(16) COLLATE utf8mb4_unicode_ci NOT NULL,
  `WiCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`WiKey`),
  UNIQUE KEY `uk_wi_wallet_pool_tx` (`WiWallet`,`WiPool`,`WiTxHash`,`WiRole`),
  KEY `idx_wi_wallet` (`WiWallet`),
  KEY `idx_wi_pool` (`WiPool`),
  KEY `idx_wi_tx` (`WiTxHash`)
) ENGINE=InnoDB AUTO_INCREMENT=1238235 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `WalletLogs`
--

DROP TABLE IF EXISTS `WalletLogs`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `WalletLogs` (
  `WlKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `WlBlockNumber` int unsigned NOT NULL,
  `WlAddress` binary(20) NOT NULL,
  `WlData` blob,
  `WlSessionId` varbinary(64) DEFAULT NULL,
  `WlTopic0` varbinary(32) DEFAULT NULL,
  `WlTopic1` varbinary(32) DEFAULT NULL,
  `WlTopic2` varbinary(32) DEFAULT NULL,
  `WlTopic3` varbinary(32) DEFAULT NULL,
  `WlTxHash` varchar(66) COLLATE utf8mb4_unicode_ci NOT NULL,
  `WlLogIndex` int unsigned NOT NULL,
  `WlRemoved` tinyint NOT NULL DEFAULT '0',
  `WlCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`WlKey`),
  UNIQUE KEY `uq_walletlog` (`WlTxHash`,`WlLogIndex`),
  KEY `idx_wl_block` (`WlBlockNumber`),
  KEY `idx_wl_address` (`WlAddress`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `WalletOccurrences`
--

DROP TABLE IF EXISTS `WalletOccurrences`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `WalletOccurrences` (
  `WoKey` bigint unsigned NOT NULL AUTO_INCREMENT COMMENT 'Auto-increment occurrence key',
  `WoAddress` varchar(42) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Wallet address',
  `WoWalletKey` bigint unsigned DEFAULT NULL,
  `WoTlKey` bigint unsigned DEFAULT NULL,
  `WoPoKey` bigint unsigned DEFAULT NULL,
  `WoSourceType` varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'transaction_log' COMMENT 'Source type where wallet was found',
  `WoSourceId` bigint unsigned DEFAULT NULL COMMENT 'Source record ID (e.g., PtlKey)',
  `WoOccurrenceCount` int unsigned DEFAULT '1' COMMENT 'Number of occurrences',
  `WoFirstSeen` timestamp NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'First time seen',
  `WoLastSeen` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT 'Last time seen',
  `WoBlockNumber` bigint unsigned DEFAULT NULL COMMENT 'Block number where found',
  `WoTransactionHash` varchar(66) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Transaction hash where found',
  `WoConfidenceScore` decimal(3,2) DEFAULT '0.50' COMMENT 'Confidence score for this occurrence',
  `WoCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Record creation timestamp',
  `WoUpdatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT 'Record last update timestamp',
  PRIMARY KEY (`WoKey`),
  UNIQUE KEY `uk_wo_address_source` (`WoAddress`,`WoSourceType`,`WoSourceId`),
  KEY `idx_wo_address` (`WoAddress`),
  KEY `idx_wo_source_type` (`WoSourceType`),
  KEY `idx_wo_source_id` (`WoSourceId`),
  KEY `idx_wo_block_number` (`WoBlockNumber`),
  KEY `idx_wo_transaction_hash` (`WoTransactionHash`),
  KEY `idx_wo_first_seen` (`WoFirstSeen` DESC),
  KEY `idx_wo_last_seen` (`WoLastSeen` DESC),
  KEY `idx_wo_occurrence_count` (`WoOccurrenceCount` DESC)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC COMMENT='Wallet address occurrence tracking across multiple sources - v4.0.0';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `WalletProcessingState`
--

DROP TABLE IF EXISTS `WalletProcessingState`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `WalletProcessingState` (
  `WpsKey` bigint unsigned NOT NULL AUTO_INCREMENT COMMENT 'Auto-increment state ID',
  `WpsAddress` varchar(42) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Wallet address being processed',
  `WpsName` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Wallet address being processed',
  `WpsSymbol` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Token/pool symbol',
  `WpsChainId` int unsigned NOT NULL DEFAULT '146',
  `WpsWalletType` enum('pool','token','wallet') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'pool' COMMENT 'Type of address',
  `WpsStartBlock` bigint unsigned NOT NULL DEFAULT '1' COMMENT 'Starting block for processing',
  `WpsEndBlock` bigint unsigned DEFAULT NULL COMMENT 'Ending block for processing (NULL = latest)',
  `WpsLastProcessedBlock` bigint unsigned NOT NULL DEFAULT '0' COMMENT 'Last successfully processed block',
  `WpsStatus` enum('pending','processing','completed','failed','partial','paused') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'pending' COMMENT 'Current processing status',
  `WpsPriority` int unsigned DEFAULT '50' COMMENT 'Processing priority (higher = first)',
  `WpsProvider` enum('NN','AY') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Assigned data source: NN=NowNodes, AY=Alchemy',
  `WpsSessionId` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Session identifier to group related processing operations',
  `WpsBlocksProcessed` bigint unsigned NOT NULL DEFAULT '0' COMMENT 'Total blocks processed',
  `WpsAssignedWorkerId` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Worker ID that is processing this address',
  `WpsTotalLogs` bigint unsigned NOT NULL DEFAULT '0' COMMENT 'Total number of logs processed',
  `WpsApiCallCount` bigint unsigned NOT NULL DEFAULT '0' COMMENT 'Total number of API calls made',
  `WpsProcessingStarted` timestamp NULL DEFAULT NULL COMMENT 'When processing started',
  `WpsProcessingCompleted` timestamp NULL DEFAULT NULL COMMENT 'When processing completed',
  `WpsLastCheckpoint` timestamp NULL DEFAULT NULL COMMENT 'Last checkpoint timestamp',
  `WpsProcessingRate` bigint unsigned NOT NULL DEFAULT '0' COMMENT 'Total number of API calls made',
  `WpsRetryCount` int unsigned NOT NULL DEFAULT '0' COMMENT 'Number of retry attempts',
  `WpsLastError` int unsigned DEFAULT NULL COMMENT 'Number of errors',
  `WpsConsecutiveErrors` int unsigned NOT NULL DEFAULT '0' COMMENT 'Number of retry attempts',
  `WpsErrorMessage` text CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci COMMENT 'Stores the error message if processing fails',
  `WpsCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Record creation timestamp',
  `WpsAssignedSlot` int DEFAULT NULL COMMENT 'Worker assign slot',
  `WpsSlotHeartbeat` timestamp NULL DEFAULT NULL COMMENT 'Worker slot heartbeat',
  `WpsSlotLeaseExpiry` timestamp NULL DEFAULT NULL COMMENT 'Worker slot Lease Expiry',
  `WpsLastSuccessfulUpdate` timestamp NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Record creation timestamp',
  `WpsLastUpdated` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT 'Record last update timestamp',
  `WpsAssignedAt` timestamp NULL DEFAULT NULL COMMENT 'When this address was assigned to a worker',
  PRIMARY KEY (`WpsKey`),
  UNIQUE KEY `WpsAddress` (`WpsAddress`),
  KEY `idx_wps_status` (`WpsStatus`),
  KEY `ux_wps_address` (`WpsAddress`),
  KEY `idx_wps_last_updated` (`WpsLastUpdated`),
  KEY `idx_wps_last_processed_block` (`WpsLastProcessedBlock`),
  KEY `idx_wps_processing_started` (`WpsProcessingStarted`),
  KEY `idx_wps_retry_count` (`WpsRetryCount`),
  KEY `idx_wps_priority` (`WpsPriority`),
  KEY `idx_wps_blocks_processed` (`WpsBlocksProcessed`),
  KEY `idx_wps_worker_assignment` (`WpsAssignedWorkerId`,`WpsAssignedSlot`),
  KEY `idx_wps_provider_work` (`WpsProvider`,`WpsStatus`,`WpsSlotLeaseExpiry`,`WpsPriority`,`WpsKey`),
  KEY `idx_wps_assignment` (`WpsAssignedWorkerId`,`WpsAssignedSlot`,`WpsSlotLeaseExpiry`,`WpsStatus`,`WpsKey`),
  KEY `idx_wps_provider_status` (`WpsProvider`,`WpsStatus`,`WpsAssignedWorkerId`),
  KEY `idx_wps_status_priority` (`WpsStatus`,`WpsPriority`,`WpsLastUpdated`)
) ENGINE=InnoDB AUTO_INCREMENT=101 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC COMMENT='Enhanced wallet processing state tracking table - v4.0.0';
/*!40101 SET character_set_client = @saved_cs_client */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
/*!50003 CREATE*/ /*!50017 DEFINER=`root`@`localhost`*/ /*!50003 TRIGGER `tr_update_wallet_priority` BEFORE UPDATE ON `WalletProcessingState` FOR EACH ROW BEGIN
    
    IF NEW.WpsProcessingRate > 10000000 THEN
        SET NEW.WpsProcessingRate = 10000000;
    END IF;

    
    IF NEW.WpsProcessingRate < 0 THEN
        SET NEW.WpsProcessingRate = 0;
    END IF;

    
    IF NEW.WpsProcessingRate > 10 AND NEW.WpsConsecutiveErrors = 0 THEN
        SET NEW.WpsPriority = 1; 
    ELSEIF NEW.WpsProcessingRate > 5 AND NEW.WpsConsecutiveErrors <= 1 THEN
        SET NEW.WpsPriority = 2; 
    ELSEIF NEW.WpsConsecutiveErrors >= 3 THEN
        SET NEW.WpsPriority = 5; 
    END IF;

    
    IF NEW.WpsStatus IN ('processing', 'completed') AND NEW.WpsLastError IS NULL THEN
        SET NEW.WpsLastSuccessfulUpdate = CURRENT_TIMESTAMP;
    END IF;

    
    IF NEW.WpsLastProcessedBlock > OLD.WpsLastProcessedBlock AND NEW.WpsLastError IS NULL THEN
        SET NEW.WpsConsecutiveErrors = 0;
    END IF;

    
    
        
        
    
    
    IF NEW.WpsTotalLogs < OLD.WpsTotalLogs THEN
        SET NEW.WpsTotalLogs = OLD.WpsTotalLogs;
    END IF;

    IF NEW.WpsLastProcessedBlock < OLD.WpsLastProcessedBlock THEN
        SET NEW.WpsLastProcessedBlock = OLD.WpsLastProcessedBlock;
    END IF;

END */;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
/*!50003 CREATE*/ /*!50017 DEFINER=`root`@`localhost`*/ /*!50003 TRIGGER `tr_log_processing_performance` AFTER UPDATE ON `WalletProcessingState` FOR EACH ROW BEGIN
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
END */;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;

--
-- Table structure for table `WalletValidation`
--

DROP TABLE IF EXISTS `WalletValidation`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `WalletValidation` (
  `WvKey` bigint unsigned NOT NULL AUTO_INCREMENT COMMENT 'Auto-increment validation key',
  `WvAddress` varchar(42) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Wallet address being validated',
  `WvStatus` enum('valid','invalid','unknown','pending','failed') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'pending' COMMENT 'Validation result status',
  `WvValidationMethod` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Method used for validation',
  `WvValidatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'When validation was performed',
  `WvValidationData` json DEFAULT NULL COMMENT 'Detailed validation results and metadata',
  `WvConfidenceScore` decimal(3,2) DEFAULT NULL COMMENT 'Validation confidence score',
  `WvValidatorVersion` varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'Version of validator used',
  `WvErrorMessage` text CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci COMMENT 'Error message if validation failed',
  `WvCreatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Record creation timestamp',
  `WvUpdatedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT 'Record last update timestamp',
  PRIMARY KEY (`WvKey`),
  UNIQUE KEY `uk_wv_address` (`WvAddress`),
  KEY `idx_wv_status` (`WvStatus`),
  KEY `idx_wv_method` (`WvValidationMethod`),
  KEY `idx_wv_validated_at` (`WvValidatedAt` DESC),
  KEY `idx_wv_confidence` (`WvConfidenceScore` DESC),
  KEY `idx_wv_status_method` (`WvStatus`,`WvValidationMethod`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC COMMENT='Wallet address validation results and history - v4.0.0';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `WorkerAddressAssignments`
--

DROP TABLE IF EXISTS `WorkerAddressAssignments`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `WorkerAddressAssignments` (
  `WaaKey` bigint unsigned NOT NULL AUTO_INCREMENT,
  `WaaWorkerId` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Worker ID processing this address',
  `WaaSessionId` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Session ID for tracking',
  `WaaConcurrencySlot` int NOT NULL COMMENT 'Slot number within worker',
  `WaaWpsKey` bigint unsigned NOT NULL COMMENT 'Reference to WalletProcessingState',
  `WaaStartBlock` int unsigned NOT NULL COMMENT 'Starting block for processing',
  `WaaEndBlock` int unsigned NOT NULL COMMENT 'Ending block for processing',
  `WaaStatus` enum('assigned','processing','completed','failed') CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT 'assigned',
  `WaaAssignedAt` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  `WaaCompletedAt` timestamp NULL DEFAULT NULL,
  `WaaErrorMessage` text CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci,
  PRIMARY KEY (`WaaKey`),
  UNIQUE KEY `uk_waa_worker_slot_wps` (`WaaWorkerId`,`WaaConcurrencySlot`,`WaaWpsKey`),
  KEY `idx_waa_worker_slot` (`WaaWorkerId`,`WaaConcurrencySlot`),
  KEY `idx_waa_status` (`WaaStatus`),
  KEY `idx_waa_wps_key` (`WaaWpsKey`),
  KEY `idx_waa_session` (`WaaSessionId`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC COMMENT='Enhanced wallet processing state tracking table - v4.0.0';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Temporary view structure for view `vw_ContractAnalysis`
--

DROP TABLE IF EXISTS `vw_ContractAnalysis`;
/*!50001 DROP VIEW IF EXISTS `vw_ContractAnalysis`*/;
SET @saved_cs_client     = @@character_set_client;
/*!50503 SET character_set_client = utf8mb4 */;
/*!50001 CREATE VIEW `vw_ContractAnalysis` AS SELECT 
 1 AS `CaAddress`,
 1 AS `CaIsVerified`,
 1 AS `unique_wallets_found`,
 1 AS `total_occurrences`,
 1 AS `blocks_with_activity`,
 1 AS `first_activity_block`,
 1 AS `last_activity_block`,
 1 AS `avg_wallet_confidence`,
 1 AS `abi_retrieved_at`,
 1 AS `activity_level`*/;
SET character_set_client = @saved_cs_client;

--
-- Temporary view structure for view `vw_ParsingProgress`
--

DROP TABLE IF EXISTS `vw_ParsingProgress`;
/*!50001 DROP VIEW IF EXISTS `vw_ParsingProgress`*/;
SET @saved_cs_client     = @@character_set_client;
/*!50503 SET character_set_client = utf8mb4 */;
/*!50001 CREATE VIEW `vw_ParsingProgress` AS SELECT 
 1 AS `LpsSessionId`,
 1 AS `LpsStatus`,
 1 AS `LpsStartTlKey`,
 1 AS `LpsCurrentTlKey`,
 1 AS `LpsEndTlKey`,
 1 AS `LpsLogsProcessed`,
 1 AS `LpsWalletsFound`,
 1 AS `LpsOccurrencesFound`,
 1 AS `LpsProcessingRate`,
 1 AS `LpsParsingThreads`,
 1 AS `LpsBatchSize`,
 1 AS `progress_percentage`,
 1 AS `elapsed_seconds`,
 1 AS `estimated_remaining_seconds`,
 1 AS `LpsStartedAt`,
 1 AS `LpsCompletedAt`*/;
SET character_set_client = @saved_cs_client;

--
-- Temporary view structure for view `vw_ProcessingDashboard`
--

DROP TABLE IF EXISTS `vw_ProcessingDashboard`;
/*!50001 DROP VIEW IF EXISTS `vw_ProcessingDashboard`*/;
SET @saved_cs_client     = @@character_set_client;
/*!50503 SET character_set_client = utf8mb4 */;
/*!50001 CREATE VIEW `vw_ProcessingDashboard` AS SELECT 
 1 AS `total_wallets`,
 1 AS `completed_wallets`,
 1 AS `processing_wallets`,
 1 AS `pending_wallets`,
 1 AS `failed_wallets`,
 1 AS `paused_wallets`,
 1 AS `total_logs_processed`,
 1 AS `total_blocks_processed`,
 1 AS `total_api_calls`,
 1 AS `avg_processing_rate`,
 1 AS `max_processing_rate`,
 1 AS `earliest_start_time`,
 1 AS `latest_completion_time`,
 1 AS `wallets_with_errors`,
 1 AS `avg_completion_time_seconds`,
 1 AS `excellent_health_count`,
 1 AS `good_health_count`,
 1 AS `poor_health_count`*/;
SET character_set_client = @saved_cs_client;

--
-- Temporary view structure for view `vw_ProcessingQueue`
--

DROP TABLE IF EXISTS `vw_ProcessingQueue`;
/*!50001 DROP VIEW IF EXISTS `vw_ProcessingQueue`*/;
SET @saved_cs_client     = @@character_set_client;
/*!50503 SET character_set_client = utf8mb4 */;
/*!50001 CREATE VIEW `vw_ProcessingQueue` AS SELECT 
 1 AS `WpsAddress`,
 1 AS `WpsWalletType`,
 1 AS `WpsName`,
 1 AS `WpsSymbol`,
 1 AS `WpsStatus`,
 1 AS `WpsLastProcessedBlock`,
 1 AS `WpsTotalLogs`,
 1 AS `WpsRetryCount`,
 1 AS `WpsLastUpdated`,
 1 AS `WpsBlocksProcessed`,
 1 AS `WpsProcessingRate`,
 1 AS `WpsConsecutiveErrors`,
 1 AS `WpsPriority`,
 1 AS `calculated_priority`,
 1 AS `performance_category`,
 1 AS `progress_percentage`,
 1 AS `health_score`*/;
SET character_set_client = @saved_cs_client;

--
-- Temporary view structure for view `vw_WalletStatistics`
--

DROP TABLE IF EXISTS `vw_WalletStatistics`;
/*!50001 DROP VIEW IF EXISTS `vw_WalletStatistics`*/;
SET @saved_cs_client     = @@character_set_client;
/*!50503 SET character_set_client = utf8mb4 */;
/*!50001 CREATE VIEW `vw_WalletStatistics` AS SELECT 
 1 AS `EwAddress`,
 1 AS `EwTokenName`,
 1 AS `EwTokenSymbol`,
 1 AS `EwContractAddress`,
 1 AS `EwFirstSeenBlockNumber`,
 1 AS `EwConfidenceScore`,
 1 AS `EwLastActivityBlock`,
 1 AS `total_occurrences`,
 1 AS `unique_blocks`,
 1 AS `unique_transactions`,
 1 AS `first_block`,
 1 AS `last_block`,
 1 AS `avg_confidence_score`,
 1 AS `first_discovered`,
 1 AS `activity_level`*/;
SET character_set_client = @saved_cs_client;

--
-- Temporary view structure for view `vw_enhanced_metrics_summary`
--

DROP TABLE IF EXISTS `vw_enhanced_metrics_summary`;
/*!50001 DROP VIEW IF EXISTS `vw_enhanced_metrics_summary`*/;
SET @saved_cs_client     = @@character_set_client;
/*!50503 SET character_set_client = utf8mb4 */;
/*!50001 CREATE VIEW `vw_enhanced_metrics_summary` AS SELECT 
 1 AS `metric_date`,
 1 AS `PmOperation`,
 1 AS `execution_count`,
 1 AS `avg_execution_time`,
 1 AS `min_execution_time`,
 1 AS `max_execution_time`,
 1 AS `avg_success_rate`,
 1 AS `avg_cache_hit_rate`,
 1 AS `total_rows_processed`,
 1 AS `total_errors`*/;
SET character_set_client = @saved_cs_client;

--
-- Temporary view structure for view `vw_error_summary`
--

DROP TABLE IF EXISTS `vw_error_summary`;
/*!50001 DROP VIEW IF EXISTS `vw_error_summary`*/;
SET @saved_cs_client     = @@character_set_client;
/*!50503 SET character_set_client = utf8mb4 */;
/*!50001 CREATE VIEW `vw_error_summary` AS SELECT 
 1 AS `ElErrorType`,
 1 AS `ElSeverity`,
 1 AS `error_count`,
 1 AS `unresolved_count`,
 1 AS `last_occurrence`,
 1 AS `avg_occurrence_count`,
 1 AS `most_common_message`*/;
SET character_set_client = @saved_cs_client;

--
-- Temporary view structure for view `vw_live_coin_watch_overview`
--

DROP TABLE IF EXISTS `vw_live_coin_watch_overview`;
/*!50001 DROP VIEW IF EXISTS `vw_live_coin_watch_overview`*/;
SET @saved_cs_client     = @@character_set_client;
/*!50503 SET character_set_client = utf8mb4 */;
/*!50001 CREATE VIEW `vw_live_coin_watch_overview` AS SELECT 
 1 AS `TkKey`,
 1 AS `TkSymbol`,
 1 AS `TkName`,
 1 AS `TkLcwRank`,
 1 AS `TkLcwAge`,
 1 AS `TkLcwRate`,
 1 AS `TkLcwVolume`,
 1 AS `TkLcwCap`,
 1 AS `TkLcwExchanges`,
 1 AS `TkLcwMarkets`,
 1 AS `TkLcwDeltaDay`,
 1 AS `TkLcwDeltaWeek`,
 1 AS `TkLcwLastSync`,
 1 AS `TkLcwSyncStatus`,
 1 AS `sync_health`,
 1 AS `minutes_since_sync`,
 1 AS `recent_data_points`*/;
SET character_set_client = @saved_cs_client;

--
-- Temporary view structure for view `vw_platform_overview`
--

DROP TABLE IF EXISTS `vw_platform_overview`;
/*!50001 DROP VIEW IF EXISTS `vw_platform_overview`*/;
SET @saved_cs_client     = @@character_set_client;
/*!50503 SET character_set_client = utf8mb4 */;
/*!50001 CREATE VIEW `vw_platform_overview` AS SELECT 
 1 AS `TotalPools`,
 1 AS `ActivePools`,
 1 AS `ValidAddressPools`,
 1 AS `TotalTokens`,
 1 AS `ValidAddressTokens`,
 1 AS `TotalTvl`,
 1 AS `TotalTvlFormatted`,
 1 AS `TotalVolume24h`,
 1 AS `TotalVolumeFormatted`,
 1 AS `TotalFees24h`,
 1 AS `AvgApr`,
 1 AS `UniqueUsers24h`,
 1 AS `CriticalErrors24h`,
 1 AS `SystemSuccessRate`,
 1 AS `TopPools`*/;
SET character_set_client = @saved_cs_client;

--
-- Temporary view structure for view `vw_pool_overview`
--

DROP TABLE IF EXISTS `vw_pool_overview`;
/*!50001 DROP VIEW IF EXISTS `vw_pool_overview`*/;
SET @saved_cs_client     = @@character_set_client;
/*!50503 SET character_set_client = utf8mb4 */;
/*!50001 CREATE VIEW `vw_pool_overview` AS SELECT 
 1 AS `PoKey`,
 1 AS `PoName`,
 1 AS `PoSlug`,
 1 AS `PoChainId`,
 1 AS `PoPoolAddress`,
 1 AS `Token0Symbol`,
 1 AS `Token0Name`,
 1 AS `Token0Logo`,
 1 AS `Token1Symbol`,
 1 AS `Token1Name`,
 1 AS `Token1Logo`,
 1 AS `PoTvl`,
 1 AS `TvlFormatted`,
 1 AS `PoTvlChange24h`,
 1 AS `PoVolume24h`,
 1 AS `VolumeFormatted`,
 1 AS `PoVolumeChange24h`,
 1 AS `PoApr`,
 1 AS `PoApy`,
 1 AS `PoFees24h`,
 1 AS `PoPriceUsdToken0`,
 1 AS `PoPriceUsdToken1`,
 1 AS `PoPriceChange24h`,
 1 AS `PoTxCount24h`,
 1 AS `PoUniqueDepositors`,
 1 AS `PoPoolType`,
 1 AS `PoFeeTier`,
 1 AS `PoIsActive`,
 1 AS `PoIsFeatured`,
 1 AS `PoIsHot`,
 1 AS `PoIsFarmingEnabled`,
 1 AS `PoRiskScore`,
 1 AS `PoQualityScore`,
 1 AS `PoCreatedAt`,
 1 AS `PoUpdatedAt`,
 1 AS `PoLastActivityAt`*/;
SET character_set_client = @saved_cs_client;

--
-- Temporary view structure for view `vw_pool_performance`
--

DROP TABLE IF EXISTS `vw_pool_performance`;
/*!50001 DROP VIEW IF EXISTS `vw_pool_performance`*/;
SET @saved_cs_client     = @@character_set_client;
/*!50503 SET character_set_client = utf8mb4 */;
/*!50001 CREATE VIEW `vw_pool_performance` AS SELECT 
 1 AS `PoKey`,
 1 AS `PoName`,
 1 AS `PoTvl`,
 1 AS `PoVolume24h`,
 1 AS `PoApr`,
 1 AS `price_performance`,
 1 AS `volume_performance`,
 1 AS `risk_category`,
 1 AS `quality_category`,
 1 AS `PoUpdatedAt`*/;
SET character_set_client = @saved_cs_client;

--
-- Temporary view structure for view `vw_sidecar_event_audit`
--

DROP TABLE IF EXISTS `vw_sidecar_event_audit`;
/*!50001 DROP VIEW IF EXISTS `vw_sidecar_event_audit`*/;
SET @saved_cs_client     = @@character_set_client;
/*!50503 SET character_set_client = utf8mb4 */;
/*!50001 CREATE VIEW `vw_sidecar_event_audit` AS SELECT 
 1 AS `ScpKey`,
 1 AS `ScpState`,
 1 AS `ScpGtlBlockNumber`,
 1 AS `ScpGtlLogIndex`,
 1 AS `contract`,
 1 AS `txhash`,
 1 AS `topic0_hex`,
 1 AS `esf_event`,
 1 AS `esf_has_addr`,
 1 AS `esf_likely_wallet`,
 1 AS `sidecar_event`,
 1 AS `ScpHasAddr`,
 1 AS `ScpLikelyWallet`,
 1 AS `ScpNoWalletReason`,
 1 AS `ScpDecisionSrc`,
 1 AS `ScpSigEvaluatedAt`,
 1 AS `ScpSkip`*/;
SET character_set_client = @saved_cs_client;

--
-- Temporary view structure for view `vw_system_health`
--

DROP TABLE IF EXISTS `vw_system_health`;
/*!50001 DROP VIEW IF EXISTS `vw_system_health`*/;
SET @saved_cs_client     = @@character_set_client;
/*!50503 SET character_set_client = utf8mb4 */;
/*!50001 CREATE VIEW `vw_system_health` AS SELECT 
 1 AS `active_tokens`,
 1 AS `active_pools`,
 1 AS `tokens_synced_recently`,
 1 AS `tokens_sync_failed`,
 1 AS `unresolved_errors`,
 1 AS `errors_last_hour`,
 1 AS `avg_execution_time_ms`,
 1 AS `avg_cache_hit_rate`,
 1 AS `lcw_sync_success_rate`,
 1 AS `health_check_timestamp`*/;
SET character_set_client = @saved_cs_client;

--
-- Temporary view structure for view `vw_token_complete_profile`
--

DROP TABLE IF EXISTS `vw_token_complete_profile`;
/*!50001 DROP VIEW IF EXISTS `vw_token_complete_profile`*/;
SET @saved_cs_client     = @@character_set_client;
/*!50503 SET character_set_client = utf8mb4 */;
/*!50001 CREATE VIEW `vw_token_complete_profile` AS SELECT 
 1 AS `TkKey`,
 1 AS `TkAddress`,
 1 AS `TkChainId`,
 1 AS `TkName`,
 1 AS `TkSymbol`,
 1 AS `TkDecimals`,
 1 AS `TkTotalSupply`,
 1 AS `TkCirculatingSupply`,
 1 AS `TkMaxSupply`,
 1 AS `TkMarketCap`,
 1 AS `TkPriceUsd`,
 1 AS `TkPriceChange24h`,
 1 AS `TkVolume24h`,
 1 AS `TkLiquidity`,
 1 AS `TkPoolCount`,
 1 AS `TkIsVerified`,
 1 AS `TkIsActive`,
 1 AS `TkLcwRank`,
 1 AS `TkLcwCode`,
 1 AS `TkLcwAge`,
 1 AS `TkLcwColor`,
 1 AS `TkLcwExchanges`,
 1 AS `TkLcwMarkets`,
 1 AS `TkLcwPairs`,
 1 AS `TkLcwCategories`,
 1 AS `TkLcwAllTimeHighUsd`,
 1 AS `TkLcwRate`,
 1 AS `TkLcwVolume`,
 1 AS `TkLcwCap`,
 1 AS `TkLcwLiquidity`,
 1 AS `TkLcwDeltaHour`,
 1 AS `TkLcwDeltaDay`,
 1 AS `TkLcwDeltaWeek`,
 1 AS `TkLcwDeltaMonth`,
 1 AS `TkLcwDeltaYear`,
 1 AS `preferred_image_url`,
 1 AS `TkLcwLastSync`,
 1 AS `TkLcwSyncStatus`,
 1 AS `formatted_social_links`,
 1 AS `formatted_market_cap`,
 1 AS `formatted_volume_24h`,
 1 AS `social_links_count`,
 1 AS `images_count`,
 1 AS `TkCreatedAt`,
 1 AS `TkUpdatedAt`*/;
SET character_set_client = @saved_cs_client;

--
-- Temporary view structure for view `vw_token_images_summary`
--

DROP TABLE IF EXISTS `vw_token_images_summary`;
/*!50001 DROP VIEW IF EXISTS `vw_token_images_summary`*/;
SET @saved_cs_client     = @@character_set_client;
/*!50503 SET character_set_client = utf8mb4 */;
/*!50001 CREATE VIEW `vw_token_images_summary` AS SELECT 
 1 AS `TkKey`,
 1 AS `TkName`,
 1 AS `TkSymbol`,
 1 AS `TkAddress`,
 1 AS `image_count`,
 1 AS `source_count`,
 1 AS `images_formatted`*/;
SET character_set_client = @saved_cs_client;

--
-- Temporary view structure for view `vw_token_overview`
--

DROP TABLE IF EXISTS `vw_token_overview`;
/*!50001 DROP VIEW IF EXISTS `vw_token_overview`*/;
SET @saved_cs_client     = @@character_set_client;
/*!50503 SET character_set_client = utf8mb4 */;
/*!50001 CREATE VIEW `vw_token_overview` AS SELECT 
 1 AS `TkKey`,
 1 AS `TkSymbol`,
 1 AS `TkName`,
 1 AS `TkPriceUsd`,
 1 AS `TkMarketCap`,
 1 AS `TkVolume24h`,
 1 AS `TkPriceChange24h`,
 1 AS `TkLiquidity`,
 1 AS `TkPoolCount`,
 1 AS `TkIsVerified`,
 1 AS `TkLcwRank`,
 1 AS `TkLcwDeltaDay`,
 1 AS `TkLcwSyncStatus`,
 1 AS `TkIsActive`,
 1 AS `TkAddress`,
 1 AS `TkChainId`,
 1 AS `risk_category`,
 1 AS `price_trend`,
 1 AS `formatted_market_cap`,
 1 AS `formatted_volume_24h`,
 1 AS `TkCreatedAt`,
 1 AS `TkUpdatedAt`*/;
SET character_set_client = @saved_cs_client;

--
-- Temporary view structure for view `vw_token_social_summary`
--

DROP TABLE IF EXISTS `vw_token_social_summary`;
/*!50001 DROP VIEW IF EXISTS `vw_token_social_summary`*/;
SET @saved_cs_client     = @@character_set_client;
/*!50503 SET character_set_client = utf8mb4 */;
/*!50001 CREATE VIEW `vw_token_social_summary` AS SELECT 
 1 AS `TkKey`,
 1 AS `TkName`,
 1 AS `TkSymbol`,
 1 AS `TkAddress`,
 1 AS `social_link_count`,
 1 AS `social_links_formatted`,
 1 AS `social_links_json`*/;
SET character_set_client = @saved_cs_client;

--
-- Temporary view structure for view `vw_trending_pools`
--

DROP TABLE IF EXISTS `vw_trending_pools`;
/*!50001 DROP VIEW IF EXISTS `vw_trending_pools`*/;
SET @saved_cs_client     = @@character_set_client;
/*!50503 SET character_set_client = utf8mb4 */;
/*!50001 CREATE VIEW `vw_trending_pools` AS SELECT 
 1 AS `PoKey`,
 1 AS `PoName`,
 1 AS `PoTvl`,
 1 AS `PoVolume24h`,
 1 AS `PoVolumeChange24h`,
 1 AS `PoPriceChange24h`,
 1 AS `PoApr`,
 1 AS `PoDexId`,
 1 AS `trending_score`,
 1 AS `token0_symbol`,
 1 AS `token1_symbol`,
 1 AS `PoUpdatedAt`*/;
SET character_set_client = @saved_cs_client;

--
-- Temporary view structure for view `vw_user_portfolio`
--

DROP TABLE IF EXISTS `vw_user_portfolio`;
/*!50001 DROP VIEW IF EXISTS `vw_user_portfolio`*/;
SET @saved_cs_client     = @@character_set_client;
/*!50503 SET character_set_client = utf8mb4 */;
/*!50001 CREATE VIEW `vw_user_portfolio` AS SELECT 
 1 AS `UpUserAddress`,
 1 AS `total_positions`,
 1 AS `total_liquidity_usd`,
 1 AS `total_fees_earned`,
 1 AS `total_impermanent_loss`,
 1 AS `avg_apr`,
 1 AS `largest_position_usd`,
 1 AS `active_positions`,
 1 AS `net_pnl_usd`*/;
SET character_set_client = @saved_cs_client;

--
-- Dumping events for database 'DexSwapx'
--

--
-- Dumping routines for database 'DexSwapx'
--
/*!50003 DROP FUNCTION IF EXISTS `fn_calculate_cache_hit_rate` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` FUNCTION `fn_calculate_cache_hit_rate`(
    p_operation VARCHAR(100),
    p_hours INT 
) RETURNS decimal(5,2)
    READS SQL DATA
    DETERMINISTIC
    COMMENT 'Calculate cache hit rate for specific operation'
BEGIN
    DECLARE v_avg_hit_rate DECIMAL(5,2) DEFAULT 0.0;
    
    SELECT AVG(PmCacheHitRate) INTO v_avg_hit_rate
    FROM PerformanceMetrics
    WHERE PmOperation = p_operation
      AND PmTimestamp >= DATE_SUB(NOW(), INTERVAL p_hours HOUR)
      AND PmCacheHitRate IS NOT NULL;
    
    RETURN COALESCE(v_avg_hit_rate, 0.0);
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP FUNCTION IF EXISTS `fn_calculate_price_impact` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` FUNCTION `fn_calculate_price_impact`(
    pool_liquidity DECIMAL(20,2),
    trade_amount DECIMAL(20,2)
) RETURNS decimal(8,6)
    READS SQL DATA
    DETERMINISTIC
    COMMENT 'Calculate estimated price impact for a trade'
BEGIN
    DECLARE price_impact DECIMAL(8,6) DEFAULT 0;
    
    IF pool_liquidity IS NULL OR pool_liquidity <= 0 OR trade_amount IS NULL OR trade_amount <= 0 THEN
        RETURN 0;
    END IF;
    
    
    
    SET price_impact = (trade_amount / pool_liquidity) * 100;
    
    
    IF price_impact > 100 THEN
        SET price_impact = 100;
    END IF;
    
    RETURN price_impact;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP FUNCTION IF EXISTS `fn_clean_address` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` FUNCTION `fn_clean_address`(raw_address VARCHAR(255)) RETURNS varchar(42) CHARSET utf8mb4 COLLATE utf8mb4_unicode_ci
    READS SQL DATA
    DETERMINISTIC
    COMMENT 'Clean and validate blockchain address'
BEGIN
    DECLARE cleaned_address VARCHAR(42) DEFAULT '';
    
    IF raw_address IS NULL OR raw_address = '' THEN
        RETURN '';
    END IF;
    
    SET raw_address = TRIM(raw_address);
    
    IF (LENGTH(raw_address) - LENGTH(REPLACE(raw_address, '0x', ''))) > 2 THEN
        SET cleaned_address = SUBSTRING_INDEX(raw_address, '-', 1);
        IF LENGTH(cleaned_address) > 42 THEN
            SET cleaned_address = SUBSTRING(cleaned_address, 1, 42);
        END IF;
    ELSE
        SET cleaned_address = raw_address;
    END IF;
    
    IF NOT (cleaned_address REGEXP '^0x[a-fA-F0-9]{40}$') THEN
        IF cleaned_address REGEXP '^0x' AND LENGTH(cleaned_address) > 42 THEN
            SET cleaned_address = SUBSTRING(cleaned_address, 1, 42);
        ELSEIF NOT cleaned_address REGEXP '^0x' AND LENGTH(cleaned_address) = 40 THEN
            SET cleaned_address = CONCAT('0x', cleaned_address);
        ELSE
            RETURN '';
        END IF;
    END IF;
    
    SET cleaned_address = LOWER(cleaned_address);
    
    IF LENGTH(cleaned_address) != 42 THEN
        RETURN '';
    END IF;
    
    RETURN cleaned_address;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP FUNCTION IF EXISTS `fn_format_number` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` FUNCTION `fn_format_number`(num DECIMAL(20,2)) RETURNS varchar(20) CHARSET utf8mb4 COLLATE utf8mb4_unicode_ci
    READS SQL DATA
    DETERMINISTIC
    COMMENT 'Format number with K, M, B suffixes'
BEGIN
    DECLARE result VARCHAR(20);
    
    IF num IS NULL THEN
        RETURN '0';
    END IF;
    
    IF num < 0 THEN
        SET num = ABS(num);
        SET result = '-';
    ELSE
        SET result = '';
    END IF;
    
    IF num >= 1000000000 THEN
        SET result = CONCAT(result, FORMAT(num / 1000000000, 2), 'B');
    ELSEIF num >= 1000000 THEN
        SET result = CONCAT(result, FORMAT(num / 1000000, 2), 'M');
    ELSEIF num >= 1000 THEN
        SET result = CONCAT(result, FORMAT(num / 1000, 2), 'K');
    ELSE
        SET result = CONCAT(result, FORMAT(num, 2));
    END IF;
    
    RETURN result;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP FUNCTION IF EXISTS `fn_format_social_links` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` FUNCTION `fn_format_social_links`(links_json JSON) RETURNS text CHARSET utf8mb4 COLLATE utf8mb4_unicode_ci
    READS SQL DATA
    DETERMINISTIC
    COMMENT 'Format social links JSON into readable text'
BEGIN
    DECLARE result TEXT DEFAULT '';
    DECLARE platform_url VARCHAR(1000);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        RETURN '';
    END;

    IF links_json IS NULL THEN
        RETURN '';
    END IF;

    
    SET platform_url = JSON_UNQUOTE(JSON_EXTRACT(links_json, '$.website'));
    IF platform_url IS NOT NULL AND platform_url != 'null' AND platform_url != '' THEN
        SET result = CONCAT(result, 'Website: ', platform_url, '\n');
    END IF;

    SET platform_url = JSON_UNQUOTE(JSON_EXTRACT(links_json, '$.twitter'));
    IF platform_url IS NOT NULL AND platform_url != 'null' AND platform_url != '' THEN
        SET result = CONCAT(result, 'Twitter: ', platform_url, '\n');
    END IF;

    SET platform_url = JSON_UNQUOTE(JSON_EXTRACT(links_json, '$.telegram'));
    IF platform_url IS NOT NULL AND platform_url != 'null' AND platform_url != '' THEN
        SET result = CONCAT(result, 'Telegram: ', platform_url, '\n');
    END IF;

    SET platform_url = JSON_UNQUOTE(JSON_EXTRACT(links_json, '$.discord'));
    IF platform_url IS NOT NULL AND platform_url != 'null' AND platform_url != '' THEN
        SET result = CONCAT(result, 'Discord: ', platform_url, '\n');
    END IF;

    RETURN TRIM(result);
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP FUNCTION IF EXISTS `fn_get_config` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` FUNCTION `fn_get_config`(config_key VARCHAR(100)) RETURNS text CHARSET utf8mb4 COLLATE utf8mb4_unicode_ci
    READS SQL DATA
    DETERMINISTIC
    COMMENT 'Get configuration value by key'
BEGIN
    DECLARE config_value TEXT DEFAULT NULL;
    
    SELECT ScConfigValue INTO config_value
    FROM SystemConfig
    WHERE ScConfigKey = config_key
      AND ScEnvironment = 'production'
    LIMIT 1;
    
    RETURN config_value;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP FUNCTION IF EXISTS `fn_get_config_bool` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` FUNCTION `fn_get_config_bool`(config_key VARCHAR(100)) RETURNS tinyint(1)
    READS SQL DATA
    DETERMINISTIC
    COMMENT 'Get boolean configuration value by key'
BEGIN
    DECLARE config_value TEXT DEFAULT 'false';
    
    SELECT ScConfigValue INTO config_value
    FROM SystemConfig
    WHERE ScConfigKey = config_key
      AND ScConfigType = 'boolean'
      AND ScEnvironment = 'production'
    LIMIT 1;
    
    RETURN CASE WHEN LOWER(config_value) IN ('true', '1', 'yes', 'on') THEN TRUE ELSE FALSE END;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP FUNCTION IF EXISTS `fn_get_config_number` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` FUNCTION `fn_get_config_number`(config_key VARCHAR(100)) RETURNS decimal(20,8)
    READS SQL DATA
    DETERMINISTIC
    COMMENT 'Get numeric configuration value by key'
BEGIN
    DECLARE config_value TEXT DEFAULT '0';
    
    SELECT ScConfigValue INTO config_value
    FROM SystemConfig
    WHERE ScConfigKey = config_key
      AND ScConfigType = 'number'
      AND ScEnvironment = 'production'
    LIMIT 1;
    
    RETURN CAST(config_value AS DECIMAL(20,8));
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP FUNCTION IF EXISTS `fn_get_lcw_price_delta` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` FUNCTION `fn_get_lcw_price_delta`(
    token_key BIGINT UNSIGNED,
    delta_period ENUM('hour', 'day', 'week', 'month', 'quarter', 'year')
) RETURNS decimal(8,6)
    READS SQL DATA
    DETERMINISTIC
    COMMENT 'Get Live Coin Watch price delta for specific period'
BEGIN
    DECLARE delta_value DECIMAL(8,6) DEFAULT 0;
    
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        RETURN 0.0;
    END;
    
    IF token_key IS NULL OR token_key = 0 THEN
        RETURN 0.0;
    END IF;
    
    SELECT 
        CASE delta_period
            WHEN 'hour' THEN COALESCE(TkLcwDeltaHour, 0)
            WHEN 'day' THEN COALESCE(TkLcwDeltaDay, 0)
            WHEN 'week' THEN COALESCE(TkLcwDeltaWeek, 0)
            WHEN 'month' THEN COALESCE(TkLcwDeltaMonth, 0)
            WHEN 'quarter' THEN COALESCE(TkLcwDeltaQuarter, 0)
            WHEN 'year' THEN COALESCE(TkLcwDeltaYear, 0)
            ELSE 0
        END INTO delta_value
    FROM Tokens 
    WHERE TkKey = token_key AND TkIsActive = TRUE;
    
    RETURN COALESCE(delta_value, 0);
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP FUNCTION IF EXISTS `fn_get_token_price_change` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` FUNCTION `fn_get_token_price_change`(
    token_key BIGINT UNSIGNED,
    timeframe ENUM('1h', '24h', '7d')
) RETURNS decimal(8,4)
    READS SQL DATA
    DETERMINISTIC
    COMMENT 'Get token price change for specific timeframe'
BEGIN
    DECLARE price_change DECIMAL(8,4) DEFAULT 0;
    
    IF token_key IS NULL OR token_key = 0 THEN
        RETURN 0;
    END IF;
    
    SELECT 
        CASE timeframe
            WHEN '1h' THEN COALESCE(TkPriceChange1h, 0)
            WHEN '24h' THEN COALESCE(TkPriceChange24h, 0)
            WHEN '7d' THEN COALESCE(TkPriceChange7d, 0)
            ELSE 0
        END INTO price_change
    FROM Tokens 
    WHERE TkKey = token_key AND TkIsActive = TRUE;
    
    RETURN COALESCE(price_change, 0);
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP FUNCTION IF EXISTS `fn_ValidateProcessingRate` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` FUNCTION `fn_ValidateProcessingRate`(rate DECIMAL(15,4)) RETURNS decimal(15,4)
    READS SQL DATA
    DETERMINISTIC
BEGIN
    
    CASE
        WHEN rate IS NULL OR rate < 0 THEN RETURN 0;
        WHEN rate > 10000000 THEN RETURN 10000000; 
        ELSE RETURN rate;
    END CASE;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP FUNCTION IF EXISTS `fn_validate_address` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` FUNCTION `fn_validate_address`(input_address VARCHAR(255)) RETURNS tinyint(1)
    READS SQL DATA
    DETERMINISTIC
BEGIN
    DECLARE cleaned_address VARCHAR(42);

    
    IF input_address IS NULL THEN
        RETURN FALSE;
    END IF;

    
    SET cleaned_address = LOWER(TRIM(input_address));

    
    IF NOT cleaned_address LIKE '0x%' THEN
        SET cleaned_address = CONCAT('0x', cleaned_address);
    END IF;

    
    IF LENGTH(cleaned_address) != 42 THEN
        RETURN FALSE;
    END IF;

    
    IF cleaned_address NOT REGEXP '^0x[0-9a-f]{40}$' THEN
        RETURN FALSE;
    END IF;

    
    IF cleaned_address = '0x0000000000000000000000000000000000000000' THEN
        RETURN FALSE;
    END IF;

    IF cleaned_address = '0xffffffffffffffffffffffffffffffffffffffff' THEN
        RETURN FALSE;
    END IF;

    RETURN TRUE;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_BatchInsertExtractedWallets` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_BatchInsertExtractedWallets`(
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
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_batch_sync_tokens_lcw` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_batch_sync_tokens_lcw`(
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
    
    
    IF p_batch_size IS NULL OR p_batch_size <= 0 THEN
        SET p_batch_size = 100;
    END IF;
    
    IF p_sync_interval_hours IS NULL OR p_sync_interval_hours <= 0 THEN
        SET p_sync_interval_hours = 2;
    END IF;
    
    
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
        
        
        UPDATE Tokens 
        SET TkLcwSyncStatus = 'pending', TkUpdatedAt = NOW()
        WHERE TkKey = v_token_key;
        
        SET v_tokens_processed = v_tokens_processed + 1;
        
        
        
        
    END LOOP;
    
    CLOSE token_cursor;
    
    
    INSERT INTO SystemEvents (SeEventType, SeTitle, SeDescription, SeSeverity, SeEventData)
    VALUES ('lcw_sync_started', 'Batch LCW Sync Prepared',
            CONCAT('Prepared ', v_tokens_processed, ' tokens for LCW sync'),
            'info',
            JSON_OBJECT('tokens_prepared', v_tokens_processed, 'batch_size', p_batch_size));
    
    COMMIT;
    
    SELECT v_tokens_processed AS tokens_prepared;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_CheckDataConsistency` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_CheckDataConsistency`()
BEGIN
    
    SELECT
        WpsAddress,
        WpsName,
        WpsStatus,
        WpsTotalLogs,
        WpsLastProcessedBlock,
        WpsLastUpdated,
        'Potential data inconsistency' as issue
    FROM WalletProcessingState
    WHERE WpsTotalLogs > 1000000000  
       OR (WpsStatus = 'completed' AND WpsTotalLogs = 0)  
       OR (WpsLastProcessedBlock > 0 AND WpsTotalLogs = 0)  
    ORDER BY WpsLastUpdated DESC;

    
    SELECT
        COUNT(*) as total_wallets,
        MIN(WpsTotalLogs) as min_logs,
        MAX(WpsTotalLogs) as max_logs,
        AVG(WpsTotalLogs) as avg_logs,
        COUNT(CASE WHEN WpsTotalLogs = 0 THEN 1 END) as zero_log_wallets,
        COUNT(CASE WHEN WpsTotalLogs > 1000000 THEN 1 END) as high_log_wallets
    FROM WalletProcessingState;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_CleanupOldPerformanceLogs` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_CleanupOldPerformanceLogs`(IN days_to_keep INT)
BEGIN
    DECLARE affected_count INT DEFAULT 0;

    START TRANSACTION;

    DELETE FROM ProcessingPerformanceLog
    WHERE PplTimestamp < DATE_SUB(NOW(), INTERVAL days_to_keep DAY);

    SET affected_count = ROW_COUNT();

    COMMIT;

    SELECT affected_count as deleted_records, CONCAT('Cleaned up logs older than ', days_to_keep, ' days') as message;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_clean_orphaned_records` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_clean_orphaned_records`(
    IN p_dry_run BOOLEAN
)
BEGIN
    DECLARE v_deleted_count INT DEFAULT 0;
    DECLARE v_total_deleted INT DEFAULT 0;
    
    START TRANSACTION;
    
    IF NOT p_dry_run THEN
        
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
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_CompleteParsingSession` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_CompleteParsingSession`(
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
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_enhanced_cleanup` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_enhanced_cleanup`(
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
    
    
    DELETE FROM SystemEvents 
    WHERE SeCreatedAt < DATE_SUB(NOW(), INTERVAL 30 DAY) 
      AND SeStatus = 'resolved';
    SET v_deleted_events = ROW_COUNT();
    
    
    DELETE FROM ErrorLog 
    WHERE ElLastOccurredAt < DATE_SUB(NOW(), INTERVAL 30 DAY) 
      AND ElIsResolved = TRUE;
    SET v_deleted_errors = ROW_COUNT();
    
    
    DELETE FROM PerformanceMetrics 
    WHERE PmTimestamp < DATE_SUB(NOW(), INTERVAL 7 DAY);
    SET v_deleted_performance = ROW_COUNT();
    
    
    DELETE FROM LiveCoinWatchData 
    WHERE LcwTimestamp < v_cutoff_date;
    SET v_deleted_lcw_data = ROW_COUNT();
    
    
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
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_error_analysis` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_error_analysis`(
    IN p_hours_back INT
)
BEGIN
    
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
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_generate_daily_platform_metrics` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_generate_daily_platform_metrics`(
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
    
    
    IF p_target_date IS NULL THEN
        SET p_target_date = CURDATE();
    END IF;
    
    START TRANSACTION;
    
    
    SELECT 
        COUNT(*) INTO v_total_pools
    FROM Pools;
    
    SELECT 
        COUNT(*) INTO v_active_pools
    FROM Pools 
    WHERE PoIsActive = TRUE;
    
    
    SELECT 
        COUNT(*) INTO v_total_tokens
    FROM Tokens 
    WHERE TkIsActive = TRUE;
    
    
    SELECT 
        COALESCE(SUM(PoTvl), 0),
        COALESCE(SUM(PoVolume24h), 0),
        COALESCE(SUM(PoFees24h), 0),
        COALESCE(SUM(PoTxCount24h), 0),
        COALESCE(AVG(PoApr), 0)
    INTO v_total_tvl, v_total_volume_24h, v_total_fees_24h, v_total_transactions_24h, v_avg_apr
    FROM Pools 
    WHERE PoIsActive = TRUE;
    
    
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
    
    
    SELECT 
        COUNT(*) INTO v_new_pools_24h
    FROM Pools 
    WHERE PoCreatedAt >= DATE_SUB(p_target_date, INTERVAL 1 DAY)
      AND PoCreatedAt < DATE_ADD(p_target_date, INTERVAL 1 DAY);
    
    
    SELECT 
        COUNT(CASE WHEN TkLcwSyncStatus = 'success' THEN 1 END) INTO v_lcw_synced_tokens
    FROM Tokens 
    WHERE TkIsActive = TRUE AND TkIsLcw = TRUE;
    
    SET v_lcw_sync_success_rate = 
        CASE 
            WHEN v_total_tokens > 0 THEN (v_lcw_synced_tokens * 100.0) / v_total_tokens
            ELSE 0
        END;
    
    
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
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_GetParsingStatistics` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_GetParsingStatistics`()
BEGIN
    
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

    
    SELECT
        COUNT(*) as total_abis,
        COUNT(CASE WHEN CaIsVerified = TRUE THEN 1 END) as verified_contracts,
        CaSource,
        COUNT(*) as count_by_source
    FROM ContractABIs
    GROUP BY CaSource;

    
    SELECT
        COUNT(*) as total_occurrences,
        COUNT(DISTINCT WoWalletKey) as unique_wallets_with_occurrences,
        COUNT(DISTINCT WoTlKey) as unique_logs_with_wallets,
        WoSourceType,
        COUNT(*) as count_by_source_type
    FROM WalletOccurrences
    GROUP BY WoSourceType;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_GetProcessingStats` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_GetProcessingStats`()
BEGIN
    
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
        
        CASE
            WHEN WpsConsecutiveErrors = 0 AND WpsProcessingRate > 5 THEN 'excellent'
            WHEN WpsConsecutiveErrors <= 1 AND WpsProcessingRate > 1 THEN 'good'
            WHEN WpsConsecutiveErrors <= 3 AND WpsProcessingRate > 0 THEN 'fair'
            ELSE 'poor'
        END as health_score
    FROM WalletProcessingState
    WHERE WpsAddress = wallet_address;

    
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
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_GetSystemHealthCheck` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_GetSystemHealthCheck`()
BEGIN
    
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
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_GetTopPerformingWallets` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_GetTopPerformingWallets`(IN limit_count INT)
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
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_GetWalletPerformance` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_GetWalletPerformance`(IN wallet_address VARCHAR(42))
BEGIN
    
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
        
        CASE
            WHEN WpsConsecutiveErrors = 0 AND WpsProcessingRate > 5 THEN 'excellent'
            WHEN WpsConsecutiveErrors <= 1 AND WpsProcessingRate > 1 THEN 'good'
            WHEN WpsConsecutiveErrors <= 3 AND WpsProcessingRate > 0 THEN 'fair'
            ELSE 'poor'
        END as health_score
    FROM WalletProcessingState
    WHERE WpsAddress = wallet_address;

    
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
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_get_token_media_analytics` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_get_token_media_analytics`()
BEGIN
    SELECT 
        'Token Media Analytics' as report_type,
        NOW() as generated_at;
    
    
    SELECT 
        'Social Media Coverage' as metric,
        COUNT(DISTINCT t.TkKey) as total_tokens,
        COUNT(DISTINCT tsl.TslTkKey) as tokens_with_social,
        ROUND(COUNT(DISTINCT tsl.TslTkKey) * 100.0 / COUNT(DISTINCT t.TkKey), 2) as coverage_percentage
    FROM Tokens t
    LEFT JOIN TokenSocialLinks tsl ON t.TkKey = tsl.TslTkKey AND tsl.TslIsActive = TRUE
    WHERE t.TkIsActive = TRUE;
    
    
    SELECT 
        'Image Coverage' as metric,
        COUNT(DISTINCT t.TkKey) as total_tokens,
        COUNT(DISTINCT ti.TiTkKey) as tokens_with_images,
        ROUND(COUNT(DISTINCT ti.TiTkKey) * 100.0 / COUNT(DISTINCT t.TkKey), 2) as coverage_percentage
    FROM Tokens t
    LEFT JOIN TokenImages ti ON t.TkKey = ti.TiTkKey AND ti.TiIsActive = TRUE
    WHERE t.TkIsActive = TRUE;
    
    
    SELECT 
        TslPlatform as platform,
        COUNT(*) as link_count,
        COUNT(DISTINCT TslTkKey) as unique_tokens
    FROM TokenSocialLinks 
    WHERE TslIsActive = TRUE
    GROUP BY TslPlatform
    ORDER BY link_count DESC;
    
    
    SELECT 
        TiImageSource as source,
        TiImageType as type,
        COUNT(*) as image_count,
        COUNT(DISTINCT TiTkKey) as unique_tokens
    FROM TokenImages 
    WHERE TiIsActive = TRUE
    GROUP BY TiImageSource, TiImageType
    ORDER BY TiImageSource, image_count DESC;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_get_token_with_media` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_get_token_with_media`(
    IN p_token_address VARCHAR(255)
)
BEGIN
    DECLARE v_token_key BIGINT UNSIGNED;
    
    
    SELECT TkKey INTO v_token_key 
    FROM Tokens 
    WHERE TkAddress = LOWER(p_token_address) AND TkIsActive = TRUE
    LIMIT 1;
    
    IF v_token_key IS NOT NULL THEN
        
        SELECT 
            TkKey, TkAddress, TkName, TkSymbol, TkDecimals,
            TkMarketCap, TkLiquidityUsd, TkVolume24h, TkPriceUsd,
            TkLogoUrl, TkIsVerified, TkCreatedAt, TkUpdatedAt
        FROM Tokens 
        WHERE TkKey = v_token_key;
        
        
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
        
        SELECT NULL as TkKey WHERE FALSE;
        SELECT NULL as platform WHERE FALSE;
        SELECT NULL as image_type WHERE FALSE;
    END IF;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_InitOrUpdateBlockOrder` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_InitOrUpdateBlockOrder`()
BEGIN
  DECLARE v_cnt BIGINT DEFAULT 0;
  DECLARE v_inserted BIGINT DEFAULT 0;
  DECLARE v_mode VARCHAR(32);

  /* 1) Decide initial load vs incremental */
  SELECT COUNT(*) INTO v_cnt FROM BlockOrder;

  IF v_cnt = 0 THEN
    SET v_mode := 'initial_load';

    /* Initial bulk load: one row per distinct block, ordered ascending */
    INSERT INTO BlockOrder (BoBlockNumber)
    SELECT DISTINCT s.ScpGtlBlockNumber
    FROM SideCarProcess AS s
    WHERE s.ScpGtlBlockNumber IS NOT NULL
    ORDER BY s.ScpGtlBlockNumber;

    SET v_inserted := ROW_COUNT();
  ELSE
    SET v_mode := 'incremental';

    /* Incremental load: only blocks not yet present */
    INSERT IGNORE INTO BlockOrder (BoBlockNumber)
    SELECT DISTINCT s.ScpGtlBlockNumber
    FROM SideCarProcess AS s
    LEFT JOIN BlockOrder b ON b.BoBlockNumber = s.ScpGtlBlockNumber
    WHERE s.ScpGtlBlockNumber IS NOT NULL
      AND b.BoBlockNumber IS NULL
    ORDER BY s.ScpGtlBlockNumber;

    SET v_inserted := ROW_COUNT();
  END IF;

  /* 2) Return a small summary */
  SELECT v_mode AS mode, v_inserted AS rows_inserted, (SELECT COUNT(*) FROM BlockOrder) AS total_rows;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_InsertNewPoolAddresses` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_InsertNewPoolAddresses`()
BEGIN
    INSERT INTO WalletProcessingState 
        (WpsAddress, WpsName, WpsSymbol, WpsStartBlock, WpsEndBlock, WpsStatus, WpsProvider, WpsCreatedAt)
    SELECT 
        p.PoPoolAddress AS WpsAddress,           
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
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_InsertNewTokenWallets` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_InsertNewTokenWallets`()
BEGIN
    
    START TRANSACTION;
    
    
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
        100  
    FROM Pools
    WHERE NOT EXISTS (
        SELECT 1
        FROM WalletProcessingState wps
        WHERE wps.WpsAddress = Pools.PoPoolAddress
    );
    COMMIT;
    
    
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_load_sidecar_from_gtl` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_load_sidecar_from_gtl`(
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
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_reconcile_wps_totals` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_reconcile_wps_totals`(IN fix BOOLEAN)
BEGIN
  
  CREATE TEMPORARY TABLE IF NOT EXISTS _wps_drift AS
  SELECT
    W.WpsAddress                             AS addr,
    SUM(W.WpsTotalLogs)                      AS counted,
    (SELECT COUNT(*) FROM PairTransactionsLogs L WHERE L.PtlAddress = W.WpsAddress) AS persisted,
    SUM(W.WpsTotalLogs) -
    (SELECT COUNT(*) FROM PairTransactionsLogs L2 WHERE L2.PtlAddress = W.WpsAddress) AS diff
  FROM WalletProcessingState W
  GROUP BY W.WpsAddress;

  
  IF fix THEN
    UPDATE WalletProcessingState W
    JOIN (
      SELECT PtlAddress, COUNT(*) AS c
      FROM PairTransactionsLogs
      GROUP BY PtlAddress
    ) X ON X.PtlAddress = W.WpsAddress
    SET W.WpsTotalLogs = X.c;
  END IF;

  
  SELECT * FROM _wps_drift ORDER BY ABS(diff) DESC LIMIT 100;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_ResetProcessingState` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_ResetProcessingState`(IN p_latest_block BIGINT UNSIGNED)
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
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_ResumeParsingSession` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_ResumeParsingSession`(IN p_session_id VARCHAR(36))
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
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_sidecar_apply_heuristics` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_sidecar_apply_heuristics`(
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

    DECLARE v_min_rid BIGINT;
    DECLARE v_to_rid  BIGINT;

    /* defaults */
    IF p_chunk_size IS NULL OR p_chunk_size < 1000 THEN SET p_chunk_size = 10000; END IF;
    IF p_fill_step  IS NULL OR p_fill_step  < 100000 THEN SET p_fill_step  = 1000000; END IF;

    /* 1) Rebuild KTU (optional) */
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

        SET v_from = v_min_key;
        fill_loop: WHILE v_from <= v_max_key DO
            SET v_to = LEAST(v_from + p_fill_step - 1, v_max_key);

            INSERT IGNORE INTO KTU (ScpKey)
            SELECT s.ScpKey
            FROM SideCarProcess s
            JOIN EventHeuristics eh
              ON eh.EhTopic0 = s.ScpGtlTopic0Bin
            WHERE s.ScpState IN ('pending','error')
              AND s.ScpDecisionSrc IS NULL
              AND s.ScpKey BETWEEN v_from AND v_to;

            SET v_from = v_to + 1;
        END WHILE fill_loop;
    END IF;

    /* 2) Process KTU in rid slices */
    SELECT MIN(rid) INTO v_min_rid
    FROM KTU WHERE processed = 0;

    IF v_min_rid IS NULL THEN
        SELECT
          (SELECT COUNT(*) FROM KTU)                  AS ktu_total,
          (SELECT SUM(processed=1) FROM KTU)         AS ktu_processed,
          (SELECT SUM(processed=0) FROM KTU)         AS ktu_remaining;
        LEAVE main;
    END IF;

    process_loop: WHILE v_min_rid IS NOT NULL DO
        SET v_to_rid = v_min_rid + p_chunk_size - 1;

        UPDATE SideCarProcess s
        JOIN KTU k   ON k.ScpKey = s.ScpKey
        JOIN EventHeuristics eh ON eh.EhTopic0 = s.ScpGtlTopic0Bin
        SET
          s.ScpQueue          = COALESCE(eh.EhQueue),
          s.ScpHasAddr        = COALESCE(eh.EhHasAddr),
          s.ScpLikelyWallet   = COALESCE(eh.EhLikelyWallet),
          s.ScpNoWalletReason = CASE
                                  WHEN s.ScpDecisionSrc IS NULL AND eh.EhHasAddr = 0
                                    THEN 'heuristics:no-address'
                                  WHEN s.ScpDecisionSrc IS NULL AND eh.EhLikelyWallet = 0
                                    THEN 'heuristics:unlikely-wallet'
                                  ELSE s.ScpNoWalletReason
                                END,
          s.ScpDecisionSrc    = COALESCE(eh.EhEventName),
          s.ScpSigEvaluatedAt = COALESCE(s.ScpSigEvaluatedAt, NOW()),
          s.ScpSkip           = CASE
                                  WHEN (eh.EhHasAddr = 0 OR eh.EhLikelyWallet = 0)
                                    THEN 1
                                  ELSE s.ScpSkip
                                END,
          s.ScpUpdatedAt      = NOW()
        WHERE s.ScpState IN ('pending','error')
          AND k.processed = 0
          AND k.rid BETWEEN v_min_rid AND v_to_rid;


        UPDATE KTU
           SET processed = 1
         WHERE rid BETWEEN v_min_rid AND v_to_rid
           AND processed = 0;

        SELECT MIN(rid) INTO v_min_rid
        FROM KTU
        WHERE processed = 0
          AND rid > v_to_rid;
    END WHILE process_loop;

    /* 3) Summary */
    SELECT
      (SELECT COUNT(*) FROM KTU)                  AS ktu_total,
      (SELECT SUM(processed=1) FROM KTU)         AS ktu_processed,
      (SELECT SUM(processed=0) FROM KTU)         AS ktu_remaining;

END main ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_sidecar_eventheuristics_backfill` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_sidecar_eventheuristics_backfill`(
    IN p_chunk_size   INT,        -- rows per UPDATE batch (e.g., 10000)
    IN p_fill_step    BIGINT,     -- ScpKey range step when building KTU (e.g., 1000000)
    IN p_min_key      BIGINT,     -- optional lower bound (NULL = auto)
    IN p_max_key      BIGINT,     -- optional upper bound (NULL = auto)
    IN p_rebuild_ktu  TINYINT     -- 1 = clear & rebuild KTU, 0 = reuse existing
)
main: BEGIN
    DECLARE v_min_key    BIGINT;
    DECLARE v_max_key    BIGINT;
    DECLARE v_from       BIGINT;
    DECLARE v_to         BIGINT;

    DECLARE v_min_ktukey BIGINT;
    DECLARE v_to_ktukey  BIGINT;

    DECLARE v_updated_eh  INT DEFAULT 0;
    DECLARE v_closed_skip INT DEFAULT 0;

    /* Defaults */
    IF p_chunk_size IS NULL OR p_chunk_size < 1000 THEN SET p_chunk_size = 10000; END IF;
    IF p_fill_step  IS NULL OR p_fill_step  < 100000 THEN SET p_fill_step  = 1000000; END IF;

    /* =====================================================================
       1) (Re)build KTU (optional) – stage EH matches only, guarded by ScpHeuristics=0
       ===================================================================== */
    IF p_rebuild_ktu = 1 THEN
        TRUNCATE TABLE KTU;

        IF p_min_key IS NULL OR p_max_key IS NULL THEN
            SELECT MIN(s.ScpKey), MAX(s.ScpKey)
              INTO v_min_key, v_max_key
            FROM SideCarProcess s
            WHERE s.ScpState IN ('pending','failed')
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
             WHERE s.ScpState IN ('pending','failed')
               AND s.ScpDecisionSrc IS NULL
               AND s.ScpHeuristics = 0
               AND s.ScpKey BETWEEN v_from AND v_to
            ON DUPLICATE KEY UPDATE
               KtuEh = 1;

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
          0 AS closed_skipped,
          (SELECT COUNT(*) FROM SideCarProcess
            WHERE ScpState IN ('pending','failed')
              AND ScpDecisionSrc IS NULL) AS still_pending;
        LEAVE main;
    END IF;

    /* =====================================================================
       2) Apply EventHeuristics to undecided SideCarProcess rows (ScpHeuristics=0)
       ===================================================================== */
    process_loop_eh: WHILE v_min_ktukey IS NOT NULL DO
        SET v_to_ktukey = v_min_ktukey + p_chunk_size - 1;

        /* 2a) Stamp heuristics (sets ScpHeuristics=1) */
        UPDATE SideCarProcess s
        INNER JOIN KTU k  ON k.KtuScpKey = s.ScpKey
        INNER JOIN EventHeuristics eh
                ON eh.EhTopic0 = s.ScpGtlTopic0Bin
        SET
          s.ScpQueue          = eh.EhQueue,
          s.ScpHasAddr        = eh.EhHasAddr,
          s.ScpLikelyWallet   = eh.EhLikelyWallet,
          s.ScpEventName      = eh.EhEventName,
          s.ScpDecisionSrc    = 'heuristics',   -- enum('abi','heuristics','manual')
          s.ScpNoWalletReason = CASE
                                  WHEN eh.EhHasAddr = 0 THEN 'heuristics:no-address'
                                  WHEN eh.EhLikelyWallet = 0 THEN 'heuristics:unlikely-wallet'
                                  ELSE s.ScpNoWalletReason
                                END,
          s.ScpSigEvaluatedAt = COALESCE(s.ScpSigEvaluatedAt, NOW()),
          s.ScpSkip           = CASE
                                  WHEN (eh.EhHasAddr = 0 OR eh.EhLikelyWallet = 0) THEN 1
                                  ELSE s.ScpSkip
                                END,
		  s.ScpState          = CASE
								  WHEN (eh.EhHasAddr = 0 OR eh.EhLikelyWallet = 0) THEN 'completed'
								  ELSE 'need_decode'  -- Ready for processing
								END,
		  s.ScpProcessedAt    = CASE
								  WHEN (eh.EhHasAddr = 0 OR eh.EhLikelyWallet = 0)
                                  THEN COALESCE(s.ScpProcessedAt, NOW())
                                  ELSE s.ScpProcessedAt
								END,
		  s.ScpCompletedAt    = CASE
								  WHEN (eh.EhHasAddr = 0 OR eh.EhLikelyWallet = 0)
                                  THEN COALESCE(s.ScpCompletedAt, NOW())
                                  ELSE s.ScpCompletedAt
								END,
          s.ScpHeuristics     = 1,
          s.ScpUpdatedAt      = NOW()
        WHERE s.ScpState IN ('pending','failed')
          AND s.ScpDecisionSrc IS NULL
          AND s.ScpHeuristics = 0
          AND k.KtuProcessed = 0
          AND k.KtuKey BETWEEN v_min_ktukey AND v_to_ktukey;

        SET v_updated_eh = v_updated_eh + ROW_COUNT();

        /* 2b) Finalize skipped rows in this chunk as completed (idempotent) */
		UPDATE SideCarProcess s
		INNER JOIN KTU k ON k.KtuScpKey = s.ScpKey
		SET
		  s.ScpState       = 'completed',
		  s.ScpProcessedAt = COALESCE(s.ScpProcessedAt, NOW()),
		  s.ScpCompletedAt = COALESCE(s.ScpCompletedAt, NOW()),
		  s.ScpNeedsTx     = 0,
		  s.ScpNeedsTrace  = 0,
		  s.ScpEventName   = 'sp_sidecar_eventheuristics_backfill'
		WHERE s.ScpState = 'pending'
		  AND s.ScpSkip = 1
		  AND s.ScpDecisionSrc IS NOT NULL
		  AND s.ScpClaimedBy IS NULL
		  AND k.KtuProcessed = 0
		  AND k.KtuKey BETWEEN v_min_ktukey AND v_to_ktukey;

        SET v_closed_skip = v_closed_skip + ROW_COUNT();

        /* 2c) Mark this KTU slice processed */
        UPDATE KTU
           SET KtuProcessed = 1
         WHERE KtuKey BETWEEN v_min_ktukey AND v_to_ktukey
           AND KtuProcessed = 0;

        /* next slice */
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
      v_closed_skip AS closed_skipped,
      (SELECT COUNT(*) FROM SideCarProcess
         WHERE ScpState IN ('pending','failed')
           AND ScpDecisionSrc IS NULL) AS still_pending;
END main ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_StartParsingSession` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_StartParsingSession`(
    IN p_session_id VARCHAR(36),
    IN p_start_tlkey BIGINT UNSIGNED,
    IN p_end_tlkey BIGINT UNSIGNED,
    IN p_config JSON
)
BEGIN
    DECLARE session_exists INT DEFAULT 0;

    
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
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_sync_token_with_lcw` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_sync_token_with_lcw`(
    IN p_token_key BIGINT UNSIGNED,
    IN p_lcw_data JSON
)
BEGIN
    DECLARE v_sync_successful BOOLEAN DEFAULT FALSE;
    
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        
        
        UPDATE Tokens 
        SET TkLcwSyncStatus = 'failed',
            TkLcwSyncError = 'Database error during LCW sync',
            TkLcwLastSync = NOW(),
            TkUpdatedAt = NOW()
        WHERE TkKey = p_token_key;
        
        RESIGNAL;
    END;
    
    START TRANSACTION;
    
    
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
    
    
    CALL sp_update_token_social_links(p_token_key, JSON_EXTRACT(p_lcw_data, '$.links'));
    
    
    CALL sp_update_token_images(p_token_key, p_lcw_data);
    
    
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
    
    
    INSERT INTO SystemEvents (SeEventType, SeTkKey, SeTitle, SeDescription, SeSeverity)
    VALUES ('lcw_sync_completed', p_token_key, 'LCW Sync Successful', 
            'Token successfully synced with Live Coin Watch data', 'info');
    
    SELECT v_sync_successful AS sync_successful;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_system_health_check` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_system_health_check`()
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
    
    
    SELECT COUNT(*) INTO v_active_tokens FROM Tokens WHERE TkIsActive = TRUE;
    SELECT COUNT(*) INTO v_active_pools FROM Pools WHERE PoIsActive = TRUE;
    
    
    SELECT COUNT(*) INTO v_tokens_synced_recently 
    FROM Tokens 
    WHERE TkLcwSyncStatus = 'success' AND TkLcwLastSync >= DATE_SUB(NOW(), INTERVAL 2 HOUR);
    
    SELECT COUNT(*) INTO v_tokens_sync_failed 
    FROM Tokens 
    WHERE TkLcwSyncStatus = 'failed';
    
    
    SELECT COUNT(*) INTO v_unresolved_errors 
    FROM ErrorLog 
    WHERE ElIsResolved = FALSE;
    
    SELECT COUNT(*) INTO v_errors_last_hour 
    FROM ErrorLog 
    WHERE ElLastOccurredAt >= DATE_SUB(NOW(), INTERVAL 1 HOUR);
    
    
    SELECT AVG(PmExecutionTimeMs) INTO v_avg_execution_time 
    FROM PerformanceMetrics 
    WHERE PmTimestamp >= DATE_SUB(NOW(), INTERVAL 1 HOUR);
    
    SELECT AVG(PmCacheHitRate) INTO v_avg_cache_hit_rate 
    FROM PerformanceMetrics 
    WHERE PmTimestamp >= DATE_SUB(NOW(), INTERVAL 1 HOUR) 
      AND PmCacheHitRate IS NOT NULL;
    
    
    IF v_active_tokens > 0 THEN
        SET v_lcw_sync_success_rate = (v_tokens_synced_recently * 100.0) / v_active_tokens;
    END IF;
    
    
    IF v_unresolved_errors > 50 OR v_errors_last_hour > 20 OR v_lcw_sync_success_rate < 50 THEN
        SET v_overall_status = 'CRITICAL';
    ELSEIF v_unresolved_errors > 10 OR v_errors_last_hour > 5 OR v_lcw_sync_success_rate < 80 THEN
        SET v_overall_status = 'WARNING';
    ELSE
        SET v_overall_status = 'HEALTHY';
    END IF;
    
    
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
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_UpdateParsingProgress` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_UpdateParsingProgress`(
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
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_UpdateProcessingStatisticsSafe` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_UpdateProcessingStatisticsSafe`()
BEGIN
    DECLARE wallet_count INT DEFAULT 0;
    DECLARE log_count BIGINT UNSIGNED DEFAULT 0;
    DECLARE block_count BIGINT UNSIGNED DEFAULT 0;
    DECLARE api_count BIGINT UNSIGNED DEFAULT 0;
    DECLARE avg_rate DECIMAL(10,2) DEFAULT 0;
    DECLARE max_rate DECIMAL(10,2) DEFAULT 0;
    DECLARE unique_addresses INT DEFAULT 0;
    DECLARE error_count INT DEFAULT 0;

    
    SELECT COUNT(*) INTO wallet_count FROM WalletProcessingState;

    IF wallet_count > 0 THEN
        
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
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_update_token_images` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_update_token_images`(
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
    
    
    SET v_png32 = JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.png32'));
    SET v_png64 = JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.png64'));
    SET v_webp32 = JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.webp32'));
    SET v_webp64 = JSON_UNQUOTE(JSON_EXTRACT(p_lcw_data, '$.webp64'));
    
    
    DELETE FROM TokenImages 
    WHERE TiTkKey = p_token_key AND TiImageSource = 'live_coin_watch';
    
    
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
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_update_token_images_dexscreener` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_update_token_images_dexscreener`(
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
    
    
    DELETE FROM TokenImages 
    WHERE TiTkKey = p_token_key AND TiImageSource = p_source;
    
    
    SET v_keys_json = JSON_KEYS(p_images_data);
    SET v_key_count = JSON_LENGTH(v_keys_json);
    
    
    WHILE v_current_index < v_key_count DO
        SET v_current_key = JSON_UNQUOTE(JSON_EXTRACT(v_keys_json, CONCAT('$[', v_current_index, ']')));
        SET v_image_url = JSON_UNQUOTE(JSON_EXTRACT(p_images_data, CONCAT('$.', v_current_key)));
        
        
        IF v_image_url IS NOT NULL AND v_image_url != '' AND v_image_url != 'null' THEN
            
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
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_update_token_social_links` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_update_token_social_links`(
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
    
    
    DELETE FROM TokenSocialLinks WHERE TslTkKey = p_token_key;
    
    
    OPEN platform_cursor;
    read_loop: LOOP
        FETCH platform_cursor INTO v_platform, v_url;
        IF done THEN
            LEAVE read_loop;
        END IF;
        
        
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
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_update_token_social_links_enhanced` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_update_token_social_links_enhanced`(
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
    
    
    DELETE FROM TokenSocialLinks WHERE TslTkKey = p_token_key;
    
    
    SET v_keys_json = JSON_KEYS(p_social_data);
    SET v_key_count = JSON_LENGTH(v_keys_json);
    
    
    WHILE v_current_index < v_key_count DO
        SET v_current_key = JSON_UNQUOTE(JSON_EXTRACT(v_keys_json, CONCAT('$[', v_current_index, ']')));
        SET v_url = JSON_UNQUOTE(JSON_EXTRACT(p_social_data, CONCAT('$.', v_current_key)));
        
        
        IF v_url IS NOT NULL AND v_url != '' AND v_url != 'null' THEN
            
            SET v_platform_enum = CASE LOWER(v_current_key)
                WHEN 'website' THEN 'website'
                WHEN 'whitepaper' THEN 'whitepaper'
                WHEN 'twitter' THEN 'twitter'
                WHEN 'x' THEN 'twitter'  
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
                WHEN 'github' THEN 'other'  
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
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_UpsertBlocksAndTx_FromJsonBatch` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_UpsertBlocksAndTx_FromJsonBatch`(
    IN  p_worker_id        VARCHAR(32), -- ay_1..ay_20, nn_1..nn_20 (not used inside SP, but available)
    IN  p_provider         VARCHAR(32), -- 'alchemy' or 'nownodes'
    IN  p_blocks_json      JSON,        -- JSON array of RPC responses
    OUT p_blocks_processed INT,
    OUT p_txs_processed    INT
)
proc_body: BEGIN
    -- ==========================================
    -- 1) Variable declarations (must come first)
    -- ==========================================
    DECLARE v_arr_len     INT    DEFAULT 0;
    DECLARE v_blocks_cnt  BIGINT DEFAULT 0;
    DECLARE v_txs_cnt     BIGINT DEFAULT 0;

    -- ==========================================
    -- 2) Error handler (after DECLARE vars, before any SET/IF)
    -- ==========================================
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        -- Rollback any open transaction (ignore errors)
        BEGIN
            DECLARE CONTINUE HANDLER FOR SQLEXCEPTION BEGIN END;
            ROLLBACK;
        END;

        -- Best-effort: mark BlockFetch rows as failed for blocks in tmp_block_batch
        BEGIN
            DECLARE CONTINUE HANDLER FOR SQLEXCEPTION BEGIN END;
            UPDATE BlockFetch bf
            JOIN tmp_block_batch t
              ON bf.BfNumber = t.BlkNumber
            SET bf.BfStatus    = 'failed',
                bf.BfReady     = 0,
                bf.BfErrCode   = 'SP_ERR',
                bf.BfErrMsg    = 'batch upsert failed',
                bf.BfUpdatedAt = CURRENT_TIMESTAMP;

            -- Clear temp rows
            DELETE FROM tmp_block_batch;
        END;

        -- OUT params signal error
        SET p_blocks_processed = 0;
        SET p_txs_processed    = 0;
    END;

    -- ==========================================
    -- 3) Executable code starts here
    -- ==========================================
    SET p_blocks_processed = 0;
    SET p_txs_processed    = 0;

    -- 3a) Validate JSON has data
    SET v_arr_len = JSON_LENGTH(p_blocks_json);
    IF v_arr_len IS NULL OR v_arr_len = 0 THEN
        LEAVE proc_body;
    END IF;

    -- ==========================================
    -- 4) Temp table per connection/worker
    --    (one name, reused; connection is tied to worker)
    -- ==========================================
    CREATE TEMPORARY TABLE IF NOT EXISTS tmp_block_batch (
        BlkNumber  INT UNSIGNED NOT NULL PRIMARY KEY,
        ExpectedTx INT UNSIGNED NOT NULL DEFAULT 0
    ) ENGINE=Memory;

    -- Clear previous batch rows
    DELETE FROM tmp_block_batch;

    -- Fill with block numbers + expected tx count from JSON
    INSERT INTO tmp_block_batch (BlkNumber, ExpectedTx)
    SELECT
        CAST(CONV(SUBSTRING(b.block_number_hex, 3), 16, 10) AS UNSIGNED) AS BlkNumber,
        COALESCE(JSON_LENGTH(b.block_doc, '$.transactions'), 0)          AS ExpectedTx
    FROM JSON_TABLE(
        p_blocks_json,
        '$[*].result'
        COLUMNS (
            block_number_hex VARCHAR(66) PATH '$.number',
            block_doc        JSON        PATH '$'
        )
    ) AS b;

    -- If for some reason we got nothing, bail
    SELECT COUNT(*) INTO v_blocks_cnt
    FROM tmp_block_batch;

    IF IFNULL(v_blocks_cnt, 0) = 0 THEN
        DELETE FROM tmp_block_batch;
        LEAVE proc_body;
    END IF;

    -- ==========================================
    -- 5) Transaction: Blocks, Transactions, BlockFetch
    -- ==========================================
    START TRANSACTION;

    -- 5a) Blocks: batch insert/upsert
    INSERT INTO Blocks (
        BlkNumber,
        BlkHashBin,
        BlkParentHashBin,
        BlkStateRootBin,
        BlkTxRootBin,
        BlkReceiptsRootBin,
        BlkMinerBin,
        BlkGasUsed,
        BlkGasLimit,
        BlkBaseFeeWei,
        BlkTimestamp,
        BlkTxCount,
        BlkSizeBytes,
        BlkParity,
        BlkProvider,
        BlkJsonRaw,
        BlkFetchedAt,
        BlkUpdatedAt
    )
    SELECT
        CAST(CONV(SUBSTRING(b.block_number_hex, 3), 16, 10) AS UNSIGNED)             AS BlkNumber,
        CASE WHEN b.block_hash_hex    IS NULL THEN NULL
             ELSE UNHEX(LPAD(REPLACE(b.block_hash_hex,    '0x', ''), 64, '0')) END   AS BlkHashBin,
        CASE WHEN b.parent_hash_hex   IS NULL THEN NULL
             ELSE UNHEX(LPAD(REPLACE(b.parent_hash_hex,   '0x', ''), 64, '0')) END   AS BlkParentHashBin,
        CASE WHEN b.state_root_hex    IS NULL THEN NULL
             ELSE UNHEX(LPAD(REPLACE(b.state_root_hex,    '0x', ''), 64, '0')) END   AS BlkStateRootBin,
        CASE WHEN b.tx_root_hex       IS NULL THEN NULL
             ELSE UNHEX(LPAD(REPLACE(b.tx_root_hex,       '0x', ''), 64, '0')) END   AS BlkTxRootBin,
        CASE WHEN b.receipts_root_hex IS NULL THEN NULL
             ELSE UNHEX(LPAD(REPLACE(b.receipts_root_hex, '0x', ''), 64, '0')) END   AS BlkReceiptsRootBin,
        CASE WHEN b.miner_hex         IS NULL THEN NULL
             ELSE UNHEX(LPAD(REPLACE(b.miner_hex,         '0x', ''), 40, '0')) END   AS BlkMinerBin,
        CASE
            WHEN b.gas_used_hex IS NULL THEN NULL
            WHEN b.gas_used_hex LIKE '0x%' THEN CAST(CONV(SUBSTRING(b.gas_used_hex, 3), 16, 10) AS UNSIGNED)
            ELSE b.gas_used_hex + 0
        END AS BlkGasUsed,
        CASE
            WHEN b.gas_limit_hex IS NULL THEN NULL
            WHEN b.gas_limit_hex LIKE '0x%' THEN CAST(CONV(SUBSTRING(b.gas_limit_hex, 3), 16, 10) AS UNSIGNED)
            ELSE b.gas_limit_hex + 0
        END AS BlkGasLimit,
        CASE
            WHEN b.base_fee_hex IS NULL THEN NULL
            WHEN b.base_fee_hex LIKE '0x%' THEN CAST(CONV(SUBSTRING(b.base_fee_hex, 3), 16, 10) AS UNSIGNED)
            ELSE b.base_fee_hex + 0
        END AS BlkBaseFeeWei,
        CASE
            WHEN b.ts_hex IS NULL THEN NULL
            WHEN b.ts_hex LIKE '0x%' THEN FROM_UNIXTIME(CAST(CONV(SUBSTRING(b.ts_hex, 3), 16, 10) AS UNSIGNED))
            ELSE FROM_UNIXTIME(b.ts_hex + 0)
        END AS BlkTimestamp,
        COALESCE(JSON_LENGTH(b.block_doc, '$.transactions'), 0)                       AS BlkTxCount,
        CASE
            WHEN b.size_hex IS NULL THEN NULL
            WHEN b.size_hex LIKE '0x%' THEN CAST(CONV(SUBSTRING(b.size_hex, 3), 16, 10) AS UNSIGNED)
            ELSE b.size_hex + 0
        END AS BlkSizeBytes,
        MOD(CAST(CONV(SUBSTRING(b.block_number_hex, 3), 16, 10) AS UNSIGNED), 2)      AS BlkParity,
        p_provider                                                                    AS BlkProvider,
        CAST(b.block_doc AS CHAR)                                                     AS BlkJsonRaw,
        CURRENT_TIMESTAMP,
        CURRENT_TIMESTAMP
    FROM JSON_TABLE(
        p_blocks_json,
        '$[*].result'
        COLUMNS (
            block_number_hex  VARCHAR(66) PATH '$.number',
            block_hash_hex    VARCHAR(66) PATH '$.hash',
            parent_hash_hex   VARCHAR(66) PATH '$.parentHash',
            state_root_hex    VARCHAR(66) PATH '$.stateRoot',
            tx_root_hex       VARCHAR(66) PATH '$.transactionsRoot',
            receipts_root_hex VARCHAR(66) PATH '$.receiptsRoot',
            miner_hex         VARCHAR(42) PATH '$.miner',
            ts_hex            VARCHAR(64) PATH '$.timestamp',
            gas_used_hex      VARCHAR(64) PATH '$.gasUsed',
            gas_limit_hex     VARCHAR(64) PATH '$.gasLimit',
            base_fee_hex      VARCHAR(64) PATH '$.baseFeePerGas',
            size_hex          VARCHAR(64) PATH '$.size',
            block_doc         JSON        PATH '$'
        )
    ) AS b
    ON DUPLICATE KEY UPDATE
        BlkHashBin         = COALESCE(VALUES(BlkHashBin),         BlkHashBin),
        BlkParentHashBin   = COALESCE(VALUES(BlkParentHashBin),   BlkParentHashBin),
        BlkStateRootBin    = COALESCE(VALUES(BlkStateRootBin),    BlkStateRootBin),
        BlkTxRootBin       = COALESCE(VALUES(BlkTxRootBin),       BlkTxRootBin),
        BlkReceiptsRootBin = COALESCE(VALUES(BlkReceiptsRootBin), BlkReceiptsRootBin),
        BlkMinerBin        = COALESCE(VALUES(BlkMinerBin),        BlkMinerBin),
        BlkGasUsed         = COALESCE(VALUES(BlkGasUsed),         BlkGasUsed),
        BlkGasLimit        = COALESCE(VALUES(BlkGasLimit),        BlkGasLimit),
        BlkBaseFeeWei      = COALESCE(VALUES(BlkBaseFeeWei),      BlkBaseFeeWei),
        BlkTimestamp       = COALESCE(VALUES(BlkTimestamp),       BlkTimestamp),
        BlkTxCount         = COALESCE(VALUES(BlkTxCount),         BlkTxCount),
        BlkSizeBytes       = COALESCE(VALUES(BlkSizeBytes),       BlkSizeBytes),
        BlkParity          = COALESCE(VALUES(BlkParity),          BlkParity),
        BlkProvider        = COALESCE(VALUES(BlkProvider),        BlkProvider),
        BlkJsonRaw         = COALESCE(VALUES(BlkJsonRaw),         BlkJsonRaw),
        BlkUpdatedAt       = CURRENT_TIMESTAMP;

    -- 5b) Transactions: batch insert/upsert
    INSERT INTO Transactions (
        TxHashBin,
        TxFrom,
        TxTo,
        TxInput,
        TxBlockNumber,
        TxIndex,
        TxStatus
    )
    SELECT
        CASE WHEN jt_tx.hash_hex IS NULL THEN NULL
             ELSE UNHEX(LPAD(REPLACE(jt_tx.hash_hex, '0x', ''), 64, '0')) END AS TxHashBin,
        CASE WHEN jt_tx.from_hex IS NULL THEN NULL
             ELSE UNHEX(LPAD(REPLACE(jt_tx.from_hex, '0x', ''), 40, '0')) END AS TxFrom,
        CASE WHEN jt_tx.to_hex IS NULL THEN NULL
             ELSE UNHEX(LPAD(REPLACE(jt_tx.to_hex, '0x', ''), 40, '0')) END AS TxTo,
        CASE WHEN jt_tx.input_hex IS NULL THEN NULL
             ELSE UNHEX(REPLACE(jt_tx.input_hex, '0x', '')) END             AS TxInput,
        CAST(CONV(SUBSTRING(jt_block.block_number_hex, 3), 16, 10) AS UNSIGNED)
                                                                               AS TxBlockNumber,
        CASE
            WHEN jt_tx.tx_index_hex IS NULL THEN NULL
            WHEN jt_tx.tx_index_hex LIKE '0x%' THEN CAST(CONV(SUBSTRING(jt_tx.tx_index_hex, 3), 16, 10) AS UNSIGNED)
            ELSE jt_tx.tx_index_hex + 0
        END AS TxIndex,
        CASE
            WHEN jt_tx.tx_status_hex IS NULL THEN NULL
            WHEN jt_tx.tx_status_hex LIKE '0x%' THEN CAST(CONV(SUBSTRING(jt_tx.tx_status_hex, 3), 16, 10) AS UNSIGNED)
            ELSE jt_tx.tx_status_hex + 0
        END AS TxStatus
    FROM JSON_TABLE(
        p_blocks_json,
        '$[*].result'
        COLUMNS (
            block_number_hex VARCHAR(66) PATH '$.number',
            txs              JSON        PATH '$.transactions'
        )
    ) AS jt_block
    JOIN JSON_TABLE(
        jt_block.txs,
        '$[*]'
        COLUMNS (
            hash_hex      VARCHAR(66) PATH '$.hash',
            from_hex      VARCHAR(42) PATH '$.from',
            to_hex        VARCHAR(42) PATH '$.to',
            input_hex     LONGTEXT    PATH '$.input',
            tx_index_hex  VARCHAR(64) PATH '$.transactionIndex',
            tx_status_hex VARCHAR(64) PATH '$.status'
        )
    ) AS jt_tx
    ON 1=1
    ON DUPLICATE KEY UPDATE
        TxFrom        = COALESCE(VALUES(TxFrom),        TxFrom),
        TxTo          = COALESCE(VALUES(TxTo),          TxTo),
        TxInput       = COALESCE(VALUES(TxInput),       TxInput),
        TxBlockNumber = COALESCE(VALUES(TxBlockNumber), TxBlockNumber),
        TxIndex       = COALESCE(VALUES(TxIndex),       TxIndex),
        TxStatus      = COALESCE(VALUES(TxStatus),      TxStatus);

    -- 5c) BlockFetch: batch update using temp table
    UPDATE BlockFetch bf
    JOIN tmp_block_batch t
      ON bf.BfNumber = t.BlkNumber
    SET bf.BfTxExpected = t.ExpectedTx,
        bf.BfTxInserted = t.ExpectedTx,
        bf.BfReady      = 1,
        bf.BfStatus     = 'ready',
        bf.BfErrCode    = NULL,
        bf.BfErrMsg     = NULL,
        bf.BfUpdatedAt  = CURRENT_TIMESTAMP;

    -- ==========================================
    -- 6) OUT counters + commit + cleanup
    -- ==========================================
    SELECT COUNT(*) INTO v_blocks_cnt
    FROM tmp_block_batch;

    SELECT COALESCE(SUM(ExpectedTx), 0) INTO v_txs_cnt
    FROM tmp_block_batch;

    SET p_blocks_processed = IFNULL(v_blocks_cnt, 0);
    SET p_txs_processed    = IFNULL(v_txs_cnt, 0);

    COMMIT;

    -- Clear for next call on same connection
    DELETE FROM tmp_block_batch;

END proc_body ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_validate_referential_integrity` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_validate_referential_integrity`()
BEGIN
    DECLARE v_orphan_count INT DEFAULT 0;
    DECLARE v_total_orphans INT DEFAULT 0;
    
    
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
    
    
    INSERT INTO SystemEvents (SeEventType, SeTitle, SeDescription, SeSeverity)
    VALUES ('data_integrity_check', 'Referential Integrity Check Complete', 
            CONCAT('Total orphaned records found: ', v_total_orphans), 
            CASE WHEN v_total_orphans > 0 THEN 'warning' ELSE 'info' END);
            
    SELECT v_total_orphans as total_orphans;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_verify_images_batch` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_verify_images_batch`(
    IN p_batch_size INT
)
BEGIN
    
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

    
    IF p_batch_size IS NULL OR p_batch_size <= 0 THEN
        SET p_batch_size = 100;
    END IF;

    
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

    
    SELECT image_key, url FROM temp_image_verification_results;

    
    UPDATE TokenImages
    SET TiLastChecked = NOW()
    WHERE TiKey IN (SELECT image_key FROM temp_image_verification_results);

    DROP TEMPORARY TABLE temp_image_verification_results;

    SELECT CONCAT('Queued ', v_count, ' images for verification') AS result;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_verify_social_links_batch` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_verify_social_links_batch`(
    IN p_batch_size INT
)
BEGIN
    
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

    
    IF p_batch_size IS NULL OR p_batch_size <= 0 THEN
        SET p_batch_size = 100;
    END IF;

    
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

    
    SELECT link_key, url FROM temp_verification_results;

    
    UPDATE TokenSocialLinks
    SET TslLastChecked = NOW()
    WHERE TslKey IN (SELECT link_key FROM temp_verification_results);

    DROP TEMPORARY TABLE temp_verification_results;

    SELECT CONCAT('Queued ', v_count, ' social links for verification') AS result;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;

--
-- Final view structure for view `vw_ContractAnalysis`
--

/*!50001 DROP VIEW IF EXISTS `vw_ContractAnalysis`*/;
/*!50001 SET @saved_cs_client          = @@character_set_client */;
/*!50001 SET @saved_cs_results         = @@character_set_results */;
/*!50001 SET @saved_col_connection     = @@collation_connection */;
/*!50001 SET character_set_client      = utf8mb4 */;
/*!50001 SET character_set_results     = utf8mb4 */;
/*!50001 SET collation_connection      = utf8mb4_0900_ai_ci */;
/*!50001 CREATE ALGORITHM=UNDEFINED */
/*!50013 DEFINER=`root`@`localhost` SQL SECURITY DEFINER */
/*!50001 VIEW `vw_ContractAnalysis` AS select `ca`.`CaAddress` AS `CaAddress`,`ca`.`CaIsVerified` AS `CaIsVerified`,count(distinct `ew`.`EwKey`) AS `unique_wallets_found`,count(distinct `wo`.`WoKey`) AS `total_occurrences`,count(distinct `tl`.`PtlBlockNumber`) AS `blocks_with_activity`,min(`tl`.`PtlBlockNumber`) AS `first_activity_block`,max(`tl`.`PtlBlockNumber`) AS `last_activity_block`,avg(`ew`.`EwConfidenceScore`) AS `avg_wallet_confidence`,`ca`.`CaCreatedAt` AS `abi_retrieved_at`,(case when (count(distinct `ew`.`EwKey`) > 100) then 'high_activity' when (count(distinct `ew`.`EwKey`) > 10) then 'medium_activity' when (count(distinct `ew`.`EwKey`) > 0) then 'low_activity' else 'no_activity' end) AS `activity_level` from (((`ContractABIs` `ca` left join `ExtractedWallets` `ew` on((`ca`.`CaAddress` = `ew`.`EwContractAddress`))) left join `WalletOccurrences` `wo` on((`ew`.`EwKey` = `wo`.`WoWalletKey`))) left join `PairTransactionsLogs` `tl` on((`wo`.`WoTlKey` = `tl`.`PtlKey`))) group by `ca`.`CaKey`,`ca`.`CaAddress`,`ca`.`CaIsVerified`,`ca`.`CaCreatedAt` */;
/*!50001 SET character_set_client      = @saved_cs_client */;
/*!50001 SET character_set_results     = @saved_cs_results */;
/*!50001 SET collation_connection      = @saved_col_connection */;

--
-- Final view structure for view `vw_ParsingProgress`
--

/*!50001 DROP VIEW IF EXISTS `vw_ParsingProgress`*/;
/*!50001 SET @saved_cs_client          = @@character_set_client */;
/*!50001 SET @saved_cs_results         = @@character_set_results */;
/*!50001 SET @saved_col_connection     = @@collation_connection */;
/*!50001 SET character_set_client      = utf8mb4 */;
/*!50001 SET character_set_results     = utf8mb4 */;
/*!50001 SET collation_connection      = utf8mb4_0900_ai_ci */;
/*!50001 CREATE ALGORITHM=UNDEFINED */
/*!50013 DEFINER=`root`@`localhost` SQL SECURITY DEFINER */
/*!50001 VIEW `vw_ParsingProgress` AS select `lps`.`LpsSessionId` AS `LpsSessionId`,`lps`.`LpsStatus` AS `LpsStatus`,`lps`.`LpsStartTlKey` AS `LpsStartTlKey`,`lps`.`LpsCurrentTlKey` AS `LpsCurrentTlKey`,`lps`.`LpsEndTlKey` AS `LpsEndTlKey`,`lps`.`LpsLogsProcessed` AS `LpsLogsProcessed`,`lps`.`LpsWalletsFound` AS `LpsWalletsFound`,`lps`.`LpsOccurrencesFound` AS `LpsOccurrencesFound`,`lps`.`LpsProcessingRate` AS `LpsProcessingRate`,`lps`.`LpsParsingThreads` AS `LpsParsingThreads`,`lps`.`LpsBatchSize` AS `LpsBatchSize`,(case when ((`lps`.`LpsEndTlKey` is not null) and (`lps`.`LpsEndTlKey` > `lps`.`LpsStartTlKey`)) then round((((`lps`.`LpsCurrentTlKey` - `lps`.`LpsStartTlKey`) / (`lps`.`LpsEndTlKey` - `lps`.`LpsStartTlKey`)) * 100),2) else NULL end) AS `progress_percentage`,timestampdiff(SECOND,`lps`.`LpsStartedAt`,coalesce(`lps`.`LpsCompletedAt`,now())) AS `elapsed_seconds`,(case when ((`lps`.`LpsEndTlKey` is not null) and (`lps`.`LpsProcessingRate` > 0)) then round(((`lps`.`LpsEndTlKey` - `lps`.`LpsCurrentTlKey`) / `lps`.`LpsProcessingRate`),0) else NULL end) AS `estimated_remaining_seconds`,`lps`.`LpsStartedAt` AS `LpsStartedAt`,`lps`.`LpsCompletedAt` AS `LpsCompletedAt` from `LogParsingState` `lps` order by `lps`.`LpsStartedAt` desc */;
/*!50001 SET character_set_client      = @saved_cs_client */;
/*!50001 SET character_set_results     = @saved_cs_results */;
/*!50001 SET collation_connection      = @saved_col_connection */;

--
-- Final view structure for view `vw_ProcessingDashboard`
--

/*!50001 DROP VIEW IF EXISTS `vw_ProcessingDashboard`*/;
/*!50001 SET @saved_cs_client          = @@character_set_client */;
/*!50001 SET @saved_cs_results         = @@character_set_results */;
/*!50001 SET @saved_col_connection     = @@collation_connection */;
/*!50001 SET character_set_client      = utf8mb4 */;
/*!50001 SET character_set_results     = utf8mb4 */;
/*!50001 SET collation_connection      = utf8mb4_0900_ai_ci */;
/*!50001 CREATE ALGORITHM=UNDEFINED */
/*!50013 DEFINER=`root`@`localhost` SQL SECURITY DEFINER */
/*!50001 VIEW `vw_ProcessingDashboard` AS select count(0) AS `total_wallets`,sum((case when (`WalletProcessingState`.`WpsStatus` = 'completed') then 1 else 0 end)) AS `completed_wallets`,sum((case when (`WalletProcessingState`.`WpsStatus` = 'processing') then 1 else 0 end)) AS `processing_wallets`,sum((case when (`WalletProcessingState`.`WpsStatus` = 'pending') then 1 else 0 end)) AS `pending_wallets`,sum((case when (`WalletProcessingState`.`WpsStatus` = 'failed') then 1 else 0 end)) AS `failed_wallets`,sum((case when (`WalletProcessingState`.`WpsStatus` = 'paused') then 1 else 0 end)) AS `paused_wallets`,sum(`WalletProcessingState`.`WpsTotalLogs`) AS `total_logs_processed`,sum(`WalletProcessingState`.`WpsBlocksProcessed`) AS `total_blocks_processed`,sum(`WalletProcessingState`.`WpsApiCallCount`) AS `total_api_calls`,avg(`WalletProcessingState`.`WpsProcessingRate`) AS `avg_processing_rate`,max(`WalletProcessingState`.`WpsProcessingRate`) AS `max_processing_rate`,min(`WalletProcessingState`.`WpsProcessingStarted`) AS `earliest_start_time`,max(`WalletProcessingState`.`WpsProcessingCompleted`) AS `latest_completion_time`,count((case when (`WalletProcessingState`.`WpsConsecutiveErrors` > 0) then 1 end)) AS `wallets_with_errors`,avg((case when ((`WalletProcessingState`.`WpsStatus` = 'completed') and (`WalletProcessingState`.`WpsProcessingStarted` is not null) and (`WalletProcessingState`.`WpsProcessingCompleted` is not null)) then timestampdiff(SECOND,`WalletProcessingState`.`WpsProcessingStarted`,`WalletProcessingState`.`WpsProcessingCompleted`) end)) AS `avg_completion_time_seconds`,count((case when ((`WalletProcessingState`.`WpsConsecutiveErrors` = 0) and (`WalletProcessingState`.`WpsProcessingRate` > 5)) then 1 end)) AS `excellent_health_count`,count((case when ((`WalletProcessingState`.`WpsConsecutiveErrors` <= 1) and (`WalletProcessingState`.`WpsProcessingRate` > 1)) then 1 end)) AS `good_health_count`,count((case when ((`WalletProcessingState`.`WpsConsecutiveErrors` > 3) or (`WalletProcessingState`.`WpsProcessingRate` = 0)) then 1 end)) AS `poor_health_count` from `WalletProcessingState` */;
/*!50001 SET character_set_client      = @saved_cs_client */;
/*!50001 SET character_set_results     = @saved_cs_results */;
/*!50001 SET collation_connection      = @saved_col_connection */;

--
-- Final view structure for view `vw_ProcessingQueue`
--

/*!50001 DROP VIEW IF EXISTS `vw_ProcessingQueue`*/;
/*!50001 SET @saved_cs_client          = @@character_set_client */;
/*!50001 SET @saved_cs_results         = @@character_set_results */;
/*!50001 SET @saved_col_connection     = @@collation_connection */;
/*!50001 SET character_set_client      = utf8mb4 */;
/*!50001 SET character_set_results     = utf8mb4 */;
/*!50001 SET collation_connection      = utf8mb4_0900_ai_ci */;
/*!50001 CREATE ALGORITHM=UNDEFINED */
/*!50013 DEFINER=`root`@`localhost` SQL SECURITY DEFINER */
/*!50001 VIEW `vw_ProcessingQueue` AS select `w`.`WpsAddress` AS `WpsAddress`,`w`.`WpsWalletType` AS `WpsWalletType`,`w`.`WpsName` AS `WpsName`,`w`.`WpsSymbol` AS `WpsSymbol`,`w`.`WpsStatus` AS `WpsStatus`,`w`.`WpsLastProcessedBlock` AS `WpsLastProcessedBlock`,`w`.`WpsTotalLogs` AS `WpsTotalLogs`,`w`.`WpsRetryCount` AS `WpsRetryCount`,`w`.`WpsLastUpdated` AS `WpsLastUpdated`,`w`.`WpsBlocksProcessed` AS `WpsBlocksProcessed`,`w`.`WpsProcessingRate` AS `WpsProcessingRate`,`w`.`WpsConsecutiveErrors` AS `WpsConsecutiveErrors`,`w`.`WpsPriority` AS `WpsPriority`,(case when (`w`.`WpsStatus` = 'processing') then 1 when ((`w`.`WpsStatus` = 'partial') and (`w`.`WpsConsecutiveErrors` = 0)) then 2 when ((`w`.`WpsStatus` = 'pending') and (`w`.`WpsPriority` <= 2)) then 3 when (`w`.`WpsStatus` = 'pending') then 4 when ((`w`.`WpsStatus` = 'failed') and (`w`.`WpsRetryCount` < 3) and (`w`.`WpsConsecutiveErrors` <= 2)) then 5 when (`w`.`WpsStatus` = 'paused') then 6 else 10 end) AS `calculated_priority`,(case when (`w`.`WpsProcessingRate` > 10) then 'fast' when (`w`.`WpsProcessingRate` > 5) then 'medium' when (`w`.`WpsProcessingRate` > 0) then 'slow' else 'unknown' end) AS `performance_category`,(case when ((`w`.`WpsEndBlock` is not null) and (`w`.`WpsEndBlock` > `w`.`WpsStartBlock`)) then round((((`w`.`WpsLastProcessedBlock` - `w`.`WpsStartBlock`) / (`w`.`WpsEndBlock` - `w`.`WpsStartBlock`)) * 100),2) else NULL end) AS `progress_percentage`,(case when ((`w`.`WpsConsecutiveErrors` = 0) and (`w`.`WpsProcessingRate` > 5)) then 'excellent' when ((`w`.`WpsConsecutiveErrors` <= 1) and (`w`.`WpsProcessingRate` > 1)) then 'good' when ((`w`.`WpsConsecutiveErrors` <= 3) and (`w`.`WpsProcessingRate` > 0)) then 'fair' else 'poor' end) AS `health_score` from `WalletProcessingState` `w` where ((`w`.`WpsStatus` in ('pending','processing','partial','failed','paused')) and ((`w`.`WpsRetryCount` < 3) or (`w`.`WpsStatus` <> 'failed')) and (`w`.`WpsConsecutiveErrors` < 5)) order by (case when (`w`.`WpsStatus` = 'processing') then 1 when ((`w`.`WpsStatus` = 'partial') and (`w`.`WpsConsecutiveErrors` = 0)) then 2 when ((`w`.`WpsStatus` = 'pending') and (`w`.`WpsPriority` <= 2)) then 3 when (`w`.`WpsStatus` = 'pending') then 4 when ((`w`.`WpsStatus` = 'failed') and (`w`.`WpsRetryCount` < 3) and (`w`.`WpsConsecutiveErrors` <= 2)) then 5 when (`w`.`WpsStatus` = 'paused') then 6 else 10 end),`w`.`WpsPriority`,`w`.`WpsLastUpdated` */;
/*!50001 SET character_set_client      = @saved_cs_client */;
/*!50001 SET character_set_results     = @saved_cs_results */;
/*!50001 SET collation_connection      = @saved_col_connection */;

--
-- Final view structure for view `vw_WalletStatistics`
--

/*!50001 DROP VIEW IF EXISTS `vw_WalletStatistics`*/;
/*!50001 SET @saved_cs_client          = @@character_set_client */;
/*!50001 SET @saved_cs_results         = @@character_set_results */;
/*!50001 SET @saved_col_connection     = @@collation_connection */;
/*!50001 SET character_set_client      = utf8mb4 */;
/*!50001 SET character_set_results     = utf8mb4 */;
/*!50001 SET collation_connection      = utf8mb4_0900_ai_ci */;
/*!50001 CREATE ALGORITHM=UNDEFINED */
/*!50013 DEFINER=`root`@`localhost` SQL SECURITY DEFINER */
/*!50001 VIEW `vw_WalletStatistics` AS select `ew`.`EwAddress` AS `EwAddress`,`ew`.`EwTokenName` AS `EwTokenName`,`ew`.`EwTokenSymbol` AS `EwTokenSymbol`,`ew`.`EwContractAddress` AS `EwContractAddress`,`ew`.`EwFirstSeenBlockNumber` AS `EwFirstSeenBlockNumber`,`ew`.`EwConfidenceScore` AS `EwConfidenceScore`,`ew`.`EwLastActivityBlock` AS `EwLastActivityBlock`,count(`wo`.`WoKey`) AS `total_occurrences`,count(distinct `wo`.`WoBlockNumber`) AS `unique_blocks`,count(distinct `wo`.`WoTransactionHash`) AS `unique_transactions`,min(`wo`.`WoBlockNumber`) AS `first_block`,max(`wo`.`WoBlockNumber`) AS `last_block`,avg(`wo`.`WoConfidenceScore`) AS `avg_confidence_score`,`ew`.`EwCreatedAt` AS `first_discovered`,(case when ((count(`wo`.`WoKey`) > 1000) and (max(`wo`.`WoBlockNumber`) > (select (max(`PairTransactionsLogs`.`PtlBlockNumber`) - 1000) from `PairTransactionsLogs`))) then 'very_active' when ((count(`wo`.`WoKey`) > 100) and (max(`wo`.`WoBlockNumber`) > (select (max(`PairTransactionsLogs`.`PtlBlockNumber`) - 5000) from `PairTransactionsLogs`))) then 'active' when (count(`wo`.`WoKey`) > 10) then 'moderate' when (count(`wo`.`WoKey`) > 0) then 'low' else 'inactive' end) AS `activity_level` from (`ExtractedWallets` `ew` left join `WalletOccurrences` `wo` on((`ew`.`EwKey` = `wo`.`WoWalletKey`))) group by `ew`.`EwKey`,`ew`.`EwAddress`,`ew`.`EwTokenName`,`ew`.`EwTokenSymbol`,`ew`.`EwContractAddress`,`ew`.`EwFirstSeenBlockNumber`,`ew`.`EwConfidenceScore`,`ew`.`EwLastActivityBlock`,`ew`.`EwCreatedAt` */;
/*!50001 SET character_set_client      = @saved_cs_client */;
/*!50001 SET character_set_results     = @saved_cs_results */;
/*!50001 SET collation_connection      = @saved_col_connection */;

--
-- Final view structure for view `vw_enhanced_metrics_summary`
--

/*!50001 DROP VIEW IF EXISTS `vw_enhanced_metrics_summary`*/;
/*!50001 SET @saved_cs_client          = @@character_set_client */;
/*!50001 SET @saved_cs_results         = @@character_set_results */;
/*!50001 SET @saved_col_connection     = @@collation_connection */;
/*!50001 SET character_set_client      = utf8mb4 */;
/*!50001 SET character_set_results     = utf8mb4 */;
/*!50001 SET collation_connection      = utf8mb4_0900_ai_ci */;
/*!50001 CREATE ALGORITHM=UNDEFINED */
/*!50013 DEFINER=`root`@`localhost` SQL SECURITY DEFINER */
/*!50001 VIEW `vw_enhanced_metrics_summary` AS select cast(`pm`.`PmTimestamp` as date) AS `metric_date`,`pm`.`PmOperation` AS `PmOperation`,count(0) AS `execution_count`,avg(`pm`.`PmExecutionTimeMs`) AS `avg_execution_time`,min(`pm`.`PmExecutionTimeMs`) AS `min_execution_time`,max(`pm`.`PmExecutionTimeMs`) AS `max_execution_time`,avg(`pm`.`PmSuccessRate`) AS `avg_success_rate`,avg(`pm`.`PmCacheHitRate`) AS `avg_cache_hit_rate`,sum(`pm`.`PmRowsProcessed`) AS `total_rows_processed`,sum(`pm`.`PmErrorCount`) AS `total_errors` from `PerformanceMetrics` `pm` where (`pm`.`PmTimestamp` >= (now() - interval 7 day)) group by cast(`pm`.`PmTimestamp` as date),`pm`.`PmOperation` order by `metric_date` desc,`avg_execution_time` desc */;
/*!50001 SET character_set_client      = @saved_cs_client */;
/*!50001 SET character_set_results     = @saved_cs_results */;
/*!50001 SET collation_connection      = @saved_col_connection */;

--
-- Final view structure for view `vw_error_summary`
--

/*!50001 DROP VIEW IF EXISTS `vw_error_summary`*/;
/*!50001 SET @saved_cs_client          = @@character_set_client */;
/*!50001 SET @saved_cs_results         = @@character_set_results */;
/*!50001 SET @saved_col_connection     = @@collation_connection */;
/*!50001 SET character_set_client      = utf8mb4 */;
/*!50001 SET character_set_results     = utf8mb4 */;
/*!50001 SET collation_connection      = utf8mb4_0900_ai_ci */;
/*!50001 CREATE ALGORITHM=UNDEFINED */
/*!50013 DEFINER=`root`@`localhost` SQL SECURITY DEFINER */
/*!50001 VIEW `vw_error_summary` AS select `el`.`ElErrorType` AS `ElErrorType`,`el`.`ElSeverity` AS `ElSeverity`,count(0) AS `error_count`,count((case when (`el`.`ElIsResolved` = false) then 1 end)) AS `unresolved_count`,max(`el`.`ElLastOccurredAt`) AS `last_occurrence`,avg(`el`.`ElOccurrenceCount`) AS `avg_occurrence_count`,(select `el2`.`ElMessage` from `ErrorLog` `el2` where (`el2`.`ElErrorType` = `el`.`ElErrorType`) group by `el2`.`ElMessage` order by count(0) desc limit 1) AS `most_common_message` from `ErrorLog` `el` where (`el`.`ElLastOccurredAt` >= (now() - interval 24 hour)) group by `el`.`ElErrorType`,`el`.`ElSeverity` order by `unresolved_count` desc,`error_count` desc */;
/*!50001 SET character_set_client      = @saved_cs_client */;
/*!50001 SET character_set_results     = @saved_cs_results */;
/*!50001 SET collation_connection      = @saved_col_connection */;

--
-- Final view structure for view `vw_live_coin_watch_overview`
--

/*!50001 DROP VIEW IF EXISTS `vw_live_coin_watch_overview`*/;
/*!50001 SET @saved_cs_client          = @@character_set_client */;
/*!50001 SET @saved_cs_results         = @@character_set_results */;
/*!50001 SET @saved_col_connection     = @@collation_connection */;
/*!50001 SET character_set_client      = utf8mb4 */;
/*!50001 SET character_set_results     = utf8mb4 */;
/*!50001 SET collation_connection      = utf8mb4_0900_ai_ci */;
/*!50001 CREATE ALGORITHM=UNDEFINED */
/*!50013 DEFINER=`root`@`localhost` SQL SECURITY DEFINER */
/*!50001 VIEW `vw_live_coin_watch_overview` AS select `t`.`TkKey` AS `TkKey`,`t`.`TkSymbol` AS `TkSymbol`,`t`.`TkName` AS `TkName`,`t`.`TkLcwRank` AS `TkLcwRank`,`t`.`TkLcwAge` AS `TkLcwAge`,`t`.`TkLcwRate` AS `TkLcwRate`,`t`.`TkLcwVolume` AS `TkLcwVolume`,`t`.`TkLcwCap` AS `TkLcwCap`,`t`.`TkLcwExchanges` AS `TkLcwExchanges`,`t`.`TkLcwMarkets` AS `TkLcwMarkets`,`t`.`TkLcwDeltaDay` AS `TkLcwDeltaDay`,`t`.`TkLcwDeltaWeek` AS `TkLcwDeltaWeek`,`t`.`TkLcwLastSync` AS `TkLcwLastSync`,`t`.`TkLcwSyncStatus` AS `TkLcwSyncStatus`,(case when (`t`.`TkLcwLastSync` is null) then 'Never Synced' when (`t`.`TkLcwLastSync` < (now() - interval 2 hour)) then 'Stale' when (`t`.`TkLcwSyncStatus` = 'failed') then 'Failed' when (`t`.`TkLcwSyncStatus` = 'not_found') then 'Not Found' else 'Current' end) AS `sync_health`,timestampdiff(MINUTE,`t`.`TkLcwLastSync`,now()) AS `minutes_since_sync`,(select count(0) from `LiveCoinWatchData` where ((`LiveCoinWatchData`.`LcwTkKey` = `t`.`TkKey`) and (`LiveCoinWatchData`.`LcwTimestamp` >= (now() - interval 24 hour)))) AS `recent_data_points` from `Tokens` `t` where ((`t`.`TkIsActive` = true) and ((`t`.`TkLcwRank` is not null) or (`t`.`TkLcwSyncStatus` <> 'not_found'))) order by `t`.`TkLcwRank` */;
/*!50001 SET character_set_client      = @saved_cs_client */;
/*!50001 SET character_set_results     = @saved_cs_results */;
/*!50001 SET collation_connection      = @saved_col_connection */;

--
-- Final view structure for view `vw_platform_overview`
--

/*!50001 DROP VIEW IF EXISTS `vw_platform_overview`*/;
/*!50001 SET @saved_cs_client          = @@character_set_client */;
/*!50001 SET @saved_cs_results         = @@character_set_results */;
/*!50001 SET @saved_col_connection     = @@collation_connection */;
/*!50001 SET character_set_client      = utf8mb4 */;
/*!50001 SET character_set_results     = utf8mb4 */;
/*!50001 SET collation_connection      = utf8mb4_0900_ai_ci */;
/*!50001 CREATE ALGORITHM=UNDEFINED */
/*!50013 DEFINER=`root`@`localhost` SQL SECURITY DEFINER */
/*!50001 VIEW `vw_platform_overview` AS select count(distinct `p`.`PoKey`) AS `TotalPools`,count(distinct (case when `p`.`PoIsActive` then `p`.`PoKey` end)) AS `ActivePools`,count(distinct (case when (`p`.`PoPoolAddressClean` <> '') then `p`.`PoKey` end)) AS `ValidAddressPools`,0 AS `TotalTokens`,0 AS `ValidAddressTokens`,coalesce(sum(`p`.`PoTvl`),0) AS `TotalTvl`,`fn_format_number`(coalesce(sum(`p`.`PoTvl`),0)) AS `TotalTvlFormatted`,coalesce(sum(`p`.`PoVolume24h`),0) AS `TotalVolume24h`,`fn_format_number`(coalesce(sum(`p`.`PoVolume24h`),0)) AS `TotalVolumeFormatted`,coalesce(sum(`p`.`PoFees24h`),0) AS `TotalFees24h`,coalesce(avg(`p`.`PoApr`),0) AS `AvgApr`,0 AS `UniqueUsers24h`,(select count(0) from `ErrorLog` where ((`ErrorLog`.`ElLastOccurredAt` > (now() - interval 24 hour)) and (`ErrorLog`.`ElSeverity` in ('high','critical')))) AS `CriticalErrors24h`,(select avg(`PerformanceMetrics`.`PmSuccessRate`) from `PerformanceMetrics` where (`PerformanceMetrics`.`PmTimestamp` > (now() - interval 1 hour))) AS `SystemSuccessRate`,(select json_arrayagg(json_object('pool_name',`po`.`PoName`,'pool_address',`po`.`PoPoolAddressClean`,'tvl',`po`.`PoTvl`,'change_24h',`po`.`PoTvlChange24h`)) from `Pools` `po` where ((`po`.`PoIsActive` = true) and (`po`.`PoPoolAddressClean` <> '')) limit 5) AS `TopPools` from `Pools` `p` */;
/*!50001 SET character_set_client      = @saved_cs_client */;
/*!50001 SET character_set_results     = @saved_cs_results */;
/*!50001 SET collation_connection      = @saved_col_connection */;

--
-- Final view structure for view `vw_pool_overview`
--

/*!50001 DROP VIEW IF EXISTS `vw_pool_overview`*/;
/*!50001 SET @saved_cs_client          = @@character_set_client */;
/*!50001 SET @saved_cs_results         = @@character_set_results */;
/*!50001 SET @saved_col_connection     = @@collation_connection */;
/*!50001 SET character_set_client      = utf8mb4 */;
/*!50001 SET character_set_results     = utf8mb4 */;
/*!50001 SET collation_connection      = utf8mb4_0900_ai_ci */;
/*!50001 CREATE ALGORITHM=UNDEFINED */
/*!50013 DEFINER=`root`@`localhost` SQL SECURITY DEFINER */
/*!50001 VIEW `vw_pool_overview` AS select `p`.`PoKey` AS `PoKey`,`p`.`PoName` AS `PoName`,`p`.`PoSlug` AS `PoSlug`,`p`.`PoChainId` AS `PoChainId`,`p`.`PoPoolAddressClean` AS `PoPoolAddress`,`t0`.`TkSymbol` AS `Token0Symbol`,`t0`.`TkName` AS `Token0Name`,`t0`.`TkLogoUrl` AS `Token0Logo`,`t1`.`TkSymbol` AS `Token1Symbol`,`t1`.`TkName` AS `Token1Name`,`t1`.`TkLogoUrl` AS `Token1Logo`,`p`.`PoTvl` AS `PoTvl`,`fn_format_number`(`p`.`PoTvl`) AS `TvlFormatted`,`p`.`PoTvlChange24h` AS `PoTvlChange24h`,`p`.`PoVolume24h` AS `PoVolume24h`,`fn_format_number`(`p`.`PoVolume24h`) AS `VolumeFormatted`,`p`.`PoVolumeChange24h` AS `PoVolumeChange24h`,`p`.`PoApr` AS `PoApr`,`p`.`PoApy` AS `PoApy`,`p`.`PoFees24h` AS `PoFees24h`,`p`.`PoPriceUsdToken0` AS `PoPriceUsdToken0`,`p`.`PoPriceUsdToken1` AS `PoPriceUsdToken1`,`p`.`PoPriceChange24h` AS `PoPriceChange24h`,`p`.`PoTxCount24h` AS `PoTxCount24h`,`p`.`PoUniqueDepositors` AS `PoUniqueDepositors`,`p`.`PoPoolType` AS `PoPoolType`,`p`.`PoFeeTier` AS `PoFeeTier`,`p`.`PoIsActive` AS `PoIsActive`,`p`.`PoIsFeatured` AS `PoIsFeatured`,`p`.`PoIsHot` AS `PoIsHot`,`p`.`PoIsFarmingEnabled` AS `PoIsFarmingEnabled`,`p`.`PoRiskScore` AS `PoRiskScore`,`p`.`PoQualityScore` AS `PoQualityScore`,`p`.`PoCreatedAt` AS `PoCreatedAt`,`p`.`PoUpdatedAt` AS `PoUpdatedAt`,`p`.`PoLastActivityAt` AS `PoLastActivityAt` from ((`Pools` `p` join `Tokens` `t0` on((`p`.`PoToken0` = `t0`.`TkKey`))) join `Tokens` `t1` on((`p`.`PoToken1` = `t1`.`TkKey`))) where ((`p`.`PoIsActive` = true) and (`t0`.`TkIsActive` = true) and (`t1`.`TkIsActive` = true)) */;
/*!50001 SET character_set_client      = @saved_cs_client */;
/*!50001 SET character_set_results     = @saved_cs_results */;
/*!50001 SET collation_connection      = @saved_col_connection */;

--
-- Final view structure for view `vw_pool_performance`
--

/*!50001 DROP VIEW IF EXISTS `vw_pool_performance`*/;
/*!50001 SET @saved_cs_client          = @@character_set_client */;
/*!50001 SET @saved_cs_results         = @@character_set_results */;
/*!50001 SET @saved_col_connection     = @@collation_connection */;
/*!50001 SET character_set_client      = utf8mb4 */;
/*!50001 SET character_set_results     = utf8mb4 */;
/*!50001 SET collation_connection      = utf8mb4_0900_ai_ci */;
/*!50001 CREATE ALGORITHM=UNDEFINED */
/*!50013 DEFINER=`root`@`localhost` SQL SECURITY DEFINER */
/*!50001 VIEW `vw_pool_performance` AS select `p`.`PoKey` AS `PoKey`,`p`.`PoName` AS `PoName`,`p`.`PoTvl` AS `PoTvl`,`p`.`PoVolume24h` AS `PoVolume24h`,`p`.`PoApr` AS `PoApr`,(case when (`p`.`PoPriceChange24h` > 10) then 'Strong Gain' when (`p`.`PoPriceChange24h` > 2) then 'Moderate Gain' when (`p`.`PoPriceChange24h` > -(2)) then 'Stable' when (`p`.`PoPriceChange24h` > -(10)) then 'Moderate Loss' else 'Strong Loss' end) AS `price_performance`,(case when (`p`.`PoVolumeChange24h` > 50) then 'High Activity' when (`p`.`PoVolumeChange24h` > 10) then 'Increased Activity' when (`p`.`PoVolumeChange24h` > -(10)) then 'Normal Activity' when (`p`.`PoVolumeChange24h` > -(50)) then 'Decreased Activity' else 'Low Activity' end) AS `volume_performance`,(case when (`p`.`PoRiskScore` <= 2) then 'Low Risk' when (`p`.`PoRiskScore` <= 5) then 'Medium Risk' when (`p`.`PoRiskScore` <= 8) then 'High Risk' else 'Very High Risk' end) AS `risk_category`,(case when (`p`.`PoQualityScore` >= 8) then 'Excellent' when (`p`.`PoQualityScore` >= 6) then 'Good' when (`p`.`PoQualityScore` >= 4) then 'Average' when (`p`.`PoQualityScore` >= 2) then 'Poor' else 'Very Poor' end) AS `quality_category`,`p`.`PoUpdatedAt` AS `PoUpdatedAt` from `Pools` `p` where ((`p`.`PoIsActive` = true) and (`p`.`PoTvl` > 1000)) */;
/*!50001 SET character_set_client      = @saved_cs_client */;
/*!50001 SET character_set_results     = @saved_cs_results */;
/*!50001 SET collation_connection      = @saved_col_connection */;

--
-- Final view structure for view `vw_sidecar_event_audit`
--

/*!50001 DROP VIEW IF EXISTS `vw_sidecar_event_audit`*/;
/*!50001 SET @saved_cs_client          = @@character_set_client */;
/*!50001 SET @saved_cs_results         = @@character_set_results */;
/*!50001 SET @saved_col_connection     = @@collation_connection */;
/*!50001 SET character_set_client      = utf8mb4 */;
/*!50001 SET character_set_results     = utf8mb4 */;
/*!50001 SET collation_connection      = utf8mb4_0900_ai_ci */;
/*!50001 CREATE ALGORITHM=UNDEFINED */
/*!50013 DEFINER=`root`@`localhost` SQL SECURITY DEFINER */
/*!50001 VIEW `vw_sidecar_event_audit` AS select `s`.`ScpKey` AS `ScpKey`,`s`.`ScpState` AS `ScpState`,`s`.`ScpGtlBlockNumber` AS `ScpGtlBlockNumber`,`s`.`ScpGtlLogIndex` AS `ScpGtlLogIndex`,`s`.`ScpGtlAddress` AS `contract`,`s`.`ScpGtlTxHash` AS `txhash`,`s`.`ScpGtlTopic0` AS `topic0_hex`,`e`.`EsfEventName` AS `esf_event`,`e`.`EsfHasAddr` AS `esf_has_addr`,`e`.`EsfLikelyWallet` AS `esf_likely_wallet`,`s`.`ScpEventName` AS `sidecar_event`,`s`.`ScpHasAddr` AS `ScpHasAddr`,`s`.`ScpLikelyWallet` AS `ScpLikelyWallet`,`s`.`ScpNoWalletReason` AS `ScpNoWalletReason`,`s`.`ScpDecisionSrc` AS `ScpDecisionSrc`,`s`.`ScpSigEvaluatedAt` AS `ScpSigEvaluatedAt`,`s`.`ScpSkip` AS `ScpSkip` from (`SideCarProcess` `s` left join `EventSignatureFacts` `e` on((`e`.`EsfTopic0` = `s`.`ScpGtlTopic0Bin`))) */;
/*!50001 SET character_set_client      = @saved_cs_client */;
/*!50001 SET character_set_results     = @saved_cs_results */;
/*!50001 SET collation_connection      = @saved_col_connection */;

--
-- Final view structure for view `vw_system_health`
--

/*!50001 DROP VIEW IF EXISTS `vw_system_health`*/;
/*!50001 SET @saved_cs_client          = @@character_set_client */;
/*!50001 SET @saved_cs_results         = @@character_set_results */;
/*!50001 SET @saved_col_connection     = @@collation_connection */;
/*!50001 SET character_set_client      = utf8mb4 */;
/*!50001 SET character_set_results     = utf8mb4 */;
/*!50001 SET collation_connection      = utf8mb4_0900_ai_ci */;
/*!50001 CREATE ALGORITHM=UNDEFINED */
/*!50013 DEFINER=`root`@`localhost` SQL SECURITY DEFINER */
/*!50001 VIEW `vw_system_health` AS select (select count(0) from `Tokens` where (`Tokens`.`TkIsActive` = true)) AS `active_tokens`,(select count(0) from `Pools` where (`Pools`.`PoIsActive` = true)) AS `active_pools`,(select count(0) from `Tokens` where ((`Tokens`.`TkLcwSyncStatus` = 'success') and (`Tokens`.`TkLcwLastSync` >= (now() - interval 2 hour)))) AS `tokens_synced_recently`,(select count(0) from `Tokens` where (`Tokens`.`TkLcwSyncStatus` = 'failed')) AS `tokens_sync_failed`,(select count(0) from `ErrorLog` where (`ErrorLog`.`ElIsResolved` = false)) AS `unresolved_errors`,(select count(0) from `ErrorLog` where (`ErrorLog`.`ElLastOccurredAt` >= (now() - interval 1 hour))) AS `errors_last_hour`,(select avg(`PerformanceMetrics`.`PmExecutionTimeMs`) from `PerformanceMetrics` where (`PerformanceMetrics`.`PmTimestamp` >= (now() - interval 1 hour))) AS `avg_execution_time_ms`,(select avg(`PerformanceMetrics`.`PmCacheHitRate`) from `PerformanceMetrics` where ((`PerformanceMetrics`.`PmTimestamp` >= (now() - interval 1 hour)) and (`PerformanceMetrics`.`PmCacheHitRate` is not null))) AS `avg_cache_hit_rate`,round((((select count(0) from `Tokens` where ((`Tokens`.`TkLcwSyncStatus` = 'success') and (`Tokens`.`TkIsActive` = true))) * 100.0) / nullif((select count(0) from `Tokens` where (`Tokens`.`TkIsActive` = true)),0)),2) AS `lcw_sync_success_rate`,now() AS `health_check_timestamp` */;
/*!50001 SET character_set_client      = @saved_cs_client */;
/*!50001 SET character_set_results     = @saved_cs_results */;
/*!50001 SET collation_connection      = @saved_col_connection */;

--
-- Final view structure for view `vw_token_complete_profile`
--

/*!50001 DROP VIEW IF EXISTS `vw_token_complete_profile`*/;
/*!50001 SET @saved_cs_client          = @@character_set_client */;
/*!50001 SET @saved_cs_results         = @@character_set_results */;
/*!50001 SET @saved_col_connection     = @@collation_connection */;
/*!50001 SET character_set_client      = utf8mb4 */;
/*!50001 SET character_set_results     = utf8mb4 */;
/*!50001 SET collation_connection      = utf8mb4_0900_ai_ci */;
/*!50001 CREATE ALGORITHM=UNDEFINED */
/*!50013 DEFINER=`root`@`localhost` SQL SECURITY DEFINER */
/*!50001 VIEW `vw_token_complete_profile` AS select `t`.`TkKey` AS `TkKey`,`t`.`TkAddress` AS `TkAddress`,`t`.`TkChainId` AS `TkChainId`,`t`.`TkName` AS `TkName`,`t`.`TkSymbol` AS `TkSymbol`,`t`.`TkDecimals` AS `TkDecimals`,`t`.`TkTotalSupply` AS `TkTotalSupply`,`t`.`TkCirculatingSupply` AS `TkCirculatingSupply`,`t`.`TkMaxSupply` AS `TkMaxSupply`,`t`.`TkMarketCap` AS `TkMarketCap`,`t`.`TkPriceUsd` AS `TkPriceUsd`,`t`.`TkPriceChange24h` AS `TkPriceChange24h`,`t`.`TkVolume24h` AS `TkVolume24h`,`t`.`TkLiquidity` AS `TkLiquidity`,`t`.`TkPoolCount` AS `TkPoolCount`,`t`.`TkIsVerified` AS `TkIsVerified`,`t`.`TkIsActive` AS `TkIsActive`,`t`.`TkLcwRank` AS `TkLcwRank`,`t`.`TkLcwCode` AS `TkLcwCode`,`t`.`TkLcwAge` AS `TkLcwAge`,`t`.`TkLcwColor` AS `TkLcwColor`,`t`.`TkLcwExchanges` AS `TkLcwExchanges`,`t`.`TkLcwMarkets` AS `TkLcwMarkets`,`t`.`TkLcwPairs` AS `TkLcwPairs`,`t`.`TkLcwCategories` AS `TkLcwCategories`,`t`.`TkLcwAllTimeHighUsd` AS `TkLcwAllTimeHighUsd`,`t`.`TkLcwRate` AS `TkLcwRate`,`t`.`TkLcwVolume` AS `TkLcwVolume`,`t`.`TkLcwCap` AS `TkLcwCap`,`t`.`TkLcwLiquidity` AS `TkLcwLiquidity`,`t`.`TkLcwDeltaHour` AS `TkLcwDeltaHour`,`t`.`TkLcwDeltaDay` AS `TkLcwDeltaDay`,`t`.`TkLcwDeltaWeek` AS `TkLcwDeltaWeek`,`t`.`TkLcwDeltaMonth` AS `TkLcwDeltaMonth`,`t`.`TkLcwDeltaYear` AS `TkLcwDeltaYear`,`t`.`TkLcwPng64` AS `preferred_image_url`,`t`.`TkLcwLastSync` AS `TkLcwLastSync`,`t`.`TkLcwSyncStatus` AS `TkLcwSyncStatus`,`fn_format_social_links`(`t`.`TkLcwLinks`) AS `formatted_social_links`,`fn_format_number`(`t`.`TkMarketCap`) AS `formatted_market_cap`,`fn_format_number`(`t`.`TkVolume24h`) AS `formatted_volume_24h`,(select count(0) from `TokenSocialLinks` where ((`TokenSocialLinks`.`TslTkKey` = `t`.`TkKey`) and (`TokenSocialLinks`.`TslIsActive` = true))) AS `social_links_count`,(select count(0) from `TokenImages` where ((`TokenImages`.`TiTkKey` = `t`.`TkKey`) and (`TokenImages`.`TiIsActive` = true))) AS `images_count`,`t`.`TkCreatedAt` AS `TkCreatedAt`,`t`.`TkUpdatedAt` AS `TkUpdatedAt` from `Tokens` `t` where (`t`.`TkIsActive` = true) */;
/*!50001 SET character_set_client      = @saved_cs_client */;
/*!50001 SET character_set_results     = @saved_cs_results */;
/*!50001 SET collation_connection      = @saved_col_connection */;

--
-- Final view structure for view `vw_token_images_summary`
--

/*!50001 DROP VIEW IF EXISTS `vw_token_images_summary`*/;
/*!50001 SET @saved_cs_client          = @@character_set_client */;
/*!50001 SET @saved_cs_results         = @@character_set_results */;
/*!50001 SET @saved_col_connection     = @@collation_connection */;
/*!50001 SET character_set_client      = utf8mb4 */;
/*!50001 SET character_set_results     = utf8mb4 */;
/*!50001 SET collation_connection      = utf8mb4_0900_ai_ci */;
/*!50001 CREATE ALGORITHM=UNDEFINED */
/*!50013 DEFINER=`root`@`localhost` SQL SECURITY DEFINER */
/*!50001 VIEW `vw_token_images_summary` AS select `t`.`TkKey` AS `TkKey`,`t`.`TkName` AS `TkName`,`t`.`TkSymbol` AS `TkSymbol`,`t`.`TkAddress` AS `TkAddress`,count(`ti`.`TiKey`) AS `image_count`,count(distinct `ti`.`TiImageSource`) AS `source_count`,group_concat(concat(`ti`.`TiImageType`,' (',`ti`.`TiImageSource`,'): ',`ti`.`TiImageUrl`) order by `ti`.`TiImageSource` ASC,`ti`.`TiImageType` ASC separator '\n') AS `images_formatted` from (`Tokens` `t` left join `TokenImages` `ti` on(((`t`.`TkKey` = `ti`.`TiTkKey`) and (`ti`.`TiIsActive` = true)))) where (`t`.`TkIsActive` = true) group by `t`.`TkKey`,`t`.`TkName`,`t`.`TkSymbol`,`t`.`TkAddress` */;
/*!50001 SET character_set_client      = @saved_cs_client */;
/*!50001 SET character_set_results     = @saved_cs_results */;
/*!50001 SET collation_connection      = @saved_col_connection */;

--
-- Final view structure for view `vw_token_overview`
--

/*!50001 DROP VIEW IF EXISTS `vw_token_overview`*/;
/*!50001 SET @saved_cs_client          = @@character_set_client */;
/*!50001 SET @saved_cs_results         = @@character_set_results */;
/*!50001 SET @saved_col_connection     = @@collation_connection */;
/*!50001 SET character_set_client      = utf8mb4 */;
/*!50001 SET character_set_results     = utf8mb4 */;
/*!50001 SET collation_connection      = utf8mb4_0900_ai_ci */;
/*!50001 CREATE ALGORITHM=UNDEFINED */
/*!50013 DEFINER=`root`@`localhost` SQL SECURITY DEFINER */
/*!50001 VIEW `vw_token_overview` AS select `t`.`TkKey` AS `TkKey`,`t`.`TkSymbol` AS `TkSymbol`,`t`.`TkName` AS `TkName`,`t`.`TkPriceUsd` AS `TkPriceUsd`,`t`.`TkMarketCap` AS `TkMarketCap`,`t`.`TkVolume24h` AS `TkVolume24h`,`t`.`TkPriceChange24h` AS `TkPriceChange24h`,`t`.`TkLiquidity` AS `TkLiquidity`,ifnull(`tp`.`TkPoolCount`,0) AS `TkPoolCount`,`t`.`TkIsVerified` AS `TkIsVerified`,`t`.`TkLcwRank` AS `TkLcwRank`,`t`.`TkLcwDeltaDay` AS `TkLcwDeltaDay`,`t`.`TkLcwSyncStatus` AS `TkLcwSyncStatus`,`t`.`TkIsActive` AS `TkIsActive`,`t`.`TkAddress` AS `TkAddress`,`t`.`TkChainId` AS `TkChainId`,(case when (`t`.`TkRiskScore` <= 2) then 'Low Risk' when (`t`.`TkRiskScore` <= 5) then 'Medium Risk' when (`t`.`TkRiskScore` <= 8) then 'High Risk' else 'Very High Risk' end) AS `risk_category`,(case when (`t`.`TkPriceChange24h` > 20) then 'Pumping' when (`t`.`TkPriceChange24h` > 5) then 'Rising' when (`t`.`TkPriceChange24h` > -(5)) then 'Stable' when (`t`.`TkPriceChange24h` > -(20)) then 'Declining' else 'Dumping' end) AS `price_trend`,`fn_format_number`(`t`.`TkMarketCap`) AS `formatted_market_cap`,`fn_format_number`(`t`.`TkVolume24h`) AS `formatted_volume_24h`,`t`.`TkCreatedAt` AS `TkCreatedAt`,`t`.`TkUpdatedAt` AS `TkUpdatedAt` from (`Tokens` `t` left join (select `token_pools`.`TkKey` AS `TkKey`,count(0) AS `TkPoolCount` from (select `Pools`.`PoToken0` AS `TkKey` from `Pools` union all select `Pools`.`PoToken1` AS `TkKey` from `Pools`) `token_pools` group by `token_pools`.`TkKey`) `tp` on((`tp`.`TkKey` = `t`.`TkKey`))) where (`t`.`TkIsActive` = true) order by `t`.`TkMarketCap` desc */;
/*!50001 SET character_set_client      = @saved_cs_client */;
/*!50001 SET character_set_results     = @saved_cs_results */;
/*!50001 SET collation_connection      = @saved_col_connection */;

--
-- Final view structure for view `vw_token_social_summary`
--

/*!50001 DROP VIEW IF EXISTS `vw_token_social_summary`*/;
/*!50001 SET @saved_cs_client          = @@character_set_client */;
/*!50001 SET @saved_cs_results         = @@character_set_results */;
/*!50001 SET @saved_col_connection     = @@collation_connection */;
/*!50001 SET character_set_client      = utf8mb4 */;
/*!50001 SET character_set_results     = utf8mb4 */;
/*!50001 SET collation_connection      = utf8mb4_0900_ai_ci */;
/*!50001 CREATE ALGORITHM=UNDEFINED */
/*!50013 DEFINER=`root`@`localhost` SQL SECURITY DEFINER */
/*!50001 VIEW `vw_token_social_summary` AS select `t`.`TkKey` AS `TkKey`,`t`.`TkName` AS `TkName`,`t`.`TkSymbol` AS `TkSymbol`,`t`.`TkAddress` AS `TkAddress`,count(`tsl`.`TslKey`) AS `social_link_count`,group_concat(concat(`tsl`.`TslPlatform`,': ',`tsl`.`TslUrl`) order by `tsl`.`TslPlatform` ASC separator '\n') AS `social_links_formatted`,json_objectagg(`tsl`.`TslPlatform`,`tsl`.`TslUrl`) AS `social_links_json` from (`Tokens` `t` left join `TokenSocialLinks` `tsl` on(((`t`.`TkKey` = `tsl`.`TslTkKey`) and (`tsl`.`TslIsActive` = true)))) where (`t`.`TkIsActive` = true) group by `t`.`TkKey`,`t`.`TkName`,`t`.`TkSymbol`,`t`.`TkAddress` */;
/*!50001 SET character_set_client      = @saved_cs_client */;
/*!50001 SET character_set_results     = @saved_cs_results */;
/*!50001 SET collation_connection      = @saved_col_connection */;

--
-- Final view structure for view `vw_trending_pools`
--

/*!50001 DROP VIEW IF EXISTS `vw_trending_pools`*/;
/*!50001 SET @saved_cs_client          = @@character_set_client */;
/*!50001 SET @saved_cs_results         = @@character_set_results */;
/*!50001 SET @saved_col_connection     = @@collation_connection */;
/*!50001 SET character_set_client      = utf8mb4 */;
/*!50001 SET character_set_results     = utf8mb4 */;
/*!50001 SET collation_connection      = utf8mb4_0900_ai_ci */;
/*!50001 CREATE ALGORITHM=UNDEFINED */
/*!50013 DEFINER=`root`@`localhost` SQL SECURITY DEFINER */
/*!50001 VIEW `vw_trending_pools` AS select `p`.`PoKey` AS `PoKey`,`p`.`PoName` AS `PoName`,`p`.`PoTvl` AS `PoTvl`,`p`.`PoVolume24h` AS `PoVolume24h`,`p`.`PoVolumeChange24h` AS `PoVolumeChange24h`,`p`.`PoPriceChange24h` AS `PoPriceChange24h`,`p`.`PoApr` AS `PoApr`,`p`.`PoDexId` AS `PoDexId`,(((((coalesce(`p`.`PoVolumeChange24h`,0) * 0.4) + (coalesce(`p`.`PoPriceChange24h`,0) * 0.3)) + (coalesce(`p`.`PoTvlChange24h`,0) * 0.2)) + (case when (`p`.`PoVolume24h` > 100000) then 10 else 0 end)) + (case when (`p`.`PoTvl` > 500000) then 5 else 0 end)) AS `trending_score`,`t0`.`TkSymbol` AS `token0_symbol`,`t1`.`TkSymbol` AS `token1_symbol`,`p`.`PoUpdatedAt` AS `PoUpdatedAt` from ((`Pools` `p` join `Tokens` `t0` on((`p`.`PoToken0` = `t0`.`TkKey`))) join `Tokens` `t1` on((`p`.`PoToken1` = `t1`.`TkKey`))) where ((`p`.`PoIsActive` = true) and (`p`.`PoVolume24h` > 1000) and (`p`.`PoTvl` > 10000)) order by (((((coalesce(`p`.`PoVolumeChange24h`,0) * 0.4) + (coalesce(`p`.`PoPriceChange24h`,0) * 0.3)) + (coalesce(`p`.`PoTvlChange24h`,0) * 0.2)) + (case when (`p`.`PoVolume24h` > 100000) then 10 else 0 end)) + (case when (`p`.`PoTvl` > 500000) then 5 else 0 end)) desc */;
/*!50001 SET character_set_client      = @saved_cs_client */;
/*!50001 SET character_set_results     = @saved_cs_results */;
/*!50001 SET collation_connection      = @saved_col_connection */;

--
-- Final view structure for view `vw_user_portfolio`
--

/*!50001 DROP VIEW IF EXISTS `vw_user_portfolio`*/;
/*!50001 SET @saved_cs_client          = @@character_set_client */;
/*!50001 SET @saved_cs_results         = @@character_set_results */;
/*!50001 SET @saved_col_connection     = @@collation_connection */;
/*!50001 SET character_set_client      = utf8mb4 */;
/*!50001 SET character_set_results     = utf8mb4 */;
/*!50001 SET collation_connection      = utf8mb4_0900_ai_ci */;
/*!50001 CREATE ALGORITHM=UNDEFINED */
/*!50013 DEFINER=`root`@`localhost` SQL SECURITY DEFINER */
/*!50001 VIEW `vw_user_portfolio` AS select `up`.`UpUserAddress` AS `UpUserAddress`,count(0) AS `total_positions`,sum(`up`.`UpLiquidityUsd`) AS `total_liquidity_usd`,sum(`up`.`UpFeesUsd`) AS `total_fees_earned`,sum(`up`.`UpImpermanentLoss`) AS `total_impermanent_loss`,avg(`p`.`PoApr`) AS `avg_apr`,max(`up`.`UpLiquidityUsd`) AS `largest_position_usd`,count((case when (`up`.`UpIsActive` = true) then 1 end)) AS `active_positions`,(sum(`up`.`UpFeesUsd`) - sum(abs(`up`.`UpImpermanentLoss`))) AS `net_pnl_usd` from (`UserPositions` `up` join `Pools` `p` on((`up`.`UpPoKey` = `p`.`PoKey`))) where (`up`.`UpIsActive` = true) group by `up`.`UpUserAddress` having (`total_liquidity_usd` > 0) order by `total_liquidity_usd` desc */;
/*!50001 SET character_set_client      = @saved_cs_client */;
/*!50001 SET character_set_results     = @saved_cs_results */;
/*!50001 SET collation_connection      = @saved_col_connection */;
/*!40103 SET TIME_ZONE=@OLD_TIME_ZONE */;

/*!40101 SET SQL_MODE=@OLD_SQL_MODE */;
/*!40014 SET FOREIGN_KEY_CHECKS=@OLD_FOREIGN_KEY_CHECKS */;
/*!40014 SET UNIQUE_CHECKS=@OLD_UNIQUE_CHECKS */;
/*!40101 SET CHARACTER_SET_CLIENT=@OLD_CHARACTER_SET_CLIENT */;
/*!40101 SET CHARACTER_SET_RESULTS=@OLD_CHARACTER_SET_RESULTS */;
/*!40101 SET COLLATION_CONNECTION=@OLD_COLLATION_CONNECTION */;
/*!40111 SET SQL_NOTES=@OLD_SQL_NOTES */;

-- Dump completed on 2025-12-08 21:10:05
