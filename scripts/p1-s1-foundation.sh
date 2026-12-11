#!/usr/bin/env bash
# ==============================================================================
# Hikmah OS 2.0 (Zahida) — Phase 1, Step 1 (Fresh PC / Scratch Edition)
# ==============================================================================
# Built for fresh Debian 13 (trixie) workstation & GitHub sync:
#   1. Cleans any stale/dead third-party apt entries on host & installs build tools
#   2. Fetches & builds Limine bootloader automatically
#   3. Downloads & builds ~140 MB minimal Debian Bookworm base automatically via
#      debootstrap --variant=minbase (zero manual ISO download required)
#   4. Creates Git-friendly architecture in ~/hikmah-v2:
#        - overlay/  (tracked in Git: hikmah-init, configs, themes, skel)
#        - src/      (tracked in Git: Markaz, Thunar patches, Hikmah Panel)
#        - scripts/  (tracked in Git: build, QEMU runner, git-save, git-sync)
#        - rootfs/, build/, out/ (ignored by Git -> zero 100MB push errors!)
#   5. Packs 2.5 GB sparse ext4 Root Disk + Limine Boot ISO + QEMU Runner
#
# Usage (run as normal user; script prompts for sudo only where needed):
#   chmod +x ~/Downloads/hikmah-v2-p1-s1-scratch.sh
#   bash ~/Downloads/hikmah-v2-p1-s1-scratch.sh
# ==============================================================================

set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

REAL_USER="${SUDO_USER:-$USER}"
REAL_HOME="$(eval echo "~$REAL_USER")"
V2_DIR="$REAL_HOME/hikmah-v2"
OVERLAY_DIR="$V2_DIR/overlay"
SRC_DIR="$V2_DIR/src"
SCRIPTS_DIR="$V2_DIR/scripts"
DOCS_DIR="$V2_DIR/docs"

BUILD_DIR="$V2_DIR/build"
LIMINE_DIR="$BUILD_DIR/limine"
INITRAMFS_DIR="$BUILD_DIR/initramfs"
ROOTFS_DIR="$V2_DIR/rootfs"
ISO_DIR="$V2_DIR/iso"
OUT_DIR="$V2_DIR/out"

BOOT_ISO="$OUT_DIR/hikmah-v2-boot.iso"
ROOT_IMG="$OUT_DIR/hikmah-v2-root.img"
MNT_DIR="/tmp/hikmah-v2-mnt-$$"

REBUILD_BASE=0
if [ "${1:-}" = "--rebuild-base" ]; then
    REBUILD_BASE=1
fi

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
echo "  Hikmah OS 2.0 (Zahida) — Phase 1, Step 1 (Scratch + Git Ready)"
echo "=================================================================="
echo "  Host      : $(hostname) ($(nproc) threads)"
echo "  Workspace : $V2_DIR"
echo ""

sudo -v

# ---- 1. Clean Stale Host APT Repos & Install Host Build Tools ----
echo "[1/8] Host build tools install/verify kar raha hoon..."
if grep -rn "cobragolem\.in" /etc/apt/sources.list /etc/apt/sources.list.d/ >/dev/null 2>&1; then
    echo "  [FIX] Host PC par purana dead cobragolem.in apt repo mila — disable kar raha hoon..."
    sudo sed -i '/cobragolem\.in/s/^/# /' /etc/apt/sources.list 2>/dev/null || true
    for f in /etc/apt/sources.list.d/*; do
        [ -f "$f" ] || continue
        if grep -q "cobragolem\.in" "$f" 2>/dev/null; then
            sudo mv "$f" "${f}.disabled"
        fi
    done
fi

PKGS=(debootstrap xorriso e2fsprogs cpio gzip wget curl git build-essential qemu-system-x86 busybox-static)
MISSING=()
for p in "${PKGS[@]}"; do
    dpkg -s "$p" >/dev/null 2>&1 || MISSING+=("$p")
done
if [ "${#MISSING[@]}" -gt 0 ]; then
    echo "  Installing: ${MISSING[*]}"
    sudo apt-get update -qq
    sudo apt-get install -y "${MISSING[@]}"
fi

mkdir -p "$V2_DIR" "$OVERLAY_DIR" "$SRC_DIR" "$SCRIPTS_DIR" "$DOCS_DIR" \
         "$BUILD_DIR" "$INITRAMFS_DIR" "$ROOTFS_DIR" "$ISO_DIR" "$OUT_DIR"

# ---- 2. Initialize Git-Friendly Repo Structure ----
echo "[2/8] Git-friendly repo structure & .gitignore setup kar raha hoon..."
cat << 'GITIGNORE_EOF' > "$V2_DIR/.gitignore"
# Heavy build artifacts & root-owned chroot (rebuilt locally by scripts)
/rootfs/
/build/
/iso/
/out/
*.img
*.iso
*.cpio.gz
*.o
*.tmp
GITIGNORE_EOF

if [ ! -d "$V2_DIR/.git" ]; then
    git -C "$V2_DIR" init -b main >/dev/null 2>&1 || git -C "$V2_DIR" init >/dev/null 2>&1
    echo "  [OK] Initialized clean Git repository in $V2_DIR"
fi

# ---- 3. Fetch & Build Limine Bootloader ----
echo "[3/8] Limine bootloader setup kar raha hoon..."
if [ ! -x "$LIMINE_DIR/limine" ]; then
    rm -rf "$LIMINE_DIR"
    FETCHED_LIMINE=0
    for br in v9.x-binary v8.x-binary v7.x-binary; do
        if git clone --depth=1 --branch="$br" https://github.com/limine-bootloader/limine.git "$LIMINE_DIR" >/dev/null 2>&1; then
            echo "  [OK] Cloned Limine ($br)"
            FETCHED_LIMINE=1
            break
        fi
    done
    if [ "$FETCHED_LIMINE" -eq 0 ]; then
        echo "[ERROR] Limine GitHub se clone nahi ho paya. Internet check karo."
        exit 1
    fi
    make -C "$LIMINE_DIR" -j"$(nproc)" >/dev/null
fi
echo "  [OK] Limine binary ready: $LIMINE_DIR/limine"

# ---- 4. Download & Build Minimal Debian Base (~140 MB via debootstrap) ----
echo "[4/8] Minimal Base RootFS download & build kar raha hoon (debootstrap --variant=minbase)..."
if [ "$REBUILD_BASE" -eq 1 ] && [ -d "$ROOTFS_DIR" ]; then
    sudo rm -rf "$ROOTFS_DIR"
    mkdir -p "$ROOTFS_DIR"
fi

if [ ! -x "$ROOTFS_DIR/bin/bash" ]; then
    sudo debootstrap --variant=minbase --arch=amd64 \
        --include=busybox-static,sudo,passwd,login,procps,iproute2,iputils-ping,isc-dhcp-client,dbus,udev,kbd,nano,ca-certificates,wget,curl,locales,adduser,kmod \
        bookworm "$ROOTFS_DIR" http://deb.debian.org/debian
else
    echo "  [SKIP] Base RootFS pehle se maujood hai (fresh download ke liye --rebuild-base lagao)."
fi

# ---- 5. Install Kernel inside RootFS & Extract vmlinuz ----
echo "[5/8] Linux Kernel configure/extract kar raha hoon..."
if [ ! -f "$OUT_DIR/vmlinuz" ]; then
    sudo mount --bind /dev "$ROOTFS_DIR/dev"
    sudo mount --bind /proc "$ROOTFS_DIR/proc"
    sudo mount --bind /sys "$ROOTFS_DIR/sys"
    sudo chroot "$ROOTFS_DIR" apt-get update -qq
    sudo chroot "$ROOTFS_DIR" env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends linux-image-amd64
    KVER_IMG="$(ls "$ROOTFS_DIR"/boot/vmlinuz-* | sort -V | tail -n 1)"
    sudo cp -f "$KVER_IMG" "$OUT_DIR/vmlinuz"
    sudo umount -lf "$ROOTFS_DIR/sys" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/dev"
fi
echo "  [OK] Kernel ready: $OUT_DIR/vmlinuz ($(ls -lh "$OUT_DIR/vmlinuz" | awk '{print $5}'))"

# ---- 6. Write Tracked Hikmah OS 2.0 Overlay Files & Apply to RootFS ----
echo "[6/8] Tracked Hikmah overlay files (PID 1 init, privacy, network) apply kar raha hoon..."
# Remove old overlay/sbin if any (merged-usr uses usr/sbin; /sbin is a symlink to usr/sbin)
rm -rf "$OVERLAY_DIR/sbin"
mkdir -p "$OVERLAY_DIR/etc/apt" "$OVERLAY_DIR/usr/sbin" "$OVERLAY_DIR/usr/share/hikmah"

cat << 'EOF' > "$OVERLAY_DIR/etc/hostname"
hikmah
EOF

cat << 'EOF' > "$OVERLAY_DIR/etc/hosts"
127.0.0.1   localhost
127.0.1.1   hikmah
::1         localhost ip6-localhost ip6-loopback
EOF

cat << 'EOF' > "$OVERLAY_DIR/etc/os-release"
PRETTY_NAME="Hikmah OS 2.0 (Zahida)"
NAME="Hikmah OS"
VERSION_ID="2.0"
VERSION="2.0 (Zahida)"
ID=hikmah
ID_LIKE=debian
EOF

cat << 'EOF' > "$OVERLAY_DIR/etc/apt/sources.list"
deb http://deb.debian.org/debian bookworm main contrib non-free-firmware
deb http://deb.debian.org/debian bookworm-updates main contrib non-free-firmware
deb http://security.debian.org/debian-security bookworm-security main contrib non-free-firmware
EOF

cat << 'EOF' > "$OVERLAY_DIR/etc/fstab"
/dev/vda   /       ext4    defaults,noatime    0 1
tmpfs      /tmp    tmpfs   defaults,nosuid     0 0
EOF

cat << 'INIT_EOF' > "$OVERLAY_DIR/usr/sbin/hikmah-init"
#!/bin/sh
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
export HOME="/root"
export TERM="linux"

mount -t proc proc /proc 2>/dev/null || true
mount -t sysfs sysfs /sys 2>/dev/null || true
mount -t devtmpfs devtmpfs /dev 2>/dev/null || true
mkdir -p /dev/pts /dev/shm /run /run/dbus /tmp
mount -t devpts devpts /dev/pts 2>/dev/null || true
mount -t tmpfs tmpfs /dev/shm 2>/dev/null || true
mount -t tmpfs tmpfs /run 2>/dev/null || true
mount -t tmpfs tmpfs /tmp 2>/dev/null || true
chmod 1777 /tmp /dev/shm

mount -o remount,rw / 2>/dev/null || true

hostname -F /etc/hostname 2>/dev/null || hostname hikmah
ip link set lo up 2>/dev/null || true
(
    for iface in eth0 enp0s3 ens3; do
        if [ -d "/sys/class/net/$iface" ]; then
            ip link set "$iface" up 2>/dev/null || true
            busybox udhcpc -b -q -i "$iface" -s /usr/share/hikmah/udhcpc.script >/dev/null 2>&1 || \
                dhclient -nw "$iface" >/dev/null 2>&1 || true
            break
        fi
    done
) &

if [ -x /lib/systemd/systemd-udevd ]; then
    /lib/systemd/systemd-udevd --daemon 2>/dev/null || true
    udevadm trigger --action=add 2>/dev/null || true
    udevadm settle --timeout=3 2>/dev/null || true
fi

mkdir -p /run/dbus
rm -f /run/dbus/pid
if [ -x /usr/bin/dbus-daemon ]; then
    /usr/bin/dbus-daemon --system --fork 2>/dev/null || true
fi

clear
echo "=================================================================="
echo "  Hikmah OS 2.0 (Zahida) — Phase 1 Foundation Ready"
echo "  Kernel : $(uname -r) | Base: Minimal X11-Ready Linux + BusyBox"
echo "  Users  : admin (pass: admin) | root (pass: root)"
echo "  Power  : 'sudo poweroff -f' ya 'sudo reboot -f'"
echo "=================================================================="
echo ""

# Hook for Phase 1 Step 2 (X11 Desktop Auto-Launch)
if [ -x /usr/bin/hikmah-x11-start ] && ! grep -q "hikmah.cli=1" /proc/cmdline; then
    exec /usr/bin/hikmah-x11-start
fi

while true; do
    echo "[Hikmah CLI] Logged in as 'admin' (root ke liye 'su -', BusyBox ke liye 'busybox')..."
    su - admin
    echo ""
    echo "[Hikmah CLI] Session ended. Restarting shell in 1s..."
    sleep 1
done
INIT_EOF
chmod 755 "$OVERLAY_DIR/usr/sbin/hikmah-init"

cat << 'DHCP_EOF' > "$OVERLAY_DIR/usr/share/hikmah/udhcpc.script"
#!/bin/sh
case "$1" in
    deconfig)
        ip addr flush dev "$interface" 2>/dev/null || true
        ;;
    bound|renew)
        ip addr flush dev "$interface" 2>/dev/null || true
        ip addr add "$ip/${subnet:-24}" dev "$interface" 2>/dev/null || true
        if [ -n "$router" ]; then
            ip route replace default via "$router" dev "$interface" 2>/dev/null || true
        fi
        if [ -n "$dns" ]; then
            : > /etc/resolv.conf
            for d in $dns; do
                echo "nameserver $d" >> /etc/resolv.conf
            done
        fi
        ;;
esac
DHCP_EOF
chmod 755 "$OVERLAY_DIR/usr/share/hikmah/udhcpc.script"

# Apply overlay safely through merged-usr directory symlinks via tar
(cd "$OVERLAY_DIR" && tar -cf - .) | (cd "$ROOTFS_DIR" && sudo tar --no-same-owner -xf -)
sudo chmod 755 "$ROOTFS_DIR/usr/sbin/hikmah-init" "$ROOTFS_DIR/usr/share/hikmah/udhcpc.script"

# Setup users & chmod 700 privacy inside chroot
sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CHROOT_EOF'
echo "root:root" | chpasswd
if ! id -u admin >/dev/null 2>&1; then
    useradd -m -s /bin/bash -G sudo,video,audio,plugdev,netdev admin 2>/dev/null || \
    useradd -m -s /bin/bash -G sudo admin
fi
echo "admin:admin" | chpasswd

mkdir -p /home/admin/Desktop /home/admin/Documents /home/admin/Downloads /home/admin/Pictures /home/admin/Music
mkdir -p /home/admin/.config/hikmah /etc/hikmah /usr/share/hikmah
chown -R admin:admin /home/admin
chmod 700 /home/admin

cat << 'BASHRC_EOF' > /home/admin/.bashrc
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
export LANG=C.UTF-8
PS1='\[\033[1;36m\]admin@hikmah\[\033[0m\]:\[\033[1;34m\]\w\[\033[0m\]\$ '
alias ll='ls -alF --color=auto'
alias ls='ls --color=auto'
BASHRC_EOF
chown admin:admin /home/admin/.bashrc

mkdir -p /run/dbus /var/lib/dbus
dbus-uuidgen --ensure=/etc/machine-id 2>/dev/null || true
ln -sf /etc/machine-id /var/lib/dbus/machine-id
CHROOT_EOF

# ---- 7. Build Tiny BusyBox Initramfs + 2.5 GB Ext4 Disk + Limine Boot ISO ----
echo "[7/8] BusyBox Initramfs, 2.5 GB Root Disk & Limine Boot ISO pack kar raha hoon..."
rm -rf "$INITRAMFS_DIR"
mkdir -p "$INITRAMFS_DIR"/{bin,sbin,dev,proc,sys,newroot,etc}
cp -f /bin/busybox "$INITRAMFS_DIR/bin/busybox"
chmod 755 "$INITRAMFS_DIR/bin/busybox"
for cmd in sh mount umount switch_root mkdir sleep cat grep ls echo poweroff reboot; do
    ln -sf busybox "$INITRAMFS_DIR/bin/$cmd"
done

cat << 'INITRAMFS_EOF' > "$INITRAMFS_DIR/init"
#!/bin/busybox sh
export PATH=/bin:/sbin

/bin/busybox mount -t proc proc /proc
/bin/busybox mount -t sysfs sysfs /sys
/bin/busybox mount -t devtmpfs devtmpfs /dev

if /bin/busybox grep -q "hikmah.cli=1" /proc/cmdline; then
    echo "=========================================================="
    echo "  Hikmah OS 2.0 (Zahida) — BusyBox Maintenance Shell"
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
while [ ! -b "$ROOT_DEV" ] && [ "$WAIT" -lt 50 ]; do
    /bin/busybox sleep 0.1
    WAIT=$((WAIT + 1))
done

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

rm -f "$ROOT_IMG"
truncate -s 2560M "$ROOT_IMG"
mkfs.ext4 -q -F -L HIKMAH_ROOT "$ROOT_IMG"

mkdir -p "$MNT_DIR"
sudo mount -o loop "$ROOT_IMG" "$MNT_DIR"
sudo cp -a "$ROOTFS_DIR"/. "$MNT_DIR"/
sync
sudo umount "$MNT_DIR"
rmdir "$MNT_DIR" 2>/dev/null || true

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

# ---- 8. Write QEMU Runner + School <-> Home GitHub Sync Helpers ----
echo "[8/8] QEMU runner & GitHub sync scripts create kar raha hoon..."

cp -f "$0" "$SCRIPTS_DIR/p1-s1-foundation.sh" 2>/dev/null || true
chmod 755 "$SCRIPTS_DIR/p1-s1-foundation.sh" 2>/dev/null || true

cat << 'RUN_EOF' > "$SCRIPTS_DIR/run-hikmah-v2.sh"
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
RUN_EOF
chmod 755 "$SCRIPTS_DIR/run-hikmah-v2.sh"

cat << 'GITSAVE_EOF' > "$SCRIPTS_DIR/git-save.sh"
#!/usr/bin/env bash
# Push clean source/overlay/scripts to GitHub before leaving School PC or Home Laptop
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"
cd "$HOME/hikmah-v2"
MSG="${1:-Update Hikmah OS 2.0 ($(hostname) - $(date '+%Y-%m-%d %H:%M'))}"
git add .gitignore overlay/ src/ scripts/ docs/ 2>/dev/null || git add -A
if git diff --cached --quiet; then
    echo "[Git] Koi naya change nahi hai commit karne ke liye."
else
    git commit -m "$MSG"
fi
if git remote get-url origin >/dev/null 2>&1; then
    git push -u origin main
    echo "[OK] GitHub par push ho gaya!"
else
    echo "[INFO] Abhi 'origin' remote set nahi hai. Ek baar ye chalao:"
    echo "  cd ~/hikmah-v2 && git remote add origin https://github.com/<tumhara-username>/hikmah-os-2.0.git && git push -u origin main"
fi
GITSAVE_EOF
chmod 755 "$SCRIPTS_DIR/git-save.sh"

cat << 'GITSYNC_EOF' > "$SCRIPTS_DIR/git-sync.sh"
#!/usr/bin/env bash
# Pull latest changes from GitHub when switching between School PC and Home Laptop
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"
cd "$HOME/hikmah-v2"
if ! git remote get-url origin >/dev/null 2>&1; then
    echo "[ERROR] GitHub remote 'origin' set nahi hai!"
    exit 1
fi
git pull --rebase origin main
echo "[OK] Latest code pull ho gaya! Ab build script run karke local image update kar lo."
GITSYNC_EOF
chmod 755 "$SCRIPTS_DIR/git-sync.sh"

sudo chown -R "$REAL_USER:$REAL_USER" "$OVERLAY_DIR" "$SRC_DIR" "$SCRIPTS_DIR" "$DOCS_DIR" "$OUT_DIR" "$ISO_DIR" "$V2_DIR/.gitignore"

echo ""
echo "=================================================================="
echo "  PHASE 1 — STEP 1 COMPLETE! (School PC + GitHub Workflow Ready)"
echo "=================================================================="
echo "  Boot ISO  : $BOOT_ISO ($(ls -lh "$BOOT_ISO" | awk '{print $5}'))"
echo "  Root Disk : $ROOT_IMG (virtual 2.5G, actual $(du -h "$ROOT_IMG" | awk '{print $1}'))"
echo "  Run QEMU  : bash $SCRIPTS_DIR/run-hikmah-v2.sh"
echo "  Git Save  : bash $SCRIPTS_DIR/git-save.sh \"Phase 1 Step 1\""
echo "=================================================================="
