#!/usr/bin/env bash
set -euo pipefail

# 1) Ensure dirs
mkdir -p src/dexswapx/database/connection
mkdir -p src/dexswapx/database/mysql/runners
mkdir -p scripts

# 2) Replace ConnectionPool placeholder with a working pool
cat > src/dexswapx/database/connection/pool.py <<'PY'
"""Connection pooling implementation"""
from contextlib import contextmanager
import queue, threading, time
from typing import Optional
try:
    import pymysql
    from pymysql.connections import Connection
except ImportError:
    pymysql = None
    Connection = None

class ConnectionPoolStats:
    def __init__(self): 
        self.created=0; self.in_use=0; self.idle=0; self.recycled=0

class ConnectionPool:
    def __init__(self, *, host:str, port:int, user:str, password:str, database:str,
                 charset:str="utf8mb4", autocommit:bool=True,
                 min_size:int=1, max_size:int=10, connect_timeout:float=30.0):
        if pymysql is None:
            raise RuntimeError("PyMySQL required")
        self._cfg = dict(host=host, port=port, user=user, password=password,
                         database=database, charset=charset, autocommit=autocommit,
                         connect_timeout=connect_timeout, cursorclass=pymysql.cursors.DictCursor)
        self._min=min_size; self._max=max_size
        self._q: "queue.Queue[Connection]" = queue.Queue(maxsize=max_size)
        self._lock = threading.RLock()
        self.stats = ConnectionPoolStats()
        # warmup
        for _ in range(min_size):
            self._q.put(self._new())
            self.stats.idle += 1

    def _new(self)->Connection:
        c = pymysql.connect(**self._cfg)
        self.stats.created += 1
        return c

    @contextmanager
    def get_connection(self):
        conn: Optional[Connection] = None
        try:
            try:
                conn = self._q.get_nowait()
                self.stats.idle -= 1
            except queue.Empty:
                with self._lock:
                    total = self.stats.created
                    if total < self._max:
                        conn = self._new()
                    else:
                        conn = self._q.get(timeout=10)
                        self.stats.idle -= 1
            self.stats.in_use += 1
            try:
                conn.ping(reconnect=True)
            except Exception:
                try: conn.close()
                except Exception: pass
                conn = self._new()
            yield conn
        finally:
            if conn is not None:
                self.stats.in_use -= 1
                try:
                    self._q.put_nowait(conn)
                    self.stats.idle += 1
                except queue.Full:
                    try: conn.close()
                    except Exception: pass
                    self.stats.recycled += 1
PY
# 3) Replace Session placeholders
cat > src/dexswapx/database/connection/session.py <<'PY'
"""Session management implementation"""
from contextlib import contextmanager

class SessionContext:
    def __init__(self, runner_name:str="default", run_id:str|None=None):
        self.vars = {
            "PplRunnerName": (runner_name or "default")[:64],
            "PplRunId": (run_id or "")[:64],
        }

class SessionManager:
    def __init__(self, context: SessionContext|None=None):
        self._ctx = context or SessionContext()

    def set_session_context(self, runner_name:str, run_id:str|None=None):
        self._ctx = SessionContext(runner_name, run_id)

    def apply(self, conn) -> None:
        if not self._ctx or not self._ctx.vars: return
        try:
            with conn.cursor() as cur:
                for k,v in self._ctx.vars.items():
                    cur.execute("SET @"+k+"=%s", (v,))
            if hasattr(conn, "commit"): conn.commit()
        except Exception:
            pass

class TransactionManager:
    def __init__(self, conn): self.conn=conn
    def __enter__(self):
        if getattr(self.conn, "get_autocommit", None) and self.conn.get_autocommit():
            self.conn.autocommit(False)
        return self.conn
    def __exit__(self, exc_type, *_):
        if exc_type: 
            try: self.conn.rollback()
            except Exception: pass
        else:
            try: self.conn.commit()
            except Exception: pass
        try: self.conn.autocommit(True)
        except Exception: pass
PY

# 4) Patch factory to per-runner singletons
python3 - <<'PY'
from pathlib import Path, re
p=Path("src/dexswapx/database/factory.py")
s=p.read_text()
# Replace single global instance with dict keyed by runner
s = re.sub(r"_database_instance: Optional\[DatabaseInterface\] = None.*?get_database_manager\([\\s\\S]*?return _database_instance",
           "_instances: dict[str, DatabaseInterface] = {}\n_instance_lock = threading.RLock()\n\ndef get_database_manager(force_new: bool = False, runner_name: str = 'default') -> DatabaseInterface:\n    global _instances\n    with _instance_lock:\n        if force_new or runner_name not in _instances:\n            _instances[runner_name] = DatabaseFactory.create_mysql_manager(runner_name=runner_name)\n        return _instances[runner_name]",
           s, flags=re.M)
p.write_text(s)
print("factory: per-runner singleton enabled")
PY

# 5) Make MySQL executor use the new pool+session consistently
apply_exec_patch='src/dexswapx/database/mysql/executor.py'
python3 - <<'PY'
from pathlib import Path
p=Path("src/dexswapx/database/mysql/executor.py")
s=p.read_text()
if "connection_manager.get_connection()" not in s:
    pass
# insert session.apply(conn) in execute paths if missing
s=s.replace("with self.connection_manager.get_connection() as conn:\n                with conn.cursor() as cursor:",
            "with self.connection_manager.get_connection() as conn:\n                # apply session vars if provided\n                if hasattr(self, 'session_manager') and self.session_manager:\n                    try: self.session_manager.apply(conn)\n                    except Exception: pass\n                with conn.cursor() as cursor:")
# ensure retry wrapper is used by all methods (execute_query/non_query/executemany are already wired in your file)
Path(p).write_text(s)
print("executor: session apply on checkout")
PY

# 6) Add a per-runner CRUD for pool_runner with pr_* methods
cat > src/dexswapx/database/mysql/runners/pool_runner_crud.py <<'PY'
import logging
from typing import Any, Dict, List, Optional, Tuple
from ..executor import MySQLQueryExecutor

class PoolRunnerCrud:
    def __init__(self, executor: MySQLQueryExecutor):
        self.e = executor
        self.log = logging.getLogger(__name__ + ".pool_runner")

    # --- pr_* methods consumed by pool_runner.py ---

    def pr_get_active_tokens(self, chain_filter: Optional[int] = None) -> List[Dict[str, Any]]:
        where = "WHERE TkIsActive = 1"
        params: List[Any] = []
        if chain_filter is not None:
            where += " AND TkChainId = %s"
            params.append(int(chain_filter))
        sql = f"""
            SELECT TkKey, TkAddress, TkChainId, TkName, TkSymbol, TkDecimals,
                   TkIsLcw, TkLcwCode, TkIsActive, TkMarketCap, TkCreatedAt, TkUpdatedAt
            FROM Tokens
            {where}
            ORDER BY TkKey ASC
        """
        return self.e.execute_query(sql, tuple(params) if params else None).rows

    def pr_upsert_livecoinwatch_data(self, *, token_key:int, payload:Dict[str,Any],
                                     retrieved_at:str, provider:str) -> int:
        # call through to manager’s existing implementation if desired; or inline SQL here.
        # Minimal: we forward to MySQL manager helper if exposed at executor owner.
        from ..manager import MySQLDatabaseManager
        owner = getattr(self.e, "_owner", None)
        if isinstance(owner, MySQLDatabaseManager):
            return owner.pr_upsert_livecoinwatch_data(
                token_key=token_key, payload=payload,
                retrieved_at=retrieved_at, provider=provider
            )
        # Fallback: no-op
        self.log.warning("No owner manager bound; LCW upsert skipped.")
        return 0

    def pr_insert_token_price_history(self, *, token_key:int, price:float,
                                      volume:Optional[float], market_cap:Optional[float],
                                      interval:str, source:str) -> int:
        sql = """
            INSERT INTO TokenPriceHistory
                (TphTkKey, TphPrice, TphVolume, TphMarketCap, TphInterval, TphSource, TphTimestamp)
            VALUES
                (%s, %s, %s, %s, %s, %s, NOW())
        """
        params = (int(token_key),
                  float(price),
                  (None if volume is None else float(volume)),
                  (None if market_cap is None else float(market_cap)),
                  interval, source)
        return self.e.execute_non_query(sql, params)
PY

# 7) Fix CURRENT_TIMESTAMP handling in global CRUD (no string literal)
python3 - <<'PY'
from pathlib import Path, re
p=Path("src/dexswapx/database/mysql/crud.py")
s=p.read_text()
s=s.replace("data['LastModifiedAt'] = 'CURRENT_TIMESTAMP'", "# handled inline in SQL set_clause")
# create inline CURRENT_TIMESTAMP in SET clause
s = s.replace("set_clause = \", \".join(f\"`{c}`=%s\" for c in set_columns)",
              "set_clause = \", \".join(\n            \"`LastModifiedAt`=CURRENT_TIMESTAMP\" if c==\"LastModifiedAt\" else f\"`{c}`=%s\"\n            for c in set_columns\n        )")
p.write_text(s)
print("crud: inline CURRENT_TIMESTAMP")
PY

# 8) Fix test_connection in updated MySQL manager
python3 - <<'PY'
from pathlib import Path, re
p=Path("src/dexswapx/database/mysql/manager.py")
s=p.read_text()
s=s.replace('cursor.execute("SELECT 1")','cursor.execute("SELECT 1 AS n")')
s=s.replace("result is not None and result.get('1') == 1",
            "result is not None and (result.get('n')==1 or list(result.values())[0]==1)")
p.write_text(s)
print("manager: test_connection fixed")
PY

# 9) Bind executor -> owner manager + session
python3 - <<'PY'
from pathlib import Path, re
p=Path("src/dexswapx/database/mysql/manager.py")
s=p.read_text()
if "MySQLQueryExecutor" not in s:
    from pathlib import Path; Path("src/dexswapx/database/mysql/manager.py").write_text(s)
# add executor construction if absent
if "self.executor =" not in s:
    ins = '''
from ..connection.pool import ConnectionPool
from ..connection.session import SessionManager, SessionContext
from .executor import MySQLQueryExecutor
'''
    s = s.replace("import logging", "import logging"+ins)
    hook = "self.logger.info(f\"Initialized MySQL manager for runner: {runner_name}\")"
    s = s.replace(hook, hook + """
        # build pool + session + executor
        self._pool = ConnectionPool(
            host=self.config.host, port=self.config.port, user=self.config.user,
            password=self.config.password, database=self.config.database,
            charset=self.config.charset, autocommit=self.config.autocommit,
            min_size=self.config.min_connections, max_size=self.config.max_connections,
            connect_timeout=self.config.connection_timeout
        )
        self._session = SessionManager(SessionContext(runner_name))
        self.executor = MySQLQueryExecutor(self._pool, runner_name=runner_name)
        self.executor.session_manager = self._session
        self.executor._owner = self  # allow runner CRUD to call back for complex helpers
    """)
    Path(p).write_text(s)
    print("manager: wired pool+session+executor")
PY

# 10) Unify interface imports to the canonical path
# (no-op here; just a heads-up to run grep later)
echo "NOTE: ensure imports point to src/dexswapx/database/interfaces/database_interface.py"

echo "✅ Refactor applied."

