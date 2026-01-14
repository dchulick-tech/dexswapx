#!/usr/bin/env python3
"""Suggest docstrings for functions missing them"""
import re
import sys

filepath = sys.argv[1] if len(sys.argv) > 1 else "src/runners/pool_runner.py"

with open(filepath, "r") as f:
    lines = f.readlines()

print(f"\nAnalyzing: {filepath}\n")
print("Functions needing docstrings:")
print("=" * 80)

for i, line in enumerate(lines, 1):
    # Find function definitions
    if re.match(r"^\s*(async\s+)?def\s+\w+", line):
        # Check if next line has docstring
        if i < len(lines) and '"""' not in lines[i]:
            func_name = re.search(r"def\s+(\w+)", line).group(1)
            print(f"\nLine {i}: {func_name}()")
            print(f"  Suggested: Add Google-style docstring")
            print(f'  """')
            print(f'  {func_name.replace("_", " ").title()}.')
            print(f"  ")
            print(f"  Args:")
            print(f"      TODO: Document parameters")
            print(f"  ")
            print(f"  Returns:")
            print(f"      TODO: Document return value")
            print(f'  """')

print("\n" + "=" * 80)
