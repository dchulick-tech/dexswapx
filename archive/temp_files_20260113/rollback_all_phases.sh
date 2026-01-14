#!/bin/bash
# rollback_all_phases.sh
# Rollback all migration changes

clear
cd ~/Wing/Sonic/Dex

echo "╔════════════════════════════════════════════════════════════╗"
echo "║  ROLLBACK ALL PHASES                                       ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""
echo "⚠️  WARNING: This will remove all migration changes!"
echo ""
read -p "Are you sure you want to rollback? (y/n) " -n 1 -r
echo ""
if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    echo "Rollback cancelled."
    exit 0
fi

ROLLED_BACK=0

# Find and list all backup files
echo ""
echo "Looking for backup files..."
echo ""

CRUD_BACKUPS=$(ls -t src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py.backup* 2>/dev/null)
SERVICE_BACKUPS=$(ls -t src/dexswapx/services/getlog_abi_service.py.backup* 2>/dev/null)
PROC_BACKUPS=$(ls -t src/dexswapx/processors/getlog_abi_processor.py.backup* 2>/dev/null)

# Rollback CRUD
if [ ! -z "$CRUD_BACKUPS" ]; then
    LATEST_CRUD=$(echo "$CRUD_BACKUPS" | head -1)
    echo "Found CRUD backup: $LATEST_CRUD"
    read -p "Restore this backup? (y/n) " -n 1 -r
    echo ""
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        cp "$LATEST_CRUD" src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py
        echo "✅ Restored getlog_abi_runner_crud.py (Phase 1 rolled back)"
        ROLLED_BACK=$((ROLLED_BACK + 1))
    fi
fi

# Rollback Service
if [ ! -z "$SERVICE_BACKUPS" ]; then
    LATEST_SERVICE=$(echo "$SERVICE_BACKUPS" | head -1)
    echo "Found Service backup: $LATEST_SERVICE"
    read -p "Restore this backup? (y/n) " -n 1 -r
    echo ""
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        cp "$LATEST_SERVICE" src/dexswapx/services/getlog_abi_service.py
        echo "✅ Restored getlog_abi_service.py (Phase 2 rolled back)"
        ROLLED_BACK=$((ROLLED_BACK + 1))
    fi
fi

# Rollback Processor
if [ ! -z "$PROC_BACKUPS" ]; then
    LATEST_PROC=$(echo "$PROC_BACKUPS" | head -1)
    echo "Found Processor backup: $LATEST_PROC"
    read -p "Restore this backup? (y/n) " -n 1 -r
    echo ""
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        cp "$LATEST_PROC" src/dexswapx/processors/getlog_abi_processor.py
        echo "✅ Restored getlog_abi_processor.py (Phase 3 rolled back)"
        ROLLED_BACK=$((ROLLED_BACK + 1))
    fi
fi

# Remove utility modules
if [ -f "src/dexswapx/utils/connection_pool.py" ]; then
    read -p "Remove connection_pool.py? (y/n) " -n 1 -r
    echo ""
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        rm src/dexswapx/utils/connection_pool.py
        echo "✅ Removed connection_pool.py"
        ROLLED_BACK=$((ROLLED_BACK + 1))
    fi
fi

if [ -f "src/dexswapx/utils/parallel_processor.py" ]; then
    read -p "Remove parallel_processor.py? (y/n) " -n 1 -r
    echo ""
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        rm src/dexswapx/utils/parallel_processor.py
        echo "✅ Removed parallel_processor.py"
        ROLLED_BACK=$((ROLLED_BACK + 1))
    fi
fi

echo ""
if [ $ROLLED_BACK -gt 0 ]; then
    echo "╔════════════════════════════════════════════════════════════╗"
    echo "║  ROLLBACK COMPLETE                                         ║"
    echo "╚════════════════════════════════════════════════════════════╝"
    echo ""
    echo "Rolled back $ROLLED_BACK component(s)"
    echo ""
    echo "System restored to pre-migration state."
    echo "You can now run the original code:"
    echo "  ./run_getlog_abi_runner.sh --limit 1 --once"
    echo ""
else
    echo "⚠️  No changes were rolled back."
    echo "Either no backups found or rollback was cancelled."
fi
