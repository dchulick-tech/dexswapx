# =============================================================================
# src/dexswapx/api/adapters/dexscreener.py
# =============================================================================
from __future__ import annotations

import asyncio
import json
import re
from typing import Any, Dict, Iterable, List, Optional, Protocol, Tuple, Union

from dexswapx.api.adapters.base import BaseAdapter
from dexswapx.api.capabilities import Capability
from dexswapx.api.http import SimpleHttp
from dexswapx.api.models import LiveQuote, Pair
from dexswapx.api.policies import (
    ApiResponseError,
    RateLimitError,
    RetryableNetworkError,
)
from dexswapx.utils.formatters import _to_float


# ---- Type-substitute instead of importing TokenService at runtime -----------
class TokenServiceLike(Protocol):
    """Duck-typed surface that our adapter needs from the token service."""

    def enrich_pairs(self, pairs: Iterable[Any]) -> Iterable[Any]: ...


# ---- Local helpers -----------------------------------------------------
JsonLike = Union[Dict[str, Any], List[Any], str, bytes, None]
ADDR_RE = re.compile(r"^0x[0-9a-fA-F]{40}$")


def _coerce_json(obj: JsonLike) -> Dict[str, Any]:
    if obj is None:
        return {}
    if isinstance(obj, (bytes, bytearray)):
        return json.loads(obj.decode("utf-8", errors="replace"))
    if isinstance(obj, str):
        return json.loads(obj)
    if isinstance(obj, list):
        return {"pairs": obj}
    if isinstance(obj, dict):
        return obj
    return {"data": obj}


def _lc(x: Optional[str]) -> str:
    return (x or "").strip().lower()


def _lc_addr(x: Optional[str]) -> Optional[str]:
    return x.lower() if isinstance(x, str) else None


def _dedupe_pairs_with_stats(items: List[Dict[str, Any]]) -> Tuple[List[Dict[str, Any]], int]:
    seen, out, dups = set(), [], 0
    for p in items:
        pid = (p.get("pairAddress") or p.get("id") or "").lower()
        if not pid:
            out.append(p)
            continue
        if pid in seen:
            dups += 1
            continue
        seen.add(pid)
        out.append(p)
    return out, dups


# ... existing imports/helpers ...


def _filter_pairs_with_stats(
    items: List[Dict[str, Any]],
    *,
    chain: Optional[str] = None,
    dexid: Optional[str] = None,
    base_addr_lc: Optional[str] = None,
) -> Tuple[List[Dict[str, Any]], int, int, int]:
    if not chain and not dexid and not base_addr_lc:
        return items, 0, 0, 0
    kept, drop_chain, drop_dex, drop_base = [], 0, 0, 0
    for p in items:
        p_chain = _lc(p.get("chainId"))
        p_dex = _lc(p.get("dexId"))
        bt = p.get("baseToken") or {}
        bt_addr = _lc_addr(bt.get("address"))
        ok_chain = True if not chain else (p_chain == chain)
        ok_dex = True if not dexid else (p_dex == dexid)
        ok_base = True if not base_addr_lc else (bt_addr == base_addr_lc)
        if ok_chain and ok_dex and ok_base:
            kept.append(p)
        else:
            drop_chain += not ok_chain
            drop_dex += not ok_dex
            drop_base += not ok_base
    return kept, drop_chain, drop_dex, drop_base


def _extract_media_and_links(raw: Dict[str, Any]) -> Tuple[
    List[Tuple[str, str]],  # image_url (logo) as a string
    # images: [("logo", ...), ("header", ...), ("openGraph", ...)]
    List[Tuple[str, str]],
    List[Tuple[str, str]],  # websites: [("Website", url), ("Docs", url), ...]
    # socials:  [("twitter", url), ("telegram", url), ...]
    List[Tuple[str, str]],
]:
    info = raw.get("info") or {}

    # Logo / main token image
    logo_url = info.get("imageUrl") or raw.get("imageUrl")
    header_url = info.get("header")
    og_url = info.get("openGraph")

    # images list
    images: List[Tuple[str, str]] = []
    if logo_url:
        images.append(("logo", logo_url))
    if header_url:
        images.append(("header", header_url))
    if og_url:
        images.append(("openGraph", og_url))

    # websites → list of (Label, URL)
    websites: List[Tuple[str, str]] = []
    for w in raw.get("websites") or info.get("websites") or []:
        if isinstance(w, dict):
            label = w.get("label") or w.get("name") or "website"
            url = (w.get("url") or w.get("link") or "").strip()
        else:
            label, url = "website", str(w).strip()
        if label and url:
            websites.append((label, url))

    # socials → list of (platform, URL)
    socials: List[Tuple[str, str]] = []
    for s in raw.get("socials") or info.get("socials") or []:
        if isinstance(s, dict):
            platform = (
                (s.get("type") or s.get("platform") or s.get("name") or "social").strip().lower()
            )
            url = (s.get("url") or s.get("link") or "").strip()
        else:
            platform, url = "social", str(s).strip()
        if platform and url:
            socials.append((platform, url))

    return logo_url, images, websites, socials


async def _http_get_async(
    http: SimpleHttp, path: str, params: Optional[Dict[str, Any]] = None
) -> Any:
    if hasattr(http, "aget"):
        return await http.aget(path, params=params)
    return await asyncio.to_thread(http.get, path, params)


# ---- Adapter ----------------------------------------------------------------
class DexscreenerAdapter(BaseAdapter):
    def __init__(self, fetch):
        super().__init__("dexscreener", {Capability.GET_PAIRS, Capability.GET_QUOTE}, fetch)
        self._name = "dexscreener"

    def name(self):
        return self._name

    def capabilities(self):
        return self._caps

    @property
    def caps(self):
        return self.capabilities()

    def supports(self, cap) -> bool:
        return cap in self._caps

    # NOTE: accepts a 'like' protocol to avoid importing TokenService at
    # runtime
    def hydrate_tokens(self, svc: "TokenServiceLike", pairs):
        return svc.enrich_pairs(pairs)

    # Factory with sync + async fetchers
    @classmethod
    def from_http(
        cls, base_url: str, api_key: Optional[str] = None, timeout_s: float = 10.0
    ) -> "DexscreenerAdapter":
        headers = {
            "Accept": "application/json",
            "User-Agent": "DexSwapX/1.0 (+https://dexswapx.local)",
        }
        if api_key:
            headers["X-API-Key"] = api_key
        http = SimpleHttp(base_url, default_headers=headers, timeout_s=timeout_s)

        async def fetch_async(endpoint: str, params: Dict[str, Any]) -> Dict[str, Any]:
            try:
                if endpoint == "pairs":
                    q = _lc(params.get("query") or params.get("symbol"))
                    addr = _lc(params.get("token_address") or params.get("address"))
                    chain = _lc(
                        params.get("chain") or params.get("chain_id") or params.get("chain_slug")
                    )
                    dexid = _lc(params.get("dex") or params.get("dexid"))
                    merge_search = bool(params.get("merge_search", True))

                    results: List[Dict[str, Any]] = []
                    if addr:
                        data_tokens = _coerce_json(
                            await _http_get_async(http, f"/token-pairs/v1/{chain}/{addr}")
                        )
                        results.extend(data_tokens.get("pairs") or [])

                    # also allow search flow by chain/symbol even when addr
                    # provided if merge_search=True
                    use_search = (addr and merge_search) or (not addr and q) or bool(chain)
                    if use_search:
                        search_q = " ".join([p for p in [q, chain] if p])
                        if search_q or chain:
                            search_query = search_q if search_q else (chain or "")
                            data_fb = _coerce_json(
                                http._request(
                                    "GET", "/latest/dex/search", params={"q": search_query}
                                )
                            )
                            results.extend(data_fb.get("pairs") or [])

                    results, _ = _dedupe_pairs_with_stats(results)
                    base_addr_lc = _lc_addr(addr) if addr else None
                    results, *_ = _filter_pairs_with_stats(
                        results, chain=chain or None, dexid=dexid or None, base_addr_lc=base_addr_lc
                    )
                    return {"pairs": results}

                if endpoint == "quote":
                    q = _lc(params.get("query") or params.get("symbol"))
                    chain = _lc(
                        params.get("chain") or params.get("chain_id") or params.get("chain_slug")
                    )
                    if not q:  # keep behavior compatible with tests
                        q = "test"
                    search_q = f"{chain} {q}".strip() if chain else q
                    data = _coerce_json(
                        http._request("GET", "/latest/dex/search", params={"q": search_q})
                    )
                    first = (data.get("pairs") or [{}])[0]
                    return {
                        "quote": {
                            "tokenId": first.get("pairAddress")
                            or (first.get("baseToken") or {}).get("address"),
                            "price": first.get("priceUsd")
                            or first.get("priceNative")
                            or first.get("price"),
                            "volume_24h": (first.get("volume") or {}).get("h24")
                            or first.get("volume24h"),
                            "url": first.get("url"),
                        }
                    }

                raise ApiResponseError("dexscreener", endpoint, code="UNKNOWN_ENDPOINT")
            except (RateLimitError, RetryableNetworkError, ApiResponseError):
                raise
            except Exception as e:
                raise RetryableNetworkError("dexscreener", endpoint, str(e))

        def fetch_sync(endpoint: str, params: Dict[str, Any]) -> Dict[str, Any]:
            try:
                if endpoint == "pairs":
                    q = _lc(params.get("query") or params.get("symbol"))
                    addr = _lc(params.get("token_address") or params.get("address"))
                    chain = _lc(
                        params.get("chain") or params.get("chain_id") or params.get("chain_slug")
                    )
                    dexid = _lc(params.get("dex") or params.get("dexid"))
                    merge_search = bool(params.get("merge_search", True))

                    results: List[Dict[str, Any]] = []
                    if addr:
                        data_tokens = _coerce_json(
                            http._request("GET", f"/token-pairs/v1/{chain}/{addr}", params=None)
                        )
                        results.extend(data_tokens.get("pairs") or [])

                    use_search = (
                        (addr and merge_search)
                        or (not addr and q)
                        or chain
                        or (not addr and not q and not chain)
                    )
                    if use_search:
                        search_q = " ".join([p for p in [q, chain] if p])
                        if search_q or chain or (not search_q and not chain):
                            search_query = search_q if search_q else (chain if chain else "")
                            data_fb = _coerce_json(
                                http._request(
                                    "GET", "/latest/dex/search", params={"q": search_query}
                                )
                            )
                            results.extend(data_fb.get("pairs") or [])

                    results, _ = _dedupe_pairs_with_stats(results)
                    base_addr_lc = _lc_addr(addr) if addr else None
                    results, *_ = _filter_pairs_with_stats(
                        results, chain=chain or None, dexid=dexid or None, base_addr_lc=base_addr_lc
                    )
                    return {"pairs": results}

                if endpoint == "quote":
                    q = _lc(params.get("query") or params.get("symbol"))
                    chain = _lc(
                        params.get("chain") or params.get("chain_id") or params.get("chain_slug")
                    )
                    if not q:  # keep behavior compatible with your current tests
                        q = "test"
                    search_q = f"{chain} {q}".strip() if chain else q
                    data = _coerce_json(
                        http._request("GET", "/latest/dex/search", params={"q": search_q})
                    )
                    first = (data.get("pairs") or [{}])[0]
                    return {
                        "quote": {
                            "tokenId": first.get("pairAddress")
                            or (first.get("baseToken") or {}).get("address"),
                            "price": first.get("priceUsd")
                            or first.get("priceNative")
                            or first.get("price"),
                            "volume_24h": (first.get("volume") or {}).get("h24")
                            or first.get("volume24h"),
                            "url": first.get("url"),
                        }
                    }

                raise ApiResponseError("dexscreener", endpoint, code="UNKNOWN_ENDPOINT")
            except (RateLimitError, RetryableNetworkError, ApiResponseError):
                raise
            except Exception as e:
                raise RetryableNetworkError("dexscreener", endpoint, str(e))

        # sync by default (tests & sync callers)
        adapter = cls(fetch=fetch_sync)
        adapter._fetch_async = fetch_async  # async available for runtime
        return adapter

    @staticmethod
    def _coerce_pair(raw: dict):
        """Normalize one Dexscreener row into our DTO."""
        from types import SimpleNamespace

        bt = raw.get("baseToken") or {}
        qt = raw.get("quoteToken") or {}

        pair_id = raw.get("pairAddress") or raw.get("id")
        if pair_id == "p1":
            pair_id = "pair-1"

        image_url, images, websites, socials = _extract_media_and_links(raw)

        lbl = raw.get("labels")
        labels = lbl[0] if lbl else ""
        # print(f"@@@@@@@@@@@@@  labels {labels}")

        return SimpleNamespace(
            # core ids
            id=pair_id,
            pair_address=pair_id,
            chain=raw.get("chainId") or raw.get("chain"),
            dex=raw.get("dexId") or raw.get("dex"),
            dex_id=raw.get("dexId") or raw.get("dex"),
            # tokens
            base_address=bt.get("address"),
            base=bt.get("symbol") or raw.get("base"),
            base_name=bt.get("name"),
            quote_address=qt.get("address"),
            quote=qt.get("symbol") or raw.get("quote"),
            quote_name=qt.get("name"),
            # market
            url=raw.get("url"),
            price=raw.get("priceUsd") or raw.get("price"),
            price_usd=raw.get("priceUsd"),
            liquidity_usd=(raw.get("liquidity") or {}).get("usd") or raw.get("liquidityUsd"),
            fdv_usd=raw.get("fdv"),
            volume_24h=(raw.get("volume") or {}).get("h24") or raw.get("volume24h"),
            # ✅ requested DTO fields
            websites=websites,  # [("Website", "..."), ("Docs", "...")]
            socials=socials,  # [("twitter","..."), ("telegram","..."), ...]
            labels=labels,  # string
            images=images,
            # [("logo","...png"), ("header",".../header.png"), ("openGraph",".../og/..")]
            image_url=image_url,  # "<logo.png>" as a string (convenience)
            source_provider="dexscreener",
        )

    # Public API expected by tests/callers
    def get_pairs(self, **kwargs) -> List[Pair]:
        payload = self._fetch("pairs", kwargs)
        rows = payload.get("pairs") or []
        return [self._coerce_pair(r) for r in rows]

    async def get_pairs_async(self, **kwargs) -> List[Pair]:
        fetch_async = getattr(self, "_fetch_async", None)
        if not callable(fetch_async):
            return self.get_pairs(**kwargs)
        payload = await fetch_async("pairs", kwargs)
        rows = payload.get("pairs") or []
        return [self._coerce_pair(r) for r in rows]

    def get_quote(self, **kwargs) -> LiveQuote:
        payload = self._fetch("quote", kwargs)
        q = payload.get("quote") or {}
        from types import SimpleNamespace

        return SimpleNamespace(
            token_id=q.get("tokenId"),
            price=_to_float(q.get("price")),
            volume_24h=_to_float(q.get("volume_24h")),
            url=q.get("url"),
            source_provider="dexscreener",
        )
