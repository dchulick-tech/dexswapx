#!/bin/bash
# Continuously runs tests when files change

echo "🧪 Test Watcher Started"
echo "Watching: src/ and tests/"
echo "Press Ctrl+C to stop"
echo ""

# Use pytest-watch if available
if python3 -m pip show pytest-watch &>/dev/null; then
    export PYTHONPATH="$(pwd)/src"
    python3 -m pytest_watch src tests/unit -- --quiet
else
    echo "Installing pytest-watch..."
    pip install pytest-watch --break-system-packages -q
    export PYTHONPATH="$(pwd)/src"
    python3 -m pytest_watch src tests/unit -- --quiet
fi
