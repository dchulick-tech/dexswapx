#!/usr/bin/env bash
# DexSwapx Configuration Extractor - Fixed Version
# Extracts all configuration values from the codebase

set -e

# Configuration
SOURCE_DIR="src/dexswapx"
OUTPUT_FILE="extracted_config_values.txt"
SQL_OUTPUT_FILE="systemconfig_inserts.sql"
JSON_OUTPUT_FILE="config_inventory.json"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
PURPLE='\033[0;35m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

echo -e "${BLUE}🔍 DexSwapx Configuration Extractor${NC}"
echo -e "${BLUE}====================================${NC}"

# Create output directory
mkdir -p output
cd output

# Clear previous outputs
> "$OUTPUT_FILE"
> "$SQL_OUTPUT_FILE"
> "$JSON_OUTPUT_FILE"

echo -e "${YELLOW}📂 Scanning directory: ../$SOURCE_DIR${NC}"

# Function to detect data type from default value
detect_type() {
    local value="$1"
    case "$value" in
        "True"|"False"|"true"|"false")
            echo "boolean"
            ;;
        [0-9]*)
            echo "number"
            ;;
        \"*\"|\'*\')
            echo "string"
            ;;
        \[*\]|\{*\})
            echo "json"
            ;;
        *)
            echo "string"
            ;;
    esac
}

# Function to clean value (remove quotes)
clean_value() {
    local value="$1"
    # Remove outer quotes and escape inner quotes
    echo "$value" | sed 's/^["\'\`]//;s/["\'\`]$//' | sed "s/'/\\'/g"
}

# Initialize counters
total_configs=0
declare -A config_sources
declare -A config_files

echo -e "${CYAN}🔎 Searching for configuration patterns...${NC}"

# 1. Extract get_config() patterns - simplified approach
echo -e "${PURPLE}📋 Pattern 1: get_config method calls${NC}"
find "../$SOURCE_DIR" -name "*.py" -type f -print0 | while IFS= read -r -d '' file; do
    if [ -f "$file" ]; then
        grep -n "get_config" "$file" 2>/dev/null | while IFS=: read -r line_num line_content; do
            # Extract config key using sed
            config_key=$(echo "$line_content" | sed -n "s/.*get_config[^'\"]*['\"]\\([^'\"]*\\)['\"].*/\\1/p")
            if [ -n "$config_key" ]; then
                # Extract default value
                default_val=$(echo "$line_content" | sed -n "s/.*get_config[^,]*,[[:space:]]*\\([^,)]*\\).*/\\1/p" | sed 's/[[:space:]]*$//')
                
                file_name=$(basename "$file")
                data_type=$(detect_type "$default_val")
                clean_val=$(clean_value "$default_val")
                
                echo "GET_CONFIG|$config_key|$clean_val|$data_type|$file_name|$line_num" >> "$OUTPUT_FILE"
                total_configs=$((total_configs + 1))
                config_sources["get_config"]=$((${config_sources["get_config"]:-0} + 1))
                config_files["$file_name"]=$((${config_files["$file_name"]:-0} + 1))
            fi
        done
    fi
done

# 2. Extract get_system_config() patterns
echo -e "${PURPLE}📋 Pattern 2: get_system_config method calls${NC}"
find "../$SOURCE_DIR" -name "*.py" -type f -print0 | while IFS= read -r -d '' file; do
    if [ -f "$file" ]; then
        grep -n "get_system_config" "$file" 2>/dev/null | while IFS=: read -r line_num line_content; do
            config_key=$(echo "$line_content" | sed -n "s/.*get_system_config[^'\"]*['\"]\\([^'\"]*\\)['\"].*/\\1/p")
            if [ -n "$config_key" ]; then
                default_val=$(echo "$line_content" | sed -n "s/.*get_system_config[^,]*,[[:space:]]*\\([^,)]*\\).*/\\1/p" | sed 's/[[:space:]]*$//')
                
                file_name=$(basename "$file")
                data_type=$(detect_type "$default_val")
                clean_val=$(clean_value "$default_val")
                
                echo "GET_SYS_CONFIG|$config_key|$clean_val|$data_type|$file_name|$line_num" >> "$OUTPUT_FILE"
                total_configs=$((total_configs + 1))
                config_sources["get_system_config"]=$((${config_sources["get_system_config"]:-0} + 1))
                config_files["$file_name"]=$((${config_files["$file_name"]:-0} + 1))
            fi
        done
    fi
done

# 3. Extract _get_config_value() patterns
echo -e "${PURPLE}📋 Pattern 3: _get_config_value method calls${NC}"
find "../$SOURCE_DIR" -name "*.py" -type f -print0 | while IFS= read -r -d '' file; do
    if [ -f "$file" ]; then
        grep -n "_get_config_value" "$file" 2>/dev/null | while IFS=: read -r line_num line_content; do
            config_key=$(echo "$line_content" | sed -n "s/.*_get_config_value[^'\"]*['\"]\\([^'\"]*\\)['\"].*/\\1/p")
            if [ -n "$config_key" ]; then
                default_val=$(echo "$line_content" | sed -n "s/.*_get_config_value[^,]*,[[:space:]]*\\([^,)]*\\).*/\\1/p" | sed 's/[[:space:]]*$//')
                
                file_name=$(basename "$file")
                data_type=$(detect_type "$default_val")
                clean_val=$(clean_value "$default_val")
                
                echo "GET_CONFIG_VALUE|$config_key|$clean_val|$data_type|$file_name|$line_num" >> "$OUTPUT_FILE"
                total_configs=$((total_configs + 1))
                config_sources["_get_config_value"]=$((${config_sources["_get_config_value"]:-0} + 1))
                config_files["$file_name"]=$((${config_files["$file_name"]:-0} + 1))
            fi
        done
    fi
done

# 4. Extract os.getenv() patterns
echo -e "${PURPLE}📋 Pattern 4: Environment variables${NC}"
find "../$SOURCE_DIR" -name "*.py" -type f -print0 | while IFS= read -r -d '' file; do
    if [ -f "$file" ]; then
        grep -n "os\.getenv" "$file" 2>/dev/null | while IFS=: read -r line_num line_content; do
            env_key=$(echo "$line_content" | sed -n "s/.*os\.getenv[^'\"]*['\"]\\([^'\"]*\\)['\"].*/\\1/p")
            if [ -n "$env_key" ]; then
                default_val=$(echo "$line_content" | sed -n "s/.*os\.getenv[^,]*,[[:space:]]*\\([^,)]*\\).*/\\1/p" | sed 's/[[:space:]]*$//')
                
                file_name=$(basename "$file")
                data_type=$(detect_type "$default_val")
                clean_val=$(clean_value "$default_val")
                
                echo "OS_GETENV|$env_key|$clean_val|$data_type|$file_name|$line_num" >> "$OUTPUT_FILE"
                total_configs=$((total_configs + 1))
                config_sources["os_getenv"]=$((${config_sources["os_getenv"]:-0} + 1))
                config_files["$file_name"]=$((${config_files["$file_name"]:-0} + 1))
            fi
        done
    fi
done

# 5. Extract DEFAULT_* constants
echo -e "${PURPLE}📋 Pattern 5: Default constants${NC}"
find "../$SOURCE_DIR" -name "*.py" -type f -print0 | while IFS= read -r -d '' file; do
    if [ -f "$file" ]; then
        grep -n "^[[:space:]]*DEFAULT_" "$file" 2>/dev/null | while IFS=: read -r line_num line_content; do
            const_name=$(echo "$line_content" | sed -n 's/^[[:space:]]*\(DEFAULT_[A-Z_]*\)[[:space:]]*=.*/\1/p' | tr '[:upper:]' '[:lower:]')
            const_value=$(echo "$line_content" | sed -n 's/^[[:space:]]*DEFAULT_[A-Z_]*[[:space:]]*=[[:space:]]*\(.*\)/\1/p' | sed 's/[[:space:]]*$//')
            
            if [ -n "$const_name" ] && [ -n "$const_value" ]; then
                file_name=$(basename "$file")
                data_type=$(detect_type "$const_value")
                clean_val=$(clean_value "$const_value")
                
                echo "CONSTANT|$const_name|$clean_val|$data_type|$file_name|$line_num" >> "$OUTPUT_FILE"
                total_configs=$((total_configs + 1))
                config_sources["constants"]=$((${config_sources["constants"]:-0} + 1))
                config_files["$file_name"]=$((${config_files["$file_name"]:-0} + 1))
            fi
        done
    fi
done

# 6. Extract specific config method patterns (get_string, get_int, etc.)
echo -e "${PURPLE}📋 Pattern 6: Typed config methods${NC}"
for method in "get_string" "get_int" "get_float" "get_bool"; do
    find "../$SOURCE_DIR" -name "*.py" -type f -print0 | while IFS= read -r -d '' file; do
        if [ -f "$file" ]; then
            grep -n "$method" "$file" 2>/dev/null | while IFS=: read -r line_num line_content; do
                config_key=$(echo "$line_content" | sed -n "s/.*${method}[^'\"]*['\"]\\([^'\"]*\\)['\"].*/\\1/p")
                if [ -n "$config_key" ]; then
                    default_val=$(echo "$line_content" | sed -n "s/.*${method}[^,]*,[[:space:]]*\\([^,)]*\\).*/\\1/p" | sed 's/[[:space:]]*$//')
                    
                    file_name=$(basename "$file")
                    
                    # Determine type from method name
                    case "$method" in
                        "get_string") data_type="string" ;;
                        "get_int") data_type="number" ;;
                        "get_float") data_type="number" ;;
                        "get_bool") data_type="boolean" ;;
                        *) data_type="string" ;;
                    esac
                    
                    clean_val=$(clean_value "$default_val")
                    
                    echo "${method^^}|$config_key|$clean_val|$data_type|$file_name|$line_num" >> "$OUTPUT_FILE"
                    total_configs=$((total_configs + 1))
                    config_sources["$method"]=$((${config_sources["$method"]:-0} + 1))
                    config_files["$file_name"]=$((${config_files["$file_name"]:-0} + 1))
                fi
            done
        fi
    done
done

# 7. Extract environment variable references
echo -e "${PURPLE}📋 Pattern 7: Environment variable references${NC}"
find "../$SOURCE_DIR" -name "*.py" -type f -print0 | while IFS= read -r -d '' file; do
    if [ -f "$file" ]; then
        grep -n -E "['\"][A-Z_]{3,}['\"]" "$file" 2>/dev/null | grep -E "(DB_|API_|ENABLE_|MAX_|BATCH_|HOST|PORT|USER|PASSWORD|URL|KEY|TOKEN)" | while IFS=: read -r line_num line_content; do
            env_key=$(echo "$line_content" | sed -n "s/.*['\"]\\([A-Z_][A-Z0-9_]*\\)['\"].*/\\1/p")
            
            if [ -n "$env_key" ] && [ ${#env_key} -gt 2 ]; then
                file_name=$(basename "$file")
                
                echo "ENV_REF|$env_key||string|$file_name|$line_num" >> "$OUTPUT_FILE"
                total_configs=$((total_configs + 1))
                config_sources["env_refs"]=$((${config_sources["env_refs"]:-0} + 1))
                config_files["$file_name"]=$((${config_files["$file_name"]:-0} + 1))
            fi
        done
    fi
done

echo -e "${GREEN}✅ Extraction completed!${NC}"
echo -e "${CYAN}📊 Summary:${NC}"
echo -e "   Total configurations found: ${YELLOW}$total_configs${NC}"

# Show breakdown by source type
echo -e "${CYAN}📋 By source type:${NC}"
for source in "${!config_sources[@]}"; do
    echo -e "   $source: ${YELLOW}${config_sources[$source]}${NC}"
done

echo -e "${CYAN}📁 By file:${NC}"
for file in "${!config_files[@]}"; do
    echo -e "   $file: ${YELLOW}${config_files[$file]}${NC}"
done

# Generate SQL INSERT statements
echo -e "${BLUE}🗄️  Generating SQL INSERT statements...${NC}"

cat > "$SQL_OUTPUT_FILE" << 'EOF'
-- DexSwapx SystemConfig Table Population
-- Generated automatically from codebase analysis
-- Run this to populate your SystemConfig table with all discovered configuration values

SET @environment = 'production';
SET @modified_by = 'system';

-- Disable foreign key checks temporarily
SET FOREIGN_KEY_CHECKS = 0;

EOF

# Process the extracted configs and generate SQL
sort -u "$OUTPUT_FILE" | while IFS='|' read -r source_type config_key default_value data_type source_file line_num; do
    if [ -n "$config_key" ] && [ "$config_key" != "" ]; then
        # Generate description based on key
        description=""
        case "$config_key" in
            *batch_size*|*BATCH_SIZE*) description="Batch processing size limit" ;;
            *max_workers*|*MAX_WORKERS*) description="Maximum number of worker threads" ;;
            *timeout*|*TIMEOUT*) description="Operation timeout in seconds" ;;
            *delay*|*DELAY*) description="Processing delay in milliseconds" ;;
            *rate_limit*|*RATE_LIMIT*) description="Rate limiting configuration" ;;
            *cache*|*CACHE*) description="Caching configuration" ;;
            *ttl*|*TTL*) description="Time to live in seconds" ;;
            *enable*|*ENABLE*) description="Feature enable/disable flag" ;;
            *host*|*HOST*) description="Host configuration" ;;
            *port*|*PORT*) description="Port configuration" ;;
            *url*|*URL*) description="URL endpoint configuration" ;;
            *api*|*API*) description="API configuration setting" ;;
            *db*|*DB*|*database*|*DATABASE*) description="Database configuration" ;;
            *chain*|*CHAIN*) description="Blockchain configuration" ;;
            *token*|*TOKEN*) description="Token processing configuration" ;;
            *pool*|*POOL*) description="Pool processing configuration" ;;
            *wallet*|*WALLET*) description="Wallet processing configuration" ;;
            *sync*|*SYNC*) description="Synchronization configuration" ;;
            *log*|*LOG*) description="Logging configuration" ;;
            *debug*|*DEBUG*) description="Debug mode configuration" ;;
            *retry*|*RETRY*) description="Retry logic configuration" ;;
            *limit*|*LIMIT*) description="Processing limit configuration" ;;
            *interval*|*INTERVAL*) description="Interval timing configuration" ;;
            *threshold*|*THRESHOLD*) description="Threshold value configuration" ;;
            *size*|*SIZE*) description="Size limit configuration" ;;
            *count*|*COUNT*) description="Count limit configuration" ;;
            *) description="Configuration setting from $source_file" ;;
        esac
        
        # Clean up values for SQL
        sql_value="$default_value"
        if [ "$data_type" = "string" ] && [ -n "$sql_value" ] && [ "$sql_value" != "" ]; then
            sql_value="'$sql_value'"
        elif [ -z "$sql_value" ] || [ "$sql_value" = "''" ] || [ "$sql_value" = '""' ]; then
            case "$data_type" in
                "boolean") sql_value="'false'" ;;
                "number") sql_value="'0'" ;;
                *) sql_value="''" ;;
            esac
        fi
        
        # Escape single quotes in the config key and description
        clean_key=$(echo "$config_key" | sed "s/'/\\'/g")
        clean_desc=$(echo "$description" | sed "s/'/\\'/g")
        
        # Generate INSERT statement
        cat >> "$SQL_OUTPUT_FILE" << EOF
INSERT INTO SystemConfig (ScConfigKey, ScConfigValue, ScConfigType, ScDescription, ScIsReadOnly, ScEnvironment, ScModifiedBy, ScCreatedAt, ScUpdatedAt)
VALUES ('$clean_key', $sql_value, '$data_type', '$clean_desc', FALSE, @environment, @modified_by, NOW(), NOW())
ON DUPLICATE KEY UPDATE 
    ScConfigValue = CASE WHEN ScIsReadOnly = FALSE THEN VALUES(ScConfigValue) ELSE ScConfigValue END,
    ScUpdatedAt = NOW();

EOF
    fi
done

cat >> "$SQL_OUTPUT_FILE" << 'EOF'
-- Re-enable foreign key checks
SET FOREIGN_KEY_CHECKS = 1;

-- Show summary
SELECT 
    ScConfigType,
    COUNT(*) as ConfigCount
FROM SystemConfig 
WHERE ScEnvironment = 'production'
GROUP BY ScConfigType
ORDER BY ConfigCount DESC;

EOF

echo -e "${GREEN}🎉 Configuration extraction completed!${NC}"
echo -e "${CYAN}📁 Output files generated:${NC}"
echo -e "   📝 Raw data: ${YELLOW}$OUTPUT_FILE${NC}"
echo -e "   🗄️  SQL inserts: ${YELLOW}$SQL_OUTPUT_FILE${NC}"
echo ""
echo -e "${BLUE}🔧 Next steps:${NC}"
echo -e "   1. Review the generated SQL file: ${YELLOW}$SQL_OUTPUT_FILE${NC}"
echo -e "   2. Execute the SQL to populate SystemConfig table:"
echo -e "      ${CYAN}mysql -u root -p DexSwapx < $SQL_OUTPUT_FILE${NC}"
echo -e "   3. Verify configuration values match your requirements"
echo ""

# Show sample of unique config keys found
echo -e "${CYAN}🔍 Sample configuration keys found:${NC}"
if [ -f "$OUTPUT_FILE" ]; then
    sort -u "$OUTPUT_FILE" | cut -d'|' -f2 | grep -v "^$" | head -15 | while read -r key; do
        echo -e "   • $key"
    done
    
    total_unique=$(sort -u "$OUTPUT_FILE" | cut -d'|' -f2 | grep -v "^$" | wc -l)
    if [ "$total_unique" -gt 15 ]; then
        echo -e "   ... and $((total_unique - 15)) more"
    fi
fi

echo -e "${GREEN}✅ All done!${NC}"
