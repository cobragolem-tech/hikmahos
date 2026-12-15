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
SNIP_VER="1.0.0"

WORK="/tmp/hikmah-snip-build-$$"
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

[ -f "$SRC_SNIP/hikmah-snip.h" ] && [ -f "$SRC_SNIP/hs_x11.c" ] && [ -f "$SRC_SNIP/hs_ui.part1" ] || {
    echo "[ERROR] Pehle Part 1 (snip-p1-core.sh) aur Part 2 (snip-p2-overlay.sh) run karo!"; exit 1;
}

# 1. Write hs_ui.part2 (Bottom-Right Preview Toast Notification + main())
cat << 'HS_P2_EOF' > "$SRC_SNIP/hs_ui.part2"

/* ==================== BOTTOM-RIGHT PREVIEW TOAST NOTIFICATION ==================== */
static void toast_reset_timer(SnipApp *app, int sec) {
    app->toast_max_ticks = sec * 20;
    app->toast_ticks = 0;
    if (app->toast_prog) gtk_progress_bar_set_fraction(GTK_PROGRESS_BAR(app->toast_prog), 1.0);
}

static gboolean on_toast_tick(gpointer data) {
    SnipApp *app = (SnipApp *)data;
    if (app->toast_hover) return G_SOURCE_CONTINUE;
    app->toast_ticks++;
    double frac = 1.0 - ((double)app->toast_ticks / (double)app->toast_max_ticks);
    if (frac < 0.0) frac = 0.0;
    if (app->toast_prog) gtk_progress_bar_set_fraction(GTK_PROGRESS_BAR(app->toast_prog), frac);
    if (app->toast_ticks >= app->toast_max_ticks) {
        app->toast_tid = 0;
        gtk_main_quit();
        return G_SOURCE_REMOVE;
    }
    return G_SOURCE_CONTINUE;
}

static gboolean on_toast_enter(GtkWidget *w, GdkEventCrossing *ev, gpointer d) { (void)w; (void)ev; ((SnipApp *)d)->toast_hover = true; return FALSE; }
static gboolean on_toast_leave(GtkWidget *w, GdkEventCrossing *ev, gpointer d) { (void)w; (void)ev; ((SnipApp *)d)->toast_hover = false; return FALSE; }
static void on_toast_close(GtkButton *b, gpointer d) { (void)b; (void)d; gtk_main_quit(); }

static void on_toast_save(GtkButton *b, gpointer data) {
    (void)b;
    SnipApp *app = (SnipApp *)data;
    if (app->is_saved && app->saved_path[0]) {
        hs_open_folder(app->saved_path);
        gtk_main_quit();
        return;
    }
    char out[768];
    if (hs_save_to_screenshots(app, out, sizeof(out))) {
        const char *sl = strrchr(out, '/');
        char msg[320];
        snprintf(msg, sizeof(msg), "Saved: ~/Pictures/Screenshots/%s", sl ? (sl + 1) : out);
        gtk_label_set_text(GTK_LABEL(app->toast_lbl_sub), msg);
        gtk_button_set_label(GTK_BUTTON(app->toast_btn_save), "✓ Folder");
        toast_reset_timer(app, 4);
    }
}

static void on_toast_save_as(GtkButton *b, gpointer data) {
    (void)b;
    SnipApp *app = (SnipApp *)data;
    app->toast_hover = true;
    GtkWidget *fc = gtk_file_chooser_dialog_new(
        "Save Screenshot As", GTK_WINDOW(app->toast_win), GTK_FILE_CHOOSER_ACTION_SAVE,
        "Cancel", GTK_RESPONSE_CANCEL, "Save", GTK_RESPONSE_ACCEPT, NULL);
    gtk_file_chooser_set_do_overwrite_confirmation(GTK_FILE_CHOOSER(fc), TRUE);

    char defdir[640];
    snprintf(defdir, sizeof(defdir), "%s/Pictures/Screenshots", app->home_dir);
    mkdir(defdir, 0755);
    gtk_file_chooser_set_current_folder(GTK_FILE_CHOOSER(fc), defdir);

    time_t now = time(NULL);
    char fname[64];
    strftime(fname, sizeof(fname), "Screenshot_%Y%m%d_%H%M%S.png", localtime(&now));
    gtk_file_chooser_set_current_name(GTK_FILE_CHOOSER(fc), fname);

    if (gtk_dialog_run(GTK_DIALOG(fc)) == GTK_RESPONSE_ACCEPT) {
        gchar *fn = gtk_file_chooser_get_filename(GTK_FILE_CHOOSER(fc));
        if (fn && hs_save_to_custom_path(app, fn)) {
            gtk_label_set_text(GTK_LABEL(app->toast_lbl_sub), fn);
            gtk_button_set_label(GTK_BUTTON(app->toast_btn_save), "✓ Folder");
        }
        g_free(fn);
    }
    gtk_widget_destroy(fc);
    app->toast_hover = false;
    toast_reset_timer(app, 4);
}

static void on_toast_edit(GtkButton *b, gpointer data) {
    (void)b;
    SnipApp *app = (SnipApp *)data;
    char path[768];
    if (hs_save_to_screenshots(app, path, sizeof(path))) {
        hs_open_in_gallery(path);
    } else if (app->tmp_png[0]) {
        hs_open_in_gallery(app->tmp_png);
    }
    gtk_main_quit();
}

static gboolean on_thumb_click(GtkWidget *w, GdkEventButton *ev, gpointer data) {
    (void)w;
    if (ev->button == 1) { on_toast_edit(NULL, data); return TRUE; }
    return FALSE;
}

static void on_toast_ocr(GtkButton *b, gpointer data) {
    (void)b;
    SnipApp *app = (SnipApp *)data;
    app->toast_hover = true;
    const char *src = app->is_saved ? app->saved_path : app->tmp_png;
    char *txt = hs_run_ocr_on_file(src);
    if (txt && txt[0]) {
        hs_copy_text_to_clipboard(txt);
        gtk_button_set_label(GTK_BUTTON(app->toast_btn_ocr), "✓ Text Copied");
        gtk_label_set_text(GTK_LABEL(app->toast_lbl_sub), "Extracted text copied to clipboard (Ctrl+V)");
        g_free(txt);
    } else {
        gtk_button_set_label(GTK_BUTTON(app->toast_btn_ocr), "No Text");
        gtk_label_set_text(GTK_LABEL(app->toast_lbl_sub), "No readable text detected in snip");
    }
    app->toast_hover = false;
    toast_reset_timer(app, 5);
}

static void ui_show_toast(SnipApp *app) {
    if (!app->result_pb) { gtk_main_quit(); return; }
    int rw = gdk_pixbuf_get_width(app->result_pb);
    int rh = gdk_pixbuf_get_height(app->result_pb);

    app->toast_win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_widget_set_name(app->toast_win, "hs-toast");
    gtk_window_set_decorated(GTK_WINDOW(app->toast_win), FALSE);
    gtk_window_set_skip_taskbar_hint(GTK_WINDOW(app->toast_win), TRUE);
    gtk_window_set_skip_pager_hint(GTK_WINDOW(app->toast_win), TRUE);
    gtk_window_set_keep_above(GTK_WINDOW(app->toast_win), TRUE);
    gtk_window_stick(GTK_WINDOW(app->toast_win));
    gtk_window_set_type_hint(GTK_WINDOW(app->toast_win), GDK_WINDOW_TYPE_HINT_NOTIFICATION);
    gtk_window_set_accept_focus(GTK_WINDOW(app->toast_win), TRUE);
    gtk_widget_add_events(app->toast_win, GDK_ENTER_NOTIFY_MASK | GDK_LEAVE_NOTIFY_MASK);
    g_signal_connect(app->toast_win, "enter-notify-event", G_CALLBACK(on_toast_enter), app);
    g_signal_connect(app->toast_win, "leave-notify-event", G_CALLBACK(on_toast_leave), app);
    g_signal_connect(app->toast_win, "destroy",            G_CALLBACK(gtk_main_quit),  NULL);

    GtkWidget *vb = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
    gtk_container_set_border_width(GTK_CONTAINER(vb), 12);
    gtk_widget_set_size_request(vb, 344, -1);

    GtkWidget *top = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    GtkWidget *lt = gtk_label_new(app->is_saved ? "Snip saved & copied" : "Snip copied to clipboard");
    gtk_label_set_xalign(GTK_LABEL(lt), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(lt), "hs-t-title");

    char dim[32];
    snprintf(dim, sizeof(dim), "%d × %d", rw, rh);
    GtkWidget *lb = gtk_label_new(dim);
    gtk_style_context_add_class(gtk_widget_get_style_context(lb), "hs-t-badge");

    GtkWidget *bx = gtk_button_new_with_label("✕");
    gtk_widget_set_can_focus(bx, FALSE);
    gtk_style_context_add_class(gtk_widget_get_style_context(bx), "hs-t-x");
    g_signal_connect(bx, "clicked", G_CALLBACK(on_toast_close), app);

    gtk_box_pack_start(GTK_BOX(top), lt, TRUE,  TRUE,  0);
    gtk_box_pack_end(GTK_BOX(top),   bx, FALSE, FALSE, 0);
    gtk_box_pack_end(GTK_BOX(top),   lb, FALSE, FALSE, 2);

    double sc = dmin(312.0 / (double)rw, 146.0 / (double)rh);
    if (sc > 1.0) sc = 1.0;
    int tw = (int)(rw * sc), th = (int)(rh * sc);
    if (tw < 24) tw = 24; if (th < 24) th = 24;
    GdkPixbuf *thumb = gdk_pixbuf_scale_simple(app->result_pb, tw, th, GDK_INTERP_BILINEAR);
    GtkWidget *img = gtk_image_new_from_pixbuf(thumb);
    if (thumb) g_object_unref(thumb);

    GtkWidget *teb = gtk_event_box_new();
    gtk_widget_set_tooltip_text(teb, "Click to save & open in Hikmah Gallery");
    gtk_style_context_add_class(gtk_widget_get_style_context(teb), "hs-thumb-frame");
    gtk_container_add(GTK_CONTAINER(teb), img);
    g_signal_connect(teb, "button-press-event", G_CALLBACK(on_thumb_click), app);

    const char *sub_txt = app->is_saved
        ? "Auto-saved to ~/Pictures/Screenshots  •  Ctrl+V ready"
        : "Ctrl+V to paste anywhere  •  Click Save to store PNG";
    app->toast_lbl_sub = gtk_label_new(sub_txt);
    gtk_label_set_xalign(GTK_LABEL(app->toast_lbl_sub), 0.0f);
    gtk_label_set_ellipsize(GTK_LABEL(app->toast_lbl_sub), PANGO_ELLIPSIZE_MIDDLE);
    gtk_style_context_add_class(gtk_widget_get_style_context(app->toast_lbl_sub), "hs-t-sub");

    GtkWidget *acts = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
    app->toast_btn_save = gtk_button_new_with_label(app->is_saved ? "✓ Folder" : "Save");
    gtk_widget_set_can_focus(app->toast_btn_save, FALSE);
    gtk_style_context_add_class(gtk_widget_get_style_context(app->toast_btn_save), "hs-act-primary");
    g_signal_connect(app->toast_btn_save, "clicked", G_CALLBACK(on_toast_save), app);

    GtkWidget *b_sas = gtk_button_new_with_label("Save As");
    gtk_widget_set_can_focus(b_sas, FALSE);
    gtk_style_context_add_class(gtk_widget_get_style_context(b_sas), "hs-act-btn");
    g_signal_connect(b_sas, "clicked", G_CALLBACK(on_toast_save_as), app);

    GtkWidget *b_ed = gtk_button_new_with_label("Edit");
    gtk_widget_set_can_focus(b_ed, FALSE);
    gtk_widget_set_tooltip_text(b_ed, "Save & open in Hikmah Gallery Editor");
    gtk_style_context_add_class(gtk_widget_get_style_context(b_ed), "hs-act-btn");
    g_signal_connect(b_ed, "clicked", G_CALLBACK(on_toast_edit), app);

    app->toast_btn_ocr = gtk_button_new_with_label("OCR");
    gtk_widget_set_can_focus(app->toast_btn_ocr, FALSE);
    gtk_widget_set_tooltip_text(app->toast_btn_ocr, "Extract text from screenshot to clipboard");
    gtk_style_context_add_class(gtk_widget_get_style_context(app->toast_btn_ocr), "hs-act-btn");
    g_signal_connect(app->toast_btn_ocr, "clicked", G_CALLBACK(on_toast_ocr), app);

    gtk_box_pack_start(GTK_BOX(acts), app->toast_btn_save, TRUE,  TRUE,  0);
    gtk_box_pack_start(GTK_BOX(acts), b_sas,               FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(acts), b_ed,                FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(acts), app->toast_btn_ocr,  FALSE, FALSE, 0);

    app->toast_prog = gtk_progress_bar_new();
    gtk_progress_bar_set_fraction(GTK_PROGRESS_BAR(app->toast_prog), 1.0);
    gtk_style_context_add_class(gtk_widget_get_style_context(app->toast_prog), "hs-prog");

    gtk_box_pack_start(GTK_BOX(vb), top,                FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(vb), teb,                FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(vb), app->toast_lbl_sub, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(vb), acts,               FALSE, FALSE, 2);
    gtk_box_pack_start(GTK_BOX(vb), app->toast_prog,    FALSE, FALSE, 0);

    gtk_container_add(GTK_CONTAINER(app->toast_win), vb);
    gtk_widget_show_all(app->toast_win);

    int ww = 368, wh = 270;
    gtk_window_get_size(GTK_WINDOW(app->toast_win), &ww, &wh);
    int px = app->scr_w - ww - 18;
    int py = app->scr_h - wh - 66;
    if (px < 12) px = 12;
    if (py < 12) py = 12;
    gtk_window_move(GTK_WINDOW(app->toast_win), px, py);

    toast_reset_timer(app, 6);
    app->toast_tid = g_timeout_add(50, on_toast_tick, app);
}

/* ==================== MAIN ==================== */
int main(int argc, char **argv) {
    gtk_init(&argc, &argv);

    static SnipApp app;
    memset(&app, 0, sizeof(app));
    app.hover_win = -1;
    app.mode = SNIP_RECT;

    const char *hd = g_get_home_dir();
    snprintf(app.home_dir,  sizeof(app.home_dir),  "%s", (hd && hd[0]) ? hd : "/home/admin");
    snprintf(app.sys_conf,  sizeof(app.sys_conf),  "%s/.config/hikmah/taskbar.conf", app.home_dir);
    snprintf(app.snip_conf, sizeof(app.snip_conf), "%s/.config/hikmah/snip.conf",    app.home_dir);

    hs_load_config(&app);
    ui_apply_css(&app);

    bool instant_full = false;
    int init_delay = 0;
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--full") == 0)            instant_full = true;
        else if (strcmp(argv[i], "--window") == 0)     app.mode = SNIP_WIN;
        else if (strcmp(argv[i], "--free") == 0)       app.mode = SNIP_FREE;
        else if (strncmp(argv[i], "--delay=", 8) == 0) init_delay = atoi(argv[i] + 8);
    }

    GdkWindow *root = gdk_get_default_root_window();
    if (!root) return 1;
    app.scr_w = gdk_window_get_width(root);
    app.scr_h = gdk_window_get_height(root);

    if (init_delay > 0) {
        app.delay_sec = init_delay;
        start_delay_countdown(&app, init_delay);
    } else {
        app.screen_pb = hs_capture_root_screen(&app.scr_w, &app.scr_h);
        if (!app.screen_pb) return 1;
        if (instant_full) {
            finish_with_pixbuf(&app, gdk_pixbuf_copy(app.screen_pb));
        } else {
            hs_scan_x11_windows(&app);
            ui_show_overlay(&app);
        }
    }

    gtk_main();

    if (app.screen_pb) g_object_unref(app.screen_pb);
    if (app.result_pb) g_object_unref(app.result_pb);
    return 0;
}
HS_P2_EOF

# 2. Assemble clean hs_ui.c & remove temp .part files
cat "$SRC_SNIP/hs_ui.part1" "$SRC_SNIP/hs_ui.part2" > "$SRC_SNIP/hs_ui.c"
rm -f "$SRC_SNIP/hs_ui.part1" "$SRC_SNIP/hs_ui.part2"
echo "[OK] Assembled $SRC_SNIP/hs_ui.c ($(wc -l < "$SRC_SNIP/hs_ui.c") lines)"

# 3. Desktop Entry
mkdir -p "$OVERLAY_DIR/usr/share/applications" "$DEB_OUT_DIR" "$STORE_DIR/deb"
cat << 'DESK_EOF' > "$OVERLAY_DIR/usr/share/applications/hikmah-snip.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=Snipping Tool
GenericName=Screenshot Utility
Comment=Windows 10/11 style Instant Screen Capture, 2x Magnifier & OCR for Hikmah OS 2.0
Exec=/usr/bin/hikmah-snip
Icon=hikmah-snip
Terminal=false
Categories=Utility;Graphics;Photography;
Keywords=screenshot;snip;capture;screen;printscreen;ocr;
StartupNotify=false
DESK_EOF

sudo -v

# 4. Ensure xclip & compile hikmah-snip
echo "[1/5] Compiling hikmah-snip v${SNIP_VER}..."
if ! command -v xclip >/dev/null 2>&1; then
    sudo apt-get update -qq
    sudo apt-get install -y xclip
fi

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
    if ! pkg-config --exists gtk+-3.0 x11 2>/dev/null; then
        sudo apt-get update -qq
        sudo apt-get install -y build-essential pkg-config libgtk-3-dev libx11-dev
    fi
    make -C "$SRC_SNIP" clean >/dev/null && make -C "$SRC_SNIP"
    BIN_SRC="$SRC_SNIP/hikmah-snip"
fi

# 5. Build hikmah-snip_1.0.0_amd64.deb + .hik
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
Description: Snipping Tool (hikmah-snip v${SNIP_VER}) - Windows 10/11 style Screenshot Overlay, 2x Magnifier, Clipboard & OCR for Hikmah OS 2.0
CTRL_EOF
printf '#!/bin/sh\nset -e\nupdate-desktop-database /usr/share/applications 2>/dev/null || true\ngtk-update-icon-cache -f /usr/share/icons/hicolor 2>/dev/null || true\nexit 0\n' > "$ST_DEB/DEBIAN/postinst"
chmod 755 "$ST_DEB/DEBIAN/postinst"

rm -f "$DEB_OUT_DIR"/hikmah-snip_*.deb "$STORE_DIR/deb"/hikmah-snip_*.deb
SNIP_DEB="$DEB_OUT_DIR/hikmah-snip_${SNIP_VER}_amd64.deb"
sudo dpkg-deb --build --root-owner-group "$ST_DEB" "$SNIP_DEB" >/dev/null
sudo chown "$USER:$USER" "$SNIP_DEB"

# 6. Install on Host + OG rootfs (if present)
echo "[3/5] Installing hikmah-snip v${SNIP_VER} on Host..."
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

# 7. Register Global Hotkeys: PrintScreen, Super+Shift+S, Shift+PrintScreen
echo "[4/5] Registering PrintScreen & Super+Shift+S shortcuts..."
if command -v xfconf-query >/dev/null 2>&1; then
    bind_key() {
        local prop="$1" cmd="$2"
        xfconf-query -c xfce4-keyboard-shortcuts -p "$prop" -n -t string -s "$cmd" 2>/dev/null || \
        xfconf-query -c xfce4-keyboard-shortcuts -p "$prop" -s "$cmd" 2>/dev/null || true
    }
    bind_key "/commands/custom/Print"           "/usr/bin/hikmah-snip"
    bind_key "/commands/custom/<Super><Shift>s" "/usr/bin/hikmah-snip"
    bind_key "/commands/custom/<Super><Shift>S" "/usr/bin/hikmah-snip"
    bind_key "/commands/custom/<Shift>Print"    "/usr/bin/hikmah-snip --full"
    echo "  [OK] Bound: PrintScreen, Super+Shift+S, Shift+PrintScreen (--full)"
fi

# 8. Store Publish & GitHub Sync
echo "[5/5] Syncing hikmahstore & hikmah-v2 to GitHub..."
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
            "libgtk-3-0, libx11-6, xclip" "Windows 10/11 style Screen Capture, 2x Magnifier, Clipboard & OCR for Hikmah OS 2.0" "$ST_HIK" --no-push >/dev/null
    fi
fi

for REPO in "$STORE_DIR" "$V2_DIR"; do
    if [ -d "$REPO/.git" ]; then
        cd "$REPO"
        git add -A
        git diff --cached --quiet || git commit -m "Hikmah Snip v${SNIP_VER} (Windows 10/11 Snipping Overlay, 2x Magnifier, Freeform/Window/Full, Delay, Preview Toast, OCR & Shortcuts)"
        git pull --rebase origin main || true
        git push -u origin main
        echo "  [OK] $(basename "$REPO") -> $(git log -1 --oneline)"
    fi
done

echo "=================================================================="
echo "  HIKMAH SNIP v${SNIP_VER} LIVE & PUSHED TO GITHUB!"
echo "  Test karo: PrintScreen  |  Super+Shift+S  |  Shift+Print (Full)  |  snip"
echo "=================================================================="
