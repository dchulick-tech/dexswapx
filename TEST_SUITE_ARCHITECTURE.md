# DexSwapX Pool Runner - Comprehensive Test Suite
## Architecture & Implementation Guide

---

## 1. TEST SUITE OVERVIEW

### Test Pyramid Structure
```
                    E2E Tests (5%)
                 ┌─────────────────┐
                 │ Full Runs       │
                 │ Cron Simulation │
                 └─────────────────┘
              
            Integration Tests (25%)
         ┌──────────────────────────┐
         │ API + DB + Services      │
         │ Multi-component flows    │
         └──────────────────────────┘
    
        Unit Tests (70%)
   ┌─────────────────────────────────┐
   │ Functions, Classes, Methods     │
   │ Isolated component testing      │
   └─────────────────────────────────┘
```

### Test Categories
1. **Unit Tests** - Test individual functions/methods
2. **Integration Tests** - Test component interactions
3. **Database Tests** - Test CRUD operations, triggers, procedures
4. **API Tests** - Test external API calls with mocks
5. **Performance Tests** - Benchmark execution times
6. **Stress Tests** - High load scenarios
7. **End-to-End Tests** - Full runner execution

---

## 2. DIRECTORY STRUCTURE

```
tests/
├── __init__.py
├── conftest.py                    # Pytest fixtures and config
├── fixtures/                      # Test data
│   ├── tokens.json               # Sample token data
│   ├── pools.json                # Sample pool data
│   ├── api_responses.json        # Mock API responses
│   └── database_seeds.sql        # Test database seeds
├── unit/                         # Unit tests (70%)
│   ├── test_pool_runner.py
│   ├── test_token_processor.py
│   ├── test_token_service.py
│   ├── test_pool_service.py
│   ├── test_api_wrapper.py
│   └── test_pool_runner_crud.py
├── integration/                  # Integration tests (25%)
│   ├── test_token_to_pool_flow.py
│   ├── test_api_to_database.py
│   ├── test_parallel_processing.py
│   └── test_error_handling.py
├── database/                     # Database tests
│   ├── test_triggers.py
│   ├── test_stored_procedures.py
│   ├── test_runner_progress.py
│   └── test_performance_metrics.py
├── performance/                  # Performance tests
│   ├── test_throughput.py
│   ├── test_concurrency.py
│   └── test_memory_usage.py
├── e2e/                         # End-to-end tests (5%)
│   ├── test_full_run.py
│   ├── test_cron_execution.py
│   └── test_failure_recovery.py
└── utils/                       # Test utilities
    ├── mock_api.py              # API mocking utilities
    ├── db_helpers.py            # Database test helpers
    └── assertions.py            # Custom assertions

```

---

## 3. TEST IMPLEMENTATION EXAMPLES

### 3.1 Unit Test Example

```python
# tests/unit/test_token_processor.py
import pytest
from unittest.mock import Mock, AsyncMock, patch
from dexswapx.processors.token_processor import TokenProcessor

class TestTokenProcessor:
    """Unit tests for TokenProcessor"""
    
    @pytest.fixture
    def mock_api(self):
        """Mock API wrapper"""
        api = Mock()
        api.get_token_info = AsyncMock(return_value={
            'symbol': 'USDC',
            'decimals': 6,
            'total_supply': 1000000
        })
        return api
    
    @pytest.fixture
    def processor(self, mock_api):
        """Create TokenProcessor with mocked dependencies"""
        config = Mock()
        config.get = Mock(return_value='10')
        logger = Mock()
        return TokenProcessor(
            api_manager=mock_api,
            config=config,
            logger=logger
        )
    
    @pytest.mark.asyncio
    async def test_process_single_token_success(self, processor, mock_api):
        """Test successful single token processing"""
        token = {'TkKey': 1, 'TkAddress': '0x123', 'TkSymbol': 'TEST'}
        
        result = await processor.process_single_token(token)
        
        assert result['success'] == True
        assert result['token_key'] == 1
        mock_api.get_token_info.assert_called_once()
    
    @pytest.mark.asyncio
    async def test_process_single_token_api_failure(self, processor, mock_api):
        """Test token processing with API failure"""
        mock_api.get_token_info.side_effect = Exception("API Error")
        token = {'TkKey': 1, 'TkAddress': '0x123'}
        
        result = await processor.process_single_token(token)
        
        assert result['success'] == False
        assert 'error' in result
    
    @pytest.mark.asyncio
    async def test_batch_process_tokens_concurrency(self, processor):
        """Test batch processing respects concurrency limits"""
        tokens = [{'TkKey': i, 'TkAddress': f'0x{i}'} for i in range(20)]
        
        with patch.object(processor, 'process_single_token', 
                         new_callable=AsyncMock) as mock_process:
            mock_process.return_value = {'success': True}
            
            await processor.batch_process_tokens(
                tokens=tokens,
                token_repo=Mock(),
                pool_repo=Mock(),
                metrics=Mock(),
                cfg=Mock(),
                cycle_started_at=Mock(),
                run_id='test-123',
                db=Mock()
            )
            
            # Should process all tokens
            assert mock_process.call_count == 20
```

### 3.2 Integration Test Example

```python
# tests/integration/test_token_to_pool_flow.py
import pytest
from dexswapx.database.factory import get_database_manager
from dexswapx.services.token_service import TokenService
from dexswapx.services.pool_service import PoolService

class TestTokenToPoolFlow:
    """Integration tests for token → pool data flow"""
    
    @pytest.fixture(scope="function")
    def test_db(self):
        """Setup test database with rollback"""
        db = get_database_manager()
        # Start transaction
        db.execute_non_query("START TRANSACTION", None)
        yield db
        # Rollback after test
        db.execute_non_query("ROLLBACK", None)
    
    @pytest.fixture
    def token_service(self, test_db):
        config = Mock()
        logger = Mock()
        return TokenService(db=test_db, config=config, logger=logger)
    
    @pytest.fixture
    def pool_service(self, test_db):
        config = Mock()
        logger = Mock()
        return PoolService(db=test_db, config=config, logger=logger)
    
    def test_create_token_then_pool(self, token_service, pool_service, test_db):
        """Test creating token then associated pool"""
        # Create token
        token_data = {
            'TkSymbol': 'TEST',
            'TkAddress': '0xTEST123',
            'TkDecimals': 18,
            'TkChainId': 146
        }
        token_key = token_service.create_token(token_data)
        assert token_key > 0
        
        # Create pool with this token
        pool_data = {
            'PoName': 'TEST/USDC',
            'PoToken0': token_key,
            'PoToken1': 999,  # Existing USDC
            'PoPoolAddress': '0xPOOL123',
            'PoChainId': 146
        }
        pool_key = pool_service.create_pool(pool_data)
        assert pool_key > 0
        
        # Verify foreign key relationship
        result = test_db.execute_query(
            "SELECT PoToken0 FROM Pools WHERE PoKey = %s",
            (pool_key,)
        )
        assert result.rows[0]['PoToken0'] == token_key
```

### 3.3 Database Test Example

```python
# tests/database/test_triggers.py
import pytest
from datetime import datetime, timedelta

class TestDatabaseTriggers:
    """Test database triggers and stored procedures"""
    
    @pytest.fixture(scope="function")
    def test_db(self):
        db = get_database_manager()
        db.execute_non_query("START TRANSACTION", None)
        yield db
        db.execute_non_query("ROLLBACK", None)
    
    def test_runner_progress_stale_trigger(self, test_db):
        """Test that stale runners are auto-marked as failed"""
        # Insert old running record
        old_time = datetime.now() - timedelta(hours=5)
        test_db.execute_non_query(
            """INSERT INTO RunnerProgress 
               (RpRunnerName, RpRunId, RpStartedAt, RpStatus, RpTokensTotal)
               VALUES ('pool_runner', 'old-run', %s, 'running', 10)""",
            (old_time,)
        )
        
        # Insert new record (should trigger cleanup)
        test_db.execute_non_query(
            """INSERT INTO RunnerProgress 
               (RpRunnerName, RpRunId, RpStartedAt, RpStatus, RpTokensTotal)
               VALUES ('pool_runner', 'new-run', NOW(), 'running', 10)""",
            None
        )
        
        # Check old record was marked failed
        result = test_db.execute_query(
            "SELECT RpStatus FROM RunnerProgress WHERE RpRunId = 'old-run'",
            None
        )
        assert result.rows[0]['RpStatus'] == 'failed'
    
    def test_pool_metrics_capture_trigger(self, test_db):
        """Test pool metrics are captured on significant changes"""
        # Create test pool
        pool_key = self._create_test_pool(test_db)
        
        # Update pool with significant changes
        test_db.execute_non_query(
            """UPDATE Pools SET 
               PoLiquidityUsd = 100000.00,
               PoVolume24h = 50000.00
               WHERE PoKey = %s""",
            (pool_key,)
        )
        
        # Check metric was captured
        result = test_db.execute_query(
            "SELECT COUNT(*) as cnt FROM PoolPairMetrics WHERE PpmPoKey = %s",
            (pool_key,)
        )
        assert result.rows[0]['cnt'] > 0
    
    def test_sp_check_alarms_v2(self, test_db):
        """Test alarm checking stored procedure"""
        # Create scenario with high error rate
        self._create_error_scenario(test_db)
        
        # Run alarm check
        test_db.execute_non_query("CALL sp_check_alarms_v2()", None)
        
        # Check alarm was triggered
        result = test_db.execute_query(
            """SELECT COUNT(*) as cnt FROM AlarmHistory 
               WHERE AhMessage LIKE '%High error rate%'""",
            None
        )
        assert result.rows[0]['cnt'] > 0
```

### 3.4 Performance Test Example

```python
# tests/performance/test_throughput.py
import pytest
import time
from statistics import mean, stdev

class TestPoolRunnerPerformance:
    """Performance benchmarking tests"""
    
    @pytest.mark.performance
    def test_token_processing_throughput(self):
        """Measure tokens/second throughput"""
        token_counts = [10, 50, 100]
        results = []
        
        for count in token_counts:
            tokens = self._generate_test_tokens(count)
            
            start = time.time()
            # Run processor
            processor.batch_process_tokens(tokens)
            duration = time.time() - start
            
            throughput = count / duration
            results.append({
                'token_count': count,
                'duration': duration,
                'throughput': throughput
            })
        
        # Assert minimum throughput
        for result in results:
            assert result['throughput'] > 0.5  # At least 0.5 tokens/sec
        
        # Print benchmark results
        print("\nThroughput Benchmark:")
        for r in results:
            print(f"  {r['token_count']} tokens: {r['throughput']:.2f} tokens/sec")
    
    @pytest.mark.performance
    def test_concurrency_scaling(self):
        """Test performance improvement with concurrency"""
        concurrency_levels = [1, 5, 10, 20]
        tokens = self._generate_test_tokens(50)
        results = []
        
        for concurrency in concurrency_levels:
            config = Mock()
            config.get = Mock(return_value=str(concurrency))
            
            start = time.time()
            processor = TokenProcessor(config=config)
            processor.batch_process_tokens(tokens)
            duration = time.time() - start
            
            results.append({
                'concurrency': concurrency,
                'duration': duration,
                'speedup': results[0]['duration'] / duration if results else 1.0
            })
        
        # Assert scaling improves performance
        assert results[-1]['speedup'] > 1.5  # At least 1.5x speedup
        
        print("\nConcurrency Scaling:")
        for r in results:
            print(f"  Concurrency {r['concurrency']}: {r['duration']:.2f}s (speedup: {r['speedup']:.2f}x)")
```

### 3.5 End-to-End Test Example

```python
# tests/e2e/test_full_run.py
import pytest
import subprocess
import time

class TestEndToEnd:
    """End-to-end tests simulating real execution"""
    
    @pytest.mark.e2e
    def test_pool_runner_full_execution(self):
        """Test complete pool_runner execution"""
        # Run pool_runner via CLI
        result = subprocess.run(
            ['python3', 'src/runners/pool_runner.py', 
             '--once', '--limit', '10', '--log-level', 'INFO'],
            capture_output=True,
            text=True,
            timeout=60
        )
        
        # Check exit code
        assert result.returncode == 0, f"Runner failed: {result.stderr}"
        
        # Verify outputs in database
        db = get_database_manager()
        
        # Check RunnerProgress
        progress = db.execute_query(
            """SELECT * FROM RunnerProgress 
               WHERE RpRunnerName = 'pool_runner' 
               ORDER BY RpStartedAt DESC LIMIT 1""",
            None
        )
        assert progress.rows[0]['RpStatus'] == 'completed'
        assert progress.rows[0]['RpTokensProcessed'] == 10
        
        # Check PerformanceMetrics
        metrics = db.execute_query(
            """SELECT COUNT(*) as cnt FROM PerformanceMetrics 
               WHERE PmRunId = %s""",
            (progress.rows[0]['RpRunId'],)
        )
        assert metrics.rows[0]['cnt'] >= 2  # At least 2 metrics logged
    
    @pytest.mark.e2e
    def test_cron_simulation(self):
        """Simulate hourly cron execution"""
        # Run 3 times with 1-second delay
        for i in range(3):
            result = subprocess.run(
                ['./run_pool_runner.sh'],
                capture_output=True,
                text=True,
                timeout=60
            )
            assert result.returncode == 0
            time.sleep(1)
        
        # Verify 3 separate runs in database
        db = get_database_manager()
        runs = db.execute_query(
            """SELECT COUNT(*) as cnt FROM RunnerProgress 
               WHERE RpRunnerName = 'pool_runner' 
               AND RpStartedAt > DATE_SUB(NOW(), INTERVAL 5 MINUTE)""",
            None
        )
        assert runs.rows[0]['cnt'] >= 3
```

---

## 4. PYTEST CONFIGURATION

### conftest.py
```python
# tests/conftest.py
import pytest
import os
import sys

# Add src to path
sys.path.insert(0, os.path.join(os.path.dirname(__file__), '../src'))

@pytest.fixture(scope="session")
def test_config():
    """Test configuration"""
    return {
        'DB_NAME': 'DexSwapx_test',
        'ENVIRONMENT': 'test',
        'LOG_LEVEL': 'DEBUG'
    }

@pytest.fixture(scope="function")
def clean_database():
    """Reset test database before each test"""
    db = get_database_manager()
    # Truncate relevant tables
    tables = ['RunnerProgress', 'PerformanceMetrics', 'ErrorLog']
    for table in tables:
        db.execute_non_query(f"TRUNCATE TABLE {table}", None)
    yield db

def pytest_configure(config):
    """Configure custom markers"""
    config.addinivalue_line(
        "markers", "slow: marks tests as slow (deselect with '-m \"not slow\"')"
    )
    config.addinivalue_line(
        "markers", "performance: marks performance benchmark tests"
    )
    config.addinivalue_line(
        "markers", "e2e: marks end-to-end tests"
    )
```

### pytest.ini
```ini
[pytest]
testpaths = tests
python_files = test_*.py
python_classes = Test*
python_functions = test_*
addopts = 
    -v
    --strict-markers
    --tb=short
    --cov=src
    --cov-report=html
    --cov-report=term-missing
markers =
    slow: slow running tests
    performance: performance benchmark tests
    e2e: end-to-end integration tests
    unit: unit tests
    integration: integration tests
```

---

## 5. MOCK DATA & FIXTURES

### fixtures/tokens.json
```json
{
  "active_tokens": [
    {
      "TkKey": 1,
      "TkSymbol": "USDC",
      "TkAddress": "0x29219dd400f2Bf60E5a23d13Be72B486D4038894",
      "TkDecimals": 6,
      "TkIsActive": 1,
      "TkIsLcw": 1
    },
    {
      "TkKey": 2,
      "TkSymbol": "WETH",
      "TkAddress": "0x039e2fB66102314Ce7b64Ce5Ce3E5183bc94aD38",
      "TkDecimals": 18,
      "TkIsActive": 1,
      "TkIsLcw": 0
    }
  ]
}
```

---

## 6. CONTINUOUS INTEGRATION

### .github/workflows/test.yml
```yaml
name: Test Suite

on: [push, pull_request]

jobs:
  test:
    runs-on: ubuntu-latest
    
    services:
      mysql:
        image: mysql:8.0
        env:
          MYSQL_ROOT_PASSWORD: test_password
          MYSQL_DATABASE: DexSwapx_test
        ports:
          - 3306:3306
        options: >-
          --health-cmd="mysqladmin ping"
          --health-interval=10s
          --health-timeout=5s
          --health-retries=3
    
    steps:
      - uses: actions/checkout@v3
      
      - name: Set up Python
        uses: actions/setup-python@v4
        with:
          python-version: '3.11'
      
      - name: Install dependencies
        run: |
          pip install -r requirements.txt
          pip install pytest pytest-cov pytest-asyncio
      
      - name: Run unit tests
        run: pytest tests/unit -v
      
      - name: Run integration tests
        run: pytest tests/integration -v
      
      - name: Run database tests
        run: pytest tests/database -v
        env:
          DB_HOST: 127.0.0.1
          DB_PASSWORD: test_password
      
      - name: Generate coverage report
        run: pytest --cov=src --cov-report=xml
      
      - name: Upload coverage
        uses: codecov/codecov-action@v3
```

---

## 7. TEST EXECUTION COMMANDS

```bash
# Run all tests
pytest

# Run only unit tests
pytest tests/unit -v

# Run specific test file
pytest tests/unit/test_token_processor.py -v

# Run specific test function
pytest tests/unit/test_token_processor.py::TestTokenProcessor::test_process_single_token_success -v

# Run with coverage
pytest --cov=src --cov-report=html

# Run performance tests
pytest tests/performance -v -m performance

# Run excluding slow tests
pytest -m "not slow"

# Run with detailed output
pytest -vv -s

# Run in parallel (requires pytest-xdist)
pytest -n auto

# Run and stop on first failure
pytest -x

# Run last failed tests only
pytest --lf
```

---

## 8. COVERAGE GOALS

- **Overall Coverage**: >80%
- **Critical Paths**: >95%
  - pool_runner.py
  - token_processor.py
  - pool_runner_crud.py
  - token_service.py
  - pool_service.py

---

## 9. TEST DATA MANAGEMENT

### Database Seed Script
```sql
-- tests/fixtures/database_seeds.sql
USE DexSwapx_test;

-- Seed test tokens
INSERT INTO Tokens (TkSymbol, TkAddress, TkDecimals, TkChainId, TkIsActive, TkIsLcw)
VALUES 
('USDC', '0xTest1', 6, 146, 1, 1),
('WETH', '0xTest2', 18, 146, 1, 0),
('DAI', '0xTest3', 18, 146, 1, 1);

-- Seed test pools
INSERT INTO Pools (PoName, PoToken0, PoToken1, PoPoolAddress, PoChainId)
VALUES
('USDC/WETH', 1, 2, '0xPool1', 146),
('USDC/DAI', 1, 3, '0xPool2', 146);
```

---

## 10. IMPLEMENTATION PRIORITY

### Phase 1: Foundation (Week 1)
1. Setup test directory structure
2. Create pytest configuration
3. Write basic unit tests for core functions
4. Setup CI/CD pipeline

### Phase 2: Core Coverage (Week 2)
5. Complete unit tests for all modules
6. Add integration tests for main flows
7. Database tests for triggers/procedures
8. Achieve 60% coverage

### Phase 3: Advanced Testing (Week 3)
9. Performance benchmarks
10. Stress tests
11. E2E tests
12. Achieve 80% coverage

### Phase 4: Maintenance
13. Add tests for new features
14. Maintain >80% coverage
15. Regular performance regression testing

---

## 11. BEST PRACTICES

1. **Isolate Tests** - Each test should be independent
2. **Use Fixtures** - Reuse setup code
3. **Mock External Calls** - Don't hit real APIs
4. **Test Edge Cases** - Empty inputs, nulls, errors
5. **Descriptive Names** - test_should_do_x_when_y
6. **Fast Tests** - Unit tests <100ms
7. **Rollback Transactions** - Keep test DB clean
8. **Assertions First** - Write test before code (TDD)
9. **Coverage != Quality** - Test behavior, not just lines
10. **Document Complex Tests** - Add docstrings

---

## NEXT STEPS

1. Which modules need testing first?
2. Do you want test database setup?
3. Should I create initial test files?
4. Need help setting up pytest?
