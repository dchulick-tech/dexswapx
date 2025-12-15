#!/usr/bin/env bash
set -euo pipefail

# 1) Factory: per-runner instances + robust reset (fixes NameError and singleton test)
python - <<'PY'
from pathlib import Path, re
p = Path("src/dexswapx/database/factory.py")
s = p.read_text()

# Ensure imports remain
if "_instances" not in s:
    # Replace global singleton with per-runner map
    s = re.sub(
        r"# Singleton pattern for production use[\s\S]*?def reset_database_manager\([\s\S]*",
        "",
        s,
        flags=re.M,
    )
    s = s.rstrip() + """

# Per-runner singleton map
_instances: dict[str, DatabaseInterface] = {}
_instance_lock = threading.RLock()

def get_database_manager(force_new: bool = False, runner_name: str = 'default') -> DatabaseInterface:
    \"\"\"Get a per-runner singleton database manager instance.\"\"\"
    global _instances
    with _instance_lock:
        if force_new or runner_name not in _instances:
            _instances[runner_name] = DatabaseFactory.create_mysql_manager(runner_name=runner_name)
        return _instances[runner_name]

def reset_database_manager() -> None:
    \"\"\"Reset all per-runner instances (used by tests).\"\"\"
    global _instances
    with _instance_lock:
        for inst in list(_instances.values()):
            try:
                inst.close()
            except Exception:
                pass
        _instances.clear()
"""
p.write_text(s)
print("patched:", p)
PY

# 2) Manager: fix test_connection to SELECT 1 AS n (safer on all MySQL configs)
python - <<'PY'
from pathlib import Path
p = Path("src/dexswapx/database/mysql/manager.py")
if p.exists():
    s = p.read_text()
    s = s.replace('cursor.execute("SELECT 1")','cursor.execute("SELECT 1 AS n")')
    s = s.replace("result.get('1') == 1", "(result.get('n')==1 or list(result.values())[0]==1)")
    p.write_text(s)
    print("patched:", p)
else:
    print("manager not found (skip)")
PY

# 3) PoolRunnerCrud: safe fallback if manager method missing (idempotent)
python - <<'PY'
from pathlib import Path
p = Path("src/dexswapx/database/mysql/runners/pool_runner_crud.py")
if p.exists():
    s = p.read_text()
    s = s.replace(
        "if isinstance(owner, MySQLDatabaseManager):\n            return owner.pr_upsert_livecoinwatch_data(",
        "if isinstance(owner, MySQLDatabaseManager) and hasattr(owner, 'pr_upsert_livecoinwatch_data'):\n            return owner.pr_upsert_livecoinwatch_data("
    )
    if "No owner manager bound" in s and "method missing" not in s:
        s = s.replace("No owner manager bound; LCW upsert skipped.",
                      "No owner manager bound or method missing; LCW upsert skipped.")
    p.write_text(s)
    print("patched:", p)
else:
    print("pool_runner_crud not found (skip)")
PY

echo "✅ Factory & manager hotfixed."

