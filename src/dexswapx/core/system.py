"""
SystemCore Module
==================
This module defines the core lifecycle controller for the DexSwapx system. It manages
initialization, configuration loading, service registration, metrics, logging, and health monitoring.

Author: acg
"""

# ✅ System Enhancements Applied
# - Full documentation and inline docstrings added
# - Integrated LoggingManager, ConfigManager, and DatabaseManager
# - Singleton pattern for global SystemCore instance
# - Added global helper functions for testing and service management

import logging
import threading
import time
from contextlib import contextmanager
from dataclasses import dataclass, field
from datetime import datetime, timezone
from enum import Enum
from typing import Any, Callable, Dict, List, Optional, Type

from dexswapx.core.logging_manager import get_logging_manager
from dexswapx.database.config import get_config_manager
from dexswapx.entities.enums import EventType
from dexswapx.entities.system import SystemEvent
from dexswapx.monitoring.alerts import AlarmManager

# -----------------------------
# Enums and Data Models
# -----------------------------


class SystemState(Enum):
    """Represents the overall lifecycle state of the system."""

    UNINITIALIZED = "uninitialized"
    INITIALIZING = "initializing"
    RUNNING = "running"
    SHUTTING_DOWN = "shutting_down"
    SHUTDOWN = "shutdown"
    ERROR = "error"


class ServiceState(Enum):
    """Lifecycle state of a registered service."""

    UNREGISTERED = "unregistered"
    REGISTERED = "registered"
    STARTING = "starting"
    RUNNING = "running"
    STOPPING = "stopping"
    STOPPED = "stopped"
    ERROR = "error"


@dataclass
class SystemMetrics:
    """Represents live metrics about the system's runtime state."""

    startup_time: Optional[datetime] = None
    uptime_seconds: float = 0.0
    total_requests_processed: int = 0
    total_errors: int = 0
    memory_usage_mb: float = 0.0
    cpu_usage_percent: float = 0.0
    active_connections: int = 0
    database_pool_size: int = 0
    cache_hit_rate: float = 0.0
    last_health_check: Optional[datetime] = None
    health_status: str = "unknown"

    def to_dict(self) -> Dict[str, Any]:
        """Serialize metrics to dictionary format."""
        return {
            "startup_time": self.startup_time.isoformat() if self.startup_time else None,
            "uptime_seconds": self.uptime_seconds,
            "total_requests_processed": self.total_requests_processed,
            "total_errors": self.total_errors,
            "memory_usage_mb": self.memory_usage_mb,
            "cpu_usage_percent": self.cpu_usage_percent,
            "active_connections": self.active_connections,
            "database_pool_size": self.database_pool_size,
            "cache_hit_rate": self.cache_hit_rate,
            "last_health_check": (
                self.last_health_check.isoformat() if self.last_health_check else None
            ),
            "health_status": self.health_status,
        }


@dataclass
class ServiceDescriptor:
    """Metadata and instance binding for a registered service."""

    name: str
    service_class: Type
    instance: Optional[Any] = None
    state: ServiceState = ServiceState.UNREGISTERED
    dependencies: List[str] = field(default_factory=list)
    config_key: Optional[str] = None
    startup_priority: int = 100
    auto_start: bool = True
    singleton: bool = True


# -----------------------------
# Core System Implementation
# -----------------------------


class SystemCore:
    """Singleton controller for system lifecycle, metrics, service registry, and logging."""

    _instance: Optional["SystemCore"] = None
    _lock = threading.RLock()

    def __new__(cls) -> "SystemCore":
        with cls._lock:
            if cls._instance is None:
                cls._instance = super().__new__(cls)
                cls._instance._initialized = False
            return cls._instance

    def __init__(self):
        if self._initialized:
            return
        self.state = SystemState.UNINITIALIZED
        self.config = get_config_manager()
        self.logger = get_logging_manager().get_logger("SystemCore")
        self.database: Optional[DatabaseManager] = DatabaseManager()
        self.metrics = SystemMetrics()
        self.services: Dict[str, ServiceDescriptor] = {}
        self.startup_handlers: List[Callable] = []
        self.shutdown_handlers: List[Callable] = []
        self.health_check_handlers: List[Callable] = []
        self.alarms = AlarmManager()  # pulls runner from cfg.get_active_runner()
        self._alarm_stop = None
        self._alarm_thr = None
        self._initialized = True

    def initialize(self) -> bool:
        """Initialize configuration, logging, database, and startup handlers."""
        self.state = SystemState.INITIALIZING
        self.logger.info("Initializing system core...")
        try:
            self._setup_logging()
            self._setup_database()
            self._run_startup_handlers()
            self._start_alarm_thread()
            self.metrics.startup_time = datetime.now(timezone.utc)
            self.state = SystemState.RUNNING
            return True
        except Exception as e:
            self.logger.error(f"Initialization failed: {e}")
            self.state = SystemState.ERROR
            return False

    def _setup_logging(self):
        self.logger.info("Logging configured via LoggingManager")

    def _setup_database(self):
        if not self.database.test_connection():
            raise RuntimeError("Database connection failed")
        self.logger.info("Database connection successful")

    def _alarm_loop(self, interval: int):
        """Periodic alarm loop. Never throws."""
        while not self._alarm_stop.is_set():
            try:
                self._run_alarm_checks()
            except Exception as e:
                self.logger.warning("Alarm loop error: %s", e)
            time.sleep(interval)

    def _run_alarm_checks(self):
        """
        Central place to define which alarms to run.
        """
        cfg = getattr(self, "config", None)
        if cfg is None:
            return

        try:
            low_activity_window_m = int(
                getattr(cfg, "get_int", lambda k, d: d)("al_low_activity_window_min", 15)
            )
            low_activity_min_count = int(
                getattr(cfg, "get_int", lambda k, d: d)("al_low_activity_min_count", 5)
            )
            latency_p95_ms = float(
                getattr(cfg, "get_float", lambda k, d: d)("al_high_latency_p95_ms", 1200.0)
            )
        except Exception:
            low_activity_window_m = 15
            low_activity_min_count = 5
            latency_p95_ms = 1200.0

        self.alarms.alarm_if_rate_low(
            "dexscreener.fetch", low_activity_window_m, low_activity_min_count
        )
        self.alarms.alarm_if_latency_high("lcw.contract", latency_p95_ms)

    def _start_alarm_thread(self):
        """Spawn a daemon thread that periodically runs alarm checks."""
        interval = int(self.cfg.get_int("al_interval_seconds", 60))
        self._alarm_stop = threading.Event()
        self._alarm_thr = threading.Thread(
            target=self._alarm_loop, args=(interval,), daemon=True, name="AlarmLoop"
        )
        self._alarm_thr.start()
        self.logger.info(f"Alarm thread started (interval={interval}s)")

    def _run_startup_handlers(self):
        for handler in self.startup_handlers:
            try:
                handler()
            except Exception as e:
                self.logger.warning(f"Startup handler failed: {e}")

    def register_service(self, name: str, service_class: Type, **kwargs) -> ServiceDescriptor:
        """Register a service class under a unique name."""
        descriptor = ServiceDescriptor(name=name, service_class=service_class, **kwargs)
        self.services[name] = descriptor
        return descriptor

    def get_service(self, name: str) -> Optional[Any]:
        """Retrieve the instance of a registered service, if available."""
        descriptor = self.services.get(name)
        return descriptor.instance if descriptor else None

    def start_service(self, name: str) -> bool:
        """Start a registered service by instantiating its class."""
        descriptor = self.services.get(name)
        if not descriptor:
            return False
        descriptor.state = ServiceState.RUNNING
        descriptor.instance = descriptor.service_class()
        return True

    def stop_service(self, name: str) -> bool:
        """Stop and deallocate a running service."""
        descriptor = self.services.get(name)
        if descriptor:
            descriptor.state = ServiceState.STOPPED
            descriptor.instance = None
            return True
        return False

    def start_all_services(self):
        """Start all registered services."""
        for name in self.services:
            self.start_service(name)

    def stop_all_services(self):
        """Stop all running services."""
        for name in self.services:
            self.stop_service(name)

    def add_startup_handler(self, handler: Callable):
        """Attach a function to be called during initialization."""
        self.startup_handlers.append(handler)

    def add_shutdown_handler(self, handler: Callable):
        """Attach a function to be called during shutdown."""
        self.shutdown_handlers.append(handler)

    def add_health_check_handler(self, handler: Callable):
        """Attach a custom health check function."""
        self.health_check_handlers.append(handler)

    def log_performance_metric(self, operation: str, execution_time_ms: int):
        """Log how long an operation took in milliseconds."""
        self.logger.info(f"Performance: {operation} took {execution_time_ms}ms")

    def log_system_event(self, event_type: EventType, title: str, description: str):
        """Log a system event with classification."""
        self.logger.info(f"System Event [{event_type.value}]: {title} - {description}")

    @contextmanager
    def performance_context(self, operation: str):
        """Context manager for measuring and logging execution duration."""
        start = time.time()
        try:
            yield
        finally:
            duration = int((time.time() - start) * 1000)
            self.log_performance_metric(operation, duration)

    def get_system_info(self) -> Dict[str, Any]:
        """Get current system state, metrics, and service status."""
        return {
            "state": self.state.value,
            "metrics": self.metrics.to_dict(),
            "services": {
                name: {"state": desc.state.value, "singleton": desc.singleton}
                for name, desc in self.services.items()
            },
        }

    def shutdown(self):
        """Run shutdown handlers and stop all services."""
        self.logger.info("Shutting down system...")
        try:
            if self._alarm_stop:
                self._alarm_stop.set()
            if self._alarm_thr:
                self._alarm_thr.join(timeout=2.0)
        except Exception:
            pass

        for handler in self.shutdown_handlers:
            try:
                handler()
            except Exception as e:
                self.logger.warning(f"Shutdown handler failed: {e}")
        self.stop_all_services()
        self.state = SystemState.SHUTDOWN

    def is_running(self) -> bool:
        """Returns True if the system is actively running."""
        return self.state == SystemState.RUNNING

    def is_healthy(self) -> bool:
        """Returns True if health status is 'healthy'."""
        return self.metrics.health_status == "healthy"

    def get_health_status(self) -> Dict[str, Any]:
        """Returns basic health snapshot and service states."""
        return {
            "status": self.metrics.health_status,
            "uptime_seconds": self.metrics.uptime_seconds,
            "services": {name: desc.state.value for name, desc in self.services.items()},
        }


# -----------------------------
# Global API and Testing Hooks
# -----------------------------

_system_core: Optional[SystemCore] = None


def get_system_core() -> SystemCore:
    """Returns the singleton instance of SystemCore."""
    global _system_core
    if _system_core is None:
        _system_core = SystemCore()
    return _system_core


def initialize_system() -> bool:
    """Initializes the global system instance."""
    return get_system_core().initialize()


def shutdown_system():
    """Shuts down the current global system instance."""
    global _system_core
    if _system_core:
        _system_core.shutdown()
        _system_core = None


def reset_system_core():
    """Force resets the global SystemCore instance (for test environments)."""
    global _system_core
    _system_core = None


def get_service(name: str) -> Optional[Any]:
    """Helper to retrieve a registered service by name."""
    return get_system_core().get_service(name)


def log_performance(operation: str, execution_time_ms: int):
    """Helper to log performance for standalone functions."""
    get_system_core().log_performance_metric(operation, execution_time_ms)


def log_event(event_type: EventType, title: str, description: str):
    """Helper to emit a structured event log."""
    get_system_core().log_system_event(event_type, title, description)


def performance_monitor(operation: str):
    """Context manager wrapper for performance timing."""
    return get_system_core().performance_context(operation)
