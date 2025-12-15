.PHONY: help install install-dev test lint format clean docker-build docker-up docker-down db-init

# Default target
.DEFAULT_GOAL := help

# Colors for output
BLUE := \033[0;34m
GREEN := \033[0;32m
YELLOW := \033[0;33m
RED := \033[0;31m
NC := \033[0m # No Color

help: ## Show this help message
	@echo "$(BLUE)DexSwapX Development Commands$(NC)"
	@echo ""
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "$(GREEN)%-20s$(NC) %s\n", $$1, $$2}'

install: ## Install production dependencies
	@echo "$(BLUE)Installing production dependencies...$(NC)"
	pip install -r requirements.txt

install-dev: ## Install development dependencies
	@echo "$(BLUE)Installing development dependencies...$(NC)"
	pip install -r requirements.txt
	pip install -r requirements-dev.txt
	pre-commit install

test: ## Run all tests
	@echo "$(BLUE)Running tests...$(NC)"
	pytest tests/ -v

test-unit: ## Run unit tests only
	@echo "$(BLUE)Running unit tests...$(NC)"
	pytest tests/unit/ -v

test-integration: ## Run integration tests only
	@echo "$(BLUE)Running integration tests...$(NC)"
	pytest tests/integration/ -v

test-coverage: ## Run tests with coverage report
	@echo "$(BLUE)Running tests with coverage...$(NC)"
	pytest tests/ --cov=src/dexswapx --cov-report=html --cov-report=term
	@echo "$(GREEN)Coverage report generated in htmlcov/index.html$(NC)"

lint: ## Run all linters
	@echo "$(BLUE)Running linters...$(NC)"
	@echo "$(YELLOW)Checking code formatting...$(NC)"
	black --check src/ tests/
	@echo "$(YELLOW)Checking import sorting...$(NC)"
	isort --check-only src/ tests/
	@echo "$(YELLOW)Running flake8...$(NC)"
	flake8 src/ tests/ --max-line-length=100
	@echo "$(YELLOW)Running mypy...$(NC)"
	mypy src/ --ignore-missing-imports
	@echo "$(GREEN)All linters passed!$(NC)"

format: ## Format code with black and isort
	@echo "$(BLUE)Formatting code...$(NC)"
	black src/ tests/
	isort src/ tests/
	@echo "$(GREEN)Code formatted!$(NC)"

security: ## Run security checks
	@echo "$(BLUE)Running security checks...$(NC)"
	bandit -r src/
	safety check

clean: ## Clean up generated files
	@echo "$(BLUE)Cleaning up...$(NC)"
	find . -type f -name '*.pyc' -delete
	find . -type d -name '__pycache__' -delete
	find . -type d -name '*.egg-info' -exec rm -rf {} + 2>/dev/null || true
	rm -rf build/ dist/ .pytest_cache/ .coverage htmlcov/ .mypy_cache/
	@echo "$(GREEN)Cleanup complete!$(NC)"

docker-build: ## Build Docker image
	@echo "$(BLUE)Building Docker image...$(NC)"
	docker build -t dexswapx:latest .
	@echo "$(GREEN)Docker image built!$(NC)"

docker-up: ## Start all services with Docker Compose
	@echo "$(BLUE)Starting services...$(NC)"
	docker-compose up -d
	@echo "$(GREEN)Services started!$(NC)"

docker-down: ## Stop all services
	@echo "$(BLUE)Stopping services...$(NC)"
	docker-compose down
	@echo "$(GREEN)Services stopped!$(NC)"

docker-logs: ## Show Docker Compose logs
	docker-compose logs -f

docker-restart: ## Restart all services
	@echo "$(BLUE)Restarting services...$(NC)"
	docker-compose restart
	@echo "$(GREEN)Services restarted!$(NC)"

db-init: ## Initialize database with schemas
	@echo "$(BLUE)Initializing database...$(NC)"
	mysql -h $${DB_HOST:-localhost} -u $${DB_USER:-root} -p$${DB_PASSWORD} < sql/DexSwapx/DexSwapx.sql
	@echo "$(GREEN)Database initialized!$(NC)"

db-reset: ## Reset database (WARNING: Deletes all data!)
	@echo "$(RED)WARNING: This will delete all data!$(NC)"
	@read -p "Are you sure? [y/N] " -n 1 -r; \
	echo; \
	if [[ $$REPLY =~ ^[Yy]$$ ]]; then \
		mysql -h $${DB_HOST:-localhost} -u $${DB_USER:-root} -p$${DB_PASSWORD} -e "DROP DATABASE IF EXISTS DexSwapx; CREATE DATABASE DexSwapx;"; \
		$(MAKE) db-init; \
	fi

run-pool: ## Run pool runner
	@echo "$(BLUE)Starting pool runner...$(NC)"
	python -m src.runners.pool_runner --log-level INFO

run-wallet: ## Run find wallet runner
	@echo "$(BLUE)Starting find wallet runner...$(NC)"
	python -m src.runners.find_wallet_runner --log-level INFO

run-harvest: ## Run harvest wallet runner
	@echo "$(BLUE)Starting harvest wallet runner...$(NC)"
	python -m src.runners.harvest_wallet_runner --log-level INFO

check: lint test ## Run all checks (lint + test)

pre-commit: format lint test ## Run pre-commit checks

docs: ## Generate documentation
	@echo "$(BLUE)Generating documentation...$(NC)"
	cd docs && make html
	@echo "$(GREEN)Documentation generated in docs/_build/html/$(NC)"

requirements: ## Update requirements.txt from pip freeze
	@echo "$(BLUE)Updating requirements...$(NC)"
	pip freeze > requirements.txt
	@echo "$(GREEN)requirements.txt updated!$(NC)"

version: ## Show version information
	@echo "$(BLUE)Python version:$(NC)"
	@python --version
	@echo "$(BLUE)Pip version:$(NC)"
	@pip --version
	@echo "$(BLUE)MySQL version:$(NC)"
	@mysql --version 2>/dev/null || echo "MySQL not found"

env-check: ## Check if environment is properly configured
	@echo "$(BLUE)Checking environment...$(NC)"
	@python -c "import sys; print('Python:', sys.version)"
	@python -c "import mysql.connector; print('MySQL connector: OK')" 2>/dev/null && echo "$(GREEN)✓ MySQL connector$(NC)" || echo "$(RED)✗ MySQL connector$(NC)"
	@python -c "import aiohttp; print('aiohttp: OK')" 2>/dev/null && echo "$(GREEN)✓ aiohttp$(NC)" || echo "$(RED)✗ aiohttp$(NC)"
	@python -c "import pytest; print('pytest: OK')" 2>/dev/null && echo "$(GREEN)✓ pytest$(NC)" || echo "$(RED)✗ pytest$(NC)"
	@test -f .env && echo "$(GREEN)✓ .env file exists$(NC)" || echo "$(YELLOW)⚠ .env file missing (copy from .env.example)$(NC)"

all: clean install-dev format lint test ## Run complete setup and check

.PHONY: help install install-dev test test-unit test-integration test-coverage
.PHONY: lint format security clean docker-build docker-up docker-down docker-logs docker-restart
.PHONY: db-init db-reset run-pool run-wallet run-harvest check pre-commit docs requirements version env-check all
