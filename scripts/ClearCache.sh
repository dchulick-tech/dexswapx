# Clear Python bytecode cache
find . -type d -name "__pycache__" -exec rm -rf {} + 2>/dev/null
find . -type f -name "*.pyc" -delete
find . -type f -name "*.pyo" -delete

# Clear pip cache
pip cache purge

# If using pytest cache
rm -rf .pytest_cache/

# If using mypy cache
rm -rf .mypy_cache/
