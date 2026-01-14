# dexswapx/core/services/metrics_service.py

from __future__ import annotations

from datetime import date, datetime, timezone
from typing import Any, Dict, Optional

from dexswapx.core.manager import get_database_manager


class MetricsService:
    """
    Persists aggregated processing stats into ProcessingStatistics (daily/hourly rows).
    Runners should call this service instead of touching DatabaseManager directly.
    """

    def __init__(self):
        self.db = get_database_manager()

    def record_dayhour_stats(
        self,
        *,
        when: Optional[datetime] = None,
        totals: Optional[Dict[str, Any]] = None,
        overrides: Optional[Dict[str, Any]] = None,
    ) -> int:
        """
        Write/Upsert a (date, hour) row in ProcessingStatistics.

        - `totals` is typically metrics.summary() from your collector.
        - `overrides` can force fields (e.g., memory/cpu) if needed.
        """
        totals = totals or {}
        overrides = overrides or {}
        ts = when or datetime.now(timezone.utc)

        return self.db.upsert_processing_statistics_dayhour(
            date=ts.date(),
            hour=ts.hour,
            wallets_processed=int(
                overrides.get("wallets_processed", totals.get("wallets_processed", 0))
            ),
            logs_processed=int(overrides.get("logs_processed", totals.get("logs_processed", 0))),
            transactions_processed=int(
                overrides.get("transactions_processed", totals.get("transactions_processed", 0))
            ),
            blocks_processed=int(
                overrides.get("blocks_processed", totals.get("blocks_processed", 0))
            ),
            processing_time_sec=float(
                overrides.get("processing_time_sec", totals.get("processing_time_sec", 0.0))
            ),
            api_calls=int(overrides.get("api_calls", totals.get("api_calls", 0))),
            errors=int(overrides.get("total_errors", totals.get("total_errors", 0))),
            avg_processing_rate=float(
                overrides.get("avg_processing_rate", totals.get("avg_processing_rate", 0.0))
            ),
            max_processing_rate=float(
                overrides.get("max_processing_rate", totals.get("max_processing_rate", 0.0))
            ),
            api_calls_per_second=float(
                overrides.get("api_calls_per_second", totals.get("api_calls_per_second", 0.0))
            ),
            logs_per_second=float(
                overrides.get("logs_per_second", totals.get("logs_per_second", 0.0))
            ),
            unique_addresses=int(
                overrides.get("unique_addresses", totals.get("unique_addresses", 0))
            ),
            memory_usage_mb=overrides.get("memory_peak_mb", totals.get("memory_peak_mb")),
            cpu_usage_percent=overrides.get("cpu_avg_pct", totals.get("cpu_avg_pct")),
        )
