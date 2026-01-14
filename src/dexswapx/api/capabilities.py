# Author: acg
# Phase 1: Capabilities enum + placeholder provider map
from __future__ import annotations

from enum import Enum, auto
from typing import Dict, Set


class Capability(Enum):
    GET_PAIRS = auto()
    GET_QUOTE = auto()
    GET_BLOCK = auto()
    GET_TRANSACTION = auto()
    GET_LOGS = auto()
    TRACE_FILTER = auto()
    GET_SNAPSHOT = auto()
    ETH_CALL = auto()
    TRACE_CALL = auto()
    GET_ABI = auto()
    GENERIC_JSON_RPC = auto()


# Filled with reasonable defaults; refined in Phase 2 with adapters.
PROVIDER_CAPABILITIES: Dict[str, Set[Capability]] = {
    "dexscreener": {Capability.GET_PAIRS, Capability.GET_QUOTE},
    "livecoinwatch": {Capability.GET_QUOTE, Capability.GET_SNAPSHOT},
    "nownodes": {
        Capability.GET_BLOCK,
        Capability.GET_TRANSACTION,
        Capability.GET_LOGS,
        Capability.ETH_CALL,
    },
    "alchemy": {
        Capability.TRACE_CALL,
        Capability.GET_BLOCK,
        Capability.GET_TRANSACTION,
        Capability.GET_LOGS,
        Capability.TRACE_FILTER,
        Capability.ETH_CALL,
    },
    "etherscan": {Capability.GET_ABI, Capability.GET_BLOCK, Capability.GET_TRANSACTION},
    "sonic": {Capability.GET_BLOCK, Capability.GET_TRANSACTION, Capability.GET_LOGS},
}
