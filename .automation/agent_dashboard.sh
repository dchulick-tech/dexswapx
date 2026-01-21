#!/bin/bash
# Central dashboard for all automation agents

clear
echo "╔════════════════════════════════════════╗"
echo "║    AUTOMATION AGENT DASHBOARD          ║"
echo "╚════════════════════════════════════════╝"
echo ""
echo "Available Agents:"
echo ""
echo "1.  Auto-Formatter       - Format code on save"
echo "2.  Test Watcher         - Run tests on change"
echo "3.  Coverage Monitor     - Track coverage trends"
echo "4.  Quality Gate         - Enforce standards"
echo "5.  Dead Code Cleaner    - Find unused code"
echo "6.  Documentation Gen    - Generate docs"
echo "7.  Dependency Updater   - Check for updates"
echo ""
echo "Quick Commands:"
echo ""
echo "8.  Run All Tests        - Full test suite"
echo "9.  Quality Check        - All quality tools"
echo "10. Generate Docs        - Generate all docs"
echo ""
echo "0.  Exit"
echo ""
read -p "Select agent (0-10): " choice

case $choice in
    1) .automation/auto_format_on_change.sh ;;
    2) .automation/test_on_change.sh ;;
    3) .automation/monitor_coverage.sh ;;
    4) .automation/quality_gate.sh ;;
    5) .automation/clean_dead_code.sh ;;
    6) .automation/generate_docs.sh ;;
    7) .automation/update_dependencies.sh ;;
    8) ./scripts/run_all_tests.sh ;;
    9) ./scripts/quality_check.sh ;;
    10) .automation/generate_docs.sh ;;
    0) echo "Goodbye!"; exit 0 ;;
    *) echo "Invalid choice"; exit 1 ;;
esac
