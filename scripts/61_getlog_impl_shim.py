# scripts/61_getlog_impl_shim.py
from pathlib import Path

p = Path("src/dexswapx/runners/getlog_abi_impl.py")
p.parent.mkdir(parents=True, exist_ok=True)
p.write_text(
    """\
# Minimal shim for tests. Real logic is provided elsewhere or monkeypatched by tests.
from __future__ import annotations
from typing import Any, Tuple, Optional
import argparse

def build_arg_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(prog="getlog-abi-runner")
    p.add_argument("--provider", default="NN")
    p.add_argument("--session-id", default="S")
    p.add_argument("--once", action="store_true")
    p.add_argument("--concurrency", type=int, default=1)
    return p

def parse_args(argv: Optional[list[str]] = None):
    return build_arg_parser().parse_args(argv)

def get_db_and_cfg() -> Tuple[Any, Any]:
    class _Cfg:
        def get(self, *a, **k): return None
        def get_int(self, *a, **k): return 0
    class _DB:
        def __init__(self): self.execs=[]
        def execute_query(self, *a, **k): return []
        def execute(self, *a, **k): self.execs.append(("execute", a[0] if a else "", k)); return None
        def executemany(self, *a, **k): self.execs.append(("executemany", a[0] if a else "", k)); return None
        def begin(self): self.execs.append(("begin", "", {})); return None
        def commit(self): self.execs.append(("commit", "", {})); return None
        def rollback(self): self.execs.append(("rollback", "", {})); return None
    return _Cfg(), _DB()
""",
    encoding="utf-8",
)
print(f"✅ wrote {p}")
