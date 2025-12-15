#!/bin/bash
cd /home/acryptoguy/Wing/Sonic/DexSwapx

# Activate your virtual environment if needed
# source .venv/bin/activate

echo "🧹 Running isort (using pyproject.toml)..."
poetry run isort .

echo "🧼 Running black (using pyproject.toml)..."
poetry run black .

echo "🔍 Running flake8 (explicitly using pyproject.toml)..."
poetry run flake8 --config=pyproject.toml .

echo "📏 Running mypy (note: pyproject.toml not supported)..."
poetry run mypy --config-file .mypy.ini .

echo "✅ Code quality checks completed."
