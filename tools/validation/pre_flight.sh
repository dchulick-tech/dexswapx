#!/bin/bash
# tools/validation/pre_flight.sh
# Validates scripts before deployment
# Prevents bugs from reaching production

set -e

PROJECT_DIR="${PROJECT_DIR:-$HOME/Wing/Sonic/Dex}"
DB_PASSWORD=$(grep "^password=" ~/.my.cnf | cut -d= -f2)
DB_NAME="DexSwapx"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

print_test() {
    local status=$1
    local message=$2
    
    if [ "$status" = "PASS" ]; then
        echo -e "${GREEN}✅${NC} $message"
    elif [ "$status" = "WARN" ]; then
        echo -e "${YELLOW}⚠️${NC}  $message"
    else
        echo -e "${RED}❌${NC} $message"
    fi
}

test_syntax() {
    local script=$1
    
    if bash -n "$script" 2>/dev/null; then
        print_test "PASS" "Syntax check"
        return 0
    else
        print_test "FAIL" "Syntax check"
        bash -n "$script"
        return 1
    fi
}

test_mysql_connection() {
    if mysql -u root -p${DB_PASSWORD} $DB_NAME -e "SELECT 1" >/dev/null 2>&1; then
        print_test "PASS" "MySQL connection"
        return 0
    else
        print_test "FAIL" "MySQL connection"
        return 1
    fi
}

test_required_commands() {
    local script=$1
    local missing=""
    
    # Extract command references
    commands=$(grep -oE '(mysql|python|pip|npm)' "$script" 2>/dev/null | sort -u)
    
    for cmd in $commands; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
            missing="$missing $cmd"
        fi
    done
    
    if [ -z "$missing" ]; then
        print_test "PASS" "Required commands"
        return 0
    else
        print_test "FAIL" "Missing commands:$missing"
        return 1
    fi
}

test_file_permissions() {
    local script=$1
    
    if [ -x "$script" ]; then
        print_test "PASS" "Executable permissions"
        return 0
    else
        print_test "WARN" "Not executable (will fix)"
        chmod +x "$script"
        return 0
    fi
}

test_dangerous_commands() {
    local script=$1
    local dangerous=$(grep -E '(rm -rf|DROP TABLE|TRUNCATE|DELETE FROM.*WHERE 1=1)' "$script" 2>/dev/null)
    
    if [ -z "$dangerous" ]; then
        print_test "PASS" "No dangerous commands"
        return 0
    else
        print_test "WARN" "Contains potentially dangerous commands"
        echo "$dangerous"
        read -p "Continue anyway? (y/n) " confirm
        [ "$confirm" = "y" ] && return 0 || return 1
    fi
}

validate_runner_script() {
    local runner=$1
    local script="$PROJECT_DIR/src/runners/${runner}_runner.py"
    
    if [ ! -f "$script" ]; then
        print_test "FAIL" "Runner script not found: $script"
        return 1
    fi
    
    # Check Python syntax
    if python3 -m py_compile "$script" 2>/dev/null; then
        print_test "PASS" "Python syntax"
    else
        print_test "FAIL" "Python syntax"
        python3 -m py_compile "$script"
        return 1
    fi
    
    # Check for required imports
    if grep -q "import argparse" "$script"; then
        print_test "PASS" "Has argparse"
    else
        print_test "WARN" "Missing argparse (may not support CLI)"
    fi
    
    return 0
}

# Main validation
validate_script() {
    local script=$1
    
    if [ -z "$script" ]; then
        echo "Usage: $0 <script_path> [--runner <name>]"
        exit 1
    fi
    
    echo "╔════════════════════════════════════════════════╗"
    echo "║  Pre-Flight Validation                         ║"
    echo "║  Script: $(basename $script)"
    echo "╚════════════════════════════════════════════════╝"
    echo ""
    
    local failures=0
    
    # Run tests
    test_syntax "$script" || ((failures++))
    test_file_permissions "$script"
    test_required_commands "$script" || ((failures++))
    
    # MySQL-specific tests
    if grep -q "mysql" "$script"; then
        test_mysql_connection || ((failures++))
    fi
    
    test_dangerous_commands "$script" || ((failures++))
    
    echo ""
    
    if [ $failures -eq 0 ]; then
        echo -e "${GREEN}✅ All checks passed${NC}"
        return 0
    else
        echo -e "${RED}❌ $failures check(s) failed${NC}"
        return 1
    fi
}

# Parse arguments
if [ "$1" = "--runner" ]; then
    validate_runner_script "$2"
else
    validate_script "$1"
fi
