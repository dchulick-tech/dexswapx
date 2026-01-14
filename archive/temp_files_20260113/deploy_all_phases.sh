#!/bin/bash
# deploy_all_phases.sh
# Master deployment script for all 3 phases

clear

echo "╔════════════════════════════════════════════════════════════╗"
echo "║  DEXSWAPX PERFORMANCE MIGRATION                            ║"
echo "║  Three-Phase Deployment Automation                         ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""
echo "This script will deploy all performance optimizations:"
echo ""
echo "  Phase 1: Multi-slot assignment (14x speedup)    [CRITICAL]"
echo "  Phase 2: Connection pooling (+30% speedup)      [OPTIONAL]"
echo "  Phase 3: Parallel windows (5x speedup)          [OPTIONAL]"
echo ""
echo "  Total expected speedup: 70-140x"
echo "  Estimated deployment time: 30 min - 3 hours"
echo ""
echo "Current completion estimate: 5-7 days → 1-2 hours"
echo ""
read -p "Proceed with deployment? (y/n) " -n 1 -r
echo ""
if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    echo "Deployment cancelled."
    exit 0
fi

echo ""
echo "Select deployment level:"
echo "  1) Phase 1 only (safest, biggest impact)"
echo "  2) Phase 1 + 2 (recommended)"
echo "  3) All phases (maximum performance)"
echo ""
read -p "Enter choice (1-3): " choice

case $choice in
    1)
        echo ""
        echo "Deploying Phase 1 only..."
        ./deploy_phase1_multi_slot.sh
        ;;
    2)
        echo ""
        echo "Deploying Phase 1 + 2..."
        ./deploy_phase1_multi_slot.sh
        if [ $? -eq 0 ]; then
            echo ""
            read -p "Phase 1 complete. Continue to Phase 2? (y/n) " -n 1 -r
            echo ""
            if [[ $REPLY =~ ^[Yy]$ ]]; then
                ./deploy_phase2_connection_pool.sh
            fi
        fi
        ;;
    3)
        echo ""
        echo "Deploying all phases..."
        ./deploy_phase1_multi_slot.sh
        if [ $? -eq 0 ]; then
            echo ""
            read -p "Phase 1 complete. Continue to Phase 2? (y/n) " -n 1 -r
            echo ""
            if [[ $REPLY =~ ^[Yy]$ ]]; then
                ./deploy_phase2_connection_pool.sh
                if [ $? -eq 0 ]; then
                    echo ""
                    read -p "Phase 2 complete. Continue to Phase 3? (y/n) " -n 1 -r
                    echo ""
                    if [[ $REPLY =~ ^[Yy]$ ]]; then
                        ./deploy_phase3_parallel_windows.sh
                    fi
                fi
            fi
        fi
        ;;
    *)
        echo "Invalid choice. Exiting."
        exit 1
        ;;
esac

echo ""
echo "╔════════════════════════════════════════════════════════════╗"
echo "║  DEPLOYMENT COMPLETE                                       ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""
echo "Testing recommendations:"
echo ""
echo "1. Small test:"
echo "   ./tools/admin/db_reset.sh"
echo "   ./run_getlog_abi_runner.sh --limit 3 --once --log-level INFO"
echo ""
echo "2. Monitor progress:"
echo "   watch -n 30 'mysql -u root -p123 DexSwapx -e \"SELECT WpsStatus, COUNT(*) FROM WalletProcessingState GROUP BY WpsStatus\"'"
echo ""
echo "3. Full production run:"
echo "   ./run_getlog_abi_runner.sh --once"
echo ""
echo "4. Rollback if needed:"
echo "   ./rollback_all_phases.sh"
echo ""
