# =============================================================================
# src/dexswapx/database/__init__.py
# =============================================================================
from dexswapx.database.interfaces.database_interface import (
    BatchResult,
    DatabaseInterface,
    QueryResult,
)

from .config import DatabaseConfig
from .exceptions import (
    ConfigurationError,
    ConnectionPoolError,
    DatabaseError,
    HealthCheckError,
    QueryExecutionError,
    TransactionError,
    ValidationError,
)

# Re-export factory singletons so callers can do: from dexswapx.database
# import get_database_manager
from .factory import DatabaseFactory, get_database_manager, reset_database_manager

# Version and metadata
__version__ = "2.0.0"
__all__ = [
    # Factory and main access
    "DatabaseFactory",
    "get_database_manager",
    "reset_database_manager",
    # Interfaces and types
    "DatabaseInterface",
    "QueryResult",
    "BatchResult",
    # Configuration
    "DatabaseConfig",
    # Exceptions
    "DatabaseError",
    "ConnectionPoolError",
    "QueryExecutionError",
    "ConfigurationError",
    "ValidationError",
    "TransactionError",
    "HealthCheckError",
]
