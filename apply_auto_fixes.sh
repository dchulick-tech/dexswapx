#!/bin/bash
cd ~/Wing/Sonic/Dex

echo "=========================================="
echo "AUTO-FIXING CODE QUALITY ISSUES"
echo "=========================================="

# Backup
echo "📦 Creating backup..."
tar -czf ~/dexswapx_before_autofix_$(date +%Y%m%d_%H%M%S).tar.gz src/
echo "✅ Backup created"

echo ""
echo "🔧 Applying fixes..."

# 1. Black formatting (fixes 79 style issues)
echo "1. Black formatting..."
black src/

# 2. Import sorting
echo "2. Import sorting..."
isort src/

# 3. Remove unused imports
echo "3. Fixing flake8 issues..."
autopep8 --in-place --aggressive --aggressive -r src/

echo ""
echo "✅ Auto-fixes complete!"
echo ""
echo "BEFORE:"
echo "  Pool Runner: 0.91/10"
echo "  GetLog: 1.64/10"
echo ""
echo "Run analysis again to see new scores!"
