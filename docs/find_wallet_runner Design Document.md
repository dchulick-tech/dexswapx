
# FIND_WALLET_RUNNER – Specification & Onboarding

## Developer Onboarding Summary
The `find_wallet_runner` is responsible for discovering, validating, and scoring wallet
addresses from on-chain transaction data. It operates **after** blocks, transactions,
and logs have already been ingested.

### Where It Fits
Block Runner → Tx Runner → ABI/Heuristics → **Find Wallet Runner** → Analytics

### Key Concepts
- Wallet candidates come from decoded tx/log data
- Confidence scoring determines persistence
- Idempotent inserts ensure safe re-runs
- Fully driven by SystemConfig (`fw_*`)

### First-Time Setup
1. Ensure DB schema & upstream runners are complete
2. Validate SystemConfig using ConfigValidator
3. Run with small batch size for initial validation
4. Scale workers once metrics are healthy

## Sequence Diagram

```mermaid
sequenceDiagram
    participant FW as find_wallet_runner
    participant DB as MySQL
    participant H as Heuristics

    FW->>DB: Fetch unprocessed transactions
    FW->>H: Apply wallet heuristics
    H-->>FW: Wallet candidates + scores
    FW->>DB: Upsert wallets
    FW->>DB: Update checkpoint
```

## Operational Notes
- Safe to stop/restart
- Checkpoints prevent duplication
- Monitor wallet discovery rate
