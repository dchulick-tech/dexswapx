"""
Helpers

Extracted from getlog_abi_processor.py for better code organization.
Part of the GetLog ABI Runner refactoring.
"""

import asyncio
import logging
from datetime import datetime
from typing import Any, Dict, List, Optional

logger = logging.getLogger(__name__)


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


def _persist_tx_logs(self, session_id: str, logs: list) -> int:
    """Persist logs using CRUD layer."""
    if not logs:
        print("[DEBUG] No logs to persist")
        return 0

    # print(f"[DEBUG] Persisting {len(logs)} logs via CRUD")
    return self.crud.bulk_insert_get_tx_logs(session_id, logs)


def _advance_wps_progress(
    self, *, wps_key: int, new_last_block: int, logs_count: int, api_calls: int, expected_end: int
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
        self.logger.error(f"Progress update failed for WpsKey={wps_key}: {e}")


def _safe_mark_completed(self, wps_key: int) -> None:
    """Mark WPS row completed without raising."""
    try:
        if hasattr(self.crud, "update_wps_completed"):
            self.crud.update_wps_completed(wps_key)
    except Exception as e:
        self.logger.error(f"Mark completed failed for WpsKey={wps_key}: {e}")


def _record_wps_error(self, wps_key: int, err: Exception) -> None:
    """Optional: record last error on WPS, if your CRUD exposes such a method."""
    msg = str(err)[:1000]
    try:
        if hasattr(self.crud, "update_wps_error"):
            self.crud.update_wps_error(wps_key, msg)
    except Exception:
        # Don’t re-raise from telemetry
        pass


def _track_enhanced_performance(self, cycle_time: float, success_count: int):
    """Track enhanced performance metrics with adaptive optimization."""
    try:
        # Update cycle statistics
        if success_count > 0:
            self._cycle_stats["successes"] += 1
        else:
            self._cycle_stats["failures"] += 1

        # Adaptive block sizing based on performance
        success_rate = self._cycle_stats["successes"] / max(
            1, self._cycle_stats["successes"] + self._cycle_stats["failures"]
        )

        if success_rate < self.failure_threshold and self._current_block_step > self.min_block_step:
            # Too many failures, reduce block step
            old_step = self._current_block_step
            self._current_block_step = max(
                int(self._current_block_step * self.step_down_factor), self.min_block_step
            )
            logger.info(
                f"📉 Reduced block step: {old_step} -> {self._current_block_step} (success rate: {success_rate:.2%})"
            )

        elif (
            success_rate > self.success_threshold and self._current_block_step < self.max_block_step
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


def _now_monotonic(self) -> float:
    import time

    return time.monotonic()


# ALSO ADD this method to provide better error handling:
