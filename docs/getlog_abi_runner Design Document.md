# getlog_abi_runner — Specification & Developer Onboarding

## MODULE_EXPORT_PACKAGE

---

## 1. Overview

**getlog_abi_runner** is a high‑throughput, multi‑worker ingestion service in the **DexSwapX / Callidus** pipeline.  
Its role is to:

- Lease wallet / contract addresses from `WalletProcessingState`
- Retrieve on‑chain logs (`eth_getLogs`) from RPC providers (NowNodes, Alchemy)
- Persist raw logs into `GetTxLogs`
- Retrieve, version, and store contract ABIs in `ContractABIs`
- Coordinate progress safely across many concurrent workers

This runner is intentionally **log‑centric and ABI‑centric**.  
Decoding, heuristics, and block‑level ingestion are downstream responsibilities.

---

## 2. Core Responsibilities

| Area | Responsibility |
|----|----|
| Concurrency | Slot‑based leasing with TTL recovery |
| Data | Raw EVM log ingestion |
| ABI | Verified ABI retrieval + versioning |
| Safety | Idempotent writes, lease expiry |
| Observability | Session + worker lifecycle tracking |

---

## 3. High‑Level Architecture

```
+--------------------+
| getlog_abi_runner  |
+--------------------+
        |
        v
+-------------------------+
| WalletProcessingState   |  <-- address leasing / TTL
+-------------------------+
        |
        v
+-------------------------+
| RPC Providers           |
| (NowNodes / Alchemy)    |
+-------------------------+
        |
        v
+-------------------------+
| GetTxLogs               |
+-------------------------+
        |
        v
+-------------------------+
| ContractABIs            |
+-------------------------+
```

---

## 4. Sequence Diagram

```mermaid
sequenceDiagram
    participant R as getlog_abi_runner
    participant DB as MySQL
    participant RPC as RPC Provider
    participant ABI as ABI Source

    R->>DB: create session
    R->>DB: register worker

    loop slot loop
        R->>DB: lease WPS rows (FOR UPDATE SKIP LOCKED)
        DB-->>R: assigned addresses

        R->>RPC: eth_getLogs(address, block range)
        RPC-->>R: logs[]

        R->>DB: batch insert GetTxLogs

        alt ABI missing
            R->>ABI: fetch ABI
            ABI-->>R: ABI JSON / not found
            R->>DB: upsert ContractABIs
        end

        R->>DB: update WPS progress + heartbeat
    end

    R->>DB: mark session complete
```

---

## 5. Data Model (Conceptual)

### WalletProcessingState
Represents a unit of work:
- Address
- Block range
- Assigned worker / slot
- Lease expiry
- Progress markers

### GetTxLogs
Stores **raw logs only**:
- blockNumber
- txHash
- logIndex
- address
- topics[0..3]
- data

### ContractABIs
Stores ABI metadata:
- address
- abi_json
- verified flag
- source
- version hash (optional)
- error counters

---

## 6. Execution Model

### Workers
- Each worker owns **N slots**
- Each slot leases **K addresses**
- Slots are isolated (no sharing)

### Leasing Rules
- Rows are locked with `SKIP LOCKED`
- Lease expiry enables crash recovery
- Heartbeats extend leases
- Expired rows are reclaimable

---

## 7. Configuration Summary

| Category | Examples |
|----|----|
| Concurrency | workers, slots_per_worker |
| Leasing | lease_seconds |
| RPC | provider, block_chunk_size |
| DB | insert_batch_size |
| ABI | source priority |

All values are expected to come from **SystemConfig**, not hard‑coded.

---

## 8. Failure & Recovery

| Scenario | Behavior |
|----|----|
| Worker crash | Lease expires, work reclaimed |
| RPC failure | Retry/backoff |
| ABI unavailable | Mark unavailable, retry later |
| DB failure | Safe retry via idempotent ops |

---

## 9. Observability

Minimum signals:
- Session status
- Worker heartbeats
- Slot utilization
- Logs/sec inserted
- ABI success vs unavailable

Designed to plug into Callidus health dashboards.

---

## 10. Developer Onboarding Summary

### What This Runner Is
- **Ingestion only**
- No decoding
- No heuristics
- No block storage

### What This Runner Is Not
- Not a decoder
- Not a block fetcher
- Not a wallet classifier

### Key Mental Model
> Think of this runner as a **firehose** that captures *everything*, safely and quickly.

### Files to Understand First
1. `getlog_abi_runner_crud.py` — leasing + persistence
2. `api.py` — RPC & ABI access
3. `manager.py` — DB + config + logging
4. `WalletProcessingState` schema

### Common Mistakes
- Adding decoding logic here ❌
- Hard‑coding provider URLs ❌
- Ignoring lease expiry ❌

### Safe Extensions
- Add providers (RPC or ABI)
- Improve batching heuristics
- Add metrics exporters
- Add new ABI sources

---

## 11. Reuse Template (Other Chains)

To adapt this runner to another blockchain:
1. Replace RPC log retrieval capability
2. Map log schema to GetTxLogs‑like table
3. Plug ABI retrieval equivalent
4. Keep leasing + slot model unchanged

This separation is intentional.

---

## 12. Design Philosophy

- **Deterministic**
- **Recoverable**
- **Horizontally scalable**
- **Provider‑agnostic**
- **Schema‑driven**

If it crashes, it resumes.
If it scales, it stays safe.

---

**Author:** acg  
**System:** DexSwapX / Callidus  
