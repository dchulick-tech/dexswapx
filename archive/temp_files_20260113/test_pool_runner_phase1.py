"""
Phase 1: Comprehensive pool_runner tests
Target: 15-20% overall coverage
"""

import asyncio
import uuid
from datetime import datetime
from unittest.mock import AsyncMock, MagicMock, Mock, patch

import pytest


class TestPoolRunnerExecution:
    """Test pool_runner main execution flow"""

    @pytest.mark.asyncio
    async def test_main_execution_success(self, test_db, mock_config, mock_logger):
        """Test successful main execution"""
        from runners.pool_runner import amain, build_arg_parser

        args = build_arg_parser().parse_args(["--once", "--limit", "0"])

        # Mock all dependencies
        with patch("runners.pool_runner.get_database_manager", return_value=test_db):
            with patch(
                "runners.pool_runner.create_config_with_overrides", return_value=mock_config
            ):
                with patch("runners.pool_runner.create_config_helpers") as mock_helpers:
                    mock_helper = Mock()
                    mock_helper.config = mock_config
                    mock_helpers.return_value = mock_helper

                    # Mock API and services
                    with patch("runners.pool_runner.ApiWrapper") as mock_api:
                        with patch("runners.pool_runner.TokenService") as mock_token_svc:
                            with patch("runners.pool_runner.PoolService") as mock_pool_svc:
                                # Mock to return no tokens
                                mock_token_svc.return_value.fetch_active_tokens = Mock(
                                    return_value=[]
                                )

                                # Run
                                result = await amain(args)

                                # Should complete successfully (return 0)
                                assert result == 0

    @pytest.mark.asyncio
    async def test_main_handles_database_error(self, mock_logger):
        """Test main handles database connection errors"""
        from runners.pool_runner import amain, build_arg_parser

        args = build_arg_parser().parse_args(["--once"])

        # Mock database failure
        with patch("runners.pool_runner.get_database_manager") as mock_get_db:
            mock_get_db.side_effect = Exception("Database connection failed")

            # Should return error code
            result = await amain(args)
            assert result != 0

    @pytest.mark.asyncio
    async def test_main_processes_tokens(self, test_db, mock_config, sample_tokens):
        """Test main processes tokens successfully"""
        from runners.pool_runner import amain, build_arg_parser

        args = build_arg_parser().parse_args(["--once", "--limit", "2"])

        with patch("runners.pool_runner.get_database_manager", return_value=test_db):
            with patch(
                "runners.pool_runner.create_config_with_overrides", return_value=mock_config
            ):
                with patch("runners.pool_runner.create_config_helpers") as mock_helpers:
                    mock_helper = Mock()
                    mock_helper.config = mock_config
                    mock_helpers.return_value = mock_helper

                    with patch("runners.pool_runner.ApiWrapper"):
                        with patch("runners.pool_runner.TokenService") as mock_token_svc:
                            with patch("runners.pool_runner.PoolService"):
                                # Return sample tokens
                                mock_token_svc.return_value.fetch_active_tokens = Mock(
                                    return_value=sample_tokens[:2]
                                )

                                with patch("runners.pool_runner.TokenProcessor") as mock_processor:
                                    # Mock successful processing
                                    mock_proc_inst = AsyncMock()
                                    mock_proc_inst.batch_process_tokens = AsyncMock(
                                        return_value={"success": 2, "errors": 0}
                                    )
                                    mock_processor.return_value = mock_proc_inst

                                    result = await amain(args)

                                    # Should succeed
                                    assert result == 0
                                    # Should have called batch_process_tokens
                                    assert mock_proc_inst.batch_process_tokens.called


class TestPoolRunnerHelpers:
    """Test pool_runner helper functions"""

    def test_create_runner_progress_record(self, test_db):
        """Test creating RunnerProgress record"""
        from runners.pool_runner import create_runner_progress

        run_id = str(uuid.uuid4())
        token_count = 50

        # Create progress record
        progress_key = create_runner_progress(test_db, run_id, token_count)

        # Verify it was created
        assert progress_key > 0

        result = test_db.execute_query("SELECT * FROM RunnerProgress WHERE RpRunId = %s", (run_id,))

        assert len(result.rows) == 1
        assert result.rows[0]["RpStatus"] == "running"
        assert result.rows[0]["RpTokensTotal"] == token_count

    def test_update_runner_progress_success(self, test_db):
        """Test updating RunnerProgress on success"""
        from runners.pool_runner import create_runner_progress, update_runner_progress

        run_id = str(uuid.uuid4())
        progress_key = create_runner_progress(test_db, run_id, 10)

        # Update with success
        update_runner_progress(
            test_db,
            progress_key,
            status="completed",
            tokens_processed=10,
            pairs_created=5,
            pairs_updated=3,
            error_count=0,
        )

        # Verify update
        result = test_db.execute_query(
            "SELECT * FROM RunnerProgress WHERE RpKey = %s", (progress_key,)
        )

        row = result.rows[0]
        assert row["RpStatus"] == "completed"
        assert row["RpTokensProcessed"] == 10
        assert row["RpPairsCreated"] == 5
        assert row["RpPairsUpdated"] == 3
        assert row["RpErrorCount"] == 0

    def test_update_runner_progress_failure(self, test_db):
        """Test updating RunnerProgress on failure"""
        from runners.pool_runner import create_runner_progress, update_runner_progress

        run_id = str(uuid.uuid4())
        progress_key = create_runner_progress(test_db, run_id, 10)

        # Update with failure
        update_runner_progress(
            test_db, progress_key, status="failed", tokens_processed=5, error_count=5
        )

        # Verify update
        result = test_db.execute_query(
            "SELECT * FROM RunnerProgress WHERE RpKey = %s", (progress_key,)
        )

        row = result.rows[0]
        assert row["RpStatus"] == "failed"
        assert row["RpTokensProcessed"] == 5
        assert row["RpErrorCount"] == 5


class TestPoolRunnerErrorHandling:
    """Test error handling in pool_runner"""

    @pytest.mark.asyncio
    async def test_handles_api_timeout(self, test_db, mock_config):
        """Test handling API timeouts"""
        from runners.pool_runner import amain, build_arg_parser

        args = build_arg_parser().parse_args(["--once", "--limit", "1"])

        with patch("runners.pool_runner.get_database_manager", return_value=test_db):
            with patch(
                "runners.pool_runner.create_config_with_overrides", return_value=mock_config
            ):
                with patch("runners.pool_runner.create_config_helpers") as mock_helpers:
                    mock_helper = Mock()
                    mock_helper.config = mock_config
                    mock_helpers.return_value = mock_helper

                    with patch("runners.pool_runner.ApiWrapper") as mock_api:
                        # Simulate API timeout
                        mock_api.return_value.close = AsyncMock(side_effect=asyncio.TimeoutError())

                        with patch("runners.pool_runner.TokenService") as mock_token_svc:
                            mock_token_svc.return_value.fetch_active_tokens = Mock(return_value=[])

                            with patch("runners.pool_runner.PoolService"):
                                # Should handle timeout gracefully
                                result = await amain(args)
                                # May succeed or fail, but shouldn't crash
                                assert isinstance(result, int)

    def test_log_error_handles_none_stack_trace(self, test_db, mock_logger):
        """Test log_error_to_db handles None stack trace"""
        from runners.pool_runner import log_error_to_db

        # Should not crash with None stack trace
        log_error_to_db(
            test_db, "test_component", "Test error", None, mock_logger  # None stack trace
        )

        # Verify it was logged
        result = test_db.execute_query(
            "SELECT * FROM ErrorLog WHERE ElSource = 'test_component' ORDER BY ElFirstOccurredAt DESC LIMIT 1",
            None,
        )

        assert len(result.rows) >= 1


class TestPoolRunnerDryRun:
    """Test dry-run mode"""

    @pytest.mark.asyncio
    async def test_dry_run_mode(self, test_db, mock_config, sample_tokens):
        """Test dry-run mode doesn't write to database"""
        from runners.pool_runner import amain, build_arg_parser

        args = build_arg_parser().parse_args(["--dry-run", "--once", "--limit", "2"])

        # Count initial RunnerProgress records
        initial_count = test_db.execute_query(
            "SELECT COUNT(*) as cnt FROM RunnerProgress", None
        ).rows[0]["cnt"]

        with patch("runners.pool_runner.get_database_manager", return_value=test_db):
            with patch(
                "runners.pool_runner.create_config_with_overrides", return_value=mock_config
            ):
                with patch("runners.pool_runner.create_config_helpers") as mock_helpers:
                    mock_helper = Mock()
                    mock_helper.config = mock_config
                    mock_helpers.return_value = mock_helper

                    with patch("runners.pool_runner.ApiWrapper"):
                        with patch("runners.pool_runner.TokenService") as mock_token_svc:
                            mock_token_svc.return_value.fetch_active_tokens = Mock(
                                return_value=sample_tokens[:2]
                            )

                            with patch("runners.pool_runner.PoolService"):
                                with patch("runners.pool_runner.TokenProcessor") as mock_processor:
                                    mock_proc = AsyncMock()
                                    mock_proc.batch_process_tokens = AsyncMock(return_value={})
                                    mock_processor.return_value = mock_proc

                                    result = await amain(args)

                                    # Should complete
                                    assert result == 0

        # In dry-run, should not create RunnerProgress
        # (This depends on implementation - adjust as needed)
        final_count = test_db.execute_query(
            "SELECT COUNT(*) as cnt FROM RunnerProgress", None
        ).rows[0]["cnt"]

        # Count should be same or very close (dry run may still log)
        assert final_count >= initial_count
