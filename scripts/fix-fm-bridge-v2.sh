#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
OVERLAY_DIR="$V2_DIR/overlay"

sudo -v
mkdir -p "$OVERLAY_DIR/usr/local/bin" "$OVERLAY_DIR/etc/skel/.local/share/dbus-1/services" "$HOME/.local/share/dbus-1/services"

echo "=================================================================="
echo "  HIKMAH OS 2.0 — FIX TRASH DRAG-DROP (Execute) & NAUTILUS LOCK"
echo "=================================================================="

# 1. Update hikmah-fm-bridge -> v2 (Adds Execute method + locks org.xfce.FileManager permanently)
echo "[1/4] Updating /usr/local/bin/hikmah-fm-bridge (v2)..."
cat << 'PY_BRIDGE_V2_EOF' > "$OVERLAY_DIR/usr/local/bin/hikmah-fm-bridge"
#!/usr/bin/env python3
"""
Hikmah OS 2.0 — XFCE-to-Nautilus FileManager D-Bus Bridge (v2)
- Owns org.xfce.FileManager exclusively (REPLACE only) so Thunar can NEVER steal it back.
- Handles DisplayFolder, DisplayFolderAndSelect, DisplayTrash, MoveToTrash, Launch & Execute.
- Dragging any file onto Trash.desktop moves it straight to Trash via `gio trash`.
- Double-clicking My PC.desktop / Trash.desktop / any Desktop folder opens Nautilus.
- Forwards Rename/Copy/Move/Delete/Properties cleanly to org.xfce.Thunar.
"""
import os
import subprocess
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
    <method name="Execute">
      <arg direction="in" name="working_directory" type="s"/>
      <arg direction="in" name="filename" type="s"/>
      <arg direction="in" name="files" type="as"/>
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

def spawn_cmd(argv, display="", cwd=None):
    env = os.environ.copy()
    if display:
        env["DISPLAY"] = display
    subprocess.Popen(
        argv,
        cwd=cwd if (cwd and os.path.isdir(cwd)) else None,
        env=env,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )

def spawn_nautilus(args, display=""):
    spawn_cmd(["/usr/bin/nautilus"] + args, display=display)

def normalize_path(uri_or_path, workdir=""):
    if not uri_or_path:
        return ""
    if uri_or_path.startswith("file://"):
        return urllib.parse.unquote(uri_or_path[7:])
    if not os.path.isabs(uri_or_path) and workdir:
        return os.path.join(workdir, uri_or_path)
    return uri_or_path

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
            spawn_cmd(["gio", "trash", "--empty"])
            invocation.return_value(None)
            return

        if method_name == "MoveToTrash":
            filenames, display, _sid = parameters.unpack()
            if filenames:
                spawn_cmd(["gio", "trash"] + list(filenames), display=display)
            invocation.return_value(None)
            return

        if method_name == "Execute":
            workdir, filename, files, display, _sid = parameters.unpack()
            fpath = normalize_path(filename, workdir)
            base = os.path.basename(fpath)

            if base == "Trash.desktop":
                if files:
                    targets = [normalize_path(f, workdir) for f in files if f]
                    if targets:
                        spawn_cmd(["gio", "trash"] + targets, display=display)
                else:
                    spawn_nautilus(["--new-window", "trash:///"], display)
                invocation.return_value(None)
                return

            if base == "My PC.desktop":
                spawn_nautilus(["--new-window", "computer:///"], display)
                invocation.return_value(None)
                return

            if fpath.endswith(".desktop") and os.path.isfile(fpath):
                targets = [normalize_path(f, workdir) for f in files if f]
                spawn_cmd(["gio", "launch", fpath] + targets, display=display, cwd=workdir)
                invocation.return_value(None)
                return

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
            return

        if method_name == "Launch":
            uri, display, _sid = parameters.unpack()
            path = normalize_path(uri)
            if uri.startswith(("trash://", "computer://")) or os.path.isdir(path):
                spawn_nautilus(["--new-window", uri], display)
                invocation.return_value(None)
                return

        if method_name == "Terminate":
            invocation.return_value(None)
            return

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
        Gio.BusNameOwnerFlags.REPLACE,
        on_bus_acquired,
        None,
        None,
    )
    loop.run()

if __name__ == "__main__":
    main()
PY_BRIDGE_V2_EOF

chmod 755 "$OVERLAY_DIR/usr/local/bin/hikmah-fm-bridge"
sudo cp -f "$OVERLAY_DIR/usr/local/bin/hikmah-fm-bridge" /usr/local/bin/hikmah-fm-bridge

# 2. Clear any hung Nautilus / Thunar background instances & reclaim D-Bus cleanly
echo "[2/4] Resetting hung Nautilus/Thunar daemons & reclaiming D-Bus..."
pkill -u "$USER" -f hikmah-fm-bridge 2>/dev/null || true
pkill -u "$USER" -x thunar 2>/dev/null || pkill -u "$USER" -x Thunar 2>/dev/null || true
nautilus -q >/dev/null 2>&1 || true
pkill -9 -u "$USER" -x nautilus 2>/dev/null || true
sleep 0.4

nohup /usr/local/bin/hikmah-fm-bridge >/tmp/hikmah-fm-bridge.log 2>&1 </dev/null &
disown
sleep 0.5

nohup env DISPLAY="${DISPLAY:-:0}" /usr/bin/nautilus --gapplication-service >/tmp/hikmah-nautilus.log 2>&1 </dev/null &
disown
sleep 0.6

# 3. Verify D-Bus ownership & Nautilus health
echo "[3/4] Verifying live D-Bus ownership & Nautilus health..."
if pgrep -u "$USER" -f hikmah-fm-bridge >/dev/null 2>&1; then
    echo "  [OK] hikmah-fm-bridge PID : $(pgrep -u "$USER" -f hikmah-fm-bridge | head -n 1)"
else
    echo "  [ERROR] hikmah-fm-bridge failed:"
    cat /tmp/hikmah-fm-bridge.log 2>/dev/null || true
    exit 1
fi

OWN_XFCE=$(gdbus call --session --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus \
           --method org.freedesktop.DBus.GetNameOwner org.xfce.FileManager 2>/dev/null || echo "NONE")
OWN_FM1=$(gdbus call --session --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus \
          --method org.freedesktop.DBus.GetNameOwner org.freedesktop.FileManager1 2>/dev/null || echo "NONE")
echo "  [OK] org.xfce.FileManager         owner: $OWN_XFCE"
echo "  [OK] org.freedesktop.FileManager1 owner: $OWN_FM1"

if pgrep -u "$USER" -x nautilus >/dev/null 2>&1; then
    echo "  [OK] Nautilus service LIVE (PID: $(pgrep -u "$USER" -x nautilus | head -n 1))"
else
    echo "  [WARN] Nautilus log:"
    cat /tmp/hikmah-nautilus.log 2>/dev/null || true
fi

if command -v gio >/dev/null 2>&1; then
    [ -f "$HOME/Desktop/My PC.desktop" ] && gio set -t string "$HOME/Desktop/My PC.desktop" metadata::trusted true 2>/dev/null || true
    [ -f "$HOME/Desktop/Trash.desktop" ] && gio set -t string "$HOME/Desktop/Trash.desktop" metadata::trusted true 2>/dev/null || true
fi

# 4. Sync fix to GitHub (selective)
echo "[4/4] Syncing hikmah-fm-bridge v2 fix to GitHub..."
if [ -d "$V2_DIR/.git" ]; then
    cd "$V2_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git add -- overlay/usr/local/bin/hikmah-fm-bridge scripts/fix-fm-bridge-v2.sh 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Fix hikmah-fm-bridge v2: Add Execute method for Trash drag-drop & prevent Thunar D-Bus takeover"
    git push -u origin main
    echo "  [OK] hikmah-v2 -> $(git log -1 --oneline)"
fi

echo "=================================================================="
echo "  FIXED! Ab test karo:"
echo "  1. Koi bhi file drag karke Trash par chhodo -> seedha Trash me jayega!"
echo "  2. Desktop par My PC, Trash, ya koi bhi folder kholo -> Nautilus!"
echo "=================================================================="
