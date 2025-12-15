
# DexSwapX – pool_runner Specification

Author: acg  
Version: 1.0  
Component: pool_runner  

---

## 1. Purpose

The **pool_runner** discovers, filters, normalizes, and persists liquidity pools (LP pairs)
for known tokens on a specific blockchain + DEX combination. It is the **first market‑data
ingestion stage** in the DexSwapX pipeline.

---

## 2. Responsibilities

- Discover pools via DexScreener
- Filter by chain + dex
- Normalize to DTOs
- Create/update Pools
- Persist PoolLinks and PoolImages
- Update token market data once per cycle
- Optionally enrich tokens via LiveCoinWatch
- Emit metrics, logs, and alarms

Out of scope: blocks, tx logs, wallets, ABI decoding.

---

## 3. High-Level Architecture

```text
pool_runner (CLI)
   |
   v
TokenService  ---> Tokens
   |
TokenProcessor
   |
PoolProcessor
   |
PoolService  ---> Pools / PoolLinks / PoolImages
   |
ApiWrapper   ---> DexScreener / LiveCoinWatch
```

---

## 4. Sequence Diagram

```mermaid
sequenceDiagram
    participant R as pool_runner
    participant T as TokenService
    participant TP as TokenProcessor
    participant PP as PoolProcessor
    participant PS as PoolService
    participant API as ApiWrapper
    participant DB as Database

    R->>T: load active tokens
    T->>DB: SELECT Tokens
    DB-->>T: token rows

    loop per token
        R->>TP: process token
        TP->>API: get_pairs()
        API-->>TP: Pair DTOs

        TP->>PP: filter pools
        PP-->>TP: filtered DTOs

        TP->>PS: upsert_pairs_from_dto()
        PS->>DB: INSERT/UPDATE Pools
        PS->>DB: REPLACE PoolLinks
        PS->>DB: REPLACE PoolImages

        TP->>T: upsert market data
        T->>DB: UPDATE Tokens
        T->>DB: INSERT TokenPriceHistory

        opt LCW enabled
            TP->>API: get_token_snapshot()
            API-->>TP: LCW snapshot
            TP->>DB: UPSERT LiveCoinWatchData
        end
    end
```

---

## 5. Configuration Requirements

Required keys (validated at startup):

- gb_chain_id
- gb_chain_dexid
- gb_chain_number
- pr_enabled
- pr_batch_size
- pr_interval_sec
- dex_api_base_url
- dex_timeout_ms

Optional:

- lcw_enabled
- lcw_api_key
- lcw_timeout_ms

---

## 6. Error Handling

- API rate limits → retry / backoff / skip token
- Invalid pair data → skip pool
- LCW failure → disable LCW for token
- DB constraint error → log and continue
- Config validation failure → hard exit

---

## 7. Developer Onboarding Summary

### What this runner does (mental model)

Think of **pool_runner** as:

> “For every known token, find where it trades, store those markets, and snapshot the market state.”

It does **not** care about transactions or wallets — only *where liquidity exists*.

---

### Where to start reading code

1. `pool_runner.py` (CLI + lifecycle)
2. `TokenProcessor.batch_process_tokens()`
3. `PoolProcessor.filter_pools()`
4. `PoolService.upsert_pairs_from_dto()`
5. Database methods prefixed with `pr_`

---

### Safe changes for new developers

- Adding new pool filters (volume, TVL, age)
- Adding new PoolLinks platforms
- Adding new metrics or alarms
- Improving logging / diagnostics
- Adding new provider adapters (API layer)

---

### Dangerous changes (need care)

- Pool identity logic (address normalization)
- Token ↔ pool foreign keys
- One‑per‑cycle guards
- LCW disable logic
- Batch sizing / concurrency

---

### Common Debug Tips

- Enable `--dry-run` first
- Use `--log-level DEBUG`
- Check `ProcessingPerformanceLog`
- Verify chain + dex config values
- Confirm pool addresses are lowercase

---

## 8. Extension Ideas

- Parallel token batches
- Pool churn detection
- Historical pool snapshots
- Pool confidence scoring
- Cross‑DEX aggregation

---

END OF DOCUMENT
