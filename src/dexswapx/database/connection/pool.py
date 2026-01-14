"""Connection pooling implementation"""

import queue
import threading
import time
from contextlib import contextmanager
from typing import Optional

try:
    import pymysql
    from pymysql.connections import Connection
except ImportError:
    pymysql = None
    Connection = None


class ConnectionPoolStats:
    def __init__(self):
        self.created = 0
        self.in_use = 0
        self.idle = 0
        self.recycled = 0


class ConnectionPool:
    def __init__(
        self,
        *,
        host: str,
        port: int,
        user: str,
        password: str,
        database: str,
        charset: str = "utf8mb4",
        autocommit: bool = True,
        min_size: int = 1,
        max_size: int = 10,
        connect_timeout: float = 30.0,
    ):
        if pymysql is None:
            raise RuntimeError("PyMySQL required")
        self._cfg = dict(
            host=host,
            port=port,
            user=user,
            password=password,
            database=database,
            charset=charset,
            autocommit=autocommit,
            connect_timeout=connect_timeout,
            cursorclass=pymysql.cursors.DictCursor,
        )
        self._min = min_size
        self._max = max_size
        self._q: "queue.Queue[Connection]" = queue.Queue(maxsize=max_size)
        self._lock = threading.RLock()
        self.stats = ConnectionPoolStats()
        # warmup
        for _ in range(min_size):
            self._q.put(self._new())
            self.stats.idle += 1

    def _new(self) -> Connection:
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
                try:
                    conn.close()
                except Exception:
                    pass
                conn = self._new()
            yield conn
        finally:
            if conn is not None:
                self.stats.in_use -= 1
                try:
                    self._q.put_nowait(conn)
                    self.stats.idle += 1
                except queue.Full:
                    try:
                        conn.close()
                    except Exception:
                        pass
                    self.stats.recycled += 1
