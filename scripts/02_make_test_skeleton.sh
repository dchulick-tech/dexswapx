#!/usr/bin/env bash
set -euo pipefail
cd /home/acryptoguy/Wing/Sonic/DexSwaps

mkdir -p tests/{unit,integration,e2e,fixtures/data}
mkdir -p tests/unit/dexswapx/{api,core,entities,monitoring,processors,utils}
mkdir -p tests/unit/dexswapx/api/adapters
mkdir -p tests/unit/runners
mkdir -p tests/integration/{runners,api}
mkdir -p tests/e2e

for d in tests tests/unit tests/integration tests/e2e tests/fixtures; do
  [[ -f "$d/__init__.py" ]] || echo '# package' > "$d/__init__.py"
done

# Minimal conftest stubs
cat > tests/conftest.py << 'PY'
import pytest, os

@pytest.fixture(autouse=True)
def _baseline_env(monkeypatch):
    monkeypatch.setenv("ENV", "test")
PY

mkdir -p tests/integration
cat > tests/integration/conftest.py << 'PY'
import pytest
pytestmark = pytest.mark.integration
PY

mkdir -p tests/e2e
cat > tests/e2e/conftest.py << 'PY'
import pytest
pytestmark = pytest.mark.slow
PY

echo "✅ Test skeleton created."

