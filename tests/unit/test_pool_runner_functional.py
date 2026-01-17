"""
Functional Tests - Execute actual code paths to maximize coverage
Tests real workflows with mocked external dependencies
"""

import argparse
import asyncio
import logging
import sys
from datetime import datetime, timezone
from pathlib import Path
from unittest.mock import AsyncMock, MagicMock, Mock, patch

import pytest

sys.path.insert(0, str(Path(__file__).parent.parent.parent / "src"))

from runners.pool_runner import (
    amain,
    build_arg_parser,
    fetch_active_tokens,
    initialize_infrastructure,
    main,
    process_token_batch,
    setup_configuration,
)


@pytest.mark.asyncio
class TestFullWorkflow:
    """Test complete end-to-end workflows."""

    async def test_amain_success_path(self):
        """Test complete successful execution of amain."""
        args = argparse.Namespace(
            dry_run=False, limit=1, offset=0, log_level="ERROR", once=True, log_to_db=False
        )

        with patch("runners.pool_runner.LoggingManager"):
            with patch("runners.pool_runner.setup_configuration") as mock_setup:
                with patch("runners.pool_runner.initialize_infrastructure") as mock_init:
                    with patch("runners.pool_runner.fetch_active_tokens") as mock_fetch:
                        with patch("runners.pool_runner.process_token_batch") as mock_process:
                            with patch("runners.pool_runner.PerformanceMonitor"):
                                with patch("runners.pool_runner.log_performance_metric"):

                                    # Setup all mocks
                                    mock_cfg = Mock()
                                    mock_cfg_helpers = Mock()
                                    mock_cfg_helpers.config.get = Mock(return_value="false")
                                    mock_setup.return_value = (mock_cfg, mock_cfg_helpers)

                                    mock_db = Mock()
                                    mock_db.execute_non_query = Mock()
                                    mock_db.execute_query = Mock(
                                        return_value=Mock(rows=[{"id": 1}])
                                    )

                                    mock_validator = Mock()
                                    mock_report = Mock()
                                    mock_report.ok = Mock(return_value=True)
                                    mock_report.summary = Mock(return_value="OK")
                                    mock_validator.validate = Mock(return_value=mock_report)

                                    mock_api = Mock()
                                    mock_api.close = AsyncMock()

                                    mock_init.return_value = (
                                        mock_db,
                                        mock_validator,
                                        mock_api,
                                        Mock(),
                                        Mock(),
                                        "production",
                                    )

                                    mock_fetch.return_value = [{"TkKey": 1}]
                                    mock_process.return_value = (1, 0)

                                    result = await amain(args)

                                    assert result == 0
                                    assert mock_db.execute_non_query.called
                                    assert mock_api.close.called

    async def test_amain_config_error(self):
        """Test amain handles config validation failure."""
        args = argparse.Namespace(
            dry_run=False, limit=0, offset=0, log_level="ERROR", once=True, log_to_db=False
        )

        with patch("runners.pool_runner.LoggingManager"):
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
                    assert result == 2

    async def test_amain_runtime_error(self):
        """Test amain handles runtime errors."""
        args = argparse.Namespace(
            dry_run=False, limit=1, offset=0, log_level="ERROR", once=True, log_to_db=False
        )

        with patch("runners.pool_runner.LoggingManager"):
            with patch("runners.pool_runner.setup_configuration") as mock_setup:
                with patch("runners.pool_runner.initialize_infrastructure") as mock_init:
                    with patch("runners.pool_runner.fetch_active_tokens") as mock_fetch:
                        with patch("runners.pool_runner.log_error_to_db"):
                            with patch("runners.pool_runner.log_performance_metric"):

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

                                mock_init.return_value = (
                                    mock_db,
                                    mock_validator,
                                    mock_api,
                                    Mock(),
                                    Mock(),
                                    "production",
                                )

                                mock_fetch.side_effect = RuntimeError("Test error")

                                with patch("runners.pool_runner.PerformanceMonitor"):
                                    result = await amain(args)
                                    assert result == 1


@pytest.mark.asyncio
class TestSetupConfiguration:
    """Test configuration setup."""

    async def test_setup_with_valid_config(self):
        """Test setup with all required keys."""
        args = argparse.Namespace(
            dry_run=False, limit=0, offset=0, log_level="INFO", once=False, log_to_db=False
        )
        logger = logging.getLogger("test")

        with patch("runners.pool_runner.get_config_manager") as mock_get_mgr:
            with patch("runners.pool_runner.create_config_with_overrides") as mock_create:
                with patch("runners.pool_runner.create_config_helpers") as mock_helpers:
                    with patch("runners.pool_runner.ConfigManager"):

                        mock_mgr = Mock()
                        mock_mgr.reload = Mock()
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

                        cfg, cfg_helpers = setup_configuration(args, logger)

                        assert cfg is not None
                        assert cfg_helpers is not None
                        assert mock_mgr.reload.called

    async def test_setup_missing_required_key(self):
        """Test setup fails with missing required key."""
        args = argparse.Namespace(
            dry_run=False, limit=0, offset=0, log_level="INFO", once=False, log_to_db=False
        )
        logger = logging.getLogger("test")

        with patch("runners.pool_runner.get_config_manager") as mock_get_mgr:
            with patch("runners.pool_runner.create_config_with_overrides") as mock_create:
                with patch("runners.pool_runner.create_config_helpers") as mock_helpers:

                    mock_mgr = Mock()
                    mock_mgr.reload = Mock()
                    mock_get_mgr.return_value = mock_mgr

                    mock_cfg = Mock()
                    mock_cfg.get_string = Mock(return_value="")
                    mock_create.return_value = mock_cfg

                    mock_cfg_helper = Mock()
                    mock_helpers.return_value = mock_cfg_helper

                    with pytest.raises(RuntimeError):
                        setup_configuration(args, logger)


@pytest.mark.asyncio
class TestInitializeInfrastructure:
    """Test infrastructure initialization."""

    async def test_initialize_all_components(self):
        """Test all components are initialized."""
        logger = logging.getLogger("test")
        mock_cfg_helpers = Mock()
        mock_cfg_helpers.config.get_bool = Mock(return_value=False)
        mock_cfg_helpers.config.get = Mock(return_value="DTO")

        with patch("runners.pool_runner.get_database_manager") as mock_db:
            with patch("runners.pool_runner.ConfigValidator") as mock_validator:
                with patch("runners.pool_runner.ApiWrapper") as mock_api:
                    with patch("runners.pool_runner.TokenService") as mock_token:
                        with patch("runners.pool_runner.PoolService") as mock_pool:

                            mock_api_instance = Mock()
                            mock_api.from_config = Mock(return_value=mock_api_instance)

                            db, validator, api, token_repo, pool_repo, env = (
                                initialize_infrastructure(mock_cfg_helpers, logger)
                            )

                            assert db is not None
                            assert validator is not None
                            assert api is not None
                            assert token_repo is not None
                            assert pool_repo is not None
                            assert env == "test"


@pytest.mark.asyncio
class TestProcessTokenBatchCoverage:
    """Additional tests for process_token_batch coverage."""

    async def test_batch_with_no_errors(self):
        """Test batch processing with all successes."""
        mock_db = Mock()
        mock_api = Mock()
        mock_token_repo = Mock()
        mock_pool_repo = Mock()
        mock_cfg = Mock()
        mock_logger = Mock()

        tokens = [{"TkKey": i} for i in range(5)]

        with patch("runners.pool_runner.TokenProcessor") as mock_proc_class:
            with patch("runners.pool_runner.MetricsCollector"):
                with patch("runners.pool_runner.log_performance_metric"):

                    mock_processor = AsyncMock()
                    mock_processor.batch_process_tokens = AsyncMock(return_value={"errors": 0})
                    mock_proc_class.return_value = mock_processor

                    success, errors = await process_token_batch(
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

                    assert success == 5
                    assert errors == 0

    async def test_batch_with_all_errors(self):
        """Test batch processing with all failures."""
        mock_db = Mock()
        mock_api = Mock()
        mock_token_repo = Mock()
        mock_pool_repo = Mock()
        mock_cfg = Mock()
        mock_logger = Mock()

        tokens = [{"TkKey": i} for i in range(3)]

        with patch("runners.pool_runner.TokenProcessor") as mock_proc_class:
            with patch("runners.pool_runner.MetricsCollector"):
                with patch("runners.pool_runner.log_performance_metric"):

                    mock_processor = AsyncMock()
                    mock_processor.batch_process_tokens = AsyncMock(return_value={"errors": 3})
                    mock_proc_class.return_value = mock_processor

                    success, errors = await process_token_batch(
                        tokens,
                        mock_db,
                        mock_api,
                        mock_token_repo,
                        mock_pool_repo,
                        mock_cfg,
                        mock_logger,
                        "run456",
                        datetime.now(timezone.utc),
                    )

                    assert success == 0
                    assert errors == 3


class TestMainFunction:
    """Test main entry point."""

    def test_main_with_no_args(self):
        """Test main with no arguments."""
        with patch("runners.pool_runner.amain") as mock_amain:
            mock_amain.return_value = asyncio.Future()
            mock_amain.return_value.set_result(0)

            with patch("sys.exit") as mock_exit:
                main([])
                mock_exit.assert_called_once_with(0)

    def test_main_with_error_exit_code(self):
        """Test main propagates error codes."""
        with patch("runners.pool_runner.amain") as mock_amain:
            mock_amain.return_value = asyncio.Future()
            mock_amain.return_value.set_result(1)

            with patch("sys.exit") as mock_exit:
                main([])
                mock_exit.assert_called_once_with(1)


if __name__ == "__main__":
    pytest.main([__file__, "-v", "--cov=runners.pool_runner", "--cov-report=term"])
