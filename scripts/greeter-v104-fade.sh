#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
STORE_DIR="$HOME/hikmahstore"
OVERLAY_DIR="$V2_DIR/overlay"
DEB_OUT_DIR="$V2_DIR/out/debs"
SCRIPTS_DIR="$V2_DIR/scripts"
SRC_GR="$V2_DIR/src/hikmah-greeter"
GR_VER="1.0.4"

WORK="/tmp/hikmah-gr104-$$"
cleanup() { set +e; rm -rf "$WORK" /tmp/hikmah-greeter-inst-$$.deb 2>/dev/null || true; }
trap cleanup EXIT
mkdir -p "$WORK"

[ -f "$SRC_GR/hikmah-greeter.h" ] && [ -f "$SRC_GR/hg_greeter.c" ] || {
    echo "[ERROR] $SRC_GR files nahi mile!"; exit 1;
}

python3 - "$SRC_GR" "$GR_VER" << 'PY_GR104'
import os, re, sys

d, ver = sys.argv[1], sys.argv[2]
hp = os.path.join(d, "hikmah-greeter.h")
mp = os.path.join(d, "hg_greeter.c")

h = open(hp).read()
h = re.sub(r'#define HG_VER\s+"[^"]+"', f'#define HG_VER              "{ver}"', h, count=1)
if "double lock_fade;" not in h:
    h = h.replace("    double unlock_fade;", "    double lock_fade;\n    double unlock_fade;", 1)
open(hp, "w").write(h)

m = open(mp).read()

# 1. Subtle gentle clock rise during lock_fade entrance
if "a->lock_fade" not in m:
    m = m.replace(
        "double cx = aw * 0.5, cy = ah * 0.27 + sy;",
        "double ent_off = (1.0 - pow(a->lock_fade, 2.0)) * 22.0;\n"
        "        double cx = aw * 0.5, cy = ah * 0.27 + sy + ent_off;",
        1
    )

    # 2. Smooth 60fps window fade-in on lock + smooth full-window fade-out on unlock
    old_tick = "    GreeterApp *a = (GreeterApp *)d;\n    bool draw = false;"
    new_tick = (
        "    GreeterApp *a = (GreeterApp *)d;\n    bool draw = false;\n"
        "    if (a->lock_fade < 1.0) {\n"
        "        a->lock_fade += 0.08;\n"
        "        if (a->lock_fade >= 1.0) a->lock_fade = 1.0;\n"
        "        double ease = 1.0 - pow(1.0 - a->lock_fade, 3.0);\n"
        "        gtk_widget_set_opacity(a->win, ease);\n"
        "        draw = true;\n"
        "    }"
    )
    assert old_tick in m, "on_anim_tick header not found!"
    m = m.replace(old_tick, new_tick, 1)

    m = m.replace(
        "        gtk_widget_set_opacity(a->auth_box, op);\n        gtk_widget_set_opacity(a->bottom_bar, op);",
        "        gtk_widget_set_opacity(a->auth_box, op);\n"
        "        gtk_widget_set_opacity(a->bottom_bar, op);\n"
        "        if (g_lock_mode) gtk_widget_set_opacity(a->win, fmax(0.0, 1.0 - a->unlock_fade));",
        1
    )

    # 3. Initialize lock_fade = 0.0 for --lock mode (1.0 for LightDM/preview)
    m = m.replace(
        "    app.last_activity = time(NULL);",
        "    app.last_activity = time(NULL);\n    app.lock_fade = g_lock_mode ? 0.0 : 1.0;",
        1
    )
    m = m.replace(
        "    gtk_widget_show_all(app.win);",
        "    if (g_lock_mode) gtk_widget_set_opacity(app.win, 0.0);\n    gtk_widget_show_all(app.win);",
        1
    )

open(mp, "w").write(m)
print("[OK] Patched hikmah-greeter -> v" + ver + " (Smooth Lock Fade-In & Unlock Dissolve)")
PY_GR104

sudo -v
echo "[1/3] Compiling & packaging hikmah-greeter v${GR_VER}..."
make -C "$SRC_GR" clean >/dev/null && make -C "$SRC_GR"

GRD="$WORK/gr"
mkdir -p "$GRD/DEBIAN" "$GRD/usr/sbin" "$GRD/usr/bin" "$GRD/usr/local/bin" \
         "$GRD/usr/share/xgreeters" "$GRD/usr/share/hikmah/wallpapers" \
         "$GRD/etc/pam.d" "$GRD/var/cache/hikmah-greeter"
cp -f "$SRC_GR/hikmah-greeter" "$GRD/usr/sbin/hikmah-greeter"
ln -sf /usr/sbin/hikmah-greeter "$GRD/usr/bin/hikmah-greeter"
cp -f "$OVERLAY_DIR/usr/local/bin/hikmah-lock" "$GRD/usr/local/bin/hikmah-lock"
cp -f "$OVERLAY_DIR/etc/pam.d/hikmah-lock" "$GRD/etc/pam.d/hikmah-lock"
cp -f "$OVERLAY_DIR/usr/share/xgreeters/hikmah-greeter.desktop" "$GRD/usr/share/xgreeters/"
cp -f "$OVERLAY_DIR/usr/share/hikmah/wallpapers/hikmah-lock-default.svg" "$GRD/usr/share/hikmah/wallpapers/"
chmod 755 "$GRD/usr/sbin/hikmah-greeter" "$GRD/usr/local/bin/hikmah-lock"
chmod 644 "$GRD/etc/pam.d/hikmah-lock" "$GRD/usr/share/xgreeters/hikmah-greeter.desktop" \
          "$GRD/usr/share/hikmah/wallpapers/hikmah-lock-default.svg"
chmod 1777 "$GRD/var/cache/hikmah-greeter"

KB=$(du -sk --exclude=DEBIAN "$GRD" | awk '{print $1}')
cat << CTRL_GR > "$GRD/DEBIAN/control"
Package: hikmah-greeter
Version: ${GR_VER}
Section: x11
Priority: optional
Architecture: amd64
Installed-Size: ${KB}
Maintainer: Cobra Golem Tech <linux@cobragolem.in>
Depends: libgtk-3-0t64 | libgtk-3-0, liblightdm-gobject-1-0, libpam0g, lightdm, x11-xserver-utils
Description: Hikmah OS 2.0 Lock & Login Screen (v${GR_VER}) - Smooth Fade-In/Out, Instant Zero-Flash Lock & Dark OSK
CTRL_GR

mkdir -p "$DEB_OUT_DIR" "$STORE_DIR/deb"
rm -f "$DEB_OUT_DIR"/hikmah-greeter_*.deb "$STORE_DIR/deb"/hikmah-greeter_*.deb
GR_DEB="$DEB_OUT_DIR/hikmah-greeter_${GR_VER}_amd64.deb"
sudo dpkg-deb --build --root-owner-group "$GRD" "$GR_DEB" >/dev/null
sudo chown "$USER:$USER" "$GR_DEB"

echo "[2/3] Installing hikmah-greeter v${GR_VER}..."
cp -f "$GR_DEB" "/tmp/hikmah-greeter-inst-$$.deb"
sudo apt-get install -y --reinstall "/tmp/hikmah-greeter-inst-$$.deb" >/dev/null

echo "[3/3] Publishing & syncing v${GR_VER} to GitHub..."
if [ -d "$STORE_DIR" ]; then
    mkdir -p "$STORE_DIR/apps/hikmah-greeter/src"
    cp -f "$GR_DEB" "$STORE_DIR/deb/"
    cp -f "$SRC_GR/Makefile" "$SRC_GR/hikmah-greeter.h" "$SRC_GR/hg_gfx.c" "$SRC_GR/hg_osk.c" "$SRC_GR/hg_greeter.c" \
          "$STORE_DIR/apps/hikmah-greeter/src/"
    if [ -x "$SCRIPTS_DIR/store-publish.sh" ]; then
        ST_GR="$WORK/h_gr"
        mkdir -p "$ST_GR/usr/sbin" "$ST_GR/usr/bin" "$ST_GR/usr/local/bin" "$ST_GR/etc/pam.d" "$ST_GR/usr/share/xgreeters" "$ST_GR/usr/share/hikmah/wallpapers"
        cp -f "$SRC_GR/hikmah-greeter" "$ST_GR/usr/sbin/hikmah-greeter"
        ln -sf /usr/sbin/hikmah-greeter "$ST_GR/usr/bin/hikmah-greeter"
        cp -f "$OVERLAY_DIR/usr/local/bin/hikmah-lock" "$ST_GR/usr/local/bin/"
        cp -f "$OVERLAY_DIR/etc/pam.d/hikmah-lock" "$ST_GR/etc/pam.d/"
        cp -f "$OVERLAY_DIR/usr/share/xgreeters/hikmah-greeter.desktop" "$ST_GR/usr/share/xgreeters/"
        cp -f "$OVERLAY_DIR/usr/share/hikmah/wallpapers/hikmah-lock-default.svg" "$ST_GR/usr/share/hikmah/wallpapers/"
        bash "$SCRIPTS_DIR/store-publish.sh" "hikmah-greeter" "Hikmah Lock Screen" "${GR_VER}" "System" \
            "libgtk-3-0, liblightdm-gobject-1-0, libpam0g, x11-xserver-utils" \
            "Windows 11 Style Swipe-Up Lock Screen with Smooth Fade-In/Out Animation & Dark OSK" \
            "$ST_GR" --no-push >/dev/null
    fi
fi

if [ -d "$V2_DIR/.git" ]; then
    cd "$V2_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git add -- src/hikmah-greeter/ scripts/greeter-v104-fade.sh 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Hikmah Greeter v${GR_VER}: Smooth Cubic-Ease Fade-In on Super+L & Unlock Dissolve"
    git push -u origin main
fi
if [ -d "$STORE_DIR/.git" ]; then
    cd "$STORE_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git rm -q --ignore-unmatch deb/hikmah-greeter_1.0.3_amd64.deb 2>/dev/null || true
    git add -- deb/hikmah-greeter_${GR_VER}_amd64.deb pool/hikmah-greeter_${GR_VER}_amd64.hik \
               apps/hikmah-greeter/src/ catalog.json README.md 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Hikmah Greeter v${GR_VER} (Smooth Fade-In/Out)"
    git push -u origin main
fi

echo "=================================================================="
echo "  DONE! Super + L dabao -> Smooth Fade-In & Unlock Dissolve LIVE!"
echo "=================================================================="
