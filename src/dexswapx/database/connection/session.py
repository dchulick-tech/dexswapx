"""Session management implementation"""

from contextlib import contextmanager


class SessionContext:
    def __init__(self, runner_name: str = "default", run_id: str | None = None):
        self.vars = {
            "PplRunnerName": (runner_name or "default")[:64],
            "PplRunId": (run_id or "")[:64],
        }


class SessionManager:
    def __init__(self, context: SessionContext | None = None):
        self._ctx = context or SessionContext()

    def set_session_context(self, runner_name: str, run_id: str | None = None):
        self._ctx = SessionContext(runner_name, run_id)

    def apply(self, conn) -> None:
        if not self._ctx or not self._ctx.vars:
            return
        try:
            with conn.cursor() as cur:
                for k, v in self._ctx.vars.items():
                    cur.execute("SET @" + k + "=%s", (v,))
            if hasattr(conn, "commit"):
                conn.commit()
        except Exception:
            pass


class TransactionManager:
    def __init__(self, conn):
        self.conn = conn

    def __enter__(self):
        if getattr(self.conn, "get_autocommit", None) and self.conn.get_autocommit():
            self.conn.autocommit(False)
        return self.conn

    def __exit__(self, exc_type, *_):
        if exc_type:
            try:
                self.conn.rollback()
            except Exception:
                pass
        else:
            try:
                self.conn.commit()
            except Exception:
                pass
        try:
            self.conn.autocommit(True)
        except Exception:
            pass
