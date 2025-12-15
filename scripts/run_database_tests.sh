#!/bin/bash

# Database Test Runner
# Ensures proper environment setup before running tests

set -e

# Colors
GREEN='\033[0;32m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}📋 Setting up test environment...${NC}"

# Set PYTHONPATH
export PYTHONPATH="$(pwd)/src:$PYTHONPATH"

echo -e "${BLUE}📋 Current PYTHONPATH: $PYTHONPATH${NC}"

# Check if we can import dexswapx
echo -e "${BLUE}📋 Testing imports...${NC}"
python3 -c "
import sys
sys.path.insert(0, 'src')
try:
    import dexswapx
    print('✅ dexswapx module can be imported')
    
    # Test specific imports
    try:
        from dexswapx.core.manager import get_database_manager
        print('✅ database manager can be imported')
    except Exception as e:
        print(f'⚠️  Database manager import warning: {e}')
    
    try:
        import pymysql
        print('✅ pymysql is available')
    except ImportError:
        print('❌ pymysql not available - installing...')
        import subprocess
        subprocess.check_call(['pip3', 'install', 'pymysql'])
        print('✅ pymysql installed')
        
except ImportError as e:
    print(f'❌ Cannot import dexswapx: {e}')
    print(f'Current working directory: $(pwd)')
    print(f'Contents of src/: $(ls -la src/ 2>/dev/null || echo \"src/ not found\")')
    exit(1)
"

echo -e "${BLUE}📋 Running database tests...${NC}"

# Run the tests
python3 -m pytest tests/unit/dexswapx/database/ -v --tb=short

echo -e "${GREEN}✅ Test run completed!${NC}"
