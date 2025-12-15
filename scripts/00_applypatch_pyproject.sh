#!/usr/bin/env bash
set -euo pipefail
cd /home/acryptoguy/Wing/Sonic/DexSwaps

# Backup first
cp -n pyproject.toml pyproject.toml.bak || true

# Replace wrong package include with the correct one
if grep -q 'packages = \[{include = "dexswaps", from = "src"}\]' pyproject.toml; then
  sed -i 's/packages = \[{include = "dexswaps", from = "src"}\]/packages = [{ include = "dexswapx", from = "src" }]/' pyproject.toml
  echo "✅ Updated [tool.poetry].packages to include dexswapx from src/"
else
  echo "ℹ️ No dexswaps stanza found; nothing to change."
fi

