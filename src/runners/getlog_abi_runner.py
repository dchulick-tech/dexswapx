#!/usr/bin/env python3
"""
GetLog ABI Runner - Professional Entry Point
===========================================

Clean, maintainable entry point following hexagonal architecture.
Delegates complex logic to implementation module.

Usage:
    python src/runners/getlog_abi_runner.py --once --provider NN
    python src/runners/getlog_abi_runner.py --diagnose
    python src/runners/getlog_abi_runner.py --health-check

Author: DexSwapX Team
Version: 1.0.0
Quality Target: 9.93/10 (Pylint)
"""

import argparse
import asyncio
import signal
import sys
from pathlib import Path
from typing import Any, List, Optional


def _ensure_src_on_syspath() -> None:
    """
    Ensure src directory is on Python path for module imports.

    Makes script runnable from any location by auto-adding src to sys.path.
    """
    if "dexswapx" in sys.modules:
        return

    here = Path(__file__).resolve()

    for parent in [here.parent, *here.parents]:
        if parent.name == "src" and (parent / "dexswapx").exists():
            if str(parent) not in sys.path:
                sys.path.insert(0, str(parent))
            return

    for parent in [here.parent, *here.parents]:
        src_dir = parent / "src"
        if src_dir.exists() and (src_dir / "dexswapx").exists():
            if str(src_dir) not in sys.path:
                sys.path.insert(0, str(src_dir))
            return


_ensure_src_on_syspath()


def build_arg_parser() -> argparse.ArgumentParser:
    """
    Build command line argument parser.

    Returns:
        Configured ArgumentParser instance
    """
    parser = argparse.ArgumentParser(
        description="DexSwapX GetLog ABI Runner",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Examples:
  %(prog)s --once --provider NN --limit 10
  %(prog)s --provider BOTH --limit 100
  %(prog)s --diagnose
  %(prog)s --health-check
        """,
    )

    # Execution modes
    exec_group = parser.add_argument_group("execution modes")
    exec_group.add_argument("--once", action="store_true", help="Run once and exit")
    exec_group.add_argument("--dry-run", action="store_true", help="Show what would be processed")

    # Provider
    parser.add_argument(
        "--provider",
        choices=["NN", "AY", "BOTH"],
        default="NN",
        help="Provider (NN=NOWNodes, AY=Alchemy, BOTH=parallel)",
    )

    # Processing
    parser.add_argument("--addresses", nargs="+", help="Specific addresses to process")
    parser.add_argument("--from-block", type=int, help="Starting block")
    parser.add_argument("--to-block", type=int, help="Ending block")
    parser.add_argument("--limit", type=int, default=0, help="Max addresses (0=unlimited)")
    parser.add_argument("--batch-size", type=int, help="Override batch size")

    # ABI
    parser.add_argument("--skip-abi", action="store_true", help="Skip ABI processing")
    parser.add_argument("--abi-only", action="store_true", help="Fetch ABIs only")

    # Diagnostics
    parser.add_argument("--health-check", action="store_true", help="Run health check")
    parser.add_argument("--diagnose", action="store_true", help="Run diagnostics")

    # Logging
    parser.add_argument(
        "--log-level",
        choices=["DEBUG", "INFO", "WARNING", "ERROR"],
        default="INFO",
        help="Logging level",
    )
    parser.add_argument("--log-to-db", action="store_true", help="Log to database")
    parser.add_argument("--quiet", action="store_true", help="Minimal output")

    return parser


async def amain(args: argparse.Namespace) -> int:
    """
    Async main entry point - delegates to implementation.

    Args:
        args: Parsed command line arguments

    Returns:
        Exit code (0=success, >0=error)
    """
    try:
        from dexswapx.runners.getlog_abi_runner_impl import run_getlog_abi_runner

        return await run_getlog_abi_runner(args)
    except ImportError as e:
        print(f"ERROR: Failed to import implementation: {e}")
        print("Make sure dexswapx package is installed.")
        return 1


def main(argv: Optional[List[str]] = None) -> None:
    """
    Main entry point for command line execution.

    Args:
        argv: Optional command line arguments
    """

    def signal_handler(signum: int, frame: Any) -> None:
        """Handle interrupt signals."""
        print(f"\nReceived signal {signum}, shutting down...")
        sys.exit(0)

    signal.signal(signal.SIGINT, signal_handler)
    signal.signal(signal.SIGTERM, signal_handler)

    parser = build_arg_parser()
    args = parser.parse_args(argv)

    loop = asyncio.new_event_loop()
    asyncio.set_event_loop(loop)

    try:
        exit_code = loop.run_until_complete(amain(args))
        sys.exit(exit_code)
    except KeyboardInterrupt:
        print("\nInterrupted by user")
        sys.exit(130)
    except Exception as e:
        print(f"FATAL ERROR: {e}")
        sys.exit(1)
    finally:
        loop.close()


if __name__ == "__main__":
    main()


__all__ = ["main", "amain", "build_arg_parser"]
