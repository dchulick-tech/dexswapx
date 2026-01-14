#!/bin/bash
# Run with AI-powered suggestions

if [ -z "$ANTHROPIC_API_KEY" ]; then
    echo "⚠️  Warning: ANTHROPIC_API_KEY not set"
    echo "Set it with: export ANTHROPIC_API_KEY='your-key'"
fi

cd ~/Wing/Sonic/Dex
python3 src/quality_agent.py --api-key "$ANTHROPIC_API_KEY" "$@"
