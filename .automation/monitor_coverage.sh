#!/bin/bash
# Tracks test coverage trends over time

COVERAGE_LOG=".automation/coverage_history.log"

echo "📊 Coverage Monitor"
echo "=================="
echo ""

# Run tests with coverage
export PYTHONPATH="$(pwd)/src"
COVERAGE=$(pytest tests/unit/ --cov=runners.pool_runner --cov-report=term -q 2>&1 | grep "^TOTAL" | awk '{print $4}')

if [ -n "$COVERAGE" ]; then
    # Log to history
    echo "$(date +%Y-%m-%d_%H:%M:%S) $COVERAGE" >> $COVERAGE_LOG
    
    echo "Current Coverage: $COVERAGE"
    echo ""
    echo "Recent History:"
    tail -10 $COVERAGE_LOG 2>/dev/null || echo "First run - history started"
    
    # Check if coverage dropped
    if [ -f "$COVERAGE_LOG" ] && [ $(wc -l < "$COVERAGE_LOG") -gt 1 ]; then
        PREV_COVERAGE=$(tail -2 $COVERAGE_LOG | head -1 | awk '{print $2}')
        if [ -n "$PREV_COVERAGE" ]; then
            CURR_NUM=$(echo $COVERAGE | tr -d '%')
            PREV_NUM=$(echo $PREV_COVERAGE | tr -d '%')
            
            if (( $(echo "$CURR_NUM < $PREV_NUM" | bc -l 2>/dev/null) )); then
                echo ""
                echo "⚠️  WARNING: Coverage decreased!"
                echo "   Previous: $PREV_COVERAGE"
                echo "   Current:  $COVERAGE"
            fi
        fi
    fi
else
    echo "❌ Could not determine coverage"
fi
