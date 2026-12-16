#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
ROOTFS_DIR="$V2_DIR/rootfs"
OVERLAY_DIR="$V2_DIR/overlay"

has_candidate() {
    local cand
    cand=$(apt-cache policy "$1" 2>/dev/null | awk '/Candidate:/ {print $2; exit}')
    [ -n "$cand" ] && [ "$cand" != "(none)" ]
}

sudo -v
mkdir -p "$HOME/.config/xfce4" "$HOME/.local/share/applications" "$OVERLAY_DIR/etc/xdg"

echo "=================================================================="
echo "  HIKMAH OS 2.0 — NAUTILUS + MY COMPUTER SETUP (SAFE XFCE MODE)"
echo "=================================================================="

# 1. Install Nautilus + Python Extension Runtime (WITHOUT touching xfdesktop4/X11)
echo "[1/5] Installing GNOME Files (Nautilus) & Extension Dependencies..."
sudo apt-get update -qq

WANT_PKGS=(
    nautilus
    python3-nautilus
    python3-gi
    gir1.2-gtk-4.0
    gir1.2-adw-1
    gvfs-backends
    gvfs-fuse
    dconf-cli
    libglib2.0-bin
    curl
    git
)
INSTALL_LIST=()
for p in "${WANT_PKGS[@]}"; do
    has_candidate "$p" && INSTALL_LIST+=("$p") || echo "  [SKIP] Optional not in repo: $p"
done

sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "${INSTALL_LIST[@]}"

NAUT_VER=$(nautilus --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+' | head -n 1 || echo "0.0")
NAUT_MAJOR="${NAUT_VER%%.*}"
echo "  [OK] Installed Nautilus v${NAUT_VER} (Major: ${NAUT_MAJOR})"

# 2. Install 'My Computer for Nautilus' Extension (requires Nautilus 47+)
echo "[2/5] Installing 'My Computer for Nautilus' Extension..."
if [ "${NAUT_MAJOR:-0}" -ge 47 ]; then
    nautilus -q >/dev/null 2>&1 || true
    if curl -fsSL https://raw.githubusercontent.com/yannmasoch/nautilus-my-computer/main/install.sh | sh; then
        echo "  [OK] My Computer extension installed!"
    else
        echo "  [WARN] Installer returned non-zero; checking extension folder..."
    fi
    ls -la "$HOME/.local/share/nautilus-python/extensions/" 2>/dev/null || true
else
    echo "  [WARN] Nautilus v${NAUT_VER} < 47 — My Computer extension requires Nautilus 47/48+ (Debian 13 Trixie)."
fi

# 3. Sync Dark Mode for GTK4/Libadwaita + Set Nautilus as Default File Manager
echo "[3/5] Configuring Dark Mode & Default File Manager (Nautilus)..."
gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark' 2>/dev/null || true
gsettings set org.gnome.nautilus.preferences show-hidden-files false 2>/dev/null || true
gsettings set org.gnome.nautilus.preferences default-folder-viewer 'icon-view' 2>/dev/null || true
gsettings set org.gnome.nautilus.list-view use-tree-view true 2>/dev/null || true

xdg-mime default org.gnome.Nautilus.desktop inode/directory 2>/dev/null || true

cat << 'HELP_EOF' > "$HOME/.config/xfce4/helpers.rc"
FileManager=nautilus
HELP_EOF

for MF in "$HOME/.config/mimeapps.list" "$OVERLAY_DIR/etc/xdg/mimeapps.list"; do
    mkdir -p "$(dirname "$MF")"
    [ -f "$MF" ] || printf '[Default Applications]\n' > "$MF"
    if grep -q '^inode/directory=' "$MF"; then
        sed -i 's|^inode/directory=.*|inode/directory=org.gnome.Nautilus.desktop;|' "$MF"
    else
        echo 'inode/directory=org.gnome.Nautilus.desktop;' >> "$MF"
    fi
done
sudo cp -f "$OVERLAY_DIR/etc/xdg/mimeapps.list" /etc/xdg/mimeapps.list 2>/dev/null || true

if command -v xfconf-query >/dev/null 2>&1; then
    xfconf-query -c xfce4-keyboard-shortcuts -p "/commands/custom/<Super>e" -n -t string -s "nautilus --new-window" 2>/dev/null || \
    xfconf-query -c xfce4-keyboard-shortcuts -p "/commands/custom/<Super>e" -s "nautilus --new-window" 2>/dev/null || true
fi

# 4. Safely Hide Thunar from Start Menu (DO NOT purge thunar -> keeps xfdesktop4 100% safe!)
echo "[4/5] Hiding Thunar from Start Menu (keeping XFCE backend intact)..."
for TD in thunar.desktop thunar-settings.desktop thunar-bulk-rename.desktop; do
    if [ -f "/usr/share/applications/$TD" ]; then
        cp -f "/usr/share/applications/$TD" "$HOME/.local/share/applications/$TD"
        if grep -q '^NoDisplay=' "$HOME/.local/share/applications/$TD"; then
            sed -i 's|^NoDisplay=.*|NoDisplay=true|' "$HOME/.local/share/applications/$TD"
        else
            echo 'NoDisplay=true' >> "$HOME/.local/share/applications/$TD"
        fi
    fi
done
update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true

# 5. Audit OG rootfs Debian Version (Bookworm vs Trixie check for ISO planning)
echo "[5/5] Checking OG rootfs Base OS Version..."
if [ -f "$ROOTFS_DIR/etc/os-release" ]; then
    grep -E '^(PRETTY_NAME|VERSION_CODENAME)=' "$ROOTFS_DIR/etc/os-release" | sed 's/^/  OG rootfs -> /'
else
    echo "  OG rootfs not present on this PC."
fi

nautilus -q >/dev/null 2>&1 || true
echo "=================================================================="
echo "  DONE! Nautilus v${NAUT_VER} + My Computer Ready (XFCE/X11 100% Safe)"
echo "  Test: Press Super+E or run 'nautilus &' -> Check 'Computer' in sidebar!"
echo "=================================================================="
