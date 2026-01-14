# Author: acg
# Phase 3: TTL cache + light error taxonomy + tiny retry helper (no
# external deps)
from __future__ import annotations

import random
import time
from typing import Any, Callable, Dict, Optional, Tuple


# -------------------------
# Error taxonomy (light)
# -------------------------
class RetryableNetworkError(Exception):
    def __init__(self, provider: str, endpoint: str, detail: Any | None = None):
        super().__init__(f"RetryableNetworkError({provider}.{endpoint}): {detail}")
        self.provider = provider
        self.endpoint = endpoint
        self.detail = detail


class RateLimitError(Exception):
    def __init__(self, provider: str, endpoint: str, retry_after_s: float | None = None):
        super().__init__(f"RateLimitError({provider}.{endpoint}) retry_after={retry_after_s}")
        self.provider = provider
        self.endpoint = endpoint
        self.retry_after_s = retry_after_s


class ApiResponseError(Exception):
    def __init__(
        self, provider: str, endpoint: str, code: Any | None = None, message: str | None = None
    ):
        super().__init__(f"ApiResponseError({provider}.{endpoint}) code={code} msg={message}")
        self.provider = provider
        self.endpoint = endpoint
        self.code = code
        self.message = message


# -------------------------
# Simple TTL cache
# -------------------------
class TTLCache:
    """Very small in-memory TTL cache. Not threadsafe; good enough for unit tests & single-process runners."""

    def __init__(self):
        # key -> (expires_at, value)
        self._store: Dict[str, Tuple[float, Any]] = {}

    def get(self, key: str) -> Optional[Any]:
        t = time.time()
        item = self._store.get(key)
        if not item:
            return None
        expires_at, value = item
        if t >= expires_at:
            # expired: delete and miss
            try:
                del self._store[key]
            except KeyError:
                pass
            return None
        return value

    def set(self, key: str, value: Any, ttl_s: float) -> None:
        expires_at = time.time() + ttl_s
        self._store[key] = (expires_at, value)

    def get_or_set(self, key: str, ttl_s: float, loader: Callable[[], Any]) -> Any:
        hit = self.get(key)
        if hit is not None:
            return hit
        val = loader()
        self.set(key, val, ttl_s)
        return val

    def clear(self) -> None:
        self._store.clear()


# -------------------------
# Tiny retry helper
# -------------------------
def retry(
    fn: Callable[[], Any],
    *,
    attempts: int = 3,
    base_delay_s: float = 0.05,
    max_delay_s: float = 0.5,
    jitter: bool = True,
    on_retry: Callable[[int, Exception], None] | None = None,
) -> Any:
    """
    Retry a callable on RetryableNetworkError or RateLimitError.
    Exponential backoff with optional jitter; bounded by max_delay_s.
    """
    last_exc: Exception | None = None
    for i in range(1, attempts + 1):
        try:
            return fn()
        except (RetryableNetworkError, RateLimitError) as e:
            last_exc = e
            if i >= attempts:
                break
            # compute delay
            delay = min(base_delay_s * (2 ** (i - 1)), max_delay_s)
            if isinstance(e, RateLimitError) and e.retry_after_s:
                delay = max(delay, float(e.retry_after_s))
            if jitter:
                delay *= 0.8 + 0.4 * random.random()  # jitter in [0.8, 1.2)
            if on_retry:
                on_retry(i, e)
            time.sleep(delay)
    assert last_exc is not None
    raise last_exc
