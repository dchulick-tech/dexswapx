#!/usr/bin/env python3
"""
DexSwapX Pool Runner - Production Grade

Main entry point for discovering and processing liquidity pools from DEX platforms.
Implements comprehensive error handling, type safety, and professional logging.

Author: DexSwapX Team
Version: 1.0.0
"""

import argparse
import asyncio
import logging
import sys
import time
import traceback
import uuid
from typing import Any, Dict, List, Optional

from dexswapx.api.wrapper import ApiWrapper
from dexswapx.database.config import ConfigManager
from dexswapx.processors.pool_processor import PoolProcessor
from dexswapx.processors.token_processor import TokenProcessor


def build_arg_parser() -> argparse.ArgumentParser:
    """
    Build command-line argument parser.

    Returns:
        Configured ArgumentParser instance
    """
    parser = argparse.ArgumentParser(
        description="DexSwapX Pool Runner - Discover and process DEX liquidity pools"
    )
    parser.add_argument("--dry-run", action="store_true", help="Run without database writes")
    parser.add_argument("--limit", type=int, default=0, help="Limit number of pools to process")
    parser.add_argument("--offset", type=int, default=0, help="Offset for pool processing")
    parser.add_argument("--log-level", type=str, default="INFO", help="Logging level")
    parser.add_argument("--once", action="store_true", help="Run one batch cycle and exit")
    parser.add_argument("--log-to-db", action="store_true", help="Write logs to SystemLog table")
    return parser


def log_error_to_db(
    db: Any,
    component: str,
    message: str,
    stack_trace: Optional[str] = None,
    logger: Optional[logging.Logger] = None,
) -> None:
    """
    Log error to ErrorLog table in database.

    Args:
        db: Database manager instance
        component: Component name where error occurred
        message: Error message
        stack_trace: Optional stack trace string
        logger: Optional logger for debug output
    """
    try:
        error_id = str(uuid.uuid4())
        sql = """
            INSERT INTO ErrorLog (ElErrorId, ElErrorType, ElSource, ElSeverity, ElMessage, ElStackTrace)
            VALUES (%s, %s, %s, %s, %s, %s)
        """
        db.execute_non_query(
            sql, (error_id, "system_error", component, "high", message, stack_trace)
        )
    except Exception as db_err:
        if logger:
            logger.debug("Could not log error to database: %s", db_err)


def log_performance_metric(
    db: Any,
    run_id: str,
    operation: str,
    duration_ms: int,
    records: int,
    success: int,
    errors: int,
    logger: Optional[logging.Logger] = None,
) -> None:
    """
    Log performance metric to PerformanceMetrics table.

    Args:
        db: Database manager instance
        run_id: Unique run identifier
        operation: Operation name
        duration_ms: Duration in milliseconds
        records: Number of records processed
        success: Number of successful operations
        errors: Number of errors
        logger: Optional logger for debug output
    """
    try:
        sql = """
            INSERT INTO PerformanceMetrics 
            (PmRunId, PmOperation, PmDurationMs, PmRecordsProcessed, PmSuccessCount, PmErrorCount)
            VALUES (%s, %s, %s, %s, %s, %s)
        """
        db.execute_non_query(sql, (run_id, operation, duration_ms, records, success, errors))
    except Exception as db_err:
        if logger:
            logger.debug("Could not log performance metric: %s", db_err)


def setup_logging(log_level: str) -> logging.Logger:
    """
    Setup logging configuration.

    Args:
        log_level: Logging level (DEBUG, INFO, WARNING, ERROR, CRITICAL)

    Returns:
        Configured logger instance
    """
    logger = logging.getLogger("pool_runner")
    logger.setLevel(getattr(logging, log_level.upper(), logging.INFO))

    handler = logging.StreamHandler()
    formatter = logging.Formatter("%(asctime)s - %(name)s - %(levelname)s - %(message)s")
    handler.setFormatter(formatter)
    logger.addHandler(handler)

    return logger


def setup_database_connection(logger: logging.Logger) -> Any:
    """
    Setup and verify database connection.

    Args:
        logger: Logger instance

    Returns:
        Database manager instance

    Raises:
        ConnectionError: If database connection fails
    """
    try:
        config_mgr = ConfigManager(logger=logger)
        db_mgr = config_mgr.get_database_manager()

        # Verify connection
        db_mgr.executor.execute_query("SELECT 1", ())
        logger.info("✅ Database connection verified")

        return db_mgr
    except Exception as err:
        logger.error("❌ Database connection failed: %s", err)
        raise ConnectionError("Failed to establish database connection") from err


def setup_config_manager(logger: logging.Logger) -> ConfigManager:
    """
    Setup configuration manager.

    Args:
        logger: Logger instance

    Returns:
        ConfigManager instance
    """
    config_mgr = ConfigManager(logger=logger)
    logger.info("✅ Configuration manager initialized")
    return config_mgr


def setup_api_wrapper(config_mgr: ConfigManager, logger: logging.Logger) -> ApiWrapper:
    """
    Setup API wrapper with all providers.

    Args:
        config_mgr: Configuration manager instance
        logger: Logger instance

    Returns:
        ApiWrapper instance
    """
    api_mgr = ApiWrapper(config=config_mgr, logger=logger)
    logger.info("✅ API wrapper initialized")
    return api_mgr


def setup_processor(
    api_mgr: ApiWrapper, config_mgr: ConfigManager, logger: logging.Logger
) -> PoolProcessor:
    """
    Setup pool processor.

    Args:
        api_mgr: API wrapper instance
        config_mgr: Configuration manager instance
        logger: Logger instance

    Returns:
        PoolProcessor instance
    """
    processor = PoolProcessor(api_mgr, config_mgr, logger)
    logger.info("✅ Pool processor initialized")
    return processor


def validate_configuration(config_mgr: ConfigManager, logger: logging.Logger) -> bool:
    """
    Validate required configuration keys exist.

    Args:
        config_mgr: Configuration manager instance
        logger: Logger instance

    Returns:
        True if configuration is valid, False otherwise
    """
    required_keys = [
        "pr_batch_size",
        "pr_max_workers",
        "nn_api_key",
    ]

    missing_keys = []
    for key in required_keys:
        value = config_mgr.get(key)
        if not value:
            missing_keys.append(key)

    if missing_keys:
        logger.error("❌ Missing required configuration keys: %s", missing_keys)
        return False

    logger.info("✅ Configuration validated")
    return True


async def process_pools(
    processor: PoolProcessor,
    db: Any,
    args: argparse.Namespace,
    logger: logging.Logger,
) -> Dict[str, Any]:
    """
    Process liquidity pools.

    Args:
        processor: Pool processor instance
        db: Database manager instance
        args: Command-line arguments
        logger: Logger instance

    Returns:
        Dictionary with processing results
    """
    start_time = time.time()
    run_id = str(uuid.uuid4())

    try:
        # Process pools
        result = await processor.run(
            limit=args.limit,
            offset=args.offset,
            dry_run=args.dry_run,
        )

        # Log metrics
        duration_ms = int((time.time() - start_time) * 1000)
        log_performance_metric(
            db,
            run_id,
            "process_pools",
            duration_ms,
            result.get("processed", 0),
            result.get("success", 0),
            result.get("errors", 0),
            logger,
        )

        logger.info("✅ Pool processing completed: %s", result)
        return result

    except Exception as err:
        logger.error("❌ Pool processing failed: %s", err)
        log_error_to_db(db, "pool_runner", str(err), traceback.format_exc(), logger)
        raise


async def cleanup_resources(
    db: Optional[Any], api: Optional[ApiWrapper], logger: logging.Logger
) -> None:
    """
    Cleanup resources before exit.

    Args:
        db: Database manager instance
        api: API wrapper instance
        logger: Logger instance
    """
    try:
        if api:
            await api.close()
            logger.info("✅ API connections closed")
        if db:
            db.close()
            logger.info("✅ Database connection closed")
    except Exception as err:
        logger.error("⚠️  Cleanup error: %s", err)


async def amain(argv: Optional[List[str]] = None) -> int:
    """
    Main async entry point for pool runner.

    Orchestrates the entire pool discovery and processing workflow:
    1. Setup logging and parse arguments
    2. Initialize database connection
    3. Setup API wrapper and processor
    4. Validate configuration
    5. Process pools
    6. Cleanup resources

    Args:
        argv: Optional command-line arguments (for testing)

    Returns:
        Exit code (0 for success, non-zero for failure)
    """
    # Parse arguments
    parser = build_arg_parser()
    args = parser.parse_args(argv)

    # Setup logging
    logger = setup_logging(args.log_level)
    logger.info("=" * 60)
    logger.info("DexSwapX Pool Runner Starting")
    logger.info("=" * 60)

    db = None
    api_mgr = None

    try:
        # Initialize components
        config_mgr = setup_config_manager(logger)

        # Validate configuration
        if not validate_configuration(config_mgr, logger):
            logger.error("❌ Configuration validation failed")
            return 1

        # Setup database
        db = setup_database_connection(logger)

        # Setup API and processor
        api_mgr = setup_api_wrapper(config_mgr, logger)
        processor = setup_processor(api_mgr, config_mgr, logger)

        # Process pools
        result = await process_pools(processor, db, args, logger)

        logger.info("=" * 60)
        logger.info("Pool Runner Completed Successfully")
        logger.info("Processed: %d pools", result.get("processed", 0))
        logger.info("=" * 60)

        return 0

    except KeyboardInterrupt:
        logger.warning("⚠️  Interrupted by user")
        return 130

    except ConnectionError as conn_err:
        logger.error("❌ Connection error: %s", conn_err)
        return 2

    except ValueError as val_err:
        logger.error("❌ Invalid configuration: %s", val_err)
        return 3

    except Exception as err:
        logger.error("❌ Fatal error: %s", err)
        logger.error(traceback.format_exc())
        if db:
            log_error_to_db(db, "pool_runner", str(err), traceback.format_exc(), logger)
        return 1

    finally:
        await cleanup_resources(db, api_mgr, logger)


def main(argv: Optional[List[str]] = None) -> int:
    """
    Synchronous entry point - wraps async main.

    Args:
        argv: Optional command-line arguments

    Returns:
        Exit code
    """
    try:
        return asyncio.run(amain(argv))
    except KeyboardInterrupt:
        return 130


if __name__ == "__main__":
    sys.exit(main())
