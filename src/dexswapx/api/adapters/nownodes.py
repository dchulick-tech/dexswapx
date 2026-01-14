import asyncio
import json  # ✅ add this line
import time
from collections import deque
from typing import Any, Dict, List, Optional, Union

import aiohttp  # ✅ add this line

from dexswapx.api.capabilities import Capability


class RateLimiter:
    """Token bucket rate limiter for API requests."""

    def __init__(self, max_requests_per_minute: int = 60):
        self.max_requests = max(1, int(max_requests_per_minute))
        self.requests = deque(maxlen=self.max_requests * 2)
        self.lock = asyncio.Lock()
        # Provide a legacy-friendly .cfg shim for callers that introspect
        # adapters

    async def acquire(self):
        """Wait if necessary to respect rate limit."""
        async with self.lock:
            now = time.time()

            # Remove requests older than 60 seconds
            while self.requests and self.requests[0] < now - 60:
                self.requests.popleft()

            # If at limit, calculate wait time
            if len(self.requests) >= self.max_requests:
                oldest = self.requests[0]
                wait_time = 60.0 - (now - oldest) + 0.1
                if wait_time > 0:
                    await asyncio.sleep(wait_time)
                    now = time.time()

            self.requests.append(now)


class NowNodesAdapter:
    def __init__(
        self,
        http,
        base_url: str,
        api_key: str,
        timeout_s: float = 10.0,
        rate_limit_per_minute: int = 60,
        max_retries: int = 3,
    ):  # ✅ Added missing parameters
        self._name = "nownodes"
        self._caps = {Capability.GET_BLOCK, Capability.GET_TRANSACTION, Capability.GET_LOGS}
        self.http = http
        self.base_url = base_url.rstrip("/")
        self.api_key = api_key
        self.timeout_s = timeout_s
        self.max_retries = max(1, int(max_retries))  # ✅ Use the parameter

        self.cfg = {
            "base_url": self.base_url,
            "api_key": self.api_key,
            "timeout_s": self.timeout_s,
            "max_retries": self.max_retries,
        }

        # NEW - Add logger
        import logging

        self.logger = logging.getLogger(f"{__name__}.NowNodesAdapter")

        # NEW - Add rate limiter
        self.rate_limiter = RateLimiter(max_requests_per_minute=rate_limit_per_minute)

        # NowNodes requires api-key header
        if not hasattr(self.http, "default_headers") or self.http.default_headers is None:
            self.http.default_headers = {}
        self.http.default_headers.setdefault("Accept", "application/json")
        self.http.default_headers.setdefault("Content-Type", "application/json")
        self.http.default_headers["api-key"] = api_key

    @classmethod
    def from_http(
        cls,
        base_url: str,
        api_key: str,
        timeout_s: float = 10.0,
        rate_limit_per_minute: int = 60,
        max_retries: int = 3,
    ):
        """
        Create NowNodesAdapter from HTTP configuration.

        Args:
            base_url: NowNodes RPC endpoint URL
            api_key: NowNodes API key
            timeout_s: Request timeout in seconds
            rate_limit_per_minute: Maximum requests per minute
            max_retries: Maximum retry attempts

        Returns:
            NowNodesAdapter instance
        """
        from dexswapx.api.http import SimpleHttp

        http = SimpleHttp(
            base_url=base_url.rstrip("/"),
            timeout_s=timeout_s,
            default_headers={
                "Accept": "application/json",
                "Content-Type": "application/json",
                "api-key": api_key,
            },
        )
        return cls(
            http=http,
            base_url=base_url,
            api_key=api_key,
            timeout_s=timeout_s,
            rate_limit_per_minute=rate_limit_per_minute,
            max_retries=max_retries,
        )

    # Facade helpers
    @property
    def name(self) -> str:
        return self._name

    def capabilities(self):
        return self._caps

    # JSON-RPC helpers
    def get_block(
        self, number: Union[int, str] = "latest", include_txs: bool = True
    ) -> Dict[str, Any]:
        if str(number).lower() == "latest":
            env = self.http.post(
                path="", json={"jsonrpc": "2.0", "method": "eth_blockNumber", "params": [], "id": 1}
            )
            latest_hex = (env or {}).get("result") if isinstance(env, dict) else None
            number_hex = latest_hex or "0x0"
        else:
            n = int(number) if (isinstance(number, str) and number.isdigit()) else int(number)
            number_hex = f"0x{n:x}"
        env = self.http.post(
            path="",
            json={
                "jsonrpc": "2.0",
                "method": "eth_getBlockByNumber",
                "params": [number_hex, bool(include_txs)],
                "id": 1,
            },
        )
        return env.get("result", {}) if isinstance(env, dict) else {}

    def get_logs(
        self,
        from_block: int,
        to_block: int,
        addresses: Union[str, List[str]],
        topics: Optional[List[Any]] = None,
    ) -> Dict[str, Any]:
        addr_field: Union[str, List[str]] = (
            addresses[0] if isinstance(addresses, list) and len(addresses) == 1 else addresses
        )
        payload = {
            "jsonrpc": "2.0",
            "method": "eth_getLogs",
            "params": [
                {
                    "fromBlock": hex(from_block),
                    "toBlock": hex(to_block),
                    "address": addr_field,
                    "topics": topics or [],
                }
            ],
            "id": 1,
        }
        resp = self.http.post(path="", json=payload)
        return resp if isinstance(resp, dict) else {}

    # ADD THIS NEW METHOD:
    async def eth_call_rpc(self, method: str, params: list) -> dict:
        """
        Execute JSON-RPC call.

        ✅ FIX: Use corrected _post_json that wraps sync HTTP in thread pool
        """
        payload = {"jsonrpc": "2.0", "method": method, "params": params, "id": 1}
        result = await self._post_json("", payload)
        return result if result else {}

    async def get_transaction_by_hash(self, tx_hash: str | bytes) -> dict | None:
        """
        Get transaction by hash using JSON-RPC.

        ✅ ALREADY CORRECT: Using asyncio.to_thread properly

        Args:
            tx_hash: Transaction hash as string or bytes

        Returns:
            Transaction data dict or None if not found
        """
        # Normalize to 0x-prefixed hex string
        if isinstance(tx_hash, (bytes, bytearray, memoryview)):
            tx_hash = "0x" + bytes(tx_hash).hex()
        else:
            s = str(tx_hash).strip()
            tx_hash = s if s.startswith("0x") else "0x" + s

        payload = {
            "jsonrpc": "2.0",
            "id": 1,
            "method": "eth_getTransactionByHash",
            "params": [tx_hash],
        }

        if not hasattr(self, "http") or not hasattr(self.http, "post"):
            self.logger.error(
                "NowNodesAdapter misconfigured: missing http.post; "
                "cannot call eth_getTransactionByHash for %s",
                tx_hash,
            )
            return None

        self.logger.debug("NN eth_getTransactionByHash %s", tx_hash)

        # ✅ CORRECT: SimpleHttp.post() is SYNC, so run in thread pool
        try:
            resp = await asyncio.to_thread(self.http.post, path="", json=payload)
        except Exception as e:
            self.logger.warning("NN eth_getTransactionByHash request failed for %s: %s", tx_hash, e)
            return None

        if not isinstance(resp, dict):
            self.logger.warning(
                "NN eth_getTransactionByHash unexpected response type for %s: %r",
                tx_hash,
                type(resp),
            )
            return None

        if "error" in resp and resp["error"]:
            self.logger.warning(
                "NN eth_getTransactionByHash RPC error for %s: %s", tx_hash, resp["error"]
            )
            return None

        return resp.get("result")

    async def get_transaction_receipt(self, tx_hash: str) -> dict | None:
        r = await self.eth_call_rpc("eth_getTransactionReceipt", [tx_hash])
        return r.get("result")

    async def _post_json(self, path: str, payload: dict) -> dict | None:
        """
        Async wrapper for sync HTTP POST with JSON payload.

        ✅ FIX: SimpleHttp is sync-only, so run in thread pool
        """
        if not hasattr(self, "http") or not hasattr(self.http, "post"):
            self.logger.error("NowNodesAdapter misconfigured: missing http.post")
            return None

        try:
            # Run sync post() in thread pool to avoid blocking
            result = await asyncio.to_thread(self.http.post, path=path, json=payload)
            return result if isinstance(result, dict) else None
        except Exception as e:
            self.logger.warning(f"_post_json failed for {path}: {e}")
            return None

    async def call(self, method: str, params: List[Any]) -> Dict[str, Any]:
        """
        Standard async RPC call method for facade integration.
        ApiFacade.eth_call_rpc() expects this method to be async.

        Args:
            method: JSON-RPC method name (e.g., 'eth_getCode', 'eth_blockNumber')
            params: List of parameters

        Returns:
            JSON-RPC response dict with 'result' or 'error'
        """
        import asyncio
        import time

        payload = {
            "jsonrpc": "2.0",
            "method": method,
            "params": params,
            "id": int(time.time() * 1000),
        }

        # NEW - Retry loop with exponential backoff
        for attempt in range(1, self.max_retries + 1):
            try:
                # NEW - Rate limiting
                await self.rate_limiter.acquire()

                # Run the synchronous HTTP call in a thread pool to avoid
                # blocking
                response = await asyncio.to_thread(self.http.post, path="", json=payload)

                if isinstance(response, dict):
                    # NEW - Check for RPC error and retry on specific codes
                    if "error" in response:
                        error_code = response.get("error", {}).get("code")
                        # Retry on rate limit or server errors
                        if error_code in [-32005, -32000] and attempt < self.max_retries:
                            wait = (2 ** (attempt - 1)) * 1.0  # 1s, 2s, 4s
                            self.logger.warning(
                                f"RPC error {error_code}, retry {attempt}/{self.max_retries} after {wait}s"
                            )
                            await asyncio.sleep(wait)
                            continue
                    return response
                else:
                    if attempt < self.max_retries:
                        wait = (2 ** (attempt - 1)) * 1.0
                        await asyncio.sleep(wait)
                        continue
                    return {
                        "jsonrpc": "2.0",
                        "id": payload["id"],
                        "error": {"code": -32603, "message": f"Invalid response: {type(response)}"},
                    }
            except Exception as e:
                if attempt < self.max_retries:
                    wait = (2 ** (attempt - 1)) * 1.0
                    self.logger.warning(
                        f"Request failed: {e}, retry {attempt}/{self.max_retries} after {wait}s"
                    )
                    await asyncio.sleep(wait)
                    continue
                return {
                    "jsonrpc": "2.0",
                    "id": payload["id"],
                    "error": {"code": -32603, "message": str(e)},
                }

        # Should not reach here, but safety fallback
        return {
            "jsonrpc": "2.0",
            "id": payload["id"],
            "error": {"code": -32603, "message": "Max retries exceeded"},
        }

    async def eth_getCode(self, address: str, block: str = "latest") -> str:
        """
        Get contract bytecode at address.

        ✅ FIX: Use corrected eth_call_rpc

        Args:
            address: Ethereum address to check
            block: Block number or 'latest'

        Returns:
            Hex string of bytecode ('0x' for EOA, longer for contracts)
        """
        response = await self.eth_call_rpc("eth_getCode", [address, block])
        return response.get("result", "0x")

    async def eth_getCode_batch(
        self, addresses: List[str], block: str = "latest"
    ) -> Dict[str, str]:
        """
        Batch eth_getCode calls for multiple addresses.

        Args:
            addresses: List of addresses to check
            block: Block number or 'latest'

        Returns:
            Dict mapping address -> bytecode
        """
        tasks = [self.eth_getCode(addr, block) for addr in addresses]
        results = await asyncio.gather(*tasks, return_exceptions=True)

        output = {}
        for addr, result in zip(addresses, results):
            if isinstance(result, Exception):
                self.logger.warning(f"eth_getCode failed for {addr}: {result}")
                output[addr] = "0x"  # Default to EOA on error
            else:
                output[addr] = result

        return output

    async def eth_getTransactionByHash_batch(self, tx_hashes: list[str | bytes]) -> dict[str, dict]:
        """
        Fetch multiple transactions by hash via ONE JSON-RPC batch POST.
        Returns: {
          '0xhash': {
             'hash','from','to','input','blockNumber','blockHash'
          }, ...
        }
        """
        # normalize + dedupe (lowercase 0x-pref)
        norm: list[str] = []
        seen = set()
        for h in tx_hashes or []:
            if isinstance(h, (bytes, bytearray, memoryview)):
                s = "0x" + bytes(h).hex()
            else:
                s = str(h).strip()
                s = s if s.startswith("0x") else "0x" + s
            s = s.lower()
            if s and s not in seen:
                seen.add(s)
                norm.append(s)

        if not norm:
            return {}

        headers = {
            "Accept": "application/json",
            "Content-Type": "application/json",
        }
        if getattr(self, "api_key", ""):
            headers["api-key"] = self.api_key

        # build a single JSON-RPC batch like your curl
        payload = [
            {"jsonrpc": "2.0", "method": "eth_getTransactionByHash", "params": [h], "id": i + 1}
            for i, h in enumerate(norm)
        ]

        timeout = aiohttp.ClientTimeout(total=max(float(getattr(self, "timeout_s", 10.0)), 5.0))
        last_err = None

        for attempt in range(1, self.max_retries + 1):
            try:
                await self.rate_limiter.acquire()
                async with aiohttp.ClientSession(timeout=timeout) as session:
                    async with session.post(
                        self.base_url, headers=headers, data=json.dumps(payload)
                    ) as resp:
                        if resp.status in (429, 502, 503, 504):
                            ra = resp.headers.get("Retry-After")
                            wait = float(ra) if ra and ra.isdigit() else min(2 ** (attempt - 1), 8)
                            self.logger.warning(
                                "NowNodes eth_getTransactionByHash batch(%d) -> %s; retry in %.1fs",
                                len(norm),
                                resp.status,
                                wait,
                            )
                            await asyncio.sleep(wait)
                            continue
                        if resp.status != 200:
                            text = await resp.text()
                            self.logger.error("NowNodes batch HTTP %s: %s", resp.status, text[:240])
                            return {}
                        data = await resp.json(content_type=None)
            except Exception as e:
                last_err = e
                if attempt < self.max_retries:
                    wait = min(2 ** (attempt - 1), 8)
                    self.logger.warning(
                        "NowNodes batch attempt %d/%d failed: %s; retry in %.1fs",
                        attempt,
                        self.max_retries,
                        e,
                        wait,
                    )
                    await asyncio.sleep(wait)
                    continue
                self.logger.error(
                    "NowNodes batch failed after %d attempts: %s", self.max_retries, e
                )
                return {}

            # Parse array -> map by tx hash and include blockHash
            out: dict[str, dict] = {}
            if isinstance(data, list):
                for item in data:
                    res = (item or {}).get("result") or {}
                    h = (res.get("hash") or "").lower()
                    if not h:
                        continue
                    raw_idx = res.get("transactionIndex")
                    tx_index = None
                    if raw_idx is not None:
                        try:
                            tx_index = (
                                int(raw_idx, 16) if isinstance(raw_idx, str) else int(raw_idx)
                            )
                        except Exception:
                            tx_index = None
                    out[h] = {
                        "hash": h,
                        "from": (res.get("from") or "").lower() or None,
                        "to": (res.get("to") or "").lower() or None,
                        "input": (res.get("input") or "").lower() or None,
                        "blockNumber": (
                            int(res["blockNumber"], 16) if res.get("blockNumber") else None
                        ),
                        "blockHash": (res.get("blockHash") or "").lower() or None,
                        "transactionIndex": tx_index,
                    }
            else:
                # rare but defensive: provider returned a single object
                res = (data or {}).get("result") or {}
                h = (res.get("hash") or "").lower()
                if h:
                    out[h] = {
                        "hash": h,
                        "from": (res.get("from") or "").lower() or None,
                        "to": (res.get("to") or "").lower() or None,
                        "input": (res.get("input") or "").lower() or None,
                        "blockNumber": (
                            int(res["blockNumber"], 16) if res.get("blockNumber") else None
                        ),
                        "blockHash": (res.get("blockHash") or "").lower() or None,
                    }
            return out

        if last_err:
            self.logger.error("NN batch tx unexpected exit: %s", last_err)
        return {}

    async def batch_call(self, batch_payload: list[dict]) -> list[dict]:
        """
        Execute a JSON-RPC batch (array) in one POST to the adapter's base_url with api-key header.
        Uses our SimpleHttp.sync client via asyncio.to_thread.
        """
        if not batch_payload:
            return []

        headers = {
            "Accept": "application/json",
            "Content-Type": "application/json",
        }
        if getattr(self, "api_key", ""):
            headers["api-key"] = self.api_key

        try:
            # SimpleHttp.post(path="", json=...) posts to self.base_url
            resp = await asyncio.to_thread(self.http.post, path="", json=batch_payload)
        except Exception as e:
            self.logger.warning("NowNodes batch_call failed: %s", e)
            return []

        # Batch returns a list; some providers occasionally return one dict
        if isinstance(resp, list):
            return resp
        if isinstance(resp, dict) and "result" in resp:
            return [resp]
        return []

    async def get_block_by_number(self, block_number: int, full_txs: bool = True) -> dict | None:
        """
        Retrieve full block including all transaction objects.
        Ensures transactionIndex is included by forcing full_txs=True.
        """
        payload = {
            "jsonrpc": "2.0",
            "method": "eth_getBlockByNumber",
            "params": [hex(int(block_number)), True],
            "id": 1,
        }
        headers = {
            "Accept": "application/json",
            "Content-Type": "application/json",
        }
        if getattr(self, "api_key", ""):
            headers["api-key"] = self.api_key

        try:
            resp = await asyncio.to_thread(self.http.post, path="", json=payload)
            if not isinstance(resp, dict):
                return None
            result = resp.get("result") or {}
            # Normalize each transaction with a guaranteed tx_index
            txs = result.get("transactions") or []
            normalized = []
            for pos, tx in enumerate(txs):
                raw_idx = tx.get("transactionIndex")
                tx_index = None
                if raw_idx is not None:
                    try:
                        tx_index = int(raw_idx, 16) if isinstance(raw_idx, str) else int(raw_idx)
                    except Exception:
                        tx_index = None
                if tx_index is None:
                    tx_index = pos
                tx["transactionIndex"] = tx_index
                normalized.append(tx)
            result["transactions"] = normalized
            return result
        except Exception as e:
            self.logger.warning("NowNodes get_block_by_number(%s) failed: %s", block_number, e)
            return None
