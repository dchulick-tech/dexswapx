import functools
import os
import time
from typing import Any, Callable


def _get_gc(runner_name: str):
    # Real GlobalCrud; no DB-less path (we expect real DB in runners)
    from dexswapx.database.factory import get_global_crud

    return get_global_crud(runner_name)


def runner_instrumentation(runner_name: str):
    """
    Context manager for ops:
      - SystemEvent(start/stop)
      - performance metric: gb_batch_duration_s
      - AlertHistory on exception
    """

    class _Ctx:
        def __enter__(self):
            self.gc = _get_gc(runner_name)
            self.t0 = time.time()
            self.gc.log_system_event(
                evt_type="start",
                message=f"{runner_name} online",
                meta={"host": os.uname().nodename if hasattr(os, "uname") else "unknown"},
            )
            return self

        def __exit__(self, exc_type, exc, tb):
            dt = time.time() - self.t0
            try:
                self.gc.record_performance(
                    runner=runner_name, metric="gb_batch_duration_s", value=dt, unit="s"
                )
            except Exception:
                pass
            if exc_type is not None:
                try:
                    self.gc.create_alert(
                        rule=f"{runner_name}_error", severity="ERROR", message=str(exc)
                    )
                finally:
                    self.gc.log_system_event(
                        evt_type="stop",
                        message=f"{runner_name} offline (error)",
                        meta={"duration_s": round(dt, 3)},
                    )
                return False  # propagate
            else:
                self.gc.log_system_event(
                    evt_type="stop",
                    message=f"{runner_name} offline",
                    meta={"duration_s": round(dt, 3)},
                )
                return False

    return _Ctx()


def instrument_runner(runner_name: str) -> Callable[[Callable[..., Any]], Callable[..., Any]]:
    """Decorator version for def main():"""

    def _wrap(fn: Callable[..., Any]) -> Callable[..., Any]:
        @functools.wraps(fn)
        def _inner(*args, **kwargs):
            with runner_instrumentation(runner_name):
                return fn(*args, **kwargs)

        return _inner

    return _wrap
