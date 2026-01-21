#!/bin/bash
# Build documentation

echo "Building documentation..."
cd docs
make clean
make html
echo "✅ Documentation built!"
echo "View at: docs/_build/html/index.html"
