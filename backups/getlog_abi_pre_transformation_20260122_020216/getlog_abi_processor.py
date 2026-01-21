# =============================================================================
# src/dexswapx/processors/getlog_abi_processor.py
# =============================================================================
"""
GetLog ABI Processor - Enhanced with Worker Lane Isolation
=========================================================
Contains all business logic, workflow decisions, and process coordination.
Enhanced with worker lane isolation, adaptive block sizing, and fault tolerance.

Key Features:
- Worker lane isolation (no address sharing between workers)
- Enhanced session setup with chain tip validation
- Configurable address batch sizes
- Streaming data processing
- Cost-optimized bulk operations

Author: acg
Version: 3.0.0 - Complete Implementation
"""

import asyncio
import logging
import os
import random  # inside _process_assigned_address_enhanced, near other local imports
import threading
import time
from datetime import datetime

from dexswapx.core.config_interface import (
    BasicConfigAdapter,
    ConfigAdapter,
    ConfigurationInterface,
    DictConfigAdapter,
)
from dexswapx.core.integration import get_config_manager, get_database_manager
from dexswapx.database.mysql.runners.getlog_abi_runner_crud import GetLogAbiRunnerCrud
from dexswapx.services.getlog_abi_service import GetLogAbiService

logger = logging.getLogger("getlog_abi_processor")


class GetLogAbiProcessor:
    """Enhanced processor for GetLog ABI operations"""

    # Class-level lock for serializing assignment calls
    _assignment_lock = threading.Lock()

    """
    GetLog ABI Processor - Enhanced with Worker Lane Isolation
    ========================================================
    Cost-optimized processor with worker lane isolation, bulk pre-loop setup,
    adaptive block sizing, and fault-tolerant parallel processing.
    """

    def __init__(
            self,
            provider: str,
            session_id: str,
            shared_db_manager,
            config):
        """Initialize processor with enhanced configuration and lane isolation."""
        if provider not in ("NN", "AY"):
            raise ValueError("provider must be 'NN' or 'AY'")

        self.logger = logging.getLogger("getlog_abi_processor")
        self.logger.setLevel(logging.INFO)

        self.provider = provider
        self.session_id = session_id

        # Initialize dependencies with type safety
        if config is not None:
            # Create type-safe configuration adapter
            self.config = self._create_config_adapter(config)
        else:
            raw_config = get_config_manager()
            self.config = self._create_config_adapter(raw_config)

        if hasattr(
                self.config,
                "system_config") and len(
                self.config.system_config) > 0:

        if shared_db_manager:
            self.db_manager = shared_db_manager
        else:
            self.db_manager = get_database_manager(
                runner_name="getlog_abi_runner")

        self.crud = GetLogAbiRunnerCrud(self.db_manager.executor)

        # Provider weights with type safety
        self.nn_weight = self.config.get_int("ga_provider_weight_nn", 50)
        self.ay_weight = self.config.get_int("ga_provider_weight_ay", 50)
        self.provider_assign_max_rows = self.config.get_int(
            "ga_provider_assign_max_rows", 50000)

        # Initialize service after weights are set
        self.service = GetLogAbiService(self.config)

        # Validate provider configuration at startup

        # Initialize with standardized configuration access
        self.addresses_per_request = self.config.get_int(
            "ga_getlog_address_number", 5)
        self.block_step = self.config.get_int("ga_block_step", 50000)
        self.min_block_step = self.config.get_int("ga_min_block_step", 1000)
        self.max_block_step = self.config.get_int("ga_max_block_step", 100000)
        self.step_down_factor = self.config.get_float(
            "ga_step_down_factor", 0.5)
        self.step_up_factor = self.config.get_float("ga_step_up_factor", 1.2)
        self.failure_threshold = self.config.get_float(
            "ga_failure_threshold", 0.7)
        self.success_threshold = self.config.get_float(
            "ga_success_threshold", 0.95)
        self.empty_initial_probe = self.config.get_int(
            "ga_empty_initial_probe", 200000)
        self.empty_max_step = self.config.get_int("ga_empty_max_step", 500000)
        self.empty_growth_factor = self.config.get_float(
            "ga_empty_growth_factor", 2)
        self.wps_claim_batch = self.config.get_int("ga_wps_claim_batch", 50)
        self.parallel_requests = self.config.get_int(
            "ga_parallel_requests_per_worker", 2)
        self.insert_chunk_size = self.config.get_int(
            "ga_insert_chunk_size", 8000)
        self.insert_max_bytes = self.config.get_int(
            "ga_insert_max_bytes", 16777216)
        self.response_timeout = self.config.get_int(
            "ga_response_timeout_sec", 45)
        self.checkpoint_interval = self.config.get_int(
            "ga_checkpoint_interval_sec", 30)

        # Validate configuration after all attributes are set
        self._validate_processor_configuration()

        # Now safely check weights (weights are definitely set at this point)
        if self.nn_weight == 0 and self.ay_weight == 0:
            # No providers configured - remove worker allocation logic since
            # total_workers is undefined
            logger.warning(
                "⚠️ Both provider weights are 0 - no processing possible")
        elif self.ay_weight == 0:
            logger.info("🚫 AY provider disabled (weight = 0)")
        elif self.nn_weight == 0:
            logger.info("🚫 NN provider disabled (weight = 0)")
        else:
            logger.info(
                f"🔧 Both providers enabled: NN={self.nn_weight}, AY={self.ay_weight}")

        logger.info(
            f"🔧 Config weights: NN={self.nn_weight}, AY={self.ay_weight}")

        # ✅ FIXED: Consistent API stats structure that matches both patterns used in the code
        self._provider_errors = {"NN": 0, "AY": 0}
        self._last_health_check = {"NN": 0.0, "AY": 0.0}

        self._provider_health = {
            "NN": {
                "ok": True,
                "errors": 0,
                "last_error": None,
                "last_change": datetime.utcnow()},
            "AY": {
                "ok": True,
                "errors": 0,
                "last_error": None,
                "last_change": datetime.utcnow()},
        }

        self._api_stats = {
            "requests": 0,
            "errors": 0,
            "last_reset": datetime.utcnow(),
            "per_provider": {
                "NN": {"requests": 0, "errors": 0, "last_request_at": None},
                "AY": {"requests": 0, "errors": 0, "last_request_at": None},
            },
            "NN": {"calls": 0, "successes": 0, "failures": 0, "avg_response_time": 0.0},
            "AY": {"calls": 0, "successes": 0, "failures": 0, "avg_response_time": 0.0},
        }

        # Business state
        self._current_block_step = self.block_step
        self._shutdown_requested = False
        self._session_setup_complete = False
        self._chain_tip = 0

        # ❌ MISSING INITIALIZATION - ADD THESE LINES:
        self._worker_ids = []  # Initialize empty worker list
        self._workers_created = False  # Track if workers have been created

        # Performance tracking
        self._cycle_stats = {
            "api_calls": 0,
            "logs_processed": 0,
            "blocks_processed": 0,
            "failures": 0,
            "successes": 0,
        }

        # Concurrency control
        self.semaphore = asyncio.Semaphore(self.parallel_requests)

        self.logger.info(
            f"Enhanced processor initialized for provider {provider}")

        # Add this after other config initialization
        self.skip_abi_processing = self.config.get_bool(
            "ga_skip_abi_processing", True
        )  # Default to skip

        # Log ABI processing configuration (don't call async methods in
        # __init__)
        if self.skip_abi_processing:
            self.logger.info("ABI processing disabled by configuration")
        else:
            self.logger.info(
                "ABI processing enabled - will be performed during session setup")

    async def run_processing_cycle_with_lanes(
            self, *, once: bool = False) -> int:
        """
        Run enhanced processing cycle with worker lane isolation.

        CRITICAL: This processor operates in strict lanes - no address sharing.
        """
        exit_code = 0

        try:
            # === PRE-LOOP SETUP PHASE (ONCE PER SESSION) ===
            if not self._session_setup_complete:
                logger.info(
                    f"🔄 Performing session setup for provider {self.provider}")
                await self._perform_session_setup()
                self._session_setup_complete = True

            # === MAIN PROCESSING LOOP WITH LANE ISOLATION ===
            while not self._shutdown_requested:
                cycle_start = time.perf_counter()

                # Claim exclusive work batch for this worker
                success = await self._process_worker_lanes()

                if not success:
                    logger.info(
                        f"📋 No work available for provider {self.provider}")
                    if once:
                        break
                    await asyncio.sleep(10)
                    continue

                # Enhanced performance tracking and adaptive optimization
                cycle_time = time.perf_counter() - cycle_start
                self._track_enhanced_performance(cycle_time, success)

                logger.info(
                    f"📈 Cycle complete: {success} slots processed in {cycle_time:.1f}s")

                if once:
                    break

        except Exception as e:
            logger.exception(f"❌ Processing cycle failed: {e}")
            exit_code = 1

        return exit_code

    def _now_monotonic(self) -> float:
        import time

        return time.monotonic()

    # ALSO ADD this method to provide better error handling:
    def get_worker_ids(self) -> List[str]:
        """Get current worker IDs with safe initialization check."""
        if not hasattr(self, "_worker_ids") or self._worker_ids is None:
            self.logger.warning(
                "Worker IDs not yet initialized, returning empty list")
            return []
        return self._worker_ids.copy()  # Return copy to prevent external modification

    # =========================================================================
    # ENHANCED SESSION SETUP - BULK OPERATIONS FOR COST OPTIMIZATION
    # =========================================================================
    async def _refresh_all_contract_abis(self):
        """
        Always refresh ABIs for all known addresses once per session.
        Policy:
          - If ABI returns newer version -> replace
          - If ABI absent -> insert
          - If same version -> skip
          - If no data -> skip to next
        """
        if self.skip_abi_processing:
            self.logger.info(
                "Skipping ABI processing - disabled by configuration")
            return

        try:
            self.logger.info("Processing ABIs for all addresses...")
            all_addresses = self.crud.select_all_wps_addresses()
            self.logger.info(
                f"Found {len(all_addresses)} unique addresses for ABI processing")

            # Batch to respect provider/API limits
            batch_size = max(
                1, int(
                    self.config.get_int(
                        "ga_abi_batch_size", 50)))
            for i in range(0, len(all_addresses), batch_size):
                await self._process_abi_batch(all_addresses[i: i + batch_size])

            self.logger.info("ABI refresh complete")
        except Exception as e:
            self.logger.error(f"ABI processing failed: {e}")

    async def _create_session_workers(self):
        """Create workers and pre-assign WPS batches per slot."""
        try:
            # Initialize _worker_ids if not already done (defensive
            # programming)
            if not hasattr(self, "_worker_ids"):
                self._worker_ids = []

            max_workers = int(self.config.get("ga_max_workers", 5))
            nn_w = int(self.nn_weight or 0)
            ay_w = int(self.ay_weight or 0)
            total_w = max(nn_w + ay_w, 1)

            # proportional allocation that sums to max_workers
            nn_workers = round(max_workers * nn_w / total_w) if nn_w else 0
            ay_workers = max_workers - nn_workers if ay_w else 0

            # ensure at least 1 worker if a provider has nonzero weight
            if nn_w > 0 and nn_workers == 0:
                nn_workers, ay_workers = 1, max(0, max_workers - 1)
            if ay_w > 0 and ay_workers == 0 and max_workers - nn_workers > 0:
                ay_workers = 1
                nn_workers = max(0, max_workers - 1)

            workers = []
            workers_created = 0

            # AY first or NN first doesn't matter; both get appended to the
            # same list
            if ay_workers:
                for i in range(ay_workers):
                    worker_id = f"AY-{i:02d}"
                    if self.create_enhanced_worker(worker_id):
                        workers.append(worker_id)
                        workers_created += 1

            if nn_workers:
                for i in range(nn_workers):
                    worker_id = f"NN-{i:02d}"
                    if self.create_enhanced_worker(worker_id):
                        workers.append(worker_id)
                        workers_created += 1

            # persist and report
            self._worker_ids = workers
            self._workers_created = True  # Mark workers as created
            self.logger.info(f"✅ Created {workers_created} workers")

            # FIXED: Use get() method instead of direct attribute access
                self.config.get(
                    "ga_getlog_address_number",
                    2))  # e.g., 2
                self.config.get(
                    "ga_parallel_requests_per_worker",
                    2))  # e.g., 2
                self.config.get(
                    "ga_getlog_address_number",
                    5))  # e.g., 7

            # DISABLED: summary = self.crud.bulk_assign_batches(
            # session_id=self.session_id,
            # provider=self.provider,                 # 'NN' or 'AY'
            # worker_ids=workers,                     # ['NN-00', 'NN-01', 'AY-00', ...]
            # slots_per_worker=slots_per_worker,      # create N slots per worker
            # addr_per_slot=address_per_slot,          # up to K addresses per slot
            # lease_seconds=lease_seconds,            # slot lease duration
            # )
            # self.logger.info(
            # f"Pre-assigned {summary.get('assigned', 0)} addresses "
            # f"across {len(workers) * slots_per_worker} slots "
            # f"(avg ~{summary.get('avg_per_slot', 0):.2f}/slot)"

            self.logger.info(
                f"⚠️  BULK PRE-ASSIGNMENT DISABLED - Testing individual slot assignment"
            )

            return workers

        except Exception as e:
            self.logger.error(f"❌ Worker creation failed: {e}")
            # Ensure _worker_ids is at least an empty list even on failure
            if not hasattr(self, "_worker_ids"):
                self._worker_ids = []
            raise

    async def _ensure_wps_seeded_from_pools(self):
        """Ensure WPS table is seeded from Pools table."""
        try:
            self.logger.info("Seeding WPS from Pools table...")
            results = self.crud.execute_stored_procedure(
                "sp_InsertNewPoolAddresses")

            if results:
                self.logger.info(f"WPS seeding completed: {results}")
            else:
                self.logger.info("WPS seeding completed (no new addresses)")

        except Exception as e:
            self.logger.error(f"WPS seeding from Pools failed: {e}")
            # Continue processing even if seeding fails

    async def _process_abi_batch(self, addresses: List[str]):
        """Process a batch of addresses for ABI fetching."""
        for address in addresses:
            try:
                await self._fetch_and_store_abi(address)
            except Exception as e:
                self.logger.warning(f"ABI fetch failed for {address}: {e}")

    async def _fetch_and_store_abi(self, address: str):
        """Fetch ABI from Etherscan and store in ContractABIs."""
        try:
            # Use the service to fetch ABI
            abi_data = await self.service.fetch_contract_abi(address)
            if not abi_data:
                self.logger.warning(
                    f"No ABI data for {address}, marking as unavailable")
                # Use CRUD method instead of processor method
                self.crud.mark_contract_abi_unavailable(
                    address, source="etherscan")
                return

            # Store ABI using CRUD method
            updated = self.crud.upsert_contract_abi_versioned(
                address=address,
                abi_json=abi_data.get("abi_json"),
                source=abi_data.get("source", "etherscan"),
                is_verified=abi_data.get("is_verified", True),
            )

            if updated:
                self.logger.info(f"ABI stored/updated for {address}")
            else:
                self.logger.debug(f"ABI unchanged for {address}")

        except Exception as e:
            self.logger.error(f"ABI fetch/store failed for {address}: {e}")
            # Mark as unavailable on any error
            try:
                self.crud.mark_contract_abi_unavailable(
                    address, source="etherscan")
            except Exception as crud_error:
                self.logger.error(
                    f"Failed to mark ABI as unavailable for {address}: {crud_error}")

    # =========================================================================
    # WORKER LANE ISOLATION - CORE PROCESSING LOGIC
    # =========================================================================

    async def _process_worker_slot(self, worker_id: str, slot_id: int):
        self.logger.info(f"Slot {worker_id}-{slot_id} starting")


        # 1) Prefer pre-assigned rows for this worker/slot with a valid lease
        addresses = self.crud.get_worker_slot_assignments(
            worker_id=worker_id,
            slot_id=slot_id,
            limit=per_slot_limit,
        )

        # 2) If none (e.g., weight split, AY/NN imbalance, or prior slot finished),
        #    fall back to claiming a fresh batch for this slot.
        if not addresses:
            claimed = self.crud.claim_next_batch_for_slot(
                session_id=self.session_id,
                provider=self.provider,
                worker_id=worker_id,
                slot_id=slot_id,
                limit=per_slot_limit,
                lease_seconds=lease_seconds,
            )
            if not claimed:
                self.logger.warning(
                    f"No addresses available after assignment for {worker_id}-{slot_id}"
                )
                return
            addresses = claimed

        # 3) Process with periodic lease heartbeat extension
        await self._process_addresses_with_heartbeat(worker_id, slot_id, addresses)

    async def _process_addresses_with_heartbeat(
        self, worker_id: str, slot_id: int, rows: list[dict]
    ):
        """Process rows while extending the slot lease periodically."""
        heartbeat_every = max(
            5, int(
                getattr(
                    self.config, "ga_slot_heartbeat_seconds", 60)))
        last_hb = 0.0

        start = self._now_monotonic()

        for idx, row in enumerate(rows):
            now = self._now_monotonic()
            if (now - last_hb) >= heartbeat_every:
                try:
                    self.crud.update_slot_heartbeat(worker_id, slot_id)
                except Exception as e:
                    self.logger.warning(
                        f"Heartbeat failed for {worker_id}-{slot_id}: {e}")
                last_hb = now

            try:
                await self._process_single_address(worker_id, slot_id, row)
            except Exception as e:
                self.logger.error(
                    f"Address failed {row.get('WpsAddress')} on {worker_id}-{slot_id}: {e}"
                )

        duration = self._now_monotonic() - start
        self.logger.info(
            f"Slot {worker_id}-{slot_id} processed {len(rows)} rows in {duration:.2f}s"
        )

    async def _process_assigned_address(
        self, worker_id: str, slot_id: int, assignment: Dict[str, Any]
    ) -> bool:
        """
        Process a single assigned address to completion.
        Added logging: Batch/window begin-end with worker/slot prefix.
        Rows returned per window with worker/slot + begin/end.
        """
        try:
            wps_key = assignment["WpsKey"]
            address = assignment["WpsAddress"]

            # Normalize numerics (assignments may carry Decimal)
            start_floor = int(assignment.get("WpsStartBlock", 1) or 1)
            end_block = int(assignment["WpsEndBlock"])
            last_processed = int(assignment.get("WpsLastProcessedBlock") or 0)

            # Already complete?
            if last_processed >= end_block:
                self.crud.complete_worker_slot_assignment(
                    worker_id, slot_id, wps_key)
                self.crud.update_wps_completed(wps_key)
                self.logger.info(
                    f"✅ [{worker_id}-{slot_id}] {address[:10]} already completed at {end_block:,}"
                )
                return True

            row = 0
            # THIS IS THE CRITICAL LOOP THAT CONTINUES UNTIL WpsEndBlock IS
            # REACHED
            while last_processed < end_block and not self._shutdown_requested:
                start_block = max(last_processed + 1, start_floor)
                window_end = min(
                    start_block +
                    self._current_block_step -
                    1,
                    end_block)

                self.logger.info(
                    f"🧵 [{worker_id}-{slot_id}] window {start_block:,}-{window_end:,} …"
                )

                result = await self._process_address_window_optimized(
                    wps_key, address, start_block, window_end
                )

                rows = (
                    int((result or {}).get("row_count", 0))
                    if isinstance(result, dict)
                    else (
                        int(result[1])
                        if isinstance(result, (list, tuple)) and len(result) > 1
                        else 0
                    )
                )
                self.logger.info(
                    f"📦 [{worker_id}-{slot_id}] rows={rows} for {start_block:,}-{window_end:,}"
                )

                # advance even on 0 rows
                self.crud.update_wps_progress(wps_key, window_end, rows)
                last_processed = window_end

            # Loop exit without completion (shutdown or guard)
            if last_processed >= end_block:
                self.crud.complete_worker_slot_assignment(
                    worker_id, slot_id, wps_key)
                self.crud.update_wps_completed(wps_key)
                self.logger.info(
                    f"✅ [{worker_id}-{slot_id}] {address[:10]}… completed at loop tail {end_block:,}"
                )
                return True

            # On pause: release slot lease and demote status so it’s eligible
            # next cycle
            try:
                if hasattr(self.crud, "release_worker_slot_assignment"):
                    self.crud.release_worker_slot_assignment(
                        worker_id, slot_id, wps_key)
                if hasattr(self.crud, "reset_wps_to_pending_if_incomplete"):
                    # optional helper; otherwise do an UPDATE with:
                    #   WpsStatus='pending', WpsAssignedWorkerId=NULL, WpsAssignedSlot=NULL, WpsAssignedAt=NULL, WpsSlotHeartbeat=NULL
                    #   WHERE WpsKey=? AND WpsLastProcessedBlock < WpsEndBlock
                    self.crud.reset_wps_to_pending_if_incomplete(wps_key)
            except Exception as release_err:
                self.logger.warning(
                    f"Release on pause failed for WPS={wps_key}: {release_err}")

            self.logger.info(
                f"⏸️ [{worker_id}-{slot_id}] {address[:10]}… paused at {last_processed:,} (end {end_block:,}); released for next cycle"
            )
            return False

        except Exception as e:
            self.logger.error(
                f"❌ [{worker_id}-{slot_id}] Address processing failed for {assignment.get('WpsAddress','unknown')}: {e}"
            )
            return False

    async def _process_address_window_optimized(
        self, wps_key: int, address: str, start_block: int, end_block: int
    ) -> bool:
        """
        Process address window with streaming optimization.

        ENHANCED: Optimized data transport with minimal memory usage.
        """
        try:
            # Fetch logs with optimized transport
            raw_logs = await self.service.fetch_logs_with_streaming_optimization(
                self.provider, [address], start_block, end_block
            )

            if raw_logs is None:
                logger.warning(
                    f"⚠️ Failed to fetch logs for {address} blocks {start_block}-{end_block}"
                )
                return False

            if not raw_logs:
                # No logs in this window - success but no data
                return True

            # Stream process logs with minimal memory footprint
            log_count = await self._stream_process_logs(raw_logs, wps_key)

            # Update performance metrics
            self._cycle_stats["blocks_processed"] += end_block - \
                start_block + 1
            self._cycle_stats["logs_processed"] += log_count
            self._cycle_stats["api_calls"] += 1
            self._cycle_stats["successes"] += 1

            logger.debug(
                f"📊 Processed {log_count} logs for {address} blocks {start_block}-{end_block}"
            )
            return True

        except Exception as e:
            logger.error(f"❌ Window processing failed for {address}: {e}")
            self._cycle_stats["failures"] += 1
            return False

    async def _stream_process_logs(
            self, raw_logs: List[Dict[str, Any]], wps_key: int) -> int:
        """
        Stream process logs with minimal memory usage.

        ENHANCED: Streaming data pipeline for efficiency.
        """
        try:
            # Stream deduplicate logs
            unique_logs = self.service.deduplicate_logs_streaming(raw_logs)

            # Stream convert to tuples
            session_id_bytes = self.session_id.encode("utf-8")
            log_tuples = []

            for log_entry in unique_logs:
                try:
                    log_tuple = self.service.convert_log_to_db_tuple_optimized(
                        log_entry, session_id_bytes
                    )
                    if log_tuple:
                        log_tuples.append(log_tuple)
                except Exception as e:
                    logger.debug(f"Log conversion failed: {e}")
                    continue

            # Stream insert with chunking
            if log_tuples:
                inserted_count = self.crud.batch_insert_logs_chunked(
                    log_tuples, chunk_size=self.insert_chunk_size, max_bytes=self.insert_max_bytes)
                return inserted_count

            return 0

        except Exception as e:
            logger.error(f"❌ Stream processing failed: {e}")
            return 0

    # =========================================================================
    # FAST-FORWARD OPTIMIZATION
    # =========================================================================

    async def _apply_fast_forward_optimization(
        self, address: str, start_block: int, end_block: int
    ) -> int:
        """
        Apply fast-forward optimization for empty regions.

        ENHANCED: Smart skipping of empty blockchain regions.
        """
        try:
            current_probe = start_block
            probe_step = self.empty_initial_probe

            while current_probe < end_block and probe_step <= self.empty_max_step:
                probe_end = min(current_probe + probe_step, end_block)

                # Quick probe for activity
                probe_logs = await self.service.fetch_logs_with_streaming_optimization(
                    self.provider, [address], current_probe, probe_end
                )

                if probe_logs and len(probe_logs) > 0:
                    # Found activity, return current position
                    return current_probe

                # No activity, continue probing
                current_probe = probe_end + 1
                probe_step = int(probe_step * self.empty_growth_factor)

            # If we've probed everything and found no activity, return the end
            return min(current_probe, end_block)

        except Exception as e:
            logger.debug(f"Fast-forward optimization failed: {e}")
            return start_block  # Fall back to original start

    # =========================================================================
    # PERFORMANCE TRACKING AND ADAPTIVE OPTIMIZATION
    # =========================================================================

    def _track_enhanced_performance(
            self,
            cycle_time: float,
            success_count: int):
        """Track enhanced performance metrics with adaptive optimization."""
        try:
            # Update cycle statistics
            if success_count > 0:
                self._cycle_stats["successes"] += 1
            else:
                self._cycle_stats["failures"] += 1

            # Adaptive block sizing based on performance
            success_rate = self._cycle_stats["successes"] / max(
                1, self._cycle_stats["successes"] + self._cycle_stats["failures"])

            if (
                success_rate < self.failure_threshold
                and self._current_block_step > self.min_block_step
            ):
                # Too many failures, reduce block step
                old_step = self._current_block_step
                self._current_block_step = max(
                    int(self._current_block_step * self.step_down_factor), self.min_block_step
                )
                logger.info(
                    f"📉 Reduced block step: {old_step} -> {self._current_block_step} (success rate: {success_rate:.2%})"
                )

            elif (
                success_rate > self.success_threshold
                and self._current_block_step < self.max_block_step
            ):
                # High success rate, increase block step
                old_step = self._current_block_step
                self._current_block_step = min(
                    int(self._current_block_step * self.step_up_factor), self.max_block_step
                )
                logger.debug(
                    f"📈 Increased block step: {old_step} -> {self._current_block_step} (success rate: {success_rate:.2%})"
                )

        except Exception as e:
            logger.debug(f"Performance tracking failed: {e}")

    def request_graceful_shutdown(self):
        """Request graceful shutdown of the processor."""
        logger.info("🛑 Graceful shutdown requested")
        self._shutdown_requested = True

    def get_performance_stats(self) -> Dict[str, Any]:
        """Get current performance statistics."""
        total_calls = self._cycle_stats["successes"] + \
            self._cycle_stats["failures"]
        success_rate = self._cycle_stats["successes"] / max(1, total_calls)

        return {
            "current_block_step": self._current_block_step,
            "api_calls": self._cycle_stats["api_calls"],
            "successes": self._cycle_stats["successes"],
            "failures": self._cycle_stats["failures"],
            "success_rate": success_rate,
            "blocks_processed": self._cycle_stats["blocks_processed"],
            "logs_processed": self._cycle_stats["logs_processed"],
            "provider": self.provider,
            "addresses_per_request": self.addresses_per_request,
        }

    # =============================================================================
    # 1. ENHANCED: Provider Assignment in Setup
    # =============================================================================

    def setup_wps_provider_assignment(self) -> None:
        """Setup WPS provider assignment using hybrid approach."""
        try:
            # Get provider weights from configuration
            nn_weight = int(self.config.get("ga_provider_weight_nn", 50))
            ay_weight = int(self.config.get("ga_provider_weight_ay", 50))

            # Validate weights
            if nn_weight + ay_weight == 0:
                raise ValueError(
                    "Provider weights sum to zero - no processing possible")

            # Normalize weights to percentage
            total_weight = nn_weight + ay_weight
            nn_percentage = int(100 * nn_weight / total_weight)

            # Assign providers to ALL pending addresses
            assigned = self.crud.update_wps_provider_assignment(
                nn_weight=nn_percentage)
            logger.info(
                f"Assigned providers to {assigned} addresses (NN: {nn_percentage}%, AY: {100-nn_percentage}%)"
            )

            # Log distribution for verification
            distribution = self.crud.get_provider_distribution()
            logger.info(f"Provider distribution: {distribution}")

        except Exception as e:
            logger.error(f"Provider assignment failed: {e}")
            raise

    # =============================================================================
    # 2. ENHANCED: Worker Creation with Concurrency Tracking
    # =============================================================================

    def create_enhanced_worker(self, worker_id: str) -> bool:
        """
        ENHANCED: Create worker using hybrid approach (no JSON slot tracking).

        USES CRUD METHOD: insert_worker() without JSON slot tracking
        """
        try:
            # Get concurrency configuration
            concurrency_slots = int(self.config.get(
                "ga_parallel_requests_per_worker", 2))
            addresses_per_slot = int(
                self.config.get(
                    "ga_getlog_address_number", 5))

            # Create worker with basic tracking (no JSON slots)
            result = self.crud.insert_worker(
                worker_id=worker_id,
                session_id=self.session_id,
                provider=self.provider,
                pid=os.getpid(),
                concurrency_slots=concurrency_slots,
                addresses_per_slot=addresses_per_slot,
            )

            if result > 0:
                logger.info(
                    f"Created enhanced worker {worker_id} with {concurrency_slots} slots")
                return True
            else:
                logger.error(f"Failed to create worker {worker_id}")
                return False

        except Exception as e:
            logger.error(f"Worker creation failed for {worker_id}: {e}")
            return False

    # =============================================================================
    # 3. ENHANCED: Slot-Based Processing with Exclusive Assignment
    # =============================================================================
    async def _process_worker_slot_enhanced(self, slot_id: int) -> bool:
        """
        ENHANCED: Process worker slot with exclusive address assignment.

        USES NEW CRUD METHODS:
        - get_worker_slot_assignments() (for existing work)
        - assign_exclusive_addresses_to_slot() (for new work)
        - update_slot_heartbeat()
        """
        try:

            # FIXED: Use consistent worker_id format
            # NN-01, NN-02, etc. (slot_id+1)
            worker_id = f"{self.provider}-{slot_id+1:02d}"

            # Add debug call to see WPS state before processing
            self.crud.debug_wps_state(self.provider)

            # Check for existing assignments first
            current_assignments = self.crud.get_worker_slot_assignments(
                worker_id, slot_id)

            # If no existing assignments, claim new batch
            if not current_assignments:
                print(
                    f"🔍 No existing assignments, claiming new batch for {worker_id}-{slot_id}")
                self.logger.debug(
                    f"Slot {worker_id}-{slot_id} claiming new addresses...")

                try:
                    with GetLogAbiProcessor._assignment_lock:
                        current_assignments = self.crud.assign_exclusive_addresses_to_slot(
                            worker_id=worker_id,
                            slot_id=slot_id,
                            provider=self.provider,
                            batch_size=self.addresses_per_request,
                        )
                    print(
                        f"🔍 After assignment 1 : {len(current_assignments)} addresses assigned to {worker_id}-{slot_id}"
                    )

                except Exception as assign_error:
                    print(
                        f"❌ Assignment failed for {worker_id}-{slot_id}: {assign_error}")
                    self.logger.error(
                        f"Assignment failed for {worker_id}-{slot_id}: {assign_error}"
                    )
                    return False

                if not current_assignments:
                    print(
                        f"🔍 No addresses available after assignment for {worker_id}-{slot_id}")
                    self.logger.debug(
                        f"No addresses available for {worker_id}-{slot_id}")
                    return False

            # self.logger.info(f"Slot {worker_id}-{slot_id} processing {len(current_assignments)} addresses")

            # Process all assigned addresses for this slot
            processed_count = 0
            for assignment in current_assignments:
                try:
                    # Update heartbeat before processing
                    self.crud.update_slot_heartbeat(worker_id, slot_id)

                    success = await self._process_assigned_address(worker_id, slot_id, assignment)
                    if success:
                        processed_count += 1
                    else:
                        self.crud.update_wps_error(
                            wps_key=assignment["WpsKey"],
                            error_code="PROCESSING_FAILED",
                            error_message="Address processing failed in slot",
                        )
                except Exception as e:
                    self.logger.error(
                        f"Address processing failed in slot {worker_id}-{slot_id}: {e}"
                    )
                    continue

            self.logger.debug(
                f"Slot {worker_id}-{slot_id} processed {processed_count}/{len(current_assignments)} addresses"
            )
            return processed_count > 0

        except Exception as e:
            self.logger.error(f"Worker slot processing failed: {e}")
            return False

    def add_debug_info_to_runner(self):
        """Add this to the runner to get more debugging information."""

        # Before processing, check the WPS state
        if hasattr(self, "processors") and self.processors:
            first_processor = next(iter(self.processors.values()))

            self.logger.info("=== DETAILED DEBUG INFO ===")

            # Get WPS summary
            wps_summary = first_processor.crud.get_wps_status_summary()
            self.logger.info(f"WPS Status Summary: {wps_summary}")

            # Debug WPS state for the specific provider
            first_processor.crud.debug_wps_state(first_processor.provider)

            # Check if any addresses are already assigned
            check_sql = """
                SELECT COUNT(*) as assigned_count, WpsProvider, WpsAssignedWorkerId, WpsAssignedSlot
                FROM WalletProcessingState
                WHERE WpsAssignedWorkerId IS NOT NULL
                GROUP BY WpsProvider, WpsAssignedWorkerId, WpsAssignedSlot
                LIMIT 10
            """
            result = first_processor.crud.executor.execute_query(check_sql)

            if result.rows:
                self.logger.info("Existing assignments found:")
                for row in result.rows:
                    self.logger.info(
                        f"  Provider {row['WpsProvider']}: {row['assigned_count']} addresses assigned to {row['WpsAssignedWorkerId']}-{row['WpsAssignedSlot']}"
                    )
            else:
                self.logger.info("No existing assignments found")

            self.logger.info("=== END DETAILED DEBUG INFO ===")

    async def _heartbeat_loop(self, worker_id: str, slot_id: int):
        """Simple heartbeat loop."""
        while True:
            try:
                self.crud.update_slot_heartbeat(worker_id, slot_id)
                await asyncio.sleep(30)
            except asyncio.CancelledError:
                break

    def _get_current_active_slots(self, worker_id: str) -> List[int]:
        """Get current active slots for worker."""
        worker_info = self.crud.get_worker_concurrency_info(worker_id)
        return worker_info["active_slots"] if worker_info else []

    # =============================================================================
    # 4. ENHANCED: Address Processing with Progress Tracking
    # =============================================================================
    async def _process_assigned_address_enhanced(
        self,
        worker_id: str,
        slot_id: int,
        assignment: Dict[str, Any],
    ) -> bool:
        """
        Process a single WPS assignment from its last processed block up to WpsEndBlock
        in windowed chunks, persisting logs and updating WPS progress after each window.
        Keeps the slot lease (heartbeat) alive while looping and marks the WPS as
        completed when reaching end_block.
        """
        logger = getattr(self, "logger", None) or logging.getLogger(__name__)
        try:
            # --- Required fields (be defensive about missing/nulls) ---
            wps_key = int(assignment["WpsKey"])
            address = str(assignment["WpsAddress"])
            end_block = int(assignment["WpsEndBlock"])
            start_hint = int(assignment.get("WpsStartBlock") or 1)
            last_processed = int(assignment.get("WpsLastProcessedBlock") or 0)
            # --- Window sizing (bounded) ---
            max_win_default = 50_000
            min_win_default = 600
            max_win = int(
                self.config.get(
                    "nn_max_blocks_request",
                    max_win_default) or max_win_default)
            min_win = int(
                self.config.get(
                    "nn_min_blocks_request",
                    min_win_default) or min_win_default)
            # start at max within bounds
            step = max(min_win, min(max_win, max_win))

            # --- Backoff config ---
            base_backoff_s = float(
                self.config.get(
                    "nn_backoff_base",
                    0.5))  # 1s
            backoff_cap_s = float(
                self.config.get(
                    "nn_backoff_cap_s",
                    30.0))  # cap @ 30s
            jitter_s = float(
                self.config.get(
                    "nn_backoff_jitter",
                    0.5))  # ± up to 0.5s
            max_attempts = int(
                self.config.get("nn_max_retries", 6)
            )  # 6 attempts => up to ~32s (capped)
            attempts = 0

            # First block to fetch (inclusive)
            next_block = max(last_processed + 1, start_hint, 1)

            # Already complete?
            if last_processed >= end_block:
                self.crud.complete_worker_slot_assignment(
                    worker_id, slot_id, wps_key)
                self.crud.update_wps_completed(wps_key)
                return True

            while last_processed < end_block and not self._shutdown_requested:
                window_end = min(next_block + step - 1, end_block)

                # Keep lease alive for this slot
                try:
                    self.crud.update_slot_heartbeat(worker_id, slot_id)
                except Exception:
                    # Heartbeat failures should not abort processing; continue
                    # best-effort
                    pass

                # Try the window with backoff & adaptive step on repeated
                # failures
                while True:

                    self.logger.info(
                        f"🧵 [{worker_id}-{slot_id}] window {next_block:,}-{window_end:,} address {address} attempts {attempts}…"
                    )
                    try:
                        # ENHANCED: Apply fast-forward optimization to skip
                        # empty regions
                        if attempts == 0:  # Only on first attempt, not retries
                            try:
                                fast_forward_block = await self._apply_fast_forward_optimization(
                                    address=address, start_block=next_block, end_block=window_end
                                )
                                if fast_forward_block > next_block:
                                    self.logger.info(
                                        f"⚡ Fast-forward: {address} skipped {next_block:,} → {fast_forward_block:,} "
                                        f"(saved {fast_forward_block - next_block:,} blocks)")
                                    next_block = fast_forward_block
                                    window_end = min(
                                        next_block + step - 1, end_block)
                            except Exception as ff_err:
                                self.logger.debug(
                                    f"Fast-forward probe failed (continuing normally): {ff_err}"
                                )

                        # Process this window (fetch logs, persist, update counters)
                        # NOTE: We assume this helper exists already in your codebase.
                        # It should encapsulate RPC + DB persistence and return
                        # True/False.
                        ok = await self._process_address_window_optimized(
                            wps_key=wps_key,
                            address=address,
                            start_block=next_block,
                            end_block=window_end,
                        )
                    except Exception as e:
                        logger.warning(
                            f"Window RPC raised for WPS {wps_key} {next_block}-{window_end}: {e}",
                            exc_info=True,
                        )
                        ok = False

                    if ok:
                        # success: reset attempts, record progress, move to
                        # next window
                        attempts = 0
                        try:
                            self.logger.info(
                                f"UPDATE key {wps_key} window {next_block:,}-{window_end:,} "
                            )

                            self.crud.update_wps_progress(
                                wps_key=wps_key,
                                last_processed_block=window_end,
                                blocks_processed=(
                                    window_end -
                                    (last_processed or (next_block - 1))
                                ),
                                logs_count=0,  # window helper should be incrementing internal counters already
                            )
                        except Exception as e:
                            logger.debug(
                                f"WPS progress update failed for {wps_key}@{window_end}: {e}"
                            )

                        last_processed = window_end
                        break  # exit inner retry loop -> advance to next window

                    attempts += 1
                    if attempts <= max_attempts:
                        # exponential backoff with jitter
                        delay = min(base_backoff_s *
                                    (2 ** (attempts - 1)), backoff_cap_s)
                        delay += random.uniform(0.0, jitter_s)
                        await asyncio.sleep(delay)
                        continue  # retry same window

                    # Too many failures: adapt step (halve), reset attempts,
                    # and try again
                    if step > min_win:
                        new_step = max(min_win, step // 2)
                        if new_step < step:
                            logger.info(
                                f"Halving window for WPS {wps_key}: {step} -> {new_step} "
                                f"(retrying {next_block}-{min(next_block + new_step - 1, end_block)})")
                            step = new_step
                            window_end = min(next_block + step - 1, end_block)
                            attempts = 0
                            # brief pause before re-attempt with smaller window
                            await asyncio.sleep(min(base_backoff_s, 1.0))
                            continue  # retry same (smaller) window

                    # At min window and still failing after max attempts:
                    #  - Advance past this troublesome range to avoid deadlock,
                    #  - Log loudly so monitoring can flag it,
                    #  - Do NOT mark progress to preserve "missing" signal in WPS if you prefer;
                    # here we conservatively advance so the runner doesn't
                    # stall forever.
                    logger.error(
                        f"Giving up on window for WPS {wps_key} {next_block}-{window_end} "
                        f"after {attempts} attempts @ step={step}. Advancing.")
                    # Consider: emit a SystemEvents row here for later
                    # reconciliation.

                    # Advance "as if" processed to keep pipeline moving;
                    # if you prefer strictness, comment the following progress
                    # update line:
                    try:
                        self.crud.update_wps_progress(
                            wps_key=wps_key,
                            last_processed_block=window_end,
                            blocks_processed=(window_end - (last_processed or (next_block - 1))),
                            logs_count=0,
                        )
                    except Exception:
                        pass

                    last_processed = window_end
                    attempts = 0
                    break  # stop retrying this window; advance

                # Completed the assignment range?
                if last_processed >= end_block:
                    try:
                        self.crud.complete_wps_processing(wps_key)
                    except Exception as e:
                        logger.debug(
                            f"complete_wps_processing({wps_key}) raised but continuing: {e}"
                        )
                    break

                # Next window
                next_block = last_processed + 1

            return True

        except Exception as e:
            logger.error(
                f"Address processing failed for worker={worker_id} slot={slot_id}: {e}",
                exc_info=True,
            )
            return False

    # =============================================================================
    # 5. ENHANCED: Session Monitoring with New Fields
    # =============================================================================

    def log_enhanced_session_stats(self) -> None:
        """
        ENHANCED: Log comprehensive session statistics.

        USES NEW CRUD METHOD: get_session_summary()
        """
        try:
            summary = self.crud.get_session_summary(self.session_id)

            if not summary:
                logger.warning("⚠️ No session summary available")
                return

            # Extract statistics
            session_info = summary.get("session", {})
            wps_stats = summary.get("wps_stats", {})
            worker_stats = summary.get("worker_stats", {})

            # Log session overview
            logger.info(f"📊 SESSION STATS for {self.session_id}")
            logger.info(f"   Host: {session_info.get('GlsHost', 'unknown')}")
            logger.info(
                f"   Status: {session_info.get('GlsStatus', 'unknown')}")

            # Log WPS statistics
            total_addresses = wps_stats.get("total_addresses", 0)
            pending = wps_stats.get("pending_addresses", 0)
            processing = wps_stats.get("processing_addresses", 0)
            completed = wps_stats.get("completed_addresses", 0)
            total_logs = wps_stats.get("total_logs", 0)
            total_api_calls = wps_stats.get("total_api_calls", 0)
            retries = wps_stats.get("addresses_with_retries", 0)

            logger.info(
                f"   📍 Addresses: {total_addresses} total, {pending} pending, {processing} processing, {completed} completed"
            )
            logger.info(
                f"   📊 Progress: {total_logs} logs, {total_api_calls} API calls, {retries} with retries"
            )

            # Log worker statistics
            total_workers = worker_stats.get("total_workers", 0)
            active_workers = worker_stats.get("active_workers", 0)
            total_slots = worker_stats.get("total_slots", 0)
            avg_addresses = worker_stats.get("avg_addresses_per_slot", 0)

            logger.info(
                f"   👥 Workers: {active_workers}/{total_workers} active, {total_slots} total slots"
            )
            logger.info(
                f"   ⚡ Concurrency: {avg_addresses:.1f} avg addresses per slot")

            # Calculate completion percentage
            if total_addresses > 0:
                completion_pct = (completed / total_addresses) * 100
                logger.info(f"   🎯 Completion: {completion_pct:.1f}%")

        except Exception as e:
            logger.error(f"❌ Session stats logging failed: {e}")

    # =============================================================================
    # 6. ENHANCED: Error Recovery with Retry Logic
    # =============================================================================

    def handle_worker_slot_error(
            self,
            worker_id: str,
            slot_id: int,
            error: Exception) -> bool:
        """
        ENHANCED: Handle worker slot errors using hybrid approach.

        USES CRUD METHODS: get_worker_slot_assignments(), update_wps_error()
        """
        try:
            logger.error(f"Worker slot {worker_id}-{slot_id} error: {error}")

            # Get current assignments for this slot using hybrid approach
            assignments = self.crud.get_worker_slot_assignments(
                worker_id, slot_id)

            # Update error tracking for all assignments in this slot
            for assignment in assignments:
                # Use WpsKey instead of WaaWpsKey
                wps_key = assignment["WpsKey"]

                # Update error in WPS using hybrid fields
                self.crud.update_wps_error(
                    wps_key=wps_key,
                    error_code="SLOT_ERROR",
                    error_message=f"Worker slot error: {str(error)[:500]}",
                )

            # Release the slot assignments due to error
            released_count = self.crud.release_expired_slots(grace_minutes=0)
            logger.info(
                f"Released {released_count} assignments due to slot error")

            return True

        except Exception as e:
            logger.error(f"Error recovery failed: {e}")
            return False

    # =============================================================================
    # 7. ENHANCED: Worker Lifecycle Management
    # =============================================================================

    # =============================================================================
    # 8. ENHANCED: Run Once Implementation with New Architecture
    # =============================================================================
    async def run_once_enhanced(self) -> bool:
        """Enhanced single processing cycle with complete setup."""
        try:
            self.logger.info(
                f"Starting enhanced run_once for provider {self.provider}")

            # CRITICAL: Perform session setup if not already done
            if not self._session_setup_complete:
                await self._perform_session_setup()
                self._session_setup_complete = True

            # Check WPS status after setup
            wps_summary = self.crud.get_wps_status_summary()
            self.logger.info(f"WPS Status after setup: {wps_summary}")

            # Check if there are addresses for this provider
            provider_count = sum(
                item["count"]
                for item in wps_summary["status_breakdown"]
                if item.get("WpsProvider") == self.provider and item.get("WpsStatus") == "pending"
            )

            if provider_count == 0:
                self.logger.warning(
                    f"No pending addresses found for provider {self.provider}")
                return False

            self.logger.info(
                f"Found {provider_count} pending addresses for provider {self.provider}"
            )

            # Create multiple workers for this session
            print("🔥 About to call _create_session_workers()")
            try:
                await self._create_session_workers()
                print("🔥 Finished calling _create_session_workers()")
            except Exception as worker_error:
                self.logger.error(
                    f"❌ Failed to create session workers: {worker_error}")
                return False

            # GET THE ACTUAL WORKERS THAT WERE CREATED - use the safe method
            created_workers = self.get_worker_ids()

            if not created_workers:
                self.logger.error("❌ No workers were created successfully")
                return False

            self.logger.info(
                f"✅ Processing with {len(created_workers)} workers: {created_workers}"
            )

            # PROCESS EACH WORKER WITH ITS SLOTS
            tasks = []
            total_slots = 0
            concurrency_slots = int(self.config.get(
                "ga_parallel_requests_per_worker", 2))

            for worker_id in created_workers:
                # Each worker processes its own slots
                for slot_id in range(concurrency_slots):
                    task = self._process_worker_slot_with_specific_id(
                        worker_id, slot_id)
                    tasks.append(task)
                    total_slots += 1

            self.logger.info(
                f"Starting {total_slots} worker slots ({len(created_workers)} workers × {concurrency_slots} slots each)"
            )

            # Wait for all worker slots to complete
            results = await asyncio.gather(*tasks, return_exceptions=True)

            # Count successful slots and handle errors
            successful_slots = 0
            failed_slots = 0

            for i, result in enumerate(results):
                worker_idx = i // concurrency_slots
                slot_idx = i % concurrency_slots
                worker_id = (created_workers[worker_idx] if worker_idx < len(
                    created_workers) else "unknown")

                if isinstance(result, Exception):
                    self.logger.error(
                        f"Worker {worker_id} slot {slot_idx} failed: {result}")
                    self.handle_worker_slot_error(worker_id, slot_idx, result)
                    failed_slots += 1
                elif result is True:
                    successful_slots += 1
                    self.logger.info(
                        f"Worker {worker_id} slot {slot_idx} completed successfully")
                else:
                    self.logger.warning(
                        f"Worker {worker_id} slot {slot_idx} completed with no work"
                    )

            # Log session statistics
            self.log_enhanced_session_stats()

            # Update worker statuses
            for worker_id in created_workers:
                if successful_slots > 0:
                    self.crud.update_worker_status(worker_id, "completed")
                else:
                    self.crud.update_worker_status(worker_id, "failed")

            if successful_slots > 0:
                self.logger.info(
                    f"Enhanced run_once completed: {successful_slots}/{total_slots} slots successful"
                )
                return True
            else:
                self.logger.warning(
                    f"Enhanced run_once completed with no successful slots ({failed_slots} failed)"
                )
                return False

            return True

        except Exception as e:
            self.logger.error(f"Enhanced run_once failed: {e}")
            return False

    # ---------------------------------------------------------------------
    # One-shot processing of a single slot (lane) for a worker.
    # Claims a batch of WPS rows, processes a window for each, persists logs,
    # and advances WpsLastProcessedBlock / marks completed as needed.
    # Returns True if any work was done; False if nothing to do.
    # ---------------------------------------------------------------------
    async def _process_slot_once(
            self,
            worker_id: str,
            slot_id: int,
            provider: str) -> bool:
        """
        Claim a batch of WalletProcessingState rows for (worker_id, slot_id, provider),
        fetch logs in batches, store them, and update WPS progress.

        Returns:
            bool: True if at least one WPS row was processed, otherwise False.
        """
        # Calculate correct worker and slot from slot_id
        worker_num = (slot_id // self.parallel_requests) + 1
        slot_within_worker = slot_id % self.parallel_requests
        worker_id = f"{self.provider}-{worker_num:02d}"
        print(
            f"worker_id: {worker_id}, slot_id: {slot_id}, provider: {provider})")
        logger = getattr(self, "logger", None) or logging.getLogger(__name__)

        # 1) Claim a batch of addresses for this lane
        try:

            batch = self.crud.select_wps_batch(
                provider, int(self.addresses_per_request))
            if batch:
                # Claim the batch
                wps_keys = [row["WpsKey"] for row in batch]
                self.crud.update_wps_claimed(wps_keys, self.session_id)
        except Exception as e:
            logger.error(
                f"❌ Slot claim failed for {worker_id}/{slot_id} ({provider}): {e}")
            return False

        if not batch:
            logger.info(f"📋 No work available for provider {provider}")
            return False

        # 2) Group addresses by block ranges to optimize API calls
        address_groups = self._group_addresses_by_block_range(batch)

        did_work = False

        # 3) Process each group as a batch API call
        # Process each group with optimized attribution
        for group in address_groups:
            try:
                success = await self._process_address_group_batch(group, provider)
                if success:
                    did_work = True
            except Exception as e:
                self.logger.error(
                    f"Optimized batch processing failed: {e}",
                    exc_info=True)
                # Mark individual addresses as errored
                for wps in group["addresses"]:
                    self._record_wps_error(wps_key=wps["WpsKey"], err=e)

        return did_work

    def _group_addresses_by_block_range(self, batch: List[Dict]) -> List[Dict]:
        """Group addresses that can be processed in the same block range."""
        groups = []
        current_group = None

        for wps in batch:
            wps_key = int(wps["WpsKey"])
            address = wps["WpsAddress"]
            last = int(wps.get("WpsLastProcessedBlock", 0) or 0)
            startb = int(wps.get("WpsStartBlock", 1) or 1)
            endb = int(wps.get("WpsEndBlock", 0) or 0)

            # Calculate block range for this address
            from_block = max(last + 1, startb)

            # FIXED: Ensure to_block never exceeds end_block
            if endb <= 0 or from_block > endb:
                continue  # Skip addresses that are complete or invalid

            to_block = min(from_block + self._current_block_step - 1, endb)

            # Skip if window is invalid
            if from_block > to_block:
                continue

            # Group addresses with similar block ranges (within 1000 blocks)
            if (
                current_group is None or abs(
                    current_group["from_block"] -
                    from_block) > 1000 or abs(
                    current_group["to_block"] -
                    to_block) > 1000 or len(
                    current_group["addresses"]) >= self.addresses_per_request):

                if current_group:
                    groups.append(current_group)

                current_group = {
                    "from_block": from_block,
                    "to_block": to_block,
                    "addresses": []}

            current_group["addresses"].append(
                {
                    "WpsKey": wps_key,
                    "WpsAddress": address,
                    "from_block": from_block,
                    "to_block": to_block,
                    "expected_end": endb,
                }
            )

            # Update group range to encompass all addresses
            current_group["from_block"] = min(
                current_group["from_block"], from_block)
            current_group["to_block"] = max(
                current_group["to_block"], to_block)

        if current_group:
            groups.append(current_group)

        return groups

    async def _process_address_group_batch(
            self, group: Dict, provider: str) -> bool:
        """Process group with fast log attribution and atomic consistency."""
        try:
            addresses = [addr["WpsAddress"] for addr in group["addresses"]]
            from_block = group["from_block"]
            to_block = group["to_block"]

            self.logger.debug(
                f"Batch processing {len(addresses)} addresses: blocks {from_block}-{to_block}"
            )

            # Single API call for efficiency
            logs, api_calls = await self._fetch_logs_for_addresses_batch(
                provider=provider, addresses=addresses, from_block=from_block, to_block=to_block
            )

            # Fast log attribution using set lookups
            address_set = {addr.lower() for addr in addresses}
            logs_by_address = {addr.lower(): 0 for addr in addresses}

            # Single pass attribution for speed
            valid_logs = []
            for log in logs:
                log_address = log.get("address", "").lower()
                if log_address in address_set:
                    logs_by_address[log_address] += 1
                    valid_logs.append(log)

            # Atomic database transaction for consistency
            try:
                # Use transaction context if available, otherwise execute
                # directly
                if hasattr(self.crud.executor, "transaction"):
                    with self.crud.executor.transaction():
                        success = self._execute_batch_updates(
                            valid_logs, group, logs_by_address, api_calls, len(addresses))
                else:
                    success = self._execute_batch_updates(
                        valid_logs, group, logs_by_address, api_calls, len(addresses))

                if success:
                    self.logger.info(
                        f"Batch processed: {len(addresses)} addresses, {len(valid_logs)} logs, {api_calls} API calls"
                    )
                    return True
                else:
                    self.logger.error("Batch update execution failed")
                    return False

            except Exception as db_error:
                self.logger.error(
                    f"Database transaction failed, rolled back: {db_error}")
                return False

        except Exception as e:
            self.logger.error(f"Batch processing failed: {e}")
            return False

    # ------------------------ helpers (private) ------------------------

    def _safe_chain_tip(self, provider: str) -> int:
        """Try multiple service methods to get the current chain tip."""
        try:
            if hasattr(self.service, "get_chain_tip"):
                return int(self.service.get_chain_tip(provider) or 0)
            if hasattr(self.service, "get_latest_block"):
                return int(self.service.get_latest_block(provider) or 0)
            # Last resort: a static or cached value if your service exposes it
            return int(getattr(self.service, "latest_block", 0) or 0)
        except Exception:
            return 0

    async def _fetch_logs_for_address(
        self, provider: str, address: str, from_block: int, to_block: int
    ):
        """
        Call into GetLogAbiService using whatever method is available.
        Returns (logs_list, api_calls_int).
        """
        api_calls = 0
        logs = []
        try:
            # Prefer a structured API if present
            if hasattr(self.service, "fetch_logs_streaming"):
                # ✅ FIXED: Ensure address is passed as a single string, not broken into chars
                if isinstance(address, str):
                    address_list = [address]
                elif isinstance(address, (list, tuple)):
                    # If somehow it's already a list, use it as-is
                    address_list = list(address)
                else:
                    address_list = [str(address)]

                self.logger.debug(
                    f"Calling fetch_logs_streaming with address_list: {address_list}")
                result = await self.service.fetch_logs_streaming(
                    provider, address_list, from_block, to_block
                )

                # support either dict-like or tuple-like returns
                if isinstance(result, dict):
                    logs = result.get("logs", []) or []
                    api_calls = int(result.get("api_calls", 0) or 0)
                else:
                    # e.g. (logs, api_calls)
                    try:
                        logs, api_calls = result
                    except Exception:
                        logs = list(result) if result else []
                        api_calls = 0

            elif hasattr(self.service, "get_logs_for_address"):
                result = self.service.get_logs_for_address(
                    provider=provider, address=address, from_block=from_block, to_block=to_block)
                if isinstance(result, dict):
                    logs = result.get("logs", []) or []
                    api_calls = int(result.get("api_calls", 0) or 0)
                else:
                    logs = list(result) if result else []
                    api_calls = 0

            elif hasattr(self.service, "get_logs"):
                # Generic get_logs(provider, addresses, from, to) shape
                result = self.service.get_logs(
                    provider=provider,
                    addresses=[address],
                    from_block=from_block,
                    to_block=to_block)
                # Expect list of logs for the single address
                logs = result or []
                api_calls = 1

        except Exception as e:
            # Surface but don’t crash caller
            self.logger.error(
                f"❌ Streaming provider fetch failed for {provider}: {e}")

        return logs or [], api_calls

    def _persist_tx_logs(self, session_id: str, logs: list) -> int:
        """Persist logs using CRUD layer."""
        if not logs:
            print("[DEBUG] No logs to persist")
            return 0

        return self.crud.bulk_insert_get_tx_logs(session_id, logs)

    def _advance_wps_progress(
        self,
        *,
        wps_key: int,
        new_last_block: int,
        logs_count: int,
        api_calls: int,
        expected_end: int,
    ):
        """Advance WPS progress with proper boundary checking."""
        try:
            # FIXED: Never allow LastProcessedBlock to exceed EndBlock
            if hasattr(self.crud, "update_wps_progress_bounded"):
                self.crud.update_wps_progress_bounded(
                    wps_key=wps_key,
                    last_processed_block=new_last_block,
                    logs_count=int(logs_count or 0),
                    api_calls=int(api_calls or 0),
                    end_block=expected_end,
                )
            else:
                # Fallback to existing method
                self.crud.update_wps_progress(
                    wps_key=wps_key,
                    last_processed_block=(
                        min(new_last_block, expected_end) if expected_end else new_last_block
                    ),
                    logs_count=int(logs_count or 0),
                    api_calls=int(api_calls or 0),
                )

            # FIXED: Check completion with proper boundary
            if expected_end and expected_end > 0 and new_last_block >= expected_end:
                self._safe_mark_completed(wps_key)

        except Exception as e:
            self.logger.error(
                f"Progress update failed for WpsKey={wps_key}: {e}")

    def _safe_mark_completed(self, wps_key: int) -> None:
        """Mark WPS row completed without raising."""
        try:
            if hasattr(self.crud, "update_wps_completed"):
                self.crud.update_wps_completed(wps_key)
        except Exception as e:
            self.logger.error(
                f"Mark completed failed for WpsKey={wps_key}: {e}")

    def _record_wps_error(self, wps_key: int, err: Exception) -> None:
        """Optional: record last error on WPS, if your CRUD exposes such a method."""
        msg = str(err)[:1000]
        try:
            if hasattr(self.crud, "update_wps_error"):
                self.crud.update_wps_error(wps_key, msg)
        except Exception:
            # Don’t re-raise from telemetry
            pass

    async def _refresh_abis_for_all_addresses(self) -> None:
        """
        Fetch ABIs for ALL WPS addresses via Etherscan and upsert with versioning.
        - Replace when version changed
        - Insert when absent
        - Skip when same version
        - Skip gracefully if Etherscan returns no data
        """
        logger.info("🔍 Processing ABIs for all addresses...")
        addrs = self.crud.select_all_wps_addresses() or []
        if not addrs:
            logger.info("ℹ️ No addresses found for ABI processing")
            return

        # De-dup + normalize
        seen = set()
        addresses = []
        for a in addrs:
            s = str(a).strip().lower() if a else ""
            if s and s not in seen:
                seen.add(s)
                addresses.append(s)

        logger.info(
            f"📊 Found {len(addresses)} unique addresses for ABI processing")

        batch_size = int(getattr(self, "et_abi_batch_size", 50) or 50)
        pause_s = float(getattr(self, "et_abi_batch_delay_s", 1.0) or 0.0)

        for i in range(0, len(addresses), batch_size):
            batch = addresses[i: i + batch_size]
            tasks = [self._fetch_and_upsert_abi(addr) for addr in batch]
            # serial is fine too if you want to be extra nice to Etherscan:
            for t in tasks:
                await t
            if pause_s > 0:
                await asyncio.sleep(pause_s)

        logger.info("✅ ABI processing completed")

    async def _fetch_and_upsert_abi(self, address: str) -> None:
        """
        Fetch ABI via service and upsert with versioning.
        FIXED: Handle both dict and tuple return formats.
        """
        try:
            abi = await self.service.fetch_contract_abi(address)

            # Handle different return formats
            if isinstance(abi, tuple):
                # Health monitor format: (abi_json, is_verified, source,
                # version)
                abi_json, is_verified, source, version = abi
                if abi_json:
                    abi_data = {
                        "abi_json": abi_json,
                        "is_verified": is_verified,
                        "source": source or "etherscan",
                    }
                else:
                    abi_data = None
            else:
                # Service format: dict or None
                abi_data = abi

            if not abi_data or not abi_data.get("abi_json"):
                # Normal case for unverified contracts
                self.logger.debug(
                    f"No ABI data for {address}, marking as unavailable")
                if hasattr(self.crud, "mark_contract_abi_unavailable"):
                    self.crud.mark_contract_abi_unavailable(
                        address, source="etherscan")
                return

            # Store ABI
            if hasattr(self.crud, "upsert_contract_abi_versioned"):
                self.crud.upsert_contract_abi_versioned(
                    address=address,
                    abi_json=abi_data["abi_json"],
                    source=abi_data.get("source", "etherscan"),
                    is_verified=abi_data.get("is_verified", True),
                )
            elif hasattr(self.crud, "upsert_contract_abi"):
                self.crud.upsert_contract_abi(
                    address=address,
                    abi_json=abi_data["abi_json"],
                    source=abi_data.get("source", "etherscan"),
                    is_verified=abi_data.get("is_verified", True),
                )
            else:
                if hasattr(self.crud, "insert_contract_abi"):
                    self.crud.insert_contract_abi(
                        address, abi_data["abi_json"], "etherscan")

            self.logger.debug(f"✅ ABI successfully stored for {address}")

        except Exception as e:
            self.logger.warning(f"⚠️ ABI processing failed for {address}: {e}")

    def _hex_to_bytes_fast(self, hex_str: Optional[str]) -> Optional[bytes]:
        """Fast hex conversion - no validation, no padding."""
        if not hex_str:
            return b"" if hex_str == "" else None

        if hex_str.startswith("0x"):
            hex_str = hex_str[2:]

        try:
            return bytes.fromhex(hex_str)
        except BaseException:
            return None

    async def _ensure_all_abis_processed(self):
        """Fetch and persist ABIs for all WPS addresses via Etherscan."""
        try:
            logger.info("🔍 Processing ABIs for all addresses...")

            addresses = self.crud.select_all_wps_addresses()
            if not addresses:
                logger.info("ℹ️ No addresses found for ABI processing")
                return

            logger.info(
                f"📊 Found {len(addresses)} unique addresses for ABI processing")

            for addr in addresses:
                address = addr.get("WpsAddress")
                if not address:
                    continue

                try:
                    abi_json = await self.service.fetch_abi_from_etherscan(address)
                    if not abi_json:
                        logger.warning(
                            f"⚠️ No ABI data returned for {address}, skipping")
                        continue

                    # Check DB for existing ABI
                    existing = self.crud.select_contract_abi(address)
                    if not existing:
                        self.crud.insert_contract_abi(address, abi_json)
                        logger.info(f"➕ ABI inserted for {address}")
                    else:
                        existing_version = existing.get("AbiVersion")
                        new_version = self._calculate_abi_version(abi_json)
                        if new_version > existing_version:
                            self.crud.update_contract_abi(
                                address, abi_json, new_version)
                            logger.info(f"♻️ ABI updated for {address}")
                        else:
                            logger.debug(
                                f"✔️ ABI already current for {address}")

                except Exception as e:
                    logger.error(f"❌ Failed ABI fetch for {address}: {e}")
                    continue

            logger.info("✅ ABI processing completed")

        except Exception as e:
            logger.error(f"❌ ABI processing failed: {e}")

    async def process_addresses_batch(
        self, addresses: List[str], from_block: int, to_block: int
    ) -> Dict[str, Any]:
        """
        Process a specific batch of addresses for given block range.

        This method is called by the runner when specific addresses are provided
        via command line arguments.

        Args:
            addresses: List of wallet addresses to process
            from_block: Starting block number
            to_block: Ending block number

        Returns:
            Dict with processing results
        """
        start_time = time.perf_counter()

        result = {
            "processed_addresses": 0,
            "logs_fetched": 0,
            "logs_inserted": 0,
            "processing_time": 0.0,
            "errors": 0,
            "blocks_processed": 0,
            "api_calls": 0,
        }

        try:
            self.logger.info(
                f"🔄 Processing {len(addresses)} addresses: blocks {from_block}-{to_block}"
            )

            # Process addresses in groups based on our batch size
            batch_size = min(self.addresses_per_request, len(addresses))

            for i in range(0, len(addresses), batch_size):
                batch = addresses[i: i + batch_size]

                try:
                    # Fetch logs for this batch
                    logs = await self.service.fetch_logs_streaming(
                        self.provider, batch, from_block, to_block
                    )

                    result["api_calls"] += 1
                    result["processed_addresses"] += len(batch)
                    result["blocks_processed"] += to_block - from_block + 1

                    if logs:
                        result["logs_fetched"] += len(logs)

                        # Convert logs to database format and insert
                        if len(logs) > 0:
                            inserted = self.crud.bulk_insert_get_tx_logs(
                                self.session_id, logs)
                            result["logs_inserted"] += inserted

                            self.logger.info(
                                f"📊 Batch {i//batch_size + 1}: {len(batch)} addresses, {len(logs)} logs, {inserted} inserted"
                            )
                    else:
                        self.logger.debug(
                            f"📭 Batch {i//batch_size + 1}: {len(batch)} addresses, no logs found"
                        )

                except Exception as e:
                    self.logger.error(
                        f"❌ Batch processing failed for addresses {batch}: {e}")
                    result["errors"] += 1
                    continue

            result["processing_time"] = time.perf_counter() - start_time

            self.logger.info(f"✅ Address batch processing completed:")
            self.logger.info(f"   Addresses: {result['processed_addresses']}")
            self.logger.info(f"   Logs fetched: {result['logs_fetched']}")
            self.logger.info(f"   Logs inserted: {result['logs_inserted']}")
            self.logger.info(f"   API calls: {result['api_calls']}")
            self.logger.info(
                f"   Processing time: {result['processing_time']:.2f}s")

            return result

        except Exception as e:
            result["processing_time"] = time.perf_counter() - start_time
            result["errors"] += 1
            self.logger.error(f"❌ Address batch processing failed: {e}")
            return result

    async def run_processing_cycle(
            self, limit: int = 0, once: bool = False) -> Dict[str, Any]:
        """Run processing cycle for WPS addresses."""
        start_time = time.perf_counter()

        result = {
            "addresses_processed": 0,
            "total_logs_inserted": 0,
            "processing_time": 0.0,
            "errors": 0,
            "cycles_completed": 0,
        }

        try:
            self.logger.info(
                f"Starting WPS processing cycle for provider {self.provider}")

            # Continue processing until all addresses reach WpsEndBlock or
            # once=True
            while not self._shutdown_requested:
                success = await self.run_once_enhanced()

                result["cycles_completed"] += 1

                if success:
                    self.logger.info(f"WPS processing cycle completed")

                    # Check if all addresses are completed
                    pending_count = self.crud.get_pending_address_count(
                        self.provider)
                    inflight = self.crud.get_inflight_assignment_count(
                        self.provider
                    )  # NEW: counts rows with active lease
                    if pending_count == 0 and inflight == 0:
                        self.logger.info(
                            f"All addresses completed for provider {self.provider}")
                        break

                    if once:
                        self.logger.info(
                            f"Single cycle mode - exiting after one cycle")
                        break

                else:
                    self.logger.info(f"WPS processing cycle found no work")
                    if once:
                        break
                    # Wait before checking again
                    await asyncio.sleep(10)

            result["processing_time"] = time.perf_counter() - start_time
            return result

        except Exception as e:
            self.logger.error(f"Processing cycle failed: {e}")
            result["errors"] += 1
            result["processing_time"] = time.perf_counter() - start_time
            return result

    def _execute_batch_updates(
        self,
        valid_logs: List,
        group: Dict,
        logs_by_address: Dict,
        api_calls: int,
        address_count: int,
    ) -> bool:
        """Execute atomic batch updates for logs and progress."""
        try:
            # Batch insert logs first
            stored = 0
            if valid_logs:
                stored = self.crud.bulk_insert_get_tx_logs(
                    self.session_id, valid_logs)

            # Update each address with individual attribution
            for addr_info in group["addresses"]:
                address = addr_info["WpsAddress"].lower()
                individual_logs = logs_by_address.get(address, 0)
                addr_to_block = min(addr_info["to_block"], group["to_block"])

                # Calculate blocks processed for this specific address
                addr_from_block = max(
                    addr_info["from_block"], group["from_block"])
                blocks_processed = max(0, addr_to_block - addr_from_block + 1)

                success = self.crud.update_wps_progress(
                    wps_key=addr_info["WpsKey"],
                    last_processed_block=addr_to_block,
                    blocks_processed=blocks_processed,
                    logs_count=individual_logs,  # Only logs for this specific address
                )

                if not success:
                    self.logger.error(
                        f"Failed to update progress for {addr_info['WpsAddress']}")
                    return False

                self.logger.debug(
                    f"Updated {addr_info['WpsAddress']}: block {addr_to_block}, {individual_logs} logs"
                )

            return True

        except Exception as e:
            self.logger.error(f"Batch update execution failed: {e}")
            return False

    def _create_config_adapter(self, config: Any):
        """Create type-safe configuration adapter for processor."""
        # Remove the import from here since it's now at the top of the file

        if hasattr(config, "get_string") and hasattr(config, "get_int"):
            return ConfigAdapter(config)
        elif hasattr(config, "get") and callable(config.get):
            return BasicConfigAdapter(config)
        else:
            return DictConfigAdapter(config)

    def _validate_processor_configuration(self):
        """
        Validate processor configuration at startup.
        """
        errors = []
        warnings = []

        # Validate provider weights
        if self.nn_weight == 0 and self.ay_weight == 0:
            errors.append(
                "Both provider weights are 0 - no processing possible")
        elif self.nn_weight < 0 or self.ay_weight < 0:
            errors.append("Provider weights cannot be negative")
        elif self.nn_weight + self.ay_weight == 0:
            errors.append("Provider weights sum to zero")

        # Validate block step configuration
        if self.min_block_step >= self.max_block_step:
            errors.append("min_block_step must be less than max_block_step")

        if self.block_step < self.min_block_step or self.block_step > self.max_block_step:
            warnings.append(
                f"Initial block_step {self.block_step} outside min/max range")

        # Validate concurrency settings
        if self.parallel_requests <= 0:
            errors.append("parallel_requests must be positive")

        if self.addresses_per_request <= 0:
            errors.append("addresses_per_request must be positive")

        # Validate threshold settings
        if not (0 < self.failure_threshold < 1):
            errors.append("failure_threshold must be between 0 and 1")

        if not (0 < self.success_threshold < 1):
            errors.append("success_threshold must be between 0 and 1")

        if self.failure_threshold >= self.success_threshold:
            warnings.append(
                "failure_threshold should be less than success_threshold")

        # Log validation results
        if errors:
            for error in errors:
                self.logger.error(f"Configuration error: {error}")
            raise ValueError(
                f"Invalid processor configuration: {'; '.join(errors)}")

        if warnings:
            for warning in warnings:
                self.logger.warning(f"Configuration warning: {warning}")

        self.logger.info("Processor configuration validation passed")

    async def _get_and_update_chain_tip(self) -> int:
        """
        UPDATED: Get chain tip with standardized error handling and validation.
        """
        try:
            # Validate service availability first
            if not self.service:
                raise ValueError("Service not initialized")

            # Get chain tip from both providers if available
            chain_tips = {}

            if self.nn_weight > 0:
                nn_tip = await self.service.get_chain_tip_safe("NN")
                if nn_tip and nn_tip > 0:
                    chain_tips["NN"] = nn_tip

            if self.ay_weight > 0:
                ay_tip = await self.service.get_chain_tip_safe("AY")
                if ay_tip and ay_tip > 0:
                    chain_tips["AY"] = ay_tip

            # Determine best chain tip
            if not chain_tips:
                self.logger.error("No providers returned valid chain tips")

                # Check if providers are configured but failing
                validation = self.service._validate_provider_configuration()
                if not validation["valid"]:
                    error_msg = "; ".join(validation["errors"])
                    self.logger.error(
                        f"Provider configuration validation failed: {error_msg}")
                    raise RuntimeError(
                        f"Invalid provider configuration: {error_msg}")

            if len(chain_tips) == 1:
                provider, tip = next(iter(chain_tips.items()))
                self.logger.info(f"Using chain tip from {provider}: {tip:,}")
                chain_tip = tip
            else:
                # Multiple tips - use consensus or highest
                tips_list = list(chain_tips.values())
                max_tip = max(tips_list)
                min_tip = min(tips_list)

                if abs(max_tip - min_tip) <= 5:
                    # Tips are close - use highest
                    chain_tip = max_tip
                    self.logger.info(
                        f"Chain tips consistent: {chain_tips}, using {chain_tip:,}")
                else:
                    # Significant difference - warn and use highest
                    chain_tip = max_tip
                    self.logger.warning(
                        f"Chain tip mismatch: {chain_tips}, using highest: {chain_tip:,}"
                    )

            if chain_tip <= 0:
                raise ValueError(f"Invalid chain tip: {chain_tip}")

            # Update ALL WpsEndBlock values
            success = self.crud.ensure_chain_tip_updated(chain_tip)
            if not success:
                raise RuntimeError(
                    "Failed to update WPS end blocks with chain tip")

            self._chain_tip = chain_tip
            return chain_tip

        except Exception as e:
            self.logger.error(f"Chain tip update failed: {e}")
            raise

    async def _fetch_logs_for_addresses_batch(
        self, provider: str, addresses: List[str], from_block: int, to_block: int
    ) -> Tuple[List, int]:
        """
        UPDATED: Fetch logs with standardized error handling and response normalization.
        """
        api_calls = 0
        logs = []

        try:
            if hasattr(self.service, "fetch_logs_streaming"):
                self.logger.debug(
                    f"Batch fetch: {len(addresses)} addresses, blocks {from_block}-{to_block}"
                )
                result = await self.service.fetch_logs_streaming(
                    provider, addresses, from_block, to_block
                )

                # Standardized response handling
                if result is None:
                    self.logger.warning(f"Provider {provider} returned None")
                    api_calls = 1
                    logs = []
                elif isinstance(result, list):
                    logs = result
                    api_calls = 1
                elif isinstance(result, dict):
                    # Handle structured response
                    logs = result.get("logs", []) or []
                    api_calls = int(result.get("api_calls", 1) or 1)
                else:
                    # Convert other types to list
                    logs = list(result) if result else []
                    api_calls = 1

            else:
                # Fallback: individual calls with error accumulation
                for address in addresses:
                    try:
                        addr_logs = await self.service.fetch_logs_streaming(
                            provider, [address], from_block, to_block
                        )
                        if addr_logs:
                            logs.extend(addr_logs)
                        api_calls += 1
                    except Exception as e:
                        self.logger.warning(
                            f"Individual fetch failed for {address}: {e}")
                        api_calls += 1
                        continue

        except Exception as e:
            self.logger.error(f"Batch logs fetch failed for {provider}: {e}")
            api_calls = 1

        return logs or [], api_calls

    def _handle_processing_error(
            self,
            context: str,
            error: Exception,
            wps_key: int = None) -> bool:
        """
        Standardized error handling for processing operations.

        Args:
            context: Description of what was being processed
            error: Exception that occurred
            wps_key: Optional WPS key for error recording

        Returns:
            False (standardized failure indicator)
        """
        error_message = f"{context}: {str(error)}"
        self.logger.error(error_message)

        # Record error in WPS if key provided
        if wps_key:
            try:
                self.crud.update_wps_error(
                    wps_key=wps_key,
                    error_code="PROCESSING_ERROR",
                    error_message=error_message[:500],
                )
            except Exception as crud_error:
                self.logger.error(f"Failed to record WPS error: {crud_error}")

        # Update processor statistics
        self._cycle_stats["failures"] += 1

        return False

    def _record_processing_success(
            self, context: str, details: Dict[str, Any] = None) -> bool:
        """
        Standardized success recording for processing operations.

        Args:
            context: Description of what was processed successfully
            details: Optional details about the operation

        Returns:
            True (standardized success indicator)
        """
        if details:
            self.logger.debug(f"{context}: {details}")
        else:
            self.logger.debug(f"{context}: successful")

        # Update processor statistics
        self._cycle_stats["successes"] += 1

        return True

    async def _perform_session_setup(self):
        """Perform complete session setup with all required components."""
        try:
            self.logger.info(
                f"Starting session setup for provider {self.provider}")

            # 1. Ensure WPS is seeded from Pools table
            await self._ensure_wps_seeded_from_pools()

            # 2. Get and update chain tip for all addresses
            chain_tip = await self._get_and_update_chain_tip()
            if chain_tip <= 0:
                raise RuntimeError("Failed to get valid chain tip")
            self.logger.info(f"Updated chain tip to {chain_tip:,}")

            # 3. Assign providers to ALL addresses (not just this provider)
            await self._assign_all_providers()

            # 4. Process ABIs for all addresses (if enabled)
            if not self.skip_abi_processing:
                try:
                    await self._refresh_all_contract_abis()
                    self.logger.info("ABI processing completed successfully")
                except Exception as abi_error:
                    self.logger.warning(
                        f"ABI processing failed but continuing: {abi_error}")
            else:
                self.logger.info("ABI processing skipped by configuration")

            self.logger.info("Session setup completed successfully")

        except Exception as e:
            self.logger.error(f"Session setup failed: {e}")
            raise

    async def _assign_all_providers(self):
        """Assign providers to all pending addresses."""
        try:
            # Get both provider weights for proper assignment
            nn_weight = self.nn_weight
            ay_weight = self.ay_weight

            if nn_weight + ay_weight == 0:
                raise ValueError(
                    "Both provider weights are 0 - no processing possible")

            # Calculate NN percentage
            total_weight = nn_weight + ay_weight
            nn_percentage = int(100 * nn_weight / total_weight)

            # Assign providers to ALL pending addresses
            assigned = self.crud.update_wps_provider_assignment(
                nn_weight=nn_percentage)
            self.logger.info(
                f"Assigned providers to {assigned} addresses (NN: {nn_percentage}%, AY: {100-nn_percentage}%)"
            )

            # Log distribution for verification
            distribution = self.crud.get_provider_distribution()
            self.logger.info(f"Provider distribution: {distribution}")

        except Exception as e:
            self.logger.error(f"Provider assignment failed: {e}")
            raise

    async def _process_worker_slot_with_specific_id(
            self, worker_id: str, slot_id: int) -> bool:
        """Process worker slot with the correct worker ID."""
        try:

            # Check for existing assignments first
            current_assignments = self.crud.get_worker_slot_assignments(
                worker_id, slot_id)

            # If no existing assignments, claim new batch
            if not current_assignments:
                print(
                    f"🔍 No existing assignments, claiming new batch for {worker_id}-{slot_id}")
                self.logger.debug(
                    f"Slot {worker_id}-{slot_id} claiming new addresses...")

                try:
                    with GetLogAbiProcessor._assignment_lock:
                        current_assignments = self.crud.assign_exclusive_addresses_to_slot(
                            worker_id=worker_id,
                            slot_id=slot_id,
                            provider=self.provider,
                            batch_size=self.addresses_per_request,
                        )
                    print(
                        f"🔍 After assignment 2 : {len(current_assignments)} addresses assigned to {worker_id}-{slot_id}"
                    )

                except Exception as assign_error:
                    print(
                        f"❌ Assignment failed for {worker_id}-{slot_id}: {assign_error}")
                    self.logger.error(
                        f"Assignment failed for {worker_id}-{slot_id}: {assign_error}"
                    )
                    return False

                if not current_assignments:
                    print(
                        f"🔍 No addresses available after assignment for {worker_id}-{slot_id}")
                    self.logger.debug(
                        f"No addresses available for {worker_id}-{slot_id}")
                    return False

            self.logger.info(
                f"Slot {worker_id}-{slot_id} processing {len(current_assignments)} addresses"
            )

            # Process all assigned addresses for this slot
            processed_count = 0
            for assignment in current_assignments:
                try:
                    # Update heartbeat before processing
                    self.crud.update_slot_heartbeat(worker_id, slot_id)

                    success = await self._process_assigned_address_enhanced(
                        worker_id, slot_id, assignment
                    )
                    if success:
                        processed_count += 1
                    else:
                        self.crud.update_wps_error(
                            wps_key=assignment["WpsKey"],
                            error_code="PROCESSING_FAILED",
                            error_message="Address processing failed in slot",
                        )
                except Exception as e:
                    self.logger.error(
                        f"Address processing failed in slot {worker_id}-{slot_id}: {e}"
                    )
                    continue

            self.logger.debug(
                f"Slot {worker_id}-{slot_id} processed {processed_count}/{len(current_assignments)} addresses"
            )
            return processed_count > 0

        except Exception as e:
            self.logger.error(
                f"Worker slot {worker_id}-{slot_id} processing failed: {e}")
            return False
