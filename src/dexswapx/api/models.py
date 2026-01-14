# src/dexswapx/api/models.py
from __future__ import annotations

from dataclasses import dataclass, field
from datetime import datetime
from typing import Any, Dict, List, Optional, Tuple


@dataclass
class Pair:
    id: Optional[str] = None
    pair_address: Optional[str] = None
    base: Optional[str] = None
    quote: Optional[str] = None
    base_address: Optional[str] = None
    quote_address: Optional[str] = None
    base_name: Optional[str] = None
    quote_name: Optional[str] = None
    chain: Optional[str] = None
    dex: Optional[str] = None
    price: Optional[float] = None
    liquidity_usd: Optional[float] = None
    volume_24h: Optional[float] = None
    price_change_24h: Optional[float] = None
    url: Optional[str] = None
    image_url: Optional[str] = None
    images: List[Tuple[str, str]] = field(default_factory=list)
    # Changed to dict for JSON serialization
    links: Dict[str, str] = field(default_factory=dict)
    # Keep websites and socials for backwards compatibility
    websites: List[str] = field(default_factory=list)
    socials: List[str] = field(default_factory=list)
    labels: Optional[str] = None
    source_provider: Optional[str] = None
    raw: Optional[dict] = None

    @classmethod
    def from_dexscreener(cls, raw: Dict[str, Any]) -> "Pair":
        """Create Pair from DexScreener API response with proper image/link handling."""
        bt = raw.get("baseToken") or {}
        qt = raw.get("quoteToken") or {}
        info = raw.get("info") or {}

        # Extract images - collect all image types
        images: List[Tuple[str, str]] = []
        image_url = None

        # Primary logo image from info
        if info.get("imageUrl"):
            images.append(("logo", info["imageUrl"]))
            image_url = info["imageUrl"]

        # Fallback to base token image if no info image
        if not image_url and bt.get("image"):
            images.append(("logo", bt["image"]))
            image_url = bt["image"]

        # Additional image types from info - default to "logo" if kind is None
        if info.get("header"):
            images.append(("header", info["header"]))
        if info.get("openGraph"):
            images.append(("opengraph", info["openGraph"]))

        # Handle any other images where kind might be None - default to "logo"
        for img_key, img_url in info.items():
            if img_key.endswith("Url") and img_key != "imageUrl" and img_url:
                # Extract kind from key name (e.g., "headerUrl" -> "header")
                kind = img_key.replace("Url", "").lower()
                if not kind:  # if kind is None or empty, default to "logo"
                    kind = "logo"
                # Avoid duplicates
                if not any(existing[0] == kind and existing[1] == img_url for existing in images):
                    images.append((kind, img_url))

        # Extract links as dictionary for JSON serialization
        links_dict: Dict[str, str] = {}
        websites = []  # Will contain (name, url) tuples
        socials = []  # Will contain (platform, url) tuples

        # Process websites from info
        for w in info.get("websites") or []:
            if isinstance(w, dict):
                url = w.get("url")
                if url:
                    label = w.get("label") or "website"
                    links_dict[label] = url
                    websites.append((label, url))
            elif isinstance(w, str):
                # Use index to create unique keys for multiple websites
                key = (
                    f"website{len([k for k in links_dict.keys() if k.startswith('website')]) + 1}"
                    if any(k.startswith("website") for k in links_dict.keys())
                    else "website"
                )
                links_dict[key] = w
                websites.append((key, w))

        # Process socials from info
        for s in info.get("socials") or []:
            if isinstance(s, dict):
                url = s.get("url")
                if url:
                    platform = s.get("type") or "other"
                    links_dict[platform.lower()] = url
                    socials.append((platform.lower(), url))
            elif isinstance(s, str):
                links_dict["other"] = s
                socials.append(("other", s))

        # Check base token for additional links
        if bt.get("website"):
            website_url = bt["website"]
            if not any(url_pair[1] == website_url for url_pair in websites):
                if "website" not in links_dict:
                    links_dict["website"] = website_url
                    websites.append(("website", website_url))
                else:
                    # Find next available website key
                    counter = 2
                    while f"website{counter}" in links_dict:
                        counter += 1
                    key = f"website{counter}"
                    links_dict[key] = website_url
                    websites.append((key, website_url))

        # Check for social links in base token
        for social_key in ["twitter", "telegram", "discord", "github"]:
            if bt.get(social_key):
                social_url = bt[social_key]
                if not any(url_pair[1] == social_url for url_pair in socials):
                    links_dict[social_key] = social_url
                    socials.append((social_key, social_url))

        # Add DexScreener pair URL as website
        if raw.get("url"):
            dex_url = raw["url"]
            if not any(url_pair[1] == dex_url for url_pair in websites):
                links_dict["dexscreener"] = dex_url
                websites.append(("dexscreener", dex_url))

        return cls(
            id=raw.get("pairAddress") or raw.get("id"),
            pair_address=raw.get("pairAddress") or raw.get("id"),
            base=bt.get("symbol") or raw.get("base"),
            quote=qt.get("symbol") or raw.get("quote"),
            base_address=bt.get("address") or raw.get("base_address"),
            quote_address=qt.get("address") or raw.get("quote_address"),
            base_name=bt.get("name"),
            quote_name=qt.get("name"),
            chain=raw.get("chainId") or raw.get("chain"),
            dex=raw.get("dexId") or raw.get("dex"),
            price=float(raw.get("priceUsd") or raw.get("price") or 0),
            liquidity_usd=(
                (raw.get("liquidity") or {}).get("usd")
                if isinstance(raw.get("liquidity"), dict)
                else raw.get("liquidity_usd")
            ),
            volume_24h=(
                (raw.get("volume") or {}).get("h24")
                if isinstance(raw.get("volume"), dict)
                else raw.get("volume_24h")
            ),
            price_change_24h=(
                (raw.get("priceChange") or {}).get("h24")
                if isinstance(raw.get("priceChange"), dict)
                else raw.get("price_change_24h")
            ),
            url=raw.get("url"),
            image_url=image_url,
            images=images,  # Now includes logo, header, and opengraph images
            links=links_dict,  # Dictionary for JSON serialization
            websites=websites,  # For backwards compatibility
            socials=socials,  # For backwards compatibility
            labels=list(raw.get("labels") or []),
            source_provider="dexscreener",
            raw=raw,
        )


# ---- Chain/Logs primitives ----
@dataclass
class Block:
    number: int
    hash: Optional[str] = None
    # accept either int seconds or datetime; adapters use _to_ts(...)
    timestamp: Optional[Any] = None
    parent_hash: Optional[str] = None
    tx_count: Optional[int] = None
    source_provider: Optional[str] = None
    raw: Optional[dict] = None


@dataclass
class Tx:
    hash: str
    block_number: Optional[int] = None
    from_addr: Optional[str] = None
    to_addr: Optional[str] = None
    value: Optional[Any] = None
    input: Optional[str] = None
    status: Optional[bool] = None
    fee: Optional[float] = None
    source_provider: Optional[str] = None
    raw: Optional[dict] = None


@dataclass
class LogEntry:
    block_number: Optional[int]
    tx_hash: Optional[str]
    address: Optional[str]
    topics: List[str] = field(default_factory=list)
    data: Optional[str] = None
    index: Optional[int] = None
    parsed_event: Optional[Any] = None
    involved_wallets: Optional[List[str]] = None
    source_provider: Optional[str] = None
    raw: Optional[dict] = None


# ---- Token/Pair basics (minimal fields used in tests/adapters) ----
@dataclass
class Token:
    address: str
    symbol: Optional[str] = None
    name: Optional[str] = None
    decimals: Optional[int] = None
    chainId: Optional[int] = None


class LiveQuote:
    """
    Flexible quote container that accepts either:
      - LiveQuote({...}) a dict payload, or
      - LiveQuote(price=..., change_1h=..., volume_24h=..., address=..., chain=..., ...)
    and normalizes common field names used across adapters/tests.
    """

    def __init__(self, payload: Optional[Dict[str, Any]] = None, **kwargs):
        data = dict(payload or {})
        data.update(kwargs)

        # Add missing token_id attribute
        self.token_id = data.get("token_id") or data.get("tokenId") or data.get("address", "")

        # Common fields (both adapters/tests)
        self.symbol = data.get("symbol")
        self.address = data.get("address", "")
        self.chain = data.get("chain", "")

        # Two naming styles → normalize both
        # style A (Dexscreener tests)
        self.price = data.get("price")
        self.change_1h = data.get("change_1h") or data.get("change1h")
        self.change_24h = data.get("change_24h") or data.get("change24h")
        self.change_7d = data.get("change_7d") or data.get("change7d")
        self.volume_24h = data.get("volume_24h") or data.get("volume24h") or data.get("volume")

        # style B (LiveCoinWatch adapter)
        self.price_usd = data.get("price_usd") or data.get("rate") or data.get("price")
        self.price_native = data.get("price_native")
        self.price_change_1h = data.get("price_change_1h") or self.change_1h
        self.price_change_24h = data.get("price_change_24h") or self.change_24h
        self.price_change_7d = data.get("price_change_7d") or self.change_7d

        self.source_provider = data.get("source_provider")
        self.ts = data.get("ts")
        self.url = data.get("url")
        self.raw = data.get("raw")

    @classmethod
    def from_any(cls, data: Dict[str, Any]) -> "LiveQuote":
        """Create LiveQuote from any data source."""
        return cls(payload=data)


# LiveCoinWatch snapshot model compatible with database
@dataclass
class LiveCoinWatchSnapshot:
    # Basic identification fields
    code: Optional[str] = None
    name: Optional[str] = None
    symbol: Optional[str] = None
    platform: Optional[str] = None
    address: Optional[str] = None

    # Pricing and market data (matches JSON structure)
    rate: Optional[float] = None
    volume: Optional[float] = None
    cap: Optional[float] = None
    liquidity: Optional[float] = None

    # Rankings and metadata
    rank: Optional[int] = None
    age: Optional[int] = None
    color: Optional[str] = None

    # Exchange data
    exchanges: Optional[int] = None
    markets: Optional[int] = None
    pairs: Optional[int] = None

    # Supply information (matches JSON field names)
    allTimeHighUSD: Optional[float] = None
    circulatingSupply: Optional[float] = None
    totalSupply: Optional[float] = None
    maxSupply: Optional[float] = None

    # Delta changes (nested object from JSON)
    delta: Optional[dict] = None

    # Image URLs (individual fields as expected by
    # pr_upsert_livecoinwatch_data)
    png32: Optional[str] = None
    png64: Optional[str] = None
    webp32: Optional[str] = None
    webp64: Optional[str] = None

    # Links object (single dict as expected by pr_upsert_livecoinwatch_data)
    links: Optional[dict] = None

    # Categories array
    categories: Optional[List[str]] = None

    # Metadata
    source_provider: Optional[str] = "livecoinwatch"
    raw: Optional[dict] = None

    @classmethod
    def from_lcw(cls, raw: Dict[str, Any]) -> "LiveCoinWatchSnapshot":
        """
        Create LiveCoinWatchSnapshot from LiveCoinWatch API response.
        Maps the JSON structure exactly as expected by pr_upsert_livecoinwatch_data.
        """
        return cls(
            code=raw.get("code"),
            name=raw.get("name"),
            symbol=raw.get("symbol"),
            platform=raw.get("platform"),
            address=raw.get("address"),
            # Core market data
            rate=raw.get("rate"),
            volume=raw.get("volume"),
            cap=raw.get("cap"),
            liquidity=raw.get("liquidity"),
            # Rankings and metadata
            rank=raw.get("rank"),
            age=raw.get("age"),
            color=raw.get("color"),
            # Exchange data
            exchanges=raw.get("exchanges"),
            markets=raw.get("markets"),
            pairs=raw.get("pairs"),
            # Supply data (use exact JSON field names)
            allTimeHighUSD=raw.get("allTimeHighUSD"),
            circulatingSupply=raw.get("circulatingSupply"),
            totalSupply=raw.get("totalSupply"),
            maxSupply=raw.get("maxSupply"),
            # Delta object (keep as dict)
            delta=raw.get("delta"),
            # Image URLs (individual fields as expected by database function)
            png32=raw.get("png32"),
            png64=raw.get("png64"),
            webp32=raw.get("webp32"),
            webp64=raw.get("webp64"),
            # Links object (single dict containing all links as expected by
            # database function)
            links=raw.get("links"),
            # Categories
            categories=raw.get("categories"),
            # Metadata
            source_provider=raw.get("_source") or "livecoinwatch",
            raw=raw,
        )


# minimal compat alias for tests
if not hasattr(globals(), "Transaction") and "Tx" in globals():
    Transaction = Tx
