#!/bin/bash
# Auto-formatter that watches for file changes

echo "👀 Watching Python files for changes..."
echo "Press Ctrl+C to stop"
echo ""

# Install fswatch if not present (macOS file watcher)
if ! command -v fswatch &> /dev/null; then
    echo "Installing fswatch..."
    brew install fswatch 2>/dev/null || echo "⚠️  Install fswatch manually: brew install fswatch"
    exit 0
fi

# Watch src directory
fswatch -o src/**/*.py | while read; do
    echo "📝 Changes detected, formatting..."
    black src/ --quiet
    isort src/ --quiet
    echo "✅ Formatted at $(date +%H:%M:%S)"
done
