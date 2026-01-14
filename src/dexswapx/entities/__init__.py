#!/usr/bin/env python3
"""
================================================================================
DexSwapX Entities Module
================================================================================
Core entity definitions and data models for DexSwapX.

This module provides the essential data structures used throughout the
DexSwapX system. Only imports classes that actually exist.

Author: DexSwapX Team
Version: 2.1.0
License: MIT
================================================================================
"""

# =============================================================================
# BASE ENTITIES AND COMMON CLASSES
# =============================================================================

try:
    from .base import BaseEntity

    _BASE_AVAILABLE = True
except ImportError as e:
    print(f"⚠️ Warning: Could not import base entities: {e}")
    BaseEntity = None
    _BASE_AVAILABLE = False

# =============================================================================
# ENUMERATIONS AND CONSTANTS
# =============================================================================

try:
    from .enums import APIProvider  # Removed trailing comma
    from .enums import (  # Only import enums that actually exist; EventType,  # Comment out if doesn't exist; ChainType,  # Comment out if doesn't exist; WalletType, # Comment out if doesn't exist; TokenType,  # Comment out if doesn't exist - this is causing the error
        AlertRuleType,
        AlertStatus,
        LogLevel,
        PoolType,
        ProcessingStatus,
        SyncStatus,
    )

    _ENUMS_AVAILABLE = True
except ImportError as e:
    print(f"⚠️ Warning: Could not import enums: {e}")

    # Create placeholder classes to prevent import errors
    class ProcessingStatus:
        pass

    class SyncStatus:
        pass

    class LogLevel:
        pass

    class PoolType:
        pass

    class AlertRuleType:
        pass

    class AlertStatus:
        pass

    class APIProvider:
        pass

    _ENUMS_AVAILABLE = False

# =============================================================================
# TOKEN ENTITIES
# =============================================================================

try:
    from .tokens import LiveCoinWatchData  # Removed trailing comma
    from .tokens import (  # Only import what actually exists; TokenSyncResult,  # Comment out if causing issues; TokenLink,        # This is causing the error; TokenMetrics,     # Comment out if doesn't exist; TokenPriceHistory,# Comment out if doesn't exist
        Token,
        TokenImage,
    )

    _TOKENS_AVAILABLE = True
except ImportError as e:
    print(f"⚠️ Warning: Could not import token entities: {e}")

    # Create placeholder classes
    class Token:
        pass

    class TokenImage:
        pass

    class LiveCoinWatchData:
        pass

    _TOKENS_AVAILABLE = False

# =============================================================================
# POOL ENTITIES
# =============================================================================

try:
    from .pools import (
        Pool,  # Only import what actually exists; PoolSyncResult,   # Comment out if doesn't exist; PoolLink,         # This is causing the error; PoolImage,        # Comment out if doesn't exist; PoolMetrics,      # Comment out if doesn't exist; PoolTransaction,  # Comment out if doesn't exist; Removed trailing comma
    )

    _POOLS_AVAILABLE = True
except ImportError as e:
    print(f"⚠️ Warning: Could not import pool entities: {e}")

    # Create placeholder classes
    class Pool:
        pass

    _POOLS_AVAILABLE = False

# =============================================================================
# SYSTEM ENTITIES
# =============================================================================

try:
    from .system import ErrorLog  # Removed trailing comma
    from .system import (  # Only import what actually exists; ProcessingStatistics,        # This is causing the error; ProcessingPerformanceLog,    # Comment out if doesn't exist; DatabaseBackup,              # Comment out if doesn't exist
        SystemConfig,
        SystemEvent,
    )

    _SYSTEM_AVAILABLE = True
except ImportError as e:
    print(f"⚠️ Warning: Could not import system entities: {e}")

    # Create placeholder classes
    class SystemEvent:
        pass

    class SystemConfig:
        pass

    class ErrorLog:
        pass

    _SYSTEM_AVAILABLE = False

# =============================================================================
# MONITORING ENTITIES
# =============================================================================

try:
    from .monitoring import AlertHistory  # Removed trailing comma
    from .monitoring import (  # Only import what actually exists; ProcessingMetrics,     # This is causing the error; MonitoringDashboard,   # Comment out if doesn't exist; SystemHealthCheck,     # Comment out if doesn't exist
        AlertRule,
        PerformanceMetric,
    )

    _MONITORING_AVAILABLE = True
except ImportError as e:
    print(f"⚠️ Warning: Could not import monitoring entities: {e}")

    # Create placeholder classes
    class PerformanceMetric:
        pass

    class AlertRule:
        pass

    class AlertHistory:
        pass

    _MONITORING_AVAILABLE = False

# =============================================================================
# RESPONSE AND RESULT ENTITIES
# =============================================================================

try:
    from .responses import ProcessingResult  # Removed trailing comma
    from .responses import (  # Only import what actually exists; ValidationResult,   # This is causing the error; OperationResult,    # Comment out if doesn't exist; BatchResult,        # Comment out if doesn't exist
        APIResponse,
    )

    _RESPONSES_AVAILABLE = True
except ImportError as e:
    print(f"⚠️ Warning: Could not import response entities: {e}")

    # Create placeholder classes
    class APIResponse:
        pass

    class ProcessingResult:
        pass

    _RESPONSES_AVAILABLE = False

# =============================================================================
# UTILITY ENTITIES
# =============================================================================

try:
    # Only import what actually exists - utils file might not exist
    # All utils imports are currently commented out
    # from .utils import EntityTracker, DataValidator, EntityMapper, CacheManager
    _UTILS_AVAILABLE = False  # Set to False since nothing is imported
except ImportError as e:
    # Utils file might not exist at all
    _UTILS_AVAILABLE = False

# =============================================================================
# EXPORT DEFINITIONS - ONLY EXPORT WHAT EXISTS
# =============================================================================

# Define what gets exported - only include what actually exists
__all__ = []

# Add available entities
if _BASE_AVAILABLE:
    __all__.extend(["BaseEntity"])

if _ENUMS_AVAILABLE:
    __all__.extend(
        [
            "ProcessingStatus",
            "SyncStatus",
            "LogLevel",
            "PoolType",
            "AlertRuleType",
            "AlertStatus",
            "APIProvider",
        ]
    )

if _TOKENS_AVAILABLE:
    __all__.extend(["Token", "TokenImage", "LiveCoinWatchData"])

if _POOLS_AVAILABLE:
    __all__.extend(["Pool"])

if _SYSTEM_AVAILABLE:
    __all__.extend(["SystemEvent", "SystemConfig", "ErrorLog"])

if _MONITORING_AVAILABLE:
    __all__.extend(["PerformanceMetric", "AlertRule", "AlertHistory"])

if _RESPONSES_AVAILABLE:
    __all__.extend(["APIResponse", "ProcessingResult"])

# =============================================================================
# MODULE INFORMATION
# =============================================================================


def get_available_entities():
    """Get a list of successfully imported entity categories."""
    return {
        "base": _BASE_AVAILABLE,
        "enums": _ENUMS_AVAILABLE,
        "tokens": _TOKENS_AVAILABLE,
        "pools": _POOLS_AVAILABLE,
        "system": _SYSTEM_AVAILABLE,
        "monitoring": _MONITORING_AVAILABLE,
        "responses": _RESPONSES_AVAILABLE,
        "utils": _UTILS_AVAILABLE,
    }


def get_entity_count():
    """Get count of successfully loaded entities."""
    return len(__all__)


# =============================================================================
# VERSION AND METADATA
# =============================================================================

__version__ = "2.1.0"
__author__ = "DexSwapX Team"
__license__ = "MIT"
