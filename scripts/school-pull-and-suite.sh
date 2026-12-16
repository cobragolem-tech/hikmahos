#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
ROOTFS_DIR="$V2_DIR/rootfs"
OVERLAY_DIR="$V2_DIR/overlay"
STORE_DIR="$HOME/hikmahstore"

cleanup() {
    set +e
    for mp in "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"; do
        mountpoint -q "$mp" 2>/dev/null && sudo umount -lf "$mp" 2>/dev/null || true
    done
    rm -rf /tmp/hikmah-school-debs-$$ 2>/dev/null || true
}
trap cleanup EXIT

has_candidate() {
    local cand
    cand=$(apt-cache policy "$1" 2>/dev/null | awk '/Candidate:/ {print $2; exit}')
    [ -n "$cand" ] && [ "$cand" != "(none)" ]
}

sudo -v

echo "=================================================================="
echo "  HIKMAH OS 2.0 — SCHOOL PC SAFE GITHUB PULL + SUITE FIX"
echo "=================================================================="

# 1. Safe Fetch & Pull from GitHub FIRST (ZERO overwrite of Home-PC uploads)
echo "[1/5] Pulling latest Home-PC uploads from GitHub..."
for REPO in "$STORE_DIR" "$V2_DIR"; do
    if [ -d "$REPO/.git" ]; then
        cd "$REPO"
        git fetch origin main
        git pull --rebase --autostash origin main
        echo "  [OK] $(basename "$REPO") synced to: $(git log -1 --oneline)"
    fi
done

# 2. Print Full GitHub Apps List
echo ""
echo "[2/5] GitHub (hikmahstore) Par Uploaded Saare Apps ki List:"
if [ -d "$STORE_DIR" ]; then
    echo "  --- .hik Packages ($STORE_DIR/pool) ---"
    if ls "$STORE_DIR"/pool/*.hik >/dev/null 2>&1; then
        ls -1 "$STORE_DIR"/pool/*.hik | xargs -n1 basename | sort | nl -w2 -s'. ' | sed 's/^/    /'
        echo "  Total .hik apps: $(ls -1 "$STORE_DIR"/pool/*.hik | wc -l)"
    fi
    echo "  --- .deb Packages ($STORE_DIR/deb) ---"
    if ls "$STORE_DIR"/deb/*.deb >/dev/null 2>&1; then
        ls -1 "$STORE_DIR"/deb/*.deb | xargs -n1 basename | sort | nl -w2 -s'. ' | sed 's/^/    /'
        echo "  Total .deb packages: $(ls -1 "$STORE_DIR"/deb/*.deb | wc -l)"
    fi
fi

# 3. Install Fresh Home-PC Packages on School PC (via /tmp -> zero _apt notice)
echo ""
echo "[3/5] Installing fresh Home-PC apps on School PC..."
TMP_DEBS="/tmp/hikmah-school-debs-$$"
mkdir -p "$TMP_DEBS"

HOME_PKGS=(
    "hikmah-core-assets_"
    "markaz_"
    "hikmah-snip_"
    "hikmah-clipboard_"
    "hikmah-camera_"
)

COPIED=0
for pref in "${HOME_PKGS[@]}"; do
    f=$(ls -1 "$STORE_DIR/deb/${pref}"*.deb 2>/dev/null | sort -V | tail -n 1 || true)
    if [ -n "$f" ] && [ -f "$f" ]; then
        cp -f "$f" "$TMP_DEBS/"
        echo "  [+] Queued: $(basename "$f")"
        COPIED=$((COPIED + 1))
    fi
done

if [ "$COPIED" -gt 0 ]; then
    pkill -u "$USER" -x hikmah-clipboard 2>/dev/null || true
    rm -f "/tmp/hikmah-clipboard-$(id -u).pid"
    sudo apt-get update -qq
    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y --reinstall "$TMP_DEBS"/*.deb
    echo "  [OK] Installed $COPIED fresh packages on School PC!"
fi

if command -v xfconf-query >/dev/null 2>&1; then
    bind_key() {
        local prop="$1" cmd="$2"
        xfconf-query -c xfce4-keyboard-shortcuts -p "$prop" -n -t string -s "$cmd" 2>/dev/null || \
        xfconf-query -c xfce4-keyboard-shortcuts -p "$prop" -s "$cmd" 2>/dev/null || true
    }
    bind_key "/commands/custom/Print"             "/usr/bin/hikmah-snip"
    bind_key "/commands/custom/<Super><Shift>s"   "/usr/bin/hikmah-snip"
    bind_key "/commands/custom/<Super><Shift>S"   "/usr/bin/hikmah-snip"
    bind_key "/commands/custom/<Shift>Print"      "/usr/bin/hikmah-snip --full"
    bind_key "/commands/custom/<Super>v"          "/usr/bin/hikmah-clipboard"
    bind_key "/commands/custom/<Super>V"          "/usr/bin/hikmah-clipboard"
    bind_key "/commands/custom/<Super>period"     "/usr/bin/hikmah-clipboard --emoji"
    bind_key "/commands/custom/<Super>semicolon"  "/usr/bin/hikmah-clipboard --emoji"
fi

if [ -x /usr/bin/hikmah-clipboard ]; then
    nohup env GDK_BACKEND=x11 /usr/bin/hikmah-clipboard --daemon >/tmp/hikmah-clipboard.log 2>&1 </dev/null &
    disown
fi

# 4. Install Default Third-Party Essential Suite (Real Candidate Check — ZERO unrar error)
echo ""
echo "[4/5] Installing Default Third-Party Essential Suite (Xarchiver, Audacious, Atril, GNOME Clocks)..."
mkdir -p "$OVERLAY_DIR/etc/xdg" "$OVERLAY_DIR/usr/share/hikmah/core" "$V2_DIR/config" "$HOME/.config"

BASE_PKGS=(
    xarchiver
    thunar-archive-plugin
    zip
    unzip
    p7zip-full
    xz-utils
    bzip2
    audacious
    audacious-plugins
    atril
    gnome-clocks
)

if has_candidate unrar; then
    BASE_PKGS+=(unrar)
    RAR_PKG="unrar"
elif has_candidate unrar-free; then
    BASE_PKGS+=(unrar-free)
    RAR_PKG="unrar-free"
else
    RAR_PKG=""
fi

INSTALL_LIST=()
for p in "${BASE_PKGS[@]}"; do
    if has_candidate "$p"; then
        INSTALL_LIST+=("$p")
    else
        echo "  [SKIP] No candidate in apt repo: $p"
    fi
done

sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "${INSTALL_LIST[@]}"
echo "  [OK] Installed: ${INSTALL_LIST[*]}"

cat << 'MIME_EOF' > "$OVERLAY_DIR/etc/xdg/mimeapps.list"
[Default Applications]
audio/mpeg=audacious.desktop;
audio/mp3=audacious.desktop;
audio/flac=audacious.desktop;
audio/x-flac=audacious.desktop;
audio/wav=audacious.desktop;
audio/x-wav=audacious.desktop;
audio/ogg=audacious.desktop;
audio/opus=audacious.desktop;
audio/mp4=audacious.desktop;
audio/aac=audacious.desktop;
audio/x-m4a=audacious.desktop;
audio/x-mpegurl=audacious.desktop;
audio/x-scpls=audacious.desktop;
application/pdf=atril.desktop;
application/x-bzpdf=atril.desktop;
application/x-gzpdf=atril.desktop;
application/postscript=atril.desktop;
image/vnd.djvu=atril.desktop;
application/zip=xarchiver.desktop;
application/x-7z-compressed=xarchiver.desktop;
application/x-rar=xarchiver.desktop;
application/vnd.rar=xarchiver.desktop;
application/x-tar=xarchiver.desktop;
application/gzip=xarchiver.desktop;
application/x-compressed-tar=xarchiver.desktop;
application/x-bzip-compressed-tar=xarchiver.desktop;
application/x-xz-compressed-tar=xarchiver.desktop;
image/png=hikmah-gallery.desktop;
image/jpeg=hikmah-gallery.desktop;
image/webp=hikmah-gallery.desktop;
image/gif=hikmah-gallery.desktop;
image/bmp=hikmah-gallery.desktop;
video/mp4=hikmah-gallery.desktop;
video/x-matroska=hikmah-gallery.desktop;
video/webm=hikmah-gallery.desktop;
MIME_EOF

sudo cp -f "$OVERLAY_DIR/etc/xdg/mimeapps.list" /etc/xdg/mimeapps.list
cp -f "$OVERLAY_DIR/etc/xdg/mimeapps.list" "$HOME/.config/mimeapps.list"
sudo update-desktop-database /usr/share/applications 2>/dev/null || true

mkdir -p "$HOME/.config/audacious"
if [ ! -f "$HOME/.config/audacious/config" ]; then
    printf '[audacious]\ninterface=gtkui\n' > "$HOME/.config/audacious/config"
fi

cat << LIST_EOF > "$OVERLAY_DIR/usr/share/hikmah/core/default-thirdparty-apps.list"
# Hikmah OS 2.0 (Zahida) — Pre-Installed Default Third-Party Essential Apps
thunar
xarchiver
thunar-archive-plugin
zip
unzip
p7zip-full
${RAR_PKG:-unrar-free}
xz-utils
bzip2
audacious
audacious-plugins
atril
gnome-clocks
LIST_EOF
cp -f "$OVERLAY_DIR/usr/share/hikmah/core/default-thirdparty-apps.list" "$V2_DIR/config/default-thirdparty-apps.list"

# Bake into OG rootfs if present on School PC
if [ -d "$ROOTFS_DIR/usr" ] && [ -x "$ROOTFS_DIR/usr/bin/apt-get" ]; then
    echo "  [INFO] Baking fresh Home-PC .debs + Third-Party Suite into OG rootfs..."
    sudo mount --bind /dev "$ROOTFS_DIR/dev"
    sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
    sudo mount --bind /proc "$ROOTFS_DIR/proc"
    sudo mount --bind /sys "$ROOTFS_DIR/sys"
    sudo cp -f /etc/resolv.conf "$ROOTFS_DIR/etc/resolv.conf" 2>/dev/null || true
    sudo mkdir -p "$ROOTFS_DIR/etc/xdg" "$ROOTFS_DIR/usr/share/hikmah/core" "$ROOTFS_DIR/tmp/sync-debs"
    sudo cp -f "$OVERLAY_DIR/etc/xdg/mimeapps.list" "$ROOTFS_DIR/etc/xdg/mimeapps.list"
    sudo cp -f "$OVERLAY_DIR/usr/share/hikmah/core/default-thirdparty-apps.list" "$ROOTFS_DIR/usr/share/hikmah/core/"
    sudo cp -f "$TMP_DEBS"/*.deb "$ROOTFS_DIR/tmp/sync-debs/" 2>/dev/null || true
    sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CH_SCHOOL'
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq 2>/dev/null || true
has_cand() {
    c=$(apt-cache policy "$1" 2>/dev/null | awk '/Candidate:/ {print $2; exit}')
    [ -n "$c" ] && [ "$c" != "(none)" ]
}
PKGS=""
for p in xarchiver thunar-archive-plugin zip unzip p7zip-full xz-utils bzip2 audacious audacious-plugins atril gnome-clocks; do
    has_cand "$p" && PKGS="$PKGS $p"
done
if has_cand unrar; then PKGS="$PKGS unrar"; elif has_cand unrar-free; then PKGS="$PKGS unrar-free"; fi
[ -n "$PKGS" ] && apt-get install -y $PKGS >/dev/null 2>&1 || true
if ls /tmp/sync-debs/*.deb >/dev/null 2>&1; then
    apt-get install -y --reinstall /tmp/sync-debs/*.deb >/dev/null 2>&1 || dpkg -i --force-overwrite /tmp/sync-debs/*.deb || true
fi
rm -rf /tmp/sync-debs
fc-cache -f >/dev/null 2>&1 || true
update-desktop-database /usr/share/applications /usr/local/share/applications 2>/dev/null || true
CH_SCHOOL
    sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"
    echo "  [OK] OG rootfs updated!"
fi

# 5. Safe Selective GitHub Sync (ONLY new 3rd-party suite config files — ZERO old School files touched)
echo ""
echo "[5/5] Selective GitHub Sync (ONLY new 3rd-party suite manifest & mimeapps)..."
if [ -d "$V2_DIR/.git" ]; then
    cd "$V2_DIR"
    git add -- \
        config/default-thirdparty-apps.list \
        overlay/etc/xdg/mimeapps.list \
        overlay/usr/share/hikmah/core/default-thirdparty-apps.list \
        scripts/school-pull-and-suite.sh 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Fix unrar candidate check + Add Default Third-Party Essential Suite (Xarchiver, Audacious, Atril, GNOME Clocks)"
    git push -u origin main
    echo "  [OK] hikmah-v2 -> $(git log -1 --oneline)"
fi

if [ -d "$STORE_DIR/.git" ]; then
    cd "$STORE_DIR"
    cp -f "$V2_DIR/config/default-thirdparty-apps.list" "$STORE_DIR/default-thirdparty-apps.list"
    git add -- default-thirdparty-apps.list 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Add Default Third-Party Essential Apps Manifest"
    git push -u origin main
    echo "  [OK] hikmahstore -> $(git log -1 --oneline)"
fi

echo "=================================================================="
echo "  ALL DONE! School PC + OG RootFS Synced & Default Suite Installed!"
echo "=================================================================="
