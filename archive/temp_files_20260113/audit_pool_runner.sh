#!/bin/bash
set -e

cd ~/Wing/Sonic/Dex

echo "════════════════════════════════════════════════════════════"
echo "  Pool Runner Configuration & Metrics Audit"
echo "════════════════════════════════════════════════════════════"
echo ""

# ──────────────────────────────────────────────────────────────
# 1. CURRENT PR_ CONFIGURATIONS
# ──────────────────────────────────────────────────────────────
echo "📋 STEP 1: Current Pool Runner Configurations (pr_*)"
echo "════════════════════════════════════════════════════════════"

mysql -u root -p DexSwapx << 'EOF'
SELECT 
    ScConfigKey,
    ScConfigValue,
    ScConfigType,
    ScDescription,
    ScIsActive
FROM SystemConfig 
WHERE ScConfigKey LIKE 'pr_%' 
ORDER BY ScConfigKey;
EOF

echo ""

# ──────────────────────────────────────────────────────────────
# 2. CHECK FOR HARDCODED VALUES IN CODE
# ──────────────────────────────────────────────────────────────
echo "🔍 STEP 2: Scanning for Hardcoded Values"
echo "════════════════════════════════════════════════════════════"

echo "Checking pool_runner.py..."
grep -n "= [0-9]\|= \"[^$]\|= '[^$]" src/runners/pool_runner.py | grep -v "logger\|import\|#" | head -20 || echo "No obvious hardcoded values"

echo ""
echo "Checking token_processor.py..."
grep -n "= [0-9]\|= \"[^$]\|= '[^$]" src/dexswapx/processors/token_processor.py | grep -v "logger\|import\|#" | head -20 || echo "No obvious hardcoded values"

echo ""

# ──────────────────────────────────────────────────────────────
# 3. CHECK DATABASE SCHEMA FOR METRICS TABLES
# ──────────────────────────────────────────────────────────────
echo "📊 STEP 3: Checking Metrics Infrastructure"
echo "════════════════════════════════════════════════════════════"

mysql -u root -p DexSwapx << 'EOF'
-- Check if PerformanceMetrics table exists
SELECT 
    TABLE_NAME,
    TABLE_ROWS,
    CREATE_TIME
FROM information_schema.TABLES 
WHERE TABLE_SCHEMA = 'DexSwapx' 
  AND TABLE_NAME IN ('PerformanceMetrics', 'SystemEvents', 'ErrorLog', 'Alarms', 'AlarmHistory')
ORDER BY TABLE_NAME;
EOF

echo ""

# ──────────────────────────────────────────────────────────────
# 4. CHECK FOR TRIGGERS AND STORED PROCEDURES
# ──────────────────────────────────────────────────────────────
echo "⚙️  STEP 4: Checking Triggers and Stored Procedures"
echo "════════════════════════════════════════════════════════════"

mysql -u root -p DexSwapx << 'EOF'
-- List all triggers
SELECT 
    TRIGGER_NAME,
    EVENT_MANIPULATION,
    EVENT_OBJECT_TABLE,
    ACTION_TIMING
FROM information_schema.TRIGGERS
WHERE TRIGGER_SCHEMA = 'DexSwapx'
ORDER BY EVENT_OBJECT_TABLE, TRIGGER_NAME;

-- List all stored procedures
SELECT 
    ROUTINE_NAME,
    ROUTINE_TYPE,
    CREATED,
    LAST_ALTERED
FROM information_schema.ROUTINES
WHERE ROUTINE_SCHEMA = 'DexSwapx'
ORDER BY ROUTINE_NAME;
EOF

echo ""

# ──────────────────────────────────────────────────────────────
# 5. CHECK ALARM CONFIGURATION
# ──────────────────────────────────────────────────────────────
echo "🚨 STEP 5: Checking Alarm Configuration"
echo "════════════════════════════════════════════════════════════"

mysql -u root -p DexSwapx << 'EOF'
-- Get alarm-related config
SELECT 
    ScConfigKey,
    ScConfigValue,
    ScConfigType,
    ScDescription
FROM SystemConfig 
WHERE ScConfigKey LIKE 'al_%' 
ORDER BY ScConfigKey;
EOF

echo ""

# ──────────────────────────────────────────────────────────────
# 6. CHECK SCHEDULER/CRON CONFIGURATION
# ──────────────────────────────────────────────────────────────
echo "⏰ STEP 6: Scheduler Configuration"
echo "════════════════════════════════════════════════════════════"

mysql -u root -p DexSwapx << 'EOF'
-- Check for any scheduler configuration
SELECT 
    ScConfigKey,
    ScConfigValue,
    ScConfigType,
    ScDescription
FROM SystemConfig 
WHERE ScConfigKey LIKE '%interval%' 
   OR ScConfigKey LIKE '%schedule%'
   OR ScConfigKey LIKE '%cron%'
ORDER BY ScConfigKey;
EOF

echo ""

# ──────────────────────────────────────────────────────────────
# 7. SUMMARY
# ──────────────────────────────────────────────────────────────
echo "════════════════════════════════════════════════════════════"
echo "  Audit Complete"
echo "════════════════════════════════════════════════════════════"
echo ""
echo "Next Steps:"
echo "  1. Review missing configurations above"
echo "  2. Add hardcoded values to SystemConfig"
echo "  3. Verify metrics tables exist"
echo "  4. Check triggers are active"
echo "  5. Configure hourly scheduling"
echo ""
