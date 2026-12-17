#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

# HIKMAH OS 2.0 (ZAHIDA) — 180MB PURE DEBOOTSTRAP HYBRID ISO BUILDER
# Run: sudo bash ~/hikmah-v2/iso-builder/build-hikmah-iso.sh
# Optional early test without custom kernel: --stock-kernel

USE_STOCK=0
[ "${1:-}" = "--stock-kernel" ] && USE_STOCK=1

REAL_USER="${SUDO_USER:-$USER}"
REAL_HOME=$(getent passwd "$REAL_USER" | cut -d: -f6)
V2_DIR="$REAL_HOME/hikmah-v2"
STORE_DIR="$REAL_HOME/hikmahstore"
ISO_BUILDER="$V2_DIR/iso-builder"
KERN_DIR="$ISO_BUILDER/kernel"
CAL_SRC="$ISO_BUILDER/calamares"
OUT_DIR="$V2_DIR/out/iso"
ISO_FILE="$OUT_DIR/HikmahOS-2.0-Zahida-amd64.iso"

WORK="/tmp/hikmah-iso-build"
CHROOT="$WORK/chroot"
STAGE="$WORK/staging"

[ "$(id -u)" -eq 0 ] || { echo "[ERROR] Run with sudo: sudo bash $0"; exit 1; }
[ -d "$CAL_SRC/branding/hikmah" ] || { echo "[ERROR] Pehle setup-calamares-branding.sh run karo!"; exit 1; }

cleanup() {
    set +e
    for mp in dev/pts dev proc sys run; do
        mountpoint -q "$CHROOT/$mp" 2>/dev/null && umount -lf "$CHROOT/$mp" 2>/dev/null || true
    done
}
trap cleanup EXIT

echo "=================================================================="
echo "  HIKMAH OS 2.0 (ZAHIDA) — PURE 180MB DEBOOTSTRAP ISO BUILDER"
echo "=================================================================="

echo "[1/7] Installing ISO builder host tools..."
apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    debootstrap squashfs-tools xorriso mtools dosfstools curl git python3 \
    grub-pc-bin grub-efi-amd64-bin grub-common >/dev/null

mkdir -p "$KERN_DIR" "$OUT_DIR"
KERN_DEB=$(ls -1 "$KERN_DIR"/linux-image-*-hikmah-zahida_*.deb 2>/dev/null | head -n 1 || true)
if [ "$USE_STOCK" -eq 0 ] && [ -z "$KERN_DEB" ]; then
    echo "[2/7] Fetching custom -hikmah-zahida kernel .deb from GitHub Releases..."
    KURL=$(curl -fsSL "https://api.github.com/repos/cobragolem-tech/hikmahos/releases/tags/kernel-v2.0-zahida" 2>/dev/null \
        | python3 -c 'import sys,json; d=json.load(sys.stdin); print(next((a["browser_download_url"] for a in d.get("assets",[]) if a["name"].startswith("linux-image-") and a["name"].endswith(".deb") and "-dbg_" not in a["name"]), ""))' 2>/dev/null || true)
    if [ -n "$KURL" ]; then
        KF="$KERN_DIR/$(basename "$KURL")"
        curl -fSL "$KURL" -o "$KF"
        KERN_DEB="$KF"
        echo "  [OK] Downloaded $(basename "$KERN_DEB")!"
    else
        echo "[ERROR] Custom kernel release 'kernel-v2.0-zahida' abhi ready nahi hai!"
        echo "        GitHub Actions complete hone ka wait karo, ya test ke liye --stock-kernel pass karo."
        exit 1
    fi
elif [ "$USE_STOCK" -eq 1 ]; then
    echo "[2/7] Using stock Debian 13 kernel (--stock-kernel test mode)..."
else
    echo "[2/7] Using cached custom kernel: $(basename "$KERN_DEB")"
fi

echo "[3/7] Running debootstrap --variant=minbase trixie (~180MB zero-branding base)..."
cleanup
rm -rf "$WORK"
mkdir -p "$CHROOT" "$STAGE/live" "$STAGE/boot/grub" "$STAGE/EFI/BOOT"
debootstrap --arch=amd64 --variant=minbase trixie "$CHROOT" http://deb.debian.org/debian

echo "[4/7] Mounting chroot & staging Hikmah OS 2.0 packages + overlays..."
for mp in dev dev/pts proc sys; do mount --bind "/$mp" "$CHROOT/$mp"; done
cp -f /etc/resolv.conf "$CHROOT/etc/resolv.conf"

cat << 'APT_SRC' > "$CHROOT/etc/apt/sources.list"
deb http://deb.debian.org/debian trixie main contrib non-free non-free-firmware
deb http://deb.debian.org/debian trixie-updates main contrib non-free non-free-firmware
deb http://security.debian.org/debian-security trixie-security main contrib non-free non-free-firmware
APT_SRC

mkdir -p "$CHROOT/tmp/hikmah-debs" "$CHROOT/tmp/hikmah-overlay" "$CHROOT/etc/calamares"
cp -f "$STORE_DIR"/deb/*.deb "$CHROOT/tmp/hikmah-debs/" 2>/dev/null || true
[ -n "$KERN_DEB" ] && cp -f "$KERN_DEB" "$CHROOT/tmp/hikmah-kernel.deb"
cp -a "$V2_DIR/overlay/." "$CHROOT/tmp/hikmah-overlay/" 2>/dev/null || true
cp -a "$CAL_SRC/." "$CHROOT/etc/calamares/"

echo "[5/7] Building Hikmah OS 2.0 (Zahida) inside chroot (3-5 min)..."
chroot "$CHROOT" /bin/bash -euxo pipefail -c '
export DEBIAN_FRONTEND=noninteractive
export PATH="/usr/sbin:/usr/bin:/sbin:/bin"
echo "hikmah-os" > /etc/hostname

apt-get update -qq
apt-get install -y --no-install-recommends \
    systemd-sysv live-boot live-config live-config-systemd sudo locales tzdata \
    initramfs-tools zstd xz-utils firmware-linux-free firmware-iwlwifi firmware-realtek firmware-misc-nonfree \
    grub-pc-bin grub-efi-amd64-bin grub-efi-amd64-signed shim-signed efibootmgr os-prober \
    xorg xserver-xorg-input-libinput x11-xserver-utils dbus-x11 policykit-1-gnome \
    lightdm xfwm4 xfdesktop4 xfconf xfce4-settings xfce4-power-manager \
    thunar thunar-archive-plugin thunar-volman gvfs gvfs-backends gvfs-fuse \
    network-manager pipewire pipewire-audio wireplumber \
    plymouth plymouth-themes flatpak fastfetch mugshot calamares \
    qml-module-qtquick2 qml-module-qtquick-controls2 qml-module-qtquick-layouts qml-module-qtquick-window2 \
    fonts-dejavu-core fonts-noto-color-emoji tango-icon-theme hicolor-icon-theme \
    git curl ca-certificates python3 libgtk-3-0t64 libvte-2.91-0 liblightdm-gobject-1-0 libpam0g

if [ -f /tmp/hikmah-kernel.deb ]; then
    apt-get install -y /tmp/hikmah-kernel.deb
else
    apt-get install -y --no-install-recommends linux-image-amd64
fi

if ls /tmp/hikmah-debs/*.deb >/dev/null 2>&1; then
    apt-get install -y /tmp/hikmah-debs/*.deb
fi

apt-get purge -y desktop-base xfce4-panel xfce4-session xfce4-terminal xfce4-appfinder \
    mousepad parole ristretto xterm gnome-software network-manager-gnome 2>/dev/null || true
apt-get autoremove -y >/dev/null 2>&1 || true

sed -i "s/^# *en_US.UTF-8/en_US.UTF-8/" /etc/locale.gen && locale-gen >/dev/null
echo "LANG=en_US.UTF-8" > /etc/default/locale

OV="/tmp/hikmah-overlay"
mkdir -p /etc/lightdm/lightdm.conf.d /etc/X11/xorg.conf.d /etc/plymouth /etc/sysctl.d /etc/pam.d \
         /etc/xdg/autostart /etc/xdg/fastfetch /usr/share/hikmah /usr/local/bin \
         /var/cache/hikmah-greeter/avatars /etc/xdg/xfce4/xfconf/xfce-perchannel-xml \
         /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml /usr/share/xsessions /usr/local/share/applications
chmod 1777 /var/cache/hikmah-greeter /var/cache/hikmah-greeter/avatars

for rel in \
    etc/lightdm/lightdm.conf.d/99-hikmah-greeter.conf \
    etc/X11/xorg.conf.d/40-hikmah-touchpad.conf \
    etc/plymouth/plymouthd.conf \
    etc/sysctl.d/20-hikmah-quiet-boot.conf \
    etc/pam.d/hikmah-lock \
    etc/xdg/autostart/hikmah-avatar-sync.desktop \
    etc/xdg/fastfetch/config.jsonc \
    usr/share/hikmah/ascii-logo.txt; do
    [ -f "$OV/$rel" ] && cp -f "$OV/$rel" "/$rel"
done
[ -f "$OV/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml" ] && {
    cp -f "$OV/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml" /etc/xdg/xfce4/xfconf/xfce-perchannel-xml/
    cp -f "$OV/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml" /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/
}
for b in hikmah-lock hikmah-set-avatar hikmah-flathub-api neofetch; do
    [ -f "$OV/usr/local/bin/$b" ] && cp -f "$OV/usr/local/bin/$b" "/usr/local/bin/$b" && chmod 755 "/usr/local/bin/$b"
done

cat << "HSESS" > /usr/local/bin/hikmah-session
#!/bin/sh
export XDG_CURRENT_DESKTOP="Hikmah"
export XDG_SESSION_DESKTOP="hikmah"
export GDK_BACKEND="x11"
/usr/lib/policykit-1-gnome/polkit-gnome-authentication-agent-1 >/dev/null 2>&1 &
xfsettingsd --daemon >/dev/null 2>&1 &
xfce4-power-manager --daemon >/dev/null 2>&1 &
xfwm4 --compositor=on >/dev/null 2>&1 &
xfdesktop >/dev/null 2>&1 &
sleep 0.3
command -v hikmah-taskbar >/dev/null 2>&1 && hikmah-taskbar >/dev/null 2>&1 &
for f in /etc/xdg/autostart/hikmah-*.desktop "$HOME/.config/autostart/"*.desktop; do
    [ -r "$f" ] || continue
    cmd=$(grep -m1 "^Exec=" "$f" | cut -d= -f2-)
    [ -n "$cmd" ] && sh -c "$cmd" >/dev/null 2>&1 &
done
wait
HSESS
chmod 755 /usr/local/bin/hikmah-session

rm -f /usr/share/xsessions/xfce.desktop 2>/dev/null || true
cat << "XDESK" > /usr/share/xsessions/hikmah.desktop
[Desktop Entry]
Name=Hikmah OS
Comment=Hikmah OS 2.0 (Zahida) Desktop Session
Exec=/usr/local/bin/hikmah-session
Type=Application
DesktopNames=Hikmah
XDESK
sed -i "s|^user-session=.*|user-session=hikmah|" /etc/lightdm/lightdm.conf.d/99-hikmah-greeter.conf 2>/dev/null || true

for dfile in \
    xfce-settings-manager.desktop xfce-ui-settings.desktop xfce-display-settings.desktop \
    xfce-keyboard-settings.desktop xfce-mouse-settings.desktop xfce4-accessibility-settings.desktop \
    xfce4-power-manager-settings.desktop xfce-wm-settings.desktop xfce-wmtweaks-settings.desktop \
    xfce-workspaces-settings.desktop xfce-backdrop-settings.desktop xfce4-mime-settings.desktop \
    xfce4-color-settings.desktop thunar-settings.desktop thunar-volman-settings.desktop mugshot.desktop; do
    if [ -f "/usr/share/applications/$dfile" ]; then
        cp -f "/usr/share/applications/$dfile" "/usr/local/share/applications/$dfile"
        grep -q "^NoDisplay=" "/usr/local/share/applications/$dfile" \
            && sed -i "s|^NoDisplay=.*|NoDisplay=true|" "/usr/local/share/applications/$dfile" \
            || echo "NoDisplay=true" >> "/usr/local/share/applications/$dfile"
    fi
done

printf "FileManager=Thunar\nTerminalEmulator=markaz\n" > /etc/skel/.config/xfce4/helpers.rc
update-alternatives --install /usr/bin/x-terminal-emulator x-terminal-emulator /usr/bin/markaz 90 2>/dev/null || true
update-alternatives --set x-terminal-emulator /usr/bin/markaz 2>/dev/null || true

cat << "OSR" > /etc/os-release
PRETTY_NAME="Hikmah OS 2.0 (Zahida)"
NAME="Hikmah OS"
VERSION_ID="2.0"
VERSION="2.0 (Zahida)"
VERSION_CODENAME=zahida
ID=hikmah
ID_LIKE=debian
HOME_URL="https://linux.cobragolem.in/"
SUPPORT_URL="https://github.com/cobragolem-tech/hikmahos"
OSR
cat << "LSB" > /etc/lsb-release
DISTRIB_ID=HikmahOS
DISTRIB_RELEASE=2.0
DISTRIB_CODENAME=Zahida
DISTRIB_DESCRIPTION="Hikmah OS 2.0 (Zahida)"
LSB
printf "Hikmah OS 2.0 (Zahida) \\n \\l\n\n" > /etc/issue

flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo 2>/dev/null || true
useradd -m -s /bin/bash -G sudo,audio,video,plugdev,netdev -c "Hikmah Live" hikmah
echo "hikmah:hikmah" | chpasswd
echo "hikmah ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/hikmah-live && chmod 440 /etc/sudoers.d/hikmah-live
cat << "LAUTO" > /etc/lightdm/lightdm.conf.d/99-hikmah-live-autologin.conf
[Seat:*]
autologin-user=hikmah
autologin-user-timeout=0
autologin-session=hikmah
LAUTO

mkdir -p /home/hikmah/Desktop
cat << "INST_D" > /home/hikmah/Desktop/install-hikmah.desktop
[Desktop Entry]
Type=Application
Name=Install Hikmah OS 2.0
Comment=Install Hikmah OS 2.0 (Zahida) to Disk
Exec=pkexec calamares
Icon=/etc/calamares/branding/hikmah/logo.png
Terminal=false
Categories=System;
INST_D
chmod 755 /home/hikmah/Desktop/install-hikmah.desktop
chown -R hikmah:hikmah /home/hikmah

systemctl enable lightdm NetworkManager >/dev/null 2>&1 || true
plymouth-set-default-theme -R hikmah-boot >/dev/null 2>&1 || update-initramfs -u -k all
rm -rf /tmp/hikmah-debs /tmp/hikmah-overlay /tmp/hikmah-kernel.deb /var/cache/apt/archives/*.deb /var/lib/apt/lists/*
'

echo "[6/7] Compressing filesystem.squashfs (zstd)..."
cleanup
VMLINUZ=$(ls -1 "$CHROOT"/boot/vmlinuz-* | sort -V | tail -n 1)
INITRD=$(ls -1 "$CHROOT"/boot/initrd.img-* | sort -V | tail -n 1)
cp -f "$VMLINUZ" "$STAGE/live/vmlinuz"
cp -f "$INITRD"  "$STAGE/live/initrd.img"
mksquashfs "$CHROOT" "$STAGE/live/filesystem.squashfs" -comp zstd -Xcompression-level 15 -e boot

echo "[7/7] Packing hybrid UEFI + BIOS bootable ISO..."
cat << 'GRUB_ISO' > "$STAGE/boot/grub/grub.cfg"
set default="0"
set timeout=5
set color_normal=light-gray/black
set color_highlight=white/blue

menuentry "Try or Install Hikmah OS 2.0 (Zahida)" {
    linux /live/vmlinuz boot=live components quiet splash loglevel=0 rd.systemd.show_status=false
    initrd /live/initrd.img
}
menuentry "Hikmah OS 2.0 (Safe Graphics Mode)" {
    linux /live/vmlinuz boot=live components nomodeset
    initrd /live/initrd.img
}
GRUB_ISO

cat << 'GRUB_EMB' > "$WORK/grub-early.cfg"
search --no-floppy --set=root --label HIKMAH_OS_2
set prefix=($root)/boot/grub
configfile ($root)/boot/grub/grub.cfg
GRUB_EMB

grub-mkstandalone --format=x86_64-efi --output="$WORK/BOOTX64.EFI" \
    --locales="" --fonts="" "boot/grub/grub.cfg=$WORK/grub-early.cfg"
dd if=/dev/zero of="$STAGE/boot/grub/efi.img" bs=1M count=8 status=none
mkfs.vfat "$STAGE/boot/grub/efi.img" >/dev/null
mmd -i "$STAGE/boot/grub/efi.img" ::/EFI ::/EFI/BOOT
mcopy -i "$STAGE/boot/grub/efi.img" "$WORK/BOOTX64.EFI" ::/EFI/BOOT/BOOTX64.EFI
cp -f "$WORK/BOOTX64.EFI" "$STAGE/EFI/BOOT/BOOTX64.EFI"

grub-mkstandalone --format=i386-pc --output="$WORK/core.img" \
    --install-modules="linux normal iso9660 biosdisk memdisk search tar ls" \
    --modules="linux normal iso9660 biosdisk search" \
    --locales="" --fonts="" "boot/grub/grub.cfg=$WORK/grub-early.cfg"
cat /usr/lib/grub/i386-pc/cdboot.img "$WORK/core.img" > "$STAGE/boot/grub/bios.img"

xorriso -as mkisofs \
    -iso-level 3 -full-iso9660-filenames -volid "HIKMAH_OS_2" \
    -eltorito-boot boot/grub/bios.img -no-emul-boot -boot-load-size 4 -boot-info-table \
    --grub2-boot-info --grub2-mbr /usr/lib/grub/i386-pc/boot_hybrid.img \
    -eltorito-alt-boot -e boot/grub/efi.img -no-emul-boot -isohybrid-gpt-basdat \
    -output "$ISO_FILE" "$STAGE"

chown -R "$REAL_USER:$REAL_USER" "$OUT_DIR"
sha256sum "$ISO_FILE" > "${ISO_FILE}.sha256"
chown "$REAL_USER:$REAL_USER" "${ISO_FILE}.sha256"

echo "=================================================================="
echo "  HIKMAH OS 2.0 (ZAHIDA) ISO READY!"
echo "  File : $ISO_FILE ($(du -h "$ISO_FILE" | awk '{print $1}'))"
echo "  Test : qemu-system-x86_64 -enable-kvm -m 2048 -cdrom \"$ISO_FILE\""
echo "=================================================================="
