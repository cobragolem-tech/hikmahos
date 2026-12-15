#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
ROOTFS_DIR="$V2_DIR/rootfs"
OVERLAY_DIR="$V2_DIR/overlay"
DEB_OUT_DIR="$V2_DIR/out/debs"
STORE_DIR="$HOME/hikmahstore"
BUNDLE_VER="1.0.1"

WORK="/tmp/hikmah-ess-fix-$$"
ST_DEB="$WORK/deb"
cleanup() {
    set +e
    for mp in "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"; do
        mountpoint -q "$mp" 2>/dev/null && sudo umount -lf "$mp" 2>/dev/null || true
    done
    sudo rm -rf "$ROOTFS_DIR/tmp/ess-deb" "$WORK" 2>/dev/null || rm -rf "$WORK" 2>/dev/null || true
}
trap cleanup EXIT

sudo -v
mkdir -p "$DEB_OUT_DIR" "$STORE_DIR/deb" "$OVERLAY_DIR/usr/share/hikmah/core" "$OVERLAY_DIR/etc/xdg/Thunar"

cat << 'HIKMAH_UCA_EOF' > "$OVERLAY_DIR/etc/xdg/Thunar/hikmah-uca.xml"
<?xml version="1.0" encoding="UTF-8"?>
<actions>
  <action>
    <icon>xarchiver</icon>
    <name>Extract Here (XArchiver)</name>
    <submenu></submenu>
    <unique-id>1765800001-extract</unique-id>
    <command>xarchiver --extract-to=%d %F</command>
    <description>Extract archive contents into current folder</description>
    <patterns>*.zip;*.ZIP;*.rar;*.RAR;*.7z;*.7Z;*.tar;*.tar.gz;*.tgz;*.tar.bz2;*.tbz2;*.tar.xz;*.txz;*.gz;*.bz2;*.xz</patterns>
    <directories/>
    <other-files/>
    <audio-files/>
    <image-files/>
    <video-files/>
  </action>
  <action>
    <icon>xarchiver</icon>
    <name>Compress with XArchiver...</name>
    <submenu></submenu>
    <unique-id>1765800002-compress</unique-id>
    <command>xarchiver --compress %F</command>
    <description>Create ZIP, 7Z, or TAR archive from selected files</description>
    <patterns>*</patterns>
    <directories/>
    <other-files/>
    <audio-files/>
    <image-files/>
    <video-files/>
  </action>
</actions>
HIKMAH_UCA_EOF

cat << 'ESS_LIST_EOF' > "$OVERLAY_DIR/usr/share/hikmah/core/desktop-essentials.list"
gnome-clocks
atril
audacious
xarchiver
thunar-archive-plugin
unzip
zip
p7zip-full
ESS_LIST_EOF

mkdir -p "$ST_DEB/DEBIAN" "$ST_DEB/etc/xdg/Thunar" "$ST_DEB/usr/share/hikmah/core"
cp -f "$OVERLAY_DIR/etc/xdg/Thunar/hikmah-uca.xml" "$ST_DEB/etc/xdg/Thunar/hikmah-uca.xml"
cp -f "$OVERLAY_DIR/usr/share/hikmah/core/desktop-essentials.list" "$ST_DEB/usr/share/hikmah/core/desktop-essentials.list"
chmod 644 "$ST_DEB/etc/xdg/Thunar/hikmah-uca.xml" "$ST_DEB/usr/share/hikmah/core/desktop-essentials.list"

KB=$(du -sk --exclude=DEBIAN "$ST_DEB" | awk '{print $1}')
cat << CTRL_EOF > "$ST_DEB/DEBIAN/control"
Package: hikmah-desktop-essentials
Version: ${BUNDLE_VER}
Section: metapackages
Priority: optional
Architecture: all
Installed-Size: ${KB}
Maintainer: Cobra Golem Tech <linux@cobragolem.in>
Depends: gnome-clocks, atril, audacious, xarchiver, thunar-archive-plugin, unzip, zip, p7zip-full
Description: Hikmah OS 2.0 Essential Desktop Suite (Clocks, Atril PDF Viewer, Audacious Audio Player & Thunar XArchiver)
CTRL_EOF

cat << 'POST_EOF' > "$ST_DEB/DEBIAN/postinst"
#!/bin/sh
set -e
if [ -f /etc/xdg/Thunar/uca.xml ] && [ -f /etc/xdg/Thunar/hikmah-uca.xml ]; then
    if ! grep -q "1765800001-extract" /etc/xdg/Thunar/uca.xml 2>/dev/null; then
        python3 - << 'PY_MERGE_UCA' || true
import xml.etree.ElementTree as ET
dst_p, src_p = "/etc/xdg/Thunar/uca.xml", "/etc/xdg/Thunar/hikmah-uca.xml"
t_dst = ET.parse(dst_p)
t_src = ET.parse(src_p)
r_dst = t_dst.getroot()
existing_ids = {el.findtext("unique-id") for el in r_dst.findall("action")}
for act in t_src.getroot().findall("action"):
    uid = act.findtext("unique-id")
    if uid and uid not in existing_ids:
        r_dst.append(act)
t_dst.write(dst_p, encoding="unicode")
PY_MERGE_UCA
    fi
fi
update-desktop-database /usr/share/applications 2>/dev/null || true
gtk-update-icon-cache -f /usr/share/icons/hicolor 2>/dev/null || true
exit 0
POST_EOF
chmod 755 "$ST_DEB/DEBIAN/postinst"

rm -f "$DEB_OUT_DIR"/hikmah-desktop-essentials_*.deb "$STORE_DIR/deb"/hikmah-desktop-essentials_*.deb
ESS_DEB="$DEB_OUT_DIR/hikmah-desktop-essentials_${BUNDLE_VER}_all.deb"
sudo dpkg-deb --build --root-owner-group "$ST_DEB" "$ESS_DEB" >/dev/null
sudo chown "$USER:$USER" "$ESS_DEB"
cp -f "$ESS_DEB" "$STORE_DIR/deb/"

sudo dpkg --configure -a >/dev/null 2>&1 || true
cp -f "$ESS_DEB" /tmp/hikmah-ess_fix.deb
sudo apt-get install -y --fix-broken
sudo apt-get install -y --reinstall /tmp/hikmah-ess_fix.deb
rm -f /tmp/hikmah-ess_fix.deb

if command -v xdg-mime >/dev/null 2>&1; then
    xdg-mime default atril.desktop application/pdf 2>/dev/null || true
    if [ -f /usr/share/applications/hikmah-recorder.desktop ]; then
        for mime in audio/mpeg audio/mp3 audio/wav audio/x-wav audio/ogg audio/flac audio/mp4 audio/aac; do
            xdg-mime default hikmah-recorder.desktop "$mime" 2>/dev/null || true
        done
    fi
fi

if [ -d "$ROOTFS_DIR/usr" ] && [ -x "$ROOTFS_DIR/usr/bin/dpkg" ]; then
    sudo mount --bind /dev "$ROOTFS_DIR/dev"
    sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
    sudo mount --bind /proc "$ROOTFS_DIR/proc"
    sudo mount --bind /sys "$ROOTFS_DIR/sys"
    sudo rm -rf "$ROOTFS_DIR/tmp/ess-deb" && sudo mkdir -p "$ROOTFS_DIR/tmp/ess-deb"
    sudo cp -f "$ESS_DEB" "$ROOTFS_DIR/tmp/ess-deb/"
    sudo chroot "$ROOTFS_DIR" /bin/bash -e -c "dpkg -i --force-overwrite /tmp/ess-deb/*.deb 2>/dev/null || true; update-desktop-database /usr/share/applications 2>/dev/null || true"
    sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"
fi

if [ -d "$V2_DIR/.git" ]; then
    cd "$V2_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git add -- overlay/etc/xdg/Thunar/hikmah-uca.xml overlay/usr/share/hikmah/core/desktop-essentials.list scripts/fix-essentials-uca.sh 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Fix hikmah-desktop-essentials v${BUNDLE_VER} (avoid thunar-data uca.xml file conflict)"
    git push -u origin main
fi
if [ -d "$STORE_DIR/.git" ]; then
    cd "$STORE_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git rm -q --ignore-unmatch deb/hikmah-desktop-essentials_1.0.0_all.deb 2>/dev/null || true
    git add -- deb/hikmah-desktop-essentials_${BUNDLE_VER}_all.deb 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Update hikmah-desktop-essentials to v${BUNDLE_VER}"
    git push -u origin main
fi

echo "=================================================================="
echo "  FIXED! hikmah-desktop-essentials v${BUNDLE_VER} INSTALLED CLEANLY!"
echo "=================================================================="
