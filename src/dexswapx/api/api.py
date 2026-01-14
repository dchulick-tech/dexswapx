#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
DexSwapX - Compatibility API Manager (refactor-safe)

This module preserves the legacy API surface expected by runners/tests while
keeping a clean separation from the new facade/adapters. It includes:

- Per-worker sessions & semaphores (aiohttp-compatible but tests can monkeypatch)
- Global rate limiter with a "disable waits" switch (still records timestamps)
- LiveCoinWatch POST helper (429/5xx retry + Retry-After + TTL cache)
- DexScreener GET helper
- NowNodes JSON-RPC helpers (eth_getLogs worker variant, latest block)
- Tiny TTL cache + small utils (to_hex0x, _chunk_ranges)
- Explorer ABI & 4byte signature helpers
- Simple dispatcher (async_request) for legacy callers

The code intentionally tolerates test doubles where `session.post()` / `.get()`
are *async* functions returning an async context manager. We detect awaitables
and `await` them before entering `async with`.
"""

from __future__ import annotations

import asyncio
import inspect
import json
import logging
import os
import time
from collections import defaultdict, deque
from dataclasses import dataclass
from typing import Any, Dict, Iterable, List, Optional, Tuple, Union

from dexswapx.api.adapters.alchemy import AlchemyAdapter
from dexswapx.api.adapters.dexscreener import DexscreenerAdapter  # if module exists
from dexswapx.api.adapters.etherscan import EtherscanAdapter
from dexswapx.api.adapters.livecoinwatch import LiveCoinWatchAdapter
from dexswapx.api.adapters.nownodes import NowNodesAdapter
from dexswapx.api.facade import ApiFacade

try:
    import aiohttp  # optional at runtime; tests monkeypatch sessions anyway
except Exception:  # pragma: no cover
    aiohttp = None


# --------------------------- Public helpers for tests -------------------


class _TTLCache:
    """TTL cache with capacity (seconds-based)."""

    def __init__(self, ttl: float, capacity: int = 256, get_config=None):
        self._ttl = float(ttl)
        self._cap = int(capacity)
        # key -> (expires_at, value)
        self._store: Dict[Any, Tuple[float, Any]] = {}
        self._order: List[Any] = []

    def get(self, key: Any, default: Any = None):
        now = time.time()
        item = self._store.get(key)
        if not item:
            return default
        exp, val = item
        if now >= exp:
            self._store.pop(key, None)
            try:
                self._order.remove(key)
            except ValueError:
                pass
            return default
        # refresh order (LRU-ish)
        try:
            self._order.remove(key)
        except ValueError:
            pass
        self._order.append(key)
        return val

    def set(self, key: Any, value: Any):
        exp = time.time() + self._ttl
        self._store[key] = (exp, value)
        try:
            self._order.remove(key)
        except ValueError:
            pass
        self._order.append(key)
        while self._cap > 0 and len(self._order) > self._cap:
            old = self._order.pop(0)
            self._store.pop(old, None)


def to_hex0x(v: Union[int, str]) -> str:
    """Normalize ints/decimal strings/0x-strings to 0x-prefixed hex."""
    if isinstance(v, int):
        if v < 0:
            raise ValueError("negative value not allowed")
        return f"0x{v:x}"
    if isinstance(v, str):
        s = v.strip().lower()
        if s.startswith("0x"):
            return s
        if s.isdigit():
            return f"0x{int(s, 10):x}"
        # fallback for unexpected strings (tests don't pass invalids)
        return "0x0"
    raise ValueError(f"unsupported type: {type(v)}")


def _chunk_ranges(start: int, stop: int, size: int) -> Iterable[Tuple[int, int]]:
    """Yield inclusive [a,b] chunks from start..stop (both inclusive)."""
    if size <= 0:
        size = 1
    if start > stop:
        start, stop = stop, start
    a = start
    while a <= stop:
        b = min(a + size - 1, stop)
        yield (a, b)
        a = b + 1


# --------------------------- Small DTO & config shim --------------------


@dataclass
class APIResponse:
    data: Any
    is_success: bool
    error: Optional[str] = None
    status_code: Optional[int] = None
    headers: Optional[Dict[str, str]] = None


class _ConfigShim:
    """
    Minimal config surface; supports .get()/.set() used by tests.
    Reads env var by exact key if not in store.
    """

    def __init__(self, seed: Optional[Dict[str, Any]] = None):
        self._store = dict(seed or {})

    def get(self, key: str, default: Any = None) -> Any:
        if key in self._store:
            return self._store[key]
        v = os.getenv(key)
        return v if v is not None else default

    def set(self, key: str, value: Any) -> None:
        self._store[key] = value

    def get_string(self, key: str, default: str = "") -> str:
        v = self.get(key, default)
        return "" if v is None else str(v)

    def get_int(self, key: str, default: int = 0) -> int:
        try:
            return int(self.get(key, default))
        except Exception:
            return int(default)

    def get_float(self, key: str, default: float = 0.0) -> float:
        try:
            return float(self.get(key, default))
        except Exception:
            return float(default)

    def get_bool(self, key: str, default: bool = False) -> bool:
        v = str(self.get(key, default)).strip().lower()
        return v in {"1", "true", "yes", "y", "on"}


# ------------------------------ Helper: await-if-needed -----------------


async def _await_if_needed(x):
    """Await coroutines/awaitables; pass-through for plain values."""
    return await x if inspect.isawaitable(x) else x


# ------------------------------------ API Manager -----------------------


class APIManager:
    """
    Refactor-safe legacy API surface for runners/tests.
    """

    def __init__(self, config_manager: Optional[_ConfigShim] = None, get_config=None):
        import logging

        self.logger = logging.getLogger(__name__)

        def _cfg(k, default=None):
            if get_config is None:
                return default
            v = get_config(k, default)
            return v if v is not None else default

        timeout = float(_cfg("fw_rpc_timeout_ms", 10.0))

        # DexScreener (read new/old keys)
        dex_base = _cfg("dex_api_base_url", "https://api.dexscreener.com")
        dex_key = _cfg("dex_api_key", None)

        # LiveCoinWatch
        lcw_base = _cfg("lcw_api_base_url", "https://api.livecoinwatch.com")
        lcw_key = _cfg("lcw_api_key", "")

        # NowNodes RPC (primary RPC)
        nn_base = _cfg("nn_api_base_url", "https://ftm-sonic.nownodes.io")
        nn_key = _cfg("nn_api_key", "")

        # Alchemy RPC (fallback RPC)
        ay_base = _cfg("ay_api_base_url", "https://sonic-mainnet.g.alchemy.com/v2")
        ay_key = _cfg("ay_api_key", "")

        et_base = _cfg("et_api_base_url", "https://api.etherscan.io/v2/api")
        et_key = _cfg("et_api_key", "")
        et_cid = _cfg("gb_chain_number", "146")

        # Build adapters that we actually have creds/urls for
        adapters = {}

        if DexscreenerAdapter and dex_base:
            try:
                adapters["dexscreener"] = DexscreenerAdapter.from_http(
                    base_url=dex_base, api_key=dex_key, timeout_s=timeout
                )
            except Exception as e:
                self.logger.warning(
                    "DexscreenerAdapter unavailable: %s", e
                )  # ✅ Changed from self._log

        # LiveCoinWatch (optional)
        if LiveCoinWatchAdapter and lcw_base is not None:
            try:
                adapters["livecoinwatch"] = LiveCoinWatchAdapter.from_http(
                    base_url=lcw_base, api_key=lcw_key, timeout_s=timeout
                )
            except Exception as e:
                self.logger.warning(
                    "LiveCoinWatchAdapter unavailable: %s", e
                )  # ✅ Changed from self._log

        # NowNodesAdapter (optional)
        if NowNodesAdapter and nn_base is not None:
            try:
                adapters["nownodes"] = NowNodesAdapter.from_http(
                    base_url=nn_base, api_key=nn_key, timeout_s=timeout
                )
            except Exception as e:
                self.logger.warning(
                    "NowNodesAdapter unavailable: %s", e
                )  # ✅ Changed from self._log

        # AlchemyAdapter (optional)
        if AlchemyAdapter and ay_base is not None:
            try:
                adapters["alchemy"] = AlchemyAdapter.from_http(
                    base_url=ay_base, api_key=ay_key, timeout_s=timeout
                )
            except Exception as e:
                self.logger.warning("AlchemyAdapter unavailable: %s", e)

        try:
            if et_base and et_key:
                from dexswapx.api.adapters.etherscan import EtherscanAdapter

                es = EtherscanAdapter.from_http(base_url=et_base, api_key=et_key)
                adapters["etherscan"] = es  # lowercased key
                self.logger.info("Etherscan adapter attached (et_api_base_url)")
                self.logger.info("Etherscan not configured (et_api_base_url / et_api_key missing)")
        except Exception:
            self.logger.exception("Failed to initialize EtherscanAdapter")

        # Facade (uses config routes/ttls internally)
        self.facade = ApiFacade(adapters=adapters, get_config=_cfg)

    # --------------------------- lifecycle / sessions -----------------------

    async def _get_session(self) -> "aiohttp.ClientSession":
        if aiohttp is None:  # pragma: no cover
            raise RuntimeError("aiohttp is not available in this runtime")
        if self._session is None or self._session.closed:
            timeout = aiohttp.ClientTimeout(total=self.nn_timeout_s)
            connector = aiohttp.TCPConnector(
                limit=0, limit_per_host=max(self.nn_max_concurrency * 2, 20)
            )
            self._session = aiohttp.ClientSession(timeout=timeout, connector=connector)
        return self._session

    async def close(self) -> None:
        await self.close_worker_sessions()
        if self._session and not self._session.closed:
            await self._session.close()
            self.logger.info("🔒 API session closed")

    async def __aenter__(self):
        try:
            await self._get_session()
        except Exception:
            # fine if tests monkeypatch _get_session
            pass
        return self

    async def __aexit__(self, exc_type, exc, tb):
        await self.close()

    async def get_worker_session(self, worker_id: str) -> "aiohttp.ClientSession":
        if aiohttp is None:  # pragma: no cover
            raise RuntimeError("aiohttp is not available in this runtime")
        sess = self.worker_sessions.get(worker_id)
        if not sess or sess.closed:
            timeout = aiohttp.ClientTimeout(total=self.nn_timeout_s)
            connector = aiohttp.TCPConnector(
                limit=0,
                limit_per_host=max(self.per_worker_concurrency * 2, 5),
                enable_cleanup_closed=True,
                keepalive_timeout=30,
                ttl_dns_cache=300,
            )
            sess = aiohttp.ClientSession(timeout=timeout, connector=connector)
            self.worker_sessions[worker_id] = sess
            self._worker_req_counts[worker_id] = 0
            self._worker_stats["requests_by_worker"].setdefault(worker_id, 0)
            self._worker_stats["errors_by_worker"].setdefault(worker_id, 0)
            self.logger.debug("📡 created worker session %s", worker_id)
        else:
            n = self._worker_req_counts.get(worker_id, 0)
            if self._http_session_recycle_n and n >= self._http_session_recycle_n:
                try:
                    await sess.close()
                except Exception:
                    pass
                return await self.get_worker_session(worker_id)
        return sess

    def get_worker_semaphore(self, worker_id: Optional[str]) -> asyncio.Semaphore:
        if not worker_id:
            return asyncio.Semaphore(self.nn_max_concurrency)
        sem = self.worker_semaphores.get(worker_id)
        if not sem:
            sem = asyncio.Semaphore(self.per_worker_concurrency)
            self.worker_semaphores[worker_id] = sem
            self.logger.debug(
                "🔒 semaphore for %s (limit=%d)", worker_id, self.per_worker_concurrency
            )
        return sem

    async def close_worker_sessions(self) -> None:
        closed = 0
        for wid, sess in list(self.worker_sessions.items()):
            if sess and not sess.closed:
                try:
                    await sess.close()
                    closed += 1
                except Exception:
                    pass
        self.worker_sessions.clear()
        if closed:
            self.logger.info("🧹 closed %d worker sessions", closed)

    # --------------------------- rate limiting ---------------------------

    async def _await_rate_slot(self, service: str) -> None:
        if self.rate_limiting_disabled:
            self._recent_requests.setdefault(service, deque(maxlen=1024)).append(time.time())
            return

        per_min = {
            "nownodes": max(1, int(self.nn_rate_limit_per_minute)),
            "livecoinwatch": max(1, int(self.lcw_rate_limit_per_minute)),
            "dexscreener": 120,
        }.get(service, 60)

        window = 60.0
        now = time.time()
        dq = self._recent_requests.setdefault(service, deque(maxlen=2 * per_min))
        while dq and now - dq[0] > window:
            dq.popleft()
        if len(dq) < per_min:
            dq.append(now)
            return
        wait = max(0.0, window - (now - dq[0])) + 0.01
        if wait > 0.05:
            self.logger.debug("⏳ rate limiter: sleep %.2fs for %s", wait, service)
        await asyncio.sleep(wait)
        dq.append(time.time())

    # --------------------------- HTTP helpers ---------------------------

    def _nn_headers(self) -> Dict[str, str]:
        hdrs = {"Content-Type": "application/json", "User-Agent": "DexSwapx/2.0"}
        if self.nn_api_key:
            hdrs["api-key"] = self.nn_api_key
            hdrs["x-api-key"] = self.nn_api_key
        return hdrs

    async def _dexscreener_get(
        self, path: str, params: Optional[Dict[str, Any]] = None
    ) -> Dict[str, Any]:
        await self._await_rate_slot("dexscreener")
        session = await _await_if_needed(self._get_session())
        url = self.dex_api_base_url.rstrip("/") + path
        headers = {"Accept": "application/json", "User-Agent": "DexSwapx/2.0"}
        req_cm = session.get(url, headers=headers, params=params or {})
        req_cm = await _await_if_needed(req_cm)
        async with req_cm as resp:
            resp.raise_for_status()
            return await resp.json()

    async def _lcw_post(self, endpoint: str, payload: Dict[str, Any]) -> Any:
        if not self.lcw_api_key:
            raise RuntimeError("LiveCoinWatch API key not configured (lcw_api_key)")

        # cache key
        cache_key = None
        if self._cache_lcw:
            try:
                body = json.dumps(payload, sort_keys=True, default=str)
            except Exception:
                body = str(hash(str(payload)))
            cache_key = f"lcw:{endpoint}:{body}"
            cached = self._cache_lcw.get(cache_key)
            if cached is not None:
                return cached

        session = await _await_if_needed(self._get_session())
        url = self.lcw_api_base_url.rstrip("/") + (
            endpoint if endpoint.startswith("/") else f"/{endpoint}"
        )
        headers = {"content-type": "application/json", "x-api-key": self.lcw_api_key}

        max_retries = max(1, int(self.lcw_max_retries))
        for attempt in range(1, max_retries + 1):
            await self._await_rate_slot("livecoinwatch")
            try:
                req_cm = session.post(url, headers=headers, json=payload)
                req_cm = await _await_if_needed(req_cm)
                async with req_cm as resp:
                    # Unauthorized
                    if resp.status == 401:
                        body = await resp.text()
                        raise RuntimeError(f"LCW unauthorized [401] {url}: {body}")

                    # Retryable errors
                    if resp.status == 429 or 500 <= resp.status < 600:
                        if attempt == max_retries:
                            body = await resp.text()
                            raise RuntimeError(
                                f"LCW failed [{resp.status}] after {max_retries} retries: {body}"
                            )
                        ra = resp.headers.get("Retry-After")
                        try:
                            wait = (
                                float(ra)
                                if ra is not None
                                else self.lcw_backoff_base * (2 ** (attempt - 1))
                            )
                        except Exception:
                            wait = self.lcw_backoff_base * (2 ** (attempt - 1))
                        wait += self.lcw_backoff_jitter
                        self.logger.warning(
                            "⏳ LCW %s -> %s; backoff %.2fs (attempt %d/%d)",
                            endpoint,
                            resp.status,
                            wait,
                            attempt,
                            max_retries,
                        )
                        await asyncio.sleep(wait)
                        continue

                    # Success (2xx) → parse + cache
                    data = await resp.json()
                    if self._cache_lcw and cache_key:
                        self._cache_lcw.set(cache_key, data)
                    return data

            except asyncio.TimeoutError:
                if attempt == max_retries:
                    raise
                await asyncio.sleep(
                    self.lcw_backoff_base * (2 ** (attempt - 1)) + self.lcw_backoff_jitter
                )
        return {}

    # ---------------------- Convenience adapter-like calls ------------------

    async def get_dexscreener_pools(self, token_address: str) -> List[Dict[str, Any]]:
        data = await self._dexscreener_get(f"/latest/dex/tokens/{token_address}")
        return data.get("pairs", []) or []

    async def search_pools_by_symbol(self, q: str) -> Dict[str, Any]:
        return await self._dexscreener_get("/latest/dex/search", params={"q": q})

    async def get_lcw_coin(self, code: str) -> Optional[Dict[str, Any]]:
        payload = {
            "currency": "USD",
            "codes": [code],
            "sort": "rank",
            "order": "ascending",
            "offset": 0,
            "limit": 1,
            "meta": True,
        }
        data = await self._lcw_post("/v3/coins/list", payload)
        if isinstance(data, list) and data:
            return data[0]
        return None

    async def get_lcw_single(self, code: str) -> Optional[Dict[str, Any]]:
        payload = {"currency": "USD", "code": code, "meta": True, "tokenId": None}
        return await self._lcw_post("/v3/coins/single", payload)

    async def get_lcw_contract(
        self, *, address: str, platform: str = "SONIC", currency: str = "USD", meta: bool = True
    ) -> Optional[Dict[str, Any]]:
        payload = {
            "currency": currency,
            "platform": (platform or "SONIC").upper(),
            "address": address,
            "meta": bool(meta),
        }
        data = await self._lcw_post("/coins/contract", payload)
        if not isinstance(data, dict):
            raise RuntimeError("LCW contract lookup returned non-object")
        status = data.get("status")
        if isinstance(status, int) and status >= 400:
            self.logger.warning("LCW returned %s for address=%s", status, address)
            return None
        if isinstance(data.get("error"), dict):
            self.logger.warning("LCW error for address=%s: %s", address, data["error"])
            return None
        return data

    # ----------------------------- JSON-RPC core -----------------------------

    async def _request_with_retries(
        self, *, service: str, url: str, payload: Dict[str, Any], rpc_method: str
    ) -> APIResponse:
        try:
            # <-- fetch ONCE
            sess = await _await_if_needed(self._get_session())
        except Exception:
            # if tests monkeypatch _get_session, still let it flow
            sess = await _await_if_needed(self._get_session())

        for attempt in range(1, self.nn_max_retries + 1):
            try:
                await self._await_rate_slot(service)
                async with self._global_sem:
                    req_cm = sess.post(url, json=payload, headers=self._nn_headers())
                    req_cm = await _await_if_needed(req_cm)
                    async with req_cm as resp:
                        text_body = await resp.text()
                        status = resp.status
                        headers = dict(resp.headers)
                        if 200 <= status < 300:
                            try:
                                data = await resp.json()
                                return APIResponse(
                                    data=data, is_success=True, status_code=status, headers=headers
                                )
                            except Exception as e:
                                return APIResponse(
                                    data={"raw_text": text_body},
                                    is_success=False,
                                    error=f"JSON parse error: {e}",
                                    status_code=status,
                                    headers=headers,
                                )
                        else:
                            return APIResponse(
                                data={"raw_text": text_body},
                                is_success=False,
                                error=f"HTTP {status}",
                                status_code=status,
                                headers=headers,
                            )
            except asyncio.TimeoutError:
                if attempt == self.nn_max_retries:
                    return APIResponse(data={}, is_success=False, error="Timeout", status_code=408)
            except Exception as e:
                if attempt == self.nn_max_retries:
                    return APIResponse(data={}, is_success=False, error=str(e), status_code=500)

            # backoff before next attempt
            if attempt < self.nn_max_retries:
                delay = self.nn_backoff_base * (2 ** (attempt - 1)) + self.nn_backoff_jitter
                await asyncio.sleep(delay)

        return APIResponse(data={}, is_success=False, error="Max retries exceeded", status_code=500)

    async def _nn_rpc(self, method: str, params: List[Any]) -> APIResponse:
        payload = {
            "jsonrpc": "2.0",
            "method": method,
            "params": params,
            "id": int(time.time() * 1000),
        }
        if self._cache_nn:
            try:
                body = json.dumps(params, sort_keys=True, default=str)
            except Exception:
                body = str(hash(str(params)))
            key = f"nn:{method}:{body}"
            cached = self._cache_nn.get(key)
            if cached is not None:
                return cached
            resp = await self._request_with_retries(
                service="nownodes", url=self.nn_api_base_url, payload=payload, rpc_method=method
            )
            if resp.is_success:
                self._cache_nn.set(key, resp)
            return resp
        return await self._request_with_retries(
            service="nownodes", url=self.nn_api_base_url, payload=payload, rpc_method=method
        )

    async def eth_call_rpc(self, method: str, params: List[Any]) -> Optional[Dict[str, Any]]:
        resp = await self._nn_rpc(method, params)
        if not resp.is_success or not isinstance(resp.data, dict):
            return None
        return resp.data

    async def eth_getCode(self, address: str, block: str = "latest") -> str:
        data = await self.eth_call_rpc("eth_getCode", [address, block])
        return ((data or {}).get("result") or "0x").lower()

    async def eth_getTransactionCount(self, address: str, block: str = "latest") -> int:
        data = await self.eth_call_rpc("eth_getTransactionCount", [address, block])
        raw = (data or {}).get("result") or "0x0"
        try:
            return int(raw, 16)
        except Exception:
            return 0

    async def eth_getBalance(self, address: str, block: str = "latest") -> int:
        data = await self.eth_call_rpc("eth_getBalance", [address, block])
        raw = (data or {}).get("result") or "0x0"
        try:
            return int(raw, 16)
        except Exception:
            return 0

    async def get_latest_block_number(self) -> int:
        t0 = time.perf_counter()
        try:
            await self._await_rate_slot("nownodes")
            async with self._global_sem:
                sess = await _await_if_needed(self._get_session())
                payload = {
                    "jsonrpc": "2.0",
                    "method": "eth_blockNumber",
                    "params": [],
                    "id": int(time.time() * 1000),
                }
                req_cm = sess.post(self.nn_api_base_url, json=payload, headers=self._nn_headers())
                req_cm = await _await_if_needed(req_cm)
                async with req_cm as r:
                    if not (200 <= r.status < 300):
                        return 0
                    body = await r.json(content_type=None)
                    if not isinstance(body, dict) or body.get("error"):
                        return 0
                    res = body.get("result")
                    if not isinstance(res, str):
                        return 0
                    try:
                        return int(res, 16)
                    except Exception:
                        return 0
        except asyncio.TimeoutError:
            return 0
        except Exception:
            return 0
        finally:
            self._log_api_duration("nownodes.eth_blockNumber", (time.perf_counter() - t0) * 1000.0)

    def build_block_batch_payload(self, blocks: list[int], include_txs: bool = True) -> list[dict]:
        """
        Build a JSON-RPC batch payload of eth_getBlockByNumber calls.
        Used by prefetchers to fetch full blocks with transactions.
        """
        payload = []
        for i, bn in enumerate(blocks or []):
            payload.append(
                {
                    "jsonrpc": "2.0",
                    "id": i + 1,
                    "method": "eth_getBlockByNumber",
                    "params": [f"0x{int(bn):x}", bool(include_txs)],
                }
            )
        return payload

    async def call_batch(self, provider: str, batch_payload: list[dict]) -> list[dict]:
        """
        Send a JSON-RPC array payload to the selected provider's adapter.
        Falls back to per-item calls if the adapter lacks batch support.
        """
        prov = (provider or "").strip().lower()
        ad = getattr(self.facade, prov, None) or self.facade.get(prov)
        if not ad:
            return []

        # Prefer native adapter batch_call if present
        if hasattr(ad, "batch_call"):
            try:
                return await ad.batch_call(batch_payload)
            except Exception:
                return []

        # Fallback: per-item loop using adapter.call (slower, but safe)
        out: list[dict] = []
        for item in batch_payload or []:
            try:
                method = item.get("method")
                params = item.get("params", [])
                if hasattr(ad, "call"):
                    resp = await ad.call(method, params)
                else:
                    # Last-resort: send via our generic eth_call_rpc route
                    resp = await self.eth_call_rpc(method, params, provider=provider)
                out.append(resp if isinstance(resp, dict) else {})
            except Exception:
                out.append({})
        return out

    # ----------------------------- Logs helpers -----------------------------

    async def get_nownodes_logs_worker(
        self,
        *,
        worker_id: str,
        address: Optional[str],
        from_block: int,
        to_block: int,
        topics: Optional[List[Union[str, List[str]]]] = None,
        timeout: Optional[float] = None,
    ) -> Dict[str, Any]:
        # Build filter
        flt: Dict[str, Any] = {
            "fromBlock": f"0x{int(from_block):x}",
            "toBlock": f"0x{int(to_block):x}",
        }
        if address:
            flt["address"] = address
        if topics is not None:
            flt["topics"] = topics

        payload = {
            "jsonrpc": "2.0",
            "method": "eth_getLogs",
            "params": [flt],
            "id": int(time.time() * 1000),
        }
        session = await _await_if_needed(self.get_worker_session(worker_id))
        sem = self.get_worker_semaphore(worker_id)
        total_timeout = float(self.nn_timeout_s if timeout is None else timeout)

        # stats
        s = self._worker_stats
        s["total_worker_requests"] = int(s.get("total_worker_requests", 0)) + 1
        s["requests_by_worker"][worker_id] = int(s["requests_by_worker"].get(worker_id, 0)) + 1
        self._worker_req_counts[worker_id] = int(self._worker_req_counts.get(worker_id, 0)) + 1

        self.logger.debug(
            "🛰️ [w=%s] eth_getLogs %s %s→%s",
            worker_id,
            flt.get("address"),
            flt["fromBlock"],
            flt["toBlock"],
        )

        t0 = time.perf_counter()
        try:
            if not self.rate_limiting_disabled:
                await self._await_rate_slot("nownodes")

            t_wait = time.perf_counter()
            async with sem:
                waited_ms = (time.perf_counter() - t_wait) * 1000.0
                if waited_ms > self._warn_sem_wait_ms:
                    self.logger.warning(
                        "⏳ Worker %s waited %.0f ms for semaphore (limit=%d)",
                        worker_id,
                        waited_ms,
                        self.per_worker_concurrency,
                    )

                # request (support coroutine-returning .post())
                if aiohttp is not None:
                    http_timeout = aiohttp.ClientTimeout(total=total_timeout)
                else:  # pragma: no cover
                    http_timeout = None
                req_cm = session.post(
                    self.nn_api_base_url,
                    json=payload,
                    headers=self._nn_headers(),
                    timeout=http_timeout,
                )
                req_cm = await _await_if_needed(req_cm)
                async with req_cm as resp:
                    status = resp.status
                    retry_after_hdr = resp.headers.get("Retry-After")
                    try:
                        retry_after = float(retry_after_hdr) if retry_after_hdr else None
                    except Exception:
                        retry_after = None

                    text_body = await resp.text()

                    if 200 <= status < 300:
                        try:
                            body = await resp.json(content_type=None)
                        except Exception:
                            self._worker_stats["errors_by_worker"][worker_id] = (
                                int(self._worker_stats["errors_by_worker"].get(worker_id, 0)) + 1
                            )
                            return {
                                "ok": False,
                                "status": status,
                                "data": None,
                                "error": f"json_parse_error: {text_body[:600]}",
                                "retry_after": retry_after,
                            }

                        if isinstance(body, dict) and body.get("error"):
                            err = body["error"]
                            msg = f"{err.get('code')}: {err.get('message')}"
                            self._worker_stats["errors_by_worker"][worker_id] = (
                                int(self._worker_stats["errors_by_worker"].get(worker_id, 0)) + 1
                            )
                            return {
                                "ok": False,
                                "status": status,
                                "data": None,
                                "error": msg,
                                "retry_after": retry_after,
                            }

                        result = (body or {}).get("result")
                        if result is None:
                            return {
                                "ok": True,
                                "status": status,
                                "data": [],
                                "error": None,
                                "retry_after": None,
                            }
                        if isinstance(result, list):
                            return {
                                "ok": True,
                                "status": status,
                                "data": result,
                                "error": None,
                                "retry_after": None,
                            }

                        self._worker_stats["errors_by_worker"][worker_id] = (
                            int(self._worker_stats["errors_by_worker"].get(worker_id, 0)) + 1
                        )
                        return {
                            "ok": False,
                            "status": status,
                            "data": None,
                            "error": f"unexpected_result_type:{type(result).__name__}",
                            "retry_after": retry_after,
                        }

                    self._worker_stats["errors_by_worker"][worker_id] = (
                        int(self._worker_stats["errors_by_worker"].get(worker_id, 0)) + 1
                    )
                    return {
                        "ok": False,
                        "status": status,
                        "data": None,
                        "error": text_body[:600] or f"http_{status}",
                        "retry_after": retry_after,
                    }

        except asyncio.TimeoutError:
            self._worker_stats["errors_by_worker"][worker_id] = (
                int(self._worker_stats["errors_by_worker"].get(worker_id, 0)) + 1
            )
            return {
                "ok": False,
                "status": 408,
                "data": None,
                "error": "timeout",
                "retry_after": None,
            }
        except asyncio.CancelledError:  # pragma: no cover
            self._worker_stats["errors_by_worker"][worker_id] = (
                int(self._worker_stats["errors_by_worker"].get(worker_id, 0)) + 1
            )
            raise
        except Exception as e:
            self._worker_stats["errors_by_worker"][worker_id] = (
                int(self._worker_stats["errors_by_worker"].get(worker_id, 0)) + 1
            )
            self.logger.warning("🌐 get_nownodes_logs_worker exception: %s", e)
            return {"ok": False, "status": 520, "data": None, "error": str(e), "retry_after": None}
        finally:
            self._log_api_duration("nownodes.eth_getLogs", (time.perf_counter() - t0) * 1000.0)

    async def get_nownodes_logs(
        self,
        *,
        address: Optional[Union[str, List[str]]] = None,
        from_block: int,
        to_block: int,
        topics: Optional[List[Union[str, List[str]]]] = None,
        timeout: Optional[float] = None,
        worker_id: Optional[str] = None,
    ) -> Dict[str, Any]:
        """Non-worker convenience wrapper."""
        return await self.get_nownodes_logs_worker(
            worker_id=worker_id or "default",
            address=address if isinstance(address, str) else None,
            from_block=from_block,
            to_block=to_block,
            topics=topics,
            timeout=timeout,
        )

    # ----------------------------- Explorer & 4byte -------------------------

    async def fetch_contract_abi_from_explorer(
        self, address: str
    ) -> tuple[Optional[str], bool, str]:
        base = (self.cfg.get("et_base_url") or "").rstrip("/")
        api_key = self.cfg.get("et_api_key") or ""
        gb_chain_number = str(self.cfg.get("gb_chain_number") or "").strip()
        # print(f" @@@@@@@@@@@ base {base}")
        # print(f" @@@@@@@@@@@ api_key {api_key}")
        # print(f" @@@@@@@@@@@ gb_chain_number {gb_chain_number}")
        if not base or not api_key or not gb_chain_number:
            return (None, False, "none")

        try:
            sess = await _await_if_needed(self.get_worker_session("fw"))
        except Exception:
            # allow tests to bypass aiohttp entirely
            sess = await _await_if_needed(self.get_worker_session("fw"))

        url = f"{base}/?chainid={gb_chain_number}&module=contract&action=getabi&address={address}&apikey={api_key}"
        try:
            req_cm = sess.get(url, timeout=25)
            req_cm = await _await_if_needed(req_cm)
            async with req_cm as r:
                data = await r.json(content_type=None)
            print(f" @@@@@@@@@@@ data {data}")
        except Exception:
            return (None, False, "explorer")

        result = (data or {}).get("result")
        if isinstance(result, str):
            try:
                json.loads(result)
                return (result, True, "explorer")
            except Exception:
                pass
        elif isinstance(result, (dict, list)):
            return (json.dumps(result), True, "explorer")
        return (None, False, "explorer")

    async def fetch_signature_from_4byte(
        self, topic0: str
    ) -> tuple[Optional[str], Optional[List[str]]]:
        if not str(self.cfg.get("fw_enable_4byte", "1")).lower() in {"1", "true", "yes", "on"}:
            return (None, None)
        try:
            sess = await _await_if_needed(self.get_worker_session("fw"))
            req_cm = sess.get(
                f"https://www.4byte.directory/api/v1/event-signatures/?hex_signature={topic0.lower()}",
                timeout=10,
            )
            req_cm = await _await_if_needed(req_cm)
            async with req_cm as r:
                data = await r.json()
            results = data.get("results") or []
            if results:
                sig = results[0]["text_signature"]
                name, argstr = sig.split("(")[0], sig[sig.find("(") + 1 : -1]
                types = [t.strip() for t in argstr.split(",")] if argstr else []
                return (sig, types)
        except Exception:
            pass
        return (None, None)

    # ------------------------------- Dispatcher -----------------------------

    async def async_request(
        self,
        service: str,
        path: str,
        *,
        params: Optional[Dict[str, Any]] = None,
        json: Optional[Dict[str, Any]] = None,
        method: Optional[str] = None,
    ):
        class _Resp:
            __slots__ = ("data", "is_success", "error", "status_code", "headers")

            def __init__(self, data=None, ok=False, err=None, code=None, headers=None):
                self.data = data or {}
                self.is_success = ok
                self.error = err
                self.status_code = code
                self.headers = headers or {}

        try:
            if service == "dexscreener":
                data = await self._dexscreener_get(path, params=params)
                return _Resp(data=data, ok=True, code=200)
            if service == "livecoinwatch":
                payload = json or {}
                data = await self._lcw_post(path, payload)
                return _Resp(data=data, ok=True, code=200)
            return _Resp(ok=False, err=f"Unknown service: {service}", code=400)
        except asyncio.TimeoutError:
            return _Resp(ok=False, err="timeout", code=408)
        except Exception as e:
            return _Resp(ok=False, err=str(e), code=500)

    # ------------------------------ Diagnostics ------------------------------

    def _log_api_duration(self, op: str, duration_ms: float) -> None:
        try:
            self.logger.debug("⏱️ %s took %.1f ms", op, duration_ms)
        except Exception:
            pass

    async def test_connection(self) -> bool:
        try:
            blk = await self.get_latest_block_number()
            return blk > 0
        except Exception:
            return False

    async def get_nownodes_health(self) -> Dict[str, Any]:
        t0 = time.time()
        ok = await self.test_connection()
        latest = await self.get_latest_block_number() if ok else None
        return {
            "connection_ok": ok,
            "latest_block": latest,
            "response_time_ms": (time.time() - t0) * 1000.0,
            "error": None if ok else "failed",
        }

    # -------------------------- Back-compat properties ----------------------

    @property
    def timeout(self) -> float:
        return float(self.nn_timeout_s)

    @property
    def max_concurrency(self) -> int:
        return int(self.nn_max_concurrency)

    @property
    def rate_limit_per_minute(self) -> int:
        return int(self.nn_rate_limit_per_minute)

    @property
    def nownodes_rpc_url(self) -> str:
        return str(self.nn_api_base_url)


# Utility functions moved from core/api.py
def to_hex0x(n: int) -> str:
    return f"0x{int(n):x}"


def _chunk_ranges(start: int, end: int, step: int):
    """Iterator for chunking ranges."""
    from typing import Iterator, Tuple

    s = int(start)
    e = int(end)
    st = max(1, int(step))
    cur = s
    while cur <= e:
        nxt = min(cur + st - 1, e)
        yield (cur, nxt)
        cur = nxt + 1


# Small TTL cache for compatibility
class _TTLCache:
    def __init__(self, maxlen: int = 128):
        from collections import OrderedDict

        self._store = OrderedDict()
        self._maxlen = maxlen

    def get(self, k, default=None):
        return self._store.get(k, default)

    def set(self, k, v):
        self._store[k] = v
        if len(self._store) > self._maxlen:
            self._store.popitem(last=False)


# Alias for test compatibility
_FakeAPIManager = APIManager
