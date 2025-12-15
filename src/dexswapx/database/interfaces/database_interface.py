from abc import ABC, abstractmethod
from typing import List, Dict, Any, Optional, Tuple
from dataclasses import dataclass

@dataclass
class QueryResult:
    """Standardized query result container."""
    rows: List[Dict[str, Any]]
    row_count: int
    execution_time_ms: float
    last_insert_id: Optional[int] = None
    affected_rows: int = 0
    
    @property
    def success(self) -> bool:
        """Check if query was successful."""
        return self.row_count >= 0

@dataclass  
class BatchResult:
    """Result container for batch operations."""
    total_rows: int
    successful_rows: int
    failed_rows: int
    execution_time_ms: float
    errors: List[str]

class DatabaseInterface(ABC):
    """
    Abstract interface for all database operations.
    Defines contract that all database implementations must follow.
    """
    
    # Connection Management
    @abstractmethod
    def test_connection(self) -> bool:
        """Test database connectivity."""
        pass
        
    @abstractmethod
    def close(self) -> None:
        """Close database connections and cleanup resources."""
        pass
    
    @abstractmethod
    def get_connection_info(self) -> Dict[str, Any]:
        """Get current connection status and statistics."""
        pass
    
    # Query Execution
    @abstractmethod
    def execute_query(self, sql: str, params: Optional[Tuple] = None, 
                     commit: bool = False) -> QueryResult:
        """Execute SELECT query and return results."""
        pass
        
    @abstractmethod
    def execute_non_query(self, sql: str, params: Optional[Tuple] = None) -> int:
        """Execute INSERT/UPDATE/DELETE and return affected rows."""
        pass
        
    @abstractmethod
    def execute_many(self, sql: str, params_list: List[Tuple], 
                    commit: bool = False) -> BatchResult:
        """Execute batch operations."""
        pass
        
    @abstractmethod
    def execute_stored_procedure(self, proc_name: str, 
                               args: Tuple = ()) -> QueryResult:
        """Execute stored procedure."""
        pass
    
    # CRUD Operations
    @abstractmethod
    def insert_row(self, table: str, data: Dict[str, Any]) -> int:
        """Insert single row and return last insert ID."""
        pass
        
    @abstractmethod
    def update_row(self, table: str, where: Dict[str, Any], 
                  data: Dict[str, Any]) -> int:
        """Update rows matching criteria."""
        pass
        
    @abstractmethod
    def upsert_row(self, table: str, data: Dict[str, Any], 
                  update_keys: Optional[List[str]] = None) -> int:
        """Insert or update row."""
        pass
        
    @abstractmethod
    def delete_rows(self, table: str, where: Dict[str, Any]) -> int:
        """Delete rows matching criteria."""
        pass
        
    @abstractmethod
    def select_rows(self, table: str, where: Optional[Dict[str, Any]] = None, 
                   columns: Optional[List[str]] = None, 
                   limit: Optional[int] = None) -> List[Dict[str, Any]]:
        """Select rows with optional filtering."""
        pass
    
    # Schema Operations
    @abstractmethod
    def check_table_exists(self, table_name: str, schema: Optional[str] = None) -> bool:
        """Check if table exists."""
        pass
        
    @abstractmethod
    def check_column_exists(self, table: str, column: str) -> bool:
        """Check if column exists in table."""
        pass
    
    # Session Management
    @abstractmethod
    def set_session_context(self, runner_name: str, run_id: Optional[str] = None) -> None:
        """Set session context for all operations."""
        pass
        
    @abstractmethod
    def clear_session_context(self) -> None:
        """Clear current session context."""
        pass
    
    # Health & Monitoring
    @abstractmethod
    def get_health_status(self) -> Dict[str, Any]:
        """Get current health status."""
        pass
        
    @abstractmethod
    def get_metrics(self) -> Dict[str, Any]:
        """Get current performance metrics."""
        pass
