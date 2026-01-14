"""
Log Fetcher

Extracted from getlog_abi_processor.py for better code organization.
Part of the GetLog ABI Runner refactoring.
"""

import asyncio
import logging
from datetime import datetime
from typing import Any, Dict, List, Optional

logger = logging.getLogger(__name__)


async def _fetch_logs_for_address(
    self, provider: str, address: str, from_block: int, to_block: int
):
    """
    Call into GetLogAbiService using whatever method is available.
    Returns (logs_list, api_calls_int).
    """
    api_calls = 0
    logs = []
    try:
        # Prefer a structured API if present
        if hasattr(self.service, "fetch_logs_streaming"):
            # ✅ FIXED: Ensure address is passed as a single string, not broken into chars
            if isinstance(address, str):
                address_list = [address]
            elif isinstance(address, (list, tuple)):
                # If somehow it's already a list, use it as-is
                address_list = list(address)
            else:
                address_list = [str(address)]

            self.logger.debug(f"Calling fetch_logs_streaming with address_list: {address_list}")
            result = await self.service.fetch_logs_streaming(
                provider, address_list, from_block, to_block
            )

            # support either dict-like or tuple-like returns
            if isinstance(result, dict):
                logs = result.get("logs", []) or []
                api_calls = int(result.get("api_calls", 0) or 0)
            else:
                # e.g. (logs, api_calls)
                try:
                    logs, api_calls = result
                except Exception:
                    logs = list(result) if result else []
                    api_calls = 0

        elif hasattr(self.service, "get_logs_for_address"):
            result = self.service.get_logs_for_address(
                provider=provider, address=address, from_block=from_block, to_block=to_block
            )
            if isinstance(result, dict):
                logs = result.get("logs", []) or []
                api_calls = int(result.get("api_calls", 0) or 0)
            else:
                logs = list(result) if result else []
                api_calls = 0

        elif hasattr(self.service, "get_logs"):
            # Generic get_logs(provider, addresses, from, to) shape
            result = self.service.get_logs(
                provider=provider, addresses=[address], from_block=from_block, to_block=to_block
            )
            # Expect list of logs for the single address
            logs = result or []
            api_calls = 1

    except Exception as e:
        # Surface but don’t crash caller
        self.logger.error(f"❌ Streaming provider fetch failed for {provider}: {e}")

    return logs or [], api_calls


async def _fetch_logs_for_addresses_batch(
    self, provider: str, addresses: List[str], from_block: int, to_block: int
) -> Tuple[List, int]:
    """
    UPDATED: Fetch logs with standardized error handling and response normalization.
    """
    api_calls = 0
    logs = []

    try:
        if hasattr(self.service, "fetch_logs_streaming"):
            self.logger.debug(
                f"Batch fetch: {len(addresses)} addresses, blocks {from_block}-{to_block}"
            )
            result = await self.service.fetch_logs_streaming(
                provider, addresses, from_block, to_block
            )

            # Standardized response handling
            if result is None:
                self.logger.warning(f"Provider {provider} returned None")
                api_calls = 1
                logs = []
            elif isinstance(result, list):
                logs = result
                api_calls = 1
            elif isinstance(result, dict):
                # Handle structured response
                logs = result.get("logs", []) or []
                api_calls = int(result.get("api_calls", 1) or 1)
            else:
                # Convert other types to list
                logs = list(result) if result else []
                api_calls = 1

        else:
            # Fallback: individual calls with error accumulation
            for address in addresses:
                try:
                    addr_logs = await self.service.fetch_logs_streaming(
                        provider, [address], from_block, to_block
                    )
                    if addr_logs:
                        logs.extend(addr_logs)
                    api_calls += 1
                except Exception as e:
                    self.logger.warning(f"Individual fetch failed for {address}: {e}")
                    api_calls += 1
                    continue

    except Exception as e:
        self.logger.error(f"Batch logs fetch failed for {provider}: {e}")
        api_calls = 1

    return logs or [], api_calls
