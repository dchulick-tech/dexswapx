#!/usr/bin/env python3
"""
================================================================================
CLI HELPERS - DexSwapX Command Line Interface Utilities
================================================================================
Helper functions and classes for CLI argument processing, configuration management,
and debug operations.

Author: DexSwapX Team
Version: 2.1.0
License: MIT
================================================================================
"""

import argparse
import json
import logging
import os
from typing import Any, Dict, List, Optional, Union

from dexswapx.core.integration import get_config_manager, ConfigWrapper, create_config_with_overrides


class ConfigHelpers:
    """
    Configuration helper class for CLI operations and configuration management.
    Provides utilities for merging CLI arguments with configuration files.
    """
    
    def __init__(self, config_manager=None, logger=None):
        """
        Initialize ConfigHelpers.
        
        Args:
            config_manager: Optional configuration manager instance
            logger: Optional logger instance
        """
        self.config = config_manager or get_config_manager()
        self.logger = logger or logging.getLogger(__name__)
    
    def merge_cli_with_config(self, args: argparse.Namespace, 
                            env_prefix: str = "DEXSWAPX_") -> ConfigWrapper:
        """
        Merge CLI arguments with configuration manager.
        
        Args:
            args: Parsed CLI arguments
            env_prefix: Environment variable prefix
            
        Returns:
            ConfigWrapper instance with merged configuration
        """
        return create_config_with_overrides(args, env_prefix)
    
    def validate_required_config(self, required_keys: List[str], 
                                config_wrapper: ConfigWrapper = None) -> List[str]:
        """
        Validate that required configuration keys are present.
        
        Args:
            required_keys: List of required configuration keys
            config_wrapper: Optional config wrapper to use
            
        Returns:
            List of missing keys
        """
        config = config_wrapper or ConfigWrapper(self.config)
        missing_keys = []
        
        for key in required_keys:
            value = config.get(key)
            if value is None or (isinstance(value, str) and value.strip() == ""):
                missing_keys.append(key)
        
        return missing_keys
    
    def get_config_with_defaults(self, defaults: Dict[str, Any], 
                               args: argparse.Namespace = None) -> Dict[str, Any]:
        """
        Get configuration values with fallback defaults.
        
        Args:
            defaults: Dictionary of default values
            args: Optional CLI arguments to override with
            
        Returns:
            Dictionary of configuration values
        """
        config_wrapper = ConfigWrapper(self.config)
        if args:
            config_wrapper = self.merge_cli_with_config(args)
        
        result = {}
        for key, default_value in defaults.items():
            result[key] = config_wrapper.get(key, default_value)
        
        return result
    
    def create_runner_config(self, args: argparse.Namespace, 
                           runner_defaults: Dict[str, Any] = None) -> Dict[str, Any]:
        """
        Create configuration dictionary for runner initialization.
        
        Args:
            args: CLI arguments
            runner_defaults: Runner-specific default values
            
        Returns:
            Configuration dictionary for runner
        """
        defaults = runner_defaults or {}
        
        # Common defaults for all runners
        common_defaults = {
            'dry_run': False,
            'batch_size': 10,
            'max_retries': 3,
            'enable_logging': True,
            'log_level': 'INFO'
        }
        
        # Merge defaults
        all_defaults = {**common_defaults, **defaults}
        
        return self.get_config_with_defaults(all_defaults, args)
    
    def print_config_summary(self, config: Union[Dict[str, Any], ConfigWrapper], 
                           title: str = "Configuration Summary") -> None:
        """
        Print a formatted configuration summary.
        
        Args:
            config: Configuration dictionary or wrapper
            title: Title for the summary
        """
        # print(f"\n{'=' * 50}")
        # print(f"{title}")
        # print(f"{'=' * 50}")
        
        if isinstance(config, ConfigWrapper):
            # For ConfigWrapper, we'll print some common keys
            common_keys = [
                'gb_chain_id',
                'gb_chain_dexid',
                'gb_batch_size',
                'pr_lcw_enrich_enabled',
                'lcw_max_retries',
                'lcw_sync_delay_ms',
            ]
            for key in common_keys:
                value = config.get(key, 'Not Set')
                print(f"  {key}: {value}")
        elif isinstance(config, dict):
            for key, value in config.items():
                # Truncate long values
                if isinstance(value, str) and len(value) > 50:
                    display_value = value[:47] + "..."
                else:
                    display_value = value
                print(f"  {key}: {display_value}")
        
        # print(f"{'=' * 50}\n")
        
    @staticmethod
    def get_boolean_arg(args: argparse.Namespace, enable_arg: str, 
                       disable_arg: str, default: bool = False) -> bool:
        """
        Get boolean value from enable/disable CLI arguments.
        
        Args:
            args: CLI arguments
            enable_arg: Name of enable argument
            disable_arg: Name of disable argument
            default: Default value if neither is set
            
        Returns:
            Boolean value
        """
        if getattr(args, enable_arg, False):
            return True
        elif getattr(args, disable_arg, False):
            return False
        else:
            return default


    def _cfg_str(self, key: str, default: str = "", cli: str = None) -> str:
        """Get string configuration value with CLI override."""
        if hasattr(self, 'args') and cli:
            cli_value = getattr(self.args, cli, None)
            if cli_value is not None:
                return str(cli_value)
        return self.config.get_string(key, default)
    
    def _cfg_bool(self, key: str, default: bool = False, 
                  cli_enable: str = None, cli_disable: str = None) -> bool:
        """Get boolean configuration value with CLI override."""
        if hasattr(self, 'args'):
            if cli_enable and getattr(self.args, cli_enable, False):
                return True
            if cli_disable and getattr(self.args, cli_disable, False):
                return False
        return self.config.get_bool(key, default)
    
    def _arg(self, name: str, default=None):
        """Get CLI argument value."""
        if hasattr(self, 'args'):
            return getattr(self.args, name, default)
        return default


def create_config_helpers(config_manager=None, logger=None) -> ConfigHelpers:
    """
    Factory function to create ConfigHelpers instance.
    
    Args:
        config_manager: Optional configuration manager
        logger: Optional logger
        
    Returns:
        ConfigHelpers instance
    """
    return ConfigHelpers(config_manager, logger)


# Export main functions and classes
__all__ = [
    'ConfigHelpers',
    'create_config_helpers',
]
