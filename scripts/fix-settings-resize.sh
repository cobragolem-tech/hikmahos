#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
STORE_DIR="$HOME/hikmahstore"
DEB_OUT_DIR="$V2_DIR/out/debs"
SCRIPTS_DIR="$V2_DIR/scripts"
SRC_SET="$V2_DIR/src/hikmah-settings"
SET_VER="2.1.7"

WORK="/tmp/hikmah-set-resize-$$"
cleanup() { set +e; rm -rf "$WORK" /tmp/hikmah-settings-inst-$$.deb 2>/dev/null || true; }
trap cleanup EXIT
mkdir -p "$WORK" "$DEB_OUT_DIR" "$STORE_DIR/deb"

[ -f "$SRC_SET/hikmah-settings.c" ] || { echo "[ERROR] $SRC_SET/hikmah-settings.c nahi mila!"; exit 1; }

sudo -v
echo "=================================================================="
echo "  HIKMAH SETTINGS v${SET_VER} — FULL RESIZE & HALF-SCREEN SNAP FIX"
echo "=================================================================="

# 1. Patch hikmah-settings.c & page_display_style.c to remove GTK3 min_width lock
echo "[1/3] Patching hikmah-settings (Non-homogeneous Stack + Auto H-Scroll + Clean Min Size)..."
python3 - "$SRC_SET" << 'PY_SET_RESIZE'
import os, re, sys

d = sys.argv[1]
main_c = os.path.join(d, "hikmah-settings.c")
disp_c = os.path.join(d, "page_display_style.c")

s = open(main_c).read()

s = s.replace(
    "gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(sc), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);",
    "gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(sc), GTK_POLICY_AUTOMATIC, GTK_POLICY_AUTOMATIC);\n"
    "    gtk_scrolled_window_set_propagate_natural_width(GTK_SCROLLED_WINDOW(sc), FALSE);"
)
s = s.replace(
    "gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(nsc), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);",
    "gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(nsc), GTK_POLICY_AUTOMATIC, GTK_POLICY_AUTOMATIC);\n"
    "    gtk_scrolled_window_set_propagate_natural_width(GTK_SCROLLED_WINDOW(nsc), FALSE);"
)

s = s.replace("gtk_widget_set_size_request(hs->sidebar_wrap, 272, -1);",
              "gtk_widget_set_size_request(hs->sidebar_wrap, 224, -1);")
s = s.replace("gtk_widget_set_size_request(hs.sidebar_wrap, 272, -1);",
              "gtk_widget_set_size_request(hs.sidebar_wrap, 224, -1);")

if "gtk_stack_set_hhomogeneous" not in s:
    s = re.sub(
        r'(hs\.page_stack\s*=\s*gtk_stack_new\s*\(\s*\)\s*;)',
        r'\1\n    gtk_stack_set_hhomogeneous(GTK_STACK(hs.page_stack), FALSE);\n'
        r'    gtk_stack_set_vhomogeneous(GTK_STACK(hs.page_stack), FALSE);',
        s, count=1
    )

if "GDK_HINT_MIN_SIZE" not in s:
    s = s.replace(
        "gtk_window_set_default_size(GTK_WINDOW(hs.win), 940, 620);",
        "gtk_window_set_default_size(GTK_WINDOW(hs.win), 940, 620);\n"
        "    gtk_window_set_resizable(GTK_WINDOW(hs.win), TRUE);\n"
        "    { GdkGeometry _g = {0}; _g.min_width = 380; _g.min_height = 420;\n"
        "      gtk_window_set_geometry_hints(GTK_WINDOW(hs.win), NULL, &_g, GDK_HINT_MIN_SIZE); }",
        1
    )

open(main_c, "w").write(s)
print("  [OK] Patched hikmah-settings.c")

if os.path.exists(disp_c):
    ds = open(disp_c).read()
    ds = ds.replace(
        "gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(isc), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);",
        "gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(isc), GTK_POLICY_AUTOMATIC, GTK_POLICY_AUTOMATIC);\n"
        "    gtk_scrolled_window_set_propagate_natural_width(GTK_SCROLLED_WINDOW(isc), FALSE);"
    )
    ds = ds.replace(
        "gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(csc), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);",
        "gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(csc), GTK_POLICY_AUTOMATIC, GTK_POLICY_AUTOMATIC);\n"
        "    gtk_scrolled_window_set_propagate_natural_width(GTK_SCROLLED_WINDOW(csc), FALSE);"
    )
    open(disp_c, "w").write(ds)
    print("  [OK] Patched page_display_style.c")
PY_SET_RESIZE

# 2. Compile, Package & Install hikmah-settings v2.1.7
echo "[2/3] Compiling & installing hikmah-settings v${SET_VER}..."
make -C "$SRC_SET" clean >/dev/null && make -C "$SRC_SET"

SET_BIN="$SRC_SET/hikmah-settings"
OLD_SET_DEB=$(ls -1 "$STORE_DIR"/deb/hikmah-settings_*.deb "$DEB_OUT_DIR"/hikmah-settings_*.deb 2>/dev/null | head -n 1 || true)
if [ -x "$SET_BIN" ] && [ -n "$OLD_SET_DEB" ]; then
    mkdir -p "$WORK/set_deb"
    dpkg-deb -R "$OLD_SET_DEB" "$WORK/set_deb"
    cp -f "$SET_BIN" "$WORK/set_deb/usr/bin/hikmah-settings"
    chmod 755 "$WORK/set_deb/usr/bin/hikmah-settings"
    sed -i "s|^Version:.*|Version: ${SET_VER}|" "$WORK/set_deb/DEBIAN/control"
    rm -f "$DEB_OUT_DIR"/hikmah-settings_*.deb "$STORE_DIR/deb"/hikmah-settings_*.deb
    SET_DEB="$DEB_OUT_DIR/hikmah-settings_${SET_VER}_amd64.deb"
    sudo dpkg-deb --build --root-owner-group "$WORK/set_deb" "$SET_DEB" >/dev/null
    sudo chown "$USER:$USER" "$SET_DEB"
    cp -f "$SET_DEB" "/tmp/hikmah-settings-inst-$$.deb"
    sudo apt-get install -y --reinstall "/tmp/hikmah-settings-inst-$$.deb" >/dev/null
    cp -f "$SET_DEB" "$STORE_DIR/deb/"
    echo "  [OK] Installed & packaged hikmah-settings v${SET_VER}!"
else
    sudo cp -f "$SET_BIN" /usr/bin/hikmah-settings
    echo "  [OK] Updated /usr/bin/hikmah-settings"
fi

# 3. Publish & Selective GitHub Sync
echo "[3/3] Syncing hikmah-settings v${SET_VER} to GitHub..."
if [ -d "$STORE_DIR" ] && [ -x "$SCRIPTS_DIR/store-publish.sh" ]; then
    mkdir -p "$STORE_DIR/apps/hikmah-settings/src" "$WORK/h_set/usr/bin"
    cp -f "$SRC_SET/hikmah-settings.c" "$SRC_SET/page_display_style.c" "$STORE_DIR/apps/hikmah-settings/src/" 2>/dev/null || true
    cp -f "$SET_BIN" "$WORK/h_set/usr/bin/hikmah-settings"
    bash "$SCRIPTS_DIR/store-publish.sh" "hikmah-settings" "Hikmah Settings" "${SET_VER}" "System" \
        "libgtk-3-0, mugshot" \
        "One UI System Settings with Full Window Resize, Edge/Corner Snap, Lock-Wallpaper Sync & User Profile" \
        "$WORK/h_set" --no-push >/dev/null
fi

if [ -d "$V2_DIR/.git" ]; then
    cd "$V2_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git add -- src/hikmah-settings/hikmah-settings.c src/hikmah-settings/page_display_style.c \
               scripts/fix-settings-resize.sh 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Hikmah Settings v${SET_VER}: Fix Window Resize & Half/Corner Snap (Non-homogeneous Stack + Auto H-Scroll)"
    git push -u origin main
    echo "  [OK] hikmah-v2 -> $(git log -1 --oneline)"
fi
if [ -d "$STORE_DIR/.git" ]; then
    cd "$STORE_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git add -- deb/hikmah-settings_*.deb pool/hikmah-settings_*.hik apps/hikmah-settings/src/ \
               catalog.json README.md 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Hikmah Settings v${SET_VER} (Full Resize & Snap Fix)"
    git push -u origin main
    echo "  [OK] hikmahstore -> $(git log -1 --oneline)"
fi

echo ""
echo "=== HIKMAH-STORE SOURCE AUDIT (FOR FLATHUB + RESIZE UPGRADE) ==="
STORE_SRC=$(find "$V2_DIR/src" -maxdepth 2 -iname "*store*" -type d 2>/dev/null | head -n 1 || true)
echo "  Store source dir: ${STORE_SRC:-NOT FOUND}"
if [ -n "$STORE_SRC" ] && [ -d "$STORE_SRC" ]; then
    ls -lh "$STORE_SRC"
    echo "--- Makefile ---"
    cat "$STORE_SRC/Makefile" 2>/dev/null || true
    echo "--- Sidebar / Tabs / Scrolled / Window size lines ---"
    grep -rn -E "set_default_size|set_size_request|GTK_POLICY|sidebar|nav|category|Installed|Updates|catalog|curl|struct " "$STORE_SRC"/*.c "$STORE_SRC"/*.h 2>/dev/null | head -n 75 || true
else
    ls -la "$V2_DIR/src/"
fi
echo "=================================================================="
echo "  DONE! hikmah-settings khol kar left/right/corner snap & resize test karo!"
echo "=================================================================="
