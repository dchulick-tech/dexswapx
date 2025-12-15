# scripts/54_unit_conftest_fixtures.py
#!/usr/bin/env python3
from pathlib import Path
import textwrap

dst = Path("tests/unit/conftest.py")
dst.parent.mkdir(parents=True, exist_ok=True)

dst.write_text(
    textwrap.dedent(
        r"""
        import os, sys, types, pytest

        # Ensure src/ importable
        _SRC = (os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "src")))
        if _SRC not in sys.path:
            sys.path.insert(0, _SRC)

        @pytest.fixture
        def fake_cfg():
            class Cfg:
                def get(self, k, d=None): return d
                def get_int(self, k, default=None): return default
                def get_bool(self, k, default=None): return default
            return Cfg()

        @pytest.fixture
        def fake_db():
            class DB:
                def __init__(self):
                    self.execs = []
                    self._wps_rows = []
                # simple spies used by tests
                def execute(self, sql, params=None):
                    self.execs.append(("execute", sql, params))
                def executemany(self, sql, params):
                    self.execs.append(("executemany", sql, list(params)))
                def execute_query(self, *a, **k):
                    return list(self._wps_rows)
                # context manager stubs
                def begin(self): return self
                def commit(self): self.execs.append(("commit", None, None))
                def rollback(self): self.execs.append(("rollback", None, None))
                def __enter__(self): return self
                def __exit__(self, *a): return False
            return DB()
        """
    ).lstrip()
)

print(f"✅ wrote {dst}")

