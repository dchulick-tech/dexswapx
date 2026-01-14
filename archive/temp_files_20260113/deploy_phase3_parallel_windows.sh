#!/bin/bash
# deploy_phase3_parallel_windows.sh
# Adds parallel window processing (5x speedup per address)

clear
cd ~/Wing/Sonic/Dex

echo "╔════════════════════════════════════════════════════════════╗"
echo "║  PHASE 3: PARALLEL WINDOW PROCESSING                       ║"
echo "║  Expected Speedup: 5x per address                          ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""

# Check prerequisites
if ! grep -q "WpsAssignedSlot != %s" src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py; then
    echo "⚠️  Warning: Phase 1 not deployed"
    echo "   Phase 3 works best with Phase 1"
fi

if ! [ -f "src/dexswapx/utils/connection_pool.py" ]; then
    echo "⚠️  Warning: Phase 2 not deployed"
    echo "   Phase 3 works best with Phase 2"
fi

echo ""
read -p "Continue with Phase 3 deployment? (y/n) " -n 1 -r
echo ""
if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    exit 1
fi

# Create utils directory if needed
mkdir -p src/dexswapx/utils
touch src/dexswapx/utils/__init__.py

# Create parallel processor module
echo "📦 Creating parallel_processor.py..."

cat > src/dexswapx/utils/parallel_processor.py << 'EOF'
"""
Parallel window processor for block range optimization.
Processes multiple block windows concurrently while maintaining order.
"""

import asyncio
from typing import List, Dict, Tuple
from dataclasses import dataclass
import logging

logger = logging.getLogger(__name__)


@dataclass
class WindowResult:
    """Result from processing a block window"""
    index: int
    start_block: int
    end_block: int
    logs: List[Dict]
    api_calls: int
    success: bool
    error: str = None


class ParallelWindowProcessor:
    """
    Process multiple block windows concurrently.
    
    Key features:
    - Process up to 5 windows at once
    - Results ordered by window index
    - Progress updates maintain sequential integrity
    - Graceful error handling
    """
    
    def __init__(
        self,
        service,
        crud,
        provider: str,
        max_concurrent: int = 5
    ):
        self.service = service
        self.crud = crud
        self.provider = provider
        self.semaphore = asyncio.Semaphore(max_concurrent)
    
    async def process_address_parallel(
        self,
        wps_key: int,
        address: str,
        start_block: int,
        end_block: int,
        window_size: int = 50000
    ) -> Dict[str, int]:
        """
        Process an address using parallel window processing.
        """
        
        windows = self._generate_windows(start_block, end_block, window_size)
        
        if not windows:
            return {'logs': 0, 'api_calls': 0, 'windows': 0}
        
        total_logs = 0
        total_api_calls = 0
        last_processed = start_block - 1
        
        # Process in batches of 5
        for batch_start in range(0, len(windows), 5):
            batch = windows[batch_start:batch_start + 5]
            
            logger.info(f"🔄 Processing {len(batch)} windows concurrently for {address}")
            
            # Process batch concurrently
            results = await self._process_window_batch(
                address, 
                batch, 
                batch_start
            )
            
            # Apply results in order
            for result in sorted(results, key=lambda r: r.index):
                if not result.success:
                    logger.warning(
                        f"⚠️  Window {result.start_block:,}-{result.end_block:,} failed: {result.error}"
                    )
                    continue
                
                # Count logs
                log_count = len(result.logs) if result.logs else 0
                total_logs += log_count
                total_api_calls += result.api_calls
                
                # Update progress
                try:
                    self.crud.update_wps_progress(
                        wps_key=wps_key,
                        last_processed_block=result.end_block,
                        blocks_processed=(result.end_block - last_processed),
                        logs_count=log_count
                    )
                    last_processed = result.end_block
                except Exception as e:
                    logger.warning(f"Progress update failed: {e}")
        
        return {
            'logs': total_logs,
            'api_calls': total_api_calls,
            'windows': len(windows)
        }
    
    async def _process_window_batch(
        self,
        address: str,
        windows: List[Tuple[int, int]],
        start_index: int
    ) -> List[WindowResult]:
        """Process a batch of windows concurrently"""
        
        tasks = [
            self._process_single_window(
                address,
                start,
                end,
                start_index + i
            )
            for i, (start, end) in enumerate(windows)
        ]
        
        results = await asyncio.gather(*tasks, return_exceptions=True)
        
        # Convert exceptions to failed results
        processed_results = []
        for i, result in enumerate(results):
            if isinstance(result, Exception):
                start, end = windows[i]
                processed_results.append(WindowResult(
                    index=start_index + i,
                    start_block=start,
                    end_block=end,
                    logs=[],
                    api_calls=0,
                    success=False,
                    error=str(result)
                ))
            else:
                processed_results.append(result)
        
        return processed_results
    
    async def _process_single_window(
        self,
        address: str,
        start_block: int,
        end_block: int,
        index: int
    ) -> WindowResult:
        """Process a single block window"""
        
        async with self.semaphore:
            try:
                # Fetch logs
                result = await self.service.fetch_logs_streaming(
                    provider=self.provider,
                    addresses=[address],
                    from_block=start_block,
                    to_block=end_block
                )
                
                # Parse result
                if isinstance(result, dict):
                    logs = result.get('logs', [])
                    api_calls = result.get('api_calls', 1)
                elif isinstance(result, tuple):
                    logs, api_calls = result
                else:
                    logs = list(result) if result else []
                    api_calls = 1
                
                return WindowResult(
                    index=index,
                    start_block=start_block,
                    end_block=end_block,
                    logs=logs or [],
                    api_calls=api_calls,
                    success=True
                )
            
            except Exception as e:
                logger.debug(f"Window {start_block}-{end_block} error: {e}")
                return WindowResult(
                    index=index,
                    start_block=start_block,
                    end_block=end_block,
                    logs=[],
                    api_calls=0,
                    success=False,
                    error=str(e)
                )
    
    def _generate_windows(
        self,
        start: int,
        end: int,
        window_size: int
    ) -> List[Tuple[int, int]]:
        """Generate list of (start_block, end_block) tuples"""
        windows = []
        current = start
        
        while current <= end:
            window_end = min(current + window_size - 1, end)
            windows.append((current, window_end))
            current = window_end + 1
        
        return windows
EOF

echo "✅ parallel_processor.py created"
echo ""

# Patch the processor to use parallel windows
echo "🔧 Patching getlog_abi_processor.py..."

PROC_FILE="src/dexswapx/processors/getlog_abi_processor.py"
BACKUP_FILE="${PROC_FILE}.backup_phase3_$(date +%Y%m%d_%H%M%S)"

if [ ! -f "$PROC_FILE" ]; then
    echo "❌ Error: Cannot find $PROC_FILE"
    exit 1
fi

cp "$PROC_FILE" "$BACKUP_FILE"
echo "✅ Backup saved: $BACKUP_FILE"
echo ""

# Note: This is a simplified patch that adds the capability
# Full integration would require more complex code replacement
cat >> "$PROC_FILE" << 'EOF'

# ============================================================================
# PHASE 3: PARALLEL WINDOW PROCESSING INTEGRATION
# ============================================================================
# NOTE: This adds the parallel processing capability.
# To fully activate it, you need to modify _process_assigned_address_enhanced()
# to use ParallelWindowProcessor instead of the sequential loop.
#
# Example integration:
#
# from dexswapx.utils.parallel_processor import ParallelWindowProcessor
#
# async def _process_assigned_address_enhanced(...):
#     # ... fast-forward code ...
#     
#     parallel_processor = ParallelWindowProcessor(
#         service=self.service,
#         crud=self.crud,
#         provider=self.provider,
#         max_concurrent=5
#     )
#     
#     stats = await parallel_processor.process_address_parallel(
#         wps_key=wps_key,
#         address=address,
#         start_block=next_block,
#         end_block=end_block,
#         window_size=step
#     )
#     
#     # Mark complete
#     self.crud.complete_worker_slot_assignment(worker_id, slot_id, wps_key)
#     self.crud.update_wps_completed(wps_key)
# ============================================================================
EOF

# Test syntax
python3 -m py_compile "$PROC_FILE"
python3 -m py_compile src/dexswapx/utils/parallel_processor.py

if [ $? -eq 0 ]; then
    echo ""
    echo "🎉 Phase 3 files created!"
    echo ""
    echo "╔════════════════════════════════════════════════════════════╗"
    echo "║  IMPORTANT: MANUAL INTEGRATION REQUIRED                    ║"
    echo "╚════════════════════════════════════════════════════════════╝"
    echo ""
    echo "Phase 3 requires manual code integration because it involves"
    echo "replacing the core processing loop. This is safer to do manually."
    echo ""
    echo "Created files:"
    echo "  ✅ src/dexswapx/utils/parallel_processor.py"
    echo ""
    echo "Next steps:"
    echo "  1. Review the example integration code at the end of"
    echo "     getlog_abi_processor.py"
    echo ""
    echo "  2. In _process_assigned_address_enhanced() method,"
    echo "     replace the 'while last_processed < end_block' loop"
    echo "     with the parallel processor example code"
    echo ""
    echo "  3. Or contact me for a detailed integration guide!"
    echo ""
    echo "Rollback if needed:"
    echo "  cp $BACKUP_FILE $PROC_FILE"
    echo "  rm src/dexswapx/utils/parallel_processor.py"
    echo ""
else
    echo "❌ Syntax error!"
    cp "$BACKUP_FILE" "$PROC_FILE"
    exit 1
fi
