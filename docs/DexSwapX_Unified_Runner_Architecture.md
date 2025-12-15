
# DexSwapX / Callidus – Unified Runner Architecture & Specification

Author: acg  
Version: 1.0  
Status: Canonical Reference  

---

## 1. Executive Summary

This document unifies the design, responsibilities, and conventions of the three core
DexSwapX runners:

- **pool_runner** – market & liquidity discovery
- **getlog_abi_runner** – raw on-chain log and ABI ingestion
- **find_wallet_runner** – wallet extraction and confidence scoring

It also defines **authoritative naming conventions** for:
- Database schema (DDL)
- SystemConfig keys

This document supersedes individual runner specs as the **top-level architectural reference**.

---

## 2. Canonical Runner Pipeline

```text
pool_runner
   ↓
getlog_abi_runner
   ↓
find_wallet_runner
   ↓
analytics / attribution / scoring
```

Each runner:
- Is single-responsibility
- Is idempotent
- Is restart-safe
- Is SystemConfig-driven

---

## 3. Runner Responsibilities

| Runner | Responsibility | Owns Tables |
|------|---------------|------------|
| pool_runner | Discover pools & market data | Pools, PoolLinks, PoolImages |
| getlog_abi_runner | Ingest raw logs & ABIs | GetTxLogs, ContractABIs |
| find_wallet_runner | Extract wallets | Wallets, WalletFacts |

---

## 4. pool_runner Specification

### Purpose
Discovers liquidity pools for known tokens using DexScreener and optionally LiveCoinWatch.

### Guarantees
- Pools uniquely identified by lowercased address
- Chain + dex filtering mandatory
- Idempotent persistence

### Core Tables
- Pools
- PoolLinks
- PoolImages
- TokenPriceHistory
- LiveCoinWatchData

---

## 5. getlog_abi_runner Specification

### Purpose
High-throughput ingestion of raw EVM logs and verified ABIs using slot-based leasing.

### Guarantees
- No decoding or heuristics
- Lease-based recovery
- Provider-agnostic RPC

### Core Tables
- WalletProcessingState
- GetTxLogs
- ContractABIs

---

## 6. find_wallet_runner Specification

### Purpose
Extracts, scores, and persists wallet entities from decoded transaction data.

### Guarantees
- Confidence-based persistence
- Checkpoint-driven progress
- Idempotent upserts

### Core Tables
- Wallets
- WalletConfidenceAttribution
- WalletHeuristicFacts

---

## 7. Cross-Runner Rules

1. No runner mutates another runner’s primary tables
2. All addresses stored lowercase
3. No decoding in ingestion layers
4. No RPC calls in extraction layers
5. External APIs must fail soft
6. All config comes from SystemConfig

---

# APPENDIX A — DATABASE (DDL) NAMING CONVENTIONS

## A.1 Table Naming
- PascalCase plural table names
- Singular primary key `{Prefix}Key`

## A.2 Column Prefixes

| Prefix | Table |
|------|------|
| Po | Pools |
| Tk | Tokens |
| Lcw | LiveCoinWatchData |
| Ti | TokenImages |
| Tsl | TokenSocialLinks |
| Wps | WalletProcessingState |
| Ptl | PairTransactionLogs |

Rule: Column prefix must match table semantic owner.

## A.3 Temporal Columns
- CreatedAt
- UpdatedAt
- LastChecked
- ResponseCode

## A.4 Boolean Columns
- BOOLEAN type
- Prefixed with Is/Has
- Explicit defaults

---

# APPENDIX B — SYSTEMCONFIG NAMING CONVENTIONS

## B.1 Prefix Families

| Prefix | Scope |
|------|------|
| pr_ | pool_runner |
| fw_ | find_wallet_runner |
| lcw_ | LiveCoinWatch |
| dex_ | DexScreener |
| nn_ | NowNodes |
| dd_ | Database defaults |
| log_ | Logging |
| al_ | Alerts |

No SystemConfig key may exist without an approved prefix.

## B.2 Enable Pattern
```
{prefix}enabled = true|false
```

If enabled, dependent keys are required.

## B.3 Suffix Semantics

| Suffix | Meaning |
|------|--------|
| _ms | milliseconds |
| _sec | seconds |
| _size | batch/size |
| _rate | float |
| _enabled | boolean |

## B.4 Forbidden Keys
The following must live only in `.env`:
- DB_HOST
- DB_PASSWORD
- DB_USER
- DB_NAME

---

# APPENDIX C — NAMING CONVERSION (Legacy → Canonical)

| Legacy | Canonical |
|------|-----------|
| poolAddress | PoPoolAddress |
| clean_address | PoPoolAddressClean |
| token_id | TkKey |
| wallet_address | WpsAddress |
| is_active | {Prefix}IsActive |

---

# APPENDIX D — Developer Orientation (One Page)

### Mental Model
- pool_runner finds **where liquidity exists**
- getlog_abi_runner records **everything that happened**
- find_wallet_runner decides **who matters**

If a feature fits more than one runner, it belongs in none.

### Safe Changes
- Filters
- Metrics
- Logging
- New providers

### Dangerous Changes
- Identity keys
- Leasing logic
- Address normalization
- Confidence thresholds

---

END OF DOCUMENT
