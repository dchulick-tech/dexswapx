#!/usr/bin/env python3
from __future__ import annotations

import asyncio
import inspect
import logging
from datetime import datetime, timezone
from typing import Any, Dict, List, Optional, Set

from dexswapx.api.models import LiveCoinWatchSnapshot
from dexswapx.api.policies import ApiResponseError, RateLimitError, RetryableNetworkError
from dexswapx.processors.pool_processor import PoolProcessor


class TokenProcessor:
    """
    Orchestrates per-token cycle:
      - fetch pairs via API (DTO list)
      - filter/defensively dedupe
      - persist pools (create/update)
      - (optionally) write DS market once per token per cycle
    """

    def __init__(self, api_manager, config, logger: Optional[logging.Logger] = None):
        self.api = api_manager
        self.config = config
        self.logger = logger or logging.getLogger(__name__)
        self.pool_processor = PoolProcessor(api_manager, config, self.logger)
        self._ds_market_written_this_cycle: Set[int] = set()
        self._ds_tph_written_this_cycle: Set[int] = set()

    def reset_cycle(self) -> None:
        self._ds_market_written_this_cycle.clear()
        self._ds_tph_written_this_cycle.clear()

    async def batch_process_tokens(
        self,
        tokens: List[Dict[str, Any]],
        token_repo,
        pool_repo,
        metrics,
        cfg,
        **ctx,
    ) -> Dict[str, int]:
        """
        tokens: rows from Tokens table (expects TkKey, TkAddress, TkSymbol)
        token_repo/pool_repo: repository-style services (DB only)
        """
        stats = {
            "tokens": 0,
            "pairs_created": 0,
            "pairs_updated": 0,
            "pairs_skipped": 0,
            "errors": 0,
        }
        self.reset_cycle()

        want_chain = (
            cfg.get_string("gb_chain_id", "sonic")
            if hasattr(cfg, "get_string")
            else cfg.get("gb_chain_id", "sonic")
        ).lower()
        want_dex = (
            cfg.get_string("gb_chain_dexid", "swapx")
            if hasattr(cfg, "get_string")
            else cfg.get("gb_chain_dexid", "swapx")
        ).lower()
        chain_num = int(cfg.get("gb_chain_number", 146))

        # derive a single dry-run flag from config (works with ConfigHelper or
        # dict)
        is_dry_run = False
        get_bool = getattr(cfg, "get_bool", None)
        if callable(get_bool):
            is_dry_run = bool(get_bool("dry_run", False))
        elif isinstance(cfg, dict):
            is_dry_run = bool(cfg.get("dry_run", False))

        # Get concurrency setting from config (default 5 concurrent tokens)
        concurrency = int(cfg.get("pr_concurrency", 5)) if hasattr(cfg, "get") else 5
        self.logger.info(f"🔄 Processing with concurrency: {concurrency}")

        # Create semaphore to limit concurrent operations
        semaphore = asyncio.Semaphore(concurrency)

        async def process_single_token(tk):
            """Process a single token with semaphore control"""
            async with semaphore:
                token_stats = {
                    "pairs_created": 0,
                    "pairs_updated": 0,
                    "pairs_skipped": 0,
                    "errors": 0,
                }
                try:
                    tk_key = int(tk.get("TkKey"))
                    self.logger.info("🔍 Token Key processing %s", tk_key)
                    addr = (tk.get("TkAddress") or "").lower()
                    sym = tk.get("TkSymbol") or ""
                    if not addr:
                        self.logger.warning("Skipping token TkKey=%s: missing address", tk_key)
                        token_stats["pairs_skipped"] += 1
                        return token_stats

                    # --- fetch pairs (DTO) ---
                    try:
                        pairs = await self.api.get_pairs(
                            address=addr,
                            chain=want_chain,
                            dexid=want_dex,
                            symbol=sym,
                            merge_search=True,
                        )
                    except Exception as e_api:
                        self.logger.error("get_pairs failed tk=%s addr=%s: %s", tk_key, addr, e_api)
                        token_stats["errors"] += 1
                        return token_stats

                    if not pairs:
                        return token_stats

                    # --- persist pools ---
                    def _ensure_token_key(
                        address: str,
                        chain_id: int,
                        name: Optional[str],
                        symbol: Optional[str],
                        decimals: Optional[int] = None,
                        price: Optional[float] = None,
                    ) -> Optional[int]:
                        return token_repo.ensure_token_key(
                            address=address,
                            chain_id=chain_id,
                            name=name or "",
                            symbol=symbol or "",
                            decimals=decimals or 18,
                            is_lcw=True,
                            is_active=True,
                        )

                    try:
                        up = pool_repo.upsert_pairs_from_dto(
                            token_key=tk_key,
                            token_address=addr,
                            pairs=pairs,
                            ensure_token_key_fn=_ensure_token_key,
                            chain_id_int=chain_num,
                        )
                    except Exception as e_pair:
                        self.logger.error(
                            "upsert_pairs_from_dto failed tk=%s addr=%s: %s", tk_key, addr, e_pair
                        )
                        token_stats["errors"] += 1
                        return token_stats

                    token_stats["pairs_created"] += up.get("created", 0)
                    token_stats["pairs_updated"] += up.get("updated", 0)
                    token_stats["pairs_skipped"] += up.get("skipped", 0)

                    p0 = pairs[0]
                    base_addr = getattr(p0, "base_address", None) or addr
                    base_sym = (getattr(p0, "base", None) or sym) or sym
                    price_usd = float(
                        (getattr(p0, "price", None) or getattr(p0, "price_usd", None) or 0.0) or 0.0
                    )
                    liq_usd = float(getattr(p0, "liquidity_usd", 0.0) or 0.0)
                    vol_24h = float(getattr(p0, "volume_24h", 0.0) or 0.0)
                    chg_24h = float(getattr(p0, "price_change_24h", 0.0) or 0.0)

                    # --- DS market write once per token per cycle ---
                    if tk_key not in self._ds_market_written_this_cycle and pairs:
                        try:
                            token_repo.upsert_market_from_ds(
                                token_key=tk_key,
                                token_address=base_addr,
                                token_name=base_sym,
                                token_symbol=base_sym,
                                price_usd=price_usd,
                                liquidity_usd=liq_usd,
                                price_change_24h=chg_24h,
                                volume_24h=vol_24h,
                            )
                            self._ds_market_written_this_cycle.add(tk_key)
                        except Exception as e_ds:
                            self.logger.warning("DS market write failed tk=%s: %s", tk_key, e_ds)

                    if tk_key not in self._ds_tph_written_this_cycle and pairs:
                        try:
                            token_repo.upsert_tph_from_ds(
                                token_key=tk_key,
                                price=price_usd,
                                volume=vol_24h,
                                market_cap=0.0,
                                interval="1h",
                                source="dexscreener",
                            )
                            self._ds_tph_written_this_cycle.add(tk_key)
                        except Exception as e_tph:
                            self.logger.warning("DS Token Price History tk=%s: %s", tk_key, e_tph)

                    try:
                        await self._maybe_fetch_lcw_and_upsert(
                            token_row=tk,
                            token_service=token_repo,
                            cfg=cfg,
                        )
                    except Exception as e:
                        self.logger.warning("LCW upsert failed tk=%s: %s", tk_key, e)

                    self.logger.debug("Pool upsert summary tk=%s: %s", tk_key, up)
                    return token_stats

                except Exception as e:
                    self.logger.exception("token processing failed: %s", e)
                    token_stats["errors"] += 1
                    return token_stats

        # Process all tokens in parallel with controlled concurrency
        tasks = [process_single_token(tk) for tk in (tokens or [])]
        results = await asyncio.gather(*tasks, return_exceptions=True)

        # Aggregate stats from all parallel tasks
        for result in results:
            if isinstance(result, dict):
                stats["pairs_created"] += result.get("pairs_created", 0)
                stats["pairs_updated"] += result.get("pairs_updated", 0)
                stats["pairs_skipped"] += result.get("pairs_skipped", 0)
                stats["errors"] += result.get("errors", 0)
                if result.get("pairs_created", 0) > 0 or result.get("pairs_updated", 0) > 0:
                    stats["tokens"] += 1
            elif isinstance(result, Exception):
                self.logger.error("Task failed with exception: %s", result)
                stats["errors"] += 1

        return stats

    async def _maybe_fetch_lcw_and_upsert(self, *, token_row, token_service, cfg):
        if not getattr(cfg, "get_bool", lambda *_: True)("lcw_enabled", True):
            return

        tk_key = int(token_row["TkKey"])
        addr = (token_row.get("TkAddress") or "").lower()
        sym = token_row.get("TkSymbol") or ""
        is_lcw = token_row.get("TkIsLcw") or 0
        chain = cfg.get("gb_chain_id", "sonic")
        snapshot = None
        quote = None

        if is_lcw == 0:
            self.logger.info(f"-> Skipped LCW {tk_key} TkIsLcw = 0...")
            return

        fac = getattr(self.api, "facade", None)
        lcw = getattr(fac, "livecoinwatch", None) if fac else None
        self.logger.debug("LCW present on facade? %s", bool(lcw))
        if lcw:
            self.logger.debug(
                "LCW adapter caps: %s",
                [getattr(c, "name", str(c)) for c in getattr(lcw, "caps", set())],
            )

        if hasattr(self.api, "get_lcw_snapshot"):
            snapshot = await self.api.get_lcw_snapshot(code=sym, address=addr, chain_id=chain)

        if snapshot is None:
            if hasattr(self.api, "get_lcw_quote"):
                quote = await self.api.get_lcw_quote(code=sym, address=addr, chain_id=chain)

        from dexswapx.api.models import LiveCoinWatchSnapshot

        if snapshot is None:
            if quote is None:
                await token_service.disable_lcw_for_token(tk_key, logger=self.logger)
                return

            q_symbol = getattr(quote, "symbol", None) or sym
            q_price_usd = float(getattr(quote, "price_usd", 0.0) or 0.0)
            q_volume_24h = float(getattr(quote, "volume_24h", 0.0) or 0.0)
            q_change_24h = float(getattr(quote, "price_change_24h", 0.0) or 0.0)

            raw = {
                "code": q_symbol,
                "rate": q_price_usd,
                "volume": q_volume_24h,
                "delta": {"day": q_change_24h},
                "_source": "livecoinwatch",
            }
            snapshot = LiveCoinWatchSnapshot.from_lcw(raw)

        await token_service.upsert_lcw_snapshot(
            token_key=tk_key,
            snapshot=snapshot,
            provider_override="live_coin_watch_api",
        )
