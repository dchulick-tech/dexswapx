from dexswapx.runners.runner_bootstrap import get_mgr, get_pr, get_gc, pr_v2_enabled, runner_instrumentation
from importlib import import_module as _imp
# Delegate to top-level runners.* modules used by CLI/tests
_m = _imp("runners.getlog_abi_runner")
for k, v in _m.__dict__.items():
    if not k.startswith("_"):
        globals()[k] = v
