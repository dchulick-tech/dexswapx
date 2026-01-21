#!/usr/bin/env python3
"""
GetLog ABI Runner Implementation - Core Logic
============================================

Extracted from monolithic runner file for clean architecture.
Contains main business logic separated from entry point.

Author: DexSwapX Team
Version: 1.0.0
"""

import asyncio
import logging
import time
import uuid
from argparse import Namespace
from typing import Any, Dict, List, Optional

from dexswapx.core.integration import get_config_manager
from dexswapx.core.logging_manager import LoggingManager
from dexswapx.database.factory import get_database_manager, get_getlog_abi_runner_crud
from dexswapx.processors.getlog_abi_processor import GetLogAbiProcessor
from dexswapx.services.getlog_abi_service import GetLogAbiService
from dexswapx.utils.helpers import PerformanceMonitor, Timer

try:
    from dexswapx.monitoring.health_monitor import HealthMonitor

    HEALTH_MONITOR_AVAILABLE = True
except ImportError:
    HEALTH_MONITOR_AVAILABLE = False


async def run_getlog_abi_runner(args: Namespace) -> int:
    """
    Main implementation - orchestrates workflow.

    Args:
        args: Parsed arguments

    Returns:
        Exit code
    """
    log_level = getattr(logging, args.log_level.upper(), logging.INFO)
    logger = LoggingManager.configure(name="getlog_abi_runner", level=log_level)

    logger.info("=" * 60)
    logger.info("GetLog ABI Runner Starting")
    logger.info("=" * 60)

    # Special modes
    if args.health_check:
        return await _run_health_check(logger)

    if args.diagnose:
        return await _run_diagnostics(args, logger)

    if args.abi_only:
        return await _run_abi_only(args, logger)

    # Main processing
    return await _run_main_processing(args, logger)


async def _run_health_check(logger: logging.Logger) -> int:
    """Run health check."""
    logger.info("Running health check...")
    try:
        cfg = get_config_manager()
        db = get_database_manager(runner_name="getlog_abi_runner")
        logger.info("✅ Configuration: OK")
        logger.info("✅ Database: OK")
        return 0
    except Exception as e:
        logger.error(f"❌ Health check failed: {e}")
        return 1


async def _run_diagnostics(args: Namespace, logger: logging.Logger) -> int:
    """Run diagnostics."""
    logger.info("Running diagnostics...")
    success = True

    try:
        cfg = get_config_manager()
        logger.info("✅ Configuration loaded")
    except Exception as e:
        logger.error(f"❌ Configuration failed: {e}")
        success = False

    try:
        db = get_database_manager(runner_name="getlog_abi_runner")
        logger.info("✅ Database connected")
    except Exception as e:
        logger.error(f"❌ Database failed: {e}")
        success = False

    return 0 if success else 1


async def _run_abi_only(args: Namespace, logger: logging.Logger) -> int:
    """Fetch ABIs only."""
    logger.info("ABI-only mode...")
    try:
        cfg = get_config_manager()
        svc = GetLogAbiService(config=cfg)
        svc.crud = get_getlog_abi_runner_crud(runner_name="getlog_abi_runner")

        if hasattr(svc, "_prefetch_wps_abis_etherscan"):
            await svc._prefetch_wps_abis_etherscan()
            logger.info("✅ ABI prefetch complete")
            return 0
        else:
            logger.error("❌ ABI prefetch not available")
            return 2
    except Exception as e:
        logger.error(f"❌ ABI prefetch failed: {e}")
        return 2


async def _run_main_processing(args: Namespace, logger: logging.Logger) -> int:
    """Run main processing."""
    try:
        cfg = get_config_manager()
        db = get_database_manager(runner_name="getlog_abi_runner")
        perf = PerformanceMonitor()
    except Exception as e:
        logger.error(f"Failed to initialize: {e}")
        return 1

    session_id = f"getlog_{uuid.uuid4().hex[:8]}_{int(time.time())}"

    logger.info(f"Session: {session_id}")
    logger.info(f"Provider: {args.provider}")
    logger.info(f"Mode: {'Once' if args.once else 'Continuous'}")

    if args.dry_run:
        logger.info("DRY RUN MODE")
        return 0

    # Initialize processors
    providers = ["NN", "AY"] if args.provider == "BOTH" else [args.provider]
    processors = {}

    for provider in providers:
        try:
            proc_session = f"{session_id}_{provider}" if args.provider == "BOTH" else session_id
            processor = GetLogAbiProcessor(
                provider=provider, session_id=proc_session, shared_db_manager=db, config=cfg
            )
            if args.skip_abi:
                processor.skip_abi_processing = True
            processors[provider] = processor
            logger.info(f"✅ {provider} processor initialized")
        except Exception as e:
            logger.error(f"❌ {provider} failed: {e}")
            return 1

    # Process
    total = 0
    try:
        if args.addresses:
            for provider, proc in processors.items():
                result = await proc.process_addresses_batch(
                    addresses=args.addresses,
                    from_block=args.from_block or 47371150,
                    to_block=args.to_block or 47371150,
                )
                total += result.get("logs_inserted", 0)
        else:
            for provider, proc in processors.items():
                result = await proc.run_processing_cycle(limit=args.limit)
                total += result.get("total_logs_inserted", 0)

        logger.info(f"Total logs: {total}")
    except Exception as e:
        logger.error(f"Processing failed: {e}")
        return 1
    finally:
        for proc in processors.values():
            if hasattr(proc, "cleanup"):
                proc.cleanup()

    logger.info("=" * 60)
    logger.info("GetLog ABI Runner Complete")
    logger.info("=" * 60)

    return 0


__all__ = ["run_getlog_abi_runner"]
