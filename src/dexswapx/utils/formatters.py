#!/usr/bin/env python3
"""
DexSwapx Formatters Module
Provides formatting functions for numbers, durations, percentages, and JSON serialization.
"""

import math
import json
import logging
from datetime import datetime, timezone, timedelta
from decimal import Decimal, InvalidOperation, ROUND_DOWN
from typing import Any, Iterable, Tuple, Sequence, Dict, List, Optional, Union
from enum import Enum
from urllib.parse import urlparse  # needed by is_valid_image_url
# Add this import at the top of formatters.py
from .database_utils import is_mysql_duplicate_error, coerce_pokey, coerce_int_key

# Constants
ZERO20 = b'\x00' * 20

# Type aliases
BytesLike = Union[bytes, bytearray, memoryview]

_DEC_ZERO = Decimal("0")


def _addr_to_bytes(addr: Union[BytesLike, str]) -> bytes:
    """
    Normalize an address that may be bytes/memoryview/bytearray or a hex string
    (with or without 0x) into raw 20 bytes.
    """
    if isinstance(addr, (bytes, bytearray)):
        b = bytes(addr)
        if len(b) == 20:
            return b
        raise ValueError(f"address bytes wrong length: {len(b)} (expected 20)")
    if isinstance(addr, memoryview):
        b = addr.tobytes()
        if len(b) == 20:
            return b
        raise ValueError(f"address memoryview wrong length: {len(b)} (expected 20)")
    if isinstance(addr, str):
        h = addr.strip().lower()
        if h.startswith("0x"):
            h = h[2:]
        # pad if someone passed short hex (defensive)
        b = bytes.fromhex(h.zfill(40))
        if len(b) != 20:
            raise ValueError(f"address hex wrong length after decode: {len(b)}")
        return b
    raise TypeError(f"Unsupported address type: {type(addr)}")

def _addr_to_hex(addr: Union[BytesLike, str]) -> str:
    """For logs only: render a 20-byte address as 0x… lowercase hex."""
    b = _addr_to_bytes(addr)
    return b20_to_hex(b)

def hex_to_20b(addr_hex: str) -> bytes:
    h = addr_hex.strip().lower()
    if h.startswith("0x"): h = h[2:]
    return bytes.fromhex(h.zfill(40))  # 20 bytes

def hex_to_32b(hx: str) -> bytes:
    h = hx.strip().lower()
    if h.startswith("0x"): h = h[2:]
    return bytes.fromhex(h.zfill(64))  # 32 bytes

def b20_to_hex(b: bytes) -> str:
    return "0x" + bytes(b).hex()

def b32_to_hex(b: bytes) -> str:
    return "0x" + bytes(b).hex()

from typing import Optional, Union

from typing import Optional, Union, Set



# In formatters.py
def _to_bytes32(value: Optional[Union[BytesLike, str]]) -> Optional[bytes]:
    """Convert to exactly 32 bytes."""
    if value is None:
        return None
    
    if isinstance(value, (bytes, bytearray, memoryview)):
        b = bytes(value)
        return b if len(b) == 32 else None
    
    if isinstance(value, str):
        s = value.strip()
        if s.startswith(("0x", "0X")):
            s = s[2:]
        try:
            b = bytes.fromhex(s)
            return b if len(b) == 32 else None
        except ValueError:
            return None
    
    return None

def _to_addr20(value: Optional[Union[BytesLike, str]]) -> Optional[bytes]:
    """Convert to exactly 20 bytes (Ethereum address)."""
    if value is None:
        return None
    
    if isinstance(value, (bytes, bytearray, memoryview)):
        b = bytes(value)
        return b if len(b) == 20 else None
    
    if isinstance(value, str):
        s = value.strip()
        if s.startswith(("0x", "0X")):
            s = s[2:]
        try:
            b = bytes.fromhex(s)
            return b if len(b) == 20 else None
        except ValueError:
            return None
    
    return None

def _valid_wallet(addr: Optional[bytes], pool_address: Optional[bytes]) -> bool:
    """Check if address is a valid wallet (not None, not zero, not pool itself)."""
    if not addr or len(addr) != 20:
        return False
    if addr == b'\x00' * 20:
        return False
    if pool_address and addr == pool_address:
        return False
    return True

def to_decimal(value: Any, default: Optional[Decimal] = _DEC_ZERO) -> Optional[Decimal]:
    """Best-effort convert to Decimal (stringify first), else default."""
    if value is None:
        return default
    try:
        # Treat empty strings as missing
        if isinstance(value, str) and value.strip() == "":
            return default
        return Decimal(str(value))
    except (InvalidOperation, ValueError, TypeError):
        return default

def safe_hex_to_int(value, default=0):
    """Safely convert hex string to int, handling both hex and decimal formats."""
    if not value:
        return default
    
    try:
        if isinstance(value, str):
            if value.startswith('0x'):
                return int(value, 16)
            else:
                return int(value)
        elif isinstance(value, int):
            return value
        else:
            return default
    except (ValueError, TypeError):
        return default

def safe_decimal(
    value: Any,
    default: Optional[Decimal] = _DEC_ZERO,
    *,
    allow_none: bool = True,
    scale: Optional[int] = None,
    rounding=ROUND_DOWN,
) -> Optional[Decimal]:
    """
    Backward-compatible safe decimal:
      - supports legacy calls: safe_decimal(value, 0)
      - supports new keyword usage: safe_decimal(value, allow_none=True, scale=18)

    Returns:
      Decimal (optionally quantized), or default/None.
    """
    d = to_decimal(value, default=None)
    if d is None:
        return (None if allow_none else (default if default is not None else _DEC_ZERO))

    if scale is None:
        return d

    quantum = Decimal(1).scaleb(-scale)  # 10^-scale
    try:
        return d.quantize(quantum, rounding=rounding)
    except InvalidOperation:
        return (None if allow_none else (default if default is not None else _DEC_ZERO))

def effective_token_limit(args, config, default: int = None) -> Optional[int]:
    """Get effective token limit from args or config."""
    # Check CLI args first
    limit = getattr(args, 'pr_token_limit', None) or getattr(args, 'limit', None)
    if limit is not None:
        return int(limit)
    
    # Check config
    if config:
        return config.get_int('pr_token_limit', default)
    
    return default




def normalize(
    value: Any,
    *,
    scale: Optional[int] = None,
    allow_none: bool = True,
    rounding=ROUND_DOWN,
    default: Optional[Decimal] = _DEC_ZERO,
) -> Optional[Decimal]:
    """
    Normalize arbitrary input to a Decimal with a fixed scale.
    Just calls safe_decimal under the hood.
    """
    return safe_decimal(value, default=default, allow_none=allow_none, scale=scale, rounding=rounding)

def format_number(
    value: Optional[Union[int, float, Decimal, str]], 
    decimals: int = 2,
    use_suffixes: bool = True,
    prefix: str = "",
    suffix: str = ""
) -> str:
    """
    Format number with optional suffixes (K, M, B, T).
    
    Args:
        value: Number to format
        decimals: Number of decimal places
        use_suffixes: Whether to use K, M, B, T suffixes
        prefix: Prefix to add (e.g., "$")
        suffix: Suffix to add (e.g., " USD")
        
    Returns:
        Formatted number string
    """
    if value is None:
        return f"{prefix}0{suffix}"
    
    try:
        # Convert to float for processing
        if isinstance(value, str):
            num_value = float(value)
        elif isinstance(value, Decimal):
            num_value = float(value)
        else:
            num_value = float(value)
    except (ValueError, TypeError, InvalidOperation):
        return f"{prefix}0{suffix}"
    
    if not use_suffixes:
        return f"{prefix}{num_value:,.{decimals}f}{suffix}"
    
    abs_value = abs(num_value)
    sign = "-" if num_value < 0 else ""
    
    if abs_value >= 1_000_000_000_000:  # Trillion
        formatted = f"{abs_value / 1_000_000_000_000:.{decimals}f}T"
    elif abs_value >= 1_000_000_000:    # Billion
        formatted = f"{abs_value / 1_000_000_000:.{decimals}f}B"
    elif abs_value >= 1_000_000:        # Million
        formatted = f"{abs_value / 1_000_000:.{decimals}f}M"
    elif abs_value >= 1_000:            # Thousand
        formatted = f"{abs_value / 1_000:.{decimals}f}K"
    else:
        formatted = f"{abs_value:.{decimals}f}"
    
    return f"{prefix}{sign}{formatted}{suffix}"

def to_int(value: Any, default: int = 0) -> int:
    """Safely convert arbitrary input to int (None, '', '123.45' -> int)."""
    try:
        if value is None or (isinstance(value, str) and value.strip() == ""):
            return default
        return int(float(value))
    except (ValueError, TypeError):
        return default

def to_float(value: Any, default: float = 0.0) -> float:
    """Safely convert arbitrary input to float (None, '' -> default)."""
    try:
        if value is None or (isinstance(value, str) and value.strip() == ""):
            return default
        return float(value)
    except (ValueError, TypeError):
        return default

def to_hex0x(value: Any) -> str:
    """
    Convert int/float/str to 0x-prefixed lowercase hex.

    Examples:
    to_hex0x(10)      -> '0xa'
    to_hex0x('10')    -> '0xa'
    to_hex0x('0x10')  -> '0x10'
    """
    try:
        if isinstance(value, str):
            s = value.strip().lower()
            if s.startswith("0x"):
                # normalize any valid 0x string
                return hex(int(s, 16))
            return hex(int(float(s)))
        # ints/floats/other numeric
        return hex(int(value))
    except Exception:
        return "0x0"


def from_hex0x(value: Any, default: int = 0) -> int:
    """Convert 0x-prefixed hex string (or int-like) to int; default on bad input."""
    try:
        if isinstance(value, str):
            return (
                int(value, 16) if value.lower().startswith("0x") else int(float(value))
            )
        return int(value)
    except Exception:
        return default
    
def safe_gt(left: Any, right: Any, *, left_default: float = 0.0, right_default: float = 0.0) -> bool:
    """Safe '>' by coercing both sides to float."""
    return to_float(left, left_default) > to_float(right, right_default)


def format_currency(
    value: Optional[Union[int, float, Decimal, str]],
    currency: str = "USD",
    decimals: int = 2,
    use_suffixes: bool = True,
) -> str:
    """
    Format number as currency.
    
    Args:
        value: Number to format
        currency: Currency symbol or code
        decimals: Number of decimal places
        use_suffixes: Whether to use K, M, B, T suffixes
        
    Returns:
        Formatted currency string
    """
    if currency.upper() == "USD":
        prefix = "$"
    else:
        prefix = f"{currency} "
    
    return format_number(value, decimals, use_suffixes, prefix)

def format_percentage(
    value: Optional[Union[int, float, Decimal, str]],
    decimals: int = 2,
    include_sign: bool = True,
) -> str:
    """
    Format number as percentage.

    Args:
        value: Number to format (as decimal, e.g., 0.05 for 5%)
        decimals: Number of decimal places
        include_sign: Whether to include + for positive values

    Returns:
        Formatted percentage string
    """
    if value is None:
        return "0.00%"

    try:
        # Convert to float for processing
        if isinstance(value, str):
            num_value = float(value)
        elif isinstance(value, Decimal):
            num_value = float(value)
        else:
            num_value = float(value)
    except (ValueError, TypeError, InvalidOperation):
        return "0.00%"

    # Convert to percentage
    percentage = num_value * 100

    # Format with sign
    if include_sign and percentage > 0:
        return f"+{percentage:.{decimals}f}%"
    else:
        return f"{percentage:.{decimals}f}%"


def format_timestamp(
    timestamp: Optional[Union[datetime, str, int, float]],
    format_type: str = "iso",
    timezone_aware: bool = True
) -> str:
    """
    Format timestamp to string.
    
    Args:
        timestamp: Timestamp to format
        format_type: Format type ('iso', 'readable', 'short')
        timezone_aware: Whether to include timezone info
        
    Returns:
        Formatted timestamp string
    """
    if timestamp is None:
        return ""
    
    try:
        # Convert to datetime
        if isinstance(timestamp, datetime):
            dt = timestamp
        elif isinstance(timestamp, str):
            # Try to parse ISO format
            dt = datetime.fromisoformat(timestamp.replace('Z', '+00:00'))
        elif isinstance(timestamp, (int, float)):
            # Unix timestamp
            dt = datetime.fromtimestamp(timestamp, tz=timezone.utc)
        else:
            return ""
        
        # Ensure timezone awareness
        if timezone_aware and dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        
        # Format based on type
        if format_type == "iso":
            return dt.isoformat()
        elif format_type == "readable":
            return dt.strftime("%Y-%m-%d %H:%M:%S UTC")
        elif format_type == "short":
            return dt.strftime("%m/%d %H:%M")
        else:
            return dt.isoformat()
    
    except (ValueError, TypeError, AttributeError):
        return ""
    
def format_commas(value) -> str:
    """Format number with thousands separators (no suffixes, no decimals)."""
    return format_number(value, decimals=0, use_suffixes=False)

def format_duration(seconds: float) -> str:
    """Format duration in seconds to human readable string."""
    if seconds < 60:
        return f"{seconds:.2f}s"
    elif seconds < 3600:
        return f"{seconds/60:.1f}m"
    else:
        return f"{seconds/3600:.1f}h"


def format_address(address: Optional[str], length: int = 8) -> str:
    """
    Format Ethereum address with truncation.
    
    Args:
        address: Ethereum address
        length: Number of characters to show from start and end
        
    Returns:
        Formatted address string
    """
    if not address:
        return ""
    
    address = address.strip()
    if len(address) <= (length * 2 + 3):  # No need to truncate
        return address
    
    return f"{address[:length]}...{address[-length:]}"


def safe_json_serialize(
    obj: Any, indent: Optional[int] = None, sort_keys: bool = False
) -> str:
    """
    Safely serialize object to JSON, handling special types.
    
    Args:
        obj: Object to serialize
        indent: JSON indentation
        sort_keys: Whether to sort keys
        
    Returns:
        JSON string
    """
    def json_serializer(obj):
        """Custom JSON serializer for special types."""
        if isinstance(obj, datetime):
            return obj.isoformat()
        elif isinstance(obj, Decimal):
            return str(obj)
        elif isinstance(obj, Enum):
            return obj.value
        elif hasattr(obj, 'to_dict'):
            return obj.to_dict()
        elif hasattr(obj, '__dict__'):
            return {k: v for k, v in obj.__dict__.items() if not k.startswith('_')}
        else:
            return str(obj)
    
    try:
        return json.dumps(obj, default=json_serializer, indent=indent, sort_keys=sort_keys)
    except Exception as e:
        return json.dumps({"error": f"Serialization failed: {str(e)}"})

def format_price_change(
    current_price: Optional[Union[float, Decimal, str]],
    previous_price: Optional[Union[float, Decimal, str]],
    as_percentage: bool = True,
    decimals: int = 2,
) -> str:
    """
    Format price change between two prices.
    
    Args:
        current_price: Current price
        previous_price: Previous price
        as_percentage: Whether to format as percentage
        decimals: Number of decimal places
        
    Returns:
        Formatted price change string
    """
    if current_price is None or previous_price is None:
        return "0%" if as_percentage else "0"
    
    try:
        current = Decimal(str(current_price))
        previous = Decimal(str(previous_price))
        
        if previous == 0:
            return "∞%" if as_percentage else "∞"
        
        change = current - previous
        
        if as_percentage:
            percentage_change = (change / previous) * 100
            return format_percentage(percentage_change / 100, decimals)
        else:
            return format_number(change, decimals)
    
    except (InvalidOperation, ValueError, TypeError):
        return "0%" if as_percentage else "0"


def format_market_cap_rank(rank: Optional[Union[int, str]]) -> str:
    """
    Format market cap rank with ordinal suffix.
    
    Args:
        rank: Market cap rank
        
    Returns:
        Formatted rank string
    """
    if rank is None:
        return "Unranked"
    
    try:
        rank_int = int(rank)
        if rank_int <= 0:
            return "Unranked"
        
        # Add ordinal suffix
        if 10 <= rank_int % 100 <= 20:
            suffix = "th"
        else:
            suffix = {1: "st", 2: "nd", 3: "rd"}.get(rank_int % 10, "th")
        
        return f"#{rank_int}{suffix}"
    except (ValueError, TypeError):
        return "Unranked"


def normalize_address(address: Any, *, require_0x: bool = True) -> str | None:
    """Lowercase and sanity-check an EVM address. Returns None if invalid."""
    if not address:
        return None
    s = str(address).strip().lower()
    if require_0x and not s.startswith("0x"):
        return None
    if require_0x and len(s) != 42:
        return None
    return s

def is_mysql_duplicate_error(exc: Exception) -> bool:
    """
    Detect MySQL duplicate key error (1062) across common DB drivers.
    """
    try:
        # PyMySQL: exc.args like (1062, "Duplicate entry '...' for key '...'")
        if hasattr(exc, "args") and len(getattr(exc, "args")) >= 1:
            code = exc.args[0]
            if isinstance(code, int) and code == 1062:
                return True
        # Fallback: message substring
        msg = str(exc)
        return "Duplicate entry" in msg and "for key" in msg
    except Exception:
        return False

def coerce_chain_id(v: Any, *, alias: dict[str, int] | None = None, default: int | None = 146) -> int | None:
    """Coerce chain aliases/strings to an int (e.g., 'sonic' -> 146)."""
    if v is None:
        return default
    if isinstance(v, int):
        return v
    s = str(v).strip().lower()
    if s.isdigit():
        return int(s)
    amap = {
        "sonic": 146,
        "ethereum": 1, "eth": 1,
        "bsc": 56, "binance-smart-chain": 56,
        "polygon": 137, "matic": 137,
        "arbitrum": 42161,
        "optimism": 10,
        "base": 8453,
        "avalanche": 43114, "avax": 43114,
        "fantom": 250, "ftm": 250,
    }
    if alias:
        amap.update(alias)
    return amap.get(s, default)

def coerce_dex_id(v: Any, *, mapping: dict[str, int] | None = None) -> int | str | None:
    """
    If your DB stores numeric DEX ids, supply a mapping; otherwise pass through strings.
    """
    if v is None:
        return None
    if isinstance(v, int):
        return v
    s = str(v).strip()
    if s.isdigit():
        return int(s)
    if mapping:
        m = mapping.get(s.lower())
        return m if m is not None else s
    return s

def coerce_int_key(name: str, v: Any, prefer_keys: Sequence[str] = ("TkKey", "token_key", "id", "key")) -> int | None:
    """
    Accept int/float/str digits, dict row with known id keys, or single-item list/tuple/set.
    Return clean int or None (no raise).
    """
    if v is None:
        return None
    # unwrap collections
    if isinstance(v, (list, tuple, set)):
        if len(v) == 1:
            v = next(iter(v))
        else:
            return None
    # dict-like row
    if isinstance(v, dict):
        for k in prefer_keys:
            if k in v and v[k] is not None:
                v = v[k]
                break
    # final coercions
    if isinstance(v, int):
        return v
    if isinstance(v, float):
        return int(v)
    if isinstance(v, str) and v.strip().isdigit():
        return int(v.strip())
    return None

def coerce_pokey(v: Any) -> int | None:
    """
    Coerce DB returns into an int PoKey (int/float/str digits, dicts with PoKey/id-like, or lists/tuples thereof).
    """
    if v is None:
        return None
    if isinstance(v, int):
        return v
    if isinstance(v, float):
        return int(v)
    if isinstance(v, str) and v.strip().isdigit():
        return int(v.strip())
    if isinstance(v, dict):
        for k in ("PoKey", "po_key", "pokey", "id", "key", "lastrowid", "last_insert_id"):
            if k in v and v[k] is not None:
                return coerce_pokey(v[k])
        return None
    if isinstance(v, (list, tuple)):
        if not v:
            return None
        if len(v) == 1:
            return coerce_pokey(v[0])
        for item in v:
            r = coerce_pokey(item)
            if r is not None:
                return r
        return None
    return None

def truncate_string(
    text: Optional[str], max_length: int = 50, suffix: str = "..."
) -> str:
    """
    Truncate string with suffix if too long.

    Args:
        text: Text to truncate
        max_length: Maximum length
        suffix: Suffix to add when truncated

    Returns:
        Truncated string
    """
    if not text:
        return ""
    
    if len(text) <= max_length:
        return text
    
    return text[: max_length - len(suffix)] + suffix

# --- Simple precedence helpers: CLI arg > SystemConfig > default ---
def _arg(self, name: str, default=None):
    try:
        return getattr(self.args, name)
    except AttributeError:
        return default

def _cfg_str(self, key: str, default: str, cli: str | None = None) -> str:
    v = self._arg(cli, None) if cli else None
    if v is not None and v != "":
        return str(v)
    try:
        return str(self.config.get_string(key, default))
    except Exception:
        return str(default)

def _cfg_int(self, key: str, default: int, cli: str | None = None) -> int:
    v = self._arg(cli, None) if cli else None
    if v is not None:
        try:
            return int(v)
        except Exception:
            pass
    try:
        return int(self.config.get_int(key, default))
    except Exception:
        return int(default)

def _cfg_bool(self, key: str, default: bool, cli_enable: str | None = None, cli_disable: str | None = None) -> bool:
    if cli_enable and self._arg(cli_enable, False):
        return True
    if cli_disable and self._arg(cli_disable, False):
        return False
    try:
        return bool(self.config.get_bool(key, default))
    except Exception:
        return bool(default)

def is_valid_image_url(url: str) -> bool:
    """Validate image URL format."""
    try:
        if not url or not isinstance(url, str):
            return False
            
        # Basic URL validation
        parsed = urlparse(url)
        if not parsed.scheme or not parsed.netloc:
            return False
            
        # Check for common image extensions or known image services
        url_lower = url.lower()
        valid_extensions = ['.png', '.jpg', '.jpeg', '.webp', '.svg', '.gif']
        valid_domains = ['dexscreener.com', 'cdn.dexscreener.com', 'dd.dexscreener.com']
        
        # Accept if it has image extension or is from known image service
        return any(url_lower.endswith(ext) for ext in valid_extensions) or any(
            domain in url_lower for domain in valid_domains
        )
              
    except Exception:
        return False


def map_website_label_to_type(label: str) -> str:
    """Map website label to appropriate link type."""
    if not label:
        return 'website'
        
    label_lower = label.lower()
    
    # Map common labels to specific types
    if 'whitepaper' in label_lower or 'docs' in label_lower:
        return 'whitepaper'
    elif 'website' in label_lower or 'site' in label_lower:
        return 'website'
    else:
        return 'website'  # Default


def ensure_console_logging(logger: logging.Logger, level: str | int = "DEBUG") -> None:
    """Attach a console handler if none exist; set level."""
    if isinstance(level, str):
        level = getattr(logging, level.upper(), logging.DEBUG)
    logger.setLevel(level)
    if not logger.handlers:
        h = logging.StreamHandler()
        h.setFormatter(
            logging.Formatter("%(asctime)s %(levelname)s %(name)s: %(message)s")
        )
        logger.addHandler(h)
    # Avoid double printing via root
    logger.propagate = False

def _to_int(v):
    if v is None:
        return None
    try:
        return int(v)
    except Exception:
        return None

def _to_float(v):
    if v is None:
        return None
    try:
        return float(v)
    except Exception:
        return None

def _to_ts(v):
    # accept int or string
    try:
        return int(v) if v is not None else None
    except Exception:
        return None
