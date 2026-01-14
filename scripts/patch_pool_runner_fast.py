#!/usr/bin/env python3
import re
from pathlib import Path

FILE = Path("src/dexswapx/runners/pool_runner.py")

BOOT_IMPORT = (
    "from dexswapx.runners.runner_bootstrap import "
    "runner_instrumentation, get_pr, get_gc, pr_v2_enabled"
)

SINGLETONS = [
    "PR = get_pr()",
    'GC = get_gc("pool_runner")',
]

ENTRY_CANDIDATES = ["run", "start", "execute", "main_loop", "process", "sync", "crawl"]


def ensure_imports_and_singletons(src: str) -> str:
    lines = src.splitlines()
    # Insert bootstrap import at the very top if missing
    if BOOT_IMPORT not in src:
        lines.insert(0, BOOT_IMPORT)
    # After imports, add PR/GC singletons if missing
    already = any("PR = get_pr()" in l for l in lines) and any(
        'GC = get_gc("pool_runner")' in l for l in lines
    )
    if not already:
        # find last import line
        last_imp = 0
        for i, ln in enumerate(lines[:50]):  # only scan top part
            if ln.startswith("import ") or ln.startswith("from "):
                last_imp = i
        insert_at = last_imp + 1
        lines[insert_at:insert_at] = SINGLETONS + [""]
    return "\n".join(lines)


def find_entry_function(src: str) -> str | None:
    # Look for def <name>(
    for name in ENTRY_CANDIDATES:
        pat = rf"^\s*def\s+{name}\s*\("
        if re.search(pat, src, flags=re.M):
            return name
    return None


def ensure_main_guard(src: str, entry: str | None) -> str:
    # If already has __main__ guard, leave it
    if re.search(r'if\s+__name__\s*==\s*["\']__main__["\']\s*:', src):
        return src
    block = []
    block.append("")
    block.append('if __name__ == "__main__":')
    block.append('    with runner_instrumentation("pool_runner"):')
    if entry:
        block.append(f"        {entry}()")
    else:
        block.append("        # TODO: call your entry function here, e.g.: run()")
        block.append("        pass")
    return src + "\n" + "\n".join(block) + "\n"


def main():
    if not FILE.exists():
        print(f"ERROR: {FILE} not found")
        return
    src = FILE.read_text()
    orig = src

    src = ensure_imports_and_singletons(src)
    entry = find_entry_function(src)
    src = ensure_main_guard(src, entry)

    if src != orig:
        FILE.write_text(src)
        print("✅ Patched pool_runner.py")
        if entry:
            print(f"   • Wrapped entry function: {entry}() inside instrumentation")
        else:
            print("   • No obvious entry function found; added __main__ + TODO")
        print("   • Added bootstrap import and PR/GC singletons if missing")
    else:
        print("ℹ️ No changes needed (already wired)")


if __name__ == "__main__":
    main()
