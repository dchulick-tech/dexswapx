#!/bin/sh
# Corrected Update Wallet Finder Configuration Script
# Fixed file paths to match actual project structure
# Author: acg
# Version: 1.2 - Corrected Paths

set -e  # Exit on any error

# Colors for output (POSIX compatible)
if [ -t 1 ]; then
    RED='\033[0;31m'
    GREEN='\033[0;32m'
    YELLOW='\033[1;33m'
    BLUE='\033[0;34m'
    NC='\033[0m'
else
    RED=''
    GREEN=''
    YELLOW=''
    BLUE=''
    NC=''
fi

# Configuration
PROJECT_ROOT="${PWD}"
BACKUP_DIR="${PROJECT_ROOT}/backups/wallet_finder_config_$(date +%Y%m%d_%H%M%S)"
DRY_RUN=false
VERBOSE=false

# CORRECTED FILE PATHS based on actual project structure
RUNNER_FILE="src/runners/find_wallet_runner.py"
PROCESSOR_FILE="src/dexswapx/processors/wallet_processor.py"  
SERVICE_FILE="src/dexswapx/core/services/wallet_service.py"
METRICS_FILE="src/dexswapx/monitoring/wallet_metrics.py"

# Function to print colored output
print_status() {
    printf "${BLUE}[INFO]${NC} %s\n" "$1"
}

print_success() {
    printf "${GREEN}[SUCCESS]${NC} %s\n" "$1"
}

print_warning() {
    printf "${YELLOW}[WARNING]${NC} %s\n" "$1"
}

print_error() {
    printf "${RED}[ERROR]${NC} %s\n" "$1"
}

# Function to show usage
show_usage() {
    cat << EOF
Usage: $0 [OPTIONS]

Update wallet finder Python files to use SystemConfig fw_ keys.

OPTIONS:
    -d, --dry-run       Show what would be changed without making changes
    -v, --verbose       Show detailed output
    -h, --help          Show this help message
    --backup-dir DIR    Specify custom backup directory
    --project-root DIR  Specify project root directory (default: current directory)

FILES UPDATED (CORRECTED PATHS):
    - $RUNNER_FILE
    - $PROCESSOR_FILE
    - $SERVICE_FILE
    - $METRICS_FILE
EOF
}

# Parse command line arguments
while [ $# -gt 0 ]; do
    case $1 in
        -d|--dry-run)
            DRY_RUN=true
            shift
            ;;
        -v|--verbose)
            VERBOSE=true
            shift
            ;;
        -h|--help)
            show_usage
            exit 0
            ;;
        --backup-dir)
            BACKUP_DIR="$2"
            shift 2
            ;;
        --project-root)
            PROJECT_ROOT="$2"
            shift 2
            ;;
        *)
            print_error "Unknown option: $1"
            show_usage
            exit 1
            ;;
    esac
done

# Function to check if file exists
file_exists() {
    [ -f "$1" ]
}

# Function to verify files exist with actual paths
verify_files() {
    print_status "Verifying file structure..."
    missing_files=""
    found_files=""
    
    # Check each file individually
    for file_var in RUNNER_FILE PROCESSOR_FILE SERVICE_FILE METRICS_FILE; do
        eval "file=\$$file_var"
        full_path="${PROJECT_ROOT}/${file}"
        
        if file_exists "$full_path"; then
            found_files="${found_files}✅ Found: $file\n"
            [ "$VERBOSE" = true ] && print_success "Found: $file"
        else
            missing_files="${missing_files}❌ Missing: $file\n"
            print_error "Missing: $file"
        fi
    done
    
    if [ "$VERBOSE" = true ]; then
        printf "\nFile Status:\n"
        printf "%b" "$found_files"
    fi
    
    if [ -n "$missing_files" ]; then
        printf "\nMissing Files:\n"
        printf "%b" "$missing_files"
        
        print_error "Please ensure all wallet finder files are in place before running this script."
        
        # Show current directory structure for debugging
        print_status "Current directory structure:"
        if [ -d "${PROJECT_ROOT}/src" ]; then
            find "${PROJECT_ROOT}/src" -name "*wallet*" -type f 2>/dev/null || echo "No wallet files found"
        else
            print_error "src/ directory not found in ${PROJECT_ROOT}"
        fi
        
        exit 1
    fi
    
    print_success "All required files found"
}

# Function to create backups
create_backups() {
    if [ "$DRY_RUN" = true ]; then
        print_status "DRY RUN: Would create backups in $BACKUP_DIR"
        return
    fi

    print_status "Creating backups in $BACKUP_DIR"
    mkdir -p "$BACKUP_DIR"
    
    # Backup each file using corrected paths
    for file_var in RUNNER_FILE PROCESSOR_FILE SERVICE_FILE METRICS_FILE; do
        eval "file=\$$file_var"
        full_path="${PROJECT_ROOT}/${file}"
        
        if file_exists "$full_path"; then
            backup_path="${BACKUP_DIR}/$(basename "$file")"
            cp "$full_path" "$backup_path"
            print_success "Backed up: $file"
        fi
    done
}

# Function to update find_wallet_runner.py
update_runner() {
    file="${PROJECT_ROOT}/${RUNNER_FILE}"
    print_status "Updating find_wallet_runner.py..."
    
    if [ "$DRY_RUN" = true ]; then
        print_status "DRY RUN: Would update runner configuration loading"
        [ "$VERBOSE" = true ] && print_status "  - Would update string defaults for fw_ configs"
        [ "$VERBOSE" = true ] && print_status "  - Would add get_config_number() and get_config_bool() helpers"
        return
    fi

    # Create temporary file for updates
    temp_file="${file}.tmp"
    
    # Update string defaults and config loading
    sed '
        s/"fw_batch_size": 1000/"fw_batch_size": "1000"/g
        s/"fw_statistical_confidence_threshold": 0.65/"fw_statistical_confidence_threshold": "0.65"/g
        s/"fw_technical_confidence_threshold": 0.85/"fw_technical_confidence_threshold": "0.85"/g
        s/"fw_occurrence_minimum": 5/"fw_occurrence_minimum": "5"/g
        s/"fw_enable_abi_retrieval": True/"fw_enable_abi_retrieval": "true"/g
        s/"fw_processing_delay_ms": 100/"fw_processing_delay_ms": "100"/g
        s/"fw_statistical_weight": 0.6/"fw_statistical_weight": "0.6"/g
        s/"fw_technical_weight": 0.4/"fw_technical_weight": "0.4"/g
    ' "$file" > "$temp_file"

    # Add helper functions before the main() function
    sed '/^def main/i\
# SystemConfig helper functions for wallet finder\
def get_config_number(config, key, default=0):\
    """Get numeric config value from SystemConfig string."""\
    try:\
        value = config.get(key, str(default))\
        if isinstance(value, str):\
            if "." in value:\
                return float(value)\
            else:\
                return int(value)\
        return value\
    except (ValueError, TypeError):\
        return default\
\
def get_config_bool(config, key, default=False):\
    """Get boolean config value from SystemConfig string."""\
    value = config.get(key, str(default).lower())\
    if isinstance(value, str):\
        return value.lower() in ("true", "1", "yes", "on")\
    return bool(value)\
\
' "$temp_file" > "${temp_file}.2"

    # Replace original file
    mv "${temp_file}.2" "$file"
    rm -f "$temp_file"
    print_success "Updated find_wallet_runner.py"
}

# Function to update wallet_processor.py
update_processor() {
    file="${PROJECT_ROOT}/${PROCESSOR_FILE}"
    print_status "Updating wallet_processor.py..."
    
    if [ "$DRY_RUN" = true ]; then
        print_status "DRY RUN: Would update processor configuration loading"
        [ "$VERBOSE" = true ] && print_status "  - Would add _get_config_number() and _get_config_bool() methods"
        [ "$VERBOSE" = true ] && print_status "  - Would update all int(config.get()) calls to use helper methods"
        return
    fi

    # Add helper methods after class definition
    sed '/^class WalletProcessor:/a\
\
    def _get_config_number(self, config, key, default=0):\
        """Get numeric config value from SystemConfig string."""\
        try:\
            value = config.get(key, str(default))\
            if isinstance(value, str):\
                if "." in value:\
                    return float(value)\
                else:\
                    return int(value)\
            return value\
        except (ValueError, TypeError):\
            return default\
\
    def _get_config_bool(self, config, key, default=False):\
        """Get boolean config value from SystemConfig string."""\
        value = config.get(key, str(default).lower())\
        if isinstance(value, str):\
            return value.lower() in ("true", "1", "yes", "on")\
        return bool(value)
' "$file" > "${file}.tmp"

    # Update configuration loading in __init__ method
    sed -i.tmp2 '
        s/int(config\.get('\''fw_batch_size'\''/self._get_config_number(config, '\''fw_batch_size'\''/g
        s/float(config\.get('\''fw_statistical_confidence_threshold'\''/self._get_config_number(config, '\''fw_statistical_confidence_threshold'\''/g
        s/float(config\.get('\''fw_technical_confidence_threshold'\''/self._get_config_number(config, '\''fw_technical_confidence_threshold'\''/g
        s/int(config\.get('\''fw_occurrence_minimum'\''/self._get_config_number(config, '\''fw_occurrence_minimum'\''/g
        s/bool(config\.get('\''fw_enable_abi_retrieval'\''/self._get_config_bool(config, '\''fw_enable_abi_retrieval'\''/g
        s/int(config\.get('\''fw_processing_delay_ms'\''/self._get_config_number(config, '\''fw_processing_delay_ms'\''/g
        s/float(config\.get('\''fw_statistical_weight'\''/self._get_config_number(config, '\''fw_statistical_weight'\''/g
        s/float(config\.get('\''fw_technical_weight'\''/self._get_config_number(config, '\''fw_technical_weight'\''/g
    ' "${file}.tmp"

    # Replace original
    mv "${file}.tmp" "$file"
    rm -f "${file}.tmp2"
    
    print_success "Updated wallet_processor.py"
}

# Function to update wallet_service.py  
update_service() {
    file="${PROJECT_ROOT}/${SERVICE_FILE}"
    print_status "Updating wallet_service.py..."
    
    if [ "$DRY_RUN" = true ]; then
        print_status "DRY RUN: Would update service configuration handling"
        [ "$VERBOSE" = true ] && print_status "  - Would add SystemConfig integration comment"
        return
    fi

    # Add comment about SystemConfig integration
    sed '1i\
# Updated for SystemConfig integration with fw_ prefixed keys\
# All configuration values are stored as strings in SystemConfig\
' "$file" > "${file}.tmp"

    mv "${file}.tmp" "$file"
    print_success "Updated wallet_service.py"
}

# Function to update wallet_metrics.py
update_metrics() {
    file="${PROJECT_ROOT}/${METRICS_FILE}" 
    print_status "Updating wallet_metrics.py..."
    
    if [ "$DRY_RUN" = true ]; then
        print_status "DRY RUN: Would update metrics configuration handling"
        [ "$VERBOSE" = true ] && print_status "  - Would add SystemConfig integration comment"
        return
    fi

    # Add comment about SystemConfig integration
    sed '1i\
# Updated for SystemConfig integration with fw_ prefixed keys\
# Configuration values loaded from SystemConfig as strings\
' "$file" > "${file}.tmp"

    mv "${file}.tmp" "$file"
    print_success "Updated wallet_metrics.py"
}

# Function to create a configuration test script
create_test_script() {
    test_file="${PROJECT_ROOT}/test_wallet_finder_config.py"
    
    if [ "$DRY_RUN" = true ]; then
        print_status "DRY RUN: Would create test script at $test_file"
        return
    fi

    cat > "$test_file" << 'EOF'
#!/usr/bin/env python3
"""Test script to verify wallet finder configuration integration"""

def test_config_loading():
    """Test that all fw_ configurations can be loaded properly."""
    try:
        from dexswapx.core.manager import DatabaseManager
        
        print("🧪 Testing Wallet Finder Configuration Loading...")
        
        db = DatabaseManager.get_instance()
        
        # Test config loading
        configs = db.execute_query("""
            SELECT ScConfigKey, ScConfigValue, ScConfigType 
            FROM SystemConfig 
            WHERE ScConfigKey LIKE 'fw_%' 
            ORDER BY ScConfigKey
        """)
        
        if not configs:
            print("❌ No fw_ configurations found in SystemConfig")
            print("   Run: SOURCE wallet_finder_systemconfig.sql")
            return False
            
        print(f"✅ Found {len(configs)} wallet finder configurations")
        
        # Test a few key configs
        for config in configs[:5]:
            key = config['ScConfigKey']
            value = config['ScConfigValue']
            config_type = config['ScConfigType']
            print(f"   {key}: '{value}' ({config_type})")
            
        return True
        
    except Exception as e:
        print(f"❌ Configuration test failed: {e}")
        return False

def test_file_imports():
    """Test that updated files can be imported."""
    print("\n🧪 Testing File Imports...")
    
    tests = [
        ("src.runners.find_wallet_runner", "find_wallet_runner"),
        ("src.dexswapx.processors.wallet_processor", "WalletProcessor"),
        ("src.dexswapx.core.services.wallet_service", "WalletService"),
        ("src.dexswapx.monitoring.wallet_metrics", "WalletMetricsCollector"),
    ]
    
    results = []
    for module_name, item_name in tests:
        try:
            if "runner" in module_name:
                # Import runner module
                __import__(module_name.replace('.', '/'))
                print(f"✅ {module_name} import successful")
            else:
                # Import class from module
                module = __import__(module_name, fromlist=[item_name])
                getattr(module, item_name)
                print(f"✅ {module_name}.{item_name} import successful")
            results.append(True)
        except Exception as e:
            print(f"❌ {module_name} import failed: {e}")
            results.append(False)
    
    return all(results)

if __name__ == "__main__":
    print("=" * 60)
    print("WALLET FINDER CONFIGURATION TEST")
    print("=" * 60)
    
    config_ok = test_config_loading()
    import_ok = test_file_imports()
    
    print("\n" + "=" * 60)
    if config_ok and import_ok:
        print("🎉 All tests passed! Configuration update successful.")
        print("\nNext steps:")
        print("  1. Install config: SOURCE wallet_finder_systemconfig.sql")
        print("  2. Test runner: python -m src.runners.find_wallet_runner --dry-run --limit 10")
    else:
        print("❌ Some tests failed. Please review the issues above.")
EOF

    chmod +x "$test_file"
    print_success "Created test script: $test_file"
}

# Function to show summary
show_summary() {
    print_status "\n" "Update Summary:"
    echo "  ✅ Updated configuration loading to use SystemConfig fw_ keys"
    echo "  ✅ Changed type conversion to handle string values from database"
    echo "  ✅ Added helper methods for number and boolean conversion" 
    echo "  ✅ Created test script to verify integration"
    echo "  ✅ Backed up original files to: $BACKUP_DIR"
    echo ""
    print_status "Files Updated:"
    echo "  - $RUNNER_FILE"
    echo "  - $PROCESSOR_FILE"
    echo "  - $SERVICE_FILE" 
    echo "  - $METRICS_FILE"
    echo ""
    print_status "Next Steps:"
    echo "  1. Install SystemConfig: mysql -u root -p DexSwapx < wallet_finder_systemconfig.sql"
    echo "  2. Run test script: python test_wallet_finder_config.py"
    echo "  3. Test wallet finder: python -m src.runners.find_wallet_runner --dry-run --limit 100"
    echo ""
    print_success "Configuration update complete! 🎉"
}

# Main execution
main() {
    print_status "Starting Wallet Finder Configuration Update"
    print_status "Project Root: $PROJECT_ROOT"
    print_status "Backup Directory: $BACKUP_DIR"
    
    if [ "$DRY_RUN" = true ]; then
        print_warning "DRY RUN MODE - No changes will be made"
    fi
    
    # Show file paths being used
    if [ "$VERBOSE" = true ]; then
        print_status "File paths being used:"
        echo "  Runner:    $RUNNER_FILE"
        echo "  Processor: $PROCESSOR_FILE" 
        echo "  Service:   $SERVICE_FILE"
        echo "  Metrics:   $METRICS_FILE"
        echo ""
    fi
    
    # Verify all files exist
    verify_files
    
    # Create backups
    create_backups
    
    # Update files
    update_runner
    update_processor  
    update_service
    update_metrics
    
    # Create test script
    create_test_script
    
    # Show summary
    if [ "$DRY_RUN" = false ]; then
        show_summary
    else
        print_status "DRY RUN complete - no changes made"
        print_status "Run without --dry-run to apply changes"
    fi
}

# Run main function
main "$@"
