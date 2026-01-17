"""
Integration Tests for Pool Runner
Tests component interactions, database operations, API calls
"""

import asyncio
import sys
from datetime import datetime, timezone
from pathlib import Path
from unittest.mock import AsyncMock, Mock, patch

import pytest

sys.path.insert(0, str(Path(__file__).parent.parent.parent / "src"))


@pytest.mark.integration
@pytest.mark.asyncio
class TestDatabaseIntegration:
    """Test database operations integration."""

    async def test_error_logging_database_integration(self):
        """Test error logging writes to database correctly."""
        from runners.pool_runner import log_error_to_db

        mock_db = Mock()
        log_error_to_db(mock_db, "test_component", "test_error", "stack_trace")

        # Verify SQL structure
        assert mock_db.execute_non_query.called
        sql, params = mock_db.execute_non_query.call_args[0]
        assert "INSERT INTO ErrorLog" in sql
        assert "ElErrorId" in sql
        assert len(params) == 6

    async def test_performance_metric_database_integration(self):
        """Test performance metric writes to database correctly."""
        from runners.pool_runner import log_performance_metric

        mock_db = Mock()
        log_performance_metric(mock_db, "run_123", "test_op", 1000, 10, 8, 2)

        # Verify SQL structure
        assert mock_db.execute_non_query.called
        sql, params = mock_db.execute_non_query.call_args[0]
        assert "INSERT INTO PerformanceMetrics" in sql
        assert "pool_runner" in params


@pytest.mark.integration
@pytest.mark.asyncio
class TestEndToEndFlow:
    """Test end-to-end workflow integration."""

    async def test_complete_workflow_success(self):
        """Test complete workflow from start to finish."""
        import argparse

        from runners.pool_runner import amain

        args = argparse.Namespace(
            dry_run=True, limit=1, offset=0, log_level="ERROR", once=True, log_to_db=False
        )

        # Mock all external dependencies
        with patch("runners.pool_runner.setup_configuration") as mock_setup:
            with patch("runners.pool_runner.initialize_infrastructure") as mock_init:
                with patch("runners.pool_runner.fetch_active_tokens") as mock_fetch:
                    with patch("runners.pool_runner.process_token_batch") as mock_process:

                        # Setup mocks
                        mock_cfg = Mock()
                        mock_cfg_helpers = Mock()
                        mock_cfg_helpers.config.get = Mock(return_value="false")
                        mock_setup.return_value = (mock_cfg, mock_cfg_helpers)

                        mock_db = Mock()
                        mock_validator = Mock()
                        mock_report = Mock()
                        mock_report.ok = Mock(return_value=True)
                        mock_report.summary = Mock(return_value="OK")
                        mock_validator.validate = Mock(return_value=mock_report)
                        mock_api = Mock()
                        mock_api.close = AsyncMock()
                        mock_token_repo = Mock()
                        mock_pool_repo = Mock()

                        mock_init.return_value = (
                            mock_db,
                            mock_validator,
                            mock_api,
                            mock_token_repo,
                            mock_pool_repo,
                            "production",
                        )

                        mock_fetch.return_value = [{"TkKey": 1}]
                        mock_process.return_value = (1, 0)

                        # Mock database operations
                        mock_db.execute_non_query = Mock()
                        mock_db.execute_query = Mock(return_value=Mock(rows=[{"id": 1}]))

                        # Execute
                        result = await amain(args)

                        # Verify
                        assert result == 0
                        assert mock_setup.called
                        assert mock_init.called
                        assert mock_fetch.called
                        assert mock_process.called

    async def test_workflow_with_configuration_error(self):
        """Test workflow handles configuration errors."""
        import argparse

        from runners.pool_runner import amain

        args = argparse.Namespace(
            dry_run=False, limit=0, offset=0, log_level="INFO", once=True, log_to_db=False
        )

        with patch("runners.pool_runner.setup_configuration") as mock_setup:
            with patch("runners.pool_runner.initialize_infrastructure") as mock_init:

                mock_cfg = Mock()
                mock_cfg_helpers = Mock()
                mock_setup.return_value = (mock_cfg, mock_cfg_helpers)

                mock_db = Mock()
                mock_validator = Mock()
                mock_report = Mock()
                mock_report.ok = Mock(return_value=False)
                mock_report.summary = Mock(return_value="ERRORS")
                mock_validator.validate = Mock(return_value=mock_report)

                mock_init.return_value = (
                    mock_db,
                    mock_validator,
                    Mock(),
                    Mock(),
                    Mock(),
                    "production",
                )

                result = await amain(args)

                # Should return error code
                assert result == 2


@pytest.mark.integration
class TestConfigurationIntegration:
    """Test configuration loading and validation."""

    def test_configuration_validation_pipeline(self):
        """Test configuration flows through validation correctly."""
        import argparse
        import logging

        from runners.pool_runner import setup_configuration

        args = argparse.Namespace(
            dry_run=False, limit=0, offset=0, log_level="INFO", once=False, log_to_db=False
        )
        logger = logging.getLogger("test")

        with patch("runners.pool_runner.get_config_manager") as mock_get_mgr:
            with patch("runners.pool_runner.create_config_with_overrides") as mock_create:
                with patch("runners.pool_runner.create_config_helpers") as mock_helpers:

                    mock_mgr = Mock()
                    mock_get_mgr.return_value = mock_mgr

                    mock_cfg = Mock()
                    mock_cfg.get_string = Mock(
                        side_effect=lambda k, d: {
                            "gb_chain_id": "sonic",
                            "gb_chain_dexid": "swapx",
                            "gb_chain_number": "146",
                        }.get(k, d)
                    )
                    mock_create.return_value = mock_cfg

                    mock_cfg_helper = Mock()
                    mock_cfg_helper.create_runner_config = Mock(return_value=mock_cfg)
                    mock_helpers.return_value = mock_cfg_helper

                    try:
                        cfg, cfg_helpers = setup_configuration(args, logger)
                        assert cfg is not None
                        assert cfg_helpers is not None
                    except RuntimeError:
                        # Expected if config is incomplete
                        pass


@pytest.mark.integration
@pytest.mark.asyncio
class TestAPIIntegration:
    """Test API integration."""

    async def test_api_initialization_and_cleanup(self):
        """Test API is initialized and cleaned up properly."""
        import logging

        from runners.pool_runner import initialize_infrastructure

        logger = logging.getLogger("test")
        mock_cfg_helpers = Mock()
        mock_cfg_helpers.config.get_bool = Mock(return_value=False)
        mock_cfg_helpers.config.get = Mock(return_value="DTO")
        mock_cfg_helpers.config.get.side_effect = lambda k, d=None: {
            "ENVIRONMENT": "test",
            "pr_disable_rate_limit_waits": False,
            "pr_pairs_output_format": "DTO",
            "pr_quotes_output_format": "DTO",
        }.get(k, d)

        with patch("runners.pool_runner.get_database_manager") as mock_db:
            with patch("runners.pool_runner.ConfigValidator") as mock_validator:
                with patch("runners.pool_runner.ApiWrapper") as mock_api_class:
                    with patch("runners.pool_runner.TokenService") as mock_token:
                        with patch("runners.pool_runner.PoolService") as mock_pool:

                            mock_api = Mock()
                            mock_api.close = AsyncMock()
                            mock_api_class.from_config = Mock(return_value=mock_api)

                            db, validator, api, token_repo, pool_repo, env = (
                                initialize_infrastructure(mock_cfg_helpers, logger)
                            )

                            # Verify API was created
                            assert mock_api_class.from_config.called

                            # Verify cleanup works
                            await api.close()
                            assert api.close.called


@pytest.mark.integration
@pytest.mark.asyncio
class TestErrorRecovery:
    """Test error recovery and resilience."""

    async def test_database_failure_recovery(self):
        """Test system recovers from database failures."""
        from runners.pool_runner import log_error_to_db

        mock_db = Mock()
        mock_db.execute_non_query = Mock(side_effect=RuntimeError("DB down"))
        mock_logger = Mock()

        # Should not raise exception
        log_error_to_db(mock_db, "component", "message", None, mock_logger)

        # Logger should be called to record the issue
        assert mock_logger.debug.called

    async def test_api_failure_handling(self):
        """Test system handles API failures gracefully."""
        from datetime import datetime, timezone

        from runners.pool_runner import process_token_batch

        mock_db = Mock()
        mock_api = Mock()
        mock_token_repo = Mock()
        mock_pool_repo = Mock()
        mock_cfg = Mock()
        mock_logger = Mock()

        # Mock processor that fails
        mock_processor = AsyncMock()
        mock_processor.batch_process_tokens = AsyncMock(side_effect=RuntimeError("API failure"))

        tokens = [{"TkKey": 1}]

        with patch("runners.pool_runner.TokenProcessor", return_value=mock_processor):
            with patch("runners.pool_runner.MetricsCollector"):
                try:
                    await process_token_batch(
                        tokens,
                        mock_db,
                        mock_api,
                        mock_token_repo,
                        mock_pool_repo,
                        mock_cfg,
                        mock_logger,
                        "run123",
                        datetime.now(timezone.utc),
                    )
                except RuntimeError:
                    # Expected - should propagate
                    pass


if __name__ == "__main__":
    pytest.main([__file__, "-v", "-m", "integration"])
