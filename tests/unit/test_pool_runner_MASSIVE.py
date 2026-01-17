"""
COMPREHENSIVE Test Suite - Covers ALL remaining code paths
Target: 95% coverage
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
    log_error_to_db,
    log_performance_metric,
    main,
    process_token_batch,
    setup_configuration,
)

# ============================================================================
# SETUP_CONFIGURATION TESTS
# ============================================================================


class TestSetupConfiguration:
    """Test configuration setup with all paths."""

    def test_successful_setup(self):
        """Configuration setup succeeds."""
        args = argparse.Namespace(
            dry_run=False, limit=0, offset=0, log_level="INFO", once=True, log_to_db=False
        )
        logger = logging.getLogger("test")

        with patch("runners.pool_runner.get_config_manager") as mock_mgr:
            with patch("runners.pool_runner.create_config_with_overrides") as mock_create:
                with patch("runners.pool_runner.create_config_helpers") as mock_helpers:

                    mock_mgr.return_value = Mock()
                    mock_cfg = Mock()
                    mock_cfg.get_string = Mock(return_value="sonic")
                    mock_create.return_value = mock_cfg

                    mock_helper = Mock()
                    mock_helper.create_runner_config = Mock(return_value=mock_cfg)
                    mock_helpers.return_value = mock_helper

                    cfg, helpers = setup_configuration(args, logger)
                    assert cfg is not None
                    assert helpers is not None

    def test_missing_required_config(self):
        """Missing required config raises RuntimeError."""
        args = argparse.Namespace(
            dry_run=False, limit=0, offset=0, log_level="INFO", once=True, log_to_db=False
        )
        logger = logging.getLogger("test")

        with patch("runners.pool_runner.get_config_manager") as mock_mgr:
            with patch("runners.pool_runner.create_config_with_overrides") as mock_create:
                with patch("runners.pool_runner.create_config_helpers") as mock_helpers:

                    mock_mgr.return_value = Mock()
                    mock_cfg = Mock()
                    mock_cfg.get_string = Mock(return_value="")  # Empty config
                    mock_create.return_value = mock_cfg

                    mock_helper = Mock()
                    mock_helpers.return_value = mock_helper

                    with pytest.raises(RuntimeError, match="Missing required config"):
                        setup_configuration(args, logger)


# ============================================================================
# INITIALIZE_INFRASTRUCTURE TESTS
# ============================================================================


class TestInitializeInfrastructure:
    """Test infrastructure initialization."""

    def test_successful_initialization(self):
        """Infrastructure initializes successfully."""
        logger = logging.getLogger("test")
        mock_cfg_helpers = Mock()
        mock_cfg_helpers.config.get_bool = Mock(return_value=False)
        mock_cfg_helpers.config.get = Mock(
            side_effect=lambda k, d=None: {
                "ENVIRONMENT": "test",
                "pr_disable_rate_limit_waits": False,
                "pr_pairs_output_format": "DTO",
                "pr_quotes_output_format": "DTO",
            }.get(k, d)
        )

        with patch("runners.pool_runner.get_database_manager") as mock_db:
            with patch("runners.pool_runner.ConfigValidator") as mock_validator:
                with patch("runners.pool_runner.ApiWrapper") as mock_api:
                    with patch("runners.pool_runner.TokenService") as mock_token:
                        with patch("runners.pool_runner.PoolService") as mock_pool:

                            db, validator, api, token_repo, pool_repo, env = (
                                initialize_infrastructure(mock_cfg_helpers, logger)
                            )

                            assert db is not None
                            assert validator is not None
                            assert api is not None
                            assert token_repo is not None
                            assert pool_repo is not None
                            assert env == "test"

    def test_dry_run_mode_enabled(self):
        """Dry run mode is configured correctly."""
        logger = logging.getLogger("test")
        mock_cfg_helpers = Mock()
        mock_cfg_helpers.config.get_bool = Mock(return_value=True)
        mock_cfg_helpers.config.get = Mock(
            side_effect=lambda k, d=None: {"ENVIRONMENT": "test", "dry_run": True}.get(k, d)
        )

        with patch("runners.pool_runner.get_database_manager"):
            with patch("runners.pool_runner.ConfigValidator"):
                with patch("runners.pool_runner.ApiWrapper"):
                    with patch("runners.pool_runner.TokenService") as mock_token:
                        with patch("runners.pool_runner.PoolService") as mock_pool:

                            mock_token_inst = Mock()
                            mock_pool_inst = Mock()
                            mock_token.return_value = mock_token_inst
                            mock_pool.return_value = mock_pool_inst

                            initialize_infrastructure(mock_cfg_helpers, logger)

                            # Verify dry run was set
                            if hasattr(mock_token_inst, "set_dry_run"):
                                mock_token_inst.set_dry_run.assert_called()


# ============================================================================
# AMAIN COMPREHENSIVE TESTS
# ============================================================================


@pytest.mark.asyncio
class TestAmainComprehensive:
    """Comprehensive tests for amain function."""

    async def test_successful_run_with_tokens(self):
        """Complete successful run with tokens."""
        args = argparse.Namespace(
            dry_run=False, limit=1, offset=0, log_level="ERROR", once=True, log_to_db=False
        )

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
                        mock_db.execute_non_query = Mock()
                        mock_db.execute_query = Mock(return_value=Mock(rows=[{"id": 1}]))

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

    async def test_config_validation_failure(self):
        """Config validation fails, returns error code."""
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
                mock_report.summary = Mock(return_value="FAILED")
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

    async def test_empty_token_list(self):
        """No tokens to process."""
        args = argparse.Namespace(
            dry_run=False, limit=0, offset=0, log_level="INFO", once=True, log_to_db=False
        )

        with patch("runners.pool_runner.setup_configuration") as mock_setup:
            with patch("runners.pool_runner.initialize_infrastructure") as mock_init:
                with patch("runners.pool_runner.fetch_active_tokens") as mock_fetch:

                    mock_cfg = Mock()
                    mock_cfg_helpers = Mock()
                    mock_cfg_helpers.config.get = Mock(return_value="false")
                    mock_setup.return_value = (mock_cfg, mock_cfg_helpers)

                    mock_db = Mock()
                    mock_db.execute_non_query = Mock()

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

                    mock_fetch.return_value = []  # No tokens

                    result = await amain(args)

                    assert result == 0

    async def test_runtime_exception(self):
        """Runtime exception handled correctly."""
        args = argparse.Namespace(
            dry_run=False, limit=0, offset=0, log_level="INFO", once=True, log_to_db=False
        )

        with patch("runners.pool_runner.setup_configuration") as mock_setup:
            with patch("runners.pool_runner.initialize_infrastructure") as mock_init:
                with patch("runners.pool_runner.fetch_active_tokens") as mock_fetch:

                    mock_cfg = Mock()
                    mock_cfg_helpers = Mock()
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

                    result = await amain(args)

                    assert result == 1

    async def test_progress_tracking_enabled(self):
        """Progress tracking works correctly."""
        args = argparse.Namespace(
            dry_run=False, limit=1, offset=0, log_level="INFO", once=True, log_to_db=False
        )

        with patch("runners.pool_runner.setup_configuration") as mock_setup:
            with patch("runners.pool_runner.initialize_infrastructure") as mock_init:
                with patch("runners.pool_runner.fetch_active_tokens") as mock_fetch:
                    with patch("runners.pool_runner.process_token_batch") as mock_process:

                        mock_cfg = Mock()
                        mock_cfg_helpers = Mock()
                        mock_cfg_helpers.config.get = Mock(return_value="false")
                        mock_setup.return_value = (mock_cfg, mock_cfg_helpers)

                        mock_db = Mock()
                        mock_db.execute_non_query = Mock()
                        mock_db.execute_query = Mock(return_value=Mock(rows=[{"id": 42}]))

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

                        # Verify progress was tracked
                        assert mock_db.execute_non_query.call_count >= 2
                        assert result == 0


# ============================================================================
# ERROR HANDLING EDGE CASES
# ============================================================================


class TestErrorHandlingEdgeCases:
    """Test all error handling paths."""

    def test_log_error_with_type_error(self):
        """TypeError in error logging is caught."""
        mock_db = Mock()
        mock_db.execute_non_query = Mock(side_effect=TypeError("Type error"))
        mock_logger = Mock()

        log_error_to_db(mock_db, "component", "message", None, mock_logger)
        assert mock_logger.debug.called

    def test_log_metric_with_value_error(self):
        """ValueError in metric logging is caught."""
        mock_db = Mock()
        mock_db.execute_non_query = Mock(side_effect=ValueError("Value error"))
        mock_logger = Mock()

        log_performance_metric(mock_db, "run", "op", 100, 1, 1, 0, mock_logger)
        assert mock_logger.debug.called

    @pytest.mark.asyncio
    async def test_api_close_failure(self):
        """API close failure is handled."""
        args = argparse.Namespace(
            dry_run=False, limit=0, offset=0, log_level="ERROR", once=True, log_to_db=False
        )

        with patch("runners.pool_runner.setup_configuration") as mock_setup:
            with patch("runners.pool_runner.initialize_infrastructure") as mock_init:
                with patch("runners.pool_runner.fetch_active_tokens") as mock_fetch:

                    mock_cfg = Mock()
                    mock_cfg_helpers = Mock()
                    mock_cfg_helpers.config.get = Mock(return_value="false")
                    mock_setup.return_value = (mock_cfg, mock_cfg_helpers)

                    mock_db = Mock()
                    mock_db.execute_non_query = Mock()

                    mock_validator = Mock()
                    mock_report = Mock()
                    mock_report.ok = Mock(return_value=True)
                    mock_report.summary = Mock(return_value="OK")
                    mock_validator.validate = Mock(return_value=mock_report)

                    mock_api = Mock()
                    mock_api.close = AsyncMock(side_effect=RuntimeError("Close failed"))

                    mock_init.return_value = (
                        mock_db,
                        mock_validator,
                        mock_api,
                        Mock(),
                        Mock(),
                        "production",
                    )

                    mock_fetch.return_value = []

                    result = await amain(args)

                    # Should complete successfully despite close failure
                    assert result == 0


if __name__ == "__main__":
    pytest.main([__file__, "-v", "--tb=short"])
