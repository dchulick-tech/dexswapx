"""
Window Processor

Extracted from getlog_abi_processor.py for better code organization.
Part of the GetLog ABI Runner refactoring.
"""

import asyncio
import logging
from datetime import datetime
from typing import Any, Dict, List, Optional

logger = logging.getLogger(__name__)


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
            self.crud.complete_worker_slot_assignment(worker_id, slot_id, wps_key)
            self.crud.update_wps_completed(wps_key)
            self.logger.info(
                f"✅ [{worker_id}-{slot_id}] {address[:10]} already completed at {end_block:,}"
            )
            return True

        row = 0
        # THIS IS THE CRITICAL LOOP THAT CONTINUES UNTIL WpsEndBlock IS REACHED
        while last_processed < end_block and not self._shutdown_requested:
            start_block = max(last_processed + 1, start_floor)
            window_end = min(start_block + self._current_block_step - 1, end_block)

            self.logger.info(f"🧵 [{worker_id}-{slot_id}] window {start_block:,}-{window_end:,} …")

            result = await self._process_address_window_optimized(
                wps_key, address, start_block, window_end
            )

            rows = (
                int((result or {}).get("row_count", 0))
                if isinstance(result, dict)
                else (
                    int(result[1]) if isinstance(result, (list, tuple)) and len(result) > 1 else 0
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
            self.crud.complete_worker_slot_assignment(worker_id, slot_id, wps_key)
            self.crud.update_wps_completed(wps_key)
            self.logger.info(
                f"✅ [{worker_id}-{slot_id}] {address[:10]}… completed at loop tail {end_block:,}"
            )
            return True

        # On pause: release slot lease and demote status so it’s eligible next
        # cycle
        try:
            if hasattr(self.crud, "release_worker_slot_assignment"):
                self.crud.release_worker_slot_assignment(worker_id, slot_id, wps_key)
            if hasattr(self.crud, "reset_wps_to_pending_if_incomplete"):
                # optional helper; otherwise do an UPDATE with:
                #   WpsStatus='pending', WpsAssignedWorkerId=NULL, WpsAssignedSlot=NULL, WpsAssignedAt=NULL, WpsSlotHeartbeat=NULL
                #   WHERE WpsKey=? AND WpsLastProcessedBlock < WpsEndBlock
                self.crud.reset_wps_to_pending_if_incomplete(wps_key)
        except Exception as release_err:
            self.logger.warning(f"Release on pause failed for WPS={wps_key}: {release_err}")

        self.logger.info(
            f"⏸️ [{worker_id}-{slot_id}] {address[:10]}… paused at {last_processed:,} (end {end_block:,}); released for next cycle"
        )
        return False

    except Exception as e:
        self.logger.error(
            f"❌ [{worker_id}-{slot_id}] Address processing failed for {assignment.get('WpsAddress','unknown')}: {e}"
        )
        return False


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
        max_win = int(self.config.get("nn_max_blocks_request", max_win_default) or max_win_default)
        min_win = int(self.config.get("nn_min_blocks_request", min_win_default) or min_win_default)
        # start at max within bounds
        step = max(min_win, min(max_win, max_win))

        # --- Backoff config ---
        base_backoff_s = float(self.config.get("nn_backoff_base", 0.5))  # 1s
        backoff_cap_s = float(self.config.get("nn_backoff_cap_s", 30.0))  # cap @ 30s
        jitter_s = float(self.config.get("nn_backoff_jitter", 0.5))  # ± up to 0.5s
        max_attempts = int(
            self.config.get("nn_max_retries", 6)
        )  # 6 attempts => up to ~32s (capped)
        attempts = 0

        # First block to fetch (inclusive)
        next_block = max(last_processed + 1, start_hint, 1)
        # print(f"________  wps_key {wps_key} address {address} start_hint {start_hint} end_block {end_block} last_processed {last_processed}  next_block {next_block}")

        # Already complete?
        if last_processed >= end_block:
            self.crud.complete_worker_slot_assignment(worker_id, slot_id, wps_key)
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

            # Try the window with backoff & adaptive step on repeated failures
            while True:

                self.logger.info(
                    f"🧵 [{worker_id}-{slot_id}] window {next_block:,}-{window_end:,} address {address} attempts {attempts}…"
                )
                try:
                    # ENHANCED: Apply fast-forward optimization to skip empty
                    # regions
                    if attempts == 0:  # Only on first attempt, not retries
                        try:
                            fast_forward_block = await self._apply_fast_forward_optimization(
                                address=address, start_block=next_block, end_block=window_end
                            )
                            if fast_forward_block > next_block:
                                self.logger.info(
                                    f"⚡ Fast-forward: {address} skipped {next_block:,} → {fast_forward_block:,} "
                                    f"(saved {fast_forward_block - next_block:,} blocks)"
                                )
                                next_block = fast_forward_block
                                window_end = min(next_block + step - 1, end_block)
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
                    # success: reset attempts, record progress, move to next
                    # window
                    attempts = 0
                    try:
                        self.logger.info(
                            f"UPDATE key {wps_key} window {next_block:,}-{window_end:,} "
                        )

                        self.crud.update_wps_progress(
                            wps_key=wps_key,
                            last_processed_block=window_end,
                            blocks_processed=(window_end - (last_processed or (next_block - 1))),
                            logs_count=0,  # window helper should be incrementing internal counters already
                        )
                    except Exception as e:
                        logger.debug(f"WPS progress update failed for {wps_key}@{window_end}: {e}")

                    last_processed = window_end
                    break  # exit inner retry loop -> advance to next window

                attempts += 1
                if attempts <= max_attempts:
                    # exponential backoff with jitter
                    delay = min(base_backoff_s * (2 ** (attempts - 1)), backoff_cap_s)
                    delay += random.uniform(0.0, jitter_s)
                    await asyncio.sleep(delay)
                    continue  # retry same window

                # Too many failures: adapt step (halve), reset attempts, and
                # try again
                if step > min_win:
                    new_step = max(min_win, step // 2)
                    if new_step < step:
                        logger.info(
                            f"Halving window for WPS {wps_key}: {step} -> {new_step} "
                            f"(retrying {next_block}-{min(next_block + new_step - 1, end_block)})"
                        )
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
                # here we conservatively advance so the runner doesn't stall
                # forever.
                logger.error(
                    f"Giving up on window for WPS {wps_key} {next_block}-{window_end} "
                    f"after {attempts} attempts @ step={step}. Advancing."
                )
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
                    logger.debug(f"complete_wps_processing({wps_key}) raised but continuing: {e}")
                break

            # Next window
            next_block = last_processed + 1

        return True

    except Exception as e:
        logger.error(
            f"Address processing failed for worker={worker_id} slot={slot_id}: {e}", exc_info=True
        )
        return False


# =============================================================================
# 5. ENHANCED: Session Monitoring with New Fields
# =============================================================================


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
            logger.warning(f"⚠️ Failed to fetch logs for {address} blocks {start_block}-{end_block}")
            return False

        if not raw_logs:
            # No logs in this window - success but no data
            return True

        # Stream process logs with minimal memory footprint
        log_count = await self._stream_process_logs(raw_logs, wps_key)

        # Update performance metrics
        self._cycle_stats["blocks_processed"] += end_block - start_block + 1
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


async def _stream_process_logs(self, raw_logs: List[Dict[str, Any]], wps_key: int) -> int:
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
                log_tuples, chunk_size=self.insert_chunk_size, max_bytes=self.insert_max_bytes
            )
            return inserted_count

        return 0

    except Exception as e:
        logger.error(f"❌ Stream processing failed: {e}")
        return 0


# =========================================================================
# FAST-FORWARD OPTIMIZATION
# =========================================================================
