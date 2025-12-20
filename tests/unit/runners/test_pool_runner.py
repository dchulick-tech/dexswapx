"""
Unit tests for pool_runner.py
"""
import pytest
from unittest.mock import Mock, patch


class TestPoolRunnerFunctions:
    """Test pool_runner helper functions"""
    
    def test_log_error_to_db_success(self, test_db, mock_logger):
        """Test logging error to ErrorLog table"""
        from runners.pool_runner import log_error_to_db
        
        log_error_to_db(
            test_db, 
            'test_component', 
            'Test error message',
            'Stack trace here',
            mock_logger
        )
        
        # Use correct column name: ElSource instead of ElComponent
        result = test_db.execute_query(
            "SELECT * FROM ErrorLog WHERE ElSource = 'test_component' ORDER BY ElFirstOccurredAt DESC LIMIT 1",
            None
        )
        
        assert len(result.rows) >= 1
        assert result.rows[0]['ElMessage'] == 'Test error message'
    
    def test_log_performance_metric_success(self, test_db, mock_logger):
        """Test logging performance metric"""
        from runners.pool_runner import log_performance_metric
        
        # Use unique run ID to avoid conflicts
        import uuid
        run_id = f'test-{uuid.uuid4()}'
        
        log_performance_metric(
            test_db,
            run_id,
            'batch_process',
            5000,
            10,
            10,
            0,
            mock_logger
        )
        
        result = test_db.execute_query(
            f"SELECT * FROM PerformanceMetrics WHERE PmRunId = '{run_id}'",
            None
        )
        
        assert len(result.rows) == 1
        assert result.rows[0]['PmDurationMs'] == 5000


class TestPoolRunnerArgParser:
    """Test argument parsing"""
    
    def test_build_arg_parser_defaults(self):
        """Test parser defaults"""
        from runners.pool_runner import build_arg_parser
        
        parser = build_arg_parser()
        args = parser.parse_args([])
        
        assert args.dry_run == False
        assert args.limit == 0
        assert args.log_level == "INFO"
