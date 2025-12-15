#!/usr/bin/env python3
"""
Monitoring and performance entities for DexSwapX.
Contains PerformanceMetric, AlertRule, AlertHistory, and PerformanceTracker.
"""

from dataclasses import dataclass, field
from datetime import datetime, timezone, timedelta
from decimal import Decimal
from typing import Any, Dict, List, Optional

from dexswapx.entities.base import BaseEntity
from dexswapx.entities.enums import AlertRuleType, AlertStatus


@dataclass
class PerformanceMetric(BaseEntity):
    """Performance metric entity matching DDL."""
    
    PmKey: Optional[int] = None
    PmOperation: str = ""
    PmExecutionTimeMs: int = 0
    PmMemoryUsageMb: Optional[Decimal] = None
    PmCpuUsagePercent: Optional[Decimal] = None
    PmRowsProcessed: Optional[int] = None
    PmCacheHitRate: Optional[Decimal] = None
    PmDatabaseConnections: Optional[int] = None
    PmApiRequestsCount: Optional[int] = None
    PmErrorCount: int = 0
    PmSuccessRate: Decimal = Decimal("100.00")
    PmAdditionalData: Optional[Dict[str, Any]] = None
    PmTimestamp: Optional[datetime] = field(default_factory=lambda: datetime.now(timezone.utc))

    def is_slow_operation(self, threshold_ms: int = 5000) -> bool:
        """Check if operation execution time exceeds threshold."""
        return self.PmExecutionTimeMs > threshold_ms

    def has_errors(self) -> bool:
        """Check if operation had errors."""
        return self.PmErrorCount > 0

    def get_efficiency_score(self) -> Decimal:
        """Calculate efficiency score (0-100, higher is better)."""
        if self.PmExecutionTimeMs == 0:
            return Decimal("100")

        # Base score from success rate
        score = self.PmSuccessRate

        # Adjust based on execution time (penalize slow operations)
        if self.PmExecutionTimeMs > 10000:  # > 10 seconds
            score *= Decimal("0.5")
        elif self.PmExecutionTimeMs > 5000:  # > 5 seconds
            score *= Decimal("0.7")
        elif self.PmExecutionTimeMs > 1000:  # > 1 second
            score *= Decimal("0.9")

        # Adjust based on cache hit rate
        if self.PmCacheHitRate and self.PmCacheHitRate < 50:
            score *= Decimal("0.8")

        return min(score, Decimal("100"))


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


# Export monitoring classes
__all__ = [
    'PerformanceMetric',
    'AlertRule',
    'AlertHistory'
]