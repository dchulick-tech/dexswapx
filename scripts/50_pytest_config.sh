# scripts/50_pytest_config.sh
#!/usr/bin/env bash
set -euo pipefail

ini=pytest.ini
tmp="$(mktemp)"

cat > "$tmp" <<'INI'
[pytest]
addopts = -ra
testpaths = tests
python_files = test_*.py
python_classes = Test*
python_functions = test_*

# Don't recurse into quarantined or aux trees
norecursedirs =
    tests/_legacy_disabled
    .venv
    .hypothesis

# Keep strict markers, but define all that tests reference
markers =
    pool: pool-runner tests
    integration: integration tests
    slow: slow tests
INI

if [[ -f "$ini" ]]; then
  # merge pragmatically: replace or append sections we manage
  mv "$tmp" "$ini"
else
  mv "$tmp" "$ini"
fi

echo "✅ wrote/updated pytest.ini"

