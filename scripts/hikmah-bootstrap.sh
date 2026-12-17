#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

# ==============================================================================
#  HIKMAH OS 2.0 (ZAHIDA) — 1-COMMAND FRESH DEBIAN 13 BASE BOOTSTRAP
#  Run on any fresh Debian 13 (Trixie) minimal CLI install:
#    curl -fsSL https://raw.githubusercontent.com/cobragolem-tech/hikmahos/main/scripts/hikmah-bootstrap.sh | bash
# ==============================================================================

V2_DIR="$HOME/hikmah-v2"
STORE_DIR="$HOME/hikmahstore"
V2_REPO="https://github.com/cobragolem-tech/hikmahos.git"
STORE_REPO="https://github.com/cobragolem-tech/hikmahstore.git"
OS_NAME="Hikmah OS"
OS_VER="2.0"
OS_CODENAME="Zahida"

sudo -v
echo "=================================================================="
echo "  HIKMAH OS ${OS_VER} (${OS_CODENAME}) — CLEAN BASE DEBIAN BOOTSTRAP"
echo "=================================================================="

# 1. Install ONLY Lean Core Stack (--no-install-recommends = ZERO XFCE Bloat!)
echo "[1/7] Installing lean X11 + XFCE Core + Audio + Network + Flatpak (zero bloat)..."
sudo apt-get update -qq
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    xorg xserver-xorg-input-libinput x11-xserver-utils dbus-x11 policykit-1-gnome \
    lightdm xfwm4 xfdesktop4 xfce4-session xfce4-settings xfconf xfsettingsd \
    thunar thunar-archive-plugin thunar-volman gvfs gvfs-backends gvfs-fuse \
    network-manager pipewire pipewire-audio wireplumber pavucontrol \
    plymouth plymouth-themes grub2-common flatpak mugshot \
    fonts-dejavu-core fonts-noto-color-emoji tango-icon-theme hicolor-icon-theme \
    git curl ca-certificates python3 libgtk-3-0t64 libvte-2.91-0 liblightdm-gobject-1-0 libpam0g

# Explicitly ensure XFCE bloat apps are never present
sudo DEBIAN_FRONTEND=noninteractive apt-get purge -y \
    xfce4-terminal xfce4-clipman xfce4-clipman-plugin mousepad parole ristretto \
    xfce4-notes xfce4-taskmanager gnome-software xterm 2>/dev/null || true
sudo DEBIAN_FRONTEND=noninteractive apt-get autoremove -y >/dev/null 2>&1 || true

# 2. Clone / Sync Hikmah OS & Hikmah Store Repos
echo "[2/7] Pulling latest Hikmah OS source & Store .deb packages from GitHub..."
if [ -d "$V2_DIR/.git" ]; then
    git -C "$V2_DIR" pull --rebase --autostash origin main
else
    git clone "$V2_REPO" "$V2_DIR"
fi
if [ -d "$STORE_DIR/.git" ]; then
    git -C "$STORE_DIR" pull --rebase --autostash origin main
else
    git clone "$STORE_REPO" "$STORE_DIR"
fi

# 3. Install ALL Official Hikmah OS .deb Packages from hikmahstore/deb
echo "[3/7] Installing all official Hikmah OS 2.0 apps & system packages..."
DEBS=()
for f in "$STORE_DIR"/deb/*.deb; do
    [ -f "$f" ] && DEBS+=("$f")
done
if [ "${#DEBS[@]}" -gt 0 ]; then
    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y --reinstall "${DEBS[@]}"
    echo "  [OK] Installed ${#DEBS[@]} Hikmah OS packages!"
fi

# 4. Apply Clean System Overlays (LightDM, Touchpad, Plymouth, Thunar, Desktop Icons, Flathub API)
echo "[4/7] Applying Hikmah OS system configs (LightDM, Touchpad, Thunar, Desktop, Plymouth)..."
OV="$V2_DIR/overlay"
sudo mkdir -p /etc/lightdm/lightdm.conf.d /etc/X11/xorg.conf.d /etc/plymouth \
              /etc/sysctl.d /etc/pam.d /etc/xdg/autostart /usr/local/bin \
              /var/cache/hikmah-greeter/avatars /etc/xdg/xfce4/xfconf/xfce-perchannel-xml \
              /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml
sudo chmod 1777 /var/cache/hikmah-greeter /var/cache/hikmah-greeter/avatars

[ -f "$OV/etc/lightdm/lightdm.conf.d/99-hikmah-greeter.conf" ] && sudo cp -f "$OV/etc/lightdm/lightdm.conf.d/99-hikmah-greeter.conf" /etc/lightdm/lightdm.conf.d/
[ -f "$OV/etc/X11/xorg.conf.d/40-hikmah-touchpad.conf" ]       && sudo cp -f "$OV/etc/X11/xorg.conf.d/40-hikmah-touchpad.conf"       /etc/X11/xorg.conf.d/
[ -f "$OV/etc/plymouth/plymouthd.conf" ]                       && sudo cp -f "$OV/etc/plymouth/plymouthd.conf"                       /etc/plymouth/
[ -f "$OV/etc/sysctl.d/20-hikmah-quiet-boot.conf" ]            && sudo cp -f "$OV/etc/sysctl.d/20-hikmah-quiet-boot.conf"            /etc/sysctl.d/
[ -f "$OV/etc/pam.d/hikmah-lock" ]                             && sudo cp -f "$OV/etc/pam.d/hikmah-lock"                             /etc/pam.d/
[ -f "$OV/etc/xdg/autostart/hikmah-avatar-sync.desktop" ]      && sudo cp -f "$OV/etc/xdg/autostart/hikmah-avatar-sync.desktop"      /etc/xdg/autostart/
[ -f "$OV/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml" ] && {
    sudo cp -f "$OV/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml" /etc/xdg/xfce4/xfconf/xfce-perchannel-xml/
    sudo cp -f "$OV/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml" /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/
}
for bin in hikmah-lock hikmah-set-avatar hikmah-flathub-api; do
    [ -f "$OV/usr/local/bin/$bin" ] && sudo cp -f "$OV/usr/local/bin/$bin" "/usr/local/bin/$bin" && sudo chmod 755 "/usr/local/bin/$bin"
done

mkdir -p "$HOME/.config/xfce4"
printf 'FileManager=Thunar\nTerminalEmulator=markaz\n' > "$HOME/.config/xfce4/helpers.rc"
sudo mkdir -p /etc/skel/.config/xfce4
sudo cp -f "$HOME/.config/xfce4/helpers.rc" /etc/skel/.config/xfce4/helpers.rc
sudo update-alternatives --install /usr/bin/x-terminal-emulator x-terminal-emulator /usr/bin/markaz 90 2>/dev/null || true
sudo update-alternatives --set x-terminal-emulator /usr/bin/markaz 2>/dev/null || true
sudo systemctl enable lightdm NetworkManager >/dev/null 2>&1 || true

# 5. Brand OS Identity (/etc/os-release, /etc/lsb-release, /etc/issue)
echo "[5/7] Branding OS identity -> ${OS_NAME} ${OS_VER} (${OS_CODENAME})..."
sudo tee /etc/os-release >/dev/null << OSREL_EOF
PRETTY_NAME="${OS_NAME} ${OS_VER} (${OS_CODENAME})"
NAME="${OS_NAME}"
VERSION_ID="${OS_VER}"
VERSION="${OS_VER} (${OS_CODENAME})"
VERSION_CODENAME=zahida
ID=hikmah
ID_LIKE=debian
HOME_URL="https://linux.cobragolem.in/"
SUPPORT_URL="https://github.com/cobragolem-tech/hikmahos"
BUG_REPORT_URL="https://github.com/cobragolem-tech/hikmahos/issues"
OSREL_EOF

sudo tee /etc/lsb-release >/dev/null << LSB_EOF
DISTRIB_ID=HikmahOS
DISTRIB_RELEASE=${OS_VER}
DISTRIB_CODENAME=${OS_CODENAME}
DISTRIB_DESCRIPTION="${OS_NAME} ${OS_VER} (${OS_CODENAME})"
LSB_EOF
printf '%s %s (%s) \\n \\l\n\n' "$OS_NAME" "$OS_VER" "$OS_CODENAME" | sudo tee /etc/issue >/dev/null

# 6. Configure Flathub + Local AppStream Index
echo "[6/7] Enabling Flathub & indexing AppStream catalog..."
sudo flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak update --appstream -y >/dev/null 2>&1 || sudo flatpak update --appstream -y >/dev/null 2>&1 || true
[ -x /usr/local/bin/hikmah-flathub-api ] && /usr/local/bin/hikmah-flathub-api index --force >/dev/null 2>&1 || true

# 7. Configure Silent Boot + GRUB2 Theme + Plymouth Default
echo "[7/7] Finalizing Silent Boot, GRUB2 Theme & Plymouth initramfs..."
if [ -f /etc/default/grub ]; then
    sudo python3 - << 'PY_BOOT_GRUB'
import re
p = "/etc/default/grub"
s = open(p).read()
def set_kv(src, key, val):
    pat = r'^#?' + re.escape(key) + r'=.*$'
    line = f'{key}={val}'
    return re.sub(pat, line, src, count=1, flags=re.M) if re.search(pat, src, re.M) else src.rstrip() + "\n" + line + "\n"
s = set_kv(s, "GRUB_TIMEOUT", "3")
s = set_kv(s, "GRUB_DISTRIBUTOR", '"Hikmah OS"')
s = set_kv(s, "GRUB_THEME", '"/boot/grub/themes/hikmah-grub/theme.txt"')
s = set_kv(s, "GRUB_CMDLINE_LINUX_DEFAULT", '"quiet splash loglevel=0 rd.systemd.show_status=false udev.log_level=0 vt.global_cursor_default=0"')
s = set_kv(s, "GRUB_GFXMODE", "1920x1080,1366x768,auto")
s = set_kv(s, "GRUB_GFXPAYLOAD_LINUX", "keep")
open(p, "w").write(s)
PY_BOOT_GRUB
    [ -f /etc/grub.d/10_linux ] && sudo sed -i 's/^[[:space:]]*quiet_boot="0"/quiet_boot="1"/' /etc/grub.d/10_linux 2>/dev/null || true
    sudo update-grub >/dev/null 2>&1 || true
fi
sudo plymouth-set-default-theme -R hikmah-boot >/dev/null 2>&1 || true

echo "=================================================================="
echo "  HIKMAH OS 2.0 (ZAHIDA) CLEAN BASE READY!"
echo "  - Zero XFCE bloat, Pure Thunar, Markaz, Hikmah Store + Flathub"
echo "  - Next (Optional): Install custom kernel 'linux-image-*-hikmah-zahida.deb'"
echo "  - Reboot now to boot straight into Hikmah OS 2.0!"
echo "=================================================================="
