#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
ROOTFS_DIR="$V2_DIR/rootfs"
SRC_DIR="$V2_DIR/src/markaz"
BANNER_SRC="$V2_DIR/overlay/etc/hikmah/markaz-banner.sh"
DEB_OUT_DIR="$V2_DIR/out/debs"
SCRIPTS_DIR="$V2_DIR/scripts"
STORE_DIR="$HOME/hikmahstore"
VER="2.0.1"

WORK="/tmp/markaz-v201-$$"
ST_DEB="$WORK/deb"
ST_HIK="$WORK/hik"
cleanup() {
    set +e
    for mp in "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"; do
        mountpoint -q "$mp" 2>/dev/null && sudo umount -lf "$mp" 2>/dev/null || true
    done
    sudo rm -rf "$ROOTFS_DIR/tmp/mkz-build" "$ROOTFS_DIR/tmp/mkz-deb" "$WORK" 2>/dev/null || rm -rf "$WORK" 2>/dev/null || true
}
trap cleanup EXIT

[ -f "$SRC_DIR/markaz.c" ] || { echo "[ERROR] $SRC_DIR/markaz.c nahi mila!"; exit 1; }

# 1. Patch markaz.c -> Unified Hikmah OS Context Menu
python3 - "$SRC_DIR/markaz.c" << 'PY_MKZ_MENU'
import re, sys

p = sys.argv[1]
c = open(p).read()
c = re.sub(r'"2\.0\.0"', '"2.0.1"', c)

old_menu_block = """static void add_menu_entry(GtkWidget *menu, const char *label, GCallback cb, gpointer data) {
    GtkWidget *mi = gtk_menu_item_new_with_label(label);
    g_signal_connect(mi, "activate", cb, data);
    gtk_menu_shell_append(GTK_MENU_SHELL(menu), mi);
}

static gboolean on_button_press(GtkWidget *widget, GdkEventButton *ev, gpointer user_data) {
    (void)widget;
    MarkazApp *app = (MarkazApp *)user_data;
    if (ev->button == 3) {
        GtkWidget *menu = gtk_menu_new();
        add_menu_entry(menu, "Copy            Ctrl+Shift+C", G_CALLBACK(ctx_copy), app);
        add_menu_entry(menu, "Paste           Ctrl+Shift+V", G_CALLBACK(ctx_paste), app);
        add_menu_entry(menu, "Select All", G_CALLBACK(ctx_select_all), app);
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), gtk_separator_menu_item_new());
        add_menu_entry(menu, "New Tab         Ctrl+Shift+T", G_CALLBACK(ctx_new_tab), app);
        add_menu_entry(menu, "Close Tab       Ctrl+Shift+W", G_CALLBACK(ctx_close_tab), app);
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), gtk_separator_menu_item_new());
        add_menu_entry(menu, "Zoom In         Ctrl++", G_CALLBACK(ctx_zoom_in), app);
        add_menu_entry(menu, "Zoom Out        Ctrl+-", G_CALLBACK(ctx_zoom_out), app);
        add_menu_entry(menu, "Reset Zoom      Ctrl+0", G_CALLBACK(ctx_zoom_reset), app);
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), gtk_separator_menu_item_new());
        add_menu_entry(menu, "Clear Screen", G_CALLBACK(ctx_clear), app);
        gtk_widget_show_all(menu);
        gtk_menu_popup_at_pointer(GTK_MENU(menu), (const GdkEvent *)ev);
        return TRUE;
    }
    return FALSE;
}"""

new_menu_block = """static GtkCssProvider *g_mkz_menu_css = NULL;

static void markaz_sync_menu_theme(void) {
    gboolean dk = TRUE;
    char accent[16] = "#0078d7";
    const char *hd = g_get_home_dir();
    if (hd && hd[0]) {
        char cfg[512];
        snprintf(cfg, sizeof(cfg), "%s/.config/hikmah/taskbar.conf", hd);
        FILE *f = fopen(cfg, "r");
        if (f) {
            char ln[256];
            while (fgets(ln, sizeof(ln), f)) {
                ln[strcspn(ln, "\\r\\n")] = '\\0';
                if (strncmp(ln, "THEME=", 6) == 0) {
                    dk = (strcmp(ln + 6, "light") != 0 && strcmp(ln + 6, "Light") != 0 && strcmp(ln + 6, "LIGHT") != 0);
                } else if (strncmp(ln, "ACCENT_COLOR=", 13) == 0 && ln[13] == '#' && strlen(ln + 13) >= 4) {
                    snprintf(accent, sizeof(accent), "%.15s", ln + 13);
                }
            }
            fclose(f);
        }
    }

    const char *bg   = dk ? "#23262f" : "#ffffff";
    const char *fg   = dk ? "#f3f4f6" : "#15171c";
    const char *sub  = dk ? "#989eab" : "#626875";
    const char *bdr  = dk ? "#2e3340" : "#d6dbe5";

    gchar *css = g_strdup_printf(
        "menu.mkz-ctx-menu { background-color: %s; color: %s; border: 1px solid %s; border-radius: 8px; padding: 6px 0; min-width: 224px; }\\n"
        "menu.mkz-ctx-menu > menuitem { padding: 7px 14px; color: %s; font-size: 12.5px; }\\n"
        "menu.mkz-ctx-menu > menuitem:hover { background-color: %s; color: #ffffff; }\\n"
        "menu.mkz-ctx-menu > menuitem label.mkz-accel { color: %s; font-size: 11.5px; }\\n"
        "menu.mkz-ctx-menu > menuitem:hover label.mkz-accel { color: rgba(255,255,255,0.88); }\\n"
        "menu.mkz-ctx-menu > separator { background-color: %s; min-height: 1px; margin: 4px 10px; }\\n",
        bg, fg, bdr, fg, accent, sub, bdr
    );

    if (!g_mkz_menu_css) {
        g_mkz_menu_css = gtk_css_provider_new();
        GdkScreen *scr = gdk_screen_get_default();
        if (scr) {
            gtk_style_context_add_provider_for_screen(
                scr, GTK_STYLE_PROVIDER(g_mkz_menu_css), GTK_STYLE_PROVIDER_PRIORITY_USER + 15
            );
        }
    }
    gtk_css_provider_load_from_data(g_mkz_menu_css, css, -1, NULL);
    g_free(css);
}

static void add_menu_entry(GtkWidget *menu, const char *label, const char *accel, GCallback cb, gpointer data) {
    GtkWidget *mi = gtk_menu_item_new();
    GtkWidget *hb = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 24);
    GtkWidget *l_txt = gtk_label_new(label);
    gtk_label_set_xalign(GTK_LABEL(l_txt), 0.0f);
    gtk_box_pack_start(GTK_BOX(hb), l_txt, TRUE, TRUE, 0);
    if (accel && accel[0]) {
        GtkWidget *l_acc = gtk_label_new(accel);
        gtk_label_set_xalign(GTK_LABEL(l_acc), 1.0f);
        gtk_style_context_add_class(gtk_widget_get_style_context(l_acc), "mkz-accel");
        gtk_box_pack_end(GTK_BOX(hb), l_acc, FALSE, FALSE, 0);
    }
    gtk_container_add(GTK_CONTAINER(mi), hb);
    g_signal_connect(mi, "activate", cb, data);
    gtk_menu_shell_append(GTK_MENU_SHELL(menu), mi);
}

static gboolean on_button_press(GtkWidget *widget, GdkEventButton *ev, gpointer user_data) {
    (void)widget;
    MarkazApp *app = (MarkazApp *)user_data;
    if (ev->button == 3 && ev->type == GDK_BUTTON_PRESS) {
        markaz_sync_menu_theme();
        GtkWidget *menu = gtk_menu_new();
        gtk_menu_set_reserve_toggle_size(GTK_MENU(menu), FALSE);
        gtk_style_context_add_class(gtk_widget_get_style_context(menu), "mkz-ctx-menu");

        add_menu_entry(menu, "Copy",         "Ctrl+Shift+C", G_CALLBACK(ctx_copy), app);
        add_menu_entry(menu, "Paste",        "Ctrl+Shift+V", G_CALLBACK(ctx_paste), app);
        add_menu_entry(menu, "Select All",   NULL,           G_CALLBACK(ctx_select_all), app);
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), gtk_separator_menu_item_new());
        add_menu_entry(menu, "New Tab",      "Ctrl+Shift+T", G_CALLBACK(ctx_new_tab), app);
        add_menu_entry(menu, "Close Tab",    "Ctrl+Shift+W", G_CALLBACK(ctx_close_tab), app);
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), gtk_separator_menu_item_new());
        add_menu_entry(menu, "Zoom In",      "Ctrl++",       G_CALLBACK(ctx_zoom_in), app);
        add_menu_entry(menu, "Zoom Out",     "Ctrl+-",       G_CALLBACK(ctx_zoom_out), app);
        add_menu_entry(menu, "Reset Zoom",   "Ctrl+0",       G_CALLBACK(ctx_zoom_reset), app);
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), gtk_separator_menu_item_new());
        add_menu_entry(menu, "Clear Screen", NULL,           G_CALLBACK(ctx_clear), app);

        gtk_widget_show_all(menu);
        gtk_menu_popup_at_pointer(GTK_MENU(menu), (const GdkEvent *)ev);
        return TRUE;
    }
    return FALSE;
}"""

if "markaz_sync_menu_theme(" in c:
    print("[INFO] Unified Hikmah context menu already patched in markaz.c")
else:
    assert old_menu_block in c, "Exact add_menu_entry/on_button_press block not found in markaz.c!"
    c = c.replace(old_menu_block, new_menu_block, 1)
    open(p, "w").write(c)
    print("[OK] Patched markaz.c -> v2.0.1 (Unified Hikmah OS Context Menu)")
PY_MKZ_MENU

# 2. Compile Markaz v2.0.1
sudo -v
mkdir -p "$DEB_OUT_DIR" "$STORE_DIR/deb" "$ST_DEB/DEBIAN" "$ST_DEB/usr/bin" "$ST_DEB/usr/share/applications" "$ST_DEB/usr/share/icons/hicolor/scalable/apps"

echo "[1/4] Compiling Markaz Terminal v${VER}..."
BIN_SRC=""
if [ -x "$ROOTFS_DIR/usr/bin/gcc" ] && sudo chroot "$ROOTFS_DIR" pkg-config --exists gtk+-3.0 vte-2.91 2>/dev/null; then
    sudo mount --bind /dev "$ROOTFS_DIR/dev"
    sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
    sudo mount --bind /proc "$ROOTFS_DIR/proc"
    sudo mount --bind /sys "$ROOTFS_DIR/sys"
    sudo rm -rf "$ROOTFS_DIR/tmp/mkz-build" && sudo mkdir -p "$ROOTFS_DIR/tmp/mkz-build"
    sudo cp -f "$SRC_DIR"/* "$ROOTFS_DIR/tmp/mkz-build/"
    sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CH_MKZ'
cd /tmp/mkz-build
make clean >/dev/null && make
install -m 755 markaz /usr/bin/markaz
CH_MKZ
    sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"
    BIN_SRC="$ROOTFS_DIR/usr/bin/markaz"
    cp -f "$BIN_SRC" "$SRC_DIR/markaz"
else
    if ! pkg-config --exists gtk+-3.0 vte-2.91 2>/dev/null; then
        sudo apt-get update -qq
        sudo apt-get install -y build-essential pkg-config libgtk-3-dev libvte-2.91-dev
    fi
    make -C "$SRC_DIR" clean >/dev/null && make -C "$SRC_DIR"
    BIN_SRC="$SRC_DIR/markaz"
fi

# 3. Package .deb + .hik & Install
echo "[2/4] Building markaz_${VER}_amd64.deb..."
sudo cp -f "$BIN_SRC" "$ST_DEB/usr/bin/markaz"
sudo chmod 755 "$ST_DEB/usr/bin/markaz"

if [ -f "$BANNER_SRC" ]; then
    mkdir -p "$ST_DEB/etc/hikmah"
    cp -f "$BANNER_SRC" "$ST_DEB/etc/hikmah/markaz-banner.sh"
    chmod 755 "$ST_DEB/etc/hikmah/markaz-banner.sh"
fi

if [ -f "$V2_DIR/overlay/usr/share/applications/markaz.desktop" ]; then
    cp -f "$V2_DIR/overlay/usr/share/applications/markaz.desktop" "$ST_DEB/usr/share/applications/markaz.desktop"
elif [ -f "/usr/share/applications/markaz.desktop" ]; then
    cp -f "/usr/share/applications/markaz.desktop" "$ST_DEB/usr/share/applications/markaz.desktop"
else
    cat << 'DESK_EOF' > "$ST_DEB/usr/share/applications/markaz.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=Markaz Terminal
GenericName=Terminal Emulator
Comment=Hikmah OS 2.0 Native Terminal
Exec=/usr/bin/markaz
Icon=utilities-terminal
Terminal=false
Categories=System;TerminalEmulator;Utility;
StartupNotify=true
DESK_EOF
fi
chmod 644 "$ST_DEB/usr/share/applications/markaz.desktop"

for ic in "$SRC_DIR/markaz.svg" "$V2_DIR/overlay/usr/share/icons/hicolor/scalable/apps/markaz.svg" "/usr/share/icons/hicolor/scalable/apps/markaz.svg"; do
    if [ -f "$ic" ]; then
        cp -f "$ic" "$ST_DEB/usr/share/icons/hicolor/scalable/apps/markaz.svg"
        chmod 644 "$ST_DEB/usr/share/icons/hicolor/scalable/apps/markaz.svg"
        break
    fi
done

KB=$(du -sk --exclude=DEBIAN "$ST_DEB" | awk '{print $1}')
cat << CTRL_EOF > "$ST_DEB/DEBIAN/control"
Package: markaz
Version: ${VER}
Section: utils
Priority: optional
Architecture: amd64
Installed-Size: ${KB}
Maintainer: Cobra Golem Tech <linux@cobragolem.in>
Depends: libgtk-3-0t64 | libgtk-3-0, libvte-2.91-0t64 | libvte-2.91-0
Description: Markaz Terminal (v${VER}) - Custom Native Terminal with Unified Hikmah OS Context Menu
CTRL_EOF

printf '#!/bin/sh\nset -e\nupdate-desktop-database /usr/share/applications 2>/dev/null || true\ngtk-update-icon-cache -f /usr/share/icons/hicolor 2>/dev/null || true\nexit 0\n' > "$ST_DEB/DEBIAN/postinst"
chmod 755 "$ST_DEB/DEBIAN/postinst"

rm -f "$DEB_OUT_DIR"/markaz_*.deb "$STORE_DIR/deb"/markaz_*.deb
OUT_DEB="$DEB_OUT_DIR/markaz_${VER}_amd64.deb"
sudo dpkg-deb --build --root-owner-group "$ST_DEB" "$OUT_DEB" >/dev/null
sudo chown "$USER:$USER" "$OUT_DEB"
cp -f "$OUT_DEB" "$STORE_DIR/deb/"

echo "[3/4] Installing Markaz v${VER} on Host (and OG rootfs if present)..."
sudo apt-get install -y --reinstall "$OUT_DEB"

if [ -d "$ROOTFS_DIR/usr" ] && [ -x "$ROOTFS_DIR/usr/bin/dpkg" ]; then
    sudo mount --bind /dev "$ROOTFS_DIR/dev"
    sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
    sudo mount --bind /proc "$ROOTFS_DIR/proc"
    sudo mount --bind /sys "$ROOTFS_DIR/sys"
    sudo rm -rf "$ROOTFS_DIR/tmp/mkz-deb" && sudo mkdir -p "$ROOTFS_DIR/tmp/mkz-deb"
    sudo cp -f "$OUT_DEB" "$ROOTFS_DIR/tmp/mkz-deb/"
    sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CH_I'
dpkg -i --force-overwrite /tmp/mkz-deb/*.deb 2>/dev/null || true
update-desktop-database /usr/share/applications /usr/local/share/applications 2>/dev/null || true
CH_I
    sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"
fi

echo "[4/4] Syncing hikmahstore & hikmah-v2 to GitHub..."
if [ -d "$STORE_DIR" ]; then
    mkdir -p "$STORE_DIR/apps/markaz/src"
    cp -f "$SRC_DIR/markaz.c" "$STORE_DIR/apps/markaz/src/markaz.c"
    if [ -x "$SCRIPTS_DIR/store-publish.sh" ]; then
        mkdir -p "$ST_HIK"
        cp -a "$ST_DEB"/. "$ST_HIK"/
        rm -rf "$ST_HIK/DEBIAN"
        bash "$SCRIPTS_DIR/store-publish.sh" "markaz" "Markaz Terminal" "${VER}" "System" \
            "libgtk-3-0, libvte-2.91-0" "Custom Native Terminal with Unified Hikmah OS Context Menu" "$ST_HIK" --no-push >/dev/null
    fi
fi

for REPO in "$STORE_DIR" "$V2_DIR"; do
    if [ -d "$REPO/.git" ]; then
        cd "$REPO"
        git add -A
        git diff --cached --quiet || git commit -m "Markaz Terminal v${VER} (Unified Hikmah OS Context Menu: No Left Gutter, Flush-Right Shortcuts & Live Theme/Accent Sync)"
        git pull --rebase origin main || true
        git push -u origin main
        echo "  [OK] $(basename "$REPO") -> $(git log -1 --oneline)"
    fi
done

echo "=================================================================="
echo "  MARKAZ TERMINAL v${VER} READY & PUSHED!"
echo "  Naya Markaz window khol kar right-click menu check karo: markaz &"
echo "=================================================================="
