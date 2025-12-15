# scripts/55_database_conftest.py
#!/usr/bin/env bash
set -euo pipefail
mkdir -p tests/database
cat > tests/database/conftest.py <<'PY'
# Legacy shim so tests using `pytest.config.getoption` still work
import pytest

def pytest_configure(config):
    # Expose modern Config instance under legacy attribute
    pytest.config = config  # type: ignore[attr-defined]
PY
echo "✅ tests/database/conftest.py shim written"

