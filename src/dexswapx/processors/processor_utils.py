#!/usr/bin/env python3
"""
Shared utilities for DexSwapX processors.
Contains common functions used by both token and pool processors.
"""

import json
import re
import time
import uuid
from dataclasses import dataclass, field
from datetime import datetime, timezone, timedelta
from typing import Any, Dict, List, Optional, Set, Tuple, Union
from decimal import Decimal


# =========================
# METRICS COLLECTOR (NEW)
# =========================
@dataclass
class MetricsCollector:
    # API calls
    api_calls_dexscreener: int = 0
    api_calls_dexscreener_search: int = 0
    api_calls_dexscreener_pools: int = 0
    api_calls_livecoinwatch: int = 0

    # Token / Pool entity deltas
    tokens_created: int = 0
    tokens_updated: int = 0
    pools_created: int = 0
    pools_updated: int = 0

    # Filtering stats
    pools_before_filter: int = 0
    pools_after_filter: int = 0

    # Persistence
    price_history_records: int = 0
    pool_links_created: int = 0
    pool_images_created: int = 0
    pool_links_updated: int = 0
    pool_images_updated: int = 0
    lcw_updates_success: int = 0

    # Errors
    total_errors: int = 0
    api_failures_livecoinwatch: int = 0

    # Free-form bucket
    extra: Dict[str, int] = field(default_factory=dict)

    def bump(self, name: str, n: int = 1) -> None:
        if hasattr(self, name):
            setattr(self, name, getattr(self, name) + n)
            return
        self.extra[name] = self.extra.get(name, 0) + n

    def merge(self, other: "MetricsCollector") -> None:
        for k, v in other.summary().items():
            if k == "extra":
                for ek, ev in v.items():
                    self.extra[ek] = self.extra.get(ek, 0) + ev
            elif hasattr(self, k):
                setattr(self, k, getattr(self, k) + v)

    def summary(self) -> Dict[str, Any]:
        d = {k: v for k, v in self.__dict__.items() if k != "extra"}
        d["extra"] = dict(self.extra)
        return d

def resolve_chain_id(config, default_chain: str = "sonic") -> int:
    """
    Resolve chain ID from configuration with fallback logic.
    
    Args:
        config: Configuration manager
        default_chain: Default chain name if config is invalid
        
    Returns:
        Chain ID as integer
    """
    chain_mapping = {
        "sonic": 146,
        "ethereum": 1,
        "bsc": 56,
        "polygon": 137,
        "arbitrum": 42161,
        "avalanche": 43114,
        "fantom": 250
    }
    
    raw_chain_id = (config.get_string("gb_chain_id", default_chain) or "").strip().lower()
    
    # Try to get from mapping first
    if raw_chain_id in chain_mapping:
        return chain_mapping[raw_chain_id]
    
    # Try to parse as integer
    if raw_chain_id.isdigit():
        return int(raw_chain_id)
    
    # Fallback to default
    return chain_mapping.get(default_chain, 146)


def extract_entity_key(data, key_names: tuple = ("TkKey", "PoKey", "id", "key"), logger=None) -> Optional[int]:
    """
    Extract entity key from various return formats.
    
    Args:
        data: Data to extract key from (dict, list, int, etc.)
        key_names: Tuple of possible key names to search for
        logger: Optional logger for error reporting
        
    Returns:
        Entity key as integer or None if not found
    """
    if data is None:
        return None
        
    # Handle direct integer
    if isinstance(data, int):
        return data
        
    # Handle list/tuple - take first element
    if isinstance(data, (list, tuple)):
        data = data[0] if data else None
        if data is None:
            return None
            
    # Handle dictionary - search for key names
    if isinstance(data, dict):
        for key_name in key_names:
            if key_name in data and data[key_name] is not None:
                value = data[key_name]
                if isinstance(value, (int, float)):
                    return int(value)
                elif isinstance(value, str) and value.strip().isdigit():
                    return int(value.strip())
                    
    # Handle string/float that might be numeric
    if isinstance(data, (float, str)):
        str_value = str(data).strip()
        if str_value.isdigit():
            return int(float(str_value))
            
    # Log error if logger provided
    if logger:
        logger.error(f"Could not extract entity key from data: {str(data)[:160]}")
        
    return None


def validate_ethereum_address(address: str) -> bool:
    """
    Validate Ethereum address format.
    
    Args:
        address: Address to validate
        
    Returns:
        True if valid address format, False otherwise
    """
    if not address or not isinstance(address, str):
        return False
        
    # Check basic format: 0x followed by 40 hex characters
    if not re.match(r'^0x[a-fA-F0-9]{40}$', address):
        return False
        
    return True


def normalize_address(address: str) -> str:
    """
    Normalize Ethereum address to lowercase.
    
    Args:
        address: Address to normalize
        
    Returns:
        Normalized address or empty string if invalid
    """
    if not address or not isinstance(address, str):
        return ""
        
    address = address.strip().lower()
    
    # Validate format
    if not validate_ethereum_address(address):
        return ""
        
    return address


def safe_get_nested(data: Dict[str, Any], path: str, default: Any = None) -> Any:
    """
    Safely get nested dictionary value using dot notation.
    
    Args:
        data: Dictionary to search
        path: Dot-separated path (e.g., "baseToken.address")
        default: Default value if path not found
        
    Returns:
        Value at path or default
    """
    if not isinstance(data, dict):
        return default
        
    keys = path.split('.')
    current = data
    
    for key in keys:
        if isinstance(current, dict) and key in current:
            current = current[key]
        else:
            return default
            
    return current


def safe_int_conversion(value: Any, default: int = 0) -> int:
    """
    Safely convert value to integer.
    
    Args:
        value: Value to convert
        default: Default value if conversion fails
        
    Returns:
        Integer value or default
    """
    if value is None:
        return default
        
    try:
        if isinstance(value, (int, float)):
            return int(value)
        elif isinstance(value, str):
            value = value.strip()
            if value.isdigit():
                return int(value)
            elif value.replace('.', '').isdigit():
                return int(float(value))
        return default
    except (ValueError, TypeError):
        return default


def safe_float_conversion(value: Any, default: float = 0.0) -> float:
    """
    Safely convert value to float.
    
    Args:
        value: Value to convert
        default: Default value if conversion fails
        
    Returns:
        Float value or default
    """
    if value is None:
        return default
        
    try:
        if isinstance(value, (int, float)):
            return float(value)
        elif isinstance(value, str):
            value = value.strip()
            if value.replace('.', '').replace('-', '').isdigit():
                return float(value)
        return default
    except (ValueError, TypeError):
        return default


def format_token_symbol(symbol: str, max_length: int = 20) -> str:
    """
    Format and validate token symbol.
    
    Args:
        symbol: Raw token symbol
        max_length: Maximum allowed length
        
    Returns:
        Formatted symbol
    """
    if not symbol or not isinstance(symbol, str):
        return ""
        
    # Clean and truncate
    symbol = symbol.strip().upper()
    if len(symbol) > max_length:
        symbol = symbol[:max_length]
        
    # Remove invalid characters (keep alphanumeric and some special chars)
    symbol = re.sub(r'[^A-Z0-9\-_\.]', '', symbol)
    
    return symbol


def format_token_name(name: str, max_length: int = 255) -> str:
    """
    Format and validate token name.
    
    Args:
        name: Raw token name
        max_length: Maximum allowed length
        
    Returns:
        Formatted name
    """
    if not name or not isinstance(name, str):
        return ""
        
    # Clean and truncate
    name = name.strip()
    if len(name) > max_length:
        name = name[:max_length]
        
    return name


def calculate_percentage_change(old_value: float, new_value: float) -> Optional[float]:
    """
    Calculate percentage change between two values.
    
    Args:
        old_value: Original value
        new_value: New value
        
    Returns:
        Percentage change or None if calculation not possible
    """
    if old_value is None or new_value is None or old_value == 0:
        return None
        
    try:
        return ((new_value - old_value) / old_value) * 100
    except (ZeroDivisionError, TypeError):
        return None


def merge_token_data(existing: Dict[str, Any], new_data: Dict[str, Any]) -> Dict[str, Any]:
    """
    Merge new token data with existing data, preferring non-null new values.
    
    Args:
        existing: Existing token data
        new_data: New token data to merge
        
    Returns:
        Merged token data
    """
    merged = existing.copy()
    
    for key, value in new_data.items():
        # Only update if new value is not None/empty
        if value is not None and value != "":
            merged[key] = value
            
    return merged

# ===================================================================
# WALLET PROCESSING UTILITIES - ADD TO EXISTING processor_utils.py
# ===================================================================
# Add these functions to the END of your existing processor_utils.py file

# ===================================================================
# WALLET ADDRESS UTILITIES
# ===================================================================

def validate_wallet_address(address: str) -> bool:
    """
    Validate Ethereum-style wallet address format.
    
    Args:
        address: Address string to validate
        
    Returns:
        True if valid, False otherwise
    """
    if not address or not isinstance(address, str):
        return False
    
    # Ethereum address: 0x + 40 hex characters
    return bool(re.match(r'^0x[a-fA-F0-9]{40}$', address.strip()))


def normalize_wallet_address(address: str) -> str:
    """
    Normalize wallet address to standard format.
    
    Args:
        address: Address string to normalize
        
    Returns:
        Normalized address (lowercase, stripped)
    """
    if not address:
        return ""
    
    normalized = address.strip().lower()
    return normalized  # ← CHANGED TO THIS


def extract_wallet_addresses_from_logs(logs: List[Dict[str, Any]]) -> Set[str]:
    """
    Extract unique wallet addresses from transaction logs.
    
    Args:
        logs: List of transaction log entries
        
    Returns:
        Set of unique wallet addresses found in logs
    """
    addresses = set()
    
    for log in logs:
        # Extract address from log entry
        if 'address' in log:
            addr = normalize_wallet_address(log['address'])
            if addr:
                addresses.add(addr)
        
        # Extract addresses from topics (indexed parameters)
        topics = log.get('topics', [])
        if isinstance(topics, (list, tuple)):
            for topic in topics:
                if isinstance(topic, str) and len(topic) >= 66:  # 0x + 64 hex chars
                    # Extract potential address from topic (last 40 chars)
                    potential_addr = "0x" + topic[-40:]
                    if validate_wallet_address(potential_addr):
                        addresses.add(potential_addr.lower())
        
        # Extract addresses from data field
        data = log.get('data', '')
        if isinstance(data, str) and len(data) > 2:
            # Look for address patterns in hex data
            hex_data = data[2:] if data.startswith('0x') else data
            # Split into 64-char chunks and look for addresses
            for i in range(0, len(hex_data), 64):
                chunk = hex_data[i:i+64]
                if len(chunk) >= 40:
                    # Try last 40 chars as address
                    potential_addr = "0x" + chunk[-40:]
                    if validate_wallet_address(potential_addr):
                        addresses.add(potential_addr.lower())
    
    return addresses


def classify_wallet_type(address: str, 
                        tokens_db: Optional[List[Dict]] = None,
                        pools_db: Optional[List[Dict]] = None) -> str:
    """
    Classify wallet type based on known databases.
    
    Args:
        address: Wallet address to classify
        tokens_db: List of known token records
        pools_db: List of known pool records
        
    Returns:
        Wallet type string: 'token', 'pool', 'contract', or 'unknown'
    """
    if not validate_wallet_address(address):
        return 'unknown'
    
    address = address.lower()
    
    # Check if it's a known token
    if tokens_db:
        for token in tokens_db:
            token_addr = token.get('TkAddress', '').lower()
            if token_addr == address:
                return 'token'
    
    # Check if it's a known pool
    if pools_db:
        for pool in pools_db:
            pool_addr = pool.get('PoPoolAddress', '').lower()
            if pool_addr == address:
                return 'pool'
    
    # Default classification based on transaction patterns would go here
    # For now, classify as contract if not in known databases
    return 'contract'


# ===================================================================
# PROCESSING METRICS UTILITIES
# ===================================================================

def calculate_processing_rate(blocks_processed: int, 
                            time_elapsed_seconds: float) -> float:
    """
    Calculate processing rate in blocks per second.
    
    Args:
        blocks_processed: Number of blocks processed
        time_elapsed_seconds: Time elapsed in seconds
        
    Returns:
        Processing rate in blocks/second
    """
    if time_elapsed_seconds <= 0:
        return 0.0
    
    return blocks_processed / time_elapsed_seconds


def estimate_completion_time(current_block: int,
                           end_block: int,
                           processing_rate: float) -> Optional[datetime]:
    """
    Estimate completion time based on current progress and processing rate.
    
    Args:
        current_block: Current processed block
        end_block: Target end block
        processing_rate: Current processing rate (blocks/second)
        
    Returns:
        Estimated completion datetime or None if cannot calculate
    """
    if processing_rate <= 0 or end_block <= current_block:
        return None
    
    remaining_blocks = end_block - current_block
    estimated_seconds = remaining_blocks / processing_rate
    
    return datetime.now(timezone.utc) + timedelta(seconds=estimated_seconds)


def format_wallet_processing_summary(wallet_state: Dict[str, Any]) -> str:
    """
    Format wallet processing state into human-readable summary.
    
    Args:
        wallet_state: Wallet processing state dictionary
        
    Returns:
        Formatted summary string
    """
    address = wallet_state.get('WpsAddress', 'Unknown')
    name = wallet_state.get('WpsName', '')
    wallet_type = wallet_state.get('WpsWalletType', 'unknown')
    status = wallet_state.get('WpsStatus', 'unknown')
    
    last_block = wallet_state.get('WpsLastProcessedBlock', 0)
    total_logs = wallet_state.get('WpsTotalLogs', 0)
    processing_rate = wallet_state.get('WpsProcessingRate', 0.0)
    
    # Calculate progress if possible
    start_block = wallet_state.get('WpsStartBlock', 0)
    end_block = wallet_state.get('WpsEndBlock')
    
    progress_info = ""
    if end_block and end_block > start_block:
        progress = ((last_block - start_block) / (end_block - start_block)) * 100
        progress_info = f" ({progress:.1f}% complete)"
    
    summary = f"Wallet {address}"
    if name:
        summary += f" ({name})"
    
    summary += f"\n  Type: {wallet_type.upper()}"
    summary += f"\n  Status: {status.upper()}{progress_info}"
    summary += f"\n  Last Block: {last_block:,}"
    summary += f"\n  Total Logs: {total_logs:,}"
    summary += f"\n  Rate: {processing_rate:.2f} blocks/sec"
    
    return summary


def create_processing_checkpoint(wallet_address: str,
                               current_block: int,
                               logs_processed: int,
                               session_id: str = None) -> Dict[str, Any]:
    """
    Create a processing checkpoint for resuming operations.
    
    Args:
        wallet_address: Wallet address being processed
        current_block: Current block being processed
        logs_processed: Number of logs processed so far
        session_id: Optional session identifier
        
    Returns:
        Checkpoint data dictionary
    """
    return {
        'wallet_address': wallet_address,
        'checkpoint_block': current_block,
        'logs_processed': logs_processed,
        'timestamp': datetime.now(timezone.utc).isoformat(),
        'session_id': session_id,
        'checkpoint_type': 'processing_progress'
    }


# ===================================================================
# RPC AND LOG PROCESSING UTILITIES
# ===================================================================

def parse_rpc_logs_response(response: Dict[str, Any]) -> List[Dict[str, Any]]:
    """
    Parse RPC logs response and normalize log entries.
    
    Args:
        response: Raw RPC response
        
    Returns:
        List of normalized log entries
    """
    logs = []
    
    if not isinstance(response, dict):
        return logs
    
    result = response.get('result', [])
    if not isinstance(result, list):
        return logs
    
    for log_entry in result:
        if not isinstance(log_entry, dict):
            continue
        
        try:
            normalized_log = {
                'address': normalize_wallet_address(log_entry.get('address', '')),
                'topics': log_entry.get('topics', []),
                'data': log_entry.get('data', ''),
                'block_number': int(log_entry.get('blockNumber', '0x0'), 16),
                'transaction_hash': log_entry.get('transactionHash', ''),
                'transaction_index': int(log_entry.get('transactionIndex', '0x0'), 16),
                'log_index': int(log_entry.get('logIndex', '0x0'), 16),
                'block_hash': log_entry.get('blockHash', ''),
                'removed': log_entry.get('removed', False)
            }
            
            # Only add if address is valid
            if normalized_log['address']:
                logs.append(normalized_log)
                
        except (ValueError, TypeError) as e:
            # Skip malformed log entries
            continue
    
    return logs


def batch_wallet_addresses(addresses: List[str], batch_size: int = 50) -> List[List[str]]:
    """
    Split wallet addresses into batches for processing.
    
    Args:
        addresses: List of wallet addresses
        batch_size: Size of each batch
        
    Returns:
        List of address batches
    """
    if not addresses or batch_size <= 0:
        return []
    
    batches = []
    for i in range(0, len(addresses), batch_size):
        batch = list(addresses[i : i + batch_size])
        batches.append(batch)
    
    return batches


def create_wallet_filter_params(address: str,
                               start_block: int,
                               end_block: int,
                               topics: List[str] = None) -> Dict[str, Any]:
    """
    Create RPC filter parameters for wallet log queries.
    
    Args:
        address: Wallet address to filter for
        start_block: Starting block number
        end_block: Ending block number
        topics: Optional list of topics to filter
        
    Returns:
        RPC filter parameters dictionary
    """
    params = {
        'fromBlock': hex(start_block),
        'toBlock': hex(end_block),
        'address': address
    }
    
    if topics:
        params['topics'] = topics
    
    return params


# ===================================================================
# WALLET ANALYTICS UTILITIES
# ===================================================================

def detect_wallet_activity_patterns(logs: List[Dict[str, Any]]) -> Dict[str, Any]:
    """
    Analyze wallet logs to detect activity patterns.
    
    Args:
        logs: List of transaction logs for the wallet
        
    Returns:
        Dictionary with activity pattern analysis
    """
    if not logs:
        return {
            'total_transactions': 0,
            'unique_contracts': 0,
            'activity_score': 0,
            'patterns': []
        }
    
    # Analyze transaction patterns
    contract_interactions = set()
    transaction_hashes = set()
    topic_patterns = {}
    
    for log in logs:
        # Track unique transactions
        tx_hash = log.get('transaction_hash')
        if tx_hash:
            transaction_hashes.add(tx_hash)
        
        # Track contract interactions
        address = log.get('address')
        if address:
            contract_interactions.add(address)
        
        # Analyze topics for common patterns
        topics = log.get('topics', [])
        if topics and len(topics) > 0:
            topic_signature = topics[0][:10] if topics[0] else ''  # First 10 chars
            topic_patterns[topic_signature] = topic_patterns.get(topic_signature, 0) + 1
    
    # Find most common patterns
    sorted_patterns = sorted(topic_patterns.items(), key=lambda x: x[1], reverse=True)
    top_patterns = sorted_patterns[:5]  # Top 5 patterns
    
    # Calculate activity score (0-100)
    activity_score = min(100, len(transaction_hashes) * 2 + len(contract_interactions) * 3)
    
    return {
        'total_transactions': len(transaction_hashes),
        'unique_contracts': len(contract_interactions),
        'total_logs': len(logs),
        'activity_score': activity_score,
        'top_patterns': [{'signature': sig, 'count': count} for sig, count in top_patterns],
        'contract_interactions': list(contract_interactions)[:10]  # Limit to first 10
    }


# ===================================================================
# VALIDATION AND ERROR HANDLING UTILITIES
# ===================================================================

def validate_processing_range(start_block: int, 
                            end_block: Optional[int] = None,
                            max_range: int = 100000) -> Tuple[bool, str]:
    """
    Validate processing block range.
    
    Args:
        start_block: Starting block number
        end_block: Ending block number (None for latest)
        max_range: Maximum allowed range
        
    Returns:
        Tuple of (is_valid, error_message)
    """
    if start_block < 0:
        return False, "Start block cannot be negative"
    
    if end_block is not None:
        if end_block < start_block:
            return False, "End block cannot be less than start block"
        
        if (end_block - start_block) > max_range:
            return False, f"Block range too large (max: {max_range:,})"
    
    return True, ""


def classify_processing_error(error: Exception) -> Tuple[str, bool, str]:
    """
    Classify processing error and determine if retry is appropriate.
    
    Args:
        error: Exception that occurred
        
    Returns:
        Tuple of (error_type, should_retry, error_message)
    """
    error_message = str(error)
    error_type = type(error).__name__
    
    # Network/API errors - usually retryable
    if any(keyword in error_message.lower() for keyword in 
           ['timeout', 'connection', 'network', 'rate limit', 'temporary']):
        return 'network_error', True, error_message
    
    # RPC errors - some retryable
    if any(keyword in error_message.lower() for keyword in 
           ['rpc', 'json-rpc', 'method not found']):
        should_retry = 'temporary' in error_message.lower()
        return 'rpc_error', should_retry, error_message
    
    # Database errors - usually not retryable
    if any(keyword in error_message.lower() for keyword in 
           ['database', 'sql', 'connection refused']):
        return 'database_error', False, error_message
    
    # Validation errors - not retryable
    if any(keyword in error_message.lower() for keyword in 
           ['invalid', 'validation', 'format']):
        return 'validation_error', False, error_message
    
    # Unknown errors - be cautious, allow retry
    return 'unknown_error', True, error_message


def create_error_report(wallet_address: str,
                       error: Exception,
                       context: Dict[str, Any] = None) -> Dict[str, Any]:
    """
    Create comprehensive error report for wallet processing.
    
    Args:
        wallet_address: Wallet address that failed
        error: Exception that occurred
        context: Additional context information
        
    Returns:
        Error report dictionary
    """
    error_type, should_retry, error_message = classify_processing_error(error)
    
    report = {
        'wallet_address': wallet_address,
        'error_type': error_type,
        'error_message': error_message,
        'should_retry': should_retry,
        'timestamp': datetime.now(timezone.utc).isoformat(),
        'exception_class': type(error).__name__
    }
    
    if context:
        report['context'] = context
    
    # Add stack trace if available
    import traceback
    if hasattr(error, '__traceback__'):
        report['stack_trace'] = traceback.format_exception(
            type(error), error, error.__traceback__
        )
    
    return report


# ===================================================================
# FORMATTING AND UTILITY FUNCTIONS
# ===================================================================

def format_processing_duration(seconds: float) -> str:
    """
    Format processing duration into human-readable string.
    
    Args:
        seconds: Duration in seconds
        
    Returns:
        Formatted duration string
    """
    if seconds < 0:
        return "0s"
    
    if seconds < 60:
        return f"{seconds:.1f}s"
    elif seconds < 3600:
        minutes = seconds / 60
        return f"{minutes:.1f}m"
    else:
        hours = seconds / 3600
        return f"{hours:.1f}h"


def create_wallet_processing_context(wallet_info: Dict[str, Any],
                                   session_id: str = None) -> Dict[str, Any]:
    """
    Create processing context for a wallet.
    
    Args:
        wallet_info: Wallet information dictionary
        session_id: Optional session identifier
        
    Returns:
        Processing context dictionary
    """
    context = {
        'wallet_address': wallet_info.get('address', ''),
        'wallet_type': wallet_info.get('type', 'unknown'),
        'wallet_name': wallet_info.get('name', ''),
        'start_block': wallet_info.get('start_block', 1),
        'end_block': wallet_info.get('end_block'),
        'priority': wallet_info.get('priority', 5),
        'session_id': session_id or str(uuid.uuid4()),
        'created_at': datetime.now(timezone.utc).isoformat(),
        'processing_config': {
            'batch_size': wallet_info.get('batch_size', 10000),
            'max_retries': wallet_info.get('max_retries', 3),
            'timeout': wallet_info.get('timeout', 30)
        }
    }
    
    return context


def get_optimal_batch_size(processing_rate: float,
                          target_duration_seconds: float = 30) -> int:
    """
    Calculate optimal batch size based on processing rate and target duration.
    
    Args:
        processing_rate: Current processing rate (blocks/second)
        target_duration_seconds: Target processing duration for each batch
        
    Returns:
        Optimal batch size in blocks
    """
    if processing_rate <= 0:
        return 10000  # Default batch size
    
    optimal_size = int(processing_rate * target_duration_seconds)
    
    # Enforce reasonable bounds
    min_batch = 1000
    max_batch = 100000
    
    return max(min_batch, min(max_batch, optimal_size))


# ===================================================================
# PERFORMANCE MONITORING UTILITIES - ADD TO END OF processor_utils.py
# ===================================================================

def track_processing_performance(func):
    """
    Decorator to track processing performance metrics.
    
    Args:
        func: Function to wrap with performance tracking
        
    Returns:
        Wrapped function with performance tracking
    """
    import functools
    import time
    import json
    import logging
    from datetime import datetime, timezone
    
    @functools.wraps(func)
    def wrapper(*args, **kwargs):
        start_time = time.time()
        start_memory = None
        
        try:
            import psutil
            process = psutil.Process()
            start_memory = process.memory_info().rss
        except ImportError:
            pass
        
        try:
            result = func(*args, **kwargs)
            success = True
            error = None
        except Exception as e:
            result = None
            success = False
            error = str(e)
            raise
        finally:
            end_time = time.time()
            processing_time = end_time - start_time
            
            end_memory = None
            memory_delta = None
            if start_memory:
                try:
                    end_memory = psutil.Process().memory_info().rss
                    memory_delta = end_memory - start_memory
                except:
                    pass
            
            # Log performance metrics
            perf_data = {
                'function': func.__name__,
                'processing_time_seconds': processing_time,
                'success': success,
                'timestamp': datetime.now(timezone.utc).isoformat()
            }
            
            if memory_delta is not None:
                perf_data['memory_delta_bytes'] = memory_delta
            
            if error:
                perf_data['error'] = error
            
            # Log at debug level
            logger = logging.getLogger(func.__module__)
            logger.debug(f"Performance: {json.dumps(perf_data)}")
        
        return result
    
    return wrapper

# ===================================================================
# UPDATE THE __all__ EXPORT LIST AT THE END OF YOUR FILE
# ===================================================================
# Add these to your existing __all__ list (don't replace the whole list):

# Wallet processing utilities to add to existing __all__:
wallet_utils_exports = [
    'validate_wallet_address',
    'normalize_wallet_address', 
    'extract_wallet_addresses_from_logs',
    'classify_wallet_type',
    'calculate_processing_rate',
    'estimate_completion_time',
    'format_wallet_processing_summary',
    'create_processing_checkpoint',
    'parse_rpc_logs_response',
    'batch_wallet_addresses',
    'create_wallet_filter_params',
    'detect_wallet_activity_patterns',
    'validate_processing_range',
    'format_processing_duration',
    'create_wallet_processing_context',
    'classify_processing_error',
    'create_error_report',
    'get_optimal_batch_size',
    'track_processing_performance'  # Add this line

]
