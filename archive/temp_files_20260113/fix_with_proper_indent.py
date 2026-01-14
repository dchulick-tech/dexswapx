with open("src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py", "r") as f:
    lines = f.readlines()

new_lines = []
in_target_function = False
found_try = False
added_with = False
indent_level = 0

for i, line in enumerate(lines):
    if "def assign_exclusive_addresses_to_slot" in line:
        in_target_function = True
        new_lines.append(line)
        continue

    if in_target_function and not found_try and line.strip().startswith("try:"):
        if i > 0 and "pre_sql" in "".join(lines[max(0, i - 10) : i]):
            found_try = True
            indent = len(line) - len(line.lstrip())
            new_lines.append(" " * indent + "with self.executor.transaction():\n")
            new_lines.append(" " * (indent + 4) + "try:\n")
            added_with = True
            indent_level = indent + 8
            continue

    if added_with and in_target_function:
        if line.strip().startswith("except Exception as e:"):
            new_lines.append(" " * (indent_level - 4) + "except Exception as e:\n")
            added_with = False
            in_target_function = False
            continue
        else:
            if line.strip():
                current_indent = len(line) - len(line.lstrip())
                new_lines.append(" " * (current_indent + 4) + line.lstrip())
            else:
                new_lines.append(line)
    else:
        new_lines.append(line)

with open("src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py", "w") as f:
    f.writelines(new_lines)

print("Fixed with proper indentation")
