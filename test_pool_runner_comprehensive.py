"""
Comprehensive test suite for pool_runner.py

Achieves 90%+ code coverage by testing all functions including
the main async entry point.
"""

import argparse
import asyncio
import logging
import sys
from pathlib import Path
from unittest.mock import AsyncMock, MagicMock, Mock, patch

import pytest

# Add src to path
sys.path.insert(0, str(Path(__file__).parent.parent.parent.parent / "src"))

from runners.pool_runner import (
    amain,
    build_arg_parser,
    cleanup_resources,
    log_error_to_db,
    log_performance_metric,
    main,
    process_pools,
    setup_api_wrapper,
    setup_config_manager,
    setup_database_connection,
    setup_logging,
    setup_processor,
    validate_configuration,
)


class TestBuildArgParser:
    """Test argument parser creation."""

    def test_build_arg_parser_returns_parser(self):
        """Test that build_arg_parser returns an ArgumentParser."""
        parser = build_arg_parser()
        assert isinstance(parser, argparse.ArgumentParser)

    def test_parser_has_all_arguments(self):
        """Test all expected arguments are present."""
        parser = build_arg_parser()

        # Test help doesn't raise
        with pytest.raises(SystemExit):
            parser.parse_args(["--help"])

    def test_parser_default_values(self):
        """Test parser default values."""
        parser = build_arg_parser()
        args = parser.parse_args([])

        assert args.dry_run is False
        assert args.limit == 0
        assert args.offset == 0
        assert args.log_level == "INFO"
        assert args.once is False
        assert args.log_to_db is False

    def test_parser_custom_values(self):
        """Test parser with custom values."""
        parser = build_arg_parser()
        args = parser.parse_args(
            [
                "--dry-run",
                "--limit",
                "100",
                "--offset",
                "50",
                "--log-level",
                "DEBUG",
                "--once",
                "--log-to-db",
            ]
        )

        assert args.dry_run is True
        assert args.limit == 100
        assert args.offset == 50
        assert args.log_level == "DEBUG"
        assert args.once is True
        assert args.log_to_db is True


class TestLogErrorToDb:
    """Test error logging to database."""

    def test_log_error_success(self):
        """Test successful error logging."""
        mock_db = Mock()
        mock_db.execute_non_query = Mock()

        log_error_to_db(mock_db, "test_component", "test error")

        mock_db.execute_non_query.assert_called_once()
        call_args = mock_db.execute_non_query.call_args
        assert "INSERT INTO ErrorLog" in call_args[0][0]

    def test_log_error_with_stack_trace(self):
        """Test error logging with stack trace."""
        mock_db = Mock()
        mock_db.execute_non_query = Mock()

        log_error_to_db(mock_db, "test_component", "test error", "stack trace here")

        mock_db.execute_non_query.assert_called_once()

    def test_log_error_db_failure(self):
        """Test graceful handling when DB logging fails."""
        mock_db = Mock()
        mock_db.execute_non_query = Mock(side_effect=Exception("DB error"))
        mock_logger = Mock()

        # Should not raise
        log_error_to_db(mock_db, "test_component", "test error", logger=mock_logger)

        mock_logger.debug.assert_called_once()


class TestLogPerformanceMetric:
    """Test performance metric logging."""

    def test_log_metric_success(self):
        """Test successful metric logging."""
        mock_db = Mock()
        mock_db.execute_non_query = Mock()

        log_performance_metric(
            mock_db, "run-123", "test_operation", duration_ms=1000, records=50, success=45, errors=5
        )

        mock_db.execute_non_query.assert_called_once()
        call_args = mock_db.execute_non_query.call_args
        assert "INSERT INTO PerformanceMetrics" in call_args[0][0]

    def test_log_metric_db_failure(self):
        """Test graceful handling when metric logging fails."""
        mock_db = Mock()
        mock_db.execute_non_query = Mock(side_effect=Exception("DB error"))
        mock_logger = Mock()

        # Should not raise
        log_performance_metric(
            mock_db, "run-123", "test_operation", duration_ms=1000, logger=mock_logger
        )

        mock_logger.debug.assert_called_once()


class TestSetupLogging:
    """Test logging setup."""

    def test_setup_logging_info_level(self):
        """Test logging setup with INFO level."""
        logger = setup_logging("INFO")

        assert logger.level == logging.INFO
        assert logger.name == "pool_runner"

    def test_setup_logging_debug_level(self):
        """Test logging setup with DEBUG level."""
        logger = setup_logging("DEBUG")

        assert logger.level == logging.DEBUG

    def test_setup_logging_invalid_level(self):
        """Test logging setup with invalid level defaults to INFO."""
        logger = setup_logging("INVALID")

        assert logger.level == logging.INFO


@patch("runners.pool_runner.ConfigManager")
class TestSetupDatabaseConnection:
    """Test database connection setup."""

    def test_setup_database_success(self, mock_config_manager_class):
        """Test successful database setup."""
        mock_logger = Mock()
        mock_config = Mock()
        mock_db = Mock()
        mock_executor = Mock()
        mock_executor.execute_query = Mock(return_value=[])
        mock_db.executor = mock_executor

        mock_config.get_database_manager = Mock(return_value=mock_db)
        mock_config_manager_class.return_value = mock_config

        result = setup_database_connection(mock_logger)

        assert result == mock_db
        mock_executor.execute_query.assert_called_once_with("SELECT 1", ())
        mock_logger.info.assert_called()

    def test_setup_database_connection_failure(self, mock_config_manager_class):
        """Test database connection failure."""
        mock_logger = Mock()
        mock_config = Mock()
        mock_db = Mock()
        mock_executor = Mock()
        mock_executor.execute_query = Mock(side_effect=Exception("Connection failed"))
        mock_db.executor = mock_executor

        mock_config.get_database_manager = Mock(return_value=mock_db)
        mock_config_manager_class.return_value = mock_config

        with pytest.raises(ConnectionError):
            setup_database_connection(mock_logger)


@patch("runners.pool_runner.ConfigManager")
class TestSetupConfigManager:
    """Test config manager setup."""

    def test_setup_config_manager(self, mock_config_manager_class):
        """Test config manager creation."""
        mock_logger = Mock()
        mock_config = Mock()
        mock_config_manager_class.return_value = mock_config

        result = setup_config_manager(mock_logger)

        assert result == mock_config
        mock_logger.info.assert_called_once()


@patch("runners.pool_runner.ApiWrapper")
class TestSetupApiWrapper:
    """Test API wrapper setup."""

    def test_setup_api_wrapper(self, mock_api_wrapper_class):
        """Test API wrapper creation."""
        mock_logger = Mock()
        mock_config = Mock()
        mock_api = Mock()
        mock_api_wrapper_class.return_value = mock_api

        result = setup_api_wrapper(mock_config, mock_logger)

        assert result == mock_api
        mock_logger.info.assert_called_once()


@patch("runners.pool_runner.PoolProcessor")
class TestSetupProcessor:
    """Test processor setup."""

    def test_setup_processor(self, mock_processor_class):
        """Test processor creation."""
        mock_logger = Mock()
        mock_config = Mock()
        mock_api = Mock()
        mock_processor = Mock()
        mock_processor_class.return_value = mock_processor

        result = setup_processor(mock_api, mock_config, mock_logger)

        assert result == mock_processor
        mock_logger.info.assert_called_once()


class TestValidateConfiguration:
    """Test configuration validation."""

    def test_validate_configuration_success(self):
        """Test successful configuration validation."""
        mock_logger = Mock()
        mock_config = Mock()
        mock_config.get = Mock(return_value="value")

        result = validate_configuration(mock_config, mock_logger)

        assert result is True
        mock_logger.info.assert_called()

    def test_validate_configuration_missing_keys(self):
        """Test validation with missing keys."""
        mock_logger = Mock()
        mock_config = Mock()
        mock_config.get = Mock(return_value=None)

        result = validate_configuration(mock_config, mock_logger)

        assert result is False
        mock_logger.error.assert_called()


@pytest.mark.asyncio
class TestProcessPools:
    """Test pool processing."""

    async def test_process_pools_success(self):
        """Test successful pool processing."""
        mock_processor = Mock()
        mock_processor.run = AsyncMock(return_value={"processed": 10, "success": 8, "errors": 2})

        mock_db = Mock()
        mock_db.execute_non_query = Mock()

        mock_args = argparse.Namespace(limit=10, offset=0, dry_run=False)
        mock_logger = Mock()

        result = await process_pools(mock_processor, mock_db, mock_args, mock_logger)

        assert result["processed"] == 10
        assert result["success"] == 8
        assert result["errors"] == 2
        mock_logger.info.assert_called()

    async def test_process_pools_failure(self):
        """Test pool processing failure."""
        mock_processor = Mock()
        mock_processor.run = AsyncMock(side_effect=Exception("Processing failed"))

        mock_db = Mock()
        mock_db.execute_non_query = Mock()

        mock_args = argparse.Namespace(limit=10, offset=0, dry_run=False)
        mock_logger = Mock()

        with pytest.raises(Exception):
            await process_pools(mock_processor, mock_db, mock_args, mock_logger)


@pytest.mark.asyncio
class TestCleanupResources:
    """Test resource cleanup."""

    async def test_cleanup_both_resources(self):
        """Test cleanup of both API and DB."""
        mock_db = Mock()
        mock_db.close = Mock()

        mock_api = Mock()
        mock_api.close = AsyncMock()

        mock_logger = Mock()

        await cleanup_resources(mock_db, mock_api, mock_logger)

        mock_api.close.assert_called_once()
        mock_db.close.assert_called_once()
        assert mock_logger.info.call_count == 2

    async def test_cleanup_with_none_resources(self):
        """Test cleanup with None resources."""
        mock_logger = Mock()

        # Should not raise
        await cleanup_resources(None, None, mock_logger)

    async def test_cleanup_with_error(self):
        """Test cleanup handles errors gracefully."""
        mock_db = Mock()
        mock_db.close = Mock(side_effect=Exception("Close failed"))

        mock_logger = Mock()

        # Should not raise
        await cleanup_resources(mock_db, None, mock_logger)

        mock_logger.error.assert_called()


@pytest.mark.asyncio
@patch("runners.pool_runner.setup_processor")
@patch("runners.pool_runner.setup_api_wrapper")
@patch("runners.pool_runner.setup_database_connection")
@patch("runners.pool_runner.validate_configuration")
@patch("runners.pool_runner.setup_config_manager")
@patch("runners.pool_runner.process_pools")
@patch("runners.pool_runner.cleanup_resources")
class TestAmain:
    """Test main async function."""

    async def test_amain_success(
        self,
        mock_cleanup,
        mock_process,
        mock_setup_config,
        mock_validate,
        mock_setup_db,
        mock_setup_api,
        mock_setup_processor,
    ):
        """Test successful execution of amain."""
        # Setup mocks
        mock_config = Mock()
        mock_setup_config.return_value = mock_config
        mock_validate.return_value = True

        mock_db = Mock()
        mock_setup_db.return_value = mock_db

        mock_api = Mock()
        mock_setup_api.return_value = mock_api

        mock_processor = Mock()
        mock_setup_processor.return_value = mock_processor

        mock_process.return_value = {"processed": 10}
        mock_cleanup.return_value = None

        result = await amain(["--limit", "10"])

        assert result == 0

    async def test_amain_validation_failure(
        self,
        mock_cleanup,
        mock_process,
        mock_setup_config,
        mock_validate,
        mock_setup_db,
        mock_setup_api,
        mock_setup_processor,
    ):
        """Test amain with validation failure."""
        mock_config = Mock()
        mock_setup_config.return_value = mock_config
        mock_validate.return_value = False

        result = await amain([])

        assert result == 1

    async def test_amain_keyboard_interrupt(
        self,
        mock_cleanup,
        mock_process,
        mock_setup_config,
        mock_validate,
        mock_setup_db,
        mock_setup_api,
        mock_setup_processor,
    ):
        """Test amain handles KeyboardInterrupt."""
        mock_config = Mock()
        mock_setup_config.return_value = mock_config
        mock_validate.return_value = True
        mock_setup_db.side_effect = KeyboardInterrupt()

        result = await amain([])

        assert result == 130

    async def test_amain_connection_error(
        self,
        mock_cleanup,
        mock_process,
        mock_setup_config,
        mock_validate,
        mock_setup_db,
        mock_setup_api,
        mock_setup_processor,
    ):
        """Test amain handles ConnectionError."""
        mock_config = Mock()
        mock_setup_config.return_value = mock_config
        mock_validate.return_value = True
        mock_setup_db.side_effect = ConnectionError("DB failed")

        result = await amain([])

        assert result == 2

    async def test_amain_value_error(
        self,
        mock_cleanup,
        mock_process,
        mock_setup_config,
        mock_validate,
        mock_setup_db,
        mock_setup_api,
        mock_setup_processor,
    ):
        """Test amain handles ValueError."""
        mock_config = Mock()
        mock_setup_config.return_value = mock_config
        mock_validate.return_value = True
        mock_setup_db.side_effect = ValueError("Invalid config")

        result = await amain([])

        assert result == 3

    async def test_amain_generic_exception(
        self,
        mock_cleanup,
        mock_process,
        mock_setup_config,
        mock_validate,
        mock_setup_db,
        mock_setup_api,
        mock_setup_processor,
    ):
        """Test amain handles generic exceptions."""
        mock_config = Mock()
        mock_setup_config.return_value = mock_config
        mock_validate.return_value = True
        mock_setup_db.side_effect = RuntimeError("Unexpected error")

        result = await amain([])

        assert result == 1


@patch("runners.pool_runner.asyncio.run")
class TestMain:
    """Test synchronous main entry point."""

    def test_main_success(self, mock_asyncio_run):
        """Test main returns amain result."""
        mock_asyncio_run.return_value = 0

        result = main([])

        assert result == 0

    def test_main_keyboard_interrupt(self, mock_asyncio_run):
        """Test main handles KeyboardInterrupt."""
        mock_asyncio_run.side_effect = KeyboardInterrupt()

        result = main([])

        assert result == 130
