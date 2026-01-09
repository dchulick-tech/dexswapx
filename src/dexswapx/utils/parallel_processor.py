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
