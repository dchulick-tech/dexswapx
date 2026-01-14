#!/bin/zsh
# sync_from_usb.sh

clear
echo "Syncing from USB to Main Project..."

USB_SRC="/Volumes/SAMDATA/CALLIDUS/DEFI_DEV/projects/dexswapx_source/src"
MAIN_SRC="$HOME/Wing/Sonic/Dex/src"

# Sync dexswapx directory
rsync -av --exclude='__pycache__' --exclude='*.pyc' \
  "$USB_SRC/dexswapx/" "$MAIN_SRC/dexswapx/"

# Sync runners directory
rsync -av --exclude='__pycache__' --exclude='*.pyc' \
  "$USB_SRC/runners/" "$MAIN_SRC/runners/"

echo "✅ Sync complete!"
echo ""
echo "Changed files:"
git -C "$HOME/Wing/Sonic/Dex" status --short src/

echo ""
echo "Next: cd ~/Wing/Sonic/Dex && ./run_getlog_abi_runner.sh --limit 2 --once"
