#!/bin/bash
# install_fixed_tools.sh
# Install the working versions of health_check and db_reset

echo "🔧 Installing Fixed Admin Tools"
echo "================================"
echo ""

cd ~/Wing/Sonic/Dex

# Check if we have the working versions
if [ ! -f "health_check_working.sh" ]; then
    echo "❌ Error: health_check_working.sh not found"
    echo "   Please download it first"
    exit 1
fi

if [ ! -f "db_reset_working.sh" ]; then
    echo "❌ Error: db_reset_working.sh not found"
    echo "   Please download it first"
    exit 1
fi

# Install
echo "1. Installing health_check.sh..."
mv health_check_working.sh tools/admin/health_check.sh
chmod +x tools/admin/health_check.sh
echo "   ✅ Installed"

echo ""
echo "2. Installing db_reset.sh..."
mv db_reset_working.sh tools/admin/db_reset.sh
chmod +x tools/admin/db_reset.sh
echo "   ✅ Installed"

echo ""
echo "3. Testing health_check.sh..."
echo ""
./tools/admin/health_check.sh

echo ""
echo "╔════════════════════════════════════════════════╗"
echo "║  Installation Complete!                        ║"
echo "╚════════════════════════════════════════════════╝"
echo ""
echo "Tools installed:"
echo "  ✅ ./tools/admin/health_check.sh"
echo "  ✅ ./tools/admin/db_reset.sh"
echo "  ✅ ./tools/admin/runner_status.sh"
echo ""
