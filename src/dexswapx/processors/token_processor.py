#!/usr/bin/env python3
from __future__ import annotations
import logging
import inspect
from typing import Any, Dict, List, Optional, Set
from datetime import datetime, timezone

from dexswapx.api.models import LiveCoinWatchSnapshot
from dexswapx.api.policies import RateLimitError, RetryableNetworkError, ApiResponseError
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
        stats = {"tokens": 0, "pairs_created": 0, "pairs_updated": 0, "pairs_skipped": 0, "errors": 0}
        self.reset_cycle()

        want_chain = (cfg.get_string("gb_chain_id", "sonic") if hasattr(cfg, "get_string") else cfg.get("gb_chain_id", "sonic")).lower()
        want_dex = (cfg.get_string("gb_chain_dexid", "swapx") if hasattr(cfg, "get_string") else cfg.get("gb_chain_dexid", "swapx")).lower()
        chain_num = int(cfg.get("gb_chain_number", 146))

        # derive a single dry-run flag from config (works with ConfigHelper or dict)
        is_dry_run = False
        get_bool = getattr(cfg, "get_bool", None)
        if callable(get_bool):
            is_dry_run = bool(get_bool("dry_run", False))
        elif isinstance(cfg, dict):
            is_dry_run = bool(cfg.get("dry_run", False))        
        
        for tk in tokens or []:
            try:

                tk_key = int(tk.get("TkKey"))
                self.logger.info("🔍 Token Key processing %s", tk_key)
                addr = (tk.get("TkAddress") or "").lower()
                sym = tk.get("TkSymbol") or ""
                if not addr:
                    self.logger.warning("Skipping token TkKey=%s: missing address", tk_key)
                    stats["pairs_skipped"] += 1
                    continue

                # --- fetch pairs (DTO) ---
                try:
                    # print(f"  ----------- addr {addr} want_chain {want_chain}  want_dex {want_dex}")
                    pairs = await self.api.get_pairs(
                        address=addr,
                        chain=want_chain,
                        dexid=want_dex,
                        symbol=sym,   # <-- pass the symbol here                        
                        merge_search=True,  # adapter merges /tokens + /search and dedupes
                    )
                except Exception as e_api:
                    self.logger.error("get_pairs failed tk=%s addr=%s: %s", tk_key, addr, e_api)
                    stats["errors"] += 1
                    continue

                if not pairs:
                    continue
                    
                # --- persist pools ---
                def _ensure_token_key(
                    address: str,
                    chain_id: int,
                    name: Optional[str],
                    symbol: Optional[str],
                    decimals: Optional[int] = None,
                    price: Optional[float] = None,   # ignored here; kept for compatibility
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
                
                
                # print(f" =========== _ensure_token_key {_ensure_token_key}")
                try:
                    up = pool_repo.upsert_pairs_from_dto(
                        token_key=tk_key,
                        token_address=addr,
                        pairs=pairs,
                        ensure_token_key_fn=_ensure_token_key,
                        chain_id_int=chain_num,
                    )
                except Exception as e_pair:
                    self.logger.error("upsert_pairs_from_dto failed tk=%s addr=%s: %s", tk_key, addr, e_pair)
                    stats["errors"] += 1
                    continue                
                stats["pairs_created"] += up.get("created", 0)
                stats["pairs_updated"] += up.get("updated", 0)
                stats["pairs_skipped"] += up.get("skipped", 0)
                
                p0 = pairs[0]
                # print(f" =========== p0 1  {p0}")
                base_addr = getattr(p0, "base_address", None) or addr
                base_sym  = (getattr(p0, "base", None) or sym) or sym
                price_usd = float(
                    (getattr(p0, "price", None)
                     or getattr(p0, "price_usd", None)
                     or 0.0) or 0.0
                )
                liq_usd   = float(getattr(p0, "liquidity_usd", 0.0) or 0.0)
                vol_24h   = float(getattr(p0, "volume_24h", 0.0) or 0.0)
                chg_24h   = float(getattr(p0, "price_change_24h", 0.0) or 0.0)

                # --- DS market write once per token per cycle (use base of first pair) ---
                if tk_key not in self._ds_market_written_this_cycle and pairs:
                    try:
                        # Delegate to the service; it can honor its own _dry_run flag internally if needed                   
                        token_repo.upsert_market_from_ds(
                            token_key=tk_key,
                            token_address=base_addr,
                            token_name=base_sym,      # adjust if you track a separate name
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
                        # Delegate to the service; it can honor its own _dry_run flag internally if needed                   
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

                stats["tokens"] += 1
                try:
                    await self._maybe_fetch_lcw_and_upsert(
                        token_row=tk,
                        token_service=token_repo,
                        cfg=cfg,                     # pass config so helper can check lcw_enabled, etc.
                    )
                except Exception as e:
                    self.logger.warning("LCW upsert failed tk=%s: %s", tk_key, e)

            
                self.logger.debug("Pool upsert summary tk=%s: %s", tk_key, up)
          
            except Exception as e:
                self.logger.exception("token processing failed: %s", e)
                stats["errors"] += 1

        return stats
    
    async def _maybe_fetch_lcw_and_upsert(self, *, token_row, token_service, cfg):
        if not getattr(cfg, "get_bool", lambda *_: True)("lcw_enabled", True):
            return

        tk_key = int(token_row["TkKey"])
        addr   = (token_row.get("TkAddress") or "").lower()
        sym    = token_row.get("TkSymbol") or ""
        is_lcw = token_row.get("TkIsLcw") or 0
        chain  = cfg.get("gb_chain_id", "sonic")
        # print(f"@@@@@@@@@@@@@  token_row {token_row}")
        # Try multiple wrapper surfaces so we don't depend on a single method name.
        snapshot = None
        quote = None
        
        if is_lcw == 0:
            self.logger.info(f"-> Skipped LCW {tk_key} TkIsLcw = 0...")
            return
        
        fac = getattr(self.api, "facade", None)
        lcw = getattr(fac, "livecoinwatch", None) if fac else None
        self.logger.debug("LCW present on facade? %s", bool(lcw))
        if lcw:
            self.logger.debug("LCW adapter caps: %s", [getattr(c, "name", str(c)) for c in getattr(lcw, "caps", set())])        
        # 1) Prefer snapshot if wrapper exposes it
        # print(f"^^^^^^  get_lcw_snapshot {hasattr(self.api, 'get_lcw_snapshot')}")
        if hasattr(self.api, "get_lcw_snapshot"):
            snapshot = await self.api.get_lcw_snapshot(code=sym, address=addr, chain_id=chain)
        
        # print(f"^^^^^^   snapshot {snapshot}")

        # 2) Otherwise try quote variants, then build a snapshot from the quote
        if snapshot is None:
            if hasattr(self.api, "get_lcw_quote"):
                quote = await self.api.get_lcw_quote(code=sym, address=addr, chain_id=chain)

        from dexswapx.api.models import LiveCoinWatchSnapshot

        if snapshot is None:
            if quote is None:
                # Nothing to persist; disable LCW for this token to avoid repeat errors
                await token_service.disable_lcw_for_token(tk_key, logger=self.logger)
                return

            # Build a minimal LCW-shaped payload from the quote DTO
            q_symbol      = getattr(quote, "symbol", None) or sym
            q_price_usd   = float(getattr(quote, "price_usd", 0.0) or 0.0)
            q_volume_24h  = float(getattr(quote, "volume_24h", 0.0) or 0.0)
            q_change_24h  = float(getattr(quote, "price_change_24h", 0.0) or 0.0)

            raw = {
                "code": q_symbol,
                "rate": q_price_usd,
                "volume": q_volume_24h,
                "delta": {"day": q_change_24h},
                "_source": "livecoinwatch"
            }
            snapshot = LiveCoinWatchSnapshot.from_lcw(raw)

        # Persist via TokenService (DB-only). Do NOT pass retrieved_at (service computes it).
        await token_service.upsert_lcw_snapshot(
            token_key=tk_key,
            snapshot=snapshot,
            provider_override="live_coin_watch_api",
        )
