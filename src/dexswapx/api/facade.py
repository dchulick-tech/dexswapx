# src/dexswapx/api/facade.py
from __future__ import annotations

from dataclasses import dataclass
from typing import Any, Callable, Dict, Mapping, Optional, Tuple
import time
import logging

from dexswapx.api.capabilities import Capability
from dexswapx.api.policies import TTLCache, RetryableNetworkError, RateLimitError, ApiResponseError
from dexswapx.api.adapters.base import BaseAdapter

logger = logging.getLogger(__name__)

# --------------------------- routing/config helpers ---------------------------

@dataclass
class FacadeConfig:
    # TTLs (seconds)
    ttl_pairs: float = 0.0
    ttl_quotes: float = 0.0
    ttl_blocks: float = 0.0
    ttl_logs: float = 0.0
    # Route order (lowercased names)
    route_get_pairs: Tuple[str, ...] = ()
    route_get_token_quote: Tuple[str, ...] = ()
    route_get_block: Tuple[str, ...] = ()
    route_get_transaction: Tuple[str, ...] = ()
    route_get_logs: Tuple[str, ...] = ()
    route_trace_call: Tuple[str, ...] = ()
    route_eth_rpc: Tuple[str, ...] = ()
    route_get_abi: Tuple[str, ...] = () 

def _config_from_getter(get_config: Callable[[str, Optional[str]], Optional[str]]) -> FacadeConfig:
    """Build FacadeConfig from your config getter (key -> value)."""
    def gi(k: str, default: Optional[str] = None) -> Optional[str]:
        return get_config(k, default)

    def gfloat(k: str, default: float) -> float:
        v = gi(k, None)
        try:
            return float(v) if v is not None else default
        except Exception:
            return default

    def parse_route(value: Any) -> Tuple[str, ...]:
        if value is None:
            return tuple()
        if isinstance(value, (tuple, list)):
            return tuple(str(x).strip().lower() for x in value if str(x).strip())
        s = str(value)
        return tuple(part.strip().lower() for part in s.split(">") if part.strip())

    return FacadeConfig(
        ttl_pairs=gfloat("api_cache_ttl_pairs_s", 0.0),
        ttl_quotes=gfloat("api_cache_ttl_quotes_s", 0.0),
        ttl_blocks=gfloat("api_cache_ttl_blocks_s", 0.0),
        ttl_logs=gfloat("api_cache_ttl_logs_s", 0.0),
        route_get_pairs=parse_route(gi("rt_get_pairs", "")),
        route_get_token_quote=parse_route(gi("rt_get_token_quote", "")),
        route_get_block=parse_route(gi("rt_get_block", "")),
        route_get_transaction=parse_route(gi("rt_get_transaction", "")),
        route_get_logs=parse_route(gi("rt_get_logs", "")),
        route_get_abi=parse_route(gi("rt_get_abi", "")),        
        route_trace_call=parse_route(gi("rt_trace_call", "")),  # ← NEW
        route_eth_rpc=parse_route(gi("rt_eth_rpc", "")),        
    )
# --------------------------------- facade ------------------------------------

class ApiFacade:
    """
    - Route strictly by configured order (no pre-filtering).
    - Evaluate first; only cache realized values (when TTL > 0).
    - Robust canonical cache keys (kwargs order-insensitive).
    - Fallback on RetryableNetworkError / RateLimitError / TypeError (tests).
    """

    ORDER_INSENSITIVE_LIST_FIELDS = {"addrs"}

    def __init__(
        self,
        adapters: Optional[Dict[str, BaseAdapter]] = None,
        get_config: Optional[Callable[[str, Optional[str]], Optional[str]]] = None,
        cache: Optional[TTLCache] = None,
    ):
        self._cfg = _config_from_getter(get_config or (lambda k, d=None: d))
        self._adapters: Dict[str, BaseAdapter] = {str(k).lower(): v for k, v in (adapters or {}).items()}
        self._cache: Dict[str, Tuple[float, Any]] = {}
        self._get_config = get_config or (lambda k, d=None: d)
        self.get_config = self._get_config

    # -------------------------- adapter selection --------------------------
    def _choose_adapter(self, route, required: Optional[Capability] = None):
        """
        Yield (name, adapter) strictly in the order given by `route`.
        Accepts a string "a>b>c" or an iterable ("a","b","c").
        """
        if not route:
            return
        if isinstance(route, (tuple, list)):
            names = [str(x).strip().lower() for x in route if str(x).strip()]
        else:
            names = [s.strip().lower() for s in str(route).split(">") if s.strip()]
        for name in names:
            ad = self._adapters.get(name)
            if not ad:
                continue
            yield name, ad

    @staticmethod
    def _provider_name(adapter: Any, fallback: str) -> str:
        try:
            return str(adapter.name())
        except Exception:
            return fallback
    # ------------------------ cache key canonicalization ------------------------


    def _canon(self, value: Any) -> Any:
        from collections.abc import Mapping as _Mapping
        # Mapping
        if isinstance(value, _Mapping):
            return tuple((k, self._canon(value[k])) for k in sorted(value))
        # Sequence (keep order) but not str/bytes
        if isinstance(value, (list, tuple)):
            return tuple(self._canon(v) for v in value)
        # Sets: order-insensitive
        if isinstance(value, (set, frozenset)):
            return tuple(sorted(self._canon(v) for v in value))
        return value

    def _canon_field(self, name: str, value: Any) -> Any:
        if name in self.ORDER_INSENSITIVE_LIST_FIELDS and isinstance(value, (list, tuple, set, frozenset)):
            return tuple(sorted(self._canon(v) for v in value))
        return self._canon(value)

    def _hashable_kwargs(self, kwargs: Dict[str, Any]) -> Tuple[Tuple[str, Any], ...]:
        return tuple((k, self._canon_field(k, v)) for k, v in sorted(kwargs.items()))

    def _cache_key(self, provider: str, method: str, args, kwargs) -> tuple:
        """Stable cache key including provider, method, args, kwargs."""
        return (
            provider,
            method,
            self._freeze(args),
            self._freeze(kwargs),
        )
    
    def _cache_get(self, key):
        item = self._cache.get(key)
        if not item:
            return None
        exp, value = item
        if exp is not None and exp < time.time():
            self._cache.pop(key, None)
            return None
        return value
    
    def _cache_set(self, key, ttl: float, value):
        exp = (time.time() + ttl) if ttl and ttl > 0 else None
        self._cache[key] = (exp, value)

    def _freeze(self, x):
        """Make args/kwargs hashable and stable for cache keys."""
        if isinstance(x, dict):
            return tuple(sorted((k, self._freeze(v)) for k, v in x.items()))
        if isinstance(x, (list, tuple)):
            return tuple(self._freeze(v) for v in x)
        if isinstance(x, set):
            return tuple(sorted(self._freeze(v) for v in x))
        return x
    
    # ------------------------------- public API -------------------------------

    def get_pairs(self, *args, **kwargs):
        """SYNC get_pairs - returns result directly, no coroutine. NO counter logic here."""
        method = "get_pairs"
        last_exception = None
        
        for name, ad in self._choose_adapter(self._cfg.route_get_pairs, Capability.GET_PAIRS):
            try:
                provider = self._provider_name(ad, name)
                
                # Check cache first
                if self._cfg.ttl_pairs > 0:
                    key = self._cache_key(provider, method, args, kwargs)
                    cached = self._cache_get(key)
                    if cached is not None:
                        return cached
                
                # Cache miss or no caching - call adapter directly
                result = ad.get_pairs(*args, **kwargs)
                
                # Cache result if TTL is set
                if self._cfg.ttl_pairs > 0:
                    key = self._cache_key(provider, method, args, kwargs)
                    self._cache_set(key, self._cfg.ttl_pairs, result)
                
                return result
                
            except (RetryableNetworkError, RateLimitError) as e:
                last_exception = e
                continue
        
        if last_exception:
            raise last_exception
        raise ApiResponseError("facade", method, code="NO_PROVIDER", message="No provider available or all failed")

    def get_token_quote(self, *args, **kwargs):
        """SYNC get_token_quote - returns result directly, no coroutine. NO counter logic here."""
        method = "get_token_quote"
        last_exception = None
        
        for name, ad in self._choose_adapter(self._cfg.route_get_token_quote, Capability.GET_QUOTE):
            try:
                provider = self._provider_name(ad, name)
                
                # Check cache first
                if self._cfg.ttl_quotes > 0:
                    key = self._cache_key(provider, method, args, kwargs)
                    cached = self._cache_get(key)
                    if cached is not None:
                        return cached
                
                # Cache miss or no caching - call adapter directly
                result = ad.get_token_quote(*args, **kwargs)
                
                # Cache result if TTL is set
                if self._cfg.ttl_quotes > 0:
                    key = self._cache_key(provider, method, args, kwargs)
                    self._cache_set(key, self._cfg.ttl_quotes, result)
                
                return result
                
            except (RetryableNetworkError, RateLimitError) as e:
                last_exception = e
                continue
        
        if last_exception:
            raise last_exception
        raise ApiResponseError("facade", method, code="NO_PROVIDER", message="No provider available or all failed")

    def get_block(self, *args, **kwargs):
        """SYNC get_block - returns result directly, no coroutine."""
        method = "get_block"
        for name, ad in self._choose_adapter(self._cfg.route_get_block, Capability.GET_BLOCK):
            try:
                provider = self._provider_name(ad, name)
                
                # Check cache first
                if self._cfg.ttl_blocks > 0:
                    key = self._cache_key(provider, method, args, kwargs)
                    cached = self._cache_get(key)
                    if cached is not None:
                        return cached
                
                result = ad.get_block(*args, **kwargs)
                
                # Cache result if TTL is set
                if self._cfg.ttl_blocks > 0:
                    key = self._cache_key(provider, method, args, kwargs)
                    self._cache_set(key, self._cfg.ttl_blocks, result)
                
                return result
                
            except (RetryableNetworkError, RateLimitError):
                continue
        raise ApiResponseError("facade", method, code="NO_PROVIDER", message="No provider available or all failed")

    def get_transaction(self, *args, **kwargs):
        """SYNC get_transaction - returns result directly, no coroutine."""
        method = "get_transaction"
        for name, ad in self._choose_adapter(self._cfg.route_get_transaction, Capability.GET_TRANSACTION):
            try:
                provider = self._provider_name(ad, name)
                
                # Check cache first
                if self._cfg.ttl_blocks > 0:
                    key = self._cache_key(provider, method, args, kwargs)
                    cached = self._cache_get(key)
                    if cached is not None:
                        return cached
                
                result = ad.get_transaction(*args, **kwargs)
                
                # Cache result if TTL is set
                if self._cfg.ttl_blocks > 0:
                    key = self._cache_key(provider, method, args, kwargs)
                    self._cache_set(key, self._cfg.ttl_blocks, result)
                
                return result
                
            except (RetryableNetworkError, RateLimitError):
                continue
        raise ApiResponseError("facade", method, code="NO_PROVIDER", message="No provider available or all failed")

    async def get_logs(self, *args, **kwargs):
        """ASYNC get_logs - this one stays async as tests expect it."""
        method = "get_logs"
        for name, ad in self._choose_adapter(self._cfg.route_get_logs, None):
            provider = self._provider_name(ad, name)
    
            try:
                # Check cache first
                if self._cfg.ttl_logs > 0:
                    key = self._cache_key(provider, method, args, kwargs)
                    cached = self._cache_get(key)
                    if cached is not None:
                        return cached
                
                result = await ad.get_logs(*args, **kwargs)
                
                # Cache result if TTL is set
                if self._cfg.ttl_logs > 0:
                    key = self._cache_key(provider, method, args, kwargs)
                    self._cache_set(key, self._cfg.ttl_logs, result)
                
                return result
    
            except (RetryableNetworkError, RateLimitError, TypeError):
                continue
    
        raise ApiResponseError("facade", method, code="NO_PROVIDER", message="No provider available or all failed")

    async def get_contract_abi(self, address: str) -> str:
        """Pass-through to an etherscan-like adapter, if present."""
        ex = self._adapters.get("etherscan")
        if not ex or not hasattr(ex, "get_contract_abi"):
            raise ApiResponseError("facade", "get_contract_abi", code="NO_PROVIDER", message="Etherscan adapter not attached")
    
        # Pull config values via the injected getter
        base_url = self.get_config("et_api_base_url")
        api_key  = self.get_config("et_api_key")
        chain_id = str(self.get_config("gb_chain_number"))
    
        return await ex.get_contract_abi(address, base_url=base_url, api_key=api_key, chain_id=chain_id)

    async def get_contract_code(self, address: str) -> Optional[str]:
        """
        Get contract code for address classification (EOA vs contract).
        
        Args:
            address: Ethereum address to check
            
        Returns:
            Contract code hex string, or "0x" for EOA, None if failed
        """
        try:
            # Ensure address has 0x prefix
            if not address.startswith("0x"):
                address = f"0x{address}"
            
            # Use eth_call_rpc for eth_getCode
            response = await self.eth_call_rpc("eth_getCode", [address, "latest"])
            
            if response and isinstance(response, dict) and 'result' in response:
                return response['result']
            elif isinstance(response, str):
                return response
            else:
                return None
                
        except Exception as e:
            logger.warning(f"get_contract_code failed for {address}: {e}")
            return None

    async def get_transaction_by_hash(self, tx_hash) -> Optional[Dict[str, Any]]:
        """
        Get transaction details by hash for wallet fallback extraction.
        
        Args:
            tx_hash: Transaction hash (string with/without 0x, or bytes)
            
        Returns:
            Transaction data dict with 'from', 'to', 'input' fields, None if failed
        """
        try:
            # Convert bytes to hex string if needed
            if isinstance(tx_hash, bytes):
                tx_hash = tx_hash.hex()
            
            # Ensure tx_hash has 0x prefix
            if not tx_hash.startswith("0x"):
                tx_hash = f"0x{tx_hash}"
            
            # Use eth_call_rpc for eth_getTransactionByHash
            response = await self.eth_call_rpc("eth_getTransactionByHash", [tx_hash])
            
            if response and isinstance(response, dict):
                if 'result' in response:
                    tx_data = response['result']
                    if tx_data and tx_data != "null":
                        return tx_data
                # Direct response case
                elif 'hash' in response:
                    return response
            
            return None
                
        except Exception as e:
            # Handle hex() method for logging
            tx_hash_str = tx_hash.hex() if isinstance(tx_hash, bytes) else str(tx_hash)
            logger.warning(f"get_transaction_by_hash failed for {tx_hash_str}: {e}")
            return None        
     
    # ------------------------------- registry ---------------------------------

    def register(self, key: str, adapter: BaseAdapter) -> None:
        self._adapters[str(key).lower()] = adapter
    
    def has(self, key: str) -> bool:
        return str(key).lower() in self._adapters
    
    def get(self, key: str) -> Optional[BaseAdapter]:
        return self._adapters.get(str(key).lower())

    async def trace_call(self, call_obj: dict, *, trace_types: list[str] | None = None,
                         block_tag: str = "latest", provider: str | None = None):
        """
        Alchemy-style trace_call wrapper.
        Builds params: [ call_obj, trace_types or ['trace'], block_tag ]
        """
        trace_types = trace_types or ["trace"]
        params = [call_obj, trace_types, block_tag]
        # prefer explicit provider (alchemy) or route_trace_call
        route = (provider,) if provider else self._cfg.route_trace_call
        last_exc = None
        for name, ad in self._choose_adapter(route, Capability.TRACE_CALL):
            try:
                if hasattr(ad, "call"):
                    return await ad.call("trace_call", params)
                if hasattr(ad, "rpc_call"):
                    return await ad.rpc_call("trace_call", params)
                if hasattr(ad, "make_request"):
                    return await ad.make_request("trace_call", params)
            except (RetryableNetworkError, RateLimitError) as e:
                last_exc = e
                continue
        if last_exc:
            raise last_exc
        raise ApiResponseError("facade", "trace_call", code="NO_PROVIDER", message="No provider for trace_call")

    async def eth_call_rpc(self, method: str, params: list, *, provider: str | None = None):
        """
        Generic JSON-RPC passthrough (e.g., 'eth_getCode', 'eth_blockNumber').
        Pick adapter from route_eth_rpc unless a provider is specified.
        """
        route = (provider,) if provider else self._cfg.route_eth_rpc
        last_exc = None
        for name, ad in self._choose_adapter(route, Capability.GENERIC_JSON_RPC):
            try:
                # adapter may expose call / rpc_call / make_request; try in order
                if hasattr(ad, "call"):
                    return await ad.call(method, params)
                if hasattr(ad, "rpc_call"):
                    return await ad.rpc_call(method, params)
                if hasattr(ad, "make_request"):
                    return await ad.make_request(method, params)
            except (RetryableNetworkError, RateLimitError) as e:
                last_exc = e
                continue
        if last_exc:
            raise last_exc
        raise ApiResponseError("facade", "eth_call_rpc", code="NO_PROVIDER", message="No provider for eth_call_rpc")

    async def get_abi(self, address: str, *, provider: str | None = None) -> dict:
        """
        Fetch a contract ABI (Etherscan-style). Routes via route_get_abi.
        Adapters should implement get_abi(address) or expose fetch-like methods.
        """
        route = (provider,) if provider else self._cfg.route_get_abi
        last_exc = None
        for name, ad in self._choose_adapter(route, Capability.GET_ABI):
            try:
                # Preferred explicit method
                if hasattr(ad, "get_abi"):
                    return await ad.get_abi(address)
                # Generic fetch on Etherscan adapters (if they expose it)
                if hasattr(ad, "fetch_abi"):
                    return await ad.fetch_abi(address)
                # Fallback: generic HTTP-style call if adapter provides it
                if hasattr(ad, "call"):
                    # Some adapters accept method+params convention; try a standard shape
                    return await ad.call("get_abi", [address])
            except (RetryableNetworkError, RateLimitError, ApiResponseError) as e:
                last_exc = e
                continue
        if last_exc:
            raise last_exc
        raise ApiResponseError("facade", "get_abi", code="NO_PROVIDER",
                               message="No provider handled get_abi (route_get_abi)")           
    
# Back-compat alias used by tests
_Facade = ApiFacade

__all__ = ["ApiFacade", "_Facade", "FacadeConfig"]