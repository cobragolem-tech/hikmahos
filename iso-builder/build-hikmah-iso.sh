#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

# HIKMAH OS 2.0 (ZAHIDA) — 180MB PURE DEBOOTSTRAP HYBRID ISO BUILDER (v2)
# 1) Graphical Hikmah GRUB2 Dark Theme on Live ISO (NO 'deb13u4' text screen)
# 2) Live ISO auto-logs straight into Live Desktop (NO login screen before install)
# 3) Purges lightdm-gtk-greeter & locks hikmah-greeter for installed OS
# 4) Pulls & installs ALL GitHub Hikmah apps + full overlay tree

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

WORK="/var/tmp/hikmah-iso-build"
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
echo "  HIKMAH OS 2.0 (ZAHIDA) — PURE 180MB DEBOOTSTRAP ISO BUILDER v2"
echo "=================================================================="

echo "[1/7] Checking host tools & pulling latest GitHub repos (hikmahos + hikmahstore)..."
apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    debootstrap squashfs-tools xorriso mtools dosfstools curl git python3 \
    grub-pc-bin grub-efi-amd64-bin grub-common fonts-dejavu-core >/dev/null

if [ -d "$V2_DIR/.git" ]; then
    sudo -u "$REAL_USER" git -C "$V2_DIR" pull --rebase --autostash origin main >/dev/null 2>&1 || true
else
    sudo -u "$REAL_USER" git clone https://github.com/cobragolem-tech/hikmahos.git "$V2_DIR"
fi
if [ -d "$STORE_DIR/.git" ]; then
    sudo -u "$REAL_USER" git -C "$STORE_DIR" pull --rebase --autostash origin main >/dev/null 2>&1 || true
else
    sudo -u "$REAL_USER" git clone https://github.com/cobragolem-tech/hikmahstore.git "$STORE_DIR"
fi
echo "  [OK] hikmahos    : $(sudo -u "$REAL_USER" git -C "$V2_DIR" log -1 --oneline)"
echo "  [OK] hikmahstore : $(sudo -u "$REAL_USER" git -C "$STORE_DIR" log -1 --oneline)"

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
        echo "[ERROR] Custom kernel release 'kernel-v2.0-zahida' nahi mila!"; exit 1
    fi
elif [ "$USE_STOCK" -eq 1 ]; then
    echo "[2/7] Using stock Debian 13 kernel (--stock-kernel mode)..."
else
    echo "[2/7] Using cached custom kernel: $(basename "$KERN_DEB")"
fi

echo "[3/7] Running debootstrap --variant=minbase trixie (~180MB pure base)..."
cleanup
rm -rf "$WORK" /tmp/hikmah-iso-build
mkdir -p "$CHROOT" "$STAGE/live" "$STAGE/boot/grub/fonts" "$STAGE/boot/grub/themes" "$STAGE/EFI/BOOT"
debootstrap --arch=amd64 --variant=minbase trixie "$CHROOT" http://deb.debian.org/debian

echo "[4/7] Staging ALL GitHub Hikmah .deb apps, full overlay tree & Calamares..."
for mp in dev dev/pts proc sys; do mount --bind "/$mp" "$CHROOT/$mp"; done
cp -f /etc/resolv.conf "$CHROOT/etc/resolv.conf"

cat << 'APT_SRC' > "$CHROOT/etc/apt/sources.list"
deb http://deb.debian.org/debian trixie main contrib non-free non-free-firmware
deb http://deb.debian.org/debian trixie-updates main contrib non-free non-free-firmware
deb http://security.debian.org/debian-security trixie-security main contrib non-free non-free-firmware
APT_SRC

mkdir -p "$CHROOT/tmp/hikmah-debs" "$CHROOT/tmp/hikmah-overlay" "$CHROOT/etc/calamares"
cp -f "$STORE_DIR"/deb/*.deb "$CHROOT/tmp/hikmah-debs/" 2>/dev/null || true
for f in "$V2_DIR"/out/debs/*.deb; do
    [ -f "$f" ] || continue
    pkg=$(dpkg-deb -f "$f" Package 2>/dev/null || true)
    [ "$pkg" = "hikmah-files" ] || [ "$pkg" = "hikmah-desktop-pins" ] && continue
    cp -f "$f" "$CHROOT/tmp/hikmah-debs/" 2>/dev/null || true
done
echo "  [INFO] Staged Hikmah .deb packages ($(ls -1 "$CHROOT/tmp/hikmah-debs/"*.deb 2>/dev/null | wc -l)):"
ls -1 "$CHROOT/tmp/hikmah-debs/"*.deb 2>/dev/null | sed 's|.*/|    - |'

[ -n "$KERN_DEB" ] && cp -f "$KERN_DEB" "$CHROOT/tmp/hikmah-kernel.deb"
cp -a "$V2_DIR/overlay/." "$CHROOT/tmp/hikmah-overlay/" 2>/dev/null || true
cp -a "$CAL_SRC/." "$CHROOT/etc/calamares/"

echo "[5/7] Installing Hikmah OS 2.0 stack + ALL Hikmah apps inside chroot..."
chroot "$CHROOT" /bin/bash -euxo pipefail -c '
export DEBIAN_FRONTEND=noninteractive
export PATH="/usr/sbin:/usr/bin:/sbin:/bin"
echo "hikmah-os" > /etc/hostname

apt-get update -qq

apt-get install -y --no-install-recommends \
    systemd-sysv live-boot live-config live-config-systemd sudo locales tzdata \
    initramfs-tools zstd xz-utils firmware-linux-free firmware-iwlwifi firmware-realtek firmware-misc-nonfree \
    grub-pc-bin grub-efi-amd64-bin grub-efi-amd64-signed shim-signed efibootmgr os-prober \
    xorg xserver-xorg-video-all xserver-xorg-input-libinput libgl1-mesa-dri x11-xserver-utils xdotool wmctrl dbus-x11 polkitd pkexec \
    lightdm xfwm4 xfdesktop4 xfconf xfce4-settings xfce4-power-manager \
    thunar thunar-archive-plugin thunar-volman gvfs gvfs-backends gvfs-fuse \
    network-manager pipewire pipewire-audio wireplumber pulseaudio-utils \
    plymouth plymouth-themes flatpak fastfetch mugshot \
    fonts-dejavu-core fonts-noto-color-emoji tango-icon-theme hicolor-icon-theme \
    git curl ca-certificates python3 libgtk-3-0t64 libvte-2.91-0 liblightdm-gobject-1-0 libpam0g \
    libwnck-3-0 libnotify4 libayatana-appindicator3-1 libsoup-3.0-0 libjson-glib-1.0-0 \
    tesseract-ocr gstreamer1.0-plugins-base gstreamer1.0-plugins-good

for pk in lxpolkit mate-polkit xfce-polkit; do
    if apt-cache show "$pk" >/dev/null 2>&1; then
        apt-get install -y --no-install-recommends "$pk" && break
    fi
done

apt-get install -y calamares

if [ -f /tmp/hikmah-kernel.deb ]; then
    apt-get install -y /tmp/hikmah-kernel.deb
else
    apt-get install -y --no-install-recommends linux-image-amd64
fi

# Install ALL GitHub Hikmah OS .deb packages
if ls /tmp/hikmah-debs/*.deb >/dev/null 2>&1; then
    apt-get install -y --allow-downgrades /tmp/hikmah-debs/*.deb
fi

# Purge default lightdm-gtk-greeter + stray XFCE/Debian bloat (hikmah-greeter becomes the ONLY greeter!)
rm -f /usr/share/xgreeters/lightdm-gtk-greeter.desktop /usr/share/xgreeters/default.desktop
apt-get purge -y desktop-base xfce4-panel xfce4-session xfce4-terminal \
    xfce4-appfinder mousepad parole ristretto xterm gnome-software network-manager-gnome 2>/dev/null || true
apt-get autoremove -y >/dev/null 2>&1 || true

sed -i "s/^# *en_US.UTF-8/en_US.UTF-8/" /etc/locale.gen && locale-gen >/dev/null
echo "LANG=en_US.UTF-8" > /etc/default/locale

# Copy FULL GitHub overlay tree (themes, icons, wallpapers, autostart, systemd units, scripts)
OV="/tmp/hikmah-overlay"
for sub in etc usr boot; do
    [ -d "$OV/$sub" ] && cp -a "$OV/$sub/." "/$sub/"
done
mkdir -p /etc/lightdm/lightdm.conf.d /var/cache/hikmah-greeter/avatars /usr/share/xsessions /usr/local/share/applications
chmod 1777 /var/cache/hikmah-greeter /var/cache/hikmah-greeter/avatars
chmod 755 /usr/local/bin/* 2>/dev/null || true

# Pure Hikmah X11 Session (launches xfwm4, xfdesktop, core daemons & ALL Hikmah Taskbar/Shell apps)
cat << "HSESS" > /usr/local/bin/hikmah-session
#!/bin/sh
export XDG_CURRENT_DESKTOP="Hikmah"
export XDG_SESSION_DESKTOP="hikmah"
export GDK_BACKEND="x11"

systemctl --user import-environment DISPLAY XAUTHORITY XDG_CURRENT_DESKTOP >/dev/null 2>&1 || true

for ag in /usr/bin/lxpolkit /usr/libexec/polkit-mate-authentication-agent-1 /usr/lib/x86_64-linux-gnu/polkit-mate/polkit-mate-authentication-agent-1 /usr/lib/xfce-polkit/xfce-polkit; do
    [ -x "$ag" ] && "$ag" >/dev/null 2>&1 &
done
xfsettingsd --daemon >/dev/null 2>&1 &
xfce4-power-manager --daemon >/dev/null 2>&1 &
xfwm4 --compositor=on >/dev/null 2>&1 &
xfdesktop >/dev/null 2>&1 &
sleep 0.4

for b in hikmah-taskbar hikmah-shell hikmah-panel hikmah-clipboard hikmah-notifyd; do
    if command -v "$b" >/dev/null 2>&1 && ! pgrep -u "$(id -u)" -x "$b" >/dev/null 2>&1; then
        "$b" >/dev/null 2>&1 &
    fi
done

for f in /etc/xdg/autostart/hikmah-*.desktop "$HOME/.config/autostart/"*.desktop; do
    [ -r "$f" ] || continue
    cmd=$(grep -m1 "^Exec=" "$f" | cut -d= -f2-)
    [ -n "$cmd" ] && sh -c "$cmd" >/dev/null 2>&1 &
done

while pgrep -u "$(id -u)" -x xfwm4 >/dev/null 2>&1; do
    sleep 2
done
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

# Enforce hikmah-greeter explicitly for installed OS (never lightdm-gtk-greeter)
cat << "LDM_GR" > /etc/lightdm/lightdm.conf.d/50-hikmah-greeter.conf
[Seat:*]
greeter-session=hikmah-greeter
user-session=hikmah
allow-guest=false
greeter-hide-users=false
LDM_GR

# Remove live-config lightdm hook so it CANNOT break autologin or greeter!
rm -f /lib/live/config/*lightdm* /usr/lib/live/config/*lightdm* 2>/dev/null || true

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

mkdir -p /etc/skel/.config/xfce4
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
echo "2.0-zahida" > /etc/debian_version

# Live User (hikmah/hikmah) + autologin group -> Live ISO boots STRAIGHT to Desktop!
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo 2>/dev/null || true
groupadd -f autologin
useradd -m -s /bin/bash -G sudo,autologin,audio,video,plugdev,netdev -c "Hikmah Live" hikmah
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
Exec=sudo -E calamares
Icon=/etc/calamares/branding/hikmah/logo.png
Terminal=false
Categories=System;
INST_D
chmod 755 /home/hikmah/Desktop/install-hikmah.desktop
mkdir -p /home/hikmah/.config/autostart
cat << "CAL_AUTO" > /home/hikmah/.config/autostart/calamares-live.desktop
[Desktop Entry]
Type=Application
Name=Install Hikmah OS 2.0
Exec=sh -c "sleep 2 && sudo -E calamares"
Terminal=false
X-GNOME-Autostart-enabled=true
CAL_AUTO
chown -R hikmah:hikmah /home/hikmah

echo "/usr/sbin/lightdm" > /etc/X11/default-display-manager
systemctl set-default graphical.target >/dev/null 2>&1 || true
ln -sf /usr/lib/systemd/system/lightdm.service /etc/systemd/system/display-manager.service
systemctl enable lightdm NetworkManager >/dev/null 2>&1 || true
: > /etc/motd
plymouth-set-default-theme -R hikmah-boot >/dev/null 2>&1 || update-initramfs -u -k all

echo "=== HARD VERIFICATION (MUST ALL EXIST) ==="
for req in lightdm Xorg xfwm4 xfdesktop thunar calamares hikmah-greeter hikmah-store hikmah-settings markaz; do
    command -v "$req" >/dev/null 2>&1 || [ -x "/usr/sbin/$req" ] || { echo "[FATAL] Missing required binary: $req"; exit 1; }
    echo "  [VERIFIED] $req"
done
echo "=== INSTALLED HIKMAH OS PACKAGES IN ISO ==="
ls -1 /boot/vmlinuz-* /boot/initrd.img-*
dpkg-query -W -f="  [OK] \${Package} (\${Version})\n" "hikmah-*" markaz thunar xfwm4 2>/dev/null || true
rm -rf /tmp/hikmah-debs /tmp/hikmah-overlay /tmp/hikmah-kernel.deb /var/cache/apt/archives/*.deb /var/lib/apt/lists/*
'

echo "[6/7] Verifying kernel & compressing filesystem.squashfs (zstd)..."
cleanup
VMLINUZ=$(ls -1 "$CHROOT"/boot/vmlinuz-* 2>/dev/null | sort -V | tail -n 1 || true)
INITRD=$(ls -1 "$CHROOT"/boot/initrd.img-* 2>/dev/null | sort -V | tail -n 1 || true)
[ -f "$VMLINUZ" ] && [ -f "$INITRD" ] || { echo "[FATAL] Kernel ya initrd missing! Aborted."; exit 1; }
echo "  [OK] Kernel: $(basename "$VMLINUZ") | Initrd: $(basename "$INITRD")"

cp -f "$VMLINUZ" "$STAGE/live/vmlinuz"
cp -f "$INITRD"  "$STAGE/live/initrd.img"
mksquashfs "$CHROOT" "$STAGE/live/filesystem.squashfs" -comp zstd -Xcompression-level 15 -e boot

echo "[7/7] Packing hybrid UEFI + BIOS ISO with Graphical Hikmah GRUB2 Dark Theme..."
cp -a /usr/lib/grub/i386-pc    "$STAGE/boot/grub/"
cp -a /usr/lib/grub/x86_64-efi "$STAGE/boot/grub/"

if [ -d "$CHROOT/boot/grub/themes/hikmah-grub" ]; then
    cp -a "$CHROOT/boot/grub/themes/hikmah-grub" "$STAGE/boot/grub/themes/"
elif [ -d "$V2_DIR/overlay/boot/grub/themes/hikmah-grub" ]; then
    cp -a "$V2_DIR/overlay/boot/grub/themes/hikmah-grub" "$STAGE/boot/grub/themes/"
fi

FONT_SRC=$(ls -1 /usr/share/grub/unicode.pf2 /boot/grub/fonts/unicode.pf2 "$CHROOT/usr/share/grub/unicode.pf2" 2>/dev/null | head -n 1 || true)
if [ -n "$FONT_SRC" ]; then
    cp -f "$FONT_SRC" "$STAGE/boot/grub/fonts/unicode.pf2"
else
    TTF=$(find /usr/share/fonts -name "DejaVuSans.ttf" 2>/dev/null | head -n 1 || true)
    [ -n "$TTF" ] && grub-mkfont -s 16 -o "$STAGE/boot/grub/fonts/unicode.pf2" "$TTF"
fi
TTF_R=$(find /usr/share/fonts -name "DejaVuSans.ttf" 2>/dev/null | head -n 1 || true)
if [ -n "$TTF_R" ] && [ -d "$STAGE/boot/grub/themes/hikmah-grub" ]; then
    grub-mkfont -s 18 -o "$STAGE/boot/grub/themes/hikmah-grub/hikmah-18.pf2" "$TTF_R" 2>/dev/null || true
fi

cat << 'GRUB_ISO' > "$STAGE/boot/grub/grub.cfg"
insmod part_gpt
insmod part_msdos
insmod iso9660
insmod all_video
insmod gfxterm
insmod gfxmenu
insmod png
insmod font

set gfxmode=1024x768x32,1280x720x32,1920x1080x32,auto
set gfxpayload=keep

if loadfont ($root)/boot/grub/fonts/unicode.pf2; then
    terminal_output gfxterm
fi
if [ -f ($root)/boot/grub/themes/hikmah-grub/hikmah-18.pf2 ]; then
    loadfont ($root)/boot/grub/themes/hikmah-grub/hikmah-18.pf2
fi
if [ -f ($root)/boot/grub/themes/hikmah-grub/theme.txt ]; then
    set theme=($root)/boot/grub/themes/hikmah-grub/theme.txt
fi

set default="0"
set timeout=5

menuentry "Try or Install Hikmah OS 2.0 (Zahida)" {
    linux /live/vmlinuz boot=live components username=hikmah hostname=hikmah-os live-config.nocomponents=lightdm,user-setup,sysvinit,systemd quiet splash loglevel=0 rd.systemd.show_status=false
    initrd /live/initrd.img
}
menuentry "Hikmah OS 2.0 (Safe Graphics Mode)" {
    linux /live/vmlinuz boot=live components username=hikmah hostname=hikmah-os live-config.nocomponents=lightdm,user-setup,sysvinit,systemd nomodeset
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
dd if=/dev/zero of="$STAGE/boot/grub/efi.img" bs=1M count=10 status=none
mkfs.vfat "$STAGE/boot/grub/efi.img" >/dev/null
mmd -i "$STAGE/boot/grub/efi.img" ::/EFI ::/EFI/BOOT
mcopy -i "$STAGE/boot/grub/efi.img" "$WORK/BOOTX64.EFI" ::/EFI/BOOT/BOOTX64.EFI
cp -f "$WORK/BOOTX64.EFI" "$STAGE/EFI/BOOT/BOOTX64.EFI"

grub-mkstandalone --format=i386-pc --output="$WORK/core.img" \
    --install-modules="linux normal iso9660 biosdisk memdisk search search_label configfile all_video gfxterm gfxmenu png font part_msdos part_gpt fat test" \
    --modules="linux normal iso9660 biosdisk search search_label configfile" \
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
echo "  HIKMAH OS 2.0 (ZAHIDA) ISO v2 READY!"
echo "  File : $ISO_FILE ($(du -h "$ISO_FILE" | awk '{print $1}'))"
echo "  Test : qemu-system-x86_64 -enable-kvm -m 2048 -smp 2 -vga virtio -cdrom \"$ISO_FILE\""
echo "=================================================================="
