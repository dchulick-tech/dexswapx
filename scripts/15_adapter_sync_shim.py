#!/usr/bin/env python3
import inspect
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
compat_file = ROOT / "src/dexswapx/api/compat.py"

compat_src = r'''
import asyncio, inspect

def ensure_sync_functions(ns: dict) -> None:
    """Replace top-level coroutine functions with sync wrappers of the same name."""
    def _wrap(fn):
        def _sync(*a, **kw):
            return asyncio.run(fn(*a, **kw))
        _sync.__name__ = fn.__name__
        _sync.__doc__ = (fn.__doc__ or "") + " (sync wrapper)"
        return _sync

    for name, obj in list(ns.items()):
        if inspect.iscoroutinefunction(obj):
            ns[name] = _wrap(obj)
'''

compat_file.parent.mkdir(parents=True, exist_ok=True)
compat_file.write_text(compat_src, encoding="utf-8")

# Inject a 2-line import into every adapter once
for p in (ROOT / "src/dexswapx/api/adapters").glob("*.py"):
    s = p.read_text(encoding="utf-8")
    if "ensure_sync_functions(" not in s:
        s = s.replace("\n", "\n", 1)  # anchor at file start
        s = (
            "from dexswapx.api.compat import ensure_sync_functions\n"
            + s
            + "\nensure_sync_functions(globals())\n"
        )
        p.write_text(s, encoding="utf-8")
        print(f"patched {p}")

print("✅ Adapter sync shim installed")
