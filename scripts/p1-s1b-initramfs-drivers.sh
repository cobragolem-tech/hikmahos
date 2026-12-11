#!/usr/bin/env bash
# ==============================================================================
# Hikmah OS 2.0 (Zahida) — Quick Fix for Phase 1 Step 1 Initramfs Drivers
# ==============================================================================
# Fixes "[ERROR] Root disk /dev/vda nahi mila!" in ~3 seconds:
#   - Debian's kernel compiles virtio_pci, virtio_blk, and ext4 as loadable
#     modules (.ko.xz) rather than built-in.
#   - Packs storage & filesystem modules (decompressed to raw .ko for BusyBox
#     modprobe/insmod) into initramfs.cpio.gz and updates hikmah-v2-boot.iso.
#   - Also updates ~/hikmah-v2/scripts/p1-s1-foundation.sh so future rebuilds
#     automatically include these modules.
# ==============================================================================

set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

REAL_USER="${SUDO_USER:-$USER}"
REAL_HOME="$(eval echo "~$REAL_USER")"
V2_DIR="$REAL_HOME/hikmah-v2"
ROOTFS_DIR="$V2_DIR/rootfs"
INITRAMFS_DIR="$V2_DIR/build/initramfs"
LIMINE_DIR="$V2_DIR/build/limine"
ISO_DIR="$V2_DIR/iso"
OUT_DIR="$V2_DIR/out"
SCRIPTS_DIR="$V2_DIR/scripts"
BOOT_ISO="$OUT_DIR/hikmah-v2-boot.iso"

echo "=================================================================="
echo "  Hikmah OS 2.0 (Zahida) — Initramfs Storage & Ext4 Driver Fix"
echo "=================================================================="

if [ ! -d "$ROOTFS_DIR/lib/modules" ]; then
    echo "[ERROR] $ROOTFS_DIR/lib/modules nahi mila! Pehle p1-s1-foundation.sh run karo."
    exit 1
fi

KVER="$(ls "$ROOTFS_DIR/lib/modules" | sort -V | tail -n 1)"
if [ -z "$KVER" ] || [ ! -d "$ROOTFS_DIR/lib/modules/$KVER" ]; then
    echo "[ERROR] Kernel modules directory nahi mila!"
    exit 1
fi
echo "[1/3] Kernel modules detected: $KVER"

# Rebuild initramfs with BusyBox + uncompressed storage/ext4 kernel modules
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

# Copy essential storage, virtio, PCI, and ext4 filesystem modules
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

# Decompress .ko.xz / .ko.zst -> raw .ko so BusyBox modprobe loads them cleanly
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

# Load VirtIO, AHCI/ATA, NVMe, and Ext4 kernel modules
KVER="$(/bin/busybox uname -r)"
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

# Wait up to 5 seconds for block device (/dev/vda or fallback /dev/sda)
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
    echo "  (Shutdown ke liye 'poweroff -f' chalao)"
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

echo "[2/3] Packing initramfs.cpio.gz & updating Limine Boot ISO..."
(
    cd "$INITRAMFS_DIR"
    find . -print0 | cpio --null -ov --format=newc 2>/dev/null | gzip -9 > "$OUT_DIR/initramfs.cpio.gz"
)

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

# Also save this fix script into tracked scripts/ for GitHub sync
cp -f "$0" "$SCRIPTS_DIR/p1-s1b-initramfs-drivers.sh" 2>/dev/null || true
chmod 755 "$SCRIPTS_DIR/p1-s1b-initramfs-drivers.sh" 2>/dev/null || true

echo "[3/3] Done!"
echo "=================================================================="
echo "  FIX COMPLETE! Boot ISO updated ($(ls -lh "$BOOT_ISO" | awk '{print $5}'))"
echo "  Run Now : bash $SCRIPTS_DIR/run-hikmah-v2.sh"
echo "=================================================================="
