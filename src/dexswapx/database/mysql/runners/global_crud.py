import logging
import json
from typing import Dict, Any, List, Optional, Tuple
from datetime import datetime, timezone
from decimal import Decimal

from dexswapx.database.mysql.executor import MySQLQueryExecutor
from dexswapx.database.exceptions import ValidationError, DatabaseError

# =============================================================================
# src/dexswapx/database/mysql/global_crud.py
# =============================================================================
"""
Global CRUD Operations with Session Context Integration
=====================================================
Provides standard CRUD operations that automatically integrate with
session context (@PplRunnerName) for filtering and tracking.
"""

class GlobalCrud:
    def __init__(self, executor: MySQLQueryExecutor):
        self.e = executor
        self.log = logging.getLogger(__name__ + ".global")
        self.runner_name = getattr(executor, 'runner_name', 'unknown')

    # =================================================================
    # SYSTEM EVENTS & LOGGING
    # =================================================================
    
    def log_system_event(self, *, evt_type: str, message: str, meta: Optional[Dict[str, Any]] = None) -> int:
        """Log system event with metadata."""
        sql = """
            INSERT INTO SystemEvents (SeEventType, SeDescription, SeDataJson, SeCreatedAt) 
            VALUES (%s, %s, %s, NOW())
        """
        meta_json = json.dumps(meta) if meta else None
        return self.e.execute_non_query(sql, (evt_type, message, meta_json))

    def log_system_message(self, *, level: str, message: str, ctx: Optional[Dict[str, Any]] = None) -> int:
        """Log system message with context."""
        sql = """
            INSERT INTO SystemLog (SlLevel, SlMessage, SlContext, SlCreatedAt) 
            VALUES (%s, %s, %s, NOW())
        """
        ctx_json = json.dumps(ctx) if ctx else None
        return self.e.execute_non_query(sql, (level, message, ctx_json))

    # =================================================================
    # PERFORMANCE METRICS
    # =================================================================
    
    def record_performance(self, *, runner: str, metric: str, value: float, unit: str = "count") -> int:
        """Record performance metric."""
        sql = """
            INSERT INTO ProcessingPerformanceLog (PplRunnerName, PplMetric, PplValue, PplUnit, PplCreatedAt) 
            VALUES (%s, %s, %s, %s, NOW())
        """
        return self.e.execute_non_query(sql, (runner, metric, float(value), unit))

    def insert_performance_metric(self, *, operation: str, execution_time_ms: int, 
                                memory_usage_mb: Optional[float] = None,
                                cpu_usage_percent: Optional[float] = None,
                                rows_processed: Optional[int] = None,
                                cache_hit_rate: Optional[float] = None,
                                database_connections: Optional[int] = None,
                                api_requests_count: Optional[int] = None,
                                error_count: int = 0,
                                success_rate: float = 100.0,
                                additional_data: Optional[Dict[str, Any]] = None) -> int:
        """Insert comprehensive performance metric."""
        sql = """
            INSERT INTO PerformanceMetrics (
                PmOperation, PmExecutionTimeMs, PmMemoryUsageMb, PmCpuUsagePercent,
                PmRowsProcessed, PmCacheHitRate, PmDatabaseConnections, PmApiRequestsCount,
                PmErrorCount, PmSuccessRate, PmAdditionalData, PmTimestamp
            ) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, NOW())
        """
        
        additional_json = json.dumps(additional_data) if additional_data else None
        
        params = (
            operation, execution_time_ms, memory_usage_mb, cpu_usage_percent,
            rows_processed, cache_hit_rate, database_connections, api_requests_count,
            error_count, success_rate, additional_json
        )
        
        return self.e.execute_non_query(sql, params)

    def upsert_processing_statistics(self, *, name: str, value: int) -> int:
        """Upsert processing statistics."""
        sql = """
            INSERT INTO ProcessingStatistics (PsName, PsCount, CreatedAt, LastModifiedAt)
            VALUES (%s, %s, NOW(), NOW())
            ON DUPLICATE KEY UPDATE PsCount = VALUES(PsCount), LastModifiedAt = CURRENT_TIMESTAMP
        """
        return self.e.execute_non_query(sql, (name, int(value)))

    # =================================================================
    # ALERT RULES MANAGEMENT
    # =================================================================
    
    def insert_alert_rule(self, *, rule_name: str, description: Optional[str] = None,
                         rule_type: str = "threshold", metric_name: str = "",
                         threshold_value: Optional[Decimal] = None,
                         comparison_operator: str = ">", 
                         change_percentage: Optional[Decimal] = None,
                         change_timeframe_minutes: Optional[int] = None,
                         pool_filter: Optional[Dict[str, Any]] = None,
                         token_filter: Optional[Dict[str, Any]] = None,
                         is_active: bool = True, cooldown_minutes: int = 60,
                         max_alerts_per_day: int = 10,
                         actions: Optional[Dict[str, Any]] = None) -> int:
        """Insert new alert rule."""
        sql = """
            INSERT INTO AlertRules (
                ArRuleName, ArDescription, ArRuleType, ArMetricName, ArThresholdValue,
                ArComparisonOperator, ArChangePercentage, ArChangeTimeframeMinutes,
                ArPoolFilter, ArTokenFilter, ArIsActive, ArCooldownMinutes,
                ArMaxAlertsPerDay, ArActions, ArCreatedAt
            ) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, NOW())
        """
        
        params = (
            rule_name, description, rule_type, metric_name, threshold_value,
            comparison_operator, change_percentage, change_timeframe_minutes,
            json.dumps(pool_filter) if pool_filter else None,
            json.dumps(token_filter) if token_filter else None,
            is_active, cooldown_minutes, max_alerts_per_day,
            json.dumps(actions) if actions else None
        )
        
        result = self.e.execute_query("SELECT LAST_INSERT_ID() as id", (), commit=True)
        self.e.execute_non_query(sql, params)
        return int(result.rows[0]['id']) if result.rows else 0

    def update_alert_rule(self, rule_id: int, **kwargs) -> int:
        """Update existing alert rule."""
        if not kwargs:
            return 0
            
        # Build dynamic update query
        set_clauses = []
        params = []
        
        for key, value in kwargs.items():
            if key.startswith('Ar'):  # Alert rule fields
                if key in ['ArPoolFilter', 'ArTokenFilter', 'ArActions'] and value is not None:
                    set_clauses.append(f"{key} = %s")
                    params.append(json.dumps(value))
                else:
                    set_clauses.append(f"{key} = %s")
                    params.append(value)
        
        if not set_clauses:
            return 0
            
        set_clauses.append("ArUpdatedAt = NOW()")
        params.append(rule_id)
        
        sql = f"UPDATE AlertRules SET {', '.join(set_clauses)} WHERE ArKey = %s"
        return self.e.execute_non_query(sql, params)

    def get_alert_rules(self, *, active_only: bool = True, rule_id: Optional[int] = None) -> List[Dict[str, Any]]:
        """Get alert rules with optional filtering."""
        where_clauses = []
        params = []
        
        if active_only:
            where_clauses.append("ArIsActive = TRUE")
            
        if rule_id is not None:
            where_clauses.append("ArKey = %s")
            params.append(rule_id)
        
        where_clause = f"WHERE {' AND '.join(where_clauses)}" if where_clauses else ""
        
        sql = f"""
            SELECT ArKey, ArRuleName, ArDescription, ArRuleType, ArMetricName,
                   ArThresholdValue, ArComparisonOperator, ArChangePercentage,
                   ArChangeTimeframeMinutes, ArPoolFilter, ArTokenFilter,
                   ArIsActive, ArCooldownMinutes, ArMaxAlertsPerDay, ArActions,
                   ArLastTriggeredAt, ArTriggerCount, ArCreatedAt, ArUpdatedAt
            FROM AlertRules {where_clause}
            ORDER BY ArCreatedAt DESC
        """
        
        result = self.e.execute_query(sql, params)
        
        # Parse JSON fields
        for row in result.rows:
            for json_field in ['ArPoolFilter', 'ArTokenFilter', 'ArActions']:
                if row.get(json_field):
                    try:
                        row[json_field] = json.loads(row[json_field])
                    except (json.JSONDecodeError, TypeError):
                        row[json_field] = {}
                        
        return result.rows

    def update_alert_rule_trigger(self, *, rule_id: int) -> int:
        """Update alert rule trigger timestamp and count."""
        sql = """
            UPDATE AlertRules 
            SET ArTriggerCount = ArTriggerCount + 1,
                ArLastTriggeredAt = NOW(),
                ArUpdatedAt = NOW()
            WHERE ArKey = %s
        """
        return self.e.execute_non_query(sql, (rule_id,))

    def delete_alert_rule(self, rule_id: int) -> int:
        """Delete alert rule (soft delete by setting inactive)."""
        sql = """
            UPDATE AlertRules 
            SET ArIsActive = FALSE, ArUpdatedAt = NOW()
            WHERE ArKey = %s
        """
        return self.e.execute_non_query(sql, (rule_id,))

    # =================================================================
    # ALERT HISTORY MANAGEMENT
    # =================================================================
    
    def insert_alert_history(self, *, rule_id: int, title: str, message: str,
                           severity: str = "medium", pool_key: Optional[int] = None,
                           token_key: Optional[int] = None,
                           trigger_value: Optional[float] = None,
                           previous_value: Optional[float] = None,
                           threshold_value: Optional[float] = None,
                           alert_data: Optional[Dict[str, Any]] = None) -> int:
        """Insert alert history record."""
        sql = """
            INSERT INTO AlertHistory (
                AhRuleID, AhPoKey, AhTkKey, AhAlertTitle, AhAlertMessage,
                AhSeverity, AhTriggerValue, AhPreviousValue, AhThresholdValue,
                AhAlertData, AhStatus, AhCreatedAt
            ) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, 'active', NOW())
        """
        
        params = (
            rule_id, pool_key, token_key, title, message, severity,
            trigger_value, previous_value, threshold_value,
            json.dumps(alert_data) if alert_data else None
        )
        
        self.e.execute_non_query(sql, params)
        result = self.e.execute_query("SELECT LAST_INSERT_ID() as id")
        return int(result.rows[0]['id']) if result.rows else 0

    def update_alert_status(self, alert_id: int, status: str, 
                          response_time: Optional[float] = None) -> int:
        """Update alert status (acknowledge, resolve, etc.)."""
        sql = """
            UPDATE AlertHistory 
            SET AhStatus = %s, 
                AhResponseTime = %s,
                AhResolvedAt = CASE WHEN %s IN ('resolved', 'false_positive') THEN NOW() ELSE AhResolvedAt END
            WHERE AhKey = %s
        """
        return self.e.execute_non_query(sql, (status, response_time, status, alert_id))

    def get_alert_history(self, *, rule_id: Optional[int] = None, 
                         status: Optional[str] = None,
                         severity: Optional[str] = None,
                         hours_back: Optional[int] = None,
                         limit: int = 100) -> List[Dict[str, Any]]:
        """Get alert history with optional filtering."""
        where_clauses = []
        params = []
        
        if rule_id is not None:
            where_clauses.append("AhRuleID = %s")
            params.append(rule_id)
            
        if status is not None:
            where_clauses.append("AhStatus = %s")
            params.append(status)
            
        if severity is not None:
            where_clauses.append("AhSeverity = %s")
            params.append(severity)
            
        if hours_back is not None:
            where_clauses.append("AhCreatedAt >= DATE_SUB(NOW(), INTERVAL %s HOUR)")
            params.append(hours_back)
        
        where_clause = f"WHERE {' AND '.join(where_clauses)}" if where_clauses else ""
        
        sql = f"""
            SELECT ah.*, ar.ArRuleName, ar.ArMetricName
            FROM AlertHistory ah
            LEFT JOIN AlertRules ar ON ah.AhRuleID = ar.ArKey
            {where_clause}
            ORDER BY ah.AhCreatedAt DESC
            LIMIT %s
        """
        params.append(limit)
        
        result = self.e.execute_query(sql, params)
        
        # Parse JSON alert data
        for row in result.rows:
            if row.get('AhAlertData'):
                try:
                    row['AhAlertData'] = json.loads(row['AhAlertData'])
                except (json.JSONDecodeError, TypeError):
                    row['AhAlertData'] = {}
                    
        return result.rows

    def get_alert_statistics(self, hours_back: int = 24) -> Dict[str, Any]:
        """Get alert system statistics."""
        sql = """
            SELECT 
                COUNT(*) as total_alerts,
                COUNT(CASE WHEN AhStatus = 'active' THEN 1 END) as active_alerts,
                COUNT(CASE WHEN AhStatus = 'resolved' THEN 1 END) as resolved_alerts,
                COUNT(CASE WHEN AhSeverity = 'critical' THEN 1 END) as critical_alerts,
                COUNT(CASE WHEN AhSeverity = 'high' THEN 1 END) as high_alerts,
                COUNT(CASE WHEN AhSeverity = 'medium' THEN 1 END) as medium_alerts,
                COUNT(CASE WHEN AhSeverity = 'low' THEN 1 END) as low_alerts,
                AVG(AhResponseTime) as avg_response_time
            FROM AlertHistory
            WHERE AhCreatedAt >= DATE_SUB(NOW(), INTERVAL %s HOUR)
        """
        
        result = self.e.execute_query(sql, (hours_back,))
        return result.rows[0] if result.rows else {}

    # =================================================================
    # METRIC QUERIES FOR ALERT EVALUATION
    # =================================================================
    
    def get_metric_value(self, metric_name: str) -> Optional[float]:
        """Get current value for a named metric."""
        metric_queries = {
            'active_pools_count': "SELECT COUNT(*) as value FROM Pools WHERE PoIsActive = TRUE",
            'active_tokens_count': "SELECT COUNT(*) as value FROM Tokens WHERE TkIsActive = TRUE",
            'avg_pool_tvl': "SELECT AVG(PoTvl) as value FROM Pools WHERE PoIsActive = TRUE AND PoTvl > 0",
            'failed_processing_count': "SELECT COUNT(*) as value FROM WalletProcessingState WHERE WpsStatus = 'failed'",
            'high_value_pools': "SELECT COUNT(*) as value FROM Pools WHERE PoTvl > 1000000",
            'unresolved_errors': "SELECT COUNT(*) as value FROM ErrorLog WHERE ElIsResolved = FALSE",
            'recent_errors': "SELECT COUNT(*) as value FROM ErrorLog WHERE ElLastOccurredAt >= DATE_SUB(NOW(), INTERVAL 1 HOUR)",
            'lcw_sync_failures': "SELECT COUNT(*) as value FROM Tokens WHERE TkLcwSyncStatus = 'failed'",
            'avg_processing_time': """
                SELECT AVG(PmExecutionTimeMs) as value 
                FROM PerformanceMetrics 
                WHERE PmTimestamp >= DATE_SUB(NOW(), INTERVAL 1 HOUR)
            """,
            'cache_hit_rate': """
                SELECT AVG(PmCacheHitRate) as value 
                FROM PerformanceMetrics 
                WHERE PmTimestamp >= DATE_SUB(NOW(), INTERVAL 1 HOUR) 
                  AND PmCacheHitRate IS NOT NULL
            """
        }
        
        query = metric_queries.get(metric_name)
        if not query:
            self.log.warning(f"Unknown metric: {metric_name}")
            return None
        
        try:
            result = self.e.execute_query(query)
            if result.rows and result.rows[0].get('value') is not None:
                return float(result.rows[0]['value'])
        except Exception as e:
            self.log.error(f"Error getting metric {metric_name}: {e}")
        
        return None

    def get_performance_stats(self, operation: str, hours_back: int = 1) -> Dict[str, Any]:
        """Get performance statistics for an operation."""
        sql = """
            SELECT 
                COUNT(*) as operation_count,
                AVG(PmExecutionTimeMs) as avg_execution_time,
                MAX(PmExecutionTimeMs) as max_execution_time,
                MIN(PmExecutionTimeMs) as min_execution_time,
                SUM(PmErrorCount) as total_errors,
                AVG(PmSuccessRate) as avg_success_rate
            FROM PerformanceMetrics
            WHERE PmOperation = %s 
              AND PmTimestamp >= DATE_SUB(NOW(), INTERVAL %s HOUR)
        """
        
        result = self.e.execute_query(sql, (operation, hours_back))
        return result.rows[0] if result.rows else {}

    def check_operation_rate(self, operation: str, window_minutes: int) -> int:
        """Check operation count in time window."""
        sql = """
            SELECT COUNT(*) as count
            FROM ProcessingPerformanceLog
            WHERE PplOperation = %s
              AND PplTimestamp >= (CURRENT_TIMESTAMP - INTERVAL %s MINUTE)
        """
        
        result = self.e.execute_query(sql, (operation, window_minutes))
        return int(result.rows[0]['count']) if result.rows else 0

    def get_operation_percentile(self, operation: str, limit: int = 50) -> List[float]:
        """Get recent operation durations for percentile calculation."""
        sql = """
            SELECT PplDurationMs
            FROM ProcessingPerformanceLog
            WHERE PplOperation = %s
              AND PplDurationMs IS NOT NULL
            ORDER BY PplKey DESC
            LIMIT %s
        """
        
        result = self.e.execute_query(sql, (operation, limit))
        return [float(row['PplDurationMs']) for row in result.rows if row.get('PplDurationMs')]

    # =================================================================
    # SYSTEM HEALTH QUERIES
    # =================================================================
    
    def get_system_health_metrics(self) -> Dict[str, Any]:
        """Get comprehensive system health metrics."""
        sql = """
            SELECT 
                (SELECT COUNT(*) FROM Tokens WHERE TkIsActive = TRUE) as active_tokens,
                (SELECT COUNT(*) FROM Pools WHERE PoIsActive = TRUE) as active_pools,
                (SELECT COUNT(*) FROM Tokens WHERE TkLcwSyncStatus = 'success' 
                 AND TkLcwLastSync >= DATE_SUB(NOW(), INTERVAL 2 HOUR)) as tokens_synced_recently,
                (SELECT COUNT(*) FROM Tokens WHERE TkLcwSyncStatus = 'failed') as tokens_sync_failed,
                (SELECT COUNT(*) FROM ErrorLog WHERE ElIsResolved = FALSE) as unresolved_errors,
                (SELECT COUNT(*) FROM ErrorLog WHERE ElLastOccurredAt >= DATE_SUB(NOW(), INTERVAL 1 HOUR)) as errors_last_hour,
                (SELECT AVG(PmExecutionTimeMs) FROM PerformanceMetrics 
                 WHERE PmTimestamp >= DATE_SUB(NOW(), INTERVAL 1 HOUR)) as avg_execution_time_ms,
                (SELECT AVG(PmCacheHitRate) FROM PerformanceMetrics 
                 WHERE PmTimestamp >= DATE_SUB(NOW(), INTERVAL 1 HOUR) AND PmCacheHitRate IS NOT NULL) as avg_cache_hit_rate
        """
        
        result = self.e.execute_query(sql)
        return result.rows[0] if result.rows else {}

    # =================================================================
    # GENERAL CRUD OPERATIONS (LEGACY COMPATIBILITY)
    # =================================================================
    
    def create_alert(self, *, rule: str, severity: str, message: str) -> int:
        """Legacy alert creation method."""
        sql = """
            INSERT INTO AlertHistory (AhAlertTitle, AhSeverity, AhAlertMessage, AhCreatedAt) 
            VALUES (%s, %s, %s, NOW())
        """
        self.e.execute_non_query(sql, (rule, severity, message))
        result = self.e.execute_query("SELECT LAST_INSERT_ID() as id")
        return int(result.rows[0]['id']) if result.rows else 0

class MySQLCrudOperations:
    """
    Global CRUD operations with automatic session context integration.
    All operations are automatically tagged with runner context.
    """
    
    # Table whitelist for security (from current _CRUD_ALLOWED_TABLES)
    ALLOWED_TABLES = {
        "Tokens", "Pools", "TokenPriceHistory", "PoolPriceHistory", 
        "PoolLinks", "PoolImages", "Wallets", "Transactions", 
        "ProcessingQueue", "ProcessingStatistics", "SystemLog"
    }
    
    def __init__(self, query_executor: MySQLQueryExecutor):
        """Initialize CRUD operations with query executor."""
        self.executor = query_executor
        self.runner_name = query_executor.runner_name
        self.logger = logging.getLogger(f"{__name__}.{self.runner_name}")
    
    def insert_row(self, table: str, data: Dict[str, Any], 
                  auto_add_runner_context: bool = True) -> int:
        """
        Insert single row with automatic runner context.
        
        Args:
            table: Target table name
            data: Data to insert
            auto_add_runner_context: Automatically add runner context fields
            
        Returns:
            int: Last insert ID
        """
        self._validate_table_and_columns(table, list(data.keys()))
        
        # Automatically add runner context if table supports it
        if auto_add_runner_context and self._table_has_runner_fields(table):
            data = dict(data)  # Don't modify original
            data['CreatedByRunner'] = self.runner_name
            data['LastModifiedByRunner'] = self.runner_name
        
        columns = list(data.keys())
        placeholders = ", ".join(["%s"] * len(columns))
        column_list = ", ".join(f"`{c}`" for c in columns)
        
        sql = f"INSERT INTO `{table}` ({column_list}) VALUES ({placeholders})"
        values = tuple(data[c] for c in columns)
        
        # Execute and get last insert ID
        self.executor.execute_non_query(sql, values)
        
        # Get the last insert ID
        result = self.executor.execute_query("SELECT LAST_INSERT_ID() as id")
        return int(result.rows[0]['id']) if result.rows else 0
    
    def update_row(self, table: str, where: Dict[str, Any], 
                  data: Dict[str, Any], auto_add_runner_context: bool = True) -> int:
        """
        Update rows with automatic runner context.
        
        Args:
            table: Target table name
            where: WHERE clause conditions
            data: Data to update
            auto_add_runner_context: Automatically add runner modification tracking
            
        Returns:
            int: Number of affected rows
        """
        if not data:
            return 0
            
        self._validate_table_and_columns(table, list(data.keys()) + list(where.keys()))
        
        # Automatically add runner context
        if auto_add_runner_context and self._table_has_runner_fields(table):
            data = dict(data)  # Don't modify original
            data['LastModifiedByRunner'] = self.runner_name
            # handled inline in SQL set_clause
        
        set_columns = list(data.keys())
        where_columns = list(where.keys())
        
        set_clause = ", ".join(
            "`LastModifiedAt`=CURRENT_TIMESTAMP" if c=="LastModifiedAt" else f"`{c}`=%s"
            for c in set_columns
        )
        where_clause = " AND ".join(f"`{c}`=%s" for c in where_columns)
        
        sql = f"UPDATE `{table}` SET {set_clause} WHERE {where_clause}"
        params = tuple(data[c] for c in set_columns) + tuple(where[c] for c in where_columns)
        
        return self.executor.execute_non_query(sql, params)
    
    def upsert_row(self, table: str, data: Dict[str, Any], 
                  update_keys: Optional[List[str]] = None,
                  auto_add_runner_context: bool = True) -> int:
        """
        INSERT ... ON DUPLICATE KEY UPDATE with runner context.
        
        Args:
            table: Target table name
            data: Data to upsert
            update_keys: Keys to update on duplicate (if None, updates all except primary key)
            auto_add_runner_context: Automatically add runner context
            
        Returns:
            int: Last insert ID (insert) or affected rows (update)
        """
        if not data:
            raise ValidationError("upsert_row: 'data' cannot be empty.")
            
        self._validate_table_and_columns(table, list(data.keys()))
        
        # Add runner context
        if auto_add_runner_context and self._table_has_runner_fields(table):
            data = dict(data)  # Don't modify original
            data['CreatedByRunner'] = self.runner_name
            data['LastModifiedByRunner'] = self.runner_name
        
        columns = list(data.keys())
        placeholders = ", ".join(["%s"] * len(columns))
        column_list = ", ".join(f"`{c}`" for c in columns)
        
        # Build ON DUPLICATE KEY UPDATE clause
        if update_keys is None:
            update_keys = [k for k in columns if not k.endswith('Id')]  # Exclude primary keys
        
        update_clause = ", ".join(f"`{k}`=VALUES(`{k}`)" for k in update_keys if k in columns)
        
        sql = f"""
            INSERT INTO `{table}` ({column_list}) 
            VALUES ({placeholders})
            ON DUPLICATE KEY UPDATE {update_clause}
        """
        
        values = tuple(data[c] for c in columns)
        
        # Execute and get result
        affected_rows = self.executor.execute_non_query(sql, values)
        
        if affected_rows == 1:
            # New insert - get last insert ID
            result = self.executor.execute_query("SELECT LAST_INSERT_ID() as id")
            return int(result.rows[0]['id']) if result.rows else 0
        else:
            # Update - return affected rows
            return affected_rows
    
    def select_rows(self, table: str, where: Optional[Dict[str, Any]] = None, 
                   columns: Optional[List[str]] = None, 
                   limit: Optional[int] = None,
                   order_by: Optional[str] = None,
                   filter_by_runner: bool = False) -> List[Dict[str, Any]]:
        """
        Select rows with optional runner filtering.
        
        Args:
            table: Target table name
            where: WHERE clause conditions
            columns: Columns to select (None for all)
            limit: Maximum number of rows
            order_by: ORDER BY clause
            filter_by_runner: Automatically filter by current runner
            
        Returns:
            List[Dict]: Query results
        """
        self._validate_table_name(table)
        
        # Build SELECT clause
        if columns:
            self._validate_column_names(columns)
            column_list = ", ".join(f"`{c}`" for c in columns)
        else:
            column_list = "*"
        
        sql = f"SELECT {column_list} FROM `{table}`"
        params = []
        
        # Build WHERE clause
        where_conditions = []
        if where:
            self._validate_column_names(list(where.keys()))
            for key, value in where.items():
                where_conditions.append(f"`{key}` = %s")
                params.append(value)
        
        # Add runner filtering if requested and table supports it
        if filter_by_runner and self._table_has_runner_fields(table):
            where_conditions.append("`CreatedByRunner` = %s")
            params.append(self.runner_name)
        
        if where_conditions:
            sql += " WHERE " + " AND ".join(where_conditions)
        
        # Add ORDER BY
        if order_by:
            sql += f" ORDER BY {order_by}"
        
        # Add LIMIT
        if limit:
            sql += f" LIMIT {int(limit)}"
        
        result = self.executor.execute_query(sql, tuple(params) if params else None)
        return result.rows
    
    def delete_rows(self, table: str, where: Dict[str, Any],
                   limit_to_runner: bool = True) -> int:
        """
        Delete rows with optional runner safety limit.
        
        Args:
            table: Target table name
            where: WHERE clause conditions
            limit_to_runner: Only allow deleting rows created by current runner
            
        Returns:
            int: Number of deleted rows
        """
        if not where:
            raise ValidationError("delete_rows: WHERE conditions required for safety")
            
        self._validate_table_and_columns(table, list(where.keys()))
        
        where_conditions = []
        params = []
        
        for key, value in where.items():
            where_conditions.append(f"`{key}` = %s")
            params.append(value)
        
        # Add runner safety limit
        if limit_to_runner and self._table_has_runner_fields(table):
            where_conditions.append("`CreatedByRunner` = %s")
            params.append(self.runner_name)
        
        where_clause = " AND ".join(where_conditions)
        sql = f"DELETE FROM `{table}` WHERE {where_clause}"
        
        return self.executor.execute_non_query(sql, tuple(params))
    
    def _validate_table_name(self, table: str):
        """Validate table name for security."""
        if table not in self.ALLOWED_TABLES:
            raise ValidationError(f"Table {table!r} is not allowed for CRUD operations.")
    
    def _validate_column_names(self, columns: List[str]):
        """Validate column names for security."""
        for col in columns:
            if not col or not col.replace("_", "").replace(".", "").isalnum():
                raise ValidationError(f"Unsafe column name: {col!r}")
    
    def _validate_table_and_columns(self, table: str, columns: List[str]):
        """Validate both table and column names."""
        self._validate_table_name(table)
        self._validate_column_names(columns)
    
    def _table_has_runner_fields(self, table: str) -> bool:
        """Check if table has runner context fields."""
        # Tables that support runner context tracking
        runner_aware_tables = {
            "Transactions", "ProcessingQueue", "SystemLog", 
            "TokenPriceHistory", "PoolPriceHistory"
        }
        return table in runner_aware_tables
    
    # =================================================================
    # SYSTEM EVENTS & LOGGING
    # =================================================================
    
    def log_system_event(self, *, evt_type: str, message: str, meta: Optional[Dict[str, Any]] = None) -> int:
        """Log system event with metadata."""
        sql = """
            INSERT INTO SystemEvents (SeEventType, SeDescription, SeDataJson, SeCreatedAt) 
            VALUES (%s, %s, %s, NOW())
        """
        meta_json = json.dumps(meta) if meta else None
        return self.e.execute_non_query(sql, (evt_type, message, meta_json))

    def log_system_message(self, *, level: str, message: str, ctx: Optional[Dict[str, Any]] = None) -> int:
        """Log system message with context."""
        sql = """
            INSERT INTO SystemLog (SlLevel, SlMessage, SlContext, SlCreatedAt) 
            VALUES (%s, %s, %s, NOW())
        """
        ctx_json = json.dumps(ctx) if ctx else None
        return self.e.execute_non_query(sql, (level, message, ctx_json))

    # =================================================================
    # PERFORMANCE METRICS
    # =================================================================
    
    def record_performance(self, *, runner: str, metric: str, value: float, unit: str = "count") -> int:
        """Record performance metric."""
        sql = """
            INSERT INTO ProcessingPerformanceLog (PplRunnerName, PplMetric, PplValue, PplUnit, PplCreatedAt) 
            VALUES (%s, %s, %s, %s, NOW())
        """
        return self.e.execute_non_query(sql, (runner, metric, float(value), unit))

    def insert_performance_metric(self, *, operation: str, execution_time_ms: int, 
                                memory_usage_mb: Optional[float] = None,
                                cpu_usage_percent: Optional[float] = None,
                                rows_processed: Optional[int] = None,
                                cache_hit_rate: Optional[float] = None,
                                database_connections: Optional[int] = None,
                                api_requests_count: Optional[int] = None,
                                error_count: int = 0,
                                success_rate: float = 100.0,
                                additional_data: Optional[Dict[str, Any]] = None) -> int:
        """Insert comprehensive performance metric."""
        sql = """
            INSERT INTO PerformanceMetrics (
                PmOperation, PmExecutionTimeMs, PmMemoryUsageMb, PmCpuUsagePercent,
                PmRowsProcessed, PmCacheHitRate, PmDatabaseConnections, PmApiRequestsCount,
                PmErrorCount, PmSuccessRate, PmAdditionalData, PmTimestamp
            ) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, NOW())
        """
        
        additional_json = json.dumps(additional_data) if additional_data else None
        
        params = (
            operation, execution_time_ms, memory_usage_mb, cpu_usage_percent,
            rows_processed, cache_hit_rate, database_connections, api_requests_count,
            error_count, success_rate, additional_json
        )
        
        return self.e.execute_non_query(sql, params)

    def upsert_processing_statistics(self, *, name: str, value: int) -> int:
        """Upsert processing statistics."""
        sql = """
            INSERT INTO ProcessingStatistics (PsName, PsCount, CreatedAt, LastModifiedAt)
            VALUES (%s, %s, NOW(), NOW())
            ON DUPLICATE KEY UPDATE PsCount = VALUES(PsCount), LastModifiedAt = CURRENT_TIMESTAMP
        """
        return self.e.execute_non_query(sql, (name, int(value)))

    # =================================================================
    # ALERT RULES MANAGEMENT
    # =================================================================
    
    def insert_alert_rule(self, *, rule_name: str, description: Optional[str] = None,
                         rule_type: str = "threshold", metric_name: str = "",
                         threshold_value: Optional[Decimal] = None,
                         comparison_operator: str = ">", 
                         change_percentage: Optional[Decimal] = None,
                         change_timeframe_minutes: Optional[int] = None,
                         pool_filter: Optional[Dict[str, Any]] = None,
                         token_filter: Optional[Dict[str, Any]] = None,
                         is_active: bool = True, cooldown_minutes: int = 60,
                         max_alerts_per_day: int = 10,
                         actions: Optional[Dict[str, Any]] = None) -> int:
        """Insert new alert rule."""
        sql = """
            INSERT INTO AlertRules (
                ArRuleName, ArDescription, ArRuleType, ArMetricName, ArThresholdValue,
                ArComparisonOperator, ArChangePercentage, ArChangeTimeframeMinutes,
                ArPoolFilter, ArTokenFilter, ArIsActive, ArCooldownMinutes,
                ArMaxAlertsPerDay, ArActions, ArCreatedAt
            ) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, NOW())
        """
        
        params = (
            rule_name, description, rule_type, metric_name, threshold_value,
            comparison_operator, change_percentage, change_timeframe_minutes,
            json.dumps(pool_filter) if pool_filter else None,
            json.dumps(token_filter) if token_filter else None,
            is_active, cooldown_minutes, max_alerts_per_day,
            json.dumps(actions) if actions else None
        )
        
        result = self.e.execute_query("SELECT LAST_INSERT_ID() as id", (), commit=True)
        self.e.execute_non_query(sql, params)
        return int(result.rows[0]['id']) if result.rows else 0

    def update_alert_rule(self, rule_id: int, **kwargs) -> int:
        """Update existing alert rule."""
        if not kwargs:
            return 0
            
        # Build dynamic update query
        set_clauses = []
        params = []
        
        for key, value in kwargs.items():
            if key.startswith('Ar'):  # Alert rule fields
                if key in ['ArPoolFilter', 'ArTokenFilter', 'ArActions'] and value is not None:
                    set_clauses.append(f"{key} = %s")
                    params.append(json.dumps(value))
                else:
                    set_clauses.append(f"{key} = %s")
                    params.append(value)
        
        if not set_clauses:
            return 0
            
        set_clauses.append("ArUpdatedAt = NOW()")
        params.append(rule_id)
        
        sql = f"UPDATE AlertRules SET {', '.join(set_clauses)} WHERE ArKey = %s"
        return self.e.execute_non_query(sql, params)

    def get_alert_rules(self, *, active_only: bool = True, rule_id: Optional[int] = None) -> List[Dict[str, Any]]:
        """Get alert rules with optional filtering."""
        where_clauses = []
        params = []
        
        if active_only:
            where_clauses.append("ArIsActive = TRUE")
            
        if rule_id is not None:
            where_clauses.append("ArKey = %s")
            params.append(rule_id)
        
        where_clause = f"WHERE {' AND '.join(where_clauses)}" if where_clauses else ""
        
        sql = f"""
            SELECT ArKey, ArRuleName, ArDescription, ArRuleType, ArMetricName,
                   ArThresholdValue, ArComparisonOperator, ArChangePercentage,
                   ArChangeTimeframeMinutes, ArPoolFilter, ArTokenFilter,
                   ArIsActive, ArCooldownMinutes, ArMaxAlertsPerDay, ArActions,
                   ArLastTriggeredAt, ArTriggerCount, ArCreatedAt, ArUpdatedAt
            FROM AlertRules {where_clause}
            ORDER BY ArCreatedAt DESC
        """
        
        result = self.e.execute_query(sql, params)
        
        # Parse JSON fields
        for row in result.rows:
            for json_field in ['ArPoolFilter', 'ArTokenFilter', 'ArActions']:
                if row.get(json_field):
                    try:
                        row[json_field] = json.loads(row[json_field])
                    except (json.JSONDecodeError, TypeError):
                        row[json_field] = {}
                        
        return result.rows

    def update_alert_rule_trigger(self, *, rule_id: int) -> int:
        """Update alert rule trigger timestamp and count."""
        sql = """
            UPDATE AlertRules 
            SET ArTriggerCount = ArTriggerCount + 1,
                ArLastTriggeredAt = NOW(),
                ArUpdatedAt = NOW()
            WHERE ArKey = %s
        """
        return self.e.execute_non_query(sql, (rule_id,))

    def delete_alert_rule(self, rule_id: int) -> int:
        """Delete alert rule (soft delete by setting inactive)."""
        sql = """
            UPDATE AlertRules 
            SET ArIsActive = FALSE, ArUpdatedAt = NOW()
            WHERE ArKey = %s
        """
        return self.e.execute_non_query(sql, (rule_id,))

    # =================================================================
    # ALERT HISTORY MANAGEMENT
    # =================================================================
    
    def insert_alert_history(self, *, rule_id: int, title: str, message: str,
                           severity: str = "medium", pool_key: Optional[int] = None,
                           token_key: Optional[int] = None,
                           trigger_value: Optional[float] = None,
                           previous_value: Optional[float] = None,
                           threshold_value: Optional[float] = None,
                           alert_data: Optional[Dict[str, Any]] = None) -> int:
        """Insert alert history record."""
        sql = """
            INSERT INTO AlertHistory (
                AhRuleID, AhPoKey, AhTkKey, AhAlertTitle, AhAlertMessage,
                AhSeverity, AhTriggerValue, AhPreviousValue, AhThresholdValue,
                AhAlertData, AhStatus, AhCreatedAt
            ) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, 'active', NOW())
        """
        
        params = (
            rule_id, pool_key, token_key, title, message, severity,
            trigger_value, previous_value, threshold_value,
            json.dumps(alert_data) if alert_data else None
        )
        
        self.e.execute_non_query(sql, params)
        result = self.e.execute_query("SELECT LAST_INSERT_ID() as id")
        return int(result.rows[0]['id']) if result.rows else 0

    def update_alert_status(self, alert_id: int, status: str, 
                          response_time: Optional[float] = None) -> int:
        """Update alert status (acknowledge, resolve, etc.)."""
        sql = """
            UPDATE AlertHistory 
            SET AhStatus = %s, 
                AhResponseTime = %s,
                AhResolvedAt = CASE WHEN %s IN ('resolved', 'false_positive') THEN NOW() ELSE AhResolvedAt END
            WHERE AhKey = %s
        """
        return self.e.execute_non_query(sql, (status, response_time, status, alert_id))

    def get_alert_history(self, *, rule_id: Optional[int] = None, 
                         status: Optional[str] = None,
                         severity: Optional[str] = None,
                         hours_back: Optional[int] = None,
                         limit: int = 100) -> List[Dict[str, Any]]:
        """Get alert history with optional filtering."""
        where_clauses = []
        params = []
        
        if rule_id is not None:
            where_clauses.append("AhRuleID = %s")
            params.append(rule_id)
            
        if status is not None:
            where_clauses.append("AhStatus = %s")
            params.append(status)
            
        if severity is not None:
            where_clauses.append("AhSeverity = %s")
            params.append(severity)
            
        if hours_back is not None:
            where_clauses.append("AhCreatedAt >= DATE_SUB(NOW(), INTERVAL %s HOUR)")
            params.append(hours_back)
        
        where_clause = f"WHERE {' AND '.join(where_clauses)}" if where_clauses else ""
        
        sql = f"""
            SELECT ah.*, ar.ArRuleName, ar.ArMetricName
            FROM AlertHistory ah
            LEFT JOIN AlertRules ar ON ah.AhRuleID = ar.ArKey
            {where_clause}
            ORDER BY ah.AhCreatedAt DESC
            LIMIT %s
        """
        params.append(limit)
        
        result = self.e.execute_query(sql, params)
        
        # Parse JSON alert data
        for row in result.rows:
            if row.get('AhAlertData'):
                try:
                    row['AhAlertData'] = json.loads(row['AhAlertData'])
                except (json.JSONDecodeError, TypeError):
                    row['AhAlertData'] = {}
                    
        return result.rows

    def get_alert_statistics(self, hours_back: int = 24) -> Dict[str, Any]:
        """Get alert system statistics."""
        sql = """
            SELECT 
                COUNT(*) as total_alerts,
                COUNT(CASE WHEN AhStatus = 'active' THEN 1 END) as active_alerts,
                COUNT(CASE WHEN AhStatus = 'resolved' THEN 1 END) as resolved_alerts,
                COUNT(CASE WHEN AhSeverity = 'critical' THEN 1 END) as critical_alerts,
                COUNT(CASE WHEN AhSeverity = 'high' THEN 1 END) as high_alerts,
                COUNT(CASE WHEN AhSeverity = 'medium' THEN 1 END) as medium_alerts,
                COUNT(CASE WHEN AhSeverity = 'low' THEN 1 END) as low_alerts,
                AVG(AhResponseTime) as avg_response_time
            FROM AlertHistory
            WHERE AhCreatedAt >= DATE_SUB(NOW(), INTERVAL %s HOUR)
        """
        
        result = self.e.execute_query(sql, (hours_back,))
        return result.rows[0] if result.rows else {}

    # =================================================================
    # METRIC QUERIES FOR ALERT EVALUATION
    # =================================================================
    
    def get_metric_value(self, metric_name: str) -> Optional[float]:
        """Get current value for a named metric."""
        metric_queries = {
            'active_pools_count': "SELECT COUNT(*) as value FROM Pools WHERE PoIsActive = TRUE",
            'active_tokens_count': "SELECT COUNT(*) as value FROM Tokens WHERE TkIsActive = TRUE",
            'avg_pool_tvl': "SELECT AVG(PoTvl) as value FROM Pools WHERE PoIsActive = TRUE AND PoTvl > 0",
            'failed_processing_count': "SELECT COUNT(*) as value FROM WalletProcessingState WHERE WpsStatus = 'failed'",
            'high_value_pools': "SELECT COUNT(*) as value FROM Pools WHERE PoTvl > 1000000",
            'unresolved_errors': "SELECT COUNT(*) as value FROM ErrorLog WHERE ElIsResolved = FALSE",
            'recent_errors': "SELECT COUNT(*) as value FROM ErrorLog WHERE ElLastOccurredAt >= DATE_SUB(NOW(), INTERVAL 1 HOUR)",
            'lcw_sync_failures': "SELECT COUNT(*) as value FROM Tokens WHERE TkLcwSyncStatus = 'failed'",
            'avg_processing_time': """
                SELECT AVG(PmExecutionTimeMs) as value 
                FROM PerformanceMetrics 
                WHERE PmTimestamp >= DATE_SUB(NOW(), INTERVAL 1 HOUR)
            """,
            'cache_hit_rate': """
                SELECT AVG(PmCacheHitRate) as value 
                FROM PerformanceMetrics 
                WHERE PmTimestamp >= DATE_SUB(NOW(), INTERVAL 1 HOUR) 
                  AND PmCacheHitRate IS NOT NULL
            """
        }
        
        query = metric_queries.get(metric_name)
        if not query:
            self.log.warning(f"Unknown metric: {metric_name}")
            return None
        
        try:
            result = self.e.execute_query(query)
            if result.rows and result.rows[0].get('value') is not None:
                return float(result.rows[0]['value'])
        except Exception as e:
            self.log.error(f"Error getting metric {metric_name}: {e}")
        
        return None

    def get_performance_stats(self, operation: str, hours_back: int = 1) -> Dict[str, Any]:
        """Get performance statistics for an operation."""
        sql = """
            SELECT 
                COUNT(*) as operation_count,
                AVG(PmExecutionTimeMs) as avg_execution_time,
                MAX(PmExecutionTimeMs) as max_execution_time,
                MIN(PmExecutionTimeMs) as min_execution_time,
                SUM(PmErrorCount) as total_errors,
                AVG(PmSuccessRate) as avg_success_rate
            FROM PerformanceMetrics
            WHERE PmOperation = %s 
              AND PmTimestamp >= DATE_SUB(NOW(), INTERVAL %s HOUR)
        """
        
        result = self.e.execute_query(sql, (operation, hours_back))
        return result.rows[0] if result.rows else {}

    def check_operation_rate(self, operation: str, window_minutes: int) -> int:
        """Check operation count in time window."""
        sql = """
            SELECT COUNT(*) as count
            FROM ProcessingPerformanceLog
            WHERE PplOperation = %s
              AND PplTimestamp >= (CURRENT_TIMESTAMP - INTERVAL %s MINUTE)
        """
        
        result = self.e.execute_query(sql, (operation, window_minutes))
        return int(result.rows[0]['count']) if result.rows else 0

    def get_operation_percentile(self, operation: str, limit: int = 50) -> List[float]:
        """Get recent operation durations for percentile calculation."""
        sql = """
            SELECT PplDurationMs
            FROM ProcessingPerformanceLog
            WHERE PplOperation = %s
              AND PplDurationMs IS NOT NULL
            ORDER BY PplKey DESC
            LIMIT %s
        """
        
        result = self.e.execute_query(sql, (operation, limit))
        return [float(row['PplDurationMs']) for row in result.rows if row.get('PplDurationMs')]

    # =================================================================
    # SYSTEM HEALTH QUERIES
    # =================================================================
    
    def get_system_health_metrics(self) -> Dict[str, Any]:
        """Get comprehensive system health metrics."""
        sql = """
            SELECT 
                (SELECT COUNT(*) FROM Tokens WHERE TkIsActive = TRUE) as active_tokens,
                (SELECT COUNT(*) FROM Pools WHERE PoIsActive = TRUE) as active_pools,
                (SELECT COUNT(*) FROM Tokens WHERE TkLcwSyncStatus = 'success' 
                 AND TkLcwLastSync >= DATE_SUB(NOW(), INTERVAL 2 HOUR)) as tokens_synced_recently,
                (SELECT COUNT(*) FROM Tokens WHERE TkLcwSyncStatus = 'failed') as tokens_sync_failed,
                (SELECT COUNT(*) FROM ErrorLog WHERE ElIsResolved = FALSE) as unresolved_errors,
                (SELECT COUNT(*) FROM ErrorLog WHERE ElLastOccurredAt >= DATE_SUB(NOW(), INTERVAL 1 HOUR)) as errors_last_hour,
                (SELECT AVG(PmExecutionTimeMs) FROM PerformanceMetrics 
                 WHERE PmTimestamp >= DATE_SUB(NOW(), INTERVAL 1 HOUR)) as avg_execution_time_ms,
                (SELECT AVG(PmCacheHitRate) FROM PerformanceMetrics 
                 WHERE PmTimestamp >= DATE_SUB(NOW(), INTERVAL 1 HOUR) AND PmCacheHitRate IS NOT NULL) as avg_cache_hit_rate
        """
        
        result = self.e.execute_query(sql)
        return result.rows[0] if result.rows else {}

    # =================================================================
    # GENERAL CRUD OPERATIONS (LEGACY COMPATIBILITY)
    # =================================================================
    
    def create_alert(self, *, rule: str, severity: str, message: str) -> int:
        """Legacy alert creation method."""
        sql = """
            INSERT INTO AlertHistory (AhAlertTitle, AhSeverity, AhAlertMessage, AhCreatedAt) 
            VALUES (%s, %s, %s, NOW())
        """
        self.e.execute_non_query(sql, (rule, severity, message))
        result = self.e.execute_query("SELECT LAST_INSERT_ID() as id")
        return int(result.rows[0]['id']) if result.rows else 0