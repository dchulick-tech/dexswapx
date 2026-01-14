"""
MIGRATION PHASE 2: Connection Pooling for NowNodes Provider

PROBLEM:
- Creating new HTTP connection for every API call
- Handshake overhead: ~50-100ms per connection
- With 246K logs collected via ~5K API calls = 250-500 seconds wasted

SOLUTION:
- Maintain persistent connection pool
- Reuse connections across requests
- 20-30% performance improvement

LOCATION:
Add to src/dexswapx/adapters/nownodes_adapter.py (or wherever NN provider is)
"""

import asyncio
from datetime import datetime, timedelta
from typing import Any, Dict, Optional

import aiohttp


class NowNodesConnectionPool:
    """
    Persistent connection pool for NowNodes API.

    Benefits:
    - Reuses TCP connections
    - Automatic keep-alive
    - Connection health monitoring
    - Rate limit handling
    """

    def __init__(
        self,
        api_key: str,
        base_url: str = "https://ftm-sonic.nownodes.io",
        pool_size: int = 10,
        timeout: int = 60,
    ):
        self.api_key = api_key
        self.base_url = base_url
        self.pool_size = pool_size
        self.timeout = aiohttp.ClientTimeout(total=timeout)

        # Connection pool settings
        self.connector = aiohttp.TCPConnector(
            limit=pool_size,
            limit_per_host=pool_size,
            ttl_dns_cache=300,
            keepalive_timeout=60,
            force_close=False,  # Keep connections alive
            enable_cleanup_closed=True,
        )

        # Session (persistent)
        self.session: Optional[aiohttp.ClientSession] = None
        self._lock = asyncio.Lock()

        # Statistics
        self.stats = {"requests": 0, "errors": 0, "retries": 0, "total_time": 0.0}

    async def _ensure_session(self):
        """Lazily create session on first use"""
        if self.session is None or self.session.closed:
            async with self._lock:
                if self.session is None or self.session.closed:
                    self.session = aiohttp.ClientSession(
                        connector=self.connector,
                        timeout=self.timeout,
                        headers={"Content-Type": "application/json", "api-key": self.api_key},
                    )

    async def call(self, method: str, params: list, max_retries: int = 3) -> Dict[str, Any]:
        """
        Make RPC call with connection pooling.

        Args:
            method: RPC method (e.g., 'eth_getLogs')
            params: Method parameters
            max_retries: Number of retries on failure

        Returns:
            RPC response result
        """
        await self._ensure_session()

        payload = {"jsonrpc": "2.0", "method": method, "params": params, "id": 1}

        start_time = asyncio.get_event_loop().time()
        last_error = None

        for attempt in range(max_retries):
            try:
                async with self.session.post(self.base_url, json=payload) as response:
                    self.stats["requests"] += 1

                    if response.status == 200:
                        data = await response.json()

                        if "error" in data:
                            raise Exception(f"RPC error: {data['error']}")

                        # Success!
                        elapsed = asyncio.get_event_loop().time() - start_time
                        self.stats["total_time"] += elapsed

                        return data.get("result", {})

                    elif response.status == 429:
                        # Rate limit - exponential backoff
                        wait_time = 2**attempt
                        await asyncio.sleep(wait_time)
                        self.stats["retries"] += 1
                        continue

                    else:
                        raise Exception(f"HTTP {response.status}: {await response.text()}")

            except asyncio.TimeoutError as e:
                last_error = e
                self.stats["errors"] += 1
                if attempt < max_retries - 1:
                    await asyncio.sleep(1)
                    continue
                raise

            except Exception as e:
                last_error = e
                self.stats["errors"] += 1
                if attempt < max_retries - 1:
                    await asyncio.sleep(0.5)
                    continue
                raise

        # All retries failed
        raise Exception(f"Failed after {max_retries} attempts: {last_error}")

    async def close(self):
        """Close the connection pool"""
        if self.session and not self.session.closed:
            await self.session.close()
        if self.connector:
            await self.connector.close()

    def get_stats(self) -> Dict[str, Any]:
        """Get connection pool statistics"""
        avg_time = (
            self.stats["total_time"] / self.stats["requests"] if self.stats["requests"] > 0 else 0
        )

        return {
            "requests": self.stats["requests"],
            "errors": self.stats["errors"],
            "retries": self.stats["retries"],
            "error_rate": (
                self.stats["errors"] / self.stats["requests"] * 100
                if self.stats["requests"] > 0
                else 0
            ),
            "avg_request_time": f"{avg_time:.3f}s",
            "pool_size": self.pool_size,
        }


# ============================================================================
# INTEGRATION INTO EXISTING CODE:
# ============================================================================
"""
In getlog_abi_service.py or wherever NowNodes calls are made:

OLD CODE:
    async def fetch_logs(self, address, from_block, to_block):
        # Creates new connection each time
        async with aiohttp.ClientSession() as session:
            async with session.post(url, json=payload) as response:
                return await response.json()

NEW CODE:
    def __init__(self):
        # Create pool once
        self.nn_pool = NowNodesConnectionPool(
            api_key=config.get('nn_api_key'),
            pool_size=10
        )
    
    async def fetch_logs(self, address, from_block, to_block):
        # Reuse connection from pool
        result = await self.nn_pool.call(
            method='eth_getLogs',
            params=[{
                'address': address,
                'fromBlock': hex(from_block),
                'toBlock': hex(to_block)
            }]
        )
        return result
    
    async def cleanup(self):
        # Close pool on shutdown
        await self.nn_pool.close()

EXPECTED IMPROVEMENT:
- Before: ~100ms overhead per request
- After: ~20ms overhead per request
- Speedup: 1.2-1.3x on network-bound operations
"""


# ============================================================================
# TESTING:
# ============================================================================
"""
async def test_pool():
    pool = NowNodesConnectionPool(
        api_key='your-key',
        pool_size=5
    )
    
    # Make 100 concurrent requests
    tasks = [
        pool.call('eth_blockNumber', [])
        for _ in range(100)
    ]
    
    results = await asyncio.gather(*tasks)
    print(f"Completed {len(results)} requests")
    print(f"Stats: {pool.get_stats()}")
    
    await pool.close()

asyncio.run(test_pool())
"""
