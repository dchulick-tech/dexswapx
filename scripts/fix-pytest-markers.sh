#!/bin/bash

# Fix pytest markers configuration

echo "Fixing pytest markers configuration..."

# Check if pytest.ini exists
if [ -f "pytest.ini" ]; then
    echo "Found pytest.ini, updating markers..."
    
    # Check if markers section already exists
    if grep -q "markers" pytest.ini; then
        echo "Markers section exists, adding performance marker..."
        # Add performance marker if not present
        if ! grep -q "performance:" pytest.ini; then
            sed -i '/markers/a\    performance: marks tests as performance tests' pytest.ini
        fi
    else
        echo "Adding markers section..."
        echo "" >> pytest.ini
        echo "markers =" >> pytest.ini
        echo "    integration: marks tests as integration tests" >> pytest.ini
        echo "    performance: marks tests as performance tests" >> pytest.ini
        echo "    slow: marks tests as slow running" >> pytest.ini
    fi
    
else
    echo "Creating pytest.ini with markers..."
    cat > pytest.ini << 'EOF'
[tool:pytest]
testpaths = tests
python_files = test_*.py
python_classes = Test*
python_functions = test_*
addopts = --strict-markers
markers =
    integration: marks tests as integration tests
    performance: marks tests as performance tests
    slow: marks tests as slow running
    unit: marks tests as unit tests
EOF
fi

echo "✅ Pytest configuration updated"
echo ""
echo "Now run: bash scripts/run-tests.sh integration"
