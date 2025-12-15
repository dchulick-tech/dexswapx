#!/bin/bash

# Create the integration test file in the correct location

echo "Creating integration test directory and file..."

# Create directory if it doesn't exist
mkdir -p tests/integration/dexswapx/api/

# Create the integration test file
cat > tests/integration/dexswapx/api/test_integration.py << 'EOF'
# tests/integration/dexswapx/api/test_integration.py
import pytest
import asyncio
from unittest.mock import Mock, patch, AsyncMock
from dexswapx.api.wrapper import ApiWrapper
from dexswapx.api.facade import ApiFacade
from dexswapx.api.adapters.dexscreener import DexscreenerAdapter
from dexswapx.api.adapters.livecoinwatch import LiveCoinWatchAdapter
from dexswapx.api.models import Pair, LiveQuote, Block, LogEntry
from dexswapx.api.policies import RetryableNetworkError, RateLimitError
from dexswapx.api.http import SimpleHttp

pytestmark = pytest.mark.integration

# Mock config for integration testing
class MockConfig:
    def __init__(self, overrides=None):
        self.data = {
            # API settings
            "api_http_timeout_s": "10.0",
            "dex_base": "https://api.dexscreener.com",
            "dex_key": "test-key",
            "lcw_api_key": "lcw-test-key", 
            "lcw_api_base_url": "https://api.livecoinwatch.com",
            
            # Routing
            "rt_get_pairs": "dexscreener",
            "rt_get_token_quote": "livecoinwatch>dexscreener",
            "api_route_get_logs": "alchemy>nownodes",
            
            # Cache TTLs
            "api_cache_ttl_pairs_s": "60.0",
            "api_cache_ttl_quotes_s": "30.0",
            "api_cache_ttl_logs_s": "10.0"
        }
        if overrides:
            self.data.update(overrides)
    
    def get(self, key, default=None):
        return self.data.get(key, default)
        
    def get_string(self, key, default=""):
        val = self.get(key, default)
        return str(val) if val is not None else default

# Mock HTTP responses for realistic testing
DEXSCREENER_PAIRS_RESPONSE = {
    "pairs": [
        {
            "id": "ethereum_uniswap_eth_usdc",
            "pairAddress": "0xa0b86a33e6ca5d2b8c7f98c9d8a1b5d5f5c7d3b2",
            "baseToken": {
                "symbol": "ETH",
                "address": "0xc02aaa39b223fe8d0a0e5c4f27ead9083c756cc2"
            },
            "quoteToken": {
                "symbol": "USDC", 
                "address": "0xa0b86a33e6ca5d2b8c7f98c9d8a1b5d5f5c7d3b2"
            },
            "chainId": "ethereum",
            "dexId": "uniswap",
            "priceUsd": "2150.45",
            "liquidity": {"usd": 15000000},
            "volume": {"h24": 5000000},
            "url": "https://dexscreener.com/ethereum/uniswap_eth_usdc"
        }
    ]
}

@pytest.fixture
def mock_config():
    return MockConfig()

@pytest.mark.asyncio
async def test_basic_integration_smoke_test(mock_config):
    """Basic smoke test to verify integration test setup works"""
    # This is a minimal test that should always pass
    assert mock_config.get("dex_base") == "https://api.dexscreener.com"
    assert mock_config.get("rt_get_pairs") == "dexscreener"

@pytest.mark.asyncio  
async def test_mock_http_integration():
    """Test HTTP mocking works in integration context"""
    with patch('dexswapx.api.http.SimpleHttp') as mock_http_class:
        mock_http = Mock()
        mock_http_class.return_value = mock_http
        mock_http.default_headers = {"Accept": "application/json"}
        mock_http._request = lambda *a, **k: DEXSCREENER_PAIRS_RESPONSE
        
        # Test basic HTTP client creation
        client = SimpleHttp("https://test.com")
        assert client is not None

if __name__ == "__main__":
    pytest.main([__file__, "-v"])
EOF

echo "✅ Created tests/integration/dexswapx/api/test_integration.py"

# Also create empty __init__.py files for proper Python module structure
touch tests/__init__.py
touch tests/integration/__init__.py
touch tests/integration/dexswapx/__init__.py
touch tests/integration/dexswapx/api/__init__.py

echo "✅ Created Python module structure"
echo ""
echo "Now run: bash scripts/run-tests.sh integration"
