"""Functional tests for pool_runner"""

import subprocess
import sys

import pytest


def test_runner_executes():
    """Test that runner executes without errors"""
    result = subprocess.run(
        ["python3", "src/runners/pool_runner.py", "--once", "--limit", "1"],
        capture_output=True,
        text=True,
        timeout=60,
    )
    assert result.returncode == 0
    assert "Processed" in result.stdout


def test_runner_with_multiple_tokens():
    """Test processing multiple tokens"""
    result = subprocess.run(
        ["python3", "src/runners/pool_runner.py", "--once", "--limit", "3"],
        capture_output=True,
        text=True,
        timeout=60,
    )
    assert result.returncode == 0
    assert "success" in result.stdout.lower()
