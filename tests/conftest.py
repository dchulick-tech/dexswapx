"""Pytest configuration and shared fixtures"""

import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).parent.parent / "src"))


@pytest.fixture
def mock_database():
    """Mock database manager."""
    from unittest.mock import Mock

    db = Mock()
    db.execute_query = Mock(return_value=Mock(rows=[]))
    db.execute_non_query = Mock()
    return db


@pytest.fixture
def mock_logger():
    """Mock logger."""
    import logging
    from unittest.mock import Mock

    return Mock(spec=logging.Logger)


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
