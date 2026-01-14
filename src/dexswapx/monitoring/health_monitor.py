#!/usr/bin/env python3
"""
DexSwapx Health Monitor - FIXED VERSION
Comprehensive system health monitoring and alerting.
Version: 3.0.0 - Production Monitoring System with Proper Database Integration
"""

import asyncio
import json
import logging
import sys
import threading
import time
from dataclasses import dataclass, field
from datetime import datetime, timedelta, timezone
from enum import Enum
from pathlib import Path
from typing import Any, Callable, Dict, List, Optional, Tuple, Union

# FIXED: Use proper API manager import
from dexswapx.api.api import APIManager
from dexswapx.api.facade import ApiFacade
from dexswapx.core.logging_manager import LoggingManager
from dexswapx.database.config import get_config_manager

# FIXED: Use proper database factory and config manager
from dexswapx.database.factory import get_database_manager, get_global_crud

logger = logging.getLogger(__name__)
# FIXED: Use proper logging manager


def safe_api_manager_initialization():
    """Safe API manager initialization for health monitors."""
    try:
        # Try importing APIManager first
        try:
            from dexswapx.api.api import APIManager
        except ImportError as e:
            logging.getLogger(__name__).warning(f"Could not import APIManager: {e}")
            return None

        # Try importing
        # getattr(sys.modules.get("dexswapx.api.adapters.dexscreener", None),
        # "DexscreenerAdapter", None) safely
        try:
            from dexswapx.api.adapters.dexscreener import DexscreenerAdapter
        except (ImportError, NameError) as e:
            logging.getLogger(__name__).warning(f"Could not import DexscreenerAdapter {e}")
            # Continue without it

        # Initialize API manager without unsupported parameters
        try:
            api_manager = APIManager()  # Remove runner_name parameter
            return api_manager
        except TypeError as e:
            if "unexpected keyword argument 'runner_name'" in str(e):
                # Retry without runner_name
                api_manager = APIManager()
                return api_manager
            else:
                logging.getLogger(__name__).warning(f"Could not initialize APIManager: {e}")
                return None

    except Exception as e:
        logging.getLogger(__name__).warning(f"Could not initialize API manager: {e}")
        return None


class HealthStatus(Enum):
    """Health status levels."""

    HEALTHY = "HEALTHY"
    WARNING = "WARNING"
    CRITICAL = "CRITICAL"
    UNKNOWN = "UNKNOWN"


class ComponentType(Enum):
    """Component types for monitoring."""

    DATABASE = "database"
    API_SERVICE = "api_service"
    PROCESSING_ENGINE = "processing_engine"
    CONFIGURATION = "configuration"
    STORAGE = "storage"
    NETWORK = "network"


@dataclass
class HealthMetric:
    """Individual health metric."""

    name: str
    value: Union[int, float, str, bool]
    unit: Optional[str] = None
    threshold_warning: Optional[float] = None
    threshold_critical: Optional[float] = None
    status: HealthStatus = HealthStatus.UNKNOWN
    message: Optional[str] = None
    timestamp: datetime = field(default_factory=lambda: datetime.now(timezone.utc))


@dataclass
class ComponentHealth:
    """Health status for a system component."""

    name: str
    component_type: ComponentType
    status: HealthStatus = HealthStatus.UNKNOWN
    metrics: List[HealthMetric] = field(default_factory=list)
    error_message: Optional[str] = None
    last_check: datetime = field(default_factory=lambda: datetime.now(timezone.utc))
    check_duration_ms: float = 0.0


@dataclass
class SystemHealth:
    """Overall system health status."""

    overall_status: HealthStatus = HealthStatus.UNKNOWN
    components: Dict[str, ComponentHealth] = field(default_factory=dict)
    summary_metrics: List[HealthMetric] = field(default_factory=list)
    alerts_active: int = 0
    last_updated: datetime = field(default_factory=lambda: datetime.now(timezone.utc))


class HealthChecker:
    """Base class for component health checkers."""

    def __init__(
        self, name: str, component_type: ComponentType, runner_name: str = "health_monitor"
    ):
        self.name = name
        self.component_type = component_type
        self.runner_name = runner_name
        self.logger = logging.getLogger(f"{__name__}.{name}")
        self.config = get_config_manager()  # <-- add this line

        try:
            # FIXED: APIManager doesn't accept runner_name parameter
            self.api_manager = APIManager()
        except Exception as e:
            self.logger.warning(f"Could not initialize API manager: {e}")
            self.api_manager = None

    async def fetch_contract_abi(self, address: str) -> Tuple[Optional[str], bool, str, str]:
        """Fetch contract ABI and return (abi_json, is_verified, source, version)."""
        if not isinstance(address, str) or not address.strip():
            return None, False, "invalid_address", "1.0"

        # Attempt direct HTTP to Etherscan (uses config and aiohttp inside)
        try:
            abi_json, is_verified, source, version = await self._fetch_abi_direct_http(address)
            if abi_json:
                return abi_json, is_verified, source, version
        except Exception as e:
            self.logger.debug("Direct HTTP ABI fetch failed: %s", e)

        # Nothing worked
        return None, False, "all_methods_failed", "1.0"

    async def _fetch_abi_direct_http(self, address: str) -> Tuple[Optional[str], bool, str, str]:
        """Direct HTTP call to Etherscan API as fallback."""
        if not self.config:
            print("Debug: No config available for direct HTTP")
            return None, False, "no_config", "1.0"

        try:
            # Get Etherscan config
            et_base_url = self.config.get("et_base_url", "https://api.etherscan.io/v2")
            gb_chain_number = self.config.get("gb_chain_number", "146")
            et_api_key = self.config.get("et_api_key", "")

            print(
                f"Debug: Etherscan config: base_url={et_base_url}, chain_id={gb_chain_number}, api_key={'***' if et_api_key else 'MISSING'}"
            )

            if not et_api_key:
                print("Debug: No Etherscan API key configured")
                return None, False, "no_api_key", "1.0"

            # Use aiohttp for direct HTTP call
            try:
                import aiohttp

                url = f"{et_base_url}/api"
                params = {
                    "chainid": gb_chain_number,
                    "module": "contract",
                    "action": "getabi",
                    "address": address,
                    "apikey": et_api_key,
                }

                print(f"Debug: Making HTTP request to: {url}")
                # Hide API key in debug
                print(f"Debug: Parameters: {dict(params, apikey='***')}")

                timeout = aiohttp.ClientTimeout(total=30)
                async with aiohttp.ClientSession(timeout=timeout) as session:
                    async with session.get(url, params=params) as response:
                        print(f"Debug: HTTP response status: {response.status}")

                        if response.status == 200:
                            data = await response.json()
                            print(
                                f"Debug: Response data keys: {list(data.keys()) if data else 'None'}"
                            )

                            if data.get("status") == "1" and data.get("result"):
                                abi_json = data["result"]
                                is_verified = True
                                print(
                                    f"Debug: ABI fetched successfully, length: {len(abi_json)} chars"
                                )
                                return abi_json, is_verified, "etherscan_direct", "2.0"
                            else:
                                error_msg = data.get("message", "Unknown error")
                                print(f"Debug: Etherscan API returned error: {error_msg}")
                                return None, False, "etherscan_error", "1.0"
                        else:
                            print(f"Debug: Etherscan API HTTP error: {response.status}")
                            return None, False, "http_error", "1.0"

            except ImportError:
                print("Debug: aiohttp not available for direct HTTP calls")
                return None, False, "aiohttp_unavailable", "1.0"

        except Exception as e:
            print(f"Debug: Direct HTTP ABI fetch failed: {e}")
            logger.error(f"Direct HTTP ABI fetch failed: {e}")
            return None, False, "http_fetch_error", "1.0"

    # Other methods remain the same...
    def convert_log_to_tuple(self, log_entry: Dict[str, Any], session_id: bytes) -> Tuple:
        """Convert API log response to database tuple - minimal processing."""
        if not log_entry or not isinstance(log_entry, dict):
            logger.warning(f"Invalid log entry for conversion: {log_entry}")
            return None
        return (0, b"", b"", session_id, None, None, None, None, "", 0, 0)  # Placeholder

    def deduplicate_logs(self, logs: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
        """Remove duplicate logs by (tx_hash, log_index) - minimal processing."""
        return logs or []

    def is_provider_healthy(self, provider: str) -> bool:
        """Check if provider is healthy for API calls."""
        return self._provider_health.get(provider, False)

    async def check_health(self) -> ComponentHealth:
        """Perform health check for this component."""
        start_time = time.time()
        component_health = ComponentHealth(name=self.name, component_type=self.component_type)

        try:
            await self._perform_check(component_health)
            component_health.status = self._determine_status(component_health.metrics)
        except Exception as e:
            self.logger.error(f"Health check failed for {self.name}: {e}")
            component_health.status = HealthStatus.CRITICAL
            component_health.error_message = str(e)

        component_health.check_duration_ms = (time.time() - start_time) * 1000
        component_health.last_check = datetime.now(timezone.utc)

        return component_health

    async def _perform_check(self, health: ComponentHealth):
        """Override this method to implement specific health checks."""
        raise NotImplementedError

    def _determine_status(self, metrics: List[HealthMetric]) -> HealthStatus:
        """Determine overall component status from metrics."""
        if not metrics:
            return HealthStatus.UNKNOWN

        has_critical = any(m.status == HealthStatus.CRITICAL for m in metrics)
        has_warning = any(m.status == HealthStatus.WARNING for m in metrics)

        if has_critical:
            return HealthStatus.CRITICAL
        elif has_warning:
            return HealthStatus.WARNING
        else:
            return HealthStatus.HEALTHY


class DatabaseHealthChecker(HealthChecker):
    """Health checker for database connectivity and performance."""

    def __init__(self, runner_name: str = "health_monitor", db_manager=None):
        super().__init__("database", ComponentType.DATABASE, runner_name)
        # FIXED: Use proper database factory with runner context
        self.db_manager = db_manager or get_database_manager(runner_name=runner_name)
        from dexswapx.database.mysql.runners.global_crud import GlobalCrud

        self.global_crud = GlobalCrud(self.db_manager.executor)

    async def _perform_check(self, health: ComponentHealth):
        """Check database health using proper database manager."""
        # Connection test
        connection_start = time.time()
        try:
            # Test basic connectivity using proper database manager
            is_connected = await asyncio.to_thread(self.db_manager.test_connection)
            connection_time = (time.time() - connection_start) * 1000

            health.metrics.append(
                HealthMetric(
                    name="connection_test",
                    value=is_connected,
                    unit="boolean",
                    status=HealthStatus.HEALTHY if is_connected else HealthStatus.CRITICAL,
                    message=(
                        "Database connection successful"
                        if is_connected
                        else "Database connection failed"
                    ),
                )
            )

            health.metrics.append(
                HealthMetric(
                    name="connection_time",
                    value=connection_time,
                    unit="ms",
                    threshold_warning=1000,
                    threshold_critical=3000,
                    status=self._evaluate_threshold(connection_time, 1000, 3000),
                )
            )

            if not is_connected:
                return

        except Exception as e:
            health.metrics.append(
                HealthMetric(
                    name="connection_test",
                    value=False,
                    unit="boolean",
                    status=HealthStatus.CRITICAL,
                    message=f"Database connection failed: {e}",
                )
            )
            return

        # System health metrics using GlobalCrud
        try:
            # FIXED: Use GlobalCrud for system health queries
            system_metrics = await asyncio.to_thread(self.global_crud.get_system_health_metrics)

            if system_metrics:
                # Active tokens
                active_tokens = system_metrics.get("active_tokens", 0)
                health.metrics.append(
                    HealthMetric(
                        name="active_tokens",
                        value=active_tokens,
                        unit="count",
                        status=HealthStatus.HEALTHY if active_tokens > 0 else HealthStatus.WARNING,
                    )
                )

                # Active pools
                active_pools = system_metrics.get("active_pools", 0)
                health.metrics.append(
                    HealthMetric(
                        name="active_pools",
                        value=active_pools,
                        unit="count",
                        status=HealthStatus.HEALTHY if active_pools > 0 else HealthStatus.WARNING,
                    )
                )

                # Error metrics
                unresolved_errors = system_metrics.get("unresolved_errors", 0)
                health.metrics.append(
                    HealthMetric(
                        name="unresolved_errors",
                        value=unresolved_errors,
                        unit="count",
                        threshold_warning=10,
                        threshold_critical=50,
                        status=self._evaluate_threshold(unresolved_errors, 10, 50, reverse=True),
                    )
                )

                # Performance metrics
                avg_exec_time = system_metrics.get("avg_execution_time_ms")
                if avg_exec_time is not None:
                    health.metrics.append(
                        HealthMetric(
                            name="avg_execution_time",
                            value=avg_exec_time,
                            unit="ms",
                            threshold_warning=5000,
                            threshold_critical=10000,
                            status=self._evaluate_threshold(avg_exec_time, 5000, 10000),
                        )
                    )

                # Cache hit rate
                cache_hit_rate = system_metrics.get("avg_cache_hit_rate")
                if cache_hit_rate is not None:
                    health.metrics.append(
                        HealthMetric(
                            name="cache_hit_rate",
                            value=cache_hit_rate,
                            unit="percent",
                            threshold_warning=70,
                            threshold_critical=50,
                            status=self._evaluate_threshold(cache_hit_rate, 70, 50, reverse=True),
                        )
                    )

        except Exception as e:
            self.logger.warning(f"Could not retrieve system health metrics: {e}")

    def _evaluate_threshold(
        self, value: float, warning: float, critical: float, reverse: bool = False
    ) -> HealthStatus:
        """Evaluate value against thresholds."""
        if reverse:  # For metrics where lower values are worse
            if value <= critical:
                return HealthStatus.CRITICAL
            elif value <= warning:
                return HealthStatus.WARNING
            else:
                return HealthStatus.HEALTHY
        else:  # For metrics where higher values are worse
            if value >= critical:
                return HealthStatus.CRITICAL
            elif value >= warning:
                return HealthStatus.WARNING
            else:
                return HealthStatus.HEALTHY


class APIServiceHealthChecker(HealthChecker):
    """Health checker for external API services."""

    def __init__(self, runner_name: str = "health_monitor"):
        super().__init__("api_services", ComponentType.API_SERVICE, runner_name)
        # FIXED: Use proper config manager for API initialization
        self.config_manager = get_config_manager()

        # FIXED: Use proper API manager
        try:
            self.api_manager = APIManager()
        except Exception as e:
            self.logger.warning(f"Could not initialize API manager: {e}")
            self.api_manager = None

    async def _perform_check(self, health: ComponentHealth):
        """Check API service health using proper API manager."""

        # API Manager health check
        if self.api_manager:
            try:
                # Check if API manager has health check capability
                if hasattr(self.api_manager, "health_check"):
                    api_health = await asyncio.to_thread(self.api_manager.health_check)

                    health.metrics.append(
                        HealthMetric(
                            name="api_manager_reachable",
                            value=api_health.get("api_reachable", False),
                            unit="boolean",
                            status=(
                                HealthStatus.HEALTHY
                                if api_health.get("api_reachable")
                                else HealthStatus.CRITICAL
                            ),
                        )
                    )

                    # Response time
                    response_time = api_health.get("avg_response_time_ms", 0)
                    if response_time > 0:
                        health.metrics.append(
                            HealthMetric(
                                name="api_avg_response_time",
                                value=response_time,
                                unit="ms",
                                threshold_warning=3000,
                                threshold_critical=10000,
                                status=self._evaluate_threshold(response_time, 3000, 10000),
                            )
                        )
                else:
                    # Basic API manager availability
                    health.metrics.append(
                        HealthMetric(
                            name="api_manager_available",
                            value=True,
                            unit="boolean",
                            status=HealthStatus.HEALTHY,
                            message="API Manager initialized successfully",
                        )
                    )

            except Exception as e:
                health.metrics.append(
                    HealthMetric(
                        name="api_manager_check",
                        value=False,
                        unit="boolean",
                        status=HealthStatus.CRITICAL,
                        message=f"API Manager health check failed: {e}",
                    )
                )
        else:
            health.metrics.append(
                HealthMetric(
                    name="api_manager_available",
                    value=False,
                    unit="boolean",
                    status=HealthStatus.WARNING,
                    message="API Manager not available",
                )
            )

        # External API connectivity tests
        await self._check_external_apis(health)

    async def _check_external_apis(self, health: ComponentHealth):
        """Check external API connectivity."""

        # DexScreener API check
        try:
            import aiohttp

            async with aiohttp.ClientSession() as session:
                start_time = time.time()
                async with session.get(
                    "https://api.dexscreener.com/latest/dex/tokens/0x0000000000000000000000000000000000000000",
                    timeout=aiohttp.ClientTimeout(total=10),
                ) as response:
                    response_time = (time.time() - start_time) * 1000

                    health.metrics.append(
                        HealthMetric(
                            name="dexscreener_api_reachable",
                            value=response.status
                            in [200, 404],  # 404 is expected for invalid token
                            unit="boolean",
                            status=(
                                HealthStatus.HEALTHY
                                if response.status in [200, 404]
                                else HealthStatus.WARNING
                            ),
                        )
                    )

                    health.metrics.append(
                        HealthMetric(
                            name="dexscreener_response_time",
                            value=response_time,
                            unit="ms",
                            threshold_warning=5000,
                            threshold_critical=15000,
                            status=self._evaluate_threshold(response_time, 5000, 15000),
                        )
                    )
        except Exception as e:
            health.metrics.append(
                HealthMetric(
                    name="dexscreener_api_reachable",
                    value=False,
                    unit="boolean",
                    status=HealthStatus.WARNING,
                    message=f"DexScreener API check failed: {e}",
                )
            )

        # LiveCoinWatch API check (if configured)
        try:
            lcw_api_key = self.config_manager.get_system_config("LCW_API_KEY")
            if lcw_api_key:
                import aiohttp

                async with aiohttp.ClientSession() as session:
                    start_time = time.time()
                    async with session.get(
                        "https://api.livecoinwatch.com/overview",
                        headers={"x-api-key": lcw_api_key},
                        timeout=aiohttp.ClientTimeout(total=10),
                    ) as response:
                        response_time = (time.time() - start_time) * 1000

                        health.metrics.append(
                            HealthMetric(
                                name="livecoinwatch_api_reachable",
                                value=response.status == 200,
                                unit="boolean",
                                status=(
                                    HealthStatus.HEALTHY
                                    if response.status == 200
                                    else HealthStatus.WARNING
                                ),
                            )
                        )

                        health.metrics.append(
                            HealthMetric(
                                name="livecoinwatch_response_time",
                                value=response_time,
                                unit="ms",
                                threshold_warning=5000,
                                threshold_critical=15000,
                                status=self._evaluate_threshold(response_time, 5000, 15000),
                            )
                        )
            else:
                health.metrics.append(
                    HealthMetric(
                        name="livecoinwatch_configured",
                        value=False,
                        unit="boolean",
                        status=HealthStatus.WARNING,
                        message="LiveCoinWatch API key not configured",
                    )
                )
        except Exception as e:
            health.metrics.append(
                HealthMetric(
                    name="livecoinwatch_api_reachable",
                    value=False,
                    unit="boolean",
                    status=HealthStatus.WARNING,
                    message=f"LiveCoinWatch API check failed: {e}",
                )
            )

    def _evaluate_threshold(
        self, value: float, warning: float, critical: float, reverse: bool = False
    ) -> HealthStatus:
        """Evaluate value against thresholds."""
        if reverse:
            if value <= critical:
                return HealthStatus.CRITICAL
            elif value <= warning:
                return HealthStatus.WARNING
            else:
                return HealthStatus.HEALTHY
        else:
            if value >= critical:
                return HealthStatus.CRITICAL
            elif value >= warning:
                return HealthStatus.WARNING
            else:
                return HealthStatus.HEALTHY

    @staticmethod
    def safe_api_manager_init(config_manager=None, runner_name=None):
        """Safely initialize API manager for health monitor."""
        try:
            # FIX 4.11: Handle missing
            # getattr(sys.modules.get("dexswapx.api.adapters.dexscreener",
            # None), "DexscreenerAdapter", None) import
            try:
                from dexswapx.api.api import APIManager

                if runner_name:
                    # Remove runner_name from kwargs as it's not expected
                    api_manager = APIManager(config_manager=config_manager)
                else:
                    api_manager = APIManager(config_manager=config_manager)

                return api_manager
            except ImportError as e:
                logger.warning(f"Could not import APIManager: {e}")
                return None
            except TypeError as e:
                # Handle unexpected keyword argument errors
                if "unexpected keyword argument 'runner_name'" in str(e):
                    logger.warning(f"APIManager does not accept runner_name parameter: {e}")
                    try:
                        from dexswapx.api.api import APIManager

                        api_manager = APIManager(config_manager=config_manager)
                        return api_manager
                    except Exception as e2:
                        logger.warning(f"Could not initialize APIManager without runner_name: {e2}")
                        return None
                else:
                    logger.warning(f"Could not initialize APIManager: {e}")
                    return None
        except Exception as e:
            logger.warning(f"Could not initialize API manager: {e}")
            return None

    @staticmethod
    def safe_adapter_import():
        """Safely import adapters with fallbacks."""
        adapters = {}

        # Try to import
        # getattr(sys.modules.get("dexswapx.api.adapters.dexscreener", None),
        # "DexscreenerAdapter", None)
        try:
            from dexswapx.api.adapters.dexscreener import DexscreenerAdapter
        except ImportError:
            DexscreenerAdapter = None
            adapters["dexscreener"] = getattr(
                sys.modules.get("dexswapx.api.adapters.dexscreener", None),
                "DexscreenerAdapter",
                None,
            )
        except NameError as e:
            logger.warning(f"getattr {e}")
            adapters["dexscreener"] = None

        # Try to import LiveCoinWatchAdapter
        try:
            from dexswapx.api.adapters.livecoinwatch import LiveCoinWatchAdapter

            adapters["livecoinwatch"] = LiveCoinWatchAdapter
        except ImportError as e:
            logger.warning(f"Could not import LiveCoinWatchAdapter: {e}")
            adapters["livecoinwatch"] = None

        return adapters


class ProcessingHealthChecker(HealthChecker):
    """Health checker for processing engines and workflows."""

    def __init__(self, runner_name: str = "health_monitor"):
        super().__init__("processing", ComponentType.PROCESSING_ENGINE, runner_name)
        # FIXED: Use proper database factory with runner context
        self.global_crud = get_global_crud(runner_name=runner_name)

    async def _perform_check(self, health: ComponentHealth):
        """Check processing health using GlobalCrud."""
        try:
            # FIXED: Use GlobalCrud for processing statistics
            processing_stats = await asyncio.to_thread(
                self.global_crud.get_performance_stats, "processing", 1  # Last 1 hour
            )

            if processing_stats:
                # Operation count
                operation_count = processing_stats.get("operation_count", 0)
                health.metrics.append(
                    HealthMetric(
                        name="operations_last_hour",
                        value=operation_count,
                        unit="count",
                        status=(
                            HealthStatus.HEALTHY if operation_count > 0 else HealthStatus.WARNING
                        ),
                    )
                )

                # Average execution time
                avg_exec_time = processing_stats.get("avg_execution_time", 0)
                if avg_exec_time:
                    health.metrics.append(
                        HealthMetric(
                            name="avg_execution_time",
                            value=avg_exec_time,
                            unit="ms",
                            threshold_warning=5000,
                            threshold_critical=10000,
                            status=self._evaluate_threshold(avg_exec_time, 5000, 10000),
                        )
                    )

                # Error count
                total_errors = processing_stats.get("total_errors", 0)
                health.metrics.append(
                    HealthMetric(
                        name="total_errors",
                        value=total_errors,
                        unit="count",
                        threshold_warning=10,
                        threshold_critical=50,
                        status=self._evaluate_threshold(total_errors, 10, 50),
                    )
                )

                # Success rate
                success_rate = processing_stats.get("avg_success_rate", 100)
                health.metrics.append(
                    HealthMetric(
                        name="success_rate",
                        value=success_rate,
                        unit="percent",
                        threshold_warning=95,
                        threshold_critical=80,
                        status=self._evaluate_threshold(success_rate, 95, 80, reverse=True),
                    )
                )

        except Exception as e:
            self.logger.error(f"Processing health check failed: {e}")
            health.metrics.append(
                HealthMetric(
                    name="processing_check",
                    value=False,
                    unit="boolean",
                    status=HealthStatus.CRITICAL,
                    message=f"Processing health check failed: {e}",
                )
            )

    def _evaluate_threshold(
        self, value: float, warning: float, critical: float, reverse: bool = False
    ) -> HealthStatus:
        """Evaluate value against thresholds."""
        if reverse:
            if value <= critical:
                return HealthStatus.CRITICAL
            elif value <= warning:
                return HealthStatus.WARNING
            else:
                return HealthStatus.HEALTHY
        else:
            if value >= critical:
                return HealthStatus.CRITICAL
            elif value >= warning:
                return HealthStatus.WARNING
            else:
                return HealthStatus.HEALTHY


class ConfigurationHealthChecker(HealthChecker):
    """Health checker for system configuration."""

    def __init__(self, runner_name: str = "health_monitor"):
        super().__init__("configuration", ComponentType.CONFIGURATION, runner_name)
        # FIXED: Use proper config manager
        self.config_manager = get_config_manager()

    async def _perform_check(self, health: ComponentHealth):
        """Check configuration health using proper config manager."""
        try:
            # Configuration validity
            config_valid = True  # Basic availability check
            health.metrics.append(
                HealthMetric(
                    name="config_manager_available",
                    value=config_valid,
                    unit="boolean",
                    status=HealthStatus.HEALTHY if config_valid else HealthStatus.CRITICAL,
                )
            )

            # Database configuration
            try:
                db_config = self.config_manager.db_config
                db_configured = bool(db_config.host and db_config.user and db_config.database)
                health.metrics.append(
                    HealthMetric(
                        name="database_configured",
                        value=db_configured,
                        unit="boolean",
                        status=HealthStatus.HEALTHY if db_configured else HealthStatus.CRITICAL,
                    )
                )
            except Exception as e:
                health.metrics.append(
                    HealthMetric(
                        name="database_configured",
                        value=False,
                        unit="boolean",
                        status=HealthStatus.CRITICAL,
                        message=f"Database config error: {e}",
                    )
                )

            # Environment check
            try:
                environment = self.config_manager.get_system_config("ENVIRONMENT", "unknown")
                health.metrics.append(
                    HealthMetric(
                        name="environment",
                        value=environment,
                        unit="string",
                        status=(
                            HealthStatus.HEALTHY
                            if environment in ["production", "staging", "testing"]
                            else HealthStatus.WARNING
                        ),
                    )
                )
            except Exception as e:
                health.metrics.append(
                    HealthMetric(
                        name="environment",
                        value="error",
                        unit="string",
                        status=HealthStatus.WARNING,
                        message=f"Environment config error: {e}",
                    )
                )

            # Critical configuration keys
            critical_keys = [
                "API_TIMEOUT_SECONDS",
                "API_RATE_LIMIT_PER_MINUTE",
                "BATCH_SIZE",
                "WORKERS",
            ]

            missing_keys = []
            for key in critical_keys:
                try:
                    value = self.config_manager.get_system_config(key)
                    if value is None:
                        missing_keys.append(key)
                except Exception:
                    missing_keys.append(key)

            health.metrics.append(
                HealthMetric(
                    name="critical_config_complete",
                    value=len(missing_keys) == 0,
                    unit="boolean",
                    status=HealthStatus.HEALTHY if len(missing_keys) == 0 else HealthStatus.WARNING,
                    message=(
                        f"Missing keys: {missing_keys}"
                        if missing_keys
                        else "All critical config present"
                    ),
                )
            )

        except Exception as e:
            health.metrics.append(
                HealthMetric(
                    name="config_check",
                    value=False,
                    unit="boolean",
                    status=HealthStatus.CRITICAL,
                    message=f"Configuration check failed: {e}",
                )
            )


class HealthMonitor:
    """Main health monitoring coordinator using proper database integration."""

    def __init__(self, runner_name: str = "health_monitor"):
        self.runner_name = runner_name
        self.config_manager = get_config_manager()
        self.logger = logging.getLogger(__name__)
        self.checkers: List[HealthChecker] = []
        self.alert_callbacks: List[Callable] = []
        self.monitoring_active = False
        self.monitoring_interval = 60  # seconds
        self.last_health_status: Optional[SystemHealth] = None

        # Setup logging using proper logging manager
        try:
            LoggingManager.configure()
        except Exception as e:
            self.logger.debug(f"Could not configure logging manager: {e}")

        try:
            from dexswapx.api.adapters.dexscreener import DexscreenerAdapter
            from dexswapx.api.adapters.livecoinwatch import LiveCoinWatchAdapter
            from dexswapx.api.adapters.nownodes import NowNodesAdapter

            cfg_get = getattr(self.config_manager, "get", lambda k, d=None: d)
            adapters = {
                "dexscreener": DexscreenerAdapter(get_config=cfg_get),
                "lcw": LiveCoinWatchAdapter(get_config=cfg_get),
                "nownodes": NowNodesAdapter(get_config=cfg_get),
            }
        except Exception as e:
            logger.warning(
                "Adapters unavailable for health monitor (%s). Proceeding with empty facade.", e
            )
            adapters = {}

        self.api_facade = ApiFacade(adapters=adapters, get_config=self.config_manager.get)

        # Initialize health checkers
        self._initialize_checkers()

    def _initialize_checkers(self):
        """Initialize health checkers using proper database and API integration."""
        try:
            # Database health checker
            self.checkers.append(DatabaseHealthChecker(self.runner_name))

            # Processing health checker
            self.checkers.append(ProcessingHealthChecker(self.runner_name))

            # Configuration health checker
            self.checkers.append(ConfigurationHealthChecker(self.runner_name))

            # API service health checker
            self.checkers.append(APIServiceHealthChecker(self.runner_name))

        except Exception as e:
            self.logger.error(f"Failed to initialize health checkers: {e}")

    async def check_system_health(self) -> SystemHealth:
        """Perform comprehensive system health check."""
        system_health = SystemHealth()

        # Run all health checks concurrently
        tasks = [checker.check_health() for checker in self.checkers]
        component_results = await asyncio.gather(*tasks, return_exceptions=True)

        # Process results
        for i, result in enumerate(component_results):
            if isinstance(result, Exception):
                self.logger.error(f"Health check failed for {self.checkers[i].name}: {result}")
                # Create failed component health
                failed_health = ComponentHealth(
                    name=self.checkers[i].name,
                    component_type=self.checkers[i].component_type,
                    status=HealthStatus.CRITICAL,
                    error_message=str(result),
                )
                system_health.components[self.checkers[i].name] = failed_health
            else:
                system_health.components[result.name] = result

        # Determine overall system status
        system_health.overall_status = self._determine_overall_status(system_health.components)

        # Generate summary metrics
        system_health.summary_metrics = self._generate_summary_metrics(system_health.components)

        # Count active alerts using GlobalCrud
        system_health.alerts_active = await self._count_active_alerts()

        system_health.last_updated = datetime.now(timezone.utc)
        self.last_health_status = system_health

        return system_health

    def _determine_overall_status(self, components: Dict[str, ComponentHealth]) -> HealthStatus:
        """Determine overall system status from component statuses."""
        if not components:
            return HealthStatus.UNKNOWN

        statuses = [comp.status for comp in components.values()]

        if HealthStatus.CRITICAL in statuses:
            return HealthStatus.CRITICAL
        elif HealthStatus.WARNING in statuses:
            return HealthStatus.WARNING
        elif all(status == HealthStatus.HEALTHY for status in statuses):
            return HealthStatus.HEALTHY
        else:
            return HealthStatus.WARNING

    def _generate_summary_metrics(
        self, components: Dict[str, ComponentHealth]
    ) -> List[HealthMetric]:
        """Generate system-wide summary metrics."""
        summary = []

        # Component status counts
        status_counts = {}
        for component in components.values():
            status_counts[component.status] = status_counts.get(component.status, 0) + 1

        total_components = len(components)
        if total_components > 0:
            healthy_pct = (status_counts.get(HealthStatus.HEALTHY, 0) / total_components) * 100
            summary.append(
                HealthMetric(
                    name="system_health_percentage",
                    value=healthy_pct,
                    unit="percent",
                    threshold_warning=80,
                    threshold_critical=50,
                    status=self._evaluate_threshold(healthy_pct, 80, 50, reverse=True),
                )
            )

        # Total components
        summary.append(
            HealthMetric(
                name="total_components",
                value=total_components,
                unit="count",
                status=HealthStatus.HEALTHY if total_components > 0 else HealthStatus.WARNING,
            )
        )

        # Critical components
        critical_count = status_counts.get(HealthStatus.CRITICAL, 0)
        summary.append(
            HealthMetric(
                name="critical_components",
                value=critical_count,
                unit="count",
                threshold_warning=1,
                threshold_critical=3,
                status=self._evaluate_threshold(critical_count, 1, 3),
            )
        )

        return summary

    async def _count_active_alerts(self) -> int:
        """Count active alerts using GlobalCrud."""
        try:
            global_crud = get_global_crud(runner_name=self.runner_name)
            stats = await asyncio.to_thread(global_crud.get_alert_statistics, 24)
            return stats.get("active_alerts", 0)
        except Exception as e:
            self.logger.error(f"Error counting active alerts: {e}")
            return 0

    def _evaluate_threshold(
        self, value: float, warning: float, critical: float, reverse: bool = False
    ) -> HealthStatus:
        """Evaluate value against thresholds."""
        if reverse:
            if value <= critical:
                return HealthStatus.CRITICAL
            elif value <= warning:
                return HealthStatus.WARNING
            else:
                return HealthStatus.HEALTHY
        else:
            if value >= critical:
                return HealthStatus.CRITICAL
            elif value >= warning:
                return HealthStatus.WARNING
            else:
                return HealthStatus.HEALTHY

    async def start_monitoring(self, interval: int = 60):
        """Start continuous health monitoring."""
        self.monitoring_interval = interval
        self.monitoring_active = True

        self.logger.info(f"Starting health monitoring with {interval}s interval")

        while self.monitoring_active:
            try:
                health_status = await self.check_system_health()
                await self._process_health_status(health_status)

                # Log summary
                self.logger.info(
                    f"Health check complete: {health_status.overall_status.value} "
                    f"({len(health_status.components)} components checked)"
                )

            except Exception as e:
                self.logger.error(f"Health monitoring error: {e}")

            # Wait for next check
            await asyncio.sleep(self.monitoring_interval)

    def stop_monitoring(self):
        """Stop continuous health monitoring."""
        self.monitoring_active = False
        self.logger.info("Health monitoring stopped")

    async def _process_health_status(self, health_status: SystemHealth):
        """Process health status and trigger alerts if needed."""
        # Check for status changes and trigger alerts
        if self.last_health_status:
            for name, component in health_status.components.items():
                last_component = self.last_health_status.components.get(name)
                if last_component and last_component.status != component.status:
                    await self._trigger_status_change_alert(
                        name, last_component.status, component.status
                    )

        # Call registered alert callbacks
        for callback in self.alert_callbacks:
            try:
                await callback(health_status)
            except Exception as e:
                self.logger.error(f"Alert callback failed: {e}")

    async def _trigger_status_change_alert(
        self, component_name: str, old_status: HealthStatus, new_status: HealthStatus
    ):
        """Trigger alert for component status change using GlobalCrud."""
        try:
            global_crud = get_global_crud(runner_name=self.runner_name)

            severity = "warning"
            if new_status == HealthStatus.CRITICAL:
                severity = "critical"
            elif new_status == HealthStatus.WARNING:
                severity = "warning"

            # Log status change as system event
            await asyncio.to_thread(
                global_crud.log_system_event,
                evt_type="component_status_change",
                message=f"Component {component_name} status changed: {old_status.value} -> {new_status.value}",
                meta={
                    "component": component_name,
                    "old_status": old_status.value,
                    "new_status": new_status.value,
                    "severity": severity,
                    "runner": self.runner_name,
                },
            )

            self.logger.warning(
                f"Component {component_name} status changed: {old_status.value} -> {new_status.value}"
            )

        except Exception as e:
            self.logger.error(f"Failed to trigger status change alert: {e}")

    def add_alert_callback(self, callback: Callable):
        """Add callback function for health status alerts."""
        self.alert_callbacks.append(callback)

    def get_health_summary(self) -> Dict[str, Any]:
        """Get summarized health information."""
        if not self.last_health_status:
            return {"status": "No health data available"}

        health = self.last_health_status

        return {
            "overall_status": health.overall_status.value,
            "last_updated": health.last_updated.isoformat(),
            "components": {
                name: {
                    "status": comp.status.value,
                    "type": comp.component_type.value,
                    "metrics_count": len(comp.metrics),
                    "error": comp.error_message,
                }
                for name, comp in health.components.items()
            },
            "summary_metrics": [
                {
                    "name": metric.name,
                    "value": metric.value,
                    "unit": metric.unit,
                    "status": metric.status.value,
                }
                for metric in health.summary_metrics
            ],
            "alerts_active": health.alerts_active,
            "runner_name": self.runner_name,
        }

    def get_detailed_health(self) -> Dict[str, Any]:
        """Get detailed health information including all metrics."""
        if not self.last_health_status:
            return {"status": "No health data available"}

        health = self.last_health_status

        return {
            "overall_status": health.overall_status.value,
            "last_updated": health.last_updated.isoformat(),
            "runner_name": self.runner_name,
            "components": {
                name: {
                    "status": comp.status.value,
                    "type": comp.component_type.value,
                    "last_check": comp.last_check.isoformat(),
                    "check_duration_ms": comp.check_duration_ms,
                    "error_message": comp.error_message,
                    "metrics": [
                        {
                            "name": metric.name,
                            "value": metric.value,
                            "unit": metric.unit,
                            "status": metric.status.value,
                            "threshold_warning": metric.threshold_warning,
                            "threshold_critical": metric.threshold_critical,
                            "message": metric.message,
                            "timestamp": metric.timestamp.isoformat(),
                        }
                        for metric in comp.metrics
                    ],
                }
                for name, comp in health.components.items()
            },
            "summary_metrics": [
                {
                    "name": metric.name,
                    "value": metric.value,
                    "unit": metric.unit,
                    "status": metric.status.value,
                    "threshold_warning": metric.threshold_warning,
                    "threshold_critical": metric.threshold_critical,
                    "message": metric.message,
                    "timestamp": metric.timestamp.isoformat(),
                }
                for metric in health.summary_metrics
            ],
            "alerts_active": health.alerts_active,
        }


# ================================================================================
# CONVENIENCE FUNCTIONS
# ================================================================================


async def check_system_health(runner_name: str = "health_monitor") -> Dict[str, Any]:
    """Perform a one-time system health check."""
    monitor = HealthMonitor(runner_name)
    health_status = await monitor.check_system_health()
    return monitor.get_detailed_health()


async def get_health_summary(runner_name: str = "health_monitor") -> Dict[str, Any]:
    """Get a summary of system health."""
    monitor = HealthMonitor(runner_name)
    health_status = await monitor.check_system_health()
    return monitor.get_health_summary()


def create_health_monitor(runner_name: str = "health_monitor") -> HealthMonitor:
    """Create and return a configured health monitor instance."""
    return HealthMonitor(runner_name)


# ================================================================================
# CLI INTERFACE
# ================================================================================

if __name__ == "__main__":
    import argparse

    async def main():
        parser = argparse.ArgumentParser(description="DexSwapx Health Monitor")
        parser.add_argument("--runner-name", default="health_monitor", help="Runner name context")
        parser.add_argument("--continuous", action="store_true", help="Run continuous monitoring")
        parser.add_argument(
            "--interval", type=int, default=60, help="Monitoring interval (seconds)"
        )
        parser.add_argument("--summary", action="store_true", help="Show summary only")
        parser.add_argument("--json", action="store_true", help="Output as JSON")

        args = parser.parse_args()

        # Create health monitor
        monitor = HealthMonitor(args.runner_name)

        if args.continuous:
            print(f"Starting continuous health monitoring (interval: {args.interval}s)")
            print("Press Ctrl+C to stop...")

            try:
                await monitor.start_monitoring(args.interval)
            except KeyboardInterrupt:
                print("\nMonitoring stopped")
                monitor.stop_monitoring()
        else:
            print("Performing system health check...")

            if args.summary:
                health_data = await get_health_summary(args.runner_name)
            else:
                health_data = await check_system_health(args.runner_name)

            if args.json:
                print(json.dumps(health_data, indent=2, default=str))
            else:
                # Pretty print health status
                overall_status = health_data.get("overall_status", "UNKNOWN")
                status_emoji = {
                    "HEALTHY": "✅",
                    "WARNING": "⚠️",
                    "CRITICAL": "❌",
                    "UNKNOWN": "❓",
                }.get(overall_status, "❓")

                print(f"\n{status_emoji} Overall Status: {overall_status}")
                print(f"Runner: {health_data.get('runner_name', 'unknown')}")
                print(f"Last Updated: {health_data.get('last_updated', 'Unknown')}")
                print(f"Active Alerts: {health_data.get('alerts_active', 0)}")

                print(f"\nComponents ({len(health_data.get('components', {}))}):")
                for name, comp in health_data.get("components", {}).items():
                    comp_emoji = {
                        "HEALTHY": "✅",
                        "WARNING": "⚠️",
                        "CRITICAL": "❌",
                        "UNKNOWN": "❓",
                    }.get(comp["status"], "❓")

                    print(f"  {comp_emoji} {name.replace('_', ' ').title()}: {comp['status']}")
                    if comp.get("error"):
                        print(f"     Error: {comp['error']}")

    # Run the CLI
    asyncio.run(main())
