#!/bin/bash
# quick_fix.sh - Fix setup issues from first run

echo "🔧 DexSwapX Tools - Quick Fix"
echo "================================"
echo ""

PROJECT_DIR="$HOME/Wing/Sonic/Dex"
cd "$PROJECT_DIR"

# Step 1: Move remaining files
echo "1. Moving remaining files..."
if [ -f "db_reset.sh" ]; then
    mv db_reset.sh tools/admin/
    echo "   ✅ Moved db_reset.sh"
else
    echo "   ⚠️  db_reset.sh already moved or not found"
fi

# Step 2: Make all scripts executable
echo ""
echo "2. Making scripts executable..."
chmod +x tools/admin/*.sh
echo "   ✅ All scripts now executable"

# Step 3: Setup MySQL password-less access
echo ""
echo "3. MySQL Configuration..."
if [ ! -f "$HOME/.my.cnf" ]; then
    echo "   Creating ~/.my.cnf for password-less MySQL access"
    echo "   "
    read -sp "   Enter MySQL root password: " MYSQL_PASSWORD
    echo ""
    
    cat > "$HOME/.my.cnf" << EOF
[client]
user=root
password=$MYSQL_PASSWORD

[mysql]
database=DexSwapx
EOF
    
    chmod 600 "$HOME/.my.cnf"
    echo "   ✅ MySQL password configured"
else
    echo "   ✅ ~/.my.cnf already exists"
fi

# Step 4: Test the tools
echo ""
echo "4. Testing tools..."
echo ""

if ./tools/admin/health_check.sh >/dev/null 2>&1; then
    echo "   ✅ health_check.sh - Working!"
else
    echo "   ⚠️  health_check.sh - Check manually"
fi

if ./tools/admin/runner_status.sh --all >/dev/null 2>&1; then
    echo "   ✅ runner_status.sh - Working!"
else
    echo "   ⚠️  runner_status.sh - Check manually"
fi

if [ -f "tools/admin/db_reset.sh" ]; then
    echo "   ✅ db_reset.sh - Present"
else
    echo "   ❌ db_reset.sh - Missing"
fi

echo ""
echo "╔════════════════════════════════════════════════╗"
echo "║  Setup Complete! Try these commands:           ║"
echo "╚════════════════════════════════════════════════╝"
echo ""
echo "  ./tools/admin/health_check.sh"
echo "  ./tools/admin/runner_status.sh --all"
echo "  ./tools/admin/db_reset.sh --verify"
echo ""
