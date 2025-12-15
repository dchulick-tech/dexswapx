# src/dexswapx/processors/find_wallet_processor.py
"""
Implements worker processing logic with shard claiming, lane-based processing,

Key Features:
- Worker shard claiming and processing
- Processing lanes: Fast (10), Normal (20), Deep (30)
- Batch processing with configurable sizes
- State management and progress tracking
- Error handling and retry logic
- Health monitoring and metrics

Author: Enhanced DexSwapX Team
Version: 1.0.0 - Initial Implementation
"""

import random
import asyncio
import logging
import time
from datetime import datetime, timedelta
from typing import Dict, Any, List, Optional, Set, Union
from dataclasses import dataclass, field
from enum import Enum

from dexswapx.database.mysql.runners.find_wallet_runner_crud import FindWalletRunnerCrud
from dexswapx.services.find_wallet_service import FindWalletService
from dexswapx.entities.responses import ProcessingResult
from dexswapx.core.integration import get_config_manager
from dexswapx.utils.formatters import b20_to_hex, _addr_to_bytes, _addr_to_hex  # for logging
from dexswapx.entities.enums import ScpProcessingState as PS, StateTransitionValidator as STV

logger = logging.getLogger(__name__)
BytesLike = Union[bytes, bytearray, memoryview]

class ProcessingLane(Enum):
    """Processing lane definitions."""
    FAST = 10      # High-confidence events (Swap, Transfer, Mint, Burn)
    NORMAL = 20    # Unknown events, router processing
    DEEP = 30      # Trace analysis (rare)

#class ProcessingState(Enum):
#    """Processing state definitions matching DB VARCHAR values."""
#    PENDING = 'pending'        # Not 0
#   PROCESSING = 'processing'  # Not 1
#    QUEUED = 'queued'         # Not 2
#    DONE = 'done'             # Not 4
#    ERROR = 'error'           # Not 9
    
@dataclass
class WorkerStats:
    """Statistics for worker processing."""
    worker_id: str
    start_time: datetime
    addresses_processed: int = 0
    logs_processed: int = 0
    wallets_found: int = 0
    errors: int = 0
    current_address: Optional[str] = None
    last_activity: Optional[datetime] = None
    processing_rates: Dict[str, float] = field(default_factory=dict)
    
    def update_activity(self):
        """Update last activity timestamp."""
        self.last_activity = datetime.now()
    
    def calculate_rates(self) -> Dict[str, float]:
        """Calculate processing rates."""
        if not self.start_time:
            return {}
        
        elapsed = (datetime.now() - self.start_time).total_seconds()
        if elapsed <= 0:
            return {}
        
        return {
            'logs_per_second': self.logs_processed / elapsed,
            'addresses_per_hour': (self.addresses_processed / elapsed) * 3600,
            'wallets_per_hour': (self.wallets_found / elapsed) * 3600
        }

@dataclass
class ProcessingConfig:
    """Configuration for processor operations."""
    batch_size_fast: int = 1000
    batch_size_normal: int = 500
    batch_size_deep: int = 100
    claim_timeout_minutes: int = 10
    max_retries: int = 3
    retry_delay_seconds: float = 1.0
    health_check_interval: int = 60
    stats_update_interval: int = 30
    max_processing_time_minutes: int = 30

class FindWalletProcessor:
    """
    Find Wallet Processor - Worker Processing and Lane Management
    ===========================================================
    Orchestrates the wallet extraction processing with worker coordination,
    lane-based processing, and comprehensive error handling.
    """
    
    def __init__(self, worker_id: str, crud, shared_service: FindWalletService, config_manager=None):
        self.worker_id = worker_id
        self.crud = crud
        self.service = shared_service
        self.config_mgr = config_manager or get_config_manager()
        self.logger = logging.getLogger(__name__).getChild(worker_id)
        
        # Load configuration
        self.config = self._load_processing_config()
        
        # Worker management
        self.workers: Dict[str, FindWalletProcessor] = {}
        self.worker_tasks: Dict[str, asyncio.Task] = {}
        self.coordinator_stats = {
            'start_time': None,
            'total_workers_spawned': 0,
            'active_workers': 0,
            'completed_workers': 0,
            'failed_workers': 0
        }
    
        # NEW: Cleanup configuration
        self.claim_timeout_minutes = self.config_mgr.get_int('fw_claim_timeout_minutes', 30)
        self.cleanup_interval = self.config_mgr.get_int('fw_cleanup_interval_seconds', 300)
        self.last_cleanup = None        
        
        # Load configuration
        self.worker_count = self.config_mgr.get_int('fw_worker_count', 4)
        self.coordinator_interval = self.config_mgr.get_int('fw_coordinator_interval', 30)        
        # In __init__ after existing config loads:
        self.idle_shutdown_enabled = self.config_mgr.get_bool('fw_idle_shutdown_enabled', True)
        self.max_idle_checks = self.config_mgr.get_int('fw_idle_checks_before_shutdown', 3)        
        # NEW: Progress tracking
        self.last_progress_log = None
        self.progress_log_interval = self.config_mgr.get_int('fw_progress_log_interval', 30)
        self.last_stats_refresh = None
        # Load configuration for processing loop        
        self.stats_refresh_interval = self.config_mgr.get_int('fw_stats_refresh_interval', 10)
        self.min_sleep =  self.config_mgr.get_float("fw_min_sleep_s", 1.0)
        self.max_sleep = self.config_mgr.get_float("fw_max_sleep_s", 15.0)
        self.idle_sleep = self.config_mgr.get_float("fw_idle_sleep_s", 3.0)
        self.consecutive_idle_threshold = self.config_mgr.get_int("fw_idle_consecutive_threshold", 5)
        self.jitter_ratio = self.config_mgr.get_float("fw_idle_jitter_ratio", 0.25)   
        self.maintenance_every_s = self.config_mgr.get_int("fw_cleanup_interval", 300)
        # Worker state
        self.stats = WorkerStats(worker_id=worker_id, start_time=datetime.now())
        self.is_running = False
        self.current_address_claim = None
        self.last_health_check = None
        self.last_stats_update = None
        self.cycle_count = 0
        self.total_processed = 0
        self.total_wallets_found = 0
        
        # Debounce maintenance; run at most every N seconds unless forced     
        # Processing queues and priorities
        self.lane_priorities = [ProcessingLane.FAST, ProcessingLane.NORMAL, ProcessingLane.DEEP]

        
    def _load_processing_config(self) -> ProcessingConfig:
        """Load processing configuration from config manager."""
        try:
            config = ProcessingConfig(
                batch_size_fast=self.config_mgr.get_int('fw_batch_size_fast', 1000),
                batch_size_normal=self.config_mgr.get_int('fw_batch_size_normal', 500),
                batch_size_deep=self.config_mgr.get_int('fw_batch_size_deep', 100),
                claim_timeout_minutes=self.config_mgr.get_int('fw_claim_timeout_minutes', 10),
                max_retries=self.config_mgr.get_int('fw_max_retries', 3),
                retry_delay_seconds=self.config_mgr.get_float('fw_retry_delay_seconds', 1.0),
                health_check_interval=self.config_mgr.get_int('fw_health_check_interval', 60),
                stats_update_interval=self.config_mgr.get_int('fw_stats_update_interval', 30),
                max_processing_time_minutes=self.config_mgr.get_int('fw_max_processing_time_minutes', 30),
            )
            self.logger.info(
                "Loaded processing config: fast_batch=%s, normal_batch=%s, deep_batch=%s",
                config.batch_size_fast, config.batch_size_normal, config.batch_size_deep
            )
            return config
        except Exception as e:
            self.logger.warning("Failed to load config, using defaults: %s", e)
            return ProcessingConfig()
    
    async def run_processing_loop(self) -> None:
        """
        Main processing loop (complex + resilient):
          - Debounced maintenance with self-heal (queue normalize + orphan requeue)
          - Forced maintenance after repeated idle cycles
          - Exponential idle backoff with jitter
          - Optional TX-flag alignment so need_fetch_tx is always visible
    
        SystemConfig keys used (with defaults):
          fw_min_sleep_s              (default: 1.0)
          fw_max_sleep_s              (default: 15.0)
          fw_idle_sleep_s             (default: 3.0)
          fw_idle_consecutive_threshold (default: 5)  # cycles before forced maintenance
          fw_idle_jitter_ratio        (default: 0.25) # fraction of sleep used as jitter
          fw_cleanup_interval         (already present; debounce maintenance, default 300)
        """
    
        # ----------- state -----------
        self.logger.info(f"Starting processing loop for worker {self.worker_id}")
        self.is_running = True
        self.stats.start_time = datetime.now()
        self.service.worker_id = self.worker_id  # consistent claims/metrics
    
        loop_iteration = 0
        consecutive_idle = 0
        last_maintenance_at = 0.0
    
        try:
            while self.is_running:
                loop_iteration += 1
                now = asyncio.get_running_loop().time()
    
                # ---------- Try to claim work first (fast path) ----------
                try:
                    address = self._claim_next_address_shard()
                except Exception as e:
                    self.logger.error("Claim error: %s", e, exc_info=True)
                    await asyncio.sleep(2.0)
                    continue
    
                # ---------- If no work idle handling ----------
                if not address:
                    consecutive_idle += 1
    
                    # Debounced periodic maintenance
                    do_maintenance = (now - last_maintenance_at) >= self.maintenance_every_s
                    force_maintenance = consecutive_idle >= self.consecutive_idle_threshold
    
                    if do_maintenance or force_maintenance:
                        try:
                            # existing housekeeping (locks, stale releases, etc.)
                            await self._periodic_maintenance()
    
                            # Self-heal 1: normalize legacy queue values (1/2/3 10/20/30)
                            try:
                                normalized = await asyncio.to_thread(self.crud.normalize_queue_values)
                                if normalized:
                                    self.logger.warning("Maintenance: normalized %d legacy queue rows", normalized)
                            except AttributeError:
                                pass
    
                            # Self-heal 2: requeue stale/orphaned work_* rows
                            try:
                                requeued = await asyncio.to_thread(
                                    self.crud.requeue_stale_claims,
                                    self.claim_timeout_minutes
                                )
                                if isinstance(requeued, dict) and requeued.get("total", 0) > 0:
                                    self.logger.warning(
                                        "Maintenance: requeued %d orphan/stale work_* rows",
                                        requeued["total"]
                                    )
                            except AttributeError:
                                pass
    
                            # Self-heal 3 (TX visibility): align state & flag so need_fetch_tx is discoverable.
                            # Preferred: a CRUD helper that sets ScpNeedsTx=1 where ScpState='need_fetch_tx' and flag=0.
                            # This complements the primary fix you added in finalize (set_needs_tx_flag on routing).
                            if hasattr(self.crud, "align_tx_flag_with_state"):
                                fixed = await asyncio.to_thread(self.crud.align_tx_flag_with_state)
                                if fixed:
                                    self.logger.info("Maintenance: aligned TX flags for %d rows", fixed)
    
                        except Exception as e:
                            self.logger.error("Maintenance error: %s", e, exc_info=True)
                        finally:
                            last_maintenance_at = now
    
                    # Exponential backoff with jitter (bounded)
                    jitter = self.jitter_ratio * min(self.max_sleep, max(self.min_sleep, self.idle_sleep * consecutive_idle))
                    await asyncio.sleep(min(self.max_sleep, self.idle_sleep + (random.random() * jitter)))
                    continue  # loop back and try to claim again
    
                # ---------- We have work ----------
                consecutive_idle = 0
                
                self.current_address_claim = address
                self.stats.current_address = address.hex()
                self.stats.update_activity()
    
                try:
                    self.logger.debug("Processing address shard %s ...", address.hex())
                    await self._process_address_shard(address)
                    self.logger.debug("Completed processing address shard %s", address.hex())
                except Exception as e:
                    self.logger.error("Processing error: %s", e, exc_info=True)
                    self.stats.errors += 1
                    await asyncio.sleep(self.min_sleep)
                finally:
                    # Defensive release (in case _process_address_shard didn't)
                    try:
                        if self.current_address_claim is not None:
                            self.crud.release_address_shard(self.worker_id, self.current_address_claim)
                    except Exception as e:
                        self.logger.error("Failed to release address shard: %s", e, exc_info=True)
                    self.current_address_claim = None
    
                # ---------- Debounced maintenance after a successful shard (cheap) ----------
                if (now - last_maintenance_at) >= self.maintenance_every_s:
                    try:
                        await self._periodic_maintenance()
                    except Exception as e:
                        self.logger.error("Post-shard maintenance error: %s", e, exc_info=True)
                    finally:
                        last_maintenance_at = now
    
        except asyncio.CancelledError:
            self.logger.info("Processing loop cancelled")
            raise
        except KeyboardInterrupt:
            self.logger.info("Processing loop interrupted by user")
        except Exception as e:
            self.logger.error("Processing loop failed: %s", e, exc_info=True)
        finally:
            await self._cleanup_worker()
            self.logger.info("Processing loop ended for worker %s", self.worker_id)

    
    async def _periodic_maintenance(self):
        """Perform periodic maintenance tasks."""
        now = datetime.now()
        
        try:
            # Health check
            if (not self.last_health_check or 
                (now - self.last_health_check).seconds >= self.config.health_check_interval):
                await self._perform_health_check()
                self.last_health_check = now
            
            # Stats update
            if (not self.last_stats_update or 
                (now - self.last_stats_update).seconds >= self.config.stats_update_interval):
                await self._update_processing_stats()
                self.last_stats_update = now
            
            try:
                closed = await asyncio.to_thread(self.crud.finalize_decided_skips_ambient, 5000)
                if closed:
                    self.logger.warning("Maintenance: auto-closed %d decided+skipped rows", closed)
            except Exception as e:
                self.logger.error("Maintenance sweep failed: %s", e)                
            
                
        except Exception as e:
            self.logger.error(f"Periodic maintenance failed: {e}")
    
    def _claim_next_address_shard(self) -> bytes | None:
        import time
        t0 = time.perf_counter()
    
        # Remove timeout_minutes parameter - it doesn't exist in CRUD method
        addr_bin = self.crud.claim_address_shard(worker_id=self.worker_id)
        dt = time.perf_counter() - t0
    
        if not addr_bin:
            self.logger.debug("No address shard available (claim took %.3fs)", dt)
            return None
    
        self.logger.info("Claimed address shard %s in %.3fs", f"0x{addr_bin.hex()}", dt)
        return addr_bin

    async def _process_address_shard(self, address: bytes):
        """
        Process all logs for a claimed address shard.
        
        FIXED: Removed redundant finalize call since we finalize per-batch now
        """
        from datetime import datetime
        import asyncio
    
        address_start_time = datetime.now()
        address_logs_processed = 0
        
        try:
            self.logger.info(f"Processing address shard: 0x{address.hex()}")
            
            for lane in self.lane_priorities:
                self.logger.debug(f"Processing lane {lane.name} (value={lane.value})...")
                
                # Process lane - states are finalized INSIDE _process_address_lane after each batch
                processed_keys, lane_stats = await self._process_address_lane(address, lane)
                
                # NOTE: No finalize here - already done per-batch in _process_address_lane
                
                lane_logs_processed = len(processed_keys)
                self.logger.debug(f"Lane {lane.name} processed {lane_logs_processed} logs")
                address_logs_processed += lane_logs_processed
    
                # NEW: Immediately advance any 'need_fetch_tx' rows whose Block + Tx are already stored.
                # Uses your service wrapper that joins SideCarProcess Blocks Transactions.
                try:
                    advanced = await asyncio.to_thread(
                        self.service.sweep_advance_need_fetch_tx_global,
                        10000  # reasonable per-tick cap; adjust via config if desired
                    )
                    if advanced:
                        self.logger.info(
                            "Auto-advanced %d row(s) need_fetch_tx at need_tx_proc after lane %s",
                            advanced, lane.name
                        )
                    else:
                        self.logger.debug(
                            "Auto-advance found nothing to move after lane %s (likely already advanced or partial blocks)",
                            lane.name
                        )
                except Exception as e:
                    self.logger.error("Auto-advance sweep failed after lane %s: %s", lane.name, e, exc_info=True)
                
                # Timeout guard
                elapsed_min = (datetime.now() - address_start_time).total_seconds() / 60.0
                if elapsed_min > self.config.max_processing_time_minutes:
                    self.logger.warning(f"Address processing timeout reached for {address.hex()}")
                    break
            
            # Update stats
            self.stats.addresses_processed += 1
            self.stats.logs_processed += address_logs_processed
            self.stats.update_activity()
            
            self.logger.info(
                f"Completed address shard: 0x{address.hex()}, processed {address_logs_processed} logs"
            )
        
        except Exception as e:
            self.logger.error(f"Failed to process address shard {address.hex()}: {e}")
            self.stats.errors += 1
        finally:
            # Release claim (just clears worker claim, doesn't change states)
            if self.current_address_claim == address:
                try:
                    self.crud.release_address_shard(self.worker_id, address)
                    self.logger.debug(f"Released claim on address shard 0x{address.hex()}")
                finally:
                    self.current_address_claim = None
                    self.stats.current_address = None

     
    # Lines ~450-475 (AFTER - removed redundant transition)
    async def _process_address_lane(self, address: bytes, lane: ProcessingLane) -> tuple[list[int], dict]:
        """
        Process all logs for an address in a specific lane.
        
        CRITICAL FIX: Only fetch logs in 'work_decode' state to prevent
        reprocessing logs that have already been decoded and transitioned.
        
        Returns:
            processed_keys: list of ScpKey values attempted
            result_dict: aggregate result with failed/retryable keys
        """
        addr_hex = address.hex()
        all_processed_keys: list[int] = []
        all_failed_keys: set[int] = set()
        all_retryable_keys: set[int] = set()
        messages: list[str] = []
        
        total_decoded = 0
        total_wallets = 0
        
        try:
            batch_size = max(1, min(self._get_batch_size_for_lane(lane), 10_000))
            batch_num = 0
            
            while True:
                batch_num += 1
                
                # CRITICAL FIX: Only fetch logs in 'work_decode' state
                # This prevents reprocessing logs that moved to work_fetch_tx, work_tx_proc, etc.
                log_batch = self.crud.get_claimed_logs_batch(
                    address_bin=address,
                    lane=lane.value,
                    limit=batch_size,
                    worker_id=self.worker_id,
                    work_state_filter='work_decode'  # <- NEW PARAMETER
                )
                
                if not log_batch:
                    self.logger.debug(f"No more logs in work_decode state for lane {lane.name}, exiting loop")
                    break
                
                scp_keys = [int(row["ScpKey"]) for row in log_batch]
                all_processed_keys.extend(scp_keys)
                
                # Defensive check: verify logs are actually in work_decode state
                states_in_batch = {row.get('ScpState') for row in log_batch}
                if states_in_batch != {'work_decode'}:
                    self.logger.warning(
                        f"Batch contains unexpected states: {states_in_batch} (expected only work_decode). "
                        f"This indicates a state machine issue."
                    )
                
                self.logger.debug(
                    f"Batch #{batch_num}: Processing {len(scp_keys)} logs from lane {lane.name} "
                    f"(states={states_in_batch})"
                )
                # CRITICAL: Process and finalize IMMEDIATELY to prevent infinite loop
                try:
                    # Process the batch
                    result = await self.service.decode_logs_and_emit_wallets(log_batch)
                    
                    decoded = int(getattr(result, "logs_processed", 0) or 0)
                    wallets = int(getattr(result, "wallets_found", 0) or 0)
                    total_decoded += decoded
                    total_wallets += wallets
                    self.stats.logs_processed += decoded
                    self.stats.wallets_found += wallets
                    
                    # Capture failures
                    batch_failed = getattr(result, "failed_keys", None)
                    batch_retryable = getattr(result, "retryable_keys", None)
                    
                    if batch_failed:
                        all_failed_keys.update(int(k) for k in batch_failed)
                    if batch_retryable:
                        all_retryable_keys.update(int(k) for k in batch_retryable)
                    
                    # FINALIZE THIS BATCH IMMEDIATELY
                    batch_result = {
                        "failed_keys": set(batch_failed) if batch_failed else set(),
                        "retryable_keys": set(batch_retryable) if batch_retryable else set(),
                        "message": getattr(result, 'message', '')
                    }
                    
                    # Update states RIGHT NOW so next iteration doesn't return same logs
                    self._finalize_batch_states(scp_keys, batch_result)
                    
                    self.logger.debug(
                        f"Batch #{batch_num} complete: decoded={decoded}, wallets={wallets}, "
                        f"failed={len(batch_failed) if batch_failed else 0}"
                    )
                
                except Exception as e:
                    # On crash, mark batch as failed immediately
                    self.logger.error(f"Batch #{batch_num} processing failed: {e}", exc_info=True)
                    all_failed_keys.update(scp_keys)
                    messages.append(f"batch#{batch_num}: {e}")
                    
                    # FINALIZE FAILED BATCH IMMEDIATELY
                    batch_result = {
                        "failed_keys": set(scp_keys),
                        "retryable_keys": set(),
                        "message": str(e)[:240]
                    }
                    self._finalize_batch_states(scp_keys, batch_result)
            
            self.logger.info(
                f"Lane {lane.name} complete: processed {total_decoded} logs, wallets={total_wallets}, "
                f"total_keys={len(all_processed_keys)}, failed={len(all_failed_keys)}"
            )
            
            # Return aggregate result
            result_dict = {
                "failed_keys": all_failed_keys,
                "retryable_keys": all_retryable_keys,
                "message": "; ".join(messages)[:240] if messages else "",
            }
            return all_processed_keys, result_dict
        
        except Exception as e:
            self.logger.error(f"Lane processing crashed (0x{addr_hex} {lane.name}): {e}", exc_info=True)
            result_dict = {
                "failed_keys": set(all_processed_keys),
                "retryable_keys": set(),
                "message": f"lane crash: {e}"[:240],
            }
            return all_processed_keys, result_dict

    # src/dexswapx/processors/find_wallet_processor.py
    # FIXES for _finalize_batch_states method
    def _finalize_batch_states(self, scp_keys: list[int], result: dict | None):
        """
        Finalize states for a batch of processed keys.
        Idempotent + post-update audit to avoid false DRIFT alerts.
        """
        processed_keys = [int(k) for k in (scp_keys or [])]
        if not processed_keys:
            return
    
        # Resolve state constants once (works whether PS is Enum or not)
        try:
            PS_COMPLETED = PS.COMPLETED.value
            PS_PENDING = PS.PENDING.value
            PS_FAILED = PS.FAILED.value
            PS_NEED_FETCH_TX = PS.NEED_FETCH_TX.value
            PS_NEED_FETCH_TRACE = PS.NEED_FETCH_TRACE.value
        except Exception:
            PS_COMPLETED = "completed"
            PS_PENDING = "pending"
            PS_FAILED = "failed"
            PS_NEED_FETCH_TX = "need_fetch_tx"
            PS_NEED_FETCH_TRACE = "need_fetch_trace"
    
        result = result or {}
    
        # Categorize results
        failed = list({int(k) for k in result.get("failed_keys", [])})
        retry  = list({int(k) for k in result.get("retryable_keys", [])})
        succ   = [int(k) for k in processed_keys if k not in failed and k not in retry]
        success = succ  # alias used below
    
        self.logger.info(
            "finalize decode: total=%d succ=%d retry=%d fail=%d",
            len(processed_keys), len(success), len(retry), len(failed)
        )
    
        failed_set = set(failed)
        retry_set  = set(retry)
    
        # === Fetch flags for successful keys ===
        needs_map: dict[int, dict] = {}
        if success:
            try:
                ph = ",".join(["%s"] * len(success))
                sql = f"""
                    SELECT
                        ScpKey,
                        COALESCE(ScpSkip, 0)        AS ScpSkip,
                        COALESCE(ScpNeedsTx, 0)     AS ScpNeedsTx,
                        COALESCE(ScpNeedsTrace, 0)  AS ScpNeedsTrace,
                        ScpDecisionSrc,
                        ScpState,
                        ScpClaimedBy
                    FROM SideCarProcess
                    WHERE ScpKey IN ({ph})
                """
                result_obj = self.crud.executor.execute_query(sql, tuple(success))
    
                if result_obj and result_obj.rows:
                    for row in result_obj.rows:
                        key = int(row["ScpKey"])
                        needs_map[key] = {
                            "ScpSkip": int(row.get("ScpSkip", 0)),
                            "ScpNeedsTx": int(row.get("ScpNeedsTx", 0)),
                            "ScpNeedsTrace": int(row.get("ScpNeedsTrace", 0)),
                            "ScpDecisionSrc": row.get("ScpDecisionSrc"),
                            "ScpState": row.get("ScpState"),
                            "ScpClaimedBy": row.get("ScpClaimedBy"),
                        }
    
                self.logger.debug("Fetched flags for %s/%s successful keys", len(needs_map), len(success))
            except Exception as e:
                self.logger.error("Failed to fetch needs flags inline: %s", e)
                needs_map = {}
    
        # Classify by flags
        skip_keys: list[int] = []
        need_tx_keys: list[int] = []
        need_trace_keys: list[int] = []
        regular_keys: list[int] = []
    
        for key in success:
            flags = needs_map.get(key, {})
            if flags.get("ScpSkip", 0):
                skip_keys.append(key)
            elif flags.get("ScpNeedsTx", 0):
                need_tx_keys.append(key)
            elif flags.get("ScpNeedsTrace", 0):
                need_trace_keys.append(key)
            else:
                regular_keys.append(key)
    
        # Only allow completion when a decision exists
        def _decided(k: int) -> bool:
            return bool(needs_map.get(k, {}).get("ScpDecisionSrc"))
    
        skip_decided = [k for k in skip_keys if _decided(k)]
        skip_undecided = [k for k in skip_keys if not _decided(k)]
        regular_decided = [k for k in regular_keys if _decided(k)]
        regular_undecided = [k for k in regular_keys if not _decided(k)]
    
        # Complete decided + skipped
        if skip_decided:
            try:
                updated = self.crud.update_scp_processing_state(
                    skip_decided, PS_COMPLETED, self.worker_id, require_claim=False
                )
                self.logger.info("Completed %d/%d skip logs", updated, len(skip_decided))
            except Exception as e:
                self.logger.error("Failed to finalize skip logs: %s", e)
    
        # Visibility only; do not complete these
        if skip_undecided:
            self.logger.warning("Prevented completion of %s skipped-but-undecided logs", len(skip_undecided))
    
        # ----- ROUTING (idempotent, only move rows still in work_decode, release claim) -----
    
        def _route_from_work_decode(keys: list[int], to_state: str, label: str):
            if not keys:
                return 0, 0
            # Filter to only those currently in work_decode for this batch
            if needs_map:
                still_work = [k for k in keys if needs_map.get(k, {}).get("ScpState") == "work_decode"]
                already_there = len(keys) - len(still_work)
            else:
                # Fallback: attempt to move all (idempotent guard will no-op mismatches)
                still_work = list(keys)
                already_there = 0
    
            updated = 0
            if still_work:
                updated = self.crud.transition_state_idempotent(
                    scp_keys=still_work,
                    to_state=to_state,
                    allowed_from=("work_decode", "need_decode"),
                    release_claim=True,
                    needs_tx=1 if to_state == "need_fetch_tx" else None,
                    queue=10,
                )
                self.logger.info("Routed %d/%d keys to %s", updated, len(still_work), label)
        
            if already_there:
                self.logger.debug("%d keys already not in work_decode for %s", already_there, label)
        
            return updated, already_there
    
        # Route to TX / Trace
        _route_from_work_decode(need_tx_keys, PS_NEED_FETCH_TX, "TX fetch")
        _route_from_work_decode(need_trace_keys, PS_NEED_FETCH_TRACE, "trace")
    
        # Complete decided regulars only; leave undecided regulars pending
        if regular_decided:
            try:
                updated = self.crud.update_scp_processing_state(
                    regular_decided, PS_COMPLETED, self.worker_id, require_claim=False
                )
                self.logger.info("Completed %d/%d decided logs", updated, len(regular_decided))
            except Exception as e:
                self.logger.error("Failed to complete decided logs: %s", e)
    
        if regular_undecided:
            try:
                updated = self.crud.transition_state_idempotent(
                    scp_keys=regular_undecided,
                    to_state="need_fetch_tx",
                    allowed_from=("work_decode", "need_decode"),
                    release_claim=True,
                    needs_tx=1,
                    queue=10,
                )
                self.logger.info("Routed %d undecided logs to TX fetch", updated)
            except Exception as e:
                self.logger.error("Failed to route undecided logs: %s", e)
    
        # Retries pending
        if retry:
            try:
                updated = self.crud.update_scp_processing_state(
                    retry, PS_PENDING, self.worker_id, require_claim=False
                )
                self.logger.debug("Requeued %d/%d retryable logs", updated, len(retry))
            except Exception as e:
                self.logger.error("Failed to requeue logs: %s", e)
    
        # Failures
        if failed:
            try:
                msg = (result.get("message") or "processing failed")[:255]
                if hasattr(self.crud, "mark_batch_error"):
                    updated = self.crud.mark_batch_error(failed, msg, self.worker_id)
                else:
                    updated = self.crud.update_scp_processing_state(
                        failed, PS_FAILED, self.worker_id, require_claim=False
                    )
                self.logger.warning("Marked %d/%d logs as failed", updated, len(failed))
            except Exception as e:
                self.logger.error("Failed to mark failed logs: %s", e)
    
        # === POST-UPDATE AUDIT (only now is it meaningful) ===
        try:
            def _chunk(seq, n):
                for i in range(0, len(seq), n):
                    yield seq[i:i+n]
    
            state_totals: dict[str, int] = {}
            work_decode_claims = {"me": 0, "other": 0, "NULL": 0}
    
            for chunk in _chunk(processed_keys, 2000):
                ph = ",".join(["%s"] * len(chunk))
                audit_sql = f"""
                    SELECT ScpState, ScpClaimedBy, COUNT(*) as cnt
                    FROM SideCarProcess
                    WHERE ScpKey IN ({ph})
                    GROUP BY ScpState, ScpClaimedBy
                """
                part = self.crud.executor.execute_query(audit_sql, tuple(chunk))
                for r in (part.rows or []):
                    st = r["ScpState"]
                    cl = r.get("ScpClaimedBy")
                    c  = int(r["cnt"])
                    state_totals[st] = state_totals.get(st, 0) + c
                    if st == "work_decode":
                        bucket = "NULL" if cl is None else ("me" if cl == self.worker_id else "other")
                        work_decode_claims[bucket] = work_decode_claims.get(bucket, 0) + c
    
            self.logger.info("finalize audit: states=%s", state_totals)
    
            if state_totals.get("work_decode", 0) > 0:
                stuck_count = state_totals["work_decode"]
                self.logger.error(
                    "DRIFT DETECTED: %d keys remain in work_decode after finalize | claim_breakdown=%s | worker=%s",
                    stuck_count, work_decode_claims, self.worker_id
                )
                # Sample details from this batch only
                sample = processed_keys[:2000]
                ph2 = ",".join(["%s"] * len(sample))
                stuck_detail_sql = f"""
                    SELECT ScpKey, ScpClaimedBy, ScpQueue, ScpUpdatedAt
                    FROM SideCarProcess
                    WHERE ScpKey IN ({ph2}) AND ScpState = 'work_decode'
                    LIMIT 20
                """
                details = self.crud.executor.execute_query(stuck_detail_sql, tuple(sample))
                if details and details.rows:
                    self.logger.error(
                        "work_decode sample (first 5): %s",
                        [
                            {
                                "key": r["ScpKey"],
                                "claim": r.get("ScpClaimedBy"),
                                "queue": r.get("ScpQueue"),
                                "updated": r.get("ScpUpdatedAt"),
                            }
                            for r in details.rows[:5]
                        ]
                    )
        except Exception as e:
            self.logger.warning("finalize audit failed: %s", e, exc_info=True)

    
    def _get_batch_size_for_lane(self, lane: ProcessingLane) -> int:
        """Get appropriate batch size for processing lane."""
        if lane == ProcessingLane.FAST:
            return self.config.batch_size_fast
        elif lane == ProcessingLane.NORMAL:
            return self.config.batch_size_normal
        elif lane == ProcessingLane.DEEP:
            return self.config.batch_size_deep
        else:
            return self.config.batch_size_normal
    
    
    async def _perform_health_check(self) -> None:
        """Perform health check operations."""
        try:
            # Use the CRUD health method; no generic ping exists on CRUD.
            await asyncio.to_thread(self.crud.get_processing_health_stats)
            self.logger.debug("Health check passed")
        except Exception as e:
            self.logger.warning("Health check failed: %s", e)
            self.stats.errors += 1

    async def _update_processing_stats(self):
        """Update and log processing statistics."""
        try:
            # Calculate current rates
            current_rates = self.stats.calculate_rates()
            self.stats.processing_rates.update(current_rates)
            
            # Log statistics
            self.logger.info(f"Worker {self.worker_id} stats: "
                           f"addresses={self.stats.addresses_processed}, "
                           f"logs={self.stats.logs_processed}, "
                           f"wallets={self.stats.wallets_found}, "
                           f"errors={self.stats.errors}, "
                           f"rate={current_rates.get('logs_per_second', 0):.1f} logs/sec")
            
        except Exception as e:
            self.logger.error(f"Failed to update processing stats: {e}")
    
    async def _cleanup_worker(self):
        """Clean up worker state and release resources."""
        try:
            self.is_running = False
            
            # Release any active claims
            if self.current_address_claim:
                self.crud.release_address_shard(self.worker_id, self.current_address_claim)
                self.current_address_claim = None
            
            # Clear service caches
            self.service.clear_caches()
            
            # Log final statistics
            final_rates = self.stats.calculate_rates()
            self.logger.info(f"Worker {self.worker_id} final stats: "
                           f"addresses={self.stats.addresses_processed}, "
                           f"logs={self.stats.logs_processed}, "
                           f"wallets={self.stats.wallets_found}, "
                           f"errors={self.stats.errors}, "
                           f"avg_rate={final_rates.get('logs_per_second', 0):.1f} logs/sec")
            
        except Exception as e:
            self.logger.error(f"Worker cleanup failed: {e}")
    
    def stop_processing(self):
        """Signal the worker to stop processing."""
        self.logger.info(f"Stop signal received for worker {self.worker_id}")
        self.is_running = False

class ProcessorCoordinator:
    """
    Processor Coordinator - Multi-Worker Management
    =============================================
    Coordinates multiple worker processors for parallel processing.
    """
    
    def __init__(self, crud: FindWalletRunnerCrud, service: FindWalletService, 
                 config_manager=None):
        self.crud = crud
        self.service = service
        self.config_mgr = config_manager or get_config_manager()
        self.logger = logging.getLogger(__name__).getChild(self.__class__.__name__)
        
        # Worker management
        self.workers: Dict[str, FindWalletProcessor] = {}
        self.worker_tasks: Dict[str, asyncio.Task] = {}
        self.coordinator_stats = {
            'start_time': None,
            'total_workers_spawned': 0,
            'active_workers': 0,
            'completed_workers': 0,
            'failed_workers': 0
        }
        
        # ADD THESE LINES - Initialize totals tracking
        self.total_logs = 0
        self.total_wallets = 0
        self.total_errors = 0
        self.total_addresses = 0  
        
        # Core worker configuration
        self.worker_count = self.config_mgr.get_int('fw_worker_count', 4)
        self.coordinator_interval = self.config_mgr.get_int('fw_coordinator_interval', 30)
        
        # Cleanup configuration
        self.claim_timeout_minutes = self.config_mgr.get_int('fw_claim_timeout_minutes', 30)
        self.cleanup_interval = self.config_mgr.get_int('fw_cleanup_interval_seconds', 300)
        self.last_cleanup = None
        
        # Idle shutdown configuration  
        self.idle_shutdown_enabled = self.config_mgr.get_bool('fw_idle_shutdown_enabled', True)
        self.max_idle_checks = self.config_mgr.get_int('fw_idle_checks_before_shutdown', 3)
        
        # Progress tracking configuration
        self.last_progress_log = None
        self.progress_log_interval = self.config_mgr.get_int('fw_progress_log_interval', 30)
        self.last_stats_refresh = None
        self.stats_refresh_interval = self.config_mgr.get_int('fw_stats_refresh_interval', 10)
        
        self.logger.info(
            f"ProcessorCoordinator initialized: "
            f"workers={self.worker_count}, "
            f"idle_shutdown={'enabled' if self.idle_shutdown_enabled else 'disabled'}, "
            f"cleanup_interval={self.cleanup_interval}s"
        )

    def is_complete(self) -> bool:
        """
        True when all work has been completed and shutdown has been initiated.
        """
        try:
            # If you already set a flag when you initiate shutdown, prefer that
            if getattr(self, "_all_work_complete", False):
                return True
            # Otherwise infer from known counters
            total = int(getattr(self, "total_target_logs", 0) or 0)
            completed = int(getattr(self, "completed_logs", 0) or 0)
            pending = int(getattr(self, "pending_logs", 0) or 0)
            in_progress = int(getattr(self, "in_progress_logs", 0) or 0)
            failed = int(getattr(self, "failed_logs", 0) or 0)
            if total > 0:
                return (completed + failed) >= total and pending == 0 and in_progress == 0
            # fallback: rely on your No work available (3/3 checks)  turning this on
            return False
        except Exception:
            return False
    
    
    def get_coordinator_status(self) -> dict:
        """
        Lightweight status payload for UI/logs/runners.
        Includes a 'summary' section with totals your final banner needs.
        """
        now = time.time()
        
        # Get start time from coordinator_stats (stored as datetime)
        start_dt = self.coordinator_stats.get('start_time')
        if start_dt and isinstance(start_dt, datetime):
            start = start_dt.timestamp()
        else:
            start = now
        
        # Get end time (stored as timestamp if set)
        end = getattr(self, "end_time", None) or (now if not self.is_complete() else now)
        dur_s = max(0.0, end - start)
    
        total_logs = int(getattr(self, "total_logs", 0) or 0)              #  keep these up to date in your loop
        total_wallets = int(getattr(self, "total_wallets", 0) or 0)
        total_errors = int(getattr(self, "total_errors", 0) or 0)
    
        overall_rate = (total_logs / dur_s) if dur_s > 0 else 0.0
        wallets_per_hour = (total_wallets * 3600.0 / dur_s) if dur_s > 0 else 0.0
    
        # Your existing skeleton; keep and enrich it
        coord_stats = {
            "start_time": start,
            "end_time": getattr(self, "end_time", None),
            "total_workers_spawned": int(getattr(self, "total_workers_spawned", 0) or 0),
            "active_workers": int(getattr(self, "active_workers", 0) or 0),
            "completed_workers": int(getattr(self, "completed_workers", 0) or 0),
            "failed_workers": int(getattr(self, "failed_workers", 0) or 0),
            # add a couple of convenience fields
            "overall_rate": overall_rate,
            "wallets_per_hour": wallets_per_hour,
            "is_complete": self.is_complete(),
        }
    
        # Worker dictionary if you keep one; else leave empty
        workers = getattr(self, "workers", {}) if isinstance(getattr(self, "workers", {}), dict) else {}
    
        # Progress counters if you track them
        completed = int(getattr(self, "completed_logs", 0) or 0)
        total_target = int(getattr(self, "total_target_logs", 0) or 0)
        pending = int(getattr(self, "pending_logs", 0) or 0)
        in_progress = int(getattr(self, "in_progress_logs", 0) or 0)
        failed = int(getattr(self, "failed_logs", 0) or 0)
    
        return {
            "summary": {
                "total_logs_processed": total_logs,
                "total_wallets_found": total_wallets,
                "total_errors": total_errors,
                "duration_s": dur_s,
                "overall_rate": overall_rate,
                "wallets_per_hour": wallets_per_hour,
                # progress snapshot
                "completed": completed,
                "total": total_target,
                "pending": pending,
                "in_progress": in_progress,
                "failed": failed,
            },
            "coordinator_stats": coord_stats,
            "workers": workers,
        }

        
    async def start_processing(self, worker_count: Optional[int] = None) -> None:
        """
        Start coordinated processing with multiple workers.
        
        Args:
            worker_count: Number of workers to spawn (uses config default if None)
        """
        actual_worker_count = worker_count or self.worker_count
        
        self.logger.info(f"Starting coordinated processing with {actual_worker_count} workers")
        self.coordinator_stats['start_time'] = datetime.now()
        
        try:
            # Spawn workers
            for i in range(actual_worker_count):
                await self._spawn_worker(f"worker_{i+1}")
            
            # Coordinator monitoring loop
            await self._coordinator_loop()
            
        except KeyboardInterrupt:
            self.logger.info("Coordinated processing interrupted by user")
        except Exception as e:
            self.logger.error(f"Coordinated processing failed: {e}")
        finally:
            await self._shutdown_all_workers()
    
    async def _spawn_worker(self, worker_id: str) -> bool:
        """
        Spawn a new worker processor.
        
        Args:
            worker_id: Unique worker identifier
            
        Returns:
            True if worker spawned successfully
        """
        try:
            if worker_id in self.workers:
                self.logger.warning(f"Worker {worker_id} already exists")
                return False
            
            # Create worker processor
            worker = FindWalletProcessor(worker_id, self.crud, self.service, self.config_mgr)
            self.workers[worker_id] = worker
            
            # Start worker task
            task = asyncio.create_task(worker.run_processing_loop())
            self.worker_tasks[worker_id] = task
            
            self.coordinator_stats['total_workers_spawned'] += 1
            self.coordinator_stats['active_workers'] += 1
            
            self.logger.info(f"Spawned worker: {worker_id}")
            return True
            
        except Exception as e:
            self.logger.error(f"Failed to spawn worker {worker_id}: {e}")
            return False
    
    async def _coordinator_loop(self):
        """Main coordinator monitoring loop."""
        try:
            consecutive_idle_checks = 0
            max_idle_checks = self.max_idle_checks if self.idle_shutdown_enabled else 999999
            
            while self.coordinator_stats['active_workers'] > 0:
                # Monitor worker health
                await self._monitor_workers()
                
                # Log coordinator statistics
                await self._log_coordinator_stats()

                # NEW: Log global progress
                await self._log_global_progress()
                
                # Periodic cleanup of stuck claims
                await self._periodic_cleanup()
                
                # NEW: Check for completion
                is_idle = await self._check_completion()
                
                if is_idle:
                    consecutive_idle_checks += 1
                    self.logger.info(
                        f"No work available ({consecutive_idle_checks}/{max_idle_checks} checks)"
                    )
                    
                    if consecutive_idle_checks >= max_idle_checks:
                        self.logger.info("All work complete, initiating shutdown")
                        break
                else:
                    consecutive_idle_checks = 0  # Reset counter
                
                # Wait before next check
                await asyncio.sleep(self.coordinator_interval)
                
        except Exception as e:
            self.logger.error(f"Coordinator loop failed: {e}")
    
    async def _monitor_workers(self):
        """Monitor worker health and restart failed workers if needed."""
        try:
            failed_workers = []
            
            # Check each worker task
            for worker_id, task in list(self.worker_tasks.items()):
                if task.done():
                    # Worker task completed
                    try:
                        await task  # Check for exceptions
                        self.logger.info(f"Worker {worker_id} completed normally")
                    except Exception as e:
                        self.logger.error(f"Worker {worker_id} failed: {e}")
                        failed_workers.append(worker_id)
                    
                    # Clean up completed worker
                    self._cleanup_worker(worker_id)
            
            # Optionally restart failed workers (based on configuration)
            restart_failed = bool(getattr(self.config_mgr, "get_bool", self.config_mgr.get)(
                'fw_restart_failed_workers', False
            ))
            
            if restart_failed:
                for worker_id in failed_workers:
                    self.logger.info(f"Restarting failed worker: {worker_id}")
                    await self._spawn_worker(worker_id)
                    
        except Exception as e:
            self.logger.error(f"Worker monitoring failed: {e}")
    
    def _cleanup_worker(self, worker_id: str):
        """Clean up worker resources."""
        try:
            if worker_id in self.workers:
                del self.workers[worker_id]
            
            if worker_id in self.worker_tasks:
                del self.worker_tasks[worker_id]
            
            self.coordinator_stats['active_workers'] -= 1
            self.coordinator_stats['completed_workers'] += 1
            
        except Exception as e:
            self.logger.error(f"Failed to cleanup worker {worker_id}: {e}")
    

    async def _log_coordinator_stats(self):
        """Log coordinator statistics and update totals."""
        try:
            # Collect worker statistics
            total_addresses = sum(w.stats.addresses_processed for w in self.workers.values())
            total_logs = sum(w.stats.logs_processed for w in self.workers.values())
            total_wallets = sum(w.stats.wallets_found for w in self.workers.values())
            total_errors = sum(w.stats.errors for w in self.workers.values())
            
            # CRITICAL: Store as instance attributes (not just local variables!)
            self.total_addresses = total_addresses
            self.total_logs = total_logs
            self.total_wallets = total_wallets
            self.total_errors = total_errors
            
            # Calculate overall rates
            if self.coordinator_stats['start_time']:
                elapsed = (datetime.now() - self.coordinator_stats['start_time']).total_seconds()
                if elapsed > 0:
                    overall_rate = total_logs / elapsed
                else:
                    overall_rate = 0
            else:
                overall_rate = 0
            
            self.logger.info(f"Coordinator stats: "
                           f"active_workers={self.coordinator_stats['active_workers']}, "
                           f"total_addresses={total_addresses}, "
                           f"total_logs={total_logs}, "
                           f"total_wallets={total_wallets}, "
                           f"total_errors={total_errors}, "
                           f"overall_rate={overall_rate:.1f} logs/sec")
            
        except Exception as e:
            self.logger.error(f"Failed to log coordinator stats: {e}")

    async def _shutdown_all_workers(self):
        """Shutdown all workers gracefully."""
        try:
            self.logger.info("Shutting down all workers...")
            
            # CRITICAL: Capture final stats BEFORE clearing workers!
            await self._log_coordinator_stats()
            
            # Signal all workers to stop
            for worker in self.workers.values():
                worker.stop_processing()
            
            # Wait for all tasks to complete with timeout
            if self.worker_tasks:
                try:
                    await asyncio.wait_for(
                        asyncio.gather(*self.worker_tasks.values(), return_exceptions=True),
                        timeout=30.0
                    )
                except asyncio.TimeoutError:
                    self.logger.warning("Worker shutdown timeout, cancelling tasks")
                    for task in self.worker_tasks.values():
                        task.cancel()
            
            # Clear all workers (safe now - we already captured their stats)
            self.workers.clear()
            self.worker_tasks.clear()
            self.coordinator_stats['active_workers'] = 0
            
            self.logger.info("All workers shutdown complete")
            
        except Exception as e:
            self.logger.error(f"Failed to shutdown workers: {e}")

    async def _periodic_cleanup(self):
        """
        Periodically release stuck claims from dead workers.
        Only runs if cleanup_interval has elapsed.
        """
        try:
            now = datetime.now()
            
            # Only cleanup periodically
            if self.last_cleanup and (now - self.last_cleanup).seconds < self.cleanup_interval:
                return
            
            # Release stuck claims
            released = await asyncio.to_thread(
                self.crud.release_stuck_claims,
                self.claim_timeout_minutes
            )
            
            if released > 0:
                self.logger.warning(f"Cleanup: Released {released} stuck claims")
            
            # Requeue stale or orphaned work_* rows (NULL or old claims)
            requeued = await asyncio.to_thread(
                self.crud.requeue_stale_claims,
                self.claim_timeout_minutes
            )
            if requeued and (
                isinstance(requeued, dict) and requeued.get("total", 0) > 0
            ):
                self.logger.warning(
                    f"Cleanup: Requeued {requeued['total']} orphaned work_* rows"
                )
            
            self.last_cleanup = now
            
        except Exception as e:
            self.logger.error(f"Periodic cleanup failed: {e}")

    async def _check_completion(self) -> bool:
        """
        Check if all work is complete (no pending rows).
        
        Returns: True if idle (no work), False if work remains
        """
        try:
            pending = await asyncio.to_thread(self.crud.count_pending_rows)
            
            if pending == 0:
                self.logger.debug("No pending rows, system is idle")
                return True
            else:
                self.logger.debug(f"{pending:,} rows still pending")
                return False
                
        except Exception as e:
            self.logger.error(f"Completion check failed: {e}")
            return False  # Assume work remains on error
        

    async def _log_global_progress(self) -> None:
        """Log global progress across all workers (enum-aligned: completed/failed/work/need)."""
        now = datetime.now()
    
        # Only log periodically
        if self.last_progress_log and (now - self.last_progress_log).seconds < int(self.progress_log_interval or 0):
            return
    
        try:
            # Refresh stats periodically (expensive query in CRUD)
            should_refresh = (
                not self.last_stats_refresh
                or (now - self.last_stats_refresh).seconds >= int(self.stats_refresh_interval or 0)
            )
    
            if should_refresh:
                stats = await asyncio.to_thread(self.crud.refresh_progress_stats)
                self.last_stats_refresh = now
            else:
                stats = await asyncio.to_thread(self.crud.get_progress_stats)
    
            if not stats:
                return
    
            # CRUD returns keys aligned to new states:
            # total, processed (= completed), pending (= pending + need_*),
            # errors (= failed), in_progress (= work_*)
            total       = int(stats.get('total', 0) or 0)
            processed   = int(stats.get('processed', 0) or 0)
            pending     = int(stats.get('pending', 0) or 0)
            failed      = int(stats.get('errors', 0) or 0)        # keep key but rename for clarity
            in_progress = int(stats.get('in_progress', 0) or 0)
    
            if total > 0:
                progress_pct = (processed / total) * 100.0
    
                active_workers = 0
                try:
                    # avoid KeyError if coordinator_stats not yet set
                    active_workers = int((self.coordinator_stats or {}).get('active_workers', 0))
                except Exception:
                    active_workers = 0
    
                self.logger.info(
                    "PROGRESS: %.1f%% | Completed: %s/%s | Pending: %s | In Progress: %s | Failed: %s | Workers: %s",
                    progress_pct,
                    f"{processed:,}", f"{total:,}",
                    f"{pending:,}",
                    f"{in_progress:,}",
                    f"{failed:,}",
                    f"{active_workers:,}",
                )
            else:
                self.logger.info("Waiting for work...")
    
            self.last_progress_log = now
    
        except Exception as e:
            self.logger.error("Progress logging failed: %s", e)


    
    def snapshot(self) -> dict:
        """Lightweight current totals for UI/logging."""
        dur_s = max(0.0, (self.end_time or time.time()) - (self.start_time or time.time()))
        overall_rate = (self.total_logs / dur_s) if dur_s > 0 else 0.0
        wallets_per_hour = (self.total_wallets * 3600.0 / dur_s) if dur_s > 0 else 0.0
        return {
            "active_workers": self.active_workers,
            "total_addresses": self.total_addresses,
            "total_logs": self.total_logs,
            "total_wallets": self.total_wallets,
            "total_errors": self.total_errors,
            "duration_s": dur_s,
            "overall_rate": overall_rate,
            "wallets_per_hour": wallets_per_hour,
        }
    
