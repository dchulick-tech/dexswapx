#!/bin/bash
# Comprehensive quality check

echo "================================"
echo "CODE QUALITY CHECKS"
echo "================================"
echo ""

# Formatting
echo "1. Black Formatting"
black --check src/
echo ""

# Import sorting
echo "2. Import Sorting"
isort --check src/
echo ""

# Linting
echo "3. Pylint"
pylint src/runners/pool_runner.py --score=yes
echo ""

# Type checking
echo "4. Type Checking"
mypy src/runners/pool_runner.py --ignore-missing-imports
echo ""

# Complexity
echo "5. Complexity"
radon cc src/runners/pool_runner.py -a
echo ""

# Dead code
echo "6. Dead Code Detection"
vulture src/ --min-confidence 80
echo ""

# Docstring style
echo "7. Docstring Style"
pydocstyle src/runners/pool_runner.py
echo ""

echo "✅ Quality checks complete!"
