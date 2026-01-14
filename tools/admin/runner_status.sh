#!/bin/bash
# tools/admin/runner_status.sh v2
# Quick runner analysis and status
# Usage: ./runner_status.sh [runner_name|--all]

PROJECT_DIR="${PROJECT_DIR:-$HOME/Wing/Sonic/Dex}"

show_runner_info() {
    local runner=$1
    local runner_file="$PROJECT_DIR/src/runners/${runner}_runner.py"
    
    if [ ! -f "$runner_file" ]; then
        echo "❌ ${runner}_runner: NOT FOUND"
        return
    fi
    
    local lines=$(wc -l < "$runner_file" | xargs)
    
    # Check deployment status
    if crontab -l 2>/dev/null | grep -q "${runner}_runner"; then
        local status="🟢 DEPLOYED"
    else
        local status="⚪ NOT DEPLOYED"
    fi
    
    # Check for supporting files
    local components=""
    
    if [ -f "$PROJECT_DIR/src/dexswapx/processors/${runner}_processor.py" ]; then
        local proc_lines=$(wc -l < "$PROJECT_DIR/src/dexswapx/processors/${runner}_processor.py" | xargs)
        components="${components}Processor:${proc_lines}L "
    fi
    
    if [ -f "$PROJECT_DIR/src/dexswapx/services/${runner}_service.py" ]; then
        local svc_lines=$(wc -l < "$PROJECT_DIR/src/dexswapx/services/${runner}_service.py" | xargs)
        components="${components}Service:${svc_lines}L "
    fi
    
    if [ -f "$PROJECT_DIR/src/dexswapx/database/mysql/runners/${runner}_crud.py" ]; then
        local crud_lines=$(wc -l < "$PROJECT_DIR/src/dexswapx/database/mysql/runners/${runner}_crud.py" | xargs)
        components="${components}CRUD:${crud_lines}L"
    fi
    
    # Calculate total lines
    local total_lines=$lines
    if [ -n "$components" ]; then
        total_lines=$(echo "$components" | grep -oE '[0-9]+' | awk '{sum+=$1} END {print sum+'"$lines"'}')
    fi
    
    echo "${status} ${runner}_runner"
    echo "   ├─ Entry: ${lines} lines"
    if [ -n "$components" ]; then
        echo "   ├─ Components: $components"
    fi
    echo "   └─ Total: ${total_lines} lines"
    
    # Check recent activity
    if [ -d "$PROJECT_DIR/logs/${runner}_runner" ]; then
        local log_count=$(find "$PROJECT_DIR/logs/${runner}_runner" -name "*.log" -mtime -1 2>/dev/null | wc -l | xargs)
        if [ "$log_count" -gt 0 ]; then
            echo "      └─ Activity: $log_count runs (24h)"
        fi
    fi
}

generate_quick_baseline() {
    local runner=$1
    local runner_file="$PROJECT_DIR/src/runners/${runner}_runner.py"
    
    if [ ! -f "$runner_file" ]; then
        echo "Error: $runner_file not found"
        return 1
    fi
    
    echo "╔════════════════════════════════════════════════╗"
    echo "║  ${runner}_runner - Quick Baseline"
    echo "╚════════════════════════════════════════════════╝"
    echo ""
    
    echo "📊 FILE STRUCTURE"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    local total=0
    
    local entry_lines=$(wc -l < "$runner_file" | xargs)
    echo "Entry:     $entry_lines lines  (src/runners/${runner}_runner.py)"
    total=$entry_lines
    
    if [ -f "$PROJECT_DIR/src/dexswapx/processors/${runner}_processor.py" ]; then
        local proc_lines=$(wc -l < "$PROJECT_DIR/src/dexswapx/processors/${runner}_processor.py" | xargs)
        echo "Processor: $proc_lines lines  (src/dexswapx/processors/${runner}_processor.py)"
        total=$((total + proc_lines))
    fi
    
    if [ -f "$PROJECT_DIR/src/dexswapx/services/${runner}_service.py" ]; then
        local svc_lines=$(wc -l < "$PROJECT_DIR/src/dexswapx/services/${runner}_service.py" | xargs)
        echo "Service:   $svc_lines lines  (src/dexswapx/services/${runner}_service.py)"
        total=$((total + svc_lines))
    fi
    
    if [ -f "$PROJECT_DIR/src/dexswapx/database/mysql/runners/${runner}_crud.py" ]; then
        local crud_lines=$(wc -l < "$PROJECT_DIR/src/dexswapx/database/mysql/runners/${runner}_crud.py" | xargs)
        echo "CRUD:      $crud_lines lines  (src/dexswapx/database/mysql/runners/${runner}_crud.py)"
        total=$((total + crud_lines))
    fi
    
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "TOTAL:     $total lines"
    echo ""
    
    echo "🎯 ENTRY POINT"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    grep -n "def main\|if __name__" "$runner_file" | head -2
    echo ""
    
    echo "⚙️  COMMAND LINE OPTIONS"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    grep "add_argument" "$runner_file" | sed 's/^[[:space:]]*/  /' | head -10
    echo ""
    
    echo "🔧 CONFIGURATION KEYS (estimated)"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    # Extract potential config keys (format: prefix_key_name)
    grep -oE "[a-z]{2}_[a-z_]+" "$runner_file" | sort -u | head -15 | sed 's/^/  /'
    echo ""
    
    echo "📈 COMPLEXITY ESTIMATE"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    if [ "$total" -lt 500 ]; then
        echo "  Level: ⭐ SIMPLE (< 500 lines)"
        echo "  Time:  2-3 hours to production"
    elif [ "$total" -lt 2000 ]; then
        echo "  Level: ⭐⭐ MODERATE (500-2K lines)"
        echo "  Time:  1-2 days to production"
    elif [ "$total" -lt 5000 ]; then
        echo "  Level: ⭐⭐⭐ COMPLEX (2K-5K lines)"
        echo "  Time:  2-3 days to production"
    else
        echo "  Level: ⭐⭐⭐⭐ ADVANCED (5K+ lines)"
        echo "  Time:  5-7 days to production"
    fi
    echo ""
}

# Main
case "${1:-}" in
    --all)
        echo "╔════════════════════════════════════════════════╗"
        echo "║  All Runners - Status Overview                 ║"
        echo "╚════════════════════════════════════════════════╝"
        echo ""
        for runner in pool harvest_wallet getlog_abi find_logs find_wallet pool_tx; do
            show_runner_info "$runner"
            echo ""
        done
        ;;
    --baseline)
        if [ -z "$2" ]; then
            echo "Usage: $0 --baseline <runner_name>"
            exit 1
        fi
        generate_quick_baseline "$2"
        ;;
    "")
        echo "Usage: $0 [--all | --baseline <runner> | <runner_name>]"
        echo ""
        echo "Examples:"
        echo "  $0 --all                    # Show all runners"
        echo "  $0 pool                     # Show pool runner"
        echo "  $0 --baseline harvest_wallet # Generate baseline"
        ;;
    *)
        show_runner_info "$1"
        ;;
esac
