#!/bin/bash
# ============================================================================
# DexSwapX Test Suite - One-Click Deployment
# Creates complete testing infrastructure
# ============================================================================

set -e

PROJECT_ROOT="$HOME/Wing/Sonic/Dex"

echo "════════════════════════════════════════════════════════════"
echo "  DexSwapX Test Suite - Deployment"
echo "════════════════════════════════════════════════════════════"
echo ""
echo "Project: $PROJECT_ROOT"
echo ""

# Check if project directory exists
if [ ! -d "$PROJECT_ROOT" ]; then
    echo "❌ Error: Project directory not found at $PROJECT_ROOT"
    exit 1
fi

cd "$PROJECT_ROOT"

# ============================================================================
# STEP 1: Create Directory Structure
# ============================================================================

echo "📁 Creating test directory structure..."

mkdir -p tests/{unit,integration,database,performance,e2e,fixtures,utils,reports}
mkdir -p tests/unit/{runners,processors,services}

# Create __init__.py files
touch tests/__init__.py
touch tests/unit/__init__.py
touch tests/unit/runners/__init__.py
touch tests/unit/processors/__init__.py
touch tests/unit/services/__init__.py
touch tests/integration/__init__.py
touch tests/database/__init__.py
touch tests/performance/__init__.py
touch tests/e2e/__init__.py
touch tests/utils/__init__.py
touch tests/fixtures/__init__.py
touch tests/reports/.gitkeep

echo "✅ Directory structure created"

# ============================================================================
# STEP 2: Create pytest.ini
# ============================================================================

echo "📄 Creating pytest.ini..."

cat > pytest.ini << 'EOF'
# pytest.ini - Pytest Configuration
[pytest]
testpaths = tests
python_files = test_*.py
python_classes = Test*
python_functions = test_*

addopts = 
    -v
    --strict-markers
    --tb=short
    --cov=src
    --cov-report=html:tests/reports/coverage
    --cov-report=term-missing:skip-covered
    -p no:warnings

markers =
    unit: Unit tests (fast, isolated)
    integration: Integration tests (slower, multiple components)
    database: Database tests (requires DB)
    performance: Performance benchmark tests
    e2e: End-to-end tests (full system)
    slow: Slow running tests (>5 seconds)

log_cli = true
log_cli_level = INFO
log_cli_format = %(asctime)s [%(levelname)s] %(message)s
log_cli_date_format = %Y-%m-%d %H:%M:%S

[coverage:run]
source = src
omit = 
    */tests/*
    */venv/*
    */__pycache__/*

[coverage:report]
precision = 2
show_missing = True
EOF

echo "✅ pytest.ini created"

# ============================================================================
# STEP 3: Create conftest.py
# ============================================================================

echo "📄 Creating conftest.py..."

cat > tests/conftest.py << 'EOF'
"""
Pytest configuration and shared fixtures
"""
import pytest
import os
import sys
from unittest.mock import Mock, AsyncMock

# Add src to Python path
PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(PROJECT_ROOT, 'src'))

from dexswapx.database.factory import get_database_manager


@pytest.fixture(scope="session")
def project_root():
    """Project root directory"""
    return PROJECT_ROOT


@pytest.fixture(scope="session")
def test_config():
    """Test configuration"""
    return {
        'ENVIRONMENT': 'test',
        'DB_NAME': 'DexSwapx',
        'LOG_LEVEL': 'DEBUG'
    }


@pytest.fixture
def mock_logger():
    """Mock logger for testing"""
    logger = Mock()
    logger.debug = Mock()
    logger.info = Mock()
    logger.warning = Mock()
    logger.error = Mock()
    return logger


@pytest.fixture
def mock_config():
    """Mock configuration manager"""
    config = Mock()
    config.get = Mock(side_effect=lambda k, d=None: {
        'pr_concurrency': '10',
        'pr_batch_size': '100',
        'pr_timeout_ms': '5000'
    }.get(k, d))
    config.get_int = Mock(side_effect=lambda k, d=0: int(config.get(k, d)))
    config.get_bool = Mock(side_effect=lambda k, d=False: str(config.get(k, str(d))).lower() == 'true')
    return config


@pytest.fixture
def test_db():
    """Test database with transaction rollback"""
    db = get_database_manager()
    db.execute_non_query("START TRANSACTION", None)
    yield db
    try:
        db.execute_non_query("ROLLBACK", None)
    except Exception:
        pass


@pytest.fixture
def sample_tokens():
    """Sample token data"""
    return [
        {
            'TkKey': 1,
            'TkSymbol': 'USDC',
            'TkAddress': '0x123',
            'TkDecimals': 6,
            'TkIsActive': 1,
            'TkIsLcw': 1
        },
        {
            'TkKey': 2,
            'TkSymbol': 'WETH',
            'TkAddress': '0x456',
            'TkDecimals': 18,
            'TkIsActive': 1,
            'TkIsLcw': 0
        }
    ]


def pytest_configure(config):
    """Configure pytest markers"""
    config.addinivalue_line("markers", "unit: Unit tests")
    config.addinivalue_line("markers", "integration: Integration tests")
    config.addinivalue_line("markers", "database: Database tests")
EOF

echo "✅ conftest.py created"

# ============================================================================
# STEP 4: Create test_pool_runner.py
# ============================================================================

echo "📄 Creating test_pool_runner.py..."

cat > tests/unit/runners/test_pool_runner.py << 'EOF'
"""
Unit tests for pool_runner.py
"""
import pytest
from unittest.mock import Mock, patch


class TestPoolRunnerFunctions:
    """Test pool_runner helper functions"""
    
    def test_log_error_to_db_success(self, test_db, mock_logger):
        """Test logging error to ErrorLog table"""
        from runners.pool_runner import log_error_to_db
        
        log_error_to_db(
            test_db, 
            'test_component', 
            'Test error message',
            'Stack trace here',
            mock_logger
        )
        
        result = test_db.execute_query(
            "SELECT * FROM ErrorLog WHERE ElComponent = 'test_component'",
            None
        )
        
        assert len(result.rows) == 1
        assert result.rows[0]['ElMessage'] == 'Test error message'
    
    def test_log_performance_metric_success(self, test_db, mock_logger):
        """Test logging performance metric"""
        from runners.pool_runner import log_performance_metric
        
        log_performance_metric(
            test_db,
            'test-run-123',
            'batch_process',
            5000,
            10,
            10,
            0,
            mock_logger
        )
        
        result = test_db.execute_query(
            "SELECT * FROM PerformanceMetrics WHERE PmRunId = 'test-run-123'",
            None
        )
        
        assert len(result.rows) == 1
        assert result.rows[0]['PmDurationMs'] == 5000


class TestPoolRunnerArgParser:
    """Test argument parsing"""
    
    def test_build_arg_parser_defaults(self):
        """Test parser defaults"""
        from runners.pool_runner import build_arg_parser
        
        parser = build_arg_parser()
        args = parser.parse_args([])
        
        assert args.dry_run == False
        assert args.limit == 0
        assert args.log_level == "INFO"
EOF

echo "✅ test_pool_runner.py created"

# ============================================================================
# STEP 5: Create test_database.py
# ============================================================================

echo "📄 Creating test_database.py..."

cat > tests/database/test_database.py << 'EOF'
"""
Database tests for triggers and stored procedures
"""
import pytest
from datetime import datetime, timedelta


@pytest.mark.database
class TestDatabaseTriggers:
    """Test database triggers"""
    
    def test_runner_progress_stale_trigger(self, test_db):
        """Test stale runner detection"""
        old_time = datetime.now() - timedelta(hours=5)
        
        test_db.execute_non_query(
            """INSERT INTO RunnerProgress 
               (RpRunnerName, RpRunId, RpStartedAt, RpStatus, RpTokensTotal)
               VALUES ('pool_runner', 'old-run', %s, 'running', 10)""",
            (old_time,)
        )
        
        test_db.execute_non_query(
            """INSERT INTO RunnerProgress 
               (RpRunnerName, RpRunId, RpStartedAt, RpStatus, RpTokensTotal)
               VALUES ('pool_runner', 'new-run', NOW(), 'running', 10)""",
            None
        )
        
        result = test_db.execute_query(
            "SELECT RpStatus FROM RunnerProgress WHERE RpRunId = 'old-run'",
            None
        )
        
        assert result.rows[0]['RpStatus'] == 'failed'


@pytest.mark.database
class TestStoredProcedures:
    """Test stored procedures"""
    
    def test_sp_check_alarms_v2_executes(self, test_db):
        """Test alarm checking procedure"""
        result = test_db.execute_query("CALL sp_check_alarms_v2()", None)
        assert result is not None
        assert len(result.rows) > 0
    
    def test_sp_cleanup_old_metrics_executes(self, test_db):
        """Test cleanup procedure"""
        result = test_db.execute_query("CALL sp_cleanup_old_metrics()", None)
        assert result is not None
EOF

echo "✅ test_database.py created"

# ============================================================================
# STEP 6: Create requirements-test.txt
# ============================================================================

echo "📄 Creating requirements-test.txt..."

cat > requirements-test.txt << 'EOF'
# Test Dependencies
pytest>=7.4.0
pytest-asyncio>=0.21.0
pytest-cov>=4.1.0
pytest-xdist>=3.3.1
pytest-mock>=3.11.1
coverage[toml]>=7.3.0
EOF

echo "✅ requirements-test.txt created"

# ============================================================================
# STEP 7: Create README
# ============================================================================

echo "📄 Creating tests/README.md..."

cat > tests/README.md << 'EOF'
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

EOF

echo "✅ README.md created"

# ============================================================================
# Summary
# ============================================================================

echo ""
echo "════════════════════════════════════════════════════════════"
echo "  ✅ Test Suite Deployed Successfully!"
echo "════════════════════════════════════════════════════════════"
echo ""
echo "Created:"
echo "  📁 tests/ directory structure"
echo "  📄 pytest.ini"
echo "  📄 tests/conftest.py"
echo "  📄 tests/unit/runners/test_pool_runner.py"
echo "  📄 tests/database/test_database.py"
echo "  📄 requirements-test.txt"
echo "  📄 tests/README.md"
echo ""
echo "Next Steps:"
echo ""
echo "1. Install test dependencies:"
echo "   pip install -r requirements-test.txt"
echo ""
echo "2. Run tests:"
echo "   export PYTHONPATH=\"\$(pwd)/src\""
echo "   pytest -v"
echo ""
echo "3. Generate coverage:"
echo "   pytest --cov=src --cov-report=html"
echo ""
echo "4. View coverage:"
echo "   open tests/reports/coverage/index.html"
echo ""
echo "════════════════════════════════════════════════════════════"
