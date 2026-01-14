"""Check all actual API signatures we're using"""

import inspect
import sys

sys.path.insert(0, "src")

print("=" * 60)
print("ACTUAL API SIGNATURES")
print("=" * 60)

# 1. ApiWrapper
try:
    from dexswapx.api.wrapper import ApiWrapper

    sig = inspect.signature(ApiWrapper.__init__)
    print(f"\n1. ApiWrapper.__init__{sig}")
except Exception as e:
    print(f"\n1. ApiWrapper: ERROR - {e}")

# 2. PoolProcessor
try:
    from dexswapx.processors.pool_processor import PoolProcessor

    sig = inspect.signature(PoolProcessor.__init__)
    print(f"\n2. PoolProcessor.__init__{sig}")
except Exception as e:
    print(f"\n2. PoolProcessor: ERROR - {e}")

# 3. Check if processor has 'run' method
try:
    from dexswapx.processors.pool_processor import PoolProcessor

    if hasattr(PoolProcessor, "run"):
        sig = inspect.signature(PoolProcessor.run)
        print(f"\n3. PoolProcessor.run{sig}")
    else:
        print("\n3. PoolProcessor has NO 'run' method!")
        print("   Available methods:")
        for name in dir(PoolProcessor):
            if not name.startswith("_") and callable(getattr(PoolProcessor, name)):
                print(f"      - {name}")
except Exception as e:
    print(f"\n3. PoolProcessor.run: ERROR - {e}")

# 4. Check the original pool_runner backup
print("\n" + "=" * 60)
print("CHECKING ORIGINAL IMPLEMENTATION")
print("=" * 60)

import subprocess

result = subprocess.run(
    ["grep", "-A5", "def amain", "src/runners/pool_runner.py.backup_*"],
    capture_output=True,
    text=True,
    shell=True,
)
if result.stdout:
    print("\nOriginal amain() first 30 lines:")
    print(result.stdout[:2000])

print("\n" + "=" * 60)
