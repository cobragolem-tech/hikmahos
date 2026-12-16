#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
OVERLAY_DIR="$V2_DIR/overlay"

sudo -v
mkdir -p \
    "$HOME/.local/share/dbus-1/services" \
    "$OVERLAY_DIR/usr/local/bin" \
    "$OVERLAY_DIR/etc/skel/.local/share/dbus-1/services" \
    "$OVERLAY_DIR/etc/xdg/autostart"

echo "=================================================================="
echo "  HIKMAH OS 2.0 — DESKTOP FOLDERS -> NAUTILUS D-BUS BRIDGE FIX"
echo "=================================================================="

# 1. Install hikmah-fm-bridge (intercepts xfdesktop's org.xfce.FileManager -> routes folders to Nautilus)
echo "[1/4] Installing /usr/local/bin/hikmah-fm-bridge..."
cat << 'PY_BRIDGE_EOF' > "$OVERLAY_DIR/usr/local/bin/hikmah-fm-bridge"
#!/usr/bin/env python3
"""
Hikmah OS 2.0 — XFCE-to-Nautilus FileManager D-Bus Bridge
Intercepts xfdesktop folder/trash open calls and routes them to Nautilus,
while transparently forwarding desktop file operations (Rename/Delete/Copy/Properties)
to Thunar's background service (org.xfce.Thunar) so XFCE desktop stays 100% functional.
"""
import os
import subprocess
import sys
import urllib.parse
from gi.repository import Gio, GLib

INTROSPECTION_XML = """
<node>
  <interface name="org.xfce.FileManager">
    <method name="DisplayChooserDialog">
      <arg direction="in" name="uri" type="s"/>
      <arg direction="in" name="open" type="b"/>
      <arg direction="in" name="display" type="s"/>
      <arg direction="in" name="startup_id" type="s"/>
    </method>
    <method name="DisplayApplicationChooserDialog">
      <arg direction="in" name="uri" type="s"/>
      <arg direction="in" name="open" type="b"/>
      <arg direction="in" name="preselect_default_checkbox" type="b"/>
      <arg direction="in" name="display" type="s"/>
      <arg direction="in" name="startup_id" type="s"/>
    </method>
    <method name="DisplayFolder">
      <arg direction="in" name="uri" type="s"/>
      <arg direction="in" name="display" type="s"/>
      <arg direction="in" name="startup_id" type="s"/>
    </method>
    <method name="DisplayFolderAndSelect">
      <arg direction="in" name="uri" type="s"/>
      <arg direction="in" name="filename" type="s"/>
      <arg direction="in" name="display" type="s"/>
      <arg direction="in" name="startup_id" type="s"/>
    </method>
    <method name="DisplayFileProperties">
      <arg direction="in" name="uri" type="s"/>
      <arg direction="in" name="display" type="s"/>
      <arg direction="in" name="startup_id" type="s"/>
    </method>
    <method name="Launch">
      <arg direction="in" name="uri" type="s"/>
      <arg direction="in" name="display" type="s"/>
      <arg direction="in" name="startup_id" type="s"/>
    </method>
    <method name="LaunchFiles">
      <arg direction="in" name="working_directory" type="s"/>
      <arg direction="in" name="filenames" type="as"/>
      <arg direction="in" name="display" type="s"/>
      <arg direction="in" name="startup_id" type="s"/>
    </method>
    <method name="DisplayPreferencesDialog">
      <arg direction="in" name="display" type="s"/>
      <arg direction="in" name="startup_id" type="s"/>
    </method>
    <method name="CopyTo">
      <arg direction="in" name="working_directory" type="s"/>
      <arg direction="in" name="source_filenames" type="as"/>
      <arg direction="in" name="target_filename" type="s"/>
      <arg direction="in" name="display" type="s"/>
      <arg direction="in" name="startup_id" type="s"/>
    </method>
    <method name="CopyInto">
      <arg direction="in" name="working_directory" type="s"/>
      <arg direction="in" name="source_filenames" type="as"/>
      <arg direction="in" name="target_filename" type="s"/>
      <arg direction="in" name="display" type="s"/>
      <arg direction="in" name="startup_id" type="s"/>
    </method>
    <method name="MoveInto">
      <arg direction="in" name="working_directory" type="s"/>
      <arg direction="in" name="source_filenames" type="as"/>
      <arg direction="in" name="target_filename" type="s"/>
      <arg direction="in" name="display" type="s"/>
      <arg direction="in" name="startup_id" type="s"/>
    </method>
    <method name="LinkInto">
      <arg direction="in" name="working_directory" type="s"/>
      <arg direction="in" name="source_filenames" type="as"/>
      <arg direction="in" name="target_filename" type="s"/>
      <arg direction="in" name="display" type="s"/>
      <arg direction="in" name="startup_id" type="s"/>
    </method>
    <method name="UnlinkFiles">
      <arg direction="in" name="working_directory" type="s"/>
      <arg direction="in" name="filenames" type="as"/>
      <arg direction="in" name="display" type="s"/>
      <arg direction="in" name="startup_id" type="s"/>
    </method>
    <method name="CreateFile">
      <arg direction="in" name="parent_directory" type="s"/>
      <arg direction="in" name="content_type" type="s"/>
      <arg direction="in" name="display" type="s"/>
      <arg direction="in" name="startup_id" type="s"/>
    </method>
    <method name="CreateFileFromTemplate">
      <arg direction="in" name="parent_directory" type="s"/>
      <arg direction="in" name="template_uri" type="s"/>
      <arg direction="in" name="display" type="s"/>
      <arg direction="in" name="startup_id" type="s"/>
    </method>
    <method name="RenameFile">
      <arg direction="in" name="filename" type="s"/>
      <arg direction="in" name="display" type="s"/>
      <arg direction="in" name="startup_id" type="s"/>
    </method>
    <method name="Terminate"/>
  </interface>
  <interface name="org.xfce.Trash">
    <method name="DisplayTrash">
      <arg direction="in" name="display" type="s"/>
      <arg direction="in" name="startup_id" type="s"/>
    </method>
    <method name="EmptyTrash">
      <arg direction="in" name="display" type="s"/>
      <arg direction="in" name="startup_id" type="s"/>
    </method>
    <method name="MoveToTrash">
      <arg direction="in" name="filenames" type="as"/>
      <arg direction="in" name="display" type="s"/>
      <arg direction="in" name="startup_id" type="s"/>
    </method>
    <method name="QueryTrash">
      <arg direction="out" name="full" type="b"/>
    </method>
    <signal name="TrashChanged"/>
  </interface>
</node>
"""

def spawn_nautilus(args, display=""):
    env = os.environ.copy()
    if display:
        env["DISPLAY"] = display
    subprocess.Popen(
        ["/usr/bin/nautilus"] + args,
        env=env,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )

def on_method_call(connection, sender, object_path, interface_name, method_name, parameters, invocation):
    try:
        if method_name == "DisplayFolder":
            uri, display, _sid = parameters.unpack()
            spawn_nautilus(["--new-window", uri or os.path.expanduser("~")], display)
            invocation.return_value(None)
            return

        if method_name == "DisplayFolderAndSelect":
            uri, filename, display, _sid = parameters.unpack()
            target = uri
            if filename:
                base = uri.rstrip("/")
                target = f"{base}/{urllib.parse.quote(filename)}" if "://" in base else os.path.join(base, filename)
            spawn_nautilus(["--select", target], display)
            invocation.return_value(None)
            return

        if method_name == "DisplayTrash":
            display, _sid = parameters.unpack()
            spawn_nautilus(["--new-window", "trash:///"], display)
            invocation.return_value(None)
            return

        if method_name == "EmptyTrash":
            subprocess.Popen(["gio", "trash", "--empty"], stdin=subprocess.DEVNULL,
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            invocation.return_value(None)
            return

        if method_name == "QueryTrash":
            tdir = os.path.expanduser("~/.local/share/Trash/files")
            full = os.path.isdir(tdir) and any(os.scandir(tdir))
            invocation.return_value(GLib.Variant("(b)", (full,)))
            return

        if method_name == "Launch":
            uri, display, _sid = parameters.unpack()
            path = urllib.parse.unquote(uri[7:]) if uri.startswith("file://") else uri
            if uri.startswith(("trash://", "computer://")) or os.path.isdir(path):
                spawn_nautilus(["--new-window", uri], display)
                invocation.return_value(None)
                return

        if method_name == "Terminate":
            invocation.return_value(None)
            return

        # Forward all desktop management operations (Rename, Delete, Properties, Copy, Move, Create) to org.xfce.Thunar
        res = connection.call_sync(
            "org.xfce.Thunar",
            "/org/xfce/FileManager",
            interface_name,
            method_name,
            parameters,
            None,
            Gio.DBusCallFlags.NONE,
            15000,
            None,
        )
        invocation.return_value(res)
    except Exception as ex:
        invocation.return_dbus_error("org.xfce.FileManager.Error", str(ex))

def on_bus_acquired(connection, _name):
    node_info = Gio.DBusNodeInfo.new_for_xml(INTROSPECTION_XML)
    for iface in node_info.interfaces:
        connection.register_object(
            "/org/xfce/FileManager",
            iface,
            on_method_call,
            None,
            None,
        )

def main():
    loop = GLib.MainLoop()
    Gio.bus_own_name(
        Gio.BusType.SESSION,
        "org.xfce.FileManager",
        Gio.BusNameOwnerFlags.ALLOW_REPLACEMENT | Gio.BusNameOwnerFlags.REPLACE,
        on_bus_acquired,
        None,
        None,
    )
    loop.run()

if __name__ == "__main__":
    main()
PY_BRIDGE_EOF

chmod 755 "$OVERLAY_DIR/usr/local/bin/hikmah-fm-bridge"
sudo cp -f "$OVERLAY_DIR/usr/local/bin/hikmah-fm-bridge" /usr/local/bin/hikmah-fm-bridge

# 2. Override D-Bus org.xfce.FileManager service (user + skel) & Autostart it on login
echo "[2/4] Registering D-Bus org.xfce.FileManager -> hikmah-fm-bridge..."
cat << 'DBUS_XFCE_EOF' > "$OVERLAY_DIR/etc/skel/.local/share/dbus-1/services/org.xfce.FileManager.service"
[D-BUS Service]
Name=org.xfce.FileManager
Exec=/usr/local/bin/hikmah-fm-bridge
DBUS_XFCE_EOF
cp -f "$OVERLAY_DIR/etc/skel/.local/share/dbus-1/services/org.xfce.FileManager.service" \
      "$HOME/.local/share/dbus-1/services/org.xfce.FileManager.service"

cat << 'AUTO_BR_EOF' > "$OVERLAY_DIR/etc/xdg/autostart/hikmah-fm-bridge.desktop"
[Desktop Entry]
Type=Application
Name=Hikmah FileManager Bridge
Comment=Routes XFCE Desktop folder opens to Nautilus while keeping XFCE desktop intact
Exec=/usr/local/bin/hikmah-fm-bridge
Terminal=false
NoDisplay=true
X-GNOME-Autostart-enabled=true
AUTO_BR_EOF
sudo cp -f "$OVERLAY_DIR/etc/xdg/autostart/hikmah-fm-bridge.desktop" /etc/xdg/autostart/

# 3. Stop running Thunar daemon & claim org.xfce.FileManager LIVE right now
echo "[3/4] Claiming org.xfce.FileManager LIVE (no reboot needed)..."
pkill -u "$USER" -f hikmah-fm-bridge 2>/dev/null || true
pkill -u "$USER" -x thunar 2>/dev/null || pkill -u "$USER" -x Thunar 2>/dev/null || true
sleep 0.3

nohup /usr/local/bin/hikmah-fm-bridge >/tmp/hikmah-fm-bridge.log 2>&1 </dev/null &
disown
sleep 0.6

if pgrep -u "$USER" -f hikmah-fm-bridge >/dev/null 2>&1; then
    echo "  [OK] hikmah-fm-bridge is LIVE (PID: $(pgrep -u "$USER" -f hikmah-fm-bridge | head -n 1))"
    OWNER=$(gdbus call --session --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus \
            --method org.freedesktop.DBus.GetNameOwner org.xfce.FileManager 2>/dev/null || true)
    echo "  [OK] org.xfce.FileManager owner: $OWNER"
else
    echo "  [ERROR] Bridge start failed; log:"
    cat /tmp/hikmah-fm-bridge.log 2>/dev/null || true
    exit 1
fi

# 4. Safe Selective GitHub Sync (ONLY bridge files)
echo "[4/4] Syncing hikmah-fm-bridge to GitHub..."
if [ -d "$V2_DIR/.git" ]; then
    cd "$V2_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git add -- \
        overlay/usr/local/bin/hikmah-fm-bridge \
        overlay/etc/skel/.local/share/dbus-1/services/org.xfce.FileManager.service \
        overlay/etc/xdg/autostart/hikmah-fm-bridge.desktop \
        scripts/fix-desktop-folders-nautilus.sh 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Route XFCE Desktop folders to Nautilus via org.xfce.FileManager D-Bus bridge"
    git push -u origin main
    echo "  [OK] hikmah-v2 -> $(git log -1 --oneline)"
fi

echo "=================================================================="
echo "  DONE! Ab Desktop par 'code' ya koi bhi folder double-click karo!"
echo "  100% Nautilus mein khulega — Thunar bilkul nahi aayega!"
echo "=================================================================="
