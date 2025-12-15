# =============================================================================
# src/dexswapx/database/mysql/manager.py (Updated)
# =============================================================================
"""
MySQL Database Manager - Complete Implementation
===========================================
Complete MySQL implementation with runner-specific optimizations.
"""

import logging
import os
from ..connection.pool import ConnectionPool
from ..connection.session import SessionManager, SessionContext
from .executor import MySQLQueryExecutor

from typing import Dict, Any, List, Tuple, Optional

try:
    import pymysql
    import pymysql.cursors
except ImportError:
    pymysql = None

from dexswapx.database.interfaces.database_interface import DatabaseInterface, QueryResult, BatchResult
from ..config import DatabaseConfig
from ..exceptions import DatabaseError, QueryExecutionError

class MySQLDatabaseManager(DatabaseInterface):
    """Complete MySQL database manager with runner-specific optimizations."""
    
    def __init__(self, config: DatabaseConfig, runner_name: str = 'default'):
        """Initialize MySQL manager with runner-specific optimizations."""
        if pymysql is None:
            raise DatabaseError("PyMySQL is required but not installed")
            
        self.config = config
        self.runner_name = runner_name
        self.logger = logging.getLogger(f"{__name__}.{runner_name}")
        
        # Simple connection management
        self._connection = None
        self._closed = False
        
        self.logger.info(f"Initialized MySQL manager for runner: {runner_name}")
        # build pool + session + executor
        self._pool = ConnectionPool(
            host=self.config.host, port=self.config.port, user=self.config.user,
            password=self.config.password, database=self.config.database,
            charset=self.config.charset, autocommit=self.config.autocommit,
            min_size=self.config.min_connections, max_size=self.config.max_connections,
            connect_timeout=self.config.connection_timeout
        )
        self._session = SessionManager(SessionContext(runner_name))
        
        class _SimpleConfigAdapter:
            def __init__(self, mapping: Dict[str, str]): self._m = mapping
            def get(self, key: str, default=None): return self._m.get(key, default)
            def get_int(self, key: str, default=None):
                v = self._m.get(key)
                try:
                    return int(v) if v is not None else default
                except Exception:
                    return default
        
        dd_map = self.get_system_config()  # includes dd_environment_effective
        self.executor = MySQLQueryExecutor(self._pool,
                                           config=_SimpleConfigAdapter(dd_map),
                                           runner_name=runner_name)
        self.executor.session_manager = self._session
        self.executor._owner = self
        self.logger.info("Executor initialized for env=%s", dd_map.get("dd_environment_effective", "production"))    
    
    def get_connection(self):
        """Get database connection."""
        if not self._connection or self._closed:
            self._connection = pymysql.connect(
                host=self.config.host,
                port=self.config.port,
                user=self.config.user,
                password=self.config.password,
                database=self.config.database,
                charset=self.config.charset,
                autocommit=self.config.autocommit,
                cursorclass=pymysql.cursors.DictCursor
            )
        return self._connection

    def get_system_config(self) -> Dict[str, str]:
        """
        Return SystemConfig as a dict: {ConfigKey: ConfigValue} with an active
        environment resolved from SystemConfig (dd_environment) or .env ENVIRONMENT.
    
        Resolution order for active environment:
            dd_environment (SystemConfig) -> ENVIRONMENT (.env) -> "production"
        """
        sql = """
            SELECT ScConfigKey, ScConfigValue
            FROM SystemConfig
        """
        try:
            cfg: Dict[str, str] = {}
            res = self.execute_query(sql)  # use manager's query method
            rows = res.rows if hasattr(res, "rows") else []
    
            for r in rows:
                key = (r.get("ScConfigKey") or "").strip()
                val = r.get("ScConfigValue")
                if key:
                    cfg[key] = val
    
            # Resolve active environment (prefer SystemConfig)
            sc_env = (cfg.get("dd_environment") or "").strip()
            env_env = (os.getenv("ENVIRONMENT") or "").strip()
            active_env = sc_env or env_env or "production"
            cfg["dd_environment_effective"] = active_env
    
            if sc_env and env_env and sc_env != env_env:
                self.logger.warning(
                    "Environment mismatch: dd_environment='%s' vs .env ENVIRONMENT='%s' (using '%s')",
                    sc_env, env_env, active_env
                )
            else:
                self.logger.info("Active environment resolved: %s", active_env)
    
            self.logger.debug("Loaded %s config entries from SystemConfig", len(cfg))
            return cfg
        except Exception as e:
            self.logger.error("Failed to load SystemConfig: %s", e)
            return {"dd_environment_effective": (os.getenv("ENVIRONMENT") or "production")}
    
    # Connection Management
    def test_connection(self) -> bool:
        """Test database connectivity."""
        try:
            conn = self.get_connection()
            with conn.cursor() as cursor:
                cursor.execute("SELECT 1 AS n")
                result = cursor.fetchone()
                return result is not None and (result.get('n')==1 or list(result.values())[0]==1)
        except Exception as e:
            self.logger.error(f"Connection test failed: {e}")
            return False
    
    def close(self) -> None:
        """Close database connections and cleanup resources."""
        if self._connection:
            try:
                self._connection.close()
            except Exception:
                pass
        self._closed = True
        self.logger.info(f"Closed MySQL manager for runner: {self.runner_name}")
    
    def get_connection_info(self) -> Dict[str, Any]:
        """Get current connection status and statistics."""
        return {
            'runner_name': self.runner_name,
            'host': self.config.host,
            'port': self.config.port,
            'database': self.config.database,
            'closed': self._closed
        }
    
    # Query Execution
    def execute_query(self, sql: str, params: Optional[Tuple] = None, 
                     commit: bool = False) -> QueryResult:
        """Execute SELECT query."""
        import time
        start_time = time.perf_counter()
        
        try:
            conn = self.get_connection()
            with conn.cursor() as cursor:
                cursor.execute(sql, params or ())
                rows = cursor.fetchall()
                row_count = len(rows) if rows else 0
                
                if commit:
                    conn.commit()
                
                execution_time = (time.perf_counter() - start_time) * 1000
                
                return QueryResult(
                    rows=rows or [],
                    row_count=row_count,
                    execution_time_ms=execution_time,
                    affected_rows=row_count
                )
        except Exception as e:
            raise QueryExecutionError(f"Query execution failed: {e}", sql=sql, params=params) from e
    
    def execute_non_query(self, sql: str, params: Optional[Tuple] = None) -> int:
        """Execute INSERT/UPDATE/DELETE."""
        try:
            conn = self.get_connection()
            with conn.cursor() as cursor:
                cursor.execute(sql, params or ())
                affected_rows = cursor.rowcount
                conn.commit()
                return affected_rows
        except Exception as e:
            raise QueryExecutionError(f"Non-query execution failed: {e}", sql=sql, params=params) from e
    
    def execute_many(self, sql: str, params_list: List[Tuple], 
                    commit: bool = False) -> BatchResult:
        """Execute batch operations."""
        import time
        start_time = time.perf_counter()
        total_rows = len(params_list)
        
        try:
            conn = self.get_connection()
            with conn.cursor() as cursor:
                cursor.executemany(sql, params_list)
                affected_rows = cursor.rowcount
                
                if commit:
                    conn.commit()
                
                execution_time = (time.perf_counter() - start_time) * 1000
                
                return BatchResult(
                    total_rows=total_rows,
                    successful_rows=affected_rows,
                    failed_rows=total_rows - affected_rows,
                    execution_time_ms=execution_time,
                    errors=[]
                )
        except Exception as e:
            execution_time = (time.perf_counter() - start_time) * 1000
            return BatchResult(
                total_rows=total_rows,
                successful_rows=0,
                failed_rows=total_rows,
                execution_time_ms=execution_time,
                errors=[str(e)]
            )
    
    def execute_stored_procedure(self, proc_name: str, 
                               args: Tuple = ()) -> QueryResult:
        """Execute stored procedure."""
        sql = f"CALL {proc_name}({', '.join(['%s'] * len(args))})"
        return self.execute_query(sql, args, commit=False)
    
    # CRUD Operations
    def insert_row(self, table: str, data: Dict[str, Any]) -> int:
        """Insert single row."""
        if not data:
            raise ValueError("insert_row: 'data' cannot be empty.")
        
        # Table validation
        allowed_tables = {
            "Tokens", "Pools", "TokenPriceHistory", "PoolPriceHistory", 
            "PoolLinks", "PoolImages", "Wallets", "Transactions"
        }
        if table not in allowed_tables:
            raise ValueError(f"Table {table!r} is not allowed for CRUD operations.")
        
        columns = list(data.keys())
        placeholders = ", ".join(["%s"] * len(columns))
        column_list = ", ".join(f"`{c}`" for c in columns)
        
        sql = f"INSERT INTO `{table}` ({column_list}) VALUES ({placeholders})"
        values = tuple(data[c] for c in columns)
        
        affected_rows = self.execute_non_query(sql, values)
        
        # Get last insert ID
        try:
            result = self.execute_query("SELECT LAST_INSERT_ID() as id")
            return int(result.rows[0]['id']) if result.rows else 0
        except Exception:
            return affected_rows
    
    def update_row(self, table: str, where: Dict[str, Any], 
                  data: Dict[str, Any]) -> int:
        """Update rows."""
        if not data:
            return 0
        
        set_columns = list(data.keys())
        where_columns = list(where.keys())
        
        set_clause = ", ".join(f"`{c}`=%s" for c in set_columns)
        where_clause = " AND ".join(f"`{c}`=%s" for c in where_columns)
        
        sql = f"UPDATE `{table}` SET {set_clause} WHERE {where_clause}"
        params = tuple(data[c] for c in set_columns) + tuple(where[c] for c in where_columns)
        
        return self.execute_non_query(sql, params)
    
    def upsert_row(self, table: str, data: Dict[str, Any], 
                  update_keys: Optional[List[str]] = None) -> int:
        """Insert or update row."""
        if not data:
            raise ValueError("upsert_row: 'data' cannot be empty.")
        
        columns = list(data.keys())
        placeholders = ", ".join(["%s"] * len(columns))
        column_list = ", ".join(f"`{c}`" for c in columns)
        
        if update_keys is None:
            update_keys = [k for k in columns if not k.endswith('Id')]
        
        update_clause = ", ".join(f"`{k}`=VALUES(`{k}`)" for k in update_keys if k in columns)
        
        sql = f"""
            INSERT INTO `{table}` ({column_list}) 
            VALUES ({placeholders})
            ON DUPLICATE KEY UPDATE {update_clause}
        """
        
        values = tuple(data[c] for c in columns)
        return self.execute_non_query(sql, values)
    
    def delete_rows(self, table: str, where: Dict[str, Any]) -> int:
        """Delete rows."""
        if not where:
            raise ValueError("delete_rows: WHERE conditions required for safety")
        
        where_conditions = []
        params = []
        
        for key, value in where.items():
            where_conditions.append(f"`{key}` = %s")
            params.append(value)
        
        where_clause = " AND ".join(where_conditions)
        sql = f"DELETE FROM `{table}` WHERE {where_clause}"
        
        return self.execute_non_query(sql, tuple(params))
    
    def select_rows(self, table: str, where: Optional[Dict[str, Any]] = None, 
                   columns: Optional[List[str]] = None, 
                   limit: Optional[int] = None) -> List[Dict[str, Any]]:
        """Select rows."""
        if columns:
            column_list = ", ".join(f"`{c}`" for c in columns)
        else:
            column_list = "*"
        
        sql = f"SELECT {column_list} FROM `{table}`"
        params = []
        
        if where:
            where_conditions = []
            for key, value in where.items():
                where_conditions.append(f"`{key}` = %s")
                params.append(value)
            sql += " WHERE " + " AND ".join(where_conditions)
        
        if limit:
            sql += f" LIMIT {int(limit)}"
        
        result = self.execute_query(sql, tuple(params) if params else None)
        return result.rows
    
    # Schema Operations
    def check_table_exists(self, table_name: str, schema: Optional[str] = None) -> bool:
        """Check if table exists."""
        schema = schema or self.config.database
        sql = """
            SELECT 1 FROM information_schema.tables 
            WHERE table_schema = %s AND table_name = %s
        """
        result = self.execute_query(sql, (schema, table_name))
        return len(result.rows) > 0
    
    def check_column_exists(self, table: str, column: str) -> bool:
        """Check if column exists in table."""
        sql = """
            SELECT 1 FROM information_schema.columns 
            WHERE table_schema = DATABASE() 
            AND table_name = %s AND column_name = %s
        """
        result = self.execute_query(sql, (table, column))
        return len(result.rows) > 0
    
    # Session Management
    def set_session_context(self, runner_name: str, run_id: Optional[str] = None) -> None:
        """Set session context variables."""
        try:
            conn = self.get_connection()
            with conn.cursor() as cursor:
                cursor.execute("SET @PplRunnerName = %s", (runner_name,))
                cursor.execute("SET @PplRunId = %s", (run_id or '',))
        except Exception as e:
            self.logger.warning(f"Failed to set session context: {e}")
    
    def clear_session_context(self) -> None:
        """Clear session context variables."""
        try:
            conn = self.get_connection()
            with conn.cursor() as cursor:
                cursor.execute("SET @PplRunnerName = NULL")
                cursor.execute("SET @PplRunId = NULL")
        except Exception as e:
            self.logger.warning(f"Failed to clear session context: {e}")
    
    # Health & Monitoring
    def get_health_status(self) -> Dict[str, Any]:
        """Get current health status."""
        try:
            is_connected = self.test_connection()
            return {
                'status': 'healthy' if is_connected else 'unhealthy',
                'connected': is_connected,
                'runner_name': self.runner_name
            }
        except Exception as e:
            return {
                'status': 'error',
                'connected': False,
                'runner_name': self.runner_name,
                'error': str(e)
            }
    
    def get_metrics(self) -> Dict[str, Any]:
        """Get current performance metrics."""
        return {
            'runner_name': self.runner_name,
            'queries_executed': 0,
            'avg_query_time': 0.0,
            'connections_active': 1 if not self._closed else 0
        }

