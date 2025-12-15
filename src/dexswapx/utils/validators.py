#!/usr/bin/env python3
"""
DexSwapx Validators Module
Provides validation functions for addresses, tokens, pools, and other data structures.
"""

from dataclasses import dataclass
from typing import Dict, Any, List, Optional, Union
from decimal import Decimal, InvalidOperation
import re
import argparse

@dataclass
class ValidationResult:
    """Result of a validation operation."""
    is_valid: bool
    errors: List[str]
    warnings: List[str] = None
    
    def __post_init__(self):
        if self.warnings is None:
            self.warnings = []


def validate_ethereum_address(address: str) -> ValidationResult:
    """
    Validate Ethereum address format.
    
    Args:
        address: Ethereum address string
        
    Returns:
        ValidationResult with validation status and any errors
    """
    errors = []
    warnings = []
    
    if not address:
        errors.append("Address cannot be empty")
        return ValidationResult(False, errors, warnings)
    
    # Remove whitespace
    address = address.strip()
    
    # Check length
    if len(address) != 42:
        errors.append(f"Address must be 42 characters long, got {len(address)}")
    
    # Check prefix
    if not address.startswith('0x'):
        errors.append("Address must start with '0x'")
    
    # Check if hexadecimal
    try:
        int(address[2:], 16)
    except ValueError:
        errors.append("Address contains invalid hexadecimal characters")
    
    # Check for all zeros (burn address)
    if address.lower() == '0x0000000000000000000000000000000000000000':
        warnings.append("Address is the zero/burn address")
    
    # Check for common patterns that might indicate test addresses
    if address.lower().startswith('0x1234') or address.lower().startswith('0xdead'):
        warnings.append("Address appears to be a test/placeholder address")
    
    is_valid = len(errors) == 0
    return ValidationResult(is_valid, errors, warnings)


def validate_token_data(token_data: Dict[str, Any]) -> ValidationResult:
    """
    Validate token data structure.
    
    Args:
        token_data: Token data dictionary
        
    Returns:
        ValidationResult with validation status and any errors
    """
    errors = []
    warnings = []
    
    # Required fields
    required_fields = ['address', 'name', 'symbol']
    for field in required_fields:
        if field not in token_data or not token_data[field]:
            errors.append(f"Required field '{field}' is missing or empty")
    
    # Validate address if present
    if 'address' in token_data and token_data['address']:
        address_result = validate_ethereum_address(token_data['address'])
        if not address_result.is_valid:
            errors.extend([f"Address validation: {error}" for error in address_result.errors])
        warnings.extend([f"Address warning: {warning}" for warning in address_result.warnings])
    
    # Validate symbol
    if 'symbol' in token_data and token_data['symbol']:
        symbol = token_data['symbol']
        if len(symbol) > 100:
            errors.append(f"Symbol too long: {len(symbol)} > 100 characters")
        if not re.match(r'^[A-Za-z0-9_$]+$', symbol):
            warnings.append("Symbol contains unusual characters")
    
    # Validate name
    if 'name' in token_data and token_data['name']:
        name = token_data['name']
        if len(name) > 255:
            errors.append(f"Name too long: {len(name)} > 255 characters")
    
    # Validate decimals
    if 'decimals' in token_data:
        decimals = token_data['decimals']
        try:
            decimals_int = int(decimals)
            if decimals_int < 0 or decimals_int > 30:
                errors.append(f"Decimals must be between 0 and 30, got {decimals_int}")
        except (ValueError, TypeError):
            errors.append(f"Decimals must be a valid integer, got {decimals}")
    
    # Validate numeric fields
    numeric_fields = ['priceUsd', 'marketCap', 'volume24h', 'liquidity']
    for field in numeric_fields:
        if field in token_data and token_data[field] is not None:
            try:
                value = Decimal(str(token_data[field]))
                if value < 0:
                    warnings.append(f"{field} is negative: {value}")
            except (InvalidOperation, ValueError, TypeError):
                errors.append(f"{field} must be a valid number")
    
    # Validate chain ID
    if 'chainId' in token_data:
        try:
            chain_id = int(token_data['chainId'])
            if chain_id <= 0:
                errors.append("Chain ID must be positive")
        except (ValueError, TypeError):
            errors.append("Chain ID must be a valid integer")
    
    is_valid = len(errors) == 0
    return ValidationResult(is_valid, errors, warnings)


def validate_cli_args(args: argparse.Namespace, required_args: List[str] = None) -> List[str]:
    """
    Validate CLI arguments and return list of missing required arguments.
    
    Args:
        args: Parsed CLI arguments
        required_args: List of required argument names
        
    Returns:
        List of missing argument names
    """
    if not required_args:
        return []
    
    missing_args = []
    for arg_name in required_args:
        value = getattr(args, arg_name, None)
        if value is None or (isinstance(value, str) and value.strip() == ""):
            missing_args.append(arg_name)
    
    return missing_args

def validate_pool_data(pool_data: Dict[str, Any]) -> ValidationResult:
    """
    Validate pool data structure.
    
    Args:
        pool_data: Pool data dictionary
        
    Returns:
        ValidationResult with validation status and any errors
    """
    errors = []
    warnings = []
    
    # Required fields
    required_fields = ['poolAddress', 'name']
    for field in required_fields:
        if field not in pool_data or not pool_data[field]:
            errors.append(f"Required field '{field}' is missing or empty")
    
    # Validate pool address
    if 'poolAddress' in pool_data and pool_data['poolAddress']:
        address_result = validate_ethereum_address(pool_data['poolAddress'])
        if not address_result.is_valid:
            errors.extend([f"Pool address validation: {error}" for error in address_result.errors])
        warnings.extend([f"Pool address warning: {warning}" for warning in address_result.warnings])
    
    # Validate token addresses
    for token_field in ['token0', 'token1']:
        if token_field in pool_data and pool_data[token_field]:
            address_result = validate_ethereum_address(pool_data[token_field])
            if not address_result.is_valid:
                errors.extend([f"{token_field} validation: {error}" for error in address_result.errors])
    
    # Validate numeric fields
    numeric_fields = ['tvl', 'volume24h', 'feeTier', 'priceUsdToken0', 'priceUsdToken1']
    for field in numeric_fields:
        if field in pool_data and pool_data[field] is not None:
            try:
                value = Decimal(str(pool_data[field]))
                if value < 0 and field != 'priceChange24h':  # Price changes can be negative
                    warnings.append(f"{field} is negative: {value}")
            except (InvalidOperation, ValueError, TypeError):
                errors.append(f"{field} must be a valid number")
    
    # Validate fee tier
    if 'feeTier' in pool_data and pool_data['feeTier'] is not None:
        try:
            fee_tier = float(pool_data['feeTier'])
            if fee_tier < 0 or fee_tier > 1:
                warnings.append(f"Fee tier seems unusual: {fee_tier * 100}%")
        except (ValueError, TypeError):
            errors.append("Fee tier must be a valid number")
    
    # Validate chain ID
    if 'chainId' in pool_data:
        try:
            chain_id = int(pool_data['chainId'])
            if chain_id <= 0:
                errors.append("Chain ID must be positive")
        except (ValueError, TypeError):
            errors.append("Chain ID must be a valid integer")
    
    # Validate boolean fields
    boolean_fields = ['isActive', 'isPaused', 'isFarmingEnabled']
    for field in boolean_fields:
        if field in pool_data and pool_data[field] is not None:
            if not isinstance(pool_data[field], bool):
                try:
                    # Try to convert string representations
                    if isinstance(pool_data[field], str):
                        if pool_data[field].lower() not in ['true', 'false', '1', '0']:
                            errors.append(f"{field} must be a boolean value")
                    else:
                        bool(pool_data[field])  # Test if convertible to bool
                except (ValueError, TypeError):
                    errors.append(f"{field} must be a boolean value")
    
    is_valid = len(errors) == 0
    return ValidationResult(is_valid, errors, warnings)


def validate_dexscreener_pair_data(pair_data: Dict[str, Any]) -> ValidationResult:
    """
    Validate DexScreener pair data structure.
    
    Args:
        pair_data: DexScreener pair data dictionary
        
    Returns:
        ValidationResult with validation status and any errors
    """
    errors = []
    warnings = []
    
    # Required top-level fields
    required_fields = ['pairAddress', 'baseToken', 'quoteToken']
    for field in required_fields:
        if field not in pair_data or not pair_data[field]:
            errors.append(f"Required field '{field}' is missing or empty")
    
    # Validate pair address
    if 'pairAddress' in pair_data and pair_data['pairAddress']:
        address_result = validate_ethereum_address(pair_data['pairAddress'])
        if not address_result.is_valid:
            errors.extend([f"Pair address validation: {error}" for error in address_result.errors])
    
    # Validate base token
    if 'baseToken' in pair_data and isinstance(pair_data['baseToken'], dict):
        base_token_result = validate_token_data(pair_data['baseToken'])
        if not base_token_result.is_valid:
            errors.extend([f"Base token: {error}" for error in base_token_result.errors])
        warnings.extend([f"Base token: {warning}" for warning in base_token_result.warnings])
    
    # Validate quote token
    if 'quoteToken' in pair_data and isinstance(pair_data['quoteToken'], dict):
        quote_token_result = validate_token_data(pair_data['quoteToken'])
        if not quote_token_result.is_valid:
            errors.extend([f"Quote token: {error}" for error in quote_token_result.errors])
        warnings.extend([f"Quote token: {warning}" for warning in quote_token_result.warnings])
    
    # Validate liquidity structure
    if 'liquidity' in pair_data and isinstance(pair_data['liquidity'], dict):
        liquidity = pair_data['liquidity']
        if 'usd' in liquidity:
            try:
                usd_liquidity = Decimal(str(liquidity['usd']))
                if usd_liquidity < 0:
                    warnings.append("Liquidity USD value is negative")
            except (InvalidOperation, ValueError, TypeError):
                errors.append("Liquidity USD must be a valid number")
    
    # Validate volume structure
    if 'volume' in pair_data and isinstance(pair_data['volume'], dict):
        volume = pair_data['volume']
        for period in ['h1', 'h6', 'h24']:
            if period in volume and volume[period] is not None:
                try:
                    volume_value = Decimal(str(volume[period]))
                    if volume_value < 0:
                        warnings.append(f"Volume {period} is negative")
                except (InvalidOperation, ValueError, TypeError):
                    errors.append(f"Volume {period} must be a valid number")
    
    is_valid = len(errors) == 0
    return ValidationResult(is_valid, errors, warnings)


# Utility functions for common validations
def is_valid_ethereum_address(address: str) -> bool:
    """Quick check if address is valid Ethereum format."""
    result = validate_ethereum_address(address)
    return result.is_valid


def is_valid_token_symbol(symbol: str) -> bool:
    """Quick check if token symbol is valid."""
    if not symbol or len(symbol) > 100:
        return False
    return re.match(r'^[A-Za-z0-9_$]+$', symbol) is not None


def is_positive_number(value: Any) -> bool:
    """Check if value is a positive number."""
    try:
        return Decimal(str(value)) > 0
    except (InvalidOperation, ValueError, TypeError):
        return False


def is_valid_chain_id(chain_id: Any) -> bool:
    """Check if chain ID is valid."""
    try:
        return int(chain_id) > 0
    except (ValueError, TypeError):
        return False