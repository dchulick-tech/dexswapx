#!/bin/bash
# Check SystemConfig table status

echo "════════════════════════════════════════════════════════════"
echo "  SystemConfig Table Diagnostic"
echo "════════════════════════════════════════════════════════════"
echo ""

mysql -h localhost -u root -p DexSwapx <<'EOF'
-- Show row count
SELECT 'Total Entries' AS Metric, COUNT(*) AS Value FROM SystemConfig
UNION ALL
SELECT 'Database Name', DATABASE()
UNION ALL
SELECT 'Table Exists', IF(COUNT(*) > 0, 'Yes', 'No') 
FROM information_schema.tables 
WHERE table_schema = 'DexSwapx' AND table_name = 'SystemConfig';

-- Show table structure
SELECT '
TABLE STRUCTURE:' AS Info;
DESCRIBE SystemConfig;

-- Show sample data
SELECT '
SAMPLE DATA (first 10 rows):' AS Info;
SELECT * FROM SystemConfig LIMIT 10;

-- Show configuration key groups
SELECT '
CONFIGURATION KEY GROUPS:' AS Info;
SELECT 
    SUBSTRING_INDEX(ScKey, '_', 1) AS KeyPrefix,
    COUNT(*) AS Count
FROM SystemConfig
GROUP BY SUBSTRING_INDEX(ScKey, '_', 1)
ORDER BY Count DESC;

-- Check for duplicate keys
SELECT '
DUPLICATE KEYS:' AS Info;
SELECT ScKey, COUNT(*) as Count
FROM SystemConfig
GROUP BY ScKey
HAVING COUNT(*) > 1;

EOF

echo ""
echo "════════════════════════════════════════════════════════════"
echo "  Diagnostic Complete"
echo "════════════════════════════════════════════════════════════"
echo ""
echo "If SystemConfig only has 1 entry, you may need to reload it."
echo "Check for backup files in: backups/"
echo ""
echo "Or reload from your USB backup:"
echo "  ls /Volumes/SAMDATA/CALLIDUS/DEFI_DEV/projects/dexswapx_source/sql/"
echo ""
