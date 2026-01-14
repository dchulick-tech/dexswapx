#!/bin/bash
#
# Pool Runner Cron Wrapper
# This script is called by cron to run pool_runner hourly
#

set -e

# Configuration
PROJECT_DIR="/Users/dchulick/Wing/Sonic/Dex"
LOG_DIR="$PROJECT_DIR/logs/pool_runner"
PYTHON_BIN="/Library/Frameworks/Python.framework/Versions/3.11/bin/python3"

# Create log directory if it doesn't exist
mkdir -p "$LOG_DIR"

# Generate log file name with timestamp
LOG_FILE="$LOG_DIR/pool_runner_$(date +%Y%m%d_%H%M%S).log"

# Change to project directory
cd "$PROJECT_DIR"

# Set Python path
export PYTHONPATH="$PROJECT_DIR/src"

# Run pool_runner
echo "════════════════════════════════════════════════════════════" | tee -a "$LOG_FILE"
echo "  Pool Runner - $(date)" | tee -a "$LOG_FILE"
echo "════════════════════════════════════════════════════════════" | tee -a "$LOG_FILE"
echo "" | tee -a "$LOG_FILE"

$PYTHON_BIN "$PROJECT_DIR/src/runners/pool_runner.py" \
    --once \
    --log-level INFO \
    --log-to-db \
    2>&1 | tee -a "$LOG_FILE"

EXIT_CODE=$?

echo "" | tee -a "$LOG_FILE"
echo "════════════════════════════════════════════════════════════" | tee -a "$LOG_FILE"
echo "  Completed with exit code: $EXIT_CODE" | tee -a "$LOG_FILE"
echo "════════════════════════════════════════════════════════════" | tee -a "$LOG_FILE"

# Keep only last 30 days of logs
find "$LOG_DIR" -name "pool_runner_*.log" -mtime +30 -delete

exit $EXIT_CODE
