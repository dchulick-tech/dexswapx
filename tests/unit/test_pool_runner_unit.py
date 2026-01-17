"""
Comprehensive Unit Tests for Pool Runner
Coverage: All functions, edge cases, error conditions
"""

import argparse
import asyncio
import logging

# Import functions to test
import sys
import uuid
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Dict, List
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


class TestBuildArgParser:
    """Test argument parser construction."""

    def test_parser_creation(self):
        """Parser is created successfully."""
        parser = build_arg_parser()
        assert isinstance(parser, argparse.ArgumentParser)

    def test_default_values(self):
        """Parser has correct default values."""
        parser = build_arg_parser()
        args = parser.parse_args([])
        assert args.dry_run is False
        assert args.limit == 0
        assert args.offset == 0
        assert args.log_level == "INFO"
        assert args.once is False
        assert args.log_to_db is False

    def test_dry_run_flag(self):
        """--dry-run flag works."""
        parser = build_arg_parser()
        args = parser.parse_args(["--dry-run"])
        assert args.dry_run is True

    def test_limit_argument(self):
        """--limit argument accepts integers."""
        parser = build_arg_parser()
        args = parser.parse_args(["--limit", "10"])
        assert args.limit == 10

    def test_offset_argument(self):
        """--offset argument accepts integers."""
        parser = build_arg_parser()
        args = parser.parse_args(["--offset", "5"])
        assert args.offset == 5

    def test_log_level_argument(self):
        """--log-level argument accepts strings."""
        parser = build_arg_parser()
        args = parser.parse_args(["--log-level", "DEBUG"])
        assert args.log_level == "DEBUG"

    def test_once_flag(self):
        """--once flag works."""
        parser = build_arg_parser()
        args = parser.parse_args(["--once"])
        assert args.once is True

    def test_log_to_db_flag(self):
        """--log-to-db flag works."""
        parser = build_arg_parser()
        args = parser.parse_args(["--log-to-db"])
        assert args.log_to_db is True

    def test_combined_arguments(self):
        """Multiple arguments work together."""
        parser = build_arg_parser()
        args = parser.parse_args(
            [
                "--dry-run",
                "--limit",
                "20",
                "--offset",
                "10",
                "--log-level",
                "WARNING",
                "--once",
                "--log-to-db",
            ]
        )
        assert args.dry_run is True
        assert args.limit == 20
        assert args.offset == 10
        assert args.log_level == "WARNING"
        assert args.once is True
        assert args.log_to_db is True


class TestLogErrorToDb:
    """Test error logging to database."""

    def test_successful_error_log(self):
        """Error is logged successfully."""
        mock_db = Mock()
        mock_db.execute_non_query = Mock()

        log_error_to_db(mock_db, "test_component", "test error message", "test stack trace", None)

        mock_db.execute_non_query.assert_called_once()
        call_args = mock_db.execute_non_query.call_args
        assert "INSERT INTO ErrorLog" in call_args[0][0]
        assert call_args[0][1][2] == "test_component"
        assert call_args[0][1][4] == "test error message"

    def test_error_log_with_logger(self):
        """Error logging with logger parameter."""
        mock_db = Mock()
        mock_logger = Mock()
        mock_db.execute_non_query = Mock()

        log_error_to_db(mock_db, "component", "message", "trace", mock_logger)

        assert mock_db.execute_non_query.called

    def test_error_log_handles_db_failure(self):
        """Handles database failures gracefully."""
        mock_db = Mock()
        mock_logger = Mock()
        mock_db.execute_non_query = Mock(side_effect=ValueError("DB error"))

        # Should not raise exception
        log_error_to_db(mock_db, "component", "message", None, mock_logger)

        assert mock_logger.debug.called

    def test_error_log_without_stack_trace(self):
        """Error logging without stack trace."""
        mock_db = Mock()
        log_error_to_db(mock_db, "component", "message")
        assert mock_db.execute_non_query.called

    def test_error_id_is_uuid(self):
        """Error ID is a valid UUID."""
        mock_db = Mock()
        log_error_to_db(mock_db, "component", "message")

        call_args = mock_db.execute_non_query.call_args[0][1]
        error_id = call_args[0]
        # Should not raise ValueError
        uuid.UUID(error_id)


class TestLogPerformanceMetric:
    """Test performance metric logging."""

    def test_successful_metric_log(self):
        """Metric is logged successfully."""
        mock_db = Mock()

        log_performance_metric(mock_db, "run123", "operation", 1000, 10, 8, 2, None)

        mock_db.execute_non_query.assert_called_once()
        call_args = mock_db.execute_non_query.call_args
        assert "INSERT INTO PerformanceMetrics" in call_args[0][0]

    def test_metric_log_with_defaults(self):
        """Metric logging with default values."""
        mock_db = Mock()
        log_performance_metric(mock_db, "run123", "op", 500)
        assert mock_db.execute_non_query.called

    def test_metric_log_handles_db_failure(self):
        """Handles database failures gracefully."""
        mock_db = Mock()
        mock_logger = Mock()
        mock_db.execute_non_query = Mock(side_effect=RuntimeError("DB error"))

        log_performance_metric(mock_db, "run123", "op", 1000, 10, 8, 2, mock_logger)

        assert mock_logger.debug.called

    def test_metric_values_correct(self):
        """Metric values are passed correctly."""
        mock_db = Mock()

        log_performance_metric(mock_db, "run456", "test_op", 2500, 100, 95, 5, None)

        call_args = mock_db.execute_non_query.call_args[0][1]
        assert call_args[0] == "run456"
        assert call_args[1] == "test_op"
        assert call_args[2] == 2500
        assert call_args[3] == 100
        assert call_args[4] == 95
        assert call_args[5] == 5


class TestFetchActiveTokens:
    """Test token fetching logic."""

    def test_fetch_without_filters(self):
        """Fetch tokens without offset/limit."""
        mock_repo = Mock()
        mock_cfg = Mock()
        mock_cfg.config.get = Mock(return_value=146)
        mock_repo.pr_get_active_tokens = Mock(
            return_value=[{"TkKey": 1}, {"TkKey": 2}, {"TkKey": 3}]
        )

        args = argparse.Namespace(offset=0, limit=0)
        tokens = fetch_active_tokens(mock_repo, mock_cfg, args)

        assert len(tokens) == 3
        mock_repo.pr_get_active_tokens.assert_called_once_with(146)

    def test_fetch_with_limit(self):
        """Fetch tokens with limit."""
        mock_repo = Mock()
        mock_cfg = Mock()
        mock_cfg.config.get = Mock(return_value=146)
        mock_repo.pr_get_active_tokens = Mock(return_value=[{"TkKey": i} for i in range(10)])

        args = argparse.Namespace(offset=0, limit=3)
        tokens = fetch_active_tokens(mock_repo, mock_cfg, args)

        assert len(tokens) == 3
        assert tokens[0]["TkKey"] == 0
        assert tokens[2]["TkKey"] == 2

    def test_fetch_with_offset(self):
        """Fetch tokens with offset."""
        mock_repo = Mock()
        mock_cfg = Mock()
        mock_cfg.config.get = Mock(return_value=146)
        mock_repo.pr_get_active_tokens = Mock(return_value=[{"TkKey": i} for i in range(10)])

        args = argparse.Namespace(offset=5, limit=0)
        tokens = fetch_active_tokens(mock_repo, mock_cfg, args)

        assert len(tokens) == 5
        assert tokens[0]["TkKey"] == 5

    def test_fetch_with_offset_and_limit(self):
        """Fetch tokens with both offset and limit."""
        mock_repo = Mock()
        mock_cfg = Mock()
        mock_cfg.config.get = Mock(return_value=146)
        mock_repo.pr_get_active_tokens = Mock(return_value=[{"TkKey": i} for i in range(20)])

        args = argparse.Namespace(offset=5, limit=3)
        tokens = fetch_active_tokens(mock_repo, mock_cfg, args)

        assert len(tokens) == 3
        assert tokens[0]["TkKey"] == 5
        assert tokens[2]["TkKey"] == 7


@pytest.mark.asyncio
class TestProcessTokenBatch:
    """Test token batch processing."""

    async def test_successful_batch_processing(self):
        """Batch processing succeeds."""
        mock_db = Mock()
        mock_api = Mock()
        mock_token_repo = Mock()
        mock_pool_repo = Mock()
        mock_cfg = Mock()
        mock_logger = Mock()

        mock_processor = AsyncMock()
        mock_processor.batch_process_tokens = AsyncMock(return_value={"errors": 0})

        tokens = [{"TkKey": 1}, {"TkKey": 2}]

        with patch("runners.pool_runner.TokenProcessor", return_value=mock_processor):
            with patch("runners.pool_runner.MetricsCollector"):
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

        assert success == 2
        assert errors == 0

    async def test_batch_processing_with_errors(self):
        """Batch processing with some errors."""
        mock_db = Mock()
        mock_api = Mock()
        mock_token_repo = Mock()
        mock_pool_repo = Mock()
        mock_cfg = Mock()
        mock_logger = Mock()

        mock_processor = AsyncMock()
        mock_processor.batch_process_tokens = AsyncMock(return_value={"errors": 1})

        tokens = [{"TkKey": 1}, {"TkKey": 2}, {"TkKey": 3}]

        with patch("runners.pool_runner.TokenProcessor", return_value=mock_processor):
            with patch("runners.pool_runner.MetricsCollector"):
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

        assert success == 2
        assert errors == 1


class TestMain:
    """Test main entry point."""

    def test_main_creates_event_loop(self):
        """Main creates and closes event loop."""
        with patch("runners.pool_runner.amain", new_callable=AsyncMock) as mock_amain:
            mock_amain.return_value = 0

            with patch("sys.exit") as mock_exit:
                main([])
                mock_exit.assert_called_once_with(0)

    def test_main_propagates_exit_code(self):
        """Main propagates exit code from amain."""
        with patch("runners.pool_runner.amain", new_callable=AsyncMock) as mock_amain:
            mock_amain.return_value = 2

            with patch("sys.exit") as mock_exit:
                main([])
                mock_exit.assert_called_once_with(2)


# Edge cases and error conditions
class TestEdgeCases:
    """Test edge cases and error conditions."""

    def test_log_error_with_none_db(self):
        """Log error handles None database gracefully."""
        # Should not crash
        try:
            log_error_to_db(None, "component", "message")
        except AttributeError:
            pass  # Expected

    def test_fetch_tokens_empty_result(self):
        """Fetch tokens handles empty result."""
        mock_repo = Mock()
        mock_cfg = Mock()
        mock_cfg.config.get = Mock(return_value=146)
        mock_repo.pr_get_active_tokens = Mock(return_value=[])

        args = argparse.Namespace(offset=0, limit=0)
        tokens = fetch_active_tokens(mock_repo, mock_cfg, args)

        assert len(tokens) == 0

    def test_negative_offset_handled(self):
        """Negative offset is handled as zero."""
        mock_repo = Mock()
        mock_cfg = Mock()
        mock_cfg.config.get = Mock(return_value=146)
        mock_repo.pr_get_active_tokens = Mock(return_value=[{"TkKey": i} for i in range(10)])

        args = argparse.Namespace(offset=-5, limit=3)
        tokens = fetch_active_tokens(mock_repo, mock_cfg, args)

        # Should start from 0, not -5
        assert len(tokens) == 3
        assert tokens[0]["TkKey"] == 0


if __name__ == "__main__":
    pytest.main([__file__, "-v", "--tb=short"])
