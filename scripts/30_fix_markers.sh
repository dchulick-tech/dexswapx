#!/usr/bin/env bash
set -euo pipefail

PYT=pyproject.toml
if ! grep -q '^\[tool.pytest.ini_options\]' "$PYT"; then
  cat >>"$PYT" <<'EOF'

[tool.pytest.ini_options]
addopts = "-q"
testpaths = ["tests"]
xfail_strict = true
markers = [
  "unit: fast, isolated tests",
  "integration: hits network or real DB",
  "slow: e2e or smoke scenarios",
  "pool: pool runner tests",
  "getlog: getlog_abi runner tests",
]
filterwarnings = [
  "ignore::DeprecationWarning",
]
EOF
else
  # ensure markers array exists and contains pool/getlog/integration/slow/unit
  python3 - <<'PY'
import io,sys,re,pathlib
p = pathlib.Path("pyproject.toml")
s = p.read_text()
if "markers" not in s:
    s = re.sub(r"(\[tool\.pytest\.ini_options\][^\[]*)",
               r"\1\nmarkers = [\n  \"unit: fast, isolated tests\",\n  \"integration: hits network or real DB\",\n  \"slow: e2e or smoke scenarios\",\n  \"pool: pool runner tests\",\n  \"getlog: getlog_abi runner tests\",\n]\n",
               s, count=1, flags=re.S)
else:
    def ensure(mark):
        nonlocal s
        if re.search(rf'^\s*"{re.escape(mark)}', s, flags=re.M): return
        s = re.sub(r"(markers\s*=\s*\[)([^]]*)\]",
                   rf"\1\2  \"{mark}\",\n]", s, count=1, flags=re.S)
    for m in [
        "unit: fast, isolated tests",
        "integration: hits network or real DB",
        "slow: e2e or smoke scenarios",
        "pool: pool runner tests",
        "getlog: getlog_abi runner tests",
    ]: ensure(m)
p.write_text(s)
PY
fi

# ignore the legacy folder that calls sys.exit(1)
if ! grep -q 'norecursedirs' "$PYT" 2>/dev/null; then
  python3 - <<'PY'
import pathlib,re
p = pathlib.Path("pyproject.toml"); s=p.read_text()
if "[tool.pytest.ini_options]" in s:
    if "norecursedirs" not in s:
        s = s.replace("[tool.pytest.ini_options]",
                      "[tool.pytest.ini_options]\n" +
                      "norecursedirs = [\"tests/old\"]")
p.write_text(s)
PY
fi

echo "✅ pytest markers configured (including 'pool') and tests/old ignored"

