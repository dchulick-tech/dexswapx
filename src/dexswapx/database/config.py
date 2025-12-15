#!/usr/bin/env python3
"""
================================================================================
DexSwapX Unified Configuration
================================================================================
Loads application settings from SystemConfig (database) and environment (.env).
Exposes both:

1) DatabaseConfig: strictly DB connection parameters, validated.
2) ConfigManager: higher-level merged configuration (env + SystemConfig).

Author: acg
Version: 2.0.0
License: MIT
================================================================================
"""
from __future__ import annotations

import os
import json
import logging
from typing import Optional, Any, Dict
from dataclasses import dataclass
from urllib.parse import urlparse

try:
    import pymysql
    import pymysql.cursors
except ImportError:
    pymysql = None

from dotenv import load_dotenv, find_dotenv
from dexswapx.database.exceptions import ConfigurationError

# Load environment variables from .env file
load_dotenv(find_dotenv(), override=True)

logger = logging.getLogger(__name__)

# -----------------------------------------------------------------------------
# Low-level DB Config (host, port, creds, pool params)
# -----------------------------------------------------------------------------
@dataclass
class DatabaseConfig:
    """Database configuration container with validation."""
    host: str
    port: int
    user: str
    password: str
    database: str
    pool_size: int = 10
    min_connections: int = 1
    max_connections: int = 20
    connection_timeout: float = 30.0
    query_timeout: float = 30.0
    retry_attempts: int = 3
    autocommit: bool = True
    charset: str = 'utf8mb4'

    def __post_init__(self):
        self.validate()

    @classmethod
    def from_environment(cls) -> "DatabaseConfig":
        """Create configuration from environment variables."""
        return cls(
            host=os.getenv("DB_HOST", "localhost"),
            port=int(os.getenv("DB_PORT", "3306")),
            user=os.getenv("DB_USER", "root"),
            password=os.getenv("DB_PASSWORD", ""),
            database=os.getenv("DB_NAME", "dexswapx"),
            pool_size=int(os.getenv("POOL_SIZE", "10")),
            min_connections=int(os.getenv("MIN_CONNECTIONS", "1")),
            max_connections=int(os.getenv("MAX_CONNECTIONS", "20")),
            connection_timeout=float(os.getenv("CONNECTION_TIMEOUT", "30.0")),
            query_timeout=float(os.getenv("QUERY_TIMEOUT", "30.0")),
            retry_attempts=int(os.getenv("RETRY_ATTEMPTS", "3")),
            autocommit=os.getenv("AUTOCOMMIT", "true").lower() in ("true", "1", "yes"),
            charset=os.getenv("DB_CHARSET", "utf8mb4"),
        )

    @classmethod
    def from_connection_string(cls, connection_string: str) -> "DatabaseConfig":
        parsed = urlparse(connection_string)
        if parsed.scheme != "mysql":
            raise ConfigurationError(f"Unsupported scheme: {parsed.scheme}")
        return cls(
            host=parsed.hostname or "localhost",
            port=parsed.port or 3306,
            user=parsed.username or "root",
            password=parsed.password or "",
            database=parsed.path.lstrip("/") if parsed.path else "dexswapx",
        )

    @classmethod
    def from_dict(cls, config_dict: Dict[str, Any]) -> "DatabaseConfig":
        return cls(**config_dict)

    def validate(self) -> None:
        if not self.host:
            raise ConfigurationError("Database host is required")
        if self.port <= 0 or self.port > 65535:
            raise ConfigurationError(f"Invalid database port: {self.port}")
        if not self.user:
            raise ConfigurationError("Database user is required")
        if not self.database:
            raise ConfigurationError("Database name is required")
        if self.min_connections < 1:
            raise ConfigurationError("min_connections must be >= 1")
        if self.max_connections < self.min_connections:
            raise ConfigurationError("max_connections must be >= min_connections")
        if self.pool_size < 1:
            raise ConfigurationError("pool_size must be >= 1")
        if self.connection_timeout <= 0:
            raise ConfigurationError("connection_timeout must be > 0")
        if self.query_timeout <= 0:
            raise ConfigurationError("query_timeout must be > 0")
        if self.retry_attempts < 0:
            raise ConfigurationError("retry_attempts must be >= 0")

    def to_dict(self) -> Dict[str, Any]:
        return {
            "host": self.host,
            "port": self.port,
            "user": self.user,
            "password": self.password,
            "database": self.database,
            "pool_size": self.pool_size,
            "min_connections": self.min_connections,
            "max_connections": self.max_connections,
            "connection_timeout": self.connection_timeout,
            "query_timeout": self.query_timeout,
            "retry_attempts": self.retry_attempts,
            "autocommit": self.autocommit,
            "charset": self.charset,
        }


# -----------------------------------------------------------------------------
# Higher-level Config Manager (env + SystemConfig) - FIXED CIRCULAR IMPORT
# -----------------------------------------------------------------------------
class ConfigManager:
    """Configuration manager that reads from SystemConfig table and environment."""
    
    REQUIRED_KEYS = [
        "ENVIRONMENT",
        "DEBUG",
        "API_TIMEOUT_SECONDS",
        "API_RATE_LIMIT_PER_MINUTE",
        "WORKERS",
        "BATCH_SIZE",
        "SYNC_DELAY_MS",
        "LOG_TO_DB",
        "ALERT_MAX_ERROR_RATE",
        "ALERT_MAX_DURATION_MS",
    ]

    _override_active_runner: Optional[str] = None

    def __init__(self):
        # Initialize database config from environment first
        self.db_config = DatabaseConfig.from_environment()
        self.env = os.environ
        
        # Initialize system config by direct database connection
        # This avoids circular imports with factory.py
        self.system_config = {}
        self._connection = None
        self._load_system_config_direct()
        
        self._active_runner_cached: Optional[str] = None

    def _get_direct_connection(self):
        """Get direct database connection without using factory (avoids circular import)."""
        if pymysql is None:
            logger.warning("PyMySQL not available, using environment config only")
            return None
            
        if self._connection is None or not self._connection.open:
            try:
                self._connection = pymysql.connect(
                    host=self.db_config.host,
                    port=self.db_config.port,
                    user=self.db_config.user,
                    password=self.db_config.password,
                    database=self.db_config.database,
                    charset=self.db_config.charset,
                    cursorclass=pymysql.cursors.DictCursor,
                    autocommit=True
                )
                logger.debug("Direct database connection established for configuration")
            except Exception as e:
                logger.warning(f"Could not connect to database for configuration: {e}")
                self._connection = None
        
        return self._connection

    def _load_system_config_direct(self):
        """Load SystemConfig directly from database without using factory."""
        conn = self._get_direct_connection()
        if not conn:
            logger.warning("No database connection, using environment variables only")
            return

        try:
            with conn.cursor() as cursor:
                # Read from your SystemConfig table schema
                cursor.execute("SELECT ScConfigKey, ScConfigValue FROM SystemConfig")
                rows = cursor.fetchall()
                logger.info(f"Loaded ROWS {len(rows)}")
                
                self.system_config = {}
                for row in rows:
                    key = row['ScConfigKey']
                    value = row['ScConfigValue']
                    self.system_config[key] = value
                    # logger.info(f"Loaded ROWS {key} {value}")
                
                logger.info(f"Loaded {len(self.system_config)} configuration entries from SystemConfig")
                
        except Exception as e:
            logger.error(f"Failed to load SystemConfig: {e}")
            self.system_config = {}

    def reload(self) -> None:
        """Re-fetch SystemConfig from the database into the in-memory cache."""
        self._load_system_config_direct()
        
    @classmethod
    def set_active_runner(cls, name: Optional[str]) -> None:
        n = (name or "").strip()
        cls._override_active_runner = n if n else None

    def get_active_runner(self, default: str = "pool_runner") -> str:
        return (
            ConfigManager._override_active_runner
            or self.env.get("DEXSWAPX_RUNNER_NAME")
            or self.system_config.get("active_runner")
            or default
        )

    def get(self, key: str, default: Optional[Any] = None) -> Optional[str]:
        """Get config value, checking SystemConfig first, then environment."""
        # Check SystemConfig first (database)
        if key in self.system_config:
            return self.system_config[key]
        
        # Check environment (uppercase)
        env_key = key.upper()
        if env_key in self.env:
            return self.env[env_key]
        
        return default

    def get_int(self, key: str, default: Optional[int] = None) -> Optional[int]:
        """Get integer configuration value."""
        value = self.get(key, default)
        if value is None:
            return default
            
        try:
            return int(value)
        except (ValueError, TypeError):
            logger.warning(f"Could not convert config '{key}={value}' to int, using default: {default}")
            return default

    def get_bool(self, key: str, default: bool = False) -> bool:
        """Get boolean configuration value."""
        value = self.get(key, str(default))
        if value is None:
            return default
        return str(value).lower() in ("true", "1", "yes", "on")

    def get_float(self, key: str, default: Optional[float] = None) -> Optional[float]:
        """Get float configuration value."""
        value = self.get(key, default)
        if value is None:
            return default
            
        try:
            return float(value)
        except (ValueError, TypeError):
            logger.warning(f"Could not convert config '{key}={value}' to float, using default: {default}")
            return default

    def get_string(self, key: str, default: Optional[str] = None) -> Optional[str]:
        """Get string configuration value."""
        value = self.get(key, default)
        return str(value) if value is not None else default
    
    def set(self, key: str, value: str):
        """Set configuration value (in memory only)."""
        self.system_config[key] = value

    def as_dict(self) -> dict:
        """Get all configuration as dictionary."""
        merged = dict(self.env)
        merged.update(self.system_config)
        return merged

    def close(self):
        """Close database connection."""
        if self._connection:
            try:
                self._connection.close()
            except Exception:
                pass
            self._connection = None


# -----------------------------------------------------------------------------
# Singleton accessor
# -----------------------------------------------------------------------------
ConfigurationManager = ConfigManager
_config_manager_instance: Optional[ConfigManager] = None

def get_config_manager() -> ConfigurationManager:
    global _config_manager_instance
    if _config_manager_instance is None:
        _config_manager_instance = ConfigurationManager()
    return _config_manager_instance

def reset_config_manager() -> None:
    """Drop the cached ConfigManager so the next call builds a fresh one."""
    global _config_manager_instance
    if _config_manager_instance:
        _config_manager_instance.close()
    _config_manager_instance = None
