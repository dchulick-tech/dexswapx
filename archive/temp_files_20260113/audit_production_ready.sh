#!/bin/bash

echo "================================="
echo "PRODUCTION READINESS AUDIT"
echo "================================="

echo ""
echo "=== 1. CODE COVERAGE ANALYSIS ==="
# Check for existing tests
echo "Pool Runner Tests:"
find tests -name "*pool*" 2>/dev/null | wc -l
ls tests/*pool* 2>/dev/null || echo "  No pool tests found"

echo ""
echo "GetLog Runner Tests:"
find tests -name "*getlog*" 2>/dev/null | wc -l
ls tests/*getlog* 2>/dev/null || echo "  No getlog tests found"

echo ""
echo "=== 2. ERROR HANDLING ANALYSIS ==="
echo "Pool Runner:"
grep -c "try:\|except\|raise" src/runners/pool_runner.py 2>/dev/null || echo "  Error: File not found"

echo "GetLog Runner:"
grep -c "try:\|except\|raise" src/runners/getlog_abi_runner.py

echo ""
echo "=== 3. LOGGING ANALYSIS ==="
echo "Pool Runner:"
grep -c "logger\|logging" src/runners/pool_runner.py 2>/dev/null || echo "  Error: File not found"

echo "GetLog Runner:"
grep -c "logger\|logging" src/runners/getlog_abi_runner.py

echo ""
echo "=== 4. MONITORING INFRASTRUCTURE ==="
ls -la src/dexswapx/monitoring/ 2>/dev/null || echo "  No monitoring directory"

echo ""
echo "=== 5. CONFIGURATION ==="
mysql -u root DexSwapx -e "SELECT COUNT(*) as pool_configs FROM SystemConfig WHERE ScConfigKey LIKE 'pr_%'"
mysql -u root DexSwapx -e "SELECT COUNT(*) as getlog_configs FROM SystemConfig WHERE ScConfigKey LIKE 'ga_%'"

echo ""
echo "=== 6. HEALTH CHECK ENDPOINTS ==="
grep -r "health\|/health\|healthcheck" src/ 2>/dev/null | wc -l
echo "  Health check references: ^^"

echo ""
echo "=== 7. DOCUMENTATION ==="
ls -la README*.md RUNBOOK*.md OPERATIONS*.md 2>/dev/null || echo "  Missing operational docs"

echo ""
echo "=== 8. DEPLOYMENT AUTOMATION ==="
ls -la deploy*.sh setup*.sh 2>/dev/null || echo "  No deployment scripts"

echo "================================="
echo "AUDIT COMPLETE"
echo "================================="
