#!/usr/bin/env python3
"""
harvest_wallet_runner.py — v1.0.0
Author: acg

Runs the minimal “raw-first” wallet harvester:
- Pulls wallet batches from WalletProcessingState
- Scans in block chunks using NOWNodes for logs/tx/receipts and Alchemy for traces/block-receipts (if available)
- Persists Blocks, Receipts, Logs, Transactions, Traces
"""

import argparse
import asyncio
import signal
from typing import Optional, Sequence

from dexswapx.core.logging_manager import LoggingManager
from dexswapx.core.manager import ConfigurationManager, DatabaseManager
from dexswapx.processors.harvest_processor import HarvestProcessor

LOG = LoggingManager.get_logger("harvest_wallet_runner")

_shutdown = asyncio.Event()


def _install_signal_handlers() -> None:
    loop = asyncio.get_event_loop()

    def handle_sig(*_):
        LOG.info("🛑 Shutdown signal received — finishing current cycle then exiting…")
        _shutdown.set()

    for sig in (signal.SIGINT, signal.SIGTERM):
        try:
            loop.add_signal_handler(sig, handle_sig)
        except NotImplementedError:
            signal.signal(sig, lambda *_: handle_sig())  # Windows


def build_arg_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(description="HarvestWallets runner (raw-first)")
    p.add_argument("--once", action="store_true", help="Process a single cycle and exit")
    p.add_argument("--limit-wallets", type=int, default=50, help="Max wallets per cycle")
    p.add_argument("--start-block", type=int, default=None, help="Override scan start block")
    p.add_argument("--end-block", type=int, default=None, help="Override scan end block")
    p.add_argument(
        "--block-step", type=int, default=None, help="Initial block step (adaptive may change it)"
    )
    p.add_argument(
        "--reorg-window", type=int, default=64, help="Blocks to re-scan for reorg safety"
    )
    p.add_argument("--log-level", default="INFO", choices=["DEBUG", "INFO", "WARN", "ERROR"])
    return p


async def amain(args) -> int:
    LoggingManager.configure(level=args.log_level)
    LOG.info("🚀 Starting Harvest Wallet Runner")

    cfg = ConfigurationManager()
    db = DatabaseManager()

    proc = HarvestProcessor(
        cfg=cfg, db=db, reorg_window=args.reorg_window, default_step=args.block_step
    )

    cycle = 0
    while not _shutdown.is_set():
        cycle += 1
        LOG.info("🔁 Cycle %d starting…", cycle)

        # Pull a batch of wallets to process (ordered by least-recent progress)
        wallets = db.hw_get_wallet_batch(limit=args.limit_wallets)
        if not wallets:
            LOG.info("ℹ️  No wallets queued in WalletProcessingState; sleeping briefly.")
            await asyncio.sleep(5)
            if args.once:
                break
            continue

        # Determine global bounds (head) and per-wallet cursors
        head = await proc.get_chain_head()
        start_override = args.start_block
        end_override = args.end_block or head

        stats = await proc.process_wallets(
            wallets=wallets, start_override=start_override, end_override=end_override
        )

        LOG.info(
            "📊 Cycle stats: wallets=%d blocks=%d tx=%d logs=%d traces=%d step=%s took=%.2fs",
            stats.wallet_count,
            stats.blocks,
            stats.txs,
            stats.logs,
            stats.traces,
            stats.block_step,
            stats.elapsed,
        )

        if args.once:
            break

        # small pause to be nice to providers; adaptive backoff handled inside
        # processor
        await asyncio.sleep(1.0)

    LOG.info("✅ Runner exiting.")
    return 0


def main() -> None:
    parser = build_arg_parser()
    args = parser.parse_args()
    _install_signal_handlers()
    try:
        asyncio.run(amain(args))
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
