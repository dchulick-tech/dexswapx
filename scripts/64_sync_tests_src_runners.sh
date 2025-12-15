# scripts/64_sync_tests_src_runners.sh
set -euo pipefail
mkdir -p tests/src/runners
cp -f src/runners/getlog_abi_runner.py tests/src/runners/getlog_abi_runner.py
cp -f src/runners/pool_runner.py       tests/src/runners/pool_runner.py
[ -f src/runners/harvest_wallet_runner.py ] && cp -f src/runners/harvest_wallet_runner.py tests/src/runners/harvest_wallet_runner.py || true
echo "✅ tests/src/runners synced"

