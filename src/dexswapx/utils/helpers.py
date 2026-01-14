#!/usr/bin/env python3
"""
DexSwapX Helpers
================
Lightweight utilities for timing, performance logging, async batching, retry
wrappers, and small collection helpers.

Key design goals
----------------
- Zero heavy/top-level project imports (avoids circular imports).
- A single Timer implementation (context manager) to end duplicate/looping definitions.
- Lazy imports inside functions/decorators when integration with the wider app is needed.
"""

from __future__ import annotations

import asyncio
import logging
import threading
import time
import traceback
from contextlib import contextmanager
from dataclasses import dataclass
from datetime import datetime, timezone
from enum import Enum
from functools import wraps
from typing import Any, Awaitable, Callable, Dict, Iterable, List, Optional, Tuple

# ===============================================================================
# PERFORMANCE LOGGING (lazy project imports to avoid cycles)
# ===============================================================================


def performance_logged(
    *,
    runner: str | None,
    operation: str,
    entity_key_getter: Optional[Callable[[Any, tuple, dict], Any]] = None,
    address_getter: Optional[Callable[[Any, tuple, dict], Optional[str]]] = None,
    block_range_getter: Optional[Callable[[Any, tuple, dict], Optional[Tuple[int, int]]]] = None,
    logs_found_getter: Optional[Callable[[Any, tuple, dict], Optional[int]]] = None,
    api_time_getter: Optional[Callable[[Any, tuple, dict], Optional[float]]] = None,
    processing_time_getter: Optional[Callable[[Any, tuple, dict], Optional[float]]] = None,
    rate_getter: Optional[Callable[[Any, tuple, dict], Optional[float]]] = None,
    timestamp_getter: Optional[Callable[[Any, tuple, dict], Optional[datetime]]] = None,
):
    """
    Decorator to log performance metrics to the DB. All project imports are
    performed lazily at call-time to prevent circular imports.
    """

    def deco(func: Callable):
        @wraps(func)
        def wrapper(*args, **kwargs):
            t0 = time.perf_counter()
            ok = True
            result = None
            try:
                result = func(*args, **kwargs)
                return result
            except Exception:
                ok = False
                raise
            finally:
                dur_ms = (time.perf_counter() - t0) * 1000.0
                try:
                    # Lazy imports to avoid import-time cycles
                    from dexswapx.core.integration import get_config_manager  # type: ignore
                    from dexswapx.database.factory import get_database_manager  # type: ignore

                    db = get_database_manager()
                    cfg = get_config_manager()
                    runner_name = runner or getattr(
                        cfg, "get_active_runner", lambda _default: "pool_runner"
                    )("pool_runner")

                    ek = addr = None
                    bstart = bend = logs_found = api_ms = proc_ms = rate = ts = None

                    if ok and entity_key_getter:
                        ek = entity_key_getter(result, args, kwargs)
                    if address_getter:
                        addr = address_getter(result, args, kwargs)
                    if block_range_getter:
                        br = block_range_getter(result, args, kwargs)
                        if br and isinstance(br, (tuple, list)) and len(br) == 2:
                            bstart, bend = br
                    if logs_found_getter:
                        logs_found = logs_found_getter(result, args, kwargs)
                    if api_time_getter:
                        api_ms = api_time_getter(result, args, kwargs)
                    if processing_time_getter:
                        proc_ms = processing_time_getter(result, args, kwargs)
                    if rate_getter:
                        rate = rate_getter(result, args, kwargs)
                    if timestamp_getter:
                        ts = timestamp_getter(result, args, kwargs)

                    # Persist (never fail the main path on logging issues)
                    db.insert_performance_log(
                        runner=runner_name,
                        module=f"{func.__module__}.{func.__qualname__}",
                        operation=operation,
                        duration_ms=dur_ms,
                        success=ok,
                        entity_key=ek,
                        address=addr,
                        block_start=bstart,
                        block_end=bend,
                        logs_found=logs_found,
                        processing_time_ms=proc_ms,
                        api_response_time_ms=api_ms,
                        processing_rate=rate,
                        timestamp_override=ts,
                        extra=None,
                    )
                except Exception:
                    # swallow logging/DB errors
                    pass

        return wrapper

    return deco


# ===============================================================================
# TIMING
# ===============================================================================


@dataclass
class TimingResult:
    """Result of a timing operation."""

    duration_seconds: float
    start_time: Optional[datetime] = None
    end_time: Optional[datetime] = None

    @property
    def duration_ms(self) -> float:
        return self.duration_seconds * 1000.0


class Timer:
    """
    Simple context-manager timer using monotonic wall time.
    (Consolidated to a single implementation to eliminate duplicate Timer classes.)
    """

    def __init__(self, operation_name: str = "operation"):
        self.operation_name = operation_name
        self._t0: Optional[float] = None
        self._t1: Optional[float] = None

    def __enter__(self) -> "Timer":
        self._t0 = time.perf_counter()
        return self

    def __exit__(self, exc_type, exc, tb) -> None:
        self._t1 = time.perf_counter()

    def stop(self) -> TimingResult:
        if self._t0 is None:
            # not started
            return TimingResult(0.0, None, None)
        end = self._t1 if self._t1 is not None else time.perf_counter()
        dur_s = max(0.0, end - self._t0)
        # For compatibility with code that expected start/end datetimes
        start_dt = datetime.now(timezone.utc) if self._t0 is not None else None
        end_dt = datetime.now(timezone.utc)
        return TimingResult(duration_seconds=dur_s, start_time=start_dt, end_time=end_dt)


# ===============================================================================
# PERFORMANCE MONITOR (in-memory)
# ===============================================================================


class PerformanceMonitor:
    """Thread-safe in-memory performance tally (no I/O)."""

    def __init__(self, logger: Optional[logging.Logger] = None):
        self.logger = logger or logging.getLogger(__name__)
        self._metrics: Dict[str, Dict[str, float]] = {}
        self._lock = threading.Lock()

    def record_operation(self, operation: str, duration_ms: float, success: bool = True) -> None:
        with self._lock:
            m = self._metrics.setdefault(
                operation,
                {
                    "total_calls": 0.0,
                    "successful_calls": 0.0,
                    "total_duration_ms": 0.0,
                    "min_duration_ms": float("inf"),
                    "max_duration_ms": 0.0,
                    "avg_duration_ms": 0.0,
                },
            )
            m["total_calls"] += 1.0
            if success:
                m["successful_calls"] += 1.0
            m["total_duration_ms"] += float(duration_ms)
            m["min_duration_ms"] = min(m["min_duration_ms"], float(duration_ms))
            m["max_duration_ms"] = max(m["max_duration_ms"], float(duration_ms))
            m["avg_duration_ms"] = m["total_duration_ms"] / max(1.0, m["total_calls"])

    @contextmanager
    def measure_operation(self, operation_name: str):
        t0 = time.perf_counter()
        ok = True
        try:
            yield
        except Exception:
            ok = False
            raise
        finally:
            self.record_operation(operation_name, (time.perf_counter() - t0) * 1000.0, ok)

    def get_performance_metrics(self) -> Dict[str, Any]:
        with self._lock:
            total_calls = sum(m["total_calls"] for m in self._metrics.values()) or 0.0
            total_success = sum(m["successful_calls"] for m in self._metrics.values()) or 0.0
            overall = 100.0 if total_calls == 0.0 else (total_success / total_calls) * 100.0
            return {
                "operations": {k: dict(v) for k, v in self._metrics.items()},
                "total_operations": int(total_calls),
                "total_successful": int(total_success),
                "overall_success_rate": overall,
            }


# ===============================================================================
# BATCHING / CONCURRENCY HELPERS
# ===============================================================================


class AsyncBatch:
    """Utility for batching async operations with optional pacing."""

    def __init__(self, batch_size: int = 10, delay: float = 0.0):
        self.batch_size = int(batch_size)
        self.delay = float(delay)
        self._batch: List[Awaitable] = []

    async def add(self, coro: Awaitable):
        self._batch.append(coro)
        if len(self._batch) >= self.batch_size:
            await self.execute()

    async def execute(self) -> List[Any]:
        if not self._batch:
            return []
        batch, self._batch = self._batch, []
        results = await asyncio.gather(*batch, return_exceptions=True)
        if self.delay > 0:
            await asyncio.sleep(self.delay)
        return results

    async def finalize(self) -> List[Any]:
        return await self.execute()


# ===============================================================================
# SMALL UTILITIES
# ===============================================================================


def safe_execute(
    func: Callable, *args, default: Any = None, logger: Optional[logging.Logger] = None, **kwargs
) -> Any:
    try:
        return func(*args, **kwargs)
    except Exception as e:
        if logger:
            logger.error(f"Error executing {func.__name__}: {e}")
        return default


async def safe_execute_async(
    func: Callable[..., Awaitable],
    *args,
    default: Any = None,
    logger: Optional[logging.Logger] = None,
    **kwargs,
) -> Any:
    try:
        return await func(*args, **kwargs)
    except Exception as e:
        if logger:
            logger.error(f"Error executing {getattr(func, '__name__', str(func))}: {e}")
        return default


def get_memory_usage() -> float:
    """Return current process RSS in MB (0.0 if psutil not installed)."""
    try:
        import psutil  # type: ignore

        return psutil.Process().memory_info().rss / 1024.0 / 1024.0
    except Exception:
        return 0.0


def get_error_info(exc: BaseException) -> str:
    """Return a concise error string with traceback tail."""
    tb = "".join(traceback.format_exception(type(exc), exc, exc.__traceback__))
    tail = "\n".join(tb.strip().splitlines()[-6:])
    return f"{type(exc).__name__}: {exc}\n{tail}"


class RetryStrategy(Enum):
    NO_RETRY = 0
    FIXED = 1
    EXPONENTIAL = 2


@contextmanager
def suppress_exceptions(*exceptions: type[BaseException]):
    try:
        yield
    except exceptions or Exception:
        # swallow anything listed; if none provided, swallow all
        pass


def log_exceptions(logger: logging.Logger):
    """Decorator to log exceptions and re-raise."""

    def deco(func: Callable):
        @wraps(func)
        def wrapper(*args, **kwargs):
            try:
                return func(*args, **kwargs)
            except Exception as e:
                logger.error(
                    "Unhandled exception in %s: %s\n%s",
                    func.__qualname__,
                    e,
                    traceback.format_exc(),
                )
                raise

        return wrapper

    return deco


def chunk_list(items: Iterable[Any], chunk_size: int) -> Iterable[List[Any]]:
    """Yield fixed-size chunks from an iterable."""
    if chunk_size <= 0:
        raise ValueError("chunk_size must be > 0")
    chunk: List[Any] = []
    for it in items:
        chunk.append(it)
        if len(chunk) >= chunk_size:
            yield chunk
            chunk = []
    if chunk:
        yield chunk


def flatten_dict(d: Dict[str, Any], parent_key: str = "", sep: str = ".") -> Dict[str, Any]:
    out: Dict[str, Any] = {}
    for k, v in d.items():
        nk = f"{parent_key}{sep}{k}" if parent_key else str(k)
        if isinstance(v, dict):
            out.update(flatten_dict(v, nk, sep))
        else:
            out[nk] = v
    return out


def deep_merge_dicts(a: Dict[str, Any], b: Dict[str, Any]) -> Dict[str, Any]:
    out = dict(a)
    for k, v in b.items():
        if k in out and isinstance(out[k], dict) and isinstance(v, dict):
            out[k] = deep_merge_dicts(out[k], v)
        else:
            out[k] = v
    return out


async def run_with_timeout(coro: Awaitable[Any], timeout: float, default: Any = None) -> Any:
    try:
        return await asyncio.wait_for(coro, timeout=timeout)
    except asyncio.TimeoutError:
        return default


async def gather_with_limit(
    tasks: Iterable[Callable[[], Awaitable[Any]]], limit: int = 5, return_exceptions: bool = True
) -> List[Any]:
    """
    Run callables that return coroutines with a concurrency limit.
    """
    sem = asyncio.Semaphore(max(1, int(limit)))
    results: List[Any] = []

    async def _run(fn: Callable[[], Awaitable[Any]]):
        async with sem:
            return await fn()

    coros = [_run(t) for t in tasks]
    results = await asyncio.gather(*coros, return_exceptions=return_exceptions)
    return results


# Public API
__all__ = [
    "performance_logged",
    "TimingResult",
    "Timer",
    "PerformanceMonitor",
    "AsyncBatch",
    "safe_execute",
    "safe_execute_async",
    "get_memory_usage",
    "get_error_info",
    "chunk_list",
    "flatten_dict",
    "deep_merge_dicts",
    "RetryStrategy",
    "suppress_exceptions",
    "log_exceptions",
    "run_with_timeout",
    "gather_with_limit",
]
