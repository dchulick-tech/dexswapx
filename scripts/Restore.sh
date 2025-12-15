#!/bin/bash

# MySQL Database Restore Script
# Usage: ./restore_db.sh <backup_file.sql.gz>

# Check if backup file is provided
if [ $# -ne 1 ]; then
    echo "Usage: $0 <backup_file.sql.gz>"
    echo "Example: $0 ./data/backup/my_database_20241226_143052.sql.gz"
    exit 1
fi

# Configuration
BACKUP_FILE=$1
TEMP_SQL_FILE="/tmp/restore_$(date +%s).sql"

# MySQL connection settings (can be overridden by environment variables)
MYSQL_USER="${MYSQL_USER:-root}"
MYSQL_HOST="${MYSQL_HOST:-localhost}"
MYSQL_PORT="${MYSQL_PORT:-3306}"

# Check if backup file exists
if [ ! -f "$BACKUP_FILE" ]; then
    echo "Error: Backup file '$BACKUP_FILE' not found!"
    exit 1
fi

# Check if file is gzipped
if [[ "$BACKUP_FILE" != *.gz ]]; then
    echo "Error: File must be a gzipped SQL file (.sql.gz)"
    exit 1
fi

# Extract database name from filename (assumes format: dbname_timestamp.sql.gz)
DB_NAME=$(basename "$BACKUP_FILE" .sql.gz | sed 's/_[0-9]\{8\}_[0-9]\{6\}$//')
echo "Detected database name: $DB_NAME"

# Test MySQL connection
echo "Testing MySQL connection..."
mysql -h"$MYSQL_HOST" -P"$MYSQL_PORT" -u"$MYSQL_USER" -p -e "SELECT 1;" 2>/dev/null
if [ $? -ne 0 ]; then
    echo "Error: Cannot connect to MySQL server"
    exit 1
fi

# Ask for confirmation
echo "WARNING: This will restore database '$DB_NAME' from backup:"
echo "File: $BACKUP_FILE"
echo "This may overwrite existing data!"
read -p "Are you sure you want to continue? (y/N): " -n 1 -r
echo
if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    echo "Restore cancelled."
    exit 0
fi

# Decompress backup file to temporary location
echo "Decompressing backup file..."
gunzip -c "$BACKUP_FILE" > "$TEMP_SQL_FILE"

# Check if decompression was successful
if [ $? -ne 0 ]; then
    echo "Error: Failed to decompress backup file"
    [ -f "$TEMP_SQL_FILE" ] && rm -f "$TEMP_SQL_FILE"
    exit 1
fi

# Get file size for confirmation
FILE_SIZE=$(du -h "$TEMP_SQL_FILE" | cut -f1)
echo "Decompressed SQL file size: $FILE_SIZE"

# Perform restore
echo "Restoring database: $DB_NAME"
echo "This may take a while for large databases..."

mysql -h"$MYSQL_HOST" -P"$MYSQL_PORT" -u"$MYSQL_USER" -p < "$TEMP_SQL_FILE"

# Check if restore was successful
if [ $? -eq 0 ]; then
    echo "Database restore completed successfully!"
    echo "Database '$DB_NAME' has been restored from: $BACKUP_FILE"
else
    echo "Error: Database restore failed!"
    # Clean up temp file
    rm -f "$TEMP_SQL_FILE"
    exit 1
fi

# Clean up temporary file
echo "Cleaning up temporary files..."
rm -f "$TEMP_SQL_FILE"

echo "Restore process completed!"
