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
SNIP_VER="1.0.1"

WORK="/tmp/hikmah-snip-v101fix-$$"
ST_DEB="$WORK/deb"
ST_HIK="$WORK/hik"
cleanup() {
    set +e
    for mp in "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"; do
        mountpoint -q "$mp" 2>/dev/null && sudo umount -lf "$mp" 2>/dev/null || true
    done
    sudo rm -rf "$ROOTFS_DIR/tmp/snip-build" "$ROOTFS_DIR/tmp/snip-deb" "$WORK" 2>/dev/null || rm -rf "$WORK" 2>/dev/null || true
}
trap cleanup EXIT

[ -f "$SRC_SNIP/hikmah-snip.h" ] && [ -f "$SRC_SNIP/hs_ui.c" ] || {
    echo "[ERROR] $SRC_SNIP source files nahi mile!"; exit 1;
}

# 1. Fix hs_ui.c CSS + Upgrade Overlay to X11 Override-Redirect (Above Taskbar & Start Menu)
python3 - "$SRC_SNIP" "$SNIP_VER" << 'PY_SNIP_FIX'
import os, re, sys

d, ver = sys.argv[1], sys.argv[2]
hp = os.path.join(d, "hikmah-snip.h")
up = os.path.join(d, "hs_ui.c")

h = open(hp).read()
h = re.sub(r'#define HS_VER\s+"[^"]+"', f'#define HS_VER            "{ver}"', h, count=1)
if "guint grab_tid;" not in h:
    h = h.replace(
        "    guint toast_tid;",
        "    guint toast_tid;\n    guint grab_tid;\n    int grab_tries;",
        1
    )
open(hp, "w").write(h)

u = open(up).read()

def replace_c_function(src, sig_prefix, new_body):
    start = src.find(sig_prefix)
    assert start != -1, f"Function not found: {sig_prefix}"
    brace = src.find("{", start)
    assert brace != -1, f"Opening brace not found: {sig_prefix}"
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
    raise RuntimeError(f"Unclosed function: {sig_prefix}")

# 1. Replace broken ui_apply_css() using raw string (ZERO backslash expansion!)
new_css_fn = r"""static void ui_apply_css(SnipApp *app) {
    bool dk = app->sys_dark;
    const char *card    = dk ? "#1b1e26" : "#ffffff";
    const char *card_hv = dk ? "#292e3b" : "#eaeef5";
    const char *fg      = dk ? "#f3f4f6" : "#15171c";
    const char *sub     = dk ? "#9aa1b0" : "#5e6472";
    const char *bdr     = dk ? "#303646" : "#d4dae6";
    const char *accent  = app->accent_hex[0] ? app->accent_hex : HS_DEFAULT_ACCENT;

    double lum = 0.299 * app->acc_r + 0.587 * app->acc_g + 0.114 * app->acc_b;
    app->accent_is_light = (lum > 0.58);
    const char *acc_fg = app->accent_is_light ? "#0b111c" : "#ffffff";

    gchar *css = g_strdup_printf(
        ".hs-pill-bar { background-color: rgba(20,23,31,0.94); border: 1px solid rgba(255,255,255,0.16); border-radius: 999px; padding: 5px 8px; }\n"
        ".hs-pill-sep { background-color: rgba(255,255,255,0.16); min-width: 1px; margin: 5px 3px; }\n"
        "button.hs-mode-btn { background-color: transparent; background-image: none; color: #e5e7eb; border: none; border-radius: 999px; padding: 5px 12px; font-size: 12.5px; font-weight: 600; min-height: 28px; }\n"
        "button.hs-mode-btn:hover { background-color: rgba(255,255,255,0.12); color: #ffffff; }\n"
        "button.hs-mode-active { background-color: %s; color: %s; }\n"
        "button.hs-mode-active:hover { background-color: %s; color: %s; }\n"
        "button.hs-close-btn { background-color: rgba(229,57,53,0.20); background-image: none; color: #ff6b72; border: none; border-radius: 999px; min-width: 30px; min-height: 30px; padding: 0; }\n"
        "button.hs-close-btn:hover { background-color: #e53935; color: #ffffff; }\n"
        "#hs-cd-win { background-color: transparent; }\n"
        ".hs-cd-card { background-color: rgba(20,23,31,0.94); border: 2px solid %s; border-radius: 18px; }\n"
        ".hs-cd-lbl { color: #ffffff; font-size: 36px; font-weight: 800; padding: 14px 26px; }\n"
        "#hs-toast { background-color: transparent; }\n"
        ".hs-toast-card { background-color: %s; color: %s; border: 1.5px solid %s; border-radius: 14px; }\n"
        ".hs-t-title { font-size: 13.5px; font-weight: 700; color: %s; }\n"
        ".hs-t-sub { font-size: 11.5px; color: %s; }\n"
        ".hs-t-badge { background-color: rgba(128,128,128,0.18); color: %s; border-radius: 6px; padding: 2px 7px; font-size: 11px; font-weight: 700; }\n"
        ".hs-thumb-frame { background-color: #0e1015; border: 1px solid %s; border-radius: 9px; padding: 4px; }\n"
        "button.hs-act-btn { background-color: %s; background-image: none; color: %s; border: 1px solid %s; border-radius: 999px; padding: 5px 11px; font-size: 12px; font-weight: 600; min-height: 28px; }\n"
        "button.hs-act-btn:hover { background-color: %s; color: %s; border-color: %s; }\n"
        "button.hs-act-primary { background-color: %s; background-image: none; color: %s; border: 1px solid %s; border-radius: 999px; padding: 5px 12px; font-size: 12px; font-weight: 700; min-height: 28px; }\n"
        "button.hs-act-primary:hover { opacity: 0.90; }\n"
        "button.hs-t-x { background-color: transparent; background-image: none; color: %s; border: none; border-radius: 999px; min-width: 26px; min-height: 26px; padding: 0; font-weight: 700; }\n"
        "button.hs-t-x:hover { background-color: rgba(229,57,53,0.22); color: #ff5c63; }\n"
        "progressbar.hs-prog trough { background-color: rgba(128,128,128,0.16); min-height: 3px; border-radius: 99px; border: none; }\n"
        "progressbar.hs-prog progress { background-color: %s; min-height: 3px; border-radius: 99px; border: none; }\n"
        "button:focus { outline: none; }\n",
        accent, acc_fg, accent, acc_fg,
        accent,
        card, fg, bdr,
        fg, sub, sub,
        bdr,
        card_hv, fg, bdr, accent, acc_fg, accent,
        accent, acc_fg, accent,
        sub,
        accent
    );

    if (!app->css_prov) {
        app->css_prov = gtk_css_provider_new();
        GdkScreen *scr = gdk_screen_get_default();
        if (scr) gtk_style_context_add_provider_for_screen(scr, GTK_STYLE_PROVIDER(app->css_prov), GTK_STYLE_PROVIDER_PRIORITY_USER + 15);
    }
    gtk_css_provider_load_from_data(app->css_prov, css, -1, NULL);
    g_free(css);
}"""
u = replace_c_function(u, "static void ui_apply_css(SnipApp *app)", new_css_fn)

# 2. Add X11 Override-Redirect Z-Raise & Keyboard Grab helpers before finish_with_pixbuf()
grab_helpers = r"""static void hs_ungrab_overlay(SnipApp *app) {
    if (app->grab_tid > 0) {
        g_source_remove(app->grab_tid);
        app->grab_tid = 0;
    }
    GdkDisplay *gdpy = gdk_display_get_default();
    GdkSeat *seat = gdpy ? gdk_display_get_default_seat(gdpy) : NULL;
    if (seat) gdk_seat_ungrab(seat);
}

static void hs_raise_overlay_x11(GtkWidget *win) {
    if (!win) return;
    GdkWindow *gw = gtk_widget_get_window(win);
    if (!gw) return;
    gdk_window_raise(gw);
    GdkDisplay *gdpy = gdk_window_get_display(gw);
    if (gdpy && GDK_IS_X11_DISPLAY(gdpy)) {
        Display *xdpy = gdk_x11_display_get_xdisplay(gdpy);
        Window xid = gdk_x11_window_get_xid(gw);
        if (xdpy && xid) {
            XRaiseWindow(xdpy, xid);
            XFlush(xdpy);
        }
    }
}

static gboolean on_grab_kbd_retry(gpointer data) {
    SnipApp *app = (SnipApp *)data;
    if (!app->ov_win) { app->grab_tid = 0; return G_SOURCE_REMOVE; }
    hs_raise_overlay_x11(app->ov_win);
    GdkWindow *gw = gtk_widget_get_window(app->ov_win);
    GdkDisplay *gdpy = gw ? gdk_window_get_display(gw) : NULL;
    GdkSeat *seat = gdpy ? gdk_display_get_default_seat(gdpy) : NULL;
    if (seat && gw) {
        GdkGrabStatus st = gdk_seat_grab(seat, gw, GDK_SEAT_CAPABILITY_KEYBOARD,
                                         TRUE, NULL, NULL, NULL, NULL);
        if (st == GDK_GRAB_SUCCESS) {
            app->grab_tid = 0;
            return G_SOURCE_REMOVE;
        }
    }
    app->grab_tries++;
    if (app->grab_tries >= 15) {
        app->grab_tid = 0;
        return G_SOURCE_REMOVE;
    }
    return G_SOURCE_CONTINUE;
}

"""
if "hs_ungrab_overlay(" not in u:
    anchor = "static void finish_with_pixbuf(SnipApp *app, GdkPixbuf *pb)"
    assert anchor in u, "finish_with_pixbuf not found!"
    u = u.replace(anchor, grab_helpers + anchor, 1)

# 3. Release keyboard grab cleanly whenever overlay closes
if "hs_ungrab_overlay(app);\n    if (app->ov_win)" not in u:
    u = u.replace(
        '    if (app->ov_win) {\n'
        '        gtk_widget_hide(app->ov_win);\n'
        '        gtk_widget_destroy(app->ov_win);\n'
        '        app->ov_win = NULL;\n'
        '    }',
        '    hs_ungrab_overlay(app);\n'
        '    if (app->ov_win) {\n'
        '        gtk_widget_hide(app->ov_win);\n'
        '        gtk_widget_destroy(app->ov_win);\n'
        '        app->ov_win = NULL;\n'
        '    }',
        1
    )
if "hs_ungrab_overlay(app); if (app->ov_win)" not in u:
    u = u.replace(
        'if (app->ov_win) { gtk_widget_hide(app->ov_win); gtk_widget_destroy(app->ov_win); app->ov_win = NULL; }',
        'hs_ungrab_overlay(app); if (app->ov_win) { gtk_widget_hide(app->ov_win); gtk_widget_destroy(app->ov_win); app->ov_win = NULL; }'
    )
u = u.replace(
    'static void on_ov_cancel_btn(GtkButton *b, gpointer data) { (void)b; (void)data; gtk_main_quit(); }',
    'static void on_ov_cancel_btn(GtkButton *b, gpointer data) { (void)b; hs_ungrab_overlay((SnipApp *)data); gtk_main_quit(); }'
)
u = u.replace(
    'if (ev->keyval == GDK_KEY_Escape) { gtk_main_quit(); return TRUE; }',
    'if (ev->keyval == GDK_KEY_Escape) { hs_ungrab_overlay(app); gtk_main_quit(); return TRUE; }'
)
u = u.replace(
    'if (ev->button == 3) { gtk_main_quit(); return TRUE; }',
    'if (ev->button == 3) { hs_ungrab_overlay(app); gtk_main_quit(); return TRUE; }'
)

# 4. Upgrade ov_win -> GTK_WINDOW_POPUP (X11 Override-Redirect ABOVE Taskbar & Start Menu!)
old_ov_create = """    app->ov_win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_window_set_decorated(GTK_WINDOW(app->ov_win), FALSE);
    gtk_window_set_skip_taskbar_hint(GTK_WINDOW(app->ov_win), TRUE);
    gtk_window_set_skip_pager_hint(GTK_WINDOW(app->ov_win), TRUE);
    gtk_window_set_keep_above(GTK_WINDOW(app->ov_win), TRUE);
    gtk_window_set_default_size(GTK_WINDOW(app->ov_win), app->scr_w, app->scr_h);
    gtk_window_move(GTK_WINDOW(app->ov_win), 0, 0);
    gtk_window_fullscreen(GTK_WINDOW(app->ov_win));"""

new_ov_create = """    /* GTK_WINDOW_POPUP = X11 Override-Redirect -> ALWAYS stacks ABOVE Taskbar & Start Menu! */
    app->ov_win = gtk_window_new(GTK_WINDOW_POPUP);
    gtk_window_set_decorated(GTK_WINDOW(app->ov_win), FALSE);
    gtk_window_set_skip_taskbar_hint(GTK_WINDOW(app->ov_win), TRUE);
    gtk_window_set_skip_pager_hint(GTK_WINDOW(app->ov_win), TRUE);
    gtk_window_set_keep_above(GTK_WINDOW(app->ov_win), TRUE);
    gtk_window_set_default_size(GTK_WINDOW(app->ov_win), app->scr_w, app->scr_h);
    gtk_widget_set_size_request(app->ov_win, app->scr_w, app->scr_h);
    gtk_window_move(GTK_WINDOW(app->ov_win), 0, 0);"""

if old_ov_create in u:
    u = u.replace(old_ov_create, new_ov_create, 1)

old_ov_present = "    gtk_window_present(GTK_WINDOW(app->ov_win));"
new_ov_present = """    gtk_window_move(GTK_WINDOW(app->ov_win), 0, 0);
    gtk_window_resize(GTK_WINDOW(app->ov_win), app->scr_w, app->scr_h);
    hs_raise_overlay_x11(app->ov_win);
    app->grab_tries = 0;
    if (app->grab_tid > 0) g_source_remove(app->grab_tid);
    on_grab_kbd_retry(app);
    if (app->grab_tid == 0 && app->grab_tries > 0) {
        app->grab_tid = g_timeout_add(40, on_grab_kbd_retry, app);
    }"""
if old_ov_present in u:
    u = u.replace(old_ov_present, new_ov_present, 1)

# 5. Clean the 3 minor misleading-indentation warnings
u = u.replace("    if (ix < 0) ix = 0; if (ix >= app->scr_w) ix = app->scr_w - 1;",
              "    if (ix < 0) ix = 0;\n    if (ix >= app->scr_w) ix = app->scr_w - 1;")
u = u.replace("    if (iy < 0) iy = 0; if (iy >= app->scr_h) iy = app->scr_h - 1;",
              "    if (iy < 0) iy = 0;\n    if (iy >= app->scr_h) iy = app->scr_h - 1;")
u = u.replace("    if (tw < 24) tw = 24; if (th < 24) th = 24;",
              "    if (tw < 24) tw = 24;\n    if (th < 24) th = 24;")

open(up, "w").write(u)
print("[OK] Fixed hs_ui.c CSS + Upgraded Overlay to X11 Override-Redirect (Above Taskbar & Start Menu)!")
PY_SNIP_FIX

sudo -v
mkdir -p "$DEB_OUT_DIR" "$STORE_DIR/deb"

echo "[1/4] Compiling hikmah-snip v${SNIP_VER}..."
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

echo "[2/4] Building hikmah-snip_${SNIP_VER}_amd64.deb + .hik..."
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
Description: Snipping Tool (hikmah-snip v${SNIP_VER}) - Windows 10/11 style Override-Redirect Screenshot Overlay with Crisp Vector Icons, 2x Magnifier & OCR
CTRL_EOF
printf '#!/bin/sh\nset -e\nupdate-desktop-database /usr/share/applications 2>/dev/null || true\ngtk-update-icon-cache -f /usr/share/icons/hicolor 2>/dev/null || true\nexit 0\n' > "$ST_DEB/DEBIAN/postinst"
chmod 755 "$ST_DEB/DEBIAN/postinst"

rm -f "$DEB_OUT_DIR"/hikmah-snip_*.deb "$STORE_DIR/deb"/hikmah-snip_*.deb
SNIP_DEB="$DEB_OUT_DIR/hikmah-snip_${SNIP_VER}_amd64.deb"
sudo dpkg-deb --build --root-owner-group "$ST_DEB" "$SNIP_DEB" >/dev/null
sudo chown "$USER:$USER" "$SNIP_DEB"

echo "[3/4] Installing hikmah-snip v${SNIP_VER} on Host (and OG rootfs if present)..."
pkill -u "$USER" -x hikmah-snip 2>/dev/null || true
sudo apt-get install -y --reinstall "$SNIP_DEB"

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

echo "[4/4] Syncing hikmahstore & hikmah-v2 to GitHub..."
if [ -d "$STORE_DIR" ]; then
    mkdir -p "$STORE_DIR/deb" "$STORE_DIR/apps/hikmah-snip/src"
    cp -f "$SNIP_DEB" "$STORE_DIR/deb/"
    cp -f "$SRC_SNIP"/* "$STORE_DIR/apps/hikmah-snip/src/"
    if [ -x "$SCRIPTS_DIR/store-publish.sh" ]; then
        mkdir -p "$ST_HIK/usr/bin" "$ST_HIK/usr/share/applications" "$ST_HIK/usr/share/icons/hicolor/scalable/apps"
        cp -f "$BIN_SRC" "$ST_HIK/usr/bin/hikmah-snip"
        ln -sf /usr/bin/hikmah-snip "$ST_HIK/usr/bin/snip"
        cp -f "$OVERLAY_DIR/usr/share/applications/hikmah-snip.desktop" "$ST_HIK/usr/share/applications/"
        cp -f "$SRC_SNIP/hikmah-snip.svg" "$ST_HIK/usr/share/icons/hicolor/scalable/apps/hikmah-snip.svg"
        bash "$SCRIPTS_DIR/store-publish.sh" "hikmah-snip" "Snipping Tool" "${SNIP_VER}" "Utility" \
            "libgtk-3-0, libx11-6, xclip" "Windows 10/11 style Override-Redirect Screen Capture with Crisp Vector Icons, 2x Magnifier & OCR" "$ST_HIK" --no-push >/dev/null
    fi
fi

for REPO in "$STORE_DIR" "$V2_DIR"; do
    if [ -d "$REPO/.git" ]; then
        cd "$REPO"
        git add -A
        git diff --cached --quiet || git commit -m "Hikmah Snip v${SNIP_VER} (Fix CSS Escape, Override-Redirect Above Taskbar/StartMenu, Crisp Cairo Icons & Auto-Contrast)"
        git pull --rebase origin main || true
        git push -u origin main
        echo "  [OK] $(basename "$REPO") -> $(git log -1 --oneline)"
    fi
done

echo "=================================================================="
echo "  HIKMAH SNIP v${SNIP_VER} FIXED, COMPILED & PUSHED!"
echo "  Test: Start Menu khol kar PrintScreen ya Super+Shift+S dabao!"
echo "=================================================================="
