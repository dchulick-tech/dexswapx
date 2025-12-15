#!/usr/bin/env bash
# If invoked with /bin/sh (dash) or another shell, re-exec with bash.
if [ -z "${BASH_VERSION:-}" ]; then exec /usr/bin/env bash "$0" "$@"; fi

# Strict mode (safe now that we're guaranteed to be in bash)
set -Eeuo pipefail

# -------- Config --------
SOURCE_DIR="${SOURCE_DIR:-src/dexswapx}"
OUTPUT_FILE="${OUTPUT_FILE:-extracted_config_values.txt}"
SQL_OUTPUT_FILE="${SQL_OUTPUT_FILE:-systemconfig_inserts.sql}"
JSON_OUTPUT_FILE="${JSON_OUTPUT_FILE:-config_inventory.json}"

DB_NAME="${DB_NAME:-DexSwapx}"
TABLE_NAME="${TABLE_NAME:-SystemConfig}"
DEFAULT_ENVIRONMENT="${DEFAULT_ENVIRONMENT:-production}"
DEFAULT_MODIFIED_BY="${DEFAULT_MODIFIED_BY:-system}"

# -------- Helpers --------
trim() { sed -e 's/^[[:space:]]\+//' -e 's/[[:space:]]\+$//'; }

detect_type() {
  local v="${1:-}"
  # trim
  v="$(echo -n "$v" | sed -e 's/^[[:space:]]\+//' -e 's/[[:space:]]\+$//')"

  # Empty / null-ish treated as string
  case "$v" in
    ""|"None"|"none"|"NULL"|"null"|"''"|'""') echo "string"; return ;;
    true|false|True|False) echo "boolean"; return ;;
  esac

  # If wrapped in quotes, it's a string
  if [[ "$v" =~ ^(\".*\"|\'.*\')$ ]]; then
    echo "string"; return
  fi

  # Number (integer or float, optional leading minus)
  if [[ "$v" =~ ^-?[0-9]+(\.[0-9]+)?$ ]]; then
    echo "number"; return
  fi

  # Simple JSON-ish literals
  if [[ "$v" =~ ^\{.*\}$ || "$v" =~ ^\[.*\]$ ]]; then
    echo "json"; return
  fi

  echo "string"
}

clean_value() {
  local v="${1:-}"
  v="$(echo -n "$v" | trim)"
  if [[ "$v" =~ ^\".*\"$ ]] || [[ "$v" =~ ^\'.*\'$ ]]; then
    v="${v:1:-1}"
  fi
  case "$v" in
    None|none|NULL|null) v="" ;;
  esac
  echo -n "$v"
}

escape_sql() { echo -n "$1" | sed "s/'/''/g"; }

# -------- Init --------
: > "$OUTPUT_FILE"

declare -A config_sources=()
declare -A config_files=()
total_configs=0

echo "🔎 Searching for configuration patterns under: $SOURCE_DIR"

emit_match() {
  local source_tag="$1" key="$2" def="$3" file="$4" line="$5"
  key="$(echo -n "$key" | trim)"
  def="$(echo -n "$def" | trim)"
  [[ -z "$key" ]] && return 0

  local dtype clean file_name
  dtype="$(detect_type "$def")"
  clean="$(clean_value "$def")"
  file_name="$(basename "$file")"

  # file path first:
  echo "${file}|${source_tag}|${key}|${clean}|${dtype}|${line}" >> "$OUTPUT_FILE"

  total_configs=$((total_configs+1))
  config_sources["$source_tag"]=$(( ${config_sources["$source_tag"]:-0} + 1 ))
  config_files["$file_name"]=$(( ${config_files["$file_name"]:-0} + 1 ))
}

# -------- Pattern 1: get_config('KEY', default=VAL) / positional default --------
while IFS= read -r -d '' file; do
  ln=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    ln=$((ln+1))
    if [[ "$line" =~ get_config\((\"[^\"]+\"|\'[^\']+\')[[:space:]]*,[[:space:]]*default[[:space:]]*=[[:space:]]*([^,\)]*) ]]; then
      emit_match "GET_CONFIG" "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}" "$file" "$ln"
    elif [[ "$line" =~ get_config\((\"[^\"]+\"|\'[^\']+\')[[:space:]]*,[[:space:]]*([^,\)]+)\) ]]; then
      emit_match "GET_CONFIG" "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}" "$file" "$ln"
    fi
  done < "$file"
done < <(find "$SOURCE_DIR" -type f -name '*.py' -print0)

# -------- Pattern 2: get_config_value('KEY', default=VAL) / positional --------
while IFS= read -r -d '' file; do
  ln=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    ln=$((ln+1))
    if [[ "$line" =~ get_config_value\((\"[^\"]+\"|\'[^\']+\')[[:space:]]*,[[:space:]]*default[[:space:]]*=[[:space:]]*([^,\)]*) ]]; then
      emit_match "GET_CONFIG_VALUE" "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}" "$file" "$ln"
    elif [[ "$line" =~ get_config_value\((\"[^\"]+\"|\'[^\']+\')[[:space:]]*,[[:space:]]*([^,\)]+)\) ]]; then
      emit_match "GET_CONFIG_VALUE" "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}" "$file" "$ln"
    fi
  done < "$file"
done < <(find "$SOURCE_DIR" -type f -name '*.py' -print0)

# -------- Pattern 3: os.getenv('KEY', 'DEFAULT') --------
while IFS= read -r -d '' file; do
  ln=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    ln=$((ln+1))
    if [[ "$line" =~ os\.getenv\((\"[^\"]+\"|\'[^\']+\')[[:space:]]*,[[:space:]]*([^,\)]*)\) ]]; then
      emit_match "OS_GETENV" "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}" "$file" "$ln"
    fi
  done < "$file"
done < <(find "$SOURCE_DIR" -type f -name '*.py' -print0)

# -------- Pattern 4: Config object methods like config.get('KEY', default) --------
while IFS= read -r -d '' file; do
  ln=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    ln=$((ln+1))
    # config.get('key', default) or self.get('key', default)
    if [[ "$line" =~ (config|self)\.get\((\"[^\"]+\"|\'[^\']+\')[[:space:]]*,[[:space:]]*([^,\)]*)\) ]]; then
      emit_match "CONFIG_GET" "${BASH_REMATCH[2]}" "${BASH_REMATCH[3]}" "$file" "$ln"
    # config.get_int('key', default)
    elif [[ "$line" =~ (config|self)\.get_int\((\"[^\"]+\"|\'[^\']+\')[[:space:]]*,[[:space:]]*([^,\)]*)\) ]]; then
      emit_match "CONFIG_GET_INT" "${BASH_REMATCH[2]}" "${BASH_REMATCH[3]}" "$file" "$ln"
    # config.get_bool('key', default)
    elif [[ "$line" =~ (config|self)\.get_bool\((\"[^\"]+\"|\'[^\']+\')[[:space:]]*,[[:space:]]*([^,\)]*)\) ]]; then
      emit_match "CONFIG_GET_BOOL" "${BASH_REMATCH[2]}" "${BASH_REMATCH[3]}" "$file" "$ln"
    # config.get_float('key', default)
    elif [[ "$line" =~ (config|self)\.get_float\((\"[^\"]+\"|\'[^\']+\')[[:space:]]*,[[:space:]]*([^,\)]*)\) ]]; then
      emit_match "CONFIG_GET_FLOAT" "${BASH_REMATCH[2]}" "${BASH_REMATCH[3]}" "$file" "$ln"
    fi
  done < "$file"
done < <(find "$SOURCE_DIR" -type f -name '*.py' -print0)

# -------- Pattern 5: dict literals like {"KEY": "VAL"} (single-line) --------
while IFS= read -r -d '' file; do
  ln=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    ln=$((ln+1))
    if [[ "$line" =~ [\{\,][[:space:]]*(\"[^\"]+\"|\'[^\']+\')[[:space:]]*:[[:space:]]*([^,\}\#]+) ]]; then
      emit_match "DICT_LITERAL" "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}" "$file" "$ln"
    fi
  done < "$file"
done < <(find "$SOURCE_DIR" -type f -name '*.py' -print0)

# -------- Summary --------
echo
echo "✅ Found $total_configs possible config entries."
echo "📋 By source type:"
for k in "${!config_sources[@]}"; do printf "  %-16s %d\n" "$k" "${config_sources[$k]}"; done
echo "📁 By file:"
for f in "${!config_files[@]}"; do printf "  %-32s %d\n" "$f" "${config_files[$f]}"; done

# -------- SQL output --------
echo "🗄️  Writing SQL to: $SQL_OUTPUT_FILE"
{
  cat <<EOF
-- DexSwapx SystemConfig Table Population
-- Generated automatically from codebase analysis
SET @environment = '${DEFAULT_ENVIRONMENT}';
SET @modified_by = '${DEFAULT_MODIFIED_BY}';
SET FOREIGN_KEY_CHECKS = 0;

INSERT INTO ${TABLE_NAME} (ScConfigKey, ScConfigValue, ScConfigType, ScEnvironment, ScLastModifiedBy, ScSourceFile, ScSourceLine) VALUES
EOF

  # Generate INSERT VALUES
  sort -u "$OUTPUT_FILE" | {
    first=1
    while IFS='|' read -r file_path source_type config_key default_value data_type line_num; do
      [[ -z "${config_key:-}" ]] && continue
      key="${config_key%\"}"; key="${key#\"}"; key="${key%\'}"; key="${key#\'}"
      val="${default_value:-}"
      esc_val="$(escape_sql "$val")"
      
      if (( first )); then
        first=0
      else
        echo ","
      fi
      printf "('%s', '%s', '%s', @environment, @modified_by, '%s', %s)" \
        "$(escape_sql "$key")" "$esc_val" "$data_type" "$(escape_sql "$file_path")" "$line_num"
    done
  }

  echo ";"
  echo "SET FOREIGN_KEY_CHECKS = 1;"
} > "$SQL_OUTPUT_FILE"

# -------- JSON output --------
echo "🧾 Writing JSON to: $JSON_OUTPUT_FILE"
{
  echo "["
  first=1
  # file_path|source_type|config_key|default_value|data_type|line_num
  sort -u "$OUTPUT_FILE" | while IFS='|' read -r file_path source_type config_key default_value data_type line_num; do
    [[ -z "${config_key:-}" ]] && continue
    key="${config_key%\"}"; key="${key#\"}"; key="${key%\'}"; key="${key#\'}"
    val="${default_value//\\/\\\\}"; val="${val//\"/\\\"}"; val="${val//$'\n'/ }"
    if (( first )); then first=0; else echo ","; fi
    printf '  {"file":"%s","source":"%s","key":"%s","value":"%s","type":"%s","line":%s}' \
      "$file_path" "$source_type" "$key" "$val" "$data_type" "$line_num"
  done
  echo
  echo "]"
} > "$JSON_OUTPUT_FILE"

echo
echo "🔍 Sample keys:"
if [[ -s "$OUTPUT_FILE" ]]; then
  # file_path|source|KEY|value|type|line  => KEY is field 3
  cut -d'|' -f3 "$OUTPUT_FILE" | sed "s/^['\"]//;s/['\"]$//" | sort -u | head -15 | sed 's/^/  • /'
  total_unique=$(cut -d'|' -f3 "$OUTPUT_FILE" | sed "s/^['\"]//;s/['\"]$//" | grep -v '^[[:space:]]*$' | sort -u | wc -l | tr -d ' ')
  if [[ "$total_unique" -gt 15 ]]; then
    echo "  ... and $((total_unique-15)) more"
  fi
else
  echo "  (none found)"
fi
echo "✅ Done."
