# scripts/62_unit_conftest_fixtures.py
from pathlib import Path

d = Path("tests/unit")
d.mkdir(parents=True, exist_ok=True)
(Path(d / "conftest.py")).write_text(
    """\
import sys, os, types, pytest
# Ensure src on path
sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "src")))

@pytest.fixture
def fake_cfg():
    class _Cfg:
        def get(self, *a, **k): return None
        def get_int(self, *a, **k): return 0
    return _Cfg()

@pytest.fixture
def fake_db():
    class _DB:
        def __init__(self): self.execs=[]; self._wps_rows=[]
        def execute_query(self, *a, **k): return list(self._wps_rows)
        def execute(self, *a, **k): self.execs.append(("execute", a[0] if a else "", k))
        def executemany(self, *a, **k): self.execs.append(("executemany", a[0] if a else "", k))
        def begin(self): self.execs.append(("begin","",{}))
        def commit(self): self.execs.append(("commit","",{}))
        def rollback(self): self.execs.append(("rollback","",{}))
    return _DB()
""",
    encoding="utf-8",
)
print("✅ wrote tests/unit/conftest.py")
