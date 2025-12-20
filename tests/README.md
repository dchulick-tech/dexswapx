# DexSwapX Test Suite

## Quick Start

```bash
# Install dependencies
pip install -r requirements-test.txt

# Run all tests
export PYTHONPATH="$(pwd)/src"
pytest

# Run with coverage
pytest --cov=src --cov-report=html

# View coverage
open tests/reports/coverage/index.html
```

## Test Categories

- `tests/unit/` - Unit tests (fast, isolated)
- `tests/database/` - Database tests
- `tests/integration/` - Integration tests
- `tests/performance/` - Performance benchmarks
- `tests/e2e/` - End-to-end tests

## Running Tests

```bash
# All tests
pytest

# Specific category
pytest tests/unit -v
pytest tests/database -v

# Specific file
pytest tests/unit/runners/test_pool_runner.py -v

# With coverage
pytest --cov=src --cov-report=html
```

## Coverage Goals

- Overall: 80%+
- Critical paths: 95%+

