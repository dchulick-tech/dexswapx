from dexswapx.runners.runner_bootstrap import get_mgr, get_pr, get_gc, pr_v2_enabled, runner_instrumentation
from importlib import import_module as _imp

# Delegate exports to top-level runners.getlog_abi_runner (keeps CLI/tests stable)
_m = _imp("runners.getlog_abi_runner")
for k, v in _m.__dict__.items():
    if not k.startswith("_"):
        globals()[k] = v

# Type-only hint to avoid runtime import of TokenService (prevents circular import)
from typing import TYPE_CHECKING
if TYPE_CHECKING:
    from dexswapx.services.token_service import TokenService  # noqa: F401

