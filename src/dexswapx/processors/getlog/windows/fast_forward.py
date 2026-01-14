"""
Fast Forward

Extracted from getlog_abi_processor.py for better code organization.
Part of the GetLog ABI Runner refactoring.
"""

import asyncio
import logging
from datetime import datetime
from typing import Any, Dict, List, Optional

logger = logging.getLogger(__name__)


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
