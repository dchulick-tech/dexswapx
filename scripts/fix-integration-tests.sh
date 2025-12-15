#!/bin/bash

# Fix integration test files by adding missing pytest import

echo "Fixing integration test files..."

# Find all integration test files that need fixing
integration_files=(
    "tests/integration/runners/test_getlog_abi_runner_dual_and_abi.py"
    "tests/integration/runners/test_getlog_abi_runner_signals_and_isolation.py"
    "tests/integration/runners/test_pool_runner_integration.py"
    "tests/integration/runners/test_pool_runner_preflight.py"
    "tests/integration/runners/test_pool_runner_signals_and_isolation.py"
    "tests/integration/runners/test_runner_preflight.py"
    "tests/integration/test_api_integration.py"
    "tests/integration/test_api_performance.py"
    "tests/integration/test_db_integration_placeholder.py"
    "tests/integration/test_db_performance_placeholder.py"
)

for file in "${integration_files[@]}"; do
    if [ -f "$file" ]; then
        echo "Fixing $file..."
        
        # Check if file starts with pytestmark without import
        if head -n1 "$file" | grep -q "pytestmark = pytest.mark.integration"; then
            # Create temp file with import added
            {
                echo "import pytest"
                cat "$file"
            } > "$file.tmp"
            
            # Replace original file
            mv "$file.tmp" "$file"
            echo "  ✅ Added pytest import to $file"
        else
            echo "  ⏭️  $file doesn't need fixing"
        fi
    else
        echo "  ❌ $file not found"
    fi
done

echo ""
echo "✨ Integration test fixes complete!"
echo ""
echo "Now run: bash scripts/run-tests.sh integration"
