#!/usr/bin/env python3
"""
System entities for DexSwapX.
Contains SystemEvent, ErrorLog, and SystemConfig models.
"""

import json
import re
import uuid
from dataclasses import dataclass, field
from datetime import datetime, timezone
from decimal import Decimal
from typing import Any, Dict, List, Optional, Union

from dexswapx.entities.base import BaseEntity
from dexswapx.entities.enums import ErrorSeverity, ErrorType, EventType


@dataclass
class SystemEvent(BaseEntity):
    """System event for logging and monitoring matching DDL."""

    SeKey: Optional[int] = None
    SeEventType: EventType = EventType.SYSTEM_MAINTENANCE
    SeTitle: str = ""
    SeDescription: str = ""
    SeDataJson: Optional[Dict[str, Any]] = None
    SeSeverity: str = "info"  # info, warning, error, critical
    SeStatus: str = "active"  # active, resolved, ignored
    SeNotificationSent: bool = False
    SeProcessingTimeMs: Optional[Decimal] = None
    SeCreatedAt: Optional[datetime] = field(default_factory=lambda: datetime.now(timezone.utc))
    SeResolvedAt: Optional[datetime] = None
    SeResolutionMessage: str = ""
    SeRunnerName: str = ""

    def resolve(self, resolution_note: Optional[str] = None):
        """Mark event as resolved."""
        self.SeStatus = "resolved"
        self.SeResolvedAt = datetime.now(timezone.utc)
        if resolution_note:
            if not self.SeEventData:
                self.SeEventData = {}
            self.SeEventData["resolution_note"] = resolution_note

    def is_critical(self) -> bool:
        """Check if event is critical severity."""
        return self.SeSeverity == "critical"


@dataclass
class ErrorLog(BaseEntity):
    """Error logging entity matching DDL."""

    ElKey: Optional[int] = None
    ElErrorId: str = field(default_factory=lambda: str(uuid.uuid4())[:8])
    ElErrorType: ErrorType = ErrorType.SYSTEM_ERROR
    ElSeverity: ErrorSeverity = ErrorSeverity.MEDIUM
    ElSource: str = ""
    ElMessage: str = ""
    ElStackTrace: Optional[str] = None
    ElErrorData: Optional[Dict[str, Any]] = None
    ElContext: Optional[Dict[str, Any]] = None
    ElOccurrenceCount: int = 1
    ElFirstOccurredAt: Optional[datetime] = field(
        default_factory=lambda: datetime.now(timezone.utc)
    )
    ElLastOccurredAt: Optional[datetime] = field(default_factory=lambda: datetime.now(timezone.utc))
    ElIsResolved: bool = False
    ElResolvedAt: Optional[datetime] = None
    ElResolvedBy: Optional[str] = None
    ElResolutionNotes: Optional[str] = None
    ElAutoResolved: bool = False

    def increment_occurrence(self):
        """Increment occurrence count and update timestamp."""
        self.ElOccurrenceCount += 1
        self.ElLastOccurredAt = datetime.now(timezone.utc)

    def resolve(self, resolved_by: str, notes: Optional[str] = None):
        """Mark error as resolved."""
        self.ElIsResolved = True
        self.ElResolvedAt = datetime.now(timezone.utc)
        self.ElResolvedBy = resolved_by
        if notes:
            self.ElResolutionNotes = notes

    def is_frequent(self, threshold: int = 10) -> bool:
        """Check if error occurs frequently."""
        return self.ElOccurrenceCount >= threshold


@dataclass
class SystemConfig(BaseEntity):
    """System configuration entry matching DDL."""

    ScKey: Optional[int] = None
    ScConfigKey: str = ""
    ScConfigValue: str = ""
    ScConfigType: str = "string"  # string, number, boolean, json
    ScDescription: Optional[str] = None
    ScIsSecret: bool = False
    ScEnvironment: str = "production"
    ScValidationRule: Optional[str] = None
    ScLastModifiedBy: Optional[str] = None
    ScCreatedAt: Optional[datetime] = field(default_factory=lambda: datetime.now(timezone.utc))
    ScUpdatedAt: Optional[datetime] = field(default_factory=lambda: datetime.now(timezone.utc))

    def get_typed_value(self) -> Union[str, int, float, bool, Dict, List]:
        """Get configuration value with proper type casting."""
        if self.ScConfigType == "number":
            try:
                return (
                    float(self.ScConfigValue)
                    if "." in self.ScConfigValue
                    else int(self.ScConfigValue)
                )
            except ValueError:
                return 0
        elif self.ScConfigType == "boolean":
            return self.ScConfigValue.lower() in ("true", "1", "yes", "on")
        elif self.ScConfigType == "json":
            try:
                return json.loads(self.ScConfigValue)
            except json.JSONDecodeError:
                return {}
        return self.ScConfigValue

    def set_value(self, value: Any, modified_by: str = "system"):
        """Set configuration value with proper type conversion."""
        if self.ScConfigType == "json":
            self.ScConfigValue = json.dumps(value)
        else:
            self.ScConfigValue = str(value)

        self.ScLastModifiedBy = modified_by
        self.ScUpdatedAt = datetime.now(timezone.utc)

    def is_valid(self) -> bool:
        """Check if configuration value is valid based on validation rule."""
        if not self.ScValidationRule:
            return True

        try:
            # Simple validation patterns
            if self.ScValidationRule.startswith("regex:"):
                pattern = self.ScValidationRule[6:]
                return bool(re.match(pattern, self.ScConfigValue))
            elif self.ScValidationRule.startswith("range:"):
                # Format: range:min,max
                range_parts = self.ScValidationRule[6:].split(",")
                if len(range_parts) == 2:
                    min_val, max_val = float(range_parts[0]), float(range_parts[1])
                    value = float(self.ScConfigValue)
                    return min_val <= value <= max_val
        except Exception:
            pass

        return True


@dataclass
class SystemConfig(BaseEntity):
    """System configuration entry matching DDL."""

    ScKey: Optional[int] = None
    ScConfigKey: str = ""
    ScConfigValue: str = ""
    ScConfigType: str = "string"  # string, number, boolean, json
    ScDescription: Optional[str] = None
    ScIsSecret: bool = False
    ScEnvironment: str = "production"
    ScValidationRule: Optional[str] = None
    ScLastModifiedBy: Optional[str] = None
    ScCreatedAt: Optional[datetime] = field(default_factory=lambda: datetime.now(timezone.utc))
    ScUpdatedAt: Optional[datetime] = field(default_factory=lambda: datetime.now(timezone.utc))

    def get_typed_value(self) -> Union[str, int, float, bool, Dict, List]:
        """Get configuration value with proper type casting."""
        if self.ScConfigType == "float":
            try:
                return (
                    float(self.ScConfigValue)
                    if "." in self.ScConfigValue
                    else int(self.ScConfigValue)
                )
            except ValueError:
                return 0
        elif self.ScConfigType == "int":
            try:
                return int(self.ScConfigValue)
            except ValueError:
                return 0
        elif self.ScConfigType == "boolean":
            return self.ScConfigValue.lower() in ("true", "1", "yes", "on")
        elif self.ScConfigType == "json":
            try:
                return json.loads(self.ScConfigValue)
            except json.JSONDecodeError:
                return {}
        return self.ScConfigValue

    def set_value(self, value: Any, modified_by: str = "system"):
        """Set configuration value with proper type conversion."""
        if self.ScConfigType == "json":
            self.ScConfigValue = json.dumps(value)
        else:
            self.ScConfigValue = str(value)

        self.ScLastModifiedBy = modified_by
        self.ScUpdatedAt = datetime.now(timezone.utc)

    def is_valid(self) -> bool:
        """Check if configuration value is valid based on validation rule."""
        if not self.ScValidationRule:
            return True

        try:
            # Simple validation patterns
            if self.ScValidationRule.startswith("regex:"):
                pattern = self.ScValidationRule[6:]
                return bool(re.match(pattern, self.ScConfigValue))
            elif self.ScValidationRule.startswith("range:"):
                # Format: range:min,max
                range_parts = self.ScValidationRule[6:].split(",")
                if len(range_parts) == 2:
                    min_val, max_val = float(range_parts[0]), float(range_parts[1])
                    value = float(self.ScConfigValue)
                    return min_val <= value <= max_val
        except Exception:
            pass

        return True


@dataclass
class SystemConfig(BaseEntity):
    """System configuration entry matching DDL."""

    ScKey: Optional[int] = None
    ScConfigKey: str = ""
    ScConfigValue: str = ""
    ScConfigType: str = "string"  # string, number, boolean, json
    ScDescription: Optional[str] = None
    ScIsSecret: bool = False
    ScEnvironment: str = "production"
    ScValidationRule: Optional[str] = None
    ScLastModifiedBy: Optional[str] = None
    ScCreatedAt: Optional[datetime] = field(default_factory=lambda: datetime.now(timezone.utc))
    ScUpdatedAt: Optional[datetime] = field(default_factory=lambda: datetime.now(timezone.utc))

    def get_typed_value(self) -> Union[str, int, float, bool, Dict, List]:
        """Get configuration value with proper type casting."""
        if self.ScConfigType == "number":
            try:
                return (
                    float(self.ScConfigValue)
                    if "." in self.ScConfigValue
                    else int(self.ScConfigValue)
                )
            except ValueError:
                return 0
        elif self.ScConfigType == "boolean":
            return self.ScConfigValue.lower() in ("true", "1", "yes", "on")
        elif self.ScConfigType == "json":
            try:
                return json.loads(self.ScConfigValue)
            except json.JSONDecodeError:
                return {}
        return self.ScConfigValue

    def set_value(self, value: Any, modified_by: str = "system"):
        """Set configuration value with proper type conversion."""
        if self.ScConfigType == "json":
            self.ScConfigValue = json.dumps(value)
        else:
            self.ScConfigValue = str(value)

        self.ScLastModifiedBy = modified_by
        self.ScUpdatedAt = datetime.now(timezone.utc)

    def is_valid(self) -> bool:
        """Check if configuration value is valid based on validation rule."""
        if not self.ScValidationRule:
            return True

        try:
            # Simple validation patterns
            if self.ScValidationRule.startswith("regex:"):
                pattern = self.ScValidationRule[6:]
                return bool(re.match(pattern, self.ScConfigValue))
            elif self.ScValidationRule.startswith("range:"):
                # Format: range:min,max
                range_parts = self.ScValidationRule[6:].split(",")
                if len(range_parts) == 2:
                    min_val, max_val = float(range_parts[0]), float(range_parts[1])
                    value = float(self.ScConfigValue)
                    return min_val <= value <= max_val
        except Exception:
            pass

        return True


# Export all system classes
__all__ = ["SystemEvent", "ErrorLog", "SystemConfig"]
