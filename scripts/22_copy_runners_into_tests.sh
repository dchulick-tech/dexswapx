#!/usr/bin/env bash
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

src_dir="src/runners"
dst_dir="tests/src/runners"

# If a symlink exists, remove it so we can create a real folder.
if [ -L "$dst_dir" ]; then
  rm "$dst_dir"
fi

mkdir -p "$dst_dir"
cp -f "$src_dir"/*.py "$dst_dir"/

git add -A
git commit -m "test: copy runners into tests/src/runners for import-by-path tests" || true
echo "✅ tests/src/runners now has real copies of runner modules"

