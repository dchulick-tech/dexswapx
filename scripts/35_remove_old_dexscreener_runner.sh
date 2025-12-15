#!/usr/bin/env bash
set -euo pipefail
if [ -d "src/dexscreener/runner" ]; then
  git rm -r --quiet src/dexscreener/runner
  echo "🧹 removed src/dexscreener/runner/"
else
  echo "ℹ️ src/dexscreener/runner/ not present; nothing to do"
fi

