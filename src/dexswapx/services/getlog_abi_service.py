# =============================================================================
# src/dexswapx/services/getlog_abi_service.py
# =============================================================================
"""
GetLog ABI Service - Enhanced with Streaming Data Transport
=========================================================
Handles external API calls to blockchain providers and ABI services.
Enhanced with streaming optimization, dual provider coordination, and
improved error handling.

Key Features:
- Streaming data transport for minimal memory usage
- Optimized hex conversion and log processing
- Enhanced provider failover strategies
- Improved chain tip retrieval with validation

Author: acg
Version: 3.0.0 - Complete Implementation
"""

import asyncio
import binascii
import hashlib
import json
import logging
import time
from datetime import datetime
from typing import TYPE_CHECKING, Any, Dict, List, Optional, Tuple, Union

from dexswapx.core.config_interface import (
    BasicConfigAdapter,
    ConfigAdapter,
    ConfigurationInterface,
    DictConfigAdapter,
)
from dexswapx.core.integration import get_config_manager

logger = logging.getLogger(__name__)


# ---- type-only to avoid circulars --------------------------------------

if TYPE_CHECKING:
    from dexswapx.services.token_service import TokenService  # type-only

# ---- optional / lazy import to avoid adapter cycles --------------------


def _get_dexscreener():
    """
    Lazy import so tests/imports don’t trigger circular deps.
    Returns DexscreenerAdapter or None.
    """
    try:
        from dexswapx.api.adapters.dexscreener import DexscreenerAdapter  # <-- fixed path

        return DexscreenerAdapter
    except Exception:
        logging.getLogger("dexswapx.services.getlog_abi_service").debug(
            "DexscreenerAdapter unavailable; skipping (likely optional feature).",
            exc_info=True,
        )
        return None


def _parse_block_number_from_response(resp) -> Optional[int]:
    # Accept Block-like objects
    if hasattr(resp, "number"):
        try:
            return int(resp.number)
        except Exception:
            return None

    # Accept dicts from JSON-RPC
    if isinstance(resp, dict):
        val = resp.get("result", resp.get("number"))
        # If result is a dict (some clients do this)
        if isinstance(val, dict):
            val = val.get("number")
        # Now val can be "0x..." or int/str
        if isinstance(val, int):
            return val if val > 0 else None
        if isinstance(val, str):
            try:
                return int(val, 16) if val.startswith("0x") else int(val)
            except ValueError:
                return None

    # Accept raw hex string returned directly (defensive)
    if isinstance(resp, str):
        try:
            return int(resp, 16) if resp.startswith("0x") else int(resp)
        except ValueError:
            return None

    return None


class ApiResponseError(RuntimeError):
    pass


class GetLogAbiService:
    """
    Enhanced GetLog ABI Service - STREAMING DATA TRANSPORT
    ====================================================
    Dual provider coordination with streaming optimization and
    improved reliability and performance.
    """

    def __init__(self, config=None):
        """Initialize with enhanced configuration and streaming capabilities."""
        self.config = config if config is not None else get_config_manager()
        self.logger = logging.getLogger("dexswapx.services.getlog_abi_service")
        self.api_wrapper = None
        self.facade = None

        # print(f"[DEBUG] GetLogAbiService config_mgr type={type(self.config)}")

        self.logger = logging.getLogger("dexswapx.services.getlog_abi_service")
        self.logger.setLevel(logging.INFO)

        # Configuration reads use the unified `self.config`
        self.response_timeout = int(self.config.get("ga_response_timeout_sec", 45))
        self.retry_attempts = int(self.config.get("ga_max_retries", 3))
        self.circuit_breaker_threshold = int(self.config.get("ga_provider_failure_threshold", 5))

        # Initialize API components safely
        self._initialize_api_components_safe()

        # ✅ NEW: provider health + api stats
        # MISSING ATTRIBUTES INITIALIZATION - FIX for the specific error
        # Provider health tracking

        self._provider_errors = {"NN": 0, "AY": 0}
        self._last_health_check = {"NN": 0.0, "AY": 0.0}

        self._provider_health = {
            "NN": {"ok": True, "errors": 0, "last_error": None, "last_change": datetime.utcnow()},
            "AY": {"ok": True, "errors": 0, "last_error": None, "last_change": datetime.utcnow()},
        }
        self._api_stats = {
            "NN": {"calls": 0, "successes": 0, "failures": 0, "avg_response_time": 0.0},
            "AY": {"calls": 0, "successes": 0, "failures": 0, "avg_response_time": 0.0},
        }
        # Configuration from system config
        get_cfg = getattr(self.config, "get", None)
        if callable(get_cfg):
            self.response_timeout = int(self.config.get("ga_response_timeout_sec", 30) or 30)
            self.insert_chunk_size = int(self.config.get("ga_insert_chunk_size", 8000) or 8000)
        else:
            self.response_timeout = 30
            self.insert_chunk_size = 8000

        # Rely solely on the safe initializer; no optional wrappers path
        # _initialize_api_components_safe() will set up self.api_wrapper / facade if available.
        # If not available, direct HTTP calls are used by the service methods.
        self.api_wrapper = getattr(self, "api_wrapper", None)

        self.response_normalizer = ResponseNormalizer()

    @staticmethod
    def _to_hex_block(n: int) -> str:
        return hex(int(n))

    @staticmethod
    def _normalize_addresses(addresses: List[Any]) -> List[str]:
        """
        Accepts a list of items that may be strings or dicts like {"address": "..."}.
        Returns a clean list of hex address strings.
        """
        out: List[str] = []
        for a in addresses or []:
            if isinstance(a, dict):
                addr = a.get("address") or a.get("addr") or a.get("address_hex")
            else:
                addr = a
            if addr is None:
                continue
            addr = str(addr)
            if not addr.startswith("0x"):
                pass
            out.append(addr.lower())
        return out

    async def _post_json_with_timeout(
        self, url: str, payload: Dict[str, Any], headers: Dict[str, str]
    ) -> Dict[str, Any]:
        """
        Runs a blocking/sync HTTP POST helper in a thread so we can await it
        and apply asyncio.wait_for for timeouts on Python < 3.11.
        Assumes you already have a sync helper like self.http_post_json(url, headers, payload)
        or self.http._request("POST", url, json=payload, headers=headers) that returns a dict.
        """
        # Choose the sync function you actually have in your codebase.
        # Try self.http_post_json first; otherwise fall back to a generic
        # _request signature.
        if hasattr(self, "http_post_json"):

            def fn():
                return self.http_post_json(
                    url, payload, headers=headers
                )  # type: ignore[attr-defined]

        else:
            # Most of your debug logs look like "http.POST" / "http._request".
            # Adjust this call if your helper signature differs.
            def fn():
                return self.http._request(
                    "POST", url, params={}, json=payload, headers=headers
                )  # type: ignore[attr-defined]

        loop = asyncio.get_running_loop()
        return await asyncio.wait_for(
            loop.run_in_executor(None, fn),
            timeout=float(getattr(self, "response_timeout", 120)),
        )

    # =========================================================================
    # ENHANCED CHAIN TIP RETRIEVAL WITH VALIDATION
    # =========================================================================

    def _parse_chain_tip_response(self, response: Any) -> Optional[int]:
        """
        UPDATED: Parse chain tip response using centralized normalizer.
        """
        return self.response_normalizer.normalize_chain_tip_response(response)

    # inside class GetLogAbiService
    async def _with_timeout(self, maybe_awaitable, timeout_seconds: float):
        """
        Await `maybe_awaitable` with a timeout. If it's not awaitable,
        run it in a thread so we can still apply a timeout.
        """
        if asyncio.isfuture(maybe_awaitable) or asyncio.iscoroutine(maybe_awaitable):
            return await asyncio.wait_for(maybe_awaitable, timeout=timeout_seconds)
        # Fallback: value or sync fn result – wrap in to_thread
        return await asyncio.wait_for(
            asyncio.to_thread(lambda: maybe_awaitable), timeout=timeout_seconds
        )

    async def _get_nownodes_chain_tip_enhanced(self) -> Optional[int]:
        """Enhanced NOWNodes chain tip retrieval with comprehensive error handling."""
        try:
            if not self.api_wrapper or not hasattr(self.api_wrapper, "facade"):
                self.logger.error("❌ API wrapper/facade not initialized for NOWNodes")
                return None

            # Use the wrapper's get_chain_tip method directly
            try:
                # First try the wrapper's direct method
                if hasattr(self.api_wrapper, "get_chain_tip"):
                    block_result = await self.api_wrapper.get_chain_tip("NN")
                    # print(f" ------------------------  ")
                    # inside _get_nownodes_chain_tip_enhanced
                    if hasattr(block_result, "number"):
                        return int(block_result.number) if block_result.number else None
                    elif isinstance(block_result, dict):
                        if "result" in block_result:
                            block_data = block_result["result"]
                            # ✅ Handle plain string case
                            if isinstance(block_data, str):
                                return (
                                    int(block_data, 16)
                                    if block_data.startswith("0x")
                                    else int(block_data)
                                )
                            # Existing dict case
                            if isinstance(block_data, dict) and "number" in block_data:
                                return (
                                    int(block_data["number"], 16)
                                    if block_data["number"].startswith("0x")
                                    else int(block_data["number"])
                                )
                        elif "number" in block_result:
                            number = block_result["number"]
                            return (
                                int(number, 16)
                                if isinstance(number, str) and number.startswith("0x")
                                else int(number)
                            )

                self.logger.error("❌ No suitable method found for NOWNodes chain tip")
                return None

            except Exception as method_error:
                self.logger.error(f"❌ NOWNodes method call failed: {method_error}")
                return None

        except asyncio.TimeoutError:
            self.logger.error(f"❌ NOWNodes chain tip timeout after {self.response_timeout}s")
            return None
        except Exception as e:
            self.logger.error(f"❌ NOWNodes chain tip failed: {e}")
            return None

    async def _get_alchemy_chain_tip_enhanced(self) -> Optional[int]:
        """Enhanced Alchemy chain tip retrieval with comprehensive error handling."""
        try:
            if not self.api_wrapper or not hasattr(self.api_wrapper, "facade"):
                self.logger.error("❌ API wrapper/facade not initialized for Alchemy")
                return None

            # Use the wrapper's get_chain_tip method directly
            try:
                # First try the wrapper's direct method
                if hasattr(self.api_wrapper, "get_chain_tip"):
                    tip = await self.api_wrapper.get_chain_tip("AY")
                    if tip and tip > 0:
                        return tip

                # Fallback to facade method if available
                if hasattr(self.api_wrapper, "facade") and self.api_wrapper.facade:
                    facade = self.api_wrapper.facade

                    # Try eth_blockNumber if available
                    if hasattr(facade, "eth_blockNumber"):
                        response = await facade.eth_blockNumber()
                        if response:
                            if isinstance(response, str):
                                return (
                                    int(response, 16)
                                    if response.startswith("0x")
                                    else int(response)
                                )
                            elif isinstance(response, dict) and "result" in response:
                                result = response["result"]
                                return int(result, 16) if result.startswith("0x") else int(result)
                            else:
                                return int(response)

                    # Try call_rpc method as fallback
                    if hasattr(facade, "call_rpc"):
                        response = await facade.call_rpc("eth_blockNumber", [])
                        if response:
                            if isinstance(response, str):
                                return (
                                    int(response, 16)
                                    if response.startswith("0x")
                                    else int(response)
                                )
                            elif isinstance(response, dict) and "result" in response:
                                result = response["result"]
                                return int(result, 16) if result.startswith("0x") else int(result)

                self.logger.error("❌ No suitable method found for Alchemy chain tip")
                return None

            except Exception as method_error:
                self.logger.error(f"❌ Alchemy method call failed: {method_error}")
                return None

        except asyncio.TimeoutError:
            self.logger.error(f"❌ Alchemy chain tip timeout after {self.response_timeout}s")
            return None
        except Exception as e:
            self.logger.error(f"❌ Alchemy chain tip failed: {e}")
            return None

    # =========================================================================
    # STREAMING LOG FETCHING WITH OPTIMIZATION
    # =========================================================================

    async def fetch_logs_with_streaming_optimization(
        self, provider: str, addresses: List[str], from_block: int, to_block: int
    ) -> Optional[List[Dict[str, Any]]]:
        if not addresses or from_block > to_block:
            return []

        # print(f" $$$$$$$$$$$$$$$$$$$$$$  addresses {addresses}")
        start_time = time.perf_counter()

        try:
            # Check provider health first
            if not self.is_provider_healthy(provider):
                logger.debug(f"🚫 Provider {provider} marked as unhealthy, skipping")
                return None

            # Primary provider call with streaming optimization
            primary_result = await self._make_provider_call_optimized(
                provider, addresses, from_block, to_block
            )

            # Only attempt fallback if the fallback provider is actually
            # configured
            if primary_result is None:
                fallback_provider = "AY" if provider == "NN" else "NN"
                fallback_weight = self.ay_weight if fallback_provider == "AY" else self.nn_weight

                if fallback_weight > 0:
                    logger.warning(
                        f"🔄 Primary provider {provider} failed, trying fallback {fallback_provider}"
                    )
                    fallback_result = await self._make_provider_call_optimized(
                        fallback_provider, addresses, from_block, to_block
                    )

                    if fallback_result is not None:
                        self._update_provider_stats(
                            fallback_provider, True, time.perf_counter() - start_time
                        )
                        return fallback_result
                    else:
                        logger.error(
                            f"❌ Both providers failed for block range {from_block}-{to_block}"
                        )
                        return None
                else:
                    logger.info(
                        f"🚫 Fallback provider {fallback_provider} disabled (weight=0), returning None"
                    )
                    return None

            # Success with primary provider
            self._update_provider_stats(provider, True, time.perf_counter() - start_time)
            return primary_result

        except Exception as e:
            logger.error(f"❌ Streaming provider fetch failed for {provider}: {e}")
            self._update_provider_stats(provider, False, time.perf_counter() - start_time)
            return None

    async def _make_provider_call_optimized(
        self, provider: str, addresses: List[str], from_block: int, to_block: int
    ) -> Optional[List[Dict[str, Any]]]:
        """
        ENHANCED: Make individual provider call with streaming optimization.

        Optimized for memory efficiency and performance.
        """
        try:

            # ✅ FIXED: Prevent addresses from being converted to character lists
            normalized_addresses = []
            for a in addresses or []:
                if isinstance(a, dict) and "address" in a:
                    addr = a["address"]
                elif isinstance(a, str):
                    addr = a
                elif isinstance(a, (list, tuple)):
                    # Join back if it was split into chars
                    addr = "".join(str(x) for x in a)
                else:
                    addr = str(a) if a else ""

                if addr and addr.strip():
                    normalized_addresses.append(addr.strip())

            # DEBUG: Log the addresses we're processing
            self.logger.debug(f"Processing addresses for {provider}: {normalized_addresses}")

            if provider == "NN":
                return await self._call_nownodes_getlogs_optimized(
                    normalized_addresses, from_block, to_block
                )
            elif provider == "AY":
                return await self._call_alchemy_getlogs_optimized(
                    normalized_addresses, from_block, to_block
                )
            else:
                logger.error(f"❌ Unknown provider: {provider}")
                return None

        except asyncio.TimeoutError:
            logger.warning(
                f"⏰ Timeout calling provider {provider} for blocks {from_block}-{to_block}"
            )
            self._mark_provider_error(provider)
            return None
        except Exception as e:
            logger.error(
                f"❌ Provider {provider} call failed for blocks {from_block}-{to_block}: {e}"
            )
            self._mark_provider_error(provider)
            return None

    # =========================================================================
    # STREAMING DATA PROCESSING OPTIMIZATION
    # =========================================================================

    def deduplicate_logs_streaming(self, logs: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
        """
        ENHANCED: Remove duplicate logs with streaming optimization.

        Optimized for memory efficiency and performance.
        """
        if not logs:
            return []

        try:
            seen_keys = set()
            unique_logs = []

            for log_entry in logs:
                if not isinstance(log_entry, dict):
                    continue

                # Create efficient deduplication key
                tx_hash = log_entry.get("transactionHash", "")
                log_index = log_entry.get("logIndex", "")

                if not tx_hash or not log_index:
                    continue

                # Use tuple for efficient hashing
                dedup_key = (tx_hash, log_index)

                if dedup_key not in seen_keys:
                    seen_keys.add(dedup_key)
                    unique_logs.append(log_entry)

            removed_count = len(logs) - len(unique_logs)
            if removed_count > 0:
                logger.debug(
                    f"🔄 Removed {removed_count} duplicate logs ({len(unique_logs)} unique)"
                )

            return unique_logs

        except Exception as e:
            logger.error(f"❌ Log deduplication failed: {e}")
            return logs  # Return original logs if deduplication fails

    def convert_log_to_db_tuple_optimized(
        self, log_entry: Dict[str, Any], session_id_bytes: bytes
    ) -> Optional[Tuple]:
        """
        ENHANCED: Convert API log entry to database tuple with streaming optimization.

        Optimized for minimal memory usage and faster conversion.
        """
        if not log_entry or not isinstance(log_entry, dict):
            return None

        try:
            # Fast field extraction with early validation
            block_number = log_entry.get("blockNumber", "0x0")
            address = log_entry.get("address", "")
            tx_hash = log_entry.get("transactionHash", "")

            # Early validation for critical fields
            if not block_number or not address or not tx_hash:
                return None

            # Optimized hex conversion with error handling
            try:
                block_number_int = (
                    int(block_number, 16) if block_number.startswith("0x") else int(block_number)
                )
                if block_number_int <= 0:
                    return None
            except (ValueError, TypeError):
                return None

            try:
                log_index = log_entry.get("logIndex", "0x0")
                log_index_int = int(log_index, 16) if log_index.startswith("0x") else int(log_index)
            except (ValueError, TypeError):
                log_index_int = 0

            # Process other fields
            data = log_entry.get("data", "")
            topics = log_entry.get("topics", [])
            removed = log_entry.get("removed", False)
            removed_int = 1 if removed else 0

            # Optimized hex to bytes conversion
            address_bytes = self._hex_to_bytes_20_optimized(address)
            data_bytes = self._hex_to_bytes_optimized(data)
            topic0 = self._hex_to_bytes_32_optimized(topics[0] if len(topics) > 0 else None)
            topic1 = self._hex_to_bytes_32_optimized(topics[1] if len(topics) > 1 else None)
            topic2 = self._hex_to_bytes_32_optimized(topics[2] if len(topics) > 2 else None)
            topic3 = self._hex_to_bytes_32_optimized(topics[3] if len(topics) > 3 else None)

            # Final validation
            if not address_bytes:
                return None

            return (
                block_number_int,  # GtlBlockNumber
                address_bytes,  # GtlAddress
                data_bytes,  # GtlData
                session_id_bytes,  # GtlSessionId
                topic0,
                topic1,
                topic2,
                topic3,  # Topics
                tx_hash,  # GtlTxHash
                log_index_int,  # GtlLogIndex
                removed_int,  # GtlRemoved
            )

        except Exception as e:
            logger.debug(f"Log conversion failed: {e}")
            return None

    # =========================================================================
    # OPTIMIZED HEX CONVERSION UTILITIES
    # =========================================================================

    @staticmethod
    def _hex_to_bytes_optimized(hex_str: Optional[str]) -> bytes:
        """ENHANCED: Optimized hex string to bytes conversion."""
        if not hex_str:
            return b""

        # Remove 0x prefix efficiently
        if hex_str.startswith("0x"):
            hex_str = hex_str[2:]

        if not hex_str:
            return b""

        try:
            return bytes.fromhex(hex_str)
        except ValueError:
            return b""

    @staticmethod
    def _hex_to_bytes_20_optimized(hex_str: Optional[str]) -> bytes:
        """ENHANCED: Optimized hex string to 20-byte address conversion."""
        if not hex_str:
            return b"\x00" * 20

        # Remove 0x prefix efficiently
        if hex_str.startswith("0x"):
            hex_str = hex_str[2:]

        try:
            b = bytes.fromhex(hex_str)
            if len(b) < 20:
                return b"\x00" * (20 - len(b)) + b
            return b[-20:]  # Take last 20 bytes
        except ValueError:
            return b"\x00" * 20

    @staticmethod
    def _hex_to_bytes_32_optimized(hex_str: Optional[str]) -> Optional[bytes]:
        """ENHANCED: Optimized hex string to 32-byte topic conversion."""
        if not hex_str:
            return None  # NULL in database

        # Remove 0x prefix efficiently
        if hex_str.startswith("0x"):
            hex_str = hex_str[2:]

        try:
            b = bytes.fromhex(hex_str)
            if len(b) < 32:
                return b"\x00" * (32 - len(b)) + b
            return b[-32:]  # Take last 32 bytes
        except ValueError:
            return None

    # =========================================================================
    # PROVIDER HEALTH MANAGEMENT
    # =========================================================================

    # inside GetLogAbiService
    def is_provider_healthy(self, provider: str) -> bool:
        info = self._provider_health.get(provider)
        return bool(info and info.get("ok") is True)

    def mark_provider_unhealthy(self, provider: str) -> None:
        """Mark provider as unhealthy."""
        self._provider_health[provider] = False
        self._mark_provider_error(provider)

    def mark_provider_healthy(self, provider: str) -> None:
        """Mark provider as healthy and reset error count."""
        self._provider_health[provider] = True
        self._provider_errors[provider] = 0

    def _mark_provider_error(self, provider: str) -> None:
        """Mark provider error and update circuit breaker."""
        self._provider_errors[provider] = self._provider_errors.get(provider, 0) + 1
        self._last_health_check[provider] = time.time()

        if self._provider_errors[provider] >= self.circuit_breaker_threshold:
            logger.warning(
                f"🔴 Provider {provider} circuit breaker opened due to {self._provider_errors[provider]} errors"
            )
            self._provider_health[provider] = False

    def _update_provider_stats(self, provider: str, success: bool, elapsed: float) -> None:
        # Update both the direct provider stats and the per_provider nested structure
        # Direct provider access
        s = self._api_stats.setdefault(
            provider, {"calls": 0, "successes": 0, "failures": 0, "avg_response_time": 0.0}
        )
        s["calls"] += 1
        if success:
            s["successes"] += 1
        else:
            s["failures"] += 1
        # simple running average
        n = s["calls"]
        s["avg_response_time"] = ((s["avg_response_time"] * (n - 1)) + elapsed) / n

        # Update per_provider nested structure if it exists
        if "per_provider" in self._api_stats and provider in self._api_stats["per_provider"]:
            pp = self._api_stats["per_provider"][provider]
            pp["requests"] = pp.get("requests", 0) + 1
            pp["last_request_at"] = datetime.utcnow()
            if not success:
                pp["errors"] = pp.get("errors", 0) + 1

    def get_provider_stats(self) -> Dict[str, Any]:
        """Get current provider performance statistics."""
        return {
            "health": dict(self._provider_health),
            "errors": dict(self._provider_errors),
            "stats": dict(self._api_stats),
        }

    # =========================================================================
    # LEGACY COMPATIBILITY METHODS
    # =========================================================================

    async def fetch_logs_from_provider(
        self, provider: str, addresses: List[str], from_block: int, to_block: int
    ) -> Optional[List[Dict[str, Any]]]:
        """Legacy compatibility method - delegates to optimized implementation."""
        return await self.fetch_logs_with_streaming_optimization(
            provider, addresses, from_block, to_block
        )

    def convert_log_to_tuple(
        self, log_entry: Dict[str, Any], session_id_bytes: bytes
    ) -> Optional[Tuple]:
        """Legacy compatibility method - delegates to optimized implementation."""
        return self.convert_log_to_db_tuple_optimized(log_entry, session_id_bytes)

    def deduplicate_logs(self, logs: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
        """Legacy compatibility method - delegates to optimized implementation."""
        return self.deduplicate_logs_streaming(logs)

    def _bump_api_stats(self, provider: str, ok: bool, calls: int = 1):
        # Ensure per_provider structure exists
        if "per_provider" not in self._api_stats:
            self._api_stats["per_provider"] = {}

        # provider-safe guard
        if provider not in self._api_stats["per_provider"]:
            self._api_stats["per_provider"][provider] = {
                "requests": 0,
                "errors": 0,
                "last_request_at": None,
            }

        # Ensure global stats exist
        if "requests" not in self._api_stats:
            self._api_stats["requests"] = 0
        if "errors" not in self._api_stats:
            self._api_stats["errors"] = 0

        # global
        self._api_stats["requests"] += calls
        # per-provider
        self._api_stats["per_provider"][provider]["requests"] += calls
        self._api_stats["per_provider"][provider]["last_request_at"] = datetime.utcnow()
        if not ok:
            self._api_stats["errors"] += 1
            self._api_stats["per_provider"][provider]["errors"] += 1

    def _record_provider_error(self, provider: str, err: Exception | str):
        # provider-safe guard
        if provider not in self._provider_health:
            self._provider_health[provider] = {
                "ok": True,
                "errors": 0,
                "last_error": None,
                "last_change": datetime.utcnow(),
            }
        self._provider_health[provider]["ok"] = False
        self._provider_health[provider]["errors"] += 1
        self._provider_health[provider]["last_error"] = str(err)
        self._provider_health[provider]["last_change"] = datetime.utcnow()

    def _record_provider_ok(self, provider: str):
        # if previously degraded, mark it healthy again
        if provider not in self._provider_health:
            self._provider_health[provider] = {
                "ok": True,
                "errors": 0,
                "last_error": None,
                "last_change": datetime.utcnow(),
            }
        if not self._provider_health[provider]["ok"]:
            self._provider_health[provider]["ok"] = True
            self._provider_health[provider]["last_change"] = datetime.utcnow()

    async def fetch_logs_streaming(
        self, provider: str, addresses: List[str], from_block: int, to_block: int
    ) -> List[Dict[str, Any]]:
        """
        STREAMLINED: Fetch logs from provider with minimal processing.

        Returns raw logs directly from provider with minimal validation.
        """
        try:
            if provider == "NN":
                return await self._fetch_nownodes_logs(addresses, from_block, to_block)
            else:
                self.logger.warning(f"Unknown provider: {provider}")
                return []

        except Exception as e:
            self.logger.error(f"❌ Log fetch failed for {provider}: {e}")
            self._record_provider_error(provider, e)
            return []

    async def _ensure_provider_abis_processed(self):
        """Optional ABI processing - can be skipped for core slot functionality."""
        try:
            # Get addresses for this provider only
            addresses = self.crud.get_provider_addresses(self.provider, limit=100)

            if not addresses:
                self.logger.info("No addresses found for ABI processing")
                return

            # Process a small batch to avoid blocking slot processing
            batch_size = min(10, len(addresses))
            for i in range(0, batch_size):
                address = addresses[i]
                try:
                    # Check if ABI already exists
                    if not self.crud.check_abi_exists(address):
                        # Insert placeholder to avoid repeated processing
                        self.crud.insert_placeholder_abi(address)
                except Exception as e:
                    self.logger.debug(f"ABI processing failed for {address}: {e}")

            self.logger.info(f"Processed ABIs for {batch_size} addresses")

        except Exception as e:
            self.logger.warning(f"ABI processing failed: {e}")
            # Don't raise - ABI processing is optional

    async def _prefetch_wps_abis_etherscan(self):
        """
        Etherscan-only ABI prefetch for WPS addresses.
        Writes to ContractABIs via CRUD. No side-effects elsewhere.
        """
        # 1) candidate addresses
        try:
            addresses = self.crud.select_all_wps_addresses() or []
        except Exception as e:
            self.logger.error(f"ABI prefetch: failed to load WPS addresses: {e}")
            return

        if not addresses:
            self.logger.info("ABI prefetch (Etherscan): no candidate WPS addresses.")
            return

        batch_size = int(getattr(self, "et_abi_batch_size", 50) or 50)
        delay_ms = float(getattr(self, "et_abi_batch_delay_ms", 0.0) or 0.0)
        pause_s = delay_ms / 1000.0 if delay_ms > 1.0 else delay_ms

        saved = 0
        checked = 0
        self.logger.info(
            f"ABI prefetch: {len(addresses)} addrs, batch={batch_size}, pause={pause_s}s"
        )

        for i in range(0, len(addresses), batch_size):
            batch = addresses[i : i + batch_size]

            for addr in batch:
                checked += 1
                try:
                    a = (addr or "").strip().lower()
                    if not a.startswith("0x") or len(a) != 42:
                        continue

                    # Your existing service method that hits Etherscan
                    if not hasattr(self, "fetch_contract_abi_etherscan"):
                        self.logger.error("fetch_contract_abi_etherscan() not found on service")
                        return
                    res = await self.fetch_contract_abi_etherscan(a)

                    abi_json = res.get("abi_json") if isinstance(res, dict) else res
                    source = (
                        res.get("source") if isinstance(res, dict) else "etherscan"
                    ) or "etherscan"
                    verified = bool(res.get("is_verified")) if isinstance(res, dict) else False

                    if not isinstance(abi_json, str) or not abi_json.strip():
                        continue
                    if not abi_json.lstrip().startswith("["):
                        # avoid storing Etherscan error strings
                        continue
                    try:
                        json.loads(abi_json)
                    except Exception:
                        continue

                    # Upsert using whatever CRUD you already have
                    if hasattr(self.crud, "upsert_contract_abi_versioned"):
                        self.crud.upsert_contract_abi_versioned(a, abi_json, source, verified)
                    elif hasattr(self.crud, "upsert_contract_abi"):
                        # signature: (address, abi_json, verified,
                        # source="etherscan")
                        self.crud.upsert_contract_abi(a, abi_json, verified, source)
                    elif hasattr(self.crud, "insert_contract_abi"):
                        self.crud.insert_contract_abi(a, abi_json, source=source)
                    else:
                        self.logger.error("No CRUD method to persist ABI")
                        return

                    saved += 1

                except Exception as e:
                    self.logger.warning(f"ABI prefetch: {a} failed: {e}")

            if pause_s > 0:
                await asyncio.sleep(pause_s)

        self.logger.info(
            f"ABI prefetch done: saved={saved}, checked={checked}, total={len(addresses)}"
        )

    async def _ensure_all_abis_processed(self):
        """Always fetch ABIs fresh from Etherscan and insert/update as needed."""
        self.logger.info("🔍 Processing ABIs for all addresses...")

        # 1. Get all addresses from CRUD
        addresses = self.crud.get_all_addresses()
        self.logger.info(f"📊 Found {len(addresses)} addresses for ABI processing")

        for addr in addresses:
            try:
                abi_json = await self.service.fetch_abi_from_etherscan(addr)
                if not abi_json:
                    self.logger.warning(f"⚠️ No ABI data for {addr}, skipping")
                    continue

                # 2. Persist ABI: add if new, replace if newer, skip if same
                updated = self.crud.upsert_contract_abi(addr, abi_json)
                if updated:
                    self.logger.info(f"✅ ABI stored/updated for {addr}")
                else:
                    self.logger.debug(f"⏭️ ABI unchanged for {addr}")

            except Exception as e:
                self.logger.error(f"❌ Failed ABI processing for {addr}: {e}")

    async def _fetch_nownodes_logs(
        self, addresses: List[str], from_block: int, to_block: int
    ) -> List[Dict[str, Any]]:
        """STREAMLINED: Fetch logs from NOWNodes with minimal processing."""
        try:
            if not self.api_wrapper or not self.api_wrapper.facade:
                return []

            # Get NOWNodes adapter
            nownodes_adapter = None
            if hasattr(self.api_wrapper.facade, "_adapters"):
                nownodes_adapter = self.api_wrapper.facade._adapters.get("nownodes")

            if not nownodes_adapter:
                return []

            # Minimal address cleaning - just ensure 0x prefix
            clean_addrs = []
            for addr in addresses:
                if isinstance(addr, str) and addr.strip():
                    addr = addr.strip().lower()
                    if not addr.startswith("0x"):
                        addr = "0x" + addr
                    clean_addrs.append(addr)

            if not clean_addrs:
                return []

            # Prepare RPC payload
            address_field = clean_addrs[0] if len(clean_addrs) == 1 else clean_addrs
            payload = {
                "jsonrpc": "2.0",
                "id": 1,
                "method": "eth_getLogs",
                "params": [
                    {
                        "fromBlock": f"0x{int(from_block):x}",
                        "toBlock": f"0x{int(to_block):x}",
                        "address": address_field,
                    }
                ],
            }

            # print(f"[DEBUG] NOWNodes payload: {payload}")

            # Make HTTP request
            http = nownodes_adapter.http
            request_call = http._request("POST", "", params=None, json=payload, headers=None)

            if hasattr(request_call, "__await__"):
                response = await asyncio.wait_for(request_call, timeout=self.response_timeout)
            else:
                response = request_call

            # print(f"[DEBUG] NOWNodes response: {response}")

            # Return logs directly from result with minimal validation
            if response and isinstance(response, dict) and "result" in response:
                logs = response.get("result", [])
                if isinstance(logs, list):
                    self.logger.info(f"📊 Fetched {len(logs)} logs from NOWNodes")
                    self._record_provider_ok("NN")
                    return logs

            return []

        except Exception as e:
            self.logger.error(f"NOWNodes logs fetch failed: {e}")
            self._record_provider_error("NN", e)
            return []

    async def fetch_abi_from_etherscan(self, address: str) -> Optional[dict]:
        """Fetch ABI JSON from Etherscan for a given address."""
        api_key = self.config.get("et_api_key")
        base_url = self.config.get("et_api_base_url", "https://api.etherscan.io/v2/api")
        chain_id = self.config.get("gb_chain_number", "146")

        url = f"{base_url}?chainid={chain_id}&module=contract&action=getabi&address={address}&apikey={api_key}"
        print(f"-------------- url {url}")
        try:
            response = await self._with_timeout(
                self.api_wrapper.ahttp_get_json(url), self.response_timeout  # async variant
            )

            if response and "result" in response:
                return response["result"]
            return None
        except Exception as e:
            self.logger.error(f"❌ Etherscan ABI fetch failed for {address}: {e}")
            return None

    # Add this method to GetLogAbiService class in getlog_abi_service.py
    def _validate_provider_configuration(self) -> Dict[str, Any]:
        """
        Validate provider configuration completeness.

        Returns:
            Dict with validation results and missing configurations
        """
        validation_result = {"valid": True, "errors": [], "warnings": [], "providers_available": []}

        # NOWNodes validation - STRICTER VALIDATION
        nn_config = {
            "base_url": self.config.get("nn_api_base_url", ""),
            "api_key": self.config.get("nn_api_key", ""),
            "timeout": self.config.get("nn_timeout_ms", ""),
        }

        if all(nn_config.values()) and nn_config["timeout"] != "None":
            validation_result["providers_available"].append("NN")
            self.logger.debug("NOWNodes configuration: VALID")
        else:
            missing_nn = [k for k, v in nn_config.items() if not v or v == "None"]
            validation_result["errors"].append(f"NOWNodes incomplete: missing {missing_nn}")
            self.logger.error(f"NOWNodes configuration incomplete: {missing_nn}")

        # Alchemy validation - STRICTER VALIDATION
        ay_config = {
            "base_url": self.config.get("ay_api_base_url", ""),
            "api_key": self.config.get("ay_api_key", ""),
            "timeout": self.config.get("ay_timeout_ms", ""),
        }

        if all(ay_config.values()) and ay_config["timeout"] != "None":
            validation_result["providers_available"].append("AY")
            self.logger.debug("Alchemy configuration: VALID")
        else:
            missing_ay = [k for k, v in ay_config.items() if not v or v == "None"]
            validation_result["errors"].append(f"Alchemy incomplete: missing {missing_ay}")
            self.logger.error(f"Alchemy configuration incomplete: {missing_ay}")

        # Etherscan validation - STRICTER VALIDATION
        ex_config = {
            "base_url": self.config.get("et_api_base_url", ""),
            "api_key": self.config.get("et_api_key", ""),
            "chain_id": self.config.get("gb_chain_number", ""),
        }

        if all(ex_config.values()):
            validation_result["providers_available"].append("EX")
            self.logger.debug("Etherscan configuration: VALID")
        else:
            missing_ex = [k for k, v in ex_config.items() if not v]
            validation_result["errors"].append(f"Etherscan incomplete: missing {missing_ex}")
            self.logger.error(f"Etherscan configuration incomplete: {missing_ex}")

        # Check if at least one blockchain provider is available
        blockchain_providers = [
            p for p in validation_result["providers_available"] if p in ["NN", "AY"]
        ]
        if not blockchain_providers:
            validation_result["valid"] = False
            validation_result["errors"].append("No blockchain providers (NN/AY) configured")
            self.logger.error("CRITICAL: No blockchain providers available")

        # Check if Etherscan is missing (for first test)
        if "EX" not in validation_result["providers_available"]:
            validation_result["valid"] = False
            validation_result["errors"].append("Etherscan configuration missing")
            self.logger.error("CRITICAL: Etherscan configuration missing")

        return validation_result

    def _initialize_api_components_safe(self):
        """ENHANCED: Safe API component initialization with validation."""
        try:
            # Validate configuration first
            validation = self._validate_provider_configuration()

            if not validation["valid"]:
                self.logger.error("Provider configuration validation failed:")
                for error in validation["errors"]:
                    self.logger.error(f"  ERROR: {error}")
                for warning in validation["warnings"]:
                    self.logger.warning(f"  WARNING: {warning}")

                # Set components to None if validation fails
                self.api_wrapper = None
                self.facade = None
                return

            # Log available providers
            if validation["providers_available"]:
                self.logger.info(
                    f"Available providers: {', '.join(validation['providers_available'])}"
                )

            try:
                from dexswapx.api.wrapper import ApiWrapper
            except ImportError as e:
                self.logger.warning(f"❌ API wrapper import failed: {e}")
                self.api_wrapper = None
                self.facade = None
                return

            try:
                self.api_wrapper = ApiWrapper.from_config(cfg=self.config, logger=self.logger)
                if self.api_wrapper and hasattr(self.api_wrapper, "facade"):
                    self.facade = self.api_wrapper.facade
                    self.logger.info("✅ API facade initialized successfully")
                else:
                    self.logger.warning("⚠️ API wrapper created but no facade available")
                    self.facade = None
            except Exception as wrapper_error:
                self.logger.warning(f"⚠️ API wrapper creation failed: {wrapper_error}")
                self.api_wrapper = None
                self.facade = None

        except Exception as e:
            self.logger.error(f"❌ API initialization failed: {e}")
            self.api_wrapper = None
            self.facade = None

    async def get_chain_tip_safe(self, provider: str) -> Optional[int]:
        """
        UPDATED: Get chain tip using centralized response normalization.
        """
        if provider not in ["NN", "AY"]:
            self.logger.error(f"Invalid provider: {provider}")
            return None

        start_time = time.time()

        try:
            if (
                not self.api_wrapper
                or not hasattr(self.api_wrapper, "facade")
                or not self.api_wrapper.facade
            ):
                self.logger.error(f"API wrapper/facade not available for {provider}")
                return None

            facade = self.api_wrapper.facade
            self.logger.debug(f"Getting chain tip from {provider} using get_block")

            # Skip if provider isn't attached
            adapters = getattr(facade, "_adapters", {}) or {}
            provider_map = {"NN": "nownodes", "AY": "alchemy"}

            if provider in provider_map and provider_map[provider] not in adapters:
                self.logger.warning(f"{provider} not configured/attached; skipping chain tip fetch")
                return None

            # Get block response
            try:
                self.logger.debug(f"Calling facade.get_block('latest') for {provider}")
                block_result = facade.get_block("latest")
                self.logger.debug(f"Block response for {provider}: {block_result}")

                if not block_result:
                    self.logger.error(f"No block response from {provider}")
                    return None

            except Exception as e:
                self.logger.error(f"facade.get_block failed for {provider}: {e}")
                return None

            # Use centralized response normalization
            chain_tip = self.response_normalizer.normalize_chain_tip_response(block_result)

            if chain_tip is None:
                self.logger.error(f"Could not extract block number from {provider} response")
                self.logger.error(f"Raw response: {block_result}")
                return None

            return chain_tip

        except Exception as e:
            elapsed = time.time() - start_time
            self.logger.error(f"{provider} chain tip failed after {elapsed:.2f}s: {e}")
            return None

    async def _call_nownodes_getlogs_optimized(
        self, addresses: List[str], from_block: int, to_block: int
    ) -> Optional[List[Dict[str, Any]]]:
        """
        UPDATED: NOWNodes getLogs using centralized response normalization.
        """
        # print(f"*******************  addresses {addresses}")
        try:
            # print(f"[DEBUG] NOWNodes call with addresses: {addresses}")

            if not self.api_wrapper or not hasattr(self.api_wrapper, "facade"):
                print("[DEBUG] API wrapper/facade not initialized for NOWNodes")
                return None

            nownodes_adapter = (
                self.api_wrapper.facade._adapters.get("nownodes")
                if self.api_wrapper and self.api_wrapper.facade
                else None
            )
            if not nownodes_adapter:
                print("[DEBUG] NOWNodes adapter not available")
                return None

            http = nownodes_adapter.http

            # Address normalization
            clean_addrs = []
            for a in addresses:
                if isinstance(a, dict):
                    addr = a.get("address", "")
                elif isinstance(a, str):
                    addr = a
                elif isinstance(a, (list, tuple)):
                    addr = "".join(str(x) for x in a)
                else:
                    addr = str(a) if a else ""

                if addr and isinstance(addr, str) and addr.strip():
                    addr = addr.strip().lower()
                    if not addr.startswith("0x"):
                        addr = "0x" + addr
                    clean_addrs.append(addr)

            # print(f" #############  clean {clean_addrs}")
            if not clean_addrs:
                self.logger.debug("No clean addresses for NOWNodes call; returning empty list")
                return []

            address_field = clean_addrs[0] if len(clean_addrs) == 1 else clean_addrs
            # print(f"[DEBUG] Final address_field: {address_field} from_block {int(from_block)} to {int(to_block)}")

            payload = {
                "jsonrpc": "2.0",
                "id": 1,
                "method": "eth_getLogs",
                "params": [
                    {
                        "fromBlock": f"0x{int(from_block):x}",
                        "toBlock": f"0x{int(to_block):x}",
                        "address": address_field,
                        "topics": [],
                    }
                ],
            }

            # print(f"[DEBUG]@@@@@@@@@@@@@@@@@@@@ NOWNodes payload: {payload}")

            # Make HTTP request
            request_call = http._request("POST", "", params=None, json=payload, headers=None)

            if hasattr(request_call, "__await__"):
                resp = await asyncio.wait_for(request_call, timeout=self.response_timeout)
            else:
                import asyncio

                loop = asyncio.get_event_loop()
                resp = await asyncio.wait_for(
                    loop.run_in_executor(None, lambda: request_call), timeout=self.response_timeout
                )

            # print(f"[DEBUG] NOWNodes rsponse: {resp}")

            # Use centralized response normalization

            logs = self.response_normalizer.normalize_logs_response(resp)
            self.logger.info(
                f"🛰 Data returned NN from {from_block} to {to_block} {addresses} logs {len(logs)}"
            )
            return logs

        except Exception as e:
            # print(f"[DEBUG] NOWNodes getLogs exception: {e}")
            self.logger.error(f"NOWNodes getLogs call failed: {e}")
            return None

    async def _call_alchemy_getlogs_optimized(
        self, addresses: List[str], from_block: int, to_block: int
    ) -> Optional[List[Dict[str, Any]]]:
        """
        UPDATED: Alchemy getLogs using centralized response normalization.
        """
        try:
            if not self.api_wrapper or not hasattr(self.api_wrapper, "facade"):
                self.logger.error("API wrapper/facade not initialized for Alchemy")
                return None

            alchemy_adapter = (
                self.api_wrapper.facade._adapters.get("alchemy")
                if self.api_wrapper and self.api_wrapper.facade
                else None
            )
            if not alchemy_adapter:
                self.logger.error("Alchemy adapter not available")
                return None

            http = alchemy_adapter.http

            # Address normalization
            clean_addrs = []
            for a in addresses:
                if isinstance(a, dict):
                    addr = a.get("address", "")
                elif isinstance(a, str):
                    addr = a
                elif isinstance(a, (list, tuple)):
                    addr = "".join(str(x) for x in a)
                else:
                    addr = str(a) if a else ""

                if addr and isinstance(addr, str) and addr.strip():
                    addr = addr.strip().lower()
                    if not addr.startswith("0x"):
                        addr = "0x" + addr
                    clean_addrs.append(addr)

            if not clean_addrs:
                self.logger.debug("No clean addresses for Alchemy call; returning empty list")
                return []

            address_field = clean_addrs[0] if len(clean_addrs) == 1 else clean_addrs

            # self.logger.debug(f"Processed addresses: {address_field}")
            payload = {
                "jsonrpc": "2.0",
                "id": 1,
                "method": "eth_getLogs",
                "params": [
                    {
                        "fromBlock": f"0x{int(from_block):x}",
                        "toBlock": f"0x{int(to_block):x}",
                        "address": address_field,
                        "topics": [],
                    }
                ],
            }

            # Make HTTP request
            request_call = http._request("POST", "", params=None, json=payload, headers=None)

            if hasattr(request_call, "__await__"):
                resp = await asyncio.wait_for(request_call, timeout=self.response_timeout)
            else:
                import asyncio

                loop = asyncio.get_event_loop()
                resp = await asyncio.wait_for(
                    loop.run_in_executor(None, lambda: request_call), timeout=self.response_timeout
                )

            # Use centralized response normalization
            logs = self.response_normalizer.normalize_logs_response(resp)
            return logs

        except Exception as e:
            self.logger.error(f"Alchemy getLogs call failed: {e}")
            return None

    async def fetch_contract_abi(self, address: str) -> Optional[Dict[str, Any]]:
        """
        Main ABI fetching method - delegates to Etherscan.

        Returns:
            Dict with abi_json, source, is_verified fields or None
        """
        # print(f"$$$$$$$$$$$$$$$$$$$$$$$$$$   address  {address}")
        if not address:
            return None

        # print(f"####@@@@@@   address  {address}")
        # Delegate to Etherscan method
        return await self.fetch_contract_abi_etherscan(address)

    # Find this method in src/dexswapx/services/getlog_abi_service.py
    # and replace the entire method with this fixed version:

    # inside GetLogAbiService
    # inside class GetLogAbiService

    async def fetch_contract_abi_etherscan(self, address: str) -> dict:
        """
        Fetch ABI for `address` using ONLY SystemConfig values and return:
        {"abi_json": <raw string>, "source": "etherscan", "is_verified": <bool>}
        """
        # 1) Read SystemConfig from the service (no facade.cfg usage)
        cfg = getattr(self, "config", None) or getattr(self, "cfg", None)
        if cfg is None or not hasattr(cfg, "get"):
            raise RuntimeError("Service missing config manager; cannot read SystemConfig")

        base_url = cfg.get("et_api_base_url")
        api_key = cfg.get("et_api_key")
        chain_id = cfg.get("gb_chain_number")

        if not base_url or not api_key or not chain_id:
            raise RuntimeError(
                "Missing SystemConfig: et_api_base_url, et_api_key, or gb_chain_number"
            )

        # 2) Get the Etherscan adapter directly (no facade.get_contract_abi)
        facade = getattr(self, "facade", None) or getattr(self, "api", None)
        if facade is None:
            aw = getattr(self, "api_wrapper", None)
            if aw is not None:
                facade = getattr(aw, "facade", None)
        if facade is None or not hasattr(facade, "_adapters"):
            raise RuntimeError("API facade not available on service")

        ex = facade._adapters.get("etherscan")
        if ex is None:
            raise RuntimeError("Etherscan adapter not attached")

        # 3) Call adapter with explicit SystemConfig values (no guessing)
        abi_json = await ex.get_contract_abi(
            address,
            base_url=base_url,
            api_key=api_key,
            chain_id=str(chain_id),
        )

        is_verified = isinstance(abi_json, str) and abi_json.lstrip().startswith("[")
        return {"abi_json": abi_json or "", "source": "etherscan", "is_verified": is_verified}


class ResponseNormalizer:
    """Centralized API response normalization for all providers."""

    @staticmethod
    def normalize_chain_tip_response(response: Any) -> Optional[int]:
        """
        Normalize chain tip response from any provider format.

        Args:
            response: Raw provider response

        Returns:
            Chain tip as integer or None if invalid
        """
        if response is None:
            return None

        try:
            # Handle Block-like objects
            if hasattr(response, "number"):
                return int(response.number) if response.number else None

            # Handle dict responses (JSON-RPC)
            if isinstance(response, dict):
                # Check for 'result' field first
                if "result" in response:
                    result = response["result"]
                    if isinstance(result, dict) and "number" in result:
                        # Nested result with number field
                        number = result["number"]
                    else:
                        # Direct result value
                        number = result
                elif "number" in response:
                    # Direct number field
                    number = response["number"]
                else:
                    return None

                # Convert number to int
                if isinstance(number, int):
                    return number if number > 0 else None
                elif isinstance(number, str):
                    if number.startswith("0x"):
                        return int(number, 16)
                    else:
                        return int(number)
                else:
                    return None

            # Handle string responses
            if isinstance(response, str):
                if response.startswith("0x"):
                    return int(response, 16)
                else:
                    return int(response)

            # Handle direct integer responses
            if isinstance(response, int):
                return response if response > 0 else None

            # Try to convert anything else to int
            return int(response) if response else None

        except (ValueError, TypeError, AttributeError):
            return None

    @staticmethod
    def normalize_logs_response(response: Any) -> List[Dict[str, Any]]:
        """
        Normalize logs response from any provider format.

        Args:
            response: Raw provider response

        Returns:
            List of log dictionaries (empty if invalid)
        """
        if response is None:
            return []

        try:
            # Handle direct list responses
            if isinstance(response, list):
                return [log for log in response if isinstance(log, dict)]

            # Handle dict responses with result field
            if isinstance(response, dict):
                if "result" in response:
                    result = response["result"]
                    if isinstance(result, list):
                        return [log for log in result if isinstance(log, dict)]
                    else:
                        return []
                elif "logs" in response:
                    logs = response["logs"]
                    if isinstance(logs, list):
                        return [log for log in logs if isinstance(log, dict)]
                    else:
                        return []
                else:
                    return []

            # Handle any other iterable
            if hasattr(response, "__iter__") and not isinstance(response, (str, bytes)):
                return [log for log in response if isinstance(log, dict)]

            return []

        except (TypeError, AttributeError):
            return []

    @staticmethod
    def normalize_error_response(response: Any) -> Optional[str]:
        """
        Extract error message from any provider error format.

        Args:
            response: Raw provider error response

        Returns:
            Error message string or None if no error
        """
        if response is None:
            return None

        try:
            # Handle dict responses
            if isinstance(response, dict):
                # Check for standard error fields
                if "error" in response:
                    error = response["error"]
                    if isinstance(error, dict):
                        return error.get("message", str(error))
                    else:
                        return str(error)
                elif "message" in response:
                    return str(response["message"])
                elif "error_message" in response:
                    return str(response["error_message"])

            # Handle string responses
            if isinstance(response, str):
                return response

            # Handle exception objects
            if isinstance(response, Exception):
                return str(response)

            return None

        except (TypeError, AttributeError):
            return None


class JsonRpcClient:
    """
    Minimal JSON-RPC helper for tests under tests/runners/getlog_abi/test_rpc_client*.py

    Responsibilities:
      - Build well-formed eth_getLogs payloads
      - Normalize blocks (int/str -> 0x hex)
      - Normalize address (single or list)
      - Normalize topics (supports None gaps and OR-lists)
      - Support async context manager for HTTP sessions
    """

    def __init__(
        self,
        base_url: str = "",
        *,
        api_key: str | None = None,
        timeout_s: float = 30.0,
        headers: dict | None = None,
    ):
        """
        Initialize JsonRpcClient.

        Args:
            base_url: RPC endpoint URL (positional argument)
            api_key: API key for authentication (keyword-only)
            timeout_s: Request timeout in seconds (keyword-only)
            headers: Additional headers (keyword-only)
        """
        self.base_url = (base_url or "").rstrip("/")
        self.api_key = api_key
        self.timeout_s = float(timeout_s) if timeout_s is not None else 30.0
        self.headers = dict(headers or {})

        # Add API key to headers if provided
        if self.api_key:
            self.headers["api-key"] = self.api_key

        # Session will be created in __aenter__
        self.session = None

    async def __aenter__(self):
        """Async context manager entry."""
        import aiohttp

        self.session = aiohttp.ClientSession(
            timeout=aiohttp.ClientTimeout(total=self.timeout_s), headers=self.headers
        )
        return self

    async def __aexit__(self, exc_type, exc_val, exc_tb):
        """Async context manager exit."""
        if hasattr(self, "session") and self.session:
            await self.session.close()

    # --------- public helpers the tests are likely to call ----------

    @staticmethod
    def to_hex0x_block(v) -> str:
        """
        Accepts int or str ('0x..' or decimal) and returns 0x-prefixed lowercase hex.
        """
        if v is None:
            return "0x0"
        if isinstance(v, int):
            return hex(v)
        s = str(v).strip().lower()
        if s.startswith("0x"):
            # normalize to canonical 0x form
            return hex(int(s, 16))
        try:
            return hex(int(float(s)))
        except Exception:
            return "0x0"

    @staticmethod
    def normalize_address(address_or_list):
        """
        Accepts a single address or list of addresses; trims and lowers.
        Returns a single string (for 1) or list (for >1).
        """

        def _norm(a):
            if not isinstance(a, str):
                return ""
            return a.strip().lower()

        if address_or_list is None:
            return None
        if isinstance(address_or_list, (list, tuple, set)):
            addrs = [_norm(a) for a in address_or_list if a]
            if not addrs:
                return None
            return addrs[0] if len(addrs) == 1 else addrs
        # single
        s = _norm(address_or_list)
        return s or None

    @staticmethod
    def normalize_topics(topics):
        """
        Normalize topics into the JSON-RPC-supported shape:
          - list of length 0..4
          - each slot: None | "0x..." | ["0x...","0x..."]  (OR list)
        Any extra entries beyond 4 are truncated.
        Non-hex entries are discarded.
        """
        if topics is None:
            return None

        def _is_hex(s: str) -> bool:
            if not isinstance(s, str):
                return False
            t = s.strip()
            if not t.lower().startswith("0x"):
                return False
            try:
                int(t, 16)
                return True
            except Exception:
                return False

        out = []
        for slot in list(topics)[:4]:  # limit to 4
            if slot is None:
                out.append(None)
                continue
            if isinstance(slot, (list, tuple)):
                ors = [t.strip() for t in slot if isinstance(t, str) and _is_hex(t)]
                out.append(ors if ors else None)
                continue
            if isinstance(slot, str) and _is_hex(slot):
                out.append(slot.strip())
                continue
            # otherwise, treat as absent
            out.append(None)
        return out

    # --------- request builders ----------

    def build_get_logs_payload(
        self,
        *,
        addresses,
        from_block,
        to_block,
        topics=None,
        block_hash: str | None = None,
        request_id: int = 1,
    ) -> dict:
        """
        Build a standard eth_getLogs JSON-RPC payload.
          - If block_hash is set, from/to blocks are omitted (per spec).
        """
        addr_field = self.normalize_address(addresses)
        fb = self.to_hex0x_block(from_block) if block_hash is None else None
        tb = self.to_hex0x_block(to_block) if block_hash is None else None
        tps = self.normalize_topics(topics)

        log_filter: dict = {}
        if addr_field:
            log_filter["address"] = addr_field
        if block_hash:
            log_filter["blockHash"] = block_hash.strip().lower()
        else:
            log_filter["fromBlock"] = fb or "0x0"
            log_filter["toBlock"] = tb or "latest"
        if tps is not None:
            log_filter["topics"] = tps

        return {
            "jsonrpc": "2.0",
            "method": "eth_getLogs",
            "params": [log_filter],
            "id": int(request_id),
        }

    # Optional: convenience alias used by some tests
    def make_get_logs_request(self, *args, **kwargs) -> dict:
        """Alias for build_get_logs_payload for backward compatibility."""
        return self.build_get_logs_payload(*args, **kwargs)

    # --------- HTTP request methods ----------

    async def post(self, payload: dict):
        """
        Generic POST method for custom JSON-RPC calls.

        Args:
            payload: Complete JSON-RPC payload dict

        Returns:
            Full JSON-RPC response dict
        """
        if not self.session:
            raise RuntimeError("JsonRpcClient must be used as async context manager")

        async with self.session.post(self.base_url, json=payload) as resp:
            if resp.status != 200:
                error_text = await resp.text()
                raise Exception(f"HTTP {resp.status}: {error_text}")

            return await resp.json()

    async def eth_getLogs(self, from_block, to_block, addresses=None, topics=None, **kwargs):
        """
        Make eth_getLogs JSON-RPC call.

        Args:
            from_block: Starting block (int or hex string)
            to_block: Ending block (int or hex string)
            addresses: Single address or list of addresses
            topics: List of topics (can contain None for wildcards)
        """
        if not self.session:
            raise RuntimeError("JsonRpcClient must be used as async context manager")

        # ---- NEW: accept friendly aliases ----
        if addresses is None:
            # allow `address=` alias
            addresses = kwargs.pop("address", None)
        if topics is None:
            # allow `topic=` alias (singular)
            single_topic = kwargs.pop("topic", None)
            if single_topic is not None:
                topics = [single_topic]

        # Build the filter
        payload = self.build_get_logs_payload(
            addresses=addresses, from_block=from_block, to_block=to_block, topics=topics
        )

        import aiohttp

        async with self.session.post(
            self.base_url or "", json=payload, headers=self.headers
        ) as resp:
            if resp.status != 200:
                text = await resp.text()
                raise RuntimeError(f"HTTP {resp.status}: {text}")
            data = await resp.json(content_type=None)
            # return normalized "result" list or []
            result = data.get("result") if isinstance(data, dict) else None
            return result if isinstance(result, list) else []
