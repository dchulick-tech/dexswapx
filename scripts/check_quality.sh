#!/bin/bash
FILE="${1:-src/runners/pool_runner.py}"
score=$(pylint "$FILE" --score=yes 2>&1 | grep 'rated at' | awk '{print $7}' | cut -d'/' -f1 || echo "0")
echo "Quality score: $score/10"
if (( $(echo "$score >= 7.0" | bc -l 2>/dev/null || echo 0) )); then
    echo "✅ Meets minimum standard"
    exit 0
else
    echo "❌ Below minimum (7.0)"
    exit 1
fi
