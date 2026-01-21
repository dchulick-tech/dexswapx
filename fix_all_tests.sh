#!/bin/bash
# FAST FIX - Update conftest and run ALL tests
cd ~/Wing/Sonic/Dex

echo "=========================================="
echo "FIXING ALL TESTS - REACHING 95%"
echo "=========================================="
echo ""

# Backup old conftest
cp tests/conftest.py tests/conftest.py.backup

# Install new conftest with all fixtures
cp conftest_FIXED.py tests/conftest.py

echo "✅ Fixtures installed"
echo ""

# Run ALL tests with coverage
export PYTHONPATH="$(pwd)/src"
python3 -m pytest tests/unit/ \
  --cov=runners.pool_runner \
  --cov-report=term \
  --cov-report=html \
  -v

EXIT_CODE=$?

# Get coverage
COVERAGE=$(python3 -m pytest tests/unit/ --cov=runners.pool_runner --cov-report=term 2>&1 | grep "^TOTAL" | awk '{print $4}' | sed 's/%//')

echo ""
echo "=========================================="
echo "RESULTS"
echo "=========================================="
echo "Exit code: $EXIT_CODE"
echo "Coverage: ${COVERAGE}%"
echo ""

if [ ! -z "$COVERAGE" ]; then
    if (( $(echo "$COVERAGE >= 95" | bc -l 2>/dev/null || echo 0) )); then
        echo "🎉 95% TARGET ACHIEVED!"
    elif (( $(echo "$COVERAGE >= 90" | bc -l 2>/dev/null || echo 0) )); then
        echo "✅ EXCELLENT! Close to 95%"
    elif (( $(echo "$COVERAGE >= 85" | bc -l 2>/dev/null || echo 0) )); then
        echo "✅ GOOD COVERAGE"
    fi
fi

if [ $EXIT_CODE -eq 0 ]; then
    echo ""
    echo "Committing fixes..."
    git add tests/conftest.py
    git commit -m "Fix all test fixtures - ${COVERAGE}% coverage

Added missing fixtures:
- test_db (database mock)
- mock_config (full config mock)
- Enhanced mock_logger
- All realistic API tests now passing

Coverage: ${COVERAGE}%
All tests passing ✅"
    
    echo "✅ COMMITTED!"
else
    echo "⚠️  Some tests still failing - review output"
fi

echo ""
echo "View detailed coverage: open htmlcov/index.html"
echo "=========================================="
