#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

# HIKMAH OS 2.0 (ZAHIDA) — 100% PURE GITHUB-ONLY ISO BUILDER (v4)
# ZERO local host repo/overlay/out/debs/GRUB files used!

USE_STOCK=0
[ "${1:-}" = "--stock-kernel" ] && USE_STOCK=1

REAL_USER="${SUDO_USER:-$USER}"
REAL_HOME=$(getent passwd "$REAL_USER" | cut -d: -f6)
OUT_DIR="$REAL_HOME/hikmah-iso-out"
ISO_FILE="$OUT_DIR/HikmahOS-2.0-Zahida-amd64.iso"

GH_OS_REPO="https://github.com/cobragolem-tech/hikmahos.git"
GH_STORE_REPO="https://github.com/cobragolem-tech/hikmahstore.git"
GH_KERN_API="https://api.github.com/repos/cobragolem-tech/hikmahos/releases/tags/kernel-v2.0-zahida"

WORK="/var/tmp/hikmah-pure-gh-build"
GH_OS="$WORK/gh-hikmahos"
GH_STORE="$WORK/gh-hikmahstore"
CHROOT="$WORK/chroot"
STAGE="$WORK/staging"

[ "$(id -u)" -eq 0 ] || { echo "[ERROR] Run with sudo: sudo bash $0"; exit 1; }

cleanup() {
    set +e
    for mp in dev/pts dev proc sys run; do
        mountpoint -q "$CHROOT/$mp" 2>/dev/null && umount -lf "$CHROOT/$mp" 2>/dev/null || true
    done
}
trap cleanup EXIT

echo "=================================================================="
echo "  HIKMAH OS 2.0 (ZAHIDA) — 100% PURE GITHUB-ONLY ISO BUILDER (v4)"
echo "=================================================================="

# 1. Host build tools ONLY (no host configs or files used)
echo "[1/7] Checking host build tools..."
apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    debootstrap squashfs-tools xorriso mtools dosfstools curl git python3 \
    grub-pc-bin grub-efi-amd64-bin grub-common >/dev/null

# 2. Fresh Wipe + Clean GitHub Clones + Custom Kernel from GitHub Releases
echo "[2/7] Cloning fresh repos directly from GitHub (ZERO local host files)..."
cleanup
rm -rf "$WORK"
mkdir -p "$WORK" "$CHROOT" "$STAGE/live" "$STAGE/boot/grub/fonts" "$STAGE/boot/grub/themes" "$STAGE/EFI/BOOT" "$OUT_DIR"

git clone --depth 1 --branch main "$GH_OS_REPO"    "$GH_OS"
git clone --depth 1 --branch main "$GH_STORE_REPO" "$GH_STORE"
echo "  [GITHUB] hikmahos    : $(git -C "$GH_OS" log -1 --oneline)"
echo "  [GITHUB] hikmahstore : $(git -C "$GH_STORE" log -1 --oneline)"

KERN_DEB=""
if [ "$USE_STOCK" -eq 0 ]; then
    echo "  [GITHUB] Fetching custom -hikmah-zahida kernel from GitHub Releases..."
    KURL=$(curl -fsSL "$GH_KERN_API" \
        | python3 -c 'import sys,json; d=json.load(sys.stdin); print(next((a["browser_download_url"] for a in d.get("assets",[]) if a["name"].startswith("linux-image-") and a["name"].endswith(".deb") and "-dbg_" not in a["name"]), ""))')
    [ -n "$KURL" ] || { echo "[FATAL] GitHub Release 'kernel-v2.0-zahida' mein kernel .deb nahi mila!"; exit 1; }
    KERN_DEB="$WORK/$(basename "$KURL")"
    curl -fSL "$KURL" -o "$KERN_DEB"
    echo "  [GITHUB] Downloaded: $(basename "$KERN_DEB")"
fi

# 3. Pure ~180MB Debian 13 minbase rootfs
echo "[3/7] Building ~180MB pure Debian 13 minbase rootfs (debootstrap)..."
debootstrap --arch=amd64 --variant=minbase trixie "$CHROOT" http://deb.debian.org/debian

# 4. Stage ONLY Fresh GitHub Files into Chroot
echo "[4/7] Staging ONLY GitHub .deb packages, GitHub overlays & GitHub Calamares config..."
for mp in dev dev/pts proc sys; do mount --bind "/$mp" "$CHROOT/$mp"; done
cp -f /etc/resolv.conf "$CHROOT/etc/resolv.conf"

cat << 'APT_SRC' > "$CHROOT/etc/apt/sources.list"
deb http://deb.debian.org/debian trixie main contrib non-free non-free-firmware
deb http://deb.debian.org/debian trixie-updates main contrib non-free non-free-firmware
deb http://security.debian.org/debian-security trixie-security main contrib non-free non-free-firmware
APT_SRC

mkdir -p "$CHROOT/tmp/gh-debs" "$CHROOT/tmp/gh-overlay" "$CHROOT/etc/calamares"

python3 - "$GH_STORE/deb" "$CHROOT/tmp/gh-debs" << 'PY_DEDUP'
import glob, os, shutil, subprocess, sys
src, dst = sys.argv[1], sys.argv[2]
best = {}
for f in sorted(glob.glob(os.path.join(src, "*.deb"))):
    pkg = subprocess.check_output(["dpkg-deb", "-f", f, "Package"], text=True).strip()
    ver = subprocess.check_output(["dpkg-deb", "-f", f, "Version"], text=True).strip()
    if pkg in ("hikmah-files", "hikmah-desktop-pins"):
        continue
    if pkg not in best or subprocess.call(["dpkg", "--compare-versions", ver, "gt", best[pkg][0]]) == 0:
        best[pkg] = (ver, f)
for pkg, (ver, f) in sorted(best.items()):
    shutil.copy2(f, os.path.join(dst, os.path.basename(f)))
PY_DEDUP
echo "  [GITHUB DEBS STAGED] ($(ls -1 "$CHROOT/tmp/gh-debs/"*.deb 2>/dev/null | wc -l) packages):"
ls -1 "$CHROOT/tmp/gh-debs/"*.deb 2>/dev/null | sed 's|.*/|    - |'

[ -n "$KERN_DEB" ] && cp -f "$KERN_DEB" "$CHROOT/tmp/gh-kernel.deb"
[ -d "$GH_OS/overlay" ] && cp -a "$GH_OS/overlay/." "$CHROOT/tmp/gh-overlay/"
[ -d "$GH_OS/iso-builder/calamares" ] && cp -a "$GH_OS/iso-builder/calamares/." "$CHROOT/etc/calamares/"

# 5. Build complete Hikmah OS 2.0 (Zahida) inside Chroot strictly from GitHub assets
echo "[5/7] Installing Hikmah OS 2.0 stack + ALL GitHub apps inside chroot..."
chroot "$CHROOT" /bin/bash -euxo pipefail -c '
export DEBIAN_FRONTEND=noninteractive
export PATH="/usr/sbin:/usr/bin:/sbin:/bin"
echo "hikmah-os" > /etc/hostname

apt-get update -qq

apt-get install -y --no-install-recommends \
    systemd-sysv live-boot live-config live-config-systemd sudo locales tzdata \
    initramfs-tools zstd xz-utils firmware-linux-free firmware-iwlwifi firmware-realtek firmware-misc-nonfree \
    grub-common grub2-common grub-pc-bin grub-efi-amd64-bin efibootmgr os-prober \
    dosfstools e2fsprogs btrfs-progs xfsprogs ntfs-3g parted gdisk mtools squashfs-tools rsync cryptsetup \
    xorg xserver-xorg-video-all xserver-xorg-input-libinput libgl1-mesa-dri x11-xserver-utils \
    xdotool wmctrl dbus-x11 polkitd pkexec \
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

if [ -f /tmp/gh-kernel.deb ]; then
    apt-get install -y /tmp/gh-kernel.deb
else
    apt-get install -y --no-install-recommends linux-image-amd64
fi

if ls /tmp/gh-debs/*.deb >/dev/null 2>&1; then
    apt-get install -y --allow-downgrades /tmp/gh-debs/*.deb
fi

rm -f /usr/share/xgreeters/lightdm-gtk-greeter.desktop /usr/share/xgreeters/default.desktop
apt-get purge -y desktop-base xfce4-panel xfce4-session xfce4-terminal xfce4-appfinder \
    mousepad parole ristretto xterm gnome-software network-manager-gnome 2>/dev/null || true
apt-get autoremove -y >/dev/null 2>&1 || true

sed -i "s/^# *en_US.UTF-8/en_US.UTF-8/" /etc/locale.gen && locale-gen >/dev/null
echo "LANG=en_US.UTF-8" > /etc/default/locale

OV="/tmp/gh-overlay"
rm -f "$OV/etc/fstab" "$OV/etc/apt/sources.list" "$OV/etc/hostname" "$OV/etc/hosts" \
      "$OV/etc/xdg/autostart/hikmah-fm-bridge.desktop" \
      "$OV/etc/xdg/autostart/hikmah-nautilus-service.desktop" \
      "$OV/etc/xdg/autostart/hikmah-trash-watcher.desktop" 2>/dev/null || true
for sub in etc usr boot; do
    [ -d "$OV/$sub" ] && cp -a "$OV/$sub/." "/$sub/"
done
mkdir -p /etc/lightdm/lightdm.conf.d /var/cache/hikmah-greeter/avatars /usr/share/xsessions /usr/local/share/applications
chmod 1777 /var/cache/hikmah-greeter /var/cache/hikmah-greeter/avatars
chmod 755 /usr/local/bin/* 2>/dev/null || true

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
sleep 0.5
xfconf-query -c xfwm4 -p /general/workspace_count -n -t int -s 1 2>/dev/null || xfconf-query -c xfwm4 -p /general/workspace_count -s 1 2>/dev/null || true
xfconf-query -c xfwm4 -p /general/tile_on_move -n -t bool -s true 2>/dev/null || xfconf-query -c xfwm4 -p /general/tile_on_move -s true 2>/dev/null || true
xfconf-query -c xfwm4 -p /general/snap_to_border -n -t bool -s true 2>/dev/null || xfconf-query -c xfwm4 -p /general/snap_to_border -s true 2>/dev/null || true
xfconf-query -c xfwm4 -p /general/snap_to_windows -n -t bool -s true 2>/dev/null || xfconf-query -c xfwm4 -p /general/snap_to_windows -s true 2>/dev/null || true
xfconf-query -c xfwm4 -p /general/wrap_workspaces -n -t bool -s false 2>/dev/null || xfconf-query -c xfwm4 -p /general/wrap_workspaces -s false 2>/dev/null || true
xfconf-query -c xfwm4 -p /general/wrap_windows -n -t bool -s false 2>/dev/null || xfconf-query -c xfwm4 -p /general/wrap_windows -s false 2>/dev/null || true
xfconf-query -c xfwm4 -p /general/scroll_workspaces -n -t bool -s false 2>/dev/null || xfconf-query -c xfwm4 -p /general/scroll_workspaces -s false 2>/dev/null || true
xfconf-query -c xfce4-keyboard-shortcuts -p "/commands/custom/<Super>l" -n -t string -s "/usr/local/bin/hikmah-lock" 2>/dev/null || true
xfconf-query -c xfce4-keyboard-shortcuts -p "/xfwm4/custom/<Super>Left" -n -t string -s "tile_left_key" 2>/dev/null || true
xfconf-query -c xfce4-keyboard-shortcuts -p "/xfwm4/custom/<Super>Right" -n -t string -s "tile_right_key" 2>/dev/null || true
xfconf-query -c xfce4-keyboard-shortcuts -p "/xfwm4/custom/<Super>Up" -n -t string -s "maximize_window_key" 2>/dev/null || true

for b in hikmah-taskbar hikmah-dock hikmah-shell hikmah-panel hikmah-bar hikmah-clipboard hikmah-notifyd hikmah-osd; do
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

cat << "LDM_GR" > /etc/lightdm/lightdm.conf.d/50-hikmah-greeter.conf
[Seat:*]
greeter-session=hikmah-greeter
user-session=hikmah
allow-guest=false
greeter-hide-users=false
LDM_GR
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
for df in /usr/share/applications/mpv.desktop /usr/share/applications/*startmenu*.desktop /usr/share/applications/*start-menu*.desktop /usr/share/applications/*workspaces*.desktop; do
    [ -f "$df" ] || continue
    grep -q "^NoDisplay=" "$df" && sed -i "s|^NoDisplay=.*|NoDisplay=true|" "$df" || echo "NoDisplay=true" >> "$df"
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
: > /etc/motd

flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo 2>/dev/null || true
groupadd -f autologin
useradd -m -s /bin/bash -G sudo,autologin,audio,video,plugdev,netdev -c "Hikmah Live" hikmah
passwd -d hikmah >/dev/null 2>&1 || true
echo "hikmah ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/hikmah-live && chmod 440 /etc/sudoers.d/hikmah-live

cat << "LAUTO" > /etc/lightdm/lightdm.conf.d/99-hikmah-live-autologin.conf
[Seat:*]
autologin-user=hikmah
autologin-user-timeout=0
autologin-session=hikmah
LAUTO

mkdir -p /home/hikmah/Desktop /home/hikmah/.config/autostart
cat << "INST_D" > /home/hikmah/Desktop/install-hikmah.desktop
[Desktop Entry]
Type=Application
Name=Install Hikmah OS 2.0
Comment=Install Hikmah OS 2.0 (Zahida) to Disk
Exec=sh -c "if [ ! -e /run/live/medium/live/filesystem.squashfs ] && [ -e /lib/live/mount/medium/live/filesystem.squashfs ]; then sudo mkdir -p /run/live/medium/live && sudo ln -sf /lib/live/mount/medium/live/filesystem.squashfs /run/live/medium/live/filesystem.squashfs; fi; sudo -E calamares"
Icon=/etc/calamares/branding/hikmah/logo.png
Terminal=false
Categories=System;
INST_D
chmod 755 /home/hikmah/Desktop/install-hikmah.desktop

cat << "CAL_AUTO" > /home/hikmah/.config/autostart/calamares-live.desktop
[Desktop Entry]
Type=Application
Name=Install Hikmah OS 2.0
Exec=sh -c "sleep 2 && sudo -E calamares"
Terminal=false
X-GNOME-Autostart-enabled=true
CAL_AUTO
mkdir -p /home/hikmah/.config/xfce4/xfconf/xfce-perchannel-xml
cp -f /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/*.xml /home/hikmah/.config/xfce4/xfconf/xfce-perchannel-xml/ 2>/dev/null || true
chown -R hikmah:hikmah /home/hikmah

echo "/usr/sbin/lightdm" > /etc/X11/default-display-manager
systemctl set-default graphical.target >/dev/null 2>&1 || true
ln -sf /usr/lib/systemd/system/lightdm.service /etc/systemd/system/display-manager.service
systemctl enable lightdm NetworkManager >/dev/null 2>&1 || true
plymouth-set-default-theme -R hikmah-boot >/dev/null 2>&1 || update-initramfs -u -k all

# NVRAM-safe & SecureBoot-safe GRUB installer wrapper for Calamares
mkdir -p /usr/local/sbin /etc/default
cat << "HGRUB_WRAP" > /usr/local/sbin/hikmah-grub-install
#!/bin/sh
set -u
LOG="/tmp/hikmah-grub-install.log"
mkdir -p /boot/grub 2>/dev/null || true

IS_EFI=0
for arg in "$@"; do
    case "$arg" in
        *x86_64-efi*) IS_EFI=1 ;;
    esac
done

SB_FLAG=""
/usr/sbin/grub-install --help 2>&1 | grep -q -- "--no-uefi-secure-boot" && SB_FLAG="--no-uefi-secure-boot"

if [ "$IS_EFI" -eq 1 ]; then
    if /usr/sbin/grub-install $SB_FLAG "$@" 2>"$LOG"; then
        /usr/sbin/grub-install --target=x86_64-efi --efi-directory=/boot/efi --removable --no-nvram $SB_FLAG --force >>"$LOG" 2>&1 || true
        exit 0
    fi
    if /usr/sbin/grub-install $SB_FLAG --no-nvram "$@" >>"$LOG" 2>&1; then
        /usr/sbin/grub-install --target=x86_64-efi --efi-directory=/boot/efi --removable --no-nvram $SB_FLAG --force >>"$LOG" 2>&1 || true
        exit 0
    fi
    if /usr/sbin/grub-install --target=x86_64-efi --efi-directory=/boot/efi --removable --no-nvram $SB_FLAG --force >>"$LOG" 2>&1; then
        exit 0
    fi
else
    if /usr/sbin/grub-install "$@" 2>"$LOG"; then
        exit 0
    fi
fi

cat "$LOG" >&2
exit 1
HGRUB_WRAP
chmod 755 /usr/local/sbin/hikmah-grub-install

cat << "HGRUB_DEF" > /etc/default/grub
GRUB_DEFAULT=0
GRUB_TIMEOUT=5
GRUB_DISTRIBUTOR="Hikmah OS"
GRUB_CMDLINE_LINUX_DEFAULT="quiet splash loglevel=0 rd.systemd.show_status=false"
GRUB_CMDLINE_LINUX=""
GRUB_GFXMODE="1920x1080x32,1920x1080,1600x900x32,1366x768x32,1280x720x32,auto"
GRUB_GFXPAYLOAD_LINUX="keep"
GRUB_THEME="/boot/grub/themes/hikmah-grub/theme.txt"
HGRUB_DEF

echo "=== HARD VERIFICATION (ALL BUILT STRICTLY FROM GITHUB) ==="
for req in lightdm Xorg xfwm4 xfdesktop thunar calamares mkfs.fat mkfs.ext4 unsquashfs rsync grub-install efibootmgr hikmah-greeter hikmah-store hikmah-settings markaz; do
    command -v "$req" >/dev/null 2>&1 || [ -x "/usr/sbin/$req" ] || { echo "[FATAL] Missing binary: $req"; exit 1; }
    echo "  [VERIFIED] $req"
done
[ -x /usr/local/sbin/hikmah-grub-install ] || { echo "[FATAL] Missing hikmah-grub-install"; exit 1; }
[ -f /usr/lib/grub/x86_64-efi/modinfo.sh ] || { echo "[FATAL] Missing x86_64-efi GRUB modules"; exit 1; }
[ -f /usr/lib/grub/i386-pc/modinfo.sh ] || { echo "[FATAL] Missing i386-pc GRUB modules"; exit 1; }
echo "  [VERIFIED] GRUB UEFI + BIOS modules & hikmah-grub-install"
echo "=== ALL INSTALLED HIKMAH PACKAGES & BINARIES ==="
dpkg-query -W -f="  [PKG] \${Package} (\${Version})\n" "hikmah-*" markaz 2>/dev/null || true
ls -1 /usr/bin/hikmah-* /usr/sbin/hikmah-* /usr/local/bin/hikmah-* 2>/dev/null | sed "s/^/  [BIN] /" || true
rm -rf /tmp/gh-debs /tmp/gh-overlay /tmp/gh-kernel.deb /var/cache/apt/archives/*.deb /var/lib/apt/lists/*
'

# 6. Verify Kernel & Compress SquashFS (zstd)
echo "[6/7] Verifying kernel & compressing filesystem.squashfs (zstd)..."
cleanup
VMLINUZ=$(ls -1 "$CHROOT"/boot/vmlinuz-* 2>/dev/null | sort -V | tail -n 1 || true)
INITRD=$(ls -1 "$CHROOT"/boot/initrd.img-* 2>/dev/null | sort -V | tail -n 1 || true)
[ -f "$VMLINUZ" ] && [ -f "$INITRD" ] || { echo "[FATAL] Kernel ya initrd missing! Aborted."; exit 1; }
echo "  [OK] Kernel: $(basename "$VMLINUZ") | Initrd: $(basename "$INITRD")"

cp -f "$VMLINUZ" "$STAGE/live/vmlinuz"
cp -f "$INITRD"  "$STAGE/live/initrd.img"
mksquashfs "$CHROOT" "$STAGE/live/filesystem.squashfs" -comp zstd -Xcompression-level 15

# 7. Pack Hybrid UEFI + BIOS ISO using GRUB assets strictly from CHROOT & GITHUB
echo "[7/7] Packing hybrid UEFI + BIOS ISO (100% chroot + GitHub GRUB assets)..."
cp -a "$CHROOT/usr/lib/grub/i386-pc"    "$STAGE/boot/grub/"
cp -a "$CHROOT/usr/lib/grub/x86_64-efi" "$STAGE/boot/grub/"

if [ -d "$CHROOT/boot/grub/themes/hikmah-grub" ]; then
    cp -a "$CHROOT/boot/grub/themes/hikmah-grub" "$STAGE/boot/grub/themes/"
elif [ -d "$GH_OS/overlay/boot/grub/themes/hikmah-grub" ]; then
    cp -a "$GH_OS/overlay/boot/grub/themes/hikmah-grub" "$STAGE/boot/grub/themes/"
fi

TTF_CH=$(find "$CHROOT/usr/share/fonts" -name "DejaVuSans.ttf" 2>/dev/null | head -n 1 || true)
if [ -f "$CHROOT/usr/share/grub/unicode.pf2" ]; then
    cp -f "$CHROOT/usr/share/grub/unicode.pf2" "$STAGE/boot/grub/fonts/unicode.pf2"
elif [ -n "$TTF_CH" ]; then
    grub-mkfont -s 16 -o "$STAGE/boot/grub/fonts/unicode.pf2" "$TTF_CH"
fi
if [ -n "$TTF_CH" ] && [ -d "$STAGE/boot/grub/themes/hikmah-grub" ]; then
    [ -f "$STAGE/boot/grub/themes/hikmah-grub/hikmah-20.pf2" ] || grub-mkfont -s 20 -n "HikmahUI" -o "$STAGE/boot/grub/themes/hikmah-grub/hikmah-20.pf2" "$TTF_CH" 2>/dev/null || true
    [ -f "$STAGE/boot/grub/themes/hikmah-grub/hikmah-16.pf2" ] || grub-mkfont -s 16 -n "HikmahUI Bold" -o "$STAGE/boot/grub/themes/hikmah-grub/hikmah-16.pf2" "$TTF_CH" 2>/dev/null || true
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

set gfxmode=1920x1080x32,1920x1080,1600x900x32,1366x768x32,1280x800x32,1280x720x32,auto
set gfxpayload=keep

if loadfont ($root)/boot/grub/fonts/unicode.pf2; then
    terminal_output gfxterm
fi
if [ -f ($root)/boot/grub/themes/hikmah-grub/hikmah-20.pf2 ]; then
    loadfont ($root)/boot/grub/themes/hikmah-grub/hikmah-20.pf2
fi
if [ -f ($root)/boot/grub/themes/hikmah-grub/hikmah-16.pf2 ]; then
    loadfont ($root)/boot/grub/themes/hikmah-grub/hikmah-16.pf2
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
cat "$CHROOT/usr/lib/grub/i386-pc/cdboot.img" "$WORK/core.img" > "$STAGE/boot/grub/bios.img"

xorriso -as mkisofs \
    -iso-level 3 -full-iso9660-filenames -volid "HIKMAH_OS_2" \
    -eltorito-boot boot/grub/bios.img -no-emul-boot -boot-load-size 4 -boot-info-table \
    --grub2-boot-info --grub2-mbr "$CHROOT/usr/lib/grub/i386-pc/boot_hybrid.img" \
    -eltorito-alt-boot -e boot/grub/efi.img -no-emul-boot -isohybrid-gpt-basdat \
    -output "$ISO_FILE" "$STAGE"

chown -R "$REAL_USER:$REAL_USER" "$OUT_DIR"
sha256sum "$ISO_FILE" > "${ISO_FILE}.sha256"
chown "$REAL_USER:$REAL_USER" "${ISO_FILE}.sha256"

echo "=================================================================="
echo "  HIKMAH OS 2.0 (ZAHIDA) PURE GITHUB ISO READY!"
echo "  File : $ISO_FILE ($(du -h "$ISO_FILE" | awk '{print $1}'))"
echo "  Test : qemu-system-x86_64 -enable-kvm -m 2048 -smp 2 -vga virtio -cdrom \"$ISO_FILE\""
echo "=================================================================="
