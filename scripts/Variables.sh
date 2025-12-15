#!/usr/bin/env bash

# ================================================================================
# Simple Variable Finder - File:Line Output Only
# ================================================================================
# Simple for loop to search for variables in source code
# Usage: ./simple_var_finder.sh [search_directory] [variables_file]
# ================================================================================

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
SEARCH_DIR="${1:-.}"  # Default to current directory
VARS_FILE="$2"        # Optional variables file

# Variables list with quotes - hardcoded (edit this list as needed)
VARIABLES=(
    "address_pattern"
    "api_rate_limit_per_second"
    "api_retry_attempts"
    "api_timeout"
    "batch_size"
    "burst_multiplier"
    "cache_ttl"
    "checkpoint_interval"
    "chain_id"
    "completion_check_threshold"
    "continuous_sleep_period"
    "continuous_get_pair_sleep_period"
    "db_max_overflow"
    "db_pool_size"
    "debug"
    "detailed_batch_logging"
    "detailed_logging"
    "dexscreener_base_url"
    "dexscreener_chain_dexid"
    "dexscreener_chain_id"
    "dexscreener_chain_number"
    "dry_run_mode"
    "enable_abi_retrieval"
    "enable_balance_tracking"
    "enable_caching"
    "enable_continuous_processing"
    "enable_detailed_logging"
    "enable_get_pair_continuous_processing"
    "enable_live_coin_watch"
    "enable_monitoring"
    "enable_performance_monitoring"
    "enable_portfolio_analysis"
    "enable_resume"
    "enable_transaction_analysis"
    "force_state_update_interval"
    "get_pair_sleep_period"
    "lcw_api_base_url"
    "lcw_api_key"
    "lcw_batch_delay_ms"
    "lcw_cache_enabled"
    "lcw_cache_max_size"
    "lcw_cache_ttl"
    "lcw_circuit_breaker_threshold"
    "lcw_circuit_breaker_timeout"
    "lcw_cleanup_interval"
    "lcw_enable_background_cleanup"
    "lcw_enable_garbage_collection"
    "lcw_enable_performance_monitoring"
    "lcw_exponential_backoff_base"
    "lcw_jitter_enabled"
    "lcw_max_backoff_seconds"
    "lcw_max_batch_workers"
    "lcw_max_retries"
    "lcw_performance_sample_rate"
    "lcw_pool_block"
    "lcw_pool_connections"
    "lcw_pool_maxsize"
    "lcw_rate_limit_buffer"
    "lcw_rate_limit_per_hour"
    "lcw_rate_limit_wait_timeout"
    "lcw_rate_limit_window"
    "lcw_timeout"
    "lcw_user_agent"
    "log_buffer_size"
    "log_file"
    "log_level"
    "max_address_length"
    "max_blocks_per_request"
    "max_decimals"
    "max_logs_per_batch"
    "max_parallel_wallets"
    "max_parallel_workers"
    "max_retries"
    "max_token_name_length"
    "max_token_symbol_length"
    "max_workers"
    "nownodes_api_key"
    "nownodes_rpc_url"
    "processing_delay_ms"
    "process_pool_addresses"
    "process_token_addresses"
    "progress_report_interval"
    "rate_limit_per_minute"
    "rpc_url"
    "rpc_timeout"
    "rpc_api_key"
    "retry_delay"
    "resume_enabled"
    "show_eta"
    "sync_delay_ms"
    "symbol_pattern"
    "update_state_every_blocks"
)

# Function to load variables from file if provided
load_vars_from_file() {
    local file="$1"
    local vars=()
    
    if [[ -f "$file" ]]; then
        echo -e "${BLUE}Loading variables from file: $file${NC}"
        while IFS= read -r line; do
            # Skip empty lines and comments
            if [[ -n "$line" && ! "$line" =~ ^[[:space:]]*# ]]; then
                line=$(echo "$line" | xargs)  # Trim whitespace
                if [[ -n "$line" ]]; then
                    vars+=("$line")
                fi
            fi
        done < "$file"
        
        if [[ ${#vars[@]} -gt 0 ]]; then
            VARIABLES=("${vars[@]}")
            echo -e "${GREEN}Loaded ${#vars[@]} variables from file${NC}"
        else
            echo -e "${YELLOW}No variables found in file, using hardcoded list${NC}"
        fi
    else
        echo -e "${YELLOW}Variables file not found: $file${NC}"
        echo -e "${YELLOW}Using hardcoded variable list${NC}"
    fi
}

# Main execution
main() {
    echo "========================================"
    echo "Simple Variable Finder - File:Line:Match"
    echo "========================================"
    echo "Search Directory: $SEARCH_DIR"
    
    # Check if search directory exists
    if [[ ! -d "$SEARCH_DIR" ]]; then
        echo -e "${RED}Error: Directory does not exist: $SEARCH_DIR${NC}"
        exit 1
    fi
    
    # Load variables from file if provided
    if [[ -n "$VARS_FILE" ]]; then
        load_vars_from_file "$VARS_FILE"
    fi
    
    echo "Variables to search: ${#VARIABLES[@]}"
    echo "========================================"
    echo
    
    # Initialize counters
    total_matches=0
    found_vars=0
    
    # Simple for loop to process each variable
    for variable in "${VARIABLES[@]}"; do
        echo -e "${BLUE}Searching for: ${YELLOW}$variable${NC}"
        
        # Search for the variable using grep
        # -r: recursive, -n: line numbers, -w: whole word, -i: ignore case
        # --include: only search specific file types
        results=$(grep -rn -w -i \
            --include="*.py" \
            --include="*.env" \
            --exclude-dir=".git" \
            --exclude-dir="node_modules" \
            --exclude-dir="__pycache__" \
            --exclude-dir=".pytest_cache" \
            --exclude-dir="build" \
            --exclude-dir="dist" \
            --exclude-dir="OldCode" \
            "$variable" "$SEARCH_DIR" 2>/dev/null)
        
        if [[ -n "$results" ]]; then
            found_vars=$((found_vars + 1))
            match_count=$(echo "$results" | wc -l)
            total_matches=$((total_matches + match_count))
            
            echo -e "${GREEN}  Found $match_count matches:${NC}"
            
            # Display file:line:match
            while IFS= read -r line; do
                if [[ -n "$line" ]]; then
                    # Extract file, line number, and content
                    file=$(echo "$line" | cut -d: -f1)
                    line_num=$(echo "$line" | cut -d: -f2)
                    content=$(echo "$line" | cut -d: -f3- | xargs)  # Trim whitespace
                    echo -e "    ${YELLOW}$file:$line_num${NC} - $content"
                fi
            done <<< "$results"
        else
            echo -e "${RED}  No matches found${NC}"
        fi
        
        echo
    done
    
    # Summary
    echo "========================================"
    echo -e "${GREEN}Search Complete!${NC}"
    echo "========================================"
    echo "Variables searched: ${#VARIABLES[@]}"
    echo -e "Variables found: ${GREEN}$found_vars${NC}"
    echo -e "Total matches: ${GREEN}$total_matches${NC}"
    echo "========================================"
}

# Show usage if help requested
if [[ "$1" == "-h" || "$1" == "--help" ]]; then
    echo "Usage: $0 [search_directory] [variables_file]"
    echo
    echo "Parameters:"
    echo "  search_directory  - Directory to search (default: current directory)"
    echo "  variables_file    - Optional file containing variables (one per line)"
    echo
    echo "Examples:"
    echo "  $0                          # Search current directory with hardcoded variables"
    echo "  $0 ./src                    # Search ./src directory"
    echo "  $0 ./src variables.txt      # Search ./src with variables from file"
    echo
    echo "Output: Shows file:line_number - matched_content for each match"
    echo
    echo "Variables file format:"
    echo "  variable1"
    echo "  variable2"
    echo "  # comments start with #"
    echo
    exit 0
fi

# Run main function
main
