#!/bin/bash
python3 src/runners/pool_runner.py --once --limit 1 2>&1 | grep -q "Processed.*tokens"
exit $?
