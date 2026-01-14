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
