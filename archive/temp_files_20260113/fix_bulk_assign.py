#!/usr/bin/env python3
import sys

with open("src/dexswapx/processors/getlog_abi_processor.py", "r") as f:
    lines = f.readlines()

# Find and replace the bulk_assign_batches block (around line 318)
output = []
i = 0
while i < len(lines):
    line = lines[i]

    # Find the start of bulk_assign_batches call
    if "summary = self.crud.bulk_assign_batches(" in line:
        # Comment out all lines until the closing parenthesis
        output.append("            # DISABLED: " + line.lstrip())
        i += 1

        # Continue until we find the matching closing paren and logger.info
        while i < len(lines):
            output.append("            # " + lines[i].lstrip())
            if 'f"(avg ~{summary.get' in lines[i]:
                i += 1
                break
            i += 1

        # Add the warning message
        output.append("            \n")
        output.append(
            '            self.logger.info(f"⚠️  BULK PRE-ASSIGNMENT DISABLED - Testing individual slot assignment")\n'
        )
    else:
        output.append(line)
        i += 1

with open("src/dexswapx/processors/getlog_abi_processor.py", "w") as f:
    f.writelines(output)

print("✅ Fixed!")
