#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
BOOT_ISO="$V2_DIR/out/hikmah-v2-boot.iso"
ROOT_IMG="$V2_DIR/out/hikmah-v2-root.img"

if [ ! -f "$BOOT_ISO" ] || [ ! -f "$ROOT_IMG" ]; then
    echo "[ERROR] Missing boot ISO or root disk image in $V2_DIR/out/"
    exit 1
fi

ACCEL_ARGS=(-cpu max)
if [ -r /dev/kvm ] && [ -w /dev/kvm ]; then
    echo "[Hikmah v2 QEMU] KVM ON — Hardware acceleration active"
    ACCEL_ARGS=(-enable-kvm -cpu host)
else
    echo "[Hikmah v2 QEMU] KVM OFF — Software CPU mode (-cpu max)"
fi

exec qemu-system-x86_64 \
    "${ACCEL_ARGS[@]}" \
    -smp 2 \
    -m 2048 \
    -cdrom "$BOOT_ISO" \
    -boot d \
    -drive "file=$ROOT_IMG,format=raw,if=virtio" \
    -vga virtio \
    -display gtk,gl=off \
    -usb -device usb-tablet \
    -nic user,model=virtio-net-pci
