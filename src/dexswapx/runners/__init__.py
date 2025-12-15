# Thin import shims so tests can `import dexswapx.runners.pool_runner` etc.
from importlib import import_module as _imp

def _shim(modname):
    # Prefer local shims (if ever created), else import from top-level runners package
    try:
        return _imp(f"dexswapx.runners.{modname}_impl")
    except Exception:
        return _imp(f"runners.{modname}_runner")

# allow `from dexswapx.runners import pool_runner` to resolve
pool_runner = _shim("pool")
getlog_abi_runner = _shim("getlog_abi")
__all__ = ["pool_runner", "getlog_abi_runner"]
