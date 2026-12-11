#!/usr/bin/env bash
# ==============================================================================
# Hikmah OS 2.0 (Zahida) — Phase 3 Clean Reset:
#   Remove ALL 'Hikmah Files' Branding & Install Clean Stock 'thunar' via APT
# ==============================================================================
# What this script does (~25 seconds):
#   1. Removes ALL 'hikmah-files' binaries, icons, helpers, desktop entries,
#      source files (~/hikmah-v2/src/hikmah-files), and overlay overrides
#   2. Restores 100% genuine stock Debian Thunar via `apt-get install --reinstall`
#      (fixes DBus org.xfce.FileManager service so Desktop icons launch cleanly!)
#   3. Keeps Markaz Terminal + "Open Markaz Here" in Thunar + Native Hikmah Neofetch
#   4. Cleans 'hikmah-files' out of ~/hikmahstore & rebuilds catalog.json/README.md
#   5. Repacks ~/hikmah-v2/out/hikmah-v2-root.img (strict chmod 700 preserved)
#
# Usage:
#   chmod +x ~/Downloads/hikmah-v2-p3-stock-thunar.sh
#   bash ~/Downloads/hikmah-v2-p3-stock-thunar.sh
# ==============================================================================

set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

REAL_USER="${SUDO_USER:-$USER}"
REAL_HOME="$(eval echo "~$REAL_USER")"
V2_DIR="$REAL_HOME/hikmah-v2"
OVERLAY_DIR="$V2_DIR/overlay"
ROOTFS_DIR="$V2_DIR/rootfs"
OUT_DIR="$V2_DIR/out"
SCRIPTS_DIR="$V2_DIR/scripts"
STORE_DIR="$REAL_HOME/hikmahstore"

ROOT_IMG="$OUT_DIR/hikmah-v2-root.img"
BOOT_ISO="$OUT_DIR/hikmah-v2-boot.iso"
MNT_DIR="/tmp/hikmah-v2-stock-thunar-mnt-$$"

cleanup() {
    set +e
    for mp in "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys" "$MNT_DIR"; do
        if mountpoint -q "$mp" 2>/dev/null; then
            sudo umount -lf "$mp" 2>/dev/null || true
        fi
    done
    rmdir "$MNT_DIR" 2>/dev/null || true
}
trap cleanup EXIT

echo "=================================================================="
echo "  Hikmah OS 2.0 (Zahida) — Clean Stock Thunar (Zero Hikmah Files)"
echo "=================================================================="

if [ ! -x "$ROOTFS_DIR/bin/bash" ] || [ ! -f "$BOOT_ISO" ]; then
    echo "[ERROR] Workspace nahi mila ($V2_DIR)."
    exit 1
fi

sudo -v

# ---- 1. Remove ALL 'Hikmah Files' Branding from Tracked Overlay & Src ----
echo "[1/5] Tracked overlay aur src se saari 'Hikmah Files' branding remove kar raha hoon..."
rm -rf "$V2_DIR/src/hikmah-files"
rm -f "$OVERLAY_DIR/usr/share/hikmah/icons/hikmah-files.png" \
      "$OVERLAY_DIR/usr/share/pixmaps/hikmah-files.png" \
      "$OVERLAY_DIR/usr/share/applications/thunar.desktop" \
      "$OVERLAY_DIR/usr/share/xfce4/helpers/hikmah-files.desktop" \
      "$OVERLAY_DIR/etc/hikmah/skel-admin/Desktop/Hikmah-Files.desktop" \
      "$OVERLAY_DIR/etc/hikmah/skel-admin/Desktop/Nemo-ThisPC-Preview.desktop" \
      "$OVERLAY_DIR/etc/hikmah/skel-admin/Desktop/Terminal-Test.desktop" \
      "$SCRIPTS_DIR/p3-hikmah-files.sh" \
      "$SCRIPTS_DIR/p3b-hikmah-files-rebrand.sh"

# Point XFCE FileManager helper cleanly to stock Thunar (keep TerminalEmulator=markaz)
mkdir -p "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/xfce4" \
         "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/gtk-3.0" \
         "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/Thunar" \
         "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/xfce4/xfconf/xfce-perchannel-xml"

cat << 'EOF' > "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/xfce4/helpers.rc"
TerminalEmulator=markaz
FileManager=Thunar
EOF

# Clean stock Thunar defaults (icon view, breadcrumbs, dark-friendly, no broken overrides)
cat << 'EOF' > "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/xfce4/xfconf/xfce-perchannel-xml/thunar.xml"
<?xml version="1.0" encoding="UTF-8"?>
<channel name="thunar" version="1.0">
  <property name="last-view" type="string" value="ThunarIconView"/>
  <property name="last-icon-view-zoom-level" type="string" value="THUNAR_ZOOM_LEVEL_100_PERCENT"/>
  <property name="last-window-width" type="int" value="900"/>
  <property name="last-window-height" type="int" value="560"/>
  <property name="last-side-pane" type="string" value="ThunarShortcutsPane"/>
  <property name="last-location-bar" type="string" value="ThunarLocationButtons"/>
  <property name="last-statusbar-visible" type="bool" value="true"/>
  <property name="last-menubar-visible" type="bool" value="true"/>
  <property name="misc-single-click" type="bool" value="false"/>
  <property name="misc-middle-click-in-tab" type="bool" value="true"/>
</channel>
EOF

# Keep clean sidebar bookmarks
cat << 'EOF' > "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/gtk-3.0/bookmarks"
file:///home/admin/Desktop Desktop
file:///home/admin/Documents Documents
file:///home/admin/Downloads Downloads
file:///home/admin/Pictures Pictures
file:///home/admin/Music Music
EOF

# Keep "Open Markaz Here" right-click action inside Thunar
cat << 'EOF' > "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/Thunar/uca.xml"
<?xml version="1.0" encoding="UTF-8"?>
<actions>
<action>
	<icon>markaz</icon>
	<name>Open Markaz Here</name>
	<submenu></submenu>
	<unique-id>hikmah-open-markaz-here</unique-id>
	<command>/usr/bin/markaz --working-directory %f</command>
	<description>Open Markaz Terminal in this folder</description>
	<range>*</range>
	<patterns>*</patterns>
	<startup-notify/>
	<directories/>
</action>
</actions>
EOF

# Fix hikmah-session to start stock '/usr/bin/thunar --daemon' (never hikmah-files!)
if [ -f "$OVERLAY_DIR/usr/bin/hikmah-session" ]; then
    sed -i 's|/usr/bin/hikmah-files --daemon|/usr/bin/thunar --daemon|g' "$OVERLAY_DIR/usr/bin/hikmah-session"
    if ! grep -q "thunar --daemon" "$OVERLAY_DIR/usr/bin/hikmah-session"; then
        sed -i 's|^xfdesktop --disable-wm-check|/usr/bin/thunar --daemon >/tmp/hikmah-thunar-daemon.log 2>\&1 \&\nsleep 0.3\nxfdesktop --disable-wm-check|' "$OVERLAY_DIR/usr/bin/hikmah-session"
    fi
fi

# ---- 2. Reinstall 100% Genuine Stock Thunar via APT inside RootFS ----
echo "[2/5] RootFS se Hikmah Files hata kar clean stock 'thunar' APT se reinstall kar raha hoon..."

sudo cp -f /etc/resolv.conf "$ROOTFS_DIR/etc/resolv.conf" 2>/dev/null || true
sudo mount --bind /dev "$ROOTFS_DIR/dev"
sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
sudo mount --bind /proc "$ROOTFS_DIR/proc"
sudo mount --bind /sys "$ROOTFS_DIR/sys"

sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CHROOT_THUNAR_CLEAN_EOF'
export DEBIAN_FRONTEND=noninteractive
export LANG=C.UTF-8

# Remove ALL hikmah-files remnants & custom-compiled binary/symlinks
rm -f /usr/bin/hikmah-files \
      /usr/bin/thunar \
      /usr/share/hikmah/icons/hikmah-files.png \
      /usr/share/pixmaps/hikmah-files.png \
      /usr/share/applications/thunar.desktop \
      /usr/share/xfce4/helpers/hikmah-files.desktop \
      /usr/share/dbus-1/services/org.xfce.FileManager.service \
      /usr/share/dbus-1/services/org.xfce.Thunar.FileManager1.service \
      /home/admin/Desktop/Hikmah-Files.desktop \
      /home/admin/Desktop/Nemo-ThisPC-Preview.desktop \
      /home/admin/Desktop/Terminal-Test.desktop

# Ensure Nemo is gone too
apt-get purge -y nemo nemo-data nemo-fileroller 2>/dev/null || true

# Reinstall genuine stock Debian Thunar + libraries + GVFS cleanly via APT
apt-get update -qq
apt-get install --reinstall -y --no-install-recommends \
    thunar \
    thunar-data \
    libthunarx-3-0 \
    gvfs \
    gvfs-backends \
    udisks2

# Verify genuine stock binary & DBus service exist
echo "  [VERIFY] Stock Thunar binary:"
ls -lh /usr/bin/thunar
echo "  [VERIFY] Stock Thunar DBus service:"
cat /usr/share/dbus-1/services/org.xfce.FileManager.service 2>/dev/null || true

if ldd /usr/bin/thunar | grep -q "not found"; then
    echo "[ERROR] Missing shared library for thunar!"
    ldd /usr/bin/thunar
    exit 1
fi

apt-get autoremove -y --purge -qq || true
apt-get clean
rm -rf /var/lib/apt/lists/*
CHROOT_THUNAR_CLEAN_EOF

sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"

# ---- 3. Apply Clean Overlay & Sync Admin Profile (Keep chmod 700!) ----
echo "[3/5] Clean overlay apply & /home/admin permissions (chmod 700) sync kar raha hoon..."
(cd "$OVERLAY_DIR" && tar -cf - .) | (cd "$ROOTFS_DIR" && sudo tar --no-same-owner -xf -)

sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CHROOT_PROF_EOF'
cp -a /etc/hikmah/skel-admin/. /home/admin/
# Copy stock Thunar desktop launcher cleanly to Desktop so user can test double-click!
if [ -f /usr/share/applications/thunar.desktop ]; then
    cp -f /usr/share/applications/thunar.desktop /home/admin/Desktop/Thunar.desktop
    chmod 755 /home/admin/Desktop/Thunar.desktop
fi
chmod 755 /home/admin/Desktop/Markaz.desktop 2>/dev/null || true
chown -R admin:admin /home/admin
chmod 700 /home/admin
update-desktop-database /usr/share/applications 2>/dev/null || true
CHROOT_PROF_EOF

# ---- 4. Clean 'hikmah-files' out of ~/hikmahstore (Keep Only Genuine Custom Apps) ----
echo "[4/5] ~/hikmahstore se 'hikmah-files' remove kar raha hoon (sirf custom apps rahenge)..."
if [ -d "$STORE_DIR/.git" ]; then
    rm -rf "$STORE_DIR/apps/hikmah-files" "$STORE_DIR/pool"/hikmah-files_*.hik
    python3 - "$STORE_DIR" << 'PY_CAT_CLEAN_EOF'
import glob, json, os, sys
from datetime import datetime, timezone

store = sys.argv[1]
apps = []
for p in sorted(glob.glob(os.path.join(store, "apps", "*", "app.json"))):
    with open(p, "r") as f:
        apps.append(json.load(f))

catalog = {
    "store": "Hikmah Store",
    "os": "Hikmah OS 2.0 (Zahida)",
    "repo": "https://github.com/cobragolem-tech/hikmahstore",
    "updated_utc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    "apps": apps,
}
with open(os.path.join(store, "catalog.json"), "w") as f:
    json.dump(catalog, f, indent=2)
    f.write("\n")

lines = [
    "# Hikmah Store",
    "",
    "Official custom app repository for **Hikmah OS 2.0 (Zahida)** (`.hik` packages).",
    "",
    "| App | Package ID | Version | Category | Package File | Size |",
    "| :--- | :--- | :--- | :--- | :--- | :--- |",
]
for a in apps:
    kb = max(1, a.get("size_bytes", 0) // 1024)
    lines.append(f"| **{a['name']}** | `{a['id']}` | `{a['version']}` | {a['category']} | `{a['package']}` | {kb} KB |")
lines.append("")
with open(os.path.join(store, "README.md"), "w") as f:
    f.write("\n".join(lines))
print(f"  [OK] Updated Hikmah Store catalog ({len(apps)} custom app(s) remaining)")
PY_CAT_CLEAN_EOF

    cd "$STORE_DIR"
    git add -A
    if ! git diff --cached --quiet; then
        git commit -m "Remove hikmah-files; keep stock Thunar in OS and custom apps in store" >/dev/null
    fi
fi

# ---- 5. Repack Persistent 2.5 GB Ext4 Root Disk ----
echo "[5/5] Persistent Root Disk ($ROOT_IMG) repack kar raha hoon (~10s)..."
rm -f "$ROOT_IMG"
truncate -s 2560M "$ROOT_IMG"
mkfs.ext4 -q -F -L HIKMAH_ROOT "$ROOT_IMG"

mkdir -p "$MNT_DIR"
sudo mount -o loop "$ROOT_IMG" "$MNT_DIR"
sudo cp -a "$ROOTFS_DIR"/. "$MNT_DIR"/
sync
sudo umount "$MNT_DIR"
rmdir "$MNT_DIR" 2>/dev/null || true

cp -f "$0" "$SCRIPTS_DIR/p3-stock-thunar.sh" 2>/dev/null || true
chmod 755 "$SCRIPTS_DIR/p3-stock-thunar.sh" 2>/dev/null || true
sudo chown -R "$REAL_USER:$REAL_USER" "$OVERLAY_DIR" "$SCRIPTS_DIR" "$OUT_DIR"

echo ""
echo "=================================================================="
echo "  PHASE 3 CLEAN COMPLETE! Stock Thunar Installed (Zero Hikmah Files)."
echo "=================================================================="
echo "  File Mgr  : Stock Thunar (CLI: 'thunar', Right-click: Open Markaz Here)"
echo "  Terminal  : Markaz (Native GTK3/VTE + Hikmah Neofetch intact)"
echo "  Run QEMU  : bash $SCRIPTS_DIR/run-hikmah-v2.sh"
echo "  Git Save  : bash $SCRIPTS_DIR/git-save.sh \"Phase 3 Clean: Stock Thunar\""
echo "  Next      : Phase 4 (Hikmah Panel + 3-Theme Start Menu)"
echo "=================================================================="
