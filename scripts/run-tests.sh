#!/bin/bash

# DexSwaps API Test Runner
# Runs comprehensive test suite with proper reporting

set -e  # Exit on any error

echo "🚀 DexSwaps API Test Suite Runner"
echo "=================================="

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Test configuration
export PYTHONPATH=src
TEST_DIR="tests"
COVERAGE_MIN=80
PYTEST_ARGS="-v --tb=short --strict-markers"

# Function to run tests with timing
run_test_suite() {
    local name="$1"
    local path="$2"
    local extra_args="$3"
    
    echo -e "\n${BLUE}📋 Running $name${NC}"
    echo "----------------------------------------"
    
    start_time=$(date +%s)
    
    if poetry run pytest $PYTEST_ARGS $extra_args "$path"; then
        end_time=$(date +%s)
        duration=$((end_time - start_time))
        echo -e "${GREEN}✅ $name completed in ${duration}s${NC}"
        return 0
    else
        end_time=$(date +%s) 
        duration=$((end_time - start_time))
        echo -e "${RED}❌ $name failed after ${duration}s${NC}"
        return 1
    fi
}

# Function to check test coverage
check_coverage() {
    echo -e "\n${BLUE}📊 Checking Test Coverage${NC}"
    echo "----------------------------------------"
    
    if command -v pytest-cov >/dev/null 2>&1; then
        if poetry run pytest --cov=src/dexswapx --cov-report=term-missing --cov-fail-under=$COVERAGE_MIN tests/unit/ -q; then
            echo -e "${GREEN}✅ Coverage check passed (≥${COVERAGE_MIN}%)${NC}"
        else
            echo -e "${YELLOW}⚠️  Coverage below ${COVERAGE_MIN}% - consider adding more tests${NC}"
        fi
    else
        echo -e "${YELLOW}⚠️  pytest-cov not installed, skipping coverage check${NC}"
    fi
}

# Function to run linting
run_linting() {
    echo -e "\n${BLUE}🔍 Code Quality Checks${NC}"
    echo "----------------------------------------"
    
    # Check if tools exist and run them
    if command -v flake8 >/dev/null 2>&1; then
        echo "Running flake8..."
        if poetry run flake8 src/ --max-line-length=120 --extend-ignore=E203,W503; then
            echo -e "${GREEN}✅ Flake8 passed${NC}"
        else
            echo -e "${YELLOW}⚠️  Flake8 found issues${NC}"
        fi
    fi
    
    if command -v black >/dev/null 2>&1; then
        echo "Checking Black formatting..."
        if poetry run black --check src/ tests/ --line-length=120; then
            echo -e "${GREEN}✅ Black formatting check passed${NC}"
        else
            echo -e "${YELLOW}⚠️  Black found formatting issues - run 'poetry run black src/ tests/' to fix${NC}"
        fi
    fi
}

# Main test execution
main() {
    echo "Setting up test environment..."
    
    # Ensure test fixture files exist
    if [ ! -d "tests/unit/dexswapx/api/adapters/fixtures" ]; then
        echo "Creating test fixtures..."
        ./deploy-fixtures.sh 2>/dev/null || echo -e "${YELLOW}⚠️  Fixture creation script not found - some tests may fail${NC}"
    fi
    
    # Initialize test results tracking
    declare -a failed_suites=()
    total_start=$(date +%s)
    
    echo -e "\n${BLUE}🧪 Starting Test Execution${NC}"
    echo "=========================================="
    
    # 1. Adapter Tests (Foundation)
    if ! run_test_suite "Adapter Tests" "tests/unit/dexswapx/api/adapters/" "--maxfail=5"; then
        failed_suites+=("Adapters")
    fi
    
    # 2. Facade Tests (Routing & Caching)  
    if [ -f "tests/unit/dexswapx/api/test_facade.py" ]; then
        if ! run_test_suite "Facade Tests" "tests/unit/dexswapx/api/test_facade.py" ""; then
            failed_suites+=("Facade")
        fi
    else
        echo -e "${YELLOW}⚠️  Facade tests not found - skipping${NC}"
    fi
    
    # 3. HTTP & Models Tests
    if [ -f "tests/unit/dexswapx/api/test_http_models.py" ]; then
        if ! run_test_suite "HTTP & Models Tests" "tests/unit/dexswapx/api/test_http_models.py" ""; then
            failed_suites+=("HTTP & Models")
        fi
    else
        echo -e "${YELLOW}⚠️  HTTP & Models tests not found - skipping${NC}"
    fi
    
    # 4. Integration Tests
    if [ -f "tests/integration/dexswapx/api/test_integration.py" ]; then
        if ! run_test_suite "Integration Tests" "tests/integration/dexswapx/api/test_integration.py" "--maxfail=3"; then
            failed_suites+=("Integration")
        fi
    else
        echo -e "${YELLOW}⚠️  Integration tests not found - skipping${NC}"
    fi
    
    # 5. Any other unit tests
    if [ -d "tests/unit" ]; then
        if ! run_test_suite "Remaining Unit Tests" "tests/unit/" "--ignore=tests/unit/dexswapx/api/adapters/ --ignore=tests/unit/dexswapx/api/test_facade.py --ignore=tests/unit/dexswapx/api/test_http_models.py"; then
            failed_suites+=("Unit Tests")
        fi
    fi
    
    total_end=$(date +%s)
    total_duration=$((total_end - total_start))
    
    # Summary Report
    echo -e "\n${BLUE}📈 Test Results Summary${NC}"
    echo "=========================================="
    echo "Total execution time: ${total_duration}s"
    
    if [ ${#failed_suites[@]} -eq 0 ]; then
        echo -e "${GREEN}🎉 All test suites passed!${NC}"
        
        # Run coverage and linting on success
        check_coverage
        run_linting
        
        echo -e "\n${GREEN}✨ Full test suite completed successfully!${NC}"
        exit 0
    else
        echo -e "${RED}💥 Failed test suites:${NC}"
        for suite in "${failed_suites[@]}"; do
            echo -e "${RED}  ❌ $suite${NC}"
        done
        
        echo -e "\n${YELLOW}🔧 Quick fixes to try:${NC}"
        echo "  • Run individual failing suite: poetry run pytest tests/unit/dexswapx/api/adapters/ -v"
        echo "  • Check test fixtures exist: ls tests/unit/dexswapx/api/adapters/fixtures/"
        echo "  • Verify imports: poetry run python -c 'import src.dexswapx.api'"
        echo "  • Update dependencies: poetry install"
        
        exit 1
    fi
}

# Cleanup function
cleanup() {
    echo -e "\n${YELLOW}🧹 Cleaning up test artifacts...${NC}"
    find . -name "*.pyc" -delete 2>/dev/null || true
    find . -name "__pycache__" -type d -exec rm -rf {} + 2>/dev/null || true
    find . -name ".pytest_cache" -type d -exec rm -rf {} + 2>/dev/null || true
}

# Set trap for cleanup
trap cleanup EXIT

# Handle command line arguments
case "${1:-all}" in
    "adapters")
        run_test_suite "Adapter Tests Only" "tests/unit/dexswapx/api/adapters/" ""
        ;;
    "facade") 
        run_test_suite "Facade Tests Only" "tests/unit/dexswapx/api/test_facade.py" ""
        ;;
    "integration")
        run_test_suite "Integration Tests Only" "tests/integration/" ""
        ;;
    "fast")
        # Quick smoke test
        PYTEST_ARGS="-x --tb=line"
        run_test_suite "Quick Smoke Test" "tests/unit/dexswapx/api/adapters/test_adapter_conformance.py" ""
        ;;
    "coverage")
        poetry run pytest --cov=src/dexswapx --cov-report=html --cov-report=term tests/unit/
        echo "Coverage report generated in htmlcov/"
        ;;
    "all"|"")
        main
        ;;
    *)
        echo "Usage: $0 [adapters|facade|integration|fast|coverage|all]"
        echo ""
        echo "  adapters    - Run adapter tests only"
        echo "  facade      - Run facade tests only" 
        echo "  integration - Run integration tests only"
        echo "  fast        - Quick smoke test"
        echo "  coverage    - Run with coverage report"
        echo "  all         - Run complete test suite (default)"
        exit 1
        ;;
esac
