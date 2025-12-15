#!/usr/bin/env bash
set -euo pipefail
cd /home/acryptoguy/Wing/Sonic/DexSwaps

# If pytest.ini exists, merge markers into pyproject.toml once, then remove file
if [[ -f pytest.ini ]]; then
  # Ensure markers exist in pyproject (idempotent append)
  if ! grep -q '\[tool.pytest.ini_options\]' pyproject.toml; then
    echo -e '\n[tool.pytest.ini_options]\nmarkers = []' >> pyproject.toml
  fi
  if ! grep -q 'markers = \[' pyproject.toml; then
    sed -i '/\[tool.pytest.ini_options\]/a markers = []' pyproject.toml
  fi

  # Add standard markers
  awk '
    BEGIN{print ""}
    /markers[[:space:]]*=/,/\]/{if($0 ~ /integration/) seen_integration=1; if($0 ~ /performance/) seen_performance=1; if($0 ~ /slow/) seen_slow=1}
    END{
      if (!seen_integration) print "markers = [\"integration: Integration tests requiring real API configuration\"]"
      if (!seen_performance) print "markers = [\"performance: Performance tests\"]"
      if (!seen_slow) print "markers = [\"slow: Slow running tests\"]"
    }' /dev/null >> pyproject.toml

  git rm -f pytest.ini
  echo "✅ Consolidated pytest configuration into pyproject.toml and removed pytest.ini."
else
  echo "ℹ️ No pytest.ini found, nothing to consolidate."
fi

