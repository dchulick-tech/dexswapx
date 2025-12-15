#!/usr/bin/env python3
from __future__ import annotations
from typing import Any, Dict, List, Optional
import logging

class PoolProcessor:
    """
    Orchestrates pool operations for a token. With the DTO-centric API, this stays thin.
    """

    def __init__(self, api_manager, config, logger: Optional[logging.Logger] = None):
        self.api = api_manager
        self.config = config
        self.logger = logger or logging.getLogger(__name__)
        
    @staticmethod       
    def _lc(x):
        return (x or "").strip().lower()        

    @staticmethod
    def _lower(s: Optional[str]) -> str:
        return (s or "").strip().lower()

    def filter_pools(self, pairs, cfg=None):
        """
        Keep only pools that match configured chain & dex.
        Accepts a list of Pair DTOs or raw Dexscreener dicts.
        If fields are missing, assume the adapter already filtered and keep them.
        """
        cfg = cfg or self.config
        get_str = getattr(cfg, "get_string", None)
        if callable(get_str):
            want_chain = self._lc(get_str("gb_chain_id", "sonic"))
            want_dex   = self._lc(get_str("gb_chain_dexid", "swapx"))
        else:
            want_chain = self._lc((cfg or {}).get("gb_chain_id", "sonic"))
            want_dex   = self._lc((cfg or {}).get("gb_chain_dexid", "swapx"))
    
        out = []
        for p in pairs or []:
            # DTO fields
            p_chain = self._lc(getattr(p, "chain", None) or getattr(p, "chain_id", None))
            p_dex   = self._lc(getattr(p, "dex", None)   or getattr(p, "dex_id", None))
            # Raw dict fallback
            if isinstance(p, dict):
                if not p_chain:
                    p_chain = self._lc(p.get("chainId") or p.get("chain"))
                if not p_dex:
                    p_dex = self._lc(p.get("dexId") or p.get("dex"))
    
            # If fields missing, keep it (adapter already filtered). Otherwise require exact match.
            if (not p_chain and not p_dex) or (p_chain == want_chain and p_dex == want_dex):
                out.append(p)
        return out

