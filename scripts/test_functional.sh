#!/bin/bash
RUNNER="${1:-pool_runner}"
cd ~/Wing/Sonic/Dex
export PYTHONPATH="$(pwd)/src"
timeout 60 python3 "src/runners/${RUNNER}.py" --once --limit 1 --log-level INFO 2>&1 | tee "logs/functional_tests/${RUNNER}_$(date +%Y%m%d_%H%M%S).log"
if [ $? -eq 0 ]; then
    echo "✅ Functional test PASSED"
    exit 0
else
    echo "❌ Functional test FAILED"
    exit 1
fi
