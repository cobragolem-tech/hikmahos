#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
STORE_DIR="$HOME/hikmahstore"
OVERLAY_DIR="$V2_DIR/overlay"
DEB_OUT_DIR="$V2_DIR/out/debs"
SRC_MKZ="$V2_DIR/src/markaz"

sudo -v
echo "=================================================================="
echo "  HIKMAH OS 2.0 — CLEAN NAUTILUS REMOVAL + NATIVE THUNAR + FLATHUB"
echo "=================================================================="

# 1. Stop & Disable all Nautilus / Bridge / Desktop-Pins services
echo "[1/6] Stopping & removing Nautilus D-Bus bridge, Trash watcher & Desktop pins..."
for svc in hikmah-fm-bridge.service hikmah-nautilus.service hikmah-trash-watcher.service hikmah-desktop-pins.service; do
    systemctl --user disable --now "$svc" 2>/dev/null || true
    rm -f "$HOME/.config/systemd/user/$svc"
    sudo rm -f "/etc/systemd/user/$svc"
done
systemctl --user daemon-reload 2>/dev/null || true

pkill -u "$USER" -f hikmah-fm-bridge 2>/dev/null || true
pkill -u "$USER" -x hikmah-trash-watcher 2>/dev/null || true
pkill -u "$USER" -x hikmah-desktop-pins 2>/dev/null || true
pkill -9 -u "$USER" -x nautilus 2>/dev/null || true

rm -f \
    "$HOME/.local/share/dbus-1/services/org.xfce.FileManager.service" \
    "$HOME/.local/share/dbus-1/services/org.freedesktop.FileManager1.service" \
    "$HOME/Desktop/My PC.desktop" \
    "$HOME/Desktop/Trash.desktop" \
    "$HOME/.config/hikmah/desktop-pins.conf"
rm -rf \
    "$HOME/.local/share/nautilus-python" \
    "$HOME/.local/share/glib-2.0/schemas/"*nautilus-my-computer* 2>/dev/null || true
[ -d "$HOME/.local/share/glib-2.0/schemas" ] && glib-compile-schemas "$HOME/.local/share/glib-2.0/schemas/" 2>/dev/null || true

sudo rm -f \
    /usr/local/bin/hikmah-fm-bridge \
    /usr/local/bin/hikmah-trash-open \
    /usr/local/bin/hikmah-trash-watcher \
    /usr/bin/hikmah-desktop-pins \
    /usr/local/share/dbus-1/services/org.xfce.FileManager.service \
    /usr/local/share/dbus-1/services/org.freedesktop.FileManager1.service \
    /etc/xdg/autostart/hikmah-fm-init.desktop \
    /etc/xdg/autostart/hikmah-desktop-pins.desktop \
    /usr/share/glib-2.0/schemas/*nautilus-my-computer* 2>/dev/null || true
sudo glib-compile-schemas /usr/share/glib-2.0/schemas/ 2>/dev/null || true

# 2. Purge Nautilus & Hikmah wrapper packages + Restore pure XFCE Thunar
echo "[2/6] Purging Nautilus packages & restoring pure XFCE Thunar..."
sudo DEBIAN_FRONTEND=noninteractive apt-get purge -y \
    nautilus nautilus-data python3-nautilus hikmah-files hikmah-desktop-pins 2>/dev/null || true
sudo DEBIAN_FRONTEND=noninteractive apt-get autoremove -y >/dev/null 2>&1 || true
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y thunar thunar-archive-plugin thunar-volman gvfs gvfs-backends >/dev/null

mkdir -p "$HOME/.config/xfce4" "$OVERLAY_DIR/etc/skel/.config/xfce4"
printf 'FileManager=Thunar\n' > "$HOME/.config/xfce4/helpers.rc"
printf 'FileManager=Thunar\n' > "$OVERLAY_DIR/etc/skel/.config/xfce4/helpers.rc"
xdg-mime default thunar.desktop inode/directory 2>/dev/null || true

# Update Markaz Terminal "Open File Manager Here" -> Thunar
if [ -f "$SRC_MKZ/markaz.c" ] && grep -q "nautilus --new-window" "$SRC_MKZ/markaz.c"; then
    sed -i 's|nautilus --new-window|thunar|g' "$SRC_MKZ/markaz.c"
    make -C "$SRC_MKZ" clean >/dev/null && make -C "$SRC_MKZ"
    sudo cp -f "$SRC_MKZ/markaz" /usr/bin/markaz
    echo "  [OK] Updated Markaz 'Open File Manager Here' -> Thunar!"
fi

# 3. Native XFCE Desktop Icons: User Home + Trash ON, File System OFF permanently
echo "[3/6] Setting Native XFCE Desktop Icons (Home + Trash ON, File System OFF)..."
set_xf_bool() {
    xfconf-query -c xfce4-desktop -p "$1" -n -t bool -s "$2" 2>/dev/null || \
    xfconf-query -c xfce4-desktop -p "$1" -s "$2" 2>/dev/null || true
}
set_xf_bool "/desktop-icons/file-icons/show-filesystem" false
set_xf_bool "/desktop-icons/file-icons/show-trash"      true
set_xf_bool "/desktop-icons/file-icons/show-home"       true
set_xf_bool "/desktop-icons/file-icons/show-removable"  true

mkdir -p "$OVERLAY_DIR/etc/xdg/xfce4/xfconf/xfce-perchannel-xml" "$OVERLAY_DIR/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml"
cat << 'XFDESK_XML' > "$OVERLAY_DIR/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml"
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfce4-desktop" version="1.0">
  <property name="desktop-icons" type="empty">
    <property name="file-icons" type="empty">
      <property name="show-filesystem" type="bool" value="false"/>
      <property name="show-trash" type="bool" value="true"/>
      <property name="show-home" type="bool" value="true"/>
      <property name="show-removable" type="bool" value="true"/>
    </property>
  </property>
</channel>
XFDESK_XML
cp -f "$OVERLAY_DIR/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml" \
      "$OVERLAY_DIR/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml"

xfdesktop --reload 2>/dev/null || true
echo "  [OK] Desktop now shows native User Home folder + Trash (File System hidden)!"

# 4. Install Flatpak + Official Flathub Remote
echo "[4/6] Installing Flatpak & enabling official Flathub repository..."
sudo apt-get update -qq
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y flatpak
sudo flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
echo "  [OK] Flatpak + Flathub enabled!"

# 5. Remove ALL Nautilus / hikmah-files / hikmah-desktop-pins / bridge files from GitHub repos
echo "[5/6] Removing all Nautilus / bridge / desktop-pins files from hikmah-v2 & hikmahstore..."
rm -rf \
    "$DEB_OUT_DIR"/hikmah-files_*.deb \
    "$DEB_OUT_DIR"/hikmah-desktop-pins_*.deb \
    "$V2_DIR/src/hikmah-desktop-pins" \
    "$V2_DIR/src/hikmah-trash-watcher" \
    "$OVERLAY_DIR/usr/local/bin/hikmah-fm-bridge" \
    "$OVERLAY_DIR/usr/local/bin/hikmah-trash-open" \
    "$OVERLAY_DIR/usr/local/bin/hikmah-trash-watcher" \
    "$OVERLAY_DIR/usr/local/share/dbus-1" \
    "$OVERLAY_DIR/etc/skel/.local/share/dbus-1" \
    "$OVERLAY_DIR/etc/skel/.local/share/nautilus-python" \
    "$OVERLAY_DIR/usr/share/glib-2.0/schemas/"*nautilus-my-computer* \
    "$OVERLAY_DIR/etc/systemd/user/hikmah-fm-bridge.service" \
    "$OVERLAY_DIR/etc/systemd/user/hikmah-nautilus.service" \
    "$OVERLAY_DIR/etc/systemd/user/hikmah-trash-watcher.service" \
    "$OVERLAY_DIR/etc/systemd/user/hikmah-desktop-pins.service" \
    "$OVERLAY_DIR/etc/xdg/autostart/hikmah-fm-init.desktop" \
    "$OVERLAY_DIR/etc/xdg/autostart/hikmah-desktop-pins.desktop" 2>/dev/null || true

if [ -d "$V2_DIR/.git" ]; then
    cd "$V2_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git rm -rf --ignore-unmatch \
        src/hikmah-desktop-pins \
        src/hikmah-trash-watcher \
        overlay/usr/local/bin/hikmah-fm-bridge \
        overlay/usr/local/bin/hikmah-trash-open \
        overlay/usr/local/bin/hikmah-trash-watcher \
        overlay/usr/local/share/dbus-1 \
        overlay/etc/skel/.local/share/dbus-1 \
        overlay/etc/skel/.local/share/nautilus-python \
        overlay/usr/share/glib-2.0/schemas \
        overlay/etc/systemd/user/hikmah-fm-bridge.service \
        overlay/etc/systemd/user/hikmah-nautilus.service \
        overlay/etc/systemd/user/hikmah-trash-watcher.service \
        overlay/etc/systemd/user/hikmah-desktop-pins.service \
        overlay/etc/xdg/autostart/hikmah-fm-init.desktop \
        overlay/etc/xdg/autostart/hikmah-desktop-pins.desktop \
        scripts/nautilus-permanent-store.sh \
        scripts/desktop-pins-setup.sh \
        scripts/desktop-pins-v101.sh 2>/dev/null || true
    git add -- \
        src/markaz/markaz.c \
        overlay/etc/skel/.config/xfce4/helpers.rc \
        overlay/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml \
        overlay/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml \
        scripts/clean-nautilus-to-thunar-and-flatpak.sh 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Remove Nautilus, D-Bus Bridge & Desktop Pins completely; Restore Native XFCE Thunar (Home + Trash only) & Enable Flathub"
    git push -u origin main
    echo "  [OK] hikmah-v2 synced -> $(git log -1 --oneline)"
fi

if [ -d "$STORE_DIR/.git" ]; then
    cd "$STORE_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git rm -rf --ignore-unmatch \
        deb/hikmah-files_*.deb \
        deb/hikmah-desktop-pins_*.deb \
        pool/hikmah-files_*.hik \
        pool/hikmah-desktop-pins_*.hik \
        apps/hikmah-files \
        apps/hikmah-desktop-pins 2>/dev/null || true

    if [ -f "$STORE_DIR/catalog.json" ]; then
        python3 - "$STORE_DIR/catalog.json" << 'PY_CAT_CLEAN'
import json, sys
p = sys.argv[1]
try:
    data = json.load(open(p))
    if isinstance(data, dict) and isinstance(data.get("apps"), list):
        data["apps"] = [a for a in data["apps"] if a.get("id") not in ("hikmah-files", "hikmah-desktop-pins")]
        json.dump(data, open(p, "w"), indent=2)
    elif isinstance(data, list):
        data = [a for a in data if a.get("id") not in ("hikmah-files", "hikmah-desktop-pins")]
        json.dump(data, open(p, "w"), indent=2)
except Exception as e:
    print("  [WARN] catalog.json parse skipped:", e)
PY_CAT_CLEAN
    fi

    git add -- catalog.json README.md 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Remove hikmah-files (Nautilus) & hikmah-desktop-pins from Hikmah Store"
    git push -u origin main
    echo "  [OK] hikmahstore synced -> $(git log -1 --oneline)"
fi

# 6. Audit for Next Step: Hikmah Settings Resize Bug + Non-GNOME Flatpak GUI Store Candidates
echo ""
echo "[6/6] === AUDIT FOR NEXT STEP (SETTINGS RESIZE + NON-GNOME FLATPAK STORE) ==="
echo "--- A. hikmah-settings window size & min-width constraints ---"
grep -rn -E "set_default_size|set_size_request|min-width|min-height|scrolled_window|set_resizable|set_policy" "$V2_DIR/src/hikmah-settings/" 2>/dev/null | head -n 45 || true
echo "--- B. Non-GNOME Flatpak App Store Candidates in Debian 13 ---"
apt-cache policy plasma-discover plasma-discover-backend-flatpak synaptic 2>/dev/null | grep -E "^[a-z]|Candidate:" || true
echo "--- C. Active Desktop Icons Config ---"
xfconf-query -c xfce4-desktop -p /desktop-icons/file-icons/show-home 2>/dev/null | sed 's/^/  show-home       = /'
xfconf-query -c xfce4-desktop -p /desktop-icons/file-icons/show-trash 2>/dev/null | sed 's/^/  show-trash      = /'
xfconf-query -c xfce4-desktop -p /desktop-icons/file-icons/show-filesystem 2>/dev/null | sed 's/^/  show-filesystem = /'
echo "=================================================================="
echo "  DONE! Nautilus 100% removed, Pure Thunar + Home/Trash + Flathub READY!"
echo "=================================================================="
