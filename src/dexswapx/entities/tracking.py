#!/usr/bin/env python3
"""
Performance tracking utilities for DexSwapX.
Contains PerformanceTracker and related utilities.
"""

from datetime import datetime, timedelta, timezone
from decimal import Decimal
from typing import List, Optional

from dexswapx.entities.base import BaseEntity
from dexswapx.entities.monitoring import PerformanceMetric


class PerformanceTracker:
    """Track and analyze performance metrics over time."""

    def __init__(self):
        self._metrics: List[PerformanceMetric] = []

    def add_metric(self, metric: PerformanceMetric):
        """Add a performance metric."""
        self._metrics.append(metric)

    def get_average_execution_time(self, operation: str, hours_back: int = 24) -> Optional[Decimal]:
        """Get average execution time for an operation."""
        cutoff = datetime.now(timezone.utc) - timedelta(hours=hours_back)

        relevant_metrics = [
            m
            for m in self._metrics
            if m.PmOperation == operation and m.PmTimestamp and m.PmTimestamp > cutoff
        ]

        if not relevant_metrics:
            return None

        total_time = sum(m.PmExecutionTimeMs for m in relevant_metrics)
        return Decimal(str(total_time / len(relevant_metrics)))

    def get_success_rate(self, operation: str, hours_back: int = 24) -> Decimal:
        """Get success rate for an operation."""
        cutoff = datetime.now(timezone.utc) - timedelta(hours=hours_back)

        relevant_metrics = [
            m
            for m in self._metrics
            if m.PmOperation == operation and m.PmTimestamp and m.PmTimestamp > cutoff
        ]

        if not relevant_metrics:
            return Decimal("0")

        total_success_rate = sum(m.PmSuccessRate for m in relevant_metrics)
        return total_success_rate / len(relevant_metrics)

    def get_slow_operations(
        self, threshold_ms: int = 5000, hours_back: int = 24
    ) -> List[PerformanceMetric]:
        """Get operations that are running slowly."""
        cutoff = datetime.now(timezone.utc) - timedelta(hours=hours_back)

        return [
            m
            for m in self._metrics
            if (m.PmTimestamp and m.PmTimestamp > cutoff and m.PmExecutionTimeMs > threshold_ms)
        ]


# Export tracking classes
__all__ = ["PerformanceTracker"]
