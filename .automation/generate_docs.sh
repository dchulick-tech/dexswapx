#!/bin/bash
# Automatically generates and updates documentation

echo "📚 DOCUMENTATION GENERATOR"
echo "========================="
echo ""

# Generate coverage report
echo "1. Generating coverage report..."
export PYTHONPATH="$(pwd)/src"
pytest tests/unit/ --cov=runners.pool_runner --cov-report=html -q
echo "   ✅ Coverage report generated: htmlcov/index.html"

# Generate API docs with Sphinx (if configured)
echo ""
echo "2. Generating API documentation..."
if [ -d "docs" ] && [ -f "docs/Makefile" ]; then
    cd docs
    make clean >/dev/null 2>&1
    make html >/dev/null 2>&1
    cd ..
    echo "   ✅ API docs generated: docs/_build/html/index.html"
else
    echo "   ⚠️  Sphinx not fully configured"
fi

echo ""
echo "📖 Documentation ready:"
echo "   - Coverage: htmlcov/index.html"
if [ -d "docs/_build/html" ]; then
    echo "   - API docs: docs/_build/html/index.html"
fi
