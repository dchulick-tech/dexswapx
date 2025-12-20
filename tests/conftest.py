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
