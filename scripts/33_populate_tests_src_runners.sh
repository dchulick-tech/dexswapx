#!/usr/bin/env bash
set -euo pipefail
dst="tests/src/runners"
mkdir -p "$dst"

# prefer the canonical package copies if present, else fall back to top-level src/runners
src_base=""
if [ -d "src/dexswapx/runners" ]; then
  src_base="src/dexswapx/runners"
elif [ -d "src/runners" ]; then
  src_base="src/runners"
else
  echo "❌ no runners found under src/"; exit 1
fi

for f in getlog_abi_runner.py pool_runner.py; do
  if [ -f "$src_base/$f" ]; then
    cp -f "$src_base/$f" "$dst/$f"
  fi
done

# Provide a dummy harvest_wallet_runner if tests look for it
if [ ! -f "$dst/harvest_wallet_runner.py" ] && [ -f "$src_base/harvest_wallet_runner.py" ]; then
  cp -f "$src_base/harvest_wallet_runner.py" "$dst/harvest_wallet_runner.py"
fi

[ -f "$dst/__init__.py" ] || echo '' > "$dst/__init__.py"
echo "✅ tests/src/runners populated from $src_base"

