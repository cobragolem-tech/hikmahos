#!/usr/bin/env bash
set -euo pipefail
BK_DIR="$(cd "$(dirname "$0")" && pwd)"
echo "=================================================================="
echo "  Restoring Hikmah Shell & Settings from: $BK_DIR"
echo "=================================================================="
if ls "$BK_DIR/debs/"*.deb >/dev/null 2>&1; then
    sudo apt-get install -y --reinstall --allow-downgrades "$BK_DIR/debs/"hikmah-settings_*.deb "$BK_DIR/debs/"hikmah-taskbar_*.deb 2>/dev/null || true
elif [ -x "$BK_DIR/bin/hikmah-taskbar" ]; then
    sudo cp -f "$BK_DIR/bin/hikmah-taskbar" /usr/bin/hikmah-taskbar
    [ -x "$BK_DIR/bin/hikmah-settings" ] && sudo cp -f "$BK_DIR/bin/hikmah-settings" /usr/bin/hikmah-settings
fi
[ -d "$BK_DIR/config/hikmah" ]  && cp -a "$BK_DIR/config/hikmah"/.  "$HOME/.config/hikmah/"
[ -d "$BK_DIR/config/gtk-3.0" ] && cp -a "$BK_DIR/config/gtk-3.0"/. "$HOME/.config/gtk-3.0/"
[ -d "$BK_DIR/src/hikmah-taskbar" ]  && cp -a "$BK_DIR/src/hikmah-taskbar"/.  "$HOME/hikmah-v2/src/hikmah-taskbar/"
[ -d "$BK_DIR/src/hikmah-settings" ] && cp -a "$BK_DIR/src/hikmah-settings"/. "$HOME/hikmah-v2/src/hikmah-settings/"
pkill -u "$USER" -x hikmah-taskbar 2>/dev/null || true
sleep 0.3
if [ -n "${DISPLAY:-}" ]; then
    nohup /usr/bin/hikmah-taskbar >/tmp/hikmah-taskbar.log 2>&1 &
fi
echo "[OK] Previous working setup restored cleanly!"
