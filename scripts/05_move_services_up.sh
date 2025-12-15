#!/usr/bin/env bash
set -euo pipefail
cd /home/acryptoguy/Wing/Sonic/DexSwaps

MODE=${1:---dry-run}
if [[ -d src/dexswapx/core/services ]]; then
  if [[ "$MODE" == "--do" ]]; then
    mkdir -p src/dexswapx/services
    git mv src/dexswapx/core/services/* src/dexswapx/services/ || true
    rmdir src/dexswapx/core/services 2>/dev/null || true
    echo "✅ Moved services to src/dexswapx/services/"
  else
    echo "DRY-RUN: would move src/dexswapx/core/services/* -> src/dexswapx/services/"
  fi
else
  echo "ℹ️ No src/dexswapx/core/services directory."
fi

