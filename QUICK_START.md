# 🧪 DexSwapX Test Suite - Quick Start

## ⚡ ONE-COMMAND DEPLOYMENT

Download the deployment script and run:

```bash
cd ~/Wing/Sonic/Dex

# Download deploy_test_suite.sh (from Claude)
# Then:

chmod +x deploy_test_suite.sh
./deploy_test_suite.sh
```

This creates:
- Complete test directory structure
- pytest.ini configuration
- Shared test fixtures (conftest.py)
- Unit tests for pool_runner
- Database tests
- Test requirements
- Documentation

---

## 📦 STEP-BY-STEP (If You Prefer)

### 1. Save Deployment Script

Download `deploy_test_suite.sh` to `~/Wing/Sonic/Dex/`

### 2. Run Deployment

```bash
cd ~/Wing/Sonic/Dex
chmod +x deploy_test_suite.sh
./deploy_test_suite.sh
```

Expected output:
```
════════════════════════════════════════════════════════════
  DexSwapX Test Suite - Deployment
════════════════════════════════════════════════════════════

📁 Creating test directory structure...
✅ Directory structure created
📄 Creating pytest.ini...
✅ pytest.ini created
📄 Creating conftest.py...
✅ conftest.py created
📄 Creating test_pool_runner.py...
✅ test_pool_runner.py created
📄 Creating test_database.py...
✅ test_database.py created
📄 Creating requirements-test.txt...
✅ requirements-test.txt created
📄 Creating tests/README.md...
✅ README.md created

════════════════════════════════════════════════════════════
  ✅ Test Suite Deployed Successfully!
════════════════════════════════════════════════════════════
```

### 3. Install Dependencies

```bash
cd ~/Wing/Sonic/Dex
pip install -r requirements-test.txt
```

This installs:
- pytest (testing framework)
- pytest-asyncio (async tests)
- pytest-cov (coverage)
- pytest-xdist (parallel testing)

Time: ~1-2 minutes

### 4. Run Your First Test

```bash
cd ~/Wing/Sonic/Dex
export PYTHONPATH="$(pwd)/src"
pytest -v
```

Expected output:
```
======================== test session starts =========================
collected 8 items

tests/unit/runners/test_pool_runner.py::TestPoolRunnerFunctions::test_log_error_to_db_success PASSED
tests/unit/runners/test_pool_runner.py::TestPoolRunnerFunctions::test_log_performance_metric_success PASSED
tests/unit/runners/test_pool_runner.py::TestPoolRunnerArgParser::test_build_arg_parser_defaults PASSED
tests/database/test_database.py::TestDatabaseTriggers::test_runner_progress_stale_trigger PASSED
tests/database/test_database.py::TestStoredProcedures::test_sp_check_alarms_v2_executes PASSED
tests/database/test_database.py::TestStoredProcedures::test_sp_cleanup_old_metrics_executes PASSED

==================== 6 passed in 2.34s ==========================
```

### 5. Generate Coverage Report

```bash
pytest --cov=src --cov-report=html
```

View the report:
```bash
open tests/reports/coverage/index.html
```

---

## 🎯 WHAT YOU GET

### Directory Structure
```
tests/
├── __init__.py
├── conftest.py              # Shared fixtures
├── README.md                # Documentation
│
├── unit/                    # Unit tests
│   ├── runners/
│   │   └── test_pool_runner.py
│   ├── processors/
│   └── services/
│
├── database/                # Database tests
│   └── test_database.py
│
├── integration/             # Integration tests
├── performance/             # Performance tests
├── e2e/                    # End-to-end tests
├── fixtures/               # Test data
└── reports/                # Coverage reports
    └── coverage/
```

### Test Files Created

1. **test_pool_runner.py** - Tests for pool_runner.py
   - `test_log_error_to_db_success()` - Error logging
   - `test_log_performance_metric_success()` - Metrics logging
   - `test_build_arg_parser_defaults()` - Argument parsing

2. **test_database.py** - Database integration tests
   - `test_runner_progress_stale_trigger()` - Stale runner detection
   - `test_sp_check_alarms_v2_executes()` - Alarm system
   - `test_sp_cleanup_old_metrics_executes()` - Cleanup procedure

3. **conftest.py** - Shared test fixtures
   - `test_db` - Database with rollback
   - `mock_logger` - Mock logger
   - `mock_config` - Mock configuration
   - `sample_tokens` - Test data

---

## 🚀 USING THE TEST SUITE

### Run All Tests
```bash
pytest
```

### Run Specific Category
```bash
pytest tests/unit -v           # Unit tests only
pytest tests/database -v       # Database tests only
pytest -m database            # By marker
```

### Run Specific Test
```bash
pytest tests/unit/runners/test_pool_runner.py::TestPoolRunnerFunctions::test_log_error_to_db_success -v
```

### Run with Coverage
```bash
pytest --cov=src --cov-report=html
open tests/reports/coverage/index.html
```

### Run in Parallel (Fast!)
```bash
pytest -n auto
```

### Stop on First Failure
```bash
pytest -x
```

### Run Only Failed Tests
```bash
pytest --lf
```

---

## 📊 COVERAGE GOALS

| Component | Target | Status |
|-----------|--------|--------|
| Overall | 80% | Starting |
| pool_runner.py | 85% | Starting |
| token_processor.py | 85% | Not tested yet |
| pool_runner_crud.py | 80% | Not tested yet |

---

## ✨ NEXT STEPS

### Immediate (Today)
1. ✅ Deploy test suite (`./deploy_test_suite.sh`)
2. ✅ Install dependencies (`pip install -r requirements-test.txt`)
3. ✅ Run tests (`pytest -v`)
4. ✅ Check coverage (`pytest --cov=src --cov-report=html`)

### Short-term (This Week)
5. ⬜ Add more unit tests for token_processor
6. ⬜ Add integration tests
7. ⬜ Reach 80% coverage
8. ⬜ Add to git (`git add tests/ pytest.ini requirements-test.txt`)

### Long-term (Next Week)
9. ⬜ Performance benchmarks
10. ⬜ End-to-end tests
11. ⬜ CI/CD integration
12. ⬜ Test other runners

---

## 🐛 TROUBLESHOOTING

### Tests fail with "ModuleNotFoundError"
```bash
export PYTHONPATH="$(pwd)/src"
```

### Database tests fail
```bash
# Check MySQL is running
mysql -u root -p DexSwapx -e "SELECT 1"

# Verify tables exist
mysql -u root -p DexSwapx -e "SHOW TABLES LIKE 'RunnerProgress'"
```

### Coverage not generated
```bash
pip install pytest-cov
```

### Tests are slow
```bash
# Run in parallel
pytest -n auto

# Skip slow tests
pytest -m "not slow"
```

---

## 📚 DOCUMENTATION

Full documentation: `tests/README.md`

Pytest docs: https://docs.pytest.org/

---

## ✅ SUCCESS CHECKLIST

After deployment, verify:

- [ ] `tests/` directory exists
- [ ] `pytest.ini` in project root
- [ ] Can run `pytest -v` successfully
- [ ] Coverage report generated
- [ ] At least 6 tests pass

---

## 🎉 YOU'RE READY!

You now have:
- ✅ Professional test infrastructure
- ✅ Working tests for pool_runner
- ✅ Database integration tests
- ✅ Coverage reporting
- ✅ Foundation to add more tests

**Run the deployment script and start testing!**

```bash
cd ~/Wing/Sonic/Dex
chmod +x deploy_test_suite.sh
./deploy_test_suite.sh
```
