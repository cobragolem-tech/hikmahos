#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

# HIKMAH OS 2.0 (ZAHIDA) — 180MB DEBIAN 13 MINBASE BOOTSTRAP
# Core Hardware Settings (Display, Multi-Monitor, Mouse, Keyboard, Accessibility, Power) KEPT!
# Zero XFCE bloat apps, Zero xfce4-panel, Zero nm-applet, Zero duplicate Start Menu icons!

V2_DIR="$HOME/hikmah-v2"
STORE_DIR="$HOME/hikmahstore"
sudo -v

echo "[1/6] Installing Lean X11 + xfwm4 + xfdesktop4 + Thunar + Core Hardware Settings..."
sudo apt-get update -qq
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    xorg xserver-xorg-input-libinput x11-xserver-utils dbus-x11 polkitd pkexec lxpolkit \
    lightdm xfwm4 xfdesktop4 xfconf xfce4-settings xfce4-power-manager \
    thunar thunar-archive-plugin thunar-volman gvfs gvfs-backends gvfs-fuse \
    network-manager pipewire pipewire-audio wireplumber \
    plymouth plymouth-themes grub2-common flatpak fastfetch mugshot \
    fonts-dejavu-core fonts-noto-color-emoji tango-icon-theme hicolor-icon-theme \
    git curl ca-certificates python3 libgtk-3-0t64 libvte-2.91-0 liblightdm-gobject-1-0 libpam0g

# Purge user-facing XFCE/GNOME bloat apps only (never remove xfce4-settings / xfce4-power-manager)
sudo DEBIAN_FRONTEND=noninteractive apt-get purge -y \
    desktop-base xfce4-panel xfce4-session xfce4-appfinder xfce4-terminal \
    xfce4-clipman xfce4-clipman-plugin xfce4-notes xfce4-taskmanager xfce4-notifyd \
    network-manager-gnome pavucontrol mousepad parole ristretto gnome-software xterm 2>/dev/null || true
sudo DEBIAN_FRONTEND=noninteractive apt-get autoremove -y >/dev/null 2>&1 || true

echo "[2/6] Cloning Hikmah OS & Hikmah Store from GitHub..."
[ -d "$V2_DIR/.git" ]    && git -C "$V2_DIR" pull --rebase --autostash origin main    || git clone https://github.com/cobragolem-tech/hikmahos.git "$V2_DIR"
[ -d "$STORE_DIR/.git" ] && git -C "$STORE_DIR" pull --rebase --autostash origin main || git clone https://github.com/cobragolem-tech/hikmahstore.git "$STORE_DIR"

echo "[3/6] Installing all official Hikmah OS 2.0 .deb packages..."
DEBS=("$STORE_DIR"/deb/*.deb)
[ -f "${DEBS[0]}" ] && sudo DEBIAN_FRONTEND=noninteractive apt-get install -y --reinstall "${DEBS[@]}"

echo "[4/6] Configuring Pure Hikmah Session & Hiding Duplicate XFCE Settings from Start Menu..."
sudo mkdir -p /usr/local/share/applications
for dfile in \
    xfce-settings-manager.desktop xfce-ui-settings.desktop xfce-display-settings.desktop \
    xfce-keyboard-settings.desktop xfce-mouse-settings.desktop xfce4-accessibility-settings.desktop \
    xfce4-power-manager-settings.desktop xfce-wm-settings.desktop xfce-wmtweaks-settings.desktop \
    xfce-workspaces-settings.desktop xfce-backdrop-settings.desktop xfce4-mime-settings.desktop \
    xfce4-color-settings.desktop thunar-settings.desktop thunar-volman-settings.desktop mugshot.desktop; do
    if [ -f "/usr/share/applications/$dfile" ]; then
        sudo cp -f "/usr/share/applications/$dfile" "/usr/local/share/applications/$dfile"
        grep -q '^NoDisplay=' "/usr/local/share/applications/$dfile" \
            && sudo sed -i 's|^NoDisplay=.*|NoDisplay=true|' "/usr/local/share/applications/$dfile" \
            || echo 'NoDisplay=true' | sudo tee -a "/usr/local/share/applications/$dfile" >/dev/null
    fi
done

sudo tee /usr/local/bin/hikmah-session >/dev/null << 'HSESS'
#!/bin/sh
export XDG_CURRENT_DESKTOP="Hikmah"
export XDG_SESSION_DESKTOP="hikmah"
export GDK_BACKEND="x11"

/usr/lib/polkitd pkexec lxpolkit/polkit-gnome-authentication-agent-1 >/dev/null 2>&1 &
xfsettingsd --daemon >/dev/null 2>&1 &
xfce4-power-manager --daemon >/dev/null 2>&1 &
xfwm4 --compositor=on >/dev/null 2>&1 &
xfdesktop >/dev/null 2>&1 &
sleep 0.3

command -v hikmah-taskbar >/dev/null 2>&1 && hikmah-taskbar >/dev/null 2>&1 &
for f in /etc/xdg/autostart/hikmah-*.desktop "$HOME/.config/autostart/"*.desktop; do
    [ -r "$f" ] || continue
    cmd=$(grep -m1 '^Exec=' "$f" | cut -d= -f2-)
    [ -n "$cmd" ] && sh -c "$cmd" >/dev/null 2>&1 &
done
wait
HSESS
sudo chmod 755 /usr/local/bin/hikmah-session

sudo mkdir -p /usr/share/xsessions
sudo rm -f /usr/share/xsessions/xfce.desktop 2>/dev/null || true
sudo tee /usr/share/xsessions/hikmah.desktop >/dev/null << 'XDESK'
[Desktop Entry]
Name=Hikmah OS
Comment=Hikmah OS 2.0 (Zahida) Desktop Session
Exec=/usr/local/bin/hikmah-session
Type=Application
DesktopNames=Hikmah
XDESK

OV="$V2_DIR/overlay"
sudo mkdir -p /etc/lightdm/lightdm.conf.d /etc/X11/xorg.conf.d /etc/plymouth /etc/sysctl.d /etc/pam.d \
              /etc/xdg/autostart /etc/xdg/fastfetch /usr/share/hikmah /usr/local/bin \
              /var/cache/hikmah-greeter/avatars /etc/xdg/xfce4/xfconf/xfce-perchannel-xml \
              /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml
sudo chmod 1777 /var/cache/hikmah-greeter /var/cache/hikmah-greeter/avatars

for rel in \
    etc/lightdm/lightdm.conf.d/99-hikmah-greeter.conf \
    etc/X11/xorg.conf.d/40-hikmah-touchpad.conf \
    etc/plymouth/plymouthd.conf \
    etc/sysctl.d/20-hikmah-quiet-boot.conf \
    etc/pam.d/hikmah-lock \
    etc/xdg/autostart/hikmah-avatar-sync.desktop \
    etc/xdg/fastfetch/config.jsonc \
    usr/share/hikmah/ascii-logo.txt; do
    [ -f "$OV/$rel" ] && sudo cp -f "$OV/$rel" "/$rel"
done
[ -f "$OV/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml" ] && {
    sudo cp -f "$OV/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml" /etc/xdg/xfce4/xfconf/xfce-perchannel-xml/
    sudo cp -f "$OV/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml" /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/
}
for b in hikmah-lock hikmah-set-avatar hikmah-flathub-api neofetch; do
    [ -f "$OV/usr/local/bin/$b" ] && sudo cp -f "$OV/usr/local/bin/$b" "/usr/local/bin/$b" && sudo chmod 755 "/usr/local/bin/$b"
done

sudo sed -i 's|^user-session=.*|user-session=hikmah|' /etc/lightdm/lightdm.conf.d/99-hikmah-greeter.conf 2>/dev/null || true
mkdir -p "$HOME/.config/xfce4" && printf 'FileManager=Thunar\nTerminalEmulator=markaz\n' > "$HOME/.config/xfce4/helpers.rc"
sudo cp -f "$HOME/.config/xfce4/helpers.rc" /etc/skel/.config/xfce4/helpers.rc
sudo update-alternatives --install /usr/bin/x-terminal-emulator x-terminal-emulator /usr/bin/markaz 90 2>/dev/null || true
sudo update-alternatives --set x-terminal-emulator /usr/bin/markaz 2>/dev/null || true
sudo systemctl enable lightdm NetworkManager >/dev/null 2>&1 || true

echo "[5/6] Branding OS Identity (Hikmah OS 2.0 Zahida + Neofetch)..."
sudo tee /etc/os-release >/dev/null << 'OSR'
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
sudo tee /etc/lsb-release >/dev/null << 'LSB'
DISTRIB_ID=HikmahOS
DISTRIB_RELEASE=2.0
DISTRIB_CODENAME=Zahida
DISTRIB_DESCRIPTION="Hikmah OS 2.0 (Zahida)"
LSB
printf 'Hikmah OS 2.0 (Zahida) \\n \\l\n\n' | sudo tee /etc/issue >/dev/null

echo "[6/6] Enabling Flathub, GRUB2 Dark Theme & Silent Plymouth Boot..."
sudo flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak update --appstream -y >/dev/null 2>&1 || sudo flatpak update --appstream -y >/dev/null 2>&1 || true
[ -x /usr/local/bin/hikmah-flathub-api ] && /usr/local/bin/hikmah-flathub-api index --force >/dev/null 2>&1 || true

if [ -f /etc/default/grub ]; then
    sudo python3 - << 'PY_BG'
import re
p = "/etc/default/grub"; s = open(p).read()
def kv(src, k, v):
    pat = r'^#?' + re.escape(k) + r'=.*$'
    return re.sub(pat, f'{k}={v}', src, count=1, flags=re.M) if re.search(pat, src, re.M) else src.rstrip()+"\n"+f'{k}={v}'+"\n"
for k, v in [("GRUB_TIMEOUT","3"),("GRUB_DISTRIBUTOR",'"Hikmah OS"'),("GRUB_THEME",'"/boot/grub/themes/hikmah-grub/theme.txt"'),
             ("GRUB_CMDLINE_LINUX_DEFAULT",'"quiet splash loglevel=0 rd.systemd.show_status=false udev.log_level=0 vt.global_cursor_default=0"'),
             ("GRUB_GFXMODE","1920x1080,1366x768,auto"),("GRUB_GFXPAYLOAD_LINUX","keep")]:
    s = kv(s, k, v)
open(p, "w").write(s)
PY_BG
    [ -f /etc/grub.d/10_linux ] && sudo sed -i 's/^[[:space:]]*quiet_boot="0"/quiet_boot="1"/' /etc/grub.d/10_linux 2>/dev/null || true
    sudo update-grub >/dev/null 2>&1 || true
fi
sudo plymouth-set-default-theme -R hikmah-boot >/dev/null 2>&1 || true
echo "=== HIKMAH OS 2.0 (ZAHIDA) READY! ==="
