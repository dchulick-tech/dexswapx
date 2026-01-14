#!/usr/bin/env python3
import re

with open("src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py", "r") as f:
    content = f.read()

old_pattern = r"(\s+)try:\n(\s+)pre = self\.executor\.execute_query\(pre_sql"

new_code = r"\1with self.executor.transaction():\n\1    try:\n\2    pre = self.executor.execute_query(pre_sql"

content = re.sub(old_pattern, new_code, content, count=1)

lines = content.split("\n")
new_lines = []
in_transaction_block = False
in_try_block = False
added_indent = 0

for i, line in enumerate(lines):
    if "with self.executor.transaction():" in line and "assign_exclusive_addresses" in "\n".join(
        lines[max(0, i - 20) : i]
    ):
        in_transaction_block = True
        new_lines.append(line)
        continue

    if in_transaction_block and "try:" in line and not in_try_block:
        in_try_block = True
        added_indent = 4
        new_lines.append(line)
        continue

    if in_try_block and line.strip().startswith("except"):
        in_try_block = False
        in_transaction_block = False
        added_indent = 0
        new_lines.append(line)
        continue

    if in_try_block and added_indent > 0:
        if line.strip():
            new_lines.append(" " * added_indent + line)
        else:
            new_lines.append(line)
    else:
        new_lines.append(line)

with open("src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py", "w") as f:
    f.write("\n".join(new_lines))

print("✅ Applied transaction wrapper with correct indentation")
