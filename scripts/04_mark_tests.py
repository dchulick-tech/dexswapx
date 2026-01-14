#!/usr/bin/env python3
from pathlib import Path


def add_marker(path: Path, marker_line: str):
    text = path.read_text()
    if "pytestmark" in text and marker_line in text:
        return
    if "import pytest" not in text:
        text = "import pytest\n" + text
    text = f"pytestmark = {marker_line}\n" + text
    path.write_text(text)


def main():
    repo = Path("/home/acryptoguy/Wing/Sonic/DexSwaps")
    for p in (repo / "tests" / "integration").rglob("test_*.py"):
        add_marker(p, "pytest.mark.integration")
    for p in (repo / "tests" / "e2e").rglob("test_*.py"):
        add_marker(p, "pytest.mark.slow")
    print("✅ Markers added to integration/e2e tests.")


if __name__ == "__main__":
    main()
