# -*- coding: utf-8 -*-
from __future__ import annotations

import hashlib
import json
import logging  # ← add this
import time
from dataclasses import dataclass
from typing import Any, Dict, Iterable, List, Optional, Tuple

from dexswapx.core.integration import get_config_manager
from dexswapx.database.mysql.runners.find_wallet_runner_crud import FindWalletRunnerCrud
from dexswapx.utils.formatters import _to_addr20

WALLETY_EVENTS = {"Transfer", "Swap", "Mint", "Burn"}


def _utc_ts() -> int:
    return int(time.time())


logger = logging.getLogger(__name__)


# ---------- tiny util for counting results from various executors ----------
def _to_int_rows(res: Any) -> int:
    if isinstance(res, int):
        return res
    for k in ("successful_rows", "rowcount", "rows_affected"):
        try:
            v = getattr(res, k)
            if isinstance(v, int):
                return v
        except Exception:
            pass
        try:
            v = res.get(k)  # dict-like
            if isinstance(v, int):
                return v
        except Exception:
            pass
    return 0


def _normalize_abi_items(abi: Any) -> List[Dict[str, Any]]:
    """
    Accepts either: a bare ABI list or an object with 'abi' (or 'result') field.
    Returns the items list (possibly empty).
    """
    if isinstance(abi, dict):
        abi = abi.get("abi") or abi.get("result") or []
    return abi if isinstance(abi, list) else []


def _keccak_selector_4(func_signature: str) -> bytes:
    # keccak256(name(types))[:4]  (Ethereum Keccak, not SHA3-256)
    try:
        from eth_utils import keccak

        return keccak(text=func_signature)[:4]
    except Exception:
        # Fallback to pysha3 or Crypto Keccak if eth_utils is missing
        try:
            from sha3 import keccak_256  # pip install pysha3

            return keccak_256(func_signature.encode("utf-8")).digest()[:4]
        except Exception:
            from Crypto.Hash import keccak  # pip install pycryptodome

            k = keccak.new(digest_bits=256)
            k.update(func_signature.encode("utf-8"))
            return k.digest()[:4]


def _keccak_topic0(name: str, input_types: List[str]) -> bytes:
    # Ethereum Keccak-256 of the canonical signature: "Name(type1,type2,...)"
    sig = f"{name}({','.join(input_types)})"
    try:
        from eth_utils import keccak

        return keccak(text=sig)
    except Exception:
        # Fallbacks that still compute *Keccak*, not SHA3-256
        try:
            from sha3 import keccak_256  # pysha3

            return keccak_256(sig.encode("utf-8")).digest()
        except Exception:
            from Crypto.Hash import keccak  # pycryptodome

            k = keccak.new(digest_bits=256)
            k.update(sig.encode("utf-8"))
            return k.digest()


@dataclass
class EventFact:
    EsfTopic0: bytes
    EsfEventName: str
    EsfParamCount: int
    EsfIndexedCount: int
    EsfHasAddr: int
    EsfLikelyWallet: int
    EsfAddrParamPosJson: Optional[str]
    EsfQueue: int  # 10 FAST, 20 NORMAL, 30 DEEP, 90 SKIP


class FindWalletEventIndexer:
    """
    Runner-owned component. No SQL here.
    Expects a CRUD object that implements the methods declared below.
    """

    def __init__(self, crud, logger, get_config):
        self.crud = crud  # find_wallet_runner_crud.py
        self.logger = logger
        self.get_config = get_config

        self.cfg_version_key = "event_indexer_version"
        self.cfg_last_run_key = "event_indexer_last_run_ts"

        self.version = int(self.get_config(self.cfg_version_key, 1))
        self.abi_fetch_limit = int(self.get_config("fw_event_indexer_abi_fetch_limit", 500))
        self.update_chunk = int(self.get_config("fw_event_indexer_update_chunk", 100_000))
        self.sync_heuristics = bool(self.get_config("fw_event_indexer_sync_heuristics", 1))
        # Aliases / additional flags used later in run_once()
        # 1) Keep backward-compat: run_once() checks this name
        self.sync_event_heuristics = self.sync_heuristics

        # 3) Optional mirror FSF → FunctionHeuristics (defaults on)
        self.sync_fsf_to_fh = bool(self.get_config("fw_event_indexer_sync_fsf_to_fh", 1))

    # ---- Public API ----
    # module: dexswapx/processors/find_wallet_event_indexer.py
    # class: FindWalletEventIndexer

    def run_once(self) -> Dict[str, int]:
        """
        Event pass only (ABIs → ESF) plus sidecar marking/backfill.
        Function signatures are handled by FunctionIndexer separately.
        Note: full-block prefetch (includeTxs=true) is started by the runner and runs in parallel.
        """
        counters = {
            "abi_rows_scanned": 0,
            "esf_upserts": 0,
            "eh_upserts": 0,
            "scp_marked_by_abi": 0,
            "scp_marked_by_heuristics": 0,
            "sp_heuristics_backfill_runs": 0,
            "scp_needstx_flagged": 0,
        }

        self.logger.info("event_indexer: start (version=%s)", self.version)

        # 1) Load ABIs
        abi_rows = self._select_contract_abis_since(self.abi_fetch_limit) or []
        self.logger.info("event_indexer: abi_rows (abi_rows=%d)", len(abi_rows))
        counters["abi_rows_scanned"] = len(abi_rows)

        # 2) Upsert ESF from events
        if abi_rows:
            try:
                event_facts = self._extract_event_facts(abi_rows) or []
                self.logger.info(
                    "event_indexer: _extract_event_facts (event_facts=%d)", len(event_facts)
                )

                esf_aff = 0
                if event_facts:
                    esf_aff = int(self.crud.upsert_event_signature_facts(event_facts) or 0)
                    self.logger.info(
                        "event_indexer: upsert_event_signature_facts (esf_aff=%d)", esf_aff
                    )

                counters["esf_upserts"] = esf_aff
            except Exception as ex:
                self.logger.info("event_indexer: ESF upsert failed: %s", ex)

        # 3) Mark from ESF (ABI-based signals) in chunks
        total = 0
        while True:
            try:
                self.logger.debug("event_indexer: Before(chunk=%s)", self.update_chunk)
                affected = self.crud.mark_sidecar_from_esf(limit=self.update_chunk)
                self.logger.debug(
                    "event_indexer: ESF batch affected=%s (chunk=%s)", affected, self.update_chunk
                )
            except Exception as ex:
                self.logger.debug("event_indexer: mark_sidecar_from_esf error: %s", ex)
                break
            if not affected:
                break
            total += int(affected)
        counters["scp_marked_by_abi"] = total

        # 4) Heuristics backfill via stored proc (must honor ScpHeuristics=0
        # internally)
        try:
            self.crud.backfill_sidecar_from_heuristics_sp(
                chunk_size=self.update_chunk,
                fill_step=1,
                min_key=None,
                max_key=None,
                rebuild_ktu=1,
            )
            counters["sp_heuristics_backfill_runs"] += 1
        except Exception as ex:
            self.logger.debug("event_indexer: SP heuristics backfill skipped: %s", ex)

        # 5) Heuristics CRUD pass (WHERE ScpHeuristics=0) in chunks —
        # idempotent
        total = 0
        while True:
            try:
                self.logger.debug("event_indexer: Before (chunk=%s)", self.update_chunk)
                affected = self.crud.mark_sidecar_from_heuristics(limit=self.update_chunk)
                self.logger.debug(
                    "event_indexer: EH batch affected=%s (chunk=%s)", affected, self.update_chunk
                )
            except Exception as ex:
                self.logger.debug("event_indexer: mark_sidecar_from_heuristics error: %s", ex)
                break
            if not affected:
                break
            total += int(affected)
        counters["scp_marked_by_heuristics"] = total

        # 6) Flag rows that still need full tx
        try:
            counters["scp_needstx_flagged"] = int(
                self.crud.flag_needstx_for_unmatched_events() or 0
            )
        except Exception as ex:
            self.logger.debug("event_indexer: needstx flagging skipped: %s", ex)

        self.logger.info(
            "event_indexer: done abi=%d esf=%d eh=%d scp_abi=%d scp_eh=%d sp_backfill=%d scp_needstx=%d",
            counters["abi_rows_scanned"],
            counters["esf_upserts"],
            counters["eh_upserts"],
            counters["scp_marked_by_abi"],
            counters["scp_marked_by_heuristics"],
            counters["sp_heuristics_backfill_runs"],
            counters["scp_needstx_flagged"],
        )
        return counters

    # ---------- internals ----------
    def _select_contract_abis_since(
        self,
        limit: int,
        last_updated_unix: int | None = None,
    ) -> List[Dict[str, Any]]:
        """
        Pull ABI rows via CRUD; normalize into [{...,'CaAbiJson': str,...}, ...]
        Uses CaUpdatedAt > FROM_UNIXTIME(last_updated_unix) when provided.
        """
        limit = int(limit or 500)
        if limit <= 0:
            limit = 500

        self.logger.info(
            "event_indexer: _select_contract_abis_since limit=%d since=%s",
            limit,
            last_updated_unix,
        )

        rows: list | None = None
        try:
            # Prefer the CRUD method that takes (limit, last_updated_unix)
            try:
                rows = self.crud.select_contract_abis_since(limit)
            except TypeError:
                rows = self.crud.select_contract_abis_since(limit)
        except Exception as ex:
            self.logger.debug("event_indexer: select_contract_abis_since failed: %s", ex)
            rows = []

        # Normalize result to a list[dict]
        rows = getattr(rows, "rows", rows) or []
        if not isinstance(rows, list):
            rows = list(rows) if hasattr(rows, "__iter__") else []

        out: List[Dict[str, Any]] = []
        for r in rows:
            if isinstance(r, dict):
                if r.get("CaAbiJson") is not None:
                    out.append(r)
            else:
                # tuple fallback: (CaKey, CaAddress, CaAbiJson, CaUpdatedAt,
                # ...)
                try:
                    out.append({"CaAbiJson": r[2]})
                except Exception:
                    continue

        self.logger.info("event_indexer: fetched %d ABI rows", len(out))
        return out

    def _canon_type(self, t: str, input_item: dict | None = None) -> str:
        """
        Canonicalize solidity types for event signatures:
        - Use ABI 'type' only (ignore names/internalType)
        - Expand 'uint' -> 'uint256', 'int' -> 'int256'
        - Handle tuples (tuple → (comp1,comp2,...)), preserving array suffixes
        """
        if not t:
            return ""

        # Split off array suffix(es): e.g., "tuple[][2]" -> base="tuple",
        # suffix="[][2]"
        base, suffix = t, ""
        while base.endswith("]"):
            i = base.rfind("[")
            suffix = base[i:] + suffix
            base = base[:i]

        if base == "uint":
            base = "uint256"
        elif base == "int":
            base = "int256"

        if base == "tuple":
            comps = (input_item or {}).get("components") or []
            comp_types = [self._canon_type(c.get("type", ""), c) for c in comps]
            base = f"({','.join(comp_types)})"

        return base + suffix

    def _extract_event_facts(self, abi_rows: Iterable[Dict[str, Any]]) -> List[EventFact]:
        out: List[EventFact] = []
        for row in abi_rows:
            abi_json = row.get("CaAbiJson") or row.get("AbiJson") or row.get("abi") or ""
            if not abi_json:
                continue
            try:
                abi = json.loads(abi_json) if isinstance(abi_json, str) else abi_json
            except Exception as ex:
                self.logger.debug("event_indexer: bad ABI JSON skipped err=%s", ex)
                continue

            items = _normalize_abi_items(abi)
            for item in items:
                if (item or {}).get("type") != "event":
                    continue
                name = item.get("name", "")
                inputs = item.get("inputs", []) or []

                # Canonicalize types for tuples/arrays and uint/int
                types = [self._canon_type(i.get("type", ""), i) for i in inputs]

                indexed = sum(1 for i in inputs if i.get("indexed") is True)

                # Detect any address anywhere (top-level or nested
                # tuple/arrays)
                def _has_addr(x: dict) -> bool:
                    t = x.get("type", "") or ""
                    # Handle arrays: peel [] suffixes
                    base = t
                    while base.endswith("]"):
                        base = base[: base.rfind("[")]
                    if base == "tuple":
                        for c in x.get("components") or []:
                            if _has_addr(c):
                                return True
                        return False
                    return base.startswith("address")

                has_addr_any = any(_has_addr(i) for i in inputs)

                # Top-level positions that are exactly address or address[]
                addr_pos = []
                for idx, i in enumerate(inputs):
                    t = i.get("type") or ""
                    base = t
                    while base.endswith("]"):
                        base = base[: base.rfind("[")]
                    if base == "address":
                        addr_pos.append(idx)

                has_addr = 1 if has_addr_any else 0
                likely = 1 if name in WALLETY_EVENTS else 0
                queue = 10 if likely else (20 if has_addr else 90)

                # Canonical signature: Name(type1,type2,...) with no spaces
                topic0 = _keccak_topic0(name, types)

                out.append(
                    EventFact(
                        EsfTopic0=topic0,
                        EsfEventName=name[:96],
                        EsfParamCount=len(inputs),
                        EsfIndexedCount=indexed,
                        EsfHasAddr=has_addr,
                        EsfLikelyWallet=likely,
                        EsfAddrParamPosJson=(json.dumps(addr_pos) if addr_pos else None),
                        EsfQueue=queue,
                    )
                )
        self.logger.info("event_indexer: _extract_event_facts %d", len(out))
        return out


class FunctionFact(dict):
    """
    Minimal DTO for function heuristics upsert.
    Required keys:
      - selector_b4 (bytes, len==4)
      - name (str, e.g. 'transfer(address,uint256)')
      - recipient_pos (list[int]) or []
      - has_recipient (int 0/1)
      - is_router_like (int 0/1)
      - likely_wallet (int 0/1)
    """

    __slots__ = ()


_RECIPIENT_NAMES = {"to", "recipient", "owner", "spender"}
_ROUTER_HINTS = {
    "swap",
    "addliquidity",
    "removeliquidity",
    "exactinput",
    "exactoutput",
    "mint",
    "collect",
    "multicall",
}


class FunctionIndexer:
    """
    Pull ABIs, extract function facts (selector, recipient positions, router likeness),
    upsert into FunctionHeuristics, and optionally mark sidecar rows that need tx.input.
    """

    def __init__(self, crud: FindWalletRunnerCrud, config=None, logger_=None):
        self.crud = crud
        self.cfg = config or get_config_manager()
        self.logger = logger_ or logging.getLogger(__name__).getChild(self.__class__.__name__)

        # Match the attribute name used later in run_once()
        self.abi_fetch_limit = int(self.cfg.get("fw_func_idx_abi_fetch_limit", 500))
        self.update_chunk = int(self.cfg.get("fw_func_idx_update_chunk", 100000))
        self.sync_enabled = str(self.cfg.get("fw_func_idx_sync_heuristics", "1")) in (
            "1",
            "true",
            "yes",
            "on",
        )

    # ---- ABI pull (reuse whatever you have to page) -----------------
    def _pull_abis(self, limit: int) -> List[Dict]:
        """
        Return list rows each having {'CaAbiJson': str}. Uses the CRUD helper.
        """
        try:
            res = self.crud.select_contract_abis_since(limit)
            self.logger.info("_pull_abis: res %d", len(res))

            rows = getattr(res, "rows", res) or []
            # Normalize to a list[dict] with CaAbiJson
            out = []
            for r in rows:
                if isinstance(r, dict):
                    out.append(r)
                else:
                    # if some executors return tuples, map minimally
                    d = {}
                    try:
                        # may raise if not mapping
                        d["CaAbiJson"] = r["CaAbiJson"]
                    except Exception:
                        # best effort: assume order (CaKey, CaAddress,
                        # CaAbiJson, CaUpdatedAt)
                        try:
                            d["CaAbiJson"] = r[2]
                        except Exception:
                            continue
                    out.append(d)
            return out
        except Exception:
            # conservative fallback using the real attribute name: executor
            # (not exec)
            sql = """
                SELECT CaAbiJson
                FROM ContractABIs
                WHERE CaAbiJson IS NOT NULL AND JSON_VALID(CaAbiJson)
                ORDER BY CaUpdatedAt DESC
                LIMIT %s
            """
            try:
                res = self.crud.executor.execute_query(sql, (limit,))
                return getattr(res, "rows", []) or []
            except Exception:
                return []

    @staticmethod
    def _iter_abi_functions(abi) -> list[dict]:
        if isinstance(abi, dict):
            # some explorers wrap ABI in {"abi": [...]}
            abi = abi.get("abi") or abi.get("result") or []
        if not isinstance(abi, list):
            return []
        return [item for item in abi if (item or {}).get("type") == "function"]

    def derive_initial_state(self, log: dict) -> str:
        if self._is_decodable(log):
            return PS.NEED_DECODE.value
        return PS.PENDING.value

    def state_for_decode_start(self) -> str:
        return PS.WORK_DECODE.value

    def next_state_after_decode(self, decoded_ok: bool, needs_trace: bool, needs_tx: bool) -> str:
        if not decoded_ok:
            return PS.FAILED.value
        if needs_tx:
            return PS.NEED_FETCH_TX.value
        if needs_trace:
            return PS.NEED_FETCH_TRACE.value
        return PS.COMPLETED.value

    def next_state_after_tx_proc(self, needs_trace: bool, confident: bool) -> str:
        if needs_trace:
            return PS.NEED_FETCH_TRACE.value
        return PS.COMPLETED.value

    def state_for_trace_start(self) -> str:
        return PS.WORK_FETCH_TRACE.value

    def next_state_after_trace(self, ok: bool) -> str:
        return PS.COMPLETED.value if ok else PS.FAILED.value

    # module: dexswapx/processors/find_wallet_event_indexer.py
    # class: FunctionIndexer

    def run_once(self) -> Dict[str, int]:
        """
        Function pass (ABIs → FSF, optional FSF→FH).
        Uses CaUpdatedAt (UNIX seconds) as a simple watermark to avoid re-processing.
        """
        counters = {
            "abi_rows_scanned": 0,
            "fsf_upserts": 0,
            "fh_upserts": 0,
        }

        # 0) Start + config
        try:
            fetch_limit = int(self.abi_fetch_limit or 500)
        except Exception:
            fetch_limit = 500
        if fetch_limit <= 0:
            fetch_limit = 500

        self.logger.info("function_indexer: start (limit=%d)", fetch_limit)

        # Watermark (persisted via config manager) — UNIX seconds
        try:
            last_updated_unix = int(self.cfg.get("fw.func_idx.last_abi_updated_at", 0) or 0)
        except Exception:
            last_updated_unix = 0

        # 1) Pull ABIs updated since watermark (normalize to list[dict])
        try:
            if hasattr(self.crud, "select_contract_abis_since"):
                try:
                    abi_rows = self.crud.select_contract_abis_since(fetch_limit)
                except TypeError:
                    # Older signature (limit only)
                    abi_rows = self.crud.select_contract_abis_since(fetch_limit)
            else:
                abi_rows = []
        except Exception as ex:
            self.logger.debug("function_indexer: ABI select failed: %s", ex)
            abi_rows = []

        counters["abi_rows_scanned"] = len(abi_rows)

        if not isinstance(abi_rows, list):
            abi_rows = getattr(abi_rows, "rows", abi_rows)
            if not isinstance(abi_rows, list):
                abi_rows = list(abi_rows) if hasattr(abi_rows, "__iter__") else []

        self.logger.info("function_indexer: ABI abi_rows: %d", len(abi_rows))

        # 2) Extract function facts from ABIs
        try:
            facts: List[Dict[str, Any]] = self._extract_function_facts(abi_rows) or []
            self.logger.info("function_indexer: extracted=%d", len(facts))
        except Exception as fx:
            self.logger.info("function_indexer: _extract_function_facts failed: %s", fx)
            facts = []

        # 3) Dedupe by (selector4, name)
        if facts:
            seen = set()
            deduped: List[Dict[str, Any]] = []
            for f in facts:
                key = (f.get("FsfSelector4"), f.get("FsfFuncName"))
                if key not in seen:
                    seen.add(key)
                    deduped.append(f)
            if len(deduped) != len(facts):
                self.logger.info(
                    "function_indexer: before dedup=%d after=%d", len(facts), len(deduped)
                )
            facts = deduped

        # 4) Upsert into FunctionSignatureFacts
        if facts:
            try:
                res = self.crud.upsert_function_signature_facts(facts)
                # compat: accept either an object with .successful_rows or a
                # plain int rowcount
                affected = getattr(res, "successful_rows", res if isinstance(res, int) else 0)
                counters["fsf_upserts"] = int(affected)
                self.logger.info("function_indexer: upserted FSF=%d", counters["fsf_upserts"])
            except Exception as ux:
                self.logger.info("function_indexer: upsert_function_signature_facts failed: %s", ux)

        # 5) Optional FSF → FunctionHeuristics mirror
        try:
            fh = self.crud.sync_fsf_to_function_heuristics()
            counters["fh_upserts"] = int(fh or 0)
            self.logger.info("function_indexer: synced FSF→FH=%d", counters["fh_upserts"])
        except Exception as hx:
            self.logger.info("function_indexer: sync_fsf_to_function_heuristics failed: %s", hx)

        return counters

    def _extract_function_facts(self, abi_rows: Iterable[Dict[str, Any]]) -> List[FunctionFact]:
        out: List[FunctionFact] = []
        for row in abi_rows:
            abi_json = row.get("CaAbiJson") or row.get("AbiJson") or row.get("abi") or ""
            if not abi_json:
                continue
            try:
                abi = json.loads(abi_json) if isinstance(abi_json, str) else abi_json
            except Exception:
                continue

            items = _normalize_abi_items(abi)
            for fn in items:
                if (fn or {}).get("type") != "function":
                    continue
                name = fn.get("name") or ""
                inputs = fn.get("inputs") or []
                types = [i.get("type") or "" for i in inputs]
                if not name or any(t is None for t in types):
                    continue

                # canonical signature: name(type1,type2,...)
                signature = f"{name}({','.join(types)})"
                selector4 = _keccak_selector_4(signature)

                # heuristics:
                addr_pos = [idx for idx, t in enumerate(types) if (t or "") == "address"]
                has_addr = 1 if addr_pos else 0
                likely_user = 1 if (has_addr and len(types) <= 5) else 0
                queue = 10 if (likely_user and len(types) <= 2) else 20

                out.append(
                    FunctionFact(
                        FsfSelector4=selector4,
                        FsfFuncName=name,
                        FsfParamCount=len(types),
                        FsfHasAddr=has_addr,
                        FsfAddrParamPosJson=json.dumps(addr_pos) if addr_pos else None,
                        FsfLikelyWallet=likely_user,
                        FsfQueue=queue,
                    )
                )
        return out
