#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
ROOTFS_DIR="$V2_DIR/rootfs"
SRC_CLIP="$V2_DIR/src/hikmah-clipboard"
OVERLAY_DIR="$V2_DIR/overlay"
DEB_OUT_DIR="$V2_DIR/out/debs"
SCRIPTS_DIR="$V2_DIR/scripts"
STORE_DIR="$HOME/hikmahstore"
CLIP_VER="1.0.0"

WORK="/tmp/hikmah-clip-build-$$"
ST_DEB="$WORK/deb"
ST_HIK="$WORK/hik"
cleanup() {
    set +e
    for mp in "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"; do
        mountpoint -q "$mp" 2>/dev/null && sudo umount -lf "$mp" 2>/dev/null || true
    done
    sudo rm -rf "$ROOTFS_DIR/tmp/clip-build" "$ROOTFS_DIR/tmp/clip-deb" "$WORK" 2>/dev/null || rm -rf "$WORK" 2>/dev/null || true
}
trap cleanup EXIT

[ -f "$SRC_CLIP/hikmah-clipboard.h" ] && [ -f "$SRC_CLIP/hc_core.c" ] && [ -f "$SRC_CLIP/hc_ui.c" ] || {
    echo "[ERROR] Pehle Part 1 (clip-p1-core.sh) aur Part 2 (clip-p2-ui.sh) run karo!"; exit 1;
}

# 1. Desktop Entry + XDG Autostart Entry (automatic background daemon at login)
mkdir -p "$OVERLAY_DIR/usr/share/applications" "$OVERLAY_DIR/etc/xdg/autostart" "$DEB_OUT_DIR" "$STORE_DIR/deb"

cat << 'DESK_EOF' > "$OVERLAY_DIR/usr/share/applications/hikmah-clipboard.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=Clipboard History
GenericName=Clipboard Manager
Comment=Windows 11 style Super+V Clipboard History, Image Thumbnails, Pinning & Symbols for Hikmah OS 2.0
Exec=/usr/bin/hikmah-clipboard
Icon=hikmah-clipboard
Terminal=false
Categories=Utility;System;
Keywords=clipboard;history;paste;copy;pin;emoji;symbols;
StartupNotify=false
DESK_EOF

cat << 'AUTO_EOF' > "$OVERLAY_DIR/etc/xdg/autostart/hikmah-clipboard.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=Hikmah Clipboard Daemon
Comment=Background Clipboard History Recorder for Hikmah OS 2.0
Exec=/usr/bin/hikmah-clipboard --daemon
Icon=hikmah-clipboard
Terminal=false
NoDisplay=true
X-GNOME-Autostart-enabled=true
AUTO_EOF

sudo -v

# 2. Compile hikmah-clipboard (Bookworm chroot if libxtst-dev present, else Host)
echo "[1/6] Compiling hikmah-clipboard v${CLIP_VER}..."
BIN_SRC=""
if [ -x "$ROOTFS_DIR/usr/bin/gcc" ] && sudo chroot "$ROOTFS_DIR" pkg-config --exists gtk+-3.0 x11 xtst 2>/dev/null; then
    sudo mount --bind /dev "$ROOTFS_DIR/dev"
    sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
    sudo mount --bind /proc "$ROOTFS_DIR/proc"
    sudo mount --bind /sys "$ROOTFS_DIR/sys"
    sudo rm -rf "$ROOTFS_DIR/tmp/clip-build" && sudo mkdir -p "$ROOTFS_DIR/tmp/clip-build"
    sudo cp -f "$SRC_CLIP"/* "$ROOTFS_DIR/tmp/clip-build/"
    sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CH_C'
cd /tmp/clip-build
make clean >/dev/null && make
install -m 755 hikmah-clipboard /usr/bin/hikmah-clipboard
ln -sf /usr/bin/hikmah-clipboard /usr/bin/clip
CH_C
    sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"
    BIN_SRC="$ROOTFS_DIR/usr/bin/hikmah-clipboard"
    cp -f "$BIN_SRC" "$SRC_CLIP/hikmah-clipboard"
else
    if ! pkg-config --exists gtk+-3.0 x11 xtst 2>/dev/null; then
        echo "  [INFO] Installing build-essential, pkg-config, libgtk-3-dev, libx11-dev, libxtst-dev..."
        sudo apt-get update -qq
        sudo apt-get install -y build-essential pkg-config libgtk-3-dev libx11-dev libxtst-dev
    fi
    make -C "$SRC_CLIP" clean >/dev/null && make -C "$SRC_CLIP"
    BIN_SRC="$SRC_CLIP/hikmah-clipboard"
fi

# 3. Build hikmah-clipboard_1.0.0_amd64.deb + .hik
echo "[2/6] Building hikmah-clipboard_${CLIP_VER}_amd64.deb + .hik..."
mkdir -p "$ST_DEB/DEBIAN" "$ST_DEB/usr/bin" "$ST_DEB/usr/share/applications" "$ST_DEB/etc/xdg/autostart" "$ST_DEB/usr/share/icons/hicolor/scalable/apps"
sudo cp -f "$BIN_SRC" "$ST_DEB/usr/bin/hikmah-clipboard"
ln -sf /usr/bin/hikmah-clipboard "$ST_DEB/usr/bin/clip"
cp -f "$OVERLAY_DIR/usr/share/applications/hikmah-clipboard.desktop" "$ST_DEB/usr/share/applications/"
cp -f "$OVERLAY_DIR/etc/xdg/autostart/hikmah-clipboard.desktop" "$ST_DEB/etc/xdg/autostart/"
cp -f "$SRC_CLIP/hikmah-clipboard.svg" "$ST_DEB/usr/share/icons/hicolor/scalable/apps/hikmah-clipboard.svg"
sudo chmod 755 "$ST_DEB/usr/bin/hikmah-clipboard"
chmod 644 "$ST_DEB/usr/share/applications/hikmah-clipboard.desktop" \
          "$ST_DEB/etc/xdg/autostart/hikmah-clipboard.desktop" \
          "$ST_DEB/usr/share/icons/hicolor/scalable/apps/hikmah-clipboard.svg"

KB=$(du -sk --exclude=DEBIAN "$ST_DEB" | awk '{print $1}')
cat << CTRL_EOF > "$ST_DEB/DEBIAN/control"
Package: hikmah-clipboard
Version: ${CLIP_VER}
Section: utils
Priority: optional
Architecture: amd64
Installed-Size: ${KB}
Maintainer: Cobra Golem Tech <linux@cobragolem.in>
Depends: libgtk-3-0t64 | libgtk-3-0, libx11-6, libxtst6
Description: Clipboard History (hikmah-clipboard v${CLIP_VER}) - Windows 11 style Super+V Clipboard History, Screenshot Thumbnails, Pinning, Auto-Paste & Symbols for Hikmah OS 2.0
CTRL_EOF
printf '#!/bin/sh\nset -e\nupdate-desktop-database /usr/share/applications 2>/dev/null || true\ngtk-update-icon-cache -f /usr/share/icons/hicolor 2>/dev/null || true\nexit 0\n' > "$ST_DEB/DEBIAN/postinst"
chmod 755 "$ST_DEB/DEBIAN/postinst"

rm -f "$DEB_OUT_DIR"/hikmah-clipboard_*.deb "$STORE_DIR/deb"/hikmah-clipboard_*.deb
CLIP_DEB="$DEB_OUT_DIR/hikmah-clipboard_${CLIP_VER}_amd64.deb"
sudo dpkg-deb --build --root-owner-group "$ST_DEB" "$CLIP_DEB" >/dev/null
sudo chown "$USER:$USER" "$CLIP_DEB"

# 4. Install on Host + OG rootfs (if present)
echo "[3/6] Installing hikmah-clipboard v${CLIP_VER} on Host..."
pkill -u "$USER" -x hikmah-clipboard 2>/dev/null || true
rm -f "/tmp/hikmah-clipboard-$(id -u).pid"
sudo apt-get install -y --reinstall "$CLIP_DEB"

if [ -d "$ROOTFS_DIR/usr" ] && [ -x "$ROOTFS_DIR/usr/bin/dpkg" ]; then
    sudo mount --bind /dev "$ROOTFS_DIR/dev"
    sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
    sudo mount --bind /proc "$ROOTFS_DIR/proc"
    sudo mount --bind /sys "$ROOTFS_DIR/sys"
    sudo rm -rf "$ROOTFS_DIR/tmp/clip-deb" && sudo mkdir -p "$ROOTFS_DIR/tmp/clip-deb"
    sudo cp -f "$CLIP_DEB" "$ROOTFS_DIR/tmp/clip-deb/"
    sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CH_I'
dpkg -i --force-overwrite /tmp/clip-deb/*.deb 2>/dev/null || true
update-desktop-database /usr/share/applications /usr/local/share/applications 2>/dev/null || true
CH_I
    sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"
fi

# 5. Bind Super+V Global Shortcut (XFCE) & Launch Background Daemon Live
echo "[4/6] Binding Super+V shortcut & starting background daemon..."
if command -v xfconf-query >/dev/null 2>&1; then
    bind_key() {
        local prop="$1" cmd="$2"
        xfconf-query -c xfce4-keyboard-shortcuts -p "$prop" -n -t string -s "$cmd" 2>/dev/null || \
        xfconf-query -c xfce4-keyboard-shortcuts -p "$prop" -s "$cmd" 2>/dev/null || true
    }
    bind_key "/commands/custom/<Super>v" "/usr/bin/hikmah-clipboard"
    bind_key "/commands/custom/<Super>V" "/usr/bin/hikmah-clipboard"
    echo "  [OK] Bound: Super+V -> /usr/bin/hikmah-clipboard"
fi

nohup env GDK_BACKEND=x11 /usr/bin/hikmah-clipboard --daemon >/tmp/hikmah-clipboard.log 2>&1 </dev/null &
disown
sleep 0.6
if pgrep -u "$USER" -x hikmah-clipboard >/dev/null 2>&1; then
    echo "  [OK] Background daemon running (PID: $(pgrep -u "$USER" -x hikmah-clipboard | head -n 1))"
else
    echo "  [WARN] Daemon auto-start check failed; log:"
    cat /tmp/hikmah-clipboard.log 2>/dev/null || true
fi

# 6. Store Publish & GitHub Sync (including Markaz icon fix from Part 1)
echo "[5/6] Publishing hikmah-clipboard to hikmahstore..."
if [ -d "$STORE_DIR" ]; then
    mkdir -p "$STORE_DIR/deb" "$STORE_DIR/apps/hikmah-clipboard/src"
    cp -f "$CLIP_DEB" "$STORE_DIR/deb/"
    cp -f "$SRC_CLIP"/* "$STORE_DIR/apps/hikmah-clipboard/src/"
    [ -f "$OVERLAY_DIR/usr/share/icons/hicolor/scalable/apps/markaz.svg" ] && [ -d "$STORE_DIR/apps/markaz/src" ] && \
        cp -f "$OVERLAY_DIR/usr/share/icons/hicolor/scalable/apps/markaz.svg" "$STORE_DIR/apps/markaz/src/markaz.svg"

    if [ -x "$SCRIPTS_DIR/store-publish.sh" ]; then
        mkdir -p "$ST_HIK/usr/bin" "$ST_HIK/usr/share/applications" "$ST_HIK/etc/xdg/autostart" "$ST_HIK/usr/share/icons/hicolor/scalable/apps"
        cp -f "$BIN_SRC" "$ST_HIK/usr/bin/hikmah-clipboard"
        ln -sf /usr/bin/hikmah-clipboard "$ST_HIK/usr/bin/clip"
        cp -f "$OVERLAY_DIR/usr/share/applications/hikmah-clipboard.desktop" "$ST_HIK/usr/share/applications/"
        cp -f "$OVERLAY_DIR/etc/xdg/autostart/hikmah-clipboard.desktop" "$ST_HIK/etc/xdg/autostart/"
        cp -f "$SRC_CLIP/hikmah-clipboard.svg" "$ST_HIK/usr/share/icons/hicolor/scalable/apps/hikmah-clipboard.svg"
        bash "$SCRIPTS_DIR/store-publish.sh" "hikmah-clipboard" "Clipboard History" "${CLIP_VER}" "Utility" \
            "libgtk-3-0, libx11-6, libxtst6" "Windows 11 style Super+V Clipboard History, Screenshot Thumbnails, Pinning, Auto-Paste & Symbols" "$ST_HIK" --no-push >/dev/null
    fi
fi

echo "[6/6] Syncing hikmahstore & hikmah-v2 to GitHub..."
for REPO in "$STORE_DIR" "$V2_DIR"; do
    if [ -d "$REPO/.git" ]; then
        cd "$REPO"
        git add -A
        git diff --cached --quiet || git commit -m "Hikmah Clipboard v${CLIP_VER} (Windows 11 Super+V History, Screenshot Thumbnails, Pinning, Terminal-Aware Auto-Paste & Symbols) + Markaz Icon Fix"
        git pull --rebase origin main || true
        git push -u origin main
        echo "  [OK] $(basename "$REPO") -> $(git log -1 --oneline)"
    fi
done

echo "=================================================================="
echo "  HIKMAH CLIPBOARD v${CLIP_VER} LIVE & PUSHED TO GITHUB!"
echo "  Test karo: Kuch text copy karo (Ctrl+C) ya Snip lo -> Super+V dabao!"
echo "=================================================================="
