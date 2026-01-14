#!/bin/bash
# add_fast_forward_precise.sh - Add fast-forward with exact line numbers

clear
cd ~/Wing/Sonic/Dex

echo "🔧 Adding fast-forward optimization at line 946..."

# Backup
cp src/dexswapx/processors/getlog_abi_processor.py src/dexswapx/processors/getlog_abi_processor.py.before_fastforward

# Insert fast-forward code at line 946 (before while loop)
python3 << 'EOF'
with open('src/dexswapx/processors/getlog_abi_processor.py', 'r') as f:
    lines = f.readlines()

# Insert at line 945 (0-indexed: 945)
insert_idx = 945

fast_forward_code = """
            # ⚡ FAST-FORWARD: Skip empty regions
            try:
                fast_forward_block = await self._apply_fast_forward_optimization(
                    address=address,
                    start_block=next_block,
                    end_block=end_block
                )
                if fast_forward_block > next_block:
                    self.logger.info(
                        f"⚡ Fast-forward: Skipping {next_block:,} to {fast_forward_block:,} "
                        f"(empty region of {fast_forward_block - next_block:,} blocks)"
                    )
                    next_block = fast_forward_block
                    last_processed = fast_forward_block - 1
                    # Update WPS to reflect the skip
                    try:
                        self.crud.update_wps_progress(wps_key, last_processed, 0)
                    except Exception:
                        pass
            except Exception as e:
                self.logger.debug(f"Fast-forward optimization failed: {e}")

"""

lines.insert(insert_idx, fast_forward_code)

with open('src/dexswapx/processors/getlog_abi_processor.py', 'w') as f:
    f.writelines(lines)

print("✅ Fast-forward code inserted at line 946")
EOF

if [ $? -ne 0 ]; then
    echo "❌ Python script failed"
    exit 1
fi

# Verify syntax
echo ""
echo "Testing Python syntax..."
python3 -m py_compile src/dexswapx/processors/getlog_abi_processor.py 2>&1
if [ $? -eq 0 ]; then
    echo "✅ Syntax OK"
else
    echo "❌ Syntax ERROR - restoring backup"
    mv src/dexswapx/processors/getlog_abi_processor.py.before_fastforward src/dexswapx/processors/getlog_abi_processor.py
    exit 1
fi

# Verify the change
echo ""
echo "Verification:"
grep -n "Fast-forward" src/dexswapx/processors/getlog_abi_processor.py

echo ""
echo "Context (lines 944-950):"
sed -n '944,950p' src/dexswapx/processors/getlog_abi_processor.py

echo ""
echo "╔════════════════════════════════════════════════╗"
echo "║  Fast-Forward Enabled!                         ║"
echo "╚════════════════════════════════════════════════╝"
echo ""
echo "Expected behavior:"
echo "  - Initial probe: 200,000 blocks"
echo "  - Growth: 2x per probe (200K → 400K → 500K max)"
echo "  - Skips empty regions automatically"
echo ""
echo "Next steps:"
echo "  1. ./tools/admin/db_reset.sh"
echo "  2. ./run_getlog_abi_runner.sh --limit 1 --once --log-level INFO"
echo "  3. Look for: ⚡ Fast-forward: Skipping..."
