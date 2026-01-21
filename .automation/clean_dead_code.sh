#!/bin/bash
# Finds and optionally removes dead code

echo "🗑️  DEAD CODE ANALYSIS"
echo "===================="
echo ""

# Run vulture (ignore Mac metadata files)
vulture src/ --min-confidence 90 --exclude "**/._*" 2>/dev/null > /tmp/dead_code.txt

if [ -s /tmp/dead_code.txt ]; then
    echo "Found potential dead code:"
    echo ""
    cat /tmp/dead_code.txt
    echo ""
    echo "Review these findings and remove if appropriate"
else
    echo "✅ No obvious dead code found"
fi
