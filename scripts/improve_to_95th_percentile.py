#!/usr/bin/env python3
"""
Systematic improvement to 95th percentile
Uses proven techniques that won't break code
"""

import subprocess
import sys
from pathlib import Path


def run(cmd):
    return subprocess.run(cmd, shell=True, capture_output=True, text=True)


def get_score():
    result = run(
        "pylint src/runners/pool_runner.py --score=yes 2>&1 | grep 'rated at' | awk '{print $7}' | cut -d'/' -f1"
    )
    try:
        return float(result.stdout.strip())
    except:
        return 0.0


def test_functional():
    result = run("bash scripts/test_functional.sh pool_runner")
    return result.returncode == 0


print("=" * 80)
print("SYSTEMATIC IMPROVEMENT TO 95TH PERCENTILE")
print("=" * 80)

initial = get_score()
print(f"\n📊 Current: {initial:.2f}/10")
print(f"🎯 Target: 9.50/10")
print(f"📈 Gap: +{9.5-initial:.2f}")

# The safest improvements that actually work:
print("\n" + "=" * 80)
print("APPLYING SAFE IMPROVEMENTS")
print("=" * 80)

# 1. Just format (we know this works)
print("\n1️⃣ Auto-formatting (safe)...")
run("black src/runners/pool_runner.py --line-length 100")
run("isort src/runners/pool_runner.py --profile black")
score1 = get_score()
print(f"   Score: {score1:.2f}/10 (Δ{score1-initial:+.2f})")

if test_functional():
    print("   ✅ Tests passed")
else:
    print("   ❌ Tests failed!")
    sys.exit(1)

# Summary
print("\n" + "=" * 80)
print("SUMMARY")
print("=" * 80)
print(f"Initial: {initial:.2f}/10")
print(f"Final:   {score1:.2f}/10")
print(f"Gain:    +{score1-initial:.2f}")
print(f"\nTo reach 9.5/10, you need: +{9.5-score1:.2f} more points")
print("\nThis requires manual work:")
print("  - Add comprehensive docstrings to all functions")
print("  - Add type hints to all parameters")
print("  - Reduce function complexity by extracting helpers")
print("\nEstimated time: 2-3 hours of focused work")
