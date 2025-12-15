#!/bin/bash

# MySQL Database Backup Script
# Usage: ./backup_db.sh <database_name>

# Check if database name is provided
if [ $# -ne 1 ]; then
    echo "Usage: $0 <database_name>"
    echo "Example: $0 my_database"
    exit 1
fi

# Configuration
DB_NAME=$1
BACKUP_DIR="./data/backup"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
BACKUP_FILE="${BACKUP_DIR}/${DB_NAME}_${TIMESTAMP}.sql"

# MySQL connection settings (can be overridden by environment variables)
MYSQL_USER="${MYSQL_USER:-root}"
MYSQL_HOST="${MYSQL_HOST:-localhost}"
MYSQL_PORT="${MYSQL_PORT:-3306}"

# Create backup directory if it doesn't exist
echo "Creating backup directory: $BACKUP_DIR"
mkdir -p "$BACKUP_DIR"

# Test if database exists
echo "Testing connection to database: $DB_NAME"
mysql -h"$MYSQL_HOST" -P"$MYSQL_PORT" -u"$MYSQL_USER" -p -e "USE $DB_NAME;" 2>/dev/null
if [ $? -ne 0 ]; then
    echo "Error: Cannot connect to database '$DB_NAME'"
    exit 1
fi

# Perform backup
echo "Backing up database: $DB_NAME"
echo "Backup file: ${BACKUP_FILE}.gz"

mysqldump -h"$MYSQL_HOST" -P"$MYSQL_PORT" -u"$MYSQL_USER" -p \
    --single-transaction \
    --routines \
    --triggers \
    --events \
    --hex-blob \
    --complete-insert \
    --add-drop-database \
    --comments \
    --quick \
    --lock-tables=false \
    "$DB_NAME" > "$BACKUP_FILE"

# Check if backup was successful
if [ $? -eq 0 ]; then
    # Compress the backup
    gzip "$BACKUP_FILE"
    
    # Get file size for confirmation
    FILE_SIZE=$(du -h "${BACKUP_FILE}.gz" | cut -f1)
    
    echo "Backup completed successfully!"
    echo "File: ${BACKUP_FILE}.gz"
    echo "Size: $FILE_SIZE"
else
    echo "Error: Backup failed!"
    # Clean up partial backup file if it exists
    [ -f "$BACKUP_FILE" ] && rm -f "$BACKUP_FILE"
    exit 1
fi
