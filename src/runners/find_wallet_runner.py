# =============================================================================
# src/runners/find_wallet_runner.py
# =============================================================================
"""
Find Wallet Runner - Main CLI Entry Point
=========================================
Orchestrates the complete wallet extraction system with 4-module architecture:
- Runner: CLI orchestration and worker spawning
- Processor: Worker processing and lane management
- Service: Core business logic and ABI decoding
- CRUD: Database I/O and locking

Key Features:
- Multi-worker coordination with processor instances
- Shard-based processing with lane priorities
- Health monitoring and graceful shutdown
- Configuration-driven scaling and performance tuning

Author: Enhanced DexSwapX Team
Version: 1.0.0 - Complete Implementation
"""

import argparse
import asyncio
import contextlib
import json
import logging
import os
import random
import signal
import socket
import sys
import threading
import time
import uuid
from datetime import datetime
from pathlib import Path
from typing import Any, Dict, List, Optional

from dexswapx.api.api import APIManager
from dexswapx.core.integration import get_config_manager
from dexswapx.core.logging_manager import LoggingManager, get_logging_manager
from dexswapx.database.factory import get_database_manager
from dexswapx.database.mysql.runners.find_wallet_runner_crud import FindWalletRunnerCrud
from dexswapx.monitoring.health_monitor import DatabaseHealthChecker
from dexswapx.processors.find_wallet_event_indexer import FindWalletEventIndexer, FunctionIndexer
from dexswapx.processors.find_wallet_processor import ProcessorCoordinator
from dexswapx.services.find_wallet_service import FindWalletService

# Add src to path for imports
sys.path.insert(0, str(Path(__file__).parent.parent))


def parse_args():
    parser = argparse.ArgumentParser(
        description="Find Wallet Runner - Extract wallet addresses from transaction logs"
    )
    parser.add_argument(
        "--workers", "-w", type=int, help="Number of worker processes (overrides config)"
    )
    parser.add_argument(
        "--no-sync", action="store_true", default=False, help="Skip initial sync from GetTxLogs"
    )
    parser.add_argument("--status", action="store_true", help="Show current runner status and exit")
    parser.add_argument(
        "--config-check", action="store_true", help="Validate configuration and exit"
    )
    parser.add_argument(
        "--log-level",
        choices=["DEBUG", "INFO", "WARNING", "ERROR"],
        default="INFO",
        help="Set logging level",
    )
    parser.add_argument("--log-file", help="Log file path (if not specified, logs to console)")
    # In build_parser() or wherever args are defined:
    parser.add_argument(
        "--heartbeat-s",
        type=int,
        default=30,
        help="Emit a 'working...' heartbeat every N seconds (default 30).",
    )
    parser.add_argument(
        "--quiet-work", action="store_true", help="Suppress heartbeat logs while working."
    )

    return parser.parse_args()


logger = logging.getLogger(__name__)


class Heartbeat:
    def __init__(self, logger, interval_s: int, quiet: bool = False):
        self.logger = logger
        self.interval_s = max(5, int(interval_s))
        self.quiet = quiet
        self._stop = threading.Event()
        self._thread: Optional[threading.Thread] = None
        self._last_snapshot = {}

    def start(self, snapshot_fn):
        if self._thread and self._thread.is_alive():
            return

        def run():
            while not self._stop.is_set():
                if not self.quiet:
                    snap = {}
                    try:
                        snap = snapshot_fn() or {}
                    except Exception:
                        pass
                    self._last_snapshot = snap
                    extra = " ".join(f"{k}={v}" for k, v in snap.items())
                    self.logger.info("working... %s", extra if extra else "")
                self._stop.wait(self.interval_s)

        self._thread = threading.Thread(target=run, name="heartbeat", daemon=True)
        self._thread.start()

    def stop(self):
        self.shutdown_requested = True
        self._stop.set()
        if self._thread:
            self._thread.join(timeout=1.0)


class FindWalletRunner:
    """
    Find Wallet Runner - Main CLI Entry Point
    ========================================
    Complete orchestration of the 4-module wallet extraction architecture.
    """

    def __init__(self, *, args=None, db_manager=None, logger=None):
        import argparse

        self.args = args
        self.logger = logging.getLogger(__name__)
        self.config_mgr = get_config_manager()
        self.db_manager = db_manager or get_database_manager(runner_name="find_wallet_runner")

        # initialize config containers BEFORE using them
        self.config: dict = {}

        # Unique worker id used when claiming SideCarProcess rows
        cfg_id = self.config_mgr.get("worker_id") or self.config_mgr.get("fw_worker_id") or None
        hostpid = f"{socket.gethostname()}-{os.getpid()}"
        self.worker_id = cfg_id or f"txw-{hostpid}-{uuid.uuid4().hex[:6]}"

        # Load configuration
        self.tx_worker = bool(getattr(args, "tx_worker", False))

        self._load_runner_config()

        # Initialize system components (single instantiation)
        self.crud = FindWalletRunnerCrud(self.db_manager.executor)
        self.api_manager = APIManager(get_config=self.config_mgr.get)
        self.api_facade = self.api_manager.facade

        self.service = FindWalletService(
            crud=self.crud,
            api_facade=self.api_facade,
            config_manager=self.config_mgr,
            worker_id=self.worker_id,
            logger=self.logger,
        )

        self.processor_coordinator = ProcessorCoordinator(self.crud, self.service, self.config_mgr)

        # --- Event Indexer (ABI ESF  SideCar marking) ---
        self.event_indexer = FindWalletEventIndexer(
            crud=self.crud,
            logger=self.logger,
            get_config=self.config_mgr.get,  # config getter
        )
        self.function_indexer = FunctionIndexer(self.crud, self.config_mgr, self.logger)
        self._indexers_task = None
        # counters = event_indexer.run_once()

        # cadence (seconds) with a safe default
        self.index_every_s = int(self.config_mgr.get("fw_event_indexer_every_s", 180))
        self._indexer_task: Optional[asyncio.Task] = None

        self.enable_health_monitoring: bool = False
        self.health_check_interval_s: int = 60
        self.health_monitor = None
        self._monitoring_thread = None

        # Health monitoring
        self.health_monitor = DatabaseHealthChecker(
            runner_name="find_wallet_runner", db_manager=self.db_manager
        )

        # Runtime state
        self.is_running = False
        self.start_time = None
        self.shutdown_requested = False
        self.stats = {
            "start_time": None,
            "total_logs_processed": 0,
            "total_wallets_found": 0,
            "total_workers_spawned": 0,
            "active_workers": 0,
        }

        # In FindWalletRunner.__init__ or main() after logger is set up and
        # DB/processor created:
        hb_interval = getattr(args, "heartbeat_s", 30)
        hb_quiet = getattr(args, "quiet_work", False)
        self.heartbeat = Heartbeat(self.logger, interval_s=hb_interval, quiet=hb_quiet)

        def _snapshot():
            try:
                pending = 0
                try:
                    pending = int(self.crud.count_pending_scp())
                except Exception:
                    pass

                # Coordinator may not be running yet; include what we can
                return {
                    "workers": (self.args.workers or self.worker_count or 1),
                    "pending": pending,
                }
            except Exception:
                return {}

        self.heartbeat.start(_snapshot)

        # Setup signal handlers
        self._setup_signal_handlers()

    def _load_runner_config(self):
        cfg = self.config_mgr  # ConfigManager is already ready to use

        def _get_int(key: str, default: int) -> int:
            if not self.config_mgr:
                return default
            v = self.config_mgr.get(key)
            try:
                return int(v) if v is not None else default
            except (TypeError, ValueError):
                return default

        def _get_float(key: str, default: float) -> float:
            if not self.config_mgr:
                return default
            v = self.config_mgr.get(key)
            try:
                return float(v) if v is not None else default
            except (TypeError, ValueError):
                return default

        def _get_bool(key: str, default: bool) -> bool:
            if not self.config_mgr:
                return default
            v = self.config_mgr.get(key)
            if isinstance(v, bool):
                return v
            if isinstance(v, (int, float)):
                return bool(v)
            if isinstance(v, str):
                return v.strip().lower() in {"1", "true", "yes", "on"}
            return default

        # populate self.config (typed)
        self.config["batch_size_decode"] = _get_int("fw_batch_size_decode", 1000)
        self.config["batch_size_tx_fetch"] = _get_int("fw_batch_size_tx_fetch", 500)
        self.config["batch_size_tx_proc"] = _get_int("fw_batch_size_tx_proc", 200)
        self.config["batch_size_trace"] = _get_int("fw_batch_size_trace", 50)
        self.config["max_workers"] = _get_int("fw_max_workers", 4)
        self.config["heartbeat_s"] = _get_int("fw_metrics_log_interval_sec", 60)
        self.config["stale_claim_minutes"] = _get_int("fw_stale_claim_minutes", 30)
        self.config["idle_shutdown"] = _get_bool("fw_idle_shutdown_enabled", True)
        self.config["idle_checks"] = _get_int("fw_idle_checks_before_shutdown", 3)
        self.config["processing_delay_ms"] = _get_int("fw_processing_delay_ms", 100)
        self.config["enable_traces"] = _get_bool("fw_enable_traces", False)
        self.config["min_confidence"] = _get_float("fw_min_confidence_threshold", 0.8)
        self.config["max_blocks"] = _get_int("fw_claim_max_blocks_per_cycle", 200)

        # Parse booleans safely (avoid int('true') ValueError)
        self.config["enable_health_monitoring"] = (
            str(cfg.get("fw_enable_health_monitoring", "true")).lower() == "true"
        )
        self.config["enable_sync_on_startup"] = (
            str(cfg.get("fw_enable_sync_on_startup", "true")).lower() == "true"
        )

        # Intervals and sizes
        self.config["health_check_interval"] = int(cfg.get("fw_health_check_interval", 60))
        self.config["stats_update_interval"] = int(cfg.get("fw_stats_update_interval", 30))

        # existing config loads...
        self.config["heartbeat_s"] = _get_int("fw_metrics_log_interval_sec", 60)
        self.config["stale_claim_minutes"] = _get_int("fw_stale_claim_minutes", 30)
        # NEW:
        self.config["enable_health_monitoring"] = _get_bool("fw_enable_health_monitoring", True)
        self.config["health_check_interval_s"] = _get_int("fw_health_check_interval", 60)

        # reflect onto attributes used elsewhere
        self.enable_health_monitoring = bool(self.config["enable_health_monitoring"])
        self.health_check_interval_s = int(self.config["health_check_interval_s"])

        # worker & lanes
        self.config["worker_count"] = int(cfg.get("fw_worker_count", 4))
        self.config["batch_fast"] = int(cfg.get("fw_batch_size_fast", 1000))
        self.config["batch_norm"] = int(cfg.get("fw_batch_size_normal", 500))
        self.config["batch_deep"] = int(cfg.get("fw_batch_size_deep", 100))

        # rpc & backpressure
        self.config["rpc_rate_limit"] = int(cfg.get("fw_rpc_rate_limit", 100))
        self.config["rpc_burst_limit"] = int(cfg.get("fw_rpc_burst_limit", 50))
        self.config["rpc_timeout_ms"] = int(cfg.get("fw_rpc_timeout_ms", 5000))
        self.config["max_inflight"] = int(cfg.get("fw_max_inflight_batches_per_worker", 2))
        self.config["backoff_ms"] = int(cfg.get("fw_backoff_ms", 250))

        # confidence threshold (optional filter on emits)
        self.config["confidence_threshold"] = float(cfg.get("fw_confidence_threshold", 0.8))

        # =================================================================
        # NEW: State-Specific Batch Sizes
        # =================================================================
        self.config["batch_size_decode"] = cfg.get("fw_batch_size_decode", 1000)
        self.config["batch_size_tx_fetch"] = cfg.get("fw_batch_size_tx_fetch", 500)
        self.config["batch_size_tx_proc"] = cfg.get("fw_batch_size_tx_proc", 200)
        self.config["batch_size_trace"] = cfg.get("fw_batch_size_trace", 50)

        # =================================================================
        # NEW: Processing Control Flags
        # =================================================================
        self.config["enable_traces"] = cfg.get("fw_enable_traces", False)
        self.config["trace_budget_per_hour"] = cfg.get("fw_trace_budget_hour", 100)
        self.config["parallel_stages"] = cfg.get("fw_parallel_stages", True)
        self.config["prefetch_tx_metadata"] = cfg.get("fw_prefetch_tx_metadata", True)

        # =================================================================
        # NEW: State Transition Settings
        # =================================================================
        self.config["max_decode_retries"] = cfg.get("fw_max_decode_retries", 3)
        self.config["stale_claim_minutes"] = cfg.get("fw_stale_claim_minutes", 30)
        self.config["confidence_threshold"] = cfg.get("fw_confidence_threshold", 80)
        self.config["skip_low_confidence"] = cfg.get("fw_skip_low_confidence", True)

        # =================================================================
        # NEW: Performance Tuning
        # =================================================================
        self.config["decode_timeout_seconds"] = cfg.get("fw_decode_timeout_seconds", 30)
        self.config["tx_fetch_batch_size"] = cfg.get("fw_tx_fetch_batch_size", 100)
        self.config["router_input_cache_ttl"] = cfg.get("fw_router_input_cache_ttl", 3600)

        self.logger.info("Loaded find_wallet runner configuration with state machine settings")

        self.logger.info(
            "Runner config loaded: %s", {k: self.config[k] for k in sorted(self.config.keys())}
        )

        return self.config_mgr

    def _setup_signal_handlers(self):
        """Setup signal handlers for graceful shutdown."""

        def signal_handler(signum, frame):
            self.logger.info(f"Received signal {signum}, initiating graceful shutdown...")
            self.shutdown_requested = True

        signal.signal(signal.SIGINT, signal_handler)
        signal.signal(signal.SIGTERM, signal_handler)

    # module: dexswapx/runners/find_wallet_runner.py
    # class: FindWalletRunner
    async def run(self, worker_count: Optional[int] = None, enable_sync: bool = True) -> int:
        """
        Main runner entry point.

        Pre-processor sequence:
          1) Event indexer pass (ABIs ESF + sidecar marking)
          2) Function indexer pass (ABIs FSF and optional FSF / FH)

        Then:
          - start periodic Event indexer cadence (event-only)
          - start tx worker/processor loops (if enabled)
          - start wallet processing coordinator with ONE worker unless overridden
        """
        try:
            self.shutdown_requested = False

            # Step 1: Ensure BlockOrder ready (idempotent)
            self.logger.info("Pre-block Order...")
            self.crud.call_init_or_update_blockorder()

            # Step 2: Kick off block prefetch infrastructure
            self.logger.info("Pre-fetch Blocks...")
            even_slug = (self.config_mgr.get("fw_parity_even", "nn") or "").strip()
            odd_slug = (self.config_mgr.get("fw_parity_odd", "ay") or "").strip()
            self.logger.warning("ALCHDBG parity-map: even=%s odd=%s", even_slug, odd_slug)

            # IMPORTANT: seed BOTH slots so odd/Alchemy actually gets work
            seed_limit_init = int(self.config_mgr.get("fw_prefetch_initial_seed_limit", 1000))
            self.logger.info(f"Pre-fetch seed={seed_limit_init}")
            seeded = await self.service.seed_prefetch_queue_from_blockorder(
                limit=seed_limit_init,
                slots=2,
                slot_id=None,
            )
            self.logger.info("Prefetch seed (initial): queued %s block(s) from BlockOrder", seeded)
            print(f"ALCHDBG seed: startup total_enqueued={seeded}")

            # Launch full-block prefetchers (non-blocking; returns task
            # handles)
            await asyncio.sleep(random.uniform(0.2, 0.8))
            self.prefetch_tasks = self.service.start_even_odd_prefetchers()
            print(
                "ALCHDBG workers: even/odd prefetchers started (shared queue; provider by BoKey parity)"
            )

            # Initial queue top-off
            try:
                queue_max = int(self.config_mgr.get("fw_block_prefetch_queue_max", 2000))
            except Exception:
                queue_max = 2000
            try:
                seeded = await self.service.seed_prefetch_queue_from_blockorder(
                    limit=min(10, queue_max)
                )
                self.logger.info(
                    "Prefetch seed (top-off): queued %s block(s) from BlockOrder", seeded
                )
            except Exception as sx:
                self.logger.warning("Initial prefetch seed (top-off) failed (non-fatal): %s", sx)

            # Stagger the enqueuer to ensure consumers are alive (ABI barrier
            # warm-up)
            await asyncio.sleep(random.uniform(0.4, 1.2))
            self.block_enq_task = self.service.start_block_enqueuer()

            # Second BlockOrder BlockFetch pass (cheap, idempotent)
            try:
                seed_limit2 = int(self.config_mgr.get("fw_block_scan_limit", 100))
                if hasattr(self.crud, "ensure_blockfetch_from_blockorder"):
                    seeded_bf_2 = await asyncio.to_thread(
                        self.crud.ensure_blockfetch_from_blockorder,
                        seed_limit2,
                    )
                    if seeded_bf_2:
                        self.logger.info(
                            "Seeded %s additional BlockFetch rows after enqueuer start",
                            seeded_bf_2,
                        )
            except Exception as e:
                self.logger.warning(
                    "ensure_blockfetch_from_blockorder (post-enqueuer) failed (non-fatal): %s",
                    e,
                )

            # Optional one-shot seed using configured scan limit
            try:
                seeded2 = await self.service.seed_prefetch_queue_from_blockorder(limit=seed_limit2)
                self.logger.info(
                    "Prefetch seed (scan-limit): enqueued %s block(s) from BlockOrder (limit=%s)",
                    seeded2,
                    seed_limit2,
                )
            except Exception as sx:
                self.logger.warning(
                    "Prefetch seed (block_scan_limit) failed (non-fatal): %s",
                    sx,
                )

            # ---------- Pre-processing (single-shot) ----------
            self.logger.info("Pre-processing ContractABI...")
            event_res = await asyncio.to_thread(self.event_indexer.run_once)
            func_res = await asyncio.to_thread(self.function_indexer.run_once)
            self.logger.info(
                "Pre-processing complete: event=%s function=%s",
                {k: event_res.get(k) for k in ("abi_rows_scanned", "esf_upserts")},
                {k: func_res.get(k) for k in ("abi_rows_scanned", "fsf_upserts", "fh_upserts")},
            )

            # ---------- Enhancement #5: Startup jitter ----------
            jitter_ms = int(self.config_mgr.get("fw_startup_jitter_ms", 400))
            if jitter_ms > 0:
                delay = random.randint(0, jitter_ms) / 1000.0
                self.logger.debug("startup jitter: delaying %.3fs", delay)
                await asyncio.sleep(delay)

            # ---------- Enhancement #6: ABI barrier + staggered start --------
            try:
                if hasattr(self.crud, "set_gate"):
                    self.crud.set_gate("abi_ready", 1)
                    self.logger.debug("ProcessingGates.abi_ready = 1")
            except Exception as e:
                self.logger.warning("Failed to set abi_ready gate: %s", e)

            # ---------- Runner banner ----------
            self.logger.info("=" * 80)
            self.logger.info("FIND WALLET RUNNER - Starting wallet extraction system")
            self.logger.info("=" * 80)

            # ensure tasks container exists and init flags
            if not hasattr(self, "_tasks") or self._tasks is None:
                self._tasks = []
            if not hasattr(self, "_indexers_task"):
                self._indexers_task = None

            self.is_running = True
            self.start_time = datetime.now()
            self.stats["start_time"] = self.start_time

            # Health check FIRST (no background tasks yet besides prefetch
            # infra)
            if not await self._validate_system_health():
                self.logger.error("System health check failed")
                self.shutdown_requested = True
                return 1

            # Initial sync (optional)
            if enable_sync:
                await self._run_initial_sync()
            else:
                self.logger.info("Initial sync: skipped (--no-sync flag)")

            # ---------- Prefetch warmup gate (BlockOrder vs Blocks; ratio-base
            try:
                warmup_flag = str(self.config_mgr.get("fw_prefetch_warmup_enabled", "true")).lower()
                warmup_enabled = warmup_flag in {"1", "true", "yes", "on"}
            except Exception:
                warmup_enabled = True

            if warmup_enabled:
                total_blocks = 0
                try:
                    # Total universe we care about: distinct BlockOrder blocks
                    res_total = self.crud.executor.execute_query(
                        "SELECT COUNT(DISTINCT BoBlockNumber) AS c FROM BlockOrder"
                    )
                    rows_total = getattr(res_total, "rows", None) or []
                    if rows_total:
                        row0 = rows_total[0]
                        total_blocks = int(
                            row0.get("c") or row0.get("cnt") or list(row0.values())[0]
                        )
                except Exception as e:
                    self.logger.warning(
                        "Prefetch warmup (Blocks): failed to count BlockOrder: %s",
                        e,
                    )
                    total_blocks = 0

                if total_blocks > 0:
                    # Ratio we want before starting workers (default 80%)
                    try:
                        warmup_ratio = float(
                            self.config_mgr.get("fw_prefetch_warmup_ratio", 0.8) or 0.8
                        )
                    except Exception:
                        warmup_ratio = 0.8

                    # Clamp to sane range
                    if warmup_ratio <= 0 or warmup_ratio > 1:
                        warmup_ratio = 0.8

                    warmup_pct = int(round(warmup_ratio * 100.0))

                    # Timeout
                    try:
                        timeout_s = int(self.config_mgr.get("fw_prefetch_warmup_timeout_s", 600))
                    except Exception:
                        timeout_s = 600

                    # Initial Blocks distinct count (debug only)
                    try:
                        res_blocks0 = self.crud.executor.execute_query(
                            "SELECT COUNT(DISTINCT BlkNumber) AS c FROM Blocks"
                        )
                        rows_blocks0 = getattr(res_blocks0, "rows", None) or []
                        blocks0 = 0
                        if rows_blocks0:
                            rb0 = rows_blocks0[0]
                            blocks0 = int(rb0.get("c") or rb0.get("cnt") or list(rb0.values())[0])
                    except Exception:
                        blocks0 = 0

                    self.logger.info(
                        "Prefetch warmup (Blocks): BlockOrder distinct=%s, "
                        "initial Blocks distinct=%s, target ratio=%s%%, timeout=%ss",
                        total_blocks,
                        blocks0,
                        warmup_pct,
                        timeout_s,
                    )

                    deadline = time.time() + max(timeout_s, 1)
                    last_join = -1
                    last_blocks = -1

                    # Target coverage (BlockOrder∩Blocks)
                    target_blocks = max(1, int(round(total_blocks * warmup_ratio)))

                    while time.time() < deadline:
                        try:
                            # Joined coverage: how many BlockOrder blocks
                            # already have a Blocks row?
                            res_join = self.crud.executor.execute_query(
                                "SELECT COUNT(DISTINCT bo.BoBlockNumber) AS c "
                                "FROM BlockOrder bo "
                                "JOIN Blocks b ON b.BlkNumber = bo.BoBlockNumber"
                            )
                            rows_join = getattr(res_join, "rows", None) or []
                            joined_blocks = 0
                            if rows_join:
                                row_j = rows_join[0]
                                joined_blocks = int(
                                    row_j.get("c") or row_j.get("cnt") or list(row_j.values())[0]
                                )

                            # Raw Blocks distinct (sanity/debug)
                            res_blocks = self.crud.executor.execute_query(
                                "SELECT COUNT(DISTINCT BlkNumber) AS c FROM Blocks"
                            )
                            rows_blocks = getattr(res_blocks, "rows", None) or []
                            blocks_now = 0
                            if rows_blocks:
                                rb = rows_blocks[0]
                                blocks_now = int(
                                    rb.get("c") or rb.get("cnt") or list(rb.values())[0]
                                )

                        except Exception as e:
                            self.logger.warning(
                                "Prefetch warmup (Blocks): failed coverage counts: %s",
                                e,
                            )
                            break

                        # Success condition: joined coverage >= target (e.g.
                        # 80% of BlockOrder)
                        if joined_blocks >= target_blocks:
                            pct_cov = (joined_blocks / total_blocks) * 100.0
                            self.logger.info(
                                "Prefetch warmup (Blocks): complete, coverage=%s / %s "
                                "(%.1f%%), Blocks distinct=%s; starting workers.",
                                joined_blocks,
                                total_blocks,
                                pct_cov,
                                blocks_now,
                            )
                            break

                        # Debug logging only when something changes
                        if joined_blocks != last_join or blocks_now != last_blocks:
                            pct_cov = (joined_blocks / total_blocks) * 100.0
                            self.logger.info(
                                "Prefetch warmup (Blocks): coverage=%s / %s "
                                "(%.1f%%; target %.1f%%), Blocks distinct=%s; waiting...",
                                joined_blocks,
                                total_blocks,
                                pct_cov,
                                warmup_ratio * 100.0,
                                blocks_now,
                            )

                            # NEW: BlockOrder vs BlockFetch diagnostics while
                            # we're waiting
                            try:
                                res_diag = self.crud.executor.execute_query(
                                    "SELECT "
                                    "  (SELECT COUNT(DISTINCT BoBlockNumber) FROM BlockOrder) AS blockorder_blocks, "
                                    "  (SELECT COUNT(DISTINCT BfNumber)      FROM BlockFetch)  AS blockfetch_blocks"
                                )
                                rows_diag = getattr(res_diag, "rows", None) or []
                                if rows_diag:
                                    d = rows_diag[0]
                                    bo_cnt = int(d.get("blockorder_blocks") or list(d.values())[0])
                                    bf_cnt = int(d.get("blockfetch_blocks") or 0)

                                    self.logger.info(
                                        "Prefetch warmup (Blocks): diag BlockOrder=%s "
                                        "BlockFetch=%s Blocks=%s (joined=%s, "
                                        "remaining_order_vs_blocks=%s)",
                                        bo_cnt,
                                        bf_cnt,
                                        blocks_now,
                                        joined_blocks,
                                        bo_cnt - joined_blocks,
                                    )

                                    # If BlockFetch is lagging behind
                                    # BlockOrder, show sample gaps
                                    if bo_cnt > bf_cnt:
                                        missing_bf = self.crud.executor.execute_query(
                                            "SELECT bo.BoBlockNumber "
                                            "FROM BlockOrder bo "
                                            "LEFT JOIN BlockFetch bf "
                                            "  ON bf.BfNumber = bo.BoBlockNumber "
                                            "WHERE bf.BfNumber IS NULL "
                                            "ORDER BY bo.BoBlockNumber "
                                            "LIMIT 10"
                                        )
                                        m_rows = getattr(missing_bf, "rows", None) or []
                                        if m_rows:
                                            sample = [
                                                int(r.get("BoBlockNumber") or list(r.values())[0])
                                                for r in m_rows
                                            ]
                                            self.logger.info(
                                                "Prefetch warmup (Blocks): sample BlockOrder "
                                                "blocks with NO BlockFetch row: %s",
                                                sample,
                                            )
                            except Exception as diag_e:
                                self.logger.warning(
                                    "Prefetch warmup (Blocks): diag BlockOrder vs BlockFetch failed: %s",
                                    diag_e,
                                )

                            last_join = joined_blocks
                            last_blocks = blocks_now

                        await asyncio.sleep(1.0)
                    else:
                        # Timeout: log detailed diagnostics but DO NOT abort;
                        # let workers start.
                        pct_cov = (
                            (last_join / total_blocks) * 100.0
                            if (total_blocks and last_join >= 0)
                            else 0.0
                        )
                        self.logger.warning(
                            "Prefetch warmup (Blocks): TIMEOUT after %ss; final coverage=%s / %s "
                            "(%.1f%%; target %.1f%%). Continuing startup anyway.",
                            timeout_s,
                            last_join if last_join >= 0 else "unknown",
                            total_blocks,
                            pct_cov,
                            warmup_ratio * 100.0,
                        )

                        # Extra debug: sample missing BlockOrder blocks that
                        # still lack a Blocks row
                        try:
                            missing = self.crud.executor.execute_query(
                                "SELECT bo.BoBlockNumber "
                                "FROM BlockOrder bo "
                                "LEFT JOIN Blocks b ON b.BlkNumber = bo.BoBlockNumber "
                                "WHERE b.BlkNumber IS NULL "
                                "ORDER BY bo.BoBlockNumber "
                                "LIMIT 10"
                            )
                            missing_rows = getattr(missing, "rows", None) or []
                            if missing_rows:
                                sample_missing = [
                                    int(r.get("BoBlockNumber") or list(r.values())[0])
                                    for r in missing_rows
                                ]
                                self.logger.warning(
                                    "Prefetch warmup (Blocks): sample missing BlockOrder blocks "
                                    "with no Blocks row: %s",
                                    sample_missing,
                                )
                            else:
                                self.logger.warning(
                                    "Prefetch warmup (Blocks): no missing BlockOrder blocks found "
                                    "in sample; coverage discrepancy may be due to late inserts."
                                )
                        except Exception as diag_e:
                            self.logger.warning(
                                "Prefetch warmup (Blocks): failed to fetch missing-block sample: %s",
                                diag_e,
                            )

            # Auto-advance sweep BEFORE any claiming (skip redundant TX
            # fetches)
            try:
                adv_cap = int(self.config.get("fw_auto_advance_limit", 5000))
            except Exception:
                adv_cap = 5000
            try:
                if hasattr(self.crud, "advance_need_fetch_tx_ready_global"):
                    advanced = await asyncio.to_thread(
                        self.crud.advance_need_fetch_tx_ready_global,
                        adv_cap,
                    )
                    if advanced:
                        self.logger.info(
                            "Auto-advanced %s row(s) need_fetch_tx → need_tx_proc (pre-claim)",
                            advanced,
                        )
            except Exception as e:
                self.logger.warning(
                    "Auto-advance sweep failed (non-fatal): %s",
                    e,
                )

            # ---------- Start periodic tasks ONLY AFTER health + sync + warmup
            # Event indexer cadence (no function cadence)
            if self._indexers_task is None:
                self._indexers_task = asyncio.create_task(self._run_indexers_periodically())

            # health monitoring start
            health_task = None
            if getattr(self, "enable_health_monitoring", False):
                self._start_health_monitoring()
                health_task = asyncio.create_task(self._health_monitoring_loop())

            # TX background loops - spawn multiple workers per provider
            if getattr(self, "tx_worker", False):
                # Initialize task list if not exists
                if not hasattr(self, "_tx_worker_tasks"):
                    self._tx_worker_tasks = []

                # Get worker counts from config (default: 2 per provider)
                nn_workers = self.config_mgr.get_int("fw_tx_nn_workers", 2)
                ay_workers = self.config_mgr.get_int("fw_tx_ay_workers", 2)

                self.logger.info(
                    "Spawning TX workers: %d NowNodes, %d Alchemy", nn_workers, ay_workers
                )

                # Spawn NowNodes workers
                for i in range(nn_workers):
                    task = asyncio.create_task(
                        self._run_block_fetcher_periodically(
                            provider_slug="nn", worker_suffix=f"nn-{i+1}"
                        )
                    )
                    self._tx_worker_tasks.append(task)
                    self.logger.info("✅ Spawned TX worker: nn-%d", i + 1)

                # Spawn Alchemy workers
                for i in range(ay_workers):
                    task = asyncio.create_task(
                        self._run_block_fetcher_periodically(
                            provider_slug="ay", worker_suffix=f"ay-{i+1}"
                        )
                    )
                    self._tx_worker_tasks.append(task)
                    self.logger.info("✅ Spawned TX worker: ay-%d", i + 1)

                # Spawn single TX processor (processes results from all
                # fetchers)
                if not getattr(self, "_tx_proc_task", None):
                    self._tx_proc_task = asyncio.create_task(self._run_tx_processor_periodically())

            # Start claim reaper once
            try:
                reaper_task = asyncio.create_task(self._run_claim_reaper_periodically())
                self._tasks.append(reaper_task)
            except Exception as e:
                self.logger.error(
                    "Failed to start claim reaper task: %s",
                    e,
                    exc_info=True,
                )

            # ---------- Main processing ----------
            actual_worker_count = (
                worker_count if worker_count is not None else 1
            )  # enforce single worker by default
            processing_result = await self.processor_coordinator.start_processing(
                actual_worker_count
            )

            # Auto-stop when CRUD reports no remaining work
            try:
                if self.crud._no_more_work():
                    self.logger.info("No more work (need=0, work=0). Stopping runner.")
                    self.shutdown_requested = True
            except Exception as e:
                self.logger.warning("no_more_work() check failed: %s", e)

            # ---------- Cleanup background tasks ----------
            self.shutdown_requested = True  # loops check this flag
            if health_task:
                health_task.cancel()
                with contextlib.suppress(asyncio.CancelledError):
                    await health_task

            if self._indexers_task:
                self._indexers_task.cancel()
                with contextlib.suppress(asyncio.CancelledError):
                    await self._indexers_task

            if getattr(self, "_tx_proc_task", None):
                self._tx_proc_task.cancel()
                with contextlib.suppress(asyncio.CancelledError):
                    await self._tx_proc_task

            # Cancel all TX worker tasks
            for task in getattr(self, "_tx_worker_tasks", []):
                task.cancel()
            for task in getattr(self, "_tx_worker_tasks", []):
                with contextlib.suppress(asyncio.CancelledError):
                    await task

            if getattr(self, "_block_fetch_task", None):
                self._block_fetch_task.cancel()
                with contextlib.suppress(asyncio.CancelledError):
                    await self._block_fetch_task

            # Cancel any remaining background tasks (e.g., the reaper)
            for t in list(self._tasks or []):
                t.cancel()
            for t in list(self._tasks or []):
                with contextlib.suppress(asyncio.CancelledError):
                    await t

            # 1) Make sure the async updater runs at least once right before we
            # snapshot
            try:
                await self._update_runtime_stats()
            except Exception as e:
                self.logger.debug("Runtime stats update skipped: %s", e)

            # 2) Pull the coordinator's final numbers directly and persist into
            # self.stats
            self._snapshot_and_update_stats()

            # 3) Print the final banner using the merged stats
            self._log_final_statistics()
            self.logger.info("Find wallet runner completed successfully")
            return 0

        except KeyboardInterrupt:
            self.logger.info("Runner interrupted by user")
            return 0
        except Exception as e:
            self.logger.error(f"Runner failed: {e}", exc_info=True)
            self.shutdown_requested = True
            return 1
        finally:
            self.is_running = False
            if getattr(self, "enable_health_monitoring", False):
                self._stop_health_monitoring()
            proc_result = locals().get("processing_result")
            if proc_result is not None:
                self.stats["processing_result"] = proc_result
            await self._cleanup(processing_result=proc_result)
            try:
                if getattr(self.service, "prefetch_queue", None):
                    # allow consumers to drain
                    await asyncio.sleep(0.05)
                if getattr(self, "block_enq_task", None):
                    self.block_enq_task.cancel()
            except Exception:
                pass

    async def _run_function_indexer_periodically(self):
        """
        Periodically run the FunctionIndexer only.
        EventIndexer runs once at startup; FunctionIndexer handles watermark-based cadence.
        """
        interval = int(self.config_mgr.get_int("fw_func_idx_every_s", 180))
        interval = max(5, interval)
        self.logger.info("FunctionIndexer cadence: every %ss", interval)

        while self.is_running and not self.shutdown_requested:
            try:
                res = await asyncio.to_thread(self.function_indexer.run_once)
                self.logger.debug("FunctionIndexer cadence run: %s", res)
            except Exception as fx:
                self.logger.debug("FunctionIndexer cadence error: %s", fx)
            await asyncio.sleep(interval)

    def _start_health_monitoring(self):
        if not self.enable_health_monitoring or self._monitoring_thread:
            return
        from dexswapx.monitoring.health_monitor import HealthMonitor

        self.health_monitor = HealthMonitor(
            db_manager=self.db_manager, interval_s=self.health_check_interval_s, logger=self.logger
        )
        import threading

        self._monitoring_thread = threading.Thread(
            target=self.health_monitor.run_loop,
            name="th_monitoring",
            daemon=True,
        )
        self._monitoring_thread.start()
        self.logger.info("Health monitoring started (interval=%ss)", self.health_check_interval_s)

    def _stop_health_monitoring(self):
        try:
            if self.health_monitor:
                self.health_monitor.stop()
            if self._monitoring_thread:
                self._monitoring_thread.join(timeout=5)
        finally:
            self._monitoring_thread = None
            self.health_monitor = None

    async def _validate_system_health(self) -> bool:
        """Validate system health before starting processing."""
        try:
            self.logger.info(
                f"Args: workers={getattr(self.args, 'workers', None)}, no_sync={getattr(self.args, 'no_sync', None)}"
            )

            # if not getattr(self.args, "no_sync", False):
            # await self._run_initial_sync()
            # else:
            #    self.logger.info("Initial sync: skipped (no-op)")
            # Check database connectivity
            health_stats = self.crud.get_processing_health_stats()
            if not health_stats:
                self.logger.error("Database health check failed")
                return False

            # Check service health
            service_health = await self.service.validate_service_health()
            if service_health.get("status") != "healthy":
                self.logger.warning(f"Service health check: {service_health.get('status')}")

            # Check required tables exist
            required_tables = [
                "SideCarProcess",
                "EventHeuristics",
                "DecodedLogs",
                "Transactions",
                "AddressDirectory",
                "InfraAddresses",
                "WalletInteractions",
                "GetTxLogs",
                "ContractABIs",
            ]

            for table in required_tables:
                if not self.crud.table_exists(table):
                    self.logger.error(f"Required table {table} does not exist")
                    return False

            self.logger.info("System health validation passed")
            return True

        except Exception as e:
            self.logger.error(f"System health validation failed: {e}")
            return False

    async def _health_monitoring_loop(self):
        """Background health monitoring loop."""
        try:
            while self.is_running and not self.shutdown_requested:
                try:
                    # Update runtime statistics
                    await self._update_runtime_stats()

                    # Check coordinator health
                    coordinator_status = self.processor_coordinator.get_coordinator_status()
                    active_workers = len(coordinator_status.get("workers", {}))
                    self.stats["active_workers"] = active_workers

                    # Log health status
                    if self.logger.isEnabledFor(logging.INFO):
                        self.logger.info(
                            f"Health check: {active_workers} active workers, "
                            f"{self.stats['total_logs_processed']} logs processed, "
                            f"{self.stats['total_wallets_found']} wallets found"
                        )

                    # Sleep until next check
                    await asyncio.sleep(self.health_check_interval)

                    # Check completion condition
                    done = await self._check_completion_and_stop()
                    if done:
                        self.logger.info("All processing complete; stopping runner.")
                        self.is_running = False
                        break

                except Exception as e:
                    self.logger.error(f"Health monitoring error: {e}")
                    await asyncio.sleep(10)  # Brief pause on error

        except asyncio.CancelledError:
            self.logger.info("Health monitoring cancelled")

    async def _update_runtime_stats(self):
        """
        Live-pulls coordinator status (or uses a saved fallback) and merges into self.stats.
        Never overwrites non-zero counters with zeros. Safe after workers stop.
        """
        status = {}
        try:
            if hasattr(self, "processor_coordinator") and self.processor_coordinator:
                status = self.processor_coordinator.get_coordinator_status() or {}
        except Exception:
            status = {}

        if not status:
            status = getattr(self, "_final_status_snapshot", {}) or {}

        summary = status.get("summary", {}) or {}
        coord = status.get("coordinator_stats", {}) or {}
        workers = status.get("workers", {}) if isinstance(status.get("workers", {}), dict) else {}

        # Helper: merge highest seen integer
        def _merge_int(key: str, *candidates):
            current = int(self.stats.get(key, 0) or 0)
            for c in candidates:
                if c is None:
                    continue
                try:
                    v = int(c)
                except Exception:
                    continue
                if v > current:
                    current = v
            self.stats[key] = current

        _merge_int(
            "total_logs_processed", summary.get("total_logs_processed"), summary.get("total_logs")
        )

        _merge_int(
            "total_wallets_found", summary.get("total_wallets_found"), summary.get("total_wallets")
        )

        _merge_int(
            "total_workers_spawned",
            coord.get("total_workers_spawned"),
            len(workers) if isinstance(workers, dict) else None,
            getattr(self.args, "workers", None),
            self.config.get("worker_count"),
        )

        # active_workers for convenience
        try:
            self.stats["active_workers"] = int(
                coord.get("active_workers", len(workers) if workers else 0) or 0
            )
        except Exception:
            pass

        # >>> NEW: ensure we carry a non-zero duration_s into the final banner <<<
        dur = summary.get("duration_s")
        if dur is None:
            # fallback: compute from runner start_time
            try:
                from datetime import datetime

                if self.start_time and isinstance(self.start_time, datetime):
                    dur = max(0.0, (datetime.now() - self.start_time).total_seconds())
                else:
                    dur = float(self.stats.get("duration_s", 0.0) or 0.0)
            except Exception:
                dur = float(self.stats.get("duration_s", 0.0) or 0.0)
        try:
            dur = float(dur or 0.0)
        except Exception:
            dur = float(self.stats.get("duration_s", 0.0) or 0.0)
        self.stats["duration_s"] = dur

    def _log_final_statistics(self):
        """
        Print the final banner using values previously synchronized into self.stats
        by _snapshot_and_update_stats().
        """
        duration_s = float(self.stats.get("duration_s", 0.0) or 0.0)
        total_logs = int(self.stats.get("total_logs_processed", 0) or 0)
        total_wallets = int(self.stats.get("total_wallets_found", 0) or 0)
        workers_spawned = int(
            self.stats.get("total_workers_spawned")
            or getattr(self.args, "workers", 0)
            or self.config.get("worker_count", 0)
            or 0
        )

        overall_rate = (total_logs / duration_s) if duration_s > 0 else 0.0
        wallets_per_hour = (total_wallets * 3600.0 / duration_s) if duration_s > 0 else 0.0

        self.logger.info("=" * 78)
        self.logger.info("FINAL PROCESSING STATISTICS")
        self.logger.info("=" * 78)
        self.logger.info("Total duration: %.2f seconds", duration_s)
        self.logger.info("Total workers spawned: %d", workers_spawned)
        self.logger.info("Total logs processed: %d", total_logs)
        self.logger.info("Total wallets found: %d", total_wallets)
        self.logger.info("Average processing rate: %.2f logs/sec", overall_rate)
        self.logger.info("Average wallet discovery rate: %.2f wallets/hour", wallets_per_hour)
        self.logger.info("=" * 78)

    def _get_heartbeat_snapshot(self) -> Dict[str, Any]:
        """
        Get current progress snapshot for heartbeat display (enum-aligned).
        """
        try:
            stats = self.crud.get_progress_stats()  # cached, inexpensive

            # resolve worker count safely even if args is None / missing attr
            try:
                configured_workers = getattr(self, "args", None)
                configured_workers = getattr(configured_workers, "workers", None)
            except Exception:
                configured_workers = None
            workers = int(configured_workers or getattr(self, "worker_count", 0) or 1)

            if not stats:
                return {"workers": workers, "status": "initializing"}

            total = int(stats.get("total", 0) or 0)
            processed = int(stats.get("processed", 0) or 0)  # completed
            pending = int(stats.get("pending", 0) or 0)  # pending + need_*
            in_progress = int(stats.get("in_progress", 0) or 0)  # work_*
            failed = int(stats.get("errors", 0) or 0)  # failed

            if total > 0:
                progress_pct = (processed / total) * 100.0
                return {
                    "workers": workers,
                    "progress": f"{progress_pct:.1f}%",
                    "done": f"{processed:,}",
                    "pending": f"{pending:,}",
                    "active": f"{in_progress:,}",
                    "failed": f"{failed:,}",
                    "total": f"{total:,}",
                }
            else:
                return {"workers": workers, "status": "no work"}

        except Exception as e:
            self.logger.debug(f"Heartbeat snapshot failed: {e}")
            workers = int(getattr(self, "worker_count", 0) or 1)
            return {"workers": workers, "pending": "0", "active": "0", "done": "0", "failed": "0"}

    async def _cleanup(self, *, processing_result=None):
        """Cleanup resources and connections (idempotent, best-effort)."""
        try:
            if processing_result is not None:
                self.logger.info("Processor coordinator result: %s", processing_result)

            self.logger.info("Cleaning up resources...")

            # Clear service caches (best-effort)
            service = getattr(self, "service", None)
            if service and hasattr(service, "clear_caches"):
                try:
                    service.clear_caches()
                except Exception as e:
                    self.logger.debug("clear_caches failed: %s", e)

            # Close API adapters on the facade (supports async aclose() or sync
            # close())
            facade = getattr(self, "api_facade", None)
            if facade:
                for name in dir(facade):
                    if name.startswith("_"):
                        continue
                    adapter = getattr(facade, name, None)
                    if adapter is None:
                        continue
                    try:
                        if hasattr(adapter, "aclose"):
                            maybe = adapter.aclose()
                            if asyncio.iscoroutine(maybe):
                                await maybe
                        elif hasattr(adapter, "close"):
                            maybe = adapter.close()
                            if asyncio.iscoroutine(maybe):
                                await maybe
                    except Exception as e:
                        self.logger.debug("adapter %s close failed: %s", name, e)

            # Close database connections (support async or sync close)
            dbm = getattr(self, "db_manager", None)
            if dbm and hasattr(dbm, "close"):
                try:
                    maybe_close = dbm.close()
                    if asyncio.iscoroutine(maybe_close):
                        await maybe_close
                except TypeError:
                    try:
                        dbm.close()
                    except Exception as e:
                        self.logger.debug("db_manager.close() failed: %s", e)

            # Null task refs (already cancelled/awaited in run())
            if hasattr(self, "_indexers_task"):
                self._indexers_task = None
            if hasattr(self, "_tx_proc_task"):
                self._tx_proc_task = None
            if hasattr(self, "_block_fetch_task"):
                self._block_fetch_task = None
            if hasattr(self, "_tx_worker_tasks"):
                self._tx_worker_tasks.clear()
            if hasattr(self, "_tasks") and isinstance(self._tasks, list):
                self._tasks.clear()

            self.logger.info("Cleanup completed")
        except Exception as e:
            self.logger.error("Cleanup failed: %s", e, exc_info=True)

    def _snapshot_and_update_stats(self):
        """
        Pull final numbers directly from ProcessorCoordinator (or its worker map) and
        persist into self.stats so the final banner is correct even if helper methods
        are missing or fields have different names.
        """
        import time
        from datetime import datetime

        if not hasattr(self, "stats") or self.stats is None:
            self.stats = {}

        coord = getattr(self, "processor_coordinator", None)

        # --- helpers ---------------------------------------------------------
        def _get_first_int(obj, *names, default=0):
            for n in names:
                try:
                    if isinstance(obj, dict):
                        if n in obj and obj[n] is not None:
                            return int(obj[n])
                    else:
                        v = getattr(obj, n, None)
                        if v is not None:
                            return int(v)
                except Exception:
                    pass
            return int(default)

        def _get_first_float(obj, *names, default=0.0):
            for n in names:
                try:
                    if isinstance(obj, dict):
                        if n in obj and obj[n] is not None:
                            return float(obj[n])
                    else:
                        v = getattr(obj, n, None)
                        if v is not None:
                            return float(v)
                except Exception:
                    pass
            return float(default)

        # --- gather from coordinator -----------------------------------------
        total_logs = 0
        total_wallets = 0
        workers_spawned = 0
        duration_s = float(self.stats.get("duration_s", 0.0) or 0.0)

        # Prefer a status dict if provided
        status = {}
        if coord:
            try:
                if hasattr(coord, "get_coordinator_status"):
                    status = coord.get_coordinator_status() or {}
            except Exception:
                status = {}

        summary = status.get("summary", {}) if isinstance(status, dict) else {}
        cstats = status.get("coordinator_stats", {}) if isinstance(status, dict) else {}
        workers = (
            status.get("workers", {})
            if isinstance(status, dict) and isinstance(status.get("workers", {}), dict)
            else {}
        )

        # 1) totals from summary or coordinator attributes with multiple
        # aliases
        total_logs = max(
            total_logs,
            _get_first_int(
                summary, "total_logs_processed", "total_logs", "logs_processed", default=0
            ),
            _get_first_int(coord, "total_logs", "logs_processed", "processed_logs", default=0),
        )
        total_wallets = max(
            total_wallets,
            _get_first_int(
                summary, "total_wallets_found", "total_wallets", "wallets_found", default=0
            ),
            _get_first_int(coord, "total_wallets", "wallets_found", default=0),
        )

        # 2) if still zero, try to sum worker maps
        if (total_logs == 0 or total_wallets == 0) and workers:
            tl, tw = 0, 0
            for wname, winfo in workers.items():
                if not isinstance(winfo, dict):
                    continue
                tl += _get_first_int(winfo, "logs", "total_logs", "logs_processed", default=0)
                tw += _get_first_int(winfo, "wallets", "total_wallets", "wallets_found", default=0)
            total_logs = total_logs or tl
            total_wallets = total_wallets or tw

        # 3) workers spawned
        workers_spawned = max(
            workers_spawned,
            _get_first_int(cstats, "total_workers_spawned", default=0),
            _get_first_int(coord, "total_workers_spawned", default=0),
            int(self.stats.get("total_workers_spawned") or 0),
            int(getattr(self.args, "workers", 0) or 0),
            int(self.config.get("worker_count", 0) or 0),
        )

        # 4) duration: prefer summary.duration_s; else from coordinator
        # start/end; else runner timestamps
        duration_s = max(
            duration_s,
            _get_first_float(summary, "duration_s", default=0.0),
        )
        if duration_s <= 0.0 and coord:
            try:
                start_ts = getattr(coord, "start_time", None)
                end_ts = getattr(coord, "end_time", None) or time.time()
                if isinstance(start_ts, (int, float)) and isinstance(end_ts, (int, float)):
                    duration_s = max(0.0, float(end_ts - start_ts))
            except Exception:
                pass
        if duration_s <= 0.0 and isinstance(getattr(self, "start_time", None), datetime):
            duration_s = max(0.0, (datetime.now() - self.start_time).total_seconds())

        # --- persist into self.stats (don't overwrite with smaller values) ---
        def _merge_highest_int(key, val):
            try:
                cur = int(self.stats.get(key, 0) or 0)
                nv = int(val or 0)
                if nv > cur:
                    self.stats[key] = nv
            except Exception:
                pass

        _merge_highest_int("total_logs_processed", total_logs)
        _merge_highest_int("total_wallets_found", total_wallets)
        _merge_highest_int("total_workers_spawned", workers_spawned)

        # duration is float; keep the latest non-zero
        try:
            old = float(self.stats.get("duration_s", 0.0) or 0.0)
            if duration_s > 0.0 or old <= 0.0:
                self.stats["duration_s"] = float(duration_s)
        except Exception:
            self.stats["duration_s"] = float(duration_s)

        # final snapshot for any other consumers
        try:
            self._final_status_snapshot = {
                "summary": {
                    "total_logs_processed": self.stats.get("total_logs_processed", 0),
                    "total_wallets_found": self.stats.get("total_wallets_found", 0),
                    "duration_s": self.stats.get("duration_s", 0.0),
                },
                "coordinator_stats": {
                    "total_workers_spawned": self.stats.get("total_workers_spawned", 0),
                },
            }
        except Exception:
            pass

    async def _run_initial_sync(self) -> None:
        """
        Stage new GetTxLogs rows into SideCarProcess (idempotent by GtlKey).
        Drain in chunks until no more rows remain so SideCar mirrors GetTxLogs.
        """
        import asyncio

        limit = self.config_mgr.get_int("fw_initial_sync_limit", 20000)
        total = 0
        while True:
            inserted = await asyncio.to_thread(self.crud.sync_new_logs_to_scp, limit)
            inserted = int(inserted or 0)
            total += inserted
            self.logger.info(f"Initial sync: staged {inserted:,} (running total={total:,})")
            if inserted == 0:
                break
        self.logger.info(f"Initial sync complete: total staged {total:,} logs into SideCarProcess")

    # module: dexswapx/runners/find_wallet_runner.py
    # class: FindWalletRunner

    async def _run_indexers_periodically(self):
        """
        Periodically run the EventIndexer only (no FunctionIndexer here).
        Offloaded to a thread so the event loop stays responsive.
        """
        interval = int(self.config_mgr.get_int("fw_func_idx_every_s", 180))
        interval = max(5, interval)
        self.logger.info("Indexers loop: every %ss", interval)

        while self.is_running and not self.shutdown_requested:
            try:
                e = await asyncio.to_thread(self.event_indexer.run_once)
                self.logger.debug(
                    "Indexers cycle (event-only) completed: abi=%s esf=%s scp_needstx=%s",
                    e.get("abi_rows_scanned"),
                    e.get("esf_upserts"),
                    e.get("scp_needstx_flagged"),
                )
            except Exception as ex:
                self.logger.debug("EventIndexer run_once error: %s", ex)
            await asyncio.sleep(interval)

    def get_status(self) -> Dict[str, Any]:
        """
        Get current runner status.

        Returns:
            Dictionary with runner status information
        """
        try:
            coordinator_status = self.processor_coordinator.get_coordinator_status()

            status = {
                "runner": {
                    "is_running": self.is_running,
                    "start_time": self.start_time.isoformat() if self.start_time else None,
                    "shutdown_requested": self.shutdown_requested,
                    "worker_count": self.worker_count,
                    "health_monitoring_enabled": self.enable_health_monitoring,
                },
                "statistics": self.stats.copy(),
                "coordinator": coordinator_status,
                "timestamp": datetime.now().isoformat(),
            }

            return status

        except Exception as e:
            self.logger.error(f"Failed to get status: {e}")
            return {"error": str(e)}

    async def _check_completion_and_stop(self) -> bool:
        """
        Check if the entire workload is complete (100% processed).
        Returns True if processing is complete and triggers graceful shutdown.
        """
        try:
            total = int(self.crud.count_total_wps() or 0)
            pending = int(self.crud.count_pending_scp() or 0)
            if total == 0:
                return False  # avoid division by zero

            pct_done = round(((total - pending) / total) * 100, 2)
            self.logger.info("Progress: %.2f%% (%d/%d)", pct_done, total - pending, total)

            if pct_done >= 100.0:
                self.logger.info("100%% complete initiating graceful shutdown.")
                self.shutdown_requested = True
                return True
            return False
        except Exception as e:
            self.logger.warning("Completion check failed: %s", e)
            return False

    async def _run_tx_processor_periodically(self):
        """
        Consume rows in SideCarProcess with ScpState='need_tx_proc':
          need_tx_proc work_tx_proc (emit wallet interactions) completed/need_fetch_trace/failed
        """
        interval_s = max(10, int(self.config_mgr.get("fw_tx_proc_s") or 15))
        batch_size = max(10, int(self.config_mgr.get("batch_size_tx_proc") or 200))
        stale_mins = int(self.config_mgr.get("stale_claim_minutes") or 30)

        self.logger.info("TX processor: every %ss, batch=%s", interval_s, batch_size)

        def _b20(x) -> bytes | None:
            # normalize to 20-byte binary or None
            if x is None:
                return None
            if isinstance(x, (bytes, bytearray)) and len(x) == 20:
                return bytes(x)
            if isinstance(x, str):
                s = x.lower().replace("0x", "")
                try:
                    b = bytes.fromhex(s)
                    return b if len(b) == 20 else None
                except Exception:
                    return None
            return None

        def _txh_hex(txh_bin: bytes | None) -> str | None:
            return ("0x" + txh_bin.hex()) if isinstance(txh_bin, (bytes, bytearray)) else None

        while not getattr(self, "_shutdown", asyncio.Event()).is_set():
            try:
                # 1) claim a batch
                keys = self.crud.claim_tx_for_processing(
                    limit=batch_size, worker_id=self.worker_id, stale_minutes=stale_mins
                )
                if not keys:
                    await asyncio.sleep(interval_s)
                    continue

                # 2) load tx + sidecar info
                rows = self.crud.load_tx_rows_for_keys(keys)

                # 3) build wallet interactions (tx.from & tx.to)
                interactions = []
                success_keys: list[int] = []
                retry_keys: list[int] = []
                failed_keys: list[int] = []

                for r in rows:
                    try:
                        scp_key = int(r["ScpKey"])
                        gtl_key = int(r.get("ScpGtlKey") or 0)
                        pool = _b20(r.get("ScpGtlAddressBin"))
                        txh_hex = _txh_hex(r.get("ScpGtlTxHashBin"))
                        tx_from = _b20(r.get("TxFrom"))
                        tx_to = _b20(r.get("TxTo"))

                        # validate required fields
                        if not (scp_key and gtl_key and pool and txh_hex):
                            # missing critical data retry (DB transient?)
                            # rather than fail hard
                            retry_keys.append(scp_key)
                            continue

                        # emit from/to if present
                        if tx_from:
                            interactions.append(
                                {
                                    "wallet": tx_from,  # BINARY(20)
                                    "pool": pool,  # BINARY(20)
                                    "tx_hash": txh_hex,  # '0x' + 64 hex
                                    "gtl_key": gtl_key,  # BIGINT
                                    # VARCHAR(128)
                                    "event_name": "Transaction",
                                    "role": "tx.from",  # VARCHAR(32)
                                    "confidence": 80,  # TINYINT
                                    "source": "tx",  # VARCHAR(16)
                                }
                            )
                        if tx_to:
                            interactions.append(
                                {
                                    "wallet": tx_to,
                                    "pool": pool,
                                    "tx_hash": txh_hex,
                                    "gtl_key": gtl_key,
                                    "event_name": "Transaction",
                                    "role": "tx.to",
                                    "confidence": 70,
                                    "source": "tx",
                                }
                            )

                        # even if neither from/to is present (contract
                        # creation), we still "processed"
                        success_keys.append(scp_key)

                    except Exception as e_row:
                        self.logger.error(f"TX processor row error: {e_row}", exc_info=True)
                        failed_keys.append(int(r.get("ScpKey", 0)) or 0)

                # 4) upsert interactions (bulk) if any
                if interactions:
                    try:
                        upserted = await asyncio.to_thread(
                            self.crud.upsert_wallet_interactions, interactions
                        )
                        if upserted:
                            self.logger.info(
                                f"TX processor: upserted {upserted}/{len(interactions)} wallet interactions"
                            )
                        else:
                            self.logger.debug("TX processor: no interactions inserted")
                    except Exception as e_emit:
                        self.logger.error(f"TX processor emit failed: {e_emit}", exc_info=True)
                        # on emit failure, route all keys for retry
                        retry_keys.extend(success_keys)
                        success_keys = []

                # 5) finalize keys
                if success_keys:
                    self.crud.finalize_tx_proc_success(
                        success_keys=success_keys, to_need_trace_keys=None
                    )
                    self.logger.info(f"TX processor: finalized {len(success_keys)} success")

                if retry_keys or failed_keys:
                    self.crud.finalize_tx_proc_failure(
                        retry_keys=list({k for k in retry_keys if k}),
                        failed_keys=list({k for k in failed_keys if k and k not in retry_keys}),
                        err_msg="tx-proc error",
                        worker_id=self.worker_id,
                    )
                    if retry_keys:
                        self.logger.warning(f"TX processor: requeued {len(retry_keys)} keys")
                    if failed_keys:
                        self.logger.error(f"TX processor: failed {len(failed_keys)} keys")

            except Exception as e:
                self.logger.error(f"TX processor tick failed: {e}", exc_info=True)
            finally:
                await asyncio.sleep(interval_s)

    async def _run_claim_reaper_periodically(self):
        """
        Periodically requeue/cleanup stale claims so crashed workers don't strand rows.
        Covers main work_* lanes; safe to run with many workers.
        """
        import asyncio

        period_s = int(self.config_mgr.get("fw_reaper_period_sec") or 30)
        ttl_sec = int(self.config_mgr.get("fw_claim_ttl_sec") or 180)
        max_attempts = int(self.config_mgr.get("fw_max_attempts") or 6)

        # Choose sensible default lanes per your pipeline
        lane_decode = int(self.config_mgr.get("fw_lane_decode") or 10)
        lane_tx = int(self.config_mgr.get("fw_lane_tx") or 20)
        lane_proc = int(self.config_mgr.get("fw_lane_proc") or 30)

        self.logger.info(
            "Claim reaper: every %ss, ttl=%ss, max_attempts=%s", period_s, ttl_sec, max_attempts
        )

        while self.is_running and not self.shutdown_requested:
            try:
                # work_decode need_decode
                r1 = await asyncio.to_thread(
                    self.crud.reap_stale_claims_for_state,
                    work_state="work_decode",
                    retry_to_state="need_decode",
                    ttl_seconds=ttl_sec,
                    max_attempts=max_attempts,
                    queue=lane_decode,
                )

                # work_fetch_tx need_fetch_tx
                r2 = await asyncio.to_thread(
                    self.crud.reap_stale_claims_for_state,
                    work_state="work_fetch_tx",
                    retry_to_state="need_fetch_tx",
                    ttl_seconds=ttl_sec,
                    max_attempts=max_attempts,
                    queue=lane_tx,
                )

                # work_tx_proc need_tx_proc (if you have a processing stage)
                r3 = await asyncio.to_thread(
                    self.crud.reap_stale_claims_for_state,
                    work_state="work_tx_proc",
                    retry_to_state="need_tx_proc",
                    ttl_seconds=ttl_sec,
                    max_attempts=max_attempts,
                    queue=lane_proc,
                )

                # Optional: clear any non-work stale claims
                r4 = await asyncio.to_thread(
                    self.crud.release_stale_claims_nonwork, ttl_seconds=ttl_sec
                )

                if any((r1, r2, r3, r4)):
                    self.logger.warning(
                        "Claim reaper: decode=%s tx=%s tx_proc=%s nonwork=%s (ttl=%ss)",
                        int(r1 or 0),
                        int(r2 or 0),
                        int(r3 or 0),
                        int(r4 or 0),
                        ttl_sec,
                    )
            except Exception as e:
                self.logger.error("Claim reaper iteration failed: %s", e, exc_info=True)

            await asyncio.sleep(period_s)

    async def _run_block_fetcher_periodically(
        self, provider_slug: str = "nn", worker_suffix: str = "default"
    ):
        """
        Find blocks with ScpNeedsTx=1, fetch ONLY the required txs by hash (JSON-RPC batch),
        persist tx metadata, then clear ScpNeedsTx and advance state.
        Idempotent and state-machine compliant:
          need_fetch_tx → work_fetch_tx → need_tx_proc

        Args:
            provider_slug: Provider identifier ("nn" for NowNodes, "ay" for Alchemy)
            worker_suffix: Unique suffix for this worker (e.g., "nn-1", "ay-2")
        """

        import asyncio
        import uuid

        # --- local helpers ---
        def _chunked(seq, n: int):
            n = max(1, int(n or 1))
            for i in range(0, len(seq), n):
                yield seq[i : i + n]

        def _b20(addr: str | None) -> bytes | None:
            if (
                not addr
                or not isinstance(addr, str)
                or not addr.startswith("0x")
                or len(addr) != 42
            ):
                return None
            try:
                return bytes.fromhex(addr[2:])
            except Exception:
                return None

        def _h32(h: str | None) -> bytes | None:
            if not h or not isinstance(h, str) or len(h) != 66 or not h.startswith("0x"):
                return None
            try:
                return bytes.fromhex(h[2:])
            except Exception:
                return None

        interval_s = max(10, int(self.config_mgr.get("fw_blocks_fetch_s") or 60))
        write_chunk = max(50, int(self.config_mgr.get("fw_blocks_write_chunk_size") or 500))
        tx_save_chunk = int(self.config_mgr.get("fw_tx_save_chunk") or 500)
        fetch_batch = max(
            10,
            int(
                self.config_mgr.get("tx_fetch_batch_size")
                or self.config_mgr.get("fw_tx_fetch_batch_size")
                or 100
            ),
        )
        batch_size = int(self.config_mgr.get("fw_blocks_batch_size") or 100)

        self.logger.info(
            "TX worker [%s]: every %ss, block-batch=%s, clear-chunk=%s, hash-batch=%s, provider=%s",
            worker_suffix,
            interval_s,
            batch_size,
            write_chunk,
            fetch_batch,
            provider_slug,
        )

        # Map short slugs from SystemConfig to actual adapter keys/attributes
        PROVIDER_SLUG_MAP = {
            "nn": "nownodes",
            "ay": "alchemy",
        }

        # Resolve the provider adapter - FORCE specific provider
        adapter = None

        # Always define slug first
        slug = provider_slug
        # map nn/ay → nownodes/alchemy
        slug = PROVIDER_SLUG_MAP.get(slug, slug)

        # Preferred: use registry-style .get() if available
        if hasattr(self.api_facade, "get"):
            adapter = self.api_facade.get(slug)

        # Fallback: try as attribute name, e.g. self.api_facade.nownodes
        if adapter is None:
            adapter = getattr(self.api_facade, slug, None)

        if adapter is None:
            self.logger.error(
                "Provider '%s' adapter not available (resolved as '%s'); exiting",
                provider_slug,
                slug,
            )
            return

        has_batch = hasattr(adapter, "eth_getTransactionByHash_batch")
        has_single = hasattr(adapter, "get_transaction_by_hash")

        while self.is_running and not self.shutdown_requested:
            try:
                # 0) Seed BlockFetch from BlockOrder (idempotent, cheap)
                seeded = await asyncio.to_thread(self.crud.ensure_blockfetch_from_blockorder, 5000)
                if seeded:
                    self.logger.info(
                        "TX worker [%s]: Seeded %d missing BlockFetch rows from BlockOrder",
                        worker_suffix,
                        seeded,
                    )

                # 1) Which blocks need txs?
                batch_size = int(self.config_mgr.get("fw_blocks_batch_size") or 1000)
                blocks = await asyncio.to_thread(self.crud.get_blocks_to_fetch, batch_size)

                self.logger.info(
                    "TX worker [%s] selector: found %d block(s)%s",
                    worker_suffix,
                    len(blocks),
                    f" (first 5: {blocks[:5]})" if blocks else "",
                )

                if not blocks:
                    self.logger.info("TX worker [%s]: no blocks fetched this tick", worker_suffix)
                    await asyncio.sleep(interval_s)
                    continue

                # 1b) claim rows for tx fetch (need_fetch_tx → work_fetch_tx)
                # Create unique worker ID with provider suffix
                base_worker_id = (
                    getattr(self, "worker_id", None)
                    or self.config_mgr.get("worker_id")
                    or f"txw-{uuid.uuid4().hex[:8]}"
                )
                worker_id = f"{base_worker_id}-{worker_suffix}"

                # NOTE: correct signature: (worker_id, max_blocks)
                claimed_count, claimed_blocks = await asyncio.to_thread(
                    self.crud.claim_blocks_for_tx_fetch, worker_id, self.config["max_blocks"], None
                )
                self.logger.info(
                    "TX worker [%s] %s: claimed %d block(s)%s",
                    worker_suffix,
                    worker_id,
                    int(claimed_count or 0),
                    f" [{min(claimed_blocks)} - {max(claimed_blocks)}]" if claimed_blocks else "",
                )

                if hasattr(self, "metrics") and self.metrics:
                    try:
                        self.metrics.increment("tx_claim_blocks", claimed_count)
                    except Exception:
                        pass

                # If we didn't actually claim anything, there is nothing to
                # fetch/advance this tick
                if not claimed_blocks:
                    self.logger.info(
                        "TX worker [%s]: no blocks claimed this tick (found %d candidates)",
                        worker_suffix,
                        len(blocks),
                    )
                    await asyncio.sleep(interval_s)
                    continue

                # 2) Determine EXACT tx hashes needed from sidecar for the
                # claimed blocks
                blocks_sorted = sorted(set(int(b) for b in claimed_blocks))
                need_map = await asyncio.to_thread(
                    self.crud.get_needed_tx_hashes_for_blocks,
                    blocks_sorted,
                )
                # Use only blocks that actually have need (safer for the
                # advance step)
                blocks_with_need = sorted(set(int(bn) for bn in (need_map or {}).keys()))
                all_needed_hashes = sorted({h for s in (need_map or {}).values() for h in s})

                if not all_needed_hashes:
                    # Nothing to fetch; still advance to need_tx_proc so the
                    # processor can pick them up
                    target_blocks = blocks_with_need if blocks_with_need else blocks_sorted
                    if target_blocks:
                        cleared = await asyncio.to_thread(
                            self.crud.clear_needstx_flags_for_blocks,
                            target_blocks,
                        )
                        advanced = await asyncio.to_thread(
                            self.crud.advance_blocks_to_need_tx_proc,
                            target_blocks,
                        )
                        self.logger.info(
                            "TX worker [%s]: nothing to fetch; cleared=%s; advanced %d block(s) to need_tx_proc",
                            worker_suffix,
                            int(cleared or 0),
                            int(advanced or 0),
                        )
                    else:
                        self.logger.info(
                            "TX worker [%s]: no-needed-hash blocks; nothing to clear/advance",
                            worker_suffix,
                        )
                    await asyncio.sleep(interval_s)
                    continue

                # 3) Fetch ONLY those transactions by hash, then persist
                total_saved = 0
                if has_batch:
                    for chunk in _chunked(all_needed_hashes, fetch_batch):
                        try:
                            results = await adapter.eth_getTransactionByHash_batch(
                                chunk
                            )  # dict: hash -> tx
                        except Exception as e:
                            self.logger.error(
                                "TX worker [%s]: eth_getTransactionByHash_batch failed for chunk size %d: %s",
                                worker_suffix,
                                len(chunk),
                                e,
                                exc_info=True,
                            )
                            results = {}

                        to_save = []
                        for h, tx in (results or {}).items():
                            if not isinstance(tx, dict):
                                self.logger.debug(
                                    "TX worker [%s]: Batch item for %s is not a dict; skipping",
                                    worker_suffix,
                                    h,
                                )
                                continue
                            try:
                                bn = tx.get("blockNumber")
                                if not h or not bn:
                                    self.logger.debug(
                                        "TX worker [%s]: Missing hash or blockNumber for entry; skipping",
                                        worker_suffix,
                                    )
                                    continue

                                hb = _h32(h)
                                if hb is None:
                                    self.logger.warning(
                                        "TX worker [%s]: Invalid tx hash format %s; skipping",
                                        worker_suffix,
                                        h,
                                    )
                                    continue

                                fr = tx.get("from")
                                to = tx.get("to")
                                inp = tx.get("input")

                                to_save.append(
                                    {
                                        "hash": hb,
                                        "from_address": _b20(fr),
                                        "to_address": _b20(to),
                                        "input": (
                                            bytes.fromhex(inp[2:])
                                            if isinstance(inp, str) and inp.startswith("0x")
                                            else None
                                        ),
                                        "block_number": (
                                            int(bn, 16)
                                            if isinstance(bn, str) and bn.startswith("0x")
                                            else int(bn)
                                        ),
                                        "status": 1,
                                    }
                                )
                            except Exception as ex_item:
                                self.logger.warning(
                                    "TX worker [%s]: TX parse/build error for %s: %s",
                                    worker_suffix,
                                    h,
                                    ex_item,
                                )
                                continue

                        if to_save:
                            for wr in _chunked(to_save, tx_save_chunk):
                                try:
                                    self.crud.cache_transaction_metadata(wr)
                                    total_saved += len(wr)
                                except Exception as e:
                                    self.logger.error(
                                        "TX worker [%s]: cache_transaction_metadata failed for %d recs: %s",
                                        worker_suffix,
                                        len(wr),
                                        e,
                                        exc_info=True,
                                    )
                else:
                    if not has_single:
                        self.logger.error(
                            "TX worker [%s]: neither batch nor single tx-by-hash method is available",
                            worker_suffix,
                        )
                    else:
                        to_save = []
                        for h in all_needed_hashes:
                            try:
                                tx = await adapter.get_transaction_by_hash(h)
                            except Exception as e:
                                self.logger.warning(
                                    "TX worker [%s]: get_transaction_by_hash failed for %s: %s",
                                    worker_suffix,
                                    h,
                                    e,
                                )
                                continue
                            if not isinstance(tx, dict):
                                self.logger.debug(
                                    "TX worker [%s]: Single fetch for %s returned non-dict; skipping",
                                    worker_suffix,
                                    h,
                                )
                                continue
                            try:
                                bn = tx.get("blockNumber")
                                if not h or not bn:
                                    self.logger.debug(
                                        "TX worker [%s]: Missing hash or blockNumber; skipping %s",
                                        worker_suffix,
                                        h,
                                    )
                                    continue

                                hb = _h32(h)
                                if hb is None:
                                    self.logger.warning(
                                        "TX worker [%s]: Invalid tx hash format %s; skipping",
                                        worker_suffix,
                                        h,
                                    )
                                    continue

                                fr = tx.get("from")
                                to = tx.get("to")
                                inp = tx.get("input")

                                to_save.append(
                                    {
                                        "hash": hb,
                                        "from_address": _b20(fr),
                                        "to_address": _b20(to),
                                        "input": (
                                            bytes.fromhex(inp[2:])
                                            if isinstance(inp, str) and inp.startswith("0x")
                                            else None
                                        ),
                                        "block_number": (
                                            int(bn, 16)
                                            if isinstance(bn, str) and bn.startswith("0x")
                                            else int(bn)
                                        ),
                                        "status": 1,
                                    }
                                )
                            except Exception as ex_item:
                                self.logger.warning(
                                    "TX worker [%s]: TX parse/build error for %s: %s",
                                    worker_suffix,
                                    h,
                                    ex_item,
                                )
                                continue

                        if to_save:
                            for wr in _chunked(to_save, tx_save_chunk):
                                try:
                                    self.crud.cache_transaction_metadata(wr)
                                    total_saved += len(wr)
                                except Exception as e:
                                    self.logger.error(
                                        "TX worker [%s]: cache_transaction_metadata failed for %d recs: %s",
                                        worker_suffix,
                                        len(wr),
                                        e,
                                        exc_info=True,
                                    )

                # 4) Clear ScpNeedsTx and advance rows to need_tx_proc.
                # Even if no new tx rows were inserted (total_saved == 0),
                # the tx metadata may already be cached, so we still advance.
                target_blocks = blocks_with_need if blocks_with_need else blocks_sorted

                if target_blocks:
                    cleared = await asyncio.to_thread(
                        self.crud.clear_needstx_flags_for_blocks,
                        target_blocks,
                    )
                    advanced = await asyncio.to_thread(
                        self.crud.advance_blocks_to_need_tx_proc,
                        target_blocks,
                    )
                    self.logger.info(
                        "TX worker [%s]: fetched hashes=%d; stored txs=%d; cleared flags on %d; advanced %d block(s) to need_tx_proc",
                        worker_suffix,
                        len(all_needed_hashes),
                        total_saved,
                        int(cleared or 0),
                        int(advanced or 0),
                    )
                else:
                    self.logger.info(
                        "TX worker [%s]: fetched hashes=%d; stored txs=%d; but no target blocks to advance.",
                        worker_suffix,
                        len(all_needed_hashes),
                        total_saved,
                    )

            except Exception as e:
                self.logger.warning(
                    "TX worker [%s] cycle error: %s", worker_suffix, e, exc_info=True
                )

            await asyncio.sleep(interval_s)

    def _show_processing_status(self):
        """Show detailed processing status with pipeline state breakdown."""
        try:
            self.logger.info("\n" + "=" * 100)
            self.logger.info("FIND WALLET RUNNER - PROCESSING PIPELINE STATUS")
            self.logger.info("=" * 100)

            # Get overall pipeline status
            pipeline_status = self.crud.get_pipeline_status()

            # Display Queued Stages
            self.logger.info("\nðŸ“‹ QUEUED STAGES (Ready for Processing)")
            self.logger.info("-" * 100)
            self.logger.info(f"{'Stage':<25} {'Count':>12} {'Workers':>10} {'Block Range':>30}")
            self.logger.info("-" * 100)

            for stage_name, info in pipeline_status["queued_stages"].items():
                self.logger.info(
                    f"{stage_name:<25} "
                    f"{info['count']:>12,} "
                    f"{info['active_workers']:>10} "
                    f"{info['block_range']:>30}"
                )

            total_queued = pipeline_status["totals"]["queued"]
            self.logger.info(f"{'TOTAL QUEUED':<25} {total_queued:>12,}")

            # Display Active Stages
            self.logger.info("\nACTIVE STAGES (Currently Processing)")
            self.logger.info("-" * 100)
            self.logger.info(f"{'Stage':<25} {'Count':>12} {'Workers':>10} {'Oldest Claim':>30}")
            self.logger.info("-" * 100)

            for stage_name, info in pipeline_status["active_stages"].items():
                oldest = info["oldest_claim"]
                oldest_str = oldest.strftime("%Y-%m-%d %H:%M:%S") if oldest else "N/A"

                self.logger.info(
                    f"{stage_name:<25} "
                    f"{info['count']:>12,} "
                    f"{info['active_workers']:>10} "
                    f"{oldest_str:>30}"
                )

            total_active = pipeline_status["totals"]["active"]
            self.logger.info(f"{'TOTAL ACTIVE':<25} {total_active:>12,}")

            # Display Terminal Stages
            self.logger.info("\nTERMINAL STAGES (Completed/Failed/Skipped)")
            self.logger.info("-" * 100)
            self.logger.info(f"{'Stage':<25} {'Count':>12}")
            self.logger.info("-" * 100)

            for stage_name, info in pipeline_status["terminal_stages"].items():
                self.logger.info(f"{stage_name:<25} {info['count']:>12,}")

            total_terminal = pipeline_status["totals"]["terminal"]
            self.logger.info(f"{'TOTAL TERMINAL':<25} {total_terminal:>12,}")

            # Overall Statistics
            self.logger.info("\nðŸ“Š OVERALL STATISTICS")
            self.logger.info("-" * 100)
            total_logs = pipeline_status["totals"]["total_logs"]

            if total_logs > 0:
                queued_pct = (total_queued / total_logs) * 100
                active_pct = (total_active / total_logs) * 100
                terminal_pct = (total_terminal / total_logs) * 100

                self.logger.info(f"Total Logs:       {total_logs:>15,}")
                self.logger.info(f"Queued:           {total_queued:>15,}  ({queued_pct:>5.1f}%)")
                self.logger.info(f"Active:           {total_active:>15,}  ({active_pct:>5.1f}%)")
                self.logger.info(
                    f"Terminal:         {total_terminal:>15,}  ({terminal_pct:>5.1f}%)"
                )
            else:
                self.logger.info("No logs in processing pipeline")

            # Worker Activity
            self.logger.info("\nðŸ‘· WORKER ACTIVITY")
            self.logger.info("-" * 100)
            worker_stats = self.crud.get_worker_activity_stats()

            if worker_stats:
                self.logger.info(
                    f"{'Worker ID':<20} {'Claimed':>12} {'State':<20} {'Last Activity':>25}"
                )
                self.logger.info("-" * 100)

                for worker in worker_stats:
                    last_activity = worker.get("last_activity")
                    last_str = last_activity.strftime("%H:%M:%S") if last_activity else "N/A"

                    self.logger.info(
                        f"{worker['worker_id']:<20} "
                        f"{worker['claimed_count']:>12,} "
                        f"{worker['current_state']:<20} "
                        f"{last_str:>25}"
                    )
            else:
                self.logger.info("No active workers")

            # Health Warnings
            self.logger.info("\\HEALTH WARNINGS")
            self.logger.info("-" * 100)

            warnings = []

            # Check for stale claims
            stale_claims = self.crud.count_stale_claims(self.config["stale_claim_minutes"])
            if stale_claims > 0:
                warnings.append(
                    f"ðŸ”´ {stale_claims:,} stale claims detected "
                    f"(>{self.config['stale_claim_minutes']} minutes old)"
                )

            # Check for high error rate
            if total_logs > 0:
                completed = pipeline_status["terminal_stages"].get("Completed", {}).get("count", 0)
                failed = pipeline_status["terminal_stages"].get("Failed", {}).get("count", 0)

                if completed + failed > 0:
                    error_rate = (failed / (completed + failed)) * 100
                    if error_rate > 10:
                        warnings.append(f"ðŸ”´ High error rate: {error_rate:.1f}%")

            # Check for pipeline bottlenecks
            if total_queued > 0 and total_active == 0:
                warnings.append("ðŸŸ¡ No active workers processing queued logs")

            if warnings:
                for warning in warnings:
                    self.logger.info(warning)
            else:
                self.logger.info("All systems healthy")

            self.logger.info("\n" + "=" * 100 + "\n")

        except Exception as e:
            self.logger.error(f"Failed to display processing status: {e}")
            self.logger.info(f"\nError displaying status: {e}\n")

    def check_pipeline_health(self) -> Dict[str, Any]:
        """
        Perform comprehensive health check on processing pipeline.

        Returns:
            Dictionary with health status and issues
        """
        health = {
            "timestamp": datetime.now().isoformat(),
            "status": "healthy",
            "issues": [],
            "metrics": {},
        }

        try:
            # Check 1: Stale claims
            stale_minutes = self.config["stale_claim_minutes"]
            stale_count = self.crud.count_stale_claims(stale_minutes)

            health["metrics"]["stale_claims"] = stale_count

            if stale_count > 0:
                health["issues"].append(
                    {
                        "severity": "warning",
                        "type": "stale_claims",
                        "message": f"{stale_count} claims older than {stale_minutes} minutes",
                        "action": "Run cleanup_stale_claims()",
                    }
                )

            # Check 2: Error rate
            pipeline_status = self.crud.get_pipeline_status()

            completed = pipeline_status["terminal_stages"].get("Completed", {}).get("count", 0)
            failed = pipeline_status["terminal_stages"].get("Failed", {}).get("count", 0)

            if completed + failed > 0:
                error_rate = (failed / (completed + failed)) * 100
                health["metrics"]["error_rate"] = error_rate

                if error_rate > 10:
                    health["issues"].append(
                        {
                            "severity": "error",
                            "type": "high_error_rate",
                            "message": f"Error rate: {error_rate:.1f}%",
                            "action": "Investigate failed logs and retry",
                        }
                    )
                    health["status"] = "degraded"

            # Check 3: Processing velocity
            active_workers = len(self.crud.get_active_workers())
            queued = pipeline_status["totals"]["queued"]

            health["metrics"]["active_workers"] = active_workers
            health["metrics"]["queued_logs"] = queued

            if queued > 10000 and active_workers == 0:
                health["issues"].append(
                    {
                        "severity": "critical",
                        "type": "no_workers",
                        "message": f"{queued:,} queued logs but no active workers",
                        "action": "Start worker processes",
                    }
                )
                health["status"] = "unhealthy"

            # Check 4: Pipeline balance
            active = pipeline_status["totals"]["active"]

            if active > queued * 2:
                health["issues"].append(
                    {
                        "severity": "info",
                        "type": "high_active_ratio",
                        "message": "More logs in active processing than queued",
                        "action": "Consider increasing worker count",
                    }
                )

            # Set overall status
            if health["issues"]:
                severities = [issue["severity"] for issue in health["issues"]]
                if "critical" in severities:
                    health["status"] = "unhealthy"
                elif "error" in severities:
                    health["status"] = "degraded"
                elif "warning" in severities and health["status"] == "healthy":
                    health["status"] = "healthy_with_warnings"

        except Exception as e:
            health["status"] = "error"
            health["error"] = str(e)
            self.logger.error(f"Pipeline health check failed: {e}")

        return health


# =============================================================================
# CLI INTERFACE
# =============================================================================


def create_argument_parser() -> argparse.ArgumentParser:
    """Create command line argument parser."""
    parser = argparse.ArgumentParser(
        description="Find Wallet Runner - Extract wallet addresses from transaction logs",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Examples:
  python find_wallet_runner.py                    # Run with default settings
  python find_wallet_runner.py --workers 8       # Run with 8 workers
  python find_wallet_runner.py --no-sync         # Skip initial sync
  python find_wallet_runner.py --status          # Show current status
        """,
    )

    parser.add_argument(
        "--workers", "-w", type=int, help="Number of worker processes (overrides config)"
    )

    parser.add_argument(
        "--no-sync", action="store_true", default=False, help="Skip initial sync from GetTxLogs"
    )

    parser.add_argument("--status", action="store_true", help="Show current runner status and exit")

    parser.add_argument(
        "--config-check", action="store_true", help="Validate configuration and exit"
    )

    parser.add_argument(
        "--log-level",
        choices=["DEBUG", "INFO", "WARNING", "ERROR"],
        default="INFO",
        help="Set logging level",
    )

    parser.add_argument("--log-file", help="Log file path (if not specified, logs to console)")
    parser.add_argument(
        "--heartbeat-s",
        type=int,
        default=30,
        help="Emit a 'working...' heartbeat every N seconds (default 30).",
    )
    parser.add_argument("--tx-worker", action="store_true", help="Run the block/tx fetcher loop")

    parser.add_argument(
        "--quiet-work", action="store_true", help="Suppress heartbeat logs while working."
    )

    return parser


def setup_runner_logging(log_level: str, log_file: Optional[str] = None):
    """Setup logging for the runner."""
    try:
        # Create logging configuration
        log_config = {
            "level": log_level,
            "format": "%(asctime)s - %(name)s - %(levelname)s - %(message)s",
            "handlers": [],
        }

        if log_file:
            log_config["handlers"].append(
                {
                    "type": "file",
                    "filename": log_file,
                    "maxBytes": 10 * 1024 * 1024,  # 10MB
                    "backupCount": 5,
                }
            )
        else:
            log_config["handlers"].append({"type": "console"})

        # Setup logging
        LoggingManager.configure(
            level=getattr(logging, log_level.upper(), logging.INFO), file_path=log_file
        )

    except Exception as e:
        # Fallback to basic logging
        logging.basicConfig(
            level=getattr(logging, log_level, logging.INFO),
            format="%(asctime)s - %(name)s - %(levelname)s - %(message)s",
        )


async def show_status() -> int:
    import asyncio

    from enums import ScpProcessingState as PS
    from enums import StateTransitionValidator as STV

    logger.info("Find Wallet Runner Status")
    logger.info("========================================")

    db = get_database_manager(runner_name="find_wallet_runner")
    crud = FindWalletRunnerCrud(db.executor)

    # --- Build state lists for SQL IN (...) ---
    # pending/todo bucket = pending + all need_* states
    todo_states = tuple(STV.NEED_STATES | {PS.PENDING.value})
    work_states = tuple(STV.WORK_STATES)

    def _in_list(states: tuple[str, ...]) -> str:
        return ",".join(f"'{s}'" for s in states)

    todo_in = _in_list(todo_states)
    work_in = _in_list(work_states)

    # ---- Queries (enum-aligned) ----
    q_counts = f"""
        SELECT
            COUNT(*) AS scp_total,
            SUM(ScpState IN ({todo_in}))                         AS pending_logs,
            SUM(ScpState IN ({work_in}))                         AS processing_logs,
            SUM(ScpState = '{PS.COMPLETED.value}')               AS processed_logs,
            SUM(ScpState = '{PS.FAILED.value}')                  AS failed_logs,
            SUM(CASE WHEN ScpSkip = 1 THEN 1 ELSE 0 END)         AS scp_skipped
        FROM SideCarProcess
    """
    q_age = f"""
        SELECT ScpQueue,
               COALESCE(
                   TIMESTAMPDIFF(MINUTE, MIN(ScpCreatedAt), NOW()), 0
               ) AS oldest_pending_age_min
        FROM SideCarProcess
        WHERE ScpState IN ({todo_in})
        GROUP BY ScpQueue
        ORDER BY ScpQueue
    """
    q_claims = """
        SELECT COUNT(DISTINCT ScpClaimedBy) AS active_claims
        FROM SideCarProcess
        WHERE ScpClaimedBy IS NOT NULL
    """

    # ---- Run queries ----
    counts_res = db.execute_query(q_counts)
    age_res = db.execute_query(q_age)
    claims_res = db.execute_query(q_claims)

    row = counts_res.rows[0] if (counts_res and counts_res.rows) else {}

    total = int(row.get("scp_total") or 0)
    pending = int(row.get("pending_logs") or 0)
    processing = int(row.get("processing_logs") or 0)
    processed = int(row.get("processed_logs") or 0)
    failed = int(row.get("failed_logs") or 0)
    skipped = int(row.get("scp_skipped") or 0)

    logger.info(f"Total staged (SideCarProcess): {total:,}")
    logger.info(f"  Pending:     {pending:,}")
    logger.info(f"  Processing:  {processing:,}")
    logger.info(f"  Completed:   {processed:,}")
    logger.info(f"  Failed:      {failed:,}")
    logger.info(f"  Skipped:     {skipped:,}")

    # Show oldest pending age across lanes (take the max)
    oldest_age = 0
    if age_res and age_res.rows:
        try:
            oldest_age = max(int(r.get("oldest_pending_age_min") or 0) for r in age_res.rows)
        except Exception:
            oldest_age = int(age_res.rows[0].get("oldest_pending_age_min") or 0)

    claims = 0
    if claims_res and claims_res.rows:
        claims = int((claims_res.rows[0].get("active_claims") or 0))

    logger.info(f"Oldest pending age: {oldest_age} minutes")
    logger.info(f"Active claimants:   {claims}")

    return 0


def validate_configuration() -> int:
    try:
        logger.info("Validating Find Wallet Runner Configuration")
        logger.info("=" * 50)

        config_mgr = get_config_manager()
        cfg = config_mgr

        required_keys = [
            "fw_worker_count",
            "fw_batch_size_fast",
            "fw_batch_size_normal",
            "fw_confidence_threshold",
            "fw_rpc_batch_size",
        ]

        missing_keys = []
        for key in required_keys:
            value = cfg.get(key)
            if value is None:
                missing_keys.append(key)
            else:
                self.logger.debug(f"{key}: {value}")

        if missing_keys:
            self.logger.error(f"\nMissing required configuration keys: {missing_keys}")
            return 1

        self.logger.info(f"\nConfiguration validation passed")
        return 0
    except Exception as e:
        self.logger.error(f"\nRunner failed to start: {e}")
        raise


async def main() -> int:
    args = create_argument_parser().parse_args()
    setup_runner_logging(args.log_level, args.log_file)

    runner: Optional[FindWalletRunner] = None
    try:
        # Fast path: --status doesn't need the whole runner
        if args.status:
            return await show_status()

        # Create runner FIRST
        runner = FindWalletRunner(args=args)

        # Now use runner.crud
        logger.info("Initializing event heuristics...")
        # runner.crud.initialize_event_heuristics()

        # Show initial stats
        initial_stats = runner.crud.refresh_progress_stats()
        worker_count = args.workers or runner.worker_count

        logger.info("=" * 80)
        logger.info("Starting Find Wallet Runner")
        logger.info(f"   Total rows: {initial_stats['total']:,}")
        logger.info(f"   Already processed: {initial_stats['processed']:,}")
        logger.info(f"   Remaining: {initial_stats['pending']:,}")
        logger.info(f"   Errors: {initial_stats['errors']:,}")
        logger.info(f"   Workers: {worker_count}")
        logger.info("=" * 80)

        # Normal run (await because run() is async)
        return await runner.run(worker_count=(args.workers or None), enable_sync=(not args.no_sync))

    except SystemExit as e:
        return int(e.code) if isinstance(e.code, int) else 1
    except Exception as e:
        logging.getLogger(__name__).exception("Runner failed: %s", e)
        return 1
    finally:
        try:
            if runner and getattr(runner, "heartbeat", None):
                runner.heartbeat.stop()
        except Exception:
            pass


if __name__ == "__main__":
    exit_code = asyncio.run(main())
    sys.exit(exit_code)
