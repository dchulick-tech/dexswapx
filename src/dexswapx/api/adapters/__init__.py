# Author: acg
# Phase 2: Adapter protocol + simple fixture-friendly base
from __future__ import annotations

# src/dexswapx/api/adapters/__init__.py
from .base import BaseAdapter

# ⛑️ Back-compat shim so old imports keep working:
try:
    from dexswapx.api.models import DataSource
except Exception:
    # Minimal fallback to avoid ImportError; you can remove this once all
    # imports are fixed.
    class DataSource(str):
        pass


__all__ = ["BaseAdapter", "DataSource"]
