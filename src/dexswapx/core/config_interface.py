# Add this to a new file: src/dexswapx/core/interfaces/config_interface.py

from abc import ABC, abstractmethod
from typing import Any, Optional, Dict, Union

class ConfigurationInterface(ABC):
    """Standard configuration interface for type safety across all components."""
    
    @abstractmethod
    def get(self, key: str, default: Any = None) -> Any:
        """Get configuration value by key."""
        pass
    
    @abstractmethod
    def get_string(self, key: str, default: str = "") -> str:
        """Get string configuration value."""
        pass
    
    @abstractmethod
    def get_int(self, key: str, default: int = 0) -> int:
        """Get integer configuration value."""
        pass
    
    @abstractmethod
    def get_bool(self, key: str, default: bool = False) -> bool:
        """Get boolean configuration value."""
        pass
    
    @abstractmethod
    def get_float(self, key: str, default: float = 0.0) -> float:
        """Get float configuration value."""
        pass

# Add these methods to GetLogAbiService class in getlog_abi_service.py

def _create_config_adapter(self, config: Any) -> ConfigurationInterface:
    """
    Create a standardized configuration adapter for type safety.
    
    Args:
        config: Configuration object (can be various types)
        
    Returns:
        ConfigurationInterface adapter
    """
    if hasattr(config, 'get_string') and hasattr(config, 'get_int'):
        # Already implements our interface
        return ConfigAdapter(config)
    elif hasattr(config, 'get') and callable(config.get):
        # Has basic get method
        return BasicConfigAdapter(config)
    else:
        # Fallback for dict-like objects
        return DictConfigAdapter(config)

class ConfigAdapter(ConfigurationInterface):
    """Adapter for full-featured config managers."""
    
    def __init__(self, config):
        self._config = config
    
    def get(self, key: str, default: Any = None) -> Any:
        return self._config.get(key, default)
    
    def get_string(self, key: str, default: str = "") -> str:
        if hasattr(self._config, 'get_string'):
            return self._config.get_string(key, default)
        value = self._config.get(key, default)
        return str(value) if value is not None else default
    
    def get_int(self, key: str, default: int = 0) -> int:
        if hasattr(self._config, 'get_int'):
            return self._config.get_int(key, default)
        value = self._config.get(key, default)
        try:
            return int(value) if value is not None else default
        except (ValueError, TypeError):
            return default
    
    def get_bool(self, key: str, default: bool = False) -> bool:
        if hasattr(self._config, 'get_bool'):
            return self._config.get_bool(key, default)
        value = self._config.get(key, default)
        if isinstance(value, bool):
            return value
        if isinstance(value, str):
            return value.lower() in ('true', '1', 'yes', 'on')
        return bool(value) if value is not None else default
    
    def get_float(self, key: str, default: float = 0.0) -> float:
        if hasattr(self._config, 'get_float'):
            return self._config.get_float(key, default)
        value = self._config.get(key, default)
        try:
            return float(value) if value is not None else default
        except (ValueError, TypeError):
            return default

class BasicConfigAdapter(ConfigurationInterface):
    """Adapter for config objects with basic get method."""
    
    def __init__(self, config):
        self._config = config
    
    def get(self, key: str, default: Any = None) -> Any:
        return self._config.get(key, default)
    
    def get_string(self, key: str, default: str = "") -> str:
        value = self._config.get(key, default)
        return str(value) if value is not None else default
    
    def get_int(self, key: str, default: int = 0) -> int:
        value = self._config.get(key, default)
        try:
            return int(value) if value is not None else default
        except (ValueError, TypeError):
            return default
    
    def get_bool(self, key: str, default: bool = False) -> bool:
        value = self._config.get(key, default)
        if isinstance(value, bool):
            return value
        if isinstance(value, str):
            return value.lower() in ('true', '1', 'yes', 'on')
        return bool(value) if value is not None else default
    
    def get_float(self, key: str, default: float = 0.0) -> float:
        value = self._config.get(key, default)
        try:
            return float(value) if value is not None else default
        except (ValueError, TypeError):
            return default

class DictConfigAdapter(ConfigurationInterface):
    """Adapter for dict-like configuration objects."""
    
    def __init__(self, config):
        if hasattr(config, 'items'):
            self._config = dict(config)
        else:
            self._config = {}
    
    def get(self, key: str, default: Any = None) -> Any:
        return self._config.get(key, default)
    
    def get_string(self, key: str, default: str = "") -> str:
        value = self._config.get(key, default)
        return str(value) if value is not None else default
    
    def get_int(self, key: str, default: int = 0) -> int:
        value = self._config.get(key, default)
        try:
            return int(value) if value is not None else default
        except (ValueError, TypeError):
            return default
    
    def get_bool(self, key: str, default: bool = False) -> bool:
        value = self._config.get(key, default)
        if isinstance(value, bool):
            return value
        if isinstance(value, str):
            return value.lower() in ('true', '1', 'yes', 'on')
        return bool(value) if value is not None else default
    
    def get_float(self, key: str, default: float = 0.0) -> float:
        value = self._config.get(key, default)
        try:
            return float(value) if value is not None else default
        except (ValueError, TypeError):
            return default

# Updated GetLogAbiService constructor

def __init__(self, config=None):
    """Initialize with enhanced configuration and type safety."""
    # Create type-safe configuration adapter
    raw_config = config if config is not None else get_config_manager()
    self.config = self._create_config_adapter(raw_config)
    
    # print(f"[DEBUG] GetLogAbiService config adapter type={type(self.config)}")
    
    self.api_wrapper = None
    self.facade = None
    
    self.logger = logging.getLogger("dexswapx.services.getlog_abi_service")
    self.logger.setLevel(logging.INFO)
    
    # Configuration reads now use type-safe methods
    self.response_timeout = self.config.get_int("ga_response_timeout_sec", 45)
    self.retry_attempts = self.config.get_int("ga_max_retries", 3)
    self.circuit_breaker_threshold = self.config.get_int("ga_provider_failure_threshold", 5)
    self.insert_chunk_size = self.config.get_int("ga_insert_chunk_size", 8000)
    
    # Initialize API components safely with validation
    self._initialize_api_components_safe()
    
    # Initialize provider health tracking
    self._provider_errors = {'NN': 0, 'AY': 0}
    self._last_health_check = {'NN': 0.0, 'AY': 0.0}
    
    self._provider_health = {
        'NN': {'ok': True, 'errors': 0, 'last_error': None, 'last_change': datetime.utcnow()},
        'AY': {'ok': True, 'errors': 0, 'last_error': None, 'last_change': datetime.utcnow()},
    }
    
    self._api_stats = {
        'requests': 0,
        'errors': 0,
        'last_reset': datetime.utcnow(),
        'per_provider': {
            'NN': {'requests': 0, 'errors': 0, 'last_request_at': None},
            'AY': {'requests': 0, 'errors': 0, 'last_request_at': None},
        },
        'NN': {'calls': 0, 'successes': 0, 'failures': 0, 'avg_response_time': 0.0},
        'AY': {'calls': 0, 'successes': 0, 'failures': 0, 'avg_response_time': 0.0},
    }