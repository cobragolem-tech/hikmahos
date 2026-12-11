#!/usr/bin/env bash
# ==============================================================================
# Hikmah OS 2.0 (Zahida) — Phase 1, Step 3 (Cleanup, Theme Strip & APT Fix)
# ==============================================================================
# What Phase 1 Step 3 fixes & locks (~30-60 seconds):
#   1. Fixes ALL apt update / apt upgrade terminal warnings:
#        - Installs whiptail (fixes debconf Dialog/Readline errors)
#        - Installs apt-utils, zstd (fixes "No zstd, using gzip")
#        - Installs firmware-realtek (eliminates all 20 rtl_nic missing firmware warnings)
#        - Generates clean C.UTF-8 / en_US.UTF-8 locale (no perl locale warnings)
#        - Runs full apt-get upgrade inside rootfs & auto-syncs vmlinuz + initramfs modules
#   2. Strips ALL extra Window Manager & Appearance themes/icons:
#        - Purges arc-theme & papirus-icon-theme completely
#        - Removes extra xfwm4 themes (Daloa, Kokodi, Moheli, Default-hdpi, Default-xhdpi)
#          leaving ONLY "Default" in Window Manager!
#        - Sets clean built-in GTK3 "Adwaita" (dark-mode preferred) + minimal system
#          "Adwaita" fallback icons (zero third-party packs — ready for Hikmah's own!)
#   3. Repacks synced hikmah-v2-root.img & hikmah-v2-boot.iso (preserves chmod 700)
#
# Usage (normal user; script prompts for sudo only where needed):
#   chmod +x ~/Downloads/hikmah-v2-p1-s3-cleanup.sh
#   bash ~/Downloads/hikmah-v2-p1-s3-cleanup.sh
# ==============================================================================

set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

REAL_USER="${SUDO_USER:-$USER}"
REAL_HOME="$(eval echo "~$REAL_USER")"
V2_DIR="$REAL_HOME/hikmah-v2"
OVERLAY_DIR="$V2_DIR/overlay"
ROOTFS_DIR="$V2_DIR/rootfs"
INITRAMFS_DIR="$V2_DIR/build/initramfs"
LIMINE_DIR="$V2_DIR/build/limine"
ISO_DIR="$V2_DIR/iso"
OUT_DIR="$V2_DIR/out"
SCRIPTS_DIR="$V2_DIR/scripts"

ROOT_IMG="$OUT_DIR/hikmah-v2-root.img"
BOOT_ISO="$OUT_DIR/hikmah-v2-boot.iso"
MNT_DIR="/tmp/hikmah-v2-p1s3-mnt-$$"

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
echo "  Hikmah OS 2.0 (Zahida) — Phase 1, Step 3: Cleanup & APT Fix"
echo "=================================================================="

if [ ! -x "$ROOTFS_DIR/bin/bash" ] || [ ! -x "$LIMINE_DIR/limine" ]; then
    echo "[ERROR] Phase 1 Step 1/2 workspace nahi mila ($V2_DIR)."
    exit 1
fi

sudo -v

# ---- 1. Fix APT/debconf/zstd/firmware + Strip Extra Themes & Icon Packs ----
echo "[1/5] APT warnings fix kar raha hoon & extra themes/icons remove kar raha hoon..."

sudo cp -f /etc/resolv.conf "$ROOTFS_DIR/etc/resolv.conf" 2>/dev/null || true
sudo mount --bind /dev "$ROOTFS_DIR/dev"
sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
sudo mount --bind /proc "$ROOTFS_DIR/proc"
sudo mount --bind /sys "$ROOTFS_DIR/sys"

sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CHROOT_CLEAN_EOF'
export DEBIAN_FRONTEND=noninteractive
export LANG=C.UTF-8

# 1A. Install clean CLI/APT helpers & Realtek firmware to silence ALL apt upgrade warnings
apt-get update -qq
apt-get install -y --no-install-recommends \
    whiptail \
    apt-utils \
    zstd \
    firmware-realtek

# 1B. Purge third-party theme & icon packs
apt-get purge -y arc-theme papirus-icon-theme 2>/dev/null || true
apt-get autoremove -y --purge -qq || true

# 1C. Upgrade base packages cleanly so rootfs & kernel stay up to date
apt-get upgrade -y

# 1D. Strip ALL extra xfwm4 themes — keep ONLY "Default"!
for t in Daloa Kokodi Moheli Default-hdpi Default-xhdpi Arc Arc-Dark Arc-Darker Arc-Lighter; do
    rm -rf "/usr/share/themes/$t"
done
# Also remove any stray xfwm4 sub-themes inside other theme dirs except Default
for d in /usr/share/themes/*; do
    [ -d "$d" ] || continue
    base="$(basename "$d")"
    if [ "$base" != "Default" ] && [ -d "$d/xfwm4" ]; then
        rm -rf "$d/xfwm4"
    fi
done

# 1E. Ensure clean C.UTF-8 / en_US.UTF-8 locale so perl/debconf never complain
sed -i 's/^# *en_US.UTF-8/en_US.UTF-8/' /etc/locale.gen 2>/dev/null || true
locale-gen >/dev/null 2>&1 || true

apt-get clean
rm -rf /var/lib/apt/lists/*
CHROOT_CLEAN_EOF

sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"
echo "  [OK] APT warnings fixed & only 'Default' WM theme retained."

# ---- 2. Update Tracked Overlay Configs (Default WM + Built-in Adwaita Dark GTK) ----
echo "[2/5] Tracked overlay configs update kar raha hoon (WM=Default, GTK=Adwaita Dark)..."
mkdir -p "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/gtk-3.0" \
         "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/xfce4/xfconf/xfce-perchannel-xml" \
         "$OVERLAY_DIR/etc/default"

cat << 'EOF' > "$OVERLAY_DIR/etc/default/locale"
LANG=C.UTF-8
EOF

cat << 'EOF' > "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/gtk-3.0/settings.ini"
[Settings]
gtk-theme-name=Adwaita
gtk-icon-theme-name=Adwaita
gtk-font-name=DejaVu Sans 10
gtk-application-prefer-dark-theme=1
gtk-cursor-theme-size=24
EOF

cat << 'EOF' > "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/xfce4/xfconf/xfce-perchannel-xml/xfwm4.xml"
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfwm4" version="1.0">
  <property name="general" type="empty">
    <property name="theme" type="string" value="Default"/>
    <property name="title_font" type="string" value="DejaVu Sans Bold 9"/>
    <property name="button_layout" type="string" value="O|HMC"/>
    <property name="snap_to_border" type="bool" value="true"/>
    <property name="snap_to_windows" type="bool" value="true"/>
    <property name="snap_width" type="int" value="12"/>
    <property name="tile_on_move" type="bool" value="true"/>
    <property name="use_compositing" type="bool" value="false"/>
    <property name="workspace_count" type="int" value="1"/>
  </property>
</channel>
EOF

cat << 'EOF' > "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/xfce4/xfconf/xfce-perchannel-xml/xsettings.xml"
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xsettings" version="1.0">
  <property name="Net" type="empty">
    <property name="ThemeName" type="string" value="Adwaita"/>
    <property name="IconThemeName" type="string" value="Adwaita"/>
  </property>
  <property name="Gtk" type="empty">
    <property name="FontName" type="string" value="DejaVu Sans 10"/>
    <property name="CursorThemeSize" type="int" value="24"/>
  </property>
</channel>
EOF

# Update hikmah-session GTK_THEME -> Adwaita:dark (built-in GTK3 dark theme, zero third-party packages!)
if [ -f "$OVERLAY_DIR/usr/bin/hikmah-session" ]; then
    sed -i 's/^export GTK_THEME=.*/export GTK_THEME="Adwaita:dark"/' "$OVERLAY_DIR/usr/bin/hikmah-session"
fi

# Apply updated overlay to rootfs & sync admin profile (strictly preserving chmod 700)
(cd "$OVERLAY_DIR" && tar -cf - .) | (cd "$ROOTFS_DIR" && sudo tar --no-same-owner -xf -)
sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CHROOT_SYNC_EOF'
cp -a /etc/hikmah/skel-admin/. /home/admin/
chown -R admin:admin /home/admin
chmod 700 /home/admin
CHROOT_SYNC_EOF

# ---- 3. Sync Latest Kernel & Initramfs Modules (if apt upgrade updated kernel) ----
echo "[3/5] Latest kernel & BusyBox initramfs modules sync kar raha hoon..."
KVER_IMG="$(ls "$ROOTFS_DIR"/boot/vmlinuz-* | sort -V | tail -n 1)"
sudo cp -f "$KVER_IMG" "$OUT_DIR/vmlinuz"
KVER="$(ls "$ROOTFS_DIR/lib/modules" | sort -V | tail -n 1)"
echo "  [OK] Active Kernel synced: $KVER"

rm -rf "$INITRAMFS_DIR"
mkdir -p "$INITRAMFS_DIR"/{bin,sbin,dev,proc,sys,newroot,etc}
mkdir -p "$INITRAMFS_DIR/lib/modules/$KVER"

cp -f /bin/busybox "$INITRAMFS_DIR/bin/busybox"
chmod 755 "$INITRAMFS_DIR/bin/busybox"
for cmd in sh ash mount umount switch_root mkdir sleep cat grep ls echo poweroff reboot modprobe insmod rmmod lsmod depmod uname; do
    ln -sf busybox "$INITRAMFS_DIR/bin/$cmd"
done
ln -sf ../bin/busybox "$INITRAMFS_DIR/sbin/modprobe"
ln -sf ../bin/busybox "$INITRAMFS_DIR/sbin/insmod"
ln -sf ../bin/busybox "$INITRAMFS_DIR/sbin/depmod"

SRC_MOD="$ROOTFS_DIR/lib/modules/$KVER"
DST_MOD="$INITRAMFS_DIR/lib/modules/$KVER"
for sub in \
    kernel/drivers/virtio \
    kernel/drivers/block/virtio_blk* \
    kernel/drivers/ata \
    kernel/drivers/scsi/scsi_mod* \
    kernel/drivers/scsi/sd_mod* \
    kernel/drivers/nvme \
    kernel/fs/ext4 \
    kernel/fs/jbd2 \
    kernel/fs/mbcache* \
    kernel/lib/crc16* \
    kernel/lib/crc32c* \
    kernel/crypto/crc32c*; do
    for match in "$SRC_MOD"/$sub; do
        if [ -e "$match" ]; then
            rel="${match#$SRC_MOD/}"
            mkdir -p "$DST_MOD/$(dirname "$rel")"
            cp -a "$match" "$DST_MOD/$rel"
        fi
    done
done

find "$DST_MOD" -name '*.ko.xz' -exec xz -d {} + 2>/dev/null || true
find "$DST_MOD" -name '*.ko.zst' -exec zstd -d --rm {} + 2>/dev/null || true
cp -f "$SRC_MOD/modules.order" "$DST_MOD/" 2>/dev/null || true
cp -f "$SRC_MOD/modules.builtin" "$DST_MOD/" 2>/dev/null || true
depmod -b "$INITRAMFS_DIR" "$KVER"

cat << 'INITRAMFS_EOF' > "$INITRAMFS_DIR/init"
#!/bin/busybox sh
export PATH=/bin:/sbin

/bin/busybox mount -t proc proc /proc
/bin/busybox mount -t sysfs sysfs /sys
/bin/busybox mount -t devtmpfs devtmpfs /dev

for mod in virtio virtio_ring virtio_pci virtio_pci_modern_dev virtio_pci_legacy_dev virtio_blk ahci libahci ata_piix scsi_mod sd_mod nvme-core nvme crc16 crc32c_generic mbcache jbd2 ext4; do
    /bin/busybox modprobe "$mod" 2>/dev/null || true
done

if /bin/busybox grep -q "hikmah.cli=1" /proc/cmdline; then
    echo "=========================================================="
    echo "  Hikmah OS 2.0 (Zahida) — BusyBox Maintenance Shell"
    echo "  Tip: Shutdown ke liye 'poweroff -f' chalao"
    echo "=========================================================="
    exec /bin/busybox sh
fi

ROOT_DEV="/dev/vda"
for arg in $(/bin/busybox cat /proc/cmdline); do
    case "$arg" in
        root=*) ROOT_DEV="${arg#root=}" ;;
    esac
done

WAIT=0
while [ ! -b "$ROOT_DEV" ] && [ ! -b /dev/sda ] && [ "$WAIT" -lt 50 ]; do
    /bin/busybox sleep 0.1
    WAIT=$((WAIT + 1))
done

if [ ! -b "$ROOT_DEV" ] && [ -b /dev/sda ]; then
    ROOT_DEV="/dev/sda"
fi

if [ ! -b "$ROOT_DEV" ]; then
    echo "[ERROR] Root disk $ROOT_DEV nahi mila! Dropping to BusyBox rescue shell."
    exec /bin/busybox sh
fi

if ! /bin/busybox mount -t ext4 -o rw "$ROOT_DEV" /newroot; then
    echo "[ERROR] Failed to mount $ROOT_DEV! Dropping to BusyBox rescue shell."
    exec /bin/busybox sh
fi

if [ ! -x /newroot/sbin/hikmah-init ]; then
    echo "[ERROR] /sbin/hikmah-init missing! Dropping to BusyBox rescue shell."
    exec /bin/busybox sh
fi

/bin/busybox umount /proc /sys /dev 2>/dev/null || true
exec /bin/busybox switch_root /newroot /sbin/hikmah-init
INITRAMFS_EOF
chmod 755 "$INITRAMFS_DIR/init"

(
    cd "$INITRAMFS_DIR"
    find . -print0 | cpio --null -ov --format=newc 2>/dev/null | gzip -9 > "$OUT_DIR/initramfs.cpio.gz"
)

# ---- 4. Rebuild Limine Boot ISO ----
echo "[4/5] Limine Boot ISO update kar raha hoon..."
rm -rf "$ISO_DIR"
mkdir -p "$ISO_DIR/boot/limine" "$ISO_DIR/EFI/BOOT"
cp "$OUT_DIR/vmlinuz" "$ISO_DIR/boot/vmlinuz"
cp "$OUT_DIR/initramfs.cpio.gz" "$ISO_DIR/boot/initramfs.cpio.gz"
cp "$LIMINE_DIR/limine-bios.sys" \
   "$LIMINE_DIR/limine-bios-cd.bin" \
   "$LIMINE_DIR/limine-uefi-cd.bin" "$ISO_DIR/boot/limine/"
cp "$LIMINE_DIR/BOOTX64.EFI" "$ISO_DIR/EFI/BOOT/"

cat << 'EOF' > "$ISO_DIR/boot/limine/limine.conf"
timeout: 3
interface_branding: Hikmah OS 2.0 (Zahida)
interface_branding_colour: 6
term_background: 0d1117
term_foreground: e6edf3

/Hikmah OS 2.0 (Zahida) - System
    protocol: linux
    path: boot():/boot/vmlinuz
    module_path: boot():/boot/initramfs.cpio.gz
    cmdline: console=tty1 root=/dev/vda rw net.ifnames=0 quiet loglevel=3

/Hikmah OS 2.0 (Zahida) - BusyBox Rescue Shell
    protocol: linux
    path: boot():/boot/vmlinuz
    module_path: boot():/boot/initramfs.cpio.gz
    cmdline: console=tty1 root=/dev/vda rw hikmah.cli=1
EOF

xorriso -as mkisofs -b boot/limine/limine-bios-cd.bin \
  -no-emul-boot -boot-load-size 4 -boot-info-table \
  --efi-boot boot/limine/limine-uefi-cd.bin \
  -efi-boot-part --efi-boot-image --protective-msdos-label \
  "$ISO_DIR" -o "$BOOT_ISO" >/dev/null 2>&1

"$LIMINE_DIR/limine" bios-install "$BOOT_ISO" >/dev/null

# ---- 5. Repack Persistent Root Disk ----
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

cp -f "$0" "$SCRIPTS_DIR/p1-s3-cleanup.sh" 2>/dev/null || true
chmod 755 "$SCRIPTS_DIR/p1-s3-cleanup.sh" 2>/dev/null || true
sudo chown -R "$REAL_USER:$REAL_USER" "$OVERLAY_DIR" "$SCRIPTS_DIR" "$OUT_DIR"

echo ""
echo "=================================================================="
echo "  PHASE 1 — STEP 3 COMPLETE! (Phase 1 100% CLEAN & LOCKED)"
echo "=================================================================="
echo "  WM Themes : ONLY 'Default' remaining"
echo "  GTK/Icons : Built-in 'Adwaita:dark' (zero Arc/Papirus bloat)"
echo "  APT Fix   : whiptail + apt-utils + zstd + firmware-realtek ready"
echo "  Kernel    : $KVER (ISO & RootFS synced)"
echo "  Run QEMU  : bash $SCRIPTS_DIR/run-hikmah-v2.sh"
echo "  Git Save  : bash $SCRIPTS_DIR/git-save.sh \"Phase 1 Complete: Clean X11 Base\""
echo "=================================================================="
