"""
Pytest configuration and shared fixtures - COMPLETE
Includes all fixtures needed for comprehensive test suite
"""

import sys
from pathlib import Path
from unittest.mock import Mock

import pytest

sys.path.insert(0, str(Path(__file__).parent.parent / "src"))


@pytest.fixture
def mock_database():
    """Mock database manager."""
    db = Mock()
    db.execute_query = Mock(return_value=Mock(rows=[]))
    db.execute_non_query = Mock()
    return db


@pytest.fixture
def test_db():
    """Mock database - alias for compatibility."""
    db = Mock()
    db.execute_query = Mock(return_value=Mock(rows=[]))
    db.execute_non_query = Mock()
    return db


@pytest.fixture
def mock_logger():
    """Mock logger."""
    import logging

    logger = Mock(spec=logging.Logger)
    logger.debug = Mock()
    logger.info = Mock()
    logger.warning = Mock()
    logger.error = Mock()
    logger.exception = Mock()
    return logger


@pytest.fixture
def mock_config():
    """Mock configuration object."""
    config = Mock()
    config.get = Mock(
        side_effect=lambda k, d=None: {
            "gb_chain_number": "146",
            "gb_concurrency_limit": "10",
            "gb_chain_id": "sonic",
            "gb_chain_dexid": "swapx",
            "ENVIRONMENT": "test",
            "pr_disable_rate_limit_waits": False,
            "pr_pairs_output_format": "DTO",
            "pr_quotes_output_format": "DTO",
        }.get(k, d)
    )
    config.get_bool = Mock(return_value=False)
    config.get_string = Mock(return_value="test")
    return config


@pytest.fixture
def sample_tokens():
    """Sample token data."""
    return [
        {"TkKey": 1, "TkSymbol": "TOKEN1", "TkAddress": "0x123"},
        {"TkKey": 2, "TkSymbol": "TOKEN2", "TkAddress": "0x456"},
        {"TkKey": 3, "TkSymbol": "TOKEN3", "TkAddress": "0x789"},
    ]


@pytest.fixture
def test_args():
    """Sample command-line arguments."""
    import argparse

    return argparse.Namespace(
        dry_run=False, limit=0, offset=0, log_level="INFO", once=True, log_to_db=False
    )
