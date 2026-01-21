#!/bin/bash
# Monitor performance trends

echo "Running performance benchmarks..."
pytest tests/performance/ --benchmark-only --benchmark-json=benchmark_results.json

echo ""
echo "Checking memory usage..."
python -m memory_profiler src/runners/pool_runner.py

echo "✅ Performance monitoring complete!"
