#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
STORE_DIR="$HOME/hikmahstore"
OV="$V2_DIR/overlay"
DEB_OUT="$V2_DIR/out/debs"
SRC_TB="$V2_DIR/src/hikmah-taskbar"
SRC_GR="$V2_DIR/src/hikmah-greeter"
ISO_SH="$V2_DIR/iso-builder/build-hikmah-iso.sh"
CAL_DIR="$V2_DIR/iso-builder/calamares"

WORK="/tmp/hikmah-polish-v4-$$"
cleanup() { set +e; rm -rf "$WORK" /tmp/hikmah-pv4-*.deb 2>/dev/null || true; }
trap cleanup EXIT
mkdir -p "$WORK" "$DEB_OUT" "$STORE_DIR/deb" \
         "$OV/etc/xdg/xfce4/xfconf/xfce-perchannel-xml" \
         "$OV/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml" \
         "$OV/usr/local/share/applications"

sudo -v
echo "=================================================================="
echo "  HIKMAH OS 2.0 — POLISH v4.1 (SNAP + NO WORKSPACES + NO LIVE PW"
echo "                 + POWER MENU GUTTER FIX + CLEAN GITHUB SYNC)"
echo "=================================================================="

# 1. Remove Workspaces (workspace_count=1) + Enable Window Edge Snapping
echo "[1/6] Configuring Window Edge Snapping (tile_on_move) & removing Workspaces..."
cat << 'XFWM_XML' > "$OV/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/xfwm4.xml"
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfwm4" version="1.0">
  <property name="general" type="empty">
    <property name="workspace_count" type="int" value="1"/>
    <property name="tile_on_move" type="bool" value="true"/>
    <property name="snap_to_border" type="bool" value="true"/>
    <property name="snap_to_windows" type="bool" value="true"/>
    <property name="snap_width" type="int" value="18"/>
    <property name="wrap_workspaces" type="bool" value="false"/>
    <property name="wrap_windows" type="bool" value="false"/>
    <property name="wrap_cycle" type="bool" value="false"/>
    <property name="scroll_workspaces" type="bool" value="false"/>
    <property name="use_compositing" type="bool" value="true"/>
    <property name="show_frame_shadow" type="bool" value="true"/>
    <property name="show_popup_shadow" type="bool" value="true"/>
    <property name="snap_resist" type="bool" value="false"/>
  </property>
</channel>
XFWM_XML

cat << 'KB_XML' > "$OV/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/xfce4-keyboard-shortcuts.xml"
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfce4-keyboard-shortcuts" version="1.0">
  <property name="commands" type="empty">
    <property name="custom" type="empty">
      <property name="override" type="bool" value="true"/>
      <property name="&lt;Super&gt;l" type="string" value="/usr/local/bin/hikmah-lock"/>
      <property name="&lt;Super&gt;L" type="string" value="/usr/local/bin/hikmah-lock"/>
      <property name="&lt;Primary&gt;&lt;Alt&gt;l" type="string" value="/usr/local/bin/hikmah-lock"/>
      <property name="&lt;Super&gt;e" type="string" value="thunar"/>
      <property name="&lt;Super&gt;t" type="string" value="markaz"/>
    </property>
  </property>
  <property name="xfwm4" type="empty">
    <property name="custom" type="empty">
      <property name="override" type="bool" value="true"/>
      <property name="&lt;Super&gt;Left" type="string" value="tile_left_key"/>
      <property name="&lt;Super&gt;Right" type="string" value="tile_right_key"/>
      <property name="&lt;Super&gt;Up" type="string" value="maximize_window_key"/>
      <property name="&lt;Super&gt;Down" type="string" value="tile_down_key"/>
      <property name="&lt;Alt&gt;F4" type="string" value="close_window_key"/>
      <property name="&lt;Alt&gt;Tab" type="string" value="cycle_windows_key"/>
      <property name="&lt;Alt&gt;&lt;Shift&gt;Tab" type="string" value="cycle_reverse_windows_key"/>
    </property>
  </property>
</channel>
KB_XML

cp -f "$OV/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/xfwm4.xml" \
      "$OV/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfwm4.xml"
cp -f "$OV/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/xfce4-keyboard-shortcuts.xml" \
      "$OV/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-keyboard-shortcuts.xml"

sudo mkdir -p /etc/xdg/xfce4/xfconf/xfce-perchannel-xml /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml
sudo cp -f "$OV/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/xfwm4.xml" /etc/xdg/xfce4/xfconf/xfce-perchannel-xml/
sudo cp -f "$OV/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/xfwm4.xml" /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/
sudo cp -f "$OV/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/xfce4-keyboard-shortcuts.xml" /etc/xdg/xfce4/xfconf/xfce-perchannel-xml/
sudo cp -f "$OV/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/xfce4-keyboard-shortcuts.xml" /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/

if command -v xfconf-query >/dev/null 2>&1; then
    xfconf-query -c xfwm4 -p /general/workspace_count -n -t int -s 1 2>/dev/null || xfconf-query -c xfwm4 -p /general/workspace_count -s 1 2>/dev/null || true
    xfconf-query -c xfwm4 -p /general/tile_on_move -n -t bool -s true 2>/dev/null || xfconf-query -c xfwm4 -p /general/tile_on_move -s true 2>/dev/null || true
    xfconf-query -c xfwm4 -p /general/snap_to_border -n -t bool -s true 2>/dev/null || xfconf-query -c xfwm4 -p /general/snap_to_border -s true 2>/dev/null || true
    xfconf-query -c xfwm4 -p /general/snap_to_windows -n -t bool -s true 2>/dev/null || xfconf-query -c xfwm4 -p /general/snap_to_windows -s true 2>/dev/null || true
    xfconf-query -c xfwm4 -p /general/wrap_workspaces -n -t bool -s false 2>/dev/null || xfconf-query -c xfwm4 -p /general/wrap_workspaces -s false 2>/dev/null || true
    xfconf-query -c xfwm4 -p /general/wrap_windows -n -t bool -s false 2>/dev/null || xfconf-query -c xfwm4 -p /general/wrap_windows -s false 2>/dev/null || true
    xfconf-query -c xfwm4 -p /general/scroll_workspaces -n -t bool -s false 2>/dev/null || xfconf-query -c xfwm4 -p /general/scroll_workspaces -s false 2>/dev/null || true
fi
echo "  [OK] Edge snapping ON (tile_on_move=true, wrap_workspaces=false) & Workspaces=1!"

# 2. Fix Shutdown/Power Popup Left Gutter in hikmah-controlcenter.c -> v2.9.2
echo "[2/6] Fixing Shutdown/Power popup left gutter & rebuilding taskbar/cc/startmenu v2.9.2..."
if [ -d "$SRC_TB" ]; then
    python3 - "$SRC_TB" << 'PY_PWR_GUTTER'
import glob, os, sys

d = sys.argv[1]
patched_any = False
for cf in sorted(glob.glob(os.path.join(d, "*.c"))):
    s = open(cf).read()
    orig = s
    anchor = "GtkWidget *menu = gtk_menu_new();"
    if "Switch user" in s and "gtk_menu_set_reserve_toggle_size" not in s and anchor in s:
        s = s.replace(
            anchor,
            anchor + "\n    gtk_menu_set_reserve_toggle_size(GTK_MENU(menu), FALSE);"
        )
    if s != orig:
        open(cf, "w").write(s)
        print(f"  [OK] Removed left toggle gutter in {os.path.basename(cf)}")
        patched_any = True
if not patched_any:
    print("  [OK] Power menu gutter already patched.")
PY_PWR_GUTTER

    make -C "$SRC_TB" clean >/dev/null 2>&1 || true
    make -C "$SRC_TB"

    TB_VER="2.9.2"
    for pkg in hikmah-taskbar hikmah-startmenu hikmah-controlcenter; do
        BIN="$SRC_TB/$pkg"
        OLD_D=$(ls -1 "$STORE_DIR/deb/${pkg}_"*.deb "$DEB_OUT/${pkg}_"*.deb 2>/dev/null | sort -V | tail -n 1 || true)
        if [ -x "$BIN" ] && [ -n "$OLD_D" ]; then
            WPKG="$WORK/$pkg"
            mkdir -p "$WPKG"
            dpkg-deb -R "$OLD_D" "$WPKG"
            if [ -f "$WPKG/usr/bin/$pkg" ]; then
                cp -f "$BIN" "$WPKG/usr/bin/$pkg" && chmod 755 "$WPKG/usr/bin/$pkg"
            elif [ -f "$WPKG/usr/local/bin/$pkg" ]; then
                cp -f "$BIN" "$WPKG/usr/local/bin/$pkg" && chmod 755 "$WPKG/usr/local/bin/$pkg"
            else
                mkdir -p "$WPKG/usr/bin"
                cp -f "$BIN" "$WPKG/usr/bin/$pkg" && chmod 755 "$WPKG/usr/bin/$pkg"
            fi
            sed -i "s|^Version:.*|Version: ${TB_VER}|" "$WPKG/DEBIAN/control"
            rm -f "$DEB_OUT/${pkg}_"*.deb "$STORE_DIR/deb/${pkg}_"*.deb
            NEW_D="$DEB_OUT/${pkg}_${TB_VER}_amd64.deb"
            sudo dpkg-deb --build --root-owner-group "$WPKG" "$NEW_D" >/dev/null
            sudo chown "$USER:$USER" "$NEW_D"
            cp -f "$NEW_D" "/tmp/hikmah-pv4-${pkg}.deb"
            sudo apt-get install -y --reinstall "/tmp/hikmah-pv4-${pkg}.deb" >/dev/null
            cp -f "$NEW_D" "$STORE_DIR/deb/"
            echo "  [OK] Packaged & installed ${pkg} v${TB_VER}!"
        fi
    done
fi

# 3. Hikmah Greeter v1.0.7 — Passwordless Unlock ONLY on Live ISO
echo "[3/6] Upgrading hikmah-greeter -> v1.0.7 (Passwordless Enter unlock on Live ISO)..."
if [ -f "$SRC_GR/hg_greeter.c" ] && [ -f "$SRC_GR/hikmah-greeter.h" ]; then
    GR_VER="1.0.7"
    python3 - "$SRC_GR" "$GR_VER" << 'PY_GR107'
import os, re, sys

d, ver = sys.argv[1], sys.argv[2]
hp = os.path.join(d, "hikmah-greeter.h")
mp = os.path.join(d, "hg_greeter.c")

h = open(hp).read()
h = re.sub(r'#define HG_VER\s+"[^"]+"', f'#define HG_VER              "{ver}"', h, count=1)
open(hp, "w").write(h)

m = open(mp).read()
if "hikmah-live" not in m:
    old_pw = '    const char *pw = gtk_entry_get_text(GTK_ENTRY(a->pass_entry));\n    if (!pw || !pw[0]) { a->shake_phase = 0.7; return; }'
    new_pw = (
        '    const char *pw = gtk_entry_get_text(GTK_ENTRY(a->pass_entry));\n'
        '    bool is_live_nopw = (g_lock_mode && access("/etc/sudoers.d/hikmah-live", F_OK) == 0);\n'
        '    if (is_live_nopw) {\n'
        '        gtk_label_set_text(GTK_LABEL(a->lbl_error), "");\n'
        '        if (a->osk_visible) { a->osk_visible = false; gtk_widget_hide(a->osk_box); }\n'
        '        a->unlocking = true; a->unlock_fade = 0.0;\n'
        '        return;\n'
        '    }\n'
        '    if (!pw || !pw[0]) { a->shake_phase = 0.7; return; }'
    )
    assert old_pw in m, "hg_submit_password anchor not found in hg_greeter.c!"
    m = m.replace(old_pw, new_pw, 1)

    old_ph = 'gtk_entry_set_placeholder_text(GTK_ENTRY(app.pass_entry), "Password / PIN");'
    new_ph = (
        'gtk_entry_set_placeholder_text(GTK_ENTRY(app.pass_entry),\n'
        '        (g_lock_mode && access("/etc/sudoers.d/hikmah-live", F_OK) == 0)\n'
        '        ? "Live Mode — Press Enter to unlock" : "Password / PIN");'
    )
    if old_ph in m:
        m = m.replace(old_ph, new_ph, 1)

    open(mp, "w").write(m)
    print("  [OK] Patched hikmah-greeter -> v" + ver + " (instant passwordless unlock in Live ISO)!")
else:
    print("  [OK] hikmah-greeter live passwordless unlock already present.")
PY_GR107

    make -C "$SRC_GR" clean >/dev/null && make -C "$SRC_GR"
    OLD_GR=$(ls -1 "$STORE_DIR/deb/hikmah-greeter_"*.deb "$DEB_OUT/hikmah-greeter_"*.deb 2>/dev/null | sort -V | tail -n 1 || true)
    if [ -x "$SRC_GR/hikmah-greeter" ] && [ -n "$OLD_GR" ]; then
        WGR="$WORK/gr_deb"
        mkdir -p "$WGR"
        dpkg-deb -R "$OLD_GR" "$WGR"
        cp -f "$SRC_GR/hikmah-greeter" "$WGR/usr/sbin/hikmah-greeter" && chmod 755 "$WGR/usr/sbin/hikmah-greeter"
        sed -i "s|^Version:.*|Version: ${GR_VER}|" "$WGR/DEBIAN/control"
        rm -f "$DEB_OUT"/hikmah-greeter_*.deb "$STORE_DIR/deb"/hikmah-greeter_*.deb
        GR_DEB="$DEB_OUT/hikmah-greeter_${GR_VER}_amd64.deb"
        sudo dpkg-deb --build --root-owner-group "$WGR" "$GR_DEB" >/dev/null
        sudo chown "$USER:$USER" "$GR_DEB"
        cp -f "$GR_DEB" /tmp/hikmah-pv4-greeter.deb
        sudo apt-get install -y --reinstall /tmp/hikmah-pv4-greeter.deb >/dev/null
        cp -f "$GR_DEB" "$STORE_DIR/deb/"
        echo "  [OK] Packaged & installed hikmah-greeter v${GR_VER}!"
    fi
fi

# 4. Calamares simple/weak password + Clean duplicate .debs & dead Nautilus autostart
echo "[4/6] Cleaning duplicate .debs, dead Nautilus autostart & updating Calamares..."
if [ -f "$CAL_DIR/modules/users.conf" ]; then
    grep -q "allowWeakPasswords" "$CAL_DIR/modules/users.conf" || \
        printf '\nallowWeakPasswords: true\nallowWeakPasswordsDefault: true\n' >> "$CAL_DIR/modules/users.conf"
fi

rm -f "$OV/etc/xdg/autostart/hikmah-fm-bridge.desktop" \
      "$OV/etc/xdg/autostart/hikmah-nautilus-service.desktop" \
      "$OV/etc/xdg/autostart/hikmah-trash-watcher.desktop" \
      "$OV/usr/local/bin/hikmah-trash-watcher" 2>/dev/null || true

rm -f "$STORE_DIR/deb/hikmah-greeter_1.0.0_amd64.deb" \
      "$STORE_DIR/deb/markaz_2.0.1_amd64.deb" 2>/dev/null || true

for dfile in xfce-workspaces-settings.desktop mpv.desktop hikmah-startmenu.desktop; do
    if [ ! -f "$OV/usr/local/share/applications/$dfile" ]; then
        printf '[Desktop Entry]\nType=Application\nName=%s\nNoDisplay=true\n' "${dfile%.desktop}" > "$OV/usr/local/share/applications/$dfile"
    fi
done

# 5. Upgrade build-hikmah-iso.sh -> v4.1 (Highest-version dedup + Snap + No Workspaces + No Live PW)
echo "[5/6] Upgrading build-hikmah-iso.sh -> v4.1..."
if [ -f "$ISO_SH" ]; then
    python3 - "$ISO_SH" << 'PY_ISO_V41'
import sys

p = sys.argv[1]
s = open(p).read()

old_stage = (
    'for f in "$GH_STORE"/deb/*.deb; do\n'
    '    [ -f "$f" ] || continue\n'
    '    pkg=$(dpkg-deb -f "$f" Package 2>/dev/null || true)\n'
    '    [ "$pkg" = "hikmah-files" ] || [ "$pkg" = "hikmah-desktop-pins" ] && continue\n'
    '    cp -f "$f" "$CHROOT/tmp/gh-debs/"\n'
    'done'
)
new_stage = (
    'python3 - "$GH_STORE/deb" "$CHROOT/tmp/gh-debs" << \'PY_DEDUP\'\n'
    'import glob, os, shutil, subprocess, sys\n'
    'src, dst = sys.argv[1], sys.argv[2]\n'
    'best = {}\n'
    'for f in sorted(glob.glob(os.path.join(src, "*.deb"))):\n'
    '    pkg = subprocess.check_output(["dpkg-deb", "-f", f, "Package"], text=True).strip()\n'
    '    ver = subprocess.check_output(["dpkg-deb", "-f", f, "Version"], text=True).strip()\n'
    '    if pkg in ("hikmah-files", "hikmah-desktop-pins"):\n'
    '        continue\n'
    '    if pkg not in best or subprocess.call(["dpkg", "--compare-versions", ver, "gt", best[pkg][0]]) == 0:\n'
    '        best[pkg] = (ver, f)\n'
    'for pkg, (ver, f) in sorted(best.items()):\n'
    '    shutil.copy2(f, os.path.join(dst, os.path.basename(f)))\n'
    'PY_DEDUP'
)
if "PY_DEDUP" not in s and old_stage in s:
    s = s.replace(old_stage, new_stage, 1)

old_ov = (
    'for sub in etc usr boot; do\n'
    '    [ -d "$OV/$sub" ] && cp -a "$OV/$sub/." "/$sub/"\n'
    'done'
)
new_ov = (
    'rm -f "$OV/etc/fstab" "$OV/etc/apt/sources.list" "$OV/etc/hostname" "$OV/etc/hosts" \\\n'
    '      "$OV/etc/xdg/autostart/hikmah-fm-bridge.desktop" \\\n'
    '      "$OV/etc/xdg/autostart/hikmah-nautilus-service.desktop" \\\n'
    '      "$OV/etc/xdg/autostart/hikmah-trash-watcher.desktop" 2>/dev/null || true\n'
    'for sub in etc usr boot; do\n'
    '    [ -d "$OV/$sub" ] && cp -a "$OV/$sub/." "/$sub/"\n'
    'done'
)
if 'rm -f "$OV/etc/fstab"' not in s and old_ov in s:
    s = s.replace(old_ov, new_ov, 1)

old_sess_sleep = "xfdesktop >/dev/null 2>&1 &\nsleep 0.5"
new_sess_sleep = (
    "xfdesktop >/dev/null 2>&1 &\n"
    "sleep 0.5\n"
    "xfconf-query -c xfwm4 -p /general/workspace_count -n -t int -s 1 2>/dev/null || xfconf-query -c xfwm4 -p /general/workspace_count -s 1 2>/dev/null || true\n"
    "xfconf-query -c xfwm4 -p /general/tile_on_move -n -t bool -s true 2>/dev/null || xfconf-query -c xfwm4 -p /general/tile_on_move -s true 2>/dev/null || true\n"
    "xfconf-query -c xfwm4 -p /general/snap_to_border -n -t bool -s true 2>/dev/null || xfconf-query -c xfwm4 -p /general/snap_to_border -s true 2>/dev/null || true\n"
    "xfconf-query -c xfwm4 -p /general/snap_to_windows -n -t bool -s true 2>/dev/null || xfconf-query -c xfwm4 -p /general/snap_to_windows -s true 2>/dev/null || true\n"
    "xfconf-query -c xfwm4 -p /general/wrap_workspaces -n -t bool -s false 2>/dev/null || xfconf-query -c xfwm4 -p /general/wrap_workspaces -s false 2>/dev/null || true\n"
    "xfconf-query -c xfwm4 -p /general/wrap_windows -n -t bool -s false 2>/dev/null || xfconf-query -c xfwm4 -p /general/wrap_windows -s false 2>/dev/null || true\n"
    "xfconf-query -c xfwm4 -p /general/scroll_workspaces -n -t bool -s false 2>/dev/null || xfconf-query -c xfwm4 -p /general/scroll_workspaces -s false 2>/dev/null || true\n"
    'xfconf-query -c xfce4-keyboard-shortcuts -p "/commands/custom/<Super>l" -n -t string -s "/usr/local/bin/hikmah-lock" 2>/dev/null || true\n'
    'xfconf-query -c xfce4-keyboard-shortcuts -p "/xfwm4/custom/<Super>Left" -n -t string -s "tile_left_key" 2>/dev/null || true\n'
    'xfconf-query -c xfce4-keyboard-shortcuts -p "/xfwm4/custom/<Super>Right" -n -t string -s "tile_right_key" 2>/dev/null || true\n'
    'xfconf-query -c xfce4-keyboard-shortcuts -p "/xfwm4/custom/<Super>Up" -n -t string -s "maximize_window_key" 2>/dev/null || true'
)
if "tile_on_move" not in s and old_sess_sleep in s:
    s = s.replace(old_sess_sleep, new_sess_sleep, 1)

s = s.replace('echo "hikmah:hikmah" | chpasswd', 'passwd -d hikmah >/dev/null 2>&1 || true')

old_own = "chown -R hikmah:hikmah /home/hikmah"
new_own = (
    "mkdir -p /home/hikmah/.config/xfce4/xfconf/xfce-perchannel-xml\n"
    "cp -f /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/*.xml /home/hikmah/.config/xfce4/xfconf/xfce-perchannel-xml/ 2>/dev/null || true\n"
    "chown -R hikmah:hikmah /home/hikmah"
)
if "/home/hikmah/.config/xfce4/xfconf/xfce-perchannel-xml" not in s and old_own in s:
    s = s.replace(old_own, new_own, 1)

open(p, "w").write(s)
print("  [OK] Upgraded build-hikmah-iso.sh -> v4.1!")
PY_ISO_V41
fi

# 6. Push ALL fixes to BOTH GitHub Repos (hikmahos + hikmahstore)
echo "[6/6] Pushing all fixes to GitHub (hikmahos & hikmahstore)..."
cd "$V2_DIR"
git fetch origin main && git pull --rebase --autostash origin main || true
git rm -q --ignore-unmatch \
    overlay/etc/xdg/autostart/hikmah-fm-bridge.desktop \
    overlay/etc/xdg/autostart/hikmah-nautilus-service.desktop \
    overlay/etc/xdg/autostart/hikmah-trash-watcher.desktop \
    overlay/usr/local/bin/hikmah-trash-watcher 2>/dev/null || true
git add -- \
    src/hikmah-taskbar/ src/hikmah-greeter/ \
    overlay/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/ \
    overlay/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/ \
    overlay/usr/local/share/applications/ \
    iso-builder/build-hikmah-iso.sh iso-builder/calamares/modules/users.conf \
    scripts/polish-v4-sync.sh 2>/dev/null || true
git diff --cached --quiet || git commit -m "Hikmah OS 2.0 Polish v4.1: Fix Window Edge Snapping, Remove Workspaces, Fix Power Popup Gutter (v2.9.2), Passwordless Live Unlock (Greeter v1.0.7) & Remove Dead Nautilus Autostart"
git push -u origin main
echo "  [OK] hikmahos    -> $(git log -1 --oneline)"

cd "$STORE_DIR"
git fetch origin main && git pull --rebase --autostash origin main || true
git rm -q --ignore-unmatch \
    deb/hikmah-greeter_1.0.0_amd64.deb deb/hikmah-greeter_1.0.6_amd64.deb \
    deb/markaz_2.0.1_amd64.deb \
    deb/hikmah-taskbar_2.9.1_amd64.deb deb/hikmah-startmenu_2.9.1_amd64.deb \
    deb/hikmah-controlcenter_2.9.1_amd64.deb 2>/dev/null || true
git add -- deb/*.deb 2>/dev/null || true
git diff --cached --quiet || git commit -m "Sync v4.1: hikmah-greeter v1.0.7, hikmah-taskbar/startmenu/controlcenter v2.9.2 & remove old duplicate .debs"
git push -u origin main
echo "  [OK] hikmahstore -> $(git log -1 --oneline)"

echo "=================================================================="
echo "  ALL FIXES LIVE & PUSHED TO GITHUB!"
echo "  - Window Edge Snapping : ON (drag left/right/top or Super+Left/Right)"
echo "  - Workspaces           : Removed (workspace_count=1)"
echo "  - Power Popup Gutter   : Fixed (v2.9.2)"
echo "  - Live ISO Password    : Removed (Press Enter on Live Lock Screen)"
echo "  - GitHub Repos         : Clean & deduplicated"
echo "=================================================================="
