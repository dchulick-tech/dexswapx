-- ============================================================================
-- SYSTEM AND CONFIGURATION TABLES
-- ============================================================================

USE DexSwapx;

-- ============================================================================
-- SYSTEM EVENTS TABLE
-- ============================================================================
CREATE TABLE SystemEvents (
  SeKey INT UNSIGNED AUTO_INCREMENT,
  SeEventType VARCHAR(64) NOT NULL,
  SeDescription TEXT NOT NULL,
  SeSeverity ENUM('info','warning','error','critical') NOT NULL DEFAULT 'info',
  SeStatus ENUM('active','resolved','snoozed') NOT NULL DEFAULT 'active',
  SeDataJson JSON NULL,
  SeNotificationSent TINYINT NOT NULL DEFAULT 0,
  SeProcessingTimeMs INT NULL,
  SeCreatedAt TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  SeRunnerName VARCHAR(64) NULL,
  SeResolvedAt DATETIME NULL,
  SeResolutionMessage VARCHAR(512) NULL,  

  PRIMARY KEY (SeKey),
  INDEX idx_data_setype (SeEventType),
  INDEX idx_data_seseverity (SeSeverity),
  INDEX idx_data_sestatus (SeStatus),
  INDEX idx_data_secreatedat (SeCreatedAt)
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;

-- ============================================================================
-- DATA SOURCES TABLE
-- ============================================================================
CREATE TABLE DataSources (
    DsKey INT UNSIGNED AUTO_INCREMENT,
    DsSourceName VARCHAR(50) NOT NULL UNIQUE,
    DsSourceUrl VARCHAR(255),
    DsChainId INT UNSIGNED,
    DsIsActive BOOLEAN DEFAULT TRUE,
    DsIsHealthy BOOLEAN DEFAULT TRUE,
    DsLastSuccessAt TIMESTAMP NULL,
    DsLastErrorAt TIMESTAMP NULL,
    DsLastErrorMessage TEXT,
    DsSuccessCount INT UNSIGNED DEFAULT 0,
    DsErrorCount INT UNSIGNED DEFAULT 0,
    DsAvgResponseTimeMs INT UNSIGNED,
    DsRateLimitPerMinute INT UNSIGNED DEFAULT 300,
    DsRequestsThisMinute INT UNSIGNED DEFAULT 0,
    DsRateLimitResetAt TIMESTAMP NULL,
    DsFetchIntervalMinutes INT UNSIGNED DEFAULT 5,
    DsTimeoutSeconds INT UNSIGNED DEFAULT 30,
    DsMaxRetries TINYINT UNSIGNED DEFAULT 3,
    DsCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    DsUpdatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    
    PRIMARY KEY (DsKey),
    
    INDEX idx_data_sources_active (DsIsActive),
    INDEX idx_data_sources_healthy (DsIsHealthy),
    INDEX idx_data_sources_chain (DsChainId),
    INDEX idx_data_sources_rate_limit (DsRateLimitResetAt)
    
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;

-- ============================================================================
-- ALERT RULES TABLE
-- ============================================================================
CREATE TABLE AlertRules (
    ArKey INT UNSIGNED AUTO_INCREMENT,
    ArRuleName VARCHAR(100) NOT NULL UNIQUE,
    ArDescription TEXT,
    ArRuleType ENUM('threshold', 'change_percentage', 'anomaly', 'custom', 'address_validation', 'dex_specific', 'lcw_sync') NOT NULL,
    ArMetricName VARCHAR(50) NOT NULL,
    ArThresholdValue DECIMAL(20,8),
    ArComparisonOperator ENUM('>', '<', '>=', '<=', '=', '!='),
    ArChangePercentage DECIMAL(8,4),
    ArChangeTimeframeMinutes INT UNSIGNED,
    ArPoolFilter JSON,
    ArTokenFilter JSON,
    ArIsActive BOOLEAN DEFAULT TRUE,
    ArCooldownMinutes INT UNSIGNED DEFAULT 60,
    ArMaxAlertsPerDay INT UNSIGNED DEFAULT 10,
    ArActions JSON NOT NULL,
    ArLastTriggeredAt TIMESTAMP NULL,
    ArTriggerCount INT UNSIGNED DEFAULT 0,
    ArCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    ArUpdatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    
    PRIMARY KEY (ArKey),
    
    INDEX idx_alert_rules_active (ArIsActive),
    INDEX idx_alert_rules_metric (ArMetricName),
    INDEX idx_alert_rules_type (ArRuleType),
    INDEX idx_alert_rules_cooldown (ArLastTriggeredAt, ArCooldownMinutes)
    
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;

-- ============================================================================
-- ALERT HISTORY TABLE
-- ============================================================================
CREATE TABLE AlertHistory (
    AhKey BIGINT UNSIGNED AUTO_INCREMENT,
    AhRuleID INT UNSIGNED NOT NULL,
    AhPoKey BIGINT UNSIGNED,
    AhAlertTitle VARCHAR(255) NOT NULL,
    AhAlertMessage TEXT NOT NULL,
    AhSeverity ENUM('low', 'medium', 'high', 'critical') DEFAULT 'medium',
    AhTriggerValue DECIMAL(20,8),
    AhPreviousValue DECIMAL(20,8),
    AhThresholdValue DECIMAL(20,8),
    AhAlertData JSON,
    AhStatus ENUM('active', 'acknowledged', 'resolved', 'false_positive') DEFAULT 'active',
    AhResponseTime DECIMAL(10,3) COMMENT 'Time to acknowledge/resolve in seconds',
    AhCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    AhResolvedAt TIMESTAMP NULL,
    
    PRIMARY KEY (AhKey),
    
    FOREIGN KEY (AhRuleID) REFERENCES AlertRules(ArKey) ON DELETE CASCADE,
    FOREIGN KEY (AhPoKey) REFERENCES Pools(PoKey) ON DELETE SET NULL,
    
    INDEX idx_alert_history_rule_created (AhRuleID, AhCreatedAt DESC),
    INDEX idx_alert_history_severity_created (AhSeverity, AhCreatedAt DESC),
    INDEX idx_alert_history_status (AhStatus, AhCreatedAt DESC)
    
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;

-- ============================================================================
-- API RATE LIMITS TABLE
-- ============================================================================
CREATE TABLE ApiRateLimits (
    ArlKey INT UNSIGNED AUTO_INCREMENT,
    ArlApiKey VARCHAR(100) NOT NULL,
    ArlEndpoint VARCHAR(255) NOT NULL,
    ArlRequestCount INT UNSIGNED DEFAULT 0,
    ArlWindowStart TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    ArlWindowSizeMinutes INT UNSIGNED DEFAULT 60,
    ArlMaxRequests INT UNSIGNED DEFAULT 1000,
    ArlIsBlocked BOOLEAN DEFAULT FALSE,
    ArlBlockedUntil TIMESTAMP NULL,
    ArlBlockedReason TEXT,
    ArlSuccessRate DECIMAL(5,2) DEFAULT 100.00,
    ArlAvgResponseTime DECIMAL(10,3),
    ArlCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    ArlUpdatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    PRIMARY KEY (ArlKey),
    UNIQUE KEY uk_api_rate_limit (ArlApiKey, ArlEndpoint),
    INDEX idx_rate_limit_window (ArlWindowStart, ArlApiKey),
    INDEX idx_rate_limit_blocked (ArlIsBlocked, ArlBlockedUntil),
    INDEX idx_rate_limit_performance (ArlSuccessRate DESC, ArlAvgResponseTime ASC)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================================================
-- CHAIN CONFIG TABLE
-- ============================================================================
CREATE TABLE ChainConfig (
    CcKey INT UNSIGNED AUTO_INCREMENT,
    CcChainId INT UNSIGNED NOT NULL UNIQUE,
    CcChainName VARCHAR(50) NOT NULL,
    CcRpcUrl VARCHAR(255) NOT NULL,
    CcBackupRpcUrls JSON,
    CcBlockExplorerUrl VARCHAR(255),
    CcNativeCurrency VARCHAR(10),
    CcDexScreenerSlug VARCHAR(20),
    CcIsActive BOOLEAN DEFAULT TRUE,
    CcGasLimit INT UNSIGNED DEFAULT 500000,
    CcGasPriceGwei INT UNSIGNED DEFAULT 20,
    CcConfirmationBlocks INT UNSIGNED DEFAULT 12,
    CcMaxAddressLength INT UNSIGNED DEFAULT 42,
    CcAddressFormat VARCHAR(50) DEFAULT '^0x[a-fA-F0-9]{40}$',
    CcCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    CcUpdatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    
    PRIMARY KEY (CcKey),
    INDEX idx_chain_config_active (CcIsActive),
    INDEX idx_chain_config_slug (CcDexScreenerSlug)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================================================
-- ERROR LOG TABLE
-- ============================================================================
CREATE TABLE ErrorLog (
    ElKey BIGINT UNSIGNED AUTO_INCREMENT,
    ElErrorId VARCHAR(100) UNIQUE COMMENT 'Unique error identifier for tracking',
    ElErrorType ENUM('api_error', 'database_error', 'scraping_error', 'validation_error', 'system_error', 'address_error', 'rate_limit_error', 'dex_integration_error', 'lcw_sync_error') NOT NULL,
    ElSeverity ENUM('low', 'medium', 'high', 'critical') DEFAULT 'medium',
    ElSource VARCHAR(100) NOT NULL COMMENT 'Module/function that generated the error',
    ElMessage TEXT NOT NULL,
    ElStackTrace TEXT,
    ElErrorData JSON,
    ElContext JSON COMMENT 'Additional context about the error',
    ElOccurrenceCount INT UNSIGNED DEFAULT 1,
    ElFirstOccurredAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    ElLastOccurredAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    ElIsResolved BOOLEAN DEFAULT FALSE,
    ElResolvedAt TIMESTAMP NULL,
    ElResolvedBy VARCHAR(100),
    ElResolutionNotes TEXT,
    ElAutoResolved BOOLEAN DEFAULT FALSE,
    
    PRIMARY KEY (ElKey),
    INDEX idx_error_log_type_severity (ElErrorType, ElSeverity),
    INDEX idx_error_log_source (ElSource),
    INDEX idx_error_log_resolved (ElIsResolved, ElLastOccurredAt DESC),
    INDEX idx_error_log_cleanup (ElLastOccurredAt, ElIsResolved),
    INDEX idx_error_log_id (ElErrorId),
    INDEX idx_error_log_occurrence (ElOccurrenceCount DESC)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================================================
-- PERFORMANCE METRICS TABLE
-- ============================================================================
CREATE TABLE PerformanceMetrics (
    PmKey BIGINT UNSIGNED AUTO_INCREMENT,
    PmOperation VARCHAR(100) NOT NULL,
    PmExecutionTimeMs INT UNSIGNED NOT NULL,
    PmMemoryUsageMb DECIMAL(8,2),
    PmCpuUsagePercent DECIMAL(5,2),
    PmRowsProcessed INT UNSIGNED,
    PmCacheHitRate DECIMAL(5,2),
    PmDatabaseConnections INT UNSIGNED,
    PmApiRequestsCount INT UNSIGNED,
    PmErrorCount INT UNSIGNED DEFAULT 0,
    PmSuccessRate DECIMAL(5,2) DEFAULT 100.00,
    PmAdditionalData JSON,
    PmTimestamp TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    
    PRIMARY KEY (PmKey),
    INDEX idx_perf_metrics_operation (PmOperation, PmTimestamp DESC),
    INDEX idx_perf_metrics_cleanup (PmTimestamp),
    INDEX idx_perf_metrics_performance (PmExecutionTimeMs DESC, PmSuccessRate ASC),
    INDEX idx_perf_metrics_cache (PmCacheHitRate DESC)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================================================
-- Runner Metrics (aka PLATFORM METRICS) TABLE 
-- ============================================================================
CREATE TABLE RunnerMetrics (
    RmKey BIGINT UNSIGNED AUTO_INCREMENT,
    RmDate DATE NOT NULL UNIQUE,
    RmTotalPools INT UNSIGNED DEFAULT 0,
    RmActivePools INT UNSIGNED DEFAULT 0,
    RmTotalTokens INT UNSIGNED DEFAULT 0,
    RmTotalTvl DECIMAL(20,2) DEFAULT 0,
    RmTotalVolume24h DECIMAL(20,2) DEFAULT 0,
    RmTotalFees24h DECIMAL(20,2) DEFAULT 0,
    RmTotalTransactions24h INT UNSIGNED DEFAULT 0,
    RmAvgApr DECIMAL(8,4) DEFAULT 0,
    RmMedianApr DECIMAL(8,4) DEFAULT 0,
    RmUniqueUsers24h INT UNSIGNED DEFAULT 0,
    RmNewPools24h INT UNSIGNED DEFAULT 0,
    RmAddressCleaningCount INT UNSIGNED DEFAULT 0,
    RmErrorsResolved INT UNSIGNED DEFAULT 0,
    RmSystemUptime DECIMAL(5,2) DEFAULT 100.00,
    RmLcwSyncedTokens INT UNSIGNED DEFAULT 0,
    RmLcwSyncSuccess DECIMAL(5,2) DEFAULT 100.00,
    RmTopPoolsByTvl JSON,
    RmTopPoolsByVolume JSON,
    RmTopPoolsByApr JSON,
    RmCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    
    PRIMARY KEY (RmKey),
    
    INDEX idx_platform_metrics_date (RmDate DESC),
    INDEX idx_platform_metrics_tvl (RmTotalTvl DESC)

    
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC;

-- ============================================================================
-- SYSTEM CONFIG TABLE WITH LIVE COIN WATCH SETTINGS
-- ============================================================================
CREATE TABLE SystemConfig (
    ScKey INT UNSIGNED AUTO_INCREMENT,
    ScConfigKey VARCHAR(200) NOT NULL UNIQUE,
    ScConfigValue TEXT NOT NULL,
    ScConfigType ENUM('string', 'number', 'boolean', 'json') DEFAULT 'string',
    ScDescription TEXT,
    ScIsSecret BOOLEAN DEFAULT FALSE,
    ScEnvironment VARCHAR(20) DEFAULT 'production',
    ScValidationRule VARCHAR(255),
    ScLastModifiedBy VARCHAR(100),
    ScCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    ScUpdatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    
    PRIMARY KEY (ScKey),
    
    INDEX idx_system_config_key (ScConfigKey),
    INDEX idx_system_config_env (ScEnvironment),
    INDEX idx_system_config_type (ScConfigType)
    
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci ROW_FORMAT=DYNAMIC
  COMMENT='System configuration settings with type validation and environment support';

-- =====================================================================================
-- PROCESSING PERFORMANCE LOG TABLE
-- =====================================================================================
CREATE TABLE ProcessingPerformanceLog (
  PplKey BIGINT UNSIGNED  AUTO_INCREMENT,
  PplRunnerName VARCHAR(64) NOT NULL,
  PplPhase VARCHAR(64),
  PplItemsTotal INT,
  PplMetric VARCHAR(100) , 
  PplValue DECIMAL(36,18), 
  PplUnit VARCHAR(100) ,
  PplWorkerId VARCHAR(20), 
  PplItemsSucceeded INT,
  PplItemsFailed INT,
  PplDurationMs INT,
  PplStartedAt DATETIME,
  PplEndedAt DATETIME,
  PplSuccess TINYINT,
  PplModule VARCHAR(100) COMMENT 'Module inserting the log',
  PplOperation VARCHAR(100) COMMENT 'reason for the log',
  PplRunId VARCHAR(100) COMMENT 'Process ID',
  PplStep VARCHAR(100),
  PplStatus VARCHAR(100),
  PplNotes VARCHAR(2000),
  PplEntity VARCHAR(100),
  PplEntityKey BIGINT UNSIGNED COMMENT 'Number of logs found in range',
  PplAddress VARCHAR(42) COMMENT 'Wallet address',
  PplBlockStart BIGINT UNSIGNED COMMENT 'Starting block number',
  PplBlockEnd BIGINT UNSIGNED COMMENT 'Ending block number',
  PplLogsFound INT UNSIGNED COMMENT 'Number of logs found in range',
  PplProcessingTimeMs INT UNSIGNED COMMENT 'Processing time in milliseconds',
  PplApiResponseTimeMs INT UNSIGNED COMMENT 'API response time in milliseconds',
  PplProcessingRate DECIMAL(15,4) COMMENT 'Processing rate for this chunk',
  PplTimestamp TIMESTAMP DEFAULT CURRENT_TIMESTAMP COMMENT 'When this chunk was processed',  
  PplExtraJson JSON,
  PplCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  PplUpdatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

  PRIMARY KEY (PplKey)
)COMMENT='Processing performance log for detailed analytics - v4.0.0';

-- =====================================================================================
-- PROCESSING STATISTICS TABLE
-- =====================================================================================
CREATE TABLE ProcessingStatistics (
  PsKey BIGINT UNSIGNED AUTO_INCREMENT COMMENT 'Auto-increment statistics ID',
  PsRunnerName VARCHAR(64) NOT NULL,
  PsStatDate DATE,
  PsHour TINYINT UNSIGNED COMMENT 'Hour of day (0-23) for hourly stats',
  PsItemsTotal INT DEFAULT 0,
  PsItemsSucceeded INT DEFAULT 0,
  PsItemsFailed INT DEFAULT 0,
  PsAvgDurationMs INT DEFAULT 0,
  PsAvgProcessingRate DECIMAL(20,4),
  PsMaxProcessingRate DECIMAL(20,4),
  PsApiCallsPerSecond DECIMAL(20,4),
  PsLogsPerSecond DECIMAL(20,4),
  PsUniqueAddressesProcessed INT DEFAULT 0,
  PsMemoryUsageMB DECIMAL(20,4),
  PsCpuUsagePercent DECIMAL(20,4),
  PsDate DATE NULL COMMENT 'Statistics date',
  PsWalletsProcessed INT UNSIGNED DEFAULT 0 COMMENT 'Number of wallets processed',
  PsLogsProcessed BIGINT UNSIGNED DEFAULT 0 COMMENT 'Number of logs processed',
  PsTransactionsProcessed BIGINT UNSIGNED DEFAULT 0 COMMENT 'Number of transactions processed',
  PsBlocksProcessed BIGINT UNSIGNED DEFAULT 0 COMMENT 'Number of blocks processed',
  PsProcessingTime DECIMAL(10,2) COMMENT 'Total processing time in seconds',
  PsApiCalls BIGINT UNSIGNED DEFAULT 0 COMMENT 'Total API calls made',
  PsErrors INT UNSIGNED DEFAULT 0 COMMENT 'Number of errors encountered',
  PsUpdatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PsCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,  
  PRIMARY KEY (PsKey),
  UNIQUE KEY uk_runner_date_hour (PsRunnerName, PsStatDate, PsHour),
 INDEX idx_runner (PsRunnerName)
) COMMENT='Enhanced daily/hourly processing statistics table - v4.0.0';


-- =====================================================================================
-- PROCESSING Checkpoint TABLE
-- =====================================================================================
CREATE TABLE ProcessingCheckpoints (
    PcKey BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    PcComponent VARCHAR(50) NOT NULL COMMENT 'Component name (wallet_extraction, etc.)',
    PcLastProcessedId BIGINT UNSIGNED NOT NULL COMMENT 'Last processed record ID',
    PcLastProcessedTimestamp TIMESTAMP NULL COMMENT 'Timestamp of last processed record',
    PcTotalProcessed BIGINT UNSIGNED DEFAULT 0 COMMENT 'Total records processed',
    PcValidWalletsFound BIGINT UNSIGNED DEFAULT 0 COMMENT 'Valid wallets found so far',
    PcCheckpointData JSON DEFAULT NULL COMMENT 'Additional checkpoint metadata',
    PcCreatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    PcUpdatedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    UNIQUE KEY uk_pc_component (PcComponent),
    INDEX idx_pc_last_processed_id (PcLastProcessedId),
    INDEX idx_pc_last_processed_timestamp (PcLastProcessedTimestamp),
    INDEX idx_pc_total_processed (PcTotalProcessed),
    INDEX idx_pc_updated (PcUpdatedAt)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
COMMENT='Processing checkpoint tracking for resumable operations';

-- =====================================================================================
-- System Log TABLE
-- =====================================================================================
CREATE TABLE SystemLogs (
  SlKey         BIGINT AUTO_INCREMENT PRIMARY KEY,
  SlLevel       VARCHAR(16) NOT NULL,          -- INFO/WARN/ERROR/DEBUG
  SlLogger      VARCHAR(128) NOT NULL,
  SlMessage     TEXT NOT NULL,
  SlCreatedAt   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  SlExtra       JSON NULL,

  INDEX sl_level_ts (SlLevel, SlCreatedAt)
) ENGINE=InnoDB;

-- =====================================================================================
-- Processing ProgressTABLE
-- =====================================================================================
CREATE TABLE ProcessingProgress (
    PpId INT PRIMARY KEY DEFAULT 1,
    PpTotalRows INT UNSIGNED NOT NULL DEFAULT 0,
    PpProcessedRows INT UNSIGNED NOT NULL DEFAULT 0,
    PpPendingRows INT UNSIGNED NOT NULL DEFAULT 0,
    PpErrorRows INT UNSIGNED NOT NULL DEFAULT 0,
    PpInProgressRows INT UNSIGNED NOT NULL DEFAULT 0,
    PpLastRefreshAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    
    CHECK (PpId = 1)
) ENGINE=InnoDB;

