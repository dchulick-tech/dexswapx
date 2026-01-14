#!/bin/bash
# mysql_test.sh - Diagnose MySQL connection issues

echo "🔍 MySQL Connection Diagnostics"
echo "================================"
echo ""

# Test 1: Check if .my.cnf exists
echo "1. Checking ~/.my.cnf..."
if [ -f "$HOME/.my.cnf" ]; then
    echo "   ✅ File exists"
    echo "   Content:"
    cat "$HOME/.my.cnf" | sed 's/^/      /'
    echo ""
    
    # Check permissions
    perms=$(stat -f "%A" "$HOME/.my.cnf" 2>/dev/null || stat -c "%a" "$HOME/.my.cnf" 2>/dev/null)
    if [ "$perms" = "600" ]; then
        echo "   ✅ Permissions correct (600)"
    else
        echo "   ⚠️  Permissions: $perms (should be 600)"
        echo "   Fix with: chmod 600 ~/.my.cnf"
    fi
else
    echo "   ❌ File not found"
    echo "   Create with:"
    echo "      cat > ~/.my.cnf << EOF"
    echo "      [client]"
    echo "      user=root"
    echo "      password=YOUR_PASSWORD"
    echo "      "
    echo "      [mysql]"
    echo "      database=DexSwapx"
    echo "      EOF"
    echo "      chmod 600 ~/.my.cnf"
    exit 1
fi

echo ""

# Test 2: Try to connect with explicit user
echo "2. Testing connection with explicit user..."
if mysql -u root DexSwapx -e "SELECT 1" 2>/dev/null; then
    echo "   ✅ Connection works with -u root"
else
    echo "   ❌ Connection failed with -u root"
    echo "   Error:"
    mysql -u root DexSwapx -e "SELECT 1" 2>&1 | sed 's/^/      /'
fi

echo ""

# Test 3: Try to connect using .my.cnf (no -u flag)
echo "3. Testing connection using ~/.my.cnf..."
if mysql DexSwapx -e "SELECT 1" 2>/dev/null; then
    echo "   ✅ Connection works using .my.cnf"
else
    echo "   ❌ Connection failed using .my.cnf"
    echo "   Error:"
    mysql DexSwapx -e "SELECT 1" 2>&1 | sed 's/^/      /'
    echo ""
    echo "   💡 Try running: mysql_config_editor print --all"
fi

echo ""

# Test 4: Check API keys
echo "4. Checking API keys in database..."
if mysql DexSwapx -e "SELECT 1" 2>/dev/null; then
    echo ""
    mysql DexSwapx -e "
    SELECT 
        ScKey as 'API Key',
        LEFT(ScValue, 20) as 'Value (truncated)',
        LENGTH(ScValue) as 'Length'
    FROM SystemConfig 
    WHERE ScKey LIKE '%_api_key'
    ORDER BY ScKey;
    "
else
    echo "   ⚠️  Cannot connect to check"
fi

echo ""
echo "================================"
echo "Diagnostics complete!"
echo ""
echo "If connection still fails:"
echo "  1. Verify password is correct"
echo "  2. Check MySQL is running: brew services list | grep mysql"
echo "  3. Try: mysql -u root -p (enter password manually)"
echo ""
