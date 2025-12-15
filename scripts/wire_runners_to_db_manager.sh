#!/usr/bin/env bash
set -euo pipefail

echo "➡️  Wiring runners to new database manager + CRUD bootstrap…"

# 0) Paths
BOOT=src/dexswapx/runners/runner_bootstrap.py
INSTR=src/dexswapx/ops/instrumentation.py
POOL_R=src/dexswapx/runners/pool_runner.py
ABI_R=src/dexswapx/runners/getlog_abi_runner.py

# 1) Minimal, explicit instrumentation (always DB-backed; no NO_DB shortcut)
mkdir -p "$(dirname "$INSTR")"
cat > "$INSTR" <<'PY'
import os
import time
import functools
from typing import Callable, Any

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
                    self.gc.log_system_event(evt_type="stop", message=f"{runner_name} offline (error)",
                                             meta={"duration_s": round(dt, 3)})
                return False  # propagate
            else:
                self.gc.log_system_event(evt_type="stop", message=f"{runner_name} offline",
                                         meta={"duration_s": round(dt, 3)})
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
PY

# 2) Runner bootstrap — single import point the runners use
mkdir -p "$(dirname "$BOOT")"
cat > "$BOOT" <<'PY'
"""
Runner bootstrap: one import to access manager + CRUDs with correct wiring.
Use these in runners:

    from dexswapx.runners.runner_bootstrap import get_mgr, get_pr, get_gc, pr_v2_enabled

    with runner_instrumentation("pool_runner"):
        pr = get_pr()   # PoolRunnerCrud (V1/V2 via flag)
        gc = get_gc("pool_runner")
        ...

For getlog_abi_runner (ga_*), call get_ga() once that CRUD is defined.
"""
import os
from typing import Any

from dexswapx.ops.instrumentation import runner_instrumentation  # re-export for convenience
from dexswapx.database.factory import (
    get_database_manager,
    get_pool_runner_crud,
    get_global_crud,
)

def get_mgr(runner_name: str) -> Any:
    return get_database_manager(runner_name=runner_name)

def get_pr() -> Any:
    """PoolRunnerCrud bound to pool_runner manager executor."""
    return get_pool_runner_crud("pool_runner")

def get_gc(runner_name: str):
    return get_global_crud(runner_name)

def pr_v2_enabled() -> bool:
    """
    Prefer SystemConfig.pr_use_v2_crud (from manager), else env PR_USE_V2_CRUD.
    """
    try:
        mgr = get_mgr("pool_runner")
        get_cfg = getattr(mgr, "get_system_config", None)
        if callable(get_cfg):
            v = get_cfg("pr_use_v2_crud")
            if v is not None:
                return str(v).lower() in ("1","true","yes","on")
    except Exception:
        pass
    return os.environ.get("PR_USE_V2_CRUD", "").lower() in ("1","true","yes","on")

# Placeholder for GA CRUD — plug in once implemented
def get_ga() -> Any:
    try:
        from dexswapx.database.mysql.runners.getlog_abi_runner_crud import GetLogAbiRunnerCrud  # type: ignore
        mgr = get_mgr("getlog_abi_runner")
        return GetLogAbiRunnerCrud(mgr.executor)  # pragma: no cover
    except Exception as e:
        raise RuntimeError("getlog_abi_runner_crud not available yet") from e
PY

# 3) Non-destructive decorator injection for runners that expose def main():
decorate_main () {
  local FILE="$1"
  local RUNNER="$2"
  if [[ -f "$FILE" ]] && grep -Eq '^def[[:space:]]+main[[:space:]]*\(' "$FILE"; then
    if ! grep -q "@instrument_runner" "$FILE"; then
      # ensure imports
      if ! grep -q "from dexswapx.ops.instrumentation import instrument_runner" "$FILE"; then
        sed -i '1i from dexswapx.ops.instrumentation import instrument_runner' "$FILE"
      fi
      if ! grep -q "from dexswapx.runners.runner_bootstrap import" "$FILE"; then
        sed -i '1i from dexswapx.runners.runner_bootstrap import get_mgr, get_pr, get_gc, pr_v2_enabled' "$FILE"
      fi
      # insert decorator
      awk -v runner="$RUNNER" '
        BEGIN{done=0}
        /^def[[:space:]]+main[[:space:]]*\(/ && done==0 {print "@instrument_runner(\"" runner "\")"; done=1}
        {print}
      ' "$FILE" > "$FILE.tmp" && mv "$FILE.tmp" "$FILE"
      echo "• Decorated main() in $FILE for runner=$RUNNER"
    else
      echo "• Already instrumented: $FILE"
    fi
  else
    echo "• Skipped decorator (no main()): $FILE"
    # If no main(), just ensure bootstrap import is available at top for minimal diffs
    if [[ -f "$FILE" ]] && ! grep -q "from dexswapx.runners.runner_bootstrap import" "$FILE"; then
      sed -i '1i from dexswapx.runners.runner_bootstrap import get_mgr, get_pr, get_gc, pr_v2_enabled, runner_instrumentation' "$FILE"
      echo "• Added bootstrap imports to $FILE (wrap your entry with runner_instrumentation)"
    fi
  fi
}

decorate_main "$POOL_R" "pool_runner"
decorate_main "$ABI_R" "getlog_abi_runner"

echo "✅ Runners wired to new DB manager via bootstrap. If your runner lacks main(), wrap your entrypoint manually:"
echo '   from dexswapx.runners.runner_bootstrap import runner_instrumentation, get_pr, get_gc'
echo '   with runner_instrumentation("pool_runner"):'
echo '       pr = get_pr(); gc = get_gc("pool_runner")'

