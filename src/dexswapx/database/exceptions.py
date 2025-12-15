
# =============================================================================
# src/database/exceptions.py
# =============================================================================
from datetime import datetime, timezone
from typing import Optional, Tuple, Any

class DatabaseError(Exception):
    """Base exception for all database errors."""
    
    def __init__(self, message: str, error_code: str = None, 
                 original_error: Exception = None):
        super().__init__(message)
        self.error_code = error_code
        self.original_error = original_error
        self.timestamp = datetime.now(timezone.utc)
        
    def __str__(self) -> str:
        base = super().__str__()
        if self.error_code:
            return f"[{self.error_code}] {base}"
        return base

class ConnectionPoolError(DatabaseError):
    """Exception related to connection pool operations."""
    pass

class QueryExecutionError(DatabaseError):
    """Exception during query execution."""
    
    def __init__(self, message, sql=None, params=None):
        super().__init__(message)
        self.sql = sql
        self.params = params

class ConfigurationError(DatabaseError):
    """Exception related to database configuration."""
    pass

class ValidationError(DatabaseError):
    """Exception during data validation."""
    pass

class TransactionError(DatabaseError):
    """Exception during transaction operations."""
    pass

class HealthCheckError(DatabaseError):
    """Exception during health check operations."""
    pass
