#!/bin/bash

echo "=========================================="
echo "DOCUMENTATION STANDARDS AUDIT"
echo "=========================================="

# Check pool_runner.py documentation
echo ""
echo "=== POOL RUNNER DOCUMENTATION ==="
python3 << 'PYEOF'
import ast
import sys

def check_docstring_quality(docstring):
    """Check if docstring meets professional standards."""
    if not docstring:
        return "❌ MISSING"
    
    # Check for key sections
    has_description = len(docstring.split('\n')[0]) > 20
    has_args = 'Args:' in docstring or 'Parameters:' in docstring
    has_returns = 'Returns:' in docstring or 'Return:' in docstring
    
    score = 0
    if has_description: score += 1
    if has_args: score += 1
    if has_returns: score += 1
    
    if score == 3:
        return "✅ EXCELLENT (Args, Returns, Description)"
    elif score == 2:
        return "⚠️  GOOD (missing 1 section)"
    elif score == 1:
        return "⚠️  BASIC (minimal)"
    else:
        return "❌ POOR (description only)"

try:
    with open('src/runners/pool_runner.py', 'r') as f:
        tree = ast.parse(f.read())
    
    # Check module docstring
    module_doc = ast.get_docstring(tree)
    print(f"Module Docstring: {check_docstring_quality(module_doc)}")
    
    # Check all functions
    functions = [node for node in ast.walk(tree) if isinstance(node, ast.FunctionDef)]
    
    print(f"\nFound {len(functions)} functions:")
    print("-" * 60)
    
    for func in functions:
        doc = ast.get_docstring(func)
        status = check_docstring_quality(doc)
        print(f"{func.name:40} {status}")
    
    # Calculate coverage
    with_docs = sum(1 for f in functions if ast.get_docstring(f))
    coverage = (with_docs / len(functions) * 100) if functions else 0
    
    print("-" * 60)
    print(f"Documentation Coverage: {coverage:.1f}% ({with_docs}/{len(functions)})")
    
    if coverage == 100:
        print("✅ PERFECT: All functions documented")
    elif coverage >= 80:
        print("✅ GOOD: Most functions documented")
    elif coverage >= 50:
        print("⚠️  FAIR: Half documented")
    else:
        print("❌ POOR: Needs more documentation")

except Exception as e:
    print(f"Error: {e}")
PYEOF

# Check type hints coverage
echo ""
echo "=== TYPE HINTS COVERAGE ==="
python3 << 'PYEOF'
import ast

try:
    with open('src/runners/pool_runner.py', 'r') as f:
        tree = ast.parse(f.read())
    
    functions = [node for node in ast.walk(tree) if isinstance(node, ast.FunctionDef)]
    
    typed_params = 0
    total_params = 0
    typed_returns = 0
    
    for func in functions:
        # Count parameters with type hints
        for arg in func.args.args:
            total_params += 1
            if arg.annotation:
                typed_params += 1
        
        # Check return type
        if func.returns:
            typed_returns += 1
    
    param_coverage = (typed_params / total_params * 100) if total_params else 0
    return_coverage = (typed_returns / len(functions) * 100) if functions else 0
    
    print(f"Parameter Type Hints: {param_coverage:.1f}% ({typed_params}/{total_params})")
    print(f"Return Type Hints:    {return_coverage:.1f}% ({typed_returns}/{len(functions)})")
    
    if param_coverage == 100 and return_coverage == 100:
        print("✅ PERFECT: Full type coverage")
    elif param_coverage >= 90 and return_coverage >= 90:
        print("✅ EXCELLENT: Near-complete coverage")
    elif param_coverage >= 70 and return_coverage >= 70:
        print("✅ GOOD: Most functions typed")
    else:
        print("⚠️  NEEDS IMPROVEMENT")

except Exception as e:
    print(f"Error: {e}")
PYEOF

# Check professional standards compliance
echo ""
echo "=== PROFESSIONAL STANDARDS CHECKLIST ==="
echo ""

# PEP 257 - Docstring conventions
echo "PEP 257 (Docstring Conventions):"
if grep -q '"""' src/runners/pool_runner.py; then
    echo "  ✅ Uses triple quotes for docstrings"
else
    echo "  ❌ Missing proper docstring format"
fi

# Google Style Guide compliance
if grep -q "Args:" src/runners/pool_runner.py; then
    echo "  ✅ Uses Google-style docstrings (Args section)"
else
    echo "  ⚠️  No Google-style Args sections found"
fi

if grep -q "Returns:" src/runners/pool_runner.py; then
    echo "  ✅ Uses Google-style docstrings (Returns section)"
else
    echo "  ⚠️  No Returns sections found"
fi

# Type hints (PEP 484)
echo ""
echo "PEP 484 (Type Hints):"
if grep -q "from typing import" src/runners/pool_runner.py; then
    echo "  ✅ Uses typing module"
else
    echo "  ❌ No typing imports found"
fi

if grep -q "-> " src/runners/pool_runner.py; then
    echo "  ✅ Has return type annotations"
else
    echo "  ❌ Missing return type annotations"
fi

# Function naming (PEP 8)
echo ""
echo "PEP 8 (Style Guide):"
if grep -q "def [a-z_]*(" src/runners/pool_runner.py; then
    echo "  ✅ Uses snake_case for function names"
else
    echo "  ❌ Non-standard function naming"
fi

# Check for examples in docstrings
echo ""
echo "Documentation Best Practices:"
if grep -q "Example:" src/runners/pool_runner.py; then
    echo "  ✅ Includes usage examples"
else
    echo "  ⚠️  No usage examples found"
fi

if grep -q "Raises:" src/runners/pool_runner.py; then
    echo "  ✅ Documents exceptions"
else
    echo "  ⚠️  Exception documentation could be improved"
fi

# Check GetLog processor
echo ""
echo "=========================================="
echo "GETLOG PROCESSOR DOCUMENTATION"
echo "=========================================="
python3 << 'PYEOF'
import ast

try:
    with open('src/dexswapx/processors/getlog_abi_processor.py', 'r') as f:
        tree = ast.parse(f.read())
    
    functions = [node for node in ast.walk(tree) if isinstance(node, ast.FunctionDef)]
    with_docs = sum(1 for f in functions if ast.get_docstring(f))
    coverage = (with_docs / len(functions) * 100) if functions else 0
    
    print(f"Functions: {len(functions)}")
    print(f"Documented: {with_docs} ({coverage:.1f}%)")
    
    if coverage >= 90:
        print("✅ EXCELLENT documentation coverage")
    elif coverage >= 70:
        print("✅ GOOD documentation coverage")
    elif coverage >= 50:
        print("⚠️  FAIR - needs improvement")
    else:
        print("❌ POOR - major documentation needed")

except Exception as e:
    print(f"Error: {e}")
PYEOF

echo ""
echo "=========================================="
echo "FINAL ASSESSMENT"
echo "=========================================="
echo ""
echo "Professional Documentation Standards:"
echo "  - PEP 257 (Docstrings):        ✅/❌"
echo "  - PEP 484 (Type Hints):        ✅/❌"
echo "  - PEP 8 (Style Guide):         ✅/❌"
echo "  - Google Style:                ✅/❌"
echo "  - Usage Examples:              ✅/❌"
echo "  - Exception Documentation:     ✅/❌"
echo ""
echo "See details above for specific compliance status"
echo "=========================================="
