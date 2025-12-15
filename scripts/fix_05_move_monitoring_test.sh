#!/usr/bin/env bash
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

src_dir="tests/database/test_chunk4_monitoring"
dst_dir="tests/unit/dexswapx/monitoring"

if [ -d "$src_dir" ]; then
  mkdir -p "$dst_dir"
  # move any python test files in that directory into a single target file
  if compgen -G "$src_dir/*.py" > /dev/null; then
    # If there is a single test file named test_basic.py, preserve name
    if [ -f "$src_dir/test_basic.py" ]; then
      git mv "$src_dir/test_basic.py" "$dst_dir/test_chunk4_monitoring.py"
    else
      # Otherwise move all and keep names
      for f in "$src_dir"/*.py; do
        base="$(basename "$f")"
        git mv "$f" "$dst_dir/$base"
      done
    fi
  fi
  # cleanup empty dirs
  find tests/database -type d -empty -print -delete || true
  git add -A
  git commit -m "test: move remaining database monitoring tests under unit" || true
else
  echo "ℹ️ $src_dir not found, nothing to move."
fi

echo "✅ Monitoring test relocation complete (if present)."

