#!/usr/bin/env bash
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

bash scripts/fix_01_pyproject.sh
poetry run python3 scripts/fix_02_patch_api_get_config.py
bash scripts/fix_03_adapters_sync.sh
bash scripts/fix_04_tests_src_mirror.sh
bash scripts/fix_05_move_monitoring_test.sh || true
bash scripts/fix_06_normalize_shebangs.sh || true

# Show what changed
git status --porcelain || true

echo "== Running tests =="
# Full quick pass (xdist if present)
poetry run pytest -q

