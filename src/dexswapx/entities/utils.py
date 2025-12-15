#!/usr/bin/env python3
"""
Utility functions for DexSwapX entities.
Contains validation, formatting, and conversion utilities.
"""

import re
from decimal import Decimal, InvalidOperation
from typing import Any, Optional


def validate_ethereum_address(address: str) -> bool:
    """
    Validate Ethereum address format.
    
    Args:
        address: The address to validate
        
    Returns:
        True if address format is valid, False otherwise
    """
    if not address:
        return False
    return bool(re.match(r'^0x[a-fA-F0-9]{40}$', address))


def normalize_ethereum_address(address: str) -> str:
    """
    Normalize Ethereum address to lowercase.
    
    Args:
        address: The address to normalize
        
    Returns:
        Normalized address in lowercase
    """
    if not address:
        return ""
    return address.lower()


def calculate_percentage_change(old_value: Optional[Decimal], new_value: Optional[Decimal]) -> Optional[Decimal]:
    """
    Calculate percentage change between two values.
    
    Args:
        old_value: The original value
        new_value: The new value
        
    Returns:
        Percentage change or None if calculation not possible
    """
    if old_value is None or new_value is None or old_value == 0:
        return None
    
    return ((new_value - old_value) / old_value) * 100


def format_large_number(value: Optional[Decimal], precision: int = 2) -> str:
    """
    Format large numbers with appropriate suffixes.
    
    Args:
        value: The number to format
        precision: Number of decimal places
        
    Returns:
        Formatted string with suffix (K, M, B)
    """
    if value is None:
        return "N/A"
    
    if value >= 1_000_000_000:
        return f"{value / 1_000_000_000:.{precision}f}B"
    elif value >= 1_000_000:
        return f"{value / 1_000_000:.{precision}f}M"
    elif value >= 1_000:
        return f"{value / 1_000:.{precision}f}K"
    else:
        return f"{value:.{precision}f}"


def safe_decimal_conversion(value: Any, default: Optional[Decimal] = None) -> Optional[Decimal]:
    """
    Safely convert value to Decimal.
    
    Args:
        value: Value to convert
        default: Default value to return on conversion failure
        
    Returns:
        Decimal value or default
    """
    if value is None:
        return default
    
    try:
        if isinstance(value, str) and value.strip() == "":
            return default
        return Decimal(str(value))
    except (InvalidOperation, ValueError, TypeError):
        return default


def format_currency(value: Optional[Decimal], symbol: str = "$", precision: int = 2) -> str:
    """
    Format decimal value as currency.
    
    Args:
        value: The value to format
        symbol: Currency symbol
        precision: Number of decimal places
        
    Returns:
        Formatted currency string
    """
    if value is None:
        return f"{symbol}0.00"
    
    if value >= 1_000_000:
        return f"{symbol}{format_large_number(value, precision)}"
    else:
        return f"{symbol}{value:.{precision}f}"


def truncate_string(text: Optional[str], max_length: int = 100, suffix: str = "...") -> str:
    """
    Truncate string to specified length with suffix.
    
    Args:
        text: String to truncate
        max_length: Maximum length
        suffix: Suffix to add if truncated
        
    Returns:
        Truncated string
    """
    if not text:
        return ""
    
    if len(text) <= max_length:
        return text
    
    return text[:max_length - len(suffix)] + suffix


def safe_division(numerator: Optional[Decimal], denominator: Optional[Decimal], 
                 default: Optional[Decimal] = None) -> Optional[Decimal]:
    """
    Safely perform division with null checking.
    
    Args:
        numerator: Numerator value
        denominator: Denominator value
        default: Default value for division by zero
        
    Returns:
        Division result or default
    """
    if numerator is None or denominator is None or denominator == 0:
        return default
    
    return numerator / denominator


def is_valid_url(url: Optional[str]) -> bool:
    """
    Check if string is a valid URL.
    
    Args:
        url: URL to validate
        
    Returns:
        True if URL is valid, False otherwise
    """
    if not url:
        return False
    
    url_pattern = re.compile(
        r'^https?://'  # http:// or https://
        r'(?:(?:[A-Z0-9](?:[A-Z0-9-]{0,61}[A-Z0-9])?\.)+[A-Z]{2,6}\.?|'  # domain...
        r'localhost|'  # localhost...
        r'\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3})'  # ...or ip
        r'(?::\d+)?'  # optional port
        r'(?:/?|[/?]\S+)$', re.IGNORECASE)
    
    return bool(url_pattern.match(url))


def clean_social_handle(handle: Optional[str], platform: str = "") -> Optional[str]:
    """
    Clean social media handle by removing platform-specific prefixes.
    
    Args:
        handle: Social media handle
        platform: Platform name for specific cleaning rules
        
    Returns:
        Cleaned handle
    """
    if not handle:
        return None
    
    # Remove common prefixes
    handle = handle.strip()
    
    if platform.lower() == "twitter":
        # Remove @symbol and twitter.com URLs
        handle = re.sub(r'^@', '', handle)
        handle = re.sub(r'.*twitter\.com/', '', handle)
    elif platform.lower() == "telegram":
        # Remove @symbol and t.me URLs
        handle = re.sub(r'^@', '', handle)
        handle = re.sub(r'.*t\.me/', '', handle)
    
    return handle.strip() if handle.strip() else None


# Export all utility functions
__all__ = [
    'validate_ethereum_address',
    'normalize_ethereum_address',
    'calculate_percentage_change',
    'format_large_number',
    'safe_decimal_conversion',
    'format_currency',
    'truncate_string',
    'safe_division',
    'is_valid_url',
    'clean_social_handle'
]