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
SNIP_VER="1.0.2"

WORK="/tmp/hikmah-snip-v102-$$"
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

# 1. Patch hikmah-snip.h & hs_ui.c -> v1.0.2 (Timer Dropdown: 0s / 3s / 5s / 10s + Click-to-Cancel)
python3 - "$SRC_SNIP" "$SNIP_VER" << 'PY_SNIP_102'
import os, re, sys

d, ver = sys.argv[1], sys.argv[2]
hp = os.path.join(d, "hikmah-snip.h")
up = os.path.join(d, "hs_ui.c")

# ---- A. hikmah-snip.h ----
h = open(hp).read()
h = re.sub(r'#define HS_VER\s+"[^"]+"', f'#define HS_VER            "{ver}"', h, count=1)
if "GtkWidget *delay_pop;" not in h:
    h = h.replace(
        "    GtkWidget *lbl_autosave;",
        "    GtkWidget *lbl_autosave;\n    GtkWidget *delay_pop;\n    GtkWidget *delay_opt_btns[4];",
        1
    )
if "guint cd_tid;" not in h:
    h = h.replace(
        "    int cd_remain;",
        "    int cd_remain;\n    guint cd_tid;",
        1
    )
open(hp, "w").write(h)

# ---- B. hs_ui.c ----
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

# 1) Add Popover + Countdown sub-label CSS rules inside ui_apply_css()
if "popover.hs-delay-pop" not in u:
    old_css_tail = r'        "button:focus { outline: none; }\n",'
    new_css_tail = (
        r'        "popover.hs-delay-pop { background-color: rgba(20,23,31,0.97); border: 1px solid rgba(255,255,255,0.18); border-radius: 12px; padding: 6px; }\n"' + "\n"
        r'        "button.hs-pop-item { background-color: transparent; background-image: none; color: #e5e7eb; border: none; border-radius: 8px; padding: 7px 14px; font-size: 12.5px; font-weight: 600; min-width: 138px; }\n"' + "\n"
        r'        "button.hs-pop-item:hover { background-color: rgba(255,255,255,0.12); color: #ffffff; }\n"' + "\n"
        r'        "button.hs-pop-active { background-color: %s; color: %s; }\n"' + "\n"
        r'        "button.hs-pop-active:hover { background-color: %s; color: %s; }\n"' + "\n"
        r'        ".hs-cd-sub { color: #9aa1b0; font-size: 11.5px; font-weight: 600; padding-bottom: 10px; }\n"' + "\n"
        r'        "button:focus { outline: none; }\n",'
    )
    assert old_css_tail in u, "CSS tail anchor not found!"
    u = u.replace(old_css_tail, new_css_tail, 1)

    old_css_args = "        sub,\n        accent\n    );"
    new_css_args = "        sub,\n        accent,\n        accent, acc_fg, accent, acc_fg\n    );"
    assert old_css_args in u, "CSS args tail anchor not found!"
    u = u.replace(old_css_args, new_css_args, 1)

# 2) Clear app->delay_pop = NULL whenever ov_win is destroyed
u = u.replace(
    "        gtk_widget_destroy(app->ov_win);\n        app->ov_win = NULL;",
    "        gtk_widget_destroy(app->ov_win);\n        app->ov_win = NULL;\n        app->delay_pop = NULL;",
    1
)

# 3) Replace on_delay_btn_clicked() with Dropdown Popover (No Delay, 3s, 5s, 10s)
new_delay_block = r"""static void sync_delay_opt_styles(SnipApp *app) {
    const int vals[4] = { 0, 3, 5, 10 };
    for (int i = 0; i < 4; i++) {
        if (!app->delay_opt_btns[i]) continue;
        GtkStyleContext *sc = gtk_widget_get_style_context(app->delay_opt_btns[i]);
        if (app->delay_sec == vals[i]) gtk_style_context_add_class(sc, "hs-pop-active");
        else                           gtk_style_context_remove_class(sc, "hs-pop-active");
    }
}

static void on_delay_opt_clicked(GtkButton *b, gpointer data) {
    SnipApp *app = (SnipApp *)data;
    int secs = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(b), "delay-sec"));
    app->delay_sec = secs;
    if (app->delay_pop) gtk_popover_popdown(GTK_POPOVER(app->delay_pop));

    if (secs > 0) {
        hs_ungrab_overlay(app);
        if (app->ov_win) {
            gtk_widget_hide(app->ov_win);
            gtk_widget_destroy(app->ov_win);
            app->ov_win = NULL;
            app->delay_pop = NULL;
        }
        start_delay_countdown(app, secs);
    } else {
        if (app->lbl_delay) gtk_label_set_text(GTK_LABEL(app->lbl_delay), "0s ▾");
        sync_delay_opt_styles(app);
    }
}

static void on_delay_btn_clicked(GtkButton *b, gpointer data) {
    (void)b;
    SnipApp *app = (SnipApp *)data;
    if (!app->delay_pop) {
        app->delay_pop = gtk_popover_new(app->btn_delay);
        gtk_popover_set_position(GTK_POPOVER(app->delay_pop), GTK_POS_BOTTOM);
        gtk_popover_set_constrain_to(GTK_POPOVER(app->delay_pop), GTK_POPOVER_CONSTRAINT_WINDOW);
        gtk_popover_set_modal(GTK_POPOVER(app->delay_pop), TRUE);
        gtk_style_context_add_class(gtk_widget_get_style_context(app->delay_pop), "hs-delay-pop");

        GtkWidget *vb = gtk_box_new(GTK_ORIENTATION_VERTICAL, 3);
        const char *lbls[4] = { "No Delay (0s)", "3 Seconds", "5 Seconds", "10 Seconds" };
        const int   vals[4] = { 0, 3, 5, 10 };
        for (int i = 0; i < 4; i++) {
            GtkWidget *ob = gtk_button_new_with_label(lbls[i]);
            gtk_widget_set_can_focus(ob, FALSE);
            GtkWidget *ch = gtk_bin_get_child(GTK_BIN(ob));
            if (GTK_IS_LABEL(ch)) gtk_label_set_xalign(GTK_LABEL(ch), 0.0f);
            gtk_style_context_add_class(gtk_widget_get_style_context(ob), "hs-pop-item");
            g_object_set_data(G_OBJECT(ob), "delay-sec", GINT_TO_POINTER(vals[i]));
            g_signal_connect(ob, "clicked", G_CALLBACK(on_delay_opt_clicked), app);
            gtk_box_pack_start(GTK_BOX(vb), ob, FALSE, FALSE, 0);
            app->delay_opt_btns[i] = ob;
        }
        gtk_container_add(GTK_CONTAINER(app->delay_pop), vb);
        gtk_widget_show_all(vb);
    }
    sync_delay_opt_styles(app);
    if (gtk_widget_get_visible(app->delay_pop)) gtk_popover_popdown(GTK_POPOVER(app->delay_pop));
    else                                        gtk_popover_popup(GTK_POPOVER(app->delay_pop));
}"""

if "on_delay_opt_clicked" not in u:
    u = replace_c_function(u, "static void on_delay_btn_clicked(GtkButton *b, gpointer data) {", new_delay_block)

# 4) Close dropdown first on Esc if open
old_esc = "    if (ev->keyval == GDK_KEY_Escape) { hs_ungrab_overlay(app); gtk_main_quit(); return TRUE; }"
new_esc = (
    "    if (ev->keyval == GDK_KEY_Escape) {\n"
    "        if (app->delay_pop && gtk_widget_get_visible(app->delay_pop)) {\n"
    "            gtk_popover_popdown(GTK_POPOVER(app->delay_pop));\n"
    "            return TRUE;\n"
    "        }\n"
    "        hs_ungrab_overlay(app);\n"
    "        gtk_main_quit();\n"
    "        return TRUE;\n"
    "    }"
)
if "gtk_popover_popdown(GTK_POPOVER(app->delay_pop));" not in u.split("on_ov_key")[1][:400]:
    assert old_esc in u, "on_ov_key Esc line not found!"
    u = u.replace(old_esc, new_esc, 1)

# 5) Show dropdown arrow on timer button ("0s ▾") & clear delay_pop on rebuild
u = u.replace(
    'snprintf(dlbl, sizeof(dlbl), "%ds", app->delay_sec);',
    'snprintf(dlbl, sizeof(dlbl), "%ds ▾", app->delay_sec);',
    1
)
u = u.replace(
    'gtk_widget_set_tooltip_text(app->btn_delay, "Delay capture (cycles 0s / 3s / 5s)");',
    'gtk_widget_set_tooltip_text(app->btn_delay, "Delay Timer (0s / 3s / 5s / 10s)");',
    1
)
if "app->delay_pop = NULL;" not in u.split("ui_show_overlay(SnipApp *app) {")[1][:220]:
    u = u.replace(
        "static void ui_show_overlay(SnipApp *app) {\n    if (!app->screen_pb) { gtk_main_quit(); return; }",
        "static void ui_show_overlay(SnipApp *app) {\n    if (!app->screen_pb) { gtk_main_quit(); return; }\n    app->delay_pop = NULL;",
        1
    )

# 6) Upgrade start_delay_countdown() -> click countdown pill to cancel
new_cd_fn = r"""static gboolean on_cd_cancel_click(GtkWidget *w, GdkEventButton *ev, gpointer data) {
    (void)w; (void)ev;
    SnipApp *app = (SnipApp *)data;
    if (app->cd_tid > 0) { g_source_remove(app->cd_tid); app->cd_tid = 0; }
    if (app->cd_win) { gtk_widget_hide(app->cd_win); gtk_widget_destroy(app->cd_win); app->cd_win = NULL; }
    gtk_main_quit();
    return TRUE;
}

static void start_delay_countdown(SnipApp *app, int secs) {
    app->cd_remain = secs;
    app->cd_win = gtk_window_new(GTK_WINDOW_POPUP);
    hs_set_rgba_visual(app->cd_win);
    gtk_widget_set_name(app->cd_win, "hs-cd-win");
    gtk_window_set_keep_above(GTK_WINDOW(app->cd_win), TRUE);
    gtk_widget_add_events(app->cd_win, GDK_BUTTON_PRESS_MASK);
    g_signal_connect(app->cd_win, "button-press-event", G_CALLBACK(on_cd_cancel_click), app);

    GtkWidget *cd_card = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    gtk_style_context_add_class(gtk_widget_get_style_context(cd_card), "hs-cd-card");
    char b[32];
    snprintf(b, sizeof(b), "Snip in %d...", secs);
    app->cd_lbl = gtk_label_new(b);
    gtk_style_context_add_class(gtk_widget_get_style_context(app->cd_lbl), "hs-cd-lbl");
    GtkWidget *cd_sub = gtk_label_new("Click to cancel");
    gtk_style_context_add_class(gtk_widget_get_style_context(cd_sub), "hs-cd-sub");

    gtk_box_pack_start(GTK_BOX(cd_card), app->cd_lbl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(cd_card), cd_sub,      FALSE, FALSE, 0);
    gtk_container_add(GTK_CONTAINER(app->cd_win), cd_card);
    gtk_widget_show_all(app->cd_win);

    int cw = 230, ch = 96;
    gtk_window_get_size(GTK_WINDOW(app->cd_win), &cw, &ch);
    gtk_window_move(GTK_WINDOW(app->cd_win), (app->scr_w - cw) / 2, 42);
    app->cd_tid = g_timeout_add(1000, on_cd_tick, app);
}"""

if "on_cd_cancel_click" not in u:
    u = replace_c_function(u, "static void start_delay_countdown(SnipApp *app, int secs) {", new_cd_fn)
    u = u.replace(
        "    if (app->cd_remain <= 0) {\n        if (app->cd_win)",
        "    if (app->cd_remain <= 0) {\n        app->cd_tid = 0;\n        if (app->cd_win)",
        1
    )

open(up, "w").write(u)
print("[OK] Patched hikmah-snip -> v" + ver + " (Timer Dropdown: 0s / 3s / 5s / 10s + Click-to-Cancel Countdown)")
PY_SNIP_102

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
Description: Snipping Tool (hikmah-snip v${SNIP_VER}) - Windows 10/11 style Override-Redirect Screenshot Overlay with 3s/5s/10s Timer Dropdown, Crisp Vector Icons, 2x Magnifier & OCR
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
            "libgtk-3-0, libx11-6, xclip" "Windows 10/11 style Override-Redirect Screen Capture with 3s/5s/10s Timer Dropdown, Crisp Vector Icons, 2x Magnifier & OCR" "$ST_HIK" --no-push >/dev/null
    fi
fi

for REPO in "$STORE_DIR" "$V2_DIR"; do
    if [ -d "$REPO/.git" ]; then
        cd "$REPO"
        git add -A
        git diff --cached --quiet || git commit -m "Hikmah Snip v${SNIP_VER} (Timer Dropdown: 0s / 3s / 5s / 10s + Click-to-Cancel Countdown)"
        git pull --rebase origin main || true
        git push -u origin main
        echo "  [OK] $(basename "$REPO") -> $(git log -1 --oneline)"
    fi
done

echo "=================================================================="
echo "  HIKMAH SNIP v${SNIP_VER} READY & PUSHED!"
echo "  Test: PrintScreen -> Timer (0s ▾) par click karke 3s / 5s / 10s select karo!"
echo "=================================================================="
