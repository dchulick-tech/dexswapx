#!/usr/bin/env bash
set -euo pipefail

# Ensure 'pool' marker exists in pytest.ini (INI-style config)
if [[ -f pytest.ini ]]; then
  if ! grep -qE '^\s*markers\s*=' pytest.ini; then
    # Create a [pytest] section with markers if not present
    awk 'BEGIN{added=0}
      /^\[pytest\]/ && added==0 {print; print "markers ="; print "    integration: Integration tests requiring real API configuration"; print "    performance: Performance tests"; print "    slow: Slow running tests"; print "    pool: Pool runner tests"; added=1; next}
      {print}
      END{if(added==0){print "[pytest]"; print "markers ="; print "    integration: Integration tests requiring real API configuration"; print "    performance: Performance tests"; print "    slow: Slow running tests"; print "    pool: Pool runner tests"}}' \
    pytest.ini > pytest.ini.tmp && mv pytest.ini.tmp pytest.ini
  else
    # Append pool if missing
    awk 'BEGIN{inmarkers=0; hadpool=0}
      /^\[pytest\]/{inmarkers=0}
      /^\s*markers\s*=/ {inmarkers=1}
      { if (inmarkers && $0 ~ /pool:/) hadpool=1; print }
      END{
        if (!hadpool){
          print "    pool: Pool runner tests"
        }
      }' pytest.ini > pytest.ini.tmp && mv pytest.ini.tmp pytest.ini
  fi
fi

# Ensure 'pool' marker exists in pyproject.toml ([tool.pytest.ini_options])
if [[ -f pyproject.toml ]]; then
  # If a [tool.pytest.ini_options] section exists but no markers key, add it.
  if grep -q '^\[tool.pytest.ini_options\]' pyproject.toml; then
    if ! grep -A50 '^\[tool.pytest.ini_options\]' pyproject.toml | grep -q '^markers'; then
      awk 'BEGIN{s=0}
        /^\[tool\.pytest\.ini_options\]/{print; print "markers = [\"pool: Pool runner tests\"]"; s=1; next}
        {print}' pyproject.toml > pyproject.toml.tmp && mv pyproject.toml.tmp pyproject.toml
    else
      # Add pool if not already present
      python3 - "$PWD/pyproject.toml" <<'PY'
import sys, re, pathlib, json
p = pathlib.Path(sys.argv[1])
t = p.read_text()
m = re.search(r"(?ms)^\[tool\.pytest\.ini_options\].*?^markers\s*=\s*(\[.*?\])", t)
if m:
    arr_txt = m.group(1)
    try:
        # TOML-ish list: make it JSON-friendly first
        arr_json = arr_txt.replace("'", '"')
        markers = json.loads(arr_json)
    except Exception:
        markers = []
    if not any(s.strip().startswith("pool:") for s in markers):
        markers.append("pool: Pool runner tests")
        new_arr = "[" + ", ".join(f'"{s}"' for s in markers) + "]"
        t = t[:m.start(1)] + new_arr + t[m.end(1):]
        p.write_text(t)
PY
    fi
  fi
fi

git add -A
git commit -m "test(pytest): add missing 'pool' marker and keep strict markers" || true
echo "✅ Markers fixed (added 'pool')."

