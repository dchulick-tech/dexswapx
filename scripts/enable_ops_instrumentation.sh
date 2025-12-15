#!/usr/bin/env bash
set -euo pipefail

echo "➡️  Creating ops instrumentation module + wiring GlobalCrud to runners…"

# 1) Create ops instrumentation module
mkdir -p src/dexswapx/ops
cat > src/dexswapx/ops/instrumentation.py <<'PY'
import os
import time
import functools
from typing import Optional, Callable, Any, Dict

# We resolve lazily to avoid circular imports at module import time
def _get_gc(runner_name: str):
    from dexswapx.database.factory import get_global_crud
    return get_global_crud(runner_name)

def runner_instrumentation(runner_name: str):
    """
    Context manager:
      - logs SystemEvent(start) on enter
      - logs SystemEvent(stop) on exit (or Alert on exception)
      - records simple duration performance metric
    """
    class _Ctx:
        def __enter__(self):
            self.gc = _get_gc(runner_name)
            self.t0 = time.time()
            self.gc.log_system_event(evt_type="start", message=f"{runner_name} online",
                                     meta={"host": os.uname().nodename if hasattr(os, "uname") else "unknown"})
            return self
        def __exit__(self, exc_type, exc, tb):
            dt = time.time() - self.t0
            try:
                self.gc.record_performance(runner=runner_name, metric="gb_batch_duration_s", value=dt, unit="s")
            except Exception:
                pass
            if exc_type is not None:
                try:
                    self.gc.create_alert(rule=f"{runner_name}_error", severity="ERROR", message=str(exc))
                finally:
                    # still log stop with error context
                    self.gc.log_system_event(evt_type="stop", message=f"{runner_name} offline (error)",
                                             meta={"duration_s": round(dt, 3)})
                return False  # re-raise
            else:
                self.gc.log_system_event(evt_type="stop", message=f"{runner_name} offline",
                                         meta={"duration_s": round(dt, 3)})
                return False
    return _Ctx()

def instrument_runner(runner_name: str) -> Callable[[Callable[..., Any]], Callable[..., Any]]:
    """
    Decorator variant; apply to a 'main' entrypoint of a runner.
    """
    def _wrap(fn: Callable[..., Any]) -> Callable[..., Any]:
        @functools.wraps(fn)
        def _inner(*args, **kwargs):
            with runner_instrumentation(runner_name):
                return fn(*args, **kwargs)
        return _inner
    return _wrap
PY

# 2) Ensure GlobalCrud exists (previous step created it; keep idempotent)
# If the class isn't there, create a minimal one (log/events/perf/stats/alerts)
if ! grep -q "class GlobalCrud" src/dexswapx/database/mysql/runners/global_crud.py; then
  cat > src/dexswapx/database/mysql/runners/global_crud.py <<'PY'
import logging
from typing import Any, Dict, Optional
from ..executor import MySQLQueryExecutor

class GlobalCrud:
    def __init__(self, executor: MySQLQueryExecutor):
        self.e = executor
        self.log = logging.getLogger(__name__ + ".global")

    def log_system_event(self, *, evt_type: str, message: str, meta: Optional[Dict[str, Any]] = None) -> int:
        sql = "INSERT INTO SystemEvents (SeType, SeMessage, SeMeta, SeCreatedAt) VALUES (%s, %s, %s, NOW())"
        return self.e.execute_non_query(sql, (evt_type, message, None if meta is None else str(meta)))

    def log_system_message(self, *, level: str, message: str, ctx: Optional[Dict[str, Any]] = None) -> int:
        sql = "INSERT INTO SystemLog (SlLevel, SlMessage, SlContext, SlCreatedAt) VALUES (%s, %s, %s, NOW())"
        return self.e.execute_non_query(sql, (level, message, None if ctx is None else str(ctx)))

    def record_performance(self, *, runner: str, metric: str, value: float, unit: str = "count") -> int:
        sql = "INSERT INTO ProcessingPerformanceLog (PplRunner, PplMetric, PplValue, PplUnit, PplCreatedAt) VALUES (%s, %s, %s, %s, NOW())"
        return self.e.execute_non_query(sql, (runner, metric, float(value), unit))

    def upsert_processing_statistics(self, *, name: str, value: int) -> int:
        sql = """
            INSERT INTO ProcessingStatistics (PsName, PsCount, CreatedAt, LastModifiedAt)
            VALUES (%s, %s, NOW(), NOW())
            ON DUPLICATE KEY UPDATE PsCount = VALUES(PsCount), LastModifiedAt = CURRENT_TIMESTAMP
        """
        return self.e.execute_non_query(sql, (name, int(value)))

    def create_alert(self, *, rule: str, severity: str, message: str) -> int:
        sql = "INSERT INTO AlertHistory (AhRule, AhSeverity, AhMessage, AhCreatedAt) VALUES (%s, %s, %s, NOW())"
        return self.e.execute_non_query(sql, (rule, severity, message))
PY
fi

# 3) Factory convenience to fetch GlobalCrud bound to executor (idempotent)
if ! grep -q "def get_global_crud" src/dexswapx/database/factory.py; then
cat >> src/dexswapx/database/factory.py <<'PY'

def get_global_crud(runner_name: str = "pool_runner"):
    from dexswapx.database.mysql.runners.global_crud import GlobalCrud
    mgr = get_database_manager(runner_name=runner_name)
    return GlobalCrud(mgr.executor)
PY
fi

# 4) Try to instrument the two runners by decorator on a function named main()
#    Non-destructive: only if file and 'def main(' exist and not already decorated.
instrument() {
  local FILE="$1"
  local RUNNER="$2"
  if [[ -f "$FILE" ]] && grep -q "^def main\s*\(" "$FILE"; then
    if ! grep -q "@instrument_runner" "$FILE"; then
      # add import if missing
      if ! grep -q "from dexswapx.ops.instrumentation import instrument_runner" "$FILE"; then
        sed -i '1i from dexswapx.ops.instrumentation import instrument_runner' "$FILE"
      fi
      # add decorator above def main(
      awk -v runner="$RUNNER" '
        BEGIN{done=0}
        /^def main\s*\(/ && done==0 {print "@instrument_runner(\"" runner "\")"; done=1}
        {print}
      ' "$FILE" > "$FILE.tmp" && mv "$FILE.tmp" "$FILE"
      echo "• Decorated main() in $FILE for runner=$RUNNER"
    else
      echo "• Already instrumented: $FILE"
    fi
  else
    echo "• Skipped (no main()): $FILE"
  fi
}

instrument src/dexswapx/runners/pool_runner.py "pool_runner"
instrument src/dexswapx/runners/getlog_abi_runner.py "getlog_abi_runner"

echo "✅ Ops instrumentation module created and runners patched where possible."

