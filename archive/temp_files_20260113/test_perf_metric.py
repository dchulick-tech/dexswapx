#!/usr/bin/env python3
import sys

sys.path.insert(0, "./src")

from dexswapx.database.factory import get_database_manager

db = get_database_manager()

# Test the exact insert the enhanced pool_runner is trying
sql = """
    INSERT INTO PerformanceMetrics (
        PmRunnerName, PmRunId, PmOperationType, PmDurationMs,
        PmRecordsProcessed, PmSuccessCount, PmErrorCount
    ) VALUES ('pool_runner', %s, %s, %s, %s, %s, %s)
"""

try:
    db.execute_non_query(sql, ("test-run-123", "batch_process_tokens", 12000, 10, 10, 0))
    print("✅ SUCCESS - Metric logged!")
except Exception as e:
    print(f"❌ ERROR: {e}")
    print(f"Error type: {type(e).__name__}")

# Check if it was inserted
result = db.execute_query("SELECT * FROM PerformanceMetrics WHERE PmRunId = 'test-run-123'", None)
print(f"\nRows found: {len(result.rows)}")
if result.rows:
    print("Data:", result.rows[0])
