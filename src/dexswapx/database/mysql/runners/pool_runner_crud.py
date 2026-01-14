import logging
from typing import Any, Dict, List, Optional, Sequence, Tuple

from ..executor import MySQLQueryExecutor


class PoolRunnerCrud:
    """
    CRUD used by pool_runner.py (prefix pr_*):
      - Tokens (read)
      - Pools (upsert)
      - PoolLinks / PoolImages (batch upserts)
      - TokenPriceHistory (single + batch)
      - LiveCoinWatch snapshot upsert (delegates to manager if available)
    """

    def __init__(self, executor: MySQLQueryExecutor):
        self.e = executor
        self.logger = logging.getLogger(__name__) or logging.getLogger("pool_runner")

    # ---- Tokens (reads) ----
    def pr_get_active_tokens(self, chain_filter: int) -> List[Dict[str, Any]]:
        where = "WHERE TkIsActive = 1"
        params: List[Any] = []
        if chain_filter is not None:
            where += " AND TkChainId = %s"
            params.append(int(chain_filter))
        sql = f"""
            SELECT TkKey, TkAddress, TkChainId, TkName, TkSymbol, TkDecimals,
                   TkIsLcw, TkLcwCode, TkIsActive, TkMarketCap, TkCreatedAt, TkUpdatedAt
            FROM Tokens
            {where}
            ORDER BY TkKey ASC
        """
        return self.e.execute_query(sql, tuple(params) if params else None).rows

    # ---- Pools (upsert) ----
    def pr_upsert_pool(
        self,
        *,
        pair_address: str,
        chain_id: int,
        dex_id: str,
        base_token: str,
        quote_token: str,
        url: str,
    ) -> int:
        sql = """
            INSERT INTO Pools
              (PlPairAddress, PlChainId, PlDexId, PlBaseToken, PlQuoteToken, PlUrl, CreatedAt, LastModifiedAt)
            VALUES
              (%s, %s, %s, %s, %s, %s, NOW(), NOW())
            ON DUPLICATE KEY UPDATE
              PlDexId = VALUES(PlDexId),
              PlBaseToken = VALUES(PlBaseToken),
              PlQuoteToken = VALUES(PlQuoteToken),
              PlUrl = VALUES(PlUrl),
              LastModifiedAt = CURRENT_TIMESTAMP
        """
        params = (pair_address, int(chain_id), dex_id, base_token, quote_token, url)
        return self.e.execute_non_query(sql, params)

    # ---- Pool links (batch upsert) ----
    def pr_insert_pool_links(
        self, *, pool_key: int, links: Sequence[Tuple[str, str, Optional[str]]]
    ) -> int:
        """
        links: sequence of (platform, url, label)
        """
        if not links:
            return 0
        sql = """
            INSERT INTO PoolLinks (PlKey, PlType, PlPlatform, Url, Label, CreatedAt)
            VALUES (%s, 'website', %s, %s, %s, NOW())
            ON DUPLICATE KEY UPDATE Label = VALUES(Label)
        """
        rows = [
            (int(pool_key), (platform or "").lower(), url, label)
            for platform, url, label in links
            if url
        ]
        # Some executors return an object; normalize to int
        res = self.e.execute_many(sql, rows, commit=True)
        return getattr(res, "affected_rows", res or 0)

    # ---- Pool images (batch upsert) ----
    def pr_insert_pool_images(self, *, pool_key: int, images: Sequence[Tuple[str, str]]) -> int:
        """
        images: sequence of (kind, url) where kind: 'logo'|'banner'|'screenshot' etc.
        """
        if not images:
            return 0
        sql = """
            INSERT INTO PoolImages (PiPlKey, PiKind, PiUrl, CreatedAt)
            VALUES (%s, %s, %s, NOW())
            ON DUPLICATE KEY UPDATE PiUrl = VALUES(PiUrl)
        """
        rows = [(int(pool_key), (k or "logo").lower(), url) for k, url in images if url]
        res = self.e.execute_many(sql, rows, commit=True)
        return getattr(res, "affected_rows", res or 0)

    # ---- Price history ----

    def pr_insert_token_price_history_batch(
        self, rows: Sequence[Tuple[int, float, Optional[float], Optional[float], str, str]]
    ) -> int:
        """
        rows: [(token_key, price, volume, market_cap, interval, source), ...]
        """
        if not rows:
            return 0
        sql = """
            INSERT INTO TokenPriceHistory
                (TphTkKey, TphPrice, TphVolume, TphMarketCap, TphInterval, TphSource, TphTimestamp)
            VALUES
                (%s, %s, %s, %s, %s, %s, NOW())
        """
        rows2 = [
            (
                int(tk),
                float(p),
                None if v is None else float(v),
                None if mc is None else float(mc),
                ivl,
                src,
            )
            for (tk, p, v, mc, ivl, src) in rows
        ]
        res = self.e.execute_many(sql, rows2, commit=True)
        return getattr(res, "affected_rows", res or 0)

    # ---- LiveCoinWatch (delegate to manager if present) ----

    def pr_upsert_from_dexscreener(self, payload: dict) -> int:
        """
        V1 shim for contract parity with V2.
        Attempts to delegate to V2 if present; otherwise returns 0 (no-op).
        """
        try:
            # local import to avoid hard dep
            from .pool_runner_crud_v2 import PoolRunnerCrud as V2

            return V2(self.e).pr_upsert_from_dexscreener(payload)
        except Exception:
            self.logger.warning("pr_upsert_from_dexscreener not implemented in V1; returning 0.")
            return 0

    def pr_insert_token_price_history(
        self,
        *,
        token_key: int,
        price: float,
        volume: Optional[float],
        market_cap: Optional[float],
        interval: str,
        source: str,
    ) -> int:

        sql = """
            INSERT INTO TokenPriceHistory
                (TphTkKey, TphPrice, TphVolume, TphMarketCap, TphInterval, TphSource, TphTimestamp)
            VALUES
                (%s, %s, %s, %s, %s, %s, NOW())
        """
        params = (
            int(token_key),
            float(price),
            (None if volume is None else float(volume)),
            (None if market_cap is None else float(market_cap)),
            interval,
            source,
        )
        return self.e.execute_non_query(sql, params)

    def pr_create_token_basic(
        self,
        *,
        address: str,
        chain_id: int,
        name: str,
        symbol: str,
        decimals: int = 18,
        price_usd: float = 0.0,
        is_lcw: bool = True,
        is_active: bool = True,
    ) -> int:
        sql = """
            INSERT INTO Tokens (
                TkAddress, TkChainId, TkName, TkSymbol, TkDecimals,
                TkPriceUsd, TkIsLcw, TkIsActive, TkCreatedAt, TkUpdatedAt
            ) VALUES (
                %s, %s, %s, %s, %s,
                %s, %s, %s, NOW(), NOW()
            )
        """
        params = (
            address.lower().strip(),
            int(chain_id),
            name,
            symbol,
            int(decimals),
            float(price_usd or 0.0),
            1 if is_lcw else 0,
            1 if is_active else 0,
        )
        result = self.e.execute_non_query(sql, params)  # ✅ Use self.e
        return result

    # ─────────────────────────────────────────────────────────────────────────
    # Token-centric helpers (specific to your schema)
    # ─────────────────────────────────────────────────────────────────────────

    def pr_get_token_by_address(self, address: str) -> dict | None:
        """Return a single token by address, or None if not found."""
        sql = "SELECT * FROM Tokens WHERE TkAddress = %s LIMIT 1"
        result = self.e.execute_query(sql, (address,))  # ✅ Use self.e
        return result.rows[0] if result.rows else None

    def pr_disable_token_lcw(self, token_key: int) -> None:
        """
        Set TkIsLcw = FALSE for the given token.
        CRUD-only; no business logic.
        Returns affected rows.
        """
        sql = "UPDATE Tokens SET TkIsLcw = FALSE WHERE TkKey = %s"
        return self.e.execute_non_query(sql, (token_key,))

    def pr_insert_token_image(
        self, *, token_key: int, image_type: str, image_url: str, image_source: str
    ) -> int:
        """
        Insert a single TokenImages row.
        CRUD-only; no business logic.
        Returns affected rows.
        """
        sql = """
            INSERT INTO TokenImages (
                TiTkKey, TiImageType, TiImageUrl, TiImageSource, TiIsActive, TiCreatedAt, TiUpdatedAt
            ) VALUES (
                %s, %s, %s, %s, TRUE, NOW(), NOW()
            )
        """
        params = (token_key, image_type, image_url, image_source)
        return self.e.execute_non_query(sql, params)

    def pr_delete_pool_links(self, pool_key: int) -> None:
        """
        Delete all PoolLinks rows for a pool.
        CRUD-only; no business logic.
        Returns affected rows.
        """
        sql = "DELETE FROM PoolLinks WHERE PlPoolKey = %s"
        return self.e.execute_non_query(sql, (pool_key,))

    def pr_insert_pool_link(
        self,
        *,
        pool_key: int,
        pl_type: str,  # 'social' or 'website'
        pl_platform: str,  # enum: twitter/telegram/discord/youtube/github/medium/docs/website/other
        url: str,
        label: str | None = None,
    ) -> None:
        """
        Insert a single PoolLinks row.
        CRUD-only; no business logic.
        Returns affected rows.
        """
        sql = """
            INSERT INTO PoolLinks (
                PlPoolKey, PlType, PlPlatform, PlUrl, PlLabel, PlIsActive, PlCreatedAt
            ) VALUES (%s, %s, %s, %s, %s, TRUE, NOW())
        """
        params = (pool_key, pl_type, pl_platform, url, label)
        return self.e.execute_non_query(sql, params)

    def pr_delete_pool_images(self, pool_key: int) -> None:
        """
        Delete all PoolImages rows for a given pool.
        CRUD-only; no business logic. Returns affected rows.
        """
        sql = "DELETE FROM PoolImages WHERE PiPoolKey = %s"
        return self.e.execute_non_query(sql, (pool_key,))

    def pr_insert_pool_image(self, *, pool_key: int, image_type: str, image_url: str) -> None:
        """
        Insert a single PoolImages row.
        CRUD-only; no business logic. Returns affected rows.
        """
        sql = """
            INSERT INTO PoolImages (
                PiPoolKey, PiType, PiUrl, PiIsActive, PiCreatedAt
            ) VALUES (
                %s, %s, %s, TRUE, NOW()
            )
        """
        params = (pool_key, image_type, image_url)
        return self.e.execute_non_query(sql, params)

    def pr_get_pool_by_clean_address_row(self, pool_address_clean: str) -> dict:
        """
        Return one row with PoKey for a normalized (lowercased) pool address.
        """
        sql = """
            SELECT PoKey
            FROM Pools
            WHERE PoPoolAddressClean = %s
            LIMIT 1
        """
        data = self.e.execute_query(sql, (pool_address_clean.lower(),))

        return data.rows

    def pr_update_pool_metrics(
        self,
        *,
        pool_key: int,
        tvl: float | None,
        volume_24h: float | None,
        price_change_24h: float | None,
    ) -> None:
        sql = """
            UPDATE Pools
               SET PoTvl = COALESCE(%s, PoTvl),
                   PoVolume24h = COALESCE(%s, PoVolume24h),
                   PoPriceChange24h = COALESCE(%s, PoPriceChange24h),
                   PoUpdatedAt = NOW()
             WHERE PoKey = %s
        """
        return self.e.execute_non_query(sql, (tvl, volume_24h, price_change_24h, int(pool_key)))

    # already present in many versions; include if missing

    def pr_create_pool_basic(
        self,
        *,
        name: str,
        chain_id: int,
        dex_id: str,
        token0_key: int | None,
        token1_key: int | None,
        pool_address: str,
        pool_address_clean: str,
        tvl: float | None,
        volume_24h: float | None,
        price_change_24h: float | None,
        is_active: bool = True,
        label: str,
    ) -> int:
        """
        Create a pool and return its PoKey.
        """

        # key, lbl = label
        # print(f"=============== label {label}  lbl {lbl}")
        sql = """
            INSERT INTO Pools
            (PoName, PoChainId, PoDexId, PoToken0, PoToken1,
             PoPoolAddress, PoPoolAddressClean, PoTvl, PoVolume24h, PoPriceChange24h, PoIsActive, PoPoolType)
            VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)
        """
        vals = (
            name,
            int(chain_id),
            dex_id,
            token0_key,
            token1_key,
            pool_address,
            pool_address_clean.lower(),
            tvl,
            volume_24h,
            price_change_24h,
            int(bool(is_active)),
            label,
        )
        self.e.execute_non_query(sql, vals)
        # Get the last inserted PoKey using SQL query
        result = self.e.execute_query("SELECT LAST_INSERT_ID() as id", None)
        return int(result.rows[0]["id"])

    # ─────────────────────────────────────────────────────────────────────
    # TOKENS (required by TokenService)
    # ─────────────────────────────────────────────────────────────────────

    def pr_upsert_token_market_from_ds(
        self,
        *,
        token_key: int,
        token_address: str,
        token_name: str | None,
        token_symbol: str | None,
        price_usd: float | None,
        liquidity_usd: float | None,
        price_change_24h: float | None,
        volume_24h: float | None,
    ) -> None:
        sql = """
            UPDATE Tokens SET
                TkName       = COALESCE(%s, TkName),
                TkSymbol     = COALESCE(%s, TkSymbol),
                TkPriceUsd   = COALESCE(%s, TkPriceUsd),
                TkLiquidity  = COALESCE(%s, TkLiquidity),
                TkVolume24h  = COALESCE(%s, TkVolume24h),
                TkUpdatedAt  = NOW()
            WHERE TkKey = %s
        """
        params = (
            token_name,
            token_symbol,
            price_usd,
            liquidity_usd,
            volume_24h,
            int(token_key),
        )
        return self.e.execute_non_query(sql, params)

    def pr_upsert_livecoinwatch_data(
        self,
        *,
        token_key: int,
        payload: Dict[str, Any],
        retrieved_at: str,  # TIMESTAMP-compatible string/datetime
        provider: str,
    ) -> int:
        """
        If LcwTkKey exists → UPDATE; else INSERT.
        Also updates Token LCW fields, replaces LCW TokenImages (png32/png64/webp32/webp64),
        and upserts TokenSocialLinks present in the payload.

        Returns 1 on success (snapshot persisted), 0 on no-op/error.
        """
        import json
        from decimal import Decimal

        def _to_decimal(x):
            if x is None:
                return None
            try:
                return Decimal(str(x))
            except Exception:
                return None

        # --- pull + coerce fields from LCW payload (correct key names) ---
        delta = payload.get("delta") or {}
        links = payload.get("links") or {}
        # images
        png32 = payload.get("png32")
        png64 = payload.get("png64")
        webp32 = payload.get("webp32")
        webp64 = payload.get("webp64")

        # NOTE: LiveCoinWatch JSON uses camelCase keys
        row = {
            "LcwTkKey": int(token_key),
            # used only for Tokens update (not in LiveCoinWatchData)
            "LcwName": payload.get("name"),
            "LcwColor": payload.get("color"),
            "LcwCode": payload.get("code"),
            "LcwCategories": json.dumps(payload.get("categories") or []),
            "LcwRank": payload.get("rank"),
            "LcwAge": payload.get("age"),
            "LcwRate": _to_decimal(payload.get("rate", 0.0)),
            "LcwVolume": _to_decimal(payload.get("volume")),
            "LcwCap": _to_decimal(payload.get("cap")),
            "LcwLiquidity": _to_decimal(payload.get("liquidity")),
            "LcwExchanges": payload.get("exchanges"),
            "LcwMarkets": payload.get("markets"),
            "LcwPairs": payload.get("pairs"),
            "LcwAllTimeHighUSD": _to_decimal(payload.get("allTimeHighUSD")),
            "LcwCirculatingSupply": _to_decimal(payload.get("circulatingSupply")),
            "LcwTotalSupply": _to_decimal(payload.get("totalSupply")),
            "LcwMaxSupply": _to_decimal(payload.get("maxSupply")),
            "LcwDeltaHour": _to_decimal(delta.get("hour")),
            "LcwDeltaDay": _to_decimal(delta.get("day")),
            "LcwDeltaWeek": _to_decimal(delta.get("week")),
            "LcwDeltaMonth": _to_decimal(delta.get("month")),
            "LcwDeltaQuarter": _to_decimal(delta.get("quarter")),
            "LcwDeltaYear": _to_decimal(delta.get("year")),
            # keep raw JSON for Tokens.TkLcwLinks and
            # LiveCoinWatchData.LcwRawData
            "LcwLinks": json.dumps(links, separators=(",", ":"), ensure_ascii=False),
            "LcwDataSource": provider or "live_coin_watch_api",
            "LcwRawData": json.dumps(payload, separators=(",", ":"), ensure_ascii=False),
            "LcwTimestamp": retrieved_at,
            # image columns for Tokens.* (named placeholders to avoid mixing)
            "LcwPng32": png32,
            "LcwPng64": png64,
            "LcwWebp32": webp32,
            "LcwWebp64": webp64,
        }

        # --- does a snapshot row exist? ---
        select_sql = """
            SELECT LcwKey
            FROM LiveCoinWatchData
            WHERE LcwTkKey = %s
            LIMIT 1
        """

        insert_sql = """
            INSERT INTO LiveCoinWatchData
            (
                LcwTkKey,
                LcwRank, LcwAge,
                LcwRate, LcwVolume, LcwCap, LcwLiquidity,
                LcwExchanges, LcwMarkets, LcwPairs,
                LcwAllTimeHighUSD, LcwCirculatingSupply, LcwTotalSupply, LcwMaxSupply,
                LcwDeltaHour, LcwDeltaDay, LcwDeltaWeek, LcwDeltaMonth, LcwDeltaQuarter, LcwDeltaYear,
                LcwDataSource, LcwRawData, LcwTimestamp
            )
            VALUES
            (
                %(LcwTkKey)s,
                %(LcwRank)s, %(LcwAge)s,
                %(LcwRate)s, %(LcwVolume)s, %(LcwCap)s, %(LcwLiquidity)s,
                %(LcwExchanges)s, %(LcwMarkets)s, %(LcwPairs)s,
                %(LcwAllTimeHighUSD)s, %(LcwCirculatingSupply)s, %(LcwTotalSupply)s, %(LcwMaxSupply)s,
                %(LcwDeltaHour)s, %(LcwDeltaDay)s, %(LcwDeltaWeek)s, %(LcwDeltaMonth)s, %(LcwDeltaQuarter)s, %(LcwDeltaYear)s,
                %(LcwDataSource)s, %(LcwRawData)s, %(LcwTimestamp)s
            )
        """

        update_sql = """
            UPDATE LiveCoinWatchData
            SET
                LcwRank = %(LcwRank)s,
                LcwAge = %(LcwAge)s,
                LcwRate = %(LcwRate)s,
                LcwVolume = %(LcwVolume)s,
                LcwCap = %(LcwCap)s,
                LcwLiquidity = %(LcwLiquidity)s,
                LcwExchanges = %(LcwExchanges)s,
                LcwMarkets = %(LcwMarkets)s,
                LcwPairs = %(LcwPairs)s,
                LcwAllTimeHighUSD = %(LcwAllTimeHighUSD)s,
                LcwCirculatingSupply = %(LcwCirculatingSupply)s,
                LcwTotalSupply = %(LcwTotalSupply)s,
                LcwMaxSupply = %(LcwMaxSupply)s,
                LcwDeltaHour = %(LcwDeltaHour)s,
                LcwDeltaDay = %(LcwDeltaDay)s,
                LcwDeltaWeek = %(LcwDeltaWeek)s,
                LcwDeltaMonth = %(LcwDeltaMonth)s,
                LcwDeltaQuarter = %(LcwDeltaQuarter)s,
                LcwDeltaYear = %(LcwDeltaYear)s,
                LcwDataSource = %(LcwDataSource)s,
                LcwRawData = %(LcwRawData)s,
                LcwTimestamp = %(LcwTimestamp)s
            WHERE LcwTkKey = %(LcwTkKey)s
        """

        # Update Tokens' LCW fields (do not touch non-LCW columns)
        update_tokens_sql = """
            UPDATE Tokens
            SET
                TkLcwName = %(LcwName)s,
                TkLcwRank = %(LcwRank)s,
                TkLcwAge = %(LcwAge)s,
                TkLcwColor = %(LcwColor)s,
                TkLcwExchanges = %(LcwExchanges)s,
                TkLcwMarkets = %(LcwMarkets)s,
                TkLcwPairs = %(LcwPairs)s,
                TkLcwCategories = %(LcwCategories)s,
                TkLcwAllTimeHighUsd = %(LcwAllTimeHighUSD)s,
                TkLcwCirculatingSupply = %(LcwCirculatingSupply)s,
                TkLcwTotalSupply = %(LcwTotalSupply)s,
                TkLcwMaxSupply = %(LcwMaxSupply)s,
                TkLcwRate = %(LcwRate)s,
                TkLcwVolume = %(LcwVolume)s,
                TkLcwCap = %(LcwCap)s,
                TkLcwLiquidity = %(LcwLiquidity)s,
                TkLcwCode  = %(LcwCode)s,
                TkLcwDeltaHour = %(LcwDeltaHour)s,
                TkLcwDeltaDay = %(LcwDeltaDay)s,
                TkLcwDeltaWeek = %(LcwDeltaWeek)s,
                TkLcwDeltaMonth = %(LcwDeltaMonth)s,
                TkLcwDeltaQuarter = %(LcwDeltaQuarter)s,
                TkLcwDeltaYear = %(LcwDeltaYear)s,
                TkLcwPng32 = %(LcwPng32)s,
                TkLcwPng64 = %(LcwPng64)s,
                TkLcwWebp32 = %(LcwWebp32)s,
                TkLcwWebp64 = %(LcwWebp64)s,
                TkLcwLinks = %(LcwLinks)s,
                TkLcwSyncStatus = 'success',
                TkLcwLastSync = %(LcwTimestamp)s
            WHERE TkKey = %(LcwTkKey)s
        """

        # TokenPriceHistory (one insert; runner should guard once-per-cycle)
        insert_tph_sql = """
            INSERT INTO TokenPriceHistory
                (TphTkKey, TphPrice, TphVolume, TphMarketCap, TphTimestamp, TphInterval, TphSource)
            VALUES
                (%(LcwTkKey)s, %(LcwRate)s, %(LcwVolume)s, %(LcwCap)s, %(LcwTimestamp)s, '1h', 'LiveCoinWatch')
        """

        try:
            exists_rows = self.e.execute_query(select_sql, (row["LcwTkKey"],))
            self.logger.info("✅ LiveCoinWatchData stored for LcwTkKey=%s...", row["LcwTkKey"])
            exists = bool(exists_rows.rows)
        except Exception as e:
            self.logger.error(
                "LiveCoinWatchData select failed for LcwTkKey=%s: %s", row["LcwTkKey"], e
            )
            return 0

        # snapshot insert/update
        try:
            if exists:
                self.e.execute_non_query(update_sql, row)
                # self.logger.info("LiveCoinWatchData updated LcwTkKey=%s", row["LcwTkKey"])
            else:
                self.e.execute_non_query(insert_sql, row)
                # self.logger.info("LiveCoinWatchData inserted LcwTkKey=%s", row["LcwTkKey"])
        except Exception as e1:
            self.logger.error(
                "LiveCoinWatchData upsert failed LcwTkKey=%s: %s", row["LcwTkKey"], e1
            )
            return 0

        # update Tokens with LCW fields (+ store image/meta links for
        # convenience)
        try:
            self.e.execute_non_query(update_tokens_sql, row)
        except Exception as e2:
            self.logger.error("Tokens LCW update failed TkKey=%s: %s", row["LcwTkKey"], e2)

        # -------------------------------
        # TokenImages: replace LCW images
        # -------------------------------
        try:
            # hard-delete existing LCW images for these four types
            del_sql = """
                DELETE FROM TokenImages
                WHERE TiTkKey = %s
                  AND TiImageSource = 'live_coin_watch'
                  AND TiImageType IN ('png32','png64','webp32','webp64')
            """
            self.e.execute_non_query(del_sql, (token_key,))

            # build rows for any non-empty URLs
            new_imgs = []
            for kind, url in (
                ("png32", png32),
                ("png64", png64),
                ("webp32", webp32),
                ("webp64", webp64),
            ):
                if url and str(url).strip():
                    new_imgs.append((token_key, kind, str(url).strip(), "live_coin_watch", True))

            if new_imgs:
                ins_sql = """
                    INSERT INTO TokenImages
                        (TiTkKey, TiImageType, TiImageUrl, TiImageSource, TiIsActive)
                    VALUES
                        (%s, %s, %s, %s, %s)
                """
                self.e.execute_many(ins_sql, new_imgs)
                # self.logger.info("TokenImages LCW replaced TkKey=%s (inserted=%d)", token_key, len(new_imgs))
            else:
                self.logger.info("TokenImages LCW cleared TkKey=%s (no new images)", token_key)
        except Exception as eimg:
            self.logger.error("TokenImages LCW replace failed TkKey=%s: %s", token_key, eimg)

        # ---------------------------------
        # TokenSocialLinks: upsert by platform
        # ---------------------------------
        try:
            # Only upsert what LCW provided; do NOT mass-deactivate to avoid
            # clobbering manual links.
            platform_map = {
                "website": "website",
                "whitepaper": "whitepaper",
                "twitter": "twitter",
                "reddit": "reddit",
                "telegram": "telegram",
                "discord": "discord",
                "medium": "medium",
                "instagram": "instagram",
                "tiktok": "tiktok",
                "youtube": "youtube",
                "linkedin": "linkedin",
                "twitch": "twitch",
                "spotify": "spotify",
                "naver": "naver",
                "wechat": "wechat",
                "soundcloud": "soundcloud",
            }
            upserts = []
            for k, v in (links or {}).items():
                plat = platform_map.get((k or "").strip().lower())
                if not plat:
                    continue
                if not v or not str(v).strip():
                    continue
                upserts.append((token_key, plat, str(v).strip()))

            if upserts:
                link_sql = """
                    INSERT INTO TokenSocialLinks
                        (TslTkKey, TslPlatform, TslUrl, TslIsActive)
                    VALUES
                        (%s, %s, %s, TRUE)
                    ON DUPLICATE KEY UPDATE
                        TslUrl = VALUES(TslUrl),
                        TslIsActive = TRUE,
                        TslUpdatedAt = CURRENT_TIMESTAMP
                """
                self.e.execute_many(link_sql, upserts)
                # self.logger.info("TokenSocialLinks upserted TkKey=%s (rows=%d)", token_key, len(upserts))
            else:
                self.logger.info("TokenSocialLinks: no LCW links to upsert TkKey=%s", token_key)
        except Exception as elnk:
            self.logger.error("TokenSocialLinks upsert failed TkKey=%s: %s", token_key, elnk)

        # ---------------------------------
        # TokenPriceHistory (runner should guard once-per-cycle)
        # ---------------------------------
        try:
            self.e.execute_non_query(insert_tph_sql, row)
        except Exception as e3:
            self.logger.info(
                "TokenPriceHistory insert (LCW) failed TphTkKey=%s: %s", row["LcwTkKey"], e3
            )

        return 1
