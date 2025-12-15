# scripts/53_core_init_slim.py
#!/usr/bin/env python3
from pathlib import Path
import re

p = Path("src/dexswapx/core/__init__.py")
if not p.exists():
    raise SystemExit("src/dexswapx/core/__init__.py not found")

s = p.read_text()

# Remove/guard imports that hard-wire old .core.services
s2 = re.sub(
    r"^from\s+\.services\.[^\n]+\n",
    "",
    s,
    flags=re.MULTILINE,
)

# Add tolerant service exposure (optional)
guard = (
    "\n# Optional re-exports; tolerate missing at import time\n"
    "try:\n"
    "    from dexswapx import services as _services  # noqa: F401\n"
    "except Exception:\n"
    "    _services = None\n"
)
if "dexswapx import services" not in s2:
    s2 += guard

if s2 != s:
    p.write_text(s2)
    print("✅ slimmed dexswapx.core.__init__ imports")
else:
    print("ℹ️ no changes to dexswapx.core.__init__")

