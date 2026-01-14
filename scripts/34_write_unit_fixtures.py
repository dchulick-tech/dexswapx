#!/usr/bin/env python3
from pathlib import Path

p = Path("tests/unit/conftest.py")
p.parent.mkdir(parents=True, exist_ok=True)
p.write_text(
    """import sys, pathlib, pytest

# Ensure "src" is importable for unit tests
src = pathlib.Path(__file__).resolve().parents[2] / "src"
if str(src) not in sys.path:
    sys.path.insert(0, str(src))

class _FakeCfg:
    def get(self, key, default=None): return default
    def get_int(self, key, default=None): return default if isinstance(default, int) else 0
    def get_str(self, key, default=None): return str(default) if default is not None else ""
    def __getattr__(self, _): return lambda *a, **k: None

class _FakeDB:
    def __init__(self): self.execs = []; self._wps_rows = []
    def execute(self, sql, *args, **kwargs): self.execs.append(("execute", sql, args, kwargs))
    def executemany(self, sql, params): self.execs.append(("executemany", sql, params))
    def execute_query(self, *a, **k): return list(self._wps_rows)
    def begin(self): self.execs.append(("begin", None)); return self
    def commit(self): self.execs.append(("commit", None))
    def rollback(self): self.execs.append(("rollback", None))
    def __enter__(self): return self
    def __exit__(self, *a): return False

@pytest.fixture
def fake_cfg(): return _FakeCfg()

@pytest.fixture
def fake_db(): return _FakeDB()
"""
)
print(f"✅ wrote {p}")
