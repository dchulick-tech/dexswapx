#!/usr/bin/env bash
set -euo pipefail

# --- helpers ---
safe_sed_replace() {
  # $1 = find regex, $2 = replace, $3 = root dir
  local find="$1" repl="$2" root="${3:-src}"
  # If nothing matches, do nothing (and don't fail)
  local files
  IFS=$'\n' read -r -d '' -a files < <(grep -RIl --exclude-dir=.venv --exclude-dir=.git "$find" "$root" 2>/dev/null || true; printf '\0')
  if ((${#files[@]})); then
    sed -i "s|$find|$repl|g" "${files[@]}"
    echo "Rewrote ${#files[@]} file(s) for pattern: $find"
  else
    echo "No matches for: $find (skipping)"
  fi
}

# --- 0) choose canonical interface path, copy if needed ---
CANON_PATH="src/dexswapx/database/interfaces/database_interface.py"
ALT_PATH="src/database/interfaces/database_interface.py"

mkdir -p "$(dirname "$CANON_PATH")"
if [[ -f "$ALT_PATH" ]]; then
  cp -f "$ALT_PATH" "$CANON_PATH"
fi

# --- 1) rewrite imports to canonical path (safe, optional) ---
safe_sed_replace 'from \.interfaces\.database_interface import' 'from dexswapx.database.interfaces.database_interface import' src
safe_sed_replace 'from database\.interfaces\.database_interface import' 'from dexswapx.database.interfaces.database_interface import' src

# Also fix “relative to here” style imports that might exist
safe_sed_replace 'from \.\.interfaces\.database_interface import' 'from dexswapx.database.interfaces.database_interface import' src
safe_sed_replace 'dexswapx\.database\.interfaces\.database_interface import' 'dexswapx.database.interfaces.database_interface import' src

# --- 2) ensure pool_runner CRUD exists (created earlier) ---
if [[ ! -f src/dexswapx/database/mysql/runners/pool_runner_crud.py ]]; then
  echo "ERROR: missing src/dexswapx/database/mysql/runners/pool_runner_crud.py"; exit 1;
fi

# --- 3) generate unit tests (idempotent) ---
mkdir -p tests/unit/dexswapx/database/{connection,mysql,runners}

cat > tests/unit/dexswapx/database/test_factory_per_runner.py <<'PY'
from dexswapx.database.factory import get_database_manager, reset_database_manager

def test_per_runner_singletons_are_distinct():
    reset_database_manager()
    a = get_database_manager(runner_name="pool_runner")
    b = get_database_manager(runner_name="wallet_finder")
    assert a is not b
    assert a.get_connection_info().get("runner_name") == "pool_runner"
    assert b.get_connection_info().get("runner_name") == "wallet_finder"
PY

cat > tests/unit/dexswapx/database/mysql/test_manager_and_crud.py <<'PY'
import pytest
from dexswapx.database.factory import get_database_manager, reset_database_manager
from dexswapx.database.mysql.crud import MySQLCrudOperations

@pytest.fixture
def mgr():
    reset_database_manager()
    return get_database_manager(runner_name="pool_runner")

def test_manager_test_connection_returns_bool(mgr):
    ok = mgr.test_connection()
    assert isinstance(ok, bool)

def test_crud_current_timestamp_inline(monkeypatch, mgr):
    crud = MySQLCrudOperations(mgr.executor)
    executed = {}
    real_exec = mgr.executor.execute_non_query
    def spy(sql, params=None):
        executed["sql"] = sql; executed["params"] = params; return 1
    monkeypatch.setattr(mgr.executor, "execute_non_query", spy)
    table = "ProcessingStatistics"
    where = {"PsKey": 1}
    data  = {"LastModifiedAt": "SHOULD_NOT_BE_LITERAL", "PsCount": 2}
    crud.update_row(table, where, data)
    sql = executed.get("sql","")
    assert "LastModifiedAt" in sql and "CURRENT_TIMESTAMP" in sql and "%s" in sql
PY

cat > tests/unit/dexswapx/database/mysql/test_executor_retry.py <<'PY'
from dexswapx.database.factory import get_database_manager, reset_database_manager

def test_executor_retry(monkeypatch):
    reset_database_manager()
    mgr = get_database_manager(runner_name="pool_runner")
    e = mgr.executor
    calls = {"n": 0}
    class _Conn:
        def __enter__(self): return self
        def __exit__(self, *a): pass
        def cursor(self): return self
        def execute(self, sql, params=()):
            calls["n"] += 1
            if calls["n"] == 1:
                raise RuntimeError("transient")
        def fetchall(self): return [{"ok":1}]
        @property
        def rowcount(self): return 1
        def commit(self): pass
        def ping(self, reconnect=True): pass
    def fake_get_connection():
        return _Conn()
    monkeypatch.setattr(e.connection_manager, "get_connection", fake_get_connection)
    res = e.execute_query("SELECT 1 AS ok")
    assert res.success and res.rows and res.rows[0].get("ok")==1
    assert calls["n"] >= 2
PY

cat > tests/unit/dexswapx/database/runners/test_pool_runner_crud.py <<'PY'
from dexswapx.database.factory import get_database_manager, reset_database_manager
from dexswapx.database.mysql.runners.pool_runner_crud import PoolRunnerCrud

def test_pool_runner_crud_smoke(monkeypatch):
    reset_database_manager()
    mgr = get_database_manager(runner_name="pool_runner")
    crud = PoolRunnerCrud(mgr.executor)
    executed = {"calls": []}
    def fake_query(sql, params=None, commit=False):
        executed["calls"].append(("Q", sql, params))
        return type("QR", (), {"rows":[{"TkKey":1}],"row_count":1,"execution_time_ms":0,"affected_rows":1})()
    def fake_nonquery(sql, params=None):
        executed["calls"].append(("NQ", sql, params))
        return 1
    mgr.executor.execute_query = fake_query
    mgr.executor.execute_non_query = fake_nonquery
    mgr.executor.execute_many = lambda sql, rows, commit=False: len(rows)
    _ = crud.pr_get_active_tokens(chain_filter=146)
    _ = crud.pr_insert_token_price_history(token_key=1, price=0.1, volume=None, market_cap=None, interval="1h", source="unit")
    _ = crud.pr_upsert_livecoinwatch_data(token_key=1, payload={"name":"SwapX"}, retrieved_at="2025-01-01 00:00:00", provider="lcw")
    assert executed["calls"]
PY

echo "✅ Finished safely rewriting imports (if any) and generating tests."
echo "Run: PYTHONPATH=src poetry run pytest -q tests/unit/dexswapx/database"

