# Manual Update Instructions for pool_runner.py

## File to Edit:
```
/Volumes/SAMDATA/CALLIDUS/DEFI_DEV/projects/dexswapx_source/src/runners/pool_runner.py
```

## Find This Function (around line 57):
```python
def log_error_to_db(db, component: str, message: str, stack_trace: str = None, logger=None):
    """Log error to ErrorLog table"""
    try:
        sql = """
            INSERT INTO ErrorLog (ElComponent, ElSeverity, ElMessage, ElStackTrace)
            VALUES (%s, 'ERROR', %s, %s)
        """
        db.execute_non_query(sql, (component, message, stack_trace))
    except Exception as e:
        if logger:
            logger.debug(f"Could not log error to database: {e}")
```

## Replace With This:
```python
def log_error_to_db(db, component: str, message: str, stack_trace: str = None, logger=None):
    """Log error to ErrorLog table"""
    try:
        import uuid
        sql = """
            INSERT INTO ErrorLog (ElErrorId, ElErrorType, ElSource, ElSeverity, ElMessage, ElStackTrace)
            VALUES (%s, %s, %s, %s, %s, %s)
        """
        error_id = str(uuid.uuid4())
        db.execute_non_query(sql, (error_id, 'system_error', component, 'high', message, stack_trace))
    except Exception as e:
        if logger:
            logger.debug(f"Could not log error to database: {e}")
```

## Changes Made:
1. Added `import uuid` to generate unique ElErrorId
2. Changed `ElComponent` → `ElSource`
3. Changed `'ERROR'` → `'high'` (valid severity: low, medium, high, critical)
4. Added `ElErrorId` and `ElErrorType` to INSERT
5. Added corresponding values in execute_non_query call

## After Editing:

1. Save the file
2. Sync to local:
   ```bash
   cd ~/Wing/Sonic/Dex
   ./sync_from_usb.sh
   ```
3. Run tests:
   ```bash
   export PYTHONPATH="$(pwd)/src"
   pytest -v
   ```

Expected Result: **7 passed, 1 skipped** (87.5% pass rate!)
