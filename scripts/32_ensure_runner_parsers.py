#!/usr/bin/env python3
import pathlib
import re
import sys


def patch_runner(path: pathlib.Path, default_desc: str):
    if not path.exists():
        print(f"⚠️  {path} not found; skipping")
        return
    s = path.read_text()

    # Add build_parser() if missing
    if "def build_parser(" not in s and "def build_arg_parser(" not in s:
        s += f"""

def build_parser():
    import argparse
    p = argparse.ArgumentParser(prog="{path.stem.replace('_', '-')}", description="{default_desc}")
    p.add_argument("--once", action="store_true", help="Run a single iteration and exit")
    p.add_argument("--provider", default="NN", help="Provider key, e.g. NN or AY")
    p.add_argument("--session-id", default="test", help="Session identifier")
    return p

# Back-compat alias some tests use
build_arg_parser = build_parser
parse_args = lambda argv=None: build_parser().parse_args(argv)
"""
    # Wrap main to accept argv if needed
    if re.search(r"def\s+main\s*\(\s*\)\s*:", s) and "argv:" not in s:
        s = re.sub(
            r"def\s+main\s*\(\s*\)\s*:",
            "def main(argv: list[str] | None = None):\n    argv = argv or []",
            s,
            count=1,
        )
        # If parse_args exists, call with argv; otherwise leave as-is
        if "parse_args(" in s or "build_parser(" in s or "build_arg_parser(" in s:
            s = s.replace("build_arg_parser().parse_args()", "build_parser().parse_args(argv)")
            s = s.replace("build_parser().parse_args()", "build_parser().parse_args(argv)")

    path.write_text(s)
    print(f"✅ ensured parser & argv-friendly main in {path}")


for pth, desc in [
    (pathlib.Path("src/runners/getlog_abi_runner.py"), "Get logs + ABI runner"),
    (pathlib.Path("src/runners/pool_runner.py"), "Pool runner"),
    (pathlib.Path("src/dexswapx/runners/getlog_abi_runner.py"), "Get logs + ABI runner (shim)"),
    (pathlib.Path("src/dexswapx/runners/pool_runner.py"), "Pool runner (shim)"),
]:
    patch_runner(pth, desc)
