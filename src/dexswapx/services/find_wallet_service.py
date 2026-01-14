# =============================================================================
# src/dexswapx/services/find_wallet_service.py
# =============================================================================
"""
Find Wallet Service - Core Business Logic Implementation
======================================================
Implements the complete wallet extraction logic including ABI decoding,
address classification, confidence scoring, and fallback mechanisms.

CRITICAL INTEGRATION POINTS:
- Uses existing ContractABIs table for ABI data
- Leverages APIFacade for blockchain RPC calls
- Implements confidence scoring system (100, 90, 80, 60, 40)
- Router input decoding for recipient extraction
- Infrastructure address filtering

Author: Enhanced DexSwapX Team
Version: 1.0.0 - Complete Implementation
"""

import asyncio
import hashlib
import json
import logging
import time
from collections import defaultdict
from dataclasses import dataclass
from datetime import datetime, timedelta
from typing import Any, Dict, List, Optional, Set, Tuple, Union

from dexswapx.api.facade import ApiFacade
from dexswapx.core.integration import get_config_manager
from dexswapx.database.mysql.runners.find_wallet_runner_crud import FindWalletRunnerCrud
from dexswapx.entities.responses import ProcessingResult
from dexswapx.entities.wallet import WalletCandidate  # ADD THIS IMPORT
from dexswapx.utils.formatters import _to_addr20, _to_bytes32, _valid_wallet

logger = logging.getLogger(__name__)


@dataclass
class EventDecodeResult:
    """Result of ABI event decoding."""

    event_name: Optional[str] = None
    event_args: Dict[str, Any] = None
    address_args: List[WalletCandidate] = None
    decode_success: bool = False
    error_message: Optional[str] = None


def _to_hex_block(n: int) -> str:
    if n < 0:
        raise ValueError("Block number cannot be negative")
    return hex(n)


def _chunked(iterable, chunk_size):
    buf = []
    for x in iterable:
        buf.append(x)
        if len(buf) == chunk_size:
            yield buf
            buf = []
    if buf:
        yield buf


@staticmethod
def _parse_block_number(v):
    """
    Accepts hex '0x' strings, decimal strings, or ints.
    Returns an int or None.
    """
    if v is None:
        return None
    if isinstance(v, int):
        return v
    s = str(v).strip().lower()
    try:
        if s.startswith("0x"):
            return int(s, 16)
        if s.isdigit():
            return int(s, 10)
    except Exception:
        return None
    return None


class FindWalletService:
    """
    Find Wallet Service - Core Business Logic Implementation
    ======================================================
    Complete wallet extraction with ABI decoding, classification, and scoring.
    """

    def __init__(
        self,
        crud: FindWalletRunnerCrud,
        api_facade,
        config_manager=None,
        worker_id: Optional[str] = None,  # ADD THIS
        logger=None,
    ):
        """
        Initialize Find Wallet Service.

        Args:
            crud: Database CRUD operations
            api_facade: API facade for blockchain calls
            config_manager: Configuration manager
            worker_id: Optional worker identifier for error tracking
            logger: Optional logger instance
        """
        self.crud = crud
        # Bind all legacy names to the same facade instance
        self.api = api_facade
        self.api_facade = api_facade
        self.facade = api_facade  # Alias for compatibility
        self.logger = logger or logging.getLogger(__name__)
        self.config = config_manager or get_config_manager()
        self.worker_id = worker_id  # ADD THIS

        # Load configuration
        self._load_service_config()
        self._event_signature_cache = {}
        self._address_classification_cache = {}
        self._abi_cache = {}
        self._infrastructure_cache = set()
        self._load_infrastructure_addresses()
        self._initialize_common_events()
        self.enable_trace_fallback = self.enable_deep_processing
        self._function_heuristic_cache = {}
        self.shutdown_requested = False  # used by _prefetch_loop

        # --- NEW: ensure enqueue prerequisites exist ---
        # seen-block de-dup
        self._seen_blocks = set()

        # shared prefetch queue for block prefetchers
        try:
            queue_max = int(self.config.get("fw_block_prefetch_queue_max", 2000))
        except Exception:
            queue_max = 2000
        self.prefetch_queue = asyncio.Queue(maxsize=queue_max)

        # cache parity provider slugs for logs
        try:
            self._even_slug = (self.config.get("fw_parity_even", "nn") or "").strip()
            self._odd_slug = (self.config.get("fw_parity_odd", "ay") or "").strip()
        except Exception:
            self._even_slug, self._odd_slug = "nn", "ay"

        # print(f"ALCHDBG service-init: seen_blocks=0 queue_max={getattr(self.prefetch_queue,'maxsize',-1)} even={self._even_slug} odd={self._odd_slug}")

    def _load_service_config(self):
        """Load service configuration."""
        try:
            # Core processing settings (matching config_validator.py)
            self.batch_size = self.config.get("fw_batch_size", 1000)
            self.processing_delay_ms = self.config.get("fw_processing_delay_ms", 100)
            self.max_workers = self.config.get("fw_max_workers", 4)
            self.checkpoint_frequency = self.config.get("fw_checkpoint_update_frequency", 10)
            self.min_confidence_threshold = float(
                self.config.get("fw_min_confidence_threshold", 0.8)
            )
            self.confidence_threshold = float(self.config.get("fw_confidence_threshold", 0.8))

            # Lane-specific batch sizes
            self.batch_size_fast = self.config.get("fw_batch_size_fast", 1000)
            self.batch_size_normal = self.config.get("fw_batch_size_normal", 500)
            self.batch_size_deep = self.config.get("fw_batch_size_deep", 100)

            # RPC settings
            self.rpc_batch_size = self.config.get("fw_rpc_batch_size", 100)
            self.rpc_timeout_ms = self.config.get("fw_rpc_timeout_ms", 5000)
            self.max_cache_size = self.config.get("fw_max_cache_size", 10000)

            self.enable_deep_processing = self.config.get("fw_enable_deep_processing", False)
            self.enable_router_fallback = self.config.get("fw_enable_router_fallback", False)
            self.enable_tx_fallback = self.config.get("fw_enable_tx_fallback", True)

            # Cache settings
            self.cache_ttl_seconds = self.config.get_int("fw_cache_ttl_seconds", 3600)
            self.max_cache_size = self.config.get_int("fw_max_cache_size", 10000)

            # Provider settings (integrate with existing infrastructure)
            self.primary_provider = self.config.get("fw_primary_provider", "nn")
            self.fallback_provider = self.config.get_string("fw_fallback_provider", "ay")

            self.logger.info(
                "Service config loaded: batch_size=%s, confidence_threshold=%.1f%%, primary_provider=%s",
                self.batch_size,
                self.confidence_threshold * 100.0,
                self.primary_provider,
            )

        except Exception as e:
            self.logger.warning(f"Failed to load service config, using defaults: {e}")
            self.batch_size = 1000
            self.processing_delay_ms = 100
            self.max_workers = 4
            self.checkpoint_frequency = 10
            self.min_confidence_threshold = 0.8
            self.confidence_threshold = 0.8
            self.batch_size_fast = 1000
            self.batch_size_normal = 500
            self.batch_size_deep = 100
            self.rpc_batch_size = 100
            self.rpc_timeout_ms = 5000
            self.max_retries = 3
            self.enable_router_fallback = True
            self.enable_tx_fallback = True
            self.enable_deep_processing = False
            self.cache_ttl_seconds = 3600
            self.max_cache_size = 10000
            self.primary_provider = "nn"
            self.fallback_provider = "ay"

    def _load_infrastructure_addresses(self):
        """Load known infrastructure addresses from database."""
        try:
            # Use CRUD method instead of direct SQL
            infrastructure = self.crud.get_infrastructure_addresses()

            for addr_data in infrastructure:
                self._infrastructure_cache.add(addr_data["address"])

            self.logger.info(f"Loaded {len(self._infrastructure_cache)} infrastructure addresses")

        except Exception as e:
            self.logger.warning(f"Failed to load infrastructure addresses: {e}")

    def _initialize_common_events(self):
        """Initialize common DeFi event signatures."""
        try:
            # Clear existing cache
            self._event_signature_cache.clear()

            # Common event signatures - use binary keys since database stores
            # binary topic0
            transfer_sig = "ddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef"
            approval_sig = "8c5be1e5ebec7d5bd14f71427d1e84f3dd0314c0f7b2291e5b200ac8c7c3b925"
            swap_sig = "d78ad95fa46c994b6551d0da85fc275fe613ce37657fb8d5e3d130840159d822"
            mint_sig = "4c209b5fc8ad50758f13e2e1088ba56a560dff690a1c6fef26394f4c03821c4f"
            burn_sig = "dccd412f0b1252819cb1fd330b93224ca42612892bb3f4f789976e6d81936496"

            common_events = {
                # Store as bytes keys - this matches the binary data from
                # database
                bytes.fromhex(transfer_sig): {
                    "name": "Transfer",
                    "signature": "Transfer(address,address,uint256)",
                    "indexed_params": ["from", "to"],
                    "data_params": ["value"],
                },
                bytes.fromhex(approval_sig): {
                    "name": "Approval",
                    "signature": "Approval(address,address,uint256)",
                    "indexed_params": ["owner", "spender"],
                    "data_params": ["value"],
                },
                bytes.fromhex(swap_sig): {
                    "name": "Swap",
                    "signature": "Swap(address,uint256,uint256,uint256,uint256,address)",
                    "indexed_params": ["sender", "to"],
                    "data_params": ["amount0In", "amount1In", "amount0Out", "amount1Out"],
                },
                bytes.fromhex(mint_sig): {
                    "name": "Mint",
                    "signature": "Mint(address,uint256,uint256)",
                    "indexed_params": ["sender"],
                    "data_params": ["amount0", "amount1"],
                },
                bytes.fromhex(burn_sig): {
                    "name": "Burn",
                    "signature": "Burn(address,uint256,uint256,address)",
                    "indexed_params": ["sender", "to"],
                    "data_params": ["amount0", "amount1"],
                },
            }

            self._event_signature_cache.update(common_events)

            self.logger.info(f"Initialized {len(common_events)} common event signatures")

            # Debug verification
            transfer_bytes = bytes.fromhex(transfer_sig)
            has_transfer = transfer_bytes in self._event_signature_cache
            self.logger.debug(f"Transfer signature verified: {has_transfer}")

        except Exception as e:
            self.logger.error(f"Failed to initialize common events: {e}")

    async def decode_logs_and_emit_wallets(
        self, log_batch: List[Dict[str, Any]]
    ) -> ProcessingResult:
        """
        Decode a batch of logs and emit wallets.
        ENHANCED: persists decision/flags so rows don't remain 'undecided'.
        """
        self.logger.debug(f"decode_logs_and_emit_wallets batch_size={len(log_batch)}")

        try:
            if not log_batch:
                return ProcessingResult(success=True, logs_processed=0, wallets_found=0, errors=0)

            sample_log = log_batch[0]
            self.logger.debug(f"Sample log keys: {list(sample_log.keys())}")

            # 1) Decode events
            decoded_logs = await self._decode_log_batch(log_batch)
            self.logger.debug(f"Decoded {len(decoded_logs)} logs")

            all_candidates: List[WalletCandidate] = []
            logs_needing_function_decode: List[tuple[int, Dict[str, Any]]] = []
            function_candidates: List[WalletCandidate] = []
            event_candidate_idx: set[int] = set()

            for i, log_record in enumerate(log_batch):
                decode_result = decoded_logs.get(i, EventDecodeResult())
                candidates = await self._extract_wallet_candidates(log_record, decode_result)

                if candidates:
                    event_candidate_idx.add(i)
                else:
                    tx_hash_bin = log_record.get("ScpGtlTxHashBin")
                    if tx_hash_bin and self._should_decode_function(log_record):
                        logs_needing_function_decode.append((i, log_record))
                        self.logger.debug(
                            f"Log {i}: No event candidates, flagging for function decode"
                        )

                all_candidates.extend(candidates)

                if i < 5:
                    self.logger.debug(
                        f"Log {i}: event_success={decode_result.decode_success}, "
                        f"event={decode_result.event_name}, candidates={len(candidates)}"
                    )

            self.logger.debug(f"Event extraction: {len(all_candidates)} candidates")

            # 2) Decode function inputs for logs without event candidates
            if logs_needing_function_decode:
                self.logger.info(
                    f"Attempting function decode for {len(logs_needing_function_decode)} logs"
                )
                function_candidates = await self._decode_function_inputs(
                    logs_needing_function_decode
                )
                self.logger.info(f"Function decode yielded {len(function_candidates)} candidates")
                all_candidates.extend(function_candidates)

            # If still no candidates at all, persist decision_source and return
            if not all_candidates:
                try:
                    scp_keys_all = [int(r["ScpKey"]) for r in log_batch if "ScpKey" in r]
                    if scp_keys_all:
                        self.crud.apply_decode_outcome(
                            scp_keys_all, decision_src="abi", has_addr=0, needs_tx=1, skip=0
                        )
                        self.crud.transition_state(
                            scp_keys=scp_keys_all,
                            from_state="work_decode",
                            to_state="need_fetch_tx",
                            worker_id=self.worker_id,
                            requeue_lane=10,
                            release_claim=True,
                            allow_drift=True,
                        )
                except Exception as e:
                    self.logger.error(
                        "apply_decode_outcome (no-candidates) failed: %s", e, exc_info=True
                    )

                self.logger.warning(f"No candidates from {len(log_batch)} logs (event + function)")
                return ProcessingResult(
                    success=True,
                    logs_processed=len(log_batch),
                    wallets_found=0,
                    errors=0,
                    message="No wallet candidates found",
                )

            # 3) Classify candidates
            classified_candidates = await self._classify_wallet_candidates(all_candidates)
            self.logger.debug(f"Classified candidates: {len(classified_candidates)}")

            # 4) Fallback processing for logs that had no event candidates
            has_candidates_idx: set[int] = set()
            for idx, log_record in enumerate(log_batch):
                decode_result = decoded_logs.get(idx, EventDecodeResult())
                if decode_result.decode_success and decode_result.address_args:
                    has_candidates_idx.add(idx)

            if len(has_candidates_idx) < len(log_batch):
                remaining = len(log_batch) - len(has_candidates_idx)
                self.logger.debug(f"Running fallbacks for {remaining} logs")

                if getattr(self, "enable_tx_fallback", False):
                    for idx, log_record in enumerate(log_batch):
                        if idx not in has_candidates_idx:
                            fb_tx = await self._fallback_tx_inspect(log_record)
                            if fb_tx:
                                has_candidates_idx.add(idx)
                                classified_candidates.extend(fb_tx)

                if getattr(self, "enable_router_fallback", False):
                    for idx, log_record in enumerate(log_batch):
                        if idx not in has_candidates_idx:
                            fb_router = await self._fallback_router_decode(log_record)
                            if fb_router:
                                has_candidates_idx.add(idx)
                                classified_candidates.extend(fb_router)

            # 5) Deduplicate & emit
            unique_wallets = await self._dedupe_and_emit(classified_candidates)

            # 6) Persist decisions/flags and route neutral logs (no candidates)
            # to need_fetch_tx
            try:
                # Neutral = logs that still have no candidates after
                # event/function/fallbacks
                scp_keys_neutral = [
                    int(log_batch[i]["ScpKey"])
                    for i in range(len(log_batch))
                    if "ScpKey" in log_batch[i] and i not in has_candidates_idx
                ]

                if not scp_keys_neutral:
                    self.logger.debug("No neutral logs to route")
                else:
                    keys_tuple = tuple(scp_keys_neutral)
                    placeholders = ",".join(["%s"] * len(keys_tuple))

                    state_check_sql = f"""
                        SELECT ScpKey, ScpState, ScpClaimedBy, ScpQueue, ScpUpdatedAt
                        FROM SideCarProcess
                        WHERE ScpKey IN ({placeholders})
                    """
                    state_check = self.crud.executor.execute_query(state_check_sql, keys_tuple)

                    state_summary = {}
                    claimed_by_me = 0
                    claimed_by_other = 0
                    unclaimed = 0

                    if state_check and state_check.rows:
                        for row in state_check.rows:
                            st = row.get("ScpState", "unknown")
                            state_summary[st] = state_summary.get(st, 0) + 1
                            cb = row.get("ScpClaimedBy")
                            if cb is None:
                                unclaimed += 1
                            elif cb == self.worker_id:
                                claimed_by_me += 1
                            else:
                                claimed_by_other += 1

                    self.logger.info(
                        "decode route census: keys=%d states=%s claimed_by_me=%d claimed_by_other=%d unclaimed=%d",
                        len(scp_keys_neutral),
                        state_summary,
                        claimed_by_me,
                        claimed_by_other,
                        unclaimed,
                    )

                    keys_in_work_decode = [
                        r["ScpKey"]
                        for r in (state_check.rows or [])
                        if r.get("ScpState") == "work_decode"
                    ]
                    keys_wrong_state = [
                        r["ScpKey"]
                        for r in (state_check.rows or [])
                        if r.get("ScpState") != "work_decode"
                    ]

                    if keys_wrong_state:
                        self.logger.warning(
                            "route skip: %d keys not in work_decode (examples=%s)",
                            len(keys_wrong_state),
                            keys_wrong_state[:10],
                        )

                    if keys_in_work_decode:
                        self.crud.apply_decode_outcome(
                            keys_in_work_decode, decision_src="abi", has_addr=0, needs_tx=1
                        )

                        updated = self.crud.transition_state(
                            scp_keys=keys_in_work_decode,
                            from_state="work_decode",
                            to_state="need_fetch_tx",
                            worker_id=self.worker_id,
                            requeue_lane=10,
                            release_claim=False,
                            require_claim=False,
                            allow_drift=True,
                        )

                        self.logger.info(
                            "route outcome: requested=%d updated=%d skipped_wrong_state=%d",
                            len(keys_in_work_decode),
                            updated,
                            len(keys_wrong_state),
                        )

                        if updated < len(keys_in_work_decode):
                            ph2 = ",".join(["%s"] * len(keys_in_work_decode))
                            post_check_sql = f"""
                                SELECT ScpKey, ScpState, ScpClaimedBy
                                FROM SideCarProcess
                                WHERE ScpKey IN ({ph2})
                                  AND ScpState = 'work_decode'
                            """
                            still_stuck = self.crud.executor.execute_query(
                                post_check_sql, tuple(keys_in_work_decode)
                            )

                            if still_stuck and still_stuck.rows:
                                stuck_keys = [r["ScpKey"] for r in still_stuck.rows]
                                stuck_claims = {}
                                for r in still_stuck.rows:
                                    cb = r.get("ScpClaimedBy")
                                    bucket = (
                                        "NULL"
                                        if cb is None
                                        else ("me" if cb == self.worker_id else "other")
                                    )
                                    stuck_claims[bucket] = stuck_claims.get(bucket, 0) + 1

                                self.logger.error(
                                    "TRANSITION FAILURE: %d keys remain in work_decode after transition | "
                                    "stuck_claims=%s | sample=%s",
                                    len(stuck_keys),
                                    stuck_claims,
                                    stuck_keys[:10],
                                )
                    else:
                        self.logger.debug("No keys in work_decode state to route (all drifted)")

            except Exception as e:
                self.logger.error("apply_decode_outcome (post-emit) failed: %s", e, exc_info=True)

            # 7) Stats log & return
            event_count_component = (
                len(all_candidates) - len(function_candidates)
                if logs_needing_function_decode
                else len(all_candidates)
            )
            function_count_component = (
                len(function_candidates) if logs_needing_function_decode else 0
            )

            self.logger.info(
                f"Processed {len(log_batch)} logs: {len(unique_wallets)} unique wallets "
                f"(event: {event_count_component}, function: {function_count_component})"
            )

            return ProcessingResult(
                success=True,
                logs_processed=len(log_batch),
                wallets_found=len(unique_wallets),
                errors=0,
                message="Processing completed successfully",
            )

        except Exception as e:
            addr_info = "unknown"
            if log_batch:
                first_log = log_batch[0]
                addr_bytes = first_log.get("ScpGtlAddressBin")
                if isinstance(addr_bytes, bytes):
                    addr_info = f"0x{addr_bytes.hex()[:16]}"

            self.logger.error(
                f"decode_logs_and_emit_wallets failed for {addr_info}: {e}", exc_info=True
            )

            return ProcessingResult(
                success=False,
                logs_processed=0,
                wallets_found=0,
                errors=len(log_batch) if log_batch else 1,
                message=f"Processing failed: {str(e)[:100]}",
            )

    def _should_decode_function(self, log_record: Dict[str, Any]) -> bool:
        """
        Check if this log should have function input decoded.
        Uses markers set by event indexer.
        """
        if log_record.get("_fn_has_addr"):
            return True
        if log_record.get("_fn_likely_user_call"):
            return True
        if log_record.get("_dynamic_recipient_needed"):
            return True
        return False

    async def _decode_function_inputs(
        self, logs_with_indices: List[Tuple[int, Dict[str, Any]]]
    ) -> List[WalletCandidate]:
        """
        Decode function inputs to extract wallet addresses.
        Uses cached transaction data and FunctionHeuristics.
        """
        candidates: List[WalletCandidate] = []

        try:
            # Collect unique tx hashes
            tx_hashes_set = set()
            for _, log in logs_with_indices:
                tx_hash_bin = log.get("ScpGtlTxHashBin")
                if isinstance(tx_hash_bin, bytes):
                    tx_hash_str = f"0x{tx_hash_bin.hex()}"
                    tx_hashes_set.add(tx_hash_str)

            tx_hashes = list(tx_hashes_set)

            if not tx_hashes:
                return candidates

            # Fetch transaction metadata (with input data)
            tx_meta = await self._batch_fetch_transaction_metadata(tx_hashes, include_input=True)

            for idx, log_record in logs_with_indices:
                tx_hash_bin = log_record.get("ScpGtlTxHashBin")
                if not tx_hash_bin:
                    continue

                # Convert to hex for lookup
                tx_hash_str = (
                    f"0x{tx_hash_bin.hex()}" if isinstance(tx_hash_bin, bytes) else tx_hash_bin
                )

                if tx_hash_str not in tx_meta:
                    continue

                tx_data = tx_meta[tx_hash_str]
                input_hex = tx_data.get("input")

                if not input_hex or len(input_hex) < 10:
                    continue

                # Extract selector (first 4 bytes = 8 hex chars after '0x')
                try:
                    selector = bytes.fromhex(input_hex[2:10])
                except ValueError:
                    continue

                # Check FunctionHeuristics for this selector
                func_heuristic = self._get_function_heuristic(selector)
                if not func_heuristic:
                    continue

                if not func_heuristic.get("FhHasRecipient"):
                    continue

                # Get recipient positions
                recipient_positions = func_heuristic.get("FhRecipientPos")
                if not recipient_positions:
                    # Try FhRecipientPos0 as fallback
                    pos0 = func_heuristic.get("FhRecipientPos0")
                    if pos0 is not None:
                        recipient_positions = [pos0]
                    else:
                        continue

                # Parse calldata to extract address at position
                for pos in (
                    recipient_positions
                    if isinstance(recipient_positions, list)
                    else [recipient_positions]
                ):
                    recipient_addr = self._extract_address_from_calldata(input_hex, pos)

                    if recipient_addr and len(recipient_addr) == 20:
                        # Extract required fields
                        pool_address = log_record.get("ScpGtlAddressBin")
                        gtl_key = log_record.get("ScpGtlKey")
                        log_index = log_record.get("ScpGtlLogIndex")

                        if not pool_address or not gtl_key:
                            continue

                        candidates.append(
                            WalletCandidate(
                                address=recipient_addr,
                                role="recipient",
                                confidence=90,
                                source="function",
                                event_name=func_heuristic.get("FhName", "FunctionCall"),
                                tx_hash=tx_hash_str,
                                log_index=log_index,
                                pool_address=pool_address,
                                gtl_key=gtl_key,
                            )
                        )

                        self.logger.debug(
                            f"Extracted recipient from function {func_heuristic.get('FhName')}: "
                            f"0x{recipient_addr.hex()[:8]}..."
                        )

            return candidates

        except Exception as e:
            self.logger.error(f"Function input decoding failed: {e}", exc_info=True)
            return candidates

    def get_function_heuristic(self, selector: bytes) -> Optional[Dict[str, Any]]:
        """
        Get function heuristic by selector.

        Args:
            selector: 4-byte function selector

        Returns:
            Function heuristic dict or None
        """
        try:
            if not selector or len(selector) != 4:
                return None

            sql = """
                SELECT
                    FhKey, FhSelector, FhName, FhSignature, FhParamCount,
                    FhHasRecipient, FhRecipientPos, FhRecipientPos0,
                    FhIsRouterLike, FhLikelyWallet, FhQueue
                FROM FunctionHeuristics
                WHERE FhSelector = %s
            """

            result = self.executor.execute_query(sql, (selector,))

            if result.rows:
                row = result.rows[0]
                # Parse JSON recipient positions
                if row.get("FhRecipientPos"):
                    try:
                        import json

                        row["FhRecipientPos"] = json.loads(row["FhRecipientPos"])
                    except BaseException:
                        row["FhRecipientPos"] = []

                return row

            return None

        except Exception as e:
            self.logger.error(f"Failed to get function heuristic: {e}")
            return None

    def _extract_address_from_calldata(self, input_hex: str, param_index: int) -> Optional[bytes]:
        """
        Extract address parameter from calldata at given index.
        Assumes standard ABI encoding: selector (4 bytes) + 32-byte words.

        Args:
            input_hex: Full transaction input (0x...)
            param_index: Zero-based parameter index

        Returns:
            20-byte address or None
        """
        try:
            # Skip '0x' and selector (8 hex chars = 4 bytes)
            data = input_hex[10:]

            # Each parameter is 32 bytes (64 hex chars)
            param_offset = param_index * 64

            if len(data) < param_offset + 64:
                return None

            # Extract the 32-byte word
            word = data[param_offset : param_offset + 64]

            # Address is rightmost 20 bytes (40 hex chars)
            address_hex = word[-40:]

            return bytes.fromhex(address_hex)
        except Exception as e:
            self.logger.debug(
                f"Failed to extract address from calldata at index {param_index}: {e}"
            )
            return None

    def _build_block_batch_payload(self, block_numbers: List[int]) -> List[dict]:
        """
        Build a single JSON-RPC batch payload to fetch full transactions for the given blocks.
        Execution is delegated to the caller (runner/adapter).
        """
        payload: List[dict] = []
        for i, bn in enumerate(sorted(set(int(b) for b in block_numbers)), start=1):
            payload.append(
                {
                    "jsonrpc": "2.0",
                    "method": "eth_getBlockByNumber",
                    # True => include full tx objects
                    "params": [hex(int(bn)), True],
                    "id": i,
                }
            )
        return payload

    async def _decode_log_batch(
        self, log_batch: List[Dict[str, Any]]
    ) -> Dict[int, EventDecodeResult]:
        """
        Decode a batch of logs using ABI information.
        Returns mapping of log index to decode result.

        Side effect:
          - If a log cannot be resolved by event/ABI (no usable address candidates),
            we mark its SideCar row to fetch full TXs later by setting ScpNeedsTx=1.
        """
        decode_results: Dict[int, EventDecodeResult] = {}
        needs_tx_keys: List[int] = []  # collect keys to flag in one UPDATE

        try:
            for i, log in enumerate(log_batch):
                topic0 = log.get("ScpGtlTopic0Bin")

                # DEBUG: Log topic0 analysis (first few only)
                if i < 3 and topic0:
                    topic0_hex = topic0.hex() if isinstance(topic0, bytes) else str(topic0)
                    self.logger.debug(f"Log {i} topic0: 0x{topic0_hex[:32]}...")

                    # Check if we recognize this event
                    is_transfer = topic0 == bytes.fromhex(
                        "ddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef"
                    )
                    is_swap = topic0 == bytes.fromhex(
                        "d78ad95fa46c994b6551d0da85fc275fe613ce37657fb8d5e3d130840159d822"
                    )
                    self.logger.debug(f"Log {i} is_transfer={is_transfer}, is_swap={is_swap}")

                decode_result = self._decode_with_common_signatures(log)
                decode_results[i] = decode_result

                # If no usable event candidates OR function heuristics suggest calldata required,
                # mark this row so the TX worker will fetch its block.
                no_candidates = not getattr(decode_result, "address_args", None)
                fn_has_addr = bool(log.get("_fn_has_addr"))
                fn_likely_user = bool(log.get("_fn_likely_user_call"))
                dynamic_recipient = bool(log.get("_dynamic_recipient_needed"))
                self.logger.debug(
                    f"Log {i} no_candidates={no_candidates}, fn_has_addr={fn_has_addr}, fn_likely_user={fn_likely_user}, dynamic_recipient={dynamic_recipient}"
                )

                if no_candidates or (fn_has_addr and fn_likely_user) or dynamic_recipient:
                    # Prefer ScpGtlKey; fallback to ScpKey
                    key_val = log.get("ScpGtlKey", log.get("ScpKey"))
                    self.logger.debug(f"Log {i} key_val={key_val}")

                    if key_val is not None:
                        self.logger.debug(f"Log {i} needs_tx_keys={key_val}")
                        needs_tx_keys.append(int(key_val))

                # Decide if we must fetch full TX (no usable address candidates
                # found)
                no_candidates = not getattr(decode_result, "address_args", None)
                self.logger.debug(f"Log {i} no_candidates={no_candidates}")
                if not getattr(decode_result, "decode_success", False) or no_candidates:
                    # Prefer ScpGtlKey if present; else use ScpKey
                    gtl_key = log.get("ScpGtlKey")
                    scp_key = log.get("ScpKey")
                    key_val = (
                        int(gtl_key if gtl_key is not None else scp_key)
                        if (gtl_key is not None or scp_key is not None)
                        else None
                    )
                    self.logger.debug(f"Log {i} False key_val={key_val}")
                    if key_val is not None:
                        self.logger.debug(f"Log {i} needs_tx_keys={key_val}")
                        needs_tx_keys.append(key_val)

                # DEBUG: log decode results for first few
                if i < 3:
                    self.logger.debug(
                        "Log %d decode result: success=%s, event=%s, candidates=%s",
                        i,
                        getattr(decode_result, "decode_success", False),
                        getattr(decode_result, "event_name", None),
                        len(getattr(decode_result, "address_args", []) or []),
                    )

            # Batch mark ScpNeedsTx=1 for unresolved logs
            if needs_tx_keys:
                placeholders = ",".join(["%s"] * len(needs_tx_keys))
                sql = f"""
                    UPDATE SideCarProcess
                       SET ScpNeedsTx = 1,
                           ScpUpdatedAt = NOW()
                     WHERE ScpGtlKey IN ({placeholders})
                """
                params = tuple(needs_tx_keys)  # CORRECT - single tuple
                try:
                    self.crud.executor.execute_non_query(sql, params)
                    self.logger.debug("Marked %d logs ScpNeedsTx=1 (decode)", len(needs_tx_keys))
                except Exception as e:
                    self.logger.warning("Failed to set ScpNeedsTx (decode): %s", e)

            success_count = sum(
                1 for r in decode_results.values() if getattr(r, "decode_success", False)
            )
            self.logger.debug("Successfully decoded %d/%d logs", success_count, len(log_batch))

            return decode_results

        except Exception as e:
            self.logger.error("Batch decode failed: %s", e)
            return decode_results

    async def _get_contract_abi(self, address_b20: bytes) -> Optional[Dict[str, Any]]:
        """
        Resolve and cache the ABI for a contract address (BINARY(20) input).
        Returns: {'abi': [...]} or None
        """
        address_hex = "0x" + address_b20.hex()
        key = address_hex.lower()

        # 1) cache
        cached = self._abi_cache.get(key)
        if cached:
            return cached  # already a {'abi': [...]} dict

        # 2) DB
        try:
            db_row = self.crud.get_contract_abi(key)  # SYNC CRUD
            if db_row and db_row.get("CaAbiJson"):
                try:
                    abi_list = json.loads(db_row["CaAbiJson"])
                    if isinstance(abi_list, list):
                        wrapped = {"abi": abi_list}
                        self._abi_cache[key] = wrapped
                        return wrapped
                except Exception as e:
                    self.logger.warning(f"Failed to parse ABI JSON for {key}: {e}")
        except Exception as e:
            self.logger.warning(f"CRUD ABI lookup failed for {key}: {e}")

        # 3) optional live fetch
        if getattr(self, "enable_live_abi_fetch", False):
            try:
                # APIFacade; must return JSON string
                resp = await self.api.get_contract_abi(key)
                if resp:
                    try:
                        abi_list = json.loads(resp)
                        if isinstance(abi_list, list):
                            wrapped = {"abi": abi_list}
                            try:
                                self.crud.upsert_contract_abi(
                                    address_hex=key,
                                    abi_json=resp,
                                    source="etherscan",
                                    is_verified=True,
                                )
                            except Exception as up_err:
                                self.logger.warning(f"Upsert ABI failed for {key}: {up_err}")
                            self._abi_cache[key] = wrapped
                            return wrapped
                    except Exception as parse_err:
                        self.logger.warning(f"Failed to parse live ABI JSON for {key}: {parse_err}")
            except Exception as live_err:
                self.logger.warning(f"Live ABI fetch failed for {key}: {live_err}")

        return None

    def _decode_with_common_signatures(self, log: Dict[str, Any]) -> EventDecodeResult:
        """
        FIXED: Decode using common event signatures with CORRECT field names.

        Critical Fix: Field names must match CRUD query output EXACTLY:
        - ScpGtlTopic0Bin (capital 'B')
        - ScpGtlTopic1Bin (capital 'B')
        - ScpGtlTopic2Bin (capital 'B')
        """
        try:

            # FIXED: Use correct field names from CRUD
            topic0_bytes = _to_bytes32(log.get("ScpGtlTopic0Bin"))  # capital 'B'

            if not topic0_bytes:
                return EventDecodeResult()

            # Check against common event signatures
            event_info = self._event_signature_cache.get(topic0_bytes)
            if not event_info:
                return EventDecodeResult()

            # Extract transaction and log metadata
            tx_hash = _to_bytes32(log.get("ScpGtlTxHashBin"))
            log_index = log.get("ScpGtlLogIndex")
            log_index_int = int(log_index) if log_index is not None else None
            gtl_key_raw = (
                log.get("ScpGtlKey") if log.get("ScpGtlKey") is not None else log.get("ScpKey")
            )
            gtl_key = int(gtl_key_raw)

            pool_address = _to_addr20(log.get("ScpGtlAddressBin"))

            # FIXED: Use correct field names for indexed topics
            topic1_32bytes = _to_bytes32(log.get("ScpGtlTopic1Bin"))  # capital 'B'
            topic2_32bytes = _to_bytes32(log.get("ScpGtlTopic2Bin"))  # capital 'B'

            # Extract addresses from topics
            addr1 = self._extract_address_from_topic(topic1_32bytes)
            addr2 = self._extract_address_from_topic(topic2_32bytes)

            candidates: list[WalletCandidate] = []
            ev = event_info.get("name")

            def add(addr: Optional[bytes], role: str, confidence: int = 100):
                if _valid_wallet(addr, pool_address):
                    candidates.append(
                        WalletCandidate(
                            address=addr,
                            role=role,
                            confidence=confidence,
                            source="event",
                            event_name=ev,
                            tx_hash=tx_hash,
                            log_index=log_index_int,
                            pool_address=pool_address,
                            gtl_key=gtl_key,
                            is_contract=None,
                        )
                    )

            # Extract wallets based on event type
            if ev == "Transfer":
                add(addr1, "from")
                add(addr2, "to")
            elif ev == "Mint":
                add(addr1, "sender")
            elif ev == "Burn":
                add(addr1, "sender")
                add(addr2, "to")
            elif ev == "Swap":
                add(addr1, "sender")
                add(addr2, "to")

            return EventDecodeResult(
                event_name=ev,
                event_args={},
                address_args=candidates,
                decode_success=bool(candidates),
            )

        except Exception as e:
            self.logger.error(f"Common signature decode failed: {e}", exc_info=True)
            return EventDecodeResult(error_message=str(e))

    def _extract_address_from_topic(self, topic_data: Optional[bytes]) -> Optional[bytes]:
        if not topic_data or not isinstance(topic_data, (bytes, bytearray)):
            return None
        b = bytes(topic_data)
        if len(b) != 32:
            return None
        return b[-20:]  # right-aligned address

    async def _extract_wallet_candidates(
        self, log_record: Dict[str, Any], decode_result: EventDecodeResult
    ) -> List[WalletCandidate]:
        """Extract wallet candidates from a log and decode result with strict validation."""
        candidates: List[WalletCandidate] = []

        # --- tx_hash (required) ---
        raw_tx_hash = log_record.get("ScpGtlTxHashBin") or log_record.get("GtlTxHash")
        if isinstance(raw_tx_hash, (bytes, bytearray)):
            tx_hash_bytes = bytes(raw_tx_hash)
        elif isinstance(raw_tx_hash, str):
            s = raw_tx_hash.strip()
            s = s[2:] if s.startswith("0x") else s
            try:
                tx_hash_bytes = bytes.fromhex(s)
            except Exception:
                return []
        else:
            return []
        if len(tx_hash_bytes) != 32:
            return []
        tx_hash_hex = "0x" + tx_hash_bytes.hex()

        # --- log index (optional) ---
        log_index = log_record.get("ScpGtlLogIndex") or log_record.get("GtlLogIndex")
        log_index_int = None
        if log_index is not None:
            try:
                log_index_int = int(log_index)
            except Exception:
                log_index_int = None

        # --- pool address (required, 20 bytes) ---
        raw_pool = log_record.get("ScpGtlAddressBin") or log_record.get("GtlAddress")
        if isinstance(raw_pool, (bytes, bytearray)):
            pool_addr_bytes = bytes(raw_pool)
        elif isinstance(raw_pool, str):
            s = raw_pool.strip()
            if not s:
                return []
            s = s[2:] if s.startswith("0x") else s
            try:
                pool_addr_bytes = bytes.fromhex(s)
            except Exception:
                return []
        else:
            return []
        if len(pool_addr_bytes) != 20:
            return []
        # Optional hex form for consistency in emitted candidate (string
        # fields)
        pool_addr_hex = "0x" + pool_addr_bytes.hex()

        # --- gtl_key (required, int) ---
        raw_gtl_key = log_record.get("ScpGtlKey")
        if raw_gtl_key is None:
            return []
        try:
            gtl_key_int = int(raw_gtl_key)
        except Exception:
            return []

        # --- event meta (optional name) ---
        event_name = getattr(decode_result, "event_name", None) or "Unknown"

        # --- extract from decoded event address args ---
        if getattr(decode_result, "decode_success", False) and getattr(
            decode_result, "address_args", None
        ):
            for c in decode_result.address_args:
                addr_raw = getattr(c, "address", None)
                role = getattr(c, "role", None)
                conf_raw = getattr(c, "confidence", None)
                src = getattr(c, "source", None)

                # normalize address -> 20 bytes
                if isinstance(addr_raw, (bytes, bytearray)):
                    addr_bytes = bytes(addr_raw)
                elif isinstance(addr_raw, str):
                    s = addr_raw.strip()
                    s = s[2:] if s.startswith("0x") else s
                    try:
                        addr_bytes = bytes.fromhex(s)
                    except Exception:
                        continue
                else:
                    continue
                if len(addr_bytes) != 20:
                    continue

                # normalize confidence -> int [0..100], default 50
                conf_int = 50
                if conf_raw is not None:
                    try:
                        conf_int = max(0, min(100, int(round(float(conf_raw)))))
                    except Exception:
                        pass

                candidates.append(
                    WalletCandidate(
                        address=addr_bytes,
                        role=role or "unknown",
                        confidence=conf_int,
                        source=src or "event",
                        event_name=event_name,
                        tx_hash=tx_hash_hex,
                        log_index=log_index_int,
                        pool_address=pool_addr_bytes,
                        gtl_key=gtl_key_int,
                    )
                )

        return candidates

    async def _classify_wallet_candidates(
        self, candidates: List[WalletCandidate]
    ) -> List[WalletCandidate]:
        """
        Classify wallet candidates by checking if they're contracts or EOAs.

        Args:
            candidates: List of wallet candidates

        Returns:
            List of classified candidates
        """
        if not candidates:
            return []

        try:
            # Group candidates by address to avoid duplicate calls
            unique_addresses = {}
            for candidate in candidates:
                # FIXED: Ensure address is always bytes
                if isinstance(candidate.address, bytes):
                    addr_bytes = candidate.address
                elif isinstance(candidate.address, str):
                    addr_bytes = bytes.fromhex(candidate.address.replace("0x", ""))
                else:
                    self.logger.warning(f"Unexpected address type: {type(candidate.address)}")
                    continue

                addr_key = addr_bytes.hex()
                if addr_key not in unique_addresses:
                    unique_addresses[addr_key] = addr_bytes  # Store bytes

            # FIXED: Pass list of bytes addresses
            addresses_to_classify = list(unique_addresses.values())

            # Debug: Verify all addresses are bytes
            for i, addr in enumerate(addresses_to_classify[:3]):
                if not isinstance(addr, bytes):
                    self.logger.error(f"Address {i} is not bytes: type={type(addr)}")

            # Batch classify addresses
            classifications = await self._batch_classify_addresses(addresses_to_classify)

            # Apply classifications to candidates
            classified_candidates = []
            for candidate in candidates:
                # FIXED: Normalize address for lookup
                if isinstance(candidate.address, bytes):
                    addr_bytes = candidate.address
                elif isinstance(candidate.address, str):
                    addr_bytes = bytes.fromhex(candidate.address.replace("0x", ""))
                else:
                    continue

                is_contract = classifications.get(addr_bytes, None)

                # Create new candidate with classification
                classified_candidate = WalletCandidate(
                    address=addr_bytes,
                    role=candidate.role,
                    source=candidate.source,
                    confidence=candidate.confidence,
                    event_name=candidate.event_name,
                    tx_hash=candidate.tx_hash,
                    log_index=candidate.log_index,
                    pool_address=candidate.pool_address,
                    gtl_key=candidate.gtl_key,
                    is_contract=is_contract,
                )

                # Adjust confidence based on classification
                if is_contract is True:
                    # Contract addresses get lower confidence
                    classified_candidate.confidence = min(60, candidate.confidence)
                elif is_contract is False:
                    # EOA addresses keep full confidence
                    pass
                else:
                    # Unknown classification gets reduced confidence
                    classified_candidate.confidence = min(40, candidate.confidence)

                classified_candidates.append(classified_candidate)

            return classified_candidates

        except Exception as e:
            self.logger.error(f"Candidate classification failed: {e}", exc_info=True)
            # Return original candidates with reduced confidence
            for candidate in candidates:
                candidate.confidence = min(40, candidate.confidence)
            return candidates

    async def _batch_classify_addresses(
        self, addresses: List[bytes]
    ) -> Dict[bytes, Optional[bool]]:
        """
        Classify multiple addresses using batch eth_getCode calls.
        Rate limiting and retries handled automatically by the adapter.

        Args:
            addresses: List of address bytes to classify

        Returns:
            Dictionary mapping address bytes to is_contract boolean
        """
        if not addresses:
            return {}

        try:
            # FIXED: Verify input types
            for i, addr in enumerate(addresses):
                if not isinstance(addr, bytes):
                    self.logger.error(f"Address {i} is not bytes: {type(addr)}")
                    raise TypeError(f"Expected bytes, got {type(addr)} at index {i}")

            # Check cache first
            uncached_addresses = []
            classifications = {}

            try:
                # Get cached classifications with TTL awareness
                cache_ttl_hours = self.config.get_int("fw_address_cache_ttl_hours", 24)
                cached = self.crud.get_cached_address_classifications(addresses, cache_ttl_hours)

                for addr in addresses:
                    # FIXED: Ensure addr is bytes for dict lookup
                    if not isinstance(addr, bytes):
                        uncached_addresses.append(addr)
                        continue

                    if addr in cached:
                        classifications[addr] = cached[addr]
                        self.logger.debug(f"Cache hit for address {addr.hex()[:8]}...")
                    else:
                        uncached_addresses.append(addr)

            except Exception as e:
                self.logger.warning(f"Cache lookup failed: {e}")
                uncached_addresses = addresses

            # Fetch code for uncached addresses
            # NO manual rate limiting - adapter handles it
            if uncached_addresses:
                self.logger.debug(f"Fetching code for {len(uncached_addresses)} uncached addresses")

                # Adapter handles rate limiting and retries automatically
                code_results = await self._rpc_batch_get_code(uncached_addresses)

                for addr_bytes, code in code_results.items():
                    if code is None:
                        # Failed to fetch - mark as unknown
                        classifications[addr_bytes] = None
                    elif code == b"" or code == b"\x00":
                        # Empty code = EOA
                        classifications[addr_bytes] = False
                    else:
                        # Has code = Contract
                        classifications[addr_bytes] = True

                # Cache the new classifications with timestamp
                await self._cache_address_classifications(classifications)

            return classifications

        except Exception as e:
            self.logger.error(f"Batch address classification failed: {e}", exc_info=True)
            # Return empty dict on failure
            return {addr: None for addr in addresses}

    async def _cache_address_classifications(self, classifications: Dict[bytes, Optional[bool]]):
        """Cache address classifications in database (async wrapper for sync CRUD)."""
        cache_records = []
        for address, is_contract in classifications.items():
            if is_contract is not None:
                cache_records.append(
                    {"address": address, "is_contract": is_contract, "first_seen_block": None}
                )

        if cache_records:
            # Run the sync CRUD method in thread pool
            await asyncio.to_thread(self.crud.cache_address_classifications, cache_records)

    async def _rpc_batch_get_code(self, addresses: List[bytes]) -> Dict[bytes, Optional[bytes]]:
        """
        Batch eth_getCode RPC calls using NowNodes adapter's batch method.
        Rate limiting and retries are handled automatically by the adapter.

        Args:
            addresses: List of addresses to check

        Returns:
            Dictionary mapping address to code bytes (None if failed)
        """
        results = {}

        try:
            if not addresses:
                return results

            # Get NowNodes adapter
            adapter = self.api.get("nownodes")
            if not adapter:
                self.logger.error("NowNodes adapter not available")
                return {addr: None for addr in addresses}

            # Convert bytes addresses to hex strings for API call
            addr_hex_list = [f"0x{addr.hex()}" for addr in addresses]

            # Call batch method - rate limiting and retries handled internally
            self.logger.debug(f"Calling eth_getCode_batch for {len(addr_hex_list)} addresses")
            code_results = await adapter.eth_getCode_batch(addr_hex_list, block="latest")

            # Convert results back to bytes keys
            for addr_bytes, addr_hex in zip(addresses, addr_hex_list):
                code_hex = code_results.get(addr_hex, "0x")
                if code_hex and code_hex != "0x":
                    # Non-empty code = contract
                    results[addr_bytes] = bytes.fromhex(code_hex[2:])
                else:
                    # Empty code = EOA
                    results[addr_bytes] = b""

            self.logger.debug(f"eth_getCode_batch completed: {len(results)} results")

        except Exception as e:
            self.logger.error(f"Batch eth_getCode failed: {e}", exc_info=True)
            # Return None for all on complete failure
            results = {addr: None for addr in addresses}

        return results

    def cache_address_classifications(self, addresses: List[Dict[str, Any]]) -> int:
        """
        Cache address classifications in bulk.

        Args:
            addresses: List of address classification records

        Returns:
            Number of addresses cached
        """
        try:
            if not addresses:
                return 0

            insert_sql = """
                INSERT INTO AddressDirectory
                (AdAddress, AdIsContract, AdFirstSeenBlock)
                VALUES (%s, %s, %s)
                ON DUPLICATE KEY UPDATE
                AdIsContract = VALUES(AdIsContract),
                AdUpdatedAt = NOW()
            """

            values = []
            for addr in addresses:
                values.append((addr["address"], addr["is_contract"], addr.get("first_seen_block")))

            result = self.executor.execute_many(insert_sql, values)

            # Extract count from BatchResult
            cached = getattr(result, "rows_affected", 0) or len(values)

            if cached > 0:
                self.logger.debug(f"Cached {cached} address classifications")

            return cached

        except Exception as e:
            self.logger.error(f"Failed to cache address classifications: {e}")
            return 0

    async def _apply_transaction_fallback(
        self, logs: List[Dict[str, Any]]
    ) -> List[WalletCandidate]:
        """
        Infer wallet from tx.from for logs that had no event-derived addresses.
        Ensures ALL required fields are populated.
        """
        results: List[WalletCandidate] = []
        try:
            # Build lookup map for log metadata
            log_metadata = {}
            for log in logs:
                txh = log.get("ScpGtlTxHashBin") or log.get("GtlTxHash")
                if isinstance(txh, str):
                    txh = bytes.fromhex(txh.replace("0x", ""))
                if txh:
                    log_metadata[txh] = log

            # Unique tx hashes
            tx_hashes = list(log_metadata.keys())
            self.logger.debug(f"_apply_transaction_fallback txhash {len(tx_hashes)}")

            if not tx_hashes:
                return results

            # Fetch metadata (uses cache + RPC as needed)
            meta = await self._batch_fetch_transaction_metadata(tx_hashes, include_input=False)

            # Build candidates with ALL required fields
            for txh, log in log_metadata.items():
                if txh not in meta:
                    continue

                from_hex = meta[txh].get("from_address")
                if not from_hex:
                    continue

                try:
                    addr_b20 = bytes.fromhex(
                        from_hex[2:] if from_hex.startswith("0x") else from_hex
                    )
                except Exception:
                    continue

                # Extract ALL required fields from log
                li = log.get("ScpGtlLogIndex") or log.get("GtlLogIndex")
                li_int = int(li) if li is not None else None

                # GTL Key (REQUIRED)
                gtl_key = log.get("ScpGtlKey")
                if gtl_key is None:
                    self.logger.warning(f"Missing ScpGtlKey in fallback log, skipping")
                    continue
                gtl_key = int(gtl_key)

                # Pool Address (REQUIRED)
                pool_address = log.get("ScpGtlAddressBin") or log.get("GtlAddress")
                if isinstance(pool_address, str):
                    pool_address = bytes.fromhex(pool_address.replace("0x", ""))
                if not pool_address or len(pool_address) != 20:
                    self.logger.warning(f"Missing pool address in fallback log, skipping")
                    continue

                # tx.from is almost always an EOA good fallback signal
                results.append(
                    WalletCandidate(
                        address=addr_b20,  # REQUIRED
                        role="tx.from",  # REQUIRED
                        confidence=80,  # REQUIRED
                        source="tx",  # REQUIRED
                        # REQUIRED (descriptive default)
                        event_name="TransactionFallback",
                        tx_hash=txh,  # REQUIRED
                        log_index=li_int,  # Optional
                        pool_address=pool_address,  # REQUIRED
                        gtl_key=gtl_key,  # REQUIRED
                    )
                )

            return results

        except Exception as e:
            self.logger.error(f"TX fallback failed: {e}", exc_info=True)
            return results

    async def _apply_router_fallback(self, logs: List[Dict[str, Any]]) -> List[WalletCandidate]:
        """
        Extract 'recipient' from common router calls (head word #4) and emit as wallet candidate.
        """
        candidates: List[WalletCandidate] = []
        try:
            # Collect tx metadata with input for only the tx's we need
            txhs = list(
                {
                    log.get("ScpGtlTxHashBin") or log.get("GtlTxHash")
                    for log in logs
                    if (log.get("ScpGtlTxHashBin") or log.get("GtlTxHash"))
                }
            )
            if not txhs:
                return candidates

            meta = await self._batch_fetch_transaction_metadata(txhs, include_input=True)

            # Known selectors where 'to' is head[3] (word index 3)
            selectors_head3_to = {
                "0x38ed1739",  # swapExactTokensForTokens
                "0x18cbafe5",  # swapExactETHForTokens
                "0x8803dbee",  # swapExactTokensForETH
                "0xfb3bdb41",  # swapExactETHForTokensSupportingFeeOnTransferTokens
                "0x5c11d795",  # swapExactTokensForETHSupportingFeeOnTransferTokens
                "0x472b43f3",  # swapExactTokensForTokensSupportingFeeOnTransferTokens
            }

            for log in logs:
                txh = log.get("ScpGtlTxHashBin") or log.get("GtlTxHash")
                li = log.get("ScpGtlLogIndex") or log.get("GtlLogIndex")
                li_int = int(li) if li is not None else None
                if not txh or txh not in meta:
                    continue

                tx = meta[txh]
                to_hex = tx.get("to_address")
                data = tx.get("input")  # hex string with '0x' or None
                if not data or len(data) < 10:
                    continue

                selector = data[:10].lower()
                if selector not in selectors_head3_to:
                    continue  # skip unknown selector

                # Parse head word #3 (0-based) bytes 4 + 32*3 .. 4 + 32*4
                try:
                    # Remove '0x' and skip 4 selector bytes (8 hex chars)
                    body = data[10:]
                    # first 5 words (amountIn, amountOutMin, path_ptr, to,
                    # deadline)
                    head = body[: (32 * 5) * 2]
                    # hex chars of word #3
                    word3 = head[(32 * 3) * 2 : (32 * 4) * 2]
                    # Rightmost 20 bytes are the address
                    rcpt_hex = "0x" + word3[-40:]
                    rcpt_b20 = bytes.fromhex(rcpt_hex[2:])

                    # Extract required fields from log
                    pool_address = log.get("ScpGtlAddressBin") or log.get("GtlAddress")
                    if isinstance(pool_address, str):
                        pool_address = bytes.fromhex(pool_address.replace("0x", ""))

                    gtl_key = log.get("ScpGtlKey")
                    if gtl_key is None:
                        continue
                    gtl_key = int(gtl_key)

                    # Validate
                    if not pool_address or len(pool_address) != 20:
                        continue

                    candidates.append(
                        WalletCandidate(
                            address=rcpt_b20,
                            role="recipient",
                            confidence=90,
                            source="router",
                            event_name="RouterSwap",
                            tx_hash=txh,
                            log_index=li_int,
                            pool_address=pool_address,
                            gtl_key=gtl_key,
                        )
                    )
                except Exception:
                    # If parsing fails, just skip this tx; we avoid
                    # hard-failing the batch
                    continue

            return candidates

        except Exception as e:
            self.logger.error(f"Router fallback failed: {e}")
            return candidates

    async def _batch_fetch_transaction_metadata(
        self, tx_hashes: List[str], include_input: bool = False
    ) -> Dict[str, Dict[str, Any]]:
        """
        Batch fetch transaction metadata using APIFacade.

        Args:
            tx_hashes: List of transaction hashes
            include_input: Whether to include input data

        Returns:
            Dictionary mapping tx_hash to metadata
        """
        metadata = {}

        try:
            # Check cache first
            uncached_hashes = []
            for tx_hash in tx_hashes:
                cached_tx = self.crud.get_transaction_metadata(tx_hash)
                if cached_tx:
                    metadata[tx_hash] = {
                        "from_address": (
                            f"0x{cached_tx['TxFrom'].hex()}" if cached_tx["TxFrom"] else None
                        ),
                        "to_address": f"0x{cached_tx['TxTo'].hex()}" if cached_tx["TxTo"] else None,
                        "input": (
                            cached_tx["TxInput"].hex()
                            if cached_tx["TxInput"] and include_input
                            else None
                        ),
                        "block_number": cached_tx["TxBlockNumber"],
                        "status": cached_tx["TxStatus"],
                    }
                else:
                    uncached_hashes.append(tx_hash)

            batch_results = {}
            # Fetch uncached transactions
            if uncached_hashes:
                # Get adapter for batch call
                adapter = self.api.get("nownodes")
                if not adapter:
                    self.logger.error("NowNodes adapter not available for batch transaction fetch")
                    return metadata  # Return what we have from cache

                try:
                    # Use batch method if available
                    if hasattr(adapter, "eth_getTransactionByHash_batch"):

                        batch_results = await adapter.eth_getTransactionByHash_batch(
                            uncached_hashes
                        )
                        # print(f"                  batch_results {batch_results}")
                        self.logger.debug(
                            f"_batch_fetch_transaction_metadata batch_results {len(batch_results)} "
                        )
                    else:
                        # Fallback to individual calls
                        for tx_hash in uncached_hashes:
                            try:
                                tx_data = await self.api.get_transaction_by_hash(tx_hash)
                                if tx_data:
                                    batch_results[tx_hash] = tx_data
                            except Exception as e:
                                self.logger.warning(f"Failed to fetch transaction {tx_hash}: {e}")
                                continue

                except Exception as e:
                    self.logger.error(f"Batch transaction fetch failed: {e}")
                    return metadata  # Return what we have from cache

            # Process and cache results
            cache_records = []
            for tx_hash, tx_data in batch_results.items():
                if tx_data:
                    # Fix: Handle blockNumber that might be int or hex string
                    block_num = tx_data.get("blockNumber")
                    if block_num is not None:
                        if isinstance(block_num, int):
                            block_number = block_num
                        elif isinstance(block_num, str):
                            block_number = (
                                int(block_num, 16) if block_num.startswith("0x") else int(block_num)
                            )
                        else:
                            block_number = None
                    else:
                        block_number = None

                    parsed_data = {
                        "from_address": tx_data.get("from"),
                        "to_address": tx_data.get("to"),
                        "input": tx_data.get("input") if include_input else None,
                        "block_number": block_number,
                        "status": 1,  # Assume success if transaction exists
                    }

                    metadata[tx_hash] = parsed_data

                    # Prepare for caching
                    cache_records.append(
                        {
                            "hash": tx_hash,
                            "from_address": (
                                bytes.fromhex(parsed_data["from_address"][2:])
                                if parsed_data["from_address"]
                                else None
                            ),
                            "to_address": (
                                bytes.fromhex(parsed_data["to_address"][2:])
                                if parsed_data["to_address"]
                                else None
                            ),
                            "input": (
                                bytes.fromhex(parsed_data["input"][2:])
                                if parsed_data["input"]
                                else None
                            ),
                            "block_number": parsed_data["block_number"],
                            "status": parsed_data["status"],
                        }
                    )

            # Cache transaction metadata
            if cache_records:
                self.crud.cache_transaction_metadata(cache_records)

        except Exception as e:
            self.logger.error(f"Batch transaction metadata fetch failed: {e}")

        return metadata

    async def _maybe_await(maybe_coro):
        if inspect.isawaitable(maybe_coro):
            return await maybe_coro
        return maybe_coro

    async def _rpc_batch_get_transaction(
        self, tx_hashes: List[str]
    ) -> Dict[str, Optional[Dict[str, Any]]]:
        """
        Batch fetch transactions using NowNodes adapter's batch method.
        Rate limiting and retries are handled automatically by the adapter.

        Args:
            tx_hashes: List of transaction hashes

        Returns:
            Dict mapping tx_hash to transaction data (or None if not found/failed)
        """
        results: Dict[str, Optional[Dict[str, Any]]] = {}

        try:
            if not tx_hashes:
                return results

            # Get NowNodes adapter
            adapter = self.api.get("nownodes")
            if not adapter:
                self.logger.error("NowNodes adapter not available")
                return {tx_hash: None for tx_hash in tx_hashes}

            # Call batch method - rate limiting and retries handled internally
            self.logger.debug(
                f"Calling eth_getTransactionByHash_batch for {len(tx_hashes)} transactions"
            )
            batch_results = await self._rpc_batch_get_transaction(uncached_hashes)
            if not isinstance(batch_results, dict):
                self.logger.warning("Unexpected batch_results type; skipping cache step")
                batch_results = {}

            # batch_results is already Dict[str, Optional[Dict]]
            results = batch_results

            self.logger.debug(f"eth_getTransactionByHash_batch completed: {len(results)} results")

        except Exception as e:
            self.logger.error("Batch transaction fetch failed: %s", e, exc_info=True)
            results = {tx_hash: None for tx_hash in tx_hashes}

        return results

    def _filter_infrastructure_addresses(
        self, candidates: List[WalletCandidate]
    ) -> List[WalletCandidate]:
        """
        Filter out known infrastructure addresses.
        """
        filtered_candidates = []
        try:
            for candidate in candidates:
                if candidate.address not in self._infrastructure_cache:
                    infrastructure_role = self.crud.is_infrastructure_address(candidate.address)
                    if not infrastructure_role:
                        filtered_candidates.append(candidate)
                    else:
                        self.logger.debug(
                            f"Filtered infrastructure address: {candidate.address.hex()} ({infrastructure_role})"
                        )
                else:
                    self.logger.debug(
                        f"Filtered cached infrastructure address: {candidate.address.hex()}"
                    )
        except Exception as e:
            self.logger.error(f"Infrastructure filtering failed: {e}")
            filtered_candidates = candidates
        return filtered_candidates

    async def _emit_wallet_interactions(self, candidates: List[WalletCandidate]) -> int:
        """
        Emit wallet interactions to the database.
        STRICTLY validates and canonicalizes ALL required fields before insertion.

        Maps:
          role aliases {'from','to','sender','recipient','tx.from','tx.to'}
            - 'sender'     'from'
            - 'recipient'  'to'
            - 'tx_from'    'tx.from'
            - 'tx_to'      'tx.to'
          source aliases  {'event','tx','function','router'}
            - 'fn'/'func'  'function'
            - 'txhash'     'tx'
        """
        import asyncio

        try:
            if not candidates:
                return 0

            self.logger.debug(f"Emitting {len(candidates)} wallet interactions")

            def _canon_role(s: str) -> str:
                s = (s or "").strip().lower()
                if s in ("sender",):
                    return "from"
                if s in ("recipient",):
                    return "to"
                if s in ("tx_from",):
                    return "tx.from"
                if s in ("tx_to",):
                    return "tx.to"
                # leave as-is for 'from','to','tx.from','tx.to' or any explicit
                # custom roles
                return s[:32]

            def _canon_source(s: str) -> str:
                s = (s or "").strip().lower()
                if s in ("fn", "func"):
                    return "function"
                if s in ("txhash",):
                    return "tx"
                # allow 'event','tx','function','router' and future narrow
                # values
                return s[:16]

            def _canon_tx_str(h: str | bytes | None) -> str | None:
                if h is None:
                    return None
                if isinstance(h, (bytes, bytearray)):
                    h = h.hex()
                h = h.strip().lower()
                if h.startswith("0x"):
                    h = h[2:]
                if len(h) % 2 != 0:
                    h = "0" + h
                if len(h) != 64:
                    return None
                return "0x" + h  # VARCHAR(66) in DB

            interactions: list[dict] = []
            skipped_count = 0

            # De-dupe in-process by the table's UNIQUE KEY to reduce ON DUP churn
            # UNIQUE (WiWallet, WiPool, WiTxHash, WiRole)
            seen = set()

            for idx, c in enumerate(candidates):
                # --- WiWallet: BINARY(20) (bytes length 20)
                wallet_address = c.address
                if (
                    not wallet_address
                    or not isinstance(wallet_address, (bytes, bytearray))
                    or len(wallet_address) != 20
                ):
                    self.logger.error(f"Candidate {idx}: Invalid wallet address, skipping")
                    skipped_count += 1
                    continue

                # --- WiPool: BINARY(20) (bytes length 20)
                pool_address = c.pool_address
                if (
                    not pool_address
                    or not isinstance(pool_address, (bytes, bytearray))
                    or len(pool_address) != 20
                ):
                    self.logger.error(f"Candidate {idx}: Invalid pool address, skipping")
                    skipped_count += 1
                    continue

                # --- WiTxHash: VARCHAR(66) ('0x' + 64 lower-hex)
                tx_hash_str = _canon_tx_str(c.tx_hash)
                if not tx_hash_str:
                    self.logger.error(f"Candidate {idx}: Invalid tx_hash, skipping")
                    skipped_count += 1
                    continue

                # --- WiScpKey: BIGINT UNSIGNED
                gtl_key = c.gtl_key
                try:
                    gtl_key = int(gtl_key)
                    if gtl_key < 0:
                        raise ValueError("negative")
                except Exception:
                    self.logger.error(f"Candidate {idx}: Invalid gtl_key={c.gtl_key}, skipping")
                    skipped_count += 1
                    continue

                # --- WiEventName: VARCHAR(128)
                event_name = (c.event_name or "Unknown").strip()[:128]

                # --- WiRole: VARCHAR(32)
                role = _canon_role(c.role)
                if not role:
                    self.logger.error(f"Candidate {idx}: Missing role, skipping")
                    skipped_count += 1
                    continue

                # --- WiConfidence: TINYINT [0..100]
                try:
                    confidence = int(round(float(c.confidence if c.confidence is not None else 0)))
                except Exception:
                    confidence = 0
                confidence = max(0, min(100, confidence))

                # --- WiSource: VARCHAR(16)
                source = _canon_source(c.source or "unknown")
                if not source:
                    source = "unknown"

                # In-process dedupe key (wallet,pool,tx,role)
                uniq = (wallet_address, pool_address, tx_hash_str, role)
                if uniq in seen:
                    continue
                seen.add(uniq)

                interactions.append(
                    {
                        "wallet": wallet_address,  # bytes(20)
                        "pool": pool_address,  # bytes(20)
                        "tx_hash": tx_hash_str,  # '0x'+64 lower-hex
                        "gtl_key": gtl_key,  # int
                        "event_name": event_name,  # str<=128
                        "role": role,  # str<=32
                        "confidence": confidence,  # 0..100
                        "source": source,  # str<=16
                    }
                )

            if skipped_count > 0:
                self.logger.warning(
                    f"Skipped {skipped_count}/{len(candidates)} candidates due to missing/invalid fields"
                )

            if not interactions:
                self.logger.debug("No valid interactions to emit after validation")
                return 0

            # Optional: preview first row
            try:
                i0 = interactions[0]
                self.logger.debug(
                    "First interaction wallet=%s pool=%s tx=%s scp=%s ev=%s role=%s conf=%s src=%s",
                    i0.get("wallet").hex(),
                    i0.get("pool").hex(),
                    i0.get("tx_hash"),
                    i0.get("gtl_key"),
                    i0.get("event_name"),
                    i0.get("role"),
                    i0.get("confidence"),
                    i0.get("source"),
                )
            except Exception:
                pass

            # Persist via CRUD (sync) in a thread so callers can safely `await`
            # this coroutine
            try:
                inserted_count = await asyncio.to_thread(
                    self.crud.upsert_wallet_interactions, interactions
                )
            except Exception as e:
                self.logger.error("Emit WalletInteractions failed: %s", e, exc_info=True)
                return 0

            if inserted_count:
                self.logger.info(
                    "Successfully emitted %d/%d wallet interactions",
                    inserted_count,
                    len(interactions),
                )
            else:
                self.logger.debug("Emitted 0/%d wallet interactions", len(interactions))

            return int(inserted_count)

        except Exception as e:
            self.logger.error(f"Failed to emit wallet interactions: {e}", exc_info=True)
            return 0

    async def validate_service_health(self) -> Dict[str, Any]:
        """
        Validate service health and dependencies.

        Returns:
            Dictionary with health status
        """
        health_status = {"status": "healthy", "checks": {}, "timestamp": datetime.now().isoformat()}

        try:
            # Check database connectivity
            try:
                health_stats = self.crud.get_processing_health_stats()
                health_status["checks"]["database"] = "healthy" if health_stats else "unhealthy"
            except Exception as e:
                health_status["checks"]["database"] = f"unhealthy: {e}"
                health_status["status"] = "degraded"

            # Check API facade - use simple RPC call instead of non-existent
            # health method
            try:
                # Test with a simple eth_blockNumber call
                block_response = await self.api.eth_call_rpc("eth_blockNumber", [])
                health_status["checks"]["api_facade"] = "healthy" if block_response else "unhealthy"
            except Exception as e:
                health_status["checks"]["api_facade"] = f"unhealthy: {e}"
                health_status["status"] = "degraded"

            # Check cache sizes
            health_status["checks"]["caches"] = {
                "abi_cache_size": len(self._abi_cache),
                "address_cache_size": len(self._address_classification_cache),
                "infrastructure_cache_size": len(self._infrastructure_cache),
            }

            # Overall status determination
            unhealthy_checks = [
                k
                for k, v in health_status["checks"].items()
                if isinstance(v, str) and "unhealthy" in v
            ]

            if unhealthy_checks:
                health_status["status"] = "unhealthy" if len(unhealthy_checks) > 1 else "degraded"

        except Exception as e:
            health_status["status"] = "unhealthy"
            health_status["error"] = str(e)

        return health_status

    def clear_caches(self):
        """Clear all in-memory caches."""
        try:
            self._abi_cache.clear()
            self._address_classification_cache.clear()
            self._event_signature_cache.clear()

            # Re-initialize common events
            self._initialize_common_events()

            self.logger.info("Service caches cleared")

        except Exception as e:
            self.logger.error(f"Cache clearing failed: {e}")

    async def fetch_tx_meta(self, tx_hashes: List[str]) -> Dict[str, Dict[str, Any]]:
        """
        Batch-fetch transaction metadata and cache to Transactions.
        Returns { tx_hash: { 'from': bytes20, 'to': bytes20|None, 'input': bytes|None, 'blockNumber': int } }
        """
        if not tx_hashes:
            return {}

        # 1) ask CRUD for any cached tx rows
        cached_map: Dict[str, Dict[str, Any]] = {}
        try:
            cached_rows = self.crud.get_transaction_metadata(tx_hashes)
            if cached_rows:
                for txh, row in cached_rows.items() if isinstance(cached_rows, dict) else []:
                    cached_map[txh] = {
                        "from": f"0x{row['TxFrom'].hex()}" if row.get("TxFrom") else None,
                        "to": f"0x{row['TxTo'].hex()}" if row.get("TxTo") else None,
                        "input": row["TxInput"].hex() if row.get("TxInput") else None,
                        "blockNumber": row.get("TxBlockNumber"),
                    }
        except Exception:
            pass

        # 2) build fetch list
        need = [h for h in tx_hashes if h not in cached_map]

        # 3) fetch missing using the same facade path as
        # _rpc_batch_get_transaction
        fetched: Dict[str, Dict[str, Any]] = {}
        if need:
            rpc_map = await self._rpc_batch_get_transaction(need)
            to_upsert = []
            for txh, tx in rpc_map.items():
                if not tx:
                    continue
                meta = {
                    "from": tx.get("from"),
                    "to": tx.get("to"),
                    "input": tx.get("input"),
                    "blockNumber": _parse_block_number(tx.get("blockNumber")),
                }
                fetched[txh] = {
                    "from": meta["from"],
                    "to": meta["to"],
                    "input": meta["input"],
                    "blockNumber": meta["blockNumber"],
                }
                to_upsert.append(
                    {
                        "hash": txh.lower(),
                        "from_address": bytes.fromhex(meta["from"][2:]) if meta["from"] else None,
                        "to_address": bytes.fromhex(meta["to"][2:]) if meta["to"] else None,
                        "input": bytes.fromhex(meta["input"][2:]) if meta["input"] else None,
                        "block_number": meta["blockNumber"],
                        "status": 1,
                    }
                )

            if to_upsert:
                try:
                    self.crud.cache_transaction_metadata(to_upsert)
                except Exception:
                    pass

        # 4) merge and return
        return {**cached_map, **fetched}

    async def _fallback_tx_inspect(self, log_record: Dict[str, Any]) -> List[WalletCandidate]:
        """Alias for transaction fallback."""
        return await self._apply_transaction_fallback([log_record])

    async def _fallback_router_decode(self, log_record: Dict[str, Any]) -> List[WalletCandidate]:
        """Alias for router fallback."""
        return await self._apply_router_fallback([log_record])

    async def _dedupe_and_emit(self, candidates: List[WalletCandidate]) -> List[WalletCandidate]:
        """Deduplicate candidates and emit wallet interactions."""
        if not candidates:
            return []

        self.logger.debug(f"Processing {len(candidates)} candidates for deduplication")

        # Filter infrastructure addresses
        filtered_candidates = self._filter_infrastructure_addresses(candidates)
        self.logger.debug(f"After infrastructure filtering: {len(filtered_candidates)} candidates")

        # Deduplicate by (address, tx_hash, role)
        unique_candidates = []
        seen = set()

        for candidate in filtered_candidates:
            # Convert address to hex for consistent hashing
            addr_hex = (
                candidate.address.hex()
                if isinstance(candidate.address, bytes)
                else str(candidate.address)
            )
            key = (addr_hex, candidate.tx_hash, candidate.role)
            if key not in seen:
                seen.add(key)
                unique_candidates.append(candidate)

        self.logger.debug(f"After deduplication: {len(unique_candidates)} unique candidates")
        # Emit wallet interactions
        if unique_candidates:
            try:
                interaction_count = await self._emit_wallet_interactions(unique_candidates)
                self.logger.debug(f"Emitted {interaction_count} wallet interactions")
            except Exception as e:
                self.logger.error(f"Failed to emit wallet interactions: {e}")

        return unique_candidates

    def _get_function_heuristic(self, selector: bytes) -> Optional[Dict[str, Any]]:
        """Get function heuristic from cache or database."""
        if selector in self._function_heuristic_cache:
            return self._function_heuristic_cache[selector]

        # Query database
        try:
            func_data = self.crud.get_function_heuristic(selector)
            if func_data:
                self._function_heuristic_cache[selector] = func_data
                return func_data
        except Exception as e:
            self.logger.warning(f"Failed to get function heuristic for {selector.hex()}: {e}")

        return None

    def start_even_odd_prefetchers(self, workers_per_parity: int = 2):
        """
        Spawn multiple long-running background tasks that consume from a shared queue.
        Provider is chosen **per block** (bn % 2): even → NowNodes, odd → Alchemy.

        Args:
            workers_per_parity: Number of workers per parity (default: 2)
                               Total workers = workers_per_parity * 2
        """
        if not getattr(self, "prefetch_queue", None):
            maxsize = int(self.config.get("fw_block_prefetch_queue_max", 2000))
            self.prefetch_queue = asyncio.Queue(maxsize=maxsize)
            self._seen_blocks = set()

        # Get worker count from config (can override)
        try:
            workers_per_parity = int(self.config.get("fw_block_prefetch_workers_per_parity", 2))
        except Exception:
            workers_per_parity = 2

        # Clamp to reasonable range
        workers_per_parity = max(1, workers_per_parity)

        loop = asyncio.get_running_loop()
        tasks = []

        # Spawn even-parity workers (NowNodes)
        for i in range(workers_per_parity):
            worker_id = f"prefetch-even-{i+1}"
            task = loop.create_task(self._prefetch_loop(parity=0, worker_id=worker_id))
            tasks.append(task)
            self.logger.info("✅ Spawned block prefetch worker: even-%d (NowNodes)", i + 1)

        # Spawn odd-parity workers (Alchemy)
        for i in range(workers_per_parity):
            worker_id = f"prefetch-odd-{i+1}"
            task = loop.create_task(self._prefetch_loop(parity=1, worker_id=worker_id))
            tasks.append(task)
            self.logger.info("✅ Spawned block prefetch worker: odd-%d (Alchemy)", i + 1)

        total_workers = len(tasks)
        self.logger.info(
            "Block prefetch workers started: %d total (%d per parity, shared queue)",
            total_workers,
            workers_per_parity,
        )

        # Store all tasks for cleanup
        self._prefetch_tasks = tasks

        # Backward compatibility: keep first even/odd task references
        self._task_even = tasks[0] if tasks else None
        self._task_odd = tasks[workers_per_parity] if len(tasks) > workers_per_parity else None

        return tuple(tasks)

    async def enqueue_block_for_prefetch(self, block_number: int) -> None:
        """
        Called by indexers when a block is first observed.
        Ensures BlockOrder row exists, obtains BoKey, and enqueues (BoKey, block).
        """
        # Defensive guards in case of unusual construction order
        if not hasattr(self, "_seen_blocks") or self._seen_blocks is None:
            self._seen_blocks = set()
        if not hasattr(self, "prefetch_queue") or self.prefetch_queue is None:
            import asyncio

            try:
                qmax = int(self.config.get("fw_block_prefetch_queue_max", 2000))
            except Exception:
                qmax = 2000
            self.logger.info("block_enq: qmax=%s seen=%s", qmax)
            self.prefetch_queue = asyncio.Queue(maxsize=qmax)

        # self.logger.info("block_enq: queued bn=%s seen=%s", block_number, str(block_number in self._seen_blocks))

        if block_number in self._seen_blocks:
            return

        # Make sure BlockOrder has the row
        self.crud.ensure_blockorder_for_block(block_number)
        bokey = self.crud.get_bokey_for_block(block_number)
        # self.logger.info("block_enq: queued bn=%s bokey=%s", block_number, bokey)

        if bokey is None:
            print(f"ALCHDBG block_enq: SKIP bn={block_number} (no BoKey yet)")
            return  # defensively skip; next pass will re-try

        slot = bokey % 2
        item = (bokey, block_number)
        await self.prefetch_queue.put(item)
        self._seen_blocks.add(block_number)

        # Helpful debug line (mirrors your existing format)
        # self.logger.info("block_enq: queued bn=%s (BoKey=%s, slot=%s/2)", block_number, bokey, slot)

    async def _prefetch_loop(self, parity: int, worker_id: str = None):
        """
        Continuously consume blocks from prefetch queue and fetch via appropriate provider.

        Args:
            parity: 0 for even (NowNodes), 1 for odd (Alchemy)
            worker_id: Unique identifier for this worker (for logging)
        """
        if worker_id is None:
            worker_id = f"prefetch-{'even' if parity == 0 else 'odd'}"

        provider_name = "NowNodes" if parity == 0 else "Alchemy"

        self.logger.info(
            "Block prefetch worker [%s] started: parity=%d (%s)",
            worker_id,
            parity,
            provider_name,
        )

        import asyncio
        import json
        import time

        backoff_ms = int(self.config.get("fw_block_prefetch_backoff_ms", 500))
        max_retries = int(self.config.get("fw_block_prefetch_max_retries", 3))
        batch_max = int(self.config.get("fw_block_prefetch_batch_blocks", 50))
        store_raw = str(self.config.get("fw_blockraw_enabled", "true")).lower() in {
            "1",
            "true",
            "yes",
            "on",
        }

        def _norm_slug(s: str) -> str:
            s = (s or "").strip().lower()
            if s in {"nn", "nownodes"}:
                return "nn"
            if s in {"ay", "alchemy"}:
                return "ay"
            return "nn"

        # Design contract: even → nn, odd → ay (config can still say "nn"/"ay")
        even_slug = _norm_slug(self.config.get("fw_parity_even", "nn"))
        odd_slug = _norm_slug(self.config.get("fw_parity_odd", "ay"))

        def _to_adapter(slug: str) -> str:
            return "nownodes" if slug == "nn" else "alchemy"

        def _to_label(slug: str) -> str:
            return "nownodes" if slug == "nn" else "alchemy"

        async def _fetch_one(adapter, bn: int):
            def _call():
                if hasattr(adapter, "get_block"):
                    return adapter.get_block(number=bn, include_txs=True)
                if hasattr(adapter, "get_block_by_number"):
                    tag = f"0x{int(bn):x}"
                    try:
                        return adapter.get_block_by_number(tag, True)
                    except TypeError:
                        return adapter.get_block_by_number(tag)
                raise RuntimeError("adapter has no get_block|get_block_by_number")

            return await asyncio.to_thread(_call)

        async def _process_chunk(provider_slug: str, items: list[tuple[int, int]]):
            """
            Fetch a homogeneous chunk (all nn or all ay), then persist via SP:
              sp_UpsertBlocksAndTx_FromJsonBatch

            items: list[(BoKey, block_number)]
            """
            if not items:
                return

            # 'nownodes' or 'alchemy'
            adapter_name = _to_adapter(provider_slug)
            adapter = (getattr(self.api, "_adapters", {}) or {}).get(adapter_name) or getattr(
                self.api, adapter_name, None
            )

            block_nums = [bn for _, bn in items]
            first_bn, last_bn = min(block_nums), max(block_nums)

            # Mark BlockFetch as in-progress for each block in this chunk
            for bokey, bn in items:
                try:
                    self.crud.blockfetch_begin(
                        block_number=int(bn),
                        parity=(int(bokey) & 1),
                        provider=provider_slug,  # slug: 'nn' or 'ay'; CRUD maps to ENUM
                    )
                except Exception as be:
                    self.logger.debug("blockfetch_begin failed bn=%s err=%s", bn, be)

            # 'nownodes' or 'alchemy'
            provider_label = _to_label(provider_slug)

            # *** NEW: log worker_id + first/last block for this chunk ***
            self.logger.info(
                "prefetch(worker=%s, parity=%s, provider=%s/%s, slug=%s): "
                "fetching %d block(s) [%d..%d]",
                worker_id,
                "even" if provider_slug == "nn" else "odd",
                provider_label,
                adapter_name,
                provider_slug,
                len(block_nums),
                first_bn,
                last_bn,
            )

            if adapter is None:
                self.logger.error("prefetch: no adapter for %s (%s)", provider_slug, adapter_name)
                for _, bn in items:
                    self.crud.blockfetch_finish(
                        block_number=int(bn),
                        ok=False,
                        err_code="no_adapter",
                        err_msg=adapter_name,
                    )
                return

            attempt = 0
            while attempt < max_retries:
                try:
                    # Parallel RPC fetch for all blocks in this chunk
                    results = await asyncio.gather(
                        *[_fetch_one(adapter, int(bn)) for bn in block_nums],
                        return_exceptions=True,
                    )

                    rpc_envelope_batch: list[dict] = []
                    included_items: list[tuple[int, int]] = []
                    expected_total_txs = 0

                    for (bokey, bn), blk in zip(items, results):
                        if isinstance(blk, Exception) or not blk:
                            err_msg = (
                                str(getattr(blk, "args", ["null_block"])[0])
                                if isinstance(blk, Exception)
                                else "null_block"
                            )
                            self.logger.warning(
                                "prefetch: RPC failed worker=%s bn=%s provider=%s: %s",
                                worker_id,
                                bn,
                                provider_slug,
                                err_msg,
                            )
                            self.crud.blockfetch_finish(
                                block_number=int(bn),
                                ok=False,
                                err_code="rpc_error",
                                err_msg=err_msg[:250],
                            )
                            continue

                        txs = blk.get("transactions") or []
                        expected_total_txs += len(txs)

                        rpc_envelope_batch.append(
                            {"jsonrpc": "2.0", "id": len(rpc_envelope_batch) + 1, "result": blk}
                        )
                        included_items.append((bokey, bn))

                    # If nothing survived (all RPC failed), we’re done for this
                    # chunk
                    if not rpc_envelope_batch:
                        return

                    try:
                        blocks_json = json.dumps(rpc_envelope_batch, separators=(",", ":"))
                    except Exception as enc_err:
                        self.logger.error(
                            "prefetch: JSON encode failed worker=%s provider=%s bn_range=[%d..%d]: %s",
                            worker_id,
                            provider_label,
                            first_bn,
                            last_bn,
                            enc_err,
                        )
                        for _, bn in included_items:
                            self.crud.blockfetch_finish(
                                block_number=int(bn),
                                ok=False,
                                err_code="json_encode_failed",
                                err_msg=str(enc_err)[:250],
                            )
                        return

                    # Derive a numeric suffix for the SP worker id (nn1..nn20 /
                    # ay1..ay20)
                    suffix = "1"
                    try:
                        import re as _re

                        m = _re.search(r"(\d+)$", str(worker_id))
                        if m:
                            suffix = m.group(1)
                    except Exception:
                        pass

                    if parity == 0:
                        sp_worker_id = f"nn{suffix}"
                    else:
                        sp_worker_id = f"ay{suffix}"

                    try:
                        bp, tp = self.crud.upsert_blocks_and_txs_from_json_batch(
                            worker_id=sp_worker_id,
                            provider=provider_label,
                            blocks_json=blocks_json,
                        )
                    except Exception as sp_err:
                        self.logger.error(
                            "prefetch: SP sp_UpsertBlocksAndTx_FromJsonBatch failed "
                            "worker=%s provider=%s bn_range=[%d..%d]: %s",
                            worker_id,
                            provider_label,
                            first_bn,
                            last_bn,
                            sp_err,
                        )
                        for _, bn in included_items:
                            self.crud.blockfetch_finish(
                                block_number=int(bn),
                                ok=False,
                                err_code="sp_call_failed",
                                err_msg=str(sp_err)[:250],
                            )
                        return

                    expected_blocks = len(included_items)
                    if bp != expected_blocks or tp != expected_total_txs:
                        self.logger.error(
                            "prefetch: SP upsert mismatch worker=%s provider=%s "
                            "bn_range=[%d..%d]: expected blocks=%d txs=%d, got blocks=%d txs=%d",
                            worker_id,
                            provider_label,
                            first_bn,
                            last_bn,
                            expected_blocks,
                            expected_total_txs,
                            bp,
                            tp,
                        )
                    else:
                        self.logger.debug(
                            "prefetch: SP upsert ok worker=%s provider=%s bn_range=[%d..%d]: "
                            "blocks=%d txs=%d",
                            worker_id,
                            provider_label,
                            first_bn,
                            last_bn,
                            bp,
                            tp,
                        )

                    return  # chunk done

                except Exception as batch_err:
                    attempt += 1
                    self.logger.warning(
                        "Prefetch chunk worker=%s provider=%s failed (%s/%s): %s",
                        worker_id,
                        provider_slug,
                        attempt,
                        max_retries,
                        batch_err,
                    )
                    if attempt >= max_retries:
                        for _, bn in items:
                            self.crud.blockfetch_finish(
                                block_number=int(bn),
                                ok=False,
                                err_code="chunk_error",
                                err_msg=str(batch_err)[:250],
                            )
                        return

        # --- batching & flushing ---

        pending: list[tuple[int, int]] = []
        last_flush = time.monotonic()
        batch_max = int(self.config.get("fw_block_prefetch_batch_blocks", 50))
        flush_every_s = float(self.config.get("fw_prefetch_flush_every_s", 0.5))

        async def drain_batch():
            nonlocal pending
            if not pending:
                return

            nn_items: list[tuple[int, int]] = []
            ay_items: list[tuple[int, int]] = []

            for bokey, bn in pending:
                if (int(bokey) & 1) == 0:
                    nn_items.append((int(bokey), int(bn)))
                else:
                    ay_items.append((int(bokey), int(bn)))

            pending = []

            tasks = []
            if nn_items:
                tasks.append(asyncio.create_task(_process_chunk("nn", nn_items)))
            if ay_items:
                tasks.append(asyncio.create_task(_process_chunk("ay", ay_items)))

            if tasks:
                results = await asyncio.gather(*tasks, return_exceptions=True)
                for prov, res in zip(["nn", "ay"], results):
                    if isinstance(res, Exception):
                        self.logger.warning(
                            "prefetch: parallel chunk failed worker=%s prov=%s: %s",
                            worker_id,
                            prov,
                            res,
                        )

        async def flush_pending(reason: str) -> None:
            nonlocal last_flush
            if not pending:
                return
            self.logger.debug(
                "prefetch(worker=%s, parity=%s): flush_pending reason=%s size=%d",
                worker_id,
                "even" if parity == 0 else "odd",
                reason,
                len(pending),
            )
            await drain_batch()
            last_flush = time.monotonic()

        # --- Main consumer loop ---

        while not self.shutdown_requested:
            try:
                bokey, block_number = await asyncio.wait_for(self.prefetch_queue.get(), timeout=1.0)

                if (bokey & 1) != parity:
                    # CRITICAL FIX: Use put_nowait to avoid deadlock when queue
                    # is full
                    try:
                        self.prefetch_queue.put_nowait((bokey, block_number))
                        await asyncio.sleep(0)
                        if self.prefetch_queue.empty():
                            await flush_pending("queue-empty (after requeue)")
                    except asyncio.QueueFull:
                        # Queue full - process this block locally instead of
                        # deadlocking
                        self.logger.warning(
                            "prefetch(worker=%s, parity=%s): Queue full, processing wrong-parity block bn=%d locally",
                            worker_id,
                            "even" if parity == 0 else "odd",
                            block_number,
                        )
                        # Don't skip - fall through to process the block
                        pass  # Remove 'continue' - let it be processed below
                    else:
                        continue  # Only skip if requeue succeeded

                pending.append((bokey, block_number))

                if len(pending) >= batch_max:
                    await drain_batch()
                    last_flush = time.monotonic()
                    continue

                if self.prefetch_queue.empty():
                    await flush_pending("queue-empty")

                now = time.monotonic()
                if pending and (now - last_flush) >= flush_every_s:
                    await flush_pending(f"periodic Δt={now - last_flush:.3f}s")

            except asyncio.TimeoutError:
                await flush_pending("timeout")

                if self.prefetch_queue.empty():
                    try:
                        if self.crud.is_prefetch_fully_complete():
                            self.logger.info(
                                "Prefetch worker[%s] parity=%s: all blocks+tx complete; stopping provider.",
                                worker_id,
                                "even" if parity == 0 else "odd",
                            )
                            self.shutdown_requested = True
                            break
                    except Exception as chk_err:
                        self.logger.warning(
                            "Prefetch worker[%s] parity=%s: completion check failed: %s",
                            worker_id,
                            "even" if parity == 0 else "odd",
                            chk_err,
                        )

            except Exception as e:
                self.logger.exception("Prefetch loop error (parity=%s): %s", parity, e)
                await asyncio.sleep(backoff_ms / 1000.0)

        await flush_pending("shutdown")
        self.logger.info(
            "Prefetch worker[%s] parity=%s exiting.",
            worker_id,
            "even" if parity == 0 else "odd",
        )

    def _upsert_tx_from_rpc(self, *, tx: dict, block_number: int, ts_unix: Optional[int]) -> None:
        tx_hash = tx.get("hash")
        from_addr = tx.get("from")
        to_addr = tx.get("to")
        input_hex = tx.get("input")

        # tx index: hex int (fallback to enumerate if missing)
        idx_hex = tx.get("transactionIndex")
        tx_index = (
            int(idx_hex, 16)
            if isinstance(idx_hex, str)
            else (int(idx_hex) if idx_hex is not None else None)
        )

        # crude status if you have it; else leave None (or 1)
        tx_status = tx.get("status")
        if isinstance(tx_status, str) and tx_status.startswith("0x"):
            try:
                tx_status = int(tx_status, 16)
            except Exception:
                tx_status = None

        try:
            self.crud.upsert_transaction_meta(
                tx_hash=tx_hash,
                block_number=block_number,
                from_addr=from_addr,
                to_addr=to_addr,
                input_hex=input_hex,
                tx_index=tx_index,
                tx_status=tx_status,
                ts_unix=ts_unix,  # ignored by CRUD; safe to keep
            )
        except Exception as e:
            self.logger.exception(
                "tx upsert failed block=%s hash=%s err=%s", block_number, tx_hash, e
            )

    def start_block_enqueuer(self):
        """
        Launch a background producer that continuously scans SideCarProcess for
        distinct block numbers and enqueues them for full-block prefetch.
        Independent of ScpNeedsTx flags; runs alongside ABI processing.
        """
        if not getattr(self, "prefetch_queue", None):
            maxsize = int(self.config.get("fw_block_prefetch_queue_max", 2000))
            self.prefetch_queue = asyncio.Queue(maxsize=maxsize)
            self._seen_blocks = set()

        loop = asyncio.get_running_loop()
        return loop.create_task(self._block_enqueuer_loop())

    async def _block_enqueuer_loop(self):
        """
        SUPER SIMPLE VERSION:
          - Look at BlockOrder.
          - For my slot, find BoBlockNumber that do NOT yet exist in Blocks.
          - Enqueue them for prefetch.
          - Stop only when every BlockOrder row has a matching Blocks row.
        """
        import asyncio
        import time

        scan_limit = int(self.config.get("fw_block_scan_limit", 600))
        sleep_ms = int(self.config.get("fw_block_scan_interval_ms", 1000))
        max_q = int(self.config.get("fw_block_prefetch_queue_max", 200))

        slots = max(1, int(self.config.get("fw_slots", 1)))
        slot_id = max(0, int(self.config.get("fw_slot_id", 0)))

        if not hasattr(self, "_seen_blocks"):
            self._seen_blocks = set()

        # Diagnostic pass counter for deeper debug
        if not hasattr(self, "_block_enq_diag_counter"):
            self._block_enq_diag_counter = 0

        # FIX #3: Initialize cleanup tracking for _seen_blocks
        if not hasattr(self, "_seen_blocks_last_cleanup"):
            self._seen_blocks_last_cleanup = time.monotonic()
        cleanup_interval_s = 300  # Clean every 5 minutes

        while not getattr(self, "shutdown_requested", False):
            try:
                # FIX #3: Periodic cleanup of _seen_blocks to allow retry of
                # failed blocks
                now = time.monotonic()
                if now - self._seen_blocks_last_cleanup >= cleanup_interval_s:
                    cleared = len(self._seen_blocks)
                    self._seen_blocks.clear()
                    if cleared > 0:
                        self.logger.info(
                            "block_enqueuer: Cleared _seen_blocks (%d entries) to allow retries",
                            cleared,
                        )
                    self._seen_blocks_last_cleanup = now

                # Backpressure: queue is basically full
                qsize = self.prefetch_queue.qsize()
                if qsize >= max_q:
                    await asyncio.sleep(sleep_ms / 1000.0)
                    continue

                # 1) Pick BlockOrder rows whose Blocks row does NOT exist yet
                #    Only for my slot (MOD(BoKey, slots) = slot_id)
                rows = (
                    self.crud.executor.execute_query(
                        """
                    SELECT
                      bo.BoKey         AS k,
                      bo.BoBlockNumber AS bn
                    FROM BlockOrder AS bo
                    LEFT JOIN Blocks AS b
                      ON b.BlkNumber = bo.BoBlockNumber
                    WHERE MOD(bo.BoKey, %s) = %s
                      AND b.BlkNumber IS NULL
                    ORDER BY bo.BoKey
                    LIMIT %s
                    """,
                        (slots, slot_id, scan_limit),
                    ).rows
                    or []
                )

                # FIX #2: Non-blocking enqueue with timeout fallback
                enq = 0
                for r in rows:
                    bokey = int(r["k"])
                    bn = int(r["bn"])

                    # Don't enqueue same block twice in this process
                    if bn in self._seen_blocks:
                        continue

                    # Try non-blocking put first
                    try:
                        self.prefetch_queue.put_nowait((bokey, bn))
                        self._seen_blocks.add(bn)
                        enq += 1
                    except asyncio.QueueFull:
                        # Queue full - wait briefly with timeout
                        try:
                            await asyncio.wait_for(
                                self.prefetch_queue.put((bokey, bn)), timeout=5.0
                            )
                            self._seen_blocks.add(bn)
                            enq += 1
                        except asyncio.TimeoutError:
                            # Still can't enqueue after 5s - skip remaining,
                            # retry next cycle
                            self.logger.debug(
                                "block_enqueuer: Queue full after timeout, skipping remaining %d blocks (will retry next cycle)",
                                len(rows) - enq,
                            )
                            break  # Exit for loop

                if enq > 0:
                    qsize = self.prefetch_queue.qsize()
                    self.logger.info(
                        "block_enqueuer: slot=%s/%s enqueued=%d depth=%d",
                        slot_id,
                        slots,
                        enq,
                        qsize,
                    )
                    # Give workers a moment to drain before next scan
                    await asyncio.sleep(sleep_ms / 1000.0)
                    continue

                # 2) No new rows for my slot.
                # Check if there are ANY BlockOrder rows left without Blocks.
                res = self.crud.executor.execute_query(
                    """
                    SELECT COUNT(*) AS c
                    FROM BlockOrder bo
                    LEFT JOIN Blocks b
                      ON b.BlkNumber = bo.BoBlockNumber
                    WHERE b.BlkNumber IS NULL
                    """
                )
                rows_rem = getattr(res, "rows", None) or []
                remaining = 0
                if rows_rem:
                    rr = rows_rem[0]
                    remaining = int(rr.get("c") or rr.get("cnt") or list(rr.values())[0])

                qsize = self.prefetch_queue.qsize()

                # Extra diagnostics when there are still missing Blocks
                if remaining > 0:
                    self._block_enq_diag_counter += 1
                    # Throttle deep diagnostics: every 5th "no new rows" pass
                    if self._block_enq_diag_counter % 5 == 0:
                        try:
                            diag_counts = self.crud.executor.execute_query(
                                """
                                SELECT
                                  (SELECT COUNT(DISTINCT BoBlockNumber) FROM BlockOrder) AS blockorder_blocks,
                                  (SELECT COUNT(DISTINCT BfNumber)      FROM BlockFetch) AS blockfetch_blocks,
                                  (SELECT COUNT(DISTINCT BlkNumber)    FROM Blocks)      AS blocks_rows
                                """
                            )
                            dc_rows = getattr(diag_counts, "rows", None) or []
                            if dc_rows:
                                d = dc_rows[0]
                                bo_cnt = int(d.get("blockorder_blocks") or list(d.values())[0])
                                bf_cnt = int(d.get("blockfetch_blocks") or 0)
                                blk_cnt = int(d.get("blocks_rows") or 0)

                                self.logger.info(
                                    "block_enqueuer DEBUG: counts BlockOrder=%s "
                                    "BlockFetch=%s Blocks=%s (remaining_missing=%s queue_size=%s)",
                                    bo_cnt,
                                    bf_cnt,
                                    blk_cnt,
                                    remaining,
                                    qsize,
                                )
                        except Exception as diag_e:
                            self.logger.warning(
                                "block_enqueuer DEBUG: failed to get global counts: %s",
                                diag_e,
                            )

                        # Sample BlockOrder blocks with no BlockFetch row
                        try:
                            missing_bo_vs_bf = self.crud.executor.execute_query(
                                """
                                SELECT bo.BoBlockNumber
                                  FROM BlockOrder bo
                                  LEFT JOIN BlockFetch bf
                                    ON bf.BfNumber = bo.BoBlockNumber
                                 WHERE bf.BfNumber IS NULL
                                 ORDER BY bo.BoBlockNumber
                                 LIMIT 10
                                """
                            )
                            mb_rows = getattr(missing_bo_vs_bf, "rows", None) or []
                            if mb_rows:
                                sample = [
                                    int(r.get("BoBlockNumber") or list(r.values())[0])
                                    for r in mb_rows
                                ]
                                self.logger.info(
                                    "block_enqueuer DEBUG: sample BlockOrder blocks "
                                    "with NO BlockFetch: %s",
                                    sample,
                                )
                        except Exception as diag_e2:
                            self.logger.warning(
                                "block_enqueuer DEBUG: failed BlockOrder vs BlockFetch sample: %s",
                                diag_e2,
                            )

                        # Sample BlockOrder blocks with no Blocks row
                        try:
                            missing_bo_vs_blocks = self.crud.executor.execute_query(
                                """
                                SELECT bo.BoBlockNumber
                                  FROM BlockOrder bo
                                  LEFT JOIN Blocks b
                                    ON b.BlkNumber = bo.BoBlockNumber
                                 WHERE b.BlkNumber IS NULL
                                 ORDER BY bo.BoBlockNumber
                                 LIMIT 10
                                """
                            )
                            m2_rows = getattr(missing_bo_vs_blocks, "rows", None) or []
                            if m2_rows:
                                sample2 = [
                                    int(r.get("BoBlockNumber") or list(r.values())[0])
                                    for r in m2_rows
                                ]
                                self.logger.info(
                                    "block_enqueuer DEBUG: sample BlockOrder blocks "
                                    "with NO Blocks row: %s",
                                    sample2,
                                )
                        except Exception as diag_e3:
                            self.logger.warning(
                                "block_enqueuer DEBUG: failed BlockOrder vs Blocks sample: %s",
                                diag_e3,
                            )

                if remaining == 0 and qsize == 0:
                    self.logger.info(
                        "block_enqueuer: all BlockOrder blocks now have Blocks rows; stopping."
                    )
                    return

                self.logger.info(
                    "block_enqueuer: no new rows this pass; "
                    "remaining_missing=%s queue_size=%s; sleeping.",
                    remaining,
                    qsize,
                )
                await asyncio.sleep(sleep_ms / 1000.0)

            except asyncio.CancelledError:
                break
            except Exception as ex:
                self.logger.warning("block_enqueuer: error=%s", ex)
                await asyncio.sleep(1.0)

    # NEW helper (one-shot seed used by the runner)
    async def seed_prefetch_queue_from_blockorder(
        self,
        *,
        limit: int = 100,
        slots: int = 2,
        slot_id: int | None = None,
    ) -> int:
        """
        Seed the shared prefetch queue from BlockOrder.

        If slot_id is None, we iterate all slots [0..slots-1] so BOTH parities
        are enqueued (even at NowNodes, odd at Alchemy).

        This version is capacity-aware: it never tries to enqueue more than the
        remaining space in the bounded asyncio.Queue, so we don't deadlock
        during initial seed.
        """
        # Determine current queue capacity
        if not getattr(self, "prefetch_queue", None):
            maxsize = int(self.config.get("fw_block_prefetch_queue_max", 2000))
            self.prefetch_queue = asyncio.Queue(maxsize=maxsize)
            self._seen_blocks = set()

        q = self.prefetch_queue
        maxsize = int(getattr(q, "maxsize", 0) or 0)
        qsize = q.qsize()

        # If maxsize == 0, treat as "unbounded" (no capacity limit)
        if maxsize > 0 and qsize >= maxsize:
            self.logger.info(
                "Prefetch seed: queue already full (size=%s/max=%s); skipping seed.",
                qsize,
                maxsize,
            )
            return 0

        remaining = None
        if maxsize > 0:
            remaining = max(0, maxsize - qsize)
            if remaining == 0:
                self.logger.info(
                    "Prefetch seed: no remaining capacity (size=%s/max=%s); skipping.",
                    qsize,
                    maxsize,
                )
                return 0

        # DEBUG (you can comment these if noisy)
        self.logger.info(
            "ENQUEUE CONFIG DEBUG: fw_slots=%s, fw_slot_id=%s, requested_limit=%s, "
            "slots=%s, slot_id=%s, queue_size=%s, queue_max=%s, remaining=%s",
            self.config.get("fw_slots", "NOT SET"),
            self.config.get("fw_slot_id", "NOT SET"),
            limit,
            slots,
            slot_id,
            qsize,
            maxsize,
            remaining,
        )

        total_enq = 0
        try:
            if slot_id is None:
                # Spread remaining capacity across slots
                if remaining is not None:
                    # per-slot capacity (at least 1 if there's any remaining)
                    cap_per_slot = max(1, remaining // max(1, slots))
                    eff_limit = min(limit, cap_per_slot)
                else:
                    eff_limit = limit

                self.logger.info(
                    "Prefetch seed: slot_id=None, slots=%s, effective per-slot limit=%s",
                    slots,
                    eff_limit,
                )

                for sid in range(slots):
                    if remaining is not None and remaining <= 0:
                        break

                    # Clamp per-slot limit to remaining capacity
                    this_limit = eff_limit
                    if remaining is not None:
                        this_limit = min(this_limit, remaining)
                        if this_limit <= 0:
                            break

                    rows = (
                        self.crud.list_blockorder(
                            slots=slots,
                            slot_id=sid,
                            limit=this_limit,
                        )
                        or []
                    )

                    c = 0
                    for r in rows:
                        bn = int(r["BoBlockNumber"])
                        await self.enqueue_block_for_prefetch(bn)
                        c += 1
                        if remaining is not None:
                            remaining -= 1
                            if remaining <= 0:
                                break

                    total_enq += c
                    self.logger.info(
                        "Prefetch seed: slot=%s/%s enqueued=%s (remaining_capacity=%s)",
                        sid,
                        slots,
                        c,
                        remaining,
                    )
                    if remaining is not None and remaining <= 0:
                        break
            else:
                # Single slot mode: just clamp to remaining capacity
                this_limit = limit
                if remaining is not None:
                    this_limit = min(limit, remaining)
                    if this_limit <= 0:
                        self.logger.info(
                            "Prefetch seed: no remaining capacity for slot=%s.", slot_id
                        )
                        return 0

                rows = (
                    self.crud.list_blockorder(
                        slots=slots,
                        slot_id=slot_id,
                        limit=this_limit,
                    )
                    or []
                )

                c = 0
                for r in rows:
                    bn = int(r["BoBlockNumber"])
                    await self.enqueue_block_for_prefetch(bn)
                    c += 1
                    if remaining is not None:
                        remaining -= 1
                        if remaining <= 0:
                            break

                total_enq = c
                self.logger.info(
                    "Prefetch seed: slot=%s/%s enqueued=%s (remaining_capacity=%s)",
                    slot_id,
                    slots,
                    c,
                    remaining,
                )

            self.logger.info("Prefetch seed: enqueued %s block(s) from BlockOrder", total_enq)
            return total_enq

        except Exception as e:
            self.logger.error("Prefetch seed failed: %s", e)
            return total_enq

    def fast_advance_need_fetch_tx_for_blocks(self, block_numbers: list[int]) -> int:
        total = 0
        seen = set()
        for bn in block_numbers or []:
            if bn in seen:
                continue
            seen.add(bn)
            try:
                total += self.crud.advance_need_fetch_tx_ready_for_block(int(bn))
            except Exception as e:
                self.logger.error(
                    "fast_advance_need_fetch_tx_for_blocks: bn=%s failed: %s", bn, e, exc_info=True
                )
        if total:
            self.logger.info(
                "fast_advance_need_fetch_tx_for_blocks: blocks=%s advanced_rows=%s",
                len(seen),
                total,
            )
        return total

    def sweep_advance_need_fetch_tx_global(self, limit_rows: int = 5000) -> int:
        try:
            return self.crud.advance_need_fetch_tx_ready_global(limit_rows)
        except Exception as e:
            self.logger.error("sweep_advance_need_fetch_tx_global failed: %s", e, exc_info=True)
            return 0
