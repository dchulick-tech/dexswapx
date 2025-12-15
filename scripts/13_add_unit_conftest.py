#!/usr/bin/env python3
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
dst = ROOT / "tests/unit/conftest.py"

content = """# Auto-import shared fixtures for unit tests
# If the old runner fixtures exist, import them; otherwise fall back to top-level.
try:
    from tests.runners.getlog_abi.conftest import *  # noqa: F401,F403
except Exception:
    try:
        from tests.conftest import *  # noqa: F401,F403
    except Exception:
        pass
"""

dst.parent.mkdir(parents=True, exist_ok=True)
dst.write_text(content, encoding="utf-8")
print(f"✅ Wrote {dst}")

