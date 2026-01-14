with open("src/dexswapx/processors/getlog_abi_processor.py", "r") as f:
    content = f.read()

import_section = """import os
import asyncio
import hashlib
import logging
import time
import random  # inside _process_assigned_address_enhanced, near other local imports
from datetime import datetime
from typing import Dict, Any, List, Optional, Tuple"""

new_import_section = """import os
import asyncio
import hashlib
import logging
import time
import threading
import random  # inside _process_assigned_address_enhanced, near other local imports
from datetime import datetime
from typing import Dict, Any, List, Optional, Tuple"""

content = content.replace(import_section, new_import_section)

init_pattern = """    def __init__(
        self,
        provider: str,"""

new_init = """    # Class-level lock for assignment serialization
    _assignment_lock = threading.Lock()
    
    def __init__(
        self,
        provider: str,"""

content = content.replace(init_pattern, new_init, 1)

old_assignment_1 = """                try:
                    current_assignments = self.crud.assign_exclusive_addresses_to_slot(
                        worker_id=worker_id,
                        slot_id=slot_id,
                        provider=self.provider,
                        batch_size=self.addresses_per_request
                    )
                    print(f"🔍 After assignment 1 : {len(current_assignments)} addresses assigned to {worker_id}-{slot_id}")"""

new_assignment_1 = """                try:
                    with GetLogAbiProcessor._assignment_lock:
                        current_assignments = self.crud.assign_exclusive_addresses_to_slot(
                            worker_id=worker_id,
                            slot_id=slot_id,
                            provider=self.provider,
                            batch_size=self.addresses_per_request
                        )
                    print(f"🔍 After assignment 1 : {len(current_assignments)} addresses assigned to {worker_id}-{slot_id}")"""

content = content.replace(old_assignment_1, new_assignment_1)

old_assignment_2 = """                try:
                    current_assignments = self.crud.assign_exclusive_addresses_to_slot(
                        worker_id=worker_id,
                        slot_id=slot_id,
                        provider=self.provider,
                        batch_size=self.addresses_per_request
                    )
                    print(f"🔍 After assignment 2 : {len(current_assignments)} addresses assigned to {worker_id}-{slot_id}")"""

new_assignment_2 = """                try:
                    with GetLogAbiProcessor._assignment_lock:
                        current_assignments = self.crud.assign_exclusive_addresses_to_slot(
                            worker_id=worker_id,
                            slot_id=slot_id,
                            provider=self.provider,
                            batch_size=self.addresses_per_request
                        )
                    print(f"🔍 After assignment 2 : {len(current_assignments)} addresses assigned to {worker_id}-{slot_id}")"""

content = content.replace(old_assignment_2, new_assignment_2)

with open("src/dexswapx/processors/getlog_abi_processor.py", "w") as f:
    f.write(content)

print("✅ Added threading.Lock around assignment calls")
