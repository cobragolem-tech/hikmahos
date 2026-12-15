#!/usr/bin/env bash
set -euo pipefail

V2_DIR="$HOME/hikmah-v2"
STORE_DIR="$HOME/hikmahstore"
SRC_CLIP="$V2_DIR/src/hikmah-clipboard"
SRC_MKZ="$V2_DIR/src/markaz"
OVERLAY_DIR="$V2_DIR/overlay"

mkdir -p "$SRC_CLIP" "$OVERLAY_DIR/usr/share/icons/hicolor/scalable/apps" "$OVERLAY_DIR/usr/share/applications"

# ==============================================================================
# A. FIX MARKAZ TERMINAL BROKEN ICON (White Sheet + Red X -> Crisp Vector Icon)
# ==============================================================================
echo "=== [A] Fixing Markaz Terminal Icon ==="
MKZ_SVG="$OVERLAY_DIR/usr/share/icons/hicolor/scalable/apps/markaz.svg"
cat << 'MKZ_SVG_EOF' > "$MKZ_SVG"
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128">
  <defs>
    <linearGradient id="mbg" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#141a24"/>
      <stop offset="100%" stop-color="#090d14"/>
    </linearGradient>
    <linearGradient id="mprompt" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#34d399"/>
      <stop offset="100%" stop-color="#22d3ee"/>
    </linearGradient>
  </defs>
  <rect x="6" y="6" width="116" height="116" rx="26" fill="url(#mbg)" stroke="#243247" stroke-width="3"/>
  <rect x="18" y="20" width="92" height="16" rx="8" fill="rgba(255,255,255,0.06)"/>
  <circle cx="30" cy="28" r="4" fill="#ef4444"/>
  <circle cx="44" cy="28" r="4" fill="#f59e0b"/>
  <circle cx="58" cy="28" r="4" fill="#22c55e"/>
  <polyline points="28,58 52,74 28,90" fill="none" stroke="url(#mprompt)" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"/>
  <line x1="60" y1="90" x2="96" y2="90" stroke="#e2e8f0" stroke-width="9" stroke-linecap="round"/>
</svg>
MKZ_SVG_EOF

[ -d "$SRC_MKZ" ] && cp -f "$MKZ_SVG" "$SRC_MKZ/markaz.svg"

sudo -v
sudo mkdir -p /usr/share/icons/hicolor/scalable/apps /usr/share/pixmaps
sudo cp -f "$MKZ_SVG" /usr/share/icons/hicolor/scalable/apps/markaz.svg
sudo cp -f "$MKZ_SVG" /usr/share/pixmaps/markaz.svg
sudo chmod 644 /usr/share/icons/hicolor/scalable/apps/markaz.svg /usr/share/pixmaps/markaz.svg

for df in /usr/share/applications/markaz.desktop "$OVERLAY_DIR/usr/share/applications/markaz.desktop"; do
    if [ -f "$df" ]; then
        if grep -q '^Icon=' "$df"; then
            sudo sed -i 's|^Icon=.*|Icon=markaz|' "$df"
        else
            echo "Icon=markaz" | sudo tee -a "$df" >/dev/null
        fi
    fi
done

if [ -d "$V2_DIR/rootfs/usr/share" ]; then
    sudo mkdir -p "$V2_DIR/rootfs/usr/share/icons/hicolor/scalable/apps" "$V2_DIR/rootfs/usr/share/pixmaps"
    sudo cp -f "$MKZ_SVG" "$V2_DIR/rootfs/usr/share/icons/hicolor/scalable/apps/markaz.svg"
    sudo cp -f "$MKZ_SVG" "$V2_DIR/rootfs/usr/share/pixmaps/markaz.svg"
    [ -f "$V2_DIR/rootfs/usr/share/applications/markaz.desktop" ] && \
        sudo sed -i 's|^Icon=.*|Icon=markaz|' "$V2_DIR/rootfs/usr/share/applications/markaz.desktop"
fi

sudo gtk-update-icon-cache -f /usr/share/icons/hicolor 2>/dev/null || true
sudo update-desktop-database /usr/share/applications 2>/dev/null || true
echo "  [OK] Markaz Terminal icon fixed (hicolor + pixmaps + desktop cache refreshed)!"

# ==============================================================================
# B. HIKMAH CLIPBOARD v1.0.0 — PART 1/3 (Makefile + SVG + Header + hc_core.c)
# ==============================================================================
echo "=== [B] Writing Hikmah Clipboard Part 1/3 ==="

# 1. Makefile
cat << 'MK_EOF' > "$SRC_CLIP/Makefile"
CC      := gcc
CFLAGS  := -O2 -Wall -Wextra -Wno-deprecated-declarations $(shell pkg-config --cflags gtk+-3.0 x11 xtst)
LDFLAGS := $(shell pkg-config --libs gtk+-3.0 x11 xtst) -lm
SRCS    := hc_core.c hc_ui.c

all: hikmah-clipboard

hikmah-clipboard: $(SRCS) hikmah-clipboard.h
	$(CC) $(CFLAGS) $(SRCS) -o hikmah-clipboard $(LDFLAGS)
	strip --strip-unneeded hikmah-clipboard 2>/dev/null || true

clean:
	rm -f hikmah-clipboard
MK_EOF

# 2. Custom Hikmah Clipboard SVG Icon
cat << 'SVG_EOF' > "$SRC_CLIP/hikmah-clipboard.svg"
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128">
  <defs>
    <linearGradient id="cbg" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#192338"/>
      <stop offset="100%" stop-color="#0d1320"/>
    </linearGradient>
    <linearGradient id="cacc" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#38bdf8"/>
      <stop offset="100%" stop-color="#a78bfa"/>
    </linearGradient>
  </defs>
  <rect x="6" y="6" width="116" height="116" rx="26" fill="url(#cbg)" stroke="#2b3d5c" stroke-width="3"/>
  <rect x="30" y="28" width="68" height="78" rx="12" fill="#1e293b" stroke="url(#cacc)" stroke-width="4.5"/>
  <rect x="46" y="18" width="36" height="18" rx="7" fill="url(#cacc)"/>
  <circle cx="64" cy="27" r="3" fill="#0d1320"/>
  <g stroke="#e2e8f0" stroke-width="5.5" stroke-linecap="round">
    <line x1="44" y1="54" x2="84" y2="54"/>
    <line x1="44" y1="70" x2="84" y2="70"/>
    <line x1="44" y1="86" x2="68" y2="86"/>
  </g>
</svg>
SVG_EOF

# 3. hikmah-clipboard.h
cat << 'H_EOF' > "$SRC_CLIP/hikmah-clipboard.h"
#ifndef HIKMAH_CLIPBOARD_H
#define HIKMAH_CLIPBOARD_H

#define _GNU_SOURCE
#include <ctype.h>
#include <errno.h>
#include <gdk/gdkkeysyms.h>
#include <gdk/gdkx.h>
#include <gtk/gtk.h>
#include <math.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <time.h>
#include <unistd.h>
#include <X11/Xatom.h>
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/keysym.h>
#include <X11/extensions/XTest.h>

#define HC_VER            "1.0.0"
#define HC_DEFAULT_ACCENT "#0078d7"
#define HC_MAX_ITEMS      30
#define HC_MAX_TEXT_BYTES (256 * 1024)

typedef enum {
    CLIP_TEXT  = 0,
    CLIP_IMAGE = 1
} ClipKind;

typedef struct {
    uint64_t hash;
    ClipKind kind;
    bool pinned;
    time_t ts;
    char *text;
    char img_path[640];
    int img_w, img_h;
    GdkPixbuf *thumb;
} ClipItem;

typedef struct {
    GtkWidget *win;
    GtkWidget *card_root;
    GtkWidget *btn_tab_clip;
    GtkWidget *btn_tab_emoji;
    GtkWidget *btn_clear;
    GtkWidget *search_entry;
    GtkWidget *stack;
    GtkWidget *clip_list_box;
    GtkWidget *clip_scroll;
    GtkWidget *emoji_flow;
    GtkWidget *lbl_footer;
    GtkCssProvider *css_prov;

    int active_tab;
    int sel_idx;
    bool popup_open;
    bool self_setting;
    guint self_reset_tid;

    Window prev_xwin;
    bool prev_is_terminal;
    guint paste_tid;

    char home_dir[512];
    char sys_conf[640];
    char data_dir[640];
    char store_file[700];
    char pid_file[256];
    time_t sys_mtime;
    bool sys_dark;
    char accent_hex[16];
    double acc_r, acc_g, acc_b;
    bool accent_is_light;

    ClipItem items[HC_MAX_ITEMS];
    int count;
} ClipApp;

extern volatile sig_atomic_t g_hc_toggle_req;
extern volatile sig_atomic_t g_hc_quit_req;

uint64_t hc_fnv1a(const void *data, size_t len);
void hc_read_sys_theme(ClipApp *app);
void hc_item_clear(ClipItem *it);
void hc_free_all(ClipApp *app);
void hc_add_text(ClipApp *app, const char *text, bool pinned, time_t ts);
void hc_add_image_pixbuf(ClipApp *app, GdkPixbuf *pb, bool pinned, time_t ts);
void hc_add_image_file(ClipApp *app, const char *path, int w, int h, uint64_t hash, bool pinned, time_t ts);
void hc_toggle_pin(ClipApp *app, int idx);
void hc_delete_item(ClipApp *app, int idx);
void hc_clear_unpinned(ClipApp *app);
void hc_save_persistent(ClipApp *app);
void hc_load_persistent(ClipApp *app);
void hc_capture_prev_window(ClipApp *app);
void hc_put_text_and_paste(ClipApp *app, const char *text, bool auto_paste);
void hc_put_item_and_paste(ClipApp *app, int idx, bool auto_paste);
void hc_fmt_rel_time(time_t ts, char *out, size_t n);

void hc_ui_apply_css(ClipApp *app);
void hc_ui_init(ClipApp *app);
void hc_ui_rebuild_list(ClipApp *app);
void hc_ui_show_popup(ClipApp *app);
void hc_ui_hide_popup(ClipApp *app);

#endif
H_EOF

# 4. hc_core.c — History Engine, Persistence, X11 Active Window & Terminal-Aware Auto-Paste
cat << 'CORE_EOF' > "$SRC_CLIP/hc_core.c"
#include "hikmah-clipboard.h"

volatile sig_atomic_t g_hc_toggle_req = 0;
volatile sig_atomic_t g_hc_quit_req   = 0;

uint64_t hc_fnv1a(const void *data, size_t len) {
    const unsigned char *p = (const unsigned char *)data;
    uint64_t h = 1469598103934665603ULL;
    for (size_t i = 0; i < len; i++) {
        h ^= (uint64_t)p[i];
        h *= 1099511628211ULL;
    }
    return h;
}

static void parse_hex_rgb(const char *hex, double *r, double *g, double *b) {
    *r = 0.0; *g = 0.47; *b = 0.84;
    if (!hex || hex[0] != '#') return;
    unsigned int rv = 0, gv = 0, bv = 0;
    if (strlen(hex) == 7 && sscanf(hex + 1, "%02x%02x%02x", &rv, &gv, &bv) == 3) {
        *r = rv / 255.0; *g = gv / 255.0; *b = bv / 255.0;
    }
}

void hc_read_sys_theme(ClipApp *app) {
    bool dk = true;
    char acc[16] = HC_DEFAULT_ACCENT;
    struct stat st;
    app->sys_mtime = (stat(app->sys_conf, &st) == 0) ? st.st_mtime : 0;

    FILE *f = fopen(app->sys_conf, "r");
    if (f) {
        char ln[256];
        while (fgets(ln, sizeof(ln), f)) {
            ln[strcspn(ln, "\r\n")] = '\0';
            if (strncmp(ln, "THEME=", 6) == 0)
                dk = (strcasecmp(ln + 6, "light") != 0);
            else if (strncmp(ln, "ACCENT_COLOR=", 13) == 0 && ln[13] == '#' && strlen(ln + 13) >= 7)
                snprintf(acc, sizeof(acc), "%.15s", ln + 13);
        }
        fclose(f);
    }
    app->sys_dark = dk;
    snprintf(app->accent_hex, sizeof(app->accent_hex), "%s", acc);
    parse_hex_rgb(app->accent_hex, &app->acc_r, &app->acc_g, &app->acc_b);
    double lum = 0.299 * app->acc_r + 0.587 * app->acc_g + 0.114 * app->acc_b;
    app->accent_is_light = (lum > 0.58);
}

void hc_fmt_rel_time(time_t ts, char *out, size_t n) {
    time_t now = time(NULL);
    long diff = (long)(now - ts);
    if (diff < 15)         snprintf(out, n, "Just now");
    else if (diff < 60)    snprintf(out, n, "%lds ago", diff);
    else if (diff < 3600)  snprintf(out, n, "%ldm ago", diff / 60);
    else if (diff < 86400) snprintf(out, n, "%ldh ago", diff / 3600);
    else                   snprintf(out, n, "%ldd ago", diff / 86400);
}

void hc_item_clear(ClipItem *it) {
    if (!it) return;
    if (it->text)  { free(it->text); it->text = NULL; }
    if (it->thumb) { g_object_unref(it->thumb); it->thumb = NULL; }
    memset(it, 0, sizeof(*it));
}

void hc_free_all(ClipApp *app) {
    for (int i = 0; i < app->count; i++) hc_item_clear(&app->items[i]);
    app->count = 0;
}

static GdkPixbuf *make_thumb(GdkPixbuf *pb) {
    if (!pb) return NULL;
    int w = gdk_pixbuf_get_width(pb);
    int h = gdk_pixbuf_get_height(pb);
    if (w <= 0 || h <= 0) return NULL;
    double sc = fmin(284.0 / (double)w, 92.0 / (double)h);
    if (sc > 1.0) sc = 1.0;
    int tw = (int)(w * sc), th = (int)(h * sc);
    if (tw < 16) tw = 16;
    if (th < 16) th = 16;
    return gdk_pixbuf_scale_simple(pb, tw, th, GDK_INTERP_BILINEAR);
}

static void evict_oldest_unpinned_if_full(ClipApp *app) {
    if (app->count < HC_MAX_ITEMS) return;
    int victim = -1;
    for (int i = app->count - 1; i >= 0; i--) {
        if (!app->items[i].pinned) { victim = i; break; }
    }
    if (victim < 0) victim = app->count - 1;
    if (app->items[victim].kind == CLIP_IMAGE && app->items[victim].img_path[0]) {
        unlink(app->items[victim].img_path);
    }
    hc_item_clear(&app->items[victim]);
    for (int i = victim; i < app->count - 1; i++) app->items[i] = app->items[i + 1];
    app->count--;
}

static int find_by_hash(const ClipApp *app, uint64_t hash, ClipKind kind) {
    for (int i = 0; i < app->count; i++) {
        if (app->items[i].kind == kind && app->items[i].hash == hash) return i;
    }
    return -1;
}

static void move_item_to_top(ClipApp *app, int idx, time_t new_ts) {
    if (idx <= 0 || idx >= app->count) {
        if (idx == 0 && app->count > 0) app->items[0].ts = new_ts;
        return;
    }
    ClipItem tmp = app->items[idx];
    tmp.ts = new_ts;
    for (int i = idx; i > 0; i--) app->items[i] = app->items[i - 1];
    app->items[0] = tmp;
}

void hc_add_text(ClipApp *app, const char *text, bool pinned, time_t ts) {
    if (!text || !text[0]) return;
    size_t len = strlen(text);
    if (len > HC_MAX_TEXT_BYTES) len = HC_MAX_TEXT_BYTES;

    bool non_ws = false;
    for (size_t i = 0; i < len; i++) {
        if (!isspace((unsigned char)text[i])) { non_ws = true; break; }
    }
    if (!non_ws) return;

    uint64_t h = hc_fnv1a(text, len);
    int dup = find_by_hash(app, h, CLIP_TEXT);
    if (dup >= 0) {
        if (pinned) app->items[dup].pinned = true;
        move_item_to_top(app, dup, ts ? ts : time(NULL));
        return;
    }

    evict_oldest_unpinned_if_full(app);
    for (int i = app->count; i > 0; i--) app->items[i] = app->items[i - 1];
    ClipItem *it = &app->items[0];
    memset(it, 0, sizeof(*it));
    it->hash   = h;
    it->kind   = CLIP_TEXT;
    it->pinned = pinned;
    it->ts     = ts ? ts : time(NULL);
    it->text   = malloc(len + 1);
    if (it->text) {
        memcpy(it->text, text, len);
        it->text[len] = '\0';
        app->count++;
    }
}

void hc_add_image_file(ClipApp *app, const char *path, int w, int h, uint64_t hash, bool pinned, time_t ts) {
    if (!path || !path[0] || access(path, R_OK) != 0) return;
    int dup = find_by_hash(app, hash, CLIP_IMAGE);
    if (dup >= 0) {
        if (pinned) app->items[dup].pinned = true;
        move_item_to_top(app, dup, ts ? ts : time(NULL));
        return;
    }
    GdkPixbuf *pb = gdk_pixbuf_new_from_file(path, NULL);
    if (!pb) return;

    evict_oldest_unpinned_if_full(app);
    for (int i = app->count; i > 0; i--) app->items[i] = app->items[i - 1];
    ClipItem *it = &app->items[0];
    memset(it, 0, sizeof(*it));
    it->hash   = hash;
    it->kind   = CLIP_IMAGE;
    it->pinned = pinned;
    it->ts     = ts ? ts : time(NULL);
    it->img_w  = (w > 0) ? w : gdk_pixbuf_get_width(pb);
    it->img_h  = (h > 0) ? h : gdk_pixbuf_get_height(pb);
    snprintf(it->img_path, sizeof(it->img_path), "%.639s", path);
    it->thumb  = make_thumb(pb);
    g_object_unref(pb);
    app->count++;
}

void hc_add_image_pixbuf(ClipApp *app, GdkPixbuf *pb, bool pinned, time_t ts) {
    if (!pb) return;
    int w = gdk_pixbuf_get_width(pb);
    int h = gdk_pixbuf_get_height(pb);
    if (w < 2 || h < 2) return;

    guchar *px = gdk_pixbuf_get_pixels(pb);
    size_t sz  = gdk_pixbuf_get_byte_length(pb);
    size_t sample_len = (sz > 65536) ? 65536 : sz;
    uint64_t hash = hc_fnv1a(px, sample_len) ^ ((uint64_t)w << 32) ^ (uint64_t)h;

    int dup = find_by_hash(app, hash, CLIP_IMAGE);
    if (dup >= 0) {
        if (pinned) app->items[dup].pinned = true;
        move_item_to_top(app, dup, ts ? ts : time(NULL));
        return;
    }

    char path[640];
    snprintf(path, sizeof(path), "%s/img_%016llx.png", app->data_dir, (unsigned long long)hash);
    if (!gdk_pixbuf_save(pb, path, "png", NULL, NULL)) return;

    evict_oldest_unpinned_if_full(app);
    for (int i = app->count; i > 0; i--) app->items[i] = app->items[i - 1];
    ClipItem *it = &app->items[0];
    memset(it, 0, sizeof(*it));
    it->hash   = hash;
    it->kind   = CLIP_IMAGE;
    it->pinned = pinned;
    it->ts     = ts ? ts : time(NULL);
    it->img_w  = w;
    it->img_h  = h;
    snprintf(it->img_path, sizeof(it->img_path), "%.639s", path);
    it->thumb  = make_thumb(pb);
    app->count++;
}

void hc_toggle_pin(ClipApp *app, int idx) {
    if (idx < 0 || idx >= app->count) return;
    app->items[idx].pinned = !app->items[idx].pinned;
    hc_save_persistent(app);
}

void hc_delete_item(ClipApp *app, int idx) {
    if (idx < 0 || idx >= app->count) return;
    if (app->items[idx].kind == CLIP_IMAGE && app->items[idx].img_path[0]) {
        unlink(app->items[idx].img_path);
    }
    hc_item_clear(&app->items[idx]);
    for (int i = idx; i < app->count - 1; i++) app->items[i] = app->items[i + 1];
    app->count--;
    hc_save_persistent(app);
}

void hc_clear_unpinned(ClipApp *app) {
    int dst = 0;
    for (int i = 0; i < app->count; i++) {
        if (app->items[i].pinned) {
            if (dst != i) app->items[dst] = app->items[i];
            dst++;
        } else {
            if (app->items[i].kind == CLIP_IMAGE && app->items[i].img_path[0]) {
                unlink(app->items[i].img_path);
            }
            hc_item_clear(&app->items[i]);
        }
    }
    app->count = dst;
    hc_save_persistent(app);
}

void hc_save_persistent(ClipApp *app) {
    FILE *f = fopen(app->store_file, "wb");
    if (!f) return;
    uint32_t magic = 0x48434C31;
    uint32_t cnt = (uint32_t)app->count;
    fwrite(&magic, sizeof(magic), 1, f);
    fwrite(&cnt,   sizeof(cnt),   1, f);
    for (int i = 0; i < app->count; i++) {
        const ClipItem *it = &app->items[i];
        uint8_t kind = (uint8_t)it->kind;
        uint8_t pin  = it->pinned ? 1 : 0;
        int64_t ts   = (int64_t)it->ts;
        fwrite(&kind, sizeof(kind), 1, f);
        fwrite(&pin,  sizeof(pin),  1, f);
        fwrite(&ts,   sizeof(ts),   1, f);
        fwrite(&it->hash, sizeof(it->hash), 1, f);
        if (it->kind == CLIP_TEXT) {
            uint32_t tlen = it->text ? (uint32_t)strlen(it->text) : 0;
            fwrite(&tlen, sizeof(tlen), 1, f);
            if (tlen > 0) fwrite(it->text, 1, tlen, f);
        } else {
            int32_t iw = it->img_w, ih = it->img_h;
            uint32_t plen = (uint32_t)strlen(it->img_path);
            fwrite(&iw,   sizeof(iw),   1, f);
            fwrite(&ih,   sizeof(ih),   1, f);
            fwrite(&plen, sizeof(plen), 1, f);
            if (plen > 0) fwrite(it->img_path, 1, plen, f);
        }
    }
    fclose(f);
}

void hc_load_persistent(ClipApp *app) {
    FILE *f = fopen(app->store_file, "rb");
    if (!f) return;
    uint32_t magic = 0, cnt = 0;
    if (fread(&magic, sizeof(magic), 1, f) != 1 || magic != 0x48434C31 ||
        fread(&cnt, sizeof(cnt), 1, f) != 1 || cnt > HC_MAX_ITEMS) {
        fclose(f);
        return;
    }
    for (uint32_t i = 0; i < cnt && app->count < HC_MAX_ITEMS; i++) {
        uint8_t kind = 0, pin = 0;
        int64_t ts = 0;
        uint64_t hash = 0;
        if (fread(&kind, 1, 1, f) != 1 || fread(&pin, 1, 1, f) != 1 ||
            fread(&ts, sizeof(ts), 1, f) != 1 || fread(&hash, sizeof(hash), 1, f) != 1) break;

        if (kind == CLIP_TEXT) {
            uint32_t tlen = 0;
            if (fread(&tlen, sizeof(tlen), 1, f) != 1 || tlen > HC_MAX_TEXT_BYTES) break;
            char *buf = malloc(tlen + 1);
            if (!buf) break;
            if (tlen > 0 && fread(buf, 1, tlen, f) != tlen) { free(buf); break; }
            buf[tlen] = '\0';
            if (tlen > 0) {
                ClipItem *it = &app->items[app->count++];
                memset(it, 0, sizeof(*it));
                it->kind   = CLIP_TEXT;
                it->pinned = (pin != 0);
                it->ts     = (time_t)ts;
                it->hash   = hash;
                it->text   = buf;
            } else {
                free(buf);
            }
        } else if (kind == CLIP_IMAGE) {
            int32_t iw = 0, ih = 0;
            uint32_t plen = 0;
            if (fread(&iw, sizeof(iw), 1, f) != 1 || fread(&ih, sizeof(ih), 1, f) != 1 ||
                fread(&plen, sizeof(plen), 1, f) != 1 || plen >= 640) break;
            char pbuf[640];
            if (plen > 0 && fread(pbuf, 1, plen, f) != plen) break;
            pbuf[plen] = '\0';
            if (access(pbuf, R_OK) == 0) {
                GdkPixbuf *pb = gdk_pixbuf_new_from_file(pbuf, NULL);
                if (pb) {
                    ClipItem *it = &app->items[app->count++];
                    memset(it, 0, sizeof(*it));
                    it->kind   = CLIP_IMAGE;
                    it->pinned = (pin != 0);
                    it->ts     = (time_t)ts;
                    it->hash   = hash;
                    it->img_w  = iw;
                    it->img_h  = ih;
                    snprintf(it->img_path, sizeof(it->img_path), "%s", pbuf);
                    it->thumb  = make_thumb(pb);
                    g_object_unref(pb);
                }
            }
        }
    }
    fclose(f);
}

static bool is_terminal_wm_class(Display *dpy, Window w) {
    if (!dpy || !w) return false;
    XClassHint ch;
    memset(&ch, 0, sizeof(ch));
    bool term = false;
    if (XGetClassHint(dpy, w, &ch)) {
        const char *cls[2] = { ch.res_name ? ch.res_name : "", ch.res_class ? ch.res_class : "" };
        for (int i = 0; i < 2; i++) {
            if (strcasestr(cls[i], "markaz") || strcasestr(cls[i], "terminal") ||
                strcasestr(cls[i], "xterm")  || strcasestr(cls[i], "alacritty") ||
                strcasestr(cls[i], "kitty")  || strcasestr(cls[i], "konsole") ||
                strcasestr(cls[i], "urxvt")  || strcasestr(cls[i], "tilix")) {
                term = true;
                break;
            }
        }
        if (ch.res_name)  XFree(ch.res_name);
        if (ch.res_class) XFree(ch.res_class);
    }
    return term;
}

void hc_capture_prev_window(ClipApp *app) {
    app->prev_xwin = None;
    app->prev_is_terminal = false;
    GdkDisplay *gdpy = gdk_display_get_default();
    if (!gdpy || !GDK_IS_X11_DISPLAY(gdpy)) return;
    Display *dpy = gdk_x11_display_get_xdisplay(gdpy);
    if (!dpy) return;

    gdk_x11_display_error_trap_push(gdpy);
    Window root = DefaultRootWindow(dpy);
    Atom a_act = XInternAtom(dpy, "_NET_ACTIVE_WINDOW", False);
    Atom type = None; int fmt = 0; unsigned long nitems = 0, after = 0;
    unsigned char *data = NULL;
    if (XGetWindowProperty(dpy, root, a_act, 0, 1, False, XA_WINDOW,
                           &type, &fmt, &nitems, &after, &data) == Success && data) {
        if (nitems >= 1) {
            Window aw = *(Window *)data;
            Window own_w = (app->win && gtk_widget_get_window(app->win))
                           ? gdk_x11_window_get_xid(gtk_widget_get_window(app->win)) : None;
            if (aw && aw != own_w) {
                app->prev_xwin = aw;
                app->prev_is_terminal = is_terminal_wm_class(dpy, aw);
            }
        }
        XFree(data);
    }
    gdk_x11_display_error_trap_pop_ignored(gdpy);
}

static gboolean on_reset_self_flag(gpointer data) {
    ClipApp *app = (ClipApp *)data;
    app->self_setting = false;
    app->self_reset_tid = 0;
    return G_SOURCE_REMOVE;
}

static void mark_self_setting(ClipApp *app) {
    app->self_setting = true;
    if (app->self_reset_tid > 0) g_source_remove(app->self_reset_tid);
    app->self_reset_tid = g_timeout_add(450, on_reset_self_flag, app);
}

static gboolean on_send_paste_keys(gpointer data) {
    ClipApp *app = (ClipApp *)data;
    app->paste_tid = 0;

    GdkDisplay *gdpy = gdk_display_get_default();
    if (!gdpy || !GDK_IS_X11_DISPLAY(gdpy)) return G_SOURCE_REMOVE;
    Display *dpy = gdk_x11_display_get_xdisplay(gdpy);
    if (!dpy) return G_SOURCE_REMOVE;

    gdk_x11_display_error_trap_push(gdpy);
    if (app->prev_xwin != None) {
        XSetInputFocus(dpy, app->prev_xwin, RevertToParent, CurrentTime);
        XFlush(dpy);
    }

    KeyCode kc_ctrl  = XKeysymToKeycode(dpy, XK_Control_L);
    KeyCode kc_shift = XKeysymToKeycode(dpy, XK_Shift_L);
    KeyCode kc_v     = XKeysymToKeycode(dpy, XK_v);
    KeyCode kc_super = XKeysymToKeycode(dpy, XK_Super_L);
    if (kc_super) XTestFakeKeyEvent(dpy, kc_super, False, CurrentTime);

    if (kc_ctrl && kc_v) {
        XTestFakeKeyEvent(dpy, kc_ctrl, True, CurrentTime);
        if (app->prev_is_terminal && kc_shift)
            XTestFakeKeyEvent(dpy, kc_shift, True, CurrentTime);
        XTestFakeKeyEvent(dpy, kc_v, True, CurrentTime);
        XTestFakeKeyEvent(dpy, kc_v, False, CurrentTime);
        if (app->prev_is_terminal && kc_shift)
            XTestFakeKeyEvent(dpy, kc_shift, False, CurrentTime);
        XTestFakeKeyEvent(dpy, kc_ctrl, False, CurrentTime);
        XFlush(dpy);
    }
    gdk_x11_display_error_trap_pop_ignored(gdpy);
    return G_SOURCE_REMOVE;
}

void hc_put_text_and_paste(ClipApp *app, const char *text, bool auto_paste) {
    if (!text || !text[0]) return;
    mark_self_setting(app);
    GtkClipboard *cb = gtk_clipboard_get(GDK_SELECTION_CLIPBOARD);
    if (cb) gtk_clipboard_set_text(cb, text, -1);

    hc_ui_hide_popup(app);
    if (auto_paste) {
        if (app->paste_tid > 0) g_source_remove(app->paste_tid);
        app->paste_tid = g_timeout_add(95, on_send_paste_keys, app);
    }
}

void hc_put_item_and_paste(ClipApp *app, int idx, bool auto_paste) {
    if (idx < 0 || idx >= app->count) return;
    ClipItem *it = &app->items[idx];
    mark_self_setting(app);

    GtkClipboard *cb = gtk_clipboard_get(GDK_SELECTION_CLIPBOARD);
    if (it->kind == CLIP_TEXT && it->text) {
        if (cb) gtk_clipboard_set_text(cb, it->text, -1);
    } else if (it->kind == CLIP_IMAGE && it->img_path[0]) {
        GdkPixbuf *pb = gdk_pixbuf_new_from_file(it->img_path, NULL);
        if (pb) {
            if (cb) gtk_clipboard_set_image(cb, pb);
            g_object_unref(pb);
        }
    }

    move_item_to_top(app, idx, time(NULL));
    hc_save_persistent(app);
    hc_ui_hide_popup(app);

    if (auto_paste) {
        if (app->paste_tid > 0) g_source_remove(app->paste_tid);
        app->paste_tid = g_timeout_add(95, on_send_paste_keys, app);
    }
}
CORE_EOF

echo "=================================================================="
echo "  MARKAZ ICON FIXED + HIKMAH CLIPBOARD PART 1/3 SAVED!"
echo "=================================================================="
