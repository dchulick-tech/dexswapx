# scripts/51_restore_runner_shims.py
#!/usr/bin/env python3
from pathlib import Path
import textwrap

root = Path(__file__).resolve().parents[1]
pkg = root / "src" / "dexswapx" / "runners"
pkg.mkdir(parents=True, exist_ok=True)

(pkg / "__init__.py").write_text(
    textwrap.dedent(
        """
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
        """
    ).lstrip()
)

# explicit module files so imports like dexswapx.runners.pool_runner work
for name in ("pool", "getlog_abi"):
    (pkg / f"{name}_runner.py").write_text(
        textwrap.dedent(
            f"""
            from importlib import import_module as _imp
            # Delegate to top-level runners.* modules used by CLI/tests
            _m = _imp("runners.{name}_runner")
            for k, v in _m.__dict__.items():
                if not k.startswith("_"):
                    globals()[k] = v
            """
        ).lstrip()
    )

print("✅ dexswapx.runners shims written")

