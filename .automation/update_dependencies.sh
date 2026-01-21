#!/bin/bash
# Checks and updates dependencies

echo "📦 DEPENDENCY UPDATE CHECK"
echo "=========================="
echo ""

# Save current requirements
pip freeze > requirements_current.txt
echo "✅ Current requirements saved to requirements_current.txt"
echo ""

# Check for outdated packages
echo "Checking for outdated packages..."
pip list --outdated --format=columns 2>/dev/null | head -20

echo ""
echo "💡 TIP: Review updates and run 'pip install -U <package>' to update"
