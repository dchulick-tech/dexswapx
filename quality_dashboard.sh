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
