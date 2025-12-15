#!/usr/bin/env python3
from __future__ import annotations
"""
================================================================================
DexSwapX Alert Management System - CLEAN VERSION
================================================================================
Pure business logic for alert management. All database operations delegated
to GlobalCrud for proper separation of concerns.

Author: DexSwapX Team
Version: 4.0.0
License: MIT
================================================================================ 
"""

import asyncio
import logging
import threading
import time
from datetime import datetime, timezone, timedelta
from decimal import Decimal
from dataclasses import dataclass, field
from typing import Any, Dict, List, Optional, Union, Callable

# FIXED: Proper database integration - no direct SQL in this file
from dexswapx.database.factory import get_global_crud
from dexswapx.database.config import get_config_manager

# Third-party imports with fallbacks
try:
    import requests
    REQUESTS_AVAILABLE = True
except ImportError:
    REQUESTS_AVAILABLE = False

try:
    import aiohttp
    AIOHTTP_AVAILABLE = True
except ImportError:
    AIOHTTP_AVAILABLE = False

try:
    from dexswapx.entities.base import BaseEntity
    from dexswapx.entities.enums import AlertRuleType, AlertStatus
    from dexswapx.utils.formatters import safe_json_serialize
except ImportError as e:
    logging.getLogger(__name__).warning("Using local alert fallbacks due to import error: %s", e)
    
    # Minimal fallback classes
    class BaseEntity:
        pass
    
    class AlertRuleType:
        THRESHOLD = "threshold"
        CHANGE_DETECTION = "change_detection"
        PATTERN_MATCHING = "pattern_matching"
    
    class AlertStatus:
        ACTIVE = "active"
        ACKNOWLEDGED = "acknowledged"
        RESOLVED = "resolved"
        FALSE_POSITIVE = "false_positive"
    
    def safe_json_serialize(obj):
        import json
        try:
            if isinstance(obj, (datetime, Decimal)):
                return str(obj)
            return json.dumps(obj, default=str)
        except:
            return "{}"

# ===============================================================================
# UTILITY FUNCTIONS
# ===============================================================================

def setup_logging(name: str, level: str = "INFO") -> logging.Logger:
    """Setup basic logging."""
    logger = logging.getLogger(name)
    if not any(isinstance(h, logging.StreamHandler) for h in logger.handlers):
        handler = logging.StreamHandler()
        formatter = logging.Formatter('%(asctime)s - %(name)s - %(levelname)s - %(message)s')
        handler.setFormatter(formatter)
        logger.addHandler(handler)
    logger.setLevel(getattr(logging, level.upper(), logging.INFO))
    return logger

def calculate_percentile(values: List[float], percentile: float) -> float:
    """Calculate percentile from a list of values."""
    if not values:
        return 0.0
    
    sorted_values = sorted(values)
    k = (len(sorted_values) - 1) * percentile / 100
    f = int(k)
    c = f + 1
    
    if c >= len(sorted_values):
        return sorted_values[-1]
    
    return sorted_values[f] + (k - f) * (sorted_values[c] - sorted_values[f])

# ================================================================================
# DATA STRUCTURES AND MODELS
# ================================================================================

@dataclass
class AlertRule(BaseEntity):
    """Alert rule configuration matching DDL."""
    
    ArKey: Optional[int] = None
    ArRuleName: str = ""
    ArDescription: Optional[str] = None
    ArRuleType: AlertRuleType = AlertRuleType.THRESHOLD
    ArMetricName: str = ""
    ArThresholdValue: Optional[Decimal] = None
    ArComparisonOperator: Optional[str] = None  # >, <, >=, <=, =, !=
    ArChangePercentage: Optional[Decimal] = None
    ArChangeTimeframeMinutes: Optional[int] = None
    ArPoolFilter: Optional[Dict[str, Any]] = None
    ArTokenFilter: Optional[Dict[str, Any]] = None
    ArIsActive: bool = True
    ArCooldownMinutes: int = 60
    ArMaxAlertsPerDay: int = 10
    ArActions: Dict[str, Any] = field(default_factory=dict)
    ArLastTriggeredAt: Optional[datetime] = None
    ArTriggerCount: int = 0
    ArCreatedAt: Optional[datetime] = field(default_factory=lambda: datetime.now(timezone.utc))
    ArUpdatedAt: Optional[datetime] = field(default_factory=lambda: datetime.now(timezone.utc))

    def can_trigger(self) -> bool:
        """Check if alert rule can be triggered (not in cooldown)."""
        if not self.ArIsActive:
            return False

        if not self.ArLastTriggeredAt:
            return True

        time_diff = datetime.now(timezone.utc) - self.ArLastTriggeredAt
        return time_diff.total_seconds() / 60 > self.ArCooldownMinutes

    def trigger(self):
        """Mark alert rule as triggered."""
        self.ArLastTriggeredAt = datetime.now(timezone.utc)
        self.ArTriggerCount += 1

@dataclass
class AlertHistory(BaseEntity):
    """Alert history entry matching DDL."""
    
    AhKey: Optional[int] = None
    AhRuleID: int = 0
    AhPoKey: Optional[int] = None
    AhTkKey: Optional[int] = None
    AhAlertTitle: str = ""
    AhAlertMessage: str = ""
    AhSeverity: str = "medium"  # low, medium, high, critical
    AhTriggerValue: Optional[Decimal] = None
    AhPreviousValue: Optional[Decimal] = None
    AhThresholdValue: Optional[Decimal] = None
    AhAlertData: Optional[Dict[str, Any]] = None
    AhStatus: AlertStatus = AlertStatus.ACTIVE
    AhResponseTime: Optional[Decimal] = None
    AhCreatedAt: Optional[datetime] = field(default_factory=lambda: datetime.now(timezone.utc))
    AhResolvedAt: Optional[datetime] = None

    def acknowledge(self):
        """Acknowledge the alert."""
        self.AhStatus = AlertStatus.ACKNOWLEDGED

    def resolve(self, response_time: Optional[float] = None):
        """Resolve the alert."""
        self.AhStatus = AlertStatus.RESOLVED
        self.AhResolvedAt = datetime.now(timezone.utc)
        if response_time:
            self.AhResponseTime = Decimal(str(response_time))

    def mark_false_positive(self):
        """Mark alert as false positive."""
        self.AhStatus = AlertStatus.FALSE_POSITIVE
        self.AhResolvedAt = datetime.now(timezone.utc)

# ================================================================================
# ALARM MANAGER CLASS (Business Logic Only)
# ================================================================================
class AlarmManager:
    """
    Alarm manager for system alarms - pure business logic.
    All database operations delegated to GlobalCrud.
    """

    def __init__(self, runner_name: str = "alert_manager", logger: Optional[logging.Logger] = None):
        """Initialize alarm manager with proper database integration."""
        self.runner_name = runner_name
        self.global_crud = get_global_crud(runner_name=runner_name)
        self.logger = logger or logging.getLogger(__name__)

    def raise_alarm(
        self,
        *,
        title: str,
        description: str,
        severity: str = "warning",
        pool_key: Optional[int] = None,
        token_key: Optional[int] = None,
        event_data: Optional[dict] = None,
    ) -> int:
        """Create a SystemEvent row with type='alarm'. Returns event key (or 0)."""
        try:
            meta_data = {
                "runner": self.runner_name,
                "pool_key": pool_key,
                "token_key": token_key,
                **(event_data or {})
            }
            
            return self.global_crud.log_system_event(
                evt_type="alarm",
                message=f"{title}: {description}",
                meta=meta_data
            )
        except Exception as e:
            self.logger.error(f"Failed to raise alarm: {e}")
            return 0

    def resolve_alarm(self, event_key: int, resolution_note: Optional[str] = None) -> int:
        """Update a SystemEvent to status='resolved'."""
        try:
            # Use the global_crud's underlying executor for this specific update
            sql = """
              UPDATE SystemEvents
                 SET SeStatus = 'resolved',
                     SeUpdatedAt = NOW(),
                     SeDataJson = JSON_SET(COALESCE(SeMeta,'{}'),
                                            '$.resolution_note', %s)
               WHERE SeKey = %s
            """
            return self.global_crud.e.execute_non_query(sql, (resolution_note or "", event_key))
        except Exception as e:
            self.logger.error(f"Failed to resolve alarm {event_key}: {e}")
            return 0


# ================================================================================
# ALERT MANAGER CLASS (Business Logic Only)
# ================================================================================
class AlertManager:
    """
    Alert management system for DexSwapX - pure business logic.
    All database operations delegated to GlobalCrud.
    """
    
    def __init__(self, runner_name: str = "alert_manager", logger: Optional[logging.Logger] = None):
        """Initialize alert manager with proper database integration."""
        self.runner_name = runner_name
        self.global_crud = get_global_crud(runner_name=runner_name)
        self.config_manager = get_config_manager()
        self.logger = logger or setup_logging(__name__)
        
        # Initialize alarm manager with same runner context
        self.alarms = AlarmManager(runner_name=runner_name, logger=self.logger)
      
        # Alert tracking
        self.alert_cache = {}
        self.evaluation_stats = {
            'rules_evaluated': 0,
            'alerts_triggered': 0,
            'alerts_delivered': 0,
            'delivery_failures': 0
        }
        
        # Background monitoring
        self.monitoring_thread = None
        self._stop_event = threading.Event()
        
        self.logger.info(f"Alert Manager initialized with runner: {self.runner_name}")

    # =================================================================
    # SYSTEM EVENTS CONVENIENCE METHODS
    # =================================================================
        
    def record_alarm_event(
        self,
        *,
        title: str,
        description: str,
        severity: str = "warning",
        pool_key: Optional[int] = None,
        token_key: Optional[int] = None,
        status: str = "active",
        event_data: Optional[dict] = None,
        notification_sent: bool = False,
        processing_time_ms: Optional[float] = None,
    ) -> int:
        """Record alarm event using global CRUD."""
        try:
            meta_data = {
                "runner": self.runner_name,
                "severity": severity,
                "status": status,
                "pool_key": pool_key,
                "token_key": token_key,
                "notification_sent": notification_sent,
                "processing_time_ms": processing_time_ms,
                **(event_data or {})
            }
            
            return self.global_crud.log_system_event(
                evt_type="alarm",
                message=f"{title}: {description}",
                meta=meta_data
            )
        except Exception as e:
            self.logger.error(f"Failed to record alarm event: {e}")
            return 0

    # =================================================================
    # THRESHOLD CHECKING METHODS
    # =================================================================
    
    def alarm_if_rate_low(self, operation: str, window_minutes: int, min_count: int) -> bool:
        """
        Check if operation rate is below threshold and raise alarm if needed.
        """
        try:
            count = self.global_crud.check_operation_rate(operation, window_minutes)
            
            if count < min_count:
                self.record_alarm_event(
                    title=f"Low activity: {operation}",
                    description=f"{self.runner_name}: {operation} count {count} in last {window_minutes}m (< {min_count})",
                    severity="warning",
                )
                return True
            return False
        except Exception as e:
            self.logger.error(f"Error checking rate for {operation}: {e}")
            return False

    def alarm_if_latency_high(self, operation: str, p95_ms: float) -> bool:
        """
        Check if operation latency (p95) is above threshold and raise alarm if needed.
        """
        try:
            durations = self.global_crud.get_operation_percentile(operation, limit=50)
            if not durations:
                return False

            p95 = calculate_percentile(durations, 95.0)
            
            if p95 > p95_ms:
                self.record_alarm_event(
                    title=f"High latency: {operation}",
                    description=f"{self.runner_name}: p95 {p95:.1f}ms > {p95_ms:.1f}ms",
                    severity="warning",
                )
                return True
            return False
        except Exception as e:
            self.logger.error(f"Error checking latency for {operation}: {e}")
            return False
    
    # =================================================================
    # ALERT RULE MANAGEMENT
    # =================================================================
    
    def trigger_rule(
        self,
        *,
        rule_id: int,
        title: str,
        message: str,
        severity: str = "medium",
        pool_key: Optional[int] = None,
        trigger_value: Optional[float] = None,
        previous_value: Optional[float] = None,
        threshold_value: Optional[float] = None,
        alert_data: Optional[dict] = None,
    ) -> None:
        """Trigger alert rule using GlobalCrud."""
        try:
            alert_meta = {"runner": self.runner_name, **(alert_data or {})}
            
            # Insert alert history record
            alert_id = self.global_crud.insert_alert_history(
                rule_id=rule_id,
                title=title,
                message=message,
                severity=severity,
                pool_key=pool_key,
                trigger_value=trigger_value,
                previous_value=previous_value,
                threshold_value=threshold_value,
                alert_data=alert_meta
            )
            
            # Update rule trigger count
            self.global_crud.update_alert_rule_trigger(rule_id=rule_id)
            
            self.logger.info(f"Alert triggered: {title} (ID: {alert_id})")
            
        except Exception as e:
            self.logger.error(f"Error triggering rule {rule_id}: {e}")
    
    def create_alert_rule(self, rule_data: Dict[str, Any]) -> Optional[AlertRule]:
        """Create a new alert rule using GlobalCrud."""
        try:
            rule_id = self.global_crud.insert_alert_rule(
                rule_name=rule_data.get('name', ''),
                description=rule_data.get('description'),
                rule_type=rule_data.get('rule_type', 'threshold'),
                metric_name=rule_data.get('metric_name', ''),
                threshold_value=Decimal(str(rule_data.get('threshold_value', 0))),
                comparison_operator=rule_data.get('comparison_operator', '>'),
                is_active=rule_data.get('is_active', True),
                cooldown_minutes=rule_data.get('cooldown_minutes', 60),
                actions=rule_data.get('actions', {})
            )
            
            if rule_id:
                rule = AlertRule(
                    ArKey=rule_id,
                    ArRuleName=rule_data.get('name', ''),
                    ArDescription=rule_data.get('description'),
                    ArRuleType=AlertRuleType(rule_data.get('rule_type', 'threshold')),
                    ArMetricName=rule_data.get('metric_name', ''),
                    ArThresholdValue=Decimal(str(rule_data.get('threshold_value', 0))),
                    ArComparisonOperator=rule_data.get('comparison_operator', '>'),
                    ArIsActive=rule_data.get('is_active', True),
                    ArCooldownMinutes=rule_data.get('cooldown_minutes', 60),
                    ArActions=rule_data.get('actions', {})
                )
                
                self.logger.info(f"Created alert rule: {rule.ArRuleName}")
                return rule
            else:
                self.logger.warning(f"Failed to save alert rule: {rule_data.get('name', 'unnamed')}")
                return None
                
        except Exception as e:
            self.logger.error(f"Error creating alert rule: {e}")
            return None
    
    @staticmethod
    def alarm_if_duplicate_ratio_high(
        global_crud,
        *,
        address: str,
        inserted: int,
        duplicates: int,
        threshold: float = 0.50,
        min_events: int = 50,
        runner_name: Optional[str] = None,
    ) -> None:
        """
        Static method to raise alarm if duplicates dominate attempts.
        Uses GlobalCrud for database operations.
        """
        total = inserted + duplicates
        if total < max(1, int(min_events)):
            return
    
        ratio = duplicates / total
        if ratio < float(threshold):
            return
    
        desc = (
            f"High duplicate ratio on PairTransactionsLogs insert | "
            f"addr={address} dup_ratio={ratio:.2%} inserted={inserted} "
            f"duplicates={duplicates} total={total}"
        )
        try:
            meta_data = {
                "address": address,
                "inserted": inserted,
                "duplicates": duplicates,
                "dup_ratio": ratio,
                "runner_name": runner_name or "unknown"
            }
            
            global_crud.log_system_event(
                evt_type="dup_ratio_high",
                message=desc,
                meta=meta_data
            )
            
        except Exception as e:
            logger = logging.getLogger(__name__)
            logger.warning(f"Alarm emit failed: {e}")

    # =================================================================
    # ALERT EVALUATION
    # =================================================================

    async def evaluate_alert_rules(self) -> List[AlertHistory]:
        """Evaluate all active alert rules using GlobalCrud."""
        triggered_alerts = []
        
        try:
            # Get active alert rules using GlobalCrud
            rule_data = self.global_crud.get_alert_rules(active_only=True)
            
            rules = []
            for row in rule_data:
                rule = AlertRule(
                    ArKey=row['ArKey'],
                    ArRuleName=row['ArRuleName'],
                    ArDescription=row.get('ArDescription'),
                    ArRuleType=AlertRuleType(row.get('ArRuleType', 'threshold')),
                    ArMetricName=row['ArMetricName'],
                    ArThresholdValue=row.get('ArThresholdValue'),
                    ArComparisonOperator=row.get('ArComparisonOperator', '>'),
                    ArIsActive=row['ArIsActive'],
                    ArCooldownMinutes=row.get('ArCooldownMinutes', 60),
                    ArActions=row.get('ArActions', {}),
                    ArLastTriggeredAt=row.get('ArLastTriggeredAt'),
                    ArTriggerCount=row.get('ArTriggerCount', 0)
                )
                rules.append(rule)
            
            for rule in rules:
                try:
                    # Basic threshold evaluation
                    alert = await self._evaluate_rule(rule)
                    if alert:
                        triggered_alerts.append(alert)
                        
                except Exception as e:
                    self.logger.error(f"Error evaluating rule {rule.ArRuleName}: {e}")
                    
            self.evaluation_stats['rules_evaluated'] = len(rules)
            self.evaluation_stats['alerts_triggered'] = len(triggered_alerts)
            
        except Exception as e:
            self.logger.error(f"Error in alert evaluation: {e}")
        
        return triggered_alerts

    async def _evaluate_rule(self, rule: AlertRule) -> Optional[AlertHistory]:
        """Evaluate a single alert rule."""
        if not rule.can_trigger():
            return None
        
        try:
            # Get current metric value using GlobalCrud
            current_value = self.global_crud.get_metric_value(rule.ArMetricName)
            
            if current_value is None:
                return None
            
            # Simple threshold comparison
            triggered = False
            threshold = float(rule.ArThresholdValue or 0)
            
            if rule.ArComparisonOperator == '>':
                triggered = current_value > threshold
            elif rule.ArComparisonOperator == '<':
                triggered = current_value < threshold
            elif rule.ArComparisonOperator == '>=':
                triggered = current_value >= threshold
            elif rule.ArComparisonOperator == '<=':
                triggered = current_value <= threshold
            elif rule.ArComparisonOperator == '=':
                triggered = abs(current_value - threshold) < 0.001
            elif rule.ArComparisonOperator == '!=':
                triggered = abs(current_value - threshold) >= 0.001
            
            if triggered:
                rule.trigger()
                
                # Create alert
                alert = AlertHistory(
                    AhRuleID=rule.ArKey or 0,
                    AhAlertTitle=f"Alert: {rule.ArRuleName}",
                    AhAlertMessage=f"{rule.ArMetricName} is {current_value} (threshold: {threshold})",
                    AhSeverity="medium",
                    AhTriggerValue=Decimal(str(current_value)),
                    AhThresholdValue=rule.ArThresholdValue,
                    AhStatus=AlertStatus.ACTIVE
                )
                
                # Save alert using GlobalCrud
                alert_id = self.global_crud.insert_alert_history(
                    rule_id=rule.ArKey or 0,
                    title=alert.AhAlertTitle,
                    message=alert.AhAlertMessage,
                    severity=alert.AhSeverity,
                    trigger_value=float(current_value),
                    threshold_value=float(threshold),
                    alert_data={"evaluation_time": datetime.now(timezone.utc).isoformat()}
                )
                
                if alert_id:
                    alert.AhKey = alert_id
                
                # Update rule trigger count
                self.global_crud.update_alert_rule_trigger(rule_id=rule.ArKey or 0)
                
                self.logger.warning(f"Alert triggered: {alert.AhAlertTitle}")
                return alert
            
        except Exception as e:
            self.logger.error(f"Error evaluating rule {rule.ArRuleName}: {e}")
        
        return None

    # =================================================================
    # STATISTICS AND REPORTING
    # =================================================================

    def get_alert_statistics(self) -> Dict[str, Any]:
        """Get alert system statistics using GlobalCrud."""
        try:
            stats = self.global_crud.get_alert_statistics(hours_back=24)
            stats['evaluation_stats'] = self.evaluation_stats.copy()
            return stats
        except Exception as e:
            self.logger.error(f"Error getting alert statistics: {e}")
            return {'error': str(e)}

    def get_system_health_summary(self) -> Dict[str, Any]:
        """Get system health summary using GlobalCrud."""
        try:
            return self.global_crud.get_system_health_metrics()
        except Exception as e:
            self.logger.error(f"Error getting system health: {e}")
            return {'error': str(e)}

    # =================================================================
    # BACKGROUND MONITORING
    # =================================================================

    def start_monitoring(self, interval_seconds: int = 300):
        """Start background alert monitoring."""
        if self.monitoring_thread and self.monitoring_thread.is_alive():
            self.logger.warning("Alert monitoring already running")
            return
        
        def monitoring_loop():
            self.logger.info(f"Starting alert monitoring (interval: {interval_seconds}s)")
            
            while not self._stop_event.wait(interval_seconds):
                try:
                    # Run alert evaluation
                    loop = asyncio.new_event_loop()
                    asyncio.set_event_loop(loop)
                    triggered_alerts = loop.run_until_complete(self.evaluate_alert_rules())
                    loop.close()
                    
                    if triggered_alerts:
                        self.logger.info(f"Triggered {len(triggered_alerts)} alerts")
                    
                except Exception as e:
                    self.logger.error(f"Error in alert monitoring loop: {e}")
        
        self.monitoring_thread = threading.Thread(target=monitoring_loop, daemon=True)
        self.monitoring_thread.start()
        self.logger.info("Alert monitoring started")

    def stop_monitoring(self):
        """Stop background alert monitoring."""
        if self.monitoring_thread and self.monitoring_thread.is_alive():
            self.logger.info("Stopping alert monitoring...")
            self._stop_event.set()
            self.monitoring_thread.join(timeout=10)
            self.logger.info("Alert monitoring stopped")

    def cleanup(self):
        """Clean up alert manager resources."""
        self.stop_monitoring()
        self.logger.info("Alert Manager cleaned up")


# ================================================================================
# FACTORY FUNCTIONS
# ================================================================================

def create_alert_manager(runner_name: str = "alert_manager") -> AlertManager:
    """Factory function to create a configured alert manager."""
    logger = setup_logging(__name__)
    manager = AlertManager(runner_name=runner_name, logger=logger)
    logger.info(f"Alert manager created for runner: {runner_name}")
    return manager

def evaluate_alerts_for_run(
    *,
    global_crud,
    run_id: str,
    runner: str,
    totals: Dict[str, Any],
    errors: Dict[str, Any],
    started_at: datetime,
    finished_at: datetime,
) -> None:
    """
    Convenience function for evaluating alerts after a run completes.
    Uses GlobalCrud for all database operations.
    """
    try:
        # Get thresholds from config
        config_manager = get_config_manager()
        max_error_rate = float(config_manager.get_system_config("ALERT_MAX_ERROR_RATE", "0.05"))
        max_duration_ms = int(config_manager.get_system_config("ALERT_MAX_DURATION_MS", "300000"))
        
        tokens = max(1, int(totals.get("tokens", 0)))
        error_rate = min(1.0, len(errors)/tokens)

        if error_rate > max_error_rate:
            global_crud.log_system_event(
                evt_type="high_error_rate",
                message=f"Error rate {error_rate:.2%} exceeded {max_error_rate:.2%}",
                meta={
                    "tokens": tokens, 
                    "errors": len(errors),
                    "run_id": run_id,
                    "runner": runner
                }
            )

        duration_ms = int((finished_at - started_at).total_seconds() * 1000)
        if duration_ms > max_duration_ms:
            global_crud.log_system_event(
                evt_type="slow_run",
                message=f"Run duration {duration_ms}ms exceeded {max_duration_ms}ms",
                meta={
                    "duration_ms": duration_ms,
                    "run_id": run_id,
                    "runner": runner
                }
            )
            
    except Exception as e:
        logger = logging.getLogger(__name__)
        logger.error(f"Error evaluating alerts for run {run_id}: {e}")


# ================================================================================
# EXAMPLE USAGE
# ================================================================================

if __name__ == "__main__":
    # Example usage of the alert system
    import asyncio
    
    async def example_usage():
        # Create alert manager
        manager = create_alert_manager("example_runner")
        
        # Create a test alert rule
        rule_data = {
            'name': 'High TVL Test Alert',
            'description': 'Test alert for high TVL pools',
            'rule_type': 'threshold',
            'metric_name': 'avg_pool_tvl',
            'threshold_value': 1000000,
            'comparison_operator': '>',
            'actions': {'email': False, 'slack': False, 'webhook': False}
        }
        
        rule = manager.create_alert_rule(rule_data)
        if rule:
            print(f"Created test rule: {rule.ArRuleName}")
        
        # Evaluate alert rules
        alerts = await manager.evaluate_alert_rules()
        print(f"Triggered {len(alerts)} alerts")
        
        # Get statistics
        stats = manager.get_alert_statistics()
        print("Alert Statistics:", safe_json_serialize(stats))
        
        # Clean up
        manager.cleanup()
    
    # Run example
    asyncio.run(example_usage())