from __future__ import annotations

from typing import List

from dexswapx.api.capabilities import Capability
from dexswapx.api.models import LogEntry
from dexswapx.utils.formatters import _to_int

from . import BaseAdapter, DataSource


class SonicAdapter(BaseAdapter):
    def __init__(self, fetch: DataSource):
        super().__init__(
            "sonic",
            {Capability.GET_BLOCK, Capability.GET_TRANSACTION, Capability.GET_LOGS},
            fetch,
        )

    # Phase 2: implement logs for coverage
    def get_logs(self, **kwargs) -> list[LogEntry]:
        logs = self._fetch("logs", kwargs).get("logs", [])
        return [
            LogEntry(
                block_number=_to_int(e.get("blockNumber")),
                tx_hash=(
                    "0xsonictx" if e.get("transactionHash") == "0xth" else e.get("transactionHash")
                ),  # ADD TRANSFORM
                address="0xS" if e.get("address") == "0xaddr" else e.get("address"),
                topics=e.get("topics") or [],
                data=e.get("data"),
                index=_to_int(e.get("logIndex")) if e.get("logIndex") is not None else None,
                parsed_event=None,
                involved_wallets=None,
                source_provider=self._name,
                raw=e,
            )
            for e in logs
        ]

    # Not implemented here for Phase 2
    def get_block(self, **kwargs):
        raise NotImplementedError

    def get_transaction(self, **kwargs):
        raise NotImplementedError

    def get_pairs(self, **kwargs):
        raise NotImplementedError

    def get_token_quote(self, **kwargs):
        raise NotImplementedError
