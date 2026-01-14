import sys

# Read the file
with open("src/runners/pool_runner.py", "r") as f:
    content = f.read()

# Add the correct import at the top
if "from dexswapx.database.factory import get_database_manager" not in content:
    # Find the import section
    import_line = "from dexswapx.database.config import ConfigManager"
    content = content.replace(
        import_line, import_line + "\nfrom dexswapx.database.factory import get_database_manager"
    )
    print("✅ Added get_database_manager import")

# Fix setup_database_connection function
old_func = '''def setup_database_connection(logger: logging.Logger) -> Any:
    """
    Setup and verify database connection.
    
    Args:
        logger: Logger instance
        
    Returns:
        Database manager instance
        
    Raises:
        ConnectionError: If database connection fails
    """
    try:
        config_mgr = ConfigManager()
        db_mgr = config_mgr.get_database_manager()
        
        # Verify connection
        db_mgr.executor.execute_query("SELECT 1", ())
        logger.info("✅ Database connection verified")
        
        return db_mgr
    except Exception as err:
        logger.error("❌ Database connection failed: %s", err)
        raise ConnectionError("Failed to establish database connection") from err'''

new_func = '''def setup_database_connection(logger: logging.Logger) -> Any:
    """
    Setup and verify database connection.
    
    Args:
        logger: Logger instance
        
    Returns:
        Database manager instance
        
    Raises:
        ConnectionError: If database connection fails
    """
    try:
        db_mgr = get_database_manager()
        
        # Verify connection
        db_mgr.executor.execute_query("SELECT 1", ())
        logger.info("✅ Database connection verified")
        
        return db_mgr
    except Exception as err:
        logger.error("❌ Database connection failed: %s", err)
        raise ConnectionError("Failed to establish database connection") from err'''

content = content.replace(old_func, new_func)
print("✅ Fixed setup_database_connection")

# Write back
with open("src/runners/pool_runner.py", "w") as f:
    f.write(content)

print("✅ Pool runner fixed!")
