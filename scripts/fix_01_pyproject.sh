#!/usr/bin/env bash
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

# Switch packages stanza to dexswapx
python3 - "$@" <<'PY'
from pathlib import Path
import re
p = Path("pyproject.toml")
t = p.read_text(encoding="utf-8")

# Normalize the packages stanza to dexswapx
t = re.sub(
    r'packages\s*=\s*\[\s*\{[^}]*include\s*=\s*"dexswaps"[^}]*\}\s*\]',
    'packages = [{ include = "dexswapx", from = "src" }]',
    t, flags=re.IGNORECASE|re.DOTALL
)
if 'packages' not in t:
    # If absent, add it under [tool.poetry]
    t = t.replace(
        "[tool.poetry]",
        "[tool.poetry]\npackages = [{ include = \"dexswapx\", from = \"src\" }]"
    )

Path("pyproject.toml").write_text(t, encoding="utf-8")
print("✅ pyproject.toml packages -> dexswapx")
PY

# Make sure pytest & friends run via poetry
poetry install --with dev
echo "ℹ️ Run tests with: poetry run pytest -q"

