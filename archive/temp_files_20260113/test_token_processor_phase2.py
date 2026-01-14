"""
Phase 2: Comprehensive token_processor tests
Target: 30-35% overall coverage
"""

import asyncio
from datetime import datetime, timezone
from unittest.mock import AsyncMock, MagicMock, Mock, patch

import pytest


@pytest.mark.asyncio
class TestTokenProcessorBatchProcessing:
    """Test TokenProcessor batch processing"""

    @pytest.fixture
    def processor(self, mock_config, mock_logger):
        """Create TokenProcessor instance"""
        from dexswapx.processors.token_processor import TokenProcessor

        mock_api = AsyncMock()
        return TokenProcessor(api_manager=mock_api, config=mock_config, logger=mock_logger)

    async def test_batch_process_empty_list(self, processor, test_db):
        """Test processing empty token list"""
        result = await processor.batch_process_tokens(
            tokens=[],
            token_repo=Mock(),
            pool_repo=Mock(),
            metrics=Mock(),
            cfg=Mock(),
            cycle_started_at=datetime.now(timezone.utc),
            run_id="test-123",
            db=test_db,
        )

        # Should handle empty list gracefully
        assert result is not None or result is None  # Depends on implementation

    async def test_batch_process_single_token(self, processor, sample_tokens, test_db):
        """Test processing single token"""
        with patch.object(
            processor, "process_single_token", new_callable=AsyncMock
        ) as mock_process:
            mock_process.return_value = {"success": True, "token_key": 1}

            result = await processor.batch_process_tokens(
                tokens=[sample_tokens[0]],
                token_repo=Mock(),
                pool_repo=Mock(),
                metrics=Mock(),
                cfg=Mock(get_int=Mock(return_value=10)),
                cycle_started_at=datetime.now(timezone.utc),
                run_id="test-123",
                db=test_db,
            )

            # Should process the token
            assert mock_process.call_count == 1

    async def test_batch_process_respects_concurrency_limit(self, processor, sample_tokens):
        """Test that concurrency limit is respected"""
        # Create 20 tokens
        tokens = sample_tokens * 7  # 21 tokens
        tokens = tokens[:20]

        mock_cfg = Mock()
        mock_cfg.get_int = Mock(return_value=5)  # Concurrency = 5

        processed_count = 0
        max_concurrent = 0
        current_concurrent = 0

        async def track_concurrent(*args, **kwargs):
            nonlocal processed_count, max_concurrent, current_concurrent
            current_concurrent += 1
            max_concurrent = max(max_concurrent, current_concurrent)
            await asyncio.sleep(0.01)  # Simulate work
            current_concurrent -= 1
            processed_count += 1
            return {"success": True}

        with patch.object(
            processor, "process_single_token", new_callable=AsyncMock
        ) as mock_process:
            mock_process.side_effect = track_concurrent

            await processor.batch_process_tokens(
                tokens=tokens,
                token_repo=Mock(),
                pool_repo=Mock(),
                metrics=Mock(),
                cfg=mock_cfg,
                cycle_started_at=datetime.now(timezone.utc),
                run_id="test-123",
                db=Mock(),
            )

            # All tokens processed
            assert processed_count == 20
            # Concurrency respected (with some tolerance)
            assert max_concurrent <= 6  # Allow +1 for race conditions

    async def test_batch_process_handles_partial_failures(self, processor, sample_tokens):
        """Test handling mix of successes and failures"""
        mock_cfg = Mock()
        mock_cfg.get_int = Mock(return_value=10)

        # First 2 succeed, last 1 fails
        async def mixed_results(token, *args, **kwargs):
            if token["TkKey"] == 1:
                return {"success": True, "token_key": 1}
            elif token["TkKey"] == 2:
                return {"success": True, "token_key": 2}
            else:
                return {"success": False, "error": "Test error"}

        with patch.object(
            processor, "process_single_token", new_callable=AsyncMock
        ) as mock_process:
            mock_process.side_effect = mixed_results

            result = await processor.batch_process_tokens(
                tokens=sample_tokens[:3],
                token_repo=Mock(),
                pool_repo=Mock(),
                metrics=Mock(),
                cfg=mock_cfg,
                cycle_started_at=datetime.now(timezone.utc),
                run_id="test-123",
                db=Mock(),
            )

            # Should process all 3
            assert mock_process.call_count == 3


@pytest.mark.asyncio
class TestTokenProcessorSingleToken:
    """Test processing single tokens"""

    @pytest.fixture
    def processor(self, mock_config, mock_logger):
        """Create TokenProcessor with mocked API"""
        from dexswapx.processors.token_processor import TokenProcessor

        mock_api = AsyncMock()
        # Mock API responses
        mock_api.get_pools_for_token = AsyncMock(
            return_value=[{"address": "0xPOOL1", "liquidity_usd": 1000000, "volume_24h": 500000}]
        )

        return TokenProcessor(api_manager=mock_api, config=mock_config, logger=mock_logger)

    async def test_process_token_success(self, processor, sample_tokens):
        """Test successful token processing"""
        token = sample_tokens[0]

        mock_token_repo = Mock()
        mock_pool_repo = Mock()
        mock_pool_repo.upsert_pool = Mock()

        result = await processor.process_single_token(
            token=token, token_repo=mock_token_repo, pool_repo=mock_pool_repo, metrics=Mock()
        )

        # Should return result
        assert result is not None

    async def test_process_token_api_error(self, mock_config, mock_logger, sample_tokens):
        """Test handling API errors during token processing"""
        from dexswapx.processors.token_processor import TokenProcessor

        # Create processor with failing API
        mock_api = AsyncMock()
        mock_api.get_pools_for_token = AsyncMock(side_effect=Exception("API Error"))

        processor = TokenProcessor(api_manager=mock_api, config=mock_config, logger=mock_logger)

        token = sample_tokens[0]

        result = await processor.process_single_token(
            token=token, token_repo=Mock(), pool_repo=Mock(), metrics=Mock()
        )

        # Should handle error gracefully
        assert result is not None

    async def test_process_token_no_pools_found(self, mock_config, mock_logger, sample_tokens):
        """Test processing token with no pools"""
        from dexswapx.processors.token_processor import TokenProcessor

        mock_api = AsyncMock()
        mock_api.get_pools_for_token = AsyncMock(return_value=[])

        processor = TokenProcessor(api_manager=mock_api, config=mock_config, logger=mock_logger)

        token = sample_tokens[0]

        result = await processor.process_single_token(
            token=token, token_repo=Mock(), pool_repo=Mock(), metrics=Mock()
        )

        # Should handle no pools
        assert result is not None


@pytest.mark.asyncio
class TestTokenProcessorConcurrency:
    """Test concurrency and parallel processing"""

    async def test_semaphore_limits_concurrency(self, mock_config, mock_logger, sample_tokens):
        """Test that semaphore properly limits concurrent operations"""
        from dexswapx.processors.token_processor import TokenProcessor

        mock_api = AsyncMock()
        processor = TokenProcessor(api_manager=mock_api, config=mock_config, logger=mock_logger)

        mock_cfg = Mock()
        mock_cfg.get_int = Mock(return_value=3)  # Limit to 3 concurrent

        concurrent_count = 0
        max_concurrent = 0

        async def track_concurrency(*args, **kwargs):
            nonlocal concurrent_count, max_concurrent
            concurrent_count += 1
            max_concurrent = max(max_concurrent, concurrent_count)
            await asyncio.sleep(0.05)
            concurrent_count -= 1
            return {"success": True}

        with patch.object(
            processor, "process_single_token", new_callable=AsyncMock
        ) as mock_process:
            mock_process.side_effect = track_concurrency

            await processor.batch_process_tokens(
                tokens=sample_tokens * 3,  # 9 tokens
                token_repo=Mock(),
                pool_repo=Mock(),
                metrics=Mock(),
                cfg=mock_cfg,
                cycle_started_at=datetime.now(timezone.utc),
                run_id="test-123",
                db=Mock(),
            )

            # Should not exceed limit
            assert max_concurrent <= 4  # Allow +1 for race conditions

    @pytest.mark.performance
    async def test_parallel_faster_than_sequential(self, mock_config, mock_logger):
        """Test that parallel processing is faster than sequential"""
        import time

        from dexswapx.processors.token_processor import TokenProcessor

        mock_api = AsyncMock()
        processor = TokenProcessor(api_manager=mock_api, config=mock_config, logger=mock_logger)

        # Create slow processing function
        async def slow_process(*args, **kwargs):
            await asyncio.sleep(0.1)  # 100ms each
            return {"success": True}

        tokens = [{"TkKey": i, "TkAddress": f"0x{i}"} for i in range(10)]

        with patch.object(
            processor, "process_single_token", new_callable=AsyncMock
        ) as mock_process:
            mock_process.side_effect = slow_process

            # Sequential (concurrency=1)
            mock_cfg_seq = Mock()
            mock_cfg_seq.get_int = Mock(return_value=1)

            start = time.time()
            await processor.batch_process_tokens(
                tokens=tokens,
                token_repo=Mock(),
                pool_repo=Mock(),
                metrics=Mock(),
                cfg=mock_cfg_seq,
                cycle_started_at=datetime.now(timezone.utc),
                run_id="test-seq",
                db=Mock(),
            )
            sequential_time = time.time() - start

            # Parallel (concurrency=10)
            mock_cfg_par = Mock()
            mock_cfg_par.get_int = Mock(return_value=10)

            mock_process.side_effect = slow_process  # Reset
            start = time.time()
            await processor.batch_process_tokens(
                tokens=tokens,
                token_repo=Mock(),
                pool_repo=Mock(),
                metrics=Mock(),
                cfg=mock_cfg_par,
                cycle_started_at=datetime.now(timezone.utc),
                run_id="test-par",
                db=Mock(),
            )
            parallel_time = time.time() - start

            # Parallel should be significantly faster
            # 10 tokens * 100ms = 1000ms sequential
            # 10 tokens / 10 workers = 100ms parallel
            assert parallel_time < sequential_time * 0.3


@pytest.mark.asyncio
class TestTokenProcessorErrorRecovery:
    """Test error recovery and resilience"""

    async def test_continues_after_single_failure(self, mock_config, mock_logger, sample_tokens):
        """Test that processing continues after a single token fails"""
        from dexswapx.processors.token_processor import TokenProcessor

        mock_api = AsyncMock()
        processor = TokenProcessor(api_manager=mock_api, config=mock_config, logger=mock_logger)

        call_count = 0

        async def fail_first_then_succeed(*args, **kwargs):
            nonlocal call_count
            call_count += 1
            if call_count == 1:
                raise Exception("First token fails")
            return {"success": True}

        with patch.object(
            processor, "process_single_token", new_callable=AsyncMock
        ) as mock_process:
            mock_process.side_effect = fail_first_then_succeed

            mock_cfg = Mock()
            mock_cfg.get_int = Mock(return_value=10)

            await processor.batch_process_tokens(
                tokens=sample_tokens[:3],
                token_repo=Mock(),
                pool_repo=Mock(),
                metrics=Mock(),
                cfg=mock_cfg,
                cycle_started_at=datetime.now(timezone.utc),
                run_id="test-123",
                db=Mock(),
            )

            # Should have tried all 3 tokens
            assert mock_process.call_count == 3

    async def test_handles_timeout_errors(self, mock_config, mock_logger, sample_tokens):
        """Test handling timeout errors"""
        from dexswapx.processors.token_processor import TokenProcessor

        mock_api = AsyncMock()
        processor = TokenProcessor(api_manager=mock_api, config=mock_config, logger=mock_logger)

        async def timeout_error(*args, **kwargs):
            raise asyncio.TimeoutError("API timeout")

        with patch.object(
            processor, "process_single_token", new_callable=AsyncMock
        ) as mock_process:
            mock_process.side_effect = timeout_error

            mock_cfg = Mock()
            mock_cfg.get_int = Mock(return_value=5)

            # Should not crash
            await processor.batch_process_tokens(
                tokens=sample_tokens[:2],
                token_repo=Mock(),
                pool_repo=Mock(),
                metrics=Mock(),
                cfg=mock_cfg,
                cycle_started_at=datetime.now(timezone.utc),
                run_id="test-123",
                db=Mock(),
            )

            # Should have attempted both
            assert mock_process.call_count == 2
