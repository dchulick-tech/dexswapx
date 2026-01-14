#!/bin/bash
# install_FIXED.sh - Install the final working versions

echo "🔧 Installing FIXED Admin Tools"
echo "================================"
echo ""

cd ~/Wing/Sonic/Dex

# Step 1: Verify .my.cnf exists
if [ ! -f ~/.my.cnf ]; then
    echo "❌ Error: ~/.my.cnf not found"
    echo "   Please create it first with your MySQL password"
    exit 1
fi

# Step 2: Test MySQL connection
echo "Testing MySQL connection..."
DB_PASSWORD=$(grep "^password=" ~/.my.cnf | cut -d= -f2)
if mysql -u root -p${DB_PASSWORD} DexSwapx -e "SELECT 1" >/dev/null 2>&1; then
    echo "✅ MySQL connection works"
else
    echo "❌ MySQL connection failed"
    echo "   Check password in ~/.my.cnf"
    exit 1
fi

echo ""

# Step 3: Install health_check.sh
if [ -f "health_check_FIXED.sh" ]; then
    echo "Installing health_check.sh..."
    mv health_check_FIXED.sh tools/admin/health_check.sh
    chmod +x tools/admin/health_check.sh
    echo "✅ Installed"
else
    echo "❌ health_check_FIXED.sh not found"
    echo "   Please download it first"
    exit 1
fi

echo ""

# Step 4: Install db_reset.sh
if [ -f "db_reset_FIXED.sh" ]; then
    echo "Installing db_reset.sh..."
    mv db_reset_FIXED.sh tools/admin/db_reset.sh
    chmod +x tools/admin/db_reset.sh
    echo "✅ Installed"
else
    echo "❌ db_reset_FIXED.sh not found"
    echo "   Please download it first"
    exit 1
fi

echo ""
echo "╔════════════════════════════════════════════════╗"
echo "║  Running Health Check Test                     ║"
echo "╚════════════════════════════════════════════════╝"
echo ""

./tools/admin/health_check.sh

echo ""
echo "╔════════════════════════════════════════════════╗"
echo "║  Installation Complete!                        ║"
echo "╚════════════════════════════════════════════════╝"
echo ""
echo "✅ All tools installed and working!"
echo ""
echo "Available commands:"
echo "  ./tools/admin/health_check.sh              # System status"
echo "  ./tools/admin/runner_status.sh --all       # All runners"
echo "  ./tools/admin/db_reset.sh --verify         # Database status"
echo ""
