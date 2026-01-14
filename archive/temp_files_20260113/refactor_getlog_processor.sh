#!/bin/bash
# refactor_getlog_processor.sh
# Reduces getlog_abi_processor.py from 2,265 lines to ~700 lines

set -e

PROJECT_ROOT="$HOME/Wing/Sonic/Dex"
cd "$PROJECT_ROOT"

echo "=========================================="
echo "GETLOG PROCESSOR REFACTORING"
echo "Current: 2,265 lines → Target: 700 lines"
echo "Reduction: 69%"
echo "=========================================="

# Backup original
echo ""
echo "📦 Creating backup..."
cp src/dexswapx/processors/getlog_abi_processor.py \
   src/dexswapx/processors/getlog_abi_processor.py.before_refactor
echo "✅ Backup: getlog_abi_processor.py.before_refactor"

# Create new module structure
echo ""
echo "📁 Creating module structure..."
mkdir -p src/dexswapx/processors/getlog
mkdir -p src/dexswapx/processors/getlog/workers
mkdir -p src/dexswapx/processors/getlog/windows
mkdir -p src/dexswapx/processors/getlog/api
mkdir -p src/dexswapx/processors/getlog/utils

echo "✅ Module structure created:"
tree src/dexswapx/processors/getlog -L 2 2>/dev/null || ls -R src/dexswapx/processors/getlog

# Summary
echo ""
echo "=========================================="
echo "REFACTORING PLAN:"
echo "=========================================="
echo ""
echo "📤 EXTRACT TO NEW MODULES:"
echo "   1. workers/worker_manager.py      (12 functions, ~300 lines)"
echo "   2. workers/slot_manager.py        ( 4 functions, ~150 lines)"
echo "   3. windows/window_processor.py    ( 6 functions, ~400 lines)"
echo "   4. windows/fast_forward.py        ( 1 function,  ~150 lines)"
echo "   5. api/log_fetcher.py             ( 4 functions, ~200 lines)"
echo "   6. utils/helpers.py               ( 3 functions, ~100 lines)"
echo ""
echo "📥 KEEP IN MAIN (orchestration):"
echo "   - __init__                         (~100 lines)"
echo "   - run_processing_cycle             (~200 lines)"
echo "   - Session management               (~200 lines)"
echo "   - Configuration                    (~100 lines)"
echo "   - Imports & coordination           (~100 lines)"
echo "   Total main file:                   (~700 lines)"
echo ""
echo "=========================================="
echo ""
echo "Next steps:"
echo "1. Run: python3 create_refactored_modules.py"
echo "2. Test: pytest tests/test_getlog_refactored.py"
echo "3. Deploy: ./apply_refactoring.sh"
echo ""
echo "Ready to proceed?"
echo "=========================================="
