import logging
from typing import Any, Dict, List, Optional, Sequence, Tuple

from ..executor import MySQLQueryExecutor


class PoolRunnerCrud:
    """
    V2: High-throughput, transactional CRUD for pool_runner.
    - Keeps the same public pr_* methods and return types.
    - Adds pr_upsert_from_dexscreener(payload) for atomic batch writes.
    - All writes commit internally; read methods unchanged.
    """

    def __init__(self, executor: MySQLQueryExecutor):
        self.e = executor
        self.log = logging.getLogger(__name__ + ".pool_runner.v2")

    # ------------------------------
    # Shared helpers (internal)
    # ------------------------------
    def _tx(self):
        """
        Lightweight transaction context using the executor's connection_manager.
        """
        cm = self.e.connection_manager

        class _Tx:
            def __enter__(_s):
                _s.ctx = cm.get_connection()
                _s.conn = _s.ctx.__enter__()
                # apply session vars if session_manager exists
                sm = getattr(self.e, "session_manager", None)
                if sm:
                    try:
                        sm.apply(_s.conn)
                    except Exception:
                        pass
                # begin (ensure autocommit off)
                try:
                    if getattr(_s.conn, "get_autocommit", None) and _s.conn.get_autocommit():
                        _s.conn.autocommit(False)
                except Exception:
                    pass
                return _s.conn

            def __exit__(_s, exc_type, *_):
                try:
                    if exc_type:
                        try:
                            _s.conn.rollback()
                        except Exception:
                            pass
                    else:
                        try:
                            _s.conn.commit()
                        except Exception:
                            pass
                finally:
                    try:
                        _s.conn.autocommit(True)
                    except Exception:
                        pass
                    _s.ctx.__exit__(exc_type, *_)

        return _Tx()

    def _exec(self, conn, sql: str, params=None) -> int:
        with conn.cursor() as cur:
            cur.execute(sql, params or ())
            return getattr(cur, "rowcount", 0)

    def _many(self, conn, sql: str, rows: Sequence[tuple]) -> int:
        if not rows:
            return 0
        with conn.cursor() as cur:
            cur.executemany(sql, rows)
            return getattr(cur, "rowcount", len(rows))

    # ------------------------------
    # V1-compatible public API
    # ------------------------------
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

    def pr_insert_pool_links(
        self, *, pool_key: int, links: Sequence[Tuple[str, str, Optional[str]]]
    ) -> int:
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
        res = self.e.execute_many(sql, rows, commit=True)
        return getattr(res, "affected_rows", res or 0)

    def pr_insert_pool_images(self, *, pool_key: int, images: Sequence[Tuple[str, str]]) -> int:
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

    def pr_insert_token_price_history_batch(
        self, rows: Sequence[Tuple[int, float, Optional[float], Optional[float], str, str]]
    ) -> int:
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

    def pr_upsert_livecoinwatch_data(
        self, *, token_key: int, payload: Dict[str, Any], retrieved_at: str, provider: str
    ) -> int:
        try:
            from ..manager import MySQLDatabaseManager  # type: ignore
        except Exception:
            MySQLDatabaseManager = None  # type: ignore
        owner = getattr(self.e, "_owner", None)
        if (
            MySQLDatabaseManager
            and isinstance(owner, MySQLDatabaseManager)
            and hasattr(owner, "pr_upsert_livecoinwatch_data")
        ):
            return owner.pr_upsert_livecoinwatch_data(
                token_key=token_key, payload=payload, retrieved_at=retrieved_at, provider=provider
            )
        self.log.info("LCW upsert delegated method missing; skipping.")
        return 0

    # ------------------------------
    # New: Atomic DexScreener upsert
    # ------------------------------
    def pr_upsert_from_dexscreener(self, payload: Dict[str, Any]) -> int:
        """
        Atomic upsert of:
          - Pools (row)
          - PoolLinks (websites)
          - PoolImages (known image slots, if present)
          - TokenPriceHistory (optional price/volume/marketcap snapshot)

        Returns total affected rows across tables (best-effort).
        """
        # tolerant field extraction
        pair = payload or {}
        pair_address = str(pair.get("pairAddress") or pair.get("address") or "").strip()
        chain_id = pair.get("chainId") or pair.get("chain") or ""
        dex_id = pair.get("dexId") or pair.get("dex") or ""
        url = pair.get("url") or ""
        base = pair.get("baseToken") or {}
        quote = pair.get("quoteToken") or {}
        base_addr = base.get("address") or ""
        quote_addr = quote.get("address") or ""

        # optional price snapshot fields (best-effort)
        price = pair.get("priceUsd")
        vol24 = (
            pair.get("volume24h") or pair.get("volume", {}).get("h24")
            if isinstance(pair.get("volume"), dict)
            else pair.get("volume24h")
        )
        mcap = pair.get("fdv") or pair.get("marketCap") or None

        # websites / labels are optional; normalize to link tuples
        # prefer pair["websites"] = [("Website","http.."),("Docs","http.."),
        # ...]
        websites = pair.get("websites") or []
        links: List[Tuple[str, str, Optional[str]]] = []
        if isinstance(websites, list):
            for w in websites:
                # accept ("kind","url") or {"kind":..,"url":..,"label":..}
                if isinstance(w, (tuple, list)) and len(w) >= 2:
                    platform, u = w[0], w[1]
                    label = w[2] if len(w) >= 3 else None
                    if u:
                        links.append(
                            (str(platform or ""), str(u), None if label is None else str(label))
                        )
                elif isinstance(w, dict):
                    platform = w.get("kind") or w.get("platform") or w.get("label") or "website"
                    u = w.get("url")
                    label = w.get("label")
                    if u:
                        links.append(
                            (str(platform or ""), str(u), None if label is None else str(label))
                        )

        # images optional; accept [("logo","http.."), ...] or
        # {"kind":..,"url":..}
        images_in = pair.get("images") or []
        images: List[Tuple[str, str]] = []
        if isinstance(images_in, list):
            for img in images_in:
                if isinstance(img, (tuple, list)) and len(img) >= 2:
                    k, u = img[0], img[1]
                    if u:
                        images.append((str(k or "logo"), str(u)))
                elif isinstance(img, dict):
                    k = img.get("kind") or "logo"
                    u = img.get("url")
                    if u:
                        images.append((str(k or "logo"), str(u)))

        total = 0
        # Convert chain_id string like "sonic" to numeric if you need; keep as-is if DB stores text.
        # Assuming numeric Sonic chainId=146 by your project context; tolerate
        # non-numeric.
        try:
            chain_id_num = int(chain_id)
        except Exception:
            chain_id_num = 146 if str(chain_id).lower() in ("sonic", "son") else 0

        if not pair_address:
            self.log.warning("DexScreener payload missing pairAddress; skipping upsert.")
            return 0

        with self._tx() as conn:
            # Pools
            sql_pool = """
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
            total += self._exec(
                conn,
                sql_pool,
                (
                    pair_address,
                    chain_id_num,
                    str(dex_id),
                    str(base_addr),
                    str(quote_addr),
                    str(url),
                ),
            )

            # PoolLinks
            if links:
                sql_links = """
                    INSERT INTO PoolLinks (PlKey, PlType, PlPlatform, Url, Label, CreatedAt)
                    SELECT PlKey, 'website', %s, %s, %s, NOW() FROM Pools WHERE PlPairAddress=%s
                    ON DUPLICATE KEY UPDATE Label = VALUES(Label)
                """
                rows = [(plat.lower(), u, lab, pair_address) for (plat, u, lab) in links]
                total += self._many(conn, sql_links, rows)

            # PoolImages
            if images:
                sql_imgs = """
                    INSERT INTO PoolImages (PiPlKey, PiKind, PiUrl, CreatedAt)
                    SELECT PlKey, %s, %s, NOW() FROM Pools WHERE PlPairAddress=%s
                    ON DUPLICATE KEY UPDATE PiUrl = VALUES(PiUrl)
                """
                rows = [(k.lower(), u, pair_address) for (k, u) in images]
                total += self._many(conn, sql_imgs, rows)

            # TokenPriceHistory snapshot (optional)
            if price is not None:
                sql_tph = """
                    INSERT INTO TokenPriceHistory
                        (TphTkKey, TphPrice, TphVolume, TphMarketCap, TphInterval, TphSource, TphTimestamp)
                    SELECT TkKey, %s, %s, %s, '1h', 'dexscreener', NOW()
                    FROM Tokens
                    WHERE TkAddress IN (%s, %s)
                    LIMIT 1
                """
                # we don't know which is tracked; best attempt with base or
                # quote
                total += self._exec(
                    conn,
                    sql_tph,
                    (
                        float(price),
                        None if vol24 is None else float(vol24),
                        None if mcap is None else float(mcap),
                        str(base_addr),
                        str(quote_addr),
                    ),
                )

        return total
