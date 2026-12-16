#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
STORE_DIR="$HOME/hikmahstore"
OVERLAY_DIR="$V2_DIR/overlay"
DEB_OUT_DIR="$V2_DIR/out/debs"
SCRIPTS_DIR="$V2_DIR/scripts"
NF_VER="1.0.0"

WORK="/tmp/hikmah-files-pkg-$$"
ST_DEB="$WORK/deb"
ST_HIK="$WORK/hik"
cleanup() {
    set +e
    rm -rf "$WORK" /tmp/hikmah-files-install-$$.deb 2>/dev/null || true
}
trap cleanup EXIT

has_candidate() {
    local cand
    cand=$(apt-cache policy "$1" 2>/dev/null | awk '/Candidate:/ {print $2; exit}')
    [ -n "$cand" ] && [ "$cand" != "(none)" ]
}

sudo -v
echo "=================================================================="
echo "  HIKMAH OS 2.0 — NAUTILUS + REBOOT-PROOF D-BUS + STORE PACKAGE"
echo "=================================================================="

# 1. Install Nautilus + My Computer Extension Dependencies on Laptop
echo "[1/5] Installing GNOME Files (Nautilus) & My Computer dependencies..."
sudo apt-get update -qq
WANT=(nautilus python3-nautilus python3-gi gir1.2-gtk-4.0 gir1.2-adw-1 gvfs-backends gvfs-fuse dconf-cli libglib2.0-bin x11-xserver-utils curl gcc)
INST=()
for p in "${WANT[@]}"; do
    has_candidate "$p" && INST+=("$p") || echo "  [SKIP] $p"
done
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "${INST[@]}"
echo "  [OK] $(nautilus --version 2>/dev/null || echo 'Nautilus installed')"

mkdir -p "$HOME/.local/share/nautilus-python/extensions" "$OVERLAY_DIR/etc/skel/.local/share/nautilus-python/extensions"
if [ -n "$(ls -A "$OVERLAY_DIR/etc/skel/.local/share/nautilus-python/extensions" 2>/dev/null)" ]; then
    cp -a "$OVERLAY_DIR/etc/skel/.local/share/nautilus-python/extensions"/. "$HOME/.local/share/nautilus-python/extensions/"
elif [ -z "$(ls -A "$HOME/.local/share/nautilus-python/extensions" 2>/dev/null)" ]; then
    curl -fsSL https://raw.githubusercontent.com/yannmasoch/nautilus-my-computer/main/install.sh | sh || true
fi
[ -n "$(ls -A "$HOME/.local/share/nautilus-python/extensions" 2>/dev/null)" ] && \
    cp -a "$HOME/.local/share/nautilus-python/extensions"/. "$OVERLAY_DIR/etc/skel/.local/share/nautilus-python/extensions/"

# 2. Make Nautilus D-Bus Bridge 100% Reboot-Proof (/usr/local/share/dbus-1 + systemd --user)
echo "[2/5] Installing Reboot-Proof D-Bus overrides & systemd --user services..."
mkdir -p \
    "$HOME/.local/share/dbus-1/services" \
    "$HOME/.config/systemd/user" \
    "$HOME/.config/xfce4" \
    "$HOME/.config/autostart" \
    "$OVERLAY_DIR/usr/local/share/dbus-1/services" \
    "$OVERLAY_DIR/etc/systemd/user" \
    "$OVERLAY_DIR/etc/skel/.local/share/dbus-1/services"

cat << 'DB1_EOF' > "$OVERLAY_DIR/usr/local/share/dbus-1/services/org.xfce.FileManager.service"
[D-BUS Service]
Name=org.xfce.FileManager
Exec=/usr/local/bin/hikmah-fm-bridge
DB1_EOF

cat << 'DB2_EOF' > "$OVERLAY_DIR/usr/local/share/dbus-1/services/org.freedesktop.FileManager1.service"
[D-BUS Service]
Name=org.freedesktop.FileManager1
Exec=/usr/bin/nautilus --gapplication-service
DB2_EOF

sudo mkdir -p /usr/local/share/dbus-1/services /etc/systemd/user
sudo cp -f "$OVERLAY_DIR/usr/local/share/dbus-1/services/org.xfce.FileManager.service" /usr/local/share/dbus-1/services/
sudo cp -f "$OVERLAY_DIR/usr/local/share/dbus-1/services/org.freedesktop.FileManager1.service" /usr/local/share/dbus-1/services/
cp -f "$OVERLAY_DIR/usr/local/share/dbus-1/services/org.xfce.FileManager.service" "$HOME/.local/share/dbus-1/services/"
cp -f "$OVERLAY_DIR/usr/local/share/dbus-1/services/org.freedesktop.FileManager1.service" "$HOME/.local/share/dbus-1/services/"
cp -f "$OVERLAY_DIR/usr/local/share/dbus-1/services/org.xfce.FileManager.service" "$OVERLAY_DIR/etc/skel/.local/share/dbus-1/services/"
cp -f "$OVERLAY_DIR/usr/local/share/dbus-1/services/org.freedesktop.FileManager1.service" "$OVERLAY_DIR/etc/skel/.local/share/dbus-1/services/"

cat << 'SD1_EOF' > "$OVERLAY_DIR/etc/systemd/user/hikmah-fm-bridge.service"
[Unit]
Description=Hikmah OS XFCE-to-Nautilus FileManager D-Bus Bridge
After=dbus.service graphical-session.target

[Service]
Type=simple
ExecStartPre=-/usr/bin/pkill -x thunar
ExecStartPre=-/usr/bin/pkill -x Thunar
ExecStart=/usr/local/bin/hikmah-fm-bridge
Restart=always
RestartSec=1

[Install]
WantedBy=default.target
SD1_EOF

cat << 'SD2_EOF' > "$OVERLAY_DIR/etc/systemd/user/hikmah-nautilus.service"
[Unit]
Description=Hikmah OS Nautilus FileManager1 Service
After=dbus.service graphical-session.target

[Service]
Type=simple
ExecStart=/usr/bin/nautilus --gapplication-service
Restart=on-failure
RestartSec=2

[Install]
WantedBy=default.target
SD2_EOF

cat << 'SD3_EOF' > "$OVERLAY_DIR/etc/systemd/user/hikmah-trash-watcher.service"
[Unit]
Description=Hikmah OS Live Desktop Trash Empty/Full Watcher
After=graphical-session.target

[Service]
Type=simple
ExecStart=/usr/local/bin/hikmah-trash-watcher
Restart=always
RestartSec=2

[Install]
WantedBy=default.target
SD3_EOF

for svc in hikmah-fm-bridge.service hikmah-nautilus.service hikmah-trash-watcher.service; do
    sudo cp -f "$OVERLAY_DIR/etc/systemd/user/$svc" /etc/systemd/user/
    cp -f "$OVERLAY_DIR/etc/systemd/user/$svc" "$HOME/.config/systemd/user/"
done

if [ -f "$V2_DIR/src/hikmah-trash-watcher/hikmah-trash-watcher.c" ]; then
    gcc -O2 -Wall -Wextra "$V2_DIR/src/hikmah-trash-watcher/hikmah-trash-watcher.c" -o /tmp/hikmah-tw-$$
    strip --strip-unneeded /tmp/hikmah-tw-$$ 2>/dev/null || true
    sudo mv -f /tmp/hikmah-tw-$$ /usr/local/bin/hikmah-trash-watcher
    sudo chmod 755 /usr/local/bin/hikmah-trash-watcher
fi
for b in hikmah-fm-bridge hikmah-trash-open; do
    [ -f "$OVERLAY_DIR/usr/local/bin/$b" ] && sudo cp -f "$OVERLAY_DIR/usr/local/bin/$b" "/usr/local/bin/$b" && sudo chmod 755 "/usr/local/bin/$b"
done

# Clean stale XFCE saved session Thunar entries so reboot never respawns Thunar first
if [ -d "$HOME/.cache/sessions" ]; then
    sed -i '/Thunar/d;/thunar/d' "$HOME/.cache/sessions"/xfce4-session-* 2>/dev/null || true
fi
printf 'FileManager=nautilus\n' > "$HOME/.config/xfce4/helpers.rc"
xdg-mime default org.gnome.Nautilus.desktop inode/directory 2>/dev/null || true
gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark' 2>/dev/null || true

pkill -u "$USER" -f hikmah-fm-bridge 2>/dev/null || true
pkill -u "$USER" -x hikmah-trash-watcher 2>/dev/null || true
pkill -u "$USER" -x thunar 2>/dev/null || pkill -u "$USER" -x Thunar 2>/dev/null || true
nautilus -q >/dev/null 2>&1 || true
pkill -9 -u "$USER" -x nautilus 2>/dev/null || true
rm -f "/tmp/hikmah-trash-watcher-$(id -u).pid"
sleep 0.3

systemctl --user daemon-reload
systemctl --user enable --now hikmah-fm-bridge.service hikmah-nautilus.service hikmah-trash-watcher.service
sleep 0.6

# 3. Build 'hikmah-files' v1.0.0 Meta-Package for Hikmah Store (pulls apt nautilus + My Computer + Bridge)
echo "[3/5] Building Hikmah Store package: hikmah-files_${NF_VER}_amd64.deb..."
mkdir -p \
    "$ST_DEB/DEBIAN" \
    "$ST_DEB/usr/local/bin" \
    "$ST_DEB/usr/local/share/dbus-1/services" \
    "$ST_DEB/etc/systemd/user" \
    "$ST_DEB/usr/share/icons/hicolor/scalable/apps" \
    "$ST_DEB/usr/share/hikmah/files-bundle/extensions" \
    "$DEB_OUT_DIR" "$STORE_DIR/deb" "$STORE_DIR/apps/hikmah-files/src"

cp -f /usr/local/bin/hikmah-fm-bridge /usr/local/bin/hikmah-trash-open "$ST_DEB/usr/local/bin/"
[ -x /usr/local/bin/hikmah-trash-watcher ] && cp -f /usr/local/bin/hikmah-trash-watcher "$ST_DEB/usr/local/bin/"
cp -f "$OVERLAY_DIR/usr/local/share/dbus-1/services/"*.service "$ST_DEB/usr/local/share/dbus-1/services/"
cp -f "$OVERLAY_DIR/etc/systemd/user/"hikmah-*.service "$ST_DEB/etc/systemd/user/"
for ic in hikmah-mycomputer.svg hikmah-trash-empty.svg hikmah-trash-full.svg hikmah-trash.svg; do
    [ -f "$OVERLAY_DIR/usr/share/icons/hicolor/scalable/apps/$ic" ] && \
        cp -f "$OVERLAY_DIR/usr/share/icons/hicolor/scalable/apps/$ic" "$ST_DEB/usr/share/icons/hicolor/scalable/apps/"
done
cp -f "$OVERLAY_DIR/usr/share/icons/hicolor/scalable/apps/hikmah-mycomputer.svg" "$STORE_DIR/apps/hikmah-files/src/hikmah-files.svg" 2>/dev/null || true
cp -f "$OVERLAY_DIR/usr/share/icons/hicolor/scalable/apps/hikmah-mycomputer.svg" "$ST_DEB/usr/share/icons/hicolor/scalable/apps/hikmah-files.svg" 2>/dev/null || true
[ -n "$(ls -A "$OVERLAY_DIR/etc/skel/.local/share/nautilus-python/extensions" 2>/dev/null)" ] && \
    cp -a "$OVERLAY_DIR/etc/skel/.local/share/nautilus-python/extensions"/. "$ST_DEB/usr/share/hikmah/files-bundle/extensions/"

KB=$(du -sk --exclude=DEBIAN "$ST_DEB" | awk '{print $1}')
cat << CTRL_EOF > "$ST_DEB/DEBIAN/control"
Package: hikmah-files
Version: ${NF_VER}
Section: utils
Priority: optional
Architecture: amd64
Installed-Size: ${KB}
Maintainer: Cobra Golem Tech <linux@cobragolem.in>
Depends: nautilus, python3-nautilus, python3-gi, gir1.2-gtk-4.0, gir1.2-adw-1, gvfs-backends, gvfs-fuse, dconf-cli
Description: Hikmah Files (Nautilus + My Computer + Reboot-Proof Bridge) - Installs GNOME Files, Windows 11 My PC & Live Trash Icons and Permanent XFCE D-Bus Bridge
CTRL_EOF

cat << 'POST_EOF' > "$ST_DEB/DEBIAN/postinst"
#!/bin/sh
set -e
gtk-update-icon-cache -f /usr/share/icons/hicolor 2>/dev/null || true
if [ -n "$SUDO_USER" ] && [ "$SUDO_USER" != "root" ]; then
    UHOME=$(getent passwd "$SUDO_USER" | cut -d: -f6)
    if [ -d "$UHOME" ] && [ -d /usr/share/hikmah/files-bundle/extensions ]; then
        mkdir -p "$UHOME/.local/share/nautilus-python/extensions"
        cp -a /usr/share/hikmah/files-bundle/extensions/. "$UHOME/.local/share/nautilus-python/extensions/" 2>/dev/null || true
        chown -R "$SUDO_USER:$SUDO_USER" "$UHOME/.local/share/nautilus-python" 2>/dev/null || true
    fi
fi
exit 0
POST_EOF
chmod 755 "$ST_DEB/DEBIAN/postinst"

rm -f "$DEB_OUT_DIR"/hikmah-files_*.deb "$STORE_DIR/deb"/hikmah-files_*.deb
NF_DEB="$DEB_OUT_DIR/hikmah-files_${NF_VER}_amd64.deb"
sudo dpkg-deb --build --root-owner-group "$ST_DEB" "$NF_DEB" >/dev/null
sudo chown "$USER:$USER" "$NF_DEB"

cp -f "$NF_DEB" "/tmp/hikmah-files-install-$$.deb"
sudo apt-get install -y --reinstall "/tmp/hikmah-files-install-$$.deb"
rm -f "/tmp/hikmah-files-install-$$.deb"

# 4. Publish 'hikmah-files' to Hikmah Store catalog.json + Sync GitHub
echo "[4/5] Publishing hikmah-files v${NF_VER} to Hikmah Store & GitHub..."
if [ -d "$STORE_DIR" ]; then
    cp -f "$NF_DEB" "$STORE_DIR/deb/"
    if [ -x "$SCRIPTS_DIR/store-publish.sh" ]; then
        mkdir -p "$ST_HIK/usr/local/bin" "$ST_HIK/usr/local/share/dbus-1/services" "$ST_HIK/etc/systemd/user"
        cp -f "$ST_DEB/usr/local/bin/"* "$ST_HIK/usr/local/bin/"
        cp -f "$ST_DEB/usr/local/share/dbus-1/services/"* "$ST_HIK/usr/local/share/dbus-1/services/"
        cp -f "$ST_DEB/etc/systemd/user/"* "$ST_HIK/etc/systemd/user/"
        bash "$SCRIPTS_DIR/store-publish.sh" "hikmah-files" "Hikmah Files (Nautilus)" "${NF_VER}" "Utilities" \
            "nautilus, python3-nautilus, python3-gi, gir1.2-gtk-4.0, gir1.2-adw-1, gvfs-backends" \
            "GNOME Files (Nautilus) + My Computer Extension + Windows 11 My PC & Live Trash + Reboot-Proof D-Bus Bridge" \
            "$ST_HIK" --no-push >/dev/null
    fi
fi

if [ -d "$V2_DIR/.git" ]; then
    cd "$V2_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git add -- \
        overlay/usr/local/share/dbus-1/services/ \
        overlay/etc/systemd/user/ \
        overlay/etc/skel/.local/share/dbus-1/services/ \
        overlay/etc/skel/.local/share/nautilus-python/extensions/ \
        scripts/nautilus-permanent-store.sh 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Make Nautilus + D-Bus Bridge 100% Reboot-Proof (systemd user services + /usr/local/share/dbus-1) & Add hikmah-files Store Package"
    git push -u origin main
    echo "  [OK] hikmah-v2 -> $(git log -1 --oneline)"
fi

if [ -d "$STORE_DIR/.git" ]; then
    cd "$STORE_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git add -- deb/hikmah-files_${NF_VER}_amd64.deb pool/hikmah-files_${NF_VER}_amd64.hik \
               apps/hikmah-files/src/ catalog.json README.md 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Add Hikmah Files (Nautilus + My Computer + Bridge) v${NF_VER} to Hikmah Store"
    git push -u origin main
    echo "  [OK] hikmahstore -> $(git log -1 --oneline)"
fi

# 5. Live Verification
echo ""
echo "[5/5] === PERMANENT NAUTILUS & REBOOT-PROOF VERIFICATION ==="
systemctl --user --no-pager is-active hikmah-fm-bridge.service hikmah-nautilus.service hikmah-trash-watcher.service | paste - - - | sed 's/^/  systemd --user services -> /'
echo "  org.xfce.FileManager         -> $(gdbus call --session --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus --method org.freedesktop.DBus.GetNameOwner org.xfce.FileManager 2>/dev/null || echo NONE)"
echo "  org.freedesktop.FileManager1 -> $(gdbus call --session --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus --method org.freedesktop.DBus.GetNameOwner org.freedesktop.FileManager1 2>/dev/null || echo NONE)"
echo "=================================================================="
echo "  DONE! Reboot ke baad bhi Nautilus + D-Bus Bridge 100% LIVE rahega!"
echo "=================================================================="
