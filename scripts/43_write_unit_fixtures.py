#!/usr/bin/env python3
import pathlib
import textwrap

ROOT = pathlib.Path(__file__).resolve().parents[1]
conftest = ROOT / "tests" / "unit" / "conftest.py"
conftest.parent.mkdir(parents=True, exist_ok=True)

body = textwrap.dedent(
    """
import os, sys, types, pathlib, pytest

# Ensure src/ is importable in unit tests
ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = ROOT / "src"
if str(SRC) not in sys.path:
    sys.path.insert(0, str(SRC))

@pytest.fixture
def fake_db():
    class _FakeDB:
        _wps_rows = []
        def __init__(self): pass
    return _FakeDB()

@pytest.fixture
def fake_cfg(tmp_path):
    return {
        "DB_HOST": "localhost",
        "DB_NAME": "test",
        "DB_USER": "user",
        "DB_PASS": "pass",
    }
"""
).lstrip()

conftest.write_text(body, encoding="utf-8")
print(f"✅ wrote {conftest}")
