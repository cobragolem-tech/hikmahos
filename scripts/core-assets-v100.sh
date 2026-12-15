#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
ROOTFS_DIR="$V2_DIR/rootfs"
OVERLAY_DIR="$V2_DIR/overlay"
DEB_OUT_DIR="$V2_DIR/out/debs"
STORE_DIR="$HOME/hikmahstore"
CORE_VER="1.0.0"

WORK="/tmp/hikmah-core-assets-$$"
ST_DEB="$WORK/deb"
cleanup() {
    set +e
    for mp in "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"; do
        mountpoint -q "$mp" 2>/dev/null && sudo umount -lf "$mp" 2>/dev/null || true
    done
    sudo rm -rf "$ROOTFS_DIR/tmp/core-deb" "$WORK" 2>/dev/null || rm -rf "$WORK" 2>/dev/null || true
}
trap cleanup EXIT

sudo -v
mkdir -p "$OVERLAY_DIR/etc/fonts/conf.d" "$OVERLAY_DIR/usr/share/hikmah/core" "$DEB_OUT_DIR" "$STORE_DIR/deb"

# 1. Install Core Emoji, Symbol & Unicode Fonts on Host
echo "[1/5] Installing Core Emoji, Symbol & Unicode Fonts on Host..."
sudo apt-get update -qq

WANT_FONTS=(fonts-noto-color-emoji fonts-dejavu-core fonts-symbola fonts-noto-core fonts-hosny-amiri)
INSTALL_LIST=()
for pkg in "${WANT_FONTS[@]}"; do
    if apt-cache show "$pkg" >/dev/null 2>&1; then
        INSTALL_LIST+=("$pkg")
    else
        echo "  [SKIP] Optional font not in host repo: $pkg"
    fi
done

if [ "${#INSTALL_LIST[@]}" -gt 0 ]; then
    sudo apt-get install -y "${INSTALL_LIST[@]}"
    echo "  [OK] Installed fonts: ${INSTALL_LIST[*]}"
fi

# 2. Write Global Fontconfig Fallback Rule + Core Protected Packages Manifest
echo "[2/5] Writing Global Fontconfig Fallback & Core Protection Manifest..."

cat << 'FC_EOF' > "$OVERLAY_DIR/etc/fonts/conf.d/65-hikmah-emoji-symbols.conf"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
<fontconfig>
  <!-- Hikmah OS 2.0 Global Emoji, Kaomoji & Unicode Symbol Fallback -->
  <alias>
    <family>emoji</family>
    <prefer>
      <family>Noto Color Emoji</family>
    </prefer>
  </alias>

  <alias>
    <family>sans-serif</family>
    <prefer>
      <family>Noto Sans</family>
      <family>DejaVu Sans</family>
    </prefer>
    <default>
      <family>Noto Color Emoji</family>
      <family>Symbola</family>
      <family>Amiri</family>
    </default>
  </alias>

  <alias>
    <family>serif</family>
    <default>
      <family>Noto Color Emoji</family>
      <family>Symbola</family>
      <family>DejaVu Serif</family>
      <family>Amiri</family>
    </default>
  </alias>

  <alias>
    <family>monospace</family>
    <default>
      <family>Noto Color Emoji</family>
      <family>Symbola</family>
      <family>DejaVu Sans Mono</family>
    </default>
  </alias>

  <!-- Append emoji & symbol fallbacks cleanly after primary UI fonts (keeps 0-9, #, * crisp) -->
  <match target="pattern">
    <test name="family" qual="any">
      <string>sans-serif</string>
      <string>serif</string>
      <string>monospace</string>
      <string>Sans</string>
      <string>Ubuntu</string>
      <string>Cantarell</string>
      <string>Inter</string>
      <string>Segoe UI</string>
    </test>
    <edit name="family" mode="append" binding="weak">
      <string>Noto Color Emoji</string>
      <string>Symbola</string>
      <string>DejaVu Sans</string>
      <string>Amiri</string>
    </edit>
  </match>
</fontconfig>
FC_EOF

cat << 'PROT_EOF' > "$OVERLAY_DIR/usr/share/hikmah/core/protected-packages.list"
# Hikmah OS 2.0 Core Protected System Packages (Pre-installed & Unremovable)
hikmah-core-assets
hikmah-taskbar
hikmah-startmenu
hikmah-controlcenter
hikmah-settings
hikmah-snip
hikmah-clipboard
markaz
fonts-noto-color-emoji
fonts-dejavu-core
PROT_EOF

# 3. Build Essential / Protected hikmah-core-assets_1.0.0_all.deb
echo "[3/5] Building Essential Protected Package: hikmah-core-assets_${CORE_VER}_all.deb..."
mkdir -p "$ST_DEB/DEBIAN" "$ST_DEB/etc/fonts/conf.d" "$ST_DEB/usr/share/hikmah/core"
cp -f "$OVERLAY_DIR/etc/fonts/conf.d/65-hikmah-emoji-symbols.conf" "$ST_DEB/etc/fonts/conf.d/"
cp -f "$OVERLAY_DIR/usr/share/hikmah/core/protected-packages.list" "$ST_DEB/usr/share/hikmah/core/"
chmod 644 "$ST_DEB/etc/fonts/conf.d/65-hikmah-emoji-symbols.conf" "$ST_DEB/usr/share/hikmah/core/protected-packages.list"

KB=$(du -sk --exclude=DEBIAN "$ST_DEB" | awk '{print $1}')
cat << CTRL_EOF > "$ST_DEB/DEBIAN/control"
Package: hikmah-core-assets
Version: ${CORE_VER}
Section: metapackages
Priority: required
Essential: yes
Protected: yes
Architecture: all
Installed-Size: ${KB}
Maintainer: Cobra Golem Tech <linux@cobragolem.in>
Depends: fonts-noto-color-emoji, fonts-dejavu-core, fontconfig
Recommends: fonts-symbola, fonts-noto-core, fonts-hosny-amiri
Description: Hikmah OS 2.0 Core Protected Fonts, Emoji/Symbol Fallback & System Protection Manifest
 Pre-installed essential system package providing OS-wide color emoji,
 kaomoji, math, currency and Unicode symbol font fallback rules.
CTRL_EOF

cat << 'POST_EOF' > "$ST_DEB/DEBIAN/postinst"
#!/bin/sh
set -e
fc-cache -f >/dev/null 2>&1 || true
exit 0
POST_EOF
chmod 755 "$ST_DEB/DEBIAN/postinst"

rm -f "$DEB_OUT_DIR"/hikmah-core-assets_*.deb "$STORE_DIR/deb"/hikmah-core-assets_*.deb
CORE_DEB="$DEB_OUT_DIR/hikmah-core-assets_${CORE_VER}_all.deb"
sudo dpkg-deb --build --root-owner-group "$ST_DEB" "$CORE_DEB" >/dev/null
sudo chown "$USER:$USER" "$CORE_DEB"
cp -f "$CORE_DEB" "$STORE_DIR/deb/"

# 4. Install on Host + Bake into OG rootfs (if present)
echo "[4/5] Installing hikmah-core-assets v${CORE_VER} on Host & Refreshing Font Cache..."
sudo apt-get install -y --reinstall "$CORE_DEB"
sudo fc-cache -fv >/dev/null 2>&1 || true

if [ -d "$ROOTFS_DIR/usr" ] && [ -x "$ROOTFS_DIR/usr/bin/dpkg" ]; then
    echo "  [INFO] Baking core fonts & hikmah-core-assets into OG rootfs..."
    sudo mount --bind /dev "$ROOTFS_DIR/dev"
    sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
    sudo mount --bind /proc "$ROOTFS_DIR/proc"
    sudo mount --bind /sys "$ROOTFS_DIR/sys"
    sudo cp -f /etc/resolv.conf "$ROOTFS_DIR/etc/resolv.conf" 2>/dev/null || true
    sudo rm -rf "$ROOTFS_DIR/tmp/core-deb" && sudo mkdir -p "$ROOTFS_DIR/tmp/core-deb"
    sudo cp -f "$CORE_DEB" "$ROOTFS_DIR/tmp/core-deb/"
    sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CH_CORE'
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq 2>/dev/null || true
for fp in fonts-noto-color-emoji fonts-dejavu-core fonts-symbola fonts-noto-core fonts-hosny-amiri; do
    apt-cache show "$fp" >/dev/null 2>&1 && apt-get install -y "$fp" >/dev/null 2>&1 || true
done
dpkg -i --force-overwrite /tmp/core-deb/*.deb 2>/dev/null || true
fc-cache -f >/dev/null 2>&1 || true
CH_CORE
    sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"
    echo "  [OK] Baked into OG rootfs!"
fi

# 5. Verification & GitHub Sync
echo "[5/5] Verifying Core Font Resolution & Essential Lock..."
echo "  Emoji font : $(fc-match emoji 2>/dev/null || echo 'N/A')"
echo "  Symbol font: $(fc-match Symbola 2>/dev/null || echo 'N/A')"
echo "  Rupee/Math : $(fc-match 'sans-serif:charset=20b9' 2>/dev/null || echo 'N/A')"
dpkg-query -W -f='  Package Lock: ${Package} v${Version} | Essential=${Essential} | Protected=${Protected} | Status=${Status}\n' hikmah-core-assets

for REPO in "$STORE_DIR" "$V2_DIR"; do
    if [ -d "$REPO/.git" ]; then
        cd "$REPO"
        git add -A
        git diff --cached --quiet || git commit -m "Hikmah Core Assets v${CORE_VER} (Pre-installed Essential Emoji/Symbol Fonts & Global Fontconfig Fallback)"
        git pull --rebase origin main || true
        git push -u origin main
        echo "  [OK] $(basename "$REPO") -> $(git log -1 --oneline)"
    fi
done

echo "=================================================================="
echo "  STEP 1/4 COMPLETE! Core Fonts & Essential Lock Active."
echo "=================================================================="
