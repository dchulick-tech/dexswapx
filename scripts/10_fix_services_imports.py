#!/usr/bin/env python3
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
targets = [p for p in (ROOT / "src").rglob("*.py")] + [p for p in (ROOT / "tests").rglob("*.py")]

replaced = 0
for f in targets:
    s = f.read_text(encoding="utf-8")
    s2 = s
    # Absolute: dexswapx.core.services → dexswapx.services
    s2 = re.sub(r"\bdexswapx\.core\.services\b", "dexswapx.services", s2)
    # Relative inside core/__init__.py: from .services import X → from dexswapx.services import X
    if f.name == "__init__.py" and f.parent.name == "core" and "from .services" in s2:
        s2 = s2.replace("from .services", "from dexswapx.services")
    if s2 != s:
        f.write_text(s2, encoding="utf-8")
        replaced += 1

print(f"✅ Rewrote imports in {replaced} files")

