#!/usr/bin/env bash
set -euo pipefail

mkdir -p tests/src/runners
# Use copies (or change to symlinks if you prefer)
cp -f src/runners/getlog_abi_runner.py tests/src/runners/getlog_abi_runner.py
cp -f src/runners/pool_runner.py      tests/src/runners/pool_runner.py

echo "✅ tests/src/runners/* compat stubs created (copied from src/runners)"

