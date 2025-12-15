# scripts/52_sync_tests_src_runners.sh
#!/usr/bin/env bash
set -euo pipefail
mkdir -p tests/src/runners

# Copy the actual implementations from src/runners → tests/src/runners
for f in src/runners/*.py; do
  [[ -e "$f" ]] || continue
  bn="$(basename "$f")"
  cp -f "$f" "tests/src/runners/$bn"
done

# Ensure package init
[[ -f tests/src/runners/__init__.py ]] || echo > tests/src/runners/__init__.py

echo "✅ tests/src/runners populated with concrete modules"

