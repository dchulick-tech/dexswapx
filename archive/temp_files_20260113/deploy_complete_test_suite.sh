#!/bin/bash
# ============================================================================
# Deploy Complete Test Suite - All 4 Phases
# Target: 80%+ coverage
# ============================================================================

set -e

PROJECT_ROOT="$HOME/Wing/Sonic/Dex"

echo "════════════════════════════════════════════════════════════"
echo "  DexSwapX Complete Test Suite Deployment"
echo "  Target: 80%+ Coverage"
echo "════════════════════════════════════════════════════════════"
echo ""

cd "$PROJECT_ROOT"

# ============================================================================
# PHASE 1: Extended Pool Runner Tests (15-20% coverage)
# ============================================================================

echo "📦 PHASE 1: Deploying extended pool_runner tests..."

cp test_pool_runner_phase1.py tests/unit/runners/test_pool_runner_extended.py

echo "  ✅ Phase 1 deployed: tests/unit/runners/test_pool_runner_extended.py"
echo "     - Main execution tests"
echo "     - Helper function tests"  
echo "     - Error handling tests"
echo "     - Dry-run mode tests"
echo ""

# ============================================================================
# PHASE 2: Token Processor Tests (30-35% coverage)
# ============================================================================

echo "📦 PHASE 2: Deploying token_processor tests..."

cp test_token_processor_phase2.py tests/unit/processors/test_token_processor_comprehensive.py

echo "  ✅ Phase 2 deployed: tests/unit/processors/test_token_processor_comprehensive.py"
echo "     - Batch processing tests"
echo "     - Single token tests"
echo "     - Concurrency tests"
echo "     - Error recovery tests"
echo ""

# ============================================================================
# PHASE 3: Integration Tests (50-60% coverage)
# ============================================================================

echo "📦 PHASE 3: Deploying integration tests..."

cp test_integration_phase3.py tests/integration/test_workflows.py

echo "  ✅ Phase 3 deployed: tests/integration/test_workflows.py"
echo "     - Token to pool workflow"
echo "     - Service integration"
echo "     - API to database integration"
echo "     - Error propagation"
echo "     - Concurrent operations"
echo "     - Data consistency"
echo ""

# ============================================================================
# PHASE 4: Service & API Tests (80%+ coverage)
# ============================================================================

echo "📦 PHASE 4: Deploying service and API tests..."

cp test_services_phase4.py tests/unit/services/test_services_comprehensive.py

echo "  ✅ Phase 4 deployed: tests/unit/services/test_services_comprehensive.py"
echo "     - TokenService tests"
echo "     - PoolService tests"
echo "     - PoolRunnerCrud tests"
echo "     - Database manager tests"
echo "     - Config manager tests"
echo "     - API wrapper tests"
echo "     - Metrics collection tests"
echo "     - Performance benchmarks"
echo ""

# ============================================================================
# Summary
# ============================================================================

echo "════════════════════════════════════════════════════════════"
echo "  ✅ All 4 Phases Deployed Successfully!"
echo "════════════════════════════════════════════════════════════"
echo ""
echo "Test Files Created:"
echo "  1. tests/unit/runners/test_pool_runner_extended.py (Phase 1)"
echo "  2. tests/unit/processors/test_token_processor_comprehensive.py (Phase 2)"
echo "  3. tests/integration/test_workflows.py (Phase 3)"
echo "  4. tests/unit/services/test_services_comprehensive.py (Phase 4)"
echo ""
echo "════════════════════════════════════════════════════════════"
echo "  Running Complete Test Suite"
echo "════════════════════════════════════════════════════════════"
echo ""

# Set Python path
export PYTHONPATH="$(pwd)/src"

# Run all tests with coverage
pytest -v --cov=src --cov-report=term-missing --cov-report=html

echo ""
echo "════════════════════════════════════════════════════════════"
echo "  Coverage Report Generated"
echo "════════════════════════════════════════════════════════════"
echo ""
echo "View detailed coverage report:"
echo "  open tests/reports/coverage/index.html"
echo ""
echo "Run specific phases:"
echo "  Phase 1: pytest tests/unit/runners/test_pool_runner_extended.py -v"
echo "  Phase 2: pytest tests/unit/processors/test_token_processor_comprehensive.py -v"
echo "  Phase 3: pytest tests/integration/test_workflows.py -v"
echo "  Phase 4: pytest tests/unit/services/test_services_comprehensive.py -v"
echo ""
echo "Run by category:"
echo "  Unit tests: pytest tests/unit -v"
echo "  Integration: pytest tests/integration -v"
echo "  Performance: pytest -m performance -v"
echo "  Database: pytest -m database -v"
echo ""
echo "════════════════════════════════════════════════════════════"
