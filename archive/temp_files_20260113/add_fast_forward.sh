#!/bin/bash
# add_fast_forward.sh - Add fast-forward optimization to getlog_abi_processor

clear
cd ~/Wing/Sonic/Dex

echo "🔧 Adding fast-forward optimization..."

# Backup
cp src/dexswapx/processors/getlog_abi_processor.py src/dexswapx/processors/getlog_abi_processor.py.before_fastforward

# Find the line after "Already complete?" check
LINE_NUM=$(grep -n "if last_processed >= end_block:" src/dexswapx/processors/getlog_abi_processor.py | grep -A1 "Already complete" | tail -1 | cut -d- -f1)

if [ -z "$LINE_NUM" ]; then
    echo "❌ Could not find insertion point"
    exit 1
fi

# Calculate insertion point (after the return True, before while loop)
INSERT_LINE=$((LINE_NUM + 3))

echo "Found insertion point at line $INSERT_LINE"

# Create the patch
python3 << 'PEOF'
with open('src/dexswapx/processors/getlog_abi_processor.py', 'r') as f:
    lines = f.readlines()

# Find the line with "Already complete?" 
insert_idx = None
for i, line in enumerate(lines):
    if 'Already complete?' in line and i > 900:
        # Find the "return True" after it
        for j in range(i, min(i+10, len(lines))):
            if 'return True' in lines[j]:
                insert_idx = j + 1
                break
        break

if insert_idx is None:
    print("❌ Could not find insertion point")
    exit(1)

print(f"✅ Inserting fast-forward at line {insert_idx}")

# Insert the fast-forward code
fast_forward_code = '''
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
                    self.crud.update_wps_progress(wps_key, last_processed, 0)
            except Exception as e:
                self.logger.debug(f"Fast-forward optimization failed: {e}")

'''

lines.insert(insert_idx, fast_forward_code)

with open('src/dexswapx/processors/getlog_abi_processor.py', 'w') as f:
    f.writelines(lines)

print("✅ Fast-forward code added")
PEOF

# Verify syntax
echo ""
echo "Testing Python syntax..."
python3 -m py_compile src/dexswapx/processors/getlog_abi_processor.py
if [ $? -eq 0 ]; then
    echo "✅ Syntax OK"
else
    echo "❌ Syntax ERROR - restoring backup"
    mv src/dexswapx/processors/getlog_abi_processor.py.before_fastforward src/dexswapx/processors/getlog_abi_processor.py
    exit 1
fi

# Show the change
echo ""
echo "Verification:"
grep -A5 "Fast-forward: Skip" src/dexswapx/processors/getlog_abi_processor.py | head -10

echo ""
echo "╔════════════════════════════════════════════════╗"
echo "║  Fast-Forward Enabled!                         ║"
echo "╚════════════════════════════════════════════════╝"
echo ""
echo "Config values:"
echo "  ga_empty_initial_probe: 200,000 blocks"
echo "  ga_empty_growth_factor: 2x"
echo "  ga_empty_max_step: 500,000 blocks"
echo ""
echo "Next: ./tools/admin/db_reset.sh"
echo "Then: ./run_getlog_abi_runner.sh --limit 1 --once --log-level INFO"
