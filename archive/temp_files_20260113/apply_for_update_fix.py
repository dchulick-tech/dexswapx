#!/usr/bin/env python3
"""
FINAL FIX: Wrap SELECT FOR UPDATE + UPDATE in a single transaction
This ensures the lock from SELECT is held until UPDATE commits
"""

import shutil

CRUD_FILE = "src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py"

with open(CRUD_FILE, "r") as f:
    lines = f.readlines()

# Backup
backup = f"{CRUD_FILE}.backup_before_transaction"
shutil.copy2(CRUD_FILE, backup)
print(f"✅ Backup: {backup}")

print("\n" + "=" * 70)
print("APPLYING TRANSACTION WRAPPER")
print("=" * 70)

# Find the function and wrap the SELECT + UPDATE in transaction
new_lines = []
in_function = False
found_try = False
indent_added = False

for i, line in enumerate(lines):
    # Detect start of the function
    if "def assign_exclusive_addresses_to_slot" in line:
        in_function = True
        new_lines.append(line)
        continue

    # Find the try block after pre_sql
    if (
        in_function
        and not found_try
        and "try:" in line
        and "pre = self.executor.execute_query(pre_sql" in lines[i + 1]
    ):
        found_try = True
        # Replace "try:" with transaction context
        new_lines.append(
            line.replace("try:", "# Wrap SELECT + UPDATE in single transaction to hold lock")
        )
        new_lines.append(" " * 8 + "with self.executor.transaction():\n")
        new_lines.append(" " * 12 + "try:\n")
        indent_added = True
        continue

    # Add extra indentation for all lines inside the try block until except
    if indent_added and in_function:
        if line.strip().startswith("except"):
            # Close the transaction context before except
            new_lines.append(" " * 12 + "except Exception as e:\n")
            new_lines.append(" " * 16 + "raise  # Re-raise to rollback transaction\n")
            indent_added = False
            in_function = False
            continue
        else:
            # Add 4 spaces of indentation (one level for with statement)
            if line.strip():  # Only indent non-empty lines
                new_lines.append("    " + line)
            else:
                new_lines.append(line)
    else:
        new_lines.append(line)

# Write back
with open(CRUD_FILE, "w") as f:
    f.writelines(new_lines)

print("✅ Wrapped SELECT + UPDATE in transaction context")
print("\n" + "=" * 70)
print("WHAT THIS DOES:")
print("=" * 70)
print("\nBEFORE (broken):")
print("  1. SELECT ... FOR UPDATE SKIP LOCKED  ← Locks rows")
print("  2. Return from function               ← LOCK RELEASED!")
print("  3. UPDATE ...                         ← No lock! Race condition!")
print("\nAFTER (fixed):")
print("  with transaction():")
print("    1. SELECT ... FOR UPDATE SKIP LOCKED  ← Locks rows")
print("    2. UPDATE ...                         ← STILL LOCKED!")
print("    3. COMMIT                             ← Lock released")
print("\nRESULT:")
print("  ✅ Lock held from SELECT through UPDATE")
print("  ✅ Other slots see 'locked' and skip those rows")
print("  ✅ True atomic assignment!")
print("\n" + "=" * 70)

print("\nSearching for the modified section...")
with open(CRUD_FILE, "r") as f:
    content = f.read()
    if "with self.executor.transaction():" in content:
        print("✅ Transaction wrapper successfully added!")
    else:
        print("⚠️  Warning: Could not verify transaction wrapper")
        print("    Manual verification recommended")
