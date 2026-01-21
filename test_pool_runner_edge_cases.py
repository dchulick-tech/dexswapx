"""
Edge Case Tests - Targeting 95% Coverage
Tests uncovered lines: error paths, edge conditions, rare branches
"""

import argparse
import sys
from pathlib import Path
from unittest.mock import AsyncMock, Mock, patch

import pytest

sys.path.insert(0, str(Path(__file__).parent.parent.parent / "src"))

from runners.pool_runner import amain, initialize_infrastructure, setup_configuration


class TestSetupConfigurationEdgeCases:
    """Test setup_configuration edge cases for coverage."""

    def test_missing_gb_chain_id(self):
        """Test missing gb_chain_id raises RuntimeError - Line 142"""
        import logging

        args = argparse.Namespace(
            dry_run=False, limit=0, offset=0, log_level="INFO", once=True, log_to_db=False
        )
        logger = logging.getLogger("test")

        with patch("runners.pool_runner.get_config_manager") as mock_mgr:
            with patch("runners.pool_runner.create_config_with_overrides") as mock_create:
                with patch("runners.pool_runner.create_config_helpers") as mock_helpers:

                    mock_mgr.return_value = Mock()
                    mock_cfg = Mock()
                    mock_cfg.get_string = Mock(return_value="")  # Empty chain_id
                    mock_create.return_value = mock_cfg
                    mock_helpers.return_value = Mock()

                    with pytest.raises(RuntimeError, match="Missing required config"):
                        setup_configuration(args, logger)

    def test_missing_gb_chain_dexid(self):
        """Test missing gb_chain_dexid raises RuntimeError - Line 144"""
        import logging

        args = argparse.Namespace(
            dry_run=False, limit=0, offset=0, log_level="INFO", once=True, log_to_db=False
        )
        logger = logging.getLogger("test")

        with patch("runners.pool_runner.get_config_manager") as mock_mgr:
            with patch("runners.pool_runner.create_config_with_overrides") as mock_create:
                with patch("runners.pool_runner.create_config_helpers") as mock_helpers:

                    mock_mgr.return_value = Mock()
                    mock_cfg = Mock()
                    # chain_id OK, but dexid empty
                    mock_cfg.get_string = Mock(
                        side_effect=lambda k, d: "sonic" if "chain_id" in k else ""
                    )
                    mock_create.return_value = mock_cfg
                    mock_helpers.return_value = Mock()

                    with pytest.raises(RuntimeError, match="Missing required config"):
                        setup_configuration(args, logger)

    def test_missing_gb_chain_number(self):
        """Test missing gb_chain_number raises RuntimeError - Line 146"""
        import logging

        args = argparse.Namespace(
            dry_run=False, limit=0, offset=0, log_level="INFO", once=True, log_to_db=False
        )
        logger = logging.getLogger("test")

        with patch("runners.pool_runner.get_config_manager") as mock_mgr:
            with patch("runners.pool_runner.create_config_with_overrides") as mock_create:
                with patch("runners.pool_runner.create_config_helpers") as mock_helpers:

                    mock_mgr.return_value = Mock()
                    mock_cfg = Mock()

                    # chain_id and dexid OK, but number empty
                    def mock_get(k, d):
                        if "chain_id" in k:
                            return "sonic"
                        elif "dexid" in k:
                            return "swapx"
                        return ""

                    mock_cfg.get_string = Mock(side_effect=mock_get)
                    mock_create.return_value = mock_cfg
                    mock_helpers.return_value = Mock()

                    with pytest.raises(RuntimeError, match="Missing required config"):
                        setup_configuration(args, logger)


class TestInitializeInfrastructureEdgeCases:
    """Test initialize_infrastructure edge cases."""

    def test_dry_run_without_set_method(self):
        """Test dry run when service lacks set_dry_run - Lines 212-214"""
        import logging

        logger = logging.getLogger("test")
        mock_cfg_helpers = Mock()
        mock_cfg_helpers.config.get_bool = Mock(return_value=True)  # dry_run=True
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

                            # Service without set_dry_run method
                            mock_service = Mock(spec=[])  # No methods
                            mock_token.return_value = mock_service
                            mock_pool.return_value = mock_service

                            # Should not crash even without set_dry_run
                            db, validator, api, token_repo, pool_repo, env = (
                                initialize_infrastructure(mock_cfg_helpers, logger)
                            )

                            assert db is not None


@pytest.mark.asyncio
class TestAmainEdgeCases:
    """Test amain edge cases for full coverage."""

    async def test_progress_update_failure(self):
        """Test progress tracking when update fails - Lines 405-407"""
        args = argparse.Namespace(
            dry_run=False, limit=1, offset=0, log_level="ERROR", once=True, log_to_db=False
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
                        # execute_non_query fails on progress update
                        mock_db.execute_non_query = Mock(side_effect=Exception("DB error"))
                        mock_db.execute_query = Mock(return_value=Mock(rows=[{"id": 1}]))

                        mock_validator = Mock()
                        mock_report = Mock()
                        mock_report.ok = Mock(return_value=True)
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

                        # Should not crash despite DB error
                        result = await amain(args)
                        assert result == 0

    async def test_no_progress_tracking(self):
        """Test when progress tracking is disabled - Line 397"""
        args = argparse.Namespace(
            dry_run=False, limit=1, offset=0, log_level="ERROR", once=True, log_to_db=False
        )

        with patch("runners.pool_runner.setup_configuration") as mock_setup:
            with patch("runners.pool_runner.initialize_infrastructure") as mock_init:
                with patch("runners.pool_runner.fetch_active_tokens") as mock_fetch:
                    with patch("runners.pool_runner.process_token_batch") as mock_process:

                        mock_cfg = Mock()
                        mock_cfg_helpers = Mock()
                        # Disable progress tracking
                        mock_cfg_helpers.config.get = Mock(return_value="true")
                        mock_setup.return_value = (mock_cfg, mock_cfg_helpers)

                        mock_db = Mock()
                        mock_db.execute_query = Mock(return_value=Mock(rows=[]))

                        mock_validator = Mock()
                        mock_report = Mock()
                        mock_report.ok = Mock(return_value=True)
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
                        # Should not attempt progress updates
                        assert mock_db.execute_query.call_count == 0

    async def test_value_error_in_main(self):
        """Test ValueError exception handling - Line 457"""
        args = argparse.Namespace(
            dry_run=False, limit=0, offset=0, log_level="INFO", once=True, log_to_db=False
        )

        with patch("runners.pool_runner.setup_configuration") as mock_setup:
            mock_setup.side_effect = ValueError("Invalid config value")

            result = await amain(args)
            assert result == 1

    async def test_type_error_in_main(self):
        """Test TypeError exception handling - Line 459"""
        args = argparse.Namespace(
            dry_run=False, limit=0, offset=0, log_level="INFO", once=True, log_to_db=False
        )

        with patch("runners.pool_runner.setup_configuration") as mock_setup:
            mock_setup.side_effect = TypeError("Type mismatch")

            result = await amain(args)
            assert result == 1


if __name__ == "__main__":
    pytest.main([__file__, "-v"])
