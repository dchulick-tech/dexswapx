#!/usr/bin/env bash
# scripts/run_py_targets.sh
# Loop over Python targets and run them via Poetry with PYTHONPATH=src.

set -euo pipefail

CMD_PREFIX="poetry run python3 "
EXTRA_ARGS="${EXTRA_ARGS:-}"   # pass extra flags, e.g. EXTRA_ARGS="--once"
STOP_ON_FAIL="${STOP_ON_FAIL:-0}"  # set to 1 to stop on first failure

# If files are passed as args, use them; otherwise default to src/runners/*.py
  # Tweak this find to whatever directories you want to auto-run
mapfile -t TARGETS < <(find src -maxdepth 4 -type f -name '*.py' | sort | grep -v OldCode | grep -v "__init__")

if [ "${#TARGETS[@]}" -eq 0 ]; then
  echo "No targets to run. Pass files as args or put scripts in src/runners."
  exit 1
fi

echo "Running ${#TARGETS[@]} target(s)…"
echo

declare -a PASSED=()
declare -a FAILED=()

for file in "${TARGETS[@]}"; do
  echo "▶ ${CMD_PREFIX} ${file} ${EXTRA_ARGS}"
  if ${CMD_PREFIX} "${file}" ${EXTRA_ARGS}; then
    echo "✅ PASS: ${file}"
    PASSED+=("${file}")
  else
    echo "❌ FAIL: ${file}"
    FAILED+=("${file}")
    if [ "${STOP_ON_FAIL}" = "1" ]; then
      echo "Stopping on first failure (STOP_ON_FAIL=1)."
      break
    fi
  fi
  echo
done

echo "=== Summary ==="
echo "Passed: ${#PASSED[@]}"
for p in "${PASSED[@]}"; do echo "  + ${p}"; done
echo "Failed: ${#FAILED[@]}"
for f in "${FAILED[@]}"; do echo "  - ${f}"; done

# Exit non-zero if any failed
[ "${#FAILED[@]}" -eq 0 ]

