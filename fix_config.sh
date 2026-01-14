#!/bin/bash
cd ~/Wing/Sonic/Dex

echo "Checking SystemConfig..."
mysql -u root DexSwapx -e "SELECT ScConfigKey, ScConfigValue FROM SystemConfig WHERE ScConfigKey LIKE 'pr_%' ORDER BY ScConfigKey;"

echo ""
echo "Adding missing keys..."
mysql -u root DexSwapx -e "
INSERT IGNORE INTO SystemConfig (ScConfigKey, ScConfigValue, ScDescription) VALUES
('pr_batch_size', '20', 'Pool runner batch size'),
('pr_max_workers', '5', 'Pool runner max workers');
"

echo ""
echo "✅ Config updated. Testing pool runner..."
python3 src/runners/pool_runner.py --dry-run --limit 5 --once --log-level INFO 2>&1 | head -80

echo ""
echo "Exit code: $?"
