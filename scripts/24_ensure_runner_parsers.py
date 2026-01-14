#!/usr/bin/env python3
import os
import re
from pathlib import Path

root = Path(os.popen("git rev-parse --show-toplevel").read().strip() or ".")
for fname in ("getlog_abi_runner.py", "pool_runner.py"):
    p = root / "src" / "runners" / fname
    if not p.exists():
        continue
    s = p.read_text()
    changed = False

    if "def build_arg_parser(" not in s and "def build_parser(" not in s:
        # naive CLI arg parser
        parser_block = """
import argparse
def build_parser():
    p = argparse.ArgumentParser(prog="{prog}")
    p.add_argument("--once", action="store_true", help="run a single pass then exit")
    p.add_argument("--provider", default="NN", help="provider id (e.g. NN/AY)")
    p.add_argument("--session-id", default="TEST", help="session id")
    return p

def build_arg_parser():
    return build_parser()
""".format(
            prog=fname.replace(".py", "")
        )
        s += "\n" + parser_block
        changed = True

    # make main(argv=None) signature
    if re.search(r"def\s+main\s*\(\)\s*:", s):
        s = re.sub(r"def\s+main\s*\(\)\s*:", "def main(argv: list[str] | None = None):", s)
        changed = True

    if changed:
        p.write_text(s)

os.system("git add -A")
os.system('git commit -m "test(runners): ensure build_parser() and argv-friendly main()" || true')
print("✅ Ensured runner parsers and argv-friendly main()")
