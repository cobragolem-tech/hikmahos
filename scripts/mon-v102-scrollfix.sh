#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
ROOTFS_DIR="$V2_DIR/rootfs"
SRC_MON="$V2_DIR/src/hikmah-monitor"
OVERLAY_DIR="$V2_DIR/overlay"
DEB_OUT_DIR="$V2_DIR/out/debs"
SCRIPTS_DIR="$V2_DIR/scripts"
STORE_DIR="$HOME/hikmahstore"
MON_VER="1.0.2"
ST_DEB="/tmp/hikmah-monitor-deb-$$"
ST_HIK="/tmp/hikmah-monitor-hik-$$"

cleanup() {
    set +e
    for mp in "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"; do
        mountpoint -q "$mp" 2>/dev/null && sudo umount -lf "$mp" 2>/dev/null || true
    done
    sudo rm -rf "$ROOTFS_DIR/tmp/mon-build" "$ROOTFS_DIR/tmp/mon-deb" "$ST_DEB" "$ST_HIK" 2>/dev/null || true
}
trap cleanup EXIT

[ -f "$SRC_MON/hikmah-monitor.h" ] && [ -f "$SRC_MON/hm_ui.c" ] || {
    echo "[ERROR] $SRC_MON files nahi mile!"; exit 1;
}

python3 - "$SRC_MON" "$MON_VER" << 'PY_SCROLL_FIX'
import os, re, sys

d, ver = sys.argv[1], sys.argv[2]
hp = os.path.join(d, "hikmah-monitor.h")
up = os.path.join(d, "hm_ui.c")

h = open(hp).read()
h = re.sub(r'#define HM_VER\s+"[^"]+"', f'#define HM_VER            "{ver}"', h, count=1)
open(hp, "w").write(h)

u = open(up).read()

old_sb_css = (
    '        "scrollbar { background-color: transparent; border: none; }\\n"\n'
    '        "scrollbar trough { background-color: transparent; border: none; min-width: 8px; min-height: 8px; }\\n"\n'
    '        "scrollbar slider { background-color: rgba(140,148,165,0.30); border-radius: 999px; min-width: 6px; min-height: 36px; margin: 2px; border: none; }\\n"\n'
    '        "scrollbar slider:hover { background-color: rgba(140,148,165,0.55); }\\n"'
)

new_sb_css = (
    '        "scrollbar { background-color: transparent; border: none; }\\n"\n'
    '        "scrollbar trough { background-color: transparent; border: none; }\\n"\n'
    '        "scrollbar.vertical trough { min-width: 10px; }\\n"\n'
    '        "scrollbar.horizontal trough { min-height: 10px; }\\n"\n'
    '        "scrollbar.vertical slider { background-color: rgba(140,148,165,0.32); border-radius: 999px; min-width: 6px; min-height: 36px; margin: 2px; border: none; }\\n"\n'
    '        "scrollbar.horizontal slider { background-color: rgba(140,148,165,0.32); border-radius: 999px; min-width: 36px; min-height: 6px; margin: 2px; border: none; }\\n"\n'
    '        "scrollbar slider:hover { background-color: rgba(140,148,165,0.58); }\\n"\n'
    '        "scrollbar slider:active { background-color: rgba(140,148,165,0.78); }\\n"\n'
    '        "scrolledwindow junction { background-color: transparent; border: none; }\\n"'
)

assert old_sb_css in u, "scrollbar CSS block not found in hm_ui.c!"
u = u.replace(old_sb_css, new_sb_css, 1)
open(up, "w").write(u)
print("[OK] Patched hm_ui.c -> v" + ver + " (Slim 6px Horizontal/Vertical Scrollbars + Clean Corner Junction)")
PY_SCROLL_FIX

sudo -v
mkdir -p "$DEB_OUT_DIR"

echo "[1/4] Bookworm chroot mein hikmah-monitor v${MON_VER} compile kar raha hoon..."
BIN_SRC=""
if [ -x "$ROOTFS_DIR/usr/bin/gcc" ]; then
    sudo mount --bind /dev "$ROOTFS_DIR/dev"
    sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
    sudo mount --bind /proc "$ROOTFS_DIR/proc"
    sudo mount --bind /sys "$ROOTFS_DIR/sys"
    sudo rm -rf "$ROOTFS_DIR/tmp/mon-build" && sudo mkdir -p "$ROOTFS_DIR/tmp/mon-build"
    sudo cp -f "$SRC_MON"/* "$ROOTFS_DIR/tmp/mon-build/"
    sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CH_M'
cd /tmp/mon-build
make clean >/dev/null && make
install -m 755 hikmah-monitor /usr/bin/hikmah-monitor
ln -sf /usr/bin/hikmah-monitor /usr/bin/taskmgr
CH_M
    sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"
    BIN_SRC="$ROOTFS_DIR/usr/bin/hikmah-monitor"
else
    make -C "$SRC_MON" clean >/dev/null && make -C "$SRC_MON"
    BIN_SRC="$SRC_MON/hikmah-monitor"
fi

echo "[2/4] hikmah-monitor_${MON_VER}_amd64.deb + .hik build..."
mkdir -p "$ST_DEB/DEBIAN" "$ST_DEB/usr/bin" "$ST_DEB/usr/share/applications" "$ST_DEB/usr/share/icons/hicolor/scalable/apps"
sudo cp -f "$BIN_SRC" "$ST_DEB/usr/bin/hikmah-monitor"
ln -sf /usr/bin/hikmah-monitor "$ST_DEB/usr/bin/taskmgr"
cp -f "$OVERLAY_DIR/usr/share/applications/hikmah-monitor.desktop" "$ST_DEB/usr/share/applications/"
cp -f "$SRC_MON/hikmah-monitor.svg" "$ST_DEB/usr/share/icons/hicolor/scalable/apps/hikmah-monitor.svg"
sudo chmod 755 "$ST_DEB/usr/bin/hikmah-monitor"
chmod 644 "$ST_DEB/usr/share/applications/hikmah-monitor.desktop" "$ST_DEB/usr/share/icons/hicolor/scalable/apps/hikmah-monitor.svg"

KB=$(du -sk "$ST_DEB" | awk '{print $1}')
cat << CTRL_EOF > "$ST_DEB/DEBIAN/control"
Package: hikmah-monitor
Version: ${MON_VER}
Section: utils
Priority: optional
Architecture: amd64
Installed-Size: ${KB}
Maintainer: Cobra Golem Tech <linux@cobragolem.in>
Depends: libgtk-3-0t64 | libgtk-3-0, libx11-6
Description: Task Manager (hikmah-monitor v${MON_VER}) - Windows 11 style Process, Performance, Startup & Services Monitor for Hikmah OS 2.0
CTRL_EOF
printf '#!/bin/sh\nset -e\nupdate-desktop-database /usr/share/applications 2>/dev/null || true\ngtk-update-icon-cache -f /usr/share/icons/hicolor 2>/dev/null || true\nexit 0\n' > "$ST_DEB/DEBIAN/postinst"
chmod 755 "$ST_DEB/DEBIAN/postinst"

rm -f "$DEB_OUT_DIR"/hikmah-monitor_*.deb "$STORE_DIR/deb"/hikmah-monitor_*.deb
MON_DEB="$DEB_OUT_DIR/hikmah-monitor_${MON_VER}_amd64.deb"
sudo dpkg-deb --build --root-owner-group "$ST_DEB" "$MON_DEB" >/dev/null
sudo chown "$USER:$USER" "$MON_DEB"

echo "[3/4] Host Debian + OG Hikmah OS (rootfs) install..."
pkill -u "$USER" -x hikmah-monitor 2>/dev/null || true
sudo apt-get install -y --reinstall "$MON_DEB"

if [ -d "$ROOTFS_DIR/usr" ]; then
    sudo mount --bind /dev "$ROOTFS_DIR/dev"
    sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
    sudo mount --bind /proc "$ROOTFS_DIR/proc"
    sudo mount --bind /sys "$ROOTFS_DIR/sys"
    sudo rm -rf "$ROOTFS_DIR/tmp/mon-deb" && sudo mkdir -p "$ROOTFS_DIR/tmp/mon-deb"
    sudo cp -f "$MON_DEB" "$ROOTFS_DIR/tmp/mon-deb/"
    sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CH_I'
dpkg -i --force-overwrite /tmp/mon-deb/*.deb
update-desktop-database /usr/share/applications /usr/local/share/applications 2>/dev/null || true
CH_I
    sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"
fi

echo "[4/4] hikmahstore & hikmah-v2 GitHub sync..."
if [ -d "$STORE_DIR" ]; then
    mkdir -p "$STORE_DIR/deb" "$STORE_DIR/apps/hikmah-monitor/src"
    cp -f "$MON_DEB" "$STORE_DIR/deb/"
    cp -f "$SRC_MON"/* "$STORE_DIR/apps/hikmah-monitor/src/"
    if [ -x "$SCRIPTS_DIR/store-publish.sh" ]; then
        mkdir -p "$ST_HIK/usr/bin" "$ST_HIK/usr/share/applications" "$ST_HIK/usr/share/icons/hicolor/scalable/apps"
        cp -f "$BIN_SRC" "$ST_HIK/usr/bin/hikmah-monitor"
        ln -sf /usr/bin/hikmah-monitor "$ST_HIK/usr/bin/taskmgr"
        cp -f "$OVERLAY_DIR/usr/share/applications/hikmah-monitor.desktop" "$ST_HIK/usr/share/applications/"
        cp -f "$SRC_MON/hikmah-monitor.svg" "$ST_HIK/usr/share/icons/hicolor/scalable/apps/hikmah-monitor.svg"
        bash "$SCRIPTS_DIR/store-publish.sh" "hikmah-monitor" "Task Manager" "${MON_VER}" "System" \
            "libgtk-3-0, libx11-6" "Windows 11 style Process, Performance, Startup & Services Monitor for Hikmah OS 2.0" "$ST_HIK" --no-push >/dev/null
    fi
fi

for REPO in "$STORE_DIR" "$V2_DIR"; do
    if [ -d "$REPO/.git" ]; then
        cd "$REPO"
        git add -A
        git diff --cached --quiet || git commit -m "Hikmah Task Manager v${MON_VER} (Fix Thick Horizontal Scrollbar & Bottom-Right Junction Artifact)"
        git pull --rebase origin main || true
        git push -u origin main
        echo "  [OK] $(basename "$REPO") -> $(git log -1 --oneline)"
    fi
done

echo "=================================================================="
echo "  HIKMAH TASK MANAGER v${MON_VER} SCROLLBAR FIXED!  Run: taskmgr"
echo "=================================================================="
