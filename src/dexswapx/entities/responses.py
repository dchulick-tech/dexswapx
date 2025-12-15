#!/usr/bin/env python3
"""
Response and result objects for DexSwapX operations.
Contains all response wrappers and processing result classes.
"""

from dataclasses import dataclass, field, asdict
from datetime import datetime
from typing import Any, Dict, List, Optional, Set

from dexswapx.entities.base import BaseEntity
from dexswapx.entities.enums import ProcessingStatus, SyncStatus

@dataclass
class APIResponse:
    """Standard API response wrapper."""
    data: Dict[str, Any]
    is_success: bool = True
    error: Optional[str] = None
    status_code: Optional[int] = None
    headers: Optional[Dict[str, str]] = None
    
    @property
    def success(self) -> bool:
        """Alias for is_success."""
        return self.is_success


@dataclass
class ProcessingMetrics:
    """Processing performance metrics."""
    start_time: datetime
    end_time: Optional[datetime] = None
    items_processed: int = 0
    items_failed: int = 0
    api_calls: int = 0
    database_queries: int = 0
    errors: int = 0
    warnings: int = 0
    
    @property
    def duration_seconds(self) -> float:
        """Get processing duration in seconds."""
        if self.end_time:
            return (self.end_time - self.start_time).total_seconds()
        return (datetime.now() - self.start_time).total_seconds()
    
    @property
    def items_per_second(self) -> float:
        """Get processing rate in items per second."""
        duration = self.duration_seconds
        if duration > 0:
            return self.items_processed / duration
        return 0.0

@dataclass
class ProcessingResult:
    """
    Result of a processing operation with state machine support.
    
    New Fields:
        next_state: Target state for processed logs
        failed_keys: Specific ScpKey values that failed
        retryable_keys: Subset of failed_keys that should retry
        per_key_results: Detailed per-log results {ScpKey: {success, error, next_state}}
    """
    success: bool
    message: str = ""
    logs_processed: int = 0
    wallets_found: int = 0
    errors: int = 0
    data: Optional[Dict[str, Any]] = None
    error_code: Optional[str] = None
    execution_time_ms: Optional[int] = None
    
    # State machine support
    next_state: Optional[str] = None          # NEW: Target state after processing
    is_retryable: bool = True                 # Whether errors should trigger retry
    failed_keys: Set[int] = None              # Specific keys that failed
    retryable_keys: Set[int] = None           # Subset that can retry
    per_key_results: Dict[int, Dict[str, Any]] = None  # Detailed per-log results
    
    # Wallet extraction specific
    candidates: List[Any] = None              # Wallet candidates found

    def __post_init__(self):
        """Initialize default values for mutable fields."""
        if self.data is None:
            self.data = {}
        if self.failed_keys is None:
            self.failed_keys = set()
        if self.retryable_keys is None:
            self.retryable_keys = set()
        if self.per_key_results is None:
            self.per_key_results = {}
        if self.candidates is None:
            self.candidates = []

    # ---- Factory methods -----------------------------------------------------
    @classmethod
    def ok(
        cls,
        *,
        logs_processed: int = 0,
        wallets_found: int = 0,
        next_state: Optional[str] = None,
        message: str = "",
        data: Optional[Dict[str, Any]] = None,
        candidates: Optional[List[Any]] = None,
    ) -> "ProcessingResult":
        """Create successful result."""
        return cls(
            success=True,
            logs_processed=logs_processed,
            wallets_found=wallets_found,
            next_state=next_state,
            message=message,
            data=data,
            candidates=candidates or [],
        )

    @classmethod
    def error(
        cls,
        *,
        message: str,
        logs_processed: int = 0,
        errors: int = 1,
        next_state: str = 'failed',
        is_retryable: bool = True,
        failed_keys: Optional[Set[int]] = None,
        data: Optional[Dict[str, Any]] = None,
    ) -> "ProcessingResult":
        """Create error result."""
        return cls(
            success=False,
            logs_processed=logs_processed,
            wallets_found=0,
            errors=max(1, errors),
            next_state=next_state,
            is_retryable=is_retryable,
            failed_keys=failed_keys or set(),
            retryable_keys=failed_keys if is_retryable else set(),
            message=message,
            data=data,
        )
    
    @classmethod
    def skip(
        cls,
        *,
        logs_processed: int = 0,
        message: str = "No wallet potential",
        data: Optional[Dict[str, Any]] = None,
    ) -> "ProcessingResult":
        """Create skip result (intentionally skipped logs)."""
        return cls(
            success=True,
            logs_processed=logs_processed,
            wallets_found=0,
            next_state='skipped',
            message=message,
            data=data,
        )

    # ---- Helper methods ------------------------------------------------------
    def add_candidates(self, items: List[Any]) -> None:
        """Add wallet candidates to result."""
        if items:
            self.candidates.extend(items)
    
    def mark_key_success(self, key: int, next_state: str, data: Optional[Dict] = None) -> None:
        """Mark a specific key as successfully processed."""
        self.per_key_results[key] = {
            'success': True,
            'next_state': next_state,
            'data': data or {}
        }
    
    def mark_key_failed(self, key: int, error: str, retryable: bool = True) -> None:
        """Mark a specific key as failed."""
        self.failed_keys.add(key)
        if retryable:
            self.retryable_keys.add(key)
        
        self.per_key_results[key] = {
            'success': False,
            'error': error,
            'retryable': retryable
        }
        self.errors += 1

    def to_dict(self) -> Dict[str, Any]:
        """Convert to dictionary."""
        result = asdict(self)
        # Convert sets to lists for JSON serialization
        result['failed_keys'] = list(self.failed_keys)
        result['retryable_keys'] = list(self.retryable_keys)
        return result

@dataclass
class WalletProcessingResult:
    """Result from wallet processing operation."""
    wallet_address: str
    status: ProcessingStatus
    logs_processed: int = 0
    blocks_processed: int = 0
    api_calls: int = 0
    processing_time: float = 0.0
    error_message: Optional[str] = None
    start_block: int = 0
    end_block: int = 0


@dataclass
class PoolSyncResult:
    """Result of pool synchronization operation."""
    pool_key: Optional[int]
    pool_address: str
    pair_name: str
    sync_status: SyncStatus
    tvl_updated: bool = False
    volume_updated: bool = False
    tokens_processed: int = 0
    error_message: Optional[str] = None
    sync_timestamp: Optional[datetime] = None


@dataclass
class TokenSyncResult:
    """Result of token synchronization operation."""
    token_key: Optional[int]
    symbol: str
    address: str
    sync_status: SyncStatus
    dexscreener_updated: bool = False
    lcw_updated: bool = False
    pools_created: int = 0
    pools_updated: int = 0
    error_message: Optional[str] = None
    sync_timestamp: Optional[datetime] = None


# Export all response/result classes
__all__ = [
    'APIResponse',
    'ProcessingMetrics',
    'WalletProcessingResult',
    'ProcessingResult',
    'PoolSyncResult',
    'TokenSyncResult'
]