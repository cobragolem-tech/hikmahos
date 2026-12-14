#!/usr/bin/env bash
set -euo pipefail

V2="$HOME/hikmah-v2"
ISO="$V2/out/hikmah-v2-boot.iso"
IMG="$V2/out/hikmah-v2-root.img"

KVM_FLAG="-cpu max"
[ -r /dev/kvm ] && [ -w /dev/kvm ] && KVM_FLAG="-enable-kvm -cpu host"

echo "[OK] Booting Hikmah OS 2.0 via VirtIO (/dev/vda)..."
exec qemu-system-x86_64 \
    $KVM_FLAG \
    -m 2048 \
    -smp 2 \
    -cdrom "$ISO" \
    -drive file="$IMG",format=raw,if=virtio \
    -boot d \
    -vga std \
    -display gtk,gl=off \
    -netdev user,id=net0 \
    -device e1000,netdev=net0 \
    -name "Hikmah OS 2.0 (Zahida) — Live Test"
