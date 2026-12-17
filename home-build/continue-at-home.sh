#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$HOME/hikmah-v2"
DESKTOP_DIR="$HOME/Desktop"
ISO_NAME="HikmahOS-2.0-Zahida-Beta1-amd64.iso"

cd "$REPO_DIR"
git pull --rebase --autostash origin main

echo "[1/3] Building fixed Hikmah OS 2.0 (Zahida) ISO with mount.conf fix..."
sudo bash "$REPO_DIR/iso-builder/build-hikmah-iso.sh"

echo "[2/3] Copying ISO to Desktop & generating fresh SHA256..."
mkdir -p "$DESKTOP_DIR"
cp -f "$HOME/hikmah-iso-out/HikmahOS-2.0-Zahida-amd64.iso" "$DESKTOP_DIR/$ISO_NAME"
(cd "$DESKTOP_DIR" && sha256sum "$ISO_NAME" > "$ISO_NAME.sha256")
cat "$DESKTOP_DIR/$ISO_NAME.sha256"

echo "[3/3] Ready! Test in QEMU UEFI before publishing:"
echo "rm -f /var/tmp/hikmah-uefi-test.qcow2 && qemu-img create -f qcow2 /var/tmp/hikmah-uefi-test.qcow2 20G && qemu-system-x86_64 -enable-kvm -m 2048 -smp 2 -vga virtio -bios /usr/share/ovmf/OVMF.fd -drive file=/var/tmp/hikmah-uefi-test.qcow2,format=qcow2 -cdrom \"$DESKTOP_DIR/$ISO_NAME\""
