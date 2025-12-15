#!/usr/bin/env python3
"""
Enumeration types for DexSwapX entities.
Contains all enum definitions used throughout the application.
"""

from enum import Enum
from typing import Dict, Set  # <-- add this

# =========================================================================
# WALLET EXTRACTION STATE MACHINE (NEW)
# =========================================================================

class ScpProcessingState(str, Enum):
    """
    SideCarProcess processing states - granular workflow tracking.

    State Flow:
    pending → need_decode → work_decode → need_fetch_tx / completed / skipped
                                        ↓
                          need_fetch_tx → work_fetch_tx → need_tx_proc / completed
                                                        ↓
                                          need_tx_proc → work_tx_proc → need_fetch_trace / completed
                                                                      ↓
                                                        need_fetch_trace → work_fetch_trace → completed

    Any stage can transition to: failed, stale
    """
    # Initial states
    PENDING = 'pending'                      # Newly synced, not yet triaged

    # Need processing states (ready for work)
    NEED_DECODE = 'need_decode'              # Ready for ABI decoding
    NEED_FETCH_TX = 'need_fetch_tx'          # Needs tx metadata fetch
    NEED_TX_PROC = 'need_tx_proc'            # Needs router input processing
    NEED_FETCH_TRACE = 'need_fetch_trace'    # Needs trace analysis

    # Work in progress states (actively processing)
    WORK_DECODE = 'work_decode'              # Currently decoding
    WORK_FETCH_TX = 'work_fetch_tx'          # Currently fetching tx
    WORK_TX_PROC = 'work_tx_proc'            # Currently processing tx
    WORK_TX_PROC_FUNC = 'work_tx_proc_func'  # Currently processing function input
    WORK_FETCH_TRACE = 'work_fetch_trace'    # Currently fetching trace

    # Terminal states
    COMPLETED = 'completed'                  # Successfully processed
    FAILED = 'failed'                        # Processing failed (after retries)
    SKIPPED = 'skipped'                      # Intentionally skipped (no wallet potential)
    STALE = 'stale'                          # Obsolete/invalid data


class StateTransitionValidator:
    """
    Validates allowed state transitions for ScpProcessingState.

    Enforces state machine rules to prevent invalid transitions and
    ensure data integrity throughout the processing pipeline.
    """

    # Valid state transition map
    VALID_TRANSITIONS: Dict[str, Set[str]] = {
        'pending': {
            'need_decode',      # Start processing
            'skipped',          # Skip based on heuristics
            'stale'             # Marked obsolete
            },
        'need_decode': {
            'work_decode',      # Claim for decoding
            'skipped',          # Skip based on event signature
            'failed'            # Can't process
            },
        'work_decode': {
            'need_fetch_tx',    # Needs address validation
            'completed',        # Wallet found in event args
            'skipped',          # No addresses in event
            'failed'            # Decode error
            },
        'need_fetch_tx': {
            'work_fetch_tx',    # Claim for tx fetch
            'failed'            # Can't fetch
            },
        'work_fetch_tx': {
            'need_tx_proc',     # Needs router processing
            'completed',        # Wallet found in tx.from
            'skipped',          # No wallet candidates
            'failed'            # Fetch error
            },
        'need_tx_proc': {
            'work_tx_proc',     # Claim for tx processing
            'failed'            # Can't process
            },
        'work_tx_proc': {
            'need_fetch_trace', # Needs trace analysis
            'completed',        # Wallet found in router input
            'skipped',          # No wallet in router
            'failed'            # Processing error
            },
        'need_fetch_trace': {
            'work_fetch_trace', # Claim for trace fetch
            'failed'            # Can't fetch trace
            },
        'work_fetch_trace': {
            'completed',        # Wallet found in trace
            'skipped',          # No wallet in trace
            'failed'            # Trace error
            },
        'failed': {
            'need_decode',      # Retry from start
            'skipped',          # Give up after max retries
            'stale'             # Mark obsolete
            },
        'completed': set(),     # Terminal state
        'skipped': set(),       # Terminal state
        'stale': set()          # Terminal state
    }

    # States that indicate active work in progress
    WORK_STATES = {
        'work_decode',
        'work_fetch_tx', 
        'work_tx_proc',
        'work_fetch_trace'
    }

    # States that indicate work is ready to be claimed
    NEED_STATES = {
        'need_decode',
        'need_fetch_tx',
        'need_tx_proc',
        'need_fetch_trace'
    }

    # Terminal states (no further processing)
    TERMINAL_STATES = {'completed', 'skipped', 'stale'}

    # States that should release worker claims
    RELEASE_CLAIM_STATES = TERMINAL_STATES | {'failed'}

    @classmethod
    def is_valid_transition(cls, from_state: str, to_state: str) -> bool:
        """
        Check if state transition is allowed.

        Args:
            from_state: Current state
            to_state: Target state

        Returns:
            True if transition is valid, False otherwise
        """
        if from_state not in cls.VALID_TRANSITIONS:
            return False
        return to_state in cls.VALID_TRANSITIONS[from_state]

    @classmethod
    def get_allowed_transitions(cls, from_state: str) -> Set[str]:
        """Get all valid next states from current state."""
        return cls.VALID_TRANSITIONS.get(from_state, set())

    @classmethod
    def is_terminal(cls, state: str) -> bool:
        """Check if state is terminal (no further processing)."""
        return state in cls.TERMINAL_STATES

    @classmethod
    def is_work_state(cls, state: str) -> bool:
        """Check if state indicates active processing."""
        return state in cls.WORK_STATES

    @classmethod
    def is_need_state(cls, state: str) -> bool:
        """Check if state indicates work is ready to be claimed."""
        return state in cls.NEED_STATES

    @classmethod
    def should_release_claim(cls, state: str) -> bool:
        """Check if state should release worker claim."""
        return state in cls.RELEASE_CLAIM_STATES


# =========================================================================
# PROCESSING QUEUE PRIORITIES (NEW)
# =========================================================================

class ProcessingQueue(int, Enum):
    """
    Processing queue priorities for wallet extraction.

    Lower numbers = higher priority (processed first).
    """
    FAST = 10       # High-confidence events (Swap, Transfer, Mint, Burn)
    NORMAL = 20     # Unknown events, router processing
    DEEP = 30       # Trace analysis (expensive, rare)


class WalletValidationStatus(Enum):
    """Wallet validation status."""
    VALID = "valid"
    INVALID = "invalid"
    UNKNOWN = "unknown"
    PENDING = "pending"

class LogLevel(str, Enum):
    """Logging level enumeration."""
    DEBUG = "DEBUG"
    INFO = "INFO"
    WARNING = "WARNING"
    ERROR = "ERROR"
    CRITICAL = "CRITICAL"

class PoolType(str, Enum):
    """Pool type enumeration matching DDL."""
    V2 = "v2"
    V3 = "v3"
    STABLE = "stable"
    WEIGHTED = "weighted"
    BALANCER = "balancer"
    CURVE = "curve"


class SyncStatus(str, Enum):
    """Enumeration for synchronization status."""
    PENDING = "pending"
    SUCCESS = "success"
    FAILED = "failed"
    NOT_FOUND = "not_found"
    IN_PROGRESS = "in_progress"
    SKIPPED = "skipped"


class SocialPlatform(str, Enum):
    """Social media platforms matching DDL."""
    WEBSITE = "website"
    WHITEPAPER = "whitepaper"
    TWITTER = "twitter"
    REDDIT = "reddit"
    TELEGRAM = "telegram"
    DISCORD = "discord"
    MEDIUM = "medium"
    INSTAGRAM = "instagram"
    TIKTOK = "tiktok"
    YOUTUBE = "youtube"
    LINKEDIN = "linkedin"
    TWITCH = "twitch"
    SPOTIFY = "spotify"
    NAVER = "naver"
    WECHAT = "wechat"
    SOUNDCLOUD = "soundcloud"
    OTHER = "other"


class ImageType(str, Enum):
    """Token image types matching DDL."""
    PNG32 = "png32"
    PNG64 = "png64"
    WEBP32 = "webp32"
    WEBP64 = "webp64"
    SVG = "svg"
    CUSTOM = "custom"


class ImageSource(str, Enum):
    """Token image sources matching DDL."""
    LIVE_COIN_WATCH = "live_coin_watch"
    DEXSCREENER = "dexscreener"
    COINGECKO = "coingecko"
    COINMARKETCAP = "coinmarketcap"
    MANUAL = "manual"


class ErrorType(str, Enum):
    """Error type enumeration matching DDL."""
    API_ERROR = "api_error"
    DATABASE_ERROR = "database_error"
    SCRAPING_ERROR = "scraping_error"
    VALIDATION_ERROR = "validation_error"
    SYSTEM_ERROR = "system_error"
    ADDRESS_ERROR = "address_error"
    RATE_LIMIT_ERROR = "rate_limit_error"
    DEX_INTEGRATION_ERROR = "dex_integration_error"
    LCW_SYNC_ERROR = "lcw_sync_error"
    WALLET_PROCESSING_ERROR = "wallet_processing_error"
    RPC_ERROR = "rpc_error"


class ErrorSeverity(str, Enum):
    """Error severity enumeration matching DDL."""
    LOW = "low"
    MEDIUM = "medium"
    HIGH = "high"
    CRITICAL = "critical"

# NEED TO ADD:
class WalletType(Enum):
    TOKEN = "token"
    POOL = "pool" 
    CONTRACT = "contract"
    EOA = "eoa"
    MULTISIG = "multisig"
    UNKNOWN = "unknown"

class ProcessingMode(Enum):
    SINGLE = "single"
    BATCH = "batch"
    STREAMING = "streaming"
    CONTINUOUS = "continuous"
    EXTRACTION = "extraction"
    MONITORING = "monitoring"
    

# =========================================================================
# PRIORITY AND STATUS ENUMS
# =========================================================================

class Priority(str, Enum):
    """Priority levels for various operations."""
    LOW = "low"
    MEDIUM = "medium"
    HIGH = "high"
    CRITICAL = "critical"

class ProcessingStatus(str, Enum):
    """Processing status for various entities."""
    PENDING = "pending"
    PROCESSING = "processing"
    COMPLETED = "completed"
    FAILED = "failed"
    STOPPED = "stopped"
    PAUSED = "paused"

# =========================================================================
# SYSTEM EVENT ENUMS
# =========================================================================

class EventType(str, Enum):
    """System event types matching DDL."""
    POOL_CREATED = "pool_created"
    POOL_REMOVED = "pool_removed"
    POOL_PAUSED = "pool_paused"
    POOL_UNPAUSED = "pool_unpaused"
    FARMING_STARTED = "farming_started"
    FARMING_ENDED = "farming_ended"
    REWARDS_UPDATED = "rewards_updated"
    API_ERROR = "api_error"
    SCRAPING_ERROR = "scraping_error"
    BLOCKCHAIN_ERROR = "blockchain_error"
    HIGH_APR_ALERT = "high_apr_alert"
    LARGE_TVL_CHANGE = "large_tvl_change"
    NEW_TOKEN_DETECTED = "new_token_detected"
    PRICE_ALERT = "price_alert"
    VOLUME_SPIKE = "volume_spike"
    LIQUIDITY_CHANGE = "liquidity_change"
    ADDRESS_CLEANED = "address_cleaned"
    BATCH_OPERATION = "batch_operation"
    PERFORMANCE_ISSUE = "performance_issue"
    SYSTEM_MAINTENANCE = "system_maintenance"
    DEX_INTEGRATION = "dex_integration"
    SOCIAL_DATA_UPDATE = "social_data_update"
    LCW_SYNC_STARTED = "lcw_sync_started"
    LCW_SYNC_COMPLETED = "lcw_sync_completed"
    LCW_SYNC_FAILED = "lcw_sync_failed"
    SYSTEM_CLEANUP = "system_cleanup"
    ENHANCED_CLEANUP = "enhanced_cleanup"
    ORPHAN_CLEANUP = "orphan_cleanup"
    DATA_INTEGRITY_WARNING = "data_integrity_warning"
    DATA_INTEGRITY_CHECK = "data_integrity_check"
    DB_OPTIMIZE = "db_optimize"
    DATA_CHECK = "data_check"
    BACKUP = "backup"
    SCHEDULED = "scheduled"
    PROCESSING_STARTED = "processing_started"
    PROCESSING_COMPLETED = "processing_completed"
    PROCESSING_FAILED = "processing_failed"

# =========================================================================
# ALERT AND MONITORING ENUMS
# =========================================================================

class AlertRuleType(str, Enum):
    """Alert rule types matching DDL."""
    THRESHOLD = "threshold"
    CHANGE_PERCENTAGE = "change_percentage"
    ANOMALY = "anomaly"
    CUSTOM = "custom"
    ADDRESS_VALIDATION = "address_validation"
    DEX_SPECIFIC = "dex_specific"
    LCW_SYNC = "lcw_sync"

class AlertStatus(str, Enum):
    """Alert status enumeration."""
    ACTIVE = "active"
    ACKNOWLEDGED = "acknowledged"
    RESOLVED = "resolved"
    FALSE_POSITIVE = "false_positive"

# =========================================================================
# TRANSACTION AND POOL ENUMS
# =========================================================================

class TransactionType(str, Enum):
    """Pool transaction types matching DDL."""
    SWAP = "swap"
    MINT = "mint"
    BURN = "burn"
    COLLECT = "collect"
    STAKE = "stake"
    UNSTAKE = "unstake"
    CLAIM = "claim"
    SYNC = "sync"

class PoolStatus(str, Enum):
    """Pool status enumeration."""
    ACTIVE = "active"
    INACTIVE = "inactive"
    PAUSED = "paused"
    DEPRECATED = "deprecated"

# =========================================================================
# API AND PROVIDER ENUMS
# =========================================================================

class APIProvider(Enum):
    """API provider enumeration."""
    DEXSCREENER = "dexscreener"
    LIVECOINWATCH = "livecoinwatch"
    COINGECKO = "coingecko"
    COINMARKETCAP = "coinmarketcap"
    NOWNODES = "nownodes"
    ALCHEMY = "alchemy"
    ETHERSCAN = "etherscan"

class BlockchainProvider(str, Enum):
    """Blockchain data providers for GetLog operations."""
    NN = "NN"  # NOWNodes
    AY = "AY"  # Alchemy

# =========================================================================
# WORKER AND SESSION ENUMS
# =========================================================================

class WorkerStatus(str, Enum):
    """Worker status for GetLog operations."""
    ACTIVE = "active"
    PROCESSING = "processing"
    COMPLETED = "completed"
    FAILED = "failed"
    STOPPED = "stopped"
    CLEANED = "cleaned"

class SessionStatus(str, Enum):
    """Session status for GetLog operations."""
    RUNNING = "running"
    STOPPING = "stopping"
    COMPLETED = "completed"
    STOPPED = "stopped"
    FAILED = "failed"

class AssignmentStatus(str, Enum):
    """Worker address assignment status."""
    ASSIGNED = "assigned"
    PROCESSING = "processing"
    COMPLETED = "completed"
    FAILED = "failed"

# =========================================================================
# DATA QUALITY AND VALIDATION ENUMS
# =========================================================================

class ValidationResult(str, Enum):
    """Data validation results."""
    VALID = "valid"
    INVALID = "invalid"
    WARNING = "warning"
    PENDING = "pending"

class DataQuality(str, Enum):
    """Data quality levels."""
    HIGH = "high"
    MEDIUM = "medium"
    LOW = "low"
    UNKNOWN = "unknown"

# =========================================================================
# NETWORK AND CHAIN ENUMS
# =========================================================================

class ChainNetwork(str, Enum):
    """Supported blockchain networks."""
    SONIC = "sonic"
    ETHEREUM = "ethereum"
    FANTOM = "fantom"
    POLYGON = "polygon"
    BSC = "bsc"

class NetworkStatus(str, Enum):
    """Network connectivity status."""
    ONLINE = "online"
    OFFLINE = "offline"
    DEGRADED = "degraded"
    MAINTENANCE = "maintenance"    
# Export all enums
__all__ = [
    # wallet extraction state machine
    'ScpProcessingState',
    'StateTransitionValidator',

    # existing exports
    'LogLevel',
    'ProcessingStatus',
    'PoolType',
    'SyncStatus',
    'SocialPlatform',
    'ImageType',
    'ImageSource',
    'ErrorType',
    'ErrorSeverity',
    'EventType',
    'AlertRuleType',
    'AlertStatus',
    'TransactionType',
    'APIProvider',
    'WalletType',
    'ProcessingMode'
]

