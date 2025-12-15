#!/usr/bin/env python3
"""
================================================================================
DexSwapX Performance Metrics Module - FIXED VERSION
================================================================================
Comprehensive performance monitoring and metrics collection system for DexSwapX.
All database operations delegated to GlobalCrud for proper separation of concerns.

This module provides:
- Real-time performance monitoring
- System health tracking
- Resource usage monitoring
- Performance analytics and reporting
- Custom metrics collection

Compatible with DexSwapx.sql schema v4.0.0

Author: DexSwapX Team
Version: 4.0.0
License: MIT
================================================================================
"""

import asyncio
import logging
import psutil
import threading
import time
import traceback
from datetime import datetime, timezone, timedelta
from decimal import Decimal
from dataclasses import dataclass, field, asdict
from typing import Any, Dict, List, Optional, Union, Callable
from contextlib import contextmanager
from collections import defaultdict, deque
import json
import uuid
import gc

# FIXED: Use proper database factory and config manager
from dexswapx.database.factory import get_global_crud
from dexswapx.database.config import get_config_manager

# ================================================================================
# DATA STRUCTURES AND MODELS
# ================================================================================

@dataclass
class PerformanceMetric:
    """Individual performance metric matching DDL schema."""
    
    PmKey: Optional[int] = None
    PmOperation: str = ""
    PmExecutionTimeMs: int = 0
    PmMemoryUsageMb: Optional[Decimal] = None
    PmCpuUsagePercent: Optional[Decimal] = None
    PmRowsProcessed: Optional[int] = None
    PmCacheHitRate: Optional[Decimal] = None
    PmDatabaseConnections: Optional[int] = None
    PmApiRequestsCount: Optional[int] = None
    PmErrorCount: int = 0
    PmSuccessRate: Decimal = Decimal("100.00")
    PmAdditionalData: Optional[Dict[str, Any]] = None
    PmTimestamp: Optional[datetime] = field(default_factory=lambda: datetime.now(timezone.utc))

    def is_slow_operation(self, threshold_ms: int = 5000) -> bool:
        """Check if operation execution time exceeds threshold."""
        return self.PmExecutionTimeMs > threshold_ms

    def has_errors(self) -> bool:
        """Check if operation had errors."""
        return self.PmErrorCount > 0

    def get_efficiency_score(self) -> Decimal:
        """Calculate efficiency score (0-100, higher is better)."""
        if self.PmExecutionTimeMs == 0:
            return Decimal("100")

        # Base score from success rate
        score = self.PmSuccessRate

        # Adjust based on execution time (penalize slow operations)
        if self.PmExecutionTimeMs > 10000:  # > 10 seconds
            score *= Decimal("0.5")
        elif self.PmExecutionTimeMs > 5000:  # > 5 seconds
            score *= Decimal("0.7")
        elif self.PmExecutionTimeMs > 1000:  # > 1 second
            score *= Decimal("0.9")

        # Adjust based on cache hit rate
        if self.PmCacheHitRate and self.PmCacheHitRate < 50:
            score *= Decimal("0.8")

        return min(score, Decimal("100"))


@dataclass
class SystemHealthMetrics:
    """System health metrics for comprehensive monitoring."""
    
    active_tokens: int = 0
    active_pools: int = 0
    tokens_synced_recently: int = 0
    tokens_sync_failed: int = 0
    unresolved_errors: int = 0
    errors_last_hour: int = 0
    avg_execution_time_ms: Optional[float] = None
    avg_cache_hit_rate: Optional[float] = None
    lcw_sync_success_rate: Optional[float] = None
    system_uptime_hours: float = 0.0
    memory_usage_mb: float = 0.0
    cpu_usage_percent: float = 0.0
    disk_usage_percent: float = 0.0
    network_io_mb: float = 0.0
    health_check_timestamp: datetime = field(default_factory=lambda: datetime.now(timezone.utc))


@dataclass
class ProcessingStats:
    """Processing statistics for batch operations (merged from pool_metrics.py)."""
    
    # Core processing metrics
    tokens_processed: int = 0
    pairs_found: int = 0
    pairs_filtered: int = 0
    tokens_created: int = 0
    tokens_updated: int = 0
    tokens_skipped: int = 0
    
    # Pool processing (from PoolMetrics)
    pools_processed: int = 0
    pools_created: int = 0
    pools_updated: int = 0
    pools_skipped: int = 0
    pools_after_filter: int = 0
    pools_already_processed: int = 0
    pools_before_filter: int = 0
    unique_tokens_in_pools: int = 0
    
    # Pool Links and Images metrics (from PoolMetrics)
    pool_links_created: int = 0
    pool_links_updated: int = 0
    pool_images_created: int = 0
    pool_images_updated: int = 0
    
    # API metrics (enhanced from PoolMetrics)
    api_calls_dexscreener: int = 0
    api_failures_dexscreener: int = 0
    api_calls_dexscreener_pools: int = 0
    api_calls_livecoinwatch: int = 0
    api_failures_livecoinwatch: int = 0
    lcw_updates_success: int = 0
    lcw_tokens_disabled: int = 0
    
    # TokenService metrics (from PoolMetrics)
    lcw_updates: int = 0
    images_processed: int = 0
    social_links_processed: int = 0
    price_history_records: int = 0
    
    # Legacy processing metrics
    errors: int = 0
    warnings: int = 0
    duration_seconds: float = 0.0
    avg_processing_time_per_token: float = 0.0
    peak_memory_usage_mb: float = 0.0
    api_requests_made: int = 0
    database_queries_executed: int = 0
    cache_hits: int = 0
    cache_misses: int = 0
    parallel_workers_used: int = 0
    start_time: Optional[datetime] = None
    end_time: Optional[datetime] = None
    
    # Performance metrics (from PoolMetrics)
    total_errors: int = 0
    total_warnings: int = 0
    total_db_operations: int = 0
    avg_time_per_token: float = 0.0
    
    # Duplicate prevention metrics (from PoolMetrics)
    duplicate_pool_updates_prevented: int = 0

    def start_timing(self):
        """Start timing the operation."""
        self.start_time = datetime.now()
    
    def end_timing(self):
        """End timing and calculate duration."""
        self.end_time = datetime.now()
        if self.start_time:
            self.duration_seconds = (self.end_time - self.start_time).total_seconds()
            if self.tokens_processed > 0:
                self.avg_processing_time_per_token = self.duration_seconds / self.tokens_processed
    
    # Pool-specific property methods (from PoolMetrics)
    @property
    def overall_success_rate(self) -> float:
        """Calculate overall success rate."""
        total_operations = self.pools_processed + self.total_errors
        if total_operations == 0:
            return 100.0
        return ((total_operations - self.total_errors) / total_operations) * 100.0
        
    @property
    def dexscreener_success_rate(self) -> float:
        """Calculate DexScreener API success rate."""
        total_calls = self.api_calls_dexscreener
        if total_calls == 0:
            return 100.0
        failures = self.api_failures_dexscreener
        return ((total_calls - failures) / total_calls) * 100.0
        
    @property
    def lcw_success_rate(self) -> float:
        """Calculate LiveCoinWatch API success rate."""
        total_calls = self.api_calls_livecoinwatch
        if total_calls == 0:
            return 100.0
        failures = self.api_failures_livecoinwatch
        return ((total_calls - failures) / total_calls) * 100.0
        
    @property
    def cache_hit_rate(self) -> float:
        """Calculate cache hit rate."""
        total_cache_operations = self.cache_hits + self.cache_misses
        if total_cache_operations == 0:
            return 0.0
        return (self.cache_hits / total_cache_operations) * 100.0
        
    @property
    def deduplication_efficiency(self) -> float:
        """Calculate deduplication efficiency."""
        total_potential_duplicates = self.duplicate_pool_updates_prevented + self.pools_processed
        if total_potential_duplicates == 0:
            return 0.0
        return (self.duplicate_pool_updates_prevented / total_potential_duplicates) * 100.0
    
    def to_dict(self) -> Dict[str, Any]:
        """Convert metrics to dictionary for reporting."""
        return {
            # Core processing
            'tokens_processed': self.tokens_processed,
            'pairs_found': self.pairs_found,
            'pairs_filtered': self.pairs_filtered,
            'tokens_created': self.tokens_created,
            'tokens_updated': self.tokens_updated,
            'tokens_skipped': self.tokens_skipped,
            
            # Pool processing
            'pools_processed': self.pools_processed,
            'pools_created': self.pools_created,
            'pools_updated': self.pools_updated,
            'pools_skipped': self.pools_skipped,
            'pools_before_filter': self.pools_before_filter,
            'pools_after_filter': self.pools_after_filter,
            'unique_tokens_in_pools': self.unique_tokens_in_pools,
            
            # Pool assets
            'pool_links_created': self.pool_links_created,
            'pool_links_updated': self.pool_links_updated,
            'pool_images_created': self.pool_images_created,
            'pool_images_updated': self.pool_images_updated,
            
            # API performance
            'api_calls_dexscreener': self.api_calls_dexscreener,
            'api_failures_dexscreener': self.api_failures_dexscreener,
            'dexscreener_success_rate': self.dexscreener_success_rate,
            'api_calls_livecoinwatch': self.api_calls_livecoinwatch,
            'api_failures_livecoinwatch': self.api_failures_livecoinwatch,
            'lcw_success_rate': self.lcw_success_rate,
            'lcw_updates': self.lcw_updates,
            'lcw_updates_success': self.lcw_updates_success,
            'lcw_tokens_disabled': self.lcw_tokens_disabled,
            
            # Performance metrics
            'duration_seconds': self.duration_seconds,
            'avg_processing_time_per_token': self.avg_processing_time_per_token,
            'peak_memory_usage_mb': self.peak_memory_usage_mb,
            'api_requests_made': self.api_requests_made,
            'database_queries_executed': self.database_queries_executed,
            'cache_hit_rate': self.cache_hit_rate,
            'parallel_workers_used': self.parallel_workers_used,
            
            # Quality metrics
            'overall_success_rate': self.overall_success_rate,
            'deduplication_efficiency': self.deduplication_efficiency,
            'total_errors': self.total_errors,
            'total_warnings': self.total_warnings
        }

        
# ================================================================================
# Performance Metrics Manager CLASS - FIXED
# ================================================================================
class PerformanceMetricsManager:
    """Performance metrics manager using GlobalCrud for all database operations."""

    def __init__(self, runner_name: str = "performance_manager", logger=None):
        """Initialize with proper database integration."""
        self.runner_name = runner_name
        self.global_crud = get_global_crud(runner_name=runner_name)
        self.config_manager = get_config_manager()
        self.logger = logger or logging.getLogger(__name__)
        self.metrics_buffer = []
        self.enabled = True

        # Check if performance tables exist using GlobalCrud
        self._check_performance_tables()

        self.logger.info(f"Performance metrics manager initialized for runner: {self.runner_name}")

    def _check_performance_tables(self):
        """Check if performance monitoring tables exist using GlobalCrud."""
        try:
            # Use GlobalCrud to test basic database connectivity
            test_metric = self.global_crud.get_system_health_metrics()
            if test_metric is not None:
                self.logger.debug("Performance tables verification successful")
            else:
                self.logger.warning("Performance tables may not be available")
        except Exception as e:
            self.logger.warning(f"Could not verify performance tables: {e}")
            self.enabled = False

    async def record_wallet_processing(
        self,
        wallet_address: str,
        processing_time: float,
        logs_processed: int,
        api_calls: int,
        blocks_processed: int = 0,
        errors: int = 0,
    ):
        """Record wallet processing performance metrics using GlobalCrud."""
        try:
            if not self.enabled:
                return

            processing_rate = logs_processed / processing_time if processing_time > 0 else 0

            # FIXED: Use GlobalCrud for performance recording
            await asyncio.to_thread(
                self.global_crud.record_performance,
                runner=self.runner_name,
                metric=f"wallet_processing_{wallet_address}",
                value=processing_rate,
                unit="logs_per_second"
            )

            # Also record comprehensive performance metric
            await asyncio.to_thread(
                self.global_crud.insert_performance_metric,
                operation="wallet_processing",
                execution_time_ms=int(processing_time * 1000),
                rows_processed=logs_processed,
                api_requests_count=api_calls,
                error_count=errors,
                success_rate=100.0 if errors == 0 else max(0.0, (logs_processed - errors) / logs_processed * 100),
                additional_data={
                    "wallet_address": wallet_address,
                    "blocks_processed": blocks_processed,
                    "processing_rate": processing_rate
                }
            )

            # Log performance info
            self.logger.debug(
                f"Performance recorded: {wallet_address} - "
                f"{processing_time:.2f}s, {logs_processed} logs, "
                f"{api_calls} API calls, rate: {processing_rate:.2f} logs/s"
            )

        except Exception as e:
            self.logger.error(f"Error recording wallet processing metrics: {e}")

    async def record_batch_processing(
        self,
        wallets_processed: int,
        total_logs: int,
        processing_time: float,
        failed_wallets: int = 0,
        api_calls: int = 0,
    ):
        """Record batch processing performance metrics using GlobalCrud."""
        try:
            if not self.enabled:
                return

            processing_rate = total_logs / processing_time if processing_time > 0 else 0
            
            # FIXED: Use GlobalCrud for batch performance recording
            await asyncio.to_thread(
                self.global_crud.insert_performance_metric,
                operation="batch_processing",
                execution_time_ms=int(processing_time * 1000),
                rows_processed=total_logs,
                api_requests_count=api_calls,
                error_count=failed_wallets,
                success_rate=100.0 if failed_wallets == 0 else max(0.0, (wallets_processed - failed_wallets) / wallets_processed * 100),
                additional_data={
                    "wallets_processed": wallets_processed,
                    "failed_wallets": failed_wallets,
                    "processing_rate": processing_rate,
                    "batch_id": f"BATCH_{int(time.time())}"
                }
            )

            # Log batch performance
            self.logger.info(
                f"Batch performance: {wallets_processed} wallets in {processing_time:.2f}s, "
                f"{total_logs} total logs, {failed_wallets} failed, "
                f"rate: {processing_rate:.2f} logs/s"
            )

        except Exception as e:
            self.logger.error(f"Error recording batch processing metrics: {e}")

    async def record_error(
        self,
        error_type: str,
        error_message: str,
        context: Optional[Dict[str, Any]] = None,
    ):
        """Record error metrics using GlobalCrud."""
        try:
            if not self.enabled:
                return

            # FIXED: Use GlobalCrud for error recording
            await asyncio.to_thread(
                self.global_crud.log_system_event,
                evt_type="error",
                message=f"{error_type}: {error_message}",
                meta={
                    "runner": self.runner_name,
                    "error_type": error_type,
                    "context": context or {}
                }
            )

            # Also record as performance metric
            await asyncio.to_thread(
                self.global_crud.insert_performance_metric,
                operation="error_handling",
                execution_time_ms=0,
                error_count=1,
                success_rate=0.0,
                additional_data={
                    "error_type": error_type,
                    "error_message": error_message[:500],  # Limit length
                    "context": context or {}
                }
            )

        except Exception as e:
            self.logger.error(f"Error recording error metrics: {e}")

    def update_daily_statistics(self):
        """Update daily processing statistics using GlobalCrud."""
        try:
            if not self.enabled:
                return

            # Get today's date
            today = datetime.now().date()
            
            # FIXED: Use GlobalCrud for statistics update
            stats = self.global_crud.get_performance_stats("processing", 24)  # Last 24 hours
            
            if stats:
                # Update processing statistics
                wallets_processed = stats.get("operation_count", 0)
                self.global_crud.upsert_processing_statistics(
                    name=f"daily_wallets_{today}",
                    value=wallets_processed
                )
                
                avg_execution_time = stats.get("avg_execution_time", 0)
                if avg_execution_time:
                    self.global_crud.upsert_processing_statistics(
                        name=f"daily_avg_time_{today}",
                        value=int(avg_execution_time)
                    )
                
                self.logger.info(f"Daily statistics updated: {wallets_processed} operations processed")

        except Exception as e:
            self.logger.error(f"Error updating daily statistics: {e}")
            
    # --- Back-compat timing shims (no-op records so runner doesn't crash) ---
    def start_timing(self, name: str = "cycle") -> None:
        """Compatibility shim for older code paths that call metrics.start_timing()."""
        try:
            self._t0 = time.perf_counter()
            self._t_name = name
        except Exception:
            self._t0 = None
            self._t_name = name
    
    def end_timing(self, name: Optional[str] = None) -> float:
        """Compatibility shim for metrics.end_timing(); returns duration seconds."""
        try:
            if getattr(self, "_t0", None) is None:
                return 0.0
            dt = max(0.0, time.perf_counter() - self._t0)
            
            # FIXED: Use GlobalCrud for timing record
            operation_name = name or getattr(self, "_t_name", "unknown_operation")
            try:
                self.global_crud.record_performance(
                    runner=self.runner_name,
                    metric=operation_name,
                    value=dt,
                    unit="seconds"
                )
            except Exception as e:
                self.logger.debug(f"Could not record timing for {operation_name}: {e}")
            
            return dt
        except Exception:
            return 0.0

    def get_performance_summary(self, days: int = 7) -> Dict[str, Any]:
        """Get performance summary using GlobalCrud."""
        try:
            if not self.enabled:
                return {'error': 'Performance metrics disabled'}

            # FIXED: Use GlobalCrud for performance summary
            summary = self.global_crud.get_performance_stats("processing", days * 24)
            
            if summary:
                return {
                    "time_period_days": days,
                    "operation_count": summary.get("operation_count", 0),
                    "avg_execution_time": summary.get("avg_execution_time", 0),
                    "max_execution_time": summary.get("max_execution_time", 0),
                    "min_execution_time": summary.get("min_execution_time", 0),
                    "total_errors": summary.get("total_errors", 0),
                    "avg_success_rate": summary.get("avg_success_rate", 100.0),
                    "runner_name": self.runner_name
                }
            
            return {'error': 'No performance data found'}

        except Exception as e:
            self.logger.error(f"Error getting performance summary: {e}")
            return {'error': str(e)}

    def get_current_performance(self) -> Dict[str, Any]:
        """Get current performance metrics using GlobalCrud."""
        try:
            if not self.enabled:
                return {'error': 'Performance metrics disabled'}

            # FIXED: Use GlobalCrud for current performance
            current_stats = self.global_crud.get_performance_stats("processing", 1)  # Last 1 hour
            
            if current_stats:
                return {
                    "operations_last_hour": current_stats.get("operation_count", 0),
                    "avg_execution_time": current_stats.get("avg_execution_time", 0),
                    "errors_last_hour": current_stats.get("total_errors", 0),
                    "success_rate": current_stats.get("avg_success_rate", 100.0),
                    "timestamp": datetime.now(timezone.utc).isoformat(),
                    "runner_name": self.runner_name
                }

            return {'error': 'No recent performance data'}

        except Exception as e:
            self.logger.error(f"Error getting current performance: {e}")
            return {'error': str(e)}
        

# ================================================================================
# PERFORMANCE MONITOR CLASS - FIXED
# ================================================================================

class PerformanceMonitor:
    """
    Real-time performance monitoring with comprehensive resource tracking.
    All database operations delegated to GlobalCrud.
    """
    
    def __init__(self, runner_name: str = "performance_monitor", logger: Optional[logging.Logger] = None):
        """Initialize performance monitor with proper database integration."""
        self.runner_name = runner_name
        self.global_crud = get_global_crud(runner_name=runner_name)
        self.logger = logger or logging.getLogger(__name__)
        self.start_time = time.time()
        self.metrics_buffer: List[PerformanceMetric] = []
        self.buffer_lock = threading.Lock()
        self.background_thread = None
        self.stop_monitoring = threading.Event()
        
        # Performance tracking
        self.operation_timers: Dict[str, float] = {}
        self.resource_history = deque(maxlen=1000)  # Keep last 1000 measurements
        
        # Metrics aggregation
        self.operation_stats = defaultdict(list)
        self.alert_thresholds = {
            'execution_time_ms': 5000,
            'memory_usage_mb': 1000,
            'cpu_usage_percent': 80,
            'error_rate_percent': 5,
            'cache_hit_rate_percent': 70
        }
        
        # Start background monitoring
        self._start_background_monitoring()

    def _start_background_monitoring(self):
        """Start background thread for periodic monitoring."""
        if self.background_thread is None or not self.background_thread.is_alive():
            self.background_thread = threading.Thread(target=self._background_monitor, daemon=True)
            self.background_thread.start()
            self.logger.info(f"Performance monitoring started for runner: {self.runner_name}")

    def _background_monitor(self):
        """Background monitoring loop."""
        while not self.stop_monitoring.wait(30):  # Check every 30 seconds
            try:
                self._collect_system_metrics()
                self._flush_metrics_buffer()
                self._check_alert_conditions()
                gc.collect()  # Periodic garbage collection
            except Exception as e:
                self.logger.error(f"Background monitoring error: {e}")

    def _collect_system_metrics(self):
        """Collect system resource metrics."""
        try:
            process = psutil.Process()
            
            # Memory usage
            memory_info = process.memory_info()
            memory_usage_mb = memory_info.rss / 1024 / 1024
            
            # CPU usage
            cpu_percent = process.cpu_percent()
            
            # System-wide metrics
            system_memory = psutil.virtual_memory()
            disk_usage = psutil.disk_usage('/')
            
            metrics = {
                'timestamp': datetime.now(timezone.utc),
                'memory_usage_mb': memory_usage_mb,
                'cpu_usage_percent': cpu_percent,
                'system_memory_percent': system_memory.percent,
                'disk_usage_percent': disk_usage.percent
            }
            
            self.resource_history.append(metrics)
            
            # Record system metrics using GlobalCrud
            try:
                self.global_crud.record_performance(
                    runner=self.runner_name,
                    metric="system_memory_usage",
                    value=memory_usage_mb,
                    unit="mb"
                )
                
                self.global_crud.record_performance(
                    runner=self.runner_name,
                    metric="system_cpu_usage",
                    value=cpu_percent,
                    unit="percent"
                )
            except Exception as e:
                self.logger.debug(f"Could not record system metrics: {e}")
            
            # Log high resource usage
            if memory_usage_mb > self.alert_thresholds['memory_usage_mb']:
                self.logger.warning(f"High memory usage: {memory_usage_mb:.2f} MB")
            
            if cpu_percent > self.alert_thresholds['cpu_usage_percent']:
                self.logger.warning(f"High CPU usage: {cpu_percent:.2f}%")
                
        except Exception as e:
            self.logger.error(f"Error collecting system metrics: {e}")

    @contextmanager
    def time_operation(self, operation_name: str, **kwargs):
        """
        Context manager for timing operations.
        
        Args:
            operation_name: Name of the operation being timed
            **kwargs: Additional data to include in metrics
        
        Usage:
            with monitor.time_operation("token_sync") as timer:
                # Perform operation
                timer.add_data("tokens_count", 100)
        """
        timer = OperationTimer(self, operation_name, **kwargs)
        try:
            yield timer
        finally:
            timer.finish()

    def record_metric(self, metric: PerformanceMetric):
        """
        Record a performance metric.
        
        Args:
            metric: PerformanceMetric instance to record
        """
        with self.buffer_lock:
            self.metrics_buffer.append(metric)
            
        # Immediate persistence for critical metrics using GlobalCrud
        if metric.has_errors() or metric.is_slow_operation():
            self._persist_metric(metric)

    def _persist_metric(self, metric: PerformanceMetric):
        """Persist a single metric using GlobalCrud."""
        try:
            # FIXED: Use GlobalCrud for metric persistence
            self.global_crud.insert_performance_metric(
                operation=metric.PmOperation,
                execution_time_ms=metric.PmExecutionTimeMs,
                memory_usage_mb=float(metric.PmMemoryUsageMb) if metric.PmMemoryUsageMb else None,
                cpu_usage_percent=float(metric.PmCpuUsagePercent) if metric.PmCpuUsagePercent else None,
                rows_processed=metric.PmRowsProcessed,
                cache_hit_rate=float(metric.PmCacheHitRate) if metric.PmCacheHitRate else None,
                database_connections=metric.PmDatabaseConnections,
                api_requests_count=metric.PmApiRequestsCount,
                error_count=metric.PmErrorCount,
                success_rate=float(metric.PmSuccessRate),
                additional_data=metric.PmAdditionalData
            )
            
        except Exception as e:
            self.logger.error(f"Error persisting metric: {e}")

    def _flush_metrics_buffer(self):
        """Flush metrics buffer using GlobalCrud."""
        if not self.metrics_buffer:
            return
            
        with self.buffer_lock:
            if not self.metrics_buffer:
                return
                
            metrics_to_flush = self.metrics_buffer.copy()
            self.metrics_buffer.clear()
        
        try:
            # FIXED: Use GlobalCrud for batch metric insertion
            for metric in metrics_to_flush:
                try:
                    self.global_crud.insert_performance_metric(
                        operation=metric.PmOperation,
                        execution_time_ms=metric.PmExecutionTimeMs,
                        memory_usage_mb=float(metric.PmMemoryUsageMb) if metric.PmMemoryUsageMb else None,
                        cpu_usage_percent=float(metric.PmCpuUsagePercent) if metric.PmCpuUsagePercent else None,
                        rows_processed=metric.PmRowsProcessed,
                        cache_hit_rate=float(metric.PmCacheHitRate) if metric.PmCacheHitRate else None,
                        database_connections=metric.PmDatabaseConnections,
                        api_requests_count=metric.PmApiRequestsCount,
                        error_count=metric.PmErrorCount,
                        success_rate=float(metric.PmSuccessRate),
                        additional_data=metric.PmAdditionalData
                    )
                except Exception as e:
                    self.logger.error(f"Error flushing individual metric: {e}")
            
            self.logger.debug(f"Flushed {len(metrics_to_flush)} metrics to database")
            
        except Exception as e:
            self.logger.error(f"Error flushing metrics buffer: {e}")

    def _check_alert_conditions(self):
        """Check for alert conditions and log warnings."""
        try:
            # Check recent performance metrics
            if len(self.resource_history) >= 5:
                recent_metrics = list(self.resource_history)[-5:]
                
                # Calculate averages
                avg_memory = sum(m['memory_usage_mb'] for m in recent_metrics) / len(recent_metrics)
                avg_cpu = sum(m['cpu_usage_percent'] for m in recent_metrics) / len(recent_metrics)
                
                # Alert on sustained high usage
                if avg_memory > self.alert_thresholds['memory_usage_mb']:
                    self.logger.warning(f"Sustained high memory usage: {avg_memory:.2f} MB")
                
                if avg_cpu > self.alert_thresholds['cpu_usage_percent']:
                    self.logger.warning(f"Sustained high CPU usage: {avg_cpu:.2f}%")
                    
        except Exception as e:
            self.logger.error(f"Error checking alert conditions: {e}")

    def get_performance_summary(self, hours_back: int = 24) -> Dict[str, Any]:
        """
        Get performance summary using GlobalCrud.
        
        Args:
            hours_back: Number of hours to look back
            
        Returns:
            Dictionary containing performance summary
        """
        try:
            # FIXED: Use GlobalCrud for performance summary
            summary = self.global_crud.get_performance_stats("monitoring", hours_back)
            
            if summary:
                summary.update({
                    'time_period_hours': hours_back,
                    'runner_name': self.runner_name,
                    'system_metrics': self._get_current_system_metrics()
                })
                return summary
            else:
                return self._get_runtime_summary()
                
        except Exception as e:
            self.logger.error(f"Error getting performance summary: {e}")
            return self._get_runtime_summary()

    def _get_runtime_summary(self) -> Dict[str, Any]:
        """Get runtime summary when database is unavailable."""
        current_metrics = self._get_current_system_metrics()
        
        return {
            'runtime_seconds': time.time() - self.start_time,
            'metrics_buffer_size': len(self.metrics_buffer),
            'system_metrics': current_metrics,
            'alert_thresholds': self.alert_thresholds,
            'runner_name': self.runner_name
        }

    def _get_current_system_metrics(self) -> Dict[str, Any]:
        """Get current system metrics."""
        try:
            process = psutil.Process()
            memory_info = process.memory_info()
            
            return {
                'memory_usage_mb': memory_info.rss / 1024 / 1024,
                'cpu_usage_percent': process.cpu_percent(),
                'uptime_seconds': time.time() - self.start_time,
                'metrics_collected': len(self.resource_history)
            }
        except Exception:
            return {'error': 'Unable to collect system metrics'}

    def get_system_health(self) -> SystemHealthMetrics:
        """
        Get comprehensive system health metrics using GlobalCrud.
        
        Returns:
            SystemHealthMetrics instance with current health status
        """
        try:
            # FIXED: Use GlobalCrud for system health metrics
            health_data = self.global_crud.get_system_health_metrics()
            current_metrics = self._get_current_system_metrics()
            
            return SystemHealthMetrics(
                active_tokens=health_data.get("active_tokens", 0),
                active_pools=health_data.get("active_pools", 0),
                tokens_synced_recently=health_data.get("tokens_synced_recently", 0),
                tokens_sync_failed=health_data.get("tokens_sync_failed", 0),
                unresolved_errors=health_data.get("unresolved_errors", 0),
                errors_last_hour=health_data.get("errors_last_hour", 0),
                avg_execution_time_ms=health_data.get("avg_execution_time_ms"),
                avg_cache_hit_rate=health_data.get("avg_cache_hit_rate"),
                system_uptime_hours=(time.time() - self.start_time) / 3600,
                memory_usage_mb=current_metrics.get('memory_usage_mb', 0),
                cpu_usage_percent=current_metrics.get('cpu_usage_percent', 0)
            )
            
        except Exception as e:
            self.logger.error(f"Error getting system health: {e}")
            return self._get_basic_health_metrics()

    def _get_basic_health_metrics(self) -> SystemHealthMetrics:
        """Get basic health metrics when database is unavailable."""
        current_metrics = self._get_current_system_metrics()
        
        return SystemHealthMetrics(
            system_uptime_hours=(time.time() - self.start_time) / 3600,
            memory_usage_mb=current_metrics.get('memory_usage_mb', 0),
            cpu_usage_percent=current_metrics.get('cpu_usage_percent', 0)
        )

    def cleanup(self):
        """Clean up monitoring resources."""
        self.logger.info("Stopping performance monitoring...")
        self.stop_monitoring.set()
        
        if self.background_thread and self.background_thread.is_alive():
            self.background_thread.join(timeout=5)
        
        # Flush remaining metrics
        self._flush_metrics_buffer()
        
        self.logger.info("Performance monitoring stopped")


# ================================================================================
# OPERATION TIMER CLASS - FIXED
# ================================================================================

class OperationTimer:
    """Context manager for timing individual operations using GlobalCrud."""
    
    def __init__(self, monitor: PerformanceMonitor, operation_name: str, **kwargs):
        self.monitor = monitor
        self.operation_name = operation_name
        self.start_time = None
        self.end_time = None
        self.additional_data = kwargs.copy()
        self.errors = 0
        self.rows_processed = 0
        self.api_requests = 0
        
    def __enter__(self):
        self.start_time = time.time()
        return self
        
    def __exit__(self, exc_type, exc_val, exc_tb):
        self.finish()
        if exc_type is not None:
            self.errors += 1
            
    def add_data(self, key: str, value: Any):
        """Add additional data to the operation metrics."""
        self.additional_data[key] = value
        
    def increment_rows(self, count: int = 1):
        """Increment processed rows counter."""
        self.rows_processed += count
        
    def increment_api_requests(self, count: int = 1):
        """Increment API requests counter."""
        self.api_requests += count
        
    def add_error(self):
        """Add an error to the operation."""
        self.errors += 1
        
    def finish(self):
        """Finish timing and record the metric using GlobalCrud."""
        if self.start_time is None:
            return
            
        self.end_time = time.time()
        execution_time_ms = int((self.end_time - self.start_time) * 1000)
        
        # Get current resource usage
        try:
            process = psutil.Process()
            memory_usage_mb = process.memory_info().rss / 1024 / 1024
            cpu_usage_percent = process.cpu_percent()
        except Exception:
            memory_usage_mb = None
            cpu_usage_percent = None
        
        # Calculate success rate
        success_rate = 0.0 if self.errors > 0 else 100.0
        
        # FIXED: Use GlobalCrud to record the metric
        try:
            self.monitor.global_crud.insert_performance_metric(
                operation=self.operation_name,
                execution_time_ms=execution_time_ms,
                memory_usage_mb=memory_usage_mb,
                cpu_usage_percent=cpu_usage_percent,
                rows_processed=self.rows_processed if self.rows_processed > 0 else None,
                api_requests_count=self.api_requests if self.api_requests > 0 else None,
                error_count=self.errors,
                success_rate=success_rate,
                additional_data=self.additional_data if self.additional_data else None
            )
        except Exception as e:
            self.monitor.logger.error(f"Error recording operation timer metric: {e}")


# ================================================================================
# PERFORMANCE TRACKER CLASS - FIXED
# ================================================================================

class PerformanceTracker:
    """Track and analyze performance metrics over time using GlobalCrud."""

    def __init__(self, runner_name: str = "performance_tracker"):
        self.runner_name = runner_name
        self.global_crud = get_global_crud(runner_name=runner_name)
        self.logger = logging.getLogger(__name__)
        self._metrics: List[PerformanceMetric] = []

    def add_metric(self, metric: PerformanceMetric):
        """Add a performance metric to local storage."""
        self._metrics.append(metric)

    def get_average_execution_time(self, operation: str, hours_back: int = 24) -> Optional[Decimal]:
        """Get average execution time for an operation using GlobalCrud."""
        try:
            # FIXED: Use GlobalCrud for database queries
            stats = self.global_crud.get_performance_stats(operation, hours_back)
            
            if stats and stats.get("avg_execution_time") is not None:
                return Decimal(str(stats["avg_execution_time"]))
            
            # Fallback to local metrics
            cutoff = datetime.now(timezone.utc) - timedelta(hours=hours_back)
            relevant_metrics = [
                m for m in self._metrics 
                if m.PmOperation == operation and m.PmTimestamp and m.PmTimestamp > cutoff
            ]

            if not relevant_metrics:
                return None

            total_time = sum(m.PmExecutionTimeMs for m in relevant_metrics)
            return Decimal(str(total_time / len(relevant_metrics)))
            
        except Exception as e:
            self.logger.error(f"Error getting average execution time: {e}")
            return None

    def get_success_rate(self, operation: str, hours_back: int = 24) -> Decimal:
        """Get success rate for an operation using GlobalCrud."""
        try:
            # FIXED: Use GlobalCrud for database queries
            stats = self.global_crud.get_performance_stats(operation, hours_back)
            
            if stats and stats.get("avg_success_rate") is not None:
                return Decimal(str(stats["avg_success_rate"]))
            
            # Fallback to local metrics
            cutoff = datetime.now(timezone.utc) - timedelta(hours=hours_back)
            relevant_metrics = [
                m for m in self._metrics 
                if m.PmOperation == operation and m.PmTimestamp and m.PmTimestamp > cutoff
            ]

            if not relevant_metrics:
                return Decimal("0")

            total_success_rate = sum(m.PmSuccessRate for m in relevant_metrics)
            return total_success_rate / len(relevant_metrics)
            
        except Exception as e:
            self.logger.error(f"Error getting success rate: {e}")
            return Decimal("0")

    def get_slow_operations(self, threshold_ms: int = 5000, hours_back: int = 24) -> List[Dict[str, Any]]:
        """Get operations that are running slowly using GlobalCrud."""
        try:
            # For now, use local metrics since GlobalCrud doesn't have a specific slow operations query
            cutoff = datetime.now(timezone.utc) - timedelta(hours=hours_back)
            slow_metrics = [
                m for m in self._metrics
                if (m.PmTimestamp and m.PmTimestamp > cutoff and m.PmExecutionTimeMs > threshold_ms)
            ]
            
            # Convert to dict format
            return [
                {
                    "operation": m.PmOperation,
                    "execution_time_ms": m.PmExecutionTimeMs,
                    "timestamp": m.PmTimestamp.isoformat() if m.PmTimestamp else None,
                    "error_count": m.PmErrorCount,
                    "success_rate": float(m.PmSuccessRate)
                }
                for m in slow_metrics
            ]
            
        except Exception as e:
            self.logger.error(f"Error getting slow operations: {e}")
            return []


# ================================================================================
# UTILITY FUNCTIONS
# ================================================================================

def format_duration(seconds: float) -> str:
    """Format duration in seconds to human readable string."""
    if seconds < 60:
        return f"{seconds:.2f}s"
    elif seconds < 3600:
        return f"{seconds/60:.1f}m"
    else:
        return f"{seconds/3600:.1f}h"


def format_bytes(bytes_value: float) -> str:
    """Format bytes to human readable string."""
    for unit in ['B', 'KB', 'MB', 'GB', 'TB']:
        if bytes_value < 1024.0:
            return f"{bytes_value:.2f} {unit}"
        bytes_value /= 1024.0
    return f"{bytes_value:.2f} PB"


def calculate_percentile(values: List[float], percentile: float) -> float:
    """Calculate percentile from a list of values."""
    if not values:
        return 0.0
    
    sorted_values = sorted(values)
    k = (len(sorted_values) - 1) * percentile / 100
    f = int(k)
    c = f + 1
    
    if c >= len(sorted_values):
        return sorted_values[-1]
    
    return sorted_values[f] + (k - f) * (sorted_values[c] - sorted_values[f])


# ================================================================================
# INITIALIZATION AND CONFIGURATION
# ================================================================================

def create_performance_monitor(runner_name: str = "performance_monitor", config: Dict[str, Any] = None) -> PerformanceMonitor:
    """
    Factory function to create a configured performance monitor.
    
    Args:
        runner_name: Runner name for database context
        config: Configuration dictionary for customization
        
    Returns:
        Configured PerformanceMonitor instance
    """
    logger = logging.getLogger(__name__)
    
    monitor = PerformanceMonitor(runner_name, logger)
    
    # Apply configuration if provided
    if config:
        if 'alert_thresholds' in config:
            monitor.alert_thresholds.update(config['alert_thresholds'])
    
    logger.info(f"Performance monitor created for runner: {runner_name}")
    return monitor


def create_performance_metrics_manager(runner_name: str = "performance_manager") -> PerformanceMetricsManager:
    """
    Factory function to create a configured performance metrics manager.
    
    Args:
        runner_name: Runner name for database context
        
    Returns:
        Configured PerformanceMetricsManager instance
    """
    logger = logging.getLogger(__name__)
    
    manager = PerformanceMetricsManager(runner_name, logger)
    logger.info(f"Performance metrics manager created for runner: {runner_name}")
    return manager


# ================================================================================
# EXAMPLE USAGE
# ================================================================================

if __name__ == "__main__":
    # Example usage of the performance monitoring system
    
    # Create a performance monitor
    monitor = create_performance_monitor("example_runner")
    
    # Example of timing an operation
    with monitor.time_operation("example_operation") as timer:
        # Simulate some work
        time.sleep(0.1)
        timer.add_data("records_processed", 100)
        timer.increment_rows(100)
        timer.increment_api_requests(5)
    
    # Get performance summary
    summary = monitor.get_performance_summary(hours_back=1)
    print("Performance Summary:", json.dumps(summary, indent=2, default=str))
    
    # Get system health
    health = monitor.get_system_health()
    print("System Health:", asdict(health))
    
    # Clean up
    monitor.cleanup()