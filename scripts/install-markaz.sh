#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
STORE_DIR="$HOME/hikmahstore"
HIK_FILE="$STORE_DIR/pool/markaz_2.0.0_amd64.hik"
SRC_DIR="$V2_DIR/src/markaz"
BANNER_SRC="$V2_DIR/overlay/etc/hikmah/markaz-banner.sh"
DEB_OUT_DIR="$V2_DIR/out/debs"
VER="2.0.0"

WORK="/tmp/markaz-pack-$$"
ST_DEB="$WORK/deb"
EXT_DIR="$WORK/ext"
trap 'sudo rm -rf "$WORK" 2>/dev/null || rm -rf "$WORK" 2>/dev/null || true' EXIT
mkdir -p "$ST_DEB/DEBIAN" "$ST_DEB/usr/bin" "$ST_DEB/usr/share/applications" "$ST_DEB/usr/share/icons/hicolor/scalable/apps" "$EXT_DIR" "$DEB_OUT_DIR" "$STORE_DIR/deb"

echo "=== 1. Extracting Markaz from .hik package (including nested payload tarballs) ==="
BIN_FOUND=""
if [ -f "$HIK_FILE" ]; then
    tar -xf "$HIK_FILE" -C "$EXT_DIR" 2>/dev/null || unzip -q "$HIK_FILE" -d "$EXT_DIR" 2>/dev/null || true
    while IFS= read -r inner_tar; do
        [ -n "$inner_tar" ] && tar -xf "$inner_tar" -C "$EXT_DIR" 2>/dev/null || true
    done < <(find "$EXT_DIR" -maxdepth 2 -type f \( -name "*.tar" -o -name "*.tar.gz" -o -name "*.tgz" -o -name "*.tar.xz" -o -name "*.tar.zst" \) 2>/dev/null)

    for sub in "$EXT_DIR" "$EXT_DIR/files" "$EXT_DIR/payload" "$EXT_DIR/data"; do
        [ -d "$sub/usr" ] && cp -a "$sub/usr/." "$ST_DEB/usr/"
        [ -d "$sub/etc" ] && { mkdir -p "$ST_DEB/etc"; cp -a "$sub/etc/." "$ST_DEB/etc/"; }
    done
    if [ -f "$ST_DEB/usr/bin/markaz" ]; then
        BIN_FOUND="$ST_DEB/usr/bin/markaz"
        echo "  [OK] Binary extracted from .hik: $BIN_FOUND"
    else
        ALT_BIN=$(find "$EXT_DIR" -type f -name "markaz" 2>/dev/null | head -n 1 || true)
        if [ -n "$ALT_BIN" ]; then
            cp -f "$ALT_BIN" "$ST_DEB/usr/bin/markaz"
            BIN_FOUND="$ST_DEB/usr/bin/markaz"
            echo "  [OK] Binary located in .hik: $ALT_BIN"
        fi
    fi
fi

# Fallback: auto-install GTK3 + VTE dev headers & compile markaz.c
if [ -z "$BIN_FOUND" ] && [ -f "$SRC_DIR/markaz.c" ]; then
    echo "=== 1b. Binary .hik mein nahi mili, dev packages check karke markaz.c compile kar raha hoon ==="
    if ! pkg-config --exists gtk+-3.0 vte-2.91 2>/dev/null; then
        echo "  [INFO] Installing build-essential, pkg-config, libgtk-3-dev, libvte-2.91-dev..."
        sudo apt-get update -qq
        sudo apt-get install -y build-essential pkg-config libgtk-3-dev libvte-2.91-dev
    fi
    if [ -f "$SRC_DIR/Makefile" ]; then
        make -C "$SRC_DIR" clean >/dev/null 2>&1 || true
        make -C "$SRC_DIR"
        cp -f "$SRC_DIR/markaz" "$ST_DEB/usr/bin/markaz"
    else
        gcc -O2 -Wall -Wextra -Wno-deprecated-declarations "$SRC_DIR/markaz.c" -o "$ST_DEB/usr/bin/markaz" $(pkg-config --cflags --libs gtk+-3.0 vte-2.91) -lm
    fi
    BIN_FOUND="$ST_DEB/usr/bin/markaz"
fi

[ -n "$BIN_FOUND" ] && [ -f "$ST_DEB/usr/bin/markaz" ] || { echo "[ERROR] Markaz binary nahi ban saki!"; exit 1; }
chmod 755 "$ST_DEB/usr/bin/markaz"

if [ -f "$BANNER_SRC" ]; then
    mkdir -p "$ST_DEB/etc/hikmah"
    cp -f "$BANNER_SRC" "$ST_DEB/etc/hikmah/markaz-banner.sh"
    chmod 755 "$ST_DEB/etc/hikmah/markaz-banner.sh"
fi

if [ ! -f "$ST_DEB/usr/share/applications/markaz.desktop" ]; then
    cat << 'DESK_EOF' > "$ST_DEB/usr/share/applications/markaz.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=Markaz Terminal
GenericName=Terminal Emulator
Comment=Hikmah OS 2.0 Native Terminal
Exec=/usr/bin/markaz
Icon=utilities-terminal
Terminal=false
Categories=System;TerminalEmulator;Utility;
StartupNotify=true
DESK_EOF
fi
chmod 644 "$ST_DEB/usr/share/applications/"*.desktop 2>/dev/null || true

DEPS="libgtk-3-0t64 | libgtk-3-0"
if ldd "$ST_DEB/usr/bin/markaz" 2>/dev/null | grep -q "libvte-2.91"; then
    DEPS="${DEPS}, libvte-2.91-0t64 | libvte-2.91-0"
fi

echo "=== 2. Building markaz_${VER}_amd64.deb (Depends: ${DEPS}) ==="
KB=$(du -sk --exclude=DEBIAN "$ST_DEB" | awk '{print $1}')
cat << CTRL_EOF > "$ST_DEB/DEBIAN/control"
Package: markaz
Version: ${VER}
Section: utils
Priority: optional
Architecture: amd64
Installed-Size: ${KB}
Maintainer: Cobra Golem Tech <linux@cobragolem.in>
Depends: ${DEPS}
Description: Markaz Terminal (v${VER}) - Custom Native Terminal for Hikmah OS 2.0
CTRL_EOF

printf '#!/bin/sh\nset -e\nupdate-desktop-database /usr/share/applications 2>/dev/null || true\ngtk-update-icon-cache -f /usr/share/icons/hicolor 2>/dev/null || true\nexit 0\n' > "$ST_DEB/DEBIAN/postinst"
chmod 755 "$ST_DEB/DEBIAN/postinst"

OUT_DEB="$DEB_OUT_DIR/markaz_${VER}_amd64.deb"
rm -f "$DEB_OUT_DIR"/markaz_*.deb "$STORE_DIR/deb"/markaz_*.deb
sudo dpkg-deb --build --root-owner-group "$ST_DEB" "$OUT_DEB" >/dev/null
sudo chown "$USER:$USER" "$OUT_DEB"
cp -f "$OUT_DEB" "$STORE_DIR/deb/"
echo "  [OK] Built & copied: $STORE_DIR/deb/markaz_${VER}_amd64.deb"

echo "=== 3. Installing Markaz on Host PC ==="
sudo apt-get install -y --reinstall "$OUT_DEB"

echo "=== 4. Verification ==="
which markaz
if ldd /usr/bin/markaz 2>/dev/null | grep -q "not found"; then
    echo "[WARN] Missing shared libraries detected:"
    ldd /usr/bin/markaz | grep "not found"
    exit 1
else
    echo "[OK] Markaz Terminal v${VER} ready! Run: markaz"
fi
