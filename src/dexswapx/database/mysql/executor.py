# =============================================================================
# src/dexswapx/database/mysql/executor.py
# =============================================================================
"""
MySQL Query Executor with Retry Logic and Runner-Specific Optimizations
======================================================================
Handles all SQL query execution with retry logic, timeout management,
and runner-specific performance optimizations.
"""

import logging
import random
import time
from contextlib import contextmanager
from dataclasses import dataclass
from typing import Any, Callable, Dict, List, Optional, Tuple, TypeVar

try:
    import pymysql
except ImportError:
    pymysql = None

from dexswapx.database.interfaces.database_interface import BatchResult, QueryResult

from ..exceptions import QueryExecutionError

T = TypeVar("T")

ER_LOCK_DEADLOCK = 1213
ER_LOCK_WAIT_TIMEOUT = 1205
ER_QUERY_INTERRUPTED = 1317
ER_CONNECTION_KILLED = 1927
ER_SERVER_SHUTDOWN = 1053
ER_LOST_CONNECTION = 2013
ER_SERVER_GONE_AWAY = 2006  # NEW

RETRYABLE_MYSQL_ERRORS = {
    ER_LOCK_DEADLOCK,
    ER_LOCK_WAIT_TIMEOUT,
    ER_QUERY_INTERRUPTED,
    ER_CONNECTION_KILLED,
    ER_SERVER_SHUTDOWN,
    ER_LOST_CONNECTION,
    ER_SERVER_GONE_AWAY,
}


@dataclass
class QueryOptimization:
    batch_size: int = 1000
    connection_timeout: float = 30.0
    query_timeout: float = 30.0
    retry_count: int = 5
    backoff_base_ms: int = 200
    backoff_max_ms: int = 2000
    jitter_ms: int = 100
    innodb_lock_wait_timeout_s: int = 30
    client_read_timeout_s: int = 60
    client_write_timeout_s: int = 60
    batch_chunk_size: int = 1000
    use_prepared_statements: bool = False
    enable_query_cache: bool = True
    connection_pool_size: int = 10

    @classmethod
    def from_dd_config(cls, config):
        def i(key, default):
            v = config.get_int(f"dd_{key}", None)
            return default if v is None else int(v)

        def f(key, default):
            v = config.get(f"dd_{key}", None)
            if v is None:
                return default
            try:
                return float(v)
            except Exception:
                return default

        return cls(
            retry_count=i("retry_count", 5),
            backoff_base_ms=i("backoff_base_ms", 200),
            backoff_max_ms=i("backoff_max_ms", 2000),
            jitter_ms=i("backoff_jitter_ms", 100),
            query_timeout=f("query_timeout_s", 30.0),
            innodb_lock_wait_timeout_s=i("innodb_lock_wait_s", 30),
            client_read_timeout_s=i("client_read_timeout_s", 60),
            client_write_timeout_s=i("client_write_timeout_s", 60),
            batch_chunk_size=i("batch_chunk_size", 1000),
            connection_pool_size=i("connection_pool_size", 10),
        )


class DeadlockError(Exception):
    """Raised after exhausting retries on ER_LOCK_DEADLOCK (1213)."""


class LockTimeoutError(Exception):
    """Raised after exhausting retries on ER_LOCK_WAIT_TIMEOUT (1205)."""


class TransientMySQLError(Exception):
    """Raised after exhausting retries on other transient MySQL errors."""


def _get_mysql_error_code(err: Exception) -> int | None:
    if pymysql is None:
        return None
    if not isinstance(err, pymysql.err.OperationalError):
        return None
    args = getattr(err, "args", ())
    if not args:
        return None
    try:
        return int(args[0])
    except (ValueError, TypeError):
        return None


def _is_retryable_mysql_error(err: Exception) -> bool:
    code = _get_mysql_error_code(err)
    return code in RETRYABLE_MYSQL_ERRORS


class MySQLQueryExecutor:
    """
    Handles SQL query execution with runner-specific optimizations.
    """

    def __init__(self, connection_manager, config=None, runner_name: str = "default", logger=None):
        """Initialize query executor with global dd_* optimizations from SystemConfig."""
        self.connection_manager = connection_manager
        self.runner_name = runner_name
        self.logger = logger or logging.getLogger(f"{__name__}.{runner_name}")
        self.pool = connection_manager

        # Metrics (kept as-is)
        self.query_count = 0
        self.total_execution_time = 0.0
        self.error_count = 0

        # Exception aliases (optional but harmless to keep)
        self.DeadlockError = DeadlockError
        self.LockTimeoutError = LockTimeoutError
        self.TransientMySQLError = TransientMySQLError

        # Load global defaults from SystemConfig (dd_*) or fall back to code
        # defaults
        if config is not None:
            self.optimization = QueryOptimization.from_dd_config(config)
            self._log_effective_db_knobs()
        else:
            self.optimization = QueryOptimization()

    def _log_effective_db_knobs(self):
        try:
            self.logger.info(
                "DB(dd_) retry=%s base_ms=%s max_ms=%s jitter_ms=%s q_to=%ss lock_wait=%ss read_to=%ss write_to=%ss chunk=%s pool=%s",
                self.optimization.retry_count,
                self.optimization.backoff_base_ms,
                self.optimization.backoff_max_ms,
                self.optimization.jitter_ms,
                self.optimization.query_timeout,
                self.optimization.innodb_lock_wait_timeout_s,
                self.optimization.client_read_timeout_s,
                self.optimization.client_write_timeout_s,
                self.optimization.batch_chunk_size,
                self.optimization.connection_pool_size,
            )
        except Exception:
            pass

    def fetch_value(self, sql: str, params: tuple | None = None):
        """
        Compatibility shim: return the first column of the first row, or None.
        """
        res = self.execute_query(sql, params)
        if not res or not getattr(res, "rows", None):
            return None
        row0 = res.rows[0]
        # Return the first value regardless of column name
        return next(iter(row0.values())) if isinstance(row0, dict) else row0[0]

    def execute_query(
        self, sql: str, params: Optional[Tuple] = None, commit: bool = False
    ) -> QueryResult:
        """Execute SELECT query with dd_* timeouts and retry logic."""
        start_time = time.perf_counter()
        sql_to_run = self._maybe_add_select_timeout(sql)

        def _execute():
            with self.connection() as conn:  # ensures _apply_session_timeouts is called
                if hasattr(self, "session_manager") and self.session_manager:
                    try:
                        self.session_manager.apply(conn)
                    except Exception:
                        pass
                with conn.cursor() as cursor:
                    cursor.execute(sql_to_run, params or ())
                    rows = cursor.fetchall()
                    row_count = len(rows) if rows else 0

                    if commit and hasattr(conn, "commit"):
                        conn.commit()

                    return QueryResult(
                        rows=rows or [],
                        row_count=row_count,
                        execution_time_ms=(time.perf_counter() - start_time) * 1000,
                        affected_rows=row_count,
                    )

        try:
            result = self._execute_with_retry(
                _execute, max_retries=self.optimization.retry_count, operation_name="execute_query"
            )
            self._update_metrics(result.execution_time_ms)
            return result
        except Exception as e:
            self.error_count += 1
            self.logger.error(f"Query failed for {self.runner_name}: {sql[:200]}... Error: {e}")
            raise QueryExecutionError(f"Query execution failed: {e}", sql=sql, params=params) from e

    def execute_non_query(self, sql: str, params: Optional[Tuple] = None) -> int:
        """Execute INSERT/UPDATE/DELETE with dd_* session timeouts and retry logic."""
        start_time = time.perf_counter()

        def _execute():
            with self.connection() as conn:
                if hasattr(self, "session_manager") and self.session_manager:
                    try:
                        self.session_manager.apply(conn)
                    except Exception:
                        pass
                with conn.cursor() as cursor:
                    cursor.execute(sql, params or ())
                    affected_rows = cursor.rowcount
                    if hasattr(conn, "commit"):
                        conn.commit()
                    return affected_rows

        try:
            result = self._execute_with_retry(
                _execute,
                max_retries=self.optimization.retry_count,
                operation_name="execute_non_query",
            )
            self._update_metrics((time.perf_counter() - start_time) * 1000)
            return result
        except Exception as e:
            self.error_count += 1
            code = _get_mysql_error_code(e)
            self.logger.error(
                f"Non-query failed ({self.runner_name}) code={code}: {sql[:200]}... Error: {e}"
            )
            raise QueryExecutionError(
                f"Non-query execution failed: {e}", sql=sql, params=params
            ) from e

    def execute_many(self, sql: str, params_list: List[Tuple], commit: bool = False) -> BatchResult:
        """Execute batch operations using dd_* chunk size with retries per chunk."""
        start_time = time.perf_counter()
        total_rows = len(params_list)
        if total_rows == 0:
            return BatchResult(
                total_rows=0, successful_rows=0, failed_rows=0, execution_time_ms=0.0, errors=[]
            )

        successful_rows = 0
        errors = []
        chunk = max(1, int(self.optimization.batch_chunk_size))

        def _execute_batch(batch_params):
            with self.connection() as conn:
                if hasattr(self, "session_manager") and self.session_manager:
                    try:
                        self.session_manager.apply(conn)
                    except Exception:
                        pass
                with conn.cursor() as cursor:
                    cursor.executemany(sql, batch_params)
                    affected = cursor.rowcount
                    if commit:
                        conn.commit()
                    return affected

        for i in range(0, total_rows, chunk):
            batch = params_list[i : i + chunk]
            try:
                affected = self._execute_with_retry(
                    lambda: _execute_batch(batch),
                    max_retries=self.optimization.retry_count,
                    operation_name="executemany",
                )
                successful_rows += affected
            except Exception as e:
                code = _get_mysql_error_code(e)
                idx = i // chunk
                msg = (
                    f"Batch {idx}: code={code} err={e}"
                    if code is not None
                    else f"Batch {idx}: err={e}"
                )
                errors.append(msg)

        execution_time = (time.perf_counter() - start_time) * 1000
        self._update_metrics(execution_time)
        return BatchResult(
            total_rows=total_rows,
            successful_rows=successful_rows,
            failed_rows=len(errors),
            execution_time_ms=execution_time,
            errors=errors,
        )

    def _apply_session_timeouts(self, conn):
        """Apply session/client timeouts from dd_* knobs to this connection."""
        try:
            if hasattr(conn, "read_timeout"):
                conn.read_timeout = self.optimization.client_read_timeout_s
            if hasattr(conn, "write_timeout"):
                conn.write_timeout = self.optimization.client_write_timeout_s
            with conn.cursor() as cur:
                cur.execute(
                    "SET SESSION innodb_lock_wait_timeout = %s",
                    (self.optimization.innodb_lock_wait_timeout_s,),
                )
        except Exception as e:
            # Not fatal; keep noise low
            self.logger.debug(f"[{self.runner_name}] skip session timeout setup: {e}")

    def _maybe_add_select_timeout(self, sql: str) -> str:
        s = sql.lstrip().lower()
        if not s.startswith("select"):
            return sql
        ms = int(float(self.optimization.query_timeout) * 1000)
        if "max_execution_time" in s:
            return sql
        return f"/*+ MAX_EXECUTION_TIME({ms}) */ {sql}"

    def _execute_with_retry(
        self,
        operation: Callable[[], T],
        max_retries: int | None = None,
        *,
        operation_name: str = "db_operation",
    ) -> T:
        """
        Execute the provided database operation with bounded exponential backoff
        using dd_* knobs. Retries only on transient MySQL OperationalError codes.
        """
        if max_retries is None:
            max_retries = self.optimization.retry_count

        base = self.optimization.backoff_base_ms / 1000.0
        cap = self.optimization.backoff_max_ms / 1000.0
        jit = self.optimization.jitter_ms / 1000.0

        last_error: Exception | None = None
        start_time = time.monotonic()

        for attempt in range(max_retries + 1):
            try:
                result = operation()
                if attempt > 0 and getattr(self, "metrics", None):
                    elapsed = time.monotonic() - start_time
                    self.metrics.increment(
                        "retry_success", attempt, tags={"operation": operation_name}
                    )
                    self.metrics.timing(
                        "retry_duration",
                        elapsed,
                        tags={"operation": operation_name, "attempts": attempt + 1},
                    )
                return result

            except Exception as e:
                if isinstance(e, (KeyboardInterrupt, SystemExit)):
                    raise
                last_error = e
                code = _get_mysql_error_code(e)

                if not _is_retryable_mysql_error(e):
                    self.logger.debug(
                        f"[{self.runner_name}] {operation_name}: non-retryable {type(e).__name__}"
                    )
                    raise

                if attempt < max_retries:
                    # classic capped exponential + jitter
                    delay = min((2**attempt) * base, cap) + random.uniform(0.0, jit)
                    self.logger.debug(
                        f"[{self.runner_name}] {operation_name}: retryable MySQL {code} "
                        f"(attempt {attempt + 1}/{max_retries + 1}); sleeping {delay:.3f}s",
                        extra={
                            "operation": operation_name,
                            "error_code": code,
                            "attempt": attempt + 1,
                            "max_attempts": max_retries + 1,
                            "delay_sec": delay,
                        },
                    )
                    if getattr(self, "metrics", None):
                        self.metrics.increment(
                            "retry_attempt",
                            tags={
                                "operation": operation_name,
                                "error_code": code,
                                "attempt": attempt + 1,
                            },
                        )
                    time.sleep(delay)
                    continue

                # Exhausted
                elapsed = time.monotonic() - start_time
                self.logger.warning(
                    f"[{self.runner_name}] {operation_name}: exhausted {max_retries} retries "
                    f"({max_retries + 1} attempts) after {elapsed:.1f}s on MySQL {code}",
                    extra={
                        "operation": operation_name,
                        "error_code": code,
                        "total_attempts": max_retries + 1,
                        "total_duration": elapsed,
                    },
                )
                if getattr(self, "metrics", None):
                    self.metrics.increment(
                        "retry_exhausted", tags={"operation": operation_name, "error_code": code}
                    )
                    self.metrics.timing(
                        "retry_total_duration",
                        elapsed,
                        tags={"operation": operation_name, "outcome": "exhausted"},
                    )

                if pymysql is not None and isinstance(e, pymysql.err.OperationalError):
                    msg = e.args[1] if len(e.args) > 1 else str(e)
                else:
                    msg = str(e)
                if code == ER_LOCK_DEADLOCK:
                    raise DeadlockError(
                        f"{operation_name}: deadlock (1213) after {max_retries + 1} attempts — {msg}"
                    ) from e
                if code == ER_LOCK_WAIT_TIMEOUT:
                    raise LockTimeoutError(
                        f"{operation_name}: lock wait timeout (1205) after {max_retries + 1} attempts — {msg}"
                    ) from e
                raise TransientMySQLError(
                    f"{operation_name}: transient MySQL {code} after {max_retries + 1} attempts — {msg}"
                ) from e

        # Shouldn't reach
        raise last_error  # type: ignore[unreachable]

    def _update_metrics(self, execution_time_ms: float):
        """Update performance metrics."""
        self.query_count += 1
        self.total_execution_time += execution_time_ms

    def get_performance_stats(self) -> Dict[str, Any]:
        """Get runner-specific performance statistics."""
        avg_time = self.total_execution_time / max(self.query_count, 1)
        return {
            "runner_name": self.runner_name,
            "query_count": self.query_count,
            "total_execution_time_ms": self.total_execution_time,
            "avg_execution_time_ms": avg_time,
            "error_count": self.error_count,
            "error_rate": self.error_count / max(self.query_count, 1),
            "optimization_profile": {
                "batch_size": self.optimization.batch_size,
                "query_timeout": self.optimization.query_timeout,
                "retry_count": self.optimization.retry_count,
                "pool_size": self.optimization.connection_pool_size,
            },
        }

    @contextmanager
    def get_connection(self):
        """
        Backwards-compat context manager returning a live connection.
        Prefer using connection() in new code, but keep this during migration.
        """
        if hasattr(self, "connection") and callable(getattr(self, "connection")):
            with self.connection() as conn:
                yield conn
            return

        if hasattr(self, "pool"):
            conn = self.pool.connection()
            try:
                # <-- ensure dd_* timeouts apply here too
                self._apply_session_timeouts(conn)
                yield conn
            finally:
                try:
                    conn.close()
                except Exception:
                    pass
            return

        raise AttributeError("MySQLQueryExecutor has no usable connection provider")

    def _conn_factory(self):
        # Canonical lookup order
        if hasattr(self.connection_manager, "get_connection"):
            return self.connection_manager.get_connection
        if hasattr(self.connection_manager, "connection"):
            return self.connection_manager.connection
        raise AttributeError(
            f"{type(self.connection_manager)} exposes neither get_connection() nor connection()."
        )

    @contextmanager
    def connection(self):
        """
        Unified connection context that applies dd_* session/client timeouts.
        Prefers connection_manager.get_connection(); falls back to pool.connection().
        """
        if hasattr(self.connection_manager, "get_connection") and callable(
            self.connection_manager.get_connection
        ):
            with self.connection_manager.get_connection() as conn:
                self._apply_session_timeouts(conn)
                yield conn
            return

        if hasattr(self, "pool") and hasattr(self.pool, "connection"):
            conn = self.pool.connection()
            try:
                self._apply_session_timeouts(conn)
                yield conn
            finally:
                try:
                    conn.close()
                except Exception:
                    pass
            return

        raise AttributeError("No usable connection provider (connection_manager or pool) found")

    @contextmanager
    def transaction(self):
        conn = None
        original_autocommit = None
        had_autocommit_callable = False
        try:
            with self._conn_factory()() as conn:
                self._apply_session_timeouts(conn)
                # snapshot & disable autocommit (supports attribute or callable
                # styles)
                if hasattr(conn, "autocommit"):
                    if callable(conn.autocommit):
                        had_autocommit_callable = True
                        try:
                            conn.autocommit(False)
                        except Exception as ac_err:
                            self.logger.error(f"Disable autocommit failed: {ac_err}")
                    else:
                        original_autocommit = conn.autocommit
                        try:
                            conn.autocommit = False
                        except Exception as ac_err:
                            self.logger.error(f"Disable autocommit failed: {ac_err}")

                # start tx by capability
                if hasattr(conn, "begin") and callable(conn.begin):
                    conn.begin()
                elif hasattr(conn, "start_transaction") and callable(conn.start_transaction):
                    conn.start_transaction()
                else:
                    with conn.cursor() as cur:
                        cur.execute("START TRANSACTION")

                yield conn

                # commit
                conn.commit()
        except Exception:
            if conn:
                try:
                    conn.rollback()
                except Exception as rb_err:
                    self.logger.error(f"Rollback failed: {rb_err}")
            raise
        finally:
            if conn and hasattr(conn, "autocommit"):
                try:
                    if had_autocommit_callable and callable(conn.autocommit):
                        conn.autocommit(True)
                    elif original_autocommit is not None:
                        conn.autocommit = original_autocommit
                except Exception as ac_err:
                    self.logger.error(f"Autocommit restore failed: {ac_err}")


MySQLExecutor = MySQLQueryExecutor

__all__ = [
    "QueryOptimization",
    "MySQLQueryExecutor",
    "MySQLExecutor",
    "DeadlockError",
    "LockTimeoutError",
    "TransientMySQLError",
]
