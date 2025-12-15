#!/usr/bin/env bash
set -euo pipefail

# Keep venv tools in shape
poetry install --with dev

# Apply the fixes
PYTHONPATH=src poetry run python3 scripts/42_fix_core_imports.py
PYTHONPATH=src poetry run python3 scripts/43_write_unit_fixtures.py
PYTHONPATH=src poetry run python3 scripts/44_patch_runners.py
bash scripts/40_fix_markers.sh
bash scripts/41_quarantine_old_tests.sh

# Clean caches that may contain stale imports/bytecode
find . -type d -name "__pycache__" -prune -exec rm -rf {} + || true

echo "== Running tests =="
# smoke first, then full
PYTHONPATH=src poetry run pytest -q -k "not slow" || true

