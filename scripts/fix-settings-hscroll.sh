#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
STORE_DIR="$HOME/hikmahstore"
DEB_OUT_DIR="$V2_DIR/out/debs"
SCRIPTS_DIR="$V2_DIR/scripts"
SRC_SET="$V2_DIR/src/hikmah-settings"
SET_VER="2.1.9"

WORK="/tmp/hikmah-hscroll-$$"
cleanup() { set +e; rm -rf "$WORK" /tmp/hikmah-settings-inst-$$.deb 2>/dev/null || true; }
trap cleanup EXIT
mkdir -p "$WORK" "$DEB_OUT_DIR" "$STORE_DIR/deb"

sudo -v
echo "[1/3] Fixing horizontal scrollbar thickness (28px -> 5px sleek bar) in hikmah-settings.c..."
python3 - "$SRC_SET/hikmah-settings.c" << 'PY_HSCR'
import re, sys
p = sys.argv[1]
s = open(p).read()

old = (
    '"#hikmah-settings-win scrollbar trough { background-color: transparent; border: none; min-width: 7px; }\\n"\n'
    '        "#hikmah-settings-win scrollbar slider { background-color: %s; border: none; border-radius: 4px; min-width: 5px; min-height: 28px; margin: 1px; }\\n"'
)
new = (
    '"#hikmah-settings-win scrollbar.vertical trough { background-color: transparent; border: none; min-width: 7px; }\\n"\n'
    '        "#hikmah-settings-win scrollbar.horizontal trough { background-color: transparent; border: none; min-height: 7px; }\\n"\n'
    '        "#hikmah-settings-win scrollbar.vertical slider { background-color: %s; border: none; border-radius: 4px; min-width: 5px; min-height: 28px; margin: 1px; }\\n"\n'
    '        "#hikmah-settings-win scrollbar.horizontal slider { background-color: rgba(148,163,184,0.38); border: none; border-radius: 3px; min-width: 28px; min-height: 5px; margin: 1px; }\\n"'
)
if old in s:
    s = s.replace(old, new, 1)
    print("  [OK] Split vertical & horizontal scrollbar CSS cleanly!")
else:
    s2 = re.sub(
        r'#hikmah-settings-win scrollbar slider \{[^}]*min-height: 28px;[^}]*\}',
        '#hikmah-settings-win scrollbar.vertical slider { background-color: %s; border: none; border-radius: 4px; min-width: 5px; min-height: 28px; margin: 1px; }\\n"'
        '\n        "#hikmah-settings-win scrollbar.horizontal slider { background-color: rgba(148,163,184,0.38); border: none; border-radius: 3px; min-width: 28px; min-height: 5px; margin: 1px; }',
        s, count=1
    )
    assert s2 != s, "Scrollbar CSS rule not found!"
    s = s2
    print("  [OK] Updated horizontal scrollbar CSS via fallback!")

open(p, "w").write(s)
PY_HSCR

echo "[2/3] Compiling & installing hikmah-settings v${SET_VER}..."
make -C "$SRC_SET" clean >/dev/null && make -C "$SRC_SET"

SET_BIN="$SRC_SET/hikmah-settings"
OLD_SET_DEB=$(ls -1 "$STORE_DIR"/deb/hikmah-settings_*.deb "$DEB_OUT_DIR"/hikmah-settings_*.deb 2>/dev/null | head -n 1 || true)
if [ -x "$SET_BIN" ] && [ -n "$OLD_SET_DEB" ]; then
    mkdir -p "$WORK/set_deb"
    dpkg-deb -R "$OLD_SET_DEB" "$WORK/set_deb"
    cp -f "$SET_BIN" "$WORK/set_deb/usr/bin/hikmah-settings"
    chmod 755 "$WORK/set_deb/usr/bin/hikmah-settings"
    sed -i "s|^Version:.*|Version: ${SET_VER}|" "$WORK/set_deb/DEBIAN/control"
    rm -f "$DEB_OUT_DIR"/hikmah-settings_*.deb "$STORE_DIR/deb"/hikmah-settings_*.deb
    SET_DEB="$DEB_OUT_DIR/hikmah-settings_${SET_VER}_amd64.deb"
    sudo dpkg-deb --build --root-owner-group "$WORK/set_deb" "$SET_DEB" >/dev/null
    sudo chown "$USER:$USER" "$SET_DEB"
    cp -f "$SET_DEB" "/tmp/hikmah-settings-inst-$$.deb"
    sudo apt-get install -y --reinstall "/tmp/hikmah-settings-inst-$$.deb" >/dev/null
    cp -f "$SET_DEB" "$STORE_DIR/deb/"
else
    sudo cp -f "$SET_BIN" /usr/bin/hikmah-settings
fi

echo "[3/3] Syncing hikmah-settings v${SET_VER} to GitHub..."
if [ -d "$STORE_DIR" ] && [ -x "$SCRIPTS_DIR/store-publish.sh" ]; then
    mkdir -p "$STORE_DIR/apps/hikmah-settings/src" "$WORK/h_set/usr/bin"
    cp -f "$SRC_SET/hikmah-settings.c" "$STORE_DIR/apps/hikmah-settings/src/" 2>/dev/null || true
    cp -f "$SET_BIN" "$WORK/h_set/usr/bin/hikmah-settings"
    bash "$SCRIPTS_DIR/store-publish.sh" "hikmah-settings" "Hikmah Settings" "${SET_VER}" "System" \
        "libgtk-3-0, mugshot" \
        "One UI System Settings (485px Responsive Mode, Sleek Scrollbars, Back Button & Lock-Wallpaper Sync)" \
        "$WORK/h_set" --no-push >/dev/null
fi
if [ -d "$V2_DIR/.git" ]; then
    cd "$V2_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git add -- src/hikmah-settings/hikmah-settings.c scripts/fix-settings-hscroll.sh 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Hikmah Settings v${SET_VER}: Fix Horizontal Scrollbar Thickness (28px -> 5px)"
    git push -u origin main
fi
if [ -d "$STORE_DIR/.git" ]; then
    cd "$STORE_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git add -- deb/hikmah-settings_*.deb pool/hikmah-settings_*.hik apps/hikmah-settings/src/ \
               catalog.json README.md 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Hikmah Settings v${SET_VER} (Sleek Horizontal Scrollbar)"
    git push -u origin main
fi
echo "[DONE] hikmah-settings v${SET_VER} horizontal scrollbar fixed!"
