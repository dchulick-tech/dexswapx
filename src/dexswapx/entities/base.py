#!/usr/bin/env python3
"""
Base entity classes and common functionality for DexSwapX entities.
Provides shared behavior and interfaces for all database entities.
"""

import hashlib
import json
from dataclasses import asdict
from datetime import datetime
from decimal import Decimal
from enum import Enum
from typing import Any, Dict


class BaseEntity:
    """Base class for all database entities with common functionality."""

    def to_dict(self) -> Dict[str, Any]:
        """Convert entity to dictionary for JSON serialization."""
        result = {}
        for key, value in asdict(self).items():
            if isinstance(value, Decimal):
                result[key] = str(value)
            elif isinstance(value, datetime):
                result[key] = value.isoformat()
            elif isinstance(value, Enum):
                result[key] = value.value
            else:
                result[key] = value
        return result

    def get_hash(self) -> str:
        """Generate hash for entity comparison."""
        data_str = json.dumps(self.to_dict(), sort_keys=True)
        return hashlib.sha256(data_str.encode()).hexdigest()[:16]

    def is_modified(self, other: "BaseEntity") -> bool:
        """Check if entity has been modified compared to another."""
        return self.get_hash() != other.get_hash()


# Export classes
__all__ = [
    'BaseEntity'
]