"""
External API Tests using responses library
"""

from unittest.mock import Mock

import pytest
import responses


@responses.activate
def test_dexscreener_api():
    """Test DexScreener API mocking."""
    responses.add(
        responses.GET,
        "https://api.dexscreener.com/latest/dex/tokens/0x123",
        json={"pairs": []},
        status=200,
    )

    # Your API test code here
    assert True


# Add more API tests
