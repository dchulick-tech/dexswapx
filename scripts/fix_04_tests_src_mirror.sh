#!/usr/bin/env bash
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

mkdir -p tests/src

if [ ! -e tests/src/runners ]; then
  # Prefer a symlink for speed
  ln -s ../../src/runners tests/src/runners 2>/dev/null || true
fi

# If symlink failed (e.g., FS restrictions), fall back to a lightweight copy
if [ ! -e tests/src/runners ]; then
  mkdir -p tests/src
  rsync -a --delete src/runners/ tests/src/runners/
fi

echo "✅ tests/src/runners available (symlink or copy)."

