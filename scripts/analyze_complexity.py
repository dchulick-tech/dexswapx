#!/usr/bin/env python3
"""Complexity Analyzer - Identifies complex functions"""
import subprocess
import sys

filepath = sys.argv[1] if len(sys.argv) > 1 else "src/runners/pool_runner.py"

print("=" * 80)
print(f"COMPLEXITY ANALYSIS: {filepath}")
print("=" * 80)

result = subprocess.run(f"radon cc {filepath} -s -a", shell=True)

print("\n" + "=" * 80)
print("Complexity Grades:")
print("  A (1-5):  ✅ Simple")
print("  B (6-10): ⚠️  Moderate")
print("  C (11-20): ❌ Complex - Should refactor")
print("  D (21-50): 🔴 Very complex - Must refactor")
print("=" * 80)
