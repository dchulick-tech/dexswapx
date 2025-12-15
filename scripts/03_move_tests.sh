#!/usr/bin/env bash
set -euo pipefail
cd /home/acryptoguy/Wing/Sonic/DexSwaps

MODE=${1:---dry-run}  # use --do to actually move

move() {
  local src="$1" dst="$2"
  [[ -e "$src" ]] || return 0
  if [[ "$MODE" == "--do" ]]; then
    mkdir -p "$(dirname "$dst")"
    git mv "$src" "$dst"
  else
    echo "DRY-RUN: git mv $src $dst"
  fi
}

# --- Runners: CLI, processors, services, integration/e2e splits ---

# CLI-focused and bounded flows -> unit/runners
for f in \
  tests/runners/pool/test_cli_* \
  tests/runners/getlog_abi/test_cli_* \
  tests/runners/test_getlog_abi_runner_smoke.py \
  tests/runners/getlog_abi/test_runner_cli_and_preflight.py \
  tests/runners/getlog_abi/test_runner_main_handles_init_exception.py
do move "$f" "tests/unit/runners/$(basename "$f")"; done

# Deterministic service/processor logic -> unit/runners
for f in \
  tests/runners/pool/test_pool_processor_* \
  tests/runners/pool/test_pool_service_* \
  tests/runners/getlog_abi/test_processor_* \
  tests/runners/getlog_abi/test_service_* \
  tests/runners/getlog_abi/test_insert_shape.py \
  tests/runners/pool/test_minimal_validation.py
do move "$f" "tests/unit/runners/$(basename "$f")"; done

# Integration-ish runner smokes/preflight/dual/isolation -> integration/runners
for f in \
  tests/runners/pool/test_pool_runner_preflight.py \
  tests/runners/pool/test_pool_runner_signals_and_isolation.py \
  tests/runners/pool/test_pool_runner_integration.py \
  tests/runners/getlog_abi/test_getlog_abi_runner_dual_and_abi.py \
  tests/runners/getlog_abi/test_getlog_abi_runner_signals_and_isolation.py \
  tests/runners/getlog_abi/test_runner_preflight.py
do move "$f" "tests/integration/runners/$(basename "$f")"; done

# Subprocess E2E smokes -> e2e
for f in \
  tests/runners/getlog_abi/test_runner_end_to_end_smoke.py
do move "$f" "tests/e2e/$(basename "$f")"; done

# --- API tests -> unit/dexswapx/api
if [[ -d tests/api ]]; then
  for f in tests/api/*.py; do
    base=$(basename "$f"); move "$f" "tests/unit/dexswapx/api/$base"
  done
fi

# Move adapter tests to adapters/
for f in tests/unit/dexswapx/api/test_adapter_*; do
  base=$(basename "$f"); move "$f" "tests/unit/dexswapx/api/adapters/$base"
done

# --- Generic service/processor tests -> unit/dexswapx/core/services + processors
if [[ -d tests/service ]]; then
  mkdir -p tests/unit/dexswapx/core/services
  for f in tests/service/*.py; do base=$(basename "$f"); move "$f" "tests/unit/dexswapx/core/services/$base"; done
fi

if [[ -d tests/processor ]]; then
  mkdir -p tests/unit/dexswapx/processors
  for f in tests/processor/*.py; do base=$(basename "$f"); move "$f" "tests/unit/dexswapx/processors/$base"; done
fi

# Misc
move tests/unit/core/test_api_unit.py tests/unit/dexswapx/api/test_api_unit.py
move tests/performance/test_api_performance.py tests/integration/test_api_performance.py
move tests/pytest_runner.py tests/e2e/test_pytest_runner_subprocess.py
move tests/api_compat.py tests/unit/dexswapx/api/test_api_compat.py

# Clean empty dirs
find tests -type d -empty -print -delete || true

echo "✅ Move complete (${MODE}). Review output above."

