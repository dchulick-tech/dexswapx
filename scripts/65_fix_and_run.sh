# scripts/65_fix_and_run.sh
set -euo pipefail
bash scripts/60_patch_pytest_imports.sh
python3 scripts/61_getlog_impl_shim.py
python3 scripts/62_unit_conftest_fixtures.py
python3 scripts/63_slim_core_init.py
bash scripts/64_sync_tests_src_runners.sh
echo "== Fast pass =="
PYTHONPATH=src poetry run pytest -q -m "not integration and not slow"

