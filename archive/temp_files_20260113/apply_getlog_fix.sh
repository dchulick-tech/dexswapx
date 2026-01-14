#!/bin/bash
# apply_getlog_fix.sh - Apply the fix to getlog_abi_processor.py

clear
cd ~/Wing/Sonic/Dex

echo "🔧 Applying getlog_abi_processor fix..."
echo ""

# Backup original
echo "1. Creating backup..."
cp src/dexswapx/processors/getlog_abi_processor.py \
   src/dexswapx/processors/getlog_abi_processor.py.before_fix
echo "   ✅ Backup saved as: getlog_abi_processor.py.before_fix"
echo ""

# Find the line number where _create_session_workers starts
LINE_START=$(grep -n "async def _create_session_workers" src/dexswapx/processors/getlog_abi_processor.py | head -1 | cut -d: -f1)

if [ -z "$LINE_START" ]; then
    echo "❌ Could not find _create_session_workers function"
    exit 1
fi

echo "2. Found function at line $LINE_START"

# Find where the function ends (next async def or class definition)
LINE_END=$(awk "NR>$LINE_START && /^    async def |^class / {print NR; exit}" src/dexswapx/processors/getlog_abi_processor.py)

if [ -z "$LINE_END" ]; then
    LINE_END=$(wc -l < src/dexswapx/processors/getlog_abi_processor.py)
fi

echo "   Function ends around line $LINE_END"
echo ""

# Create the fix
echo "3. Applying fix..."

# Extract everything before the function
sed -n "1,$((LINE_START-1))p" src/dexswapx/processors/getlog_abi_processor.py > /tmp/getlog_fixed.py

# Add the fixed function
cat >> /tmp/getlog_fixed.py << 'FIXED_FUNCTION'
    async def _create_session_workers(self):
        """Create workers WITHOUT pre-assignment (let atomic slot assignment handle it)."""
        try:
            if not hasattr(self, '_worker_ids'):
                self._worker_ids = []

            max_workers = int(self.config.get("ga_max_workers", 5))
            nn_w = int(self.nn_weight or 0)
            ay_w = int(self.ay_weight or 0)
            total_w = max(nn_w + ay_w, 1)
    
            nn_workers = round(max_workers * nn_w / total_w) if nn_w else 0
            ay_workers = max_workers - nn_workers if ay_w else 0
    
            if nn_w > 0 and nn_workers == 0:
                nn_workers, ay_workers = 1, max(0, max_workers - 1)
            if ay_w > 0 and ay_workers == 0 and max_workers - nn_workers > 0:
                ay_workers = 1
                nn_workers = max(0, max_workers - 1)
    
            workers = []            
            workers_created = 0
    
            if ay_workers:
                for i in range(ay_workers):
                    worker_id = f"AY-{i:02d}"
                    if self.create_enhanced_worker(worker_id):
                        workers.append(worker_id)
                        workers_created += 1
    
            if nn_workers:
                for i in range(nn_workers):
                    worker_id = f"NN-{i:02d}"
                    if self.create_enhanced_worker(worker_id):
                        workers.append(worker_id)
                        workers_created += 1
            
            self._worker_ids = workers
            self._workers_created = True
            self.logger.info(f"✅ Created {workers_created} workers")
        
            # DISABLED: Pre-assignment conflicts with atomic slot assignment
            # bulk_assign_batches() marks addresses as "processing" which prevents
            # assign_exclusive_addresses_to_slot() from claiming them atomically.
            
            slots_per_worker = int(self.config.get("ga_parallel_requests_per_worker", 2))
            self.logger.info(
                f"✅ Workers: {workers_created} × {slots_per_worker} slots = "
                f"{workers_created * slots_per_worker} total slots"
            )
            self.logger.info("✅ Using atomic slot assignment (no pre-assignment)")
        
            return workers
        
        except Exception as e:
            self.logger.error(f"❌ Worker creation failed: {e}")
            if not hasattr(self, '_worker_ids'):
                self._worker_ids = []
            raise
FIXED_FUNCTION

# Add everything after the function
sed -n "$((LINE_END+1)),\$p" src/dexswapx/processors/getlog_abi_processor.py >> /tmp/getlog_fixed.py

# Replace original with fixed version
mv /tmp/getlog_fixed.py src/dexswapx/processors/getlog_abi_processor.py

echo "   ✅ Fix applied successfully"
echo ""

# Verify
echo "4. Verifying fix..."
if grep -q "Using atomic slot assignment" src/dexswapx/processors/getlog_abi_processor.py; then
    echo "   ✅ Fix verified - new code detected"
else
    echo "   ❌ Fix verification failed"
    echo "   Restoring backup..."
    mv src/dexswapx/processors/getlog_abi_processor.py.before_fix \
       src/dexswapx/processors/getlog_abi_processor.py
    exit 1
fi

echo ""
echo "╔════════════════════════════════════════════════╗"
echo "║  Fix Applied Successfully!                     ║"
echo "╚════════════════════════════════════════════════╝"
echo ""
echo "Next steps:"
echo "1. Reset database:    ./tools/admin/db_reset.sh"
echo "2. Test the fix:      ./run_getlog_abi_runner.sh --limit 1 --once --log-level DEBUG"
echo "3. Check for success: Look for '1 addresses assigned' in output"
echo ""
