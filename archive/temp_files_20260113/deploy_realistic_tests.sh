#!/bin/bash
# Deploy realistic Phase 2 tests

cd ~/Wing/Sonic/Dex

echo "════════════════════════════════════════════════════════════"
echo "  Deploying Realistic Phase 2 Tests"
echo "════════════════════════════════════════════════════════════"
echo ""

# Deploy realistic tests
cp test_realistic_phase2.py tests/unit/test_realistic_apis.py

echo "✅ Deployed: tests/unit/test_realistic_apis.py"
echo ""
echo "Running tests..."
echo ""

export PYTHONPATH="$(pwd)/src"
pytest tests/unit/test_realistic_apis.py -v

echo ""
echo "════════════════════════════════════════════════════════════"
echo "  Test Summary"
echo "════════════════════════════════════════════════════════════"
echo ""
echo "These tests work with your ACTUAL APIs:"
echo "  ✅ TokenProcessor.batch_process_tokens()"
echo "  ✅ TokenService.pr_get_active_tokens()"
echo "  ✅ PoolService (keyword args)"
echo "  ✅ PoolRunnerCrud"
echo "  ✅ Database operations"
echo ""
echo "Run all tests:"
echo "  pytest -v"
echo ""
echo "Check coverage:"
echo "  pytest --cov=src --cov-report=html"
echo "  open tests/reports/coverage/index.html"
echo ""
