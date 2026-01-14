#!/usr/bin/env python3
import pathlib
import re
import textwrap

ROOT = pathlib.Path(__file__).resolve().parents[1]
candidates = [
    ROOT / "src" / "runners" / "getlog_abi_runner.py",
    ROOT / "src" / "runners" / "pool_runner.py",
    ROOT / "src" / "dexswapx" / "runners" / "getlog_abi_runner.py",
    ROOT / "src" / "dexswapx" / "runners" / "pool_runner.py",
]


def ensure_parser(p: pathlib.Path):
    if not p.exists():
        return False
    t = p.read_text(encoding="utf-8")
    changed = False
    if "def build_parser(" not in t:
        parser_stub = (
            textwrap.dedent(
                """
        import argparse as _argparse
        def build_parser() -> "_argparse.ArgumentParser":
            p = _argparse.ArgumentParser(prog=%r)
            p.add_argument("--dry-run", action="store_true", help="do not hit network/DB")
            return p
        """
            )
            % (p.stem.replace("_", "-"),)
        )
        t = parser_stub + "\n" + t
        changed = True
    # make main(argv) friendly
    if re.search(r"def main\s*\(\)\s*->", t):
        t = re.sub(r"def main\s*\(\)\s*->\s*None:", "def main(argv=None) -> int:", t)
        t = t.replace(
            'if __name__ == "__main__":\n    main()',
            'if __name__ == "__main__":\n    import sys; raise SystemExit(main())',
        )
        changed = True
    elif re.search(r"def main\s*\(argv:?.*?\)\s*->\s*int:", t) and "build_parser()" in t:
        pass
    else:
        # ensure __main__ exits with status
        if 'if __name__ == "__main__"' in t and "SystemExit" not in t:
            t = t.replace(
                'if __name__ == "__main__":\n    ',
                'if __name__ == "__main__":\n    import sys; raise SystemExit(',
            ).replace("main()", "main())")
            changed = True
    if changed:
        p.write_text(t, encoding="utf-8")
    return changed


count = sum(ensure_parser(p) for p in candidates)
print(f"✅ ensured build_parser()/argv-main in {count} runner files")
