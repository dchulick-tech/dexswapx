# Minimal shim for tests; real behavior monkeypatched by tests
from __future__ import annotations
from typing import Any, Tuple, Sequence
import argparse, logging, asyncio

def _setup_logging(level: int | str = "INFO") -> None:
    logging.basicConfig(level=getattr(logging, str(level).upper(), logging.INFO))

def get_db_and_cfg() -> Tuple[Any, Any]:
    class _Cfg:
        def get(self,k,d=None): return d
    class _DB:
        execs=[]
        def execute(self,*a,**k): self.execs.append(("execute",a,k))
        def execute_query(self,*a,**k): return []
    return _Cfg(), _DB()

def _build_cfg_db() -> Tuple[Any, Any]:
    return get_db_and_cfg()

def _preflight_common_or_raise(*args, **kwargs) -> None:
    return None

def _preflight_provider_or_raise(*args, **kwargs) -> None:
    return None

def build_arg_parser() -> argparse.ArgumentParser:
    ap = argparse.ArgumentParser(prog="getlog-abi-runner")
    ap.add_argument("--provider", default="NN")
    ap.add_argument("--session-id", default="S")
    ap.add_argument("--once", action="store_true")
    ap.add_argument("--log-level", default="INFO")
    return ap

def parse_args(argv: Sequence[str] | None = None):
    return build_arg_parser().parse_args(list(argv or []))

async def _run_loop(*args, **kwargs) -> int:
    return 0

def main(argv: Sequence[str] | None = None) -> int:
    args = parse_args(argv)
    _setup_logging(args.log_level)
    return 0
