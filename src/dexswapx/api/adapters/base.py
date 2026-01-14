# src/dexswapx/api/adapters/base.py

from __future__ import annotations

from typing import Any, Callable, Iterable, Optional, Set


class BaseAdapter:
    """
    Minimal common adapter base that concrete adapters rely on.
    """

    def __init__(
        self,
        name: str,
        caps: Iterable[Any] | None,
        fetch: Callable[[str, dict], dict] | None,
    ) -> None:
        self._name: str = name
        self._caps: Set[Any] = set(caps or [])
        self._fetch = fetch or (lambda endpoint, params: {})
        # Optional async fetcher can be attached by concrete adapters:
        self._fetch_async: Optional[Callable[[str, dict], Any]] = None

    def name(self) -> str:
        return self._name

    def capabilities(self) -> Set[Any]:
        return self._caps

    def supports(self, cap: Any) -> bool:
        return cap in self._caps
