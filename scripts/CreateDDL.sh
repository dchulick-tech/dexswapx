#!/bin/bash

# Output file
output_file="/home/acryptoguy/Wing/Sonic/DexSwaps/sql/DexSwapx/DexSwapx.sql"

dir=`pwd`
cd /home/acryptoguy/Wing/Sonic/DexSwaps/sql/DexSwapx
# Clear output file if it exists
> "$output_file"

# Find and sort by file name (basename), then concatenate
find . -type f -name "*.sql" | while read -r path; do
    echo "$(basename "$path")|$path"
done | sort | cut -d'|' -f2 | while read -r file; do
    echo "-- FILE: $file --" >> "$output_file"
    cat "$file" >> "$output_file"
    echo "\n\n" >> "$output_file"
done

echo "✅ All .sql files sorted by file name and combined into $output_file\n"
cd $dir

