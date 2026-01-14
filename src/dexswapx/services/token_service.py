#!/usr/bin/env python3
from __future__ import annotations

import logging
from datetime import datetime, timezone
from typing import Any, Dict, Iterable, List, Optional

from dexswapx.api.models import LiveCoinWatchSnapshot
from dexswapx.database.mysql.runners.pool_runner_crud import PoolRunnerCrud


class TokenService:
    """
    Repository-style service: DB writes/reads only. No API calls. No shaping.
    """

    def __init__(self, db, config=None, logger: Optional[logging.Logger] = None):
        self.db = db
        # Use CRUD pattern instead of direct db calls
        if hasattr(db, "executor"):
            from dexswapx.database.mysql.runners.pool_runner_crud import PoolRunnerCrud

            self.crud = PoolRunnerCrud(db.executor)
        else:
            # Fallback for old manager
            self.crud = db
        self.config = config or {}
        self.logger = logger or logging.getLogger(__name__)
        self._dry_run = False
        try:
            get_bool = getattr(self.config, "get_bool", None)
            if callable(get_bool):
                self._dry_run = bool(get_bool("dry_run", False))
            elif isinstance(self.config, dict):
                self._dry_run = bool(self.config.get("dry_run", False))
        except Exception:
            # keep going; default False
            pass

    def pr_get_active_tokens(self, chain_id: int):
        return self.crud.pr_get_active_tokens(chain_filter=chain_id)

    def set_dry_run(self, dry_run: bool) -> None:
        self._dry_run = bool(dry_run)

    # ----- Reads -----

    def get_token_by_address(self, address: str):
        return self.crud.pr_get_token_by_address(address)

    # ----- Create/Ensure -----
    def ensure_token_key(
        self,
        *,
        address: str,
        chain_id: int,
        symbol: Optional[str] = None,
        name: Optional[str] = None,
        decimals: int = 18,
        is_lcw: bool = True,
        is_active: bool = True,
    ) -> Optional[int]:
        if not address:
            return None
        try:
            existing = self.get_token_by_address(address)
            # print(f"________________ existing {existing}")
            if existing and existing.get("TkKey"):
                return int(existing["TkKey"])
            if self._dry_run:
                self.logger.info(
                    "🧪 DRY RUN: Would create token %s (%s)", symbol or name or "?", address
                )
                return None
            # print(f"______________ Insert Token {address} {name}  {symbol}")
            return self.crud.pr_create_token_basic(
                address=address.lower(),
                chain_id=chain_id,
                name=name or symbol or "",
                symbol=symbol or name or "",
                decimals=decimals,
                price_usd=0.0,
                is_lcw=is_lcw,
                is_active=is_active,
            )
        except Exception as e:
            self.logger.error("ensure_token_key failed: %s", e)
        return None

    def upsert_tph_from_ds(
        self,
        *,
        token_key: int,
        price: float,
        volume: float,
        market_cap: float,
        interval: str = "1h",
        source: str,
    ) -> None:
        # print(f"~~~~~~~~~~~~~~~~~~~~~~~~~pr_insert_token_price_history")
        if self._dry_run:
            self.logger.info("🧪 DRY RUN: Would upsert DS market for tk=%s", token_key)
            return
        try:
            # print(f"~~~~~~~~~~~~~~~~~~~~~~~~~pr_insert_token_price_history")
            if hasattr(self.crud, "pr_insert_token_price_history"):
                self.crud.pr_insert_token_price_history(
                    token_key=token_key,
                    price=price,
                    volume=volume,
                    market_cap=market_cap,
                    interval=interval,
                    source=source,
                )
        except Exception as e:
            self.logger.error("pr_insert_token_price_history failed for tk=%s: %s", token_key, e)

    # ----- DS Market Upsert (price history handled in DB layer if present) --
    def upsert_market_from_ds(
        self,
        *,
        token_key: int,
        token_address: str,
        token_name: str,
        token_symbol: str,
        price_usd: float,
        liquidity_usd: float,
        price_change_24h: float,
        volume_24h: float,
    ) -> None:
        # print(f"~~~~~~~~~~~~~~~~~~~~~~~~~upsert_market_from_ds")
        if self._dry_run:
            self.logger.info("🧪 DRY RUN: Would upsert DS market for tk=%s", token_key)
            return
        try:
            # print(f"~~~~~~~~~~~~~~~~~~~~~~~~~pr_upsert_token_market_from_ds")
            if hasattr(self.crud, "pr_upsert_token_market_from_ds"):
                self.crud.pr_upsert_token_market_from_ds(
                    token_key=token_key,
                    token_address=token_address,
                    token_name=token_name,
                    token_symbol=token_symbol,
                    price_usd=price_usd,
                    liquidity_usd=liquidity_usd,
                    price_change_24h=price_change_24h,
                    volume_24h=volume_24h,
                )
        except Exception as e:
            self.logger.error("upsert_market_from_ds failed for tk=%s: %s", token_key, e)

    async def disable_lcw_for_token(self, token_key: int, logger=None) -> None:
        """
        Flip TkIsLcw=0 for this token after rate-limit/hard LCW failure.
        """

        self.logger.warning("Disabling LCW for token %s", token_key)
        self.crud.pr_disable_token_lcw(token_key)

    async def upsert_lcw_snapshot(
        self,
        *,
        token_key: int,
        snapshot: LiveCoinWatchSnapshot,
        provider_override: Optional[str] = None,
        dry_run: bool = False,
        logger=None,
    ) -> int:
        """
        Persist a full LiveCoinWatch snapshot:
          - Upsert snapshot JSON into LiveCoinWatchData (or proc)
          - Update Tokens.* LCW fields
          - Upsert TokenImages and TokenSocialLinks
          - Insert a TokenPriceHistory point (if your proc does it)
        """
        if dry_run or getattr(self, "_dry_run", False):
            self.logger.debug(
                "🧪 DRY RUN: pr_upsert_livecoinwatch_data tk=%s provider=%s",
                token_key,
                provider_override or "livecoinwatch",
            )
            return 0

        payload = getattr(snapshot, "raw", None) or {}
        provider = provider_override or getattr(snapshot, "source_provider", "livecoinwatch")
        retrieved_at = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M:%S")

        if hasattr(self.crud, "pr_upsert_livecoinwatch_data"):
            return self.crud.pr_upsert_livecoinwatch_data(
                token_key=token_key,
                payload=payload,
                retrieved_at=retrieved_at,
                provider=provider,
            )
        self.logger.warning("DB missing pr_upsert_livecoinwatch_data; LCW snapshot not persisted")
        return 0
