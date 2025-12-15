#!/usr/bin/env bash
set -euo pipefail
python3 scripts/04_mark_tests.py || true
git add -A
git commit -m "test: add markers (idempotent)" || true
git rm -r --cached --ignore-unmatch **/__pycache__ *.pyc || true
git add .gitignore || true
git commit -m "chore: purge __pycache__ and pyc" || true

