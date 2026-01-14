#!/usr/bin/env python3
import os
import pathlib
import textwrap

root = pathlib.Path(os.popen("git rev-parse --show-toplevel").read().strip() or ".")
unit = root / "tests" / "unit"
unit.mkdir(parents=True, exist_ok=True)

conftest = unit / "conftest.py"
conftest.write_text(
    textwrap.dedent(
        r"""
import os, sys, types, pytest

# Ensure "src" is importable no matter how pytest is launched
_repo_root = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
_src = os.path.join(_repo_root, "src")
if _src not in sys.path:
    sys.path.insert(0, _src)

@pytest.fixture
def fake_cfg():
    class _Cfg:
        def get_str(self, key, default=None): return default or ""
        def get_int(self, key, default=None): return default if default is not None else 0
        def get_bool(self, key, default=None): return bool(default)
        # Some tests access like dict
        def __getitem__(self, k): return None
    return _Cfg()

@pytest.fixture
def fake_db():
    class _DB:
        def __init__(self):
            self.execs = []
            self._wps_rows = []  # tests assign to this directly
        def execute(self, sql, *params):
            self.execs.append(("execute", sql, params))
            return None
        def execute_many(self, sql, rows):
            self.execs.append(("execute_many", sql, rows))
            return None
        def execute_query(self, *a, **k):
            # tests override this or rely on _wps_rows
            if self._wps_rows:
                return list(self._wps_rows)
            return []
        # convenience helpers some code might call
        def begin(self): self.execs.append(("begin",)); return None
        def commit(self): self.execs.append(("commit",)); return None
        def rollback(self): self.execs.append(("rollback",)); return None
    return _DB()
"""
    ).lstrip()
)

os.system("git add -A")
os.system(
    'git commit -m "test(fixtures): add unit-level fake_db/fake_cfg and ensure src in sys.path" || true'
)
print(f"✅ Wrote {conftest}")
