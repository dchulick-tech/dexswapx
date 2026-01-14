#!/bin/bash
#
# GetLog ABI Runner Wrapper Script
# Similar to run_pool_runner.sh but for getlog_abi_runner
#

set -e

# Configuration
PROJECT_DIR="/Users/dchulick/Wing/Sonic/Dex"
LOG_DIR="$PROJECT_DIR/logs/getlog_abi_runner"
PYTHON_BIN="/Library/Frameworks/Python.framework/Versions/3.11/bin/python3"

# Create log directory if it doesn't exist
mkdir -p "$LOG_DIR"

# Generate log file name with timestamp
LOG_FILE="$LOG_DIR/getlog_abi_runner_$(date +%Y%m%d_%H%M%S).log"

# Change to project directory
cd "$PROJECT_DIR"

# Set Python path
export PYTHONPATH="$PROJECT_DIR/src"

# Run getlog_abi_runner with provided arguments
echo "════════════════════════════════════════════════════════════" | tee -a "$LOG_FILE"
echo "  GetLog ABI Runner - $(date)" | tee -a "$LOG_FILE"
echo "════════════════════════════════════════════════════════════" | tee -a "$LOG_FILE"
echo "" | tee -a "$LOG_FILE"

# If no arguments provided, show usage
if [ $# -eq 0 ]; then
    echo "Usage: $0 [OPTIONS]" | tee -a "$LOG_FILE"
    echo "" | tee -a "$LOG_FILE"
    echo "Common options:" | tee -a "$LOG_FILE"
    echo "  --diagnose              Run diagnostic tests" | tee -a "$LOG_FILE"
    echo "  --health-check          Run health check" | tee -a "$LOG_FILE"
    echo "  --dry-run --once        Dry run (no changes)" | tee -a "$LOG_FILE"
    echo "  --skip-abi --once       Run without ABI processing" | tee -a "$LOG_FILE"
    echo "  --abi-only              Fetch ABIs only" | tee -a "$LOG_FILE"
    echo "  --provider NN|AY|BOTH   Choose provider" | tee -a "$LOG_FILE"
    echo "  --limit N               Limit addresses to process" | tee -a "$LOG_FILE"
    echo "" | tee -a "$LOG_FILE"
    echo "Examples:" | tee -a "$LOG_FILE"
    echo "  $0 --diagnose" | tee -a "$LOG_FILE"
    echo "  $0 --dry-run --limit 1 --skip-abi --once" | tee -a "$LOG_FILE"
    echo "  $0 --addresses 0xADDR --skip-abi --once" | tee -a "$LOG_FILE"
    echo "" | tee -a "$LOG_FILE"
    exit 0
fi

$PYTHON_BIN "$PROJECT_DIR/src/runners/getlog_abi_runner.py" "$@" 2>&1 | tee -a "$LOG_FILE"

EXIT_CODE=$?

echo "" | tee -a "$LOG_FILE"
echo "════════════════════════════════════════════════════════════" | tee -a "$LOG_FILE"
echo "  Completed with exit code: $EXIT_CODE" | tee -a "$LOG_FILE"
echo "════════════════════════════════════════════════════════════" | tee -a "$LOG_FILE"

# Keep only last 30 days of logs
find "$LOG_DIR" -name "getlog_abi_runner_*.log" -mtime +30 -delete

exit $EXIT_CODE
