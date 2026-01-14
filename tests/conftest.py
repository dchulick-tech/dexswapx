"""Pytest configuration and fixtures"""

import sys
from pathlib import Path

import pytest

# Add src to Python path
sys.path.insert(0, str(Path(__file__).parent.parent / "src"))


@pytest.fixture
def sample_config():
    """Provide sample configuration"""
    return {"gb_chain_id": "sonic", "gb_chain_dexid": "swapx", "gb_batch_size": 10}
