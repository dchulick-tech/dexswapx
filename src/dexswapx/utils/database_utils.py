#!/usr/bin/env python3
"""
Database-specific utility functions for DexSwapX.
Handles database type coercion, error detection, and data normalization.
"""

from decimal import Decimal
from typing import Any, Optional, Sequence


def is_mysql_duplicate_error(exc: Exception) -> bool:
    """Detect MySQL duplicate key error (1062) across common DB drivers."""
    try:
        if hasattr(exc, "args") and len(getattr(exc, "args")) >= 1:
            code = exc.args[0]
            if isinstance(code, int) and code == 1062:
                return True
        msg = str(exc)
        return "Duplicate entry" in msg and "for key" in msg
    except Exception:
        return False


# database_utils.py


def coerce_pokey(value) -> int:
    """
    Coerce a primary/ordinal key (PK) to int.
    Accepts int, str (decimal), bytes (big-endian), None.
    Raises ValueError for invalid inputs.
    """
    if value is None:
        raise ValueError("po/key cannot be None")
    if isinstance(value, int):
        return value
    if isinstance(value, (bytes, bytearray)):
        return int.from_bytes(value, "big", signed=False)
    if isinstance(value, str):
        v = value.strip()
        if v.lower().startswith("0x"):
            return int(v, 16)
        return int(v, 10)
    raise ValueError(f"unsupported po/key type: {type(value)}")


def coerce_int_key(value, *, default: int | None = None) -> int:
    """
    Coerce any common scalar to int (same rules as above) with optional default.
    """
    try:
        return coerce_pokey(value)
    except Exception:
        if default is not None:
            return default
        raise


# Add other database-specific functions from formatters.py
