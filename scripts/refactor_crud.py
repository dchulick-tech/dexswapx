#!/usr/bin/env python3
"""
Refactor CRUD functions into runner-scoped and global modules.

- pr_* → pool_runner_crud.py
- ga_* → getlog_abi_runner_crud.py
- gb_* and all other SQL-containing functions → global_crud.py

Leaves import shims in old files for backwards compatibility.
"""

import os
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1] / "src" / "dexswapx"
TARGET_POOL = ROOT / "database" / "mysql" / "runners" / "pool_runner_crud.py"
TARGET_GA = ROOT / "database" / "mysql" / "runners" / "getlog_abi_runner_crud.py"
TARGET_GB = ROOT / "database" / "mysql" / "runners" / "global_crud.py"

FUNC_RE = re.compile(r"^def\s+([a-zA-Z0-9_]+)\s*\(", re.M)


def extract_functions(text):
    """Return dict of {name:source} for each top-level def."""
    out = {}
    lines = text.splitlines()
    i = 0
    while i < len(lines):
        if lines[i].startswith("def "):
            start = i
            name = lines[i].split("(")[0].split()[1]
            # find end (next def/class or EOF)
            j = i + 1
            while j < len(lines) and not lines[j].startswith(("def ", "class ")):
                j += 1
            block = "\n".join(lines[start:j])
            out[name] = block
            i = j
        else:
            i += 1
    return out


def classify(name):
    if name.startswith("pr_"):
        return TARGET_POOL
    elif name.startswith("ga_"):
        return TARGET_GA
    elif name.startswith("gb_"):
        return TARGET_GB
    else:
        return TARGET_GB


def ensure_file(path):
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("import logging\n\n")


def append_function(path, name, block):
    ensure_file(path)
    with open(path, "a") as f:
        f.write("\n\n" + block + "\n")


def add_import_shim(src_path, name, dest_path):
    lines = Path(src_path).read_text().splitlines()
    if any(f"def {name}" in ln for ln in lines):
        # remove original function definition
        lines = [ln for ln in lines if not ln.startswith(f"def {name}")]
    import_line = f"from {dest_path} import {name}"
    if import_line not in lines:
        lines.insert(0, import_line)
    Path(src_path).write_text("\n".join(lines))


def main():
    report = []
    for pyfile in ROOT.rglob("*.py"):
        if "runners" in pyfile.parts:  # skip runner CRUD targets themselves
            continue
        text = pyfile.read_text()
        funcs = extract_functions(text)
        for name, block in funcs.items():
            if "_" not in name:  # not a CRUD convention
                continue
            if (
                "execute" not in block
                and "INSERT" not in block
                and "SELECT" not in block
                and "UPDATE" not in block
            ):
                continue
            dest = classify(name)
            append_function(dest, name, block)
            rel_dest = str(dest.relative_to(ROOT)).replace("/", ".").removesuffix(".py")

            add_import_shim(pyfile, name, rel_dest)
            report.append(f"{name} → {dest}")
    print("\n".join(report))


if __name__ == "__main__":
    main()
