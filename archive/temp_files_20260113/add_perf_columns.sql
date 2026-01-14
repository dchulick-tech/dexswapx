USE DexSwapx;

-- Add new columns for enhanced pool_runner
ALTER TABLE PerformanceMetrics ADD COLUMN PmRunnerName VARCHAR(50) AFTER PmKey;
ALTER TABLE PerformanceMetrics ADD COLUMN PmRunId VARCHAR(100) AFTER PmRunnerName;
ALTER TABLE PerformanceMetrics ADD COLUMN PmOperationType VARCHAR(100) AFTER PmRunId;
ALTER TABLE PerformanceMetrics ADD COLUMN PmDurationMs BIGINT UNSIGNED AFTER PmOperationType;
ALTER TABLE PerformanceMetrics ADD COLUMN PmRecordsProcessed INT UNSIGNED AFTER PmDurationMs;
ALTER TABLE PerformanceMetrics ADD COLUMN PmSuccessCount INT UNSIGNED DEFAULT 0 AFTER PmRecordsProcessed;

-- Add indexes
ALTER TABLE PerformanceMetrics ADD INDEX idx_runner_type (PmRunnerName, PmOperationType);
ALTER TABLE PerformanceMetrics ADD INDEX idx_run_id (PmRunId);

SELECT '✅ PerformanceMetrics updated!' AS Status;
DESCRIBE PerformanceMetrics;
