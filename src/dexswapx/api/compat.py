# src/dexswapx/api/compat.py
from __future__ import annotations

from dataclasses import dataclass
from typing import Any, Dict, Optional
from urllib.parse import parse_qs, urlparse

# New refactor API
from dexswapx.api.facade import ApiFacade


@dataclass
class _ShimResponse:
    """Minimal shape that processors expect."""

    is_success: bool = True
    data: Optional[Dict[str, Any]] = None
    status: int = 200
    error: Optional[str] = None


class ApiShim:
    """
    Back-compat shim so legacy processors/runners can keep calling:
      - api.async_request("dexscreener", "/latest/dex/search?q=...")
      - api.async_request("dexscreener", "/latest/dex/tokens/<addr>")
      - api.get_lcw_contract(address=..., platform=..., currency=...)
    while the project migrates to the new refactor API.
    """

    def __init__(self, config):
        self.config = config
        self.facade = ApiFacade(config=config)

    # ------------------------------------------------------------------ #
    # Legacy entry-point: async_request(provider, path, **kwargs)
    # ------------------------------------------------------------------ #
    async def async_request(
        self,
        provider: str,
        path: str,
        *,
        params: Optional[Dict[str, Any]] = None,
        body: Optional[Dict[str, Any]] = None,
        headers: Optional[Dict[str, str]] = None,
        **_ignored,
    ) -> _ShimResponse:
        provider = (provider or "").strip().lower()

        # Only legacy DexScreener calls are used by the current processors.
        if provider == "dexscreener":
            # Normalize inputs
            params = dict(params or {})
            parsed = urlparse(path or "")
            if parsed.query:
                params.update({k: v[0] for k, v in parse_qs(parsed.query).items()})

            # /latest/dex/search?q=...
            if parsed.path.startswith("/latest/dex/search"):
                q = (params.get("q") or "").strip()
                # New facade method: get_pairs(query=<symbol|address>)
                pairs = await self.facade.get_pairs(query=q)
                return _ShimResponse(is_success=True, data={"pairs": pairs})

            # /latest/dex/tokens/<address>
            if parsed.path.startswith("/latest/dex/tokens/"):
                token_addr = parsed.path.rsplit("/", 1)[-1].strip()
                # New facade method: get_pairs(token_address=<addr>)
                pairs = await self.facade.get_pairs(token_address=token_addr)
                return _ShimResponse(is_success=True, data={"pairs": pairs})

            # If some other DS path shows up, surface a clear error
            return _ShimResponse(
                is_success=False, error=f"Unsupported DexScreener path: {parsed.path}", status=400
            )

        # Everything else should be migrated to explicit facade calls;
        # keeping this explicit helps spot stragglers.
        return _ShimResponse(
            is_success=False, error=f"Unsupported provider: {provider}", status=400
        )

    # ------------------------------------------------------------------ #
    # Legacy LCW helper used by TokenProcessor
    # ------------------------------------------------------------------ #
    async def get_lcw_contract(
        self,
        *,
        address: str,
        platform: str = "SONIC",
        currency: str = "USD",
    ) -> Optional[Dict[str, Any]]:
        # New facade method: get_token_quote(address=..., platform=...,
        # currency=...)
        return await self.facade.get_token_quote(
            address=address, platform=platform, currency=currency
        )
