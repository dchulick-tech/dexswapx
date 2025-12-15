#!/usr/bin/env bash
set -euo pipefail

# ensure we’re in repo root
cd "$(git rev-parse --show-toplevel)"

targets=(
  "src/dexswapx/core/__init__.py"
  "src/dexswapx/core/api.py"
  "src/dexswapx/core/manager.py"
  "src/dexswapx/core/integration.py"
  "src/dexswapx/core/logging_manager.py"
  "src/dexswapx/core/config.py"
  "src/dexswapx/core/config_validator.py"
  "src/dexswapx/core/database.py"
)

for f in "${targets[@]}"; do
  [[ -f "$f" ]] || continue
  # Rewrite relative 'from .services...' to absolute 'from dexswapx.services...'
  sed -E -i \
    's/from[[:space:]]+\.[[:space:]]*services/from dexswapx.services/g' "$f"
  sed -E -i \
    's/import[[:space:]]+\.services/import dexswapx.services/g' "$f"
done

# Some projects re-export service symbols from core/__init__.py; that’s fine
# as long as they import from dexswapx.services now, which we just fixed.

git add -A
git commit -m "fix(core): import services from dexswapx.services after folder move" || true
echo "✅ core imports now point at dexswapx.services"

