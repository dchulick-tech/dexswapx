#!/bin/bash
FILE="${1:-src/runners/pool_runner.py}"
MIN_SCORE="${2:-6.0}"  # Lower minimum during improvement

score=$(pylint "$FILE" --score=yes 2>&1 | grep 'rated at' | awk '{print $7}' | cut -d'/' -f1 || echo "0")
echo "Quality score: $score/10 (minimum: $MIN_SCORE)"

if (( $(echo "$score >= $MIN_SCORE" | bc -l 2>/dev/null || echo 0) )); then
    echo "✅ Acceptable quality"
    exit 0
else:
    echo "❌ Below minimum ($MIN_SCORE)"
    exit 1
fi
