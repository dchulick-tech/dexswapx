#!/bin/bash
echo "Checking for dead code..."
vulture src/ --min-confidence 80
