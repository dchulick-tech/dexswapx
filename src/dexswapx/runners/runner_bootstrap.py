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
