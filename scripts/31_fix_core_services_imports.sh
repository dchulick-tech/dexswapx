#!/usr/bin/env bash
set -euo pipefail
python3 - <<'PY'
import pathlib,re
base = pathlib.Path("src/dexswapx/core")
if not base.exists():
    print("ℹ️ src/dexswapx/core not found; skipping")
    raise SystemExit(0)
for f in base.rglob("*.py"):
    s = f.read_text()
    s2 = re.sub(r"\bfrom\s+\.services\b", "from dexswapx.services", s)
    s2 = re.sub(r"\bfrom\s+dexswapx\.core\.services\b", "from dexswapx.services", s2)
    if s2 != s:
        f.write_text(s2)
        print(f"rewrote {f}")
print("✅ core imports now import from dexswapx.services")
PY

