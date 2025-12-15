#!/usr/bin/env python3
"""
GetLog ABI Runner - Top-level Bootstrap Module
==============================================

This is the top-level runners/getlog_abi_runner.py file that the bootstrap system 
expects. It needs to be placed in the project root under runners/ directory.

Usage:
    python runners/getlog_abi_runner.py --diagnose
    python runners/getlog_abi_runner.py --provider BOTH --skip-abi --once
"""

import inspect
import argparse
import asyncio
import logging
import sys
import os
import uuid
import time
import signal
from datetime import datetime, timezone
from typing import Dict, Any, List, Optional
from pathlib import Path
from dexswapx.core.logging_manager import LoggingManager
from dexswapx.core.integration import get_config_manager
from dexswapx.database.factory import get_database_manager, get_getlog_abi_runner_crud

def _ensure_src_on_syspath():
    """Make this script runnable from anywhere by auto-adding <repo>/src to sys.path."""
    if "dexswapx" in sys.modules:
        return
    here = Path(__file__).resolve()
    # 1) If we're inside <repo>/src/... add that src
    for p in [here.parent, *here.parents]:
        if (p.name == "src") and (p / "dexswapx").exists():
            sys.path.insert(0, str(p))
            return
    # 2) Walk up to find a top-level 'src' next to repo root
    for p in [here.parent, *here.parents]:
        src = p / "src"
        if src.exists() and (src / "dexswapx").exists():
            sys.path.insert(0, str(src))
            return

_ensure_src_on_syspath()

IMPORTS_OK = False
HEALTH_MONITOR_AVAILABLE = False

try:
    from dexswapx.core.logging_manager import LoggingManager
    from dexswapx.database.factory import get_database_manager
    from dexswapx.utils.cli_helpers import create_config_helpers
    from dexswapx.utils.helpers import Timer, PerformanceMonitor
    from dexswapx.database.config import get_config_manager

    from dexswapx.processors.getlog_abi_processor import GetLogAbiProcessor
    from dexswapx.services.getlog_abi_service import GetLogAbiService
    from dexswapx.database.mysql.runners.getlog_abi_runner_crud import GetLogAbiRunnerCrud

    IMPORTS_OK = True
except ImportError as e:
    print(f"Import error: {e}")
    IMPORTS_OK = False
    
try:
    from dexswapx.monitoring.health_monitor import HealthMonitor
    HEALTH_MONITOR_AVAILABLE = True
except ImportError as e:
    HEALTH_MONITOR_AVAILABLE = False
    print(f"Import HEALTH_MONITOR_AVAILABLE error: {e}")


def build_arg_parser() -> argparse.ArgumentParser:
    """Build argument parser for GetLog ABI Runner."""
    parser = argparse.ArgumentParser(description="DexSwapX GetLog ABI Runner")
    
    # Execution mode
    parser.add_argument("--once", action="store_true", 
                       help="Run one processing cycle and exit")
    parser.add_argument("--dry-run", action="store_true",
                       help="Show what would be processed without making changes")
    
    # Provider and processing options
    parser.add_argument("--provider", choices=["NN", "AY", "BOTH"], default="NN",
                       help="Provider to use (NN=NOWNodes, AY=Alchemy, BOTH=parallel)")
    parser.add_argument("--addresses", nargs="+",
                       help="Specific addresses to process (optional)")
    parser.add_argument("--from-block", type=int,
                       help="Starting block number")
    parser.add_argument("--to-block", type=int,
                       help="Ending block number")
    parser.add_argument("--skip-abi", action="store_true",
                       help="Skip ABI processing to speed up startup")
    parser.add_argument("--abi-only", action="store_true",
                       help="Fetch only contract ABIs from Etherscan and exit")    
    # Processing limits
    parser.add_argument("--limit", type=int, default=0,
                       help="Maximum addresses to process (0=unlimited)")
    parser.add_argument("--batch-size", type=int,
                       help="Address batch size (override config)")
    
    # Diagnostics and health
    parser.add_argument("--health-check", action="store_true",
                       help="Run health check and exit")
    parser.add_argument("--diagnose", action="store_true",
                       help="Run diagnostic tests and exit")
    
    # Logging and output
    parser.add_argument("--log-level", choices=["DEBUG", "INFO", "WARNING", "ERROR"], 
                       default="INFO", help="Logging level")
    parser.add_argument("--log-to-db", action="store_true",
                       help="Also write logs to database")
    parser.add_argument("--quiet", action="store_true",
                       help="Minimal output")
    
    return parser


def _build_cfg_db():
    """
    Lightweight factory the tests monkeypatch.
    Returns (config_manager, database_manager).
    """
    try:
        # Preferred unified integration points
        from dexswapx.core.integration import get_config_manager
        from dexswapx.database.factory import get_database_manager
        cfg = get_config_manager()
        db = get_database_manager(runner="getlog_abi_runner")
        return (cfg, db)
    except Exception:
        # Very defensive fallback if modules moved
        try:
            from dexswapx.core.integration import get_config_manager
            cfg = get_config_manager()
        except Exception:
            cfg = None
        try:
            from dexswapx.database.factory import get_database_manager
            db = get_database_manager(runner="getlog_abi_runner")
        except Exception:
            db = None
        return (cfg, db)


async def run_health_check(runner_name: str = "getlog_abi_runner") -> bool:
    """Run system health check."""
    if not HEALTH_MONITOR_AVAILABLE:
        print("Health monitor not available - running basic checks...")
        
        # Basic health checks
        try:
            # Test config
            config_manager = get_config_manager()
            print("Configuration manager: OK")
            
            # Test database
            db_manager = get_database_manager(runner_name='getlog_abi_runner')
            print("Database manager: OK")
            
            # Test key config values
            nn_url = config_manager.get('nn_api_base_url', 'NOT_SET')
            nn_key = config_manager.get('nn_api_key', 'NOT_SET')
            
            print(f"NOWNodes URL: {nn_url if nn_url != 'NOT_SET' else 'NOT SET'}")
            print(f"NOWNodes API Key: {'***SET***' if nn_key != 'NOT_SET' else 'NOT SET'}")
            
            return True
            
        except Exception as e:
            print(f"Basic health check failed: {e}")
            return False
    
    try:
        health_monitor = HealthMonitor(runner_name)
        health_status = await health_monitor.check_system_health()
        health_data = health_monitor.get_detailed_health()
        
        overall_status = health_data.get("overall_status", "UNKNOWN")
        status_emoji = {
            "HEALTHY": "OK",
            "WARNING": "WARN", 
            "CRITICAL": "CRIT",
            "UNKNOWN": "UNK"
        }.get(overall_status, "UNK")
        
        print(f"{status_emoji} Overall Health: {overall_status}")
        
        if health_data.get("components"):
            for name, comp in health_data["components"].items():
                comp_status = comp.get("status", "UNKNOWN")
                comp_emoji = {
                    "HEALTHY": "OK", "WARNING": "WARN", 
                    "CRITICAL": "CRIT", "UNKNOWN": "UNK"
                }.get(comp_status, "UNK")
                
                print(f"  {comp_emoji} {name.replace('_', ' ').title()}: {comp_status}")
                if comp.get("error_message"):
                    print(f"      {comp['error_message']}")
        
        return overall_status in ["HEALTHY", "WARNING"]
        
    except Exception as e:
        print(f"Health check failed: {e}")
        return False


async def run_diagnostics(args: argparse.Namespace) -> bool:
    """Run comprehensive diagnostics."""
    print("GetLog ABI Runner Diagnostics")
    print("=" * 50)
    
    success = True
    
    # Check imports first
    if not IMPORTS_OK:
        print("Import test failed - cannot proceed with diagnostics")
        return False
    
    print("Import test passed")
    
    # Test 1: Configuration
    try:
        print("\nTesting Configuration...")
        config_manager = get_config_manager()
        
        # Test key config values
        test_keys = [
            'ga_provider_weight_nn', 'ga_provider_weight_ay',
            'ga_insert_chunk_size', 'ga_response_timeout_sec',
            'nn_api_base_url', 'nn_api_key'
        ]
        
        for key in test_keys:
            try:
                value = config_manager.get(key, 'NOT_SET')
                status = "OK" if value != 'NOT_SET' else "MISSING"
                display_value = value if 'api_key' not in key.lower() else f"{str(value)[:10]}..."
                print(f"   {status} {key}: {display_value}")
            except Exception as e:
                print(f"   ERROR {key}: {e}")
        
        print("   Configuration test completed")
        
    except Exception as e:
        print(f"   Configuration test failed: {e}")
        success = False
    
    # Test 2: Database Connection
    try:
        print("\nTesting Database...")
        db_manager = get_database_manager(runner_name='getlog_abi_runner')
        crud = GetLogAbiRunnerCrud(db_manager.executor)
        
        # Test connection
        conn_info = db_manager.get_connection_info()
        print(f"   Database connection: {conn_info}")
        
        # Test table existence
        tables = ['GetTxLogs', 'GetLogSessions', 'GetLogWorkers', 'ContractABIs']
        for table in tables:
            try:
                result = crud.executor.execute_query(f"SHOW TABLES LIKE '{table}'")
                exists = bool(result and result.rows)
                status = "EXISTS" if exists else "MISSING"
                print(f"   {status} Table {table}")
                if not exists:
                    success = False
            except Exception as e:
                print(f"   ERROR Table {table} check failed: {e}")
                success = False
        
        if success:
            print("   Database test passed")
        
    except Exception as e:
        print(f"   Database test failed: {e}")
        success = False
    
    # Test 3: API Connectivity (if not dry run)
    if not args.dry_run and success:
        try:
            print(f"\nTesting {args.provider} API...")
            config_manager = get_config_manager()
            service = GetLogAbiService(config_manager)
            
            # Test with a simple address and recent blocks
            test_addresses = args.addresses or ["0xf5d31549b9a1e5b8228f49542684ee97b707840e"]
            from_block = args.from_block or 47371150
            to_block = args.to_block or from_block
            
            logs = await service.fetch_logs_streaming(
                provider=args.provider,
                addresses=test_addresses[:1],  # Test with just one address
                from_block=from_block,
                to_block=to_block
            )
            
            print(f"   API test passed: {len(logs)} logs fetched")
            
            # Test data conversion
            if logs:
                session_id_bytes = "test_session".encode('utf-8')
                converted = service.convert_log_to_db_tuple_optimized(logs[0], session_id_bytes)
                
                if converted:
                    print(f"   Data conversion test passed")
                    print(f"      Block: {converted[0]}")
                    print(f"      Address: {len(converted[1])} bytes")
                    print(f"      TxHash: {converted[8]}")
                else:
                    print(f"   Data conversion test failed")
                    success = False
            
        except Exception as e:
            print(f"   API test failed: {e}")
            success = False
    else:
        print(f"\nSkipping API test ({'dry-run mode' if args.dry_run else 'previous tests failed'})")
    
    # Summary
    print("\n" + "=" * 50)
    if success:
        print("All diagnostics passed!")
        print(f"You can now run: python runners/getlog_abi_runner.py --once --provider {args.provider}")
    else:
        print("Some diagnostics failed - see details above")
        print("Fix the failing tests before running the actual processing")
    
    return success


async def amain(args: argparse.Namespace) -> int:
    """Main async function."""
    
    # Check imports first
    if not IMPORTS_OK:
        print("Cannot start runner due to import failures")
        print("Make sure you're running from the correct directory with src/ available")
        return 1
    
    cfg = get_config_manager()
    db  = get_database_manager(runner_name="getlog_abi_runner")
    
    log_level = getattr(logging, (args.log_level or "INFO").upper(), logging.INFO)
    logger = LoggingManager.configure(name="getlog_abi_runner", level=log_level)
    
    # Handle special modes first
    if args.health_check:
        success = await run_health_check("getlog_abi_runner")
        return 0 if success else 1
    
    if args.diagnose:
        success = await run_diagnostics(args)
        return 0 if success else 1
    
    # Initialize components
    try:
        config_manager = get_config_manager()
        db_manager = get_database_manager(runner_name='getlog_abi_runner')
        perf = PerformanceMonitor()
        
    except Exception as e:
        logger.error(f"Failed to initialize components: {e}")
        return 1
    
    # Generate session ID
    session_id = f"getlog_session_{uuid.uuid4().hex[:8]}_{int(time.time())}"
    
    # Create enhanced logger with DB support
    enhanced_logger = LoggingManager.get_logger(
        "getlog_abi_runner",
        db=db_manager,
        component="runner.getlog_abi",
        run_id=session_id,
        to_db=bool(args.log_to_db)
    )
    
    if not args.quiet:
        enhanced_logger.info(f"Starting GetLog ABI Runner")
        enhanced_logger.info(f"   Session: {session_id}")
        enhanced_logger.info(f"   Provider: {args.provider}")
        enhanced_logger.info(f"   Mode: {'Once' if args.once else 'Continuous'}")
        enhanced_logger.info(f"   Dry run: {args.dry_run}")
        enhanced_logger.info(f"   Skip ABI: {args.skip_abi}")
    
    if args.dry_run:
        enhanced_logger.info("DRY RUN MODE - No actual processing will occur")

    if args.abi_only:
        from dexswapx.services.getlog_abi_service import GetLogAbiService
    
        # Service uses config only
        svc = GetLogAbiService(config=cfg)
    
        # Inject CRUD dependency explicitly (service expects .crud)
        svc.crud = get_getlog_abi_runner_crud(runner_name="getlog_abi_runner")
    
        enhanced_logger.info("Starting ABI prefetch (Etherscan)…")
        fn = getattr(svc, "_prefetch_wps_abis_etherscan", None)
        if not callable(fn):
            enhanced_logger.error("ABI prefetch function _prefetch_wps_abis_etherscan() not found on service.")
            return 2
        r = fn()
        if inspect.isawaitable(r):
            await r
        enhanced_logger.info("ABI prefetch complete. Exiting (--abi-only).")
        return 0
        
    exit_code = 0
    processors = {}
    
    try:
        with perf.measure_operation("getlog_runner_total"):
            with Timer("run"):
                
                # Initialize processors for requested providers
                if args.provider == "BOTH":
                    providers = ["NN", "AY"]
                else:
                    providers = [args.provider]
                    
                for provider in providers:
                    try:
                        # Create provider-specific session ID
                        provider_session_id = f"{session_id}_{provider}" if args.provider == "BOTH" else session_id
                        
                        # Create session in database before processor initialization
                        from dexswapx.database.mysql.runners.getlog_abi_runner_crud import GetLogAbiRunnerCrud
                        crud = GetLogAbiRunnerCrud(db_manager.executor)
                        
                        # Create session record
                        import json
                        provider_args_json = json.dumps({
                            'provider': provider,
                            'once': args.once,
                            'limit': args.limit,
                            'dry_run': args.dry_run,
                            'skip_abi': args.skip_abi,
                            'original_provider_arg': args.provider
                        })
                        
                        session_result = crud.create_session(provider_session_id, 'localhost', provider_args_json)
                        if session_result <= 0:
                            enhanced_logger.error(f'Failed to create session {provider_session_id}')
                            continue
                        
                        enhanced_logger.info(f'Created session {provider_session_id}')
                
                        processor = GetLogAbiProcessor(
                            provider=provider,
                            session_id=provider_session_id,
                            shared_db_manager=db_manager,
                            config=config_manager
                        )
                        
                        # Override ABI processing if commanded
                        if args.skip_abi:
                            processor.skip_abi_processing = True
                            enhanced_logger.info(f"ABI processing disabled for {provider}")
                        
                        processors[provider] = processor
                        
                        if not args.quiet:
                            enhanced_logger.info(f"Initialized processor for {provider}")
                        
                    except Exception as e:
                        enhanced_logger.error(f"Failed to initialize {provider} processor: {e}")
                        exit_code = 1
                        continue
                
                if not processors:
                    enhanced_logger.error("No processors initialized")
                    return 1
                
                if not args.dry_run and processors:
                    # Add debugging information
                    enhanced_logger.info("=== DEBUGGING INFO ===")
                    
                    # Check one processor for WPS status
                    first_processor = next(iter(processors.values()))
                    wps_summary = first_processor.crud.get_wps_status_summary()
                    enhanced_logger.info(f"WPS Status Summary: {wps_summary}")
                    
                    if wps_summary['total_addresses'] == 0:
                        enhanced_logger.warning("No addresses found in WPS - checking Pools table")
                    
                    enhanced_logger.info("=== END DEBUG INFO ===")
                    
                # Main processing logic
                if args.addresses:
                    # Process specific addresses
                    enhanced_logger.info(f"Processing {len(args.addresses)} specified addresses")
                    
                    if args.dry_run:
                        enhanced_logger.info(f"   Would process: {args.addresses}")
                        enhanced_logger.info(f"   Block range: {args.from_block or 'latest-1000'} - {args.to_block or 'latest'}")
                        enhanced_logger.info(f"   Providers: {list(processors.keys())}")
                        return 0
                    
                    # Process the specified addresses
                    total_processed = 0
                    for provider, processor in processors.items():
                        try:
                            result = await processor.process_addresses_batch(
                                addresses=args.addresses,
                                from_block=args.from_block or 47371150,
                                to_block=args.to_block or 47371150
                            )
                            
                            if not args.quiet:
                                enhanced_logger.info(f"{provider} Results:")
                                enhanced_logger.info(f"   Addresses: {result['processed_addresses']}")
                                enhanced_logger.info(f"   Logs fetched: {result['logs_fetched']}")
                                enhanced_logger.info(f"   Logs inserted: {result['logs_inserted']}")
                                enhanced_logger.info(f"   Time: {result['processing_time']:.2f}s")
                                
                                if result['errors'] > 0:
                                    enhanced_logger.warning(f"   Errors: {result['errors']}")
                            
                            total_processed += result['logs_inserted']
                            
                        except Exception as e:
                            enhanced_logger.error(f"{provider} processing failed: {e}")
                            exit_code = 1
                    
                    enhanced_logger.info(f"Total logs processed: {total_processed}")
                    
                    # Show verification SQL
                    if total_processed > 0:
                        enhanced_logger.info(f"Verify results with:")
                        enhanced_logger.info(f"   SELECT COUNT(*) FROM GetTxLogs WHERE GtlSessionId = '{session_id}';")
                        enhanced_logger.info(f"   SELECT * FROM GetTxLogs WHERE GtlSessionId = '{session_id}' LIMIT 5;")
                    
                else:
                    # Process from WPS (WalletProcessingState)
                    enhanced_logger.info("Processing addresses from WalletProcessingState")
                    
                    if args.dry_run:
                        enhanced_logger.info("   Would process addresses from WPS table")
                        enhanced_logger.info(f"   Limit: {args.limit or 'unlimited'}")
                        enhanced_logger.info(f"   Providers: {list(processors.keys())}")
                        return 0
                    
                    # Run processing cycle for each provider
                    total_processed = 0
                    for provider, processor in processors.items():
                        try:
                            result = await processor.run_processing_cycle(limit=args.limit)
                            
                            if not args.quiet:
                                enhanced_logger.info(f"{provider} Cycle Results:")
                                enhanced_logger.info(f"   Addresses processed: {result.get('addresses_processed', 0)}")
                                enhanced_logger.info(f"   Total logs inserted: {result.get('total_logs_inserted', 0)}")
                                enhanced_logger.info(f"   Processing time: {result.get('processing_time', 0):.2f}s")
                                
                                if result.get('errors', 0) > 0:
                                    enhanced_logger.warning(f"   Errors: {result.get('errors', 0)}")
                            
                            total_processed += result.get('total_logs_inserted', 0)
                            
                        except Exception as e:
                            enhanced_logger.error(f"{provider} cycle failed: {e}")
                            exit_code = 1
                    
                    enhanced_logger.info(f"Total logs processed across all providers: {total_processed}")
                
                # Check if running once
                if args.once:
                    enhanced_logger.info("--once flag detected - exiting after one cycle")
                
    except KeyboardInterrupt:
        enhanced_logger.info("Interrupted by user")
        exit_code = 0
        
    except Exception as e:
        enhanced_logger.error(f"Runner failed: {e}")
        exit_code = 1
        
    finally:
        # Cleanup
        for provider, processor in processors.items():
            try:
                if hasattr(processor, 'cleanup'):
                    processor.cleanup()
            except Exception:
                pass
    
    if not args.quiet:
        enhanced_logger.info(f"Performance metrics: {perf.get_performance_metrics()}")
        enhanced_logger.info(f"GetLog ABI Runner completed (exit code: {exit_code})")
    
    return exit_code


def main(argv: Optional[List[str]] = None) -> None:
    """Main entry point."""
    
    # Handle graceful shutdown
    def signal_handler(signum, frame):
        print(f"\nReceived signal {signum}, shutting down gracefully...")
        sys.exit(0)
    
    signal.signal(signal.SIGINT, signal_handler)
    signal.signal(signal.SIGTERM, signal_handler)
    
    # Run the async main
    loop = asyncio.new_event_loop()
    asyncio.set_event_loop(loop)
    
    try:
        parser = build_arg_parser()
        args = parser.parse_args(argv)
        exit_code = loop.run_until_complete(amain(args))
        sys.exit(exit_code)
    finally:
        loop.close()


if __name__ == "__main__":
    main()


# Export functions for the bootstrap system
__all__ = [
    "main",
    "amain", 
    "build_arg_parser",
    "run_health_check",
    "run_diagnostics"
]