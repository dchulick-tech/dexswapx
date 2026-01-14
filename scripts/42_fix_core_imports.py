#!/usr/bin/env python3
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
src = ROOT / "src"

# Files that used to import dexswapx.core.services.* must import dexswapx.services.*
pattern = re.compile(r"\bfrom\s+dexswapx\.core\.services\b")
pattern2 = re.compile(r"\bimport\s+dexswapx\.core\.services\b")

changed = 0
for path in src.rglob("*.py"):
    txt = path.read_text(encoding="utf-8", errors="ignore")
    new = pattern.sub("from dexswapx.services", txt)
    new = pattern2.sub("import dexswapx.services", new)
    if new != txt:
        path.write_text(new, encoding="utf-8")
        changed += 1

print(f"✅ Rewrote imports in {changed} files (core.services → services).")
