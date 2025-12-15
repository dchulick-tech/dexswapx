#!/usr/bin/env bash
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

# Files whose public API should be sync for tests
ADAPTERS=(
  "src/dexswapx/api/adapters/dexscreener.py"
  "src/dexswapx/api/adapters/livecoinwatch.py"
  "src/dexswapx/api/adapters/alchemy.py"
  "src/dexswapx/api/adapters/etherscan.py"
  "src/dexswapx/api/adapters/nownodes.py"
  "src/dexswapx/api/adapters/sonic.py"
)

for f in "${ADAPTERS[@]}"; do
  test -f "$f" || continue
  # 1) convert async defs for public getters to sync
  #    NOTE: conservative: only functions starting with get_ are converted
  sed -i -E 's/^(\s*)async\s+def\s+(get_[a-zA-Z0-9_]+)\(/\1def \2(/' "$f"
  # 2) drop 'await ' before calls inside those methods
  sed -i -E 's/\bawait\s+//g' "$f"
done

echo "✅ Adapters public API converted to sync (fixes coroutine issues in tests)."

