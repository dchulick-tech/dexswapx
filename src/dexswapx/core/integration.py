# dexswapx/core/integration.py
from __future__ import annotations

"""
Core integration module for DexSwapx.

- Centralizes access to config, database, logging, API manager, and metrics.
- Re-exports common numeric/compare helpers and config/arg helpers.
- Provides `bind_runner_helpers(obj)` to bind formatter helpers onto a runner
  instance (back-compat for code that calls `self._arg(...)` etc).

Author: acg
"""

from functools import partial
from typing import Any, Callable, Protocol

# Core service factories / managers
from dexswapx.database.config import get_config_manager
from dexswapx.database.factory import get_database_manager
from dexswapx.core.logging_manager import get_logging_manager
from dexswapx.api.api import APIManager
# from dexswapx.monitoring.performance_metrics import PerformanceMetricsManager  # Temporarily disabled

# Helper utilities (formatters + lightweight config accessors)
from dexswapx.utils.formatters import (
    to_int,
    to_float,
    to_decimal,
    safe_gt,
    format_commas,  # new
    format_duration,  # module’s version
    _arg as arg,  # alias private `_arg` to public `arg`
    _cfg_str,
    _cfg_int,
    _cfg_bool,
)

# --- Public API surface -------------------------------------------------------

__all__ = [
    # core factories / managers
    "get_config_manager",
    "get_database_manager",
    "get_logging_manager",
    "APIManager",
    "PerformanceMetricsManager",
    # helpers
    "to_int",
    "to_float",
    "to_decimal",
    "safe_gt",
    "arg",
    "_cfg_str",
    "_cfg_int",
    "_cfg_bool",
    # binder
    "bind_runner_helpers",
    "format_commas",          # new
    "format_duration",        # module’s version
    "ConfigWrapper",
    "create_config_with_overrides",
    # back-compat facades
    #"get_token_service",
    # "mgr", "gc", "pr", "instrument",
]

class _HasAttrsProtocol(Protocol):
    """Minimal protocol for objects we can bind helpers onto."""
    # Optional, but present on most runners
    args: Any  # noqa: ANN401
    # After binding, these will exist:
    _arg: Callable[..., Any]       # noqa: ANN401
    _cfg_str: Callable[..., str]
    _cfg_int: Callable[..., int]
    _cfg_bool: Callable[..., bool]


# --- Binder utility -----------------------------------------------------------

def bind_runner_helpers(target: _HasAttrsProtocol) -> _HasAttrsProtocol:
    """
    Bind formatter/config helper functions as instance-callables on `target`.

    This is primarily for back-compat where code calls:
        self._arg("continuous", None)
        self._cfg_str("some_key", "default")
        self._cfg_int("some_int_key", 123)
        self._cfg_bool("some_bool_key", False)

    After calling this function once (e.g., in your runner's __init__),
    those calls will work even though the underlying helpers live in
    `dexswapx.utils.formatters`.

    Parameters
    ----------
    target : object
        The object (usually a runner instance) to attach helpers to.

    Returns
    -------
    target : same object
        The same instance, for fluent/chainable usage.

    Notes
    -----
    - We use `functools.partial` to bind `self` as the first arg expected
      by the formatter helpers (their signature is `(self, key, default)`).
    - Safe to call multiple times; later calls simply rebind the attributes.
    - Intentionally does *not* raise if `target` lacks `args`; most flows
      won’t need it for binding.

    Author
    ------
    acg
    """
    # Attach as instance-callables (bound with the `target` as first param)
    setattr(target, "_arg", partial(arg, target))
    setattr(target, "_cfg_str", partial(_cfg_str, target))
    setattr(target, "_cfg_int", partial(_cfg_int, target))
    setattr(target, "_cfg_bool", partial(_cfg_bool, target))
    return target

# Add to dexswapx/core/integration.py

class ConfigWrapper:
    """
    Configuration wrapper supporting runtime overrides.

    Implements standard configuration precedence:
    CLI args > Environment vars > SystemConfig (database) > Defaults

    Usage:
        config = ConfigWrapper(base_config_manager, cli_overrides={
            'pr_max_workers': 5,
            'pr_batch_size': 1000
        })

        workers = config.get_int('pr_max_workers', required=True)
    """
    
    def __init__(self, config_manager, cli_overrides=None, env_overrides=None):
        """
        Initialize configuration wrapper.
        
        Args:
            config_manager: Base ConfigManager instance
            cli_overrides: Dict of CLI argument overrides
            env_overrides: Dict of environment variable overrides (optional)
        """
        self.config_manager = config_manager
        self.cli_overrides = cli_overrides or {}
        self.env_overrides = env_overrides or {}
    
    def get(self, key: str, default=None):
        """Get config value with override precedence."""
        # 1. CLI arguments (highest priority)
        if key in self.cli_overrides:
            return self.cli_overrides[key]
        
        # 2. Environment variables
        if key in self.env_overrides:
            return self.env_overrides[key]
        
        # 3. SystemConfig/environment (lowest priority)
        return self.config_manager.get(key, default)
    
    def get_string(self, key: str, default=None, required=False):
        """Get string config value with override precedence."""
        value = self.get(key, default)
        
        if required and (value is None or value == ""):
            raise ValueError(f"Required configuration key '{key}' is missing or empty")
        
        return str(value) if value is not None else default
    
    def get_int(self, key: str, default=None, required=False):
        """Get integer config value with override precedence."""
        value = self.get(key, default)
        
        if required and value is None:
            raise ValueError(f"Required configuration key '{key}' is missing")
        
        if value is not None:
            try:
                return int(value)
            except (ValueError, TypeError) as e:
                if required:
                    raise ValueError(f"Configuration key '{key}' must be an integer, got: {value}")
                return default
        
        return default
    
    def get_bool(self, key: str, default=False, required=False):
        """Get boolean config value with override precedence."""
        value = self.get(key, default)
        
        if required and value is None:
            raise ValueError(f"Required configuration key '{key}' is missing")
        
        if value is not None:
            if isinstance(value, bool):
                return value
            if isinstance(value, str):
                return value.lower() in ('true', '1', 'yes', 'on')
            return bool(value)
        
        return default
    
    def get_float(self, key: str, default=None, required=False):
        """Get float config value with override precedence."""
        value = self.get(key, default)
        
        if required and value is None:
            raise ValueError(f"Required configuration key '{key}' is missing")
        
        if value is not None:
            try:
                return float(value)
            except (ValueError, TypeError) as e:
                if required:
                    raise ValueError(f"Configuration key '{key}' must be a float, got: {value}")
                return default
        
        return default


def create_config_with_overrides(cli_args=None, env_prefix=None):
    """
    Factory function to create ConfigWrapper with automatic override detection.
    
    Args:
        cli_args: argparse.Namespace or dict of CLI arguments
        env_prefix: Environment variable prefix (e.g., 'DEXSWAPX_')
        
    Returns:
        ConfigWrapper instance
    """
    import os
    
    base_config = get_config_manager()
    
    # Extract CLI overrides
    cli_overrides = {}
    if cli_args:
        if hasattr(cli_args, '__dict__'):
            # argparse.Namespace
            cli_overrides = {k: v for k, v in vars(cli_args).items() 
                           if v is not None and not k.startswith('_')}
        elif isinstance(cli_args, dict):
            cli_overrides = {k: v for k, v in cli_args.items() if v is not None}
    
    # Extract environment overrides
    env_overrides = {}
    if env_prefix:
        prefix_len = len(env_prefix)
        for key, value in os.environ.items():
            if key.startswith(env_prefix):
                config_key = key[prefix_len:].lower()
                env_overrides[config_key] = value
    
    return ConfigWrapper(base_config, cli_overrides, env_overrides)


# Export in __all__
# ---- Back-compat aliases (for legacy imports via core.__init__) ------------
# mgr/gc map to the canonical accessors
mgr = get_database_manager
gc = get_config_manager

# instrument: try to re-export the decorator from logging_manager
try:
    from dexswapx.core.logging_manager import instrument  # decorator
except Exception:
    def instrument(fn):    # no-op fallback
        return fn

# pr: optional façade for pool service (lazy accessor)
try:
    from dexswapx.database.pool_service import PoolService
    def pr():
        return PoolService(get_database_manager())
except Exception:
    pr = None
