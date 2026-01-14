# DexSwapX Optimization Roadmap
## Token Efficiency & Automation Analysis

**Generated**: 2024-12-21  
**Purpose**: Reduce token consumption, automate repetitive tasks, improve accuracy

---

## 🎯 **CURRENT STATE ANALYSIS**

### Token Consumption Patterns
1. **Repetitive File Reading** (HIGH IMPACT)
   - Baseline analysis re-reads entire runners (173-7,228 lines)
   - Configuration checks re-query SystemConfig table
   - Log analysis reads entire log files repeatedly
   - **Est. waste**: 20-30K tokens per session

2. **Manual Task Execution** (MEDIUM IMPACT)
   - Database resets require manual SQL commands
   - Test suites run manually with verification
   - Cron status checks are manual
   - **Est. waste**: 5-10K tokens per session

3. **Verbose Command Output** (LOW IMPACT)
   - Full test output repeated in chat
   - Complete SQL dumps in responses
   - **Est. waste**: 2-5K tokens per session

### Manual Tasks Identified
- ✗ Database table resets
- ✗ USB backup sync operations
- ✗ Cron verification and monitoring
- ✗ Runner baseline generation
- ✗ Test suite execution
- ✗ Log analysis and monitoring
- ✗ Configuration verification
- ✗ Git status and sync checks

---

## 🚀 **PHASE 1: INFRASTRUCTURE TOOLS** (2-3 hours)

### 1.1 Admin Scripts Collection (`tools/admin/`)

Create centralized admin scripts to replace manual commands:

```bash
tools/
├── admin/
│   ├── db_reset.sh              # Reset specific tables
│   ├── db_status.sh             # Quick database status
│   ├── cron_status.sh           # Cron verification
│   ├── runner_status.sh         # All runner status
│   ├── config_verify.sh         # Validate SystemConfig
│   └── sync_usb.sh              # Automated USB sync
├── baseline/
│   ├── generate_baseline.py    # Auto-generate baseline docs
│   └── baseline_template.md    # Standard template
├── testing/
│   ├── run_all_tests.sh        # Execute full test suite
│   ├── test_summary.py         # Condensed test results
│   └── coverage_report.sh      # Coverage summary
└── monitoring/
    ├── log_monitor.py          # Watch logs in background
    ├── alert_config.yaml       # Alert thresholds
    └── health_check.sh         # System health check
```

**Benefits**:
- ✅ Single command replaces multi-step manual processes
- ✅ Reduces token consumption by 60-70%
- ✅ Consistent output format
- ✅ Error handling built-in

### 1.2 Database Management Tool

```python
# tools/admin/dexdb.py - Single CLI for all DB operations

./dexdb.py reset --tables WalletProcessingState,GetLogSessions
./dexdb.py status --runner pool
./dexdb.py config --prefix ga_
./dexdb.py backup --output backup_20241221.sql
./dexdb.py restore --file backup_20241221.sql
```

**Token Savings**: 70% reduction in database-related interactions

### 1.3 Runner Management CLI

```python
# tools/admin/runnerctl.py - Unified runner control

./runnerctl.py status                    # All runners
./runnerctl.py baseline harvest_wallet   # Generate baseline
./runnerctl.py test pool --coverage      # Run with coverage
./runnerctl.py deploy pool --cron        # Deploy to cron
./runnerctl.py logs pool --tail 50       # View logs
```

**Token Savings**: 50% reduction in runner-related queries

---

## 🧠 **PHASE 2: SMART CACHING SYSTEM** (3-4 hours)

### 2.1 Context Cache (`tools/cache/`)

Create intelligent caching to avoid re-reading files:

```python
# tools/cache/context_cache.py

class ContextCache:
    """
    Cache frequently accessed data with checksums
    Invalidate on file changes
    Store summaries instead of full content
    """
    
    def get_runner_summary(runner_name):
        """Return cached summary or generate new one"""
        
    def get_config_snapshot(prefix):
        """Cache SystemConfig by prefix"""
        
    def get_table_stats():
        """Cache table row counts, refresh every 5 min"""
```

**Features**:
- File-based cache with MD5 checksums
- Auto-invalidate on changes
- Store summaries (100 lines) instead of full files (7,228 lines)
- Configurable TTL per data type

**Token Savings**: 80% reduction for repeated queries

### 2.2 Smart File Reading

```python
# tools/cache/smart_reader.py

# Instead of reading 7,228 line file:
full_file = read_file('getlog_abi_runner.py')  # 50K tokens

# Use smart reader:
summary = smart_read('getlog_abi_runner.py', 
    sections=['imports', 'main_function', 'config'],
    max_lines=200
)  # 2K tokens (96% reduction)
```

---

## 📊 **PHASE 3: AUTOMATED BASELINE GENERATION** (2-3 hours)

### 3.1 Baseline Generator

```python
# tools/baseline/generate_baseline.py

"""
Analyzes a runner and generates complete baseline document:
- Line counts (runner, processor, service, CRUD)
- Database tables used
- Configuration keys (from SystemConfig)
- API dependencies
- Command-line options
- Entry point analysis
"""

./generate_baseline.py harvest_wallet_runner

# Outputs:
# - docs/baselines/HARVEST_WALLET_BASELINE.md
# - docs/implementation/HARVEST_WALLET_IMPLEMENTATION.md
```

**Template-driven**:
- Standard sections across all runners
- Automatic line counting
- Database schema extraction
- Config key enumeration
- No manual analysis needed

**Token Savings**: Eliminate 10-15K tokens per baseline

### 3.2 Diff-Based Updates

```bash
# Only show what changed since last baseline
./generate_baseline.py pool_runner --diff-from f326057
```

---

## 🔍 **PHASE 4: CALLIDUS MCP INTEGRATION** (1-2 hours)

### 4.1 Task Management

Use CALLIDUS MCP for persistent task tracking:

```python
# Instead of repeating context in chat:
"Working on harvest_wallet_runner (111 lines)
Need to: baseline → test → deploy
Currently at baseline phase"

# Use MCP tasks:
callidus:create_task(
    title="harvest_wallet_runner: Baseline → Production",
    description="1. Generate baseline\n2. Create tests\n3. Deploy to cron",
    priority=4
)

# Query status:
callidus:list_tasks(status="in_progress")
```

**Benefits**:
- ✅ Persistent across sessions
- ✅ No need to repeat context
- ✅ Reduces chat clutter
- ✅ Clear progress tracking

### 4.2 Decision Log

```python
# Track important decisions as notes
callidus:create_note(
    content="Decision: Skip getlog_abi debugging (2-3 days), move to harvest_wallet (2-3 hours). Reason: Worker assignment bug too complex.",
    tags="decision,runner-priority,getlog-abi"
)

# Later: Query past decisions
callidus:search_notes(tags="decision,runner-priority")
```

---

## 🤖 **PHASE 5: AUTOMATED MONITORING** (3-4 hours)

### 5.1 Background Log Monitor

```python
# tools/monitoring/log_monitor.py

"""
Runs in background, watches logs for:
- Error patterns
- Performance degradation
- Failed runs
Sends alerts only when issues detected
"""

# Start monitoring
./log_monitor.py start --runner pool --alert-on errors

# User only sees:
# ✅ [12:00] pool_runner: OK (66 tokens, 70s)
# ⚠️ [13:00] pool_runner: SLOW (66 tokens, 140s)
# ❌ [14:00] pool_runner: ERROR (timeout)
```

**Token Savings**: 90% reduction in log review tokens

### 5.2 Health Dashboard

```bash
# tools/monitoring/health_check.sh

=== DexSwapX Health Check ===
Pool Runner:      ✅ LIVE (cron: 0 * * * *)
Harvest Wallet:   ⚠️  NOT DEPLOYED
GetLog ABI:       ❌ KNOWN BUG (worker assignment)

Database:         ✅ OK (8 tables, 166 rows)
Cron:            ✅ ACTIVE (last run: 12:00, success)
API Keys:        ✅ ALL VALID
Disk:            ✅ 23% used

Last 24h:        66 pools processed (100% success)
```

**Single command replaces 10+ manual checks**

---

## 📈 **PHASE 6: TESTING AUTOMATION** (2-3 hours)

### 6.1 Condensed Test Reports

```python
# tools/testing/test_summary.py

"""
Instead of 200+ lines of pytest output:
test_pool_runner.py::test_import PASSED
test_pool_runner.py::test_config PASSED
...

Generate summary:
✅ 23 PASSED | ⏭️ 0 SKIPPED | ❌ 0 FAILED
Coverage: 83.82% (pool_runner.py)
Duration: 2.3s
Changes: +2 tests since f326057
"""
```

### 6.2 Smart Test Runner

```bash
# Only run tests affected by changes
./test_smart.py --changed-since HEAD~1

# Auto-generate missing tests
./test_smart.py --generate-for harvest_wallet_runner
```

---

## 💡 **PHASE 7: LLM INTERACTION PATTERNS** (Immediate)

### 7.1 Context Reduction Strategies

**Current Pattern** (Token Heavy):
```
User: "Check pool runner status"
Claude: [Reads 173 line file, checks cron, queries DB, shows full output]
        [5,000 tokens consumed]
```

**Optimized Pattern** (Token Light):
```
User: "Check pool runner status"
Claude: [Calls health_check.sh]
        "✅ Pool runner: LIVE, last run 12:00 (success, 66 tokens, 70s)"
        [200 tokens consumed]
```

**95% token reduction**

### 7.2 Progressive Disclosure

```
User: "Analyze harvest_wallet_runner"

Claude Response:
"harvest_wallet_runner: 111 lines (simple, no workers)
Status: Not tested
Estimated effort: 2-3 hours
Next steps: baseline → test → deploy

Want details on: [architecture|config|database|implementation]?"
```

**User chooses depth, avoiding unnecessary token burn**

### 7.3 Tool Selection Guide

**Use Shell Scripts For**:
- ✅ Database queries (status, resets, backups)
- ✅ File operations (sync, backup, move)
- ✅ Log analysis (tail, grep, summary)
- ✅ Cron management (status, add, remove)

**Use Python Tools For**:
- ✅ Complex analysis (baseline generation)
- ✅ Testing (pytest, coverage)
- ✅ Data processing (log parsing, metrics)

**Use LLM For**:
- ✅ Architecture decisions
- ✅ Code review and debugging
- ✅ Implementation planning
- ✅ Complex problem solving

**Don't Use LLM For**:
- ❌ Repetitive status checks
- ❌ Simple file reading
- ❌ Database dumps
- ❌ Log monitoring

---

## 📋 **IMPLEMENTATION PRIORITY**

### Quick Wins (Today - 2 hours)
1. ✅ Create `tools/admin/db_reset.sh` 
2. ✅ Create `tools/admin/runner_status.sh`
3. ✅ Create `tools/admin/health_check.sh`
4. ✅ Integrate CALLIDUS task tracking

**Expected savings**: 40% token reduction immediately

### Medium Term (This Week - 8 hours)
1. ✅ Smart caching system
2. ✅ Automated baseline generator
3. ✅ Condensed test reports
4. ✅ Background log monitor

**Expected savings**: 70% token reduction

### Long Term (Next Sprint - 16 hours)
1. ✅ Full monitoring dashboard
2. ✅ Automated test generation
3. ✅ CI/CD pipeline integration
4. ✅ Performance profiling tools

**Expected savings**: 85% token reduction

---

## 🎯 **SUCCESS METRICS**

### Token Efficiency
- **Baseline**: 30-50K tokens per session
- **Target**: 5-10K tokens per session
- **Goal**: 80% reduction

### Time Efficiency
- **Baseline**: 10-15 manual steps per task
- **Target**: 1-2 commands per task
- **Goal**: 85% reduction in manual steps

### Accuracy
- **Baseline**: Manual verification prone to errors
- **Target**: Automated validation
- **Goal**: Zero manual verification errors

### User Interaction
- **Baseline**: Required for every status check
- **Target**: Only required for code changes
- **Goal**: 90% reduction in non-creative interactions

---

## 🚦 **NEXT STEPS**

### Immediate (Now)
```bash
# Create tools structure
mkdir -p ~/Wing/Sonic/Dex/tools/{admin,baseline,testing,monitoring,cache}

# Start with quick wins
1. db_reset.sh - Automate database resets
2. health_check.sh - Single command status
3. CALLIDUS integration - Task tracking
```

### This Session
```bash
# Focus on harvest_wallet_runner workflow
1. Use automated baseline generator
2. Use condensed test reports
3. Use health check for status
4. Track with CALLIDUS tasks
```

### This Week
- Implement caching system
- Build monitoring tools
- Automate remaining runners

---

## 💰 **ROI ANALYSIS**

**Investment**: 20-25 hours total development
**Return**: 
- 80% token reduction = $$ savings
- 85% time reduction = faster development
- 90% fewer errors = better reliability
- 100% reproducibility = consistent quality

**Payback**: After 5-10 runner deployments

---

## 📚 **APPENDIX: Tool Specifications**

### A. Database Reset Tool
```bash
# tools/admin/db_reset.sh
#!/bin/bash
# Usage: ./db_reset.sh [table_pattern]
# Example: ./db_reset.sh WalletProcessingState
# Example: ./db_reset.sh GetLog%

TABLES=${1:-"WalletProcessingState"}
mysql -u root -pYourPassword DexSwapx <<EOF
UPDATE ${TABLES} SET Status='pending' WHERE Status='processing';
SELECT TABLE_NAME, TABLE_ROWS FROM information_schema.TABLES 
WHERE TABLE_SCHEMA='DexSwapx' AND TABLE_NAME LIKE '${TABLES}';
EOF
```

### B. Health Check Tool
```bash
# tools/admin/health_check.sh
#!/bin/bash
# Single command system status

echo "=== DexSwapX Health ==="
echo ""

# Cron status
echo "Cron Jobs:"
crontab -l | grep -E "pool_runner|harvest_wallet" || echo "  None active"

# Database status
echo ""
echo "Database:"
mysql -u root -pYourPassword DexSwapx -e "
SELECT 
    (SELECT COUNT(*) FROM WalletProcessingState WHERE WpsStatus='pending') as Pending,
    (SELECT COUNT(*) FROM WalletProcessingState WHERE WpsStatus='processing') as Processing,
    (SELECT COUNT(*) FROM Pools) as Pools,
    (SELECT COUNT(*) FROM GetTxLogs) as Logs;
" -s

# Last run status
echo ""
echo "Last Runs:"
tail -1 ~/Wing/Sonic/Dex/logs/pool_runner/pool_runner_*.log 2>/dev/null | grep "Final metrics"
```

### C. Runner Status Tool
```bash
# tools/admin/runner_status.sh
#!/bin/bash
# Check all runner status

for runner in pool harvest_wallet getlog_abi find_logs find_wallet; do
    if [ -f "src/runners/${runner}_runner.py" ]; then
        lines=$(wc -l < "src/runners/${runner}_runner.py")
        echo "${runner}: ${lines} lines"
    fi
done
```

