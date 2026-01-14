#!/bin/bash
# setup_quality_agent.sh
# Install and configure the autonomous quality agent

cd ~/Wing/Sonic/Dex

echo "=========================================="
echo "INSTALLING AI QUALITY AGENT"
echo "=========================================="

# 1. Install the agent
echo ""
echo "1. Installing quality_agent.py..."
cp quality_agent.py src/quality_agent.py
chmod +x src/quality_agent.py
echo "   ✅ Agent installed"

# 2. Install Python dependencies
echo ""
echo "2. Installing dependencies..."
pip install --break-system-packages anthropic 2>&1 | grep -E "Successfully|already"
echo "   ✅ Dependencies installed"

# 3. Create agent configuration
echo ""
echo "3. Creating configuration..."
cat > .quality_agent_config.json << 'CONFIG'
{
  "project_root": ".",
  "min_score": 7.0,
  "auto_fix": true,
  "monitored_directories": [
    "src/runners",
    "src/dexswapx/processors"
  ],
  "excluded_files": [
    "__init__.py",
    "*_test.py",
    "test_*.py"
  ],
  "fix_strategies": {
    "add_docstrings": true,
    "add_type_hints": true,
    "format_code": true,
    "simplify_complexity": false,
    "ai_suggestions": true
  },
  "notifications": {
    "slack_webhook": null,
    "email": null,
    "log_file": "quality_agent.log"
  },
  "schedule": {
    "hourly_monitoring": true,
    "daily_report": true,
    "weekly_refactor": true
  }
}
CONFIG
echo "   ✅ Configuration created"

# 4. Create systemd service (for continuous monitoring)
echo ""
echo "4. Creating service configuration..."
cat > quality_agent.service << 'SERVICE'
[Unit]
Description=DexSwapX Quality Agent
After=network.target

[Service]
Type=simple
User=$USER
WorkingDirectory=$HOME/Wing/Sonic/Dex
Environment="ANTHROPIC_API_KEY=your_api_key_here"
ExecStart=/usr/bin/python3 $HOME/Wing/Sonic/Dex/src/quality_agent.py
Restart=always
RestartSec=3600

[Install]
WantedBy=multi-user.target
SERVICE
echo "   ✅ Service file created"

# 5. Create cron jobs for scheduled runs
echo ""
echo "5. Setting up scheduled runs..."
cat > quality_agent_cron.txt << 'CRON'
# DexSwapX Quality Agent Schedule

# Hourly monitoring (every hour)
0 * * * * cd ~/Wing/Sonic/Dex && python3 src/quality_agent.py >> quality_agent.log 2>&1

# Daily full report (9 AM)
0 9 * * * cd ~/Wing/Sonic/Dex && python3 src/quality_agent.py --min-score 7.0 >> daily_quality.log 2>&1

# Weekly deep analysis (Monday 9 AM)
0 9 * * 1 cd ~/Wing/Sonic/Dex && python3 src/quality_agent.py --min-score 8.0 >> weekly_quality.log 2>&1
CRON
echo "   ✅ Cron schedule created"
echo "   To install: crontab quality_agent_cron.txt"

# 6. Create wrapper scripts
echo ""
echo "6. Creating wrapper scripts..."

# Run now script
cat > run_agent.sh << 'RUNNOW'
#!/bin/bash
# Quick run of quality agent

cd ~/Wing/Sonic/Dex
python3 src/quality_agent.py "$@"
RUNNOW
chmod +x run_agent.sh
echo "   ✅ run_agent.sh created"

# Run with AI script
cat > run_agent_ai.sh << 'RUNAI'
#!/bin/bash
# Run with AI-powered suggestions

if [ -z "$ANTHROPIC_API_KEY" ]; then
    echo "⚠️  Warning: ANTHROPIC_API_KEY not set"
    echo "Set it with: export ANTHROPIC_API_KEY='your-key'"
fi

cd ~/Wing/Sonic/Dex
python3 src/quality_agent.py --api-key "$ANTHROPIC_API_KEY" "$@"
RUNAI
chmod +x run_agent_ai.sh
echo "   ✅ run_agent_ai.sh created"

# 7. Create dashboard script
cat > quality_dashboard.sh << 'DASHBOARD'
#!/bin/bash
# Real-time quality dashboard

cd ~/Wing/Sonic/Dex

echo "=========================================="
echo "DEXSWAPX QUALITY DASHBOARD"
echo "Updated: $(date)"
echo "=========================================="

# Current scores
echo ""
echo "CURRENT SCORES:"
pylint src/runners/*.py src/dexswapx/processors/*.py 2>/dev/null | grep "rated at" | sed 's/^/  /'

# Recent fixes
echo ""
echo "RECENT AGENT ACTIVITY:"
if [ -f .quality_agent_state.json ]; then
    python3 << 'PY'
import json
with open('.quality_agent_state.json', 'r') as f:
    state = json.load(f)
print(f"  Last Run: {state.get('last_run', 'Never')}")
print(f"  Fixes Applied: {state.get('fixes_applied', 0)}")
print(f"  Files Tracked: {len(state.get('files_tracked', {}))}")
PY
else
    echo "  No state file found"
fi

# Watch mode
if [ "$1" = "--watch" ]; then
    echo ""
    echo "Watching... (Ctrl+C to exit)"
    while true; do
        sleep 300  # 5 minutes
        clear
        bash quality_dashboard.sh
    done
fi
DASHBOARD
chmod +x quality_dashboard.sh
echo "   ✅ quality_dashboard.sh created"

# 8. Test the agent
echo ""
echo "=========================================="
echo "TESTING AGENT"
echo "=========================================="
echo ""
echo "Running test..."
python3 src/quality_agent.py --no-auto-fix 2>&1 | head -30

echo ""
echo "=========================================="
echo "INSTALLATION COMPLETE"
echo "=========================================="
echo ""
echo "✅ Agent installed: src/quality_agent.py"
echo "✅ Configuration: .quality_agent_config.json"
echo "✅ Service file: quality_agent.service"
echo "✅ Cron schedule: quality_agent_cron.txt"
echo ""
echo "QUICK START:"
echo "============"
echo ""
echo "1. Run agent now (safe mode):"
echo "   ./run_agent.sh --no-auto-fix"
echo ""
echo "2. Run with auto-fix:"
echo "   ./run_agent.sh"
echo ""
echo "3. Run with AI suggestions:"
echo "   export ANTHROPIC_API_KEY='your-key'"
echo "   ./run_agent_ai.sh"
echo ""
echo "4. View dashboard:"
echo "   ./quality_dashboard.sh"
echo ""
echo "5. Install cron jobs:"
echo "   crontab quality_agent_cron.txt"
echo ""
echo "6. Watch real-time:"
echo "   ./quality_dashboard.sh --watch"
echo ""
echo "AGENT CAPABILITIES:"
echo "==================="
echo "✅ Automatic code formatting (Black + isort)"
echo "✅ Documentation analysis and auto-fix"
echo "✅ Type hint detection and suggestions"
echo "✅ Complexity monitoring and alerts"
echo "✅ AI-powered refactoring suggestions (with API key)"
echo "✅ Continuous monitoring (hourly/daily/weekly)"
echo "✅ Automated reporting"
echo "✅ Self-healing code quality"
echo ""
echo "=========================================="
