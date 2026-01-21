"""
Pool Runner - DexSwapX Liquidity Pool Data Collection - PHASE 1 with Docstrings

This module implements the pool runner which fetches liquidity pool data
from DexScreener and other sources, processes it, and stores it in the database.

The runner:
- Fetches active tokens from the database
- Retrieves pool data for each token via API
- Processes and validates pool information
- Stores pool data, links, and images
- Tracks execution metrics and progress

Usage:
    python3 pool_runner.py --once --limit 10
    python3 pool_runner.py --log-level DEBUG

Author: DexSwapX Team
Phase: 1 - Comprehensive Docstrings Added
"""

#!/usr/bin/env python3
"""
Enhanced Pool Runner with Full Metrics Logging
"""
import argparse
import asyncio
import importlib
import logging
import sys
import traceback
import uuid
from datetime import datetime, timezone
from typing import List, Optional

# new API stack
from dexswapx.api.wrapper import ApiWrapper
from dexswapx.core.config_validator import ConfigValidator, RunnerType
from dexswapx.core.integration import create_config_with_overrides
from dexswapx.core.logging_manager import LoggingManager
from dexswapx.database.config import ConfigManager
from dexswapx.database.factory import get_database_manager
from dexswapx.processors.processor_utils import MetricsCollector

# processors
from dexswapx.processors.token_processor import TokenProcessor
from dexswapx.services.pool_service import PoolService

# repos/services
from dexswapx.services.token_service import TokenService
from dexswapx.utils.cli_helpers import create_config_helpers
from dexswapx.utils.helpers import PerformanceMonitor, Timer


def build_arg_parser() -> argparse.ArgumentParser:
    """
    Build command-line argument parser for pool runner.

    Creates an argument parser with all CLI options for controlling
    runner behavior including dry-run mode, token limits, offset,
    logging level, execution mode (once or continuous), and database
    logging configuration.

    Returns:
        argparse.ArgumentParser: Configured argument parser with all runner options
    """
    p = argparse.ArgumentParser(description="DexSwapX Pool Runner")
    p.add_argument("--dry-run", action="store_true")
    p.add_argument("--limit", type=int, default=0)
    p.add_argument("--offset", type=int, default=0)
    p.add_argument("--log-level", type=str, default="INFO")
    p.add_argument("--once", action="store_true", help="Run one batch cycle and exit")
    p.add_argument("--log-to-db", action="store_true", help="Also write logs to SystemLog")
    return p


def log_error_to_db(db, component: str, message: str, stack_trace: str = None, logger=None):
    """
    Log error information to ErrorLog database table.

    Inserts error details into the ErrorLog table for persistent error tracking
    and debugging. Generates unique error ID and captures stack trace if available.
    Suppresses exceptions to avoid cascading failures during error logging.

    Args:
        db: Database manager instance for executing queries
        component: Name of component where error occurred (e.g., "pool_runner")
        message: Human-readable error message
        stack_trace: Optional full stack trace as string
        logger: Optional logger for debugging log failures
    """
    try:
        import uuid

        sql = """
            INSERT INTO ErrorLog (ElErrorId, ElErrorType, ElSource, ElSeverity, ElMessage, ElStackTrace)
            VALUES (%s, %s, %s, %s, %s, %s)
        """
        error_id = str(uuid.uuid4())
        db.execute_non_query(
            sql, (error_id, "system_error", component, "high", message, stack_trace)
        )
    except Exception as e:
        if logger:
            logger.debug(f"Could not log error to database: {e}")


def log_performance_metric(
    db,
    run_id: str,
    operation: str,
    duration_ms: int,
    records: int,
    success: int,
    errors: int,
    logger=None,
):
    """
    Log performance metrics to PerformanceMetrics database table.

    Records operation timing, throughput, and success/error counts for
    performance monitoring and analysis. Used to track batch processing
    efficiency and identify bottlenecks.

    Args:
        db: Database manager instance for executing queries
        run_id: Unique identifier for this runner execution
        operation: Name of operation being measured (e.g., "batch_process_tokens")
        duration_ms: Operation duration in milliseconds
        records: Total number of records processed
        success: Number of successful operations
        errors: Number of failed operations
        logger: Optional logger for debugging log failures
    """
    try:
        sql = """
            INSERT INTO PerformanceMetrics (
                PmRunnerName, PmRunId, PmOperationType, PmDurationMs,
                PmRecordsProcessed, PmSuccessCount, PmErrorCount
            ) VALUES ('pool_runner', %s, %s, %s, %s, %s, %s)
        """
        db.execute_non_query(sql, (run_id, operation, duration_ms, records, success, errors))
    except Exception as e:
        if logger:
            logger.debug(f"Could not log performance metric: {e}")


async def amain(args: argparse.Namespace) -> int:
    """
    Async main entry point for pool runner workflow.

    Orchestrates the complete pool data collection workflow:
    1. Configure logging and load system configuration
    2. Validate required configuration keys
    3. Initialize database, API, and service layers
    4. Fetch active tokens from database
    5. Process each token (fetch pools, validate, store)
    6. Track progress and performance metrics
    7. Handle errors and cleanup resources

    The function is designed to run either once (with --once flag) or
    continuously in a loop. Progress is tracked in RunnerProgress table
    and metrics are logged to PerformanceMetrics table.

    Args:
        args: Parsed command-line arguments containing runner configuration

    Returns:
        Exit code: 0 for success, 1 for runtime error, 2 for config error

    Raises:
        RuntimeError: If required configuration keys are missing
    """
    LoggingManager.configure(
        level=getattr(logging, (args.log_level or "INFO").upper(), logging.INFO)
    )
    logger = logging.getLogger("get_pools_runner")

    # --- capability introspection (safe) ---
    try:
        _caps_mod = importlib.import_module("dexswapx.api.capabilities")
        logger.debug("Capability module at runner: %s", getattr(_caps_mod, "__file__", None))
        logger.debug("Capability members at runner: %s", [m.name for m in _caps_mod.Capability])
    except Exception as e:
        logger.debug("Runner cannot introspect Capability: %s", e)
        _caps_mod = None

    # ensure SystemConfig is freshly pulled before reading keys
    from dexswapx.database.config import get_config_manager

    get_config_manager().reload()
    cfg = create_config_with_overrides(cli_args=args, env_prefix="DEXSWAPX_")

    cfg_helpers = create_config_helpers(logger=logger)

    # Hard-stop if core keys are missing
    def _require_cfg(key: str) -> str:
        v = cfg.get_string(key, "").strip()
        if not v:
            raise RuntimeError(f"Missing required config key: {key}")
        return v

    _require_cfg("gb_chain_id")
    _require_cfg("gb_chain_dexid")
    _require_cfg("gb_chain_number")

    cfg = cfg_helpers.create_runner_config(
        args,
        runner_defaults={
            "lcw_enabled": True,
            "gb_chain_id": "sonic",
            "gb_chain_dexid": "swapx",
            "gb_batch_size": 10,
        },
    )
    cycle_started_at = datetime.now(timezone.utc)
    ConfigManager._override_active_runner = "pool_runner"

    db = get_database_manager()
    validator = ConfigValidator(db_manager=db, logger=logger)
    environment = str(cfg_helpers.config.get("ENVIRONMENT") or "production")

    report = validator.validate(environment=environment, runner=RunnerType.POOL)
    logger.info("Configuration validation: %s", report.summary())
    if not report.ok():
        logger.error("Critical configuration issues. Exiting.")
        return 2

    perf = PerformanceMonitor(logger=logger)
    metrics = MetricsCollector()

    # Build the refactored API
    import dexswapx.api.wrapper as _w

    logger.info("ApiWrapper module file: %s", getattr(_w, "__file__", None))
    api = ApiWrapper.from_config(cfg=cfg_helpers.config, logger=logger)
    logger.info("[runner] api wrapper: %s", type(api).__name__)

    disable_waits = (
        cfg.get_bool("pr_disable_rate_limit_waits")
        if hasattr(cfg, "get_bool")
        else bool(cfg.get("pr_disable_rate_limit_waits", False))
    )
    api.disable_rate_limit_waits = disable_waits
    logger.info(
        "⏱ rate-limit waits for pool_runner: %s", "DISABLED" if disable_waits else "ENABLED"
    )

    # Configure output format
    fmt_pairs = cfg.get("pr_pairs_output_format", "DTO")
    fmt_quotes = cfg.get("pr_quotes_output_format", "DTO")
    if hasattr(api, "set_pair_output_format"):
        api.set_pair_output_format(fmt_pairs)
    if hasattr(api, "set_quotes_output_format"):
        api.set_quotes_output_format(fmt_quotes)

    token_repo = TokenService(db=db, config=cfg_helpers.config, logger=logger)
    pool_repo = PoolService(db=db, config=cfg_helpers.config, logger=logger)

    try:
        get_bool = getattr(cfg_helpers.config, "get_bool", None)
        is_dry_run = (
            bool(get_bool("dry_run", False))
            if callable(get_bool)
            else bool(cfg_helpers.config.get("dry_run", False))
        )
    except Exception:
        is_dry_run = False

    if hasattr(token_repo, "set_dry_run"):
        token_repo.set_dry_run(is_dry_run)
    if hasattr(pool_repo, "set_dry_run"):
        pool_repo.set_dry_run(is_dry_run)

    logger.info(
        "Repo dry-run: token_repo=%s pool_repo=%s",
        getattr(token_repo, "_dry_run", False),
        getattr(pool_repo, "_dry_run", False),
    )

    logger.debug(
        "Runner cfg snapshot: gb_chain_id=%r gb_chain_dexid=%r gb_chain_number=%r",
        cfg_helpers.config.get_string("gb_chain_id", "sonic"),
        cfg_helpers.config.get_string("gb_chain_dexid", "swapx"),
        cfg_helpers.config.get_string("gb_chain_number", "146"),
    )
    logger.debug("Dry run mode %s", "enabled" if args.dry_run else "disabled")

    run_id = str(uuid.uuid4())
    logger = LoggingManager.get_logger(
        "get_pools_runner",
        db=db,
        component="runner.get_pools",
        run_id=run_id,
        to_db=bool(
            args.log_to_db or str(cfg_helpers.config.get("LOG_TO_DB") or "").lower() == "true"
        ),
    )

    exit_code = 0
    progress_key = 0
    error_count = 0

    try:
        with perf.measure_operation("pool_runner_total"):
            with Timer("run"):
                chain_num = cfg_helpers.config.get("gb_chain_number", 146)
                active_tokens = token_repo.pr_get_active_tokens(chain_num)

                if args.offset or args.limit:
                    start = max(args.offset or 0, 0)
                    end = (start + args.limit) if (args.limit and args.limit > 0) else None
                    active_tokens = active_tokens[start:end]

                total_tokens = len(active_tokens)
                logger.info("🔍 Tokens to process: %s", total_tokens)

                # Track progress in RunnerProgress table
                try:
                    sql = "INSERT INTO RunnerProgress (RpRunnerName, RpRunId, RpStartedAt, RpStatus, RpTokensTotal) VALUES ('pool_runner', %s, %s, 'running', %s)"
                    db.execute_non_query(sql, (run_id, cycle_started_at, total_tokens))
                    result = db.execute_query("SELECT LAST_INSERT_ID() as id", None)
                    progress_key = int(result.rows[0]["id"])
                    logger.info(f"📊 Created RunnerProgress record: {progress_key}")
                except Exception as e:
                    logger.debug(f"RunnerProgress tracking unavailable: {e}")

                if active_tokens:
                    preview = [
                        {
                            "TkKey": t.get("TkKey"),
                            "TkSymbol": t.get("TkSymbol"),
                            "TkAddress": (
                                (t.get("TkAddress") or "")[:10] + "…"
                                if t.get("TkAddress")
                                else None
                            ),
                        }
                        for t in active_tokens[:5]
                    ]
                    logger.debug("First tokens: %s", preview)

                processor = TokenProcessor(
                    api_manager=api, config=cfg_helpers.config, logger=logger
                )

                # Process tokens and capture results
                process_start = datetime.now(timezone.utc)
                result = await processor.batch_process_tokens(
                    tokens=active_tokens,
                    token_repo=token_repo,
                    pool_repo=pool_repo,
                    metrics=metrics,
                    cfg=cfg_helpers.config,
                    cycle_started_at=cycle_started_at,
                    run_id=run_id,
                    db=db,
                )
                process_duration = (
                    datetime.now(timezone.utc) - process_start
                ).total_seconds() * 1000

                # Extract stats if available
                if result and isinstance(result, dict):
                    error_count = result.get("errors", 0)

                # Log performance metric
                success_count = total_tokens - error_count
                log_performance_metric(
                    db,
                    run_id,
                    "batch_process_tokens",
                    int(process_duration),
                    total_tokens,
                    success_count,
                    error_count,
                    logger,
                )

                logger.info(
                    f"📊 Processed {total_tokens} tokens in {process_duration/1000:.2f}s ({success_count} success, {error_count} errors)"
                )

                if args.once:
                    logger.info("🏁 --once flag detected — exiting after one batch.")

    except Exception as e:
        logger.exception("Runner failed: %s", e)
        error_count += 1
        exit_code = 1

        # Log error to ErrorLog table
        log_error_to_db(db, "pool_runner", str(e), traceback.format_exc(), logger)

    finally:
        # Complete RunnerProgress record
        if progress_key:
            try:
                status = "completed" if exit_code == 0 else "failed"
                sql = """
                    UPDATE RunnerProgress 
                    SET RpStatus = %s, 
                        RpCompletedAt = NOW(),
                        RpTokensProcessed = %s,
                        RpErrorCount = %s
                    WHERE RpKey = %s
                """
                db.execute_non_query(
                    sql,
                    (
                        status,
                        total_tokens if "total_tokens" in locals() else 0,
                        error_count,
                        progress_key,
                    ),
                )
                logger.info(f"✅ RunnerProgress completed: {status}")
            except Exception as e:
                logger.debug(f"Could not update RunnerProgress: {e}")

        # Log total runtime
        total_duration = (datetime.now(timezone.utc) - cycle_started_at).total_seconds() * 1000
        log_performance_metric(
            db,
            run_id,
            "pool_runner_total",
            int(total_duration),
            total_tokens if "total_tokens" in locals() else 0,
            (total_tokens - error_count) if "total_tokens" in locals() else 0,
            error_count,
            logger,
        )

        try:
            await api.close()
        except Exception:
            pass

    logger.info("Performance metrics: %s", perf.get_performance_metrics())
    return exit_code


def main(argv: Optional[List[str]] = None) -> None:
    """
    Synchronous main entry point - sets up async event loop.

    Creates a new asyncio event loop, runs the async amain function,
    and ensures proper cleanup of the event loop on exit. Propagates
    the exit code from amain to the system.

    Args:
        argv: Optional command-line arguments (uses sys.argv if None)
    """
    loop = asyncio.new_event_loop()
    asyncio.set_event_loop(loop)
    try:
        sys.exit(loop.run_until_complete(amain(build_arg_parser().parse_args())))
    finally:
        loop.close()


if __name__ == "__main__":
    import sys

    raise SystemExit(main())
