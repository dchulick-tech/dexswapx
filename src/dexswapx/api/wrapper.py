# src/dexswapx/api/wrapper.py
from __future__ import annotations

import asyncio
import inspect

# Add at the VERY TOP of src/dexswapx/api/wrapper.py (before any imports):
import logging
import traceback
from dataclasses import asdict
from typing import Any, Dict, List, Optional, Union

from dexswapx.api.facade import ApiFacade
from dexswapx.api.models import LiveQuote, Pair  # keep only what exists

# CRITICAL: Define logger at module level FIRST
logger = logging.getLogger(__name__)


# If you actually use LiveCoinWatchSnapshot in this module, put it back
# and ensure models.py defines it.
try:
    from dexswapx.api.adapters.dexscreener import DexscreenerAdapter
except ImportError as e:
    logging.getLogger(__name__).warning(f"DexscreenerAdapter import failed: {e}")
    DexscreenerAdapter = None

try:
    from dexswapx.api.adapters.livecoinwatch import LiveCoinWatchAdapter
except ImportError as e:
    logging.getLogger(__name__).warning(f"LiveCoinWatchAdapter import failed: {e}")
    LiveCoinWatchAdapter = None

try:
    from dexswapx.api.adapters.etherscan import EtherscanAdapter
except ImportError as e:
    logging.getLogger(__name__).warning(f"EtherscanAdapter import failed, creating fallback: {e}")
    # Create a minimal Etherscan adapter fallback
    EtherscanAdapter = None

try:
    from dexswapx.api.capabilities import Capability
except ImportError as e:
    logging.getLogger(__name__).warning(f"Capability import failed: {e}")

    # Define minimal fallback
    class Capability:
        GET_SNAPSHOT = "get_snapshot"
        GET_QUOTE = "get_quote"
        GET_ABI = "get_abi"


try:
    from dexswapx.api.adapters.nownodes import NowNodesAdapter
except ImportError as e:
    logging.getLogger(__name__).warning(f"NowNodesAdapter import failed: {e}")
    NowNodesAdapter = None

try:
    from dexswapx.api.adapters.alchemy import AlchemyAdapter
except ImportError as e:
    logging.getLogger(__name__).warning(f"AlchemyAdapter import failed: {e}")
    AlchemyAdapter = None

# --- helpers ----------------------------------------------------------


def _resolve_maybe_awaitable(x):
    """
    Resolve sync-or-async results from facade/adapters in a sync context.
    - If x is awaitable and there's a running loop, schedule it.
    - If x is awaitable with no loop, run it to completion.
    - Else, return x.
    """
    if inspect.isawaitable(x):
        try:
            loop = asyncio.get_running_loop()
        except RuntimeError:
            # no running loop -> safe to run
            return asyncio.run(x)
        # running loop -> schedule and block until done
        return loop.run_until_complete(x)  # OK in tests (no nested loop)
    return x


async def _await_if_needed(x):
    """Only used when you are already in async code paths."""
    if inspect.isawaitable(x):
        return await x
    return x


class APIRouterWrapper:
    """Thin wrapper so tests can import a router wrapper symbol."""

    def __init__(self, facade: ApiFacade):
        self._facade = facade

    def facade(self) -> ApiFacade:
        return self._facade


class ApiWrapper:
    """
    Thin, backwards-compatible facade wrapper.

    - Keeps legacy knobs: pair/quote output format.
    - Delegates to ApiFacade routing (no direct adapter access).
    """

    def __init__(
        self,
        *,
        cfg,
        facade: Optional[Any] = None,
        adapters: Optional[Dict[str, Any]] = None,
        logger: Optional[logging.Logger] = None,
    ):
        self.cfg = cfg  # <-- FIX: store cfg, used by build_facade()
        # print(f"[DEBUG] ApiWrapper config_mgr type={type(cfg)}")
        # Keep both attributes for backward compatibility
        self.facade = facade
        self._facade = facade
        self.adapters = adapters or {}
        self.logger = logger or logging.getLogger(f"{__name__}.{self.__class__.__name__}")

        self._pairs_format = "DTO"
        self._quotes_format = "DTO"

        # Provider health tracking (for API coordination only)
        self._provider_health = {"NN": True, "AY": True}

        # Initialize API components (safely)
        self._initialize_api_components()

    def _initialize_api_components(self):
        """Initialize API wrapper and facade components."""
        # Use instance logger or module logger as fallback
        log = getattr(self, "logger", logger)

        try:
            log.debug("Starting API component initialization")

            # FIX: Use self.cfg (not self.config!)
            if hasattr(self, "cfg") and self.cfg:
                log.debug("Building API facade from configuration")

                # Build facade if not already provided
                if not self.facade:
                    try:
                        self.facade = self.build_facade()
                        self._facade = self.facade
                        log.debug("Successfully built API facade")
                    except Exception as e:
                        log.error(f"Failed to build facade: {e}")
                        self.facade = None
                        self._facade = None

                if self.facade:
                    log.info("API facade initialized successfully")
                    # Debug adapter info
                    if hasattr(self.facade, "adapters"):
                        adapters = getattr(self.facade, "adapters", {})
                        log.debug(f"Available adapters: {list(adapters.keys())}")
                else:
                    log.warning("API facade initialization failed")
            else:
                log.warning("No configuration provided for API wrapper")

        except Exception as e:
            log.error(f"Failed to initialize API components: {e}")
            log.debug("Initialization error details", exc_info=True)
            self.facade = None
            self._facade = None

    def build_facade(self) -> ApiFacade:
        """Build a facade using the instance config and any pre-bound adapters."""
        from dexswapx.api.facade import ApiFacade

        get_config = getattr(self.cfg, "get", None)
        if not callable(get_config):
            raise TypeError("cfg must expose a .get(key, default) callable")
        # Pass any adapters already attached to the wrapper; facade can be
        # augmented later
        # keep your current signature
        facade = ApiFacade(adapters={}, get_config=self.cfg.get)

        try:
            timeout_ms = float(self.cfg.get("ay_timeout_ms", 10.0))
            timeout_s = timeout_ms / 100
        except Exception:
            timeout_s = 10.0  # Attach adapters when config looks complete

        try:
            nn_base = self.cfg.get("nn_api_base_url")
            nn_key = self.cfg.get("nn_api_key")
            if nn_base and nn_key and "nownodes" not in facade._adapters:
                from dexswapx.api.adapters.nownodes import NowNodesAdapter

                nn_adapter = NowNodesAdapter.from_http(base_url=nn_base, api_key=nn_key)
                facade._adapters["nownodes"] = nn_adapter
        except Exception as e:
            self.logger.warning("NowNodes adapter attach skipped: %s", e)

        try:
            ay_base = self.cfg.get("ay_api_base_url")
            ay_key = self.cfg.get("ay_api_key")
            if ay_base and ay_key and "alchemy" not in facade._adapters:
                from dexswapx.api.adapters.alchemy import AlchemyAdapter

                ay_ad = AlchemyAdapter.from_http(
                    base_url=ay_base, api_key=ay_key, timeout_s=timeout_s
                )
                self.logger.info(f"Alchemy base set to: {ay_ad.base_url}")
                facade._adapters["alchemy"] = ay_ad
        except Exception as e:
            self.logger.warning("Alchemy adapter attach skipped: %s", e)

        try:
            ex_base = self.cfg.get("et_api_base_url")
            ex_key = self.cfg.get("et_api_key")
            ex_chain = self.cfg.get("gb_chain_number")
            if ex_base and ex_key and ex_chain and "etherscan" not in facade._adapters:
                from dexswapx.api.adapters.etherscan import EtherscanAdapter

                ex_adapter = EtherscanAdapter.from_http(base_url=ex_base, api_key=ex_key)
                facade._adapters["etherscan"] = ex_adapter
        except Exception as e:
            self.logger.warning("Etherscan adapter attach skipped: %s", e)

        # (Your LCW attach remains as-is)
        return facade

    @classmethod
    def from_config(cls, *, cfg, logger=None):
        """
        Build an ApiWrapper instance from a config-like object.
        Uses the same adapter attach flow you had, but attached to a *real instance*.
        """
        # create an instance first; __init__ will call
        # _initialize_api_components (safe)
        wrapper = cls(cfg=cfg, logger=logger)

        # pull settings
        nn_base = (cfg.get("nn_api_base_url", "") or "").strip()
        nn_key = (cfg.get("nn_api_key", "") or "").strip()

        ay_base = (cfg.get("ay_api_base_url", "") or "").strip()
        ay_key = (cfg.get("ay_api_key", "") or "").strip()

        et_base = (cfg.get("et_api_base_url", "https://api.etherscan.io/v2/api") or "").strip()
        et_key = (cfg.get("et_api_key", "") or "").strip()
        et_cid = str(cfg.get("gb_chain_number", "146")).strip()

        timeout = float(cfg.get("api_http_timeout_s", 10))

        dex_base = cfg.get("dex_base", "https://api.dexscreener.com")
        dex_key = cfg.get("dex_key", None)

        lcw_key = (cfg.get("lcw_api_key", "") or "").strip()
        lcw_base = (cfg.get("lcw_api_base_url", "https://api.livecoinwatch.com") or "").strip()

        # 1) Dexscreener
        dex = DexscreenerAdapter.from_http(base_url=dex_base, api_key=dex_key, timeout_s=timeout)

        # 2) Facade (ensure we have one even if __init__ didn’t make it yet)
        if not wrapper.facade:
            wrapper.facade = ApiFacade(adapters={"dexscreener": dex}, get_config=cfg.get)
            wrapper._facade = wrapper.facade
        else:
            # make sure dexscreener is registered either way
            if hasattr(wrapper.facade, "register"):
                wrapper.facade.register("dexscreener", dex)

        # 3) LiveCoinWatch
        if lcw_key:
            if LiveCoinWatchAdapter:
                lcw_ad = LiveCoinWatchAdapter.from_http(
                    base_url=lcw_base, api_key=lcw_key, timeout_s=timeout
                )
                setattr(wrapper.facade, "livecoinwatch", lcw_ad)
                if hasattr(wrapper.facade, "register"):
                    wrapper.facade.register("livecoinwatch", lcw_ad)
                wrapper.adapters["livecoinwatch"] = lcw_ad
            else:
                wrapper.logger.warning("LiveCoinWatch adapter class unavailable (import failed)")
        else:
            wrapper.logger.warning("LCW disabled: missing lcw_api_key")

        # 4) NowNodes
        if nn_base and nn_key:
            if NowNodesAdapter:
                nn_ad = NowNodesAdapter.from_http(
                    base_url=nn_base, api_key=nn_key, timeout_s=timeout
                )
                setattr(wrapper.facade, "nownodes", nn_ad)
                if hasattr(wrapper.facade, "register"):
                    wrapper.facade.register("nownodes", nn_ad)
                wrapper.adapters["nownodes"] = nn_ad
            else:
                wrapper.logger.warning("NowNodes adapter class unavailable (import failed)")
        else:
            wrapper.logger.warning("NowNodes disabled: missing nn_api_base_url or nn_api_key")

        # 5) Alchemy
        if ay_base and ay_key:
            if AlchemyAdapter:
                ay_ad = AlchemyAdapter.from_http(
                    base_url=ay_base, api_key=ay_key, timeout_s=timeout
                )
                setattr(wrapper.facade, "alchemy", ay_ad)
                if hasattr(wrapper.facade, "register"):
                    wrapper.facade.register("alchemy", ay_ad)
                wrapper.adapters["alchemy"] = ay_ad
            else:
                wrapper.logger.warning("Alchemy adapter class unavailable (import failed)")
        else:
            wrapper.logger.warning("Alchemy disabled: missing ay_api_base_url or ay_api_key")

        # 6) Etherscan
        if et_key:
            if EtherscanAdapter:
                try:
                    et_ad = EtherscanAdapter.from_http(
                        base_url=et_base, api_key=et_key, chain_id=int(et_cid), timeout_s=timeout
                    )
                except TypeError:
                    et_ad = EtherscanAdapter.from_http(
                        base_url=et_base, api_key=et_key, timeout_s=timeout
                    )
                setattr(wrapper.facade, "etherscan", et_ad)
                if hasattr(wrapper.facade, "register"):
                    wrapper.facade.register("etherscan", et_ad)
                wrapper.adapters["etherscan"] = et_ad
            else:
                wrapper.logger.warning("Etherscan adapter class unavailable (import failed)")
        else:
            wrapper.logger.warning("Etherscan disabled: missing et_api_key")

        return wrapper

    # ---- knobs the runner sets ---------------------------------------------
    def set_pair_output_format(self, fmt: str) -> None:
        self._pairs_format = (fmt or "DTO").upper()

    def set_quotes_output_format(self, fmt: str) -> None:
        self._quotes_format = (fmt or "DTO").upper()

    def register(self, name: str, adapter) -> None:
        """Attach an adapter by name and make it available under self.<name>."""
        setattr(self, name, adapter)

    # ---- pass-through to facade with output formatting ---------------------
    async def get_pairs(self, **kwargs) -> Union[List[Pair], Dict[str, Any]]:
        pairs: List[Pair] = await _await_if_needed(self.facade.get_pairs(**kwargs))
        if self._pairs_format == "DTO":
            return pairs
        return {"pairs": [getattr(p, "raw", None) or asdict(p) for p in pairs]}

    async def get_token_quote(self, **kwargs):
        """
        Returns LiveQuote DTO or a raw dict if output_format='raw'.
        kwargs may include: symbol, address, chain, code, etc.
        """
        quote: LiveQuote = await self.facade.get_token_quote(**kwargs)

        # Normal DTO out
        out = quote

        # Optional raw format
        ofmt = str(kwargs.get("output_format", "dto")).lower()
        if ofmt in ("raw", "dict", "json"):
            out = {
                "symbol": quote.symbol,
                "address": quote.address,
                "chain": quote.chain,
                "price_usd": quote.price_usd,
                "price_native": quote.price_native,
                "price_change_24h": quote.price_change_24h,
                "price_change_1h": quote.price_change_1h,
                "price_change_7d": quote.price_change_7d,
                "volume_24h": quote.volume_24h,
                "source_provider": quote.source_provider,
                "ts": quote.ts.isoformat() if quote.ts else None,
            }

        return out

    async def get_block(self, **kwargs):
        return await _await_if_needed(self.facade.get_block(**kwargs))

    async def get_transaction(self, **kwargs):
        return await _await_if_needed(self.facade.get_transaction(**kwargs))

    def get_logs(self, *args, **kwargs):
        if not self._facade:
            self._facade = self.build_facade()
        return _resolve_maybe_awaitable(self._facade.get_logs(*args, **kwargs))

    def __getattr__(self, name: str):
        """Handle attribute access with proper fallbacks."""
        # Handle specific attribute mappings
        if name == "config":
            return getattr(self, "cfg", None)

        # Check if facade has the attribute
        if self.facade and hasattr(self.facade, name):
            return getattr(self.facade, name)

        # Check if adapters have the attribute
        if self.adapters and name in self.adapters:
            return self.adapters[name]

        # If we can't find it, raise the error
        raise AttributeError(f"{type(self).__name__} has no attribute {name!r}")

    async def close(self):
        close = getattr(self.facade, "close", None)
        if callable(close):
            res = close()
            if inspect.isawaitable(res):
                await res

    # === LIVECOINWATCH SURFACE ==============================================
    async def get_lcw_snapshot(self, **kw):
        # (optional debug) prove capability module is the one we expect
        try:
            import dexswapx.api.capabilities as _caps_mod

            self.logger.debug(
                "LCW snapshot gate: caps_mod=%s members=%s id=%s",
                getattr(_caps_mod, "__file__", None),
                [m.name for m in _caps_mod.Capability],
                id(_caps_mod.Capability),
            )
        except Exception as e:
            self.logger.debug("LCW snapshot gate: failed to inspect caps: %s", e)

        fac = getattr(self, "facade", None)
        ad = getattr(fac, "livecoinwatch", None) if fac else None

        if not fac or not ad:
            self.logger.debug("LCW snapshot: facade or LCW adapter not available")
            return None

        caps = getattr(ad, "caps", set())
        self.logger.debug(
            "LCW snapshot requested; adapter caps=%s kw=%s",
            sorted([c.name for c in caps]) if caps else [],
            {k: (v if k != "codes" else f"[{len(v)} codes]") for k, v in kw.items()},
        )

        # Prefer native snapshot
        from dexswapx.api.capabilities import Capability

        if Capability.GET_SNAPSHOT in caps:
            try:
                # If the facade exposes a direct method, use it; otherwise call
                # the adapter
                if hasattr(fac, "get_lcw_snapshot"):
                    snap = await fac.get_lcw_snapshot(provider="livecoinwatch", **kw)
                else:
                    # Call the adapter directly when routed through the
                    # facade’s registry
                    ad = getattr(fac, "livecoinwatch", None)
                    if ad is None:
                        self.logger.debug(
                            "LCW snapshot fallback: livecoinwatch adapter not found on facade"
                        )
                        return None
                    res = ad.get_token_snapshot(**kw)
                    snap = await res if inspect.isawaitable(res) else res

                # self.logger.debug("LCW snapshot OK via fallback snapshot: %s", snap)
                return snap
            except Exception as e:
                return None

    # =========================================================================
    # BLOCKCHAIN LOG FETCHING (API COORDINATION ONLY)
    # =========================================================================

    async def fetch_logs_from_provider(
        self, provider: str, addresses: List[str], from_block: int, to_block: int
    ) -> List[Dict[str, Any]]:
        """Fetch logs from specific provider - pure API call."""
        if not self.facade:
            logger.error("API facade not available")
            return []

        try:
            # Convert to API format
            params = {"fromBlock": hex(from_block), "toBlock": hex(to_block), "address": addresses}

            # FIX 5.2: Check for available RPC methods more systematically with
            # debug
            response = None
            print(f"🌐 Attempting to fetch logs from {provider} for blocks {from_block}-{to_block}")

            # Try different RPC methods in order of preference
            rpc_methods = [
                ("eth_getLogs", lambda f: hasattr(f, "eth_getLogs")),
                ("call_rpc", lambda f: hasattr(f, "call_rpc")),
                ("make_request", lambda f: hasattr(f, "make_request")),
                ("rpc_call", lambda f: hasattr(f, "rpc_call")),
            ]

            for method_name, check_func in rpc_methods:
                if check_func(self.facade):
                    try:
                        print(f"🔄 Trying RPC method: {method_name}")
                        if method_name == "eth_getLogs":
                            response = await self.facade.eth_getLogs(params)
                        elif method_name == "call_rpc":
                            response = await self.facade.call_rpc("eth_getLogs", [params])
                        elif method_name == "make_request":
                            response = await self.facade.make_request("eth_getLogs", [params])
                        elif method_name == "rpc_call":
                            response = await self.facade.rpc_call("eth_getLogs", [params])

                        if response:
                            print(f"✅ {method_name} succeeded")
                            break
                        else:
                            print(f"⚠️ {method_name} returned empty response")
                    except Exception as e:
                        print(f"❌ RPC method {method_name} failed: {e}")
                        continue
                else:
                    print(f"⚠️ Method {method_name} not available on facade")

            if response is None:
                logger.warning("No suitable RPC method found on facade")
                print("❌ No suitable RPC method found on facade")
                # Return empty list for testing - in production this would be
                # an error
                return []

            # Parse response
            if isinstance(response, list):
                logs = response
            elif isinstance(response, dict):
                logs = response.get("result", [])
            else:
                logs = []

            print(f"📊 Fetched {len(logs)} logs from {provider}")

            # Update provider health
            self._provider_health[provider] = True
            return logs or []

        except Exception as e:
            logger.error(f"Provider {provider} API call failed: {e}")
            print(f"❌ Provider {provider} API call failed: {e}")
            self._provider_health[provider] = False
            return []

    async def get_chain_tip_from_provider(self, provider: str) -> int:
        """Get latest block number from provider."""
        if not self.facade:
            return 0

        try:
            print(f"🔗 Getting chain tip from {provider}")

            # FIX 5.3: Systematic approach to getting block number with debug
            response = None

            # Try different methods for getting chain tip
            tip_methods = [
                ("eth_blockNumber", lambda f: hasattr(f, "eth_blockNumber")),
                ("call_rpc", lambda f: hasattr(f, "call_rpc")),
                ("make_request", lambda f: hasattr(f, "make_request")),
                ("rpc_call", lambda f: hasattr(f, "rpc_call")),
            ]

            for method_name, check_func in tip_methods:
                if check_func(self.facade):
                    try:
                        print(f"🔄 Trying chain tip method: {method_name}")
                        if method_name == "eth_blockNumber":
                            response = await self.facade.eth_blockNumber()
                        elif method_name == "call_rpc":
                            response = await self.facade.call_rpc("eth_blockNumber", [])
                        elif method_name == "make_request":
                            response = await self.facade.make_request("eth_blockNumber", [])
                        elif method_name == "rpc_call":
                            response = await self.facade.rpc_call("eth_blockNumber", [])

                        if response:
                            print(f"✅ Chain tip method {method_name} succeeded")
                            break
                    except Exception as e:
                        print(f"❌ Chain tip method {method_name} failed: {e}")
                        continue
                else:
                    print(f"⚠️ Chain tip method {method_name} not available")

            if response is None:
                logger.warning("No suitable chain tip method found on facade")
                print("❌ No suitable chain tip method found on facade")
                return 0

            if isinstance(response, str):
                tip = int(response, 16)
            elif isinstance(response, dict):
                result = response.get("result", "0x0")
                tip = int(result, 16)
            else:
                tip = int(response, 16) if response else 0

            print(f"⛓️ Chain tip: {tip}")
            return tip

        except Exception as e:
            logger.error(f"Chain tip fetch failed for {provider}: {e}")
            print(f"❌ Chain tip fetch failed for {provider}: {e}")
            return 0

    # =========================================================================
    # ABI FETCHING (API COORDINATION ONLY)
    # =========================================================================
    async def fetch_contract_abi(self, address: str) -> Optional[dict]:
        """
        UPDATED: Fetch ABI using centralized error handling with better response parsing.
        """
        if not address:
            return None

        try:
            base_url = self.config.get_string("et_api_base_url", "https://api.etherscan.io/v2/api")
            api_key = self.config.get_string("et_api_key", "")
            chain_id = self.config.get_string("gb_chain_number", "146")

            if not api_key:
                self.logger.warning("Etherscan API key not configured")
                return None

            url = f"{base_url}/"
            params = {
                "chainid": chain_id,
                "module": "contract",
                "action": "getabi",
                "address": address,
                "apikey": api_key,
            }

            # Use the API wrapper if available
            if self.api_wrapper and hasattr(self.api_wrapper, "http_get_json"):
                try:
                    response = await _with_timeout(
                        self.api_wrapper.http_get_json(url, params=params), self.response_timeout
                    )
                except Exception as e:
                    self.logger.error(f"API wrapper request failed: {e}")
                    return None
            else:
                # Fallback to direct HTTP request
                import aiohttp

                try:
                    async with aiohttp.ClientSession() as session:
                        async with session.get(
                            url, params=params, timeout=self.response_timeout
                        ) as resp:
                            if resp.status != 200:
                                self.logger.warning(
                                    f"Etherscan non-200 for {address}: {resp.status}"
                                )
                                return None
                            response = await resp.json()
                except Exception as e:
                    self.logger.error(f"HTTP request failed: {e}")
                    return None

            # Enhanced response parsing
            if not isinstance(response, dict):
                self.logger.warning(f"Etherscan invalid response format for {address}")
                return None

            # Check for API errors first
            if "error" in response:
                error_info = response["error"]
                error_msg = (
                    error_info.get("message", str(error_info))
                    if isinstance(error_info, dict)
                    else str(error_info)
                )
                self.logger.warning(f"Etherscan API error for {address}: {error_msg}")
                return None

            # Check status field
            status = response.get("status")
            if status == "0":
                # Status 0 means error in Etherscan API
                message = response.get("message", "Unknown error")
                result = response.get("result", "")

                # Common Etherscan error messages that aren't actually errors
                # for our purposes
                if message.lower() in ["ok"] and result.lower() in [
                    "contract source code not verified"
                ]:
                    self.logger.debug(f"Contract {address} not verified on Etherscan")
                    return None
                elif message.lower() == "notok":
                    self.logger.warning(f"Etherscan error for {address}: {result}")
                    return None
                else:
                    self.logger.warning(f"Etherscan status 0 for {address}: {message} - {result}")
                    return None
            elif status == "1":
                # Status 1 means success
                abi_result = response.get("result")
                if abi_result and abi_result != "Contract source code not verified":
                    try:
                        # Validate that result is valid JSON
                        import json

                        if isinstance(abi_result, str):
                            json.loads(abi_result)  # Validate JSON

                        return {"abi_json": abi_result, "source": "etherscan", "is_verified": True}
                    except json.JSONDecodeError:
                        self.logger.warning(f"Invalid ABI JSON for {address}")
                        return None
                else:
                    self.logger.debug(f"No ABI available for {address}")
                    return None
            else:
                self.logger.warning(f"Unknown Etherscan status '{status}' for {address}")
                return None

        except Exception as e:
            self.logger.error(f"Etherscan ABI fetch failed for {address}: {e}")
            return None

    async def _fetch_abi_direct_http(self, address: str) -> Tuple[Optional[str], bool, str, str]:
        """Direct HTTP call to Etherscan API as fallback."""
        if not self.config:
            print("❌ No config available for direct HTTP")
            return None, False, "no_config", "1.0"

        try:
            # Get Etherscan config
            et_base_url = self.config.get("et_base_url", "https://api.etherscan.io/v2/api")
            gb_chain_number = self.config.get("gb_chain_number", "146")
            et_api_key = self.config.get("et_api_key", "")

            print(
                f"🔧 Etherscan config: base_url={et_base_url}, chain_id={gb_chain_number}, api_key={'***' if et_api_key else 'MISSING'}"
            )

            if not et_api_key:
                print("❌ No Etherscan API key configured")
                return None, False, "no_api_key", "1.0"

            # FIX 5.5: Use aiohttp for direct HTTP call with comprehensive
            # debug
            try:
                import aiohttp

                url = f"{et_base_url}/"
                params = {
                    "chainid": gb_chain_number,
                    "module": "contract",
                    "action": "getabi",
                    "address": address,
                    "apikey": et_api_key,
                }

                print(f"🌐 Making HTTP request to: {url}")
                # Hide API key in debug
                print(f"📋 Parameters: {dict(params, apikey='***')}")

                timeout = aiohttp.ClientTimeout(total=30)
                async with aiohttp.ClientSession(timeout=timeout) as session:
                    async with session.get(url, params=params) as response:
                        print(f"📡 HTTP response status: {response.status}")

                        if response.status == 200:
                            data = await response.json()
                            print(f"📊 Response data keys: {list(data.keys()) if data else 'None'}")

                            if data.get("status") == "1" and data.get("result"):
                                abi_json = data["result"]
                                is_verified = True
                                print(f"✅ ABI fetched successfully, length: {len(abi_json)} chars")
                                return abi_json, is_verified, "etherscan_direct", "2.0"
                            else:
                                error_msg = data.get("message", "Unknown error")
                                print(f"⚠️ Etherscan API returned error: {error_msg}")
                                logger.debug(f"Etherscan API returned error: {error_msg}")
                                return None, False, "etherscan_error", "1.0"
                        else:
                            print(f"❌ Etherscan API HTTP error: {response.status}")
                            logger.debug(f"Etherscan API HTTP error: {response.status}")
                            return None, False, "http_error", "1.0"

            except ImportError:
                print("❌ aiohttp not available for direct HTTP calls")
                logger.debug("aiohttp not available for direct HTTP calls")
                return None, False, "aiohttp_unavailable", "1.0"

        except Exception as e:
            print(f"❌ Direct HTTP ABI fetch failed: {e}")
            logger.error(f"Direct HTTP ABI fetch failed: {e}")
            return None, False, "http_fetch_error", "1.0"

    # =========================================================================
    # DATA FORMAT CONVERSION (MINIMAL PROCESSING)
    # =========================================================================

    def convert_log_to_tuple(self, log_entry: Dict[str, Any], session_id: bytes) -> Tuple:
        """Convert API log response to database tuple - minimal processing."""
        # FIX 5.6: Validate log_entry input with debug
        if not log_entry or not isinstance(log_entry, dict):
            print(f"⚠️ Invalid log entry for conversion: {log_entry}")
            logger.warning(f"Invalid log entry for conversion: {log_entry}")
            return None

    # --- Minimal HTTP helpers for compatibility -----------------------------
    def http_get_json(
        self,
        url: str,
        params: dict | None = None,
        headers: dict | None = None,
        timeout: float | None = None,
    ) -> dict:
        """
        Sync JSON GET used by legacy callers (e.g., Etherscan ABI fetch).
        Accepts a full URL or a relative path. `params` will be appended as query string.
        """
        from dexswapx.api.http import SimpleHttp

        to = float(
            timeout if timeout is not None else float(self.cfg.get("api_http_timeout_s", 10))
        )
        http = SimpleHttp(base_url="", default_headers=headers or {}, timeout_s=to)
        # `SimpleHttp` supports absolute URLs in the path argument.
        return http.get_json(url, params=params or {})

    async def ahttp_get_json(
        self,
        url: str,
        params: dict | None = None,
        headers: dict | None = None,
        timeout: float | None = None,
    ) -> dict:
        """
        Async JSON GET variant (not strictly necessary for your current call path,
        but handy if any async code wants it).
        """
        from dexswapx.api.http import SimpleHttp

        to = float(
            timeout if timeout is not None else float(self.cfg.get("api_http_timeout_s", 10))
        )
        http = SimpleHttp(base_url="", default_headers=headers or {}, timeout_s=to)
        return await http.aget_json(url, params=params or {})

    async def trace_call(self, **kw):
        """
        Thin proxy: ApiWrapper.trace_call(from_=, to=, data=, value='0x0', block_tag='latest', provider='alchemy')
        """
        call_obj = {
            "from": kw.get("from_") or kw.get("from"),
            "to": kw.get("to"),
            "data": kw.get("data"),
            "value": kw.get("value", "0x0"),
        }
        trace_types = kw.get("trace_types") or ["trace"]
        block_tag = kw.get("block_tag", "latest")
        provider = kw.get("provider", "alchemy")
        return await self.facade.trace_call(
            call_obj, trace_types=trace_types, block_tag=block_tag, provider=provider
        )

    async def eth_call_rpc(self, method: str, params: list, **kw):
        provider = kw.get("provider")
        return await self.facade.eth_call_rpc(method, params, provider=provider)

    async def get_abi(self, address: str, **kw):
        """
        Thin proxy to facade.get_abi(address, provider=?). Defaults to route_get_abi.
        """
        provider = kw.get("provider")
        return await self.facade.get_abi(address, provider=provider)


__all__ = ["APIRouterWrapper", "ApiWrapper"]
