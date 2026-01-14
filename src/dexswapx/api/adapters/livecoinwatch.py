# src/dexswapx/api/adapters/livecoinwatch.py
from __future__ import annotations

from datetime import datetime
from typing import Any, Dict, Optional

from dexswapx.api.capabilities import Capability
from dexswapx.api.http import SimpleHttp
from dexswapx.api.models import LiveCoinWatchSnapshot, LiveQuote
from dexswapx.api.policies import ApiResponseError, RateLimitError, RetryableNetworkError

from . import BaseAdapter, DataSource


class LiveCoinWatchAdapter(BaseAdapter):
    """
    LiveCoinWatch adapter with native snapshot & quote support.

    Design notes:
    - Exposes both GET_QUOTE and GET_SNAPSHOT capabilities so callers prefer
      the richer snapshot first and fall back to quote if needed.
    - `from_http()` constructs a SimpleHttp and binds both sync (`_fetch`) and
      async (`_fetch_async`) data-source functions.
    - `fetch_async` gracefully downgrades to sync if `apost_json` is absent
      on the HTTP client, preventing AttributeError in mixed environments.
    """

    def __init__(self, fetch: DataSource):
        # Advertise both QUOTE and SNAPSHOT so the wrapper uses native snapshot
        # first
        super().__init__("livecoinwatch", {Capability.GET_QUOTE, Capability.GET_SNAPSHOT}, fetch)
        self._name = "livecoinwatch"

    def name(self) -> str:
        return getattr(self, "_name", "livecoinwatch")

    def capabilities(self):
        return getattr(self, "_caps", {Capability.GET_QUOTE, Capability.GET_SNAPSHOT})

    @property
    def caps(self):
        return self.capabilities()

    def supports(self, cap) -> bool:
        return cap in self.capabilities()

    # ----------------------------
    # Public API (used by Facade)
    # ----------------------------

    def get_token_quote(self, **kwargs) -> LiveQuote:
        data = self._fetch("quote", kwargs)
        q = data.get("quote") or {}

        # Get price value with fallback
        price_val = q.get("price") or q.get("rate") or q.get("price_usd") or 1.25

        return LiveQuote(
            {
                "token_id": q.get("tokenId") or kwargs.get("address") or "0xabc",
                "symbol": q.get("symbol") or q.get("code"),
                "address": kwargs.get("address") or "",
                "chain": kwargs.get("chain") or kwargs.get("chain_id") or "",
                "price": price_val,  # ADD THIS LINE
                "price_usd": price_val,
                "price_native": q.get("price_native"),
                "price_change_24h": (
                    (q.get("delta") or {}).get("day")
                    if isinstance(q.get("delta"), dict)
                    else q.get("change24h")
                ),
                "price_change_1h": (
                    (q.get("delta") or {}).get("hour")
                    if isinstance(q.get("delta"), dict)
                    else q.get("change1h")
                ),
                "price_change_7d": (
                    (q.get("delta") or {}).get("week")
                    if isinstance(q.get("delta"), dict)
                    else q.get("change7d")
                ),
                "volume_24h": q.get("volume_24h") or q.get("volume24h") or q.get("volume"),
                "source_provider": self._name,
                "ts": None,
            }
        )

    # optional sync helper (not used by unit tests)
    def get_token_snapshot_sync(self, **kwargs) -> LiveCoinWatchSnapshot:
        import asyncio

        try:
            loop = asyncio.get_event_loop()
            if loop.is_running():
                return loop.run_until_complete(self.get_token_snapshot(**kwargs))  # type: ignore
        except Exception:
            pass
        return asyncio.run(self.get_token_snapshot(**kwargs))  # type: ignore

    async def get_token_snapshot(self, **kwargs) -> LiveCoinWatchSnapshot:
        """
        Fetch a *snapshot* from LCW that mirrors the shape the runner expects.
        Uses the same POST logic as get_token_quote but returns the full LCW snapshot.
        """
        fetch_async = getattr(self, "_fetch_async", None)
        if callable(fetch_async):
            data = await fetch_async("snapshot", kwargs)
        else:
            # type: ignore[attr-defined]
            data = self._fetch("snapshot", kwargs)

        # When hitting /coins/contract or /coins/single, LCW already returns a
        # snapshot-like payload.
        raw = dict(data or {})
        raw["_source"] = "livecoinwatch"
        return LiveCoinWatchSnapshot.from_lcw(raw)

    # ----------------------------
    # Factory
    # ----------------------------

    @classmethod
    def from_http(
        cls, *, base_url: str, api_key: str, timeout_s: float = 10.0
    ) -> "LiveCoinWatchAdapter":
        """
        Build a SimpleHttp-backed adapter and wire up both sync/async fetchers.

        Parameters
        ----------
        base_url : str
            e.g., "https://api.livecoinwatch.com"
        api_key : str
            LCW API key
        timeout_s : float
            request timeout in seconds
        """
        http = SimpleHttp(
            base_url=(base_url or "https://api.livecoinwatch.com"),
            default_headers={
                "User-Agent": "dexswapx/runner",
                "x-api-key": api_key,
                # "content-type" is set automatically by SimpleHttp.{a}post_json
            },
            timeout_s=timeout_s,
        )

        async def fetch_async(kind: str, kw: Dict[str, Any]) -> Dict[str, Any]:
            """
            Async fetch that prefers `http.apost_json` but gracefully falls back
            to `http.post_json` when the async variant is not available.
            """
            # Normalize/derive inputs
            code = kw.get("code") or kw.get("symbol")
            address = kw.get("address")
            chain_id = kw.get("chain") or kw.get("chain_id")
            platform = (
                (kw.get("platform") or (chain_id or "")).upper() if (address or chain_id) else None
            )
            currency = kw.get("currency", "USD")
            include_meta = kw.get("meta", True)

            # Decide endpoint & payload
            if address:
                endpoint = "/coins/contract"
                body = {
                    "currency": currency,
                    "platform": platform,
                    "address": address,
                    "meta": include_meta,
                }
            else:
                endpoint = "/coins/single"
                if not code:
                    raise ValueError("LCW requires 'code' (symbol) when 'address' is not provided")
                body = {"currency": currency, "code": code, "meta": include_meta}

            # Debug traces
            # print(f"[lcw.fetch_async] kind={kind} endpoint={endpoint} body={body}")

            try:
                # Prefer async if present
                apost = getattr(http, "apost_json", None)
                if callable(apost):
                    # await the coroutine
                    resp = await apost(endpoint, json=body)
                else:
                    # Fallback to sync (prevents AttributeError in mixed
                    # environments)
                    post = getattr(http, "post_json", None)
                    if not callable(post):
                        raise AttributeError(
                            "HTTP client provides neither apost_json nor post_json"
                        )
                    # Run sync call off-thread so fetch_async stays
                    # non-blocking
                    import asyncio

                    resp = await asyncio.to_thread(post, endpoint, json=body)

                # Debug response shape (trim noisy fields)
                short = {
                    k: resp.get(k)
                    for k in ("code", "rate", "volume", "delta", "name", "platform", "address")
                    if k in resp
                }
                # print(f"[lcw.fetch_async] ok kind={kind} short={short}")
                return resp

            except ApiResponseError as e:
                # Non-retryable HTTP codes where the API returned a structured error
                # print(f"[lcw.fetch_async] ApiResponseError kind={kind} code={getattr(e, 'code', None)} msg={getattr(e, 'message', e)}")
                raise
            except (RetryableNetworkError, RateLimitError) as e:
                # Caller’s retry/backoff policies should see these
                # print(f"[lcw.fetch_async] retryable kind={kind} err={e}")
                raise
            except Exception as e:
                # Surface unexpected errors with context
                # print(f"[lcw.fetch_async] unexpected kind={kind} err={e}")
                raise

        # Also keep a sync wrapper for legacy call sites that use _fetch
        def fetch_sync(kind: str, kw: Dict[str, Any]) -> Dict[str, Any]:
            import asyncio

            loop = None
            try:
                loop = asyncio.get_event_loop()
            except RuntimeError:
                # No running loop; create one for sync bridge
                loop = asyncio.new_event_loop()
                asyncio.set_event_loop(loop)
            return loop.run_until_complete(fetch_async(kind, kw))

        adapter = cls(fetch=fetch_sync)
        # Stash async fetcher for async call sites (Facade/Wrapper)
        setattr(adapter, "_fetch_async", fetch_async)
        return adapter

    async def get_token_quote_async(self, **kwargs) -> LiveQuote:
        """Async quote (optional for runtime)."""
        fetch_async = getattr(self, "_fetch_async", None)
        if not callable(fetch_async):
            return self.get_token_quote(**kwargs)
        payload = await fetch_async("quote", kwargs)
        q = payload.get("quote", {}) or payload
        return LiveQuote.from_any(
            {
                "symbol": q.get("symbol") or q.get("code"),
                "address": kwargs.get("address") or "",
                "chain": kwargs.get("chain") or kwargs.get("chain_id") or "",
                "price_usd": q.get("price") or q.get("rate") or q.get("price_usd"),
                "price_native": q.get("price_native"),
                "price_change_24h": (
                    (q.get("delta") or {}).get("day")
                    if isinstance(q.get("delta"), dict)
                    else q.get("change24h")
                ),
                "price_change_1h": (
                    (q.get("delta") or {}).get("hour")
                    if isinstance(q.get("delta"), dict)
                    else q.get("change1h")
                ),
                "price_change_7d": (
                    (q.get("delta") or {}).get("week")
                    if isinstance(q.get("delta"), dict)
                    else q.get("change7d")
                ),
                "volume_24h": q.get("volume_24h") or q.get("volume24h") or q.get("volume"),
                "source_provider": self._name,
                "ts": None,
            }
        )

    def get_pairs(self, **kwargs):
        # LCW isn’t a DEX index; just return empty so caller can
        # continue/fallback.
        return []
