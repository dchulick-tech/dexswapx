import asyncio
from typing import Any, Dict, List, Optional, Union

from dexswapx.api.capabilities import Capability


def _ensure_alchemy_base_url(base_url: str, api_key: str) -> str:
    """
    Normalize Alchemy base URL so it ends with /v2/{apiKey}.
    Accepts:
      - https://...g.alchemy.com
      - https://...g.alchemy.com/
      - https://...g.alchemy.com/v2
      - https://...g.alchemy.com/v2/
      - https://...g.alchemy.com/v2/<key>
    Returns:
      - https://...g.alchemy.com/v2/<key>
    """
    u = (base_url or "").rstrip("/")
    if "/v2/" in u:
        # Already has /v2/<something>
        # If nothing after /v2/, append key; otherwise assume key is present
        left, right = u.split("/v2/", 1)
        return u if right else f"{u}/{api_key}"
    if u.endswith("/v2"):
        return f"{u}/{api_key}"
    return f"{u}/v2/{api_key}"


class AlchemyAdapter:
    def __init__(self, http, base_url: str, api_key: str, timeout_s: float = 10.0):
        self._name = "alchemy"
        self._caps = {
            Capability.GET_BLOCK,
            Capability.GET_TRANSACTION,
            Capability.GET_LOGS,
            Capability.TRACE_FILTER,
        }
        self.http = http
        # base_url should already be ensured by from_http; just trim any
        # trailing slash
        self.base_url = (base_url or "").rstrip("/")
        self.api_key = api_key
        self.timeout_s = timeout_s

        if not hasattr(self.http, "default_headers") or self.http.default_headers is None:
            self.http.default_headers = {}
        self.http.default_headers.setdefault("Accept", "application/json")
        self.http.default_headers.setdefault("Content-Type", "application/json")
        # Alchemy key is in the URL; do NOT send an 'api-key' header
        self.http.default_headers.pop("api-key", None)

    @classmethod
    def from_http(cls, base_url: str, api_key: str, timeout_s: float = 10.0):
        # Import here to avoid circular imports
        from dexswapx.api.http import SimpleHttp

        full_base = _ensure_alchemy_base_url(base_url, api_key)

        http = SimpleHttp(
            base_url=full_base,  # MUST include /v2/{apiKey}
            timeout_s=timeout_s,  # use timeout_s, not timeout
            default_headers={
                "Accept": "application/json",
                "Content-Type": "application/json",
            },
        )
        return cls(http=http, base_url=full_base, api_key=api_key, timeout_s=timeout_s)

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

    async def get_blocks_by_numbers(
        self, hex_numbers: list[str], include_txs: bool = True
    ) -> list[dict]:
        """
        Batch eth_getBlockByNumber for a list of hex numbers like ["0x1b754", "0x1b755", ...].
        """
        batch = [
            {
                "jsonrpc": "2.0",
                "method": "eth_getBlockByNumber",
                "params": [bn, bool(include_txs)],
                "id": i + 1,
            }
            for i, bn in enumerate(hex_numbers)
        ]
        return await self.batch_call(batch)

    async def batch_call(self, batch_payload: list[dict]) -> list[dict]:
        """
        Execute a JSON-RPC batch (array) with Alchemy.
        Mirrors your curl: POST body is a JSON array of calls.
        """
        if not batch_payload:
            return []

        # Post the array payload to the base_url (…/v2/<KEY>)
        resp = await asyncio.to_thread(self.http.post, path="", json=batch_payload)

        # Alchemy returns an array for batch; preserve it as-is
        if isinstance(resp, list):
            return resp

        # Some clients return a single object when batch size == 1; normalize
        if isinstance(resp, dict):
            return [resp]

        # Unexpected shape
        raise TypeError(f"alchemy.batch_call: unexpected response type {type(resp)}")

    def get_block_by_number(self, block_number: int, include_txs: bool = True) -> Dict[str, Any]:
        payload = {
            "jsonrpc": "2.0",
            "method": "eth_getBlockByNumber",
            "params": [f"0x{int(block_number):x}", bool(include_txs)],
            "id": 1,
        }
        resp = self.http.post(path="", json=payload)
        return resp if isinstance(resp, dict) else {}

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

    async def call(self, method: str, params: list) -> dict:
        """
        Async JSON-RPC call used by the facade (supports trace_call and generic eth_*).
        Uses the adapter's HTTP client; tolerant of async/sync implementations.
        """
        import asyncio
        import time

        from dexswapx.api.policies import ApiResponseError

        payload = {
            "jsonrpc": "2.0",
            "method": method,
            "params": params,
            "id": int(time.time() * 1000),
        }

        try:
            # Prefer an async helper if present
            if hasattr(self.http, "post_json") and asyncio.iscoroutinefunction(self.http.post_json):
                resp = await self.http.post_json(
                    path="", json=payload, headers=getattr(self.http, "default_headers", None)
                )
            elif hasattr(self.http, "post_json"):
                # post_json exists but is sync
                resp = await asyncio.to_thread(
                    self.http.post_json, "", payload, getattr(self.http, "default_headers", None)
                )
            elif hasattr(self.http, "post") and asyncio.iscoroutinefunction(self.http.post):
                resp = await self.http.post(path="", json=payload)
            elif hasattr(self.http, "post"):
                resp = await asyncio.to_thread(self.http.post, path="", json=payload)
            else:
                raise ApiResponseError(
                    "alchemy", "call", code="NO_HTTP", message="HTTP client has no post/post_json"
                )

        except Exception as e:
            raise ApiResponseError("alchemy", "call", code="NETWORK", message=str(e))

        if not isinstance(resp, dict):
            raise ApiResponseError(
                "alchemy",
                "call",
                code="BAD_RESPONSE_TYPE",
                message=f"Expected dict, got {type(resp)}",
            )

        # If provider returned a JSON-RPC error object, bubble it up
        if "error" in resp and resp["error"]:
            msg = resp["error"].get("message", "rpc error")
            code = resp["error"].get("code", -32603)
            raise ApiResponseError("alchemy", method, code=str(code), message=msg, payload=resp)

        return resp
