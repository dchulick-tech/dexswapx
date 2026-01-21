"""
Performance Benchmarks
Run with: pytest tests/performance/ --benchmark-only
"""

import sys
from pathlib import Path
from unittest.mock import Mock

import pytest

sys.path.insert(0, str(Path(__file__).parent.parent.parent / "src"))

from runners.pool_runner import build_arg_parser


def test_arg_parser_performance(benchmark):
    """Benchmark argument parser creation."""
    result = benchmark(build_arg_parser)
    assert result is not None


# Add more benchmarks as needed
