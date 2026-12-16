#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
STORE_DIR="$HOME/hikmahstore"
OVERLAY_DIR="$V2_DIR/overlay"

sudo -v
mkdir -p \
    "$HOME/Desktop" \
    "$HOME/.config/xfce4" \
    "$HOME/.config/autostart" \
    "$HOME/.local/share/applications" \
    "$HOME/.local/share/dbus-1/services" \
    "$HOME/.local/share/icons/hicolor/scalable/apps" \
    "$OVERLAY_DIR/etc/skel/Desktop" \
    "$OVERLAY_DIR/etc/skel/.config/xfce4" \
    "$OVERLAY_DIR/etc/skel/.config/autostart" \
    "$OVERLAY_DIR/etc/skel/.local/share/applications" \
    "$OVERLAY_DIR/etc/skel/.local/share/dbus-1/services" \
    "$OVERLAY_DIR/etc/skel/.local/share/nautilus-python/extensions" \
    "$OVERLAY_DIR/etc/xdg/autostart" \
    "$OVERLAY_DIR/usr/share/icons/hicolor/scalable/apps" \
    "$OVERLAY_DIR/usr/share/hikmah/core" \
    "$V2_DIR/config"

echo "=================================================================="
echo "  HIKMAH OS 2.0 — NAUTILUS SYSTEM-WIDE DEFAULT + MY HIKMAH SETUP"
echo "=================================================================="

# 1. Custom Dark-Studio SVG Icons for 'My Hikmah' (This PC) & 'Recycle Bin'
echo "[1/6] Creating custom SVG icons (My Hikmah + Recycle Bin)..."

cat << 'SVG_PC_EOF' > "$OVERLAY_DIR/usr/share/icons/hicolor/scalable/apps/hikmah-mycomputer.svg"
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128">
  <defs>
    <linearGradient id="pcbg" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#172338"/>
      <stop offset="100%" stop-color="#0b101b"/>
    </linearGradient>
    <linearGradient id="pcscr" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#38bdf8"/>
      <stop offset="55%" stop-color="#3b82f6"/>
      <stop offset="100%" stop-color="#6366f1"/>
    </linearGradient>
  </defs>
  <rect x="6" y="6" width="116" height="116" rx="26" fill="url(#pcbg)" stroke="#2b4064" stroke-width="3"/>
  <rect x="20" y="24" width="88" height="58" rx="9" fill="#0f172a" stroke="#64748b" stroke-width="3"/>
  <rect x="26" y="30" width="76" height="46" rx="5" fill="url(#pcscr)"/>
  <path d="M44 45 H59 V54 H44 Z M65 45 H84 V54 H65 Z M44 59 H84 V64 H44 Z" fill="rgba(255,255,255,0.88)"/>
  <rect x="54" y="82" width="20" height="11" rx="2" fill="#475569"/>
  <rect x="38" y="92" width="52" height="7" rx="3.5" fill="#94a3b8"/>
</svg>
SVG_PC_EOF

cat << 'SVG_TR_EOF' > "$OVERLAY_DIR/usr/share/icons/hicolor/scalable/apps/hikmah-trash.svg"
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128">
  <defs>
    <linearGradient id="trbg" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#1b2232"/>
      <stop offset="100%" stop-color="#0d111a"/>
    </linearGradient>
    <linearGradient id="trbin" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="#94a3b8"/>
      <stop offset="100%" stop-color="#475569"/>
    </linearGradient>
  </defs>
  <rect x="6" y="6" width="116" height="116" rx="26" fill="url(#trbg)" stroke="#334155" stroke-width="3"/>
  <rect x="46" y="24" width="36" height="8" rx="4" fill="#cbd5e1"/>
  <rect x="28" y="34" width="72" height="9" rx="4.5" fill="#e2e8f0"/>
  <path d="M35 46 H93 L86 98 A8 8 0 0 1 78 105 H50 A8 8 0 0 1 42 98 Z" fill="url(#trbin)"/>
  <line x1="52" y1="58" x2="54" y2="92" stroke="#0f172a" stroke-width="4.5" stroke-linecap="round"/>
  <line x1="64" y1="58" x2="64" y2="92" stroke="#0f172a" stroke-width="4.5" stroke-linecap="round"/>
  <line x1="76" y1="58" x2="74" y2="92" stroke="#0f172a" stroke-width="4.5" stroke-linecap="round"/>
</svg>
SVG_TR_EOF

sudo cp -f "$OVERLAY_DIR/usr/share/icons/hicolor/scalable/apps/hikmah-mycomputer.svg" /usr/share/icons/hicolor/scalable/apps/
sudo cp -f "$OVERLAY_DIR/usr/share/icons/hicolor/scalable/apps/hikmah-trash.svg"      /usr/share/icons/hicolor/scalable/apps/
cp -f "$OVERLAY_DIR/usr/share/icons/hicolor/scalable/apps/hikmah-mycomputer.svg" "$HOME/.local/share/icons/hicolor/scalable/apps/"
cp -f "$OVERLAY_DIR/usr/share/icons/hicolor/scalable/apps/hikmah-trash.svg"      "$HOME/.local/share/icons/hicolor/scalable/apps/"
sudo gtk-update-icon-cache -f /usr/share/icons/hicolor 2>/dev/null || true

# 2. Create Desktop Shortcuts: 'My Hikmah' (computer:///) & 'Recycle Bin' (trash:///)
echo "[2/6] Creating Desktop shortcuts (My Hikmah + Recycle Bin)..."

cat << 'DESK_PC_EOF' > "$OVERLAY_DIR/etc/skel/Desktop/My Hikmah.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=My Hikmah
GenericName=My Computer
Comment=Open Drives, Storage & Folders in Hikmah Files
Exec=nautilus --new-window computer:///
Icon=hikmah-mycomputer
Terminal=false
StartupNotify=true
DESK_PC_EOF

cat << 'DESK_TR_EOF' > "$OVERLAY_DIR/etc/skel/Desktop/Recycle Bin.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=Recycle Bin
GenericName=Trash
Comment=Open Deleted Files in Hikmah Files
Exec=nautilus --new-window trash:///
Icon=hikmah-trash
Terminal=false
StartupNotify=true
DESK_TR_EOF

chmod 755 "$OVERLAY_DIR/etc/skel/Desktop/My Hikmah.desktop" "$OVERLAY_DIR/etc/skel/Desktop/Recycle Bin.desktop"
cp -f "$OVERLAY_DIR/etc/skel/Desktop/My Hikmah.desktop"   "$HOME/Desktop/My Hikmah.desktop"
cp -f "$OVERLAY_DIR/etc/skel/Desktop/Recycle Bin.desktop" "$HOME/Desktop/Recycle Bin.desktop"
chmod 755 "$HOME/Desktop/My Hikmah.desktop" "$HOME/Desktop/Recycle Bin.desktop"

if command -v gio >/dev/null 2>&1; then
    gio set -t string "$HOME/Desktop/My Hikmah.desktop"   metadata::trusted true 2>/dev/null || true
    gio set -t string "$HOME/Desktop/Recycle Bin.desktop" metadata::trusted true 2>/dev/null || true
fi

# Turn OFF XFCE's hardcoded Thunar-only Desktop icons (Home/Filesystem/Trash)
if command -v xfconf-query >/dev/null 2>&1; then
    for prop in show-home show-filesystem show-trash; do
        xfconf-query -c xfce4-desktop -p "/desktop-icons/file-icons/$prop" -n -t bool -s false 2>/dev/null || \
        xfconf-query -c xfce4-desktop -p "/desktop-icons/file-icons/$prop" -s false 2>/dev/null || true
    done
fi

# 3. Override D-Bus org.freedesktop.FileManager1 (Browsers 'Show in Folder' -> Nautilus!)
echo "[3/6] Locking D-Bus FileManager1 + MIME + XFCE Helpers to Nautilus..."

cat << 'DBUS_EOF' > "$OVERLAY_DIR/etc/skel/.local/share/dbus-1/services/org.freedesktop.FileManager1.service"
[D-BUS Service]
Name=org.freedesktop.FileManager1
Exec=/usr/bin/nautilus --gapplication-service
DBUS_EOF
cp -f "$OVERLAY_DIR/etc/skel/.local/share/dbus-1/services/org.freedesktop.FileManager1.service" \
      "$HOME/.local/share/dbus-1/services/org.freedesktop.FileManager1.service"

cat << 'AUTO_N_EOF' > "$OVERLAY_DIR/etc/xdg/autostart/hikmah-nautilus-service.desktop"
[Desktop Entry]
Type=Application
Name=Hikmah Files Service
Exec=/usr/bin/nautilus --gapplication-service
Terminal=false
NoDisplay=true
X-GNOME-Autostart-enabled=true
AUTO_N_EOF
sudo cp -f "$OVERLAY_DIR/etc/xdg/autostart/hikmah-nautilus-service.desktop" /etc/xdg/autostart/

cat << 'NO_TH_EOF' > "$OVERLAY_DIR/etc/skel/.config/autostart/thunar.desktop"
[Desktop Entry]
Type=Application
Name=Thunar Daemon
Hidden=true
NO_TH_EOF
cp -f "$OVERLAY_DIR/etc/skel/.config/autostart/thunar.desktop" "$HOME/.config/autostart/thunar.desktop"

printf 'FileManager=nautilus\n' > "$OVERLAY_DIR/etc/skel/.config/xfce4/helpers.rc"
cp -f "$OVERLAY_DIR/etc/skel/.config/xfce4/helpers.rc" "$HOME/.config/xfce4/helpers.rc"

for MF in "$HOME/.config/mimeapps.list" "$OVERLAY_DIR/etc/xdg/mimeapps.list"; do
    mkdir -p "$(dirname "$MF")"
    [ -f "$MF" ] || printf '[Default Applications]\n' > "$MF"
    for kv in \
        "inode/directory=org.gnome.Nautilus.desktop;" \
        "x-scheme-handler/file=org.gnome.Nautilus.desktop;" \
        "x-scheme-handler/trash=org.gnome.Nautilus.desktop;" \
        "x-scheme-handler/computer=org.gnome.Nautilus.desktop;"
    do
        k="${kv%%=*}"
        if grep -q "^${k}=" "$MF"; then
            sed -i "s|^${k}=.*|${kv}|" "$MF"
        else
            echo "$kv" >> "$MF"
        fi
    done
done
sudo cp -f "$OVERLAY_DIR/etc/xdg/mimeapps.list" /etc/xdg/mimeapps.list
xdg-mime default org.gnome.Nautilus.desktop inode/directory 2>/dev/null || true

# Samsung-style hide: keep Thunar installed for XFCE backend, hide all its menu launchers
for TD in thunar.desktop thunar-settings.desktop thunar-bulk-rename.desktop; do
    if [ -f "/usr/share/applications/$TD" ]; then
        cp -f "/usr/share/applications/$TD" "$OVERLAY_DIR/etc/skel/.local/share/applications/$TD"
        if grep -q '^NoDisplay=' "$OVERLAY_DIR/etc/skel/.local/share/applications/$TD"; then
            sed -i 's|^NoDisplay=.*|NoDisplay=true|' "$OVERLAY_DIR/etc/skel/.local/share/applications/$TD"
        else
            echo 'NoDisplay=true' >> "$OVERLAY_DIR/etc/skel/.local/share/applications/$TD"
        fi
        cp -f "$OVERLAY_DIR/etc/skel/.local/share/applications/$TD" "$HOME/.local/share/applications/$TD"
    fi
done
update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true

# Bind Super+E -> My Hikmah (computer:///)
if command -v xfconf-query >/dev/null 2>&1; then
    xfconf-query -c xfce4-keyboard-shortcuts -p "/commands/custom/<Super>e" -n -t string -s "nautilus --new-window computer:///" 2>/dev/null || \
    xfconf-query -c xfce4-keyboard-shortcuts -p "/commands/custom/<Super>e" -s "nautilus --new-window computer:///" 2>/dev/null || true
fi

# Switch live session immediately: stop Thunar daemon & start Nautilus FileManager1 service
pkill -u "$USER" -x thunar 2>/dev/null || pkill -u "$USER" -x Thunar 2>/dev/null || true
nautilus -q >/dev/null 2>&1 || true
nohup /usr/bin/nautilus --gapplication-service >/dev/null 2>&1 </dev/null &
disown

# 4. Copy Installed 'My Computer for Nautilus' Extension into Overlay for GitHub Backup
echo "[4/6] Backing up 'My Computer for Nautilus' extension into hikmah-v2 overlay..."
EXT_SRC="$HOME/.local/share/nautilus-python/extensions"
if [ -d "$EXT_SRC" ] && [ -n "$(ls -A "$EXT_SRC" 2>/dev/null)" ]; then
    rm -rf "$OVERLAY_DIR/etc/skel/.local/share/nautilus-python/extensions"/*
    cp -a "$EXT_SRC"/. "$OVERLAY_DIR/etc/skel/.local/share/nautilus-python/extensions/"
    echo "  [OK] Copied extension files:"
    ls -1 "$OVERLAY_DIR/etc/skel/.local/share/nautilus-python/extensions" | sed 's/^/    - /'
else
    echo "  [WARN] $EXT_SRC khaali hai — extension files nahi mile."
fi

if [ -d "$HOME/.local/share/nautilus-my-computer" ]; then
    mkdir -p "$OVERLAY_DIR/etc/skel/.local/share/nautilus-my-computer"
    cp -a "$HOME/.local/share/nautilus-my-computer"/. "$OVERLAY_DIR/etc/skel/.local/share/nautilus-my-computer/"
fi

# 5. Update Default Third-Party Essential Apps Manifest
echo "[5/6] Updating default-thirdparty-apps.list with Nautilus & Python extension deps..."
cat << 'LIST_EOF' > "$OVERLAY_DIR/usr/share/hikmah/core/default-thirdparty-apps.list"
# Hikmah OS 2.0 (Zahida) — Pre-Installed Default Third-Party Essential Apps
# Primary File Manager (GNOME Files / Nautilus + My Computer Extension)
nautilus
python3-nautilus
python3-gi
gir1.2-gtk-4.0
gir1.2-adw-1
gvfs-backends
gvfs-fuse
dconf-cli

# Silent XFCE Desktop Backend + Archive Tools
thunar
xarchiver
thunar-archive-plugin
zip
unzip
p7zip-full
unrar-free
xz-utils
bzip2

# Minimal Audio Player (All Formats + Tabbed Playlists)
audacious
audacious-plugins

# Native Fast PDF & Document Viewer
atril

# Native GTK Clock, Alarm, Stopwatch & Timer
gnome-clocks
LIST_EOF
cp -f "$OVERLAY_DIR/usr/share/hikmah/core/default-thirdparty-apps.list" "$V2_DIR/config/default-thirdparty-apps.list"
[ -d "$STORE_DIR" ] && cp -f "$V2_DIR/config/default-thirdparty-apps.list" "$STORE_DIR/default-thirdparty-apps.list"

# 6. Safe Selective GitHub Sync (ONLY Nautilus, My Computer extension, Desktop shortcuts & Icons)
echo "[6/6] Syncing Nautilus + My Computer Extension + Shortcuts to GitHub..."
if [ -d "$V2_DIR/.git" ]; then
    cd "$V2_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git add -- \
        overlay/usr/share/icons/hicolor/scalable/apps/hikmah-mycomputer.svg \
        overlay/usr/share/icons/hicolor/scalable/apps/hikmah-trash.svg \
        "overlay/etc/skel/Desktop/My Hikmah.desktop" \
        "overlay/etc/skel/Desktop/Recycle Bin.desktop" \
        overlay/etc/skel/.local/share/dbus-1/services/org.freedesktop.FileManager1.service \
        overlay/etc/skel/.local/share/applications/ \
        overlay/etc/skel/.local/share/nautilus-python/extensions/ \
        overlay/etc/skel/.config/xfce4/helpers.rc \
        overlay/etc/skel/.config/autostart/thunar.desktop \
        overlay/etc/xdg/autostart/hikmah-nautilus-service.desktop \
        overlay/etc/xdg/mimeapps.list \
        overlay/usr/share/hikmah/core/default-thirdparty-apps.list \
        config/default-thirdparty-apps.list \
        scripts/setup-nautilus-mycomputer.sh \
        scripts/nautilus-default-and-push.sh 2>/dev/null || true
    [ -d "$OVERLAY_DIR/etc/skel/.local/share/nautilus-my-computer" ] && \
        git add -- overlay/etc/skel/.local/share/nautilus-my-computer/ 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Nautilus Default File Manager + My Computer Extension + My Hikmah & Recycle Bin Desktop Shortcuts"
    git push -u origin main
    echo "  [OK] hikmah-v2 -> $(git log -1 --oneline)"
fi

if [ -d "$STORE_DIR/.git" ]; then
    cd "$STORE_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git add -- default-thirdparty-apps.list 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Add Nautilus + My Computer deps to default-thirdparty-apps.list"
    git push -u origin main
    echo "  [OK] hikmahstore -> $(git log -1 --oneline)"
fi

echo "=================================================================="
echo "  DONE! NAUTILUS IS NOW SYSTEM-WIDE DEFAULT + SYNCED TO GITHUB!"
echo "  - Desktop : 'My Hikmah' (computer:///) & 'Recycle Bin' (trash:///)"
echo "  - Browsers: 'Show in Folder' now opens Nautilus via FileManager1"
echo "  - Folders : Double-clicking any Desktop folder opens Nautilus"
echo "  - Shortcut: Super + E opens 'My Hikmah' (computer:///)"
echo "=================================================================="
