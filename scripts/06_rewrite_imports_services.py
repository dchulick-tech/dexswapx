#!/usr/bin/env python3
import re
from pathlib import Path

ROOT = Path("/home/acryptoguy/Wing/Sonic/DexSwaps")
PATTERNS = [(re.compile(r"\bdexswapx\.core\.services\b"), "dexswapx.services")]


def rewrite(p: Path):
    t = p.read_text()
    o = t
    for rx, repl in PATTERNS:
        t = rx.sub(repl, t)
    if t != o:
        p.write_text(t)
        print("rewrote", p.relative_to(ROOT))


def main():
    for base in ("src", "tests"):
        for p in (ROOT / base).rglob("*.py"):
            rewrite(p)
    print("✅ Imports rewritten where needed.")


if __name__ == "__main__":
    main()
