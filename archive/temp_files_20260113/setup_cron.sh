#!/bin/bash
#
# Setup Cron Job for Pool Runner
# Run this script to install the hourly cron job
#

set -e

PROJECT_DIR="/Users/dchulick/Wing/Sonic/Dex"
WRAPPER_SCRIPT="$PROJECT_DIR/run_pool_runner.sh"

echo "════════════════════════════════════════════════════════════"
echo "  DexSwapX Pool Runner - Cron Setup"
echo "════════════════════════════════════════════════════════════"
echo ""

# Check if wrapper script exists
if [ ! -f "$WRAPPER_SCRIPT" ]; then
    echo "❌ ERROR: Wrapper script not found at $WRAPPER_SCRIPT"
    echo ""
    echo "Please copy run_pool_runner.sh to $PROJECT_DIR first:"
    echo "  cp run_pool_runner.sh $PROJECT_DIR/"
    echo "  chmod +x $PROJECT_DIR/run_pool_runner.sh"
    exit 1
fi

# Make wrapper script executable
chmod +x "$WRAPPER_SCRIPT"
echo "✅ Wrapper script is executable: $WRAPPER_SCRIPT"
echo ""

# Create cron entry
CRON_ENTRY="0 * * * * $WRAPPER_SCRIPT >> $PROJECT_DIR/logs/pool_runner/cron.log 2>&1"

echo "Cron entry to install:"
echo "  $CRON_ENTRY"
echo ""
echo "This will run pool_runner:"
echo "  - Every hour at :00 minutes"
echo "  - Logs saved to: $PROJECT_DIR/logs/pool_runner/"
echo "  - Cron output to: $PROJECT_DIR/logs/pool_runner/cron.log"
echo ""

# Check if cron entry already exists
if crontab -l 2>/dev/null | grep -q "run_pool_runner.sh"; then
    echo "⚠️  WARNING: Cron entry already exists!"
    echo ""
    echo "Current crontab:"
    crontab -l 2>/dev/null | grep "run_pool_runner.sh"
    echo ""
    read -p "Do you want to replace it? (y/N) " -n 1 -r
    echo ""
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        echo "Cancelled. No changes made."
        exit 0
    fi
    
    # Remove old entry
    crontab -l 2>/dev/null | grep -v "run_pool_runner.sh" | crontab -
    echo "✅ Removed old cron entry"
fi

# Add new cron entry
(crontab -l 2>/dev/null; echo "$CRON_ENTRY") | crontab -

echo ""
echo "════════════════════════════════════════════════════════════"
echo "  ✅ Cron Job Installed Successfully!"
echo "════════════════════════════════════════════════════════════"
echo ""
echo "Verify installation:"
echo "  crontab -l | grep pool_runner"
echo ""
echo "View current crontab:"
echo "  crontab -l"
echo ""
echo "Remove cron job:"
echo "  crontab -l | grep -v run_pool_runner.sh | crontab -"
echo ""
echo "Monitor logs:"
echo "  tail -f $PROJECT_DIR/logs/pool_runner/cron.log"
echo ""
echo "Next run: $(date -v+1H '+%Y-%m-%d %H:00:00')"
echo ""

# Display current crontab
echo "Current crontab entries:"
crontab -l
echo ""
