# Step 1: Search for ALL potential slice issues in your codebase
# Run these commands in your project root to find problematic patterns:

echo "=== Finding potential slice usage issues ==="

# Find slice operations that might create problems
grep -r "logs\[.*:.*\]" src/ --include="*.py"
grep -r "batch\[.*:.*\]" src/ --include="*.py" 
grep -r "data\[.*:.*\]" src/ --include="*.py"

echo "=== Finding executemany calls ==="
# Find any remaining executemany calls that should be execute_many
grep -r "executemany" src/ --include="*.py"

echo "=== Finding slice assignments ==="
# Find slice assignments that might cause issues
grep -r "= .*\[.*:.*\]" src/ --include="*.py" | grep -v "list("

echo "=== Finding dictionary operations with slices ==="
# Find potential dictionary operations with slices
grep -r "\[.*:.*\].*=" src/ --include="*.py"

echo "=== Finding batch operations ==="
# Find batch/chunk operations
grep -r "batch.*=" src/ --include="*.py"
grep -r "chunk.*=" src/ --include="*.py"

echo "=== Search complete ==="

# Step 2: After running the searches above, look for these patterns and fix them:

echo "=== FIXES TO APPLY ==="

echo "1. Replace any 'logs[i:j]' with 'list(logs[i:j])'"
echo "2. Replace any 'self.db.executemany' with 'self.execute_many'"  
echo "3. Replace any '?' placeholders with '%s' in SQL"
echo "4. Check for slice objects being used as dictionary keys"

echo "=== COMMON PROBLEMATIC PATTERNS ==="
echo "❌ batch = logs[i:i+chunk]  # Creates slice object"
echo "✅ batch = list(logs[i:i+chunk])  # Creates list"
echo ""
echo "❌ rows = data[start:end]  # Creates slice object"  
echo "✅ rows = list(data[start:end])  # Creates list"
echo ""
echo "❌ self.db.executemany(sql, params)"
echo "✅ self.execute_many(sql, params)"
