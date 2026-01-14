#!/bin/bash
# Complete Quality System Installation

cd ~/Wing/Sonic/Dex

echo "Creating all quality tools..."

# 1. Functional baseline test
cat > scripts/test_functional.sh << 'FUNC_TEST'
#!/bin/bash
RUNNER="${1:-pool_runner}"
cd ~/Wing/Sonic/Dex
export PYTHONPATH="$(pwd)/src"
timeout 60 python3 "src/runners/${RUNNER}.py" --once --limit 1 --log-level INFO 2>&1 | tee "logs/functional_tests/${RUNNER}_$(date +%Y%m%d_%H%M%S).log"
if [ $? -eq 0 ]; then
    echo "✅ Functional test PASSED"
    exit 0
else
    echo "❌ Functional test FAILED"
    exit 1
fi
FUNC_TEST
chmod +x scripts/test_functional.sh

# 2. Quality checker
cat > scripts/check_quality.sh << 'QUALITY_CHECK'
#!/bin/bash
FILE="${1:-src/runners/pool_runner.py}"
score=$(pylint "$FILE" --score=yes 2>&1 | grep 'rated at' | awk '{print $7}' | cut -d'/' -f1 || echo "0")
echo "Quality score: $score/10"
if (( $(echo "$score >= 7.0" | bc -l 2>/dev/null || echo 0) )); then
    echo "✅ Meets minimum standard"
    exit 0
else
    echo "❌ Below minimum (7.0)"
    exit 1
fi
QUALITY_CHECK
chmod +x scripts/check_quality.sh

# 3. Pre-commit hook
cat > .git/hooks/pre-commit << 'PRECOMMIT'
#!/bin/bash
echo "Pre-commit: Formatting and testing..."
export PYTHONPATH="$(pwd)/src"

# Format changed Python files
for file in $(git diff --cached --name-only | grep '\.py$'); do
    if [ -f "$file" ]; then
        black "$file" --line-length 100 --quiet 2>/dev/null || true
        isort "$file" --profile black --quiet 2>/dev/null || true
        git add "$file"
    fi
done

# Test changed runners
for file in $(git diff --cached --name-only | grep 'src/runners/.*\.py$'); do
    runner=$(basename "$file" .py)
    if [ -f "scripts/test_functional.sh" ]; then
        if ! bash scripts/test_functional.sh "$runner" >/dev/null 2>&1; then
            echo "❌ Functional test failed for $runner"
            exit 1
        fi
    fi
done

echo "✅ Pre-commit checks passed"
exit 0
PRECOMMIT
chmod +x .git/hooks/pre-commit

# 4. Makefile
cat > Makefile << 'MAKEFILE'
.PHONY: test quality format functional help

help:
	@echo "Commands:"
	@echo "  make quality    - Check code quality"
	@echo "  make format     - Auto-format code"
	@echo "  make functional - Test pool runner"
	@echo "  make test       - Run all tests"

quality:
	@bash scripts/check_quality.sh src/runners/pool_runner.py

format:
	@black src/ --line-length 100
	@isort src/ --profile black

functional:
	@bash scripts/test_functional.sh pool_runner

test: functional quality
MAKEFILE

# 5. pyproject.toml
cat > pyproject.toml << 'PYPROJECT'
[tool.black]
line-length = 100
target-version = ['py311']

[tool.isort]
profile = "black"
line_length = 100

[tool.pylint.main]
fail-under = 7.0
max-line-length = 100
PYPROJECT

echo ""
echo "========================================================================"
echo "✅ INSTALLATION COMPLETE"
echo "========================================================================"
echo ""
echo "Tools created:"
echo "  ✅ scripts/test_functional.sh - Functional testing"
echo "  ✅ scripts/check_quality.sh - Quality checking"
echo "  ✅ .git/hooks/pre-commit - Git hook"
echo "  ✅ Makefile - Common commands"
echo "  ✅ pyproject.toml - Tool configuration"
echo ""
echo "Test installation:"
echo "  make quality"
echo "  make functional"
echo ""
echo "========================================================================"
