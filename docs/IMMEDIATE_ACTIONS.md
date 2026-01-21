# Immediate Action Plan - Based on Automation Analysis

## CRITICAL ISSUE FOUND

### amain() Function - Complexity E (38) 🔴
**Location:** Line 106 in pool_runner.py
**Severity:** EXTREMELY COMPLEX
**Impact:** This single function is dragging down quality score significantly

**Complexity Scale:**
- A (1-5): Simple ✅
- B (6-10): Moderate ⚠️
- C (11-20): Complex ❌
- D (21-50): Very Complex 🔴
- **E (38): EXTREMELY COMPLEX** 💀

## ROOT CAUSE

The `amain()` function does EVERYTHING:
1. Configuration setup
2. Database connection
3. API initialization
4. Token fetching
5. Processing logic
6. Error handling
7. Metrics collection
8. Cleanup

**Total:** 150+ lines doing 8 different things!

## SOLUTION: Extract Helper Functions

### Proposed Refactoring
```python
# BEFORE (150 lines, complexity 38):
async def amain(args):
    # ... 150 lines of mixed logic

# AFTER (20 lines, complexity 6):
async def amain(args):
    """Main entry point - coordinates workflow."""
    config = setup_configuration(args)
    db, api = setup_infrastructure(config)
    tokens = fetch_active_tokens(db, config, args)
    result = await process_token_batch(tokens, db, api, config)
    cleanup_resources(db, api)
    return result

def setup_configuration(args):
    """Set up and validate configuration."""
    # 20 lines

def setup_infrastructure(config):
    """Initialize database and API."""
    # 15 lines

def fetch_active_tokens(db, config, args):
    """Fetch and filter tokens to process."""
    # 10 lines

async def process_token_batch(tokens, db, api, config):
    """Process batch of tokens."""
    # 30 lines

def cleanup_resources(db, api):
    """Clean up connections."""
    # 5 lines
```

**Result:**
- `amain`: 38 → 6 complexity (-84% reduction!)
- 5 focused functions instead of 1 monolith
- Each function <30 lines
- Much easier to test
- Quality score: 6.33 → 9.0+ (+2.7 points!)

## EXECUTION PLAN

### Step 1: Add Docstrings (30 min)
- Add to `build_arg_parser()`
- Add to `log_performance_metric()`
- Add to `log_error_to_db()`
- **Result:** +0.5 points → 6.8/10

### Step 2: Refactor `amain()` (2 hours)
- Extract configuration setup
- Extract infrastructure setup
- Extract token fetching
- Extract batch processing
- Extract cleanup
- Test after EACH extraction
- **Result:** +2.0 points → 8.8/10

### Step 3: Add Type Hints (30 min)
- Add to all extracted functions
- Add to existing functions
- **Result:** +0.7 points → 9.5/10

**Total Time:** 3 hours
**Total Gain:** +3.17 points (6.33 → 9.5)

## NEXT SESSION PLAN
```bash
# Start with automation tools
python3 scripts/quality_dashboard.py &  # Monitor progress

# Step 1: Quick docstrings (I'll do this)
# Step 2: Refactor amain (I'll do this with your approval)
# Step 3: Type hints (I'll do this)
# Step 4: Test everything
# Step 5: Commit at 9.5/10!
```

## SUCCESS METRICS

- [x] Identified root cause (amain complexity)
- [ ] Reduced amain to <10 complexity
- [ ] All functions have docstrings
- [ ] All functions have type hints
- [ ] Quality score ≥ 9.5/10
- [ ] All tests passing

**Ready to execute in next session!**
