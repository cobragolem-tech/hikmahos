#!/usr/bin/env bash
# ==============================================================================
# Hikmah OS 2.0 (Zahida) — Phase 1, Step 2:
#   X11 Display Server (Xorg) + xfwm4 (Window Manager) + xfdesktop4 (Desktop)
# ==============================================================================
# What Phase 1 Step 2 builds on top of Step 1 (~1-2 min first run, ~10s repack):
#   1. Installs minimal X11 + XFCE Core inside ~/hikmah-v2/rootfs:
#        - Xorg (modesetting + fbdev/vesa fallback + libinput mouse/keyboard)
#        - xfwm4 (battle-tested window manager: drag, resize, snap, Alt+Tab)
#        - xfdesktop4 (~/Desktop icons, drag-drop, marquee select, wallpaper)
#        - xfconf + dbus-x11 + Arc-Dark GTK3 theme + Papirus-Dark icons + DejaVu fonts
#        - xterm (temporary dark terminal until Phase 2 'Markaz' replaces it)
#        - STRICTLY EXCLUDES xfce4-panel & xfce4-settings (custom Hikmah Shell!)
#   2. Permanently fixes boot kernel module loading in /usr/sbin/hikmah-init:
#        - Auto-loads virtio_net (internet on boot!), virtio_gpu/drm, USB/evdev input
#   3. Configures sleek dark-mode defaults (tracked in ~/hikmah-v2/overlay/):
#        - /usr/bin/hikmah-x11-start (clean Xorg on vt1 -> desktop session as 'admin')
#        - /usr/bin/hikmah-session (starts xfwm4 + xfdesktop inside dbus-run-session)
#        - Dark GTK3 theme + calm dark Hikmah wallpaper + crisp xfwm4 Arc-Dark borders
#        - Sample Desktop launcher (Terminal Test) + right-click "Open Terminal Here"
#   4. Repacks ~/hikmah-v2/out/hikmah-v2-root.img cleanly (preserves chmod 700 /home/admin)
#
# Usage (run as normal user; script prompts for sudo only where needed):
#   chmod +x ~/Downloads/hikmah-v2-p1-s2-x11.sh
#   bash ~/Downloads/hikmah-v2-p1-s2-x11.sh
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
BOOT_ISO="$OUT_DIR/hikmah-v2-boot.iso"
MNT_DIR="/tmp/hikmah-v2-p1s2-mnt-$$"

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
echo "  Hikmah OS 2.0 (Zahida) — Phase 1, Step 2: Live X11 Desktop Core"
echo "=================================================================="

if [ ! -x "$ROOTFS_DIR/bin/bash" ] || [ ! -f "$BOOT_ISO" ]; then
    echo "[ERROR] Phase 1 Step 1 rootfs ya boot ISO nahi mila ($V2_DIR)."
    echo "        Pehle hikmah-v2-p1-s1-scratch.sh + hikmah-v2-fix-initramfs.sh run karo."
    exit 1
fi

sudo -v

# ---- 1. Install Minimal X11 + xfwm4 + xfdesktop4 inside RootFS ----
echo "[1/5] Xorg + xfwm4 + xfdesktop4 (bina xfce4-panel & xfce4-settings ke) install kar raha hoon..."

sudo cp -f /etc/resolv.conf "$ROOTFS_DIR/etc/resolv.conf" 2>/dev/null || true

sudo mount --bind /dev "$ROOTFS_DIR/dev"
sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
sudo mount --bind /proc "$ROOTFS_DIR/proc"
sudo mount --bind /sys "$ROOTFS_DIR/sys"

sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CHROOT_X11_EOF'
export DEBIAN_FRONTEND=noninteractive
export LANG=C.UTF-8

apt-get update -qq
apt-get install -y --no-install-recommends \
    xserver-xorg-core \
    xserver-xorg-legacy \
    xserver-xorg-input-libinput \
    xserver-xorg-video-fbdev \
    xserver-xorg-video-vesa \
    libgl1-mesa-dri \
    xinit \
    x11-xserver-utils \
    x11-utils \
    dbus-x11 \
    xfwm4 \
    xfdesktop4 \
    xfconf \
    exo-utils \
    libxfce4ui-utils \
    fonts-dejavu-core \
    adwaita-icon-theme \
    papirus-icon-theme \
    gtk2-engines-murrine \
    arc-theme \
    xterm \
    wmctrl

# Verify unwanted XFCE shell bloat is NOT installed
for unwanted in xfce4-panel xfce4-settings; do
    if dpkg -s "$unwanted" >/dev/null 2>&1; then
        apt-get purge -y "$unwanted" || true
    fi
done

apt-get clean
rm -rf /var/lib/apt/lists/*
CHROOT_X11_EOF

sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"
echo "  [OK] Xorg + xfwm4 + xfdesktop4 installed cleanly (zero xfce4-panel/xfce4-settings)."

# ---- 2. Generate Calm Dark Hikmah OS 2.0 Wallpaper (tracked in overlay/) ----
echo "[2/5] Dark Hikmah OS 2.0 wallpaper generate kar raha hoon..."
mkdir -p "$OVERLAY_DIR/usr/share/hikmah/wallpapers" \
         "$OVERLAY_DIR/usr/bin" \
         "$OVERLAY_DIR/usr/sbin" \
         "$OVERLAY_DIR/etc/X11" \
         "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/gtk-3.0" \
         "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/xfce4/xfconf/xfce-perchannel-xml" \
         "$OVERLAY_DIR/etc/hikmah/skel-admin/Desktop"

python3 - "$OVERLAY_DIR/usr/share/hikmah/wallpapers/hikmah-dark.png" << 'HIKMAH_WALL_EOF'
#!/usr/bin/env python3
import os, struct, sys, zlib

out_path = sys.argv[1]
os.makedirs(os.path.dirname(out_path), exist_ok=True)

W, H = 1280, 720
# Calm dark slate-navy radial gradient (#0d1117 outer -> #1a2738 subtle center glow)
raw = bytearray()
cx, cy = W * 0.5, H * 0.42
inv_rx = 1.0 / (W * 0.65)
inv_ry = 1.0 / (H * 0.72)

for y in range(H):
    raw.append(0)
    dy = (y - cy) * inv_ry
    dy2 = dy * dy
    row = bytearray(W * 3)
    idx = 0
    for x in range(W):
        dx = (x - cx) * inv_rx
        d2 = dx * dx + dy2
        t = 1.0 - d2
        if t < 0.0:
            t = 0.0
        t = t * t * (3.0 - 2.0 * t)
        row[idx]     = int(13 + 13 * t)
        row[idx + 1] = int(17 + 22 * t)
        row[idx + 2] = int(23 + 35 * t)
        idx += 3
    raw.extend(row)

def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)

ihdr = struct.pack(">IIBBBBB", W, H, 8, 2, 0, 0, 0)
png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 6)) + chunk(b"IEND", b"")
with open(out_path, "wb") as f:
    f.write(png)
print(f"[OK] Generated dark wallpaper: {out_path} ({os.path.getsize(out_path)} bytes)")
HIKMAH_WALL_EOF

# ---- 3. Write Tracked Overlay: Upgraded PID 1 Init + X11 Launcher + Session + Dark Configs ----
echo "[3/5] Tracked X11 launcher, hikmah-init (auto virtio_net/gpu/input), & dark XFCE configs write kar raha hoon..."

cat << 'EOF' > "$OVERLAY_DIR/etc/X11/Xwrapper.config"
allowed_users=anybody
needs_root_rights=yes
EOF

# Upgraded /usr/sbin/hikmah-init: auto-loads virtio_net, virtio_gpu, USB/evdev + launches X11!
cat << 'INIT_EOF' > "$OVERLAY_DIR/usr/sbin/hikmah-init"
#!/bin/sh
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
export HOME="/root"
export TERM="linux"

mount -t proc proc /proc 2>/dev/null || true
mount -t sysfs sysfs /sys 2>/dev/null || true
mount -t devtmpfs devtmpfs /dev 2>/dev/null || true
mkdir -p /dev/pts /dev/shm /run /run/dbus /tmp /tmp/.X11-unix /tmp/.ICE-unix
mount -t devpts devpts /dev/pts 2>/dev/null || true
mount -t tmpfs tmpfs /dev/shm 2>/dev/null || true
mount -t tmpfs tmpfs /run 2>/dev/null || true
mount -t tmpfs tmpfs /tmp 2>/dev/null || true
mkdir -p /tmp/.X11-unix /tmp/.ICE-unix
chmod 1777 /tmp /dev/shm /tmp/.X11-unix /tmp/.ICE-unix

mount -o remount,rw / 2>/dev/null || true
hostname -F /etc/hostname 2>/dev/null || hostname hikmah
ip link set lo up 2>/dev/null || true

# Load core GPU, USB/PS2 input, and network drivers before udev & Xorg
for mod in virtio_gpu drm_kms_helper bochs qxl uhci_hcd ehci_hcd xhci_hcd xhci_pci hid usbhid hid_generic evdev psmouse atkbd virtio_net e1000 e1000e r8169; do
    modprobe "$mod" 2>/dev/null || true
done

# Start udevd so /dev/dri/card0 and /dev/input/event* populate cleanly for Xorg
if [ -x /lib/systemd/systemd-udevd ]; then
    /lib/systemd/systemd-udevd --daemon 2>/dev/null || true
    udevadm trigger --action=add 2>/dev/null || true
    udevadm settle --timeout=3 2>/dev/null || true
fi

# Bring up Ethernet + DHCP in background (instant boot + working internet)
(
    for iface in eth0 enp0s3 ens3 enp0s2; do
        if [ -d "/sys/class/net/$iface" ]; then
            ip link set "$iface" up 2>/dev/null || true
            busybox udhcpc -b -q -i "$iface" -s /usr/share/hikmah/udhcpc.script >/dev/null 2>&1 || \
                dhclient -nw "$iface" >/dev/null 2>&1 || true
            break
        fi
    done
) &

# Start D-Bus system daemon
mkdir -p /run/dbus
rm -f /run/dbus/pid
if [ -x /usr/bin/dbus-daemon ]; then
    /usr/bin/dbus-daemon --system --fork 2>/dev/null || true
fi

# Launch Live X11 Desktop unless hikmah.cli=1 was selected in Limine
if [ -x /usr/bin/hikmah-x11-start ] && ! grep -q "hikmah.cli=1" /proc/cmdline; then
    /usr/bin/hikmah-x11-start
fi

# Fallback / Maintenance CLI Shell on tty1
clear
echo "=================================================================="
echo "  Hikmah OS 2.0 (Zahida) — Console Shell"
echo "  Users : admin (pass: admin) | root (pass: root)"
echo "  GUI   : 'sudo /usr/bin/hikmah-x11-start' | Power: 'sudo poweroff -f'"
echo "=================================================================="
while true; do
    setsid -c /bin/su - admin </dev/tty1 >/dev/tty1 2>&1 || su - admin
    sleep 1
done
INIT_EOF
chmod 755 "$OVERLAY_DIR/usr/sbin/hikmah-init"

# /usr/bin/hikmah-x11-start: starts Xorg cleanly on vt1, runs desktop session strictly as 'admin'
cat << 'XSTART_EOF' > "$OVERLAY_DIR/usr/bin/hikmah-x11-start"
#!/bin/sh
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
export DISPLAY=":0"

mkdir -p /tmp/.X11-unix /tmp/.ICE-unix /run/user/1000
chown admin:admin /run/user/1000
chmod 700 /run/user/1000
chmod 1777 /tmp/.X11-unix /tmp/.ICE-unix

rm -f /tmp/.X0-lock /tmp/.X11-unix/X0

# Launch Xorg on vt1 (auto-picks modesetting/virtio-gpu, falls back to fbdev/vesa)
/usr/lib/xorg/Xorg :0 vt1 -keeptty -nolisten tcp -noreset >/tmp/hikmah-xorg.log 2>&1 &
XORG_PID=$!

WAIT=0
while [ ! -S /tmp/.X11-unix/X0 ] && [ "$WAIT" -lt 80 ]; do
    kill -0 "$XORG_PID" 2>/dev/null || break
    sleep 0.1
    WAIT=$((WAIT + 1))
done

if [ ! -S /tmp/.X11-unix/X0 ]; then
    echo "[ERROR] Xorg start nahi hua! Log: /tmp/hikmah-xorg.log"
    tail -n 25 /tmp/hikmah-xorg.log 2>/dev/null || true
    sleep 4
    exit 1
fi

xhost +SI:localuser:admin >/dev/null 2>&1 || true

# Run the Hikmah X11 Desktop Session strictly as unprivileged user 'admin'
su - admin -c "export DISPLAY=:0 XDG_RUNTIME_DIR=/run/user/1000; exec dbus-run-session -- /usr/bin/hikmah-session" >/tmp/hikmah-session.log 2>&1

kill "$XORG_PID" 2>/dev/null || true
wait "$XORG_PID" 2>/dev/null || true
XSTART_EOF
chmod 755 "$OVERLAY_DIR/usr/bin/hikmah-x11-start"

# /usr/bin/hikmah-session: Runs as 'admin' -> xfwm4 (WM) + xfdesktop (Desktop Icons/Wallpaper)
cat << 'XSESS_EOF' > "$OVERLAY_DIR/usr/bin/hikmah-session"
#!/bin/sh
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
export DISPLAY="${DISPLAY:-:0}"
export LANG=C.UTF-8
export XDG_CURRENT_DESKTOP="XFCE"
export GTK_THEME="Arc-Dark"

# Load dark xterm resources & replace raw X11 'X' cursor with clean arrow
[ -f "$HOME/.Xresources" ] && xrdb -merge "$HOME/.Xresources" 2>/dev/null || true
xsetroot -cursor_name left_ptr 2>/dev/null || true
xsetroot -solid "#0d1117" 2>/dev/null || true

# Set clean initial widescreen resolution in QEMU
xrandr --output Virtual-1 --mode 1280x720 2>/dev/null || \
    xrandr -s 1280x720 2>/dev/null || true

# Start xfconfd so xfwm4 & xfdesktop read Hikmah XML configs immediately
if [ -x /usr/lib/x86_64-linux-gnu/xfce4/xfconf/xfconfd ]; then
    /usr/lib/x86_64-linux-gnu/xfce4/xfconf/xfconfd &
    sleep 0.25
fi

# Start XFCE Window Manager (xfwm4) — clean Arc-Dark borders, snap, Alt+Tab
xfwm4 --compositor=off --daemon 2>/tmp/hikmah-xfwm4.log || xfwm4 --daemon &
sleep 0.35

# Start xfdesktop (Desktop Icons from ~/Desktop, Drag-Drop, Wallpaper, Right-Click)
xfdesktop --disable-wm-check 2>/tmp/hikmah-xfdesktop.log &
DESKTOP_PID=$!

# Keep session alive while desktop runs (Phase 4 adds hikmah-panel right here!)
wait "$DESKTOP_PID"
XSESS_EOF
chmod 755 "$OVERLAY_DIR/usr/bin/hikmah-session"

# Default Dark Mode GTK3 Settings
cat << 'EOF' > "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/gtk-3.0/settings.ini"
[Settings]
gtk-theme-name=Arc-Dark
gtk-icon-theme-name=Papirus-Dark
gtk-font-name=DejaVu Sans 10
gtk-application-prefer-dark-theme=1
gtk-cursor-theme-size=24
EOF

# Default XFCE helper (makes Right-Click Desktop -> Open Terminal Here work immediately!)
cat << 'EOF' > "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/xfce4/helpers.rc"
TerminalEmulator=xterm
EOF

# Default xterm Dark Mode Resources (temporary until Phase 2 'Markaz')
cat << 'EOF' > "$OVERLAY_DIR/etc/hikmah/skel-admin/.Xresources"
XTerm*background: #0d1117
XTerm*foreground: #e6edf3
XTerm*cursorColor: #58a6ff
XTerm*faceName: DejaVu Sans Mono
XTerm*faceSize: 11
XTerm*saveLines: 2000
XTerm*selectToClipboard: true
EOF

# XFCE xfwm4 config (Dark Arc-Dark borders, clean button layout, snap enabled)
cat << 'EOF' > "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/xfce4/xfconf/xfce-perchannel-xml/xfwm4.xml"
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfwm4" version="1.0">
  <property name="general" type="empty">
    <property name="theme" type="string" value="Arc-Dark"/>
    <property name="title_font" type="string" value="DejaVu Sans Bold 9"/>
    <property name="button_layout" type="string" value="O|HMC"/>
    <property name="snap_to_border" type="bool" value="true"/>
    <property name="snap_to_windows" type="bool" value="true"/>
    <property name="snap_width" type="int" value="12"/>
    <property name="tile_on_move" type="bool" value="true"/>
    <property name="use_compositing" type="bool" value="false"/>
    <property name="workspace_count" type="int" value="1"/>
  </property>
</channel>
EOF

# XFCE xsettings config (Dark GTK theme + Papirus-Dark icons)
cat << 'EOF' > "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/xfce4/xfconf/xfce-perchannel-xml/xsettings.xml"
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xsettings" version="1.0">
  <property name="Net" type="empty">
    <property name="ThemeName" type="string" value="Arc-Dark"/>
    <property name="IconThemeName" type="string" value="Papirus-Dark"/>
  </property>
  <property name="Gtk" type="empty">
    <property name="FontName" type="string" value="DejaVu Sans 10"/>
    <property name="CursorThemeSize" type="int" value="24"/>
  </property>
</channel>
EOF

# XFCE xfdesktop config (Dark Hikmah Wallpaper + ~/Desktop Icons Enabled)
cat << 'EOF' > "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml"
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfce4-desktop" version="1.0">
  <property name="backdrop" type="empty">
    <property name="screen0" type="empty">
      <property name="monitorVirtual-1" type="empty">
        <property name="workspace0" type="empty">
          <property name="color-style" type="int" value="0"/>
          <property name="image-style" type="int" value="5"/>
          <property name="last-image" type="string" value="/usr/share/hikmah/wallpapers/hikmah-dark.png"/>
        </property>
      </property>
      <property name="monitor0" type="empty">
        <property name="workspace0" type="empty">
          <property name="color-style" type="int" value="0"/>
          <property name="image-style" type="int" value="5"/>
          <property name="last-image" type="string" value="/usr/share/hikmah/wallpapers/hikmah-dark.png"/>
        </property>
      </property>
    </property>
  </property>
  <property name="desktop-icons" type="empty">
    <property name="style" type="int" value="2"/>
    <property name="icon-size" type="uint" value="44"/>
    <property name="file-icons" type="empty">
      <property name="show-home" type="bool" value="false"/>
      <property name="show-filesystem" type="bool" value="false"/>
      <property name="show-trash" type="bool" value="false"/>
      <property name="show-removable" type="bool" value="true"/>
    </property>
  </property>
  <property name="windowlist-menu" type="empty">
    <property name="show" type="bool" value="false"/>
  </property>
</channel>
EOF

# Temporary Test Terminal shortcut on Desktop (will be replaced by Markaz in Phase 2!)
cat << 'EOF' > "$OVERLAY_DIR/etc/hikmah/skel-admin/Desktop/Terminal-Test.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=Terminal (Test)
Comment=Temporary X11 terminal before Phase 2 Markaz
Exec=xterm -bg '#0d1117' -fg '#e6edf3' -fa 'DejaVu Sans Mono' -fs 11
Icon=utilities-terminal
Terminal=false
EOF
chmod 755 "$OVERLAY_DIR/etc/hikmah/skel-admin/Desktop/Terminal-Test.desktop"

cat << 'EOF' > "$OVERLAY_DIR/etc/hikmah/skel-admin/Desktop/Hikmah-Phase1.txt"
Hikmah OS 2.0 (Zahida) — Phase 1 Step 2 Live X11 Desktop!
- Display Server : Xorg (X11)
- Window Manager : xfwm4 (Arc-Dark)
- Desktop Layer  : xfdesktop4 (No xfce4-panel, No xfce4-settings)
- Next Step      : Phase 2 (Markaz Terminal + User Privacy Polish)
EOF

# ---- 4. Apply Tracked Overlay to RootFS + Sync Admin Profile (Keep chmod 700!) ----
echo "[4/5] Overlay apply aur /home/admin permissions (chmod 700) lock kar raha hoon..."
(cd "$OVERLAY_DIR" && tar -cf - .) | (cd "$ROOTFS_DIR" && sudo tar --no-same-owner -xf -)
sudo chmod 755 "$ROOTFS_DIR/usr/sbin/hikmah-init" "$ROOTFS_DIR/usr/bin/hikmah-x11-start" "$ROOTFS_DIR/usr/bin/hikmah-session"

sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CHROOT_ADMIN_EOF'
cp -a /etc/hikmah/skel-admin/. /home/admin/
chmod 755 /home/admin/Desktop/Terminal-Test.desktop
chown -R admin:admin /home/admin
chmod 700 /home/admin
CHROOT_ADMIN_EOF

# ---- 5. Repack Persistent 2.5 GB Ext4 Root Disk ----
echo "[5/5] Persistent Root Disk ($ROOT_IMG) repack kar raha hoon (~10s)..."
rm -f "$ROOT_IMG"
truncate -s 2560M "$ROOT_IMG"
mkfs.ext4 -q -F -L HIKMAH_ROOT "$ROOT_IMG"

mkdir -p "$MNT_DIR"
sudo mount -o loop "$ROOT_IMG" "$MNT_DIR"
sudo cp -a "$ROOTFS_DIR"/. "$MNT_DIR"/
sync
sudo umount "$MNT_DIR"
rmdir "$MNT_DIR" 2>/dev/null || true

# Save copy inside tracked scripts/ for GitHub sync
cp -f "$0" "$SCRIPTS_DIR/p1-s2-x11-desktop.sh" 2>/dev/null || true
chmod 755 "$SCRIPTS_DIR/p1-s2-x11-desktop.sh" 2>/dev/null || true
sudo chown -R "$REAL_USER:$REAL_USER" "$OVERLAY_DIR" "$SCRIPTS_DIR" "$OUT_DIR"

echo ""
echo "=================================================================="
echo "  PHASE 1 — STEP 2 COMPLETE! Live X11 Desktop Core Ready."
echo "=================================================================="
echo "  Root Disk : $ROOT_IMG (virtual 2.5G, actual $(du -h "$ROOT_IMG" | awk '{print $1}'))"
echo "  Run QEMU  : bash $SCRIPTS_DIR/run-hikmah-v2.sh"
echo "  Git Save  : bash $SCRIPTS_DIR/git-save.sh \"Phase 1 Step 2: Xorg + xfwm4 + xfdesktop\""
echo "  Next      : Phase 2 (Markaz GTK3/VTE Terminal + Privacy Lock)"
echo "=================================================================="
