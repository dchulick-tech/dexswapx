#!/bin/bash
# Run all test types

echo "================================"
echo "COMPREHENSIVE TEST SUITE"
echo "================================"
echo ""

export PYTHONPATH="$(pwd)/src"

# Unit tests
echo "1. Unit Tests"
echo "-------------"
pytest tests/unit/ -v --cov=runners.pool_runner --cov-report=html
echo ""

# Performance tests
echo "2. Performance Tests"
echo "--------------------"
pytest tests/performance/ --benchmark-only
echo ""

# API tests
echo "3. API Tests"
echo "------------"
pytest tests/api/ -v
echo ""

echo "✅ All tests complete!"
