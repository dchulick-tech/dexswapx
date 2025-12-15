# CREATE: entities/wallet.py
from dataclasses import dataclass
from typing import Optional
from datetime import datetime
from .enums import WalletType, ProcessingMode

@dataclass
class WalletInfo:
    address: str
    wallet_type: WalletType = WalletType.UNKNOWN
    name: Optional[str] = None
    symbol: Optional[str] = None
    start_block: int = 1
    end_block: Optional[int] = None
    priority: int = 50
    is_active: bool = True

@dataclass  
class WalletProcessingTask:
    wallet_info: WalletInfo
    task_id: str
    priority: int = 50
    created_at: Optional[datetime] = None
    retry_count: int = 0
    last_error: Optional[str] = None

@dataclass
class WalletCandidate:
    """Represents a wallet candidate extracted from log data."""
    address: bytes                          # NOT NULL - wallet address
    role: str                               # NOT NULL - sender/to/from/etc
    confidence: int                         # NOT NULL - 0-100
    source: str                             # NOT NULL - event/tx/router
    event_name: Optional[str] = None        # Can be None initially
    tx_hash: Optional[bytes] = None         # Can be None initially
    log_index: Optional[int] = None         # Optional
    is_contract: Optional[bool] = None      # Optional
    pool_address: Optional[bytes] = None    # Can be None initially
    gtl_key: Optional[int] = None          # Can be None initially