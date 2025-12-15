# scripts/60_patch_pytest_imports.sh
set -euo pipefail
echo "🔧 Adding 'import pytest' to tests that use pytestmark without importing pytest..."
PY='
from pathlib import Path
patched=0
for p in Path("tests").rglob("test_*.py"):
    s=p.read_text(encoding="utf-8")
    if "pytestmark = pytest.mark" in s and "import pytest" not in s:
        p.write_text("import pytest\n"+s, encoding="utf-8")
        print("patched", p)
        patched+=1
print(f"done, patched: {patched}")
'
python3 - <<PY
$PY
PY
echo "✅ pytest imports patched"

