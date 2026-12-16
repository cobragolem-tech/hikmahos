#!/usr/bin/env bash
set -euo pipefail

V2_DIR="$HOME/hikmah-v2"
STORE_DIR="$HOME/hikmahstore"
OVERLAY_DIR="$V2_DIR/overlay"

echo "=================================================================="
echo "  HIKMAH OS 2.0 — SAFE SELECTIVE GITHUB PUSH (NAUTILUS + STORE)"
echo "=================================================================="

# 1. Refresh latest Nautilus My Computer extension & live settings into overlay/etc/skel
mkdir -p \
    "$OVERLAY_DIR/etc/skel/.local/share/nautilus-python/extensions" \
    "$OVERLAY_DIR/etc/skel/.local/share/dbus-1/services" \
    "$OVERLAY_DIR/etc/skel/Desktop"

if [ -d "$HOME/.local/share/nautilus-python/extensions" ] && [ -n "$(ls -A "$HOME/.local/share/nautilus-python/extensions" 2>/dev/null)" ]; then
    cp -a "$HOME/.local/share/nautilus-python/extensions"/. "$OVERLAY_DIR/etc/skel/.local/share/nautilus-python/extensions/"
fi
if [ -d "$HOME/.local/share/nautilus-my-computer" ]; then
    mkdir -p "$OVERLAY_DIR/etc/skel/.local/share/nautilus-my-computer"
    cp -a "$HOME/.local/share/nautilus-my-computer"/. "$OVERLAY_DIR/etc/skel/.local/share/nautilus-my-computer/"
fi
if [ -d "$HOME/.config/nautilus-my-computer" ]; then
    mkdir -p "$OVERLAY_DIR/etc/skel/.config/nautilus-my-computer"
    cp -a "$HOME/.config/nautilus-my-computer"/. "$OVERLAY_DIR/etc/skel/.config/nautilus-my-computer/"
fi

# 2. Push hikmah-v2 (Strict allowlist — zero outdated/junk files touched)
if [ -d "$V2_DIR/.git" ]; then
    echo ""
    echo ">>> [1/2] Syncing hikmah-v2 (cobragolem-tech/hikmahos)..."
    cd "$V2_DIR"
    git fetch origin main
    git pull --rebase --autostash origin main

    git rm -q --ignore-unmatch \
        "overlay/etc/skel/Desktop/My Hikmah.desktop" \
        "overlay/etc/skel/Desktop/Recycle Bin.desktop" 2>/dev/null || true

    V2_ALLOW=(
        "src/hikmah-store/Makefile"
        "src/hikmah-store/hikmah-store.h"
        "src/hikmah-store/hs_icons.c"
        "src/hikmah-store/hs_backend.c"
        "src/hikmah-store/hs_store_ui.c"
        "src/hikmah-store/hikmah-store.svg"
        "src/hikmah-trash-watcher/hikmah-trash-watcher.c"
        "src/hikmah-snip/hikmah-snip.h"
        "src/hikmah-snip/hs_ui.c"
        "overlay/usr/share/applications/hikmah-store.desktop"
        "overlay/usr/share/icons/hicolor/scalable/apps/hikmah-mycomputer.svg"
        "overlay/usr/share/icons/hicolor/scalable/apps/hikmah-trash-empty.svg"
        "overlay/usr/share/icons/hicolor/scalable/apps/hikmah-trash-full.svg"
        "overlay/usr/share/icons/hicolor/scalable/apps/hikmah-trash.svg"
        "overlay/etc/skel/Desktop/My PC.desktop"
        "overlay/etc/skel/Desktop/Trash.desktop"
        "overlay/etc/skel/.local/share/dbus-1/services/org.freedesktop.FileManager1.service"
        "overlay/etc/skel/.local/share/dbus-1/services/org.xfce.FileManager.service"
        "overlay/etc/skel/.local/share/applications"
        "overlay/etc/skel/.local/share/nautilus-python/extensions"
        "overlay/etc/skel/.local/share/nautilus-my-computer"
        "overlay/etc/skel/.config/nautilus-my-computer"
        "overlay/etc/skel/.config/xfce4/helpers.rc"
        "overlay/etc/skel/.config/autostart/thunar.desktop"
        "overlay/etc/xdg/autostart/hikmah-nautilus-service.desktop"
        "overlay/etc/xdg/autostart/hikmah-fm-bridge.desktop"
        "overlay/etc/xdg/autostart/hikmah-trash-watcher.desktop"
        "overlay/etc/xdg/mimeapps.list"
        "overlay/usr/local/bin/hikmah-trash-open"
        "overlay/usr/local/bin/hikmah-fm-bridge"
        "overlay/usr/share/hikmah/core/default-thirdparty-apps.list"
        "config/default-thirdparty-apps.list"
        "scripts/store-p1-core.sh"
        "scripts/store-p2-backend.sh"
        "scripts/store-p3-ui-build.sh"
        "scripts/setup-nautilus-mycomputer.sh"
        "scripts/nautilus-default-and-push.sh"
        "scripts/win11-mypc-trash-setup.sh"
        "scripts/fix-desktop-folders-nautilus.sh"
        "scripts/push-nautilus-store-sync.sh"
    )

    for p in "${V2_ALLOW[@]}"; do
        [ -e "$p" ] && git add -- "$p"
    done

    if git diff --cached --quiet; then
        echo "  [INFO] hikmah-v2 already up to date (koi naya staged change nahi)."
    else
        git diff --cached --stat
        git commit -m "Sync Final Working Setup: Nautilus + My Computer, Win11 My PC & Live Trash, D-Bus Bridge & Hikmah Store v1.0.0"
    fi
    git push -u origin main
    echo "  [OK] hikmah-v2 HEAD -> $(git log -1 --oneline)"
fi

# 3. Push hikmahstore (Only Store, Snip, Camera & Default Third-Party Manifest)
if [ -d "$STORE_DIR/.git" ]; then
    echo ""
    echo ">>> [2/2] Syncing hikmahstore (cobragolem-tech/hikmahstore)..."
    cd "$STORE_DIR"
    git fetch origin main
    git pull --rebase --autostash origin main

    [ -f "$V2_DIR/config/default-thirdparty-apps.list" ] && \
        cp -f "$V2_DIR/config/default-thirdparty-apps.list" "$STORE_DIR/default-thirdparty-apps.list"

    STORE_ALLOW=(
        "catalog.json"
        "README.md"
        "default-thirdparty-apps.list"
        "deb/hikmah-store_1.0.0_amd64.deb"
        "deb/hikmah-camera_1.0.1_amd64.deb"
        "deb/hikmah-snip_1.0.3_amd64.deb"
        "pool/hikmah-store_1.0.0_amd64.hik"
        "pool/hikmah-camera_1.0.1_amd64.hik"
        "pool/hikmah-snip_1.0.3_amd64.hik"
        "apps/hikmah-store/src"
        "apps/hikmah-camera/src"
        "apps/hikmah-snip/src"
    )

    for p in "${STORE_ALLOW[@]}"; do
        [ -e "$p" ] && git add -- "$p"
    done

    if git diff --cached --quiet; then
        echo "  [INFO] hikmahstore already up to date (koi naya staged change nahi)."
    else
        git diff --cached --stat
        git commit -m "Sync Hikmah Store v1.0.0, Camera v1.0.1, Snip v1.0.3 & Nautilus Third-Party Manifest"
    fi
    git push -u origin main
    echo "  [OK] hikmahstore HEAD -> $(git log -1 --oneline)"
fi

echo ""
echo "=================================================================="
echo "  GITHUB SYNC VERIFICATION (Last 3 Commits per Repo)"
echo "=================================================================="
[ -d "$V2_DIR/.git" ]    && echo "--- hikmah-v2 ---"    && git -C "$V2_DIR" log -3 --oneline
[ -d "$STORE_DIR/.git" ] && echo "--- hikmahstore ---"  && git -C "$STORE_DIR" log -3 --oneline
echo "=================================================================="
