#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
STORE_DIR="$HOME/hikmahstore"
SRC_STORE="$V2_DIR/src/hikmah-store"
SRC_CAM="$V2_DIR/src/hikmah-camera"
OVERLAY_DIR="$V2_DIR/overlay"

mkdir -p "$SRC_STORE" "$V2_DIR/out/debs" "$STORE_DIR/deb"

# 1. Build & Push Missing deb/hikmah-camera_1.0.1_amd64.deb
echo "=== [1/3] Checking & Syncing hikmah-camera_1.0.1_amd64.deb ==="
CAM_DEB="$STORE_DIR/deb/hikmah-camera_1.0.1_amd64.deb"
if [ ! -f "$CAM_DEB" ]; then
    CAM_SRC=""
    [ -f "$SRC_CAM/hc_v4l2.c" ] && CAM_SRC="$SRC_CAM"
    [ -z "$CAM_SRC" ] && [ -f "$STORE_DIR/apps/hikmah-camera/src/hc_v4l2.c" ] && CAM_SRC="$STORE_DIR/apps/hikmah-camera/src"

    if [ -n "$CAM_SRC" ]; then
        echo "  [INFO] Building hikmah-camera_1.0.1_amd64.deb from $CAM_SRC..."
        WORK_CAM="/tmp/hcam-deb-sync-$$"
        rm -rf "$WORK_CAM" && mkdir -p "$WORK_CAM/build" "$WORK_CAM/deb/DEBIAN" \
            "$WORK_CAM/deb/usr/bin" "$WORK_CAM/deb/usr/share/applications" \
            "$WORK_CAM/deb/usr/share/icons/hicolor/scalable/apps"
        cp -f "$CAM_SRC"/* "$WORK_CAM/build/"
        make -C "$WORK_CAM/build" clean >/dev/null 2>&1 || true
        make -C "$WORK_CAM/build"
        cp -f "$WORK_CAM/build/hikmah-camera" "$WORK_CAM/deb/usr/bin/hikmah-camera"
        chmod 755 "$WORK_CAM/deb/usr/bin/hikmah-camera"
        [ -f "$CAM_SRC/hikmah-camera.svg" ] && cp -f "$CAM_SRC/hikmah-camera.svg" "$WORK_CAM/deb/usr/share/icons/hicolor/scalable/apps/hikmah-camera.svg"
        cat << 'CD_EOF' > "$WORK_CAM/deb/usr/share/applications/hikmah-camera.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=Camera
GenericName=Webcam Photo & Video Capture
Comment=Simple Photo & Video Camera with 9-Box Rule of Thirds Grid for Hikmah OS 2.0
Exec=/usr/bin/hikmah-camera
Icon=hikmah-camera
Terminal=false
Categories=AudioVideo;Video;Photography;Utility;
Keywords=camera;webcam;photo;video;selfie;record;
StartupNotify=true
CD_EOF
        chmod 644 "$WORK_CAM/deb/usr/share/applications/hikmah-camera.desktop"
        KB=$(du -sk --exclude=DEBIAN "$WORK_CAM/deb" | awk '{print $1}')
        cat << CTRL_EOF > "$WORK_CAM/deb/DEBIAN/control"
Package: hikmah-camera
Version: 1.0.1
Section: video
Priority: optional
Architecture: amd64
Installed-Size: ${KB}
Maintainer: Cobra Golem Tech <linux@cobragolem.in>
Depends: libgtk-3-0t64 | libgtk-3-0
Recommends: ffmpeg, hikmah-gallery
Description: Hikmah Camera (v1.0.1) - Lightweight V4L2 Photo & Video App with 9-Box Grid & 20FPS Recorder
CTRL_EOF
        printf '#!/bin/sh\nset -e\nupdate-desktop-database /usr/share/applications 2>/dev/null || true\ngtk-update-icon-cache -f /usr/share/icons/hicolor 2>/dev/null || true\nexit 0\n' > "$WORK_CAM/deb/DEBIAN/postinst"
        chmod 755 "$WORK_CAM/deb/DEBIAN/postinst"
        sudo dpkg-deb --build --root-owner-group "$WORK_CAM/deb" "$CAM_DEB" >/dev/null
        sudo chown "$USER:$USER" "$CAM_DEB"
        cp -f "$CAM_DEB" "$V2_DIR/out/debs/"
        rm -rf "$WORK_CAM"

        cd "$STORE_DIR"
        git add deb/hikmah-camera_1.0.1_amd64.deb
        git diff --cached --quiet || git commit -m "Add missing deb/hikmah-camera_1.0.1_amd64.deb"
        git push origin main
        echo "  [OK] deb/hikmah-camera_1.0.1_amd64.deb built & pushed to GitHub!"
    else
        echo "  [WARN] hikmah-camera source not found locally."
    fi
else
    echo "  [OK] deb/hikmah-camera_1.0.1_amd64.deb already exists."
fi

# 2. Hikmah Store v1.0.0 — Part 1/2 (Makefile + SVG + Header + Cairo Vector Icons)
echo "=== [2/3] Creating Hikmah Store v1.0.0 Part 1/2 (Core Scaffolding & Vector Icons) ==="

cat << 'MK_EOF' > "$SRC_STORE/Makefile"
CC      := gcc
CFLAGS  := -O2 -Wall -Wextra -Wno-deprecated-declarations $(shell pkg-config --cflags gtk+-3.0)
LDFLAGS := $(shell pkg-config --libs gtk+-3.0) -lm -lpthread
SRCS    := hs_icons.c hs_backend.c hs_store_ui.c

all: hikmah-store

hikmah-store: $(SRCS) hikmah-store.h
	$(CC) $(CFLAGS) $(SRCS) -o hikmah-store $(LDFLAGS)
	strip --strip-unneeded hikmah-store 2>/dev/null || true

clean:
	rm -f hikmah-store
MK_EOF

cat << 'SVG_EOF' > "$SRC_STORE/hikmah-store.svg"
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128">
  <defs>
    <linearGradient id="sbg" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#141e33"/>
      <stop offset="100%" stop-color="#0a0f1c"/>
    </linearGradient>
    <linearGradient id="sbag" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#38bdf8"/>
      <stop offset="55%" stop-color="#3b82f6"/>
      <stop offset="100%" stop-color="#6366f1"/>
    </linearGradient>
  </defs>
  <rect x="6" y="6" width="116" height="116" rx="26" fill="url(#sbg)" stroke="#263859" stroke-width="3"/>
  <path d="M46 44 V36 A18 18 0 0 1 82 36 V44" fill="none" stroke="#93c5fd" stroke-width="6.5" stroke-linecap="round"/>
  <rect x="24" y="42" width="80" height="64" rx="14" fill="url(#sbag)"/>
  <rect x="34" y="54" width="60" height="42" rx="8" fill="rgba(10,15,28,0.28)"/>
  <path d="M51 66 H61 V76 H51 Z M67 66 H77 V76 H67 Z M51 80 H61 V90 H51 Z M67 80 H77 V90 H67 Z" fill="#f8fafc" rx="2"/>
</svg>
SVG_EOF

cat << 'H_EOF' > "$SRC_STORE/hikmah-store.h"
#ifndef HIKMAH_STORE_H
#define HIKMAH_STORE_H

#define _GNU_SOURCE
#include <ctype.h>
#include <errno.h>
#include <gdk/gdkkeysyms.h>
#include <gtk/gtk.h>
#include <math.h>
#include <pthread.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#define HSTORE_VER            "1.0.0"
#define HSTORE_DEFAULT_ACCENT "#0078d7"
#define HSTORE_REPO_RAW       "https://raw.githubusercontent.com/cobragolem-tech/hikmahstore/main"
#define HSTORE_MAX_APPS       128
#define HSTORE_MAX_PROT       64

typedef enum {
    ST_IC_STORE    = 0,
    ST_IC_ALL      = 1,
    ST_IC_SYSTEM   = 2,
    ST_IC_UTILS    = 3,
    ST_IC_MEDIA    = 4,
    ST_IC_INSTALLED= 5,
    ST_IC_UPDATES  = 6,
    ST_IC_REFRESH  = 7,
    ST_IC_SHIELD   = 8,
    ST_IC_DOWNLOAD = 9,
    ST_IC_TRASH    = 10,
    ST_IC_CHECK    = 11
} StoreIconKind;

typedef struct {
    char id[64];
    char name[96];
    char version[32];
    char category[48];
    char desc[320];
    char hik_file[192];
    char deb_file[192];
    char size_str[32];
    char deps[256];

    bool installed;
    bool update_avail;
    bool is_protected;
    char installed_ver[32];
} StoreAppEntry;

typedef struct {
    GtkWidget *win;
    GtkWidget *sidebar_btns[6];
    GtkWidget *search_entry;
    GtkWidget *btn_refresh;
    GtkWidget *btn_update_all;
    GtkWidget *lbl_header_title;
    GtkWidget *lbl_header_sub;
    GtkWidget *apps_flow;
    GtkWidget *status_bar;
    GtkWidget *lbl_status;
    GtkWidget *prog_bar;
    GtkCssProvider *css_prov;

    char home_dir[512];
    char sys_conf[640];
    char cache_dir[640];
    char local_store[640];
    bool sys_dark;
    char accent_hex[16];
    double acc_r, acc_g, acc_b;
    bool accent_is_light;

    char prot_pkgs[HSTORE_MAX_PROT][64];
    int prot_cnt;

    StoreAppEntry apps[HSTORE_MAX_APPS];
    int app_cnt;
    int active_cat;
    bool busy;
    char busy_pkg[64];
    char last_msg[256];
} StoreApp;

GtkWidget *hstore_make_icon(StoreIconKind kind, int px);
GtkWidget *hstore_make_icon_btn(StoreIconKind kind, const char *text, int px);
GtkWidget *hstore_make_app_badge_icon(const char *pkg_id, const char *category);

void hstore_load_theme(StoreApp *app);
void hstore_load_protected_list(StoreApp *app);
bool hstore_is_protected(const StoreApp *app, const char *pkg_id);
int  hstore_ver_cmp(const char *v1, const char *v2);
void hstore_refresh_installed_state(StoreApp *app);
bool hstore_fetch_catalog(StoreApp *app, char *err_buf, size_t err_n);
bool hstore_install_or_update(StoreApp *app, const StoreAppEntry *e, char *err_buf, size_t err_n);
bool hstore_remove_pkg(StoreApp *app, const StoreAppEntry *e, char *err_buf, size_t err_n);

#endif
H_EOF

cat << 'IC_EOF' > "$SRC_STORE/hs_icons.c"
#include "hikmah-store.h"

static void rrect(cairo_t *cr, double x, double y, double w, double h, double r) {
    cairo_new_sub_path(cr);
    cairo_arc(cr, x + w - r, y + r,     r, -M_PI * 0.5, 0.0);
    cairo_arc(cr, x + w - r, y + h - r, r,  0.0,        M_PI * 0.5);
    cairo_arc(cr, x + r,     y + h - r, r,  M_PI * 0.5, M_PI);
    cairo_arc(cr, x + r,     y + r,     r,  M_PI,       M_PI * 1.5);
    cairo_close_path(cr);
}

static gboolean on_st_icon_draw(GtkWidget *w, cairo_t *cr, gpointer data) {
    (void)data;
    StoreIconKind k = (StoreIconKind)GPOINTER_TO_INT(g_object_get_data(G_OBJECT(w), "st-ic"));
    GtkStyleContext *sc = gtk_widget_get_style_context(w);
    GdkRGBA fg;
    gtk_style_context_get_color(sc, gtk_style_context_get_state(sc), &fg);
    cairo_set_source_rgba(cr, fg.red, fg.green, fg.blue, fg.alpha);
    cairo_set_line_cap(cr, CAIRO_LINE_CAP_ROUND);
    cairo_set_line_join(cr, CAIRO_LINE_JOIN_ROUND);

    int aw = gtk_widget_get_allocated_width(w);
    int ah = gtk_widget_get_allocated_height(w);
    double s = fmin(aw, ah) / 16.0;
    cairo_translate(cr, (aw - 16.0 * s) * 0.5, (ah - 16.0 * s) * 0.5);
    cairo_scale(cr, s, s);
    cairo_set_line_width(cr, 1.5);

    switch (k) {
        case ST_IC_STORE:
            rrect(cr, 2.5, 5.2, 11.0, 8.8, 2.0); cairo_stroke(cr);
            cairo_arc(cr, 8.0, 5.2, 2.8, M_PI, 2.0 * M_PI); cairo_stroke(cr);
            break;
        case ST_IC_ALL:
            rrect(cr, 2.2, 2.2, 4.8, 4.8, 1.1); rrect(cr, 9.0, 2.2, 4.8, 4.8, 1.1);
            rrect(cr, 2.2, 9.0, 4.8, 4.8, 1.1); rrect(cr, 9.0, 9.0, 4.8, 4.8, 1.1);
            cairo_stroke(cr);
            break;
        case ST_IC_SYSTEM:
            cairo_arc(cr, 8.0, 8.0, 2.6, 0, 2.0 * M_PI); cairo_stroke(cr);
            cairo_arc(cr, 8.0, 8.0, 5.6, 0, 2.0 * M_PI); cairo_stroke(cr);
            break;
        case ST_IC_UTILS:
            cairo_move_to(cr, 3.2, 12.8); cairo_line_to(cr, 11.8, 4.2);
            cairo_move_to(cr, 9.2, 2.6);  cairo_line_to(cr, 13.4, 6.8);
            cairo_stroke(cr);
            break;
        case ST_IC_MEDIA:
            rrect(cr, 2.2, 3.0, 11.6, 10.0, 2.0); cairo_stroke(cr);
            cairo_move_to(cr, 6.5, 5.8); cairo_line_to(cr, 11.0, 8.0); cairo_line_to(cr, 6.5, 10.2);
            cairo_close_path(cr); cairo_fill(cr);
            break;
        case ST_IC_INSTALLED:
        case ST_IC_CHECK:
            cairo_move_to(cr, 3.0, 8.4); cairo_line_to(cr, 6.5, 11.8); cairo_line_to(cr, 13.2, 4.4);
            cairo_stroke(cr);
            break;
        case ST_IC_UPDATES:
        case ST_IC_DOWNLOAD:
            cairo_move_to(cr, 8.0, 2.5); cairo_line_to(cr, 8.0, 10.8);
            cairo_move_to(cr, 4.8, 7.6); cairo_line_to(cr, 8.0, 11.0); cairo_line_to(cr, 11.2, 7.6);
            cairo_move_to(cr, 3.0, 13.5); cairo_line_to(cr, 13.0, 13.5);
            cairo_stroke(cr);
            break;
        case ST_IC_REFRESH:
            cairo_arc(cr, 8.0, 8.0, 5.2, 0.25 * M_PI, 1.80 * M_PI); cairo_stroke(cr);
            cairo_move_to(cr, 11.2, 2.4); cairo_line_to(cr, 13.2, 5.2); cairo_line_to(cr, 9.8, 5.6);
            cairo_stroke(cr);
            break;
        case ST_IC_SHIELD:
            cairo_move_to(cr, 8.0, 1.8); cairo_line_to(cr, 13.2, 4.0);
            cairo_line_to(cr, 12.6, 9.6); cairo_line_to(cr, 8.0, 14.0);
            cairo_line_to(cr, 3.4, 9.6); cairo_line_to(cr, 2.8, 4.0);
            cairo_close_path(cr); cairo_stroke(cr);
            break;
        case ST_IC_TRASH:
            cairo_move_to(cr, 2.5, 4.2); cairo_line_to(cr, 13.5, 4.2);
            cairo_move_to(cr, 6.0, 2.2); cairo_line_to(cr, 10.0, 2.2);
            cairo_move_to(cr, 4.0, 4.2); cairo_line_to(cr, 4.8, 13.5);
            cairo_line_to(cr, 11.2, 13.5); cairo_line_to(cr, 12.0, 4.2);
            cairo_stroke(cr);
            break;
    }
    return FALSE;
}

GtkWidget *hstore_make_icon(StoreIconKind kind, int px) {
    GtkWidget *da = gtk_drawing_area_new();
    gtk_widget_set_size_request(da, px, px);
    gtk_widget_set_valign(da, GTK_ALIGN_CENTER);
    g_object_set_data(G_OBJECT(da), "st-ic", GINT_TO_POINTER(kind));
    g_signal_connect(da, "draw", G_CALLBACK(on_st_icon_draw), NULL);
    return da;
}

GtkWidget *hstore_make_icon_btn(StoreIconKind kind, const char *text, int px) {
    GtkWidget *btn = gtk_button_new();
    gtk_widget_set_can_focus(btn, FALSE);
    GtkWidget *hb = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, text ? 7 : 0);
    gtk_widget_set_halign(hb, text ? GTK_ALIGN_START : GTK_ALIGN_CENTER);
    gtk_box_pack_start(GTK_BOX(hb), hstore_make_icon(kind, px), FALSE, FALSE, 0);
    if (text) {
        GtkWidget *lb = gtk_label_new(text);
        gtk_box_pack_start(GTK_BOX(hb), lb, FALSE, FALSE, 0);
    }
    gtk_container_add(GTK_CONTAINER(btn), hb);
    return btn;
}

GtkWidget *hstore_make_app_badge_icon(const char *pkg_id, const char *category) {
    GtkIconTheme *th = gtk_icon_theme_get_default();
    if (th && pkg_id && pkg_id[0]) {
        if (gtk_icon_theme_has_icon(th, pkg_id)) {
            GdkPixbuf *pb = gtk_icon_theme_load_icon(th, pkg_id, 42, GTK_ICON_LOOKUP_FORCE_SIZE, NULL);
            if (pb) {
                GtkWidget *img = gtk_image_new_from_pixbuf(pb);
                g_object_unref(pb);
                return img;
            }
        }
    }
    StoreIconKind k = ST_IC_UTILS;
    if (category && strcasestr(category, "system")) k = ST_IC_SYSTEM;
    else if (category && (strcasestr(category, "media") || strcasestr(category, "graphic"))) k = ST_IC_MEDIA;
    return hstore_make_icon(k, 32);
}
IC_EOF

# 3. Inspect catalog.json & .hik archive format for exact Part 2 parser
echo ""
echo "=== [3/3] Inspecting catalog.json & .hik format (Paste this for Part 2!) ==="
echo "--- catalog.json (first 45 lines) ---"
head -n 45 "$STORE_DIR/catalog.json" 2>/dev/null || echo "(catalog.json not found)"
echo ""
echo "--- .hik archive format ---"
file "$STORE_DIR/pool/hikmah-snip_1.0.3_amd64.hik" 2>/dev/null || true
if [ -f "$V2_DIR/scripts/store-publish.sh" ]; then
    echo "--- store-publish.sh (archive format lines) ---"
    grep -nE "tar|dpkg|hik|catalog\.json|deb" "$V2_DIR/scripts/store-publish.sh" | head -n 25 || true
fi

echo "=================================================================="
echo "  PART 1/2 COMPLETE! Camera .deb Synced + Store Scaffolding Ready."
echo "=================================================================="
