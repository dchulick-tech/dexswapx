#!/bin/bash
# Test script to check metrics detection

# Get most recent log
last_run=/Users/dchulick/Wing/Sonic/Dex/logs/pool_runner/pool_runner_20251221_230000.log

# Look for "metrics" line (FIXED: proper command substitution)
metrics=$(tail -20 "$last_run" | grep "metrics" | tail -1)

# Status decision (FIXED: variable name and proper echo):
if [ -n "${metrics}" ]; then
    echo "✅ DEPLOYED (active) - metrics found"
    echo "Metrics: $(echo $metrics | grep -o 'overall_success_rate.*' | cut -d: -f2 | cut -d'}' -f1)"
else
    echo "⚠️ DEPLOYED (running) - no metrics found"
fi
