#!/usr/bin/env python3
"""
DexSwapX Metrics Entities
Centralized metrics classes for all processing operations.
"""

from dataclasses import dataclass, field
from datetime import datetime, timezone
from typing import Optional, Dict, Any
from decimal import Decimal


@dataclass
class BaseMetrics:
    """Base metrics class with common functionality."""
    start_time: Optional[datetime] = None
    end_time: Optional[datetime] = None
    
    def get_processing_time(self) -> float:
        """Get total processing time in seconds."""
        if self.start_time and self.end_time:
            return (self.end_time - self.start_time).total_seconds()
        return 0.0
    
    def start_timing(self):
        """Start the timing."""
        self.start_time = datetime.now(timezone.utc)
    
    def end_timing(self):
        """End the timing."""
        self.end_time = datetime.now(timezone.utc)


@dataclass
class PoolTransactionMetrics(BaseMetrics):
    """Metrics for pool transaction processing."""
    items_processed: int = 0
    items_failed: int = 0
    wallets_discovered: int = 0
    wallets_in_queue: int = 0
    wallets_completed: int = 0
    wallets_failed: int = 0
    current_batch_size: int = 0
    
    def get_success_rate(self) -> float:
        """Get success rate percentage."""
        total = self.items_processed + self.items_failed
        if total > 0:
            return (self.items_processed / total) * 100
        return 0.0
    
    def get_wallets_per_minute(self) -> float:
        """Get processing rate in wallets per minute."""
        time_minutes = self.get_processing_time() / 60
        if time_minutes > 0:
            return self.items_processed / time_minutes
        return 0.0


@dataclass
class WalletProcessingMetrics(BaseMetrics):
    """Metrics for wallet processing operations."""
    total_wallets_processed: int = 0
    wallets_completed: int = 0
    wallets_failed: int = 0
    logs_processed: int = 0
    blocks_processed: int = 0
    api_calls_made: int = 0
    cache_hits: int = 0
    cache_misses: int = 0
    database_queries: int = 0
    processing_errors: int = 0
    unique_wallets_extracted: int = 0
    
    def get_success_rate(self) -> float:
        """Get wallet processing success rate."""
        total = self.wallets_completed + self.wallets_failed
        if total > 0:
            return (self.wallets_completed / total) * 100
        return 0.0
    
    def get_cache_hit_rate(self) -> float:
        """Get cache hit rate percentage."""
        total = self.cache_hits + self.cache_misses
        if total > 0:
            return (self.cache_hits / total) * 100
        return 0.0


@dataclass
class APIMetrics(BaseMetrics):
    """Metrics for API operations."""
    requests_made: int = 0
    requests_successful: int = 0
    requests_failed: int = 0
    rate_limit_hits: int = 0
    average_response_time_ms: float = 0.0
    total_data_received_bytes: int = 0
    
    def get_success_rate(self) -> float:
        """Get API success rate percentage."""
        if self.requests_made > 0:
            return (self.requests_successful / self.requests_made) * 100
        return 0.0


@dataclass
class DatabaseMetrics(BaseMetrics):
    """Metrics for database operations."""
    queries_executed: int = 0
    queries_successful: int = 0
    queries_failed: int = 0
    rows_affected: int = 0
    average_query_time_ms: float = 0.0
    connection_errors: int = 0
    
    def get_success_rate(self) -> float:
        """Get database operation success rate."""
        if self.queries_executed > 0:
            return (self.queries_successful / self.queries_executed) * 100
        return 0.0


# Export all metrics classes
__all__ = [
    'BaseMetrics',
    'PoolTransactionMetrics', 
    'WalletProcessingMetrics',
    'APIMetrics',
    'DatabaseMetrics'
]