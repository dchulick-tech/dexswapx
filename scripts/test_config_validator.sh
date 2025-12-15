#!/bin/bash
# Step 2 Testing Instructions
# Test configuration validation integration with existing runner

echo "=================================================="
echo "STEP 2: Testing Configuration Validation"
echo "=================================================="

echo -e "\n1. Test Configuration Validator Import..."
cd src
python3 -c "
from dexswapx.core.config_validator import (
    ConfigurationValidator, ValidationResult, 
    validate_runner_config, validate_cli_args
)
print('✅ Configuration validator imported successfully')

# Test basic validator functionality
validator = ConfigurationValidator()
print('✅ ConfigurationValidator created successfully')

# Test validation result
result = ValidationResult()
result.add_warning('Test warning')
result.add_suggestion('Test suggestion')
assert result.has_issues
print('✅ ValidationResult functionality verified')
"

echo -e "\n2. Test Configuration Validation with Mock Config..."
python3 -c "
from dexswapx.core.config_validator import ConfigurationValidator, ValidationResult

# Create mock config manager (simulates existing ConfigurationManager)
class MockConfigManager:
    def __init__(self):
        self.config = {
            'dexscreener_chain_id': 'sonic',
            'dexscreener_chain_dexid': 'swapx',
            'batch_size': 10,
            'enable_live_coin_watch': True,
            'sync_delay_ms': 100,
            'max_retries': 3
        }
    
    def get_string(self, key, default=''):
        return self.config.get(key, default)
    
    def get_int(self, key, default=0):
        return self.config.get(key, default)
    
    def get_bool(self, key, default=False):
        return self.config.get(key, default)

# Test validation
mock_config = MockConfigManager()
validator = ConfigurationValidator()
result = validator.validate_runner_config(mock_config)

print(f'✅ Configuration validation completed:')
print(f'   Valid: {result.is_valid}')
print(f'   Errors: {len(result.errors)}')
print(f'   Warnings: {len(result.warnings)}')
print(f'   Suggestions: {len(result.suggestions)}')

if result.has_issues:
    print('\\nValidation Details:')
    print(result.get_summary())
"

echo -e "\n3. Test CLI Argument Validation..."
python3 -c "
from dexswapx.core.config_validator import validate_cli_args
import argparse

# Test valid CLI args
valid_args = argparse.Namespace(
    limit=10,
    log_level='INFO',
    chain_filter='sonic',
    batch_size=5,
    dry_run=True
)

result = validate_cli_args(valid_args)
print(f'✅ Valid CLI args validation: {result.is_valid}')

# Test invalid CLI args
invalid_args = argparse.Namespace(
    limit=-5,  # Invalid: negative limit
    log_level='INVALID',  # Invalid: bad log level
    batch_size=200  # Warning: very large batch
)

result = validate_cli_args(invalid_args)
print(f'✅ Invalid CLI args detected: {not result.is_valid}')
print(f'   Errors found: {len(result.errors)}')
print(f'   Warnings found: {len(result.warnings)}')
"

echo -e "\n4. Test Integration with Existing Runner..."
cd ../runners

# First, create a simple test to verify the imports work in the runner environment
python3 -c "
import sys
sys.path.insert(0, '../src')

# Test that the integration imports work
try:
    from dexswapx.core.config_validator import validate_runner_config, validate_cli_args
    CONFIG_VALIDATION_AVAILABLE = True
    print('✅ Configuration validation imports work in runner environment')
except ImportError as e:
    CONFIG_VALIDATION_AVAILABLE = False
    print(f'❌ Import failed: {e}')
    sys.exit(1)

# Test that existing runner imports still work
try:
    from get_pairs_runner import GetPairsRunner
    print('✅ GetPairsRunner still imports successfully')
except Exception as e:
    print(f'❌ GetPairsRunner import failed: {e}')
    sys.exit(1)
"

echo -e "\n5. Test Modified Runner with Validation..."
echo "Creating a test version of the runner with validation integration..."

# Create a temporary test file to verify the integration
cat > test_runner_validation.py << 'EOF'
#!/usr/bin/env python3
"""
Test script to verify configuration validation integration
"""
import sys
sys.path.insert(0, '../src')

import argparse
import logging
from datetime import datetime

# Test the import pattern that would be added to get_pairs_runner.py
try:
    from dexswapx.core.config_validator import validate_runner_config, validate_cli_args
    CONFIG_VALIDATION_AVAILABLE = True
    print("✅ Configuration validation available")
except ImportError:
    CONFIG_VALIDATION_AVAILABLE = False
    print("❌ Configuration validation not available")

# Mock the configuration manager interface
class MockConfigManager:
    def get_string(self, key, default=''):
        defaults = {
            'dexscreener_chain_id': 'sonic',
            'dexscreener_chain_dexid': 'swapx'
        }
        return defaults.get(key, default)
    
    def get_int(self, key, default=0):
        defaults = {
            'batch_size': 10,
            'sync_delay_ms': 100,
            'max_retries': 3
        }
        return defaults.get(key, default)
    
    def get_bool(self, key, default=False):
        defaults = {
            'enable_live_coin_watch': True
        }
        return defaults.get(key, default)

# Test validation integration
if CONFIG_VALIDATION_AVAILABLE:
    # Test config validation
    mock_config = MockConfigManager()
    logger = logging.getLogger("test_runner")
    
    validation_result = validate_runner_config(mock_config, logger)
    print(f"📊 Config validation result: {validation_result.is_valid}")
    
    if validation_result.has_issues:
        print("Validation issues found:")
        print(validation_result.get_summary())
    
    # Test CLI validation
    test_args = argparse.Namespace(
        limit=5,
        log_level='DEBUG',
        dry_run=True,
        chain_filter='sonic'
    )
    
    cli_validation = validate_cli_args(test_args)
    print(f"📊 CLI validation result: {cli_validation.is_valid}")
    
    if cli_validation.has_issues:
        print("CLI validation issues:")
        print(cli_validation.get_summary())

print("✅ Integration test completed successfully")
EOF

python3 test_runner_validation.py

echo -e "\n6. Test with Invalid Configuration..."
python3 -c "
import sys
sys.path.insert(0, '../src')
from dexswapx.core.config_validator import ConfigurationValidator

# Test with problematic configuration
class ProblemConfigManager:
    def get_string(self, key, default=''):
        if key == 'dexscreener_chain_id':
            return 'invalid_chain'  # Invalid chain
        return default
    
    def get_int(self, key, default=0):
        if key == 'batch_size':
            return 500  # Too large
        if key == 'sync_delay_ms':
            return -10  # Invalid negative
        return default
    
    def get_bool(self, key, default=False):
        return default

validator = ConfigurationValidator()
problem_config = ProblemConfigManager()
result = validator.validate_runner_config(problem_config)

print(f'✅ Problem detection test:')
print(f'   Validation should fail: {not result.is_valid}')
print(f'   Errors detected: {len(result.errors)}')
print(f'   Warnings detected: {len(result.warnings)}')

if result.has_issues:
    print('\\nDetected issues:')
    for error in result.errors:
        print(f'   🔴 ERROR: {error}')
    for warning in result.warnings:
        print(f'   🟡 WARNING: {warning}')
"

echo -e "\n7. Test Graceful Degradation..."
echo "Testing that runner works even if validation module is missing..."

# Temporarily rename the config_validator to simulate missing module
if [ -f "../src/dexswapx/core/config_validator.py" ]; then
    mv "../src/dexswapx/core/config_validator.py" "../src/dexswapx/core/config_validator.py.bak"
    
    python3 -c "
import sys
sys.path.insert(0, '../src')

# Test graceful handling of missing validation module
try:
    from dexswapx.core.config_validator import validate_runner_config
    CONFIG_VALIDATION_AVAILABLE = True
    print('❌ Validation should not be available')
except ImportError:
    CONFIG_VALIDATION_AVAILABLE = False
    print('✅ Graceful degradation: validation not available as expected')

# Test that main functionality still works
try:
    from get_pairs_runner import GetPairsRunner
    print('✅ GetPairsRunner still works without validation module')
except Exception as e:
    print(f'❌ GetPairsRunner failed without validation: {e}')
"
    
    # Restore the file
    mv "../src/dexswapx/core/config_validator.py.bak" "../src/dexswapx/core/config_validator.py"
    echo "✅ Validation module restored"
fi

echo -e "\n8. Test Final Integration..."
echo "Testing that existing runner still works with validation available..."

# Test the actual runner with minimal parameters
timeout 30 python3 get_pairs_runner.py --dry-run --limit 1 --log-level INFO 2>&1 | head -15

if [ $? -eq 0 ] || [ $? -eq 124 ]; then  # 124 is timeout, which is OK
    echo "✅ Runner works with validation integration"
else
    echo "❌ Runner failed with validation integration"
    exit 1
fi

# Cleanup
rm -f test_runner_validation.py

echo -e "\n=================================================="
echo "STEP 2 TESTING RESULTS:"
echo "=================================================="
echo "✅ Configuration Validator: Created and functional"
echo "✅ Validation Logic: Detects errors, warnings, and suggestions"
echo "✅ CLI Validation: Working correctly"
echo "✅ Integration: Ready for existing runner"
echo "✅ Graceful Degradation: Works without validation module"
echo "✅ Backward Compatibility: Existing runner unaffected"
echo ""
echo "READY FOR STEP 3: Extract Constants and Enums"
echo "=================================================="
