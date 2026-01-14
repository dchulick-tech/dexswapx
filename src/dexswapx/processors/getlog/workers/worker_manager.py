"""
Worker Manager

Extracted from getlog_abi_processor.py for better code organization.
Part of the GetLog ABI Runner refactoring.
"""

import asyncio
import logging
from datetime import datetime
from typing import Any, Dict, List, Optional

logger = logging.getLogger(__name__)


async def _create_session_workers(self):
    """Create workers and pre-assign WPS batches per slot."""
    try:
        # Initialize _worker_ids if not already done (defensive programming)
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

        # AY first or NN first doesn't matter; both get appended to the same
        # list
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
        address_per_slot = int(self.config.get("ga_getlog_address_number", 2))  # e.g., 2
        slots_per_worker = int(self.config.get("ga_parallel_requests_per_worker", 2))  # e.g., 2
        per_slot_limit = int(self.config.get("ga_getlog_address_number", 5))  # e.g., 7
        lease_seconds = int(self.config.get("ga_worker_timeout_sec", 120))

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

        self.logger.info(f"⚠️  BULK PRE-ASSIGNMENT DISABLED - Testing individual slot assignment")

        return workers

    except Exception as e:
        self.logger.error(f"❌ Worker creation failed: {e}")
        # Ensure _worker_ids is at least an empty list even on failure
        if not hasattr(self, "_worker_ids"):
            self._worker_ids = []
        raise


def create_enhanced_worker(self, worker_id: str) -> bool:
    """
    ENHANCED: Create worker using hybrid approach (no JSON slot tracking).

    USES CRUD METHOD: insert_worker() without JSON slot tracking
    """
    try:
        # Get concurrency configuration
        concurrency_slots = int(self.config.get("ga_parallel_requests_per_worker", 2))
        addresses_per_slot = int(self.config.get("ga_getlog_address_number", 5))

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
            logger.info(f"Created enhanced worker {worker_id} with {concurrency_slots} slots")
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


def get_worker_ids(self) -> List[str]:
    """Get current worker IDs with safe initialization check."""
    if not hasattr(self, "_worker_ids") or self._worker_ids is None:
        self.logger.warning("Worker IDs not yet initialized, returning empty list")
        return []
    return self._worker_ids.copy()  # Return copy to prevent external modification


# =========================================================================
# ENHANCED SESSION SETUP - BULK OPERATIONS FOR COST OPTIMIZATION
# =========================================================================


async def _process_worker_slot(self, worker_id: str, slot_id: int):
    self.logger.info(f"Slot {worker_id}-{slot_id} starting")

    per_slot_limit = int(self.config.get("ga_getlog_address_number", 5))
    lease_seconds = int(self.config.get("ga_worker_timeout_sec", 120))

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


async def _process_addresses_with_heartbeat(self, worker_id: str, slot_id: int, rows: list[dict]):
    """Process rows while extending the slot lease periodically."""
    heartbeat_every = max(5, int(getattr(self.config, "ga_slot_heartbeat_seconds", 60)))
    last_hb = 0.0

    start = self._now_monotonic()

    for idx, row in enumerate(rows):
        now = self._now_monotonic()
        if (now - last_hb) >= heartbeat_every:
            try:
                self.crud.update_slot_heartbeat(worker_id, slot_id)
            except Exception as e:
                self.logger.warning(f"Heartbeat failed for {worker_id}-{slot_id}: {e}")
            last_hb = now

        try:
            await self._process_single_address(worker_id, slot_id, row)
        except Exception as e:
            self.logger.error(
                f"Address failed {row.get('WpsAddress')} on {worker_id}-{slot_id}: {e}"
            )

    duration = self._now_monotonic() - start
    self.logger.info(f"Slot {worker_id}-{slot_id} processed {len(rows)} rows in {duration:.2f}s")
