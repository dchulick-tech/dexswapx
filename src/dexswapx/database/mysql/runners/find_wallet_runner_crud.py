# =============================================================================
# src/dexswapx/database/mysql/runners/find_wallet_runner_crud.py
# =============================================================================
"""
Find Wallet Runner CRUD - Complete Database Interface
====================================================
Implements all database operations for the wallet extraction system using the
sidecar processing architecture with comprehensive shard claiming and state management.

Key Features:
- Complete sidecar processing table operations (SideCarProcess, etc.)
- Worker shard claiming with FOR UPDATE SKIP LOCKED
- Lane-based processing queue management
- Bulk operations for performance
- Idempotent operations for restart safety
- Comprehensive health and statistics methods

Author: Enhanced DexSwapX Team
Version: 1.0.0 - Complete Implementation
"""
from __future__ import annotations

import json
import logging
import time
from contextlib import contextmanager
from dataclasses import asdict, dataclass
from datetime import datetime, timedelta, timezone
from decimal import Decimal
from typing import Any, ClassVar, Dict, FrozenSet, Iterable, List, Optional, Sequence, Tuple, Union

try:
    import pymysql
except Exception:  # pragma: no cover
    pymysql = None


# Local project imports (kept minimal to avoid cycles)
from dexswapx.database.mysql.executor import MySQLQueryExecutor as MySQLExecutor
from dexswapx.entities.enums import ScpProcessingState as PS
from dexswapx.entities.enums import StateTransitionValidator as STV
from dexswapx.utils.formatters import (
    _addr_to_bytes,
    _to_addr20,
    _to_bytes32,
    b20_to_hex,
    b32_to_hex,
    hex_to_20b,
    hex_to_32b,
    safe_hex_to_int,
)
from dexswapx.utils.helpers import Timer


class BatchResult:
    total_rows: int  # Total rows attempted
    successful_rows: int  # Successfully processed
    failed_rows: int  # Failed rows
    execution_time_ms: float  # Execution time
    errors: List[str]  # Error messages


@dataclass(slots=True)
class ProcessingHealthStats:
    """Health statistics for processing operations (per-instance counters)."""

    total_logs: int = 0
    pending_logs: int = 0
    processed_logs: int = 0
    failed_logs: int = 0
    skip_logs: int = 0
    avg_processing_rate: float = 0.0
    oldest_pending_age_minutes: int = 0
    active_claims_count: int = 0

    # Buckets from validator (class-level constants; frozen tuples for SQL
    # IN(...))
    CLAIMABLE_STATES: ClassVar[Tuple[str, ...]] = tuple(STV.NEED_STATES | {PS.PENDING.value})
    WORK_STATES: ClassVar[Tuple[str, ...]] = tuple(STV.WORK_STATES)
    TERMINAL_STATES: ClassVar[Tuple[str, ...]] = tuple(STV.TERMINAL_STATES | {PS.FAILED.value})

    def as_dict(self) -> dict:
        """Convenient serialization for logs/metrics payloads."""
        return asdict(self)


class FindWalletRunnerCrud:
    """
    Find Wallet Runner CRUD - Complete Database Interface
    ===================================================
    Comprehensive database operations for the wallet extraction system.
    """

    # Single-source-of-truth for states (class-level constants)
    STATE_PENDING: ClassVar[str] = "pending"
    STATE_NEED_DECODE: ClassVar[str] = "need_decode"
    STATE_NEED_FETCH_TX: ClassVar[str] = "need_fetch_tx"
    STATE_NEED_TX_PROC: ClassVar[str] = "need_tx_proc"
    STATE_NEED_FETCH_TRACE: ClassVar[str] = "need_fetch_trace"

    STATE_WORK_DECODE: ClassVar[str] = "work_decode"
    STATE_WORK_FETCH_TX: ClassVar[str] = "work_fetch_tx"
    STATE_WORK_TX_PROC: ClassVar[str] = "work_tx_proc"
    STATE_WORK_FETCH_TRACE: ClassVar[str] = "work_fetch_trace"

    STATE_COMPLETED: ClassVar[str] = "completed"
    STATE_FAILED: ClassVar[str] = "failed"
    STATE_SKIPPED: ClassVar[str] = "skipped"
    STATE_STALE: ClassVar[str] = "stale"

    # Buckets (frozen for safety; also provide tuple forms for SQL bindings)
    CLAIMABLE_STATES_FZ: ClassVar[FrozenSet[str]] = frozenset(
        {
            STATE_PENDING,
            STATE_NEED_DECODE,
            STATE_NEED_FETCH_TX,
            STATE_NEED_TX_PROC,
            STATE_NEED_FETCH_TRACE,
        }
    )
    WORK_STATES_FZ: ClassVar[FrozenSet[str]] = frozenset(
        {STATE_WORK_DECODE, STATE_WORK_FETCH_TX, STATE_WORK_TX_PROC, STATE_WORK_FETCH_TRACE}
    )
    TERMINAL_STATES_FZ: ClassVar[FrozenSet[str]] = frozenset(
        {STATE_COMPLETED, STATE_FAILED, STATE_SKIPPED, STATE_STALE}
    )

    # Tuple variants convenient for "IN (%s,...)" expansions
    CLAIMABLE_STATES_T: ClassVar[Tuple[str, ...]] = tuple(CLAIMABLE_STATES_FZ)
    WORK_STATES_T: ClassVar[Tuple[str, ...]] = tuple(WORK_STATES_FZ)
    TERMINAL_STATES_T: ClassVar[Tuple[str, ...]] = tuple(TERMINAL_STATES_FZ)

    # Required for Step 3 (reclaimer): map work_* → need_* target
    WORK_TO_NEED: ClassVar[Dict[str, str]] = {
        STATE_WORK_DECODE: STATE_NEED_DECODE,
        STATE_WORK_FETCH_TX: STATE_NEED_FETCH_TX,
        STATE_WORK_TX_PROC: STATE_NEED_TX_PROC,
        STATE_WORK_FETCH_TRACE: STATE_NEED_FETCH_TRACE,
    }

    # Decision sources (validation set)
    _ALLOWED_DECISION_SRC: ClassVar[FrozenSet[str]] = frozenset({"abi", "heuristics", "manual"})

    def __init__(
        self,
        executor: MySQLQueryExecutor,
        runner_name: str = "find_wallet_runner",
        *,
        logger: Optional[logging.Logger] = None,
        db_manager: Any = None,  # optional: if you have one upstream
    ):
        # Primary handles (aliases for legacy code)
        # Logger (keep both names for legacy)
        self.log = logger or logging.getLogger(
            f"{__name__}.{self.__class__.__name__}.{runner_name}"
        )
        self.logger = self.log

        self.executor = executor
        self.db = executor
        self.e = executor

        # Optional DB manager handle if available (from arg or hanging off
        # executor)
        self.db_manager = db_manager or getattr(executor, "manager", None)

        # ---- txn helper expected by legacy callsites like `with self._tx():`
        tx = getattr(self.e, "transaction", None)
        if callable(tx):
            self._tx = tx
        else:
            db = self.db_manager or self.db
            tx2 = getattr(db, "transaction", None) if db is not None else None
            if callable(tx2):
                self._tx = tx2
            else:
                raise RuntimeError(
                    "FindWalletRunnerCrud init failed: no transaction() on executor or db manager"
                )

        # Identity
        self.runner_name = runner_name

        # Worker context
        self.worker_id = None

    def set_worker_id(self, worker_id: str) -> None:
        """Assign a worker identifier for claim and logging context."""
        self.worker_id = str(worker_id).strip() if worker_id else None
        if self.worker_id:
            self.log.debug("Worker ID set: %s", self.worker_id)

    # =============================================================================
    # SIDECAR PROCESSING OPERATIONS (SideCarProcess)
    # =============================================================================
    def sync_new_logs_to_scp(self, limit: int = 10000) -> int:
        """
        Sync new logs from GetTxLogs to SideCarProcess.
        Only inserts logs that don't already exist in SideCarProcess.
        Returns number of new logs inserted.
        """
        self.log.debug("sync_new_logs_to_scp(limit=%s)", limit)

        try:
            # Use NOT EXISTS to avoid race conditions vs. LEFT JOIN ... IS NULL
            # Also set timestamps on insert.
            sync_sql = """
                INSERT INTO SideCarProcess (
                    ScpGtlKey,
                    ScpGtlAddressBin,
                    ScpGtlBlockNumber,
                    ScpGtlTxHashBin,
                    ScpGtlLogIndex,
                    ScpGtlTopic0Bin,
                    ScpGtlTopic1Bin,
                    ScpGtlTopic2Bin,
                    ScpGtlTopic3Bin,
                    ScpGtlRemoved,
                    ScpState,
                    ScpQueue,
                    ScpCreatedAt,
                    ScpUpdatedAt
                )
                SELECT
                    g.GtlKey,
                    g.GtlAddress,                           -- BINARY(20)
                    g.GtlBlockNumber,
                    UNHEX(SUBSTR(g.GtlTxHash, 3)),         -- 0x-prefixed VARCHAR(66) → BINARY(32)
                    g.GtlLogIndex,
                    COALESCE(g.GtlTopic0, UNHEX('0000000000000000000000000000000000000000000000000000000000000000')),
                    g.GtlTopic1,                           -- VARBINARY(32)
                    g.GtlTopic2,
                    g.GtlTopic3,
                    COALESCE(g.GtlRemoved, 0),
                    'pending',
                    CASE
                        WHEN g.GtlTopic0 IN (
                            UNHEX('ddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef'), -- Transfer
                            UNHEX('d78ad95fa46c994b6551d0da85fc275fe613ce37657fb8d5e3d130840159d822')  -- Swap
                        ) THEN 10 ELSE 20
                    END,
                    NOW(),
                    NOW()
                FROM GetTxLogs g
                WHERE NOT EXISTS (
                    SELECT 1
                      FROM SideCarProcess s
                     WHERE s.ScpGtlKey = g.GtlKey
                )
                  AND g.GtlTxHash IS NOT NULL
                  AND LENGTH(g.GtlTxHash) = 66
                  AND g.GtlAddress IS NOT NULL
                  AND g.GtlBlockNumber IS NOT NULL
                  AND g.GtlLogIndex IS NOT NULL
                ORDER BY g.GtlBlockNumber, g.GtlLogIndex
                LIMIT %s
            """

            inserted = int(self.e.execute_non_query(sync_sql, (int(limit),)) or 0)
            self.log.debug("sync_new_logs_to_scp inserted=%s", inserted)

            if inserted == 0:
                total_logs = int(self.e.fetch_value("SELECT COUNT(*) FROM GetTxLogs") or 0)
                self.log.debug("sync_new_logs_to_scp GetTxLogs total=%s", total_logs)

            return inserted

        except Exception as e:
            # Preserve original behavior but with namespaced logger
            self.log.error("Failed to sync new logs: %s", e, exc_info=True)
            return 0

    def count_pending_scp(self) -> int:
        """Return count of rows not in any terminal state."""
        try:
            sql = (
                "SELECT COUNT(*) "
                "FROM SideCarProcess "
                f"WHERE ScpState NOT IN ({','.join(['%s'] * len(self.TERMINAL_STATES_T))})"
            )
            count = int(self.e.fetch_value(sql, self.TERMINAL_STATES_T) or 0)
            self.log.debug("count_pending_scp=%s", count)
            return count
        except Exception as e:
            self.log.error("count_pending_scp failed: %s", e, exc_info=True)
            return 0

    def claim_address_shard(self, worker_id: str, timeout_minutes: int = 10) -> Optional[bytes]:
        """
        Claim an address shard for processing.

        - Auto-completes ScpSkip=1 logs before claiming (decode-only states)
        - Promotes to work_decode
        - Normalizes ScpQueue to 10/20/30 (1/2/3 → *10; else → 10)
        - Updates ScpUpdatedAt when promoting
        """
        # Parameterized claimable states (decode only)
        claimable_states = (self.STATE_PENDING, self.STATE_NEED_DECODE)

        select_sql = (
            "SELECT ScpGtlAddressBin AS addr_bin, COUNT(*) AS pending_count "
            "FROM SideCarProcess "
            f"WHERE ScpState IN ({','.join(['%s'] * len(claimable_states))}) "
            "  AND (ScpSkip = 0 OR ScpSkip IS NULL) "
            "  AND (ScpClaimedBy IS NULL OR ScpClaimedAt < DATE_SUB(NOW(), INTERVAL %s MINUTE)) "
            "GROUP BY ScpGtlAddressBin "
            "ORDER BY pending_count DESC "
            "LIMIT 1"
        )

        update_sql = (
            "UPDATE SideCarProcess "
            f"   SET ScpState     = %s, "  # work_decode
            "       ScpClaimedBy = %s, "
            "       ScpClaimedAt = NOW(), "
            "       ScpQueue     = CASE "
            "           WHEN ScpQueue IN (1,2,3)    THEN ScpQueue * 10 "
            "           WHEN ScpQueue IN (10,20,30) THEN ScpQueue "
            "           ELSE 10 "
            "       END, "
            "       ScpUpdatedAt = NOW() "
            " WHERE ScpGtlAddressBin = %s "
            "   AND (ScpSkip = 0 OR ScpSkip IS NULL) "
            f"   AND ScpState IN ({','.join(['%s'] * len(claimable_states))}) "
            "   AND (ScpClaimedBy IS NULL OR ScpClaimedAt < DATE_SUB(NOW(), INTERVAL %s MINUTE))"
        )

        skip_complete_sql = (
            "UPDATE SideCarProcess "
            f"   SET ScpState       = %s, "  # completed
            "       ScpUpdatedAt   = NOW(), "
            "       ScpProcessedAt = NOW(), "
            "       ScpCompletedAt = NOW() "
            " WHERE ScpGtlAddressBin = %s "
            "   AND ScpSkip = 1 "
            f"   AND ScpState IN ({','.join(['%s'] * len(claimable_states))})"
        )

        try:
            self.log.debug("claim_address_shard: begin")
            with self._tx():
                # 1) Pick the busiest eligible address shard
                r = self.e.execute_query(select_sql, (*claimable_states, int(timeout_minutes)))
                rows = getattr(r, "rows", None) or []
                if not rows:
                    self.log.debug("claim_address_shard: no addresses available")
                    return None

                row0 = rows[0]
                addr_bin = row0["addr_bin"] if isinstance(row0, dict) else row0[0]
                pending_count = row0["pending_count"] if isinstance(row0, dict) else row0[1]
                if not addr_bin:
                    self.log.debug("claim_address_shard: NULL address row")
                    return None

                self.log.debug(
                    "claim_address_shard: addr=%s..., pending=%s",
                    getattr(addr_bin, "hex", lambda: str(addr_bin))()[:16],
                    int(pending_count or 0),
                )

                # 2) Auto-complete decode-stage rows already marked skipped
                completed_skips = self.e.execute_non_query(
                    skip_complete_sql,
                    (self.STATE_COMPLETED, addr_bin, *claimable_states),
                )
                if completed_skips:
                    self.log.info(
                        "Auto-completed %s skipped logs for addr %s...",
                        int(completed_skips),
                        getattr(addr_bin, "hex", lambda: str(addr_bin))()[:16],
                    )

                # 3) Promote eligible rows for this address into work_decode
                # and claim
                t0 = time.time()
                affected = self.e.execute_non_query(
                    update_sql,
                    (
                        self.STATE_WORK_DECODE,
                        worker_id,
                        addr_bin,
                        *claimable_states,
                        int(timeout_minutes),
                    ),
                )
                dt = time.time() - t0
                self.log.debug(
                    "claim_address_shard: update took %.3fs; affected=%s", dt, int(affected or 0)
                )

                # Optional verification (best-effort)
                try:
                    ver = self.e.execute_query(
                        "SELECT "
                        "  SUM(CASE WHEN ScpState=%s AND ScpClaimedBy IS NULL THEN 1 ELSE 0 END) AS orphaned, "
                        "  SUM(CASE WHEN ScpState=%s AND ScpClaimedBy=%s THEN 1 ELSE 0 END) AS mine "
                        "FROM SideCarProcess WHERE ScpGtlAddressBin=%s",
                        (self.STATE_WORK_DECODE, self.STATE_WORK_DECODE, worker_id, addr_bin),
                    )
                    vrow = (getattr(ver, "rows", None) or [{}])[0]
                    self.log.info(
                        "claim verification: affected=%s expected=%s mine=%s orphaned=%s",
                        int(affected or 0),
                        int(pending_count or 0),
                        int((vrow.get("mine") if isinstance(vrow, dict) else vrow[1]) or 0),
                        int((vrow.get("orphaned") if isinstance(vrow, dict) else vrow[0]) or 0),
                    )
                except Exception as ve:
                    self.log.warning("claim verification failed: %s", ve)

                if affected and affected > 0:
                    self.log.info(
                        "Claimed address shard %s with %s/%s pending logs (worker=%s)",
                        getattr(addr_bin, "hex", lambda: str(addr_bin))()[:16],
                        min(int(affected), 100000),
                        int(pending_count or 0),
                        worker_id,
                    )
                    return addr_bin

                self.log.debug("claim_address_shard: no rows changed; returning None")
                return None

        except Exception as e:
            self.log.error("Failed to claim address shard: %s", e, exc_info=True)
            return None

    def finalize_decided_skips_ambient(self, max_rows: int = 5000) -> int:
        """
        Proactively terminalize rows that are already 'decided' and marked skip,
        but still sitting in non-terminal states (e.g., 'pending', 'need_decode', 'failed').

        Idempotent & cheap: scoped to unclaimed rows and capped by LIMIT.
        """
        try:
            limit = int(max_rows or 0)
            if limit <= 0:
                limit = 5000

            # Exclude completed + all work_* states (failed remains eligible)
            excluded_states = (self.STATE_COMPLETED, *self.WORK_STATES_T)
            ds_sources = tuple(self._ALLOWED_DECISION_SRC)

            sql = (
                "UPDATE SideCarProcess "
                "   SET ScpState       = %s, "  # completed
                "       ScpProcessedAt = COALESCE(ScpProcessedAt, NOW()), "
                "       ScpCompletedAt = COALESCE(ScpCompletedAt, NOW()), "
                "       ScpNeedsTx     = 0, "
                "       ScpNeedsTrace  = 0, "
                "       ScpUpdatedAt   = NOW() "
                " WHERE ScpSkip = 1 "
                f"  AND ScpDecisionSrc IN ({','.join(['%s'] * len(ds_sources))}) "
                "  AND ScpClaimedBy IS NULL "
                f"  AND ScpState NOT IN ({','.join(['%s'] * len(excluded_states))}) "
                " LIMIT %s"
            )

            params = (self.STATE_COMPLETED, *ds_sources, *excluded_states, limit)
            affected = int(self.e.execute_non_query(sql, params) or 0)

            if affected:
                self.log.info("Ambient sweep: finalized %d decided & skipped rows", affected)
            return affected

        except Exception as e:
            self.log.error("finalize_decided_skips_ambient failed: %s", e, exc_info=True)
            return 0

    def get_claimed_logs_batch(
        self,
        address_bin: bytes,
        lane: int,
        worker_id: str,
        limit: int = 1000,
        work_state_filter: Optional[str] = None,
    ) -> List[Dict[str, Any]]:
        """
        Get a batch of claimed logs for processing.
        Returns logs in specified WORK state for this worker and address.
        """
        try:
            # --- validate inputs ---
            if not isinstance(address_bin, bytes) or len(address_bin) != 20:
                self.log.error(
                    "get_claimed_logs_batch: invalid address_bin type=%s len=%s",
                    type(address_bin),
                    len(address_bin) if isinstance(address_bin, bytes) else "N/A",
                )
                return []

            lim = int(limit or 0)
            if lim <= 0:
                lim = 1000
            elif lim > 10000:
                lim = 10000

            # Accept both normalized (10/20/30) and legacy lane (1/2/3)
            if lane in (10, 20, 30):
                normalized_lane = lane
                legacy_lane = lane // 10
            elif lane in (1, 2, 3):
                normalized_lane = lane * 10
                legacy_lane = lane
            else:
                # unknown lane → default to fast
                normalized_lane = 10
                legacy_lane = 1

            self.log.debug(
                "get_claimed_logs_batch: addr=0x%s..., lane=%s/%s, limit=%s, worker=%s, work_state=%s",
                address_bin.hex()[:8],
                normalized_lane,
                legacy_lane,
                lim,
                worker_id,
                work_state_filter,
            )

            # --- idempotent queue normalization for this worker+address ---
            try:
                self.e.execute_non_query(
                    "UPDATE SideCarProcess "
                    "   SET ScpQueue = CASE "
                    "       WHEN ScpQueue IN (1,2,3)    THEN ScpQueue * 10 "
                    "       WHEN ScpQueue IN (10,20,30) THEN ScpQueue "
                    "       ELSE 10 "
                    "   END, "
                    "   ScpUpdatedAt = NOW() "
                    " WHERE ScpGtlAddressBin = %s "
                    "   AND ScpClaimedBy = %s",
                    (address_bin, worker_id),
                )
            except Exception as ne:
                self.log.warning("Queue normalization skipped (non-fatal): %s", ne)

            # --- build work-state predicate (parameterized) ---
            params: List[Any] = [address_bin, worker_id]
            if work_state_filter:
                if work_state_filter not in self.WORK_STATES_FZ:
                    self.log.warning(
                        "Unknown work_state_filter=%s ; defaulting to ALL work states",
                        work_state_filter,
                    )
                    work_states = self.WORK_STATES_T
                    state_clause = f"ScpState IN ({','.join(['%s'] * len(work_states))})"
                    params.extend(work_states)
                else:
                    state_clause = "ScpState = %s"
                    params.append(work_state_filter)
            else:
                work_states = self.WORK_STATES_T
                state_clause = f"ScpState IN ({','.join(['%s'] * len(work_states))})"
                params.extend(work_states)

            # lane acceptance (normalized + legacy)
            params.extend([normalized_lane, legacy_lane, lim])

            # --- fetch batch ---
            batch_sql = (
                "SELECT "
                "  ScpKey, ScpGtlKey, ScpGtlAddressBin, ScpGtlBlockNumber, "
                "  ScpGtlTxHashBin, ScpGtlLogIndex, "
                "  ScpGtlTopic0Bin, ScpGtlTopic1Bin, ScpGtlTopic2Bin, ScpGtlTopic3Bin, "
                "  ScpGtlRemoved, ScpState, ScpClaimedBy, ScpQueue "
                "FROM SideCarProcess "
                "WHERE ScpGtlAddressBin = %s "
                "  AND ScpClaimedBy = %s "
                "  AND (ScpSkip = 0 OR ScpSkip IS NULL) "
                f"  AND {state_clause} "
                "  AND ScpQueue IN (%s, %s) "
                "ORDER BY ScpGtlBlockNumber, ScpGtlLogIndex "
                "LIMIT %s"
            )

            result = self.e.execute_query(batch_sql, tuple(params))
            rows = getattr(result, "rows", None) or []
            if not rows:
                self.log.debug(
                    "No claimed work logs for addr=0x%s... lane=%s/%s worker=%s state=%s",
                    address_bin.hex()[:8],
                    normalized_lane,
                    legacy_lane,
                    worker_id,
                    work_state_filter,
                )
                return []

            out: List[Dict[str, Any]] = []
            for r in rows:
                rd = r if isinstance(r, dict) else dict(r)
                out.append(
                    {
                        "ScpKey": rd["ScpKey"],
                        "ScpGtlKey": rd.get("ScpGtlKey"),
                        "ScpGtlAddressBin": rd["ScpGtlAddressBin"],
                        "ScpGtlBlockNumber": rd["ScpGtlBlockNumber"],
                        "ScpGtlTxHashBin": rd["ScpGtlTxHashBin"],
                        "ScpGtlLogIndex": rd["ScpGtlLogIndex"],
                        "ScpGtlTopic0Bin": rd.get("ScpGtlTopic0Bin"),
                        "ScpGtlTopic1Bin": rd.get("ScpGtlTopic1Bin"),
                        "ScpGtlTopic2Bin": rd.get("ScpGtlTopic2Bin"),
                        "ScpGtlTopic3Bin": rd.get("ScpGtlTopic3Bin"),
                        "ScpGtlRemoved": rd.get("ScpGtlRemoved", 0),
                        "ScpState": rd["ScpState"],
                        "ScpClaimedBy": rd.get("ScpClaimedBy"),
                        "ScpQueue": rd.get("ScpQueue"),
                    }
                )

            if out:
                sample = out[0]
                txh = sample["ScpGtlTxHashBin"]
                tx_display = txh.hex()[:16] if isinstance(txh, (bytes, bytearray)) else "N/A"
                self.log.debug(
                    "Returning %d logs - sample tx=0x%s..., state=%s, lane=%s/%s",
                    len(out),
                    tx_display,
                    sample["ScpState"],
                    normalized_lane,
                    legacy_lane,
                )

            return out

        except Exception as e:
            self.log.error("Failed to get claimed logs batch: %s", e, exc_info=True)
            return []

    def release_address_shard(self, worker_id: str, address_bin: bytes) -> bool:
        """
        Clear the claim for this worker/address only. Do NOT alter ScpState.
        Finalization already moved records to completed/failed/requeue.
        """
        # Light validation to avoid silent no-ops
        if not isinstance(address_bin, (bytes, bytearray)) or len(address_bin) != 20:
            self.log.error(
                "release_address_shard: invalid address_bin type=%s len=%s",
                type(address_bin),
                len(address_bin) if isinstance(address_bin, (bytes, bytearray)) else "N/A",
            )
            return False

        sql = (
            "UPDATE SideCarProcess "
            "   SET ScpClaimedBy = NULL, "
            "       ScpClaimedAt = NULL, "
            "       ScpUpdatedAt = NOW() "
            " WHERE ScpGtlAddressBin = %s "
            "   AND ScpClaimedBy = %s"
        )
        try:
            affected = int(self.e.execute_non_query(sql, (bytes(address_bin), worker_id)) or 0)
            self.log.debug(
                "release_address_shard: cleared claim worker=%s addr=0x%s rows=%d",
                worker_id,
                address_bin.hex(),
                affected,
            )
            return affected > 0
        except Exception as e:
            self.log.error("release_address_shard failed: %s", e, exc_info=True)
            return False

    def update_states_after_processing(
        self, *, scp_keys: list[int], new_state: str, worker_id: str
    ) -> int:
        """
        Update state and release claim after processing.
        Safety:
          - Only updates rows currently in a WORK_* state.
          - Only updates rows claimed by this worker.
          - Parameterized; sets terminal timestamps when appropriate.
        """
        self.log.debug(
            "update_states_after_processing: keys=%d new_state=%s worker=%s",
            len(scp_keys or []),
            new_state,
            worker_id,
        )

        if not scp_keys:
            return 0

        # Allowed next states: terminal + need_* + pending (no work_* as
        # target)
        allowed_next = set(self.TERMINAL_STATES_FZ) | {
            self.STATE_PENDING,
            self.STATE_NEED_DECODE,
            self.STATE_NEED_FETCH_TX,
            self.STATE_NEED_TX_PROC,
            self.STATE_NEED_FETCH_TRACE,
        }
        if new_state not in allowed_next:
            self.log.error("update_states_after_processing: invalid target state=%s", new_state)
            return 0

        # Lightweight queue mapping by target (keeps lanes consistent)
        target_queue = {
            self.STATE_COMPLETED: 10,
            self.STATE_SKIPPED: 10,
            self.STATE_FAILED: 20,  # keep failed out of fast lane
            self.STATE_PENDING: 10,
            self.STATE_NEED_DECODE: 10,
            self.STATE_NEED_FETCH_TX: 10,
            self.STATE_NEED_TX_PROC: 20,
            self.STATE_NEED_FETCH_TRACE: 30,
        }.get(new_state, 10)

        # Conditional timestamping for terminal states
        set_parts = [
            "ScpState=%s",
            "ScpQueue=%s",
            "ScpUpdatedAt=NOW()",
            "ScpClaimedBy=NULL",
            "ScpClaimedAt=NULL",
            "ScpLastError=NULL",
        ]
        params: list = [new_state, target_queue]

        if new_state in (self.STATE_COMPLETED, self.STATE_SKIPPED):
            set_parts.extend(
                [
                    "ScpProcessedAt=COALESCE(ScpProcessedAt, NOW())",
                    "ScpCompletedAt=COALESCE(ScpCompletedAt, NOW())",
                    "ScpNeedsTx=0",
                    "ScpNeedsTrace=0",
                ]
            )
        elif new_state == self.STATE_FAILED:
            # Do not set CompletedAt; keep failure visible
            pass

        # Bind keys
        fmt_keys = ",".join(["%s"] * len(scp_keys))

        # Only update rows:
        #   - currently in a WORK_* state
        #   - claimed by this worker
        sql = (
            f"UPDATE SideCarProcess SET {', '.join(set_parts)} "
            " WHERE ScpState IN (" + ",".join(["%s"] * len(self.WORK_STATES_T)) + ")"
            "   AND ScpClaimedBy=%s "
            f"   AND ScpKey IN ({fmt_keys})"
        )
        params += [*self.WORK_STATES_T, worker_id, *scp_keys]

        try:
            affected = int(self.e.execute_non_query(sql, tuple(params)) or 0)
            self.log.debug(
                "update_states_after_processing: affected=%d target=%s queue=%s",
                affected,
                new_state,
                target_queue,
            )
            return affected
        except Exception as e:
            self.log.error("update_states_after_processing failed: %s", e, exc_info=True)
            return 0

    def requeue_stale_claims(
        self, timeout_minutes: int = 10, safety_grace_seconds: int = 30
    ) -> dict:
        """
        Auto-reclaim stale or orphaned work_* rows back to their need_* states.

        Stale if: TIMESTAMPDIFF(SECOND, ScpClaimedAt, NOW()) > (timeout_minutes*60 + safety_grace_seconds)
        Orphan if: work_* row with ScpClaimedBy IS NULL
        Effects: release claim, bump ScpAttempts, reset lane, set ScpNeedsTx when target is need_fetch_tx
        """
        results = {
            "work_decode": 0,
            "work_fetch_tx": 0,
            "work_tx_proc": 0,
            "work_fetch_trace": 0,
            "total": 0,
        }

        # --- Compute staleness threshold (prefer config if available) ---
        try:
            # Allow an explicit SystemConfig override (seconds)
            cfg = getattr(self, "config", None)
            ttl_from_cfg = None
            if cfg and hasattr(cfg, "get_int"):
                ttl_from_cfg = cfg.get_int("fw_claim_ttl_seconds", None)

            if ttl_from_cfg is not None and ttl_from_cfg >= 0:
                timeout_sec = int(ttl_from_cfg)
            else:
                # Fallback to minutes + grace
                base = max(0, int(timeout_minutes)) * 60
                timeout_sec = max(0, base + int(safety_grace_seconds))
        except Exception:
            # Final fallback
            timeout_sec = 600  # sane default

        # --- Optional: rate-limit how often we print the summary line ---
        try:
            log_every_n = cfg.get_int("fw_claim_reaper_log_every_n", 10) if cfg else 10
        except Exception:
            log_every_n = 10
        if not hasattr(self, "_reaper_iter"):
            self._reaper_iter = 0
        self._reaper_iter = (self._reaper_iter + 1) % max(1, int(log_every_n))

        # --- work_* → (need_*, lane, set_needs_tx) mapping ---
        specs = {
            self.STATE_WORK_DECODE: (self.STATE_NEED_DECODE, 10, False),
            self.STATE_WORK_FETCH_TX: (self.STATE_NEED_FETCH_TX, 10, True),
            self.STATE_WORK_TX_PROC: (self.STATE_NEED_TX_PROC, 20, False),
            self.STATE_WORK_FETCH_TRACE: (self.STATE_NEED_FETCH_TRACE, 30, False),
        }

        try:
            with self._tx():
                for work_state, (need_state, lane, set_needs_tx) in specs.items():
                    # Build dynamic SET clause with conditional ScpNeedsTx
                    set_parts = [
                        "ScpState=%s",
                        "ScpQueue=%s",
                        "ScpClaimedBy=NULL",
                        "ScpClaimedAt=NULL",
                        "ScpUpdatedAt=NOW()",
                        "ScpAttempts=COALESCE(ScpAttempts,0)+1",
                    ]
                    params = [need_state, lane]

                    if set_needs_tx:
                        set_parts.append("ScpNeedsTx=1")

                    sql = (
                        f"UPDATE SideCarProcess SET {', '.join(set_parts)} "
                        " WHERE ScpState=%s "
                        "   AND ("
                        "         ScpClaimedBy IS NULL "
                        "         OR (ScpClaimedAt IS NOT NULL AND TIMESTAMPDIFF(SECOND, ScpClaimedAt, NOW()) > %s)"
                        "       )"
                    )
                    params.extend([work_state, timeout_sec])

                    affected = int(self.e.execute_non_query(sql, tuple(params)) or 0)
                    results[work_state] += affected
                    results["total"] += affected

            # Light summary (rate-limited)
            if self._reaper_iter == 0:
                self.log.info(
                    "requeue_stale_claims: decode=%d fetch_tx=%d tx_proc=%d fetch_trace=%d total=%d (timeout=%ss)",
                    results["work_decode"],
                    results["work_fetch_tx"],
                    results["work_tx_proc"],
                    results["work_fetch_trace"],
                    results["total"],
                    timeout_sec,
                )
            return results

        except Exception as e:
            self.log.error("requeue_stale_claims failed: %s", e, exc_info=True)
            return results

    def cleanup_stale_claims(self, timeout_minutes: int = 60) -> int:
        """
        Clean up stale worker claims.

        Strategy:
          1) Requeue stale/orphaned WORK_* rows back to their NEED_* states
             (delegates to requeue_stale_claims to avoid orphaning work rows).
          2) For any NON-WORK rows that still have a stale claim (rare), just clear claim.
        """
        self.log.debug("cleanup_stale_claims(timeout_minutes=%s)", timeout_minutes)

        try:
            # Step 1 — reclaim WORK_* (uses same timeout; no extra grace here)
            requeued = self.requeue_stale_claims(
                timeout_minutes=timeout_minutes, safety_grace_seconds=0
            )
            total = int(requeued.get("total", 0))

            # Step 2 — clear stale claims on NON-WORK states (should be rare)
            # Compute staleness threshold in seconds
            try:
                timeout_sec = max(0, int(timeout_minutes) * 60)
            except Exception:
                timeout_sec = 3600

            non_work_sql = (
                "UPDATE SideCarProcess "
                "   SET ScpClaimedBy=NULL, ScpClaimedAt=NULL, ScpUpdatedAt=NOW() "
                " WHERE ScpClaimedBy IS NOT NULL "
                "   AND ScpState NOT IN (" + ",".join(["%s"] * len(self.WORK_STATES_T)) + ") "
                "   AND ScpClaimedAt IS NOT NULL "
                "   AND TIMESTAMPDIFF(SECOND, ScpClaimedAt, NOW()) > %s"
            )
            cleared = int(
                self.e.execute_non_query(non_work_sql, (*self.WORK_STATES_T, timeout_sec)) or 0
            )
            total += cleared

            if total:
                self.log.info(
                    "cleanup_stale_claims: requeued_total=%s cleared_non_work=%s grand_total=%s",
                    requeued.get("total", 0),
                    cleared,
                    total,
                )
            else:
                self.log.debug("cleanup_stale_claims: nothing to clean")

            return total

        except Exception as e:
            self.log.error("cleanup_stale_claims failed: %s", e, exc_info=True)
            return 0

    # =============================================================================
    # TRANSACTION METADATA OPERATIONS (Transactions)
    # =============================================================================
    def get_transaction_metadata(
        self, tx_hash: Union[str, bytes, bytearray, memoryview]
    ) -> Optional[Dict[str, Any]]:
        """
        Retrieve cached transaction metadata from Transactions table.
        Accepts:
          - bytes/bytearray/memoryview (32-byte binary hash)
          - '0x' prefixed hex string (64 nybbles)
          - plain 64-nybble hex string
        Returns a dict row or None if not found/invalid.
        """

        def _to_hex_noprefix(v: Union[str, bytes, bytearray, memoryview]) -> Optional[str]:
            try:
                if isinstance(v, (bytes, bytearray, memoryview)):
                    b = bytes(v)
                    if len(b) != 32:
                        return None
                    return b.hex()  # lowercase, no '0x'
                if isinstance(v, str):
                    s = v.strip().lower()
                    if s.startswith("0x"):
                        s = s[2:]
                    # validate hex and length
                    if len(s) != 64:
                        return None
                    int(s, 16)  # raises if not hex
                    return s
                return None
            except Exception:
                return None

        clean_hex = _to_hex_noprefix(tx_hash)

        # Log a short preview for debugging, without risking type errors
        dbg_preview = (
            (tx_hash[:10] + "...")
            if isinstance(tx_hash, str)
            else (
                (bytes(tx_hash).hex()[:10] + "...")
                if isinstance(tx_hash, (bytes, bytearray, memoryview))
                else repr(tx_hash)
            )
        )
        self.log.debug("get_transaction_metadata(tx_hash=%s)", dbg_preview)

        if not clean_hex:
            self.log.error("get_transaction_metadata: invalid tx_hash=%r", tx_hash)
            return None

        try:
            sql = (
                "SELECT "
                "  TxHashBin, TxFrom, TxTo, TxInput, TxBlockNumber, TxStatus, TxCreatedAt "
                "FROM Transactions "
                "WHERE TxHashBin = UNHEX(%s)"
            )
            result = self.e.execute_query(sql, (clean_hex,))
            rows = getattr(result, "rows", None) or []
            self.log.debug(
                "get_transaction_metadata: found %d rows for tx=%s...", len(rows), clean_hex[:10]
            )

            if not rows:
                return None

            row = rows[0]
            return row if isinstance(row, dict) else dict(row)

        except Exception as e:
            self.log.error("get_transaction_metadata failed: %s", e, exc_info=True)
            return None

    def cache_transaction_metadata(self, tx_records: list[dict]) -> int:
        """
        Upsert full tx objects into Transactions. Idempotent.
        DDL: TxHashBin BINARY(32), TxFrom/TxTo BINARY(20), TxInput LONGBLOB, TxBlockNumber INT.
        """
        if not tx_records:
            return 0

        def _hex_or_none(v: Any, *, expect_bytes_len: Optional[int] = None) -> Optional[str]:
            """
            Normalize to lowercase hex (no 0x), or None.
            Accepts bytes/bytearray or '0x…'/'…' strings. Returns None for '', '0x', or invalid types.
            If expect_bytes_len is set (e.g., 32 for hash, 20 for address), this helper
            does NOT left-pad/truncate; it only normalizes. DB UNHEX() will fail on odd length,
            so we also even-pad if needed.
            """
            if v is None:
                return None
            if isinstance(v, (bytes, bytearray)):
                h = v.hex()
            elif isinstance(v, str):
                s = v.strip().lower()
                if s.startswith("0x"):
                    s = s[2:]
                if not s:
                    return None
                h = s
            else:
                return None

            # Ensure even length for UNHEX
            if len(h) % 2 != 0:
                h = "0" + h

            # Do not enforce length strictly; caller ensures semantics.
            return h

        rows: list[tuple] = []
        for tx in tx_records:
            h = _hex_or_none(tx.get("hash"), expect_bytes_len=32)  # BINARY(32)
            fa = _hex_or_none(tx.get("from") or tx.get("from_address"), expect_bytes_len=20)
            ta = _hex_or_none(tx.get("to") or tx.get("to_address"), expect_bytes_len=20)
            inp = _hex_or_none(tx.get("input"))  # raw bytes (any length)
            try:
                bn = int(tx.get("block_number") or tx.get("blockNumber") or 0)
            except Exception:
                bn = 0
            try:
                st = int(tx.get("status") if tx.get("status") is not None else 1)
            except Exception:
                st = 1

            if not h or bn <= 0:
                continue

            rows.append((h, fa, ta, inp, bn, st))

        if not rows:
            return 0

        sql = (
            "INSERT INTO Transactions "
            "  (TxHashBin, TxFrom, TxTo, TxInput, TxBlockNumber, TxStatus) "
            "VALUES "
            "  (UNHEX(%s), "
            "   /* NULL-safe 20B addrs */ CASE WHEN %s IS NULL OR %s = '' THEN NULL ELSE UNHEX(%s) END, "
            "   CASE WHEN %s IS NULL OR %s = '' THEN NULL ELSE UNHEX(%s) END, "
            "   /* NULL-safe input bytes */ CASE WHEN %s IS NULL OR %s = '' THEN NULL ELSE UNHEX(%s) END, "
            "   %s, %s) "
            "ON DUPLICATE KEY UPDATE "
            "  TxFrom=VALUES(TxFrom), "
            "  TxTo=VALUES(TxTo), "
            "  TxInput=VALUES(TxInput), "
            "  TxBlockNumber=VALUES(TxBlockNumber), "
            "  TxStatus=VALUES(TxStatus)"
        )
        # Params per row (expanded for the NULL-safe CASE expressions):
        # (hash_hex, from_hex, from_hex, from_hex, to_hex, to_hex, to_hex, input_hex, input_hex, input_hex, block_number, status)

        # Expand each row into the repeated parameters the CASE clauses expect
        expanded_rows = [
            (h, fa, fa, fa, ta, ta, ta, inp, inp, inp, bn, st) for (h, fa, ta, inp, bn, st) in rows
        ]

        # Chunking to avoid giant packets / param limits
        CHUNK = 1000
        affected_total = 0
        try:
            for i in range(0, len(expanded_rows), CHUNK):
                chunk = expanded_rows[i : i + CHUNK]
                res = self.e.execute_many(sql, chunk)

                # Prefer integer rowcount if provided by driver; else fall back
                # to len(chunk)
                if isinstance(res, int):
                    affected_total += int(res)
                elif hasattr(res, "rowcount") and res.rowcount is not None:
                    affected_total += int(res.rowcount)
                else:
                    # Best-effort: count rows we attempted (ON DUPLICATE may
                    # count as 2 per row on some drivers)
                    affected_total += len(chunk)

            self.log.debug(
                "cache_transaction_metadata: upserted=%d rows (input=%d)", affected_total, len(rows)
            )
            return affected_total

        except Exception as e:
            self.log.error("cache_transaction_metadata failed: %s", e, exc_info=True)
            return 0

    # =============================================================================
    # INFRASTRUCTURE ADDRESSES OPERATIONS (InfraAddresses)
    # =============================================================================
    def get_infrastructure_addresses(self) -> List[Dict[str, Any]]:
        """
        Get all infrastructure addresses from database.
        Returns list of dicts with keys: address, role, source.
        """
        self.log.debug("get_infrastructure_addresses")
        try:
            sql = (
                "SELECT IaAddress AS address, IaRole AS role, IaSource AS source "
                "FROM InfraAddresses "
                "ORDER BY IaRole, IaAddress"
            )
            res = self.e.execute_query(sql)
            rows = getattr(res, "rows", None) or []
            out: List[Dict[str, Any]] = [r if isinstance(r, dict) else dict(r) for r in rows]
            self.log.debug("get_infrastructure_addresses found %d rows", len(out))
            return out
        except Exception as e:
            self.log.error("get_infrastructure_addresses failed: %s", e, exc_info=True)
            return []

    def is_infrastructure_address(self, address: bytes) -> Optional[str]:
        """
        Check if address is known infrastructure.
        Returns the infrastructure role or None.
        """
        self.log.debug("is_infrastructure_address")
        # Light validation to avoid broad scans
        if not isinstance(address, (bytes, bytearray)) or len(address) != 20:
            self.log.error(
                "is_infrastructure_address: invalid address type=%s len=%s",
                type(address),
                len(address) if isinstance(address, (bytes, bytearray)) else "N/A",
            )
            return None
        try:
            sql = "SELECT IaRole FROM InfraAddresses WHERE IaAddress = %s LIMIT 1"
            res = self.e.execute_query(sql, (bytes(address),))
            rows = getattr(res, "rows", None) or []
            self.log.debug("is_infrastructure_address found %d rows", len(rows))
            if not rows:
                return None
            row = rows[0]
            return row["IaRole"] if isinstance(row, dict) else row[0]
        except Exception as e:
            self.log.error("is_infrastructure_address failed: %s", e, exc_info=True)
            return None

    # =============================================================================
    # WALLET INTERACTIONS OPERATIONS (WalletInteractions)
    # =============================================================================
    def upsert_wallet_interactions(self, interactions: List[Dict[str, Any]]) -> int:
        """
        Upsert wallet interactions with ALL required fields.
        Debug-enhanced version to trace every input and normalized value.

        WalletInteractions schema (relevant columns):
          WiWallet     BINARY(20)   NOT NULL,
          WiPool       BINARY(20)   NOT NULL,
          WiTxHash     VARCHAR(66)  NOT NULL,   # '0x' + 64 hex chars
          WiScpKey     BIGINT UNSIGNED NOT NULL,
          WiEventName  VARCHAR(128) NOT NULL,
          WiRole       VARCHAR(32)  NOT NULL,
          WiConfidence TINYINT      NOT NULL,
          WiSource     VARCHAR(16)  NOT NULL
        """
        self.log.debug("upsert_wallet_interactions [DEBUG MODE ENABLED]")

        if not interactions:
            self.log.debug("No interactions passed in; returning 0\n")
            return 0

        def _hex_or_none(v) -> Optional[str]:
            """Return lowercase hex string (no 0x) or None; pads to even length."""
            if v is None:
                return None
            if isinstance(v, (bytes, bytearray)):
                h = v.hex()
            elif isinstance(v, str):
                s = v.strip().lower()
                if s.startswith("0x"):
                    s = s[2:]
                if not s:
                    return None
                h = s
            else:
                return None
            if len(h) % 2 != 0:
                h = "0" + h
            return h

        def _tx_as_varchar66(h: Optional[str]) -> Optional[str]:
            """Normalize a tx hash to VARCHAR(66): '0x' + 64 lowercase hex chars."""
            if not h:
                return None
            h = h.strip().lower()
            if h.startswith("0x"):
                h = h[2:]
            if len(h) % 2 != 0:
                h = "0" + h
            if len(h) != 64:
                return None
            return "0x" + h

        rows: List[tuple] = []
        skipped = 0
        for idx, it in enumerate(interactions, start=1):
            try:
                w = _hex_or_none(it.get("wallet"))
                p = _hex_or_none(it.get("pool"))
                txh = _hex_or_none(it.get("tx_hash"))
                gk = it.get("gtl_key")
                ev = str(it.get("event_name") or "").strip()
                ro = str(it.get("role") or "").strip()
                cf = int(it.get("confidence") if it.get("confidence") is not None else 0)
                so = str(it.get("source") or "").strip()

                txh_str = _tx_as_varchar66(txh)

                # Basic sanity check — note this is where most rows are being
                # dropped.
                if not (w and p and txh_str and gk and ev and ro and so):
                    self.log.error(
                        f"    ⚠️ Skipped row #{idx}: one or more required fields missing\n"
                    )
                    skipped += 1
                    continue

                # Clamp confidence
                cf = max(0, min(100, cf))

                # Order: (WiWallet, WiPool, WiTxHash, WiScpKey, WiEventName, WiRole, WiConfidence, WiSource)
                rows.append((w, p, txh_str, int(gk), ev, ro, cf, so))

            except Exception as e:
                skipped += 1
                self.log.error(f"    ❌ Exception in row #{idx}: {e}\n")
                continue

        if not rows:
            self.log.warning(
                "upsert_wallet_interactions: no valid interactions after normalization "
                f"(total={len(interactions)}, skipped={skipped})"
            )
            return 0

        # NOTE: Only wallet/pool use UNHEX() (BINARY(20)). WiTxHash is
        # VARCHAR(66) and passed as string.
        sql = (
            "INSERT INTO WalletInteractions "
            " (WiWallet, WiPool, WiTxHash, WiScpKey, WiEventName, WiRole, WiConfidence, WiSource) "
            "VALUES "
            " (UNHEX(%s), UNHEX(%s), %s, %s, %s, %s, %s, %s) "
            "ON DUPLICATE KEY UPDATE "
            "  WiConfidence = GREATEST(WiConfidence, VALUES(WiConfidence)), "
            "  WiEventName  = VALUES(WiEventName), "
            "  WiSource     = VALUES(WiSource)"
        )

        try:
            res = self.e.execute_many(sql, rows, commit=True)

            # Normalize affected count across driver return types
            if isinstance(res, int):
                affected = int(res)
            elif hasattr(res, "successful_rows") and res.successful_rows is not None:
                affected = int(res.successful_rows)
            elif hasattr(res, "rowcount") and res.rowcount is not None:
                affected = int(res.rowcount)
            else:
                affected = len(rows)

            self.log.info(
                "Upserted %d wallet interactions (%d candidates → %d affected, skipped=%d)",
                affected,
                len(interactions),
                affected,
                skipped,
            )

            # Optional sanity probe for first tx hash to confirm persistence
            # during validation
            try:
                first_tx = rows[0][2]  # txh_str
                probe = (
                    self.e.fetch_value(
                        "SELECT COUNT(*) FROM WalletInteractions WHERE WiTxHash=%s", (first_tx,)
                    )
                    or 0
                )
                self.log.info("WalletInteractions probe for first tx=%s count=%s", first_tx, probe)
            except Exception as pe:
                self.log.warning("Probe failed: %s", pe)

            return affected

        except Exception as e:
            self.log.error("upsert_wallet_interactions failed: %s", e, exc_info=True)
            return 0

    # =============================================================================
    # HEALTH AND STATISTICS OPERATIONS
    # =============================================================================
    def get_processing_health_stats(self) -> Optional[ProcessingHealthStats]:
        """
        Return aggregated processing health metrics.
        """
        self.log.debug("get_processing_health_stats")
        try:
            from dexswapx.entities.enums import ScpProcessingState as PS

            todo_states = (
                PS.PENDING.value,
                PS.NEED_DECODE.value,
                PS.NEED_FETCH_TX.value,
                PS.NEED_TX_PROC.value,
                PS.NEED_FETCH_TRACE.value,
            )
            completed_state = (PS.COMPLETED.value,)
            failed_state = (PS.FAILED.value,)
            terminal_states = (PS.FAILED.value, PS.SKIPPED.value, PS.STALE.value)

            todo_ph = ",".join(["%s"] * len(todo_states))
            term_ph = ",".join(["%s"] * len(terminal_states))

            # Escape '_' in LIKE; make it explicit in SQL
            work_like_pattern = r"work\_%"

            sql = (
                "SELECT "
                "  COUNT(*) AS total_logs, "
                f"  SUM(ScpState IN ({todo_ph}))          AS pending_logs, "
                "  SUM(ScpState = %s)                    AS processed_logs, "
                "  SUM(ScpState = %s)                    AS failed_logs, "
                "  SUM(COALESCE(ScpSkip,0)=1)            AS skip_logs, "
                "  SUM(ScpClaimedBy IS NOT NULL)         AS active_claims, "
                "  COALESCE(MAX(CASE WHEN ScpState IN (" + todo_ph + ") "
                "                    THEN TIMESTAMPDIFF(MINUTE, ScpCreatedAt, NOW()) "
                "               END), 0)                 AS oldest_pending_age, "
                "  SUM(ScpState LIKE %s ESCAPE '\\\\')   AS in_progress_logs, "
                f"  SUM(ScpState IN ({term_ph}))          AS terminal_logs "
                "FROM SideCarProcess"
            )

            params = (
                *todo_states,  # pending IN (...)
                *completed_state,  # processed
                *failed_state,  # failed
                *todo_states,  # oldest_pending_age IN (...)
                work_like_pattern,  # in-progress
                *terminal_states,  # terminal IN (...)
            )

            res = self.e.execute_query(sql, params)
            rows = getattr(res, "rows", None) or []
            if not rows:
                return None

            row = rows[0]
            if not isinstance(row, dict):
                row = dict(row)

            total_logs = int(row.get("total_logs", 0) or 0)
            pending_logs = int(row.get("pending_logs", 0) or 0)
            processed_logs = int(row.get("processed_logs", 0) or 0)
            failed_logs = int(row.get("failed_logs", 0) or 0)
            skip_logs = int(row.get("skip_logs", 0) or 0)
            active_claims = int(row.get("active_claims", 0) or 0)
            oldest_pending_age = int(row.get("oldest_pending_age", 0) or 0)
            in_progress_logs = int(
                row.get("in_progress_logs", 0) or 0
            )  # available if you want it later
            # available if you want it later
            terminal_logs = int(row.get("terminal_logs", 0) or 0)

            avg_processing_rate = (processed_logs / total_logs) if total_logs else 0.0

            return ProcessingHealthStats(
                total_logs=total_logs,
                pending_logs=pending_logs,
                processed_logs=processed_logs,
                failed_logs=failed_logs,
                skip_logs=skip_logs,
                active_claims_count=active_claims,
                avg_processing_rate=avg_processing_rate,
                oldest_pending_age_minutes=oldest_pending_age,
            )

        except Exception as e:
            self.log.error("get_processing_health_stats failed: %s", e, exc_info=True)
            return None

    def table_exists(self, table_name: str) -> bool:
        """
        Check if table exists in current database.
        """
        try:
            if not table_name or not isinstance(table_name, str):
                return False
            sql = (
                "SELECT COUNT(*) "
                "FROM information_schema.tables "
                "WHERE table_schema = DATABASE() AND table_name = %s"
            )
            count = int(self.e.fetch_value(sql, (table_name,)) or 0)
            return count > 0
        except Exception as e:
            self.log.error("table_exists failed: %s", e, exc_info=True)
            return False

    # =============================================================================
    # BULK OPERATIONS
    # =============================================================================

    def get_cached_address_classifications(
        self, addresses: List[bytes], cache_ttl_hours: int = 24
    ) -> Dict[bytes, bool]:
        """Get cached address classifications from database with TTL check."""
        # Fast exit
        if not addresses:
            return {}

        # Validate & de-dupe (20-byte only)
        addr_list = []
        seen = set()
        for a in addresses:
            if isinstance(a, (bytes, bytearray)) and len(a) == 20 and a not in seen:
                addr_list.append(bytes(a))
                seen.add(bytes(a))
        if not addr_list:
            return {}

        # TTL guard
        try:
            ttl = max(0, int(cache_ttl_hours))
        except Exception:
            ttl = 24

        placeholders = ",".join(["%s"] * len(addr_list))
        sql = (
            "SELECT AdAddress, AdIsContract "
            "FROM AddressDirectory "
            f"WHERE AdAddress IN ({placeholders}) "
            "  AND AdUpdatedAt >= NOW() - INTERVAL %s HOUR"
        )
        params = [*addr_list, ttl]

        try:
            res = self.e.execute_query(sql, params)
            rows = getattr(res, "rows", None) or []

            out: Dict[bytes, bool] = {}
            for r in rows:
                rd = r if isinstance(r, dict) else dict(r)
                out[rd["AdAddress"]] = bool(rd["AdIsContract"])

            if out:
                self.log.debug(
                    "Cache hit: %d/%d addresses (TTL=%sh)", len(out), len(addresses), ttl
                )
            return out
        except Exception as e:
            self.log.error("get_cached_address_classifications failed: %s", e, exc_info=True)
            return {}

    def cache_address_classifications(self, addresses: List[Dict[str, Any]]) -> int:
        """
        Cache address classifications in bulk to AddressDirectory.

        Upsert rules:
          - INSERT new records
          - UPDATE AdIsContract, AdLabel
          - Preserve existing AdFirstSeenBlock if already set; otherwise fill it
          - Always bump AdUpdatedAt on change
        """
        self.log.debug("cache_address_classifications")

        try:
            if not addresses:
                self.log.debug("cache_address_classifications: empty input")
                return 0

            validated: List[tuple] = []
            for idx, rec in enumerate(addresses):
                if not isinstance(rec, dict):
                    self.log.warning("Record %d: not a dict, skipping", idx)
                    continue

                addr = rec.get("address")
                is_contract = rec.get("is_contract")

                # Validate address
                if not isinstance(addr, (bytes, bytearray)) or len(addr) != 20:
                    self.log.warning("Record %d: invalid address", idx)
                    continue

                # Validate is_contract → int(0/1)
                if isinstance(is_contract, bool):
                    ic = 1 if is_contract else 0
                elif isinstance(is_contract, int) and is_contract in (0, 1):
                    ic = is_contract
                else:
                    self.log.warning("Record %d: is_contract invalid, skipping", idx)
                    continue

                # Optional fields
                fsb = rec.get("first_seen_block")
                if fsb is not None:
                    try:
                        fsb = int(fsb)
                    except (ValueError, TypeError):
                        self.log.warning("Record %d: invalid first_seen_block, using NULL", idx)
                        fsb = None

                label = rec.get("label")
                if label is not None and not isinstance(label, str):
                    label = str(label)
                if label and len(label) > 64:
                    label = label[:64]

                validated.append((bytes(addr), ic, fsb, label))

            if not validated:
                self.log.warning("cache_address_classifications: no valid records after validation")
                return 0

            # Upsert; preserve existing first_seen if already set
            sql = (
                "INSERT INTO AddressDirectory "
                " (AdAddress, AdIsContract, AdFirstSeenBlock, AdLabel) "
                "VALUES (%s, %s, %s, %s) "
                "ON DUPLICATE KEY UPDATE "
                "  AdIsContract = VALUES(AdIsContract), "
                "  AdLabel = COALESCE(VALUES(AdLabel), AdLabel), "
                "  AdFirstSeenBlock = COALESCE(AdFirstSeenBlock, VALUES(AdFirstSeenBlock)), "
                "  AdUpdatedAt = NOW()"
            )

            res = self.e.execute_many(sql, validated, commit=True)

            # Normalize affected count across executors/drivers
            if isinstance(res, int):
                affected = int(res)
            elif hasattr(res, "rows_affected") and res.rows_affected is not None:
                affected = int(res.rows_affected)
            elif hasattr(res, "rowcount") and res.rowcount is not None:
                affected = int(res.rowcount)
            else:
                affected = len(validated)

            self.log.debug(
                "cache_address_classifications: processed=%d (contracts=%d, eoas=%d)",
                affected,
                sum(1 for _, ic, _, _ in validated if ic == 1),
                sum(1 for _, ic, _, _ in validated if ic == 0),
            )
            return affected

        except Exception as e:
            self.log.error("Failed to cache address classifications: %s", e, exc_info=True)
            return 0

    def mark_batch_error(
        self, scp_keys: List[int], error_msg: str, worker_id: Optional[str] = None
    ) -> int:
        """
        Mark rows as 'failed' with retry tracking.
        - Increments attempt counter
        - Stores error message (truncated)
        - Releases worker claim
        - Only touches rows currently in WORK_* (and optionally only those claimed by this worker)
        """
        if not scp_keys:
            return 0

        err = (str(error_msg) if error_msg else "Unknown error")[:255]

        # Build dynamic placeholders
        key_ph = ",".join(["%s"] * len(scp_keys))
        work_states = (
            self.WORK_STATES_T
        )  # ('work_decode','work_fetch_tx','work_tx_proc','work_fetch_trace')
        work_ph = ",".join(["%s"] * len(work_states))

        # Base SET and WHERE clauses
        set_parts = [
            "ScpState=%s",  # failed
            "ScpQueue=%s",  # normalize lane for failed
            "ScpLastError=%s",
            "ScpClaimedBy=NULL",
            "ScpClaimedAt=NULL",
            "ScpUpdatedAt=NOW()",
            "ScpAttempts=COALESCE(ScpAttempts,0)+1",
        ]
        where_parts = [
            f"ScpKey IN ({key_ph})",
            f"ScpState IN ({work_ph})",
        ]

        params: List[Any] = [self.STATE_FAILED, 20, err, *scp_keys, *work_states]

        if worker_id:
            where_parts.append("(ScpClaimedBy=%s OR ScpClaimedBy IS NULL)")
            params.append(worker_id)

        sql = f"UPDATE SideCarProcess SET {', '.join(set_parts)} WHERE {' AND '.join(where_parts)}"

        try:
            updated = int(self.e.execute_non_query(sql, tuple(params)) or 0)
            if updated > 0:
                self.log.warning("mark_batch_error: failed=%d err='%s...'", updated, err[:50])
            return updated
        except Exception as e:
            self.log.error("mark_batch_error failed: %s", e, exc_info=True)
            return 0

    def release_stuck_claims(self, timeout_minutes: int = 30) -> int:
        """
        Release stuck worker claims for reprocessing.
        Finds rows in work_* states with claims older than timeout and
        transitions them back to their need_* states.
        """
        self.log.debug("release_stuck_claims(timeout_minutes=%s)", timeout_minutes)

        # Threshold in seconds (defensive parsing)
        try:
            timeout_sec = max(0, int(timeout_minutes) * 60)
        except Exception:
            timeout_sec = 1800  # 30m

        # work_* → (need_*, lane)
        specs = {
            self.STATE_WORK_DECODE: (self.STATE_NEED_DECODE, 10),
            self.STATE_WORK_FETCH_TX: (self.STATE_NEED_FETCH_TX, 10),
            self.STATE_WORK_TX_PROC: (self.STATE_NEED_TX_PROC, 20),
            self.STATE_WORK_FETCH_TRACE: (self.STATE_NEED_FETCH_TRACE, 30),
        }

        total = 0
        try:
            with self._tx():
                for work_state, (need_state, lane) in specs.items():
                    sql = (
                        "UPDATE SideCarProcess "
                        "   SET ScpState=%s, "
                        "       ScpQueue=%s, "
                        "       ScpClaimedBy=NULL, "
                        "       ScpClaimedAt=NULL, "
                        "       ScpUpdatedAt=NOW(), "
                        "       ScpAttempts=COALESCE(ScpAttempts,0)+1 "
                        " WHERE ScpState=%s "
                        "   AND ScpClaimedAt IS NOT NULL "
                        "   AND TIMESTAMPDIFF(SECOND, ScpClaimedAt, NOW()) > %s "
                        "   AND COALESCE(ScpAttempts,0) < 3"
                    )
                    params = (need_state, lane, work_state, timeout_sec)
                    affected = int(self.e.execute_non_query(sql, params) or 0)
                    total += affected

            if total > 0:
                self.log.warning("Released %d stuck claims (timeout=%ss)", total, timeout_sec)
            else:
                self.log.debug(
                    "release_stuck_claims: nothing to release (timeout=%ss)", timeout_sec
                )

            return total

        except Exception as e:
            self.log.error("release_stuck_claims failed: %s", e, exc_info=True)
            return 0

    def count_pending_rows(self) -> int:
        """
        Count rows needing processing (claimable states + failed with retries left).
        Used to detect when all work is complete.
        """
        try:
            claimable = self.CLAIMABLE_STATES_T  # tuple form for SQL IN (...)
            sql = (
                "SELECT COUNT(*) AS pending_count "
                "FROM SideCarProcess "
                f"WHERE ScpState IN ({','.join(['%s'] * len(claimable))}) "
                "   OR (ScpState = %s AND COALESCE(ScpAttempts,0) < 3)"
            )
            params = (*claimable, self.STATE_FAILED)
            count = int(self.e.fetch_value(sql, params) or 0)
            self.log.debug("count_pending_rows=%s", count)
            return count
        except Exception as e:
            self.log.error("count_pending_rows failed: %s", e, exc_info=True)
            return 0

    def refresh_progress_stats(self) -> Dict[str, int]:
        """
        Recalculate and update progress statistics.
        Expensive query - call periodically, not every batch.
        """
        # Parameterized state buckets
        claimable = self.CLAIMABLE_STATES_T
        work_states = self.WORK_STATES_T

        stats_sql = (
            "SELECT "
            "  COUNT(*) AS total, "
            "  SUM(CASE WHEN ScpState = %s THEN 1 ELSE 0 END) AS processed, "
            "  SUM(CASE WHEN ScpState IN ("
            + ",".join(["%s"] * len(claimable))
            + ") THEN 1 ELSE 0 END) AS pending, "
            "  SUM(CASE WHEN ScpState = %s THEN 1 ELSE 0 END) AS errors, "
            "  SUM(CASE WHEN ScpState IN ("
            + ",".join(["%s"] * len(work_states))
            + ") THEN 1 ELSE 0 END) AS in_progress "
            "FROM SideCarProcess"
        )
        params = (
            self.STATE_COMPLETED,
            *claimable,
            self.STATE_FAILED,
            *work_states,
        )

        try:
            res = self.e.execute_query(stats_sql, params)
            row = (getattr(res, "rows", None) or [{}])[0]
            if not isinstance(row, dict):
                row = dict(row)

            total = int(row.get("total", 0) or 0)
            processed = int(row.get("processed", 0) or 0)
            pending = int(row.get("pending", 0) or 0)
            errors = int(row.get("errors", 0) or 0)
            in_progress = int(row.get("in_progress", 0) or 0)

            update_sql = (
                "INSERT INTO ProcessingProgress "
                " (PpId, PpTotalRows, PpProcessedRows, PpPendingRows, PpErrorRows, PpInProgressRows) "
                "VALUES (1, %s, %s, %s, %s, %s) "
                "ON DUPLICATE KEY UPDATE "
                "  PpTotalRows=VALUES(PpTotalRows), "
                "  PpProcessedRows=VALUES(PpProcessedRows), "
                "  PpPendingRows=VALUES(PpPendingRows), "
                "  PpErrorRows=VALUES(PpErrorRows), "
                "  PpInProgressRows=VALUES(PpInProgressRows)"
            )

            with self._tx():
                self.e.execute_non_query(
                    update_sql, (total, processed, pending, errors, in_progress)
                )

            return {
                "total": total,
                "processed": processed,
                "pending": pending,
                "errors": errors,
                "in_progress": in_progress,
            }

        except Exception as e:
            self.log.error("refresh_progress_stats failed: %s", e, exc_info=True)
            return {"total": 0, "processed": 0, "pending": 0, "errors": 0, "in_progress": 0}

    def get_progress_stats(self) -> Dict[str, int]:
        """Get cached progress stats (fast, no recalculation)."""
        try:
            res = self.e.execute_query("SELECT * FROM ProcessingProgress WHERE PpId = 1")
            rows = getattr(res, "rows", None) or []
            if not rows:
                # No cached stats → compute and store them
                return self.refresh_progress_stats()

            row = rows[0]
            if not isinstance(row, dict):
                row = dict(row)

            return {
                "total": int(row.get("PpTotalRows", 0) or 0),
                "processed": int(row.get("PpProcessedRows", 0) or 0),
                "pending": int(row.get("PpPendingRows", 0) or 0),
                "errors": int(row.get("PpErrorRows", 0) or 0),
                "in_progress": int(row.get("PpInProgressRows", 0) or 0),
            }

        except Exception as e:
            self.log.error("get_progress_stats failed: %s", e, exc_info=True)
            return {}

    # ----- ABI ingest -----
    # ----- ABI ingest -----
    def select_contract_abis_since(
        self,
        limit: int,
        last_updated_unix: int | None = None,
    ) -> list[dict]:
        """
        Fetch ContractABIs updated since the given UNIX timestamp (if provided),
        ordered by CaUpdatedAt ASC, limited to `limit`.
        """
        # Normalize & bound the limit
        try:
            lim = int(limit or 500)
        except Exception:
            lim = 500
        if lim <= 0:
            lim = 500
        elif lim > 5000:
            lim = 5000

        where_parts = ["CaAbiJson IS NOT NULL", "JSON_VALID(CaAbiJson)"]
        params: list = []

        if last_updated_unix is not None:
            try:
                ts = int(last_updated_unix)
                where_parts.append("CaUpdatedAt > FROM_UNIXTIME(%s)")
                params.append(ts)
            except Exception:
                # Ignore bad timestamp; fallback to no timestamp filter
                pass

        sql = (
            "SELECT "
            "  CaKey, "
            "  CaAddress, "
            "  CaAbiJson, "
            "  UNIX_TIMESTAMP(CaUpdatedAt) AS CaUpdatedAt "
            "FROM ContractABIs "
            f"WHERE {' AND '.join(where_parts)} "
            "ORDER BY CaUpdatedAt ASC "
            "LIMIT %s"
        )
        params.append(lim)

        try:
            res = self.e.execute_query(sql, tuple(params))
            rows = getattr(res, "rows", None) or []
            # Ensure list[dict] even if the driver returns tuples
            out: list[dict] = [r if isinstance(r, dict) else dict(r) for r in rows]
            return out
        except Exception as e:
            self.log.error("select_contract_abis_since failed: %s", e, exc_info=True)
            return []

    def upsert_event_signature_facts(self, facts: list) -> int:
        """
        Bulk upsert EventSignatureFacts rows.
        - Matches DDL (types / NULLability).
        - Skips rows with invalid/missing EsfTopic0 (NOT NULL, BINARY(32)).
        """
        if not facts:
            return 0

        import json
        from binascii import unhexlify

        def _to_bytes32(topic0):
            """Return exactly 32 bytes or None."""
            if topic0 is None:
                return None
            if isinstance(topic0, (bytes, bytearray)):
                b = bytes(topic0)
                return b if len(b) == 32 else (b.rjust(32, b"\x00") if len(b) < 32 else b[:32])
            s = str(topic0).strip()
            if s.startswith(("0x", "0X")):
                s = s[2:]
            if not s or any(ch not in "0123456789abcdefABCDEF" for ch in s):
                return None
            s = s.rjust(64, "0")[:64]
            try:
                return unhexlify(s)
            except Exception:
                return None

        def _tinyu(v, default=0):
            try:
                return max(0, min(255, int(0 if v is None else v)))
            except Exception:
                return default

        def _bool01(v):
            return 1 if bool(v) else 0

        def _smallu(v, default=20):
            try:
                return max(0, min(65535, int(0 if v is None else v)))
            except Exception:
                return default

        values = []
        skipped = 0

        for f in facts:
            d = f.__dict__ if hasattr(f, "__dict__") else (dict(f) if isinstance(f, dict) else {})
            topic0 = _to_bytes32(d.get("EsfTopic0"))
            if topic0 is None:
                skipped += 1
                continue  # NOT NULL BINARY(32)

            # VARCHAR(128) — trim to avoid warnings
            event_name = d.get("EsfEventName")
            if event_name is not None:
                event_name = str(event_name)
                if len(event_name) > 128:
                    event_name = event_name[:128]

            param_count = _tinyu(d.get("EsfParamCount"), default=0)  # NOT NULL
            indexed_raw = d.get("EsfIndexedCount")
            indexed_cnt = None if indexed_raw is None else _tinyu(indexed_raw)  # NULL allowed

            has_addr = _bool01(d.get("EsfHasAddr"))
            likely_wallet = _bool01(d.get("EsfLikelyWallet"))

            ap = d.get("EsfAddrParamPosJson")
            if ap is None:
                ap_json = None
            elif isinstance(ap, (list, dict)):
                ap_json = json.dumps(ap, separators=(",", ":"))
            else:
                ap_json = str(ap)

            queue = _smallu(d.get("EsfQueue"), default=20)

            values.append(
                (
                    topic0,
                    event_name,
                    param_count,
                    indexed_cnt,
                    has_addr,
                    likely_wallet,
                    ap_json,
                    queue,
                )
            )

        if not values:
            if skipped:
                self.log.debug("upsert_event_signature_facts: skipped=%d (no valid rows)", skipped)
            return 0

        sql = (
            "INSERT INTO EventSignatureFacts "
            " (EsfTopic0, EsfEventName, EsfParamCount, EsfIndexedCount, "
            "  EsfHasAddr, EsfLikelyWallet, EsfAddrParamPosJson, EsfQueue) "
            "VALUES (%s,%s,%s,%s,%s,%s,%s,%s) "
            "ON DUPLICATE KEY UPDATE "
            "  EsfEventName=VALUES(EsfEventName), "
            "  EsfParamCount=VALUES(EsfParamCount), "
            "  EsfIndexedCount=VALUES(EsfIndexedCount), "
            "  EsfHasAddr=VALUES(EsfHasAddr), "
            "  EsfLikelyWallet=VALUES(EsfLikelyWallet), "
            "  EsfAddrParamPosJson=VALUES(EsfAddrParamPosJson), "
            "  EsfQueue=VALUES(EsfQueue), "
            "  EsfUpdatedAt=CURRENT_TIMESTAMP"
        )

        # Chunk to avoid large packets/param limits
        CHUNK = 1000
        affected_total = 0
        try:
            for i in range(0, len(values), CHUNK):
                chunk = values[i : i + CHUNK]
                res = self.e.execute_many(sql, chunk, commit=True)

                if isinstance(res, int):
                    affected_total += int(res)
                elif hasattr(res, "successful_rows") and res.successful_rows is not None:
                    affected_total += int(res.successful_rows)
                elif hasattr(res, "rowcount") and res.rowcount is not None:
                    affected_total += int(res.rowcount)
                else:
                    # Best-effort: number of attempted rows (drivers may count
                    # duplicates differently)
                    affected_total += len(chunk)

            self.log.debug(
                "upsert_event_signature_facts: inserted/updated=%d, skipped=%d, input=%d",
                affected_total,
                skipped,
                len(facts),
            )
            return affected_total

        except Exception as e:
            self.log.error("upsert_event_signature_facts failed: %s", e, exc_info=True)
            return 0

    # in class FindWalletRunnerCrud
    def upsert_function_signature_facts(self, facts: list[dict] | list):
        """
        Bulk upsert FunctionSignatureFacts by selector.
        Accepts list of FunctionFact dataclasses or dicts.

        Returns:
            BatchResult (so callers can read .successful_rows, .failed_rows, etc.)
        """
        import json
        from binascii import unhexlify

        try:
            # Runtime import to avoid hard dep at import-time
            from dexswapx.database.mysql.database_interface import BatchResult
        except Exception:
            BatchResult = None  # We'll fallback to returning the raw driver result if needed

        # Empty input → zero result to keep callsites simple
        if not facts:
            if BatchResult:
                return BatchResult(
                    total_rows=0, successful_rows=0, failed_rows=0, execution_time_ms=0.0, errors=[]
                )
            # Fallback
            return 0

        def _selector4(v) -> bytes | None:
            """Return exactly 4 bytes for the selector or None if invalid."""
            if v is None:
                return None
            if isinstance(v, (bytes, bytearray)):
                b = bytes(v)
                return b[:4] if len(b) >= 4 else (b.rjust(4, b"\x00"))
            s = str(v).strip().lower()
            if s.startswith("0x"):
                s = s[2:]
            # keep only first 8 hex chars, left-pad if short
            if any(ch not in "0123456789abcdef" for ch in s):
                return None
            s = s[:8].rjust(8, "0")
            try:
                return unhexlify(s)
            except Exception:
                return None

        def _tinyu(v, default=0) -> int:
            try:
                n = int(0 if v is None else v)
            except Exception:
                n = default
            return max(0, min(255, n))

        def _bool01(v) -> int:
            return 1 if bool(v) else 0

        def _smallu(v, default=20) -> int:
            try:
                n = int(0 if v is None else v)
            except Exception:
                n = default
            return max(0, min(65535, n))

        rows: list[tuple] = []
        total_input = 0
        skipped = 0

        for f in facts:
            total_input += 1
            d = f.__dict__ if hasattr(f, "__dict__") else (dict(f) if isinstance(f, dict) else {})
            sel = _selector4(d.get("FsfSelector4"))
            if sel is None:
                skipped += 1
                continue

            name = d.get("FsfFuncName")
            if name is not None:
                name = str(name)
                if len(name) > 128:
                    name = name[:128]

            param_cnt = _tinyu(d.get("FsfParamCount"), default=0)
            has_addr = _bool01(d.get("FsfHasAddr"))
            likely_w = _bool01(d.get("FsfLikelyWallet"))
            queue = _smallu(d.get("FsfQueue"), default=20)

            pos_json = d.get("FsfAddrParamPosJson")
            if pos_json is None:
                pos_json_str = None
            elif isinstance(pos_json, (list, dict)):
                pos_json_str = json.dumps(pos_json, separators=(",", ":"))
            else:
                pos_json_str = str(pos_json)

            rows.append((sel, name, param_cnt, has_addr, pos_json_str, likely_w, queue))

        if not rows:
            # Nothing valid to write
            if BatchResult:
                return BatchResult(
                    total_rows=total_input,
                    successful_rows=0,
                    failed_rows=skipped,
                    execution_time_ms=0.0,
                    errors=[],
                )
            return 0

        sql = (
            "INSERT INTO FunctionSignatureFacts ("
            "  FsfSelector4, FsfFuncName, FsfParamCount, FsfHasAddr, "
            "  FsfAddrParamPosJson, FsfLikelyWallet, FsfQueue"
            ") VALUES (%s,%s,%s,%s,%s,%s,%s) "
            "ON DUPLICATE KEY UPDATE "
            "  FsfFuncName=VALUES(FsfFuncName), "
            "  FsfParamCount=VALUES(FsfParamCount), "
            "  FsfHasAddr=VALUES(FsfHasAddr), "
            "  FsfAddrParamPosJson=VALUES(FsfAddrParamPosJson), "
            "  FsfLikelyWallet=VALUES(FsfLikelyWallet), "
            "  FsfQueue=VALUES(FsfQueue), "
            "  FsfUpdatedAt=CURRENT_TIMESTAMP"
        )

        # Chunk to avoid packet/parameter limits
        CHUNK = 2000
        results = []
        errors = []
        total_success = 0
        total_failed = 0
        import time

        t0 = time.time()

        try:
            for i in range(0, len(rows), CHUNK):
                chunk = rows[i : i + CHUNK]
                # executor handles bytes directly; no UNHEX needed here
                res = self.e.execute_many(sql, chunk, commit=True)
                results.append(res)

                # Normalize success counting per chunk
                if isinstance(res, int):
                    total_success += int(res)
                elif hasattr(res, "successful_rows") and res.successful_rows is not None:
                    total_success += int(res.successful_rows)
                    if hasattr(res, "failed_rows") and res.failed_rows:
                        total_failed += int(res.failed_rows)
                    if hasattr(res, "errors") and res.errors:
                        errors.extend(res.errors)
                elif hasattr(res, "rowcount") and res.rowcount is not None:
                    total_success += int(res.rowcount)
                else:
                    total_success += len(chunk)

            exec_ms = (time.time() - t0) * 1000.0

            if BatchResult:
                # Compose a synthetic BatchResult
                br = BatchResult(
                    total_rows=total_input,
                    successful_rows=total_success,
                    failed_rows=(total_failed or max(0, total_input - skipped - total_success)),
                    execution_time_ms=exec_ms,
                    errors=errors,
                )
                self.log.debug(
                    "upsert_function_signature_facts: input=%d valid=%d skipped=%d success=%d failed=%d",
                    total_input,
                    len(rows),
                    skipped,
                    br.successful_rows,
                    br.failed_rows,
                )
                return br

            # Fallback (no BatchResult type available)
            self.log.debug(
                "upsert_function_signature_facts: input=%d valid=%d skipped=%d affected=%d",
                total_input,
                len(rows),
                skipped,
                total_success,
            )
            return total_success

        except Exception as e:
            self.log.error("upsert_function_signature_facts failed: %s", e, exc_info=True)
            if BatchResult:
                return BatchResult(
                    total_rows=total_input,
                    successful_rows=0,
                    failed_rows=total_input,
                    execution_time_ms=0.0,
                    errors=[str(e)],
                )
            return 0

    def sync_fsf_to_function_heuristics(self) -> int:
        """
        Mirror FunctionSignatureFacts → FunctionHeuristics.

        Hardening:
        - NULL/empty guards for selector/name.
        - Signature placeholder reflects param count: func(?, ?, ?).
        - JSON-safe extraction for FhRecipientPos / FhRecipientPos0.
        - FhHasRecipient = 1 if FsfHasAddr=1 OR JSON array has entries.
        - Keeps defaults for router-like (0) and queue (COALESCE to 20).
        - UPSERT with FhUpdatedAt touch.
        - Deadlock/lock-timeout retry with exponential backoff.
        """
        sql = """
            INSERT INTO FunctionHeuristics (
                FhSelector,
                FhName,
                FhSignature,
                FhParamCount,
                FhHasRecipient,
                FhRecipientPos,
                FhRecipientPos0,
                FhIsRouterLike,
                FhLikelyWallet,
                FhQueue
            )
            SELECT
                FsfSelector4                                                   AS FhSelector,
                NULLIF(TRIM(FsfFuncName), '')                                  AS FhName,

                /* Build placeholder like func(?, ?, ?) based on param count */
                CONCAT(
                    NULLIF(TRIM(FsfFuncName), ''),
                    '(',
                    CASE
                        WHEN COALESCE(FsfParamCount, 0) <= 0 THEN ''
                        WHEN COALESCE(FsfParamCount, 0) = 1 THEN '?'
                        ELSE CONCAT(REPEAT('?,', GREATEST(COALESCE(FsfParamCount,0)-1,0)), '?')
                    END,
                    ')'
                )                                                               AS FhSignature,

                COALESCE(FsfParamCount, 0)                                      AS FhParamCount,

                /* Has recipient if explicit flag OR JSON array has elements */
                CASE
                    WHEN COALESCE(FsfHasAddr, 0) = 1 THEN 1
                    WHEN JSON_VALID(FsfAddrParamPosJson) AND JSON_LENGTH(FsfAddrParamPosJson) > 0 THEN 1
                    ELSE 0
                END                                                             AS FhHasRecipient,

                /* Store raw JSON of recipient positions if valid, else NULL */
                CASE
                    WHEN JSON_VALID(FsfAddrParamPosJson) THEN FsfAddrParamPosJson
                    ELSE NULL
                END                                                             AS FhRecipientPos,

                /* First recipient index (int) if array exists */
                CASE
                    WHEN JSON_VALID(FsfAddrParamPosJson) AND JSON_LENGTH(FsfAddrParamPosJson) > 0
                        THEN CAST(JSON_UNQUOTE(JSON_EXTRACT(FsfAddrParamPosJson, '$[0]')) AS SIGNED)
                    ELSE NULL
                END                                                             AS FhRecipientPos0,

                /* Default: not router-like (can be revisited if we add FsfRouterCandidate) */
                0                                                               AS FhIsRouterLike,

                COALESCE(FsfLikelyWallet, 0)                                    AS FhLikelyWallet,
                COALESCE(FsfQueue, 20)                                          AS FhQueue
            FROM FunctionSignatureFacts
            WHERE
                FsfSelector4 IS NOT NULL AND FsfSelector4 <> ''
                AND NULLIF(TRIM(FsfFuncName), '') IS NOT NULL

            ON DUPLICATE KEY UPDATE
                FhName          = VALUES(FhName),
                FhSignature     = VALUES(FhSignature),
                FhParamCount    = VALUES(FhParamCount),
                FhHasRecipient  = VALUES(FhHasRecipient),
                FhRecipientPos  = VALUES(FhRecipientPos),
                FhRecipientPos0 = VALUES(FhRecipientPos0),
                FhLikelyWallet  = VALUES(FhLikelyWallet),
                FhQueue         = VALUES(FhQueue),
                FhUpdatedAt     = CURRENT_TIMESTAMP
        """

        # Deadlock/timeout resilient execution
        attempts = 0
        max_attempts = 5
        backoff_ms = 150
        while True:
            attempts += 1
            try:
                # Use the executor's non-query (internally uses pooled
                # connection/tx)
                affected = self.executor.execute_non_query(sql)
                return int(affected or 0)
            except Exception as e:
                msg = str(e)
                # Retry on common transient conditions
                transient = (
                    "Deadlock found when trying to get lock" in msg
                    or "Lock wait timeout exceeded" in msg
                    or "try restarting transaction" in msg
                    # MySQL codes
                    or getattr(e, "args", [None])[0] in (1205, 1213)
                )
                if transient and attempts < max_attempts:
                    # exponential backoff
                    import time

                    time.sleep((backoff_ms / 1000.0) * (2 ** (attempts - 1)))
                    continue
                # Non-transient or maxed out
                raise

    def fh_upsert(
        db,
        selector4: bytes,
        name: str,
        signature: str,
        param_count: int,
        has_recipient: int,
        recipient_pos_json: Optional[list],
        recipient_pos0: Optional[int],
        is_router_like: int,
        likely_wallet: int,
        queue: int = 20,
        note: Optional[str] = None,
    ) -> int:
        """
        Upsert into FunctionHeuristics (write path). Returns FhKey.

        Hardening:
        - Single atomic UPSERT (no update-then-insert race).
        - Returns FhKey for both insert and update via LAST_INSERT_ID(FhKey).
        - Null/empty guards; normalizes booleans/ints.
        - JSON-safe payload handling; only allow list[int] (or None).
        - Retries on transient MySQL errors (deadlock/lock-wait timeout).
        """
        # --- Validate selector ---
        try:
            if not isinstance(selector4, (bytes, bytearray)) or len(selector4) != 4:
                # must be a 4-byte selector
                sel_dbg = (
                    selector4.hex() if isinstance(selector4, (bytes, bytearray)) else str(selector4)
                )
                self.logger.warning(f"[FH][upsert] invalid selector (need 4 bytes): got={sel_dbg}")
                return 0
        except Exception:
            return 0

        # --- Sanitize basic fields ---
        name = (name or "").strip()
        signature = (signature or "").strip()
        if not name:
            self.logger.warning(f"[FH][upsert] empty name for selector={selector4.hex()}")
        if not signature:
            # keep empty allowed, but warn; upstream should ideally provide one
            self.logger.debug(f"[FH][upsert] empty signature for selector={selector4.hex()}")

        def _to_int01(v, default=0):
            try:
                return 1 if int(bool(v)) == 1 else 0
            except Exception:
                return default

        has_recipient = _to_int01(has_recipient, 0)
        is_router_like = _to_int01(is_router_like, 0)
        likely_wallet = _to_int01(likely_wallet, 0)

        # --- Normalize param_count / recipient_pos0 ---
        try:
            param_count = int(param_count) if param_count is not None else 0
            if param_count < 0:
                param_count = 0
        except Exception:
            param_count = 0

        try:
            recipient_pos0 = int(recipient_pos0) if recipient_pos0 is not None else None
        except Exception:
            recipient_pos0 = None

        # --- Prepare JSON payload (list[int] or None) ---
        payload_json = None
        if recipient_pos_json is not None:
            try:
                if isinstance(recipient_pos_json, list):
                    # coerce to list[int|None], drop invalids
                    cleaned = []
                    for x in recipient_pos_json:
                        try:
                            cleaned.append(int(x))
                        except Exception:
                            # ignore non-castable entries
                            continue
                    payload_json = json.dumps(cleaned)
                    # If caller didn't set has_recipient but positions exist,
                    # infer 1
                    if has_recipient == 0 and len(cleaned) > 0:
                        has_recipient = 1
                else:
                    # ignore non-list payloads
                    payload_json = None
            except Exception:
                payload_json = None

        # --- Normalize queue ---
        try:
            queue = int(queue) if queue is not None else 20
        except Exception:
            queue = 20

        # --- SQL (atomic upsert + capture key) ---
        sql = (
            "INSERT INTO FunctionHeuristics "
            "(FhSelector, FhName, FhSignature, FhParamCount, FhHasRecipient, "
            " FhRecipientPos, FhRecipientPos0, FhIsRouterLike, FhLikelyWallet, FhQueue, FhNote) "
            "VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s) "
            "ON DUPLICATE KEY UPDATE "
            " FhName=VALUES(FhName), "
            " FhSignature=VALUES(FhSignature), "
            " FhParamCount=VALUES(FhParamCount), "
            " FhHasRecipient=VALUES(FhHasRecipient), "
            " FhRecipientPos=VALUES(FhRecipientPos), "
            " FhRecipientPos0=VALUES(FhRecipientPos0), "
            " FhIsRouterLike=VALUES(FhIsRouterLike), "
            " FhLikelyWallet=VALUES(FhLikelyWallet), "
            " FhQueue=VALUES(FhQueue), "
            " FhNote=VALUES(FhNote), "
            " FhUpdatedAt=CURRENT_TIMESTAMP, "
            " /* return existing key through LAST_INSERT_ID */ "
            " FhKey=LAST_INSERT_ID(FhKey)"
        )

        params = (
            selector4,
            name,
            signature,
            param_count,
            has_recipient,
            payload_json,
            recipient_pos0,
            is_router_like,
            likely_wallet,
            queue,
            note,
        )

        # --- Deadlock/lock-timeout retry with backoff ---
        attempts = 0
        max_attempts = 5
        base_sleep = 0.12  # seconds

        while True:
            attempts += 1
            try:
                db.execute(sql, params)
                row = db.fetchone("SELECT LAST_INSERT_ID() AS id")
                fh_key = int(row["id"]) if row and row.get("id") is not None else 0
                self.logger.debug(
                    f"[FH][upsert] UPSERT selector={selector4.hex()} fh_key={fh_key} "
                    f"(attempt={attempts})"
                )
                return fh_key
            except Exception as e:
                msg = str(e)
                code = getattr(e, "args", [None])[0]
                transient = (
                    "Deadlock found when trying to get lock" in msg
                    or "Lock wait timeout exceeded" in msg
                    or "try restarting transaction" in msg
                    # MySQL: lock wait timeout, deadlock
                    or code in (1205, 1213)
                )
                if transient and attempts < max_attempts:
                    delay = base_sleep * (2 ** (attempts - 1))
                    self.logger.warning(
                        f"[FH][upsert] transient error (attempt {attempts}/{max_attempts}) "
                        f"selector={selector4.hex()} err={e}; sleeping {delay:.3f}s"
                    )
                    import time

                    time.sleep(delay)
                    continue

                self.logger.error(f"[FH][upsert] error selector={selector4.hex()} err={e}")
                return 0

    def backfill_sidecar_from_heuristics_sp(
        self,
        chunk_size: int = 10000,
        fill_step: int = 1000000,
        min_key: int | None = None,
        max_key: int | None = None,
        rebuild_ktu: int = 0,
    ) -> dict:
        """
        Call sp_sidecar_eventheuristics_backfill and return a summary dict.

        Hardening:
        - Validates/sanitizes inputs (non-negative, sensible ranges).
        - Retries on transient MySQL errors (deadlock / lock wait timeout).
        - Works with drivers that return one or many result sets from CALL.
        - Scans all returned rows to find ktu_* metrics (final SELECT).
        - Never raises on shape mismatches; returns zeroed summary instead.
        """

        # ---- sanitize/normalize inputs ----
        def _nz(v, default=0, minv=0):
            try:
                x = int(v) if v is not None else default
                return x if x >= minv else minv
            except Exception:
                return default

        chunk_size = _nz(chunk_size, 10000, 1)
        fill_step = _nz(fill_step, 100000, 1)
        rebuild_ktu = 1 if _nz(rebuild_ktu, 0, 0) > 0 else 0

        # Allow None pass-through for min/max keys (driver will send NULL)
        try:
            min_key = int(min_key) if min_key is not None else None
        except Exception:
            min_key = None
        try:
            max_key = int(max_key) if max_key is not None else None
        except Exception:
            max_key = None

        # ---- retry setup ----
        max_attempts = 5
        base_sleep_s = 0.12

        params = (chunk_size, fill_step, min_key, max_key, rebuild_ktu)
        sql = "CALL sp_sidecar_eventheuristics_backfill(%s,%s,%s,%s,%s)"

        def _extract_summary_from_payload(payload) -> dict:
            """
            Accepts various shapes from executor:
            - object with .rows (list[dict])
            - object with .result_sets (list[list[dict]])
            - raw list[dict] or list[list[dict]]
            Scans the LAST dict that contains any ktu_* keys.
            """
            keys = ("ktu_total", "ktu_processed", "ktu_remaining")

            def _scan_rows(rows):
                found = {}
                for row in rows or []:
                    if isinstance(row, dict) and any(k in row for k in keys):
                        found = row  # keep last match
                return found

            # shape 1: rows attribute (merged rows)
            if hasattr(payload, "rows"):
                found = _scan_rows(getattr(payload, "rows", []))
                if found:
                    return {k: int(found.get(k, 0) or 0) for k in keys}

            # shape 2: result_sets attribute
            if hasattr(payload, "result_sets"):
                rs = getattr(payload, "result_sets", [])
                last_found = {}
                for rs_rows in rs or []:
                    f = _scan_rows(rs_rows)
                    if f:
                        last_found = f
                if last_found:
                    return {k: int(last_found.get(k, 0) or 0) for k in keys}

            # shape 3: raw list(s)
            if isinstance(payload, list):
                # could be list[dict] or list[list[dict]]
                if payload and isinstance(payload[0], dict):
                    found = _scan_rows(payload)
                    if found:
                        return {k: int(found.get(k, 0) or 0) for k in keys}
                else:
                    last_found = {}
                    for rs_rows in payload:
                        if isinstance(rs_rows, list):
                            f = _scan_rows(rs_rows)
                            if f:
                                last_found = f
                    if last_found:
                        return {k: int(last_found.get(k, 0) or 0) for k in keys}

            # nothing matched
            return {k: 0 for k in keys}

        attempts = 0
        while True:
            attempts += 1
            try:
                # Execute stored procedure
                payload = self.executor.execute_query(sql, params)

                # Try to extract summary regardless of return shape
                summary = _extract_summary_from_payload(payload)

                # Add a tiny bit of extra context if available
                summary.setdefault("attempts", attempts)
                summary.setdefault("chunk_size", chunk_size)
                summary.setdefault("fill_step", fill_step)
                summary.setdefault("rebuild_ktu", rebuild_ktu)
                if min_key is not None:
                    summary.setdefault("min_key", min_key)
                if max_key is not None:
                    summary.setdefault("max_key", max_key)

                self.logger.debug(
                    "[SP][backfill] sp_sidecar_eventheuristics_backfill " f"ok summary={summary}"
                )
                return summary

            except Exception as e:
                msg = str(e)
                code = getattr(e, "args", [None])[0]
                transient = (
                    "Deadlock found when trying to get lock" in msg
                    or "Lock wait timeout exceeded" in msg
                    or "try restarting transaction" in msg
                    # MySQL: lock wait timeout, deadlock
                    or code in (1205, 1213)
                )
                if transient and attempts < max_attempts:
                    delay = base_sleep_s * (2 ** (attempts - 1))
                    self.logger.warning(
                        "[SP][backfill] transient error on CALL sp_sidecar_eventheuristics_backfill "
                        f"(attempt {attempts}/{max_attempts}) err={e}; sleeping {delay:.3f}s"
                    )
                    import time

                    time.sleep(delay)
                    continue

                # Non-transient or exhausted retries
                self.logger.error(
                    "[SP][backfill] CALL sp_sidecar_eventheuristics_backfill failed "
                    f"after {attempts} attempts; err={e}"
                )
                # Return a zeroed summary with error note
                return {
                    "ktu_total": 0,
                    "ktu_processed": 0,
                    "ktu_remaining": 0,
                    "attempts": attempts,
                    "error": msg,
                }

    # ----- SideCar marking (optimized) -----
    def mark_sidecar_from_esf(self, limit: int) -> int:
        """
        Mark sidecar rows using EventSignatureFacts (ABI-decoded signals).
        Targets only 'todo' rows (pending + need_*), undecided, and not yet heuristics-marked.
        Uses SELECT ... FOR UPDATE SKIP LOCKED to avoid worker collisions.

        Change: add a 'needs-materialization' guard so a row touched once by ESF
        won't be re-selected on the next iteration. This makes the outer while-drain
        loop converge even on large (1000+) batches.
        """

        # --- sanitize limit ---
        try:
            limit = int(limit)
            if limit <= 0:
                return 0
            # optional sane cap to avoid huge locks on accident
            if limit > 20000:
                limit = 20000
        except Exception:
            return 0

        # Build IN (...) placeholders for the eligible states
        todo_states = tuple(STV.NEED_STATES | {PS.PENDING.value})
        state_ph = ",".join(["%s"] * len(todo_states))

        # SELECT keys to update, locking the chosen rows so other workers skip them
        # Added guard: require that at least one ESF-projected field is still
        # NULL.
        select_sql = f"""
            SELECT s.ScpKey
            FROM SideCarProcess s
            INNER JOIN EventSignatureFacts esf
                ON esf.EsfTopic0 = s.ScpGtlTopic0Bin
            WHERE s.ScpState IN ({state_ph})
              AND s.ScpDecisionSrc IS NULL
              AND s.ScpHeuristics = 0
              AND (s.ScpEventName IS NULL OR s.ScpHasAddr IS NULL OR s.ScpLikelyWallet IS NULL)
            ORDER BY s.ScpKey
            LIMIT %s
            FOR UPDATE SKIP LOCKED
        """

        # UPDATE the chosen keys only; preserve existing skip/reason unless ABI indicates no-wallet
        # or, if ABI indicates wallet recipient, clear the reason and keep skip
        # as-is (don’t force un-skip).
        update_sql_tmpl = """
            UPDATE SideCarProcess s
            INNER JOIN EventSignatureFacts esf
                ON esf.EsfTopic0 = s.ScpGtlTopic0Bin
            SET
                s.ScpQueue        = COALESCE(esf.EsfQueue, s.ScpQueue),
                s.ScpEventName    = COALESCE(esf.EsfEventName, s.ScpEventName),
                s.ScpHasAddr      = COALESCE(esf.EsfHasAddr, s.ScpHasAddr),
                s.ScpLikelyWallet = COALESCE(esf.EsfLikelyWallet, s.ScpLikelyWallet),

                /* Reason handling:
                   - If ABI says no addr: mark reason 'abi:no-address-params'
                   - Else if ABI says not likely wallet: 'abi:unlikely-wallet'
                   - Else (ABI positive): clear reason (NULL) but don't override an existing explicit reason
                     unless it was one of the ABI-derived reasons. */
                s.ScpNoWalletReason = CASE
                    WHEN COALESCE(esf.EsfHasAddr, 0) = 0 THEN 'abi:no-address-params'
                    WHEN COALESCE(esf.EsfLikelyWallet, 0) = 0 THEN 'abi:unlikely-wallet'
                    WHEN COALESCE(esf.EsfHasAddr, 0) = 1 AND COALESCE(esf.EsfLikelyWallet, 0) = 1
                         THEN NULL
                    ELSE s.ScpNoWalletReason
                END,

                s.ScpDecisionSrc    = 'abi',
                s.ScpSigEvaluatedAt = COALESCE(s.ScpSigEvaluatedAt, NOW()),
                s.ScpSkip           = CASE
                    WHEN (COALESCE(esf.EsfHasAddr, 0) = 0 OR COALESCE(esf.EsfLikelyWallet, 0) = 0) THEN 1
                    ELSE s.ScpSkip
                END,
                s.ScpUpdatedAt      = NOW()
            WHERE s.ScpKey IN ({key_placeholders})
              AND s.ScpDecisionSrc IS NULL
              AND s.ScpHeuristics = 0
        """

        # Deadlock/lock-timeout retry
        attempts = 0
        max_attempts = 5
        base_sleep = 0.12  # seconds

        while True:
            attempts += 1
            try:
                # one atomic tx for: pick keys (locked) -> update them
                with self.executor.transaction() as conn:
                    with conn.cursor() as cur:
                        # 1) pick & lock
                        cur.execute(select_sql, (*todo_states, limit))
                        rows = cur.fetchall()
                        picked = len(rows) if rows else 0
                        if not rows:
                            # nothing to do
                            conn.commit()
                            return 0

                        key_list = [
                            int(r["ScpKey"]) if isinstance(r, dict) else int(r[0]) for r in rows
                        ]
                        key_ph = ",".join(["%s"] * len(key_list))

                        # 2) update chosen keys
                        update_sql = update_sql_tmpl.format(key_placeholders=key_ph)
                        cur.execute(update_sql, tuple(key_list))
                        affected = getattr(cur, "rowcount", 0) or 0

                        # DEBUG breadcrumb: picked vs affected in this batch
                        try:
                            self.logger.debug(
                                "[ESF->SCP] batch picked=%d affected=%d", picked, affected
                            )
                        except Exception:
                            pass

                    conn.commit()
                    return int(affected)

            except Exception as e:
                msg = str(e)
                code = getattr(e, "args", [None])[0]
                transient = (
                    "Deadlock found when trying to get lock" in msg
                    or "Lock wait timeout exceeded" in msg
                    or "try restarting transaction" in msg
                    # MySQL lock wait timeout / deadlock
                    or code in (1205, 1213)
                )
                if transient and attempts < max_attempts:
                    delay = base_sleep * (2 ** (attempts - 1))
                    self.logger.warning(
                        f"[ESF->SCP] transient error attempt {attempts}/{max_attempts}: {e}; sleep {delay:.3f}s"
                    )
                    import time

                    time.sleep(delay)
                    continue

                self.logger.error(f"[ESF->SCP] update failed after {attempts} attempts: {e}")
                return 0

    def mark_sidecar_from_heuristics(self, limit: int) -> int:
        """
        Apply EventHeuristics in chunked, MySQL-safe way:
          1) Select+lock a slice of undecided, un-stamped keys that have a matching EH topic.
          2) Update exactly that slice in the same transaction.
        """
        # --- sanitize limit ---
        try:
            limit = int(limit)
            if limit <= 0:
                return 0
            # keep a ceiling to avoid large locks by mistake; tune as desired
            if limit > 20000:
                limit = 20000
        except Exception:
            return 0

        # SELECT keys to update, ensuring a matching EH exists; lock rows to
        # avoid collisions
        select_sql = """
            SELECT s.ScpKey
            FROM SideCarProcess s
            JOIN GetTxLogs g
              ON g.GtlKey = s.ScpGtlKey
            JOIN EventHeuristics eh
              ON eh.EhTopic0 = COALESCE(s.ScpGtlTopic0Bin, g.GtlTopic0)
            WHERE s.ScpHeuristics = 0
              AND s.ScpDecisionSrc IS NULL
            ORDER BY s.ScpKey
            LIMIT %s
            FOR UPDATE SKIP LOCKED
        """

        # UPDATE only the chosen keys; parameterize LIKE to avoid % conflicts
        update_sql_tmpl = """
            UPDATE SideCarProcess AS s
            JOIN GetTxLogs       AS g  ON g.GtlKey = s.ScpGtlKey
            JOIN EventHeuristics AS eh ON eh.EhTopic0 = COALESCE(s.ScpGtlTopic0Bin, g.GtlTopic0)
            SET
              /* Favor the smaller non-null queue; if s.ScpQueue is NULL, fall back to EH */
              s.ScpQueue = CASE
                             WHEN s.ScpQueue IS NULL THEN eh.EhQueue
                             ELSE LEAST(s.ScpQueue, eh.EhQueue)
                           END,
              s.ScpEventName    = COALESCE(s.ScpEventName, eh.EhEventName),
              s.ScpHasAddr      = COALESCE(s.ScpHasAddr, eh.EhHasAddr),
              s.ScpLikelyWallet = CASE
                                    WHEN s.ScpLikelyWallet IS NULL OR s.ScpLikelyWallet = 0
                                      THEN eh.EhLikelyWallet
                                    ELSE s.ScpLikelyWallet
                                  END,
              /* Reason handling (heuristics path):
                 - If EH says no addr -> 'heuristics:no-address'
                 - Else if unlikely wallet -> 'heuristics:unlikely-wallet'
                 - Else if EH positive and previous reason is heuristics-derived -> clear it
              */
              s.ScpNoWalletReason = CASE
                                      WHEN s.ScpDecisionSrc IS NULL AND eh.EhHasAddr = 0
                                        THEN 'heuristics:no-address'
                                      WHEN s.ScpDecisionSrc IS NULL AND eh.EhLikelyWallet = 0
                                        THEN 'heuristics:unlikely-wallet'
                                      WHEN s.ScpDecisionSrc IS NULL
                                           AND (eh.EhHasAddr = 1 OR eh.EhLikelyWallet = 1)
                                           AND s.ScpNoWalletReason LIKE %s
                                        THEN NULL
                                      ELSE s.ScpNoWalletReason
                                    END,
              s.ScpDecisionSrc    = COALESCE(s.ScpDecisionSrc, 'heuristics'),
              s.ScpSigEvaluatedAt = COALESCE(s.ScpSigEvaluatedAt, NOW()),
              s.ScpSkip           = CASE
                                      WHEN s.ScpDecisionSrc IS NULL
                                           AND eh.EhHasAddr = 0 AND eh.EhLikelyWallet = 0
                                        THEN 1
                                      ELSE COALESCE(s.ScpSkip, 0)
                                    END,
              s.ScpHeuristics     = 1,
              s.ScpUpdatedAt      = NOW()
            WHERE s.ScpKey IN ({placeholders})
              AND s.ScpHeuristics = 0
              AND s.ScpDecisionSrc IS NULL
        """

        attempts = 0
        max_attempts = 5
        base_sleep = 0.12  # seconds

        while True:
            attempts += 1
            try:
                with self.executor.transaction() as conn:
                    with conn.cursor() as cur:
                        # 1) Pick & lock keys that have a matching
                        # EventHeuristics row
                        cur.execute(select_sql, (limit,))
                        sel_rows = cur.fetchall()
                        if not sel_rows:
                            conn.commit()
                            return 0

                        # normalize to list[int]
                        key_list = [
                            int(r["ScpKey"]) if isinstance(r, dict) else int(r[0]) for r in sel_rows
                        ]
                        # 2) Update only those keys
                        placeholders = ",".join(["%s"] * len(key_list))
                        update_sql = update_sql_tmpl.format(placeholders=placeholders)
                        params = tuple(["heuristics:%"] + key_list)
                        cur.execute(update_sql, params)
                        affected = int(getattr(cur, "rowcount", 0) or 0)

                    conn.commit()
                    return affected

            except Exception as e:
                msg = str(e)
                code = getattr(e, "args", [None])[0]
                transient = (
                    "Deadlock found when trying to get lock" in msg
                    or "Lock wait timeout exceeded" in msg
                    or "try restarting transaction" in msg
                    # MySQL lock wait timeout / deadlock
                    or code in (1205, 1213)
                )
                if transient and attempts < max_attempts:
                    import time

                    delay = base_sleep * (2 ** (attempts - 1))
                    self.logger.warning(
                        f"[HEUR->SCP] transient error attempt {attempts}/{max_attempts}: {e}; sleep {delay:.3f}s"
                    )
                    time.sleep(delay)
                    continue

                self.logger.error(f"[HEUR->SCP] failed after {attempts} attempts: {e}")
                return 0

    # ----- Additional helper methods for batching -----

    def get_router_function_heuristics(self) -> List[Dict[str, Any]]:
        """
        Retrieve all FunctionHeuristics entries used for dynamic recipient slicing.

        Hardening:
        - Retries on transient MySQL errors (deadlock / lock wait timeout).
        - Parses JSON safely (FhRecipientPosJson).
        - Normalizes binary selector to lowercase hex.
        - Returns an empty list safely on any failure.
        - Logs total rows retrieved for observability.
        """

        sql = """
            SELECT
                FhSelector4,
                LOWER(HEX(FhSelector4))     AS SelectorHex,
                FhName,
                FhRecipientPosJson,
                FhHasRecipient,
                FhLikelyWallet,
                FhQueue,
                FhIsRouterLike
            FROM FunctionHeuristics
            WHERE COALESCE(FhIsRouterLike, 0) = 1
               OR (FhHasRecipient = 1 AND COALESCE(FhLikelyWallet, 0) = 1)
        """

        attempts = 0
        max_attempts = 5
        base_sleep_s = 0.12

        while True:
            attempts += 1
            try:
                res = self.executor.execute_query(sql)
                rows = getattr(res, "rows", []) or []

                out: List[Dict[str, Any]] = []
                for row in rows:
                    try:
                        # Ensure binary selector is hex string
                        selector_hex = None
                        if "FhSelector4" in row and row["FhSelector4"] is not None:
                            val = row["FhSelector4"]
                            selector_hex = (
                                val.hex() if isinstance(val, (bytes, bytearray)) else str(val)
                            )
                        elif "SelectorHex" in row:
                            selector_hex = str(row["SelectorHex"]).lower()

                        # Parse JSON positions (list of ints or [])
                        positions = []
                        if row.get("FhRecipientPosJson"):
                            try:
                                import json

                                parsed = json.loads(row["FhRecipientPosJson"])
                                if isinstance(parsed, list):
                                    positions = [
                                        int(x)
                                        for x in parsed
                                        if isinstance(x, (int, float, str)) and str(x).isdigit()
                                    ]
                            except Exception:
                                positions = []

                        out.append(
                            {
                                "selector_hex": selector_hex,
                                "name": row.get("FhName"),
                                "has_recipient": int(row.get("FhHasRecipient", 0) or 0),
                                "likely_wallet": int(row.get("FhLikelyWallet", 0) or 0),
                                "is_router_like": int(row.get("FhIsRouterLike", 0) or 0),
                                "recipient_positions": positions,
                                "queue": int(row.get("FhQueue", 0) or 0),
                            }
                        )
                    except Exception as parse_err:
                        self.logger.warning(f"[FH][router] parse error row={row}: {parse_err}")

                self.logger.debug(
                    f"[FH][router] loaded {len(out)} function heuristics (attempt={attempts})"
                )
                return out

            except Exception as e:
                msg = str(e)
                code = getattr(e, "args", [None])[0]
                transient = (
                    "Deadlock found when trying to get lock" in msg
                    or "Lock wait timeout exceeded" in msg
                    or "try restarting transaction" in msg
                    or code in (1205, 1213)
                )

                if transient and attempts < max_attempts:
                    import time

                    delay = base_sleep_s * (2 ** (attempts - 1))
                    self.logger.warning(
                        f"[FH][router] transient DB error attempt {attempts}/{max_attempts}: {e}; sleeping {delay:.3f}s"
                    )
                    time.sleep(delay)
                    continue

                self.logger.error(f"[FH][router] failed after {attempts} attempts: {e}")
                return []

    def set_needs_tx_flag(self, scp_keys: list[int], need: int = 1) -> int:
        """
        Flip ScpNeedsTx for the given SideCarProcess keys.

        Hardening:
        - Parameterized IN (...) clause (no f-string injection).
        - Auto-batches large key lists to avoid exceeding MySQL parameter limits.
        - Retries on transient MySQL errors (deadlock / lock wait timeout).
        - Logs affected count and batch stats.
        - Always returns an int (0 on failure).
        """

        if not scp_keys:
            return 0

        # --- normalize inputs ---
        try:
            need = 1 if int(need) != 0 else 0
        except Exception:
            need = 1

        # MySQL has a max of 65,535 placeholders per statement; stay far below
        # that.
        BATCH_SIZE = 1000
        total_affected = 0

        # Prepare retry settings
        max_attempts = 5
        base_sleep_s = 0.12

        # Chunk keys to avoid giant IN clauses
        for i in range(0, len(scp_keys), BATCH_SIZE):
            chunk = scp_keys[i : i + BATCH_SIZE]
            placeholders = ",".join(["%s"] * len(chunk))
            sql = f"""
                UPDATE SideCarProcess
                   SET ScpNeedsTx = %s,
                       ScpUpdatedAt = NOW()
                 WHERE ScpKey IN ({placeholders})
            """
            params = (need, *chunk)

            attempts = 0
            while True:
                attempts += 1
                try:
                    affected = self.executor.execute_non_query(sql, params) or 0
                    total_affected += int(affected)
                    break  # batch done

                except Exception as e:
                    msg = str(e)
                    code = getattr(e, "args", [None])[0]
                    transient = (
                        "Deadlock found when trying to get lock" in msg
                        or "Lock wait timeout exceeded" in msg
                        or "try restarting transaction" in msg
                        or code in (1205, 1213)  # MySQL transient errors
                    )

                    if transient and attempts < max_attempts:
                        import random
                        import time

                        delay = (base_sleep_s * (2 ** (attempts - 1))) * (
                            1.0 + random.random() * 0.25
                        )
                        self.logger.warning(
                            f"[SCP][needs_tx] transient error on batch {i//BATCH_SIZE+1}: {e}; retrying in {delay:.3f}s"
                        )
                        time.sleep(delay)
                        continue

                    self.logger.error(
                        f"[SCP][needs_tx] failed batch {i//BATCH_SIZE+1} after {attempts} attempts: {e}"
                    )
                    break  # give up this batch, move on

        self.logger.debug(
            f"[SCP][needs_tx] updated ScpNeedsTx={need} for {total_affected} rows "
            f"({len(scp_keys)} keys in {((len(scp_keys)-1)//BATCH_SIZE)+1} batches)"
        )
        return total_affected

    def flag_needstx_for_unmatched_events(self) -> int:
        """
        Set ScpNeedsTx=1 for logs where heuristics say no wallet,
        and transition PENDING/NEED_DECODE → NEED_FETCH_TX.

        Hardening:
        - Parameterized IN/CASE (no f-string injection).
        - Null-safe predicates via COALESCE.
        - Deadlock/lock-wait retry with exponential backoff + jitter.
        - Always returns int (0 on failure).
        - Keeps lane but normalizes 1/2/3 → 10/20/30; preserves 10/20/30; else → 10.
        """
        from dexswapx.entities.enums import ScpProcessingState as PS

        # Eligible states to touch; keep tuple for deterministic placeholder
        # count
        eligible_states = (
            PS.PENDING.value,
            PS.NEED_DECODE.value,
            PS.NEED_FETCH_TX.value,  # already queued for TX; just ensure flag/queue normalization
        )

        # Build placeholders for the WHERE IN (...)
        where_placeholders = ",".join(["%s"] * len(eligible_states))

        sql = f"""
            UPDATE SideCarProcess s
               SET
                   /* Always ensure TX visibility */
                   s.ScpNeedsTx = 1,

                   /* Push to TX only if still pre-TX */
                   s.ScpState = CASE
                       WHEN s.ScpState IN (%s, %s) THEN %s
                       ELSE s.ScpState
                   END,

                   /* Preserve lane & normalize legacy values (never write 1/2/3) */
                   s.ScpQueue = CASE
                       WHEN s.ScpQueue IN (1,2,3)     THEN s.ScpQueue * 10
                       WHEN s.ScpQueue IN (10,20,30)  THEN s.ScpQueue
                       ELSE 10
                   END,

                   s.ScpUpdatedAt = NOW()
             WHERE s.ScpState IN ({where_placeholders})
               AND COALESCE(s.ScpNeedsTx, 0) = 0
               AND s.ScpDecisionSrc = 'heuristics'
               AND COALESCE(s.ScpSkip, 0) = 0
               AND COALESCE(s.ScpHasAddr, 0) = 0
               AND COALESCE(s.ScpLikelyWallet, 0) = 0
        """

        # Params:
        #   1-3: the CASE transition (pending, need_decode) → need_fetch_tx
        #   4+:  WHERE IN (...) eligible states
        params = (
            PS.PENDING.value,
            PS.NEED_DECODE.value,
            PS.NEED_FETCH_TX.value,
            *eligible_states,
        )

        attempts = 0
        max_attempts = 5
        base_sleep_s = 0.12

        while True:
            attempts += 1
            try:
                affected = int(self.executor.execute_non_query(sql, params) or 0)
                self.logger.info(
                    "[SCP][needs_tx_unmatched] affected=%d (attempt=%d)", affected, attempts
                )
                return affected

            except Exception as e:
                msg = str(e)
                code = getattr(e, "args", [None])[0]
                transient = (
                    "Deadlock found when trying to get lock" in msg
                    or "Lock wait timeout exceeded" in msg
                    or "try restarting transaction" in msg
                    # MySQL: lock wait timeout / deadlock
                    or code in (1205, 1213)
                )
                if transient and attempts < max_attempts:
                    import random
                    import time

                    delay = (base_sleep_s * (2 ** (attempts - 1))) * (1.0 + random.random() * 0.25)
                    self.logger.warning(
                        "[SCP][needs_tx_unmatched] transient error attempt %d/%d: %s; sleeping %.3fs",
                        attempts,
                        max_attempts,
                        e,
                        delay,
                    )
                    time.sleep(delay)
                    continue

                self.logger.error(
                    "[SCP][needs_tx_unmatched] failed after %d attempts: %s",
                    attempts,
                    e,
                    exc_info=True,
                )
                return 0

    def count_total_wps(self) -> int:
        """
        Return total count of WalletProcessingState rows.

        Hardening:
        - Handles transient MySQL errors (deadlock / lock wait timeout).
        - Works whether executor returns dict or tuple rows.
        - Always returns an integer (0 on failure).
        - Adds lightweight logging for visibility.
        """
        sql = "SELECT COUNT(*) AS cnt FROM WalletProcessingState"

        attempts = 0
        max_attempts = 5
        base_sleep_s = 0.12  # seconds

        while True:
            attempts += 1
            try:
                res = self.executor.execute_query(sql)
                rows = getattr(res, "rows", []) or []

                if not rows:
                    self.logger.debug("[WPS][count] no rows returned; returning 0")
                    return 0

                row = rows[0]
                # handle dict or tuple
                if isinstance(row, dict):
                    count_val = row.get("cnt") or next(iter(row.values()), 0)
                else:
                    count_val = row[0] if row else 0

                count_int = int(count_val or 0)
                self.logger.debug(f"[WPS][count] total={count_int} (attempt={attempts})")
                return count_int

            except Exception as e:
                msg = str(e)
                code = getattr(e, "args", [None])[0]
                transient = (
                    "Deadlock found when trying to get lock" in msg
                    or "Lock wait timeout exceeded" in msg
                    or "try restarting transaction" in msg
                    or code in (1205, 1213)  # MySQL lock timeout / deadlock
                )

                if transient and attempts < max_attempts:
                    import random
                    import time

                    delay = (base_sleep_s * (2 ** (attempts - 1))) * (1.0 + random.random() * 0.25)
                    self.logger.warning(
                        f"[WPS][count] transient error attempt {attempts}/{max_attempts}: {e}; sleeping {delay:.3f}s"
                    )
                    time.sleep(delay)
                    continue

                self.logger.error(
                    f"[WPS][count] failed after {attempts} attempts: {e}", exc_info=True
                )
                return 0

    def apply_decode_outcome(
        self,
        scp_keys: Iterable[int],
        decision_src: str,
        has_addr: int,
        skip: Optional[int] = None,
        needs_tx: Optional[int] = None,
        needs_trace: Optional[int] = None,
    ) -> int:
        """
        Stamp decode decision flags for a batch of keys.

        Safety:
        - Validates decision_src against enum.
        - Batches large IN-lists (1k per batch).
        - Retries transient MySQL errors with exponential backoff + jitter.
        - Won’t overwrite an existing *different* ScpDecisionSrc.
        - Only updates flags that are provided (skip/needs_* are optional).
        """

        # --- normalize inputs ---
        keys = [int(k) for k in (scp_keys or []) if k is not None]
        if not keys:
            return 0

        if decision_src not in self._ALLOWED_DECISION_SRC:
            self.logger.error("apply_decode_outcome: invalid decision_src=%r", decision_src)
            return 0

        def _bit01(v: Optional[int]) -> Optional[int]:
            if v is None:
                return None
            try:
                return 1 if int(bool(v)) == 1 else 0
            except Exception:
                return 0

        has_addr_b = _bit01(has_addr)  # required
        skip_b = _bit01(skip)
        needs_tx_b = _bit01(needs_tx)
        needs_trace_b = _bit01(needs_trace)

        # --- build SET clause dynamically (only provided flags beyond has_addr) ---
        set_bits = [
            # Only set DecisionSrc if NULL or same as incoming (avoid
            # clobbering a different source)
            "ScpDecisionSrc = CASE WHEN ScpDecisionSrc IS NULL OR ScpDecisionSrc = %s THEN %s ELSE ScpDecisionSrc END",
            "ScpHasAddr = %s",
            "ScpUpdatedAt = NOW()",
            "ScpSigEvaluatedAt = COALESCE(ScpSigEvaluatedAt, NOW())",
        ]
        params_head = [decision_src, decision_src, has_addr_b]

        if skip_b is not None:
            set_bits.append("ScpSkip = %s")
            params_head.append(skip_b)
        if needs_tx_b is not None:
            set_bits.append("ScpNeedsTx = %s")
            params_head.append(needs_tx_b)
        if needs_trace_b is not None:
            set_bits.append("ScpNeedsTrace = %s")
            params_head.append(needs_trace_b)

        # Re-check predicate so we don't touch rows owned by a different decision source.
        # This still updates rows where ScpDecisionSrc is NULL or matches
        # incoming decision_src.
        base_where = " (ScpDecisionSrc IS NULL OR ScpDecisionSrc = %s) "

        # --- batching & retry settings ---
        BATCH = 1000
        max_attempts = 5
        base_sleep_s = 0.12

        total_affected = 0
        for i in range(0, len(keys), BATCH):
            chunk = keys[i : i + BATCH]
            placeholders = ",".join(["%s"] * len(chunk))

            sql = f"""
                UPDATE SideCarProcess
                   SET {", ".join(set_bits)}
                 WHERE {base_where}
                   AND ScpKey IN ({placeholders})
            """

            # params: head (decision src/flags) + where decision_src + keys
            params = tuple(params_head + [decision_src] + chunk)

            attempts = 0
            while True:
                attempts += 1
                try:
                    affected = int(self.executor.execute_non_query(sql, params) or 0)
                    total_affected += affected
                    break
                except Exception as e:
                    msg = str(e)
                    code = getattr(e, "args", [None])[0]
                    transient = (
                        "Deadlock found when trying to get lock" in msg
                        or "Lock wait timeout exceeded" in msg
                        or "try restarting transaction" in msg
                        or code in (1205, 1213)
                    )
                    if transient and attempts < max_attempts:
                        import random
                        import time

                        delay = (base_sleep_s * (2 ** (attempts - 1))) * (
                            1.0 + random.random() * 0.25
                        )
                        self.logger.warning(
                            "[SCP][apply_decode_outcome] transient batch %d err=%s; sleep %.3fs",
                            (i // BATCH) + 1,
                            e,
                            delay,
                        )
                        time.sleep(delay)
                        continue

                    self.logger.error(
                        "[SCP][apply_decode_outcome] failed batch %d after %d attempts: %s",
                        (i // BATCH) + 1,
                        attempts,
                        e,
                        exc_info=True,
                    )
                    break  # give up this batch

        self.logger.debug(
            "apply_decode_outcome: src=%s has_addr=%s skip=%s needs_tx=%s needs_trace=%s affected=%d (keys=%d)",
            decision_src,
            has_addr_b,
            skip_b,
            needs_tx_b,
            needs_trace_b,
            total_affected,
            len(keys),
        )
        return total_affected

    def transition_state(
        self,
        scp_keys: Iterable[int],
        from_state: str,
        to_state: str,
        worker_id: str,
        requeue_lane: Optional[int] = None,
        release_claim: bool = False,
        terminalize: bool = False,
        error_msg: Optional[str] = None,
        allow_drift: bool = False,
        require_claim: bool = True,
        allow_idempotent: bool = True,  # treat rows already at to_state as success
    ) -> int:
        """
        Change state for claimed rows owned by this worker.
        """

        TERMINAL_STATES = {"completed", "failed", "skipped"}
        VALID_STATES = {
            "queued",
            "work_decode",
            "need_fetch_tx",
            "need_tx_proc",
            "completed",
            "failed",
            "skipped",
        }
        # after VALID_STATES / TERMINAL_STATES and input parsing
        if from_state in TERMINAL_STATES and to_state not in TERMINAL_STATES and not allow_drift:
            self.logger.error(
                "transition_state: refusing terminal→non-terminal (from=%s, to=%s)",
                from_state,
                to_state,
            )
            return 0

        # --- input hardening ---
        try:
            keys = sorted({int(k) for k in (scp_keys or [])})
        except Exception:
            self.logger.error("transition_state: invalid scp_keys input")
            return 0
        if not keys:
            return 0

        if from_state not in VALID_STATES or to_state not in VALID_STATES:
            self.logger.error(
                "transition_state: invalid state (from=%s, to=%s)", from_state, to_state
            )
            return 0

        if require_claim:
            if not isinstance(worker_id, str) or not worker_id.strip():
                self.logger.error(
                    "transition_state: require_claim=True but worker_id is empty/invalid"
                )
                return 0
            worker_id = worker_id.strip()

        if requeue_lane is not None:
            # normalize legacy 1/2/3 → 10/20/30; clamp to [1, 10..90]
            if requeue_lane in (1, 2, 3):
                requeue_lane *= 10
            if requeue_lane not in (10, 20, 30, 40, 50, 60, 70, 80, 90):
                requeue_lane = 10

        if requeue_lane is not None:
            try:
                requeue_lane = int(requeue_lane)
                if requeue_lane < 0:
                    raise ValueError
            except Exception:
                self.logger.error("transition_state: invalid requeue_lane=%r", requeue_lane)
                return 0

        if to_state == "failed" and not error_msg:
            self.logger.warning(
                "transition_state: failing without error_msg; setting generic error"
            )
            error_msg = "unspecified failure"

        if terminalize and to_state not in TERMINAL_STATES:
            # Don’t stamp completion time for non-terminal targets
            terminalize = False

        # sanitize error_msg (strip control chars) and enforce 255 limit
        if error_msg:
            try:
                error_msg = "".join(ch if ch >= " " else " " for ch in str(error_msg))[:255]
            except Exception:
                error_msg = "error message unavailable"[:255]

        # --- fast path: from_state == to_state and idempotent allowed ---
        if allow_idempotent and from_state == to_state:
            if release_claim:
                CHUNK = 1000
                for i in range(0, len(keys), CHUNK):
                    chunk = keys[i : i + CHUNK]
                    placeholders = ",".join(["%s"] * len(chunk))
                    sql = f"""
                        UPDATE SideCarProcess
                           SET ScpClaimedBy=NULL, ScpClaimedAt=NULL, ScpUpdatedAt=NOW(6)
                         WHERE ScpKey IN ({placeholders}) AND ScpState=%s
                    """
                    try:
                        self.executor.execute_non_query(sql, tuple(chunk + [to_state]))
                    except Exception as e:
                        self.logger.warning(
                            "transition_state: release-claim noop chunk failed: %s", e
                        )
            return len(keys)

        # Common SET parts (use microsecond timestamps for better auditability)
        def _base_set_bits():
            bits = ["ScpState = %s", "ScpUpdatedAt = NOW(6)"]
            params = [to_state]
            if requeue_lane is not None:
                bits.append("ScpQueue = %s")
                params.append(int(requeue_lane))
            if release_claim:
                bits.extend(["ScpClaimedBy = NULL", "ScpClaimedAt = NULL"])
            if terminalize:
                bits.append("ScpCompletedAt = COALESCE(ScpCompletedAt, NOW(6))")
            if error_msg:
                bits.append("ScpLastError = %s")
                params.append(error_msg)
            else:
                if to_state != "failed":
                    bits.append("ScpLastError = NULL")
            return bits, params

        # Small retry helper for deadlocks / lock waits (handles errno, first
        # arg, or stringified)
        def _is_retryable_db_error(exc) -> bool:
            try:
                errno = getattr(exc, "errno", None)
                if errno in (1205, 1213):
                    return True
                # some drivers put code in args[0]
                arg0 = getattr(exc, "args", [None])[0]
                if isinstance(arg0, int) and arg0 in (1205, 1213):
                    return True
                s = str(arg0)
                return (
                    ("1205" in s)
                    or ("1213" in s)
                    or ("deadlock" in str(exc).lower())
                    or ("lock wait timeout" in str(exc).lower())
                )
            except Exception:
                return False

        def _exec_with_retry(fn, sql, params, max_tries=3):
            import random
            import time

            attempt = 0
            while True:
                attempt += 1
                try:
                    return fn(sql, params)
                except Exception as e:
                    if _is_retryable_db_error(e) and attempt < max_tries:
                        backoff = 0.05 * (1.5 ** (attempt - 1)) + random.random() * 0.02
                        try:
                            time.sleep(backoff)
                        except Exception:
                            pass
                        continue
                    raise

        # Chunk large IN() lists for safety
        CHUNK = 1000
        total_affected = 0

        set_bits, params_common = _base_set_bits()

        def _do_primary_update(chunk_keys):
            placeholders = ",".join(["%s"] * len(chunk_keys))
            where_conditions = [f"ScpKey IN ({placeholders})", "ScpState = %s"]
            if require_claim:
                where_conditions.append("ScpClaimedBy = %s")
            sql = f"""
                UPDATE SideCarProcess
                   SET {", ".join(set_bits)}
                 WHERE {" AND ".join(where_conditions)}
            """
            params_main = tuple(
                params_common
                + list(chunk_keys)
                + [from_state]
                + ([worker_id] if require_claim else [])
            )
            return int(_exec_with_retry(self.executor.execute_non_query, sql, params_main) or 0)

        def _select_already(chunk_keys):
            placeholders = ",".join(["%s"] * len(chunk_keys))
            sql = f"""
                SELECT ScpKey
                  FROM SideCarProcess
                 WHERE ScpKey IN ({placeholders}) AND ScpState = %s
            """
            params = tuple(list(chunk_keys) + [to_state])
            res = _exec_with_retry(self.executor.execute_query, sql, params)
            rows = getattr(res, "rows", res) or []

            def _row_key(r):
                try:
                    return int(r["ScpKey"])
                except Exception:
                    try:
                        return int(r[0])
                    except Exception:
                        return None

            return [k for k in (_row_key(r) for r in rows) if k is not None]

        def _release_claim(ids):
            if not ids:
                return
            placeholders = ",".join(["%s"] * len(ids))
            sql = f"""
                UPDATE SideCarProcess
                   SET ScpClaimedBy = NULL,
                       ScpClaimedAt = NULL,
                       ScpUpdatedAt = NOW(6)
                 WHERE ScpKey IN ({placeholders})
                   AND ScpState = %s
            """
            params = tuple(list(ids) + [to_state])
            _exec_with_retry(self.executor.execute_non_query, sql, params)

        def _do_relaxed_update_owned(chunk_keys):
            placeholders = ",".join(["%s"] * len(chunk_keys))
            set_bits_relaxed, params_relaxed = _base_set_bits()
            sql = f"""
                UPDATE SideCarProcess
                   SET {", ".join(set_bits_relaxed)}
                 WHERE ScpKey IN ({placeholders})
                   AND ScpClaimedBy = %s
                   AND ScpState NOT IN ('completed','failed','skipped')
            """
            params = tuple(params_relaxed + list(chunk_keys) + [worker_id])
            return int(_exec_with_retry(self.executor.execute_non_query, sql, params) or 0)

        try:
            # Process in chunks for safety
            for i in range(0, len(keys), CHUNK):
                chunk = keys[i : i + CHUNK]
                affected = _do_primary_update(chunk)
                total_affected += affected
                self.logger.debug(
                    "transition_state chunk: %s -> %s size=%d affected=%d (worker=%s)",
                    from_state,
                    to_state,
                    len(chunk),
                    affected,
                    worker_id,
                )

                # Idempotent success path for this chunk
                if allow_idempotent and affected < len(chunk):
                    already_ids = _select_already(chunk)
                    idempotent_ok = len(already_ids)
                    if release_claim and idempotent_ok:
                        _release_claim(already_ids)
                    total_affected += idempotent_ok
                    if idempotent_ok:
                        self.logger.info(
                            "transition_state (idempotent chunk): moved=%d already_at_%s=%d (worker=%s)",
                            affected,
                            to_state,
                            idempotent_ok,
                            worker_id,
                        )

                # Drift recovery per chunk if nothing moved and require_claim
                if allow_drift and affected == 0 and require_claim:
                    # Probe ownership only for the chunk
                    placeholders = ",".join(["%s"] * len(chunk))
                    probe_sql = f"""
                        SELECT ScpKey, ScpState, ScpClaimedBy
                          FROM SideCarProcess
                         WHERE ScpKey IN ({placeholders})
                    """
                    probe_res = _exec_with_retry(
                        self.executor.execute_query, probe_sql, tuple(chunk)
                    )
                    probe_rows = getattr(probe_res, "rows", probe_res) or []

                    owned_by_me = []
                    owned_by_other = 0
                    terminal = 0
                    for r in probe_rows:
                        try:
                            k = int(r["ScpKey"])
                            st = str(r["ScpState"])
                            owner = r["ScpClaimedBy"]
                        except Exception:
                            k = int(r[0])
                            st = str(r[1])
                            owner = r[2] if len(r) > 2 else None
                        if owner == worker_id:
                            owned_by_me.append(k)
                        elif owner:
                            owned_by_other += 1
                        if st in TERMINAL_STATES:
                            terminal += 1

                    moved_relaxed = 0
                    if owned_by_me:
                        moved_relaxed = _do_relaxed_update_owned(owned_by_me)
                        if moved_relaxed > 0:
                            self.logger.info(
                                "transition_state (drift recovery chunk): %s -> %s recovered %d/%d (worker=%s)",
                                from_state,
                                to_state,
                                moved_relaxed,
                                len(owned_by_me),
                                worker_id,
                            )
                            total_affected += moved_relaxed

                    if moved_relaxed == 0:
                        if owned_by_other and not owned_by_me:
                            self.logger.debug(
                                "transition_state (drift noop - not owner): %s -> %s, others=%d (worker=%s)",
                                from_state,
                                to_state,
                                owned_by_other,
                                worker_id,
                            )
                        elif terminal:
                            self.logger.debug(
                                "transition_state (drift noop - terminal): %s -> %s, terminal=%d (worker=%s)",
                                from_state,
                                to_state,
                                terminal,
                                worker_id,
                            )
                        else:
                            self.logger.warning(
                                "transition_state (drift failed): %s -> %s no updates for %d keys (worker=%s)",
                                from_state,
                                to_state,
                                len(chunk),
                                worker_id,
                            )

            # strict accounting after all chunks
            requested = len(keys)
            if total_affected != requested:
                self.logger.warning(
                    "transition_state (mismatch total): requested=%d ok=%d from=%s to=%s worker=%s",
                    requested,
                    total_affected,
                    from_state,
                    to_state,
                    worker_id,
                )

            return int(total_affected)

        except Exception as e:
            self.logger.error("transition_state failed: %s", e, exc_info=True)
            return 0

    def update_scp_processing_state(
        self,
        scp_keys: list[int],
        new_state: str,
        worker_id: str,
        require_claim: bool = False,  # ✅ default False to avoid stuck rows
    ) -> int:
        """
        State transition with queue normalization and TX-flag alignment.

        Args:
            scp_keys: List of ScpKey values to update
            new_state: Target state (need_fetch_tx, completed, etc)
            worker_id: Worker performing the update
            require_claim: If True, only update rows claimed by this worker.
                           If False, update regardless of claim (fixes stuck rows).

        Returns:
            Number of rows actually updated
        """
        # --- fast guards ---
        if not scp_keys:
            return 0

        # Validate target state via enum (raises ValueError if bad)
        try:
            target = PS(new_state).value
        except ValueError:
            self.logger.error("update_scp_processing_state: invalid target state: %r", new_state)
            return 0

        terminal_states = {PS.COMPLETED.value, PS.FAILED.value, PS.SKIPPED.value, PS.STALE.value}
        release_claim = target in terminal_states

        # Any state in the TX pipeline should ensure ScpNeedsTx = 1
        tx_states = {
            PS.NEED_FETCH_TX.value,
            PS.WORK_FETCH_TX.value,
            PS.NEED_TX_PROC.value,
            PS.WORK_TX_PROC.value,
        }

        # Normalize keys & chunk
        try:
            keys = [int(k) for k in scp_keys]
        except Exception:
            self.logger.error("update_scp_processing_state: invalid scp_keys payload")
            return 0
        if not keys:
            return 0

        # Queue normalization snippet
        queue_set_sql = """
            ScpQueue = CASE
                WHEN ScpQueue IN (1,2,3)    THEN ScpQueue * 10
                WHEN ScpQueue IN (10,20,30) THEN ScpQueue
                ELSE 10
            END
        """

        # Build SET/WHERE templates per terminal vs non-terminal
        if release_claim:
            # Terminal: release claim, stamp processed/completed, normalize
            # queue
            set_sql_common = f"""
                ScpState       = %s,
                ScpSkip        = CASE WHEN %s = 'skipped' THEN 1 ELSE ScpSkip END,
                ScpProcessedAt = COALESCE(ScpProcessedAt, NOW(6)),
                ScpCompletedAt = CASE
                                   WHEN %s IN ('completed','skipped','failed','stale')
                                   THEN COALESCE(ScpCompletedAt, NOW(6))
                                   ELSE ScpCompletedAt
                                 END,
                {queue_set_sql},
                ScpUpdatedAt   = NOW(6),
                ScpClaimedBy   = NULL,
                ScpClaimedAt   = NULL
            """
            if require_claim:
                where_suffix = "AND ScpClaimedBy = %s"

                def head_params_fn():
                    return [target, target, target, worker_id]

            else:
                where_suffix = ""

                def head_params_fn():
                    return [target, target, target]

        else:
            # Non-terminal: keep claim; flip state, normalize queue, set TX
            # flag if applicable
            set_sql_common = f"""
                ScpState     = %s,
                {queue_set_sql},
                ScpUpdatedAt = NOW(6)
            """
            if target in tx_states:
                set_sql_common += ", ScpNeedsTx = 1"
            if require_claim:
                where_suffix = "AND ScpClaimedBy = %s"

                def head_params_fn():
                    return [target, worker_id]

            else:
                where_suffix = ""

                def head_params_fn():
                    return [target]

        # Retry helper
        def _is_retryable_db_error(exc) -> bool:
            try:
                errno = getattr(exc, "errno", None)
                if errno in (1205, 1213):
                    return True
                arg0 = getattr(exc, "args", [None])[0]
                if isinstance(arg0, int) and arg0 in (1205, 1213):
                    return True
                s = f"{exc}"
                return ("deadlock" in s.lower()) or ("lock wait timeout" in s.lower())
            except Exception:
                return False

        def _exec_with_retry(sql, params, tries=5, base=0.12):
            import random
            import time

            attempt = 0
            while True:
                attempt += 1
                try:
                    return self.executor.execute_non_query(sql, params)
                except Exception as e:
                    if _is_retryable_db_error(e) and attempt < tries:
                        delay = (base * (2 ** (attempt - 1))) * (1.0 + 0.25 * random.random())
                        self.logger.warning(
                            "[SCP][update_state] transient err (attempt %d/%d): %s; sleep %.3fs",
                            attempt,
                            tries,
                            e,
                            delay,
                        )
                        time.sleep(delay)
                        continue
                    raise

        # Batch the updates
        BATCH = 1000
        total_updated = 0

        for i in range(0, len(keys), BATCH):
            chunk = keys[i : i + BATCH]
            placeholders = ",".join(["%s"] * len(chunk))

            sql = f"""
                UPDATE SideCarProcess
                   SET {set_sql_common}
                 WHERE ScpKey IN ({placeholders})
                 {where_suffix}
            """

            head_params = head_params_fn()
            # params order: head (state-dependent) + keys + (optional worker_id already in head_params)
            # but our templates put where_suffix (claimed_by) AFTER the IN list,
            # so place head params first, then keys, then claimed_by ONLY IF it's not already in head (handled above).
            # Since we already included claimed_by in head_params when require_claim=True,
            # we just append keys now.
            params = tuple(head_params + chunk)

            try:
                updated = int(_exec_with_retry(sql, params) or 0)
                total_updated += updated
            except Exception as e:
                self.logger.error(
                    "[SCP][update_state] batch %d failed (target=%s, require_claim=%s): %s",
                    (i // BATCH) + 1,
                    target,
                    require_claim,
                    e,
                    exc_info=True,
                )
                # continue to other batches

        # Post-update logging & optional diagnostics
        self.logger.debug(
            "update_scp_processing_state: set %s for %d/%d keys (worker=%s, require_claim=%s)",
            target,
            total_updated,
            len(keys),
            worker_id,
            require_claim,
        )

        if total_updated < len(keys):
            # Diagnostic (best-effort, single query)
            try:
                placeholders = ",".join(["%s"] * len(keys))
                diagnostic_sql = f"""
                    SELECT ScpKey, ScpState, ScpClaimedBy,
                           (ScpCompletedAt IS NOT NULL) AS is_completed
                    FROM SideCarProcess
                    WHERE ScpKey IN ({placeholders})
                """
                diag = self.executor.execute_query(diagnostic_sql, tuple(keys))
                rows = getattr(diag, "rows", []) or []

                found = (
                    {int(r["ScpKey"]) for r in rows}
                    if rows and isinstance(rows[0], dict)
                    else {int(r[0]) for r in rows}
                )

                wrong_claim, terminal, other_state = [], [], []
                for r in rows:
                    if isinstance(r, dict):
                        k = int(r["ScpKey"])
                        st = str(r["ScpState"])
                        cb = r["ScpClaimedBy"]
                        comp = bool(r["is_completed"])
                    else:
                        k = int(r[0])
                        st = str(r[1])
                        cb = r[2] if len(r) > 2 else None
                        comp = bool(r[3]) if len(r) > 3 else False

                    if st in terminal_states or comp:
                        terminal.append(f"{k}({st})")
                    elif require_claim and cb != worker_id:
                        who = cb if cb is not None else "NULL"
                        wrong_claim.append(f"{k}(claimed_by={who})")
                    else:
                        other_state.append(f"{k}({st})")

                missing = [k for k in keys if k not in found]
                reasons = []
                if terminal:
                    reasons.append(f"{len(terminal)} already terminal: {terminal[:5]}")
                if wrong_claim:
                    reasons.append(f"{len(wrong_claim)} wrong claim: {wrong_claim[:5]}")
                if other_state:
                    reasons.append(f"{len(other_state)} wrong state: {other_state[:5]}")
                if missing:
                    reasons.append(f"{len(missing)} not found: {missing[:5]}")

                self.logger.warning(
                    "⚠️ STATE UPDATE INCOMPLETE: %d/%d rows updated to %s (worker=%s, require_claim=%s) | Reasons: %s",
                    total_updated,
                    len(keys),
                    target,
                    worker_id,
                    require_claim,
                    " | ".join(reasons) if reasons else "unknown",
                )
            except Exception as e:
                self.logger.warning(
                    "⚠️ STATE UPDATE INCOMPLETE: %d/%d rows updated to %s (worker=%s, require_claim=%s) | "
                    "Diagnostic failed: %s",
                    total_updated,
                    len(keys),
                    target,
                    worker_id,
                    require_claim,
                    e,
                )

        return total_updated

    # add near your other SideCarProcess helpers
    def get_blocks_to_fetch(self, limit: int = 1000) -> list[int]:
        """
        Return distinct block numbers that currently require transaction fetch.
        Only honors state/flag; do not over-filter beyond that.

        Hardening:
        - Validates/clamps limit (1..50k).
        - Retries on transient DB errors with exponential backoff + jitter.
        - Tolerates dict/tuple row shapes.
        - Always returns a list[int] (empty on failure).
        """
        # --- validate/clamp limit ---
        try:
            limit = int(limit)
        except Exception:
            limit = 1000
        if limit <= 0:
            return []
        if limit > 50000:
            limit = 50000

        sql = """
            SELECT DISTINCT ScpGtlBlockNumber AS bn
              FROM SideCarProcess
             WHERE ScpState   = 'need_fetch_tx'
               AND COALESCE(ScpNeedsTx, 0) = 1
               AND ScpGtlBlockNumber IS NOT NULL
             ORDER BY ScpGtlBlockNumber
             LIMIT %s
        """

        # --- retry helpers ---
        def _is_retryable(e) -> bool:
            try:
                errno = getattr(e, "errno", None)
                if errno in (1205, 1213):
                    return True
                arg0 = getattr(e, "args", [None])[0]
                if isinstance(arg0, int) and arg0 in (1205, 1213):
                    return True
                s = str(e).lower()
                return "deadlock" in s or "lock wait timeout" in s
            except Exception:
                return False

        attempts, max_attempts, base = 0, 5, 0.12
        while True:
            attempts += 1
            try:
                res = self.executor.execute_query(sql, (limit,))
                rows = getattr(res, "rows", []) or []

                out: list[int] = []
                for r in rows:
                    try:
                        # dict row
                        bn = r.get("bn")
                    except AttributeError:
                        bn = None
                    if bn is None:
                        # tuple row fallback
                        try:
                            bn = r[0]
                        except Exception:
                            bn = None
                    if bn is not None:
                        try:
                            out.append(int(bn))
                        except Exception:
                            continue

                # distinct + order already enforced; no need to de-dupe/sort
                # again
                return out

            except Exception as e:
                if _is_retryable(e) and attempts < max_attempts:
                    import random
                    import time

                    delay = (base * (2 ** (attempts - 1))) * (1.0 + 0.25 * random.random())
                    self.logger.warning(
                        "[SCP][blocks_to_fetch] transient error attempt %d/%d: %s; sleeping %.3fs",
                        attempts,
                        max_attempts,
                        e,
                        delay,
                    )
                    time.sleep(delay)
                    continue

                self.logger.error(
                    "[SCP][blocks_to_fetch] failed after %d attempts: %s",
                    attempts,
                    e,
                    exc_info=True,
                )
                return []

    def claim_blocks_for_tx_fetch(
        self, worker_id: str, max_blocks: int, slice_size_limit: int = None  # None = use config
    ) -> tuple[int, list[int]]:
        """
        Claim a batch of blocks for transaction metadata fetching.

        Returns: (claimed_block_count, claimed_block_numbers)

        Hardening:
        - Validates inputs; clamps slice size.
        - Uses JOIN-on-min-key pattern so FOR UPDATE SKIP LOCKED locks base rows (MySQL-safe).
        - Retries on transient (deadlock/lock wait) with backoff+jitter.
        - Counts *distinct* blocks actually moved to work_fetch_tx (not raw rowcount).
        - Works even if some blocks race-move between SELECT and UPDATE.
        - Falls back if FORCE INDEX references a non-existent key.
        - Metrics are optional (no-op if not injected).
        """
        import random
        import time

        # --- tiny safe metrics wrapper (no-op if self.metrics missing) ---
        _metrics = getattr(self, "metrics", None)

        def _m(name: str, *args, **kwargs):
            try:
                if _metrics and hasattr(_metrics, "increment"):
                    _metrics.increment(name, *args, **kwargs)
            except Exception:
                pass

        # --- guard & slice sizing ---
        try:
            mb = int(max_blocks)
        except Exception:
            mb = 0
        if mb <= 0:
            self.logger.debug("claim_blocks_for_tx_fetch: max_blocks<=0, nothing to do")
            return 0, []

        if slice_size_limit is None:
            # tolerant config fetch; requires self._cfg_int to exist
            slice_size_limit = self._cfg_int("fw_claim_block_slice_size", 50)
        try:
            slice_size = max(1, min(int(mb), int(slice_size_limit)))
        except Exception:
            slice_size = 50

        # --- worker id guard (helps diagnostics) ---
        if not isinstance(worker_id, str) or not worker_id.strip():
            self.logger.error("claim_blocks_for_tx_fetch: invalid worker_id")
            return 0, []
        worker_id = worker_id.strip()

        attempts = 0
        max_attempts = 5
        TRANSIENT_ERRORS = (
            getattr(self.executor, "DeadlockError", Exception),
            getattr(self.executor, "LockTimeoutError", Exception),
        )

        # --- Phase 1 SQL (with/without index hint) + fallback helper ---
        sql_with_hint = """
            SELECT s.ScpKey, s.ScpGtlBlockNumber AS bn
            FROM SideCarProcess AS s
            JOIN (
                SELECT
                    ScpGtlBlockNumber AS bn,
                    MIN(ScpKey)       AS min_key
                FROM SideCarProcess
                WHERE ScpState   = 'need_fetch_tx'
                  AND ScpNeedsTx = 1
                  AND ScpGtlBlockNumber IS NOT NULL
                GROUP BY ScpGtlBlockNumber
                ORDER BY bn
                LIMIT %s
            ) pick
              ON pick.min_key = s.ScpKey
            FOR UPDATE SKIP LOCKED
        """

        sql_no_hint = """
            SELECT s.ScpKey, s.ScpGtlBlockNumber AS bn
            FROM SideCarProcess AS s
            JOIN (
                SELECT
                    ScpGtlBlockNumber AS bn,
                    MIN(ScpKey)       AS min_key
                FROM SideCarProcess
                WHERE ScpState   = 'need_fetch_tx'
                  AND ScpNeedsTx = 1
                  AND ScpGtlBlockNumber IS NOT NULL
                GROUP BY ScpGtlBlockNumber
                ORDER BY bn
                LIMIT %s
            ) pick
              ON pick.min_key = s.ScpKey
            FOR UPDATE SKIP LOCKED
        """

        def _select_blocks_with_fallback(limit: int):
            try:
                return self.executor.execute_query(sql_with_hint, (limit,))
            except Exception as e:
                msg = str(e)
                # MySQL 1176: "Key '...' doesn't exist in table ..."
                if "1176" in msg or "doesn't exist in table" in msg:
                    self.logger.warning(
                        "Index scp_state_needs_tx_block missing; retrying SELECT without FORCE INDEX"
                    )
                    return self.executor.execute_query(sql_no_hint, (limit,))
                raise

        while attempts < max_attempts:
            attempts += 1
            try:
                with self.executor.transaction():
                    # PHASE 1 — Pick & lock exactly one base row per block
                    # (with fallback if index missing)
                    res = _select_blocks_with_fallback(slice_size)
                    rows = getattr(res, "rows", []) or []
                    if not rows:
                        _m("claim_blocks_no_work")
                        self.logger.debug("Worker %s: No unclaimed blocks available", worker_id)
                        return 0, []

                    bns = []
                    for r in rows:
                        try:
                            bns.append(int(r["bn"]))
                        except Exception:
                            bns.append(int(r[1]))
                    # preserve order & dedupe
                    seen = set()
                    bns = [bn for bn in bns if not (bn in seen or seen.add(bn))]

                    # PHASE 2 — Move all rows for those blocks into
                    # work_fetch_tx and claim them.
                    placeholders = ",".join(["%s"] * len(bns))
                    update_sql = f"""
                        UPDATE SideCarProcess
                           SET ScpState     = 'work_fetch_tx',
                               ScpClaimedBy = %s,
                               ScpClaimedAt = UTC_TIMESTAMP(),
                               ScpUpdatedAt = UTC_TIMESTAMP()
                         WHERE ScpState     = 'need_fetch_tx'
                           AND ScpNeedsTx   = 1
                           AND ScpGtlBlockNumber IN ({placeholders})
                    """
                    params = (worker_id, *bns)
                    affected_rows = int(self.executor.execute_non_query(update_sql, params) or 0)

                    # PHASE 3 — Determine how many distinct blocks actually
                    # flipped.
                    verify_sql = f"""
                        SELECT COUNT(DISTINCT ScpGtlBlockNumber) AS cnt
                          FROM SideCarProcess
                         WHERE ScpState       = 'work_fetch_tx'
                           AND ScpClaimedBy   = %s
                           AND ScpGtlBlockNumber IN ({placeholders})
                    """
                    vres = self.executor.execute_query(verify_sql, (worker_id, *bns))
                    vrows = getattr(vres, "rows", []) or []
                    claimed_blocks = 0
                    if vrows:
                        try:
                            claimed_blocks = int(vrows[0].get("cnt", 0))
                        except Exception:
                            claimed_blocks = int(vrows[0][0])

                    if claimed_blocks < len(bns):
                        self.logger.info(
                            "Worker %s: Selected %d blocks; claimed %d (some raced away).",
                            worker_id,
                            len(bns),
                            claimed_blocks,
                        )
                        _m("claim_blocks_partial_success")
                    else:
                        self.logger.info(
                            "Worker %s: Claimed %d blocks [%s–%s] (rows=%d)",
                            worker_id,
                            claimed_blocks,
                            min(bns),
                            max(bns),
                            affected_rows,
                        )
                        _m("claim_blocks_success", claimed_blocks)

                    return claimed_blocks, bns

            except TRANSIENT_ERRORS as e:
                sleep_s = min(1.0 * (2 ** (attempts - 1)), 5.0) + random.uniform(0, 0.25)
                self.logger.debug(
                    "Worker %s: Transient error on attempt %d/%d: %s; backoff %.3fs",
                    worker_id,
                    attempts,
                    max_attempts,
                    type(e).__name__,
                    sleep_s,
                )
                time.sleep(sleep_s)
                _m("claim_blocks_retry", tags={"error": type(e).__name__})
            except Exception as e:
                self.logger.error(
                    "Worker %s: Non-transient error during claim", worker_id, exc_info=True
                )
                _m("claim_blocks_error", tags={"error": type(e).__name__})
                raise

        self.logger.warning(
            "Worker %s: Failed to claim blocks after %d attempts (persistent contention)",
            worker_id,
            max_attempts,
        )
        _m("claim_blocks_exhausted")
        return 0, []

    def _cfg_int(self, key: str, default: int) -> int:
        try:
            if hasattr(self.config, "get_int"):
                return int(self.config.get_int(key, default))
            if hasattr(self.config, "get"):
                v = self.config.get(key, default)
                return int(v if v is not None else default)
        except Exception:
            pass
        return int(default)

    def advance_blocks_to_need_tx_proc(self, block_numbers: list[int]) -> int:
        """
        Advance all rows in the given blocks from 'work_fetch_tx' → 'need_tx_proc'.

        Hardening:
        - Validates/coerces block numbers; dedup + sort.
        - Batches IN (...) to keep statements small.
        - Retries on deadlock / lock-wait with exponential backoff + jitter.
        - Aligns TX flag: sets ScpNeedsTx=0 once fetch is complete.
        - Releases claim and stamps high-resolution timestamps.
        - Always returns an int (0 on failure).
        """
        # --- guard & normalize inputs ---
        if not block_numbers:
            return 0
        try:
            bns = sorted({int(b) for b in block_numbers})
        except Exception:
            self.logger.error("[SCP][advance_need_tx_proc] invalid block_numbers payload")
            return 0
        if not bns:
            return 0

        # --- retry helpers ---
        def _is_retryable(e) -> bool:
            try:
                errno = getattr(e, "errno", None)
                if errno in (1205, 1213):
                    return True
                arg0 = getattr(e, "args", [None])[0]
                if isinstance(arg0, int) and arg0 in (1205, 1213):
                    return True
                s = str(e).lower()
                return "deadlock" in s or "lock wait timeout" in s
            except Exception:
                return False

        def _exec_with_retry(sql, params, tries=5, base=0.12):
            import random
            import time

            attempt = 0
            while True:
                attempt += 1
                try:
                    return self.executor.execute_non_query(sql, params)
                except Exception as e:
                    if _is_retryable(e) and attempt < tries:
                        delay = (base * (2 ** (attempt - 1))) * (1.0 + 0.25 * random.random())
                        self.logger.warning(
                            "[SCP][advance_need_tx_proc] transient err (attempt %d/%d): %s; sleep %.3fs",
                            attempt,
                            tries,
                            e,
                            delay,
                        )
                        time.sleep(delay)
                        continue
                    raise

        # --- SQL template ---
        # We drop claim, flip state, and mark fetch complete by setting
        # ScpNeedsTx = 0.
        set_sql = """
            ScpState     = 'need_tx_proc',
            ScpNeedsTx   = 0,
            ScpClaimedBy = NULL,
            ScpClaimedAt = NULL,
            ScpUpdatedAt = NOW(6)
        """

        total = 0
        BATCH = 1000
        for i in range(0, len(bns), BATCH):
            chunk = bns[i : i + BATCH]
            ph = ",".join(["%s"] * len(chunk))
            sql = f"""
                UPDATE SideCarProcess
                   SET {set_sql}
                 WHERE ScpState         = 'work_fetch_tx'
                   AND ScpGtlBlockNumber IN ({ph})
            """
            try:
                res = _exec_with_retry(sql, tuple(chunk))
                # tolerate executors that return either a result object or an
                # int
                affected = 0
                try:
                    affected = int(
                        getattr(res, "rowcount", 0) or getattr(res, "affected_rows", 0) or res or 0
                    )
                except Exception:
                    affected = int(res or 0)
                total += affected
            except Exception as e:
                self.logger.error(
                    "[SCP][advance_need_tx_proc] batch %d failed: %s",
                    (i // BATCH) + 1,
                    e,
                    exc_info=True,
                )
                # continue with other batches

        self.logger.debug(
            "[SCP][advance_need_tx_proc] advanced %d rows across %d blocks (batches=%d)",
            total,
            len(bns),
            ((len(bns) - 1) // BATCH) + 1,
        )
        return total

    def clear_needstx_flags_for_blocks(self, blocks: list[int], limit_per_pass: int = 5000) -> int:
        """
        Deadlock-safe: pick rows by PK with FOR UPDATE SKIP LOCKED, then update by ScpKey in chunks.
        Requires MySQL 8.0+.
        Recommended index: (ScpNeedsTx, ScpGtlBlockNumber, ScpKey).
        """
        # --- input hardening ---
        if not blocks:
            return 0
        try:
            # dedupe/sort for stable scans (smaller locking windows)
            blocks = sorted({int(b) for b in blocks})
        except Exception:
            self.logger.error("[SCP][clear_needstx] invalid blocks payload")
            return 0
        if not blocks:
            return 0

        try:
            limit_per_pass = max(1, int(limit_per_pass))
        except Exception:
            limit_per_pass = 5000
        # clamp to keep lock windows short
        if limit_per_pass > 20000:
            limit_per_pass = 20000

        # tunables (optionally move to config later)
        BLOCK_CHUNK = 400  # number of block numbers per scan chunk
        KEY_CHUNK = 500  # number of keys per UPDATE ... IN (...)

        total_cleared = 0

        # transient detector
        def _is_retryable(e) -> bool:
            try:
                errno = getattr(e, "errno", None)
                if errno in (1205, 1213):  # lock wait / deadlock
                    return True
                arg0 = getattr(e, "args", [None])[0]
                if isinstance(arg0, int) and arg0 in (1205, 1213):
                    return True
                s = str(e).lower()
                return "deadlock" in s or "lock wait timeout" in s
            except Exception:
                return False

        for b0 in range(0, len(blocks), BLOCK_CHUNK):
            block_slice = blocks[b0 : b0 + BLOCK_CHUNK]
            if not block_slice:
                continue

            ph_blocks = ",".join(["%s"] * len(block_slice))

            # Keep draining this slice until no rows remain
            while True:
                try:
                    with self.executor.transaction() as _conn:
                        # 1) Pick & lock keys deterministically, skipping those locked elsewhere.
                        # FORCE INDEX matches the recommended (ScpNeedsTx,
                        # ScpGtlBlockNumber, ScpKey).
                        pick_sql = f"""
                            SELECT ScpKey
                              FROM SideCarProcess
                             WHERE ScpNeedsTx = 1
                               AND ScpGtlBlockNumber IN ({ph_blocks})
                             ORDER BY ScpKey
                             LIMIT %s
                             FOR UPDATE SKIP LOCKED
                        """
                        # NOTE: don't pass extra executor kwargs; stick to SQL
                        pick_res = self.executor.execute_query(
                            pick_sql, tuple(block_slice + [limit_per_pass])
                        )
                        pick_rows = getattr(pick_res, "rows", []) or []

                        keys: list[int] = []
                        for r in pick_rows:
                            try:
                                keys.append(int(r["ScpKey"]))
                            except Exception:
                                try:
                                    keys.append(int(r[0]))
                                except Exception:
                                    continue

                        if not keys:
                            break  # nothing left in this slice

                        # 2) Update locked keys in small IN() batches to
                        # minimize lock hold time.
                        for i in range(0, len(keys), KEY_CHUNK):
                            chunk = keys[i : i + KEY_CHUNK]
                            ph_keys = ",".join(["%s"] * len(chunk))
                            upd_sql = f"""
                                UPDATE SideCarProcess
                                   SET ScpNeedsTx = 0,
                                       ScpUpdatedAt = NOW(6)
                                 WHERE ScpNeedsTx = 1
                                   AND ScpKey IN ({ph_keys})
                            """
                            # execute inside the same transaction; row locks
                            # are already held
                            rc = int(self.executor.execute_non_query(upd_sql, tuple(chunk)) or 0)
                            total_cleared += rc

                    # loop again: there may be more rows in this slice
                except Exception as e:
                    if _is_retryable(e):
                        import random
                        import time

                        delay = 0.08 + random.random() * 0.06
                        self.logger.warning(
                            "[SCP][clear_needstx] transient on blocks [%s..%s]: %s; retry in %.3fs",
                            block_slice[0],
                            block_slice[-1],
                            e,
                            delay,
                        )
                        time.sleep(delay)
                        continue
                    # non-transient: log and break out of this slice to avoid
                    # infinite loop
                    self.logger.error(
                        "[SCP][clear_needstx] error on blocks [%s..%s]: %s",
                        block_slice[0],
                        block_slice[-1],
                        e,
                        exc_info=True,
                    )
                    break

        self.logger.debug(
            "[SCP][clear_needstx] Cleared ScpNeedsTx on %d rows across %d blocks",
            total_cleared,
            len(blocks),
        )
        return total_cleared

    def claim_tx_for_processing(
        self, limit: int, worker_id: str, stale_minutes: int = 30
    ) -> list[int]:
        """
        Claim a batch of SideCarProcess rows for TX processing.
        Transitions: need_tx_proc → work_tx_proc (or reclaims stale work_tx_proc).
        Returns the claimed ScpKey list.

        Hardening:
        - Validates inputs; clamps limits.
        - Single-transaction pick-and-claim with FOR UPDATE SKIP LOCKED to avoid collisions.
        - Reclaims *stale* work_tx_proc (older than `stale_minutes`).
        - Retry on deadlocks/lock wait timeouts with jittered backoff.
        - Update predicate re-checks eligibility to avoid racing with other workers.
        """
        # --- input guards ---
        try:
            limit = max(1, min(int(limit), 5000))
        except Exception:
            limit = 1000

        if not isinstance(worker_id, str) or not worker_id.strip():
            self.logger.error("[SCP][claim_tx_proc] invalid worker_id")
            return []
        worker_id = worker_id.strip()

        try:
            stale_minutes = max(1, min(int(stale_minutes), 24 * 60))
        except Exception:
            stale_minutes = 30

        # --- retry helpers ---
        def _is_retryable(e) -> bool:
            try:
                errno = getattr(e, "errno", None)
                if errno in (1205, 1213):  # lock wait / deadlock
                    return True
                arg0 = getattr(e, "args", [None])[0]
                if isinstance(arg0, int) and arg0 in (1205, 1213):
                    return True
                s = str(e).lower()
                return "deadlock" in s or "lock wait timeout" in s
            except Exception:
                return False

        attempts, max_attempts, base = 0, 5, 0.12

        while attempts < max_attempts:
            attempts += 1
            try:
                with self.executor.transaction():
                    # PHASE 1: Pick & lock eligible keys, skipping rows already
                    # locked by others.
                    pick_sql = """
                        SELECT ScpKey
                        FROM SideCarProcess
                        WHERE (ScpState = 'need_tx_proc')
                           OR (ScpState = 'work_tx_proc'
                               AND (ScpClaimedAt IS NULL OR ScpClaimedAt < DATE_SUB(UTC_TIMESTAMP(), INTERVAL %s MINUTE)))
                        ORDER BY ScpKey
                        LIMIT %s
                        FOR UPDATE SKIP LOCKED
                    """
                    pick_res = self.executor.execute_query(pick_sql, (stale_minutes, limit))
                    rows = getattr(pick_res, "rows", []) or []
                    if not rows:
                        return []

                    keys = []
                    for r in rows:
                        try:
                            keys.append(int(r["ScpKey"]))
                        except Exception:
                            keys.append(int(r[0]))

                    # PHASE 2: Claim exactly those keys, but re-check eligibility to avoid races.
                    # Only move rows that are still in 'need_tx_proc' OR 'stale
                    # work_tx_proc'.
                    placeholders = ",".join(["%s"] * len(keys))
                    claim_sql = f"""
                        UPDATE SideCarProcess
                           SET ScpState     = 'work_tx_proc',
                               ScpClaimedBy = %s,
                               ScpClaimedAt = UTC_TIMESTAMP(),
                               ScpUpdatedAt = UTC_TIMESTAMP()
                         WHERE ScpKey IN ({placeholders})
                           AND (
                                 ScpState = 'need_tx_proc'
                              OR (ScpState = 'work_tx_proc'
                                  AND (ScpClaimedAt IS NULL
                                       OR ScpClaimedAt < DATE_SUB(UTC_TIMESTAMP(), INTERVAL %s MINUTE)))
                           )
                    """
                    params = (worker_id, *keys, stale_minutes)
                    self.executor.execute_non_query(claim_sql, params)

                    # Optional verify pass: ensure we only return keys actually
                    # assigned to us now.
                    verify_sql = f"""
                        SELECT ScpKey
                          FROM SideCarProcess
                         WHERE ScpKey IN ({placeholders})
                           AND ScpState = 'work_tx_proc'
                           AND ScpClaimedBy = %s
                    """
                    vres = self.executor.execute_query(verify_sql, (*keys, worker_id))
                    vrows = getattr(vres, "rows", []) or []
                    claimed = []
                    for r in vrows:
                        try:
                            claimed.append(int(r["ScpKey"]))
                        except Exception:
                            claimed.append(int(r[0]))

                    if not claimed:
                        # extremely rare race: someone pre-empted us between
                        # pick/claim windows
                        self.logger.info(
                            "[SCP][claim_tx_proc] picked %d but ended with 0 claimed (race)",
                            len(keys),
                        )
                        return []

                    return claimed

            except Exception as e:
                if _is_retryable(e) and attempts < max_attempts:
                    import random
                    import time

                    delay = (base * (2 ** (attempts - 1))) * (1.0 + 0.25 * random.random())
                    self.logger.warning(
                        "[SCP][claim_tx_proc] transient error attempt %d/%d: %s; sleeping %.3fs",
                        attempts,
                        max_attempts,
                        e,
                        delay,
                    )
                    time.sleep(delay)
                    continue

                self.logger.error("[SCP][claim_tx_proc] failed: %s", e, exc_info=True)
                return []

    def finalize_tx_proc_success(
        self, success_keys: list[int], to_need_trace_keys: list[int] | None = None
    ) -> int:
        """
        Mark processed keys as completed, optionally route a subset to need_fetch_trace.

        Hardening:
        - Validates/coerces keys; dedup and prevents overlap (trace takes precedence over completed).
        - Batches large IN(...) updates.
        - Retries on deadlock/lock-wait with exponential backoff + jitter.
        - Uses high-resolution timestamps (NOW(6)); clears claim; aligns flags (NeedsTx=0).
        - Always returns an int (0 on failure).
        """
        # --- normalize inputs ---
        try:
            succ_set = {int(k) for k in (success_keys or [])}
            trace_set = {int(k) for k in (to_need_trace_keys or [])}
        except Exception:
            self.logger.error("[SCP][finalize_tx_success] invalid key payloads")
            return 0

        if not succ_set and not trace_set:
            return 0

        # Route-to-trace overrides completed if there is overlap
        # completed_keys = success_keys - to_need_trace_keys
        completed_keys = sorted(succ_set - trace_set)
        trace_only_keys = sorted(trace_set)  # these move to need_fetch_trace

        # --- retry helpers ---
        def _is_retryable(e) -> bool:
            try:
                errno = getattr(e, "errno", None)
                if errno in (1205, 1213):
                    return True
                arg0 = getattr(e, "args", [None])[0]
                if isinstance(arg0, int) and arg0 in (1205, 1213):
                    return True
                s = str(e).lower()
                return "deadlock" in s or "lock wait timeout" in s
            except Exception:
                return False

        def _exec_with_retry(sql, params, tries=5, base=0.12):
            import random
            import time

            attempt = 0
            while True:
                attempt += 1
                try:
                    return self.executor.execute_non_query(sql, params)
                except Exception as e:
                    if _is_retryable(e) and attempt < tries:
                        delay = (base * (2 ** (attempt - 1))) * (1.0 + 0.25 * random.random())
                        self.logger.warning(
                            "[SCP][finalize_tx_success] transient err (attempt %d/%d): %s; sleep %.3fs",
                            attempt,
                            tries,
                            e,
                            delay,
                        )
                        time.sleep(delay)
                        continue
                    raise

        total = 0
        BATCH = 1000

        # --- 1) Complete rows (success) ---
        if completed_keys:
            set_sql_done = """
                ScpNeedsTx     = 0,
                ScpState       = 'completed',
                ScpProcessedAt = COALESCE(ScpProcessedAt, NOW(6)),
                ScpCompletedAt = COALESCE(ScpCompletedAt, NOW(6)),
                ScpUpdatedAt   = NOW(6),
                ScpClaimedBy   = NULL,
                ScpClaimedAt   = NULL
            """
            for i in range(0, len(completed_keys), BATCH):
                chunk = completed_keys[i : i + BATCH]
                ph = ",".join(["%s"] * len(chunk))
                sql_done = f"""
                    UPDATE SideCarProcess
                       SET {set_sql_done}
                     WHERE ScpKey IN ({ph})
                """
                try:
                    res = _exec_with_retry(sql_done, tuple(chunk))
                    affected = int(
                        getattr(res, "rowcount", 0) or getattr(res, "affected_rows", 0) or res or 0
                    )
                    total += affected
                except Exception as e:
                    self.logger.error(
                        "[SCP][finalize_tx_success] complete-batch %d failed: %s",
                        (i // BATCH) + 1,
                        e,
                        exc_info=True,
                    )
                    # continue with other batches

        # --- 2) Route a subset to need_fetch_trace ---
        if trace_only_keys:
            set_sql_trace = """
                ScpNeedsTx     = 0,
                ScpNeedsTrace  = 1,
                ScpState       = 'need_fetch_trace',
                ScpProcessedAt = COALESCE(ScpProcessedAt, NOW(6)),
                ScpUpdatedAt   = NOW(6),
                ScpClaimedBy   = NULL,
                ScpClaimedAt   = NULL
            """
            for i in range(0, len(trace_only_keys), BATCH):
                chunk = trace_only_keys[i : i + BATCH]
                ph = ",".join(["%s"] * len(chunk))
                sql_trace = f"""
                    UPDATE SideCarProcess
                       SET {set_sql_trace}
                     WHERE ScpKey IN ({ph})
                """
                try:
                    res2 = _exec_with_retry(sql_trace, tuple(chunk))
                    affected = int(
                        getattr(res2, "rowcount", 0)
                        or getattr(res2, "affected_rows", 0)
                        or res2
                        or 0
                    )
                    total += affected
                except Exception as e:
                    self.logger.error(
                        "[SCP][finalize_tx_success] trace-batch %d failed: %s",
                        (i // BATCH) + 1,
                        e,
                        exc_info=True,
                    )
                    # continue with other batches

        self.logger.debug(
            "[SCP][finalize_tx_success] completed=%d keys, to_trace=%d keys, affected_rows=%d",
            len(completed_keys),
            len(trace_only_keys),
            total,
        )
        return int(total)

    def finalize_tx_proc_failure(
        self, retry_keys: list[int], failed_keys: list[int], err_msg: str, worker_id: str
    ) -> None:
        """
        Route retryable failures back to need_tx_proc, non-retryable to failed.

        Hardening:
        - Validates/coerces keys; dedup and prevents overlap (failed takes precedence).
        - Batches large IN(...) updates.
        - Retries on deadlock/lock-wait with exponential backoff + jitter.
        - Uses high-resolution timestamps (NOW(6)); clears claim.
        - Truncates/sanitizes error message.
        - Restricts updates to TX-processing states to avoid unintended changes.
        """
        # --- normalize inputs ---
        try:
            retry_set = {int(k) for k in (retry_keys or [])}
            failed_set = {int(k) for k in (failed_keys or [])}
        except Exception:
            self.logger.error("[SCP][finalize_tx_failure] invalid key payloads")
            return

        if not retry_set and not failed_set:
            return

        # Failed takes precedence if overlap exists
        retry_only = sorted(retry_set - failed_set)
        failed_only = sorted(failed_set)

        # Sanitize error message: strip control chars, clamp to 240 (DB LEFT()
        # matches)
        try:
            err_msg = "".join(ch if ch >= " " else " " for ch in str(err_msg))[:240]
        except Exception:
            err_msg = "processing failed"[:240]

        # Guard worker_id
        if not isinstance(worker_id, str) or not worker_id.strip():
            self.logger.error("[SCP][finalize_tx_failure] invalid worker_id")
            return
        worker_id = worker_id.strip()

        # --- retry helpers ---
        def _is_retryable(e) -> bool:
            try:
                errno = getattr(e, "errno", None)
                if errno in (1205, 1213):
                    return True
                arg0 = getattr(e, "args", [None])[0]
                if isinstance(arg0, int) and arg0 in (1205, 1213):
                    return True
                s = str(e).lower()
                return "deadlock" in s or "lock wait timeout" in s
            except Exception:
                return False

        def _exec_with_retry(sql, params, tries=5, base=0.12):
            import random
            import time

            attempt = 0
            while True:
                attempt += 1
                try:
                    return self.executor.execute_non_query(sql, params)
                except Exception as e:
                    if _is_retryable(e) and attempt < tries:
                        delay = (base * (2 ** (attempt - 1))) * (1.0 + 0.25 * random.random())
                        self.logger.warning(
                            "[SCP][finalize_tx_failure] transient err (attempt %d/%d): %s; sleep %.3fs",
                            attempt,
                            tries,
                            e,
                            delay,
                        )
                        time.sleep(delay)
                        continue
                    # log and stop trying this batch; don't raise out of the
                    # function
                    self.logger.error(
                        "[SCP][finalize_tx_failure] batch failed: %s", e, exc_info=True
                    )
                    return 0

        BATCH = 1000
        _tx_states_pred = "ScpState IN ('work_tx_proc','need_tx_proc')"

        # --- 1) Retryable: back to need_tx_proc (keep NeedsTx=0; fetch already done) ---
        if retry_only:
            set_sql_retry = """
                ScpState     = 'need_tx_proc',
                ScpAttempts  = ScpAttempts + 1,
                ScpLastError = %s,
                ScpUpdatedAt = NOW(6),
                ScpClaimedBy = NULL,
                ScpClaimedAt = NULL
            """
            for i in range(0, len(retry_only), BATCH):
                chunk = retry_only[i : i + BATCH]
                ph = ",".join(["%s"] * len(chunk))
                sql_retry = f"""
                    UPDATE SideCarProcess
                       SET {set_sql_retry}
                     WHERE ScpKey IN ({ph})
                       AND {_tx_states_pred}
                       AND ScpClaimedBy = %s
                """
                _exec_with_retry(sql_retry, tuple([err_msg] + chunk + [worker_id]))

        # --- 2) Non-retryable: mark failed (stamp completed time) ---
        if failed_only:
            set_sql_fail = """
                ScpState       = 'failed',
                ScpAttempts    = ScpAttempts + 1,
                ScpLastError   = %s,
                ScpCompletedAt = COALESCE(ScpCompletedAt, NOW(6)),
                ScpUpdatedAt   = NOW(6),
                ScpClaimedBy   = NULL,
                ScpClaimedAt   = NULL
            """
            for i in range(0, len(failed_only), BATCH):
                chunk = failed_only[i : i + BATCH]
                ph = ",".join(["%s"] * len(chunk))
                sql_fail = f"""
                    UPDATE SideCarProcess
                       SET {set_sql_fail}
                     WHERE ScpKey IN ({ph})
                       AND {_tx_states_pred}
                       AND ScpClaimedBy = %s
                """
                _exec_with_retry(sql_fail, tuple([err_msg] + chunk + [worker_id]))

    def load_tx_rows_for_keys(self, scp_keys: list[int]) -> list[dict]:
        """
        Load SideCarProcess rows joined with Transactions needed to build wallet interactions.
        REQUIRED columns for interaction insert:
          - ScpKey, ScpGtlKey, ScpGtlAddressBin, ScpGtlTxHashBin, ScpGtlBlockNumber
          - Transactions.TxFrom, Transactions.TxTo, Transactions.TxInput, Transactions.TxStatus

        Hardening:
        - Validates/coerces keys; dedup + sort for deterministic scans.
        - Batches IN(...) to keep statements small and avoid placeholder limits.
        - Retries on deadlock/lock-wait with exponential backoff + jitter.
        - Tolerates tuple/dict row shapes (normalizes tuples to dicts).
        - Deterministic ordering by ScpKey; logs gaps (missing Transactions or keys not found).
        """

        # --- normalize input keys ---
        try:
            keys = sorted({int(k) for k in (scp_keys or [])})
        except Exception:
            self.logger.error("[SCP][load_tx_rows_for_keys] invalid scp_keys payload")
            return []
        if not keys:
            return []

        # --- retry helpers ---
        def _is_retryable(e) -> bool:
            try:
                errno = getattr(e, "errno", None)
                if errno in (1205, 1213):
                    return True
                arg0 = getattr(e, "args", [None])[0]
                if isinstance(arg0, int) and arg0 in (1205, 1213):
                    return True
                s = str(e).lower()
                return "deadlock" in s or "lock wait timeout" in s
            except Exception:
                return False

        def _exec_with_retry(sql, params, tries=5, base=0.12):
            import random
            import time

            attempt = 0
            while True:
                attempt += 1
                try:
                    return self.executor.execute_query(sql, params)
                except Exception as e:
                    if _is_retryable(e) and attempt < tries:
                        delay = (base * (2 ** (attempt - 1))) * (1.0 + 0.25 * random.random())
                        self.logger.warning(
                            "[SCP][load_tx_rows_for_keys] transient err (attempt %d/%d): %s; sleep %.3fs",
                            attempt,
                            tries,
                            e,
                            delay,
                        )
                        time.sleep(delay)
                        continue
                    self.logger.error(
                        "[SCP][load_tx_rows_for_keys] query failed: %s", e, exc_info=True
                    )
                    return None  # signal failure for this batch

        # Column order for tuple→dict normalization
        COLS = [
            "ScpKey",
            "ScpGtlKey",
            "ScpGtlAddressBin",
            "ScpGtlTxHashBin",
            "ScpGtlBlockNumber",
            "TxFrom",
            "TxTo",
            "TxInput",
            "TxStatus",
        ]

        sql_tmpl = """
            SELECT
                s.ScpKey,
                s.ScpGtlKey,
                s.ScpGtlAddressBin,
                s.ScpGtlTxHashBin,
                s.ScpGtlBlockNumber,
                t.TxFrom,
                t.TxTo,
                t.TxInput,
                t.TxStatus
            FROM SideCarProcess s
            JOIN Transactions t ON t.TxHashBin = s.ScpGtlTxHashBin
            WHERE s.ScpKey IN ({ph})
            ORDER BY s.ScpKey
        """

        out: list[dict] = []
        found_keys: set[int] = set()

        BATCH = 1000
        for i in range(0, len(keys), BATCH):
            chunk = keys[i : i + BATCH]
            ph = ",".join(["%s"] * len(chunk))
            sql = sql_tmpl.format(ph=ph)

            res = _exec_with_retry(sql, tuple(chunk))
            if res is None:
                # failed batch already logged; continue with the others
                continue

            rows = getattr(res, "rows", []) or []
            for r in rows:
                if isinstance(r, dict):
                    row = r
                else:
                    # tuple → dict normalization
                    try:
                        row = {COLS[idx]: r[idx] for idx in range(min(len(COLS), len(r)))}
                    except Exception:
                        # skip malformed row
                        continue

                try:
                    k = int(row.get("ScpKey"))
                    found_keys.add(k)
                except Exception:
                    pass

                out.append(row)

            # basic visibility on missing joins in this batch
            missing_in_batch = [k for k in chunk if k not in found_keys]
            if missing_in_batch:
                # Common reasons: no Transactions row yet or mismatched
                # TxHashBin
                self.logger.info(
                    "[SCP][load_tx_rows_for_keys] %d/%d keys missing join to Transactions (first few: %s)",
                    len(missing_in_batch),
                    len(chunk),
                    missing_in_batch[:5],
                )

        return out

    def get_needed_tx_hashes_for_blocks(self, block_numbers: list[int]) -> dict[int, set[str]]:
        """
        For each block in block_numbers, return the set of *lowercased* '0x' tx hashes
        that SideCarProcess expects (rows currently in work_fetch_tx for those blocks).

        Hardening:
        - Validates/coerces block numbers; dedup + sort for deterministic scans.
        - Batches IN(...) to avoid query overflow.
        - Retries on transient MySQL errors (deadlock / lock wait timeout) with exponential backoff + jitter.
        - Normalizes outputs (lowercase 0x-prefixed hashes, int block numbers).
        - Returns empty dict on any failure.
        """
        # --- input normalization ---
        try:
            bnums = sorted({int(b) for b in (block_numbers or [])})
        except Exception:
            self.logger.error("[SCP][needed_tx_hashes] invalid block_numbers payload")
            return {}
        if not bnums:
            return {}

        # --- retry helpers ---
        def _is_retryable(e) -> bool:
            try:
                errno = getattr(e, "errno", None)
                if errno in (1205, 1213):
                    return True
                arg0 = getattr(e, "args", [None])[0]
                if isinstance(arg0, int) and arg0 in (1205, 1213):
                    return True
                s = str(e).lower()
                return "deadlock" in s or "lock wait timeout" in s
            except Exception:
                return False

        def _exec_with_retry(sql, params, tries=5, base=0.12):
            import random
            import time

            attempt = 0
            while True:
                attempt += 1
                try:
                    return self.executor.execute_query(sql, params)
                except Exception as e:
                    if _is_retryable(e) and attempt < tries:
                        delay = (base * (2 ** (attempt - 1))) * (1.0 + 0.25 * random.random())
                        self.logger.warning(
                            "[SCP][needed_tx_hashes] transient err (attempt %d/%d): %s; sleep %.3fs",
                            attempt,
                            tries,
                            e,
                            delay,
                        )
                        time.sleep(delay)
                        continue
                    self.logger.error("[SCP][needed_tx_hashes] query failed: %s", e, exc_info=True)
                    return None  # fail current batch

        sql_tmpl = """
            SELECT ScpGtlBlockNumber AS bn,
                   LOWER(CONCAT('0x', HEX(ScpGtlTxHashBin))) AS h
              FROM SideCarProcess
             WHERE ScpState = 'work_fetch_tx'
               AND ScpGtlTxHashBin IS NOT NULL
               AND ScpGtlBlockNumber IN ({ph})
        """

        out: dict[int, set[str]] = {}
        BATCH = 500

        for i in range(0, len(bnums), BATCH):
            chunk = bnums[i : i + BATCH]
            ph = ",".join(["%s"] * len(chunk))
            sql = sql_tmpl.format(ph=ph)

            res = _exec_with_retry(sql, tuple(chunk))
            if res is None:
                # failed batch, continue with others
                continue

            rows = getattr(res, "rows", []) or []
            for r in rows:
                try:
                    bn = int(r["bn"]) if isinstance(r, dict) else int(r[0])
                    h = str(r["h"]) if isinstance(r, dict) else str(r[1])
                    if not h:
                        continue
                    # ensure lowercase 0x-prefixed form
                    h = h.lower()
                    if not h.startswith("0x"):
                        h = "0x" + h
                    out.setdefault(bn, set()).add(h)
                except Exception:
                    continue

        if not out:
            self.logger.debug(
                "[SCP][needed_tx_hashes] no matching tx hashes for %d blocks", len(bnums)
            )
        else:
            self.logger.debug(
                "[SCP][needed_tx_hashes] loaded tx hashes for %d blocks (%d total hashes)",
                len(out),
                sum(len(v) for v in out.values()),
            )
        return out

    # --- BEFORE (no canonical helpers present) ---
    # ... class FindWalletRunnerCrud: ...
    # (no helpers for canonicalizing keys)

    # --- AFTER ---
    # inside class FindWalletRunnerCrud
    def _canon_addr20(self, addr_hex: str | bytes | bytearray | memoryview) -> bytes:
        """
        Return exactly 20 bytes (lower-cased hex -> raw) or raise ValueError.
        """
        from dexswapx.utils.formatters import hex_to_20b

        if isinstance(addr_hex, (bytes, bytearray, memoryview)) and len(bytes(addr_hex)) == 20:
            return bytes(addr_hex)
        if isinstance(addr_hex, str):
            return hex_to_20b(addr_hex)
        raise ValueError("invalid address format")

    def _canon_tx32(self, tx_hex: str | bytes | bytearray | memoryview) -> bytes:
        """
        Return exactly 32 bytes (lower-cased hex -> raw) or raise ValueError.
        """
        from dexswapx.utils.formatters import hex_to_32b

        if isinstance(tx_hex, (bytes, bytearray, memoryview)) and len(bytes(tx_hex)) == 32:
            return bytes(tx_hex)
        if isinstance(tx_hex, str):
            return hex_to_32b(tx_hex)
        raise ValueError("invalid tx hash format")

    def upsert_transaction_meta(
        self,
        *,
        tx_hash,
        block_number: int | None,
        from_addr: str | bytes | None,
        to_addr: str | bytes | None,
        input_hex: str | bytes | None,
        tx_index: int | None = None,
        tx_status: int | None = None,
        ts_unix: int | None = None,  # kept for compatibility; not stored
    ) -> int:
        h = self._canon_tx32(tx_hash)
        f = self._canon_addr20(from_addr) if from_addr else None
        t = self._canon_addr20(to_addr) if to_addr else None

        inp: bytes | None = None
        if input_hex:
            if isinstance(input_hex, (bytes, bytearray)):
                inp = bytes(input_hex)
            else:
                s = (
                    input_hex[2:]
                    if isinstance(input_hex, str) and input_hex.startswith("0x")
                    else str(input_hex)
                )
                if len(s) % 2:
                    s = "0" + s
                inp = bytes.fromhex(s)

        sql = """
            INSERT INTO Transactions
                (TxHashBin, TxFrom, TxTo, TxInput, TxBlockNumber, TxIndex, TxStatus)
            VALUES
                (%s, %s, %s, %s, %s, %s, %s)
            ON DUPLICATE KEY UPDATE
                TxBlockNumber = COALESCE(VALUES(TxBlockNumber), TxBlockNumber),
                TxFrom        = COALESCE(VALUES(TxFrom),        TxFrom),
                TxTo          = COALESCE(VALUES(TxTo),          TxTo),
                TxInput       = COALESCE(VALUES(TxInput),       TxInput),
                TxIndex       = COALESCE(VALUES(TxIndex),       TxIndex),
                TxStatus      = COALESCE(VALUES(TxStatus),      TxStatus)
        """
        params = (
            h,
            f,
            t,
            inp,
            int(block_number) if block_number is not None else None,
            int(tx_index) if tx_index is not None else None,
            int(tx_status) if tx_status is not None else None,
        )
        return int(self.executor.execute_non_query(sql, params) or 0)

    # inside class FindWalletRunnerCrud
    def transition_state_idempotent(
        self,
        *,
        scp_keys: list[int],
        to_state: str,
        allowed_from: tuple[str, ...] | None = None,
        release_claim: bool = False,
        needs_tx: int | None = None,
        queue: int | None = None,
    ) -> int:
        """
        Move rows forward safely:
          - No-op if already at 'to_state'
          - Optionally constrain current state via allowed_from
          - Optionally release claim and/or set ScpNeedsTx and queue
        """
        if not scp_keys:
            return 0

        # Build SET parts
        set_parts = ["ScpState=%s", "ScpUpdatedAt=NOW()"]
        params = [to_state]

        if needs_tx is not None:
            set_parts.append("ScpNeedsTx=%s")
            params.append(1 if int(needs_tx) != 0 else 0)
        if queue is not None:
            q = int(queue)
            if q in (1, 2, 3):
                q *= 10
            set_parts.append("ScpQueue=%s")
            params.append(q)
        if release_claim:
            set_parts.extend(["ScpClaimedBy=NULL", "ScpClaimedAt=NULL"])

        # WHERE guards
        guards = ["ScpState <> %s"]
        params.append(to_state)

        if allowed_from:
            ph = ",".join(["%s"] * len(allowed_from))
            guards.append(f"ScpState IN ({ph})")
            params.extend(list(allowed_from))

        ph_keys = ",".join(["%s"] * len(scp_keys))
        sql = f"""
            UPDATE SideCarProcess
               SET {", ".join(set_parts)}
             WHERE {" AND ".join(guards)}
               AND ScpKey IN ({ph_keys})
        """
        params.extend(scp_keys)
        return int(self.executor.execute_non_query(sql, tuple(params)) or 0)

    # inside class FindWalletRunnerCrud
    def reap_stale_claims_for_state(
        self,
        *,
        work_state: str,
        retry_to_state: str,
        ttl_seconds: int,
        max_attempts: int,
        queue: int | None = None,
    ) -> int:
        """
        Requeue or fail rows stuck in a given work_* state whose lease (ScpClaimedAt) expired.
          - work_state:   e.g., 'work_fetch_tx', 'work_decode', 'work_tx_proc'
          - retry_to_state: the corresponding need_* state (e.g., 'need_fetch_tx')
          - ttl_seconds: lease age threshold
          - max_attempts: when ScpAttempts + 1 >= max_attempts -> 'failed' terminal
          - queue: optional lane to set on retry (e.g., 10/20)
        Idempotent: safe to run concurrently; only touches rows past TTL.
        """
        set_parts = [
            "ScpUpdatedAt = NOW()",
            "ScpAttempts = ScpAttempts + 1",
            "ScpClaimedBy = NULL",
            "ScpClaimedAt = NULL",
        ]
        args = []

        # state transition: either retry to need_* or mark failed
        set_parts.append("ScpState = CASE WHEN ScpAttempts + 1 >= %s THEN 'failed' ELSE %s END")
        args.extend([int(max_attempts), retry_to_state])

        if queue is not None:
            q = int(queue)
            if q in (1, 2, 3):
                q *= 10
            set_parts.append("ScpQueue = %s")
            args.append(q)

        sql = f"""
            UPDATE SideCarProcess
               SET {", ".join(set_parts)}
             WHERE ScpState = %s
               AND ScpClaimedAt IS NOT NULL
               AND ScpClaimedAt < NOW() - INTERVAL %s SECOND
        """
        args.extend([work_state, int(ttl_seconds)])
        return int(self.executor.execute_non_query(sql, tuple(args)) or 0)

    # inside class FindWalletRunnerCrud
    def release_stale_claims_nonwork(self, *, ttl_seconds: int) -> int:
        """
        Safety valve: clear claims that somehow exist on non-work states.
        This does NOT change state; only drops the stale claim lock.
        """
        sql = """
            UPDATE SideCarProcess
               SET ScpClaimedBy = NULL,
                   ScpClaimedAt = NULL,
                   ScpUpdatedAt  = NOW()
             WHERE ScpState NOT LIKE 'work_%%'
               AND ScpClaimedAt IS NOT NULL
               AND ScpClaimedAt < NOW() - INTERVAL %s SECOND
        """
        return int(self.executor.execute_non_query(sql, (int(ttl_seconds),)) or 0)

    def _to_txhash_hex(self, v) -> str | None:
        """
        Accepts bytes/bytearray/memoryview or str and returns a 0x-prefixed, 64-nybble hex string.
        Returns None if invalid.
        """
        try:
            if isinstance(v, (bytes, bytearray, memoryview)):
                h = bytes(v).hex()
            else:
                s = str(v).strip().lower()
                h = s[2:] if s.startswith("0x") else s
                # allow accidental upper hex too
                int(h, 16)  # validate hex
            if len(h) != 64:
                return None
            return "0x" + h
        except Exception:
            return None

    def _no_more_work(self) -> bool:
        """
        Return True when SideCarProcess has no 'need_*' or 'work_*' rows left.
        Uses a single aggregate query.
        """
        sql = """
            SELECT
              SUM(ScpState IN ('need_decode','need_fetch_tx','need_tx_proc','need_fetch_trace')) AS need_cnt,
              SUM(ScpState LIKE 'work_%%') AS work_cnt
            FROM SideCarProcess
        """
        res = self.e.execute_query(sql)
        row = res.rows[0] if res and getattr(res, "rows", None) else {"need_cnt": 0, "work_cnt": 0}
        try:
            need_cnt = int(row.get("need_cnt", 0))
            work_cnt = int(row.get("work_cnt", 0))
        except Exception:
            need_cnt, work_cnt = 0, 0
        return need_cnt == 0 and work_cnt == 0

    def call_init_or_update_blockorder(self) -> None:
        sql = "CALL sp_InitOrUpdateBlockOrder()"
        self.executor.execute_query(sql)

    def ensure_blockorder_for_block(self, block_number: int) -> None:
        sql = "INSERT IGNORE INTO BlockOrder (BoBlockNumber) VALUES (%s)"
        self.executor.execute_query(sql, (block_number,))

    def get_bokey_for_block(self, block_number: int) -> Optional[int]:
        sql = "SELECT BoKey FROM BlockOrder WHERE BoBlockNumber = %s"
        res = self.executor.execute_query(sql, (block_number,))
        if not res.rows:
            return None
        return int(res.rows[0]["BoKey"])

    # find_wallet_runner_crud.py · class FindWalletRunnerCrud ·
    # blockfetch_begin
    def blockfetch_begin(self, *, block_number: int, parity: int, provider: str) -> None:
        def _norm(p: str) -> str:
            p = (p or "").strip().lower()
            # Normalize any slug to the DB ENUM values
            if p in {"al", "ay", "alchemy"}:
                return "alchemy"  # DB expects 'alchemy'
            if p in {"nn", "nownodes"}:
                return "nownodes"  # DB expects 'nownodes'
            return "nownodes"

        prov = _norm(provider)

        sql = """
        INSERT INTO BlockFetch
          (BfNumber, BfParity, BfProvider, BfStatus, BfReady,
           BfTxExpected, BfTxInserted, BfCreatedAt, BfUpdatedAt)
        VALUES (%s, %s, %s, 'in_progress', 0, 0, 0, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)
        ON DUPLICATE KEY UPDATE
          BfParity    = VALUES(BfParity),
          BfProvider  = VALUES(BfProvider),
          BfStatus    = 'in_progress',
          BfReady     = 0,
          BfUpdatedAt = CURRENT_TIMESTAMP,
          BfErrCode   = NULL,
          BfErrMsg    = NULL
        """
        self.e.execute_non_query(sql, (block_number, parity, prov))

    def blockfetch_finish(
        self,
        *,
        block_number: int,
        ok: bool,
        err_code: str | None = None,
        err_msg: str | None = None,
    ) -> None:
        sql = """
          UPDATE BlockFetch
          SET BfStatus   = %s,
              BfErrCode  = %s,
              BfErrMsg   = %s,
              BfUpdatedAt = CURRENT_TIMESTAMP
          WHERE BfNumber = %s
        """
        self.executor.execute_non_query(
            sql, ("ready" if ok else "failed", err_code, err_msg, block_number)
        )

    def claim_sidecar_batch(self, *, worker_id: str, limit: int, lease_sec: int):
        """
        Atomically claim up to `limit` SideCarProcess rows for decode work.
        Moves rows into 'work_decode' and leases them to `worker_id` for `lease_sec`.
        Returns the claimed ScpKey list.
        """
        sql = f"""
            WITH cte AS (
                SELECT s.ScpKey
                FROM SideCarProcess AS s
                FORCE INDEX (idx_scp_state_block)
                WHERE s.ScpState = 'need_decode'
                  AND (s.ScpLeaseUntil IS NULL OR s.ScpLeaseUntil < NOW())
                ORDER BY s.ScpGtlBlockNumber, s.ScpKey
                LIMIT {limit}
                FOR UPDATE SKIP LOCKED
            )
            UPDATE SideCarProcess AS t
            JOIN cte ON cte.ScpKey = t.ScpKey
            SET
                t.ScpState      = 'work_decode',
                t.ScpLeasedTo   = %s,
                t.ScpLeaseUntil = DATE_ADD(NOW(), INTERVAL %s SECOND),
                t.ScpUpdatedAt  = NOW();

            SELECT cte.ScpKey FROM cte;
        """
        rows = self.db.fetch_all(sql, (worker_id, lease_sec))
        return [r["ScpKey"] for r in rows]

    def set_gate(self, name: str, val: int):
        sql = """
        INSERT INTO ProcessingGates (PgKeyID, PgKeyValue)
        VALUES (%s,%s)
        ON DUPLICATE KEY UPDATE PgKeyValue=VALUES(PgKeyValue)
        """
        self.db.execute_non_query(sql, ("abi_ready", "1"))

    def wait_for_gate(self, name: str, timeout_s: int = 300, poll_ms: int = 500) -> bool:
        import time

        t0 = time.time()
        while time.time() - t0 < timeout_s:
            r = self.executor.execute_query(
                "SELECT PgValue FROM ProcessingGates WHERE PgName=%s", (name,)
            ).rows
            if r and int(r[0]["PgValue"]) == 1:
                return True
            time.sleep(poll_ms / 1000.0)
        return False

    # --- Add inside FindWalletRunnerCrud ------------------------------------

    def _canon_hash32(self, h: str | bytes | None) -> str | None:
        """
        Canonicalize a 32-byte hex hash to plain hex without '0x', lowercased.
        Returns None if input is falsy.
        """
        if not h:
            return None
        if isinstance(h, (bytes, bytearray)):
            return h.hex()
        s = str(h).lower()
        return s[2:] if s.startswith("0x") else s

    # Add to FindWalletRunnerCrud

    def _canon_hex(self, s):
        if s is None:
            return None
        if isinstance(s, (bytes, bytearray)):
            return s.hex()
        t = str(s).lower()
        return t[2:] if t.startswith("0x") else t

    def _tx_row_from_rpc(self, tx: dict, *, block_number: int, ts_unix: int | None):
        """
        Map an RPC tx into a single row tuple for executemany().

        Returns tuple in this order:
          (TxHashHex, FromHex, ToHex, InputHex, BlockNumber, TxIndex, TxStatus, TxCreatedAt)
        TxStatus left NULL (or 1 if you already know it).
        """
        tx_hash = self._canon_hex(tx.get("hash"))
        frm = self._canon_hex(tx.get("from"))
        to = self._canon_hex(tx.get("to"))
        inp = self._canon_hex(tx.get("input"))
        idx = tx.get("transactionIndex")
        if isinstance(idx, str) and idx.startswith("0x"):
            idx = int(idx, 16)

        # Status is unknown until receipt; keep NULL (or set 1 if you treat
        # inclusion as success)
        status = None

        # CreatedAt — let DB default CURRENT_TIMESTAMP; pass None
        created = None

        return (
            tx_hash,
            frm,
            to,
            inp,
            int(block_number),
            int(idx) if idx is not None else None,
            status,
            created,
        )

    def list_blockorder(self, *, slots: int = 2, slot_id: int | None = None, limit: int = 100):
        base = [
            "SELECT BoKey, BoBlockNumber",
            "FROM BlockOrder",
            "WHERE ",
        ]
        params = []
        if slot_id is not None:
            base.append("MOD(BoKey, %s) = %s")
            params.extend([int(slots), int(slot_id)])

        base.append("ORDER BY BoKey ASC")
        base.append("LIMIT %s")
        params.append(int(limit))

        sql = "\n".join(base)

        # Use the executor API
        res = self.db.execute_query(sql, tuple(params))
        return res.rows if hasattr(res, "rows") else res

    def get_sidecar_inflight_count(self, lease_minutes: int = 10) -> int:
        """
        Count rows that are currently claimed (in-flight) within the lease window.
        """
        try:
            sql = (
                "SELECT COUNT(*) "
                "FROM SideCarProcess "
                "WHERE ScpClaimedBy IS NOT NULL "
                "  AND ScpClaimedAt >= DATE_SUB(NOW(), INTERVAL %s MINUTE)"
            )
            return int(self.e.fetch_value(sql, (lease_minutes,)) or 0)
        except Exception as e:
            self.log.error("count_inflight_rows failed: %s", e, exc_info=True)
            return 0

    def advance_need_fetch_tx_ready_global(self, limit_rows: int = 5000) -> int:
        """
        Global sweep: advance 'need_fetch_tx' rows whose block exists in Blocks AND
        whose specific TxHash exists in Transactions. Uses a key-subquery to legally
        apply LIMIT in MySQL. Idempotent.
        """
        sql = (
            "UPDATE SideCarProcess AS s "
            "JOIN ( "
            "   SELECT k.ScpKey "
            "   FROM ( "
            "       SELECT s2.ScpKey "
            "       FROM SideCarProcess AS s2 "
            "       JOIN Blocks AS b2 "
            "         ON b2.BlkNumber = s2.ScpGtlBlockNumber "
            "       JOIN Transactions AS t2 "
            "         ON t2.TxHashBin = UNHEX(SUBSTRING(s2.ScpGtlTxHash, 3)) "
            "       WHERE s2.ScpState = 'need_fetch_tx' "
            "       ORDER BY s2.ScpGtlBlockNumber, s2.ScpKey "
            "       LIMIT %s "
            "   ) AS k "
            ") AS pick ON pick.ScpKey = s.ScpKey "
            "SET s.ScpNeedsTx = 0, "
            "    s.ScpState   = 'need_tx_proc', "
            "    s.ScpUpdatedAt = NOW()"
        )
        try:
            res = self.e.execute_many(sql, [(int(limit_rows),)], commit=True)
            affected = self._normalize_affected(res)
            self.log.info(
                "[SCP][auto_advance][global] advanced_rows=%s limit=%s", affected, limit_rows
            )
            return affected
        except Exception as e:
            self.log.error("[SCP][auto_advance][global] failed: %s", e, exc_info=True)
            return 0

    def advance_need_fetch_tx_ready_for_block(self, block_number: int) -> int:
        """
        Block-scoped: advance rows for this block ONLY when its TxHash exists.
        Uses a key-subquery (no LIMIT needed). Idempotent.
        """
        sql = (
            "UPDATE SideCarProcess AS s "
            "JOIN ( "
            "   SELECT s2.ScpKey "
            "   FROM SideCarProcess AS s2 "
            "   JOIN Blocks AS b2 "
            "     ON b2.BlkNumber = s2.ScpGtlBlockNumber "
            "   JOIN Transactions AS t2 "
            "     ON t2.TxHashBin = UNHEX(SUBSTRING(s2.ScpGtlTxHash, 3)) "
            "   WHERE s2.ScpState = 'need_fetch_tx' "
            "     AND s2.ScpGtlBlockNumber = %s "
            ") AS pick ON pick.ScpKey = s.ScpKey "
            "SET s.ScpNeedsTx = 0, "
            "    s.ScpState   = 'need_tx_proc', "
            "    s.ScpUpdatedAt = NOW()"
        )
        try:
            res = self.e.execute_many(sql, [(int(block_number),)], commit=True)
            affected = self._normalize_affected(res)
            self.log.info(
                "[SCP][auto_advance][block] bn=%s advanced_rows=%s", block_number, affected
            )
            return affected
        except Exception as e:
            self.log.error(
                "[SCP][auto_advance][block] bn=%s failed: %s", block_number, e, exc_info=True
            )
            return 0

    def _normalize_affected(self, res) -> int:
        """
        Convert various executor return types to an int affected-row count.
        Supports BatchResult, DB-API cursor-like (rowcount), or plain int.
        """
        try:
            if hasattr(res, "successful_rows") and res.successful_rows is not None:
                return int(res.successful_rows)
            if hasattr(res, "rowcount") and res.rowcount is not None:
                return int(res.rowcount)
            if isinstance(res, int):
                return int(res)
        except Exception:
            pass
        return 0

    # find_wallet_runner_crud.py · class FindWalletRunnerCrud ·
    # ensure_blockfetch_from_blockorder
    def ensure_blockfetch_from_blockorder(self, limit_rows: int = 5000) -> int:
        sql = """
          INSERT INTO BlockFetch (
            BfNumber, BfParity, BfProvider, BfStatus, BfReady,
            BfTxExpected, BfTxInserted, BfCreatedAt, BfUpdatedAt
          )
          SELECT
            bo.BoBlockNumber,
            MOD(bo.BoKey, 2),
            CASE MOD(bo.BoKey, 2)
              WHEN 0 THEN 'nownodes' ELSE 'alchemy'
            END,
            'pending',
            0,
            0,
            0,
            CURRENT_TIMESTAMP,
            CURRENT_TIMESTAMP
          FROM BlockOrder bo
          LEFT JOIN BlockFetch bf ON bf.BfNumber = bo.BoBlockNumber
          WHERE bf.BfNumber IS NULL
          ORDER BY bo.BoKey
          LIMIT %s
        """
        return self.e.execute_non_query(sql, (limit_rows,))

    def is_prefetch_fully_complete(self) -> bool:
        """
        Return True if 100% of blocks in BlockOrder have fully populated BlockFetch rows:
          - BfReady = 1
          - BfTxExpected = BfTxInserted

        i.e., all blocks + txs are in the DB.
        """
        sql = """
            SELECT
                COUNT(*) AS remaining
            FROM BlockOrder bo
            LEFT JOIN BlockFetch bf
              ON bf.BfNumber = bo.BoBlockNumber
            WHERE
                  bf.BfReady <> 1
               OR bf.BfReady IS NULL
               OR bf.BfTxExpected IS NULL
               OR bf.BfTxInserted IS NULL
               OR bf.BfTxExpected <> bf.BfTxInserted
        """
        res = self.executor.execute_query(sql)
        row = res.rows[0] if res and getattr(res, "rows", None) else {"remaining": 0}
        remaining = int(row.get("remaining", 0) or 0)
        return remaining == 0

    def upsert_blocks_and_txs_from_json_batch(
        self,
        *,
        worker_id: str,
        provider: str,
        blocks_json: str,
    ) -> tuple[int, int]:
        """
        Call sp_UpsertBlocksAndTx_FromJsonBatch for a batch of full blocks.

        Args:
            worker_id:  'nn1'..'nn20' or 'ay1'..'ay20' (SP uses this to isolate temp state).
            provider:   'nownodes' or 'alchemy' (matches BlkProvider / BfProvider ENUM).
            blocks_json: JSON string like:
                [
                  {"jsonrpc": "2.0", "id": 1, "result": { ...block 1... }},
                  {"jsonrpc": "2.0", "id": 2, "result": { ...block 2... }},
                  ...
                ]

        Returns:
            (blocks_processed, txs_processed) as integers.

        Raises:
            Any DB/driver exception is propagated to caller.
        """
        # Use the executor's transaction helper so that connection, commit,
        # rollback, and session timeouts are all handled consistently.
        with self._tx() as conn:
            with conn.cursor() as cur:
                # Initialize OUT params explicitly (optional but defensive)
                cur.execute("SET @bp := 0, @tp := 0")

                # Call the stored procedure with IN + OUT params
                cur.execute(
                    """
                    CALL sp_UpsertBlocksAndTx_FromJsonBatch(
                        %s,    -- p_worker_id
                        %s,    -- p_provider
                        %s,    -- p_blocks_json
                        @bp,   -- p_blocks_processed (OUT)
                        @tp    -- p_txs_processed    (OUT)
                    )
                    """,
                    (worker_id, provider, blocks_json),
                )

                # Consume any result sets the SP might produce (usually none)
                while cur.nextset():
                    pass

                # Read OUT params
                cur.execute("SELECT @bp AS blocks_processed, @tp AS txs_processed")
                row = cur.fetchone()

            bp = int(row["blocks_processed"] if isinstance(row, dict) else row[0])
            tp = int(row["txs_processed"] if isinstance(row, dict) else row[1])
            return bp, tp
