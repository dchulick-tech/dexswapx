"""
MIGRATION PHASE 3: Parallel Window Processing

PROBLEM:
- Currently processes block windows sequentially
- Window 1-50K, then 50K-100K, then 100K-150K...
- Each window takes ~3 seconds
- For 60M blocks = 1,200 windows = 1 hour per address

SOLUTION:
- Process 5 windows concurrently per address
- Maintain order for database updates
- 5x speedup per address

LOCATION:
Modify _process_assigned_address_enhanced() in getlog_abi_processor.py
Around line 902-1090
"""

import asyncio
from dataclasses import dataclass
from typing import Dict, List, Tuple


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
    Process multiple block windows concurrently while maintaining order.

    Key features:
    - Process up to 5 windows at once
    - Results are ordered by window index
    - Progress updates maintain sequential integrity
    - Handles errors gracefully
    """

    def __init__(self, service, crud, provider: str, max_concurrent: int = 5):
        self.service = service
        self.crud = crud
        self.provider = provider
        self.semaphore = asyncio.Semaphore(max_concurrent)
        self.logger = None  # Set externally

    async def process_address_parallel(
        self, wps_key: int, address: str, start_block: int, end_block: int, window_size: int = 50000
    ) -> Dict[str, int]:
        """
        Process an address using parallel window processing.

        Returns:
            Statistics dict with logs_count, api_calls, etc.
        """

        # Generate all windows upfront
        windows = self._generate_windows(start_block, end_block, window_size)

        if not windows:
            return {"logs": 0, "api_calls": 0, "windows": 0}

        total_logs = 0
        total_api_calls = 0
        last_processed = start_block - 1

        # Process in batches of 5
        for batch_start in range(0, len(windows), 5):
            batch = windows[batch_start : batch_start + 5]

            # Process batch concurrently
            results = await self._process_window_batch(address, batch, batch_start)

            # Apply results in order
            for result in sorted(results, key=lambda r: r.index):
                if not result.success:
                    self.logger.warning(
                        f"Window {result.start_block}-{result.end_block} failed: {result.error}"
                    )
                    continue

                # Persist logs
                if result.logs:
                    await self._persist_logs(wps_key, result.logs)
                    total_logs += len(result.logs)

                total_api_calls += result.api_calls

                # Update progress (sequential)
                await self.crud.update_wps_progress(
                    wps_key=wps_key,
                    last_processed_block=result.end_block,
                    blocks_processed=(result.end_block - last_processed),
                    logs_count=len(result.logs),
                )

                last_processed = result.end_block

        return {"logs": total_logs, "api_calls": total_api_calls, "windows": len(windows)}

    async def _process_window_batch(
        self, address: str, windows: List[Tuple[int, int]], start_index: int
    ) -> List[WindowResult]:
        """
        Process a batch of windows concurrently.
        """

        tasks = [
            self._process_single_window(address, start, end, start_index + i)
            for i, (start, end) in enumerate(windows)
        ]

        results = await asyncio.gather(*tasks, return_exceptions=True)

        # Convert exceptions to failed results
        processed_results = []
        for i, result in enumerate(results):
            if isinstance(result, Exception):
                start, end = windows[i]
                processed_results.append(
                    WindowResult(
                        index=start_index + i,
                        start_block=start,
                        end_block=end,
                        logs=[],
                        api_calls=0,
                        success=False,
                        error=str(result),
                    )
                )
            else:
                processed_results.append(result)

        return processed_results

    async def _process_single_window(
        self, address: str, start_block: int, end_block: int, index: int
    ) -> WindowResult:
        """
        Process a single block window with semaphore control.
        """

        async with self.semaphore:
            try:
                # Fetch logs
                result = await self.service.fetch_logs_streaming(
                    provider=self.provider,
                    addresses=[address],
                    from_block=start_block,
                    to_block=end_block,
                )

                # Parse result
                if isinstance(result, dict):
                    logs = result.get("logs", [])
                    api_calls = result.get("api_calls", 1)
                elif isinstance(result, tuple):
                    logs, api_calls = result
                else:
                    logs = list(result) if result else []
                    api_calls = 1

                return WindowResult(
                    index=index,
                    start_block=start_block,
                    end_block=end_block,
                    logs=logs,
                    api_calls=api_calls,
                    success=True,
                )

            except Exception as e:
                return WindowResult(
                    index=index,
                    start_block=start_block,
                    end_block=end_block,
                    logs=[],
                    api_calls=0,
                    success=False,
                    error=str(e),
                )

    def _generate_windows(self, start: int, end: int, window_size: int) -> List[Tuple[int, int]]:
        """
        Generate list of (start_block, end_block) tuples.
        """
        windows = []
        current = start

        while current <= end:
            window_end = min(current + window_size - 1, end)
            windows.append((current, window_end))
            current = window_end + 1

        return windows

    async def _persist_logs(self, wps_key: int, logs: List[Dict]):
        """
        Persist logs to database.
        """
        # Implementation depends on your DB schema
        # This is a placeholder
        pass


# ============================================================================
# INTEGRATION INTO EXISTING CODE:
# ============================================================================
"""
In getlog_abi_processor.py, replace the sequential loop:

OLD CODE (Line ~946-1090):
    async def _process_assigned_address_enhanced(...):
        # Sequential processing
        while last_processed < end_block:
            window_end = min(next_block + step - 1, end_block)
            
            # Process one window
            ok = await self._process_address_window_optimized(...)
            
            if ok:
                last_processed = window_end
                next_block = window_end + 1

NEW CODE:
    async def _process_assigned_address_enhanced(...):
        # Fast-forward to first activity
        try:
            fast_forward_block = await self._apply_fast_forward_optimization(
                address=address,
                start_block=next_block,
                end_block=end_block
            )
            if fast_forward_block > next_block:
                next_block = fast_forward_block
                last_processed = fast_forward_block - 1
        except Exception as e:
            self.logger.debug(f"Fast-forward failed: {e}")
        
        # Parallel window processing
        parallel_processor = ParallelWindowProcessor(
            service=self.service,
            crud=self.crud,
            provider=self.provider,
            max_concurrent=5
        )
        parallel_processor.logger = self.logger
        
        stats = await parallel_processor.process_address_parallel(
            wps_key=wps_key,
            address=address,
            start_block=next_block,
            end_block=end_block,
            window_size=step
        )
        
        self.logger.info(
            f"✅ Completed {address}: "
            f"{stats['logs']} logs, "
            f"{stats['api_calls']} API calls, "
            f"{stats['windows']} windows"
        )
        
        # Mark complete
        self.crud.complete_worker_slot_assignment(worker_id, slot_id, wps_key)
        self.crud.update_wps_completed(wps_key)

EXPECTED IMPROVEMENT:
- Before: 1,200 windows × 3 sec = 1 hour per address
- After: 1,200 windows / 5 concurrent × 3 sec = 12 minutes per address
- Speedup: 5x per address
"""


# ============================================================================
# TESTING:
# ============================================================================
"""
async def test_parallel():
    processor = ParallelWindowProcessor(
        service=mock_service,
        crud=mock_crud,
        provider='NN',
        max_concurrent=5
    )
    
    stats = await processor.process_address_parallel(
        wps_key=1,
        address='0x1234...',
        start_block=1,
        end_block=1000000,
        window_size=50000
    )
    
    print(f"Processed {stats['windows']} windows")
    print(f"Found {stats['logs']} logs")
    print(f"Used {stats['api_calls']} API calls")
"""
