#!/usr/bin/env python3
from pathlib import Path
import re

root = Path(__file__).resolve().parents[1]
api = root / "src/dexswapx/api/api.py"
src = api.read_text(encoding="utf-8")

# Ensure __init__ signature includes get_config=None
src = re.sub(
    r"def\s+__init__\s*\(",
    "def __init__(",
    src
)
# Add default for get_config if not present (tolerant)
src = re.sub(
    r"def __init__\((.*?)\):",
    lambda m: (
        "def __init__("
        + (m.group(1) + ", " if m.group(1).strip() else "")
        + "get_config=None):"
        if "get_config" not in m.group(1)
        else m.group(0)
    ),
    src, count=1, flags=re.DOTALL
)

# Inside __init__, define a local _cfg that tolerates missing get_config
if "def _cfg(" not in src or "name 'get_config' is not defined" in src:
    src = re.sub(
        r"(\n\s*def _cfg\([^\)]*\):[\s\S]*?return[^\n]*\n)",
        # Replace any existing _cfg block with a tolerant version
        """
    def _cfg(k, default=None):
        # tolerate missing get_config: fall back to environment / defaults
        try:
            if callable(get_config):
                return get_config(k, default)
        except Exception:
            pass
        import os
        return os.getenv(k.upper(), default)
""",
        src, count=1
    )

api.write_text(src, encoding="utf-8")
print("✅ Patched API to tolerate missing get_config (fixes NameError).")

