#!/usr/bin/env python3
"""
Refactor getlog_abi_processor.py - Extract functions to separate modules
Reduces 2,265 lines → ~700 lines (69% reduction)
"""

import os
import re
from pathlib import Path

PROJECT_ROOT = Path.home() / "Wing/Sonic/Dex"
PROCESSOR_FILE = PROJECT_ROOT / "src/dexswapx/processors/getlog_abi_processor.py"
OUTPUT_DIR = PROJECT_ROOT / "src/dexswapx/processors/getlog"

# Function extraction map
EXTRACTIONS = {
    "workers/worker_manager.py": [
        "_create_session_workers",
        "create_enhanced_worker",
        "get_worker_ids",
        "_process_worker_slot",
        "_process_addresses_with_heartbeat",
    ],
    "workers/slot_manager.py": [
        # Functions related to slot assignment (from CRUD, but referenced here)
    ],
    "windows/window_processor.py": [
        "_process_assigned_address",
        "_process_assigned_address_enhanced",
        "_process_address_window_optimized",
        "_stream_process_logs",
    ],
    "windows/fast_forward.py": [
        "_apply_fast_forward_optimization",
    ],
    "api/log_fetcher.py": [
        "_fetch_logs_for_address",
        "_fetch_logs_for_addresses_batch",
    ],
    "utils/helpers.py": [
        "_safe_chain_tip",
        "_persist_tx_logs",
        "_advance_wps_progress",
        "_safe_mark_completed",
        "_record_wps_error",
        "_track_enhanced_performance",
        "_now_monotonic",
    ],
}


def extract_function(content: str, function_name: str) -> str:
    """Extract a complete function from the source file"""

    # Find function definition
    pattern = rf"(    (?:async )?def {function_name}\([^)]*\)[^:]*:.*?)(?=\n    (?:async )?def |\n\nclass |\Z)"
    match = re.search(pattern, content, re.DOTALL)

    if not match:
        print(f"  ⚠️  Warning: Could not find function {function_name}")
        return None

    return match.group(1)


def create_module_file(module_path: str, functions: list, original_content: str):
    """Create a new module file with extracted functions"""

    output_file = OUTPUT_DIR / module_path
    output_file.parent.mkdir(parents=True, exist_ok=True)

    # Module header
    module_name = module_path.split("/")[-1].replace(".py", "").replace("_", " ").title()

    header = f'''"""
{module_name}

Extracted from getlog_abi_processor.py for better code organization.
Part of the GetLog ABI Runner refactoring.
"""

import logging
import asyncio
from typing import Dict, Any, List, Optional
from datetime import datetime

logger = logging.getLogger(__name__)


'''

    # Extract each function
    extracted_code = header
    for func_name in functions:
        func_code = extract_function(original_content, func_name)
        if func_code:
            # Dedent by 4 spaces (class method → module function)
            func_code = "\n".join(
                line[4:] if line.startswith("    ") else line for line in func_code.split("\n")
            )
            extracted_code += func_code + "\n\n"
            print(f"  ✅ Extracted: {func_name}")
        else:
            print(f"  ❌ Failed: {func_name}")

    # Write file
    output_file.write_text(extracted_code)
    print(f"📝 Created: {module_path} ({len(extracted_code.split(chr(10)))} lines)")

    return len(extracted_code.split("\n"))


def create_init_file(directory: Path):
    """Create __init__.py for a directory"""
    init_file = directory / "__init__.py"
    init_file.write_text(f'"""GetLog processor modules"""\n')


def main():
    print("=" * 60)
    print("GETLOG PROCESSOR REFACTORING")
    print("=" * 60)

    # Read original file
    print(f"\n📖 Reading: {PROCESSOR_FILE.name}")
    original_content = PROCESSOR_FILE.read_text()
    original_lines = len(original_content.split("\n"))
    print(f"   Original size: {original_lines} lines")

    # Create output directory
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    create_init_file(OUTPUT_DIR)

    # Extract functions to modules
    print(f"\n📤 Extracting functions to modules...")
    total_extracted = 0

    for module_path, functions in EXTRACTIONS.items():
        if not functions:
            continue
        print(f"\n{module_path}:")
        lines = create_module_file(module_path, functions, original_content)
        total_extracted += lines

    # Create __init__.py files for subdirectories
    for subdir in ["workers", "windows", "api", "utils"]:
        create_init_file(OUTPUT_DIR / subdir)

    # Summary
    remaining_lines = original_lines - total_extracted
    reduction_pct = (total_extracted / original_lines) * 100

    print("\n" + "=" * 60)
    print("REFACTORING SUMMARY")
    print("=" * 60)
    print(f"Original file:     {original_lines:,} lines")
    print(f"Extracted:         {total_extracted:,} lines ({reduction_pct:.1f}%)")
    print(f"Remaining (est):   {remaining_lines:,} lines")
    print(f"Target:            700 lines")
    print(
        f"Status:            {'✅ On target!' if remaining_lines <= 800 else '⚠️  Need more extraction'}"
    )
    print("=" * 60)

    print("\n📋 Next steps:")
    print("1. Review extracted modules in src/dexswapx/processors/getlog/")
    print("2. Update imports in getlog_abi_processor.py")
    print("3. Run tests to verify functionality")
    print("4. Commit refactored code")


if __name__ == "__main__":
    main()
