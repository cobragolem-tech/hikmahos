#!/usr/bin/env bash
# ==============================================================================
# Hikmah OS 2.0 (Zahida) — Phase 1, Step 2 Black-Screen Fix (~20 seconds)
# ==============================================================================
# Root Causes Fixed:
#   1. QEMU virtio-gpu + gl=off + Xorg modesetting glamor black screen:
#        - Generates /tmp/hikmah-xorg.conf at boot with:
#          Driver "modesetting" + Option "AccelMethod" "none" + Option "ShadowFB" "true"
#          (auto-falls back to fbdev if /dev/dri/card0 is absent)
#   2. X11 local socket auth race:
#        - Launches Xorg with -ac -nolisten tcp so 'admin' connects 100% reliably
#   3. Missing SVG/MIME packages for Papirus-Dark icons & xfdesktop4:
#        - Installs librsvg2-common, shared-mime-info, desktop-file-utils, xfonts-base
#   4. Dynamic monitor wallpaper binding & persistent logs:
#        - Applies hikmah-dark.png across all xfdesktop monitor properties via xfconf-query
#        - Logs to /var/log/hikmah-xorg.log & /var/log/hikmah-session.log
#
# Usage (run as normal user; script prompts for sudo only where needed):
#   chmod +x ~/Downloads/hikmah-v2-p1-s2-fix.sh
#   bash ~/Downloads/hikmah-v2-p1-s2-fix.sh
# ==============================================================================

set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

REAL_USER="${SUDO_USER:-$USER}"
REAL_HOME="$(eval echo "~$REAL_USER")"
V2_DIR="$REAL_HOME/hikmah-v2"
OVERLAY_DIR="$V2_DIR/overlay"
ROOTFS_DIR="$V2_DIR/rootfs"
OUT_DIR="$V2_DIR/out"
SCRIPTS_DIR="$V2_DIR/scripts"

ROOT_IMG="$OUT_DIR/hikmah-v2-root.img"
MNT_DIR="/tmp/hikmah-v2-p1s2fix-mnt-$$"

cleanup() {
    set +e
    for mp in "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys" "$MNT_DIR"; do
        if mountpoint -q "$mp" 2>/dev/null; then
            sudo umount -lf "$mp" 2>/dev/null || true
        fi
    done
    rmdir "$MNT_DIR" 2>/dev/null || true
}
trap cleanup EXIT

echo "=================================================================="
echo "  Hikmah OS 2.0 (Zahida) — Phase 1 Step 2 Black-Screen Fix"
echo "=================================================================="

if [ ! -x "$ROOTFS_DIR/bin/bash" ]; then
    echo "[ERROR] $ROOTFS_DIR nahi mila! Pehle Step 1 & Step 2 run karo."
    exit 1
fi

sudo -v

# ---- 1. Install SVG Icon Loader & MIME Support inside RootFS ----
echo "[1/4] SVG icon loader (librsvg2-common) & MIME support install kar raha hoon..."
sudo cp -f /etc/resolv.conf "$ROOTFS_DIR/etc/resolv.conf" 2>/dev/null || true
sudo mount --bind /dev "$ROOTFS_DIR/dev"
sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
sudo mount --bind /proc "$ROOTFS_DIR/proc"
sudo mount --bind /sys "$ROOTFS_DIR/sys"

sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CHROOT_FIX_EOF'
export DEBIAN_FRONTEND=noninteractive
export LANG=C.UTF-8
apt-get update -qq
apt-get install -y --no-install-recommends \
    librsvg2-common \
    shared-mime-info \
    desktop-file-utils \
    xfonts-base \
    libgdk-pixbuf2.0-bin
update-mime-database /usr/share/mime 2>/dev/null || true
/usr/lib/x86_64-linux-gnu/gdk-pixbuf-2.0/gdk-pixbuf-query-loaders --update-cache 2>/dev/null || true
apt-get clean
rm -rf /var/lib/apt/lists/*
CHROOT_FIX_EOF

sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"

# ---- 2. Update Tracked Xorg Launcher & Session (Disable Broken Software Glamor!) ----
echo "[2/4] Fixed hikmah-x11-start (AccelMethod none + ShadowFB + -ac) & hikmah-session write kar raha hoon..."
mkdir -p "$OVERLAY_DIR/usr/bin" "$OVERLAY_DIR/etc/X11/xorg.conf.d"

cat << 'XSTART_EOF' > "$OVERLAY_DIR/usr/bin/hikmah-x11-start"
#!/bin/sh
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
export DISPLAY=":0"

mkdir -p /tmp/.X11-unix /tmp/.ICE-unix /run/user/1000 /var/log
chown admin:admin /run/user/1000
chmod 700 /run/user/1000
chmod 1777 /tmp/.X11-unix /tmp/.ICE-unix

rm -f /tmp/.X0-lock /tmp/.X11-unix/X0 /tmp/hikmah-xorg.conf

# Build clean Xorg config: disable Glamor on modesetting (prevents QEMU virtio-gpu black screen!)
if [ -e /dev/dri/card0 ]; then
    cat << 'XCONF_EOF' > /tmp/hikmah-xorg.conf
Section "Device"
    Identifier "HikmahGPU"
    Driver "modesetting"
    Option "AccelMethod" "none"
    Option "ShadowFB" "true"
EndSection
XCONF_EOF
else
    cat << 'XCONF_EOF' > /tmp/hikmah-xorg.conf
Section "Device"
    Identifier "HikmahGPU"
    Driver "fbdev"
EndSection
XCONF_EOF
fi

echo "[Hikmah X11] Starting Xorg on vt1..."
/usr/lib/xorg/Xorg :0 vt1 -config /tmp/hikmah-xorg.conf -keeptty -nolisten tcp -ac -noreset >/var/log/hikmah-xorg.log 2>&1 &
XORG_PID=$!

# Wait up to 8 seconds for X11 socket
WAIT=0
while [ ! -S /tmp/.X11-unix/X0 ] && [ "$WAIT" -lt 80 ]; do
    kill -0 "$XORG_PID" 2>/dev/null || break
    sleep 0.1
    WAIT=$((WAIT + 1))
done

if [ ! -S /tmp/.X11-unix/X0 ]; then
    echo "[ERROR] Xorg start nahi hua! Last lines of /var/log/hikmah-xorg.log:"
    tail -n 25 /var/log/hikmah-xorg.log 2>/dev/null || true
    sleep 5
    exit 1
fi

# Start Hikmah Desktop Session strictly as unprivileged user 'admin'
touch /var/log/hikmah-session.log
chown admin:admin /var/log/hikmah-session.log
su - admin -c "export DISPLAY=:0 XDG_RUNTIME_DIR=/run/user/1000; exec dbus-run-session -- /usr/bin/hikmah-session" >/var/log/hikmah-session.log 2>&1

kill "$XORG_PID" 2>/dev/null || true
wait "$XORG_PID" 2>/dev/null || true
XSTART_EOF
chmod 755 "$OVERLAY_DIR/usr/bin/hikmah-x11-start"

cat << 'XSESS_EOF' > "$OVERLAY_DIR/usr/bin/hikmah-session"
#!/bin/sh
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
export DISPLAY="${DISPLAY:-:0}"
export LANG=C.UTF-8
export XDG_CURRENT_DESKTOP="XFCE"
export XDG_CONFIG_HOME="$HOME/.config"
export XDG_CACHE_HOME="$HOME/.cache"
export GTK_THEME="Arc-Dark"

mkdir -p "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"

# Immediate visual feedback (slate-blue backdrop + clean left arrow cursor)
[ -f "$HOME/.Xresources" ] && xrdb -merge "$HOME/.Xresources" 2>/dev/null || true
xsetroot -cursor_name left_ptr 2>/dev/null || true
xsetroot -solid "#162232" 2>/dev/null || true

# Apply crisp 1280x720 resolution on whichever virtual output exists
OUT_NAME="$(xrandr 2>/dev/null | awk '/ connected/{print $1; exit}')"
if [ -n "$OUT_NAME" ]; then
    xrandr --output "$OUT_NAME" --mode 1280x720 2>/dev/null || \
        xrandr --output "$OUT_NAME" --preferred 2>/dev/null || true
fi

# Start xfconfd so xfwm4 & xfdesktop load settings cleanly
if [ -x /usr/lib/x86_64-linux-gnu/xfce4/xfconf/xfconfd ]; then
    /usr/lib/x86_64-linux-gnu/xfce4/xfconf/xfconfd &
    sleep 0.4
fi

# Start XFCE Window Manager (xfwm4)
xfwm4 --compositor=off &
WM_PID=$!
sleep 0.5

# Start xfdesktop (Desktop Icons from ~/Desktop, Drag-Drop, Wallpaper, Right-Click)
xfdesktop --disable-wm-check &
DESKTOP_PID=$!

# Dynamically bind Hikmah wallpaper to the actual monitor name detected by xfdesktop
(
    sleep 1.2
    if [ -n "$OUT_NAME" ]; then
        xfconf-query -c xfce4-desktop -p "/backdrop/screen0/monitor${OUT_NAME}/workspace0/image-style" -n -t int -s 5 2>/dev/null || true
        xfconf-query -c xfce4-desktop -p "/backdrop/screen0/monitor${OUT_NAME}/workspace0/last-image" -n -t string -s "/usr/share/hikmah/wallpapers/hikmah-dark.png" 2>/dev/null || true
        xfdesktop --reload 2>/dev/null || true
    fi
) &

# Keep session alive while desktop runs
wait "$DESKTOP_PID"
kill "$WM_PID" 2>/dev/null || true
XSESS_EOF
chmod 755 "$OVERLAY_DIR/usr/bin/hikmah-session"

# ---- 3. Apply Updated Overlay to RootFS ----
echo "[3/4] Updated overlay RootFS mein apply kar raha hoon..."
(cd "$OVERLAY_DIR" && tar -cf - .) | (cd "$ROOTFS_DIR" && sudo tar --no-same-owner -xf -)
sudo chmod 755 "$ROOTFS_DIR/usr/bin/hikmah-x11-start" "$ROOTFS_DIR/usr/bin/hikmah-session"

# ---- 4. Repack Persistent Root Disk ----
echo "[4/4] Root Disk ($ROOT_IMG) repack kar raha hoon (~10s)..."
rm -f "$ROOT_IMG"
truncate -s 2560M "$ROOT_IMG"
mkfs.ext4 -q -F -L HIKMAH_ROOT "$ROOT_IMG"

mkdir -p "$MNT_DIR"
sudo mount -o loop "$ROOT_IMG" "$MNT_DIR"
sudo cp -a "$ROOTFS_DIR"/. "$MNT_DIR"/
sync
sudo umount "$MNT_DIR"
rmdir "$MNT_DIR" 2>/dev/null || true

cp -f "$0" "$SCRIPTS_DIR/p1-s2b-x11-fix.sh" 2>/dev/null || true
chmod 755 "$SCRIPTS_DIR/p1-s2b-x11-fix.sh" 2>/dev/null || true
sudo chown -R "$REAL_USER:$REAL_USER" "$OVERLAY_DIR" "$SCRIPTS_DIR" "$OUT_DIR"

echo ""
echo "=================================================================="
echo "  BLACK-SCREEN FIX COMPLETE! Ready to Boot X11 Desktop."
echo "=================================================================="
echo "  Run QEMU : bash $SCRIPTS_DIR/run-hikmah-v2.sh"
echo "=================================================================="
