#!/usr/bin/env python3
"""
Smoke test for PoolRunner CRUD (V1 + V2).
- Ensures manager connects
- Runs basic CRUD calls
- Exercises pr_upsert_from_dexscreener in V2
"""

import os
import sys

sys.path.insert(0, os.path.join(os.getcwd(), "src"))

from dexswapx.database.factory import (
    get_database_manager,
    get_pool_runner_crud,
    reset_database_manager,
)


def smoke_v1():
    print("=== V1 CRUD (flag OFF) ===")
    os.environ["PR_USE_V2_CRUD"] = "0"
    reset_database_manager()
    mgr = get_database_manager(runner_name="pool_runner")
    print("ping:", mgr.test_connection())
    crud = get_pool_runner_crud("pool_runner")
    print("tokens:", len(crud.pr_get_active_tokens(chain_filter=146)))
    print(
        "tph insert rc:",
        crud.pr_insert_token_price_history(
            token_key=1, price=0.01, volume=None, market_cap=None, interval="1h", source="smoke"
        ),
    )


def smoke_v2():
    print("=== V2 CRUD (flag ON) ===")
    os.environ["PR_USE_V2_CRUD"] = "1"
    reset_database_manager()
    crud = get_pool_runner_crud("pool_runner")
    payload = {
        "pairAddress": "0xabc",
        "chainId": "sonic",
        "dexId": "swapx",
        "url": "https://dexscreener.com/sonic/0xabc",
        "baseToken": {"address": "0xbt"},
        "quoteToken": {"address": "0xqt"},
        "websites": [("Website", "http://swapx.fi/", "Website")],
        "images": [("logo", "http://logo.png")],
        "priceUsd": 0.01,
        "volume24h": 1000.0,
        "fdv": 1000000,
    }
    print("batch rows:", crud.pr_upsert_from_dexscreener(payload))


if __name__ == "__main__":
    smoke_v1()
    print()
    smoke_v2()
