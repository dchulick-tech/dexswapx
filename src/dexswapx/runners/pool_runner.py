from dexswapx.runners.runner_bootstrap import runner_instrumentation, get_pr, get_gc, pr_v2_enabled
from dexswapx.runners.runner_bootstrap import get_mgr, get_pr, get_gc, pr_v2_enabled, runner_instrumentation
from importlib import import_module as _imp
PR = get_pr()
GC = get_gc("pool_runner")

# Delegate to top-level runners.* modules used by CLI/tests
_m = _imp("runners.pool_runner")
for k, v in _m.__dict__.items():
    if not k.startswith("_"):
        globals()[k] = v

if __name__ == "__main__":
    with runner_instrumentation("pool_runner"):
        # TODO: call your entry function here, e.g.: run()
        pass
