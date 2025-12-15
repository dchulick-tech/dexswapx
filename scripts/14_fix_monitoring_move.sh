#!/usr/bin/env bash
set -euo pipefail

set +e
CAND=$(find tests/database -maxdepth 3 -type f -iname "*monitoring*.py" | head -n1)
set -e

if [[ -n "${CAND:-}" && -f "$CAND" ]]; then
  mkdir -p tests/unit/dexswapx/monitoring
  NEW="tests/unit/dexswapx/monitoring/$(basename "$CAND")"
  git mv "$CAND" "$NEW"
  # Clean empty database dirs
  find tests/database -type d -empty -print -delete || true
  git add -A && git commit -m "test: move monitoring test into unit bucket"
  echo "✅ Moved: $CAND -> $NEW"
else
  echo "ℹ️ No leftover monitoring tests to move"
fi

