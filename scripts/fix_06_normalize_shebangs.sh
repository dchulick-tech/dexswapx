#!/usr/bin/env bash
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
for f in scripts/*.sh; do
  [ -f "$f" ] || continue
  # Force bash shebang if the script relies on bashisms
  if grep -qE 'pipefail|\[\[' "$f"; then
    sed -i '1s|^#!.*|#!/usr/bin/env bash|' "$f"
  fi
done
echo "✅ Normalized bash shebangs where needed."

