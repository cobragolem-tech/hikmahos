#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
ROOTFS_DIR="$V2_DIR/rootfs"
SRC_SNIP="$V2_DIR/src/hikmah-snip"
OVERLAY_DIR="$V2_DIR/overlay"
DEB_OUT_DIR="$V2_DIR/out/debs"
SCRIPTS_DIR="$V2_DIR/scripts"
STORE_DIR="$HOME/hikmahstore"
SNIP_VER="1.0.3"

WORK="/tmp/hikmah-snip-v103-$$"
ST_DEB="$WORK/deb"
ST_HIK="$WORK/hik"
cleanup() {
    set +e
    for mp in "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"; do
        mountpoint -q "$mp" 2>/dev/null && sudo umount -lf "$mp" 2>/dev/null || true
    done
    sudo rm -rf "$ROOTFS_DIR/tmp/snip-build" "$ROOTFS_DIR/tmp/snip-deb" "$WORK" 2>/dev/null || rm -rf "$WORK" 2>/dev/null || true
    rm -f /tmp/hikmah-snip-install-$$.deb 2>/dev/null || true
}
trap cleanup EXIT

[ -f "$SRC_SNIP/hikmah-snip.h" ] && [ -f "$SRC_SNIP/hs_ui.c" ] || {
    echo "[ERROR] $SRC_SNIP source files nahi mile!"; exit 1;
}

# 1. Patch hikmah-snip.h & hs_ui.c -> v1.0.3 (Toast UI Fix)
python3 - "$SRC_SNIP" "$SNIP_VER" << 'PY_SNIP_103'
import os, re, sys

d, ver = sys.argv[1], sys.argv[2]
hp = os.path.join(d, "hikmah-snip.h")
up = os.path.join(d, "hs_ui.c")

h = open(hp).read()
h = re.sub(r'#define HS_VER\s+"[^"]+"', f'#define HS_VER            "{ver}"', h, count=1)
open(hp, "w").write(h)

u = open(up).read()

def replace_c_function(src, exact_def_header, new_body):
    start = src.find(exact_def_header)
    assert start != -1, f"Function def not found: {exact_def_header}"
    brace = src.find("{", start)
    depth = 0
    i = brace
    n = len(src)
    while i < n:
        ch = src[i]
        if ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                return src[:start] + new_body + src[i + 1:]
        i += 1
    raise RuntimeError(f"Unclosed function: {exact_def_header}")

new_css_fn = r"""static void ui_apply_css(SnipApp *app) {
    bool dk = app->sys_dark;
    const char *card    = dk ? "#181c24" : "#ffffff";
    const char *card_hv = dk ? "#252b38" : "#eaeef5";
    const char *thumbbg = dk ? "#0d1016" : "#f1f4f9";
    const char *fg      = dk ? "#f3f4f6" : "#15171c";
    const char *sub     = dk ? "#9aa3b2" : "#5e6472";
    const char *bdr     = dk ? "#2e3545" : "#d0d7e4";
    const char *accent  = app->accent_hex[0] ? app->accent_hex : HS_DEFAULT_ACCENT;

    double lum = 0.299 * app->acc_r + 0.587 * app->acc_g + 0.114 * app->acc_b;
    app->accent_is_light = (lum > 0.58);
    const char *acc_fg = app->accent_is_light ? "#0b111c" : "#ffffff";

    gchar *css = g_strdup_printf(
        ".hs-pill-bar { background-color: rgba(20,23,31,0.95); border: 1px solid rgba(255,255,255,0.16); border-radius: 999px; padding: 5px 8px; }\n"
        ".hs-pill-sep { background-color: rgba(255,255,255,0.16); min-width: 1px; margin: 5px 3px; }\n"
        "button.hs-mode-btn { background-color: transparent; background-image: none; color: #e5e7eb; border: none; border-radius: 999px; padding: 5px 12px; font-size: 12.5px; font-weight: 600; min-height: 28px; }\n"
        "button.hs-mode-btn:hover { background-color: rgba(255,255,255,0.12); color: #ffffff; }\n"
        "button.hs-mode-active { background-color: %s; color: %s; }\n"
        "button.hs-mode-active:hover { background-color: %s; color: %s; }\n"
        "button.hs-close-btn { background-color: rgba(229,57,53,0.20); background-image: none; color: #ff6b72; border: none; border-radius: 999px; min-width: 30px; min-height: 30px; padding: 0; }\n"
        "button.hs-close-btn:hover { background-color: #e53935; color: #ffffff; }\n"
        "#hs-cd-win { background-color: transparent; }\n"
        ".hs-cd-card { background-color: rgba(20,23,31,0.95); border: 2px solid %s; border-radius: 18px; }\n"
        ".hs-cd-lbl { color: #ffffff; font-size: 36px; font-weight: 800; padding: 14px 26px; }\n"
        "#hs-toast { background-color: transparent; }\n"
        ".hs-toast-card { background-color: %s; color: %s; border: 1.5px solid %s; border-radius: 14px; padding: 14px 14px 12px 14px; margin: 6px; box-shadow: 0 8px 22px rgba(0,0,0,0.48); }\n"
        ".hs-t-title { font-size: 13.5px; font-weight: 700; color: %s; }\n"
        ".hs-t-sub { font-size: 11.5px; color: %s; }\n"
        ".hs-t-badge { background-color: rgba(128,128,128,0.18); color: %s; border-radius: 6px; padding: 2px 8px; font-size: 11px; font-weight: 700; }\n"
        ".hs-thumb-frame { background-color: %s; border: 1px solid %s; border-radius: 10px; padding: 6px; }\n"
        "button.hs-act-btn { background-color: %s; background-image: none; color: %s; border: 1px solid %s; border-radius: 9px; padding: 5px 11px; font-size: 12px; font-weight: 600; min-height: 30px; min-width: 0; }\n"
        "button.hs-act-btn:hover { background-color: %s; color: %s; border-color: %s; }\n"
        "button.hs-act-primary { background-color: %s; background-image: none; color: %s; border: 1px solid %s; border-radius: 9px; padding: 5px 14px; font-size: 12px; font-weight: 700; min-height: 30px; min-width: 0; }\n"
        "button.hs-act-primary:hover { opacity: 0.90; }\n"
        "button.hs-t-x { background-color: rgba(128,128,128,0.12); background-image: none; color: %s; border: none; border-radius: 999px; min-width: 26px; min-height: 26px; padding: 0; font-size: 12px; font-weight: 700; }\n"
        "button.hs-t-x:hover { background-color: rgba(229,57,53,0.24); color: #ff5c63; }\n"
        "progressbar.hs-prog { margin-top: 2px; }\n"
        "progressbar.hs-prog trough { background-color: rgba(128,128,128,0.20); min-height: 4px; border-radius: 99px; border: none; }\n"
        "progressbar.hs-prog progress { background-color: %s; min-height: 4px; border-radius: 99px; border: none; }\n"
        "popover.hs-delay-pop { background-color: rgba(20,23,31,0.97); border: 1px solid rgba(255,255,255,0.18); border-radius: 12px; padding: 6px; }\n"
        "button.hs-pop-item { background-color: transparent; background-image: none; color: #e5e7eb; border: none; border-radius: 8px; padding: 7px 14px; font-size: 12.5px; font-weight: 600; min-width: 138px; }\n"
        "button.hs-pop-item:hover { background-color: rgba(255,255,255,0.12); color: #ffffff; }\n"
        "button.hs-pop-active { background-color: %s; color: %s; }\n"
        "button.hs-pop-active:hover { background-color: %s; color: %s; }\n"
        ".hs-cd-sub { color: #9aa1b0; font-size: 11.5px; font-weight: 600; padding-bottom: 10px; }\n"
        "button:focus { outline: none; }\n",
        accent, acc_fg, accent, acc_fg,
        accent,
        card, fg, bdr,
        fg, sub, sub,
        thumbbg, bdr,
        card_hv, fg, bdr, accent, acc_fg, accent,
        accent, acc_fg, accent,
        sub,
        accent,
        accent, acc_fg, accent, acc_fg
    );

    if (!app->css_prov) {
        app->css_prov = gtk_css_provider_new();
        GdkScreen *scr = gdk_screen_get_default();
        if (scr) gtk_style_context_add_provider_for_screen(scr, GTK_STYLE_PROVIDER(app->css_prov), GTK_STYLE_PROVIDER_PRIORITY_USER + 15);
    }
    gtk_css_provider_load_from_data(app->css_prov, css, -1, NULL);
    g_free(css);
}"""
u = replace_c_function(u, "static void ui_apply_css(SnipApp *app) {", new_css_fn)

# Switch NOTIFICATION -> UTILITY so XFCE/Picom stops forcing translucent opacity on toast
old_hint = "gtk_window_set_type_hint(GTK_WINDOW(app->toast_win), GDK_WINDOW_TYPE_HINT_NOTIFICATION);"
new_hint = "gtk_window_set_type_hint(GTK_WINDOW(app->toast_win), GDK_WINDOW_TYPE_HINT_UTILITY);"
if old_hint in u:
    u = u.replace(old_hint, new_hint, 1)

# Remove outer border_width on .hs-toast-card (CSS padding handles clean inner spacing)
old_vb = """    GtkWidget *vb = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
    gtk_container_set_border_width(GTK_CONTAINER(vb), 12);
    gtk_widget_set_size_request(vb, 348, -1);
    gtk_style_context_add_class(gtk_widget_get_style_context(vb), "hs-toast-card");"""

new_vb = """    GtkWidget *vb = gtk_box_new(GTK_ORIENTATION_VERTICAL, 10);
    gtk_widget_set_size_request(vb, 366, -1);
    gtk_style_context_add_class(gtk_widget_get_style_context(vb), "hs-toast-card");"""

if old_vb in u:
    u = u.replace(old_vb, new_vb, 1)
else:
    u = re.sub(
        r'GtkWidget \*vb = gtk_box_new\(GTK_ORIENTATION_VERTICAL, \d+\);\s*'
        r'gtk_container_set_border_width\(GTK_CONTAINER\(vb\), \d+\);\s*'
        r'gtk_widget_set_size_request\(vb, \d+, -1\);\s*'
        r'gtk_style_context_add_class\(gtk_widget_get_style_context\(vb\), "hs-toast-card"\);',
        new_vb.strip(),
        u,
        count=1
    )

if "gtk_window_set_resizable(GTK_WINDOW(app->toast_win), FALSE);" not in u:
    u = u.replace(
        '    gtk_window_set_decorated(GTK_WINDOW(app->toast_win), FALSE);',
        '    gtk_window_set_decorated(GTK_WINDOW(app->toast_win), FALSE);\n'
        '    gtk_window_set_resizable(GTK_WINDOW(app->toast_win), FALSE);',
        1
    )

if "gtk_widget_set_halign(img, GTK_ALIGN_CENTER);" not in u:
    u = u.replace(
        '    GtkWidget *img = gtk_image_new_from_pixbuf(thumb);',
        '    GtkWidget *img = gtk_image_new_from_pixbuf(thumb);\n'
        '    gtk_widget_set_halign(img, GTK_ALIGN_CENTER);\n'
        '    gtk_widget_set_valign(img, GTK_ALIGN_CENTER);',
        1
    )

u = u.replace('    int ww = 368, wh = 270;', '    int ww = 396, wh = 290;', 1)

open(up, "w").write(u)
print("[OK] Patched hikmah-snip -> v" + ver + " (Solid Opaque Padded Toast Card + Inset Progress Bar + Crisp Fluent Buttons)")
PY_SNIP_103

sudo -v
mkdir -p "$DEB_OUT_DIR" "$STORE_DIR/deb"

echo "[1/5] Compiling hikmah-snip v${SNIP_VER}..."
BIN_SRC=""
if [ -x "$ROOTFS_DIR/usr/bin/gcc" ] && sudo chroot "$ROOTFS_DIR" pkg-config --exists gtk+-3.0 x11 2>/dev/null; then
    sudo mount --bind /dev "$ROOTFS_DIR/dev"
    sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
    sudo mount --bind /proc "$ROOTFS_DIR/proc"
    sudo mount --bind /sys "$ROOTFS_DIR/sys"
    sudo rm -rf "$ROOTFS_DIR/tmp/snip-build" && sudo mkdir -p "$ROOTFS_DIR/tmp/snip-build"
    sudo cp -f "$SRC_SNIP"/* "$ROOTFS_DIR/tmp/snip-build/"
    sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CH_S'
cd /tmp/snip-build
make clean >/dev/null && make
install -m 755 hikmah-snip /usr/bin/hikmah-snip
ln -sf /usr/bin/hikmah-snip /usr/bin/snip
CH_S
    sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"
    BIN_SRC="$ROOTFS_DIR/usr/bin/hikmah-snip"
    cp -f "$BIN_SRC" "$SRC_SNIP/hikmah-snip"
else
    make -C "$SRC_SNIP" clean >/dev/null && make -C "$SRC_SNIP"
    BIN_SRC="$SRC_SNIP/hikmah-snip"
fi

echo "[2/5] Building hikmah-snip_${SNIP_VER}_amd64.deb + .hik..."
mkdir -p "$ST_DEB/DEBIAN" "$ST_DEB/usr/bin" "$ST_DEB/usr/share/applications" "$ST_DEB/usr/share/icons/hicolor/scalable/apps"
sudo cp -f "$BIN_SRC" "$ST_DEB/usr/bin/hikmah-snip"
ln -sf /usr/bin/hikmah-snip "$ST_DEB/usr/bin/snip"
cp -f "$OVERLAY_DIR/usr/share/applications/hikmah-snip.desktop" "$ST_DEB/usr/share/applications/"
cp -f "$SRC_SNIP/hikmah-snip.svg" "$ST_DEB/usr/share/icons/hicolor/scalable/apps/hikmah-snip.svg"
sudo chmod 755 "$ST_DEB/usr/bin/hikmah-snip"
chmod 644 "$ST_DEB/usr/share/applications/hikmah-snip.desktop" "$ST_DEB/usr/share/icons/hicolor/scalable/apps/hikmah-snip.svg"

KB=$(du -sk --exclude=DEBIAN "$ST_DEB" | awk '{print $1}')
cat << CTRL_EOF > "$ST_DEB/DEBIAN/control"
Package: hikmah-snip
Version: ${SNIP_VER}
Section: utils
Priority: optional
Architecture: amd64
Installed-Size: ${KB}
Maintainer: Cobra Golem Tech <linux@cobragolem.in>
Depends: libgtk-3-0t64 | libgtk-3-0, libx11-6, xclip
Recommends: tesseract-ocr, hikmah-gallery
Description: Snipping Tool (hikmah-snip v${SNIP_VER}) - Windows 10/11 style Override-Redirect Screenshot Overlay with Polished Toast UI, 3s/5s/10s Timer, 2x Magnifier & OCR
CTRL_EOF
printf '#!/bin/sh\nset -e\nupdate-desktop-database /usr/share/applications 2>/dev/null || true\ngtk-update-icon-cache -f /usr/share/icons/hicolor 2>/dev/null || true\nexit 0\n' > "$ST_DEB/DEBIAN/postinst"
chmod 755 "$ST_DEB/DEBIAN/postinst"

rm -f "$DEB_OUT_DIR"/hikmah-snip_*.deb "$STORE_DIR/deb"/hikmah-snip_*.deb
SNIP_DEB="$DEB_OUT_DIR/hikmah-snip_${SNIP_VER}_amd64.deb"
sudo dpkg-deb --build --root-owner-group "$ST_DEB" "$SNIP_DEB" >/dev/null
sudo chown "$USER:$USER" "$SNIP_DEB"

echo "[3/5] Installing hikmah-snip v${SNIP_VER} on Host (via /tmp -> zero _apt notice) + OG rootfs..."
pkill -u "$USER" -x hikmah-snip 2>/dev/null || true
cp -f "$SNIP_DEB" "/tmp/hikmah-snip-install-$$.deb"
sudo apt-get install -y --reinstall "/tmp/hikmah-snip-install-$$.deb"
rm -f "/tmp/hikmah-snip-install-$$.deb"

if [ -d "$ROOTFS_DIR/usr" ] && [ -x "$ROOTFS_DIR/usr/bin/dpkg" ]; then
    sudo mount --bind /dev "$ROOTFS_DIR/dev"
    sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
    sudo mount --bind /proc "$ROOTFS_DIR/proc"
    sudo mount --bind /sys "$ROOTFS_DIR/sys"
    sudo rm -rf "$ROOTFS_DIR/tmp/snip-deb" && sudo mkdir -p "$ROOTFS_DIR/tmp/snip-deb"
    sudo cp -f "$SNIP_DEB" "$ROOTFS_DIR/tmp/snip-deb/"
    sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CH_I'
dpkg -i --force-overwrite /tmp/snip-deb/*.deb 2>/dev/null || true
update-desktop-database /usr/share/applications /usr/local/share/applications 2>/dev/null || true
CH_I
    sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"
fi

echo "[4/5] Publishing & Selective GitHub Sync (ONLY hikmah-snip files)..."
if [ -d "$STORE_DIR" ]; then
    mkdir -p "$STORE_DIR/deb" "$STORE_DIR/apps/hikmah-snip/src"
    cp -f "$SNIP_DEB" "$STORE_DIR/deb/"
    cp -f "$SRC_SNIP/Makefile" "$SRC_SNIP/hikmah-snip.h" "$SRC_SNIP/hikmah-snip.svg" "$SRC_SNIP/hs_x11.c" "$SRC_SNIP/hs_ui.c" "$STORE_DIR/apps/hikmah-snip/src/"
    if [ -x "$SCRIPTS_DIR/store-publish.sh" ]; then
        mkdir -p "$ST_HIK/usr/bin" "$ST_HIK/usr/share/applications" "$ST_HIK/usr/share/icons/hicolor/scalable/apps"
        cp -f "$BIN_SRC" "$ST_HIK/usr/bin/hikmah-snip"
        ln -sf /usr/bin/hikmah-snip "$ST_HIK/usr/bin/snip"
        cp -f "$OVERLAY_DIR/usr/share/applications/hikmah-snip.desktop" "$ST_HIK/usr/share/applications/"
        cp -f "$SRC_SNIP/hikmah-snip.svg" "$ST_HIK/usr/share/icons/hicolor/scalable/apps/hikmah-snip.svg"
        bash "$SCRIPTS_DIR/store-publish.sh" "hikmah-snip" "Snipping Tool" "${SNIP_VER}" "Utility" \
            "libgtk-3-0, libx11-6, xclip" "Windows 10/11 style Override-Redirect Screen Capture with Polished Toast UI, 3s/5s/10s Timer, 2x Magnifier & OCR" "$ST_HIK" --no-push >/dev/null
    fi
fi

if [ -d "$V2_DIR/.git" ]; then
    cd "$V2_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git add -- src/hikmah-snip/hikmah-snip.h src/hikmah-snip/hs_ui.c scripts/snip-v103-toast.sh 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Hikmah Snip v${SNIP_VER} (Fix Toast Padding, Solid Opaque Card, Inset Progress Bar & Fluent Buttons)"
    git push -u origin main
    echo "  [OK] hikmah-v2 -> $(git log -1 --oneline)"
fi

if [ -d "$STORE_DIR/.git" ]; then
    cd "$STORE_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git rm -q --ignore-unmatch deb/hikmah-snip_1.0.2_amd64.deb deb/hikmah-snip_1.0.1_amd64.deb deb/hikmah-snip_1.0.0_amd64.deb 2>/dev/null || true
    git add -- deb/hikmah-snip_${SNIP_VER}_amd64.deb apps/hikmah-snip/src/ pool/hikmah-snip_${SNIP_VER}_amd64.hik index.json README.md 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Hikmah Snip v${SNIP_VER} (Polished Toast UI)"
    git push -u origin main
    echo "  [OK] hikmahstore -> $(git log -1 --oneline)"
fi

# 5. Complete GitHub Apps Inventory Audit
echo ""
echo "[5/5] === HIKMAH OS 2.0 — GITHUB APPS INVENTORY (hikmahstore) ==="
python3 - "$STORE_DIR" << 'PY_AUDIT'
import glob, json, os, sys

sd = sys.argv[1]
idx = os.path.join(sd, "index.json")
if os.path.isfile(idx):
    try:
        data = json.load(open(idx))
        apps = data.get("apps", data) if isinstance(data, dict) else data
        print(f"  index.json apps ({len(apps)} total):")
        print(f"  {'#':<3} {'Package ID':<24} {'Name':<22} {'Ver':<8} {'Category':<12} {'File'}")
        print("  " + "-" * 86)
        for i, a in enumerate(apps, 1):
            pid = a.get("id") or a.get("package") or a.get("pkg") or "-"
            nm  = a.get("name") or "-"
            vr  = a.get("version") or "-"
            cat = a.get("category") or "-"
            fl  = a.get("file") or a.get("url") or "-"
            print(f"  {i:<3} {pid:<24} {nm:<22} {vr:<8} {cat:<12} {os.path.basename(str(fl))}")
    except Exception as e:
        print(f"  [WARN] index.json parse error: {e}")

print("\n  pool/*.hik files:")
for i, p in enumerate(sorted(glob.glob(os.path.join(sd, "pool", "*.hik"))), 1):
    sz = os.path.getsize(p) // 1024
    print(f"    {i:2d}. {os.path.basename(p)} ({sz} KB)")

print("\n  deb/*.deb files:")
for i, p in enumerate(sorted(glob.glob(os.path.join(sd, "deb", "*.deb"))), 1):
    sz = os.path.getsize(p) // 1024
    print(f"    {i:2d}. {os.path.basename(p)} ({sz} KB)")

tp = os.path.join(sd, "default-thirdparty-apps.list")
if os.path.isfile(tp):
    pkgs = [l.strip() for l in open(tp) if l.strip() and not l.strip().startswith("#")]
    print(f"\n  default-thirdparty-apps.list ({len(pkgs)} packages): " + ", ".join(pkgs))
PY_AUDIT

echo "=================================================================="
echo "  HIKMAH SNIP v${SNIP_VER} TOAST FIXED & SYNCED!  Test: PrintScreen"
echo "=================================================================="
