#!/usr/bin/env bash
set -euo pipefail

echo "➡️  Creating pool_runner CRUD…"
mkdir -p src/dexswapx/database/mysql/runners
mkdir -p tests/unit/dexswapx/database/runners

# 1) PoolRunnerCrud (pr_* only)
cat > src/dexswapx/database/mysql/runners/pool_runner_crud.py <<'PY'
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
        self.log = logging.getLogger(__name__ + ".pool_runner")

    # ---- Tokens (reads) ----
    def pr_get_active_tokens(self, chain_filter: Optional[int] = None) -> List[Dict[str, Any]]:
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
    def pr_upsert_pool(self, *, pair_address: str, chain_id: int, dex_id: str,
                       base_token: str, quote_token: str, url: str) -> int:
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
    def pr_insert_pool_links(self, *, pool_key: int, links: Sequence[Tuple[str, str, Optional[str]]]) -> int:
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
        rows = [(int(pool_key), (platform or "").lower(), url, label)
                for platform, url, label in links if url]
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
    def pr_insert_token_price_history(self, *, token_key:int, price:float,
                                      volume:Optional[float], market_cap:Optional[float],
                                      interval:str, source:str) -> int:
        sql = """
            INSERT INTO TokenPriceHistory
                (TphTkKey, TphPrice, TphVolume, TphMarketCap, TphInterval, TphSource, TphTimestamp)
            VALUES
                (%s, %s, %s, %s, %s, %s, NOW())
        """
        params = (int(token_key),
                  float(price),
                  (None if volume is None else float(volume)),
                  (None if market_cap is None else float(market_cap)),
                  interval, source)
        return self.e.execute_non_query(sql, params)

    def pr_insert_token_price_history_batch(self, rows: Sequence[Tuple[int, float, Optional[float], Optional[float], str, str]]) -> int:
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
        rows2 = [(int(tk), float(p), None if v is None else float(v),
                  None if mc is None else float(mc), ivl, src)
                 for (tk,p,v,mc,ivl,src) in rows]
        res = self.e.execute_many(sql, rows2, commit=True)
        return getattr(res, "affected_rows", res or 0)

    # ---- LiveCoinWatch (delegate to manager if present) ----
    def pr_upsert_livecoinwatch_data(self, *, token_key:int, payload:Dict[str,Any],
                                     retrieved_at:str, provider:str) -> int:
        try:
            from ..manager import MySQLDatabaseManager  # type: ignore
        except Exception:
            MySQLDatabaseManager = None  # type: ignore
        owner = getattr(self.e, "_owner", None)
        if MySQLDatabaseManager and isinstance(owner, MySQLDatabaseManager) and hasattr(owner, "pr_upsert_livecoinwatch_data"):
            return owner.pr_upsert_livecoinwatch_data(
                token_key=token_key, payload=payload,
                retrieved_at=retrieved_at, provider=provider
            )
        self.log.warning("LCW upsert delegated method missing; skipping.")
        return 0
PY

# 2) (Optional) tiny helper in factory to fetch the PoolRunnerCrud
#     - idempotent: we append only if not present
if ! grep -q "def get_pool_runner_crud" src/dexswapx/database/factory.py; then
  cat >> src/dexswapx/database/factory.py <<'PY'

# ---- Convenience: get PoolRunner CRUD for a runner ----
def get_pool_runner_crud(runner_name: str = "pool_runner"):
    """
    Returns a PoolRunnerCrud bound to the manager's executor.
    """
    from dexswapx.database.mysql.runners.pool_runner_crud import PoolRunnerCrud
    mgr = get_database_manager(runner_name=runner_name)
    return PoolRunnerCrud(mgr.executor)
PY
fi

# 3) Unit test (focused smoke test)
cat > tests/unit/dexswapx/database/runners/test_pool_runner_crud_min.py <<'PY'
from dexswapx.database.factory import get_database_manager, reset_database_manager
from dexswapx.database.mysql.runners.pool_runner_crud import PoolRunnerCrud

def test_pool_runner_crud_min(monkeypatch):
    reset_database_manager()
    mgr = get_database_manager(runner_name="pool_runner")
    crud = PoolRunnerCrud(mgr.executor)

    called = {"Q":0, "NQ":0, "EM":0}
    def fake_query(sql, params=None, commit=False):
        called["Q"] += 1
        return type("QR", (), {"rows":[{"TkKey":1}],"row_count":1,"execution_time_ms":0,"affected_rows":1})()
    def fake_nonquery(sql, params=None):
        called["NQ"] += 1
        return 1
    def fake_many(sql, rows, commit=False):
        called["EM"] += len(rows)
        return type("BR", (), {"affected_rows":len(rows)})()

    mgr.executor.execute_query = fake_query
    mgr.executor.execute_non_query = fake_nonquery
    mgr.executor.execute_many = fake_many

    # calls
    _ = crud.pr_get_active_tokens(chain_filter=146)
    _ = crud.pr_upsert_pool(pair_address="0xabc", chain_id=146, dex_id="swapx",
                            base_token="0xbt", quote_token="0xqt", url="https://dexs")
    _ = crud.pr_insert_pool_links(pool_key=1, links=[("website","http://swapx.fi/","Website"),("docs","https://docs","Docs")])
    _ = crud.pr_insert_pool_images(pool_key=1, images=[("logo","http://logo.png")])
    _ = crud.pr_insert_token_price_history(token_key=1, price=1.23, volume=None, market_cap=None, interval="1h", source="unit")
    _ = crud.pr_insert_token_price_history_batch([(1,1.2,None,None,"1h","unit"), (2,0.9,10.0,1_000_000,"1h","unit")])
    _ = crud.pr_upsert_livecoinwatch_data(token_key=1, payload={"name":"SwapX"}, retrieved_at="2025-01-01 00:00:00", provider="lcw")

    assert called["Q"] >= 1
    assert called["NQ"] >= 2
    assert called["EM"] >= 3
PY

echo "✅ pool_runner CRUD created. Run tests:"
echo "PYTHONPATH=src poetry run pytest -q tests/unit/dexswapx/database/runners/test_pool_runner_crud_min.py"

