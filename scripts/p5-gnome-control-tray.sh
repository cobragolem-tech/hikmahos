#!/usr/bin/env bash
# ==============================================================================
# Hikmah OS 2.0 (Zahida) — Phase 5:
#   GNOME Adwaita Control Center (hikmah-control) + GNOME Notification Center +
#   Hidden Status Tray (< Arrow -> Responsive 1x1..5x5 Box)
# ==============================================================================
# What Phase 5 builds & installs (~25 seconds):
#   1. Native GNOME Adwaita-styled Settings Center (/usr/bin/hikmah-control):
#        - Authentic GNOME rounded dark/light sidebar UI (#242424/#303030/#3584e4)
#        - 7 live working panels: Appearance & Wallpaper, Taskbar & Status Tray,
#          Displays (xrandr), Network (live IP/DHCP/Ping), Users (chmod 700),
#          Date & Time (IST/Timezone), and About Hikmah OS 2.0
#        - Instant SIGUSR1 live-sync with hikmah-taskbar + GTK3 Adwaita sync
#   2. Upgraded hikmah-taskbar v2.5.0:
#        - GNOME Adwaita Notification Center + Calendar Popover (RGBA 14px rounded)
#        - Hidden Status Tray with '<' Arrow on taskbar (zero cluttered icons!):
#          opens a responsive GNOME rounded grid box that dynamically sizes from
#          1x1 (for 1 icon) up to 5x5 (max 5 cols), supporting live hardware
#          status tiles AND real X11 _NET_SYSTEM_TRAY_S0 embedded tray apps!
#        - Wires Start Menu Settings, Taskbar Settings, & User Profile to
#          hikmah-control
#   3. Packages BOTH hikmah-control v2.0.0 & hikmah-taskbar v2.5.0 (.hik) into
#      ~/hikmahstore & repacks ~/hikmah-v2/out/hikmah-v2-root.img
#
# Usage:
#   chmod +x ~/Downloads/hikmah-v2-p5-gnome-control-tray.sh
#   bash ~/Downloads/hikmah-v2-p5-gnome-control-tray.sh
# ==============================================================================

set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

REAL_USER="${SUDO_USER:-$USER}"
REAL_HOME="$(eval echo "~$REAL_USER")"
V2_DIR="$REAL_HOME/hikmah-v2"
OVERLAY_DIR="$V2_DIR/overlay"
SRC_TB_DIR="$V2_DIR/src/hikmah-taskbar"
SRC_CTRL_DIR="$V2_DIR/src/hikmah-control"
ROOTFS_DIR="$V2_DIR/rootfs"
OUT_DIR="$V2_DIR/out"
SCRIPTS_DIR="$V2_DIR/scripts"
STORE_DIR="$REAL_HOME/hikmahstore"

ROOT_IMG="$OUT_DIR/hikmah-v2-root.img"
BOOT_ISO="$OUT_DIR/hikmah-v2-boot.iso"
MNT_DIR="/tmp/hikmah-v2-p5-mnt-$$"

cleanup() {
    set +e
    for mp in "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys" "$MNT_DIR"; do
        if mountpoint -q "$mp" 2>/dev/null; then
            sudo umount -lf "$mp" 2>/dev/null || true
        fi
    done
    sudo rm -rf "$ROOTFS_DIR/tmp/p5-build" 2>/dev/null || true
    rmdir "$MNT_DIR" 2>/dev/null || true
}
trap cleanup EXIT

echo "=================================================================="
echo "  Hikmah OS 2.0 (Zahida) — Phase 5: GNOME Control Center & < Tray"
echo "=================================================================="

if [ ! -x "$ROOTFS_DIR/usr/bin/markaz" ] || [ ! -f "$BOOT_ISO" ]; then
    echo "[ERROR] Workspace nahi mila ($V2_DIR)."
    exit 1
fi

sudo -v

# ---- 1. Write Tracked C Sources (hikmah-control + hikmah-taskbar v2.5.0) ----
echo "[1/5] GNOME Adwaita hikmah-control & hikmah-taskbar v2.5.0 sources write kar raha hoon..."
mkdir -p "$SRC_CTRL_DIR" "$SRC_TB_DIR" "$OVERLAY_DIR/usr/share/applications"

cat << 'CTRL_MK_EOF' > "$SRC_CTRL_DIR/Makefile"
CC := gcc
CFLAGS := -O2 -Wall -Wextra -Wno-deprecated-declarations $(shell pkg-config --cflags gtk+-3.0)
LDFLAGS := $(shell pkg-config --libs gtk+-3.0)

all: hikmah-control

hikmah-control: hikmah-control.c
	$(CC) $(CFLAGS) hikmah-control.c -o hikmah-control $(LDFLAGS)
	strip --strip-unneeded hikmah-control 2>/dev/null || true

clean:
	rm -f hikmah-control
CTRL_MK_EOF

cat << 'CTRL_C_EOF' > "$SRC_CTRL_DIR/hikmah-control.c"
/*
 * Hikmah Control — GNOME Adwaita-Styled Native Settings Center for Hikmah OS 2.0 (Zahida)
 *
 * Authentic GNOME Settings look & feel (rounded Adwaita cards, sidebar navigation,
 * pill switches, #242424/#303030 dark & #fafafa/#ffffff light, #3584e4 GNOME blue)
 * wired 100% natively to Hikmah OS 2.0's X11/xfwm4/xfdesktop/hikmah-taskbar stack!
 *
 * Usage:
 *   hikmah-control [appearance|taskbar|displays|network|users|datetime|about]
 */

#define _GNU_SOURCE
#include <gtk/gtk.h>
#include <ctype.h>
#include <dirent.h>
#include <signal.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/utsname.h>
#include <time.h>
#include <unistd.h>

#define START_ICON_PATH "/usr/share/hikmah/icons/hikmah-start.png"

typedef struct {
    bool dark_theme;
    bool use_custom_color;
    char custom_color[16];
    bool locked;
    bool enable_hover_peek;
    bool dnd_enabled;
    /* Status Tray (<) toggleable quick indicators */
    bool tray_show_net;
    bool tray_show_vol;
    bool tray_show_pwr;
    bool tray_show_settings;
    bool tray_show_markaz;

    char home_dir[512];
    char user_name[64];

    GtkCssProvider *css_provider;
    GtkWidget *win;
    GtkWidget *stack;
    GtkWidget *sidebar;
    GtkWidget *dark_card_btn;
    GtkWidget *light_card_btn;
    GtkWidget *res_combo;
    GtkWidget *net_status_lbl;
    GtkWidget *net_ip_lbl;
    GtkWidget *time_live_lbl;
    GtkWidget *tz_combo;
    GtkWidget *wall_lbl;
} HikmahControl;

static void spawn_bg(const char *cmd) {
    if (!cmd || !cmd[0]) return;
    gchar *argv[4] = { (gchar *)"/bin/sh", (gchar *)"-c", (gchar *)cmd, NULL };
    g_spawn_async(NULL, argv, NULL, G_SPAWN_SEARCH_PATH, NULL, NULL, NULL, NULL);
}

static void run_cmd_capture(const char *cmd, char *out, size_t out_sz) {
    out[0] = 0;
    FILE *fp = popen(cmd, "r");
    if (!fp) return;
    size_t n = fread(out, 1, out_sz - 1, fp);
    out[n] = 0;
    pclose(fp);
    while (n > 0 && (out[n - 1] == '\n' || out[n - 1] == '\r' || out[n - 1] == ' ')) {
        out[--n] = 0;
    }
}

static void ensure_cfg_dir(HikmahControl *hc) {
    char d1[600], d2[640];
    snprintf(d1, sizeof(d1), "%s/.config", hc->home_dir);
    snprintf(d2, sizeof(d2), "%s/.config/hikmah", hc->home_dir);
    mkdir(d1, 0700);
    mkdir(d2, 0700);
}

static void load_config(HikmahControl *hc) {
    hc->dark_theme = true;
    hc->use_custom_color = false;
    snprintf(hc->custom_color, sizeof(hc->custom_color), "#242424");
    hc->locked = false;
    hc->enable_hover_peek = true;
    hc->dnd_enabled = false;
    hc->tray_show_net = true;
    hc->tray_show_vol = false;
    hc->tray_show_pwr = false;
    hc->tray_show_settings = false;
    hc->tray_show_markaz = false;

    char path[640];
    snprintf(path, sizeof(path), "%s/.config/hikmah/taskbar.conf", hc->home_dir);
    FILE *f = fopen(path, "r");
    if (!f) return;
    char line[256];
    while (fgets(line, sizeof(line), f)) {
        line[strcspn(line, "\r\n")] = 0;
        if (strncmp(line, "THEME=", 6) == 0) hc->dark_theme = (strcasecmp(line + 6, "light") != 0);
        else if (strncmp(line, "USE_CUSTOM_COLOR=", 17) == 0) hc->use_custom_color = (atoi(line + 17) != 0);
        else if (strncmp(line, "CUSTOM_COLOR=", 13) == 0 && line[13] == '#') snprintf(hc->custom_color, sizeof(hc->custom_color), "%.15s", line + 13);
        else if (strncmp(line, "LOCKED=", 7) == 0) hc->locked = (atoi(line + 7) != 0);
        else if (strncmp(line, "HOVER_PEEK=", 11) == 0) hc->enable_hover_peek = (atoi(line + 11) != 0);
        else if (strncmp(line, "DND=", 4) == 0) hc->dnd_enabled = (atoi(line + 4) != 0);
        else if (strncmp(line, "TRAY_NET=", 9) == 0) hc->tray_show_net = (atoi(line + 9) != 0);
        else if (strncmp(line, "TRAY_VOL=", 9) == 0) hc->tray_show_vol = (atoi(line + 9) != 0);
        else if (strncmp(line, "TRAY_PWR=", 9) == 0) hc->tray_show_pwr = (atoi(line + 9) != 0);
        else if (strncmp(line, "TRAY_SET=", 9) == 0) hc->tray_show_settings = (atoi(line + 9) != 0);
        else if (strncmp(line, "TRAY_MRK=", 9) == 0) hc->tray_show_markaz = (atoi(line + 9) != 0);
    }
    fclose(f);
}

static void save_and_sync_shell(HikmahControl *hc) {
    ensure_cfg_dir(hc);
    char path[640];
    snprintf(path, sizeof(path), "%s/.config/hikmah/taskbar.conf", hc->home_dir);
    FILE *f = fopen(path, "w");
    if (f) {
        fprintf(f, "THEME=%s\n", hc->dark_theme ? "dark" : "light");
        fprintf(f, "USE_CUSTOM_COLOR=%d\n", hc->use_custom_color ? 1 : 0);
        fprintf(f, "CUSTOM_COLOR=%s\n", hc->custom_color);
        fprintf(f, "LOCKED=%d\n", hc->locked ? 1 : 0);
        fprintf(f, "HOVER_PEEK=%d\n", hc->enable_hover_peek ? 1 : 0);
        fprintf(f, "DND=%d\n", hc->dnd_enabled ? 1 : 0);
        fprintf(f, "TRAY_NET=%d\n", hc->tray_show_net ? 1 : 0);
        fprintf(f, "TRAY_VOL=%d\n", hc->tray_show_vol ? 1 : 0);
        fprintf(f, "TRAY_PWR=%d\n", hc->tray_show_pwr ? 1 : 0);
        fprintf(f, "TRAY_SET=%d\n", hc->tray_show_settings ? 1 : 0);
        fprintf(f, "TRAY_MRK=%d\n", hc->tray_show_markaz ? 1 : 0);
        fclose(f);
    }

    /* Also sync system-wide GTK3 Adwaita dark/light preference for all apps (Thunar, etc.)! */
    char gdir[640], gini[680];
    snprintf(gdir, sizeof(gdir), "%s/.config/gtk-3.0", hc->home_dir);
    mkdir(gdir, 0700);
    snprintf(gini, sizeof(gini), "%s/settings.ini", gdir);
    FILE *gf = fopen(gini, "w");
    if (gf) {
        fprintf(gf,
            "[Settings]\n"
            "gtk-theme-name=Adwaita\n"
            "gtk-icon-theme-name=Adwaita\n"
            "gtk-font-name=DejaVu Sans 10\n"
            "gtk-application-prefer-dark-theme=%d\n"
            "gtk-cursor-theme-size=24\n",
            hc->dark_theme ? 1 : 0);
        fclose(gf);
    }

    /* Notify live hikmah-taskbar to reload theme, color, and status tray instantly! */
    spawn_bg("pkill -USR1 hikmah-taskbar 2>/dev/null || true");
}

/* ==================== AUTHENTIC GNOME ADWAITA (LIBADWAITA) CSS ==================== */
static void apply_gnome_css(HikmahControl *hc) {
    bool dk = hc->dark_theme;
    GtkSettings *gs = gtk_settings_get_default();
    if (gs) g_object_set(G_OBJECT(gs), "gtk-application-prefer-dark-theme", dk ? TRUE : FALSE, NULL);

    const char *win_bg   = dk ? "#242424" : "#fafafa";
    const char *side_bg  = dk ? "#2d2d2d" : "#ebebeb";
    const char *card_bg  = dk ? "#333333" : "#ffffff";
    const char *btn_bg   = dk ? "#3f3f3f" : "#eaeaea";
    const char *btn_hov  = dk ? "#4b4b4b" : "#dcdcdc";
    const char *bdr      = dk ? "rgba(255,255,255,0.09)" : "rgba(0,0,0,0.09)";
    const char *fg       = dk ? "#ffffff" : "#242424";
    const char *fg_sub   = dk ? "#a8a8a8" : "#5e5e5e";
    const char *accent   = "#3584e4";

    gchar *css = g_strdup_printf(
        "#hikmah-control-win { background-color: %s; color: %s; background-image: none; }\n"
        "#hikmah-control-win button { background-image: none; text-shadow: none; -gtk-icon-shadow: none; outline: none; }\n"
        "#hc-header { background-color: %s; border-bottom: 1px solid %s; color: %s; background-image: none; box-shadow: none; }\n"
        "#hc-sidebar-wrap { background-color: %s; border-right: 1px solid %s; }\n"
        "#hc-sidebar { background-color: transparent; padding: 6px; }\n"
        "#hc-sidebar row { border-radius: 8px; padding: 8px 10px; margin: 2px 0; color: %s; }\n"
        "#hc-sidebar row:hover { background-color: %s; }\n"
        "#hc-sidebar row:selected { background-color: %s; color: #ffffff; font-weight: 600; }\n"
        ".hc-page-title { font-size: 20px; font-weight: 700; color: %s; margin-bottom: 4px; }\n"
        ".hc-group-title { font-size: 12px; font-weight: 700; color: %s; margin-top: 8px; margin-bottom: 4px; }\n"
        ".hc-card { background-color: %s; border: 1px solid %s; border-radius: 12px; padding: 12px 14px; }\n"
        ".hc-row-title { font-size: 13px; font-weight: 600; color: %s; }\n"
        ".hc-row-sub { font-size: 11px; color: %s; }\n"
        ".hc-sep { background-color: %s; min-height: 1px; margin: 8px 0; }\n"
        ".hc-pill-btn { padding: 7px 14px; border-radius: 8px; background-color: %s; border: 1px solid %s; color: %s; font-weight: 600; box-shadow: none; }\n"
        ".hc-pill-btn:hover { background-color: %s; }\n"
        ".hc-pill-btn.suggested { background-color: %s; border-color: %s; color: #ffffff; }\n"
        ".hc-theme-card { padding: 14px 16px; border-radius: 12px; background-color: %s; border: 2px solid %s; color: %s; font-weight: 700; box-shadow: none; }\n"
        ".hc-theme-card.selected { border-color: %s; background-color: %s; }\n"
        ".hc-about-title { font-size: 22px; font-weight: 800; color: %s; }\n",
        win_bg, fg,
        side_bg, bdr, fg,
        side_bg, bdr,
        fg, btn_bg, accent,
        fg, fg_sub,
        card_bg, bdr,
        fg, fg_sub,
        bdr,
        btn_bg, bdr, fg, btn_hov,
        accent, accent,
        btn_bg, bdr, fg,
        accent, dk ? "#2a3b52" : "#dbeafe",
        fg
    );

    if (!hc->css_provider) {
        hc->css_provider = gtk_css_provider_new();
        GdkScreen *scr = gdk_screen_get_default();
        if (scr) {
            gtk_style_context_add_provider_for_screen(
                scr, GTK_STYLE_PROVIDER(hc->css_provider), GTK_STYLE_PROVIDER_PRIORITY_APPLICATION
            );
        }
    }
    gtk_css_provider_load_from_data(hc->css_provider, css, -1, NULL);
    g_free(css);

    if (hc->dark_card_btn && hc->light_card_btn) {
        GtkStyleContext *dsc = gtk_widget_get_style_context(hc->dark_card_btn);
        GtkStyleContext *lsc = gtk_widget_get_style_context(hc->light_card_btn);
        if (hc->dark_theme) {
            gtk_style_context_add_class(dsc, "selected");
            gtk_style_context_remove_class(lsc, "selected");
        } else {
            gtk_style_context_remove_class(dsc, "selected");
            gtk_style_context_add_class(lsc, "selected");
        }
    }
}

/* ==================== UI HELPERS ==================== */
static GtkWidget *make_group_title(const char *txt) {
    GtkWidget *l = gtk_label_new(txt);
    gtk_label_set_xalign(GTK_LABEL(l), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(l), "hc-group-title");
    return l;
}

static GtkWidget *make_card(void) {
    GtkWidget *b = gtk_box_new(GTK_ORIENTATION_VERTICAL, 6);
    gtk_style_context_add_class(gtk_widget_get_style_context(b), "hc-card");
    return b;
}

static GtkWidget *make_row_text(const char *title, const char *sub) {
    GtkWidget *col = gtk_box_new(GTK_ORIENTATION_VERTICAL, 2);
    GtkWidget *t = gtk_label_new(title);
    gtk_label_set_xalign(GTK_LABEL(t), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(t), "hc-row-title");
    gtk_box_pack_start(GTK_BOX(col), t, FALSE, FALSE, 0);
    if (sub && sub[0]) {
        GtkWidget *s = gtk_label_new(sub);
        gtk_label_set_xalign(GTK_LABEL(s), 0.0f);
        gtk_label_set_line_wrap(GTK_LABEL(s), TRUE);
        gtk_style_context_add_class(gtk_widget_get_style_context(s), "hc-row-sub");
        gtk_box_pack_start(GTK_BOX(col), s, FALSE, FALSE, 0);
    }
    return col;
}

static GtkWidget *make_switch_row(const char *title, const char *sub, bool active, GCallback cb, gpointer data) {
    GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 12);
    gtk_box_pack_start(GTK_BOX(row), make_row_text(title, sub), TRUE, TRUE, 0);
    GtkWidget *sw = gtk_switch_new();
    gtk_switch_set_active(GTK_SWITCH(sw), active ? TRUE : FALSE);
    gtk_widget_set_valign(sw, GTK_ALIGN_CENTER);
    g_signal_connect(sw, "state-set", cb, data);
    gtk_box_pack_end(GTK_BOX(row), sw, FALSE, FALSE, 0);
    return row;
}

static void add_card_sep(GtkWidget *card) {
    GtkWidget *sep = gtk_separator_new(GTK_ORIENTATION_HORIZONTAL);
    gtk_style_context_add_class(gtk_widget_get_style_context(sep), "hc-sep");
    gtk_box_pack_start(GTK_BOX(card), sep, FALSE, FALSE, 0);
}

static GtkWidget *wrap_page_scroll(const char *page_title, GtkWidget **out_inner) {
    GtkWidget *sc = gtk_scrolled_window_new(NULL, NULL);
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(sc), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);
    GtkWidget *inner = gtk_box_new(GTK_ORIENTATION_VERTICAL, 10);
    gtk_container_set_border_width(GTK_CONTAINER(inner), 22);
    gtk_container_add(GTK_CONTAINER(sc), inner);

    GtkWidget *hdr = gtk_label_new(page_title);
    gtk_label_set_xalign(GTK_LABEL(hdr), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(hdr), "hc-page-title");
    gtk_box_pack_start(GTK_BOX(inner), hdr, FALSE, FALSE, 0);

    *out_inner = inner;
    return sc;
}

/* ==================== PAGE 1: APPEARANCE & WALLPAPER ==================== */
static void on_theme_dark(GtkWidget *b, gpointer data) {
    (void)b;
    HikmahControl *hc = (HikmahControl *)data;
    hc->dark_theme = true;
    save_and_sync_shell(hc);
    apply_gnome_css(hc);
}

static void on_theme_light(GtkWidget *b, gpointer data) {
    (void)b;
    HikmahControl *hc = (HikmahControl *)data;
    hc->dark_theme = false;
    save_and_sync_shell(hc);
    apply_gnome_css(hc);
}

static void on_swatch_click(GtkWidget *b, gpointer data) {
    HikmahControl *hc = (HikmahControl *)data;
    const char *hex = (const char *)g_object_get_data(G_OBJECT(b), "hex");
    if (!hex) return;
    if (strcmp(hex, "auto") == 0) hc->use_custom_color = false;
    else {
        hc->use_custom_color = true;
        snprintf(hc->custom_color, sizeof(hc->custom_color), "%.15s", hex);
    }
    save_and_sync_shell(hc);
}

static void on_color_set(GtkColorChooser *cc, gpointer data) {
    HikmahControl *hc = (HikmahControl *)data;
    GdkRGBA c;
    gtk_color_chooser_get_rgba(cc, &c);
    hc->use_custom_color = true;
    snprintf(hc->custom_color, sizeof(hc->custom_color), "#%02x%02x%02x",
             (int)(c.red * 255.0 + 0.5), (int)(c.green * 255.0 + 0.5), (int)(c.blue * 255.0 + 0.5));
    save_and_sync_shell(hc);
}

static void apply_wallpaper_path(HikmahControl *hc, const char *img_path) {
    if (!img_path || !img_path[0]) return;
    gchar *q = g_shell_quote(img_path);
    gchar *cmd = g_strdup_printf(
        "OUT=$(xrandr 2>/dev/null | awk '/ connected/{print $1; exit}'); "
        "for m in \"monitor${OUT}\" monitorVirtual-1 monitor0; do "
        "  xfconf-query -c xfce4-desktop -p \"/backdrop/screen0/$m/workspace0/image-style\" -n -t int -s 5 2>/dev/null || true; "
        "  xfconf-query -c xfce4-desktop -p \"/backdrop/screen0/$m/workspace0/last-image\" -n -t string -s %s 2>/dev/null || true; "
        "done; xfdesktop --reload 2>/dev/null || true", q);
    spawn_bg(cmd);
    g_free(cmd);
    g_free(q);
    if (hc->wall_lbl) gtk_label_set_text(GTK_LABEL(hc->wall_lbl), img_path);
}

static void on_pick_wallpaper(GtkWidget *b, gpointer data) {
    (void)b;
    HikmahControl *hc = (HikmahControl *)data;
    GtkWidget *dlg = gtk_file_chooser_dialog_new(
        "Choose Wallpaper Image", GTK_WINDOW(hc->win), GTK_FILE_CHOOSER_ACTION_OPEN,
        "Cancel", GTK_RESPONSE_CANCEL, "Apply", GTK_RESPONSE_ACCEPT, NULL);
    if (gtk_dialog_run(GTK_DIALOG(dlg)) == GTK_RESPONSE_ACCEPT) {
        gchar *fname = gtk_file_chooser_get_filename(GTK_FILE_CHOOSER(dlg));
        if (fname) {
            apply_wallpaper_path(hc, fname);
            g_free(fname);
        }
    }
    gtk_widget_destroy(dlg);
}

static void on_reset_wallpaper(GtkWidget *b, gpointer data) {
    (void)b;
    apply_wallpaper_path((HikmahControl *)data, "/usr/share/hikmah/wallpapers/hikmah-dark.png");
}

static GtkWidget *build_appearance_page(HikmahControl *hc) {
    GtkWidget *inner = NULL;
    GtkWidget *page = wrap_page_scroll("Appearance", &inner);

    gtk_box_pack_start(GTK_BOX(inner), make_group_title("Style"), FALSE, FALSE, 0);
    GtkWidget *card1 = make_card();
    GtkWidget *trow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    hc->dark_card_btn  = gtk_button_new_with_label("Dark (GNOME Adwaita)");
    hc->light_card_btn = gtk_button_new_with_label("Light (GNOME Adwaita)");
    gtk_style_context_add_class(gtk_widget_get_style_context(hc->dark_card_btn),  "hc-theme-card");
    gtk_style_context_add_class(gtk_widget_get_style_context(hc->light_card_btn), "hc-theme-card");
    g_signal_connect(hc->dark_card_btn,  "clicked", G_CALLBACK(on_theme_dark),  hc);
    g_signal_connect(hc->light_card_btn, "clicked", G_CALLBACK(on_theme_light), hc);
    gtk_box_pack_start(GTK_BOX(trow), hc->dark_card_btn,  TRUE, TRUE, 0);
    gtk_box_pack_start(GTK_BOX(trow), hc->light_card_btn, TRUE, TRUE, 0);
    gtk_box_pack_start(GTK_BOX(card1), trow, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), card1, FALSE, FALSE, 0);

    gtk_box_pack_start(GTK_BOX(inner), make_group_title("Taskbar & Start Menu Accent Color"), FALSE, FALSE, 0);
    GtkWidget *card2 = make_card();
    GtkWidget *srow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
    const char *presets[6][2] = {
        { "Auto",     "auto"    },
        { "Adwaita",  "#242424" },
        { "Slate",    "#161b22" },
        { "Ocean",    "#0f2942" },
        { "Emerald",  "#112b26" },
        { "Frost",    "#e4ebf4" }
    };
    for (int i = 0; i < 6; i++) {
        GtkWidget *sb = gtk_button_new_with_label(presets[i][0]);
        gtk_style_context_add_class(gtk_widget_get_style_context(sb), "hc-pill-btn");
        g_object_set_data(G_OBJECT(sb), "hex", (gpointer)presets[i][1]);
        g_signal_connect(sb, "clicked", G_CALLBACK(on_swatch_click), hc);
        gtk_box_pack_start(GTK_BOX(srow), sb, TRUE, TRUE, 0);
    }
    gtk_box_pack_start(GTK_BOX(card2), srow, FALSE, FALSE, 0);
    add_card_sep(card2);

    GtkWidget *crow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    gtk_box_pack_start(GTK_BOX(crow), make_row_text("Custom Shell Color", "Applies live to Taskbar, Start Menu & Popups"), TRUE, TRUE, 0);
    GdkRGBA init_c = { 0.14, 0.14, 0.14, 1.0 };
    gdk_rgba_parse(&init_c, hc->custom_color);
    GtkWidget *cbtn = gtk_color_button_new_with_rgba(&init_c);
    g_signal_connect(cbtn, "color-set", G_CALLBACK(on_color_set), hc);
    gtk_box_pack_end(GTK_BOX(crow), cbtn, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(card2), crow, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), card2, FALSE, FALSE, 0);

    gtk_box_pack_start(GTK_BOX(inner), make_group_title("Background Wallpaper"), FALSE, FALSE, 0);
    GtkWidget *card3 = make_card();
    GtkWidget *wrow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    hc->wall_lbl = gtk_label_new("/usr/share/hikmah/wallpapers/hikmah-dark.png");
    gtk_label_set_xalign(GTK_LABEL(hc->wall_lbl), 0.0f);
    gtk_label_set_ellipsize(GTK_LABEL(hc->wall_lbl), PANGO_ELLIPSIZE_END);
    gtk_style_context_add_class(gtk_widget_get_style_context(hc->wall_lbl), "hc-row-sub");
    GtkWidget *wb = gtk_button_new_with_label("Choose Image...");
    GtkWidget *wr = gtk_button_new_with_label("Default");
    gtk_style_context_add_class(gtk_widget_get_style_context(wb), "hc-pill-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(wr), "hc-pill-btn");
    g_signal_connect(wb, "clicked", G_CALLBACK(on_pick_wallpaper), hc);
    g_signal_connect(wr, "clicked", G_CALLBACK(on_reset_wallpaper), hc);
    gtk_box_pack_start(GTK_BOX(wrow), hc->wall_lbl, TRUE, TRUE, 0);
    gtk_box_pack_end(GTK_BOX(wrow), wb, FALSE, FALSE, 0);
    gtk_box_pack_end(GTK_BOX(wrow), wr, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(card3), wrow, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), card3, FALSE, FALSE, 0);

    return page;
}

/* ==================== PAGE 2: TASKBAR & STATUS TRAY (<) ==================== */
static gboolean on_sw_lock(GtkSwitch *s, gboolean st, gpointer d) { (void)s; HikmahControl *hc = d; hc->locked = st; save_and_sync_shell(hc); return FALSE; }
static gboolean on_sw_peek(GtkSwitch *s, gboolean st, gpointer d) { (void)s; HikmahControl *hc = d; hc->enable_hover_peek = st; save_and_sync_shell(hc); return FALSE; }
static gboolean on_sw_dnd(GtkSwitch *s, gboolean st, gpointer d)  { (void)s; HikmahControl *hc = d; hc->dnd_enabled = st; save_and_sync_shell(hc); return FALSE; }
static gboolean on_sw_tnet(GtkSwitch *s, gboolean st, gpointer d) { (void)s; HikmahControl *hc = d; hc->tray_show_net = st; save_and_sync_shell(hc); return FALSE; }
static gboolean on_sw_tvol(GtkSwitch *s, gboolean st, gpointer d) { (void)s; HikmahControl *hc = d; hc->tray_show_vol = st; save_and_sync_shell(hc); return FALSE; }
static gboolean on_sw_tpwr(GtkSwitch *s, gboolean st, gpointer d) { (void)s; HikmahControl *hc = d; hc->tray_show_pwr = st; save_and_sync_shell(hc); return FALSE; }
static gboolean on_sw_tset(GtkSwitch *s, gboolean st, gpointer d) { (void)s; HikmahControl *hc = d; hc->tray_show_settings = st; save_and_sync_shell(hc); return FALSE; }
static gboolean on_sw_tmrk(GtkSwitch *s, gboolean st, gpointer d) { (void)s; HikmahControl *hc = d; hc->tray_show_markaz = st; save_and_sync_shell(hc); return FALSE; }

static GtkWidget *build_taskbar_page(HikmahControl *hc) {
    GtkWidget *inner = NULL;
    GtkWidget *page = wrap_page_scroll("Taskbar & Status Tray", &inner);

    gtk_box_pack_start(GTK_BOX(inner), make_group_title("Taskbar Behavior"), FALSE, FALSE, 0);
    GtkWidget *card1 = make_card();
    gtk_box_pack_start(GTK_BOX(card1), make_switch_row("Lock Taskbar", "Disable live drag-to-reorder on taskbar icons", hc->locked, G_CALLBACK(on_sw_lock), hc), FALSE, FALSE, 0);
    add_card_sep(card1);
    gtk_box_pack_start(GTK_BOX(card1), make_switch_row("Peek Desktop on Hover", "Hover over the far-right strip to preview desktop", hc->enable_hover_peek, G_CALLBACK(on_sw_peek), hc), FALSE, FALSE, 0);
    add_card_sep(card1);
    gtk_box_pack_start(GTK_BOX(card1), make_switch_row("Do Not Disturb", "Mute notification badge in the clock tray", hc->dnd_enabled, G_CALLBACK(on_sw_dnd), hc), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), card1, FALSE, FALSE, 0);

    gtk_box_pack_start(GTK_BOX(inner), make_group_title("Hidden Status Tray (< Arrow Box — Auto 1x1 to 5x5)"), FALSE, FALSE, 0);
    GtkWidget *card2 = make_card();
    gtk_box_pack_start(GTK_BOX(card2), make_switch_row("Network Indicator", "Live wired/wireless connection icon inside < tray", hc->tray_show_net, G_CALLBACK(on_sw_tnet), hc), FALSE, FALSE, 0);
    add_card_sep(card2);
    gtk_box_pack_start(GTK_BOX(card2), make_switch_row("Audio / Volume Icon", "Quick sound status tile inside < tray", hc->tray_show_vol, G_CALLBACK(on_sw_tvol), hc), FALSE, FALSE, 0);
    add_card_sep(card2);
    gtk_box_pack_start(GTK_BOX(card2), make_switch_row("Power / Battery Icon", "Quick power menu tile inside < tray", hc->tray_show_pwr, G_CALLBACK(on_sw_tpwr), hc), FALSE, FALSE, 0);
    add_card_sep(card2);
    gtk_box_pack_start(GTK_BOX(card2), make_switch_row("Settings Shortcut Icon", "Open Hikmah Control directly from < tray", hc->tray_show_settings, G_CALLBACK(on_sw_tset), hc), FALSE, FALSE, 0);
    add_card_sep(card2);
    gtk_box_pack_start(GTK_BOX(card2), make_switch_row("Markaz Terminal Icon", "Quick terminal launcher tile inside < tray", hc->tray_show_markaz, G_CALLBACK(on_sw_tmrk), hc), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), card2, FALSE, FALSE, 0);

    return page;
}

/* ==================== PAGE 3: DISPLAYS (xrandr) ==================== */
static void on_apply_res(GtkWidget *b, gpointer data) {
    (void)b;
    HikmahControl *hc = (HikmahControl *)data;
    gchar *mode = gtk_combo_box_text_get_active_text(GTK_COMBO_BOX_TEXT(hc->res_combo));
    if (mode && mode[0]) {
        gchar *cmd = g_strdup_printf(
            "OUT=$(xrandr 2>/dev/null | awk '/ connected/{print $1; exit}'); "
            "xrandr --output \"$OUT\" --mode %s 2>/dev/null || xrandr -s %s 2>/dev/null || true",
            mode, mode);
        spawn_bg(cmd);
        g_free(cmd);
    }
    g_free(mode);
}

static GtkWidget *build_displays_page(HikmahControl *hc) {
    GtkWidget *inner = NULL;
    GtkWidget *page = wrap_page_scroll("Displays", &inner);

    gtk_box_pack_start(GTK_BOX(inner), make_group_title("Resolution"), FALSE, FALSE, 0);
    GtkWidget *card = make_card();
    GtkWidget *rrow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    gtk_box_pack_start(GTK_BOX(rrow), make_row_text("Screen Resolution", "Taskbar auto-rescales cleanly when changed"), TRUE, TRUE, 0);

    hc->res_combo = gtk_combo_box_text_new();
    const char *modes[6] = { "1280x720", "1366x768", "1600x900", "1920x1080", "1024x768", "800x600" };
    for (int i = 0; i < 6; i++) gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(hc->res_combo), modes[i]);
    gtk_combo_box_set_active(GTK_COMBO_BOX(hc->res_combo), 0);

    GtkWidget *abtn = gtk_button_new_with_label("Apply");
    gtk_style_context_add_class(gtk_widget_get_style_context(abtn), "hc-pill-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(abtn), "suggested");
    g_signal_connect(abtn, "clicked", G_CALLBACK(on_apply_res), hc);

    gtk_box_pack_end(GTK_BOX(rrow), abtn, FALSE, FALSE, 0);
    gtk_box_pack_end(GTK_BOX(rrow), hc->res_combo, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(card), rrow, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), card, FALSE, FALSE, 0);

    return page;
}

/* ==================== PAGE 4: NETWORK ==================== */
static void refresh_network_info(HikmahControl *hc) {
    char ipbuf[128], stbuf[64];
    run_cmd_capture("ip -4 -o addr show scope global 2>/dev/null | awk '{print $2 \": \" $4}' | head -n 1", ipbuf, sizeof(ipbuf));
    if (ipbuf[0]) {
        snprintf(stbuf, sizeof(stbuf), "Connected");
    } else {
        snprintf(stbuf, sizeof(stbuf), "Offline / No IPv4");
        snprintf(ipbuf, sizeof(ipbuf), "No active interface address");
    }
    if (hc->net_status_lbl) gtk_label_set_text(GTK_LABEL(hc->net_status_lbl), stbuf);
    if (hc->net_ip_lbl) gtk_label_set_text(GTK_LABEL(hc->net_ip_lbl), ipbuf);
}

static void on_net_refresh(GtkWidget *b, gpointer d) { (void)b; refresh_network_info((HikmahControl *)d); }
static void on_net_dhcp(GtkWidget *b, gpointer d) {
    (void)b;
    spawn_bg("/usr/bin/markaz -T 'Network DHCP Renew' -e 'sudo dhclient -v eth0; ip -4 addr; echo \"Press Enter...\"; read'");
    refresh_network_info((HikmahControl *)d);
}
static void on_net_ping(GtkWidget *b, gpointer d) {
    (void)b; (void)d;
    spawn_bg("/usr/bin/markaz -T 'Internet Test' -e 'ping -c 4 1.1.1.1; echo \"Press Enter...\"; read'");
}

static GtkWidget *build_network_page(HikmahControl *hc) {
    GtkWidget *inner = NULL;
    GtkWidget *page = wrap_page_scroll("Network", &inner);

    gtk_box_pack_start(GTK_BOX(inner), make_group_title("Wired Connection"), FALSE, FALSE, 0);
    GtkWidget *card = make_card();

    GtkWidget *r1 = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    gtk_box_pack_start(GTK_BOX(r1), make_row_text("Status", "Live Linux network interface state"), TRUE, TRUE, 0);
    hc->net_status_lbl = gtk_label_new("Checking...");
    gtk_style_context_add_class(gtk_widget_get_style_context(hc->net_status_lbl), "hc-row-title");
    gtk_box_pack_end(GTK_BOX(r1), hc->net_status_lbl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(card), r1, FALSE, FALSE, 0);
    add_card_sep(card);

    GtkWidget *r2 = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    gtk_box_pack_start(GTK_BOX(r2), make_row_text("IPv4 Address", NULL), TRUE, TRUE, 0);
    hc->net_ip_lbl = gtk_label_new("...");
    gtk_style_context_add_class(gtk_widget_get_style_context(hc->net_ip_lbl), "hc-row-sub");
    gtk_box_pack_end(GTK_BOX(r2), hc->net_ip_lbl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(card), r2, FALSE, FALSE, 0);
    add_card_sep(card);

    GtkWidget *brow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    GtkWidget *b_ref  = gtk_button_new_with_label("Refresh");
    GtkWidget *b_dhcp = gtk_button_new_with_label("Renew DHCP");
    GtkWidget *b_ping = gtk_button_new_with_label("Test Internet");
    gtk_style_context_add_class(gtk_widget_get_style_context(b_ref),  "hc-pill-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(b_dhcp), "hc-pill-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(b_ping), "hc-pill-btn");
    g_signal_connect(b_ref,  "clicked", G_CALLBACK(on_net_refresh), hc);
    g_signal_connect(b_dhcp, "clicked", G_CALLBACK(on_net_dhcp),    hc);
    g_signal_connect(b_ping, "clicked", G_CALLBACK(on_net_ping),    hc);
    gtk_box_pack_start(GTK_BOX(brow), b_ref,  FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(brow), b_dhcp, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(brow), b_ping, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(card), brow, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), card, FALSE, FALSE, 0);

    refresh_network_info(hc);
    return page;
}

/* ==================== PAGE 5: USERS ==================== */
static void on_change_pw(GtkWidget *b, gpointer d) {
    (void)b; (void)d;
    spawn_bg("/usr/bin/markaz -T 'Change Password' -e 'passwd; echo \"Press Enter...\"; read'");
}
static void on_add_user(GtkWidget *b, gpointer d) {
    (void)b; (void)d;
    spawn_bg("/usr/bin/markaz -T 'Add Private User' -e 'echo \"New user home will be locked chmod 700 automatically.\"; read -p \"Username: \" u; sudo adduser \"$u\"; echo \"Press Enter...\"; read'");
}

static GtkWidget *build_users_page(HikmahControl *hc) {
    GtkWidget *inner = NULL;
    GtkWidget *page = wrap_page_scroll("Users", &inner);

    gtk_box_pack_start(GTK_BOX(inner), make_group_title("Current Account"), FALSE, FALSE, 0);
    GtkWidget *card = make_card();
    char sub[640];
    snprintf(sub, sizeof(sub), "Home: %s  •  Privacy: Strict Private (chmod 700)", hc->home_dir);
    gtk_box_pack_start(GTK_BOX(card), make_row_text(hc->user_name, sub), FALSE, FALSE, 0);
    add_card_sep(card);

    GtkWidget *brow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    GtkWidget *bpw = gtk_button_new_with_label("Change Password");
    GtkWidget *badd = gtk_button_new_with_label("Add Private User");
    gtk_style_context_add_class(gtk_widget_get_style_context(bpw),  "hc-pill-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(badd), "hc-pill-btn");
    g_signal_connect(bpw,  "clicked", G_CALLBACK(on_change_pw), hc);
    g_signal_connect(badd, "clicked", G_CALLBACK(on_add_user),  hc);
    gtk_box_pack_start(GTK_BOX(brow), bpw,  FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(brow), badd, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(card), brow, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), card, FALSE, FALSE, 0);

    return page;
}

/* ==================== PAGE 6: DATE & TIME ==================== */
static gboolean update_dt_cb(gpointer data) {
    HikmahControl *hc = (HikmahControl *)data;
    if (!hc->time_live_lbl) return G_SOURCE_CONTINUE;
    time_t now = time(NULL);
    struct tm *tm = localtime(&now);
    if (tm) {
        char buf[96];
        strftime(buf, sizeof(buf), "%A, %d %B %Y  •  %I:%M:%S %p", tm);
        gtk_label_set_text(GTK_LABEL(hc->time_live_lbl), buf);
    }
    return G_SOURCE_CONTINUE;
}

static void on_apply_tz(GtkWidget *b, gpointer data) {
    (void)b;
    HikmahControl *hc = (HikmahControl *)data;
    gchar *tz = gtk_combo_box_text_get_active_text(GTK_COMBO_BOX_TEXT(hc->tz_combo));
    if (tz && tz[0]) {
        gchar *q = g_shell_quote(tz);
        gchar *cmd = g_strdup_printf(
            "/usr/bin/markaz -T 'Apply Timezone' -e 'sudo ln -sf /usr/share/zoneinfo/%s /etc/localtime && echo %s | sudo tee /etc/timezone >/dev/null && echo \"Timezone updated!\" && sleep 1'",
            tz, q);
        spawn_bg(cmd);
        g_free(cmd);
        g_free(q);
    }
    g_free(tz);
}

static GtkWidget *build_datetime_page(HikmahControl *hc) {
    GtkWidget *inner = NULL;
    GtkWidget *page = wrap_page_scroll("Date & Time", &inner);

    GtkWidget *card = make_card();
    hc->time_live_lbl = gtk_label_new("...");
    gtk_label_set_xalign(GTK_LABEL(hc->time_live_lbl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(hc->time_live_lbl), "hc-row-title");
    gtk_box_pack_start(GTK_BOX(card), hc->time_live_lbl, FALSE, FALSE, 0);
    add_card_sep(card);

    GtkWidget *tzrow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    gtk_box_pack_start(GTK_BOX(tzrow), make_row_text("Time Zone", "Default: Asia/Kolkata (IST)"), TRUE, TRUE, 0);
    hc->tz_combo = gtk_combo_box_text_new();
    const char *tzs[6] = { "Asia/Kolkata", "Asia/Dubai", "Asia/Riyadh", "UTC", "Europe/London", "America/New_York" };
    for (int i = 0; i < 6; i++) gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(hc->tz_combo), tzs[i]);
    gtk_combo_box_set_active(GTK_COMBO_BOX(hc->tz_combo), 0);

    GtkWidget *ab = gtk_button_new_with_label("Apply");
    gtk_style_context_add_class(gtk_widget_get_style_context(ab), "hc-pill-btn");
    g_signal_connect(ab, "clicked", G_CALLBACK(on_apply_tz), hc);

    gtk_box_pack_end(GTK_BOX(tzrow), ab, FALSE, FALSE, 0);
    gtk_box_pack_end(GTK_BOX(tzrow), hc->tz_combo, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(card), tzrow, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), card, FALSE, FALSE, 0);

    update_dt_cb(hc);
    g_timeout_add_seconds(1, update_dt_cb, hc);
    return page;
}

/* ==================== PAGE 7: ABOUT HIKMAH OS ==================== */
static void add_about_row(GtkWidget *card, const char *k, const char *v, bool sep) {
    if (sep) add_card_sep(card);
    GtkWidget *r = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 12);
    GtkWidget *kl = gtk_label_new(k);
    gtk_label_set_xalign(GTK_LABEL(kl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(kl), "hc-row-title");
    GtkWidget *vl = gtk_label_new(v);
    gtk_label_set_xalign(GTK_LABEL(vl), 1.0f);
    gtk_label_set_ellipsize(GTK_LABEL(vl), PANGO_ELLIPSIZE_END);
    gtk_style_context_add_class(gtk_widget_get_style_context(vl), "hc-row-sub");
    gtk_box_pack_start(GTK_BOX(r), kl, FALSE, FALSE, 0);
    gtk_box_pack_end(GTK_BOX(r), vl, TRUE, TRUE, 0);
    gtk_box_pack_start(GTK_BOX(card), r, FALSE, FALSE, 0);
}

static GtkWidget *build_about_page(HikmahControl *hc) {
    (void)hc;
    GtkWidget *inner = NULL;
    GtkWidget *page = wrap_page_scroll("About", &inner);

    GtkWidget *top = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 14);
    if (access(START_ICON_PATH, R_OK) == 0) {
        GdkPixbuf *pb = gdk_pixbuf_new_from_file_at_scale(START_ICON_PATH, 54, 54, TRUE, NULL);
        if (pb) {
            gtk_box_pack_start(GTK_BOX(top), gtk_image_new_from_pixbuf(pb), FALSE, FALSE, 0);
            g_object_unref(pb);
        }
    }
    GtkWidget *tcol = gtk_box_new(GTK_ORIENTATION_VERTICAL, 2);
    gtk_widget_set_valign(tcol, GTK_ALIGN_CENTER);
    GtkWidget *t1 = gtk_label_new("Hikmah OS 2.0 (Zahida)");
    gtk_label_set_xalign(GTK_LABEL(t1), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(t1), "hc-about-title");
    GtkWidget *t2 = gtk_label_new("Clean X11 Desktop • Hikmah Shell 2.5");
    gtk_label_set_xalign(GTK_LABEL(t2), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(t2), "hc-row-sub");
    gtk_box_pack_start(GTK_BOX(tcol), t1, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(tcol), t2, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(top), tcol, TRUE, TRUE, 0);
    gtk_box_pack_start(GTK_BOX(inner), top, FALSE, FALSE, 4);

    struct utsname uts;
    memset(&uts, 0, sizeof(uts));
    uname(&uts);
    char cpu[160], ram[64];
    run_cmd_capture("awk -F: '/model name/{gsub(/^ +/,\"\",$2); print $2; exit}' /proc/cpuinfo", cpu, sizeof(cpu));
    run_cmd_capture("free -h | awk '/Mem:/{print $2}'", ram, sizeof(ram));

    GtkWidget *card = make_card();
    add_about_row(card, "Device Name",      uts.nodename[0] ? uts.nodename : "hikmah", false);
    add_about_row(card, "OS Name",          "Hikmah OS 2.0 (Zahida)", true);
    add_about_row(card, "Kernel",           uts.release[0] ? uts.release : "Linux", true);
    add_about_row(card, "Processor",        cpu[0] ? cpu : "x86_64", true);
    add_about_row(card, "Memory",           ram[0] ? ram : "2 GiB", true);
    add_about_row(card, "Windowing System", "X11 (Xorg + xfwm4 Compositor)", true);
    add_about_row(card, "App Store",        "github.com/cobragolem-tech/hikmahstore", true);
    gtk_box_pack_start(GTK_BOX(inner), card, FALSE, FALSE, 0);

    return page;
}

/* ==================== SIDEBAR NAVIGATION & MAIN ==================== */
static void on_sidebar_selected(GtkListBox *lb, GtkListBoxRow *row, gpointer data) {
    (void)lb;
    HikmahControl *hc = (HikmahControl *)data;
    if (!row) return;
    const char *pg = (const char *)g_object_get_data(G_OBJECT(row), "page-id");
    if (pg) gtk_stack_set_visible_child_name(GTK_STACK(hc->stack), pg);
}

static void add_nav_row(HikmahControl *hc, const char *page_id, const char *icon_name, const char *label) {
    GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    GtkWidget *ic  = gtk_image_new_from_icon_name(icon_name, GTK_ICON_SIZE_MENU);
    gtk_image_set_pixel_size(GTK_IMAGE(ic), 18);
    GtkWidget *lbl = gtk_label_new(label);
    gtk_label_set_xalign(GTK_LABEL(lbl), 0.0f);
    gtk_box_pack_start(GTK_BOX(row), ic, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(row), lbl, TRUE, TRUE, 0);

    gtk_container_add(GTK_CONTAINER(hc->sidebar), row);
    GList *children = gtk_container_get_children(GTK_CONTAINER(hc->sidebar));
    GList *last = g_list_last(children);
    if (last && last->data) {
        g_object_set_data_full(G_OBJECT(last->data), "page-id", g_strdup(page_id), g_free);
    }
    g_list_free(children);
}

int main(int argc, char **argv) {
    gtk_init(&argc, &argv);

    HikmahControl hc;
    memset(&hc, 0, sizeof(hc));
    const char *un = g_get_user_name();
    const char *hd = g_get_home_dir();
    snprintf(hc.user_name, sizeof(hc.user_name), "%s", (un && un[0]) ? un : "admin");
    snprintf(hc.home_dir,  sizeof(hc.home_dir),  "%s", (hd && hd[0]) ? hd : "/home/admin");

    load_config(&hc);

    hc.win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_widget_set_name(hc.win, "hikmah-control-win");
    gtk_window_set_title(GTK_WINDOW(hc.win), "Settings");
    gtk_window_set_default_size(GTK_WINDOW(hc.win), 820, 540);
    gtk_window_set_icon_name(GTK_WINDOW(hc.win), "preferences-system");
    g_signal_connect(hc.win, "destroy", G_CALLBACK(gtk_main_quit), NULL);

    /* GNOME-style HeaderBar */
    GtkWidget *hb = gtk_header_bar_new();
    gtk_widget_set_name(hb, "hc-header");
    gtk_header_bar_set_title(GTK_HEADER_BAR(hb), "Settings");
    gtk_header_bar_set_subtitle(GTK_HEADER_BAR(hb), "Hikmah OS 2.0 (Zahida)");
    gtk_header_bar_set_show_close_button(GTK_HEADER_BAR(hb), TRUE);
    gtk_window_set_titlebar(GTK_WINDOW(hc.win), hb);

    GtkWidget *split = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
    gtk_container_add(GTK_CONTAINER(hc.win), split);

    /* Left GNOME Sidebar */
    GtkWidget *side_wrap = gtk_scrolled_window_new(NULL, NULL);
    gtk_widget_set_name(side_wrap, "hc-sidebar-wrap");
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(side_wrap), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);
    gtk_widget_set_size_request(side_wrap, 212, -1);

    hc.sidebar = gtk_list_box_new();
    gtk_widget_set_name(hc.sidebar, "hc-sidebar");
    g_signal_connect(hc.sidebar, "row-selected", G_CALLBACK(on_sidebar_selected), &hc);
    gtk_container_add(GTK_CONTAINER(side_wrap), hc.sidebar);
    gtk_box_pack_start(GTK_BOX(split), side_wrap, FALSE, FALSE, 0);

    /* Right Content Stack */
    hc.stack = gtk_stack_new();
    gtk_stack_set_transition_type(GTK_STACK(hc.stack), GTK_STACK_TRANSITION_TYPE_CROSSFADE);
    gtk_stack_set_transition_duration(GTK_STACK(hc.stack), 120);
    gtk_box_pack_start(GTK_BOX(split), hc.stack, TRUE, TRUE, 0);

    add_nav_row(&hc, "appearance", "preferences-desktop-theme",     "Appearance");
    add_nav_row(&hc, "taskbar",    "preferences-desktop",           "Taskbar & Tray");
    add_nav_row(&hc, "displays",   "video-display",                 "Displays");
    add_nav_row(&hc, "network",    "network-wired",                 "Network");
    add_nav_row(&hc, "users",      "system-users",                  "Users");
    add_nav_row(&hc, "datetime",   "preferences-system-time",       "Date & Time");
    add_nav_row(&hc, "about",      "help-about",                    "About");

    gtk_stack_add_named(GTK_STACK(hc.stack), build_appearance_page(&hc), "appearance");
    gtk_stack_add_named(GTK_STACK(hc.stack), build_taskbar_page(&hc),    "taskbar");
    gtk_stack_add_named(GTK_STACK(hc.stack), build_displays_page(&hc),   "displays");
    gtk_stack_add_named(GTK_STACK(hc.stack), build_network_page(&hc),    "network");
    gtk_stack_add_named(GTK_STACK(hc.stack), build_users_page(&hc),      "users");
    gtk_stack_add_named(GTK_STACK(hc.stack), build_datetime_page(&hc),   "datetime");
    gtk_stack_add_named(GTK_STACK(hc.stack), build_about_page(&hc),      "about");

    apply_gnome_css(&hc);

    /* Select requested page if passed as CLI arg (e.g. hikmah-control taskbar) */
    int init_row = 0;
    if (argc > 1) {
        const char *arg = argv[1];
        if (strcasecmp(arg, "taskbar") == 0)       init_row = 1;
        else if (strcasecmp(arg, "displays") == 0) init_row = 2;
        else if (strcasecmp(arg, "network") == 0)  init_row = 3;
        else if (strcasecmp(arg, "users") == 0)    init_row = 4;
        else if (strcasecmp(arg, "datetime") == 0) init_row = 5;
        else if (strcasecmp(arg, "about") == 0)    init_row = 6;
    }
    GtkListBoxRow *r = gtk_list_box_get_row_at_index(GTK_LIST_BOX(hc.sidebar), init_row);
    if (r) gtk_list_box_select_row(GTK_LIST_BOX(hc.sidebar), r);

    gtk_widget_show_all(hc.win);
    gtk_main();
    return 0;
}
CTRL_C_EOF

cat << 'HDR_EOF' > "$SRC_TB_DIR/hikmah-taskbar.h"
#ifndef HIKMAH_TASKBAR_H
#define HIKMAH_TASKBAR_H

#define _GNU_SOURCE
#define WNCK_I_KNOW_THIS_IS_UNSTABLE

#include <gtk/gtk.h>
#include <gtk/gtkx.h>
#include <gdk/gdkx.h>
#include <gdk/gdkkeysyms.h>
#include <glib-unix.h>
#include <libwnck/libwnck.h>
#include <X11/Xlib.h>
#include <X11/Xatom.h>
#include <X11/keysym.h>
#include <X11/extensions/Xcomposite.h>

#include <ctype.h>
#include <dirent.h>
#include <math.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

#define START_ICON_PATH  "/usr/share/hikmah/icons/hikmah-start.png"
#define MARKAZ_ICON_PNG  "/usr/share/hikmah/icons/markaz.png"
#define MAX_APPS         160
#define MAX_PINS         48
#define MAX_GROUPS       64
#define MAX_GROUP_WINS   32
#define MAX_NOTIFS       24
#define MAX_RECENTS      32

typedef enum {
    SM_VIEW_DEFAULT = 0,
    SM_VIEW_ALL_AZ  = 1,
    SM_VIEW_AZ_GRID = 2,
    SM_VIEW_SEARCH  = 3
} StartViewMode;

typedef struct {
    char id[128];
    char name[128];
    char exec[512];
    char icon[128];
    char wm_class[128];
    char category[128];
    char desktop_path[512];
    bool is_settings;
} AppEntry;

typedef struct {
    char key[128];
    char display_name[128];
    char exec_cmd[512];
    char icon_name[128];
    bool pinned;
    WnckWindow *wins[MAX_GROUP_WINS];
    int win_count;
    bool has_active;
    bool all_minimized;
} TaskGroup;

typedef struct {
    guint32 id;
    char app_name[96];
    char summary[160];
    char body[320];
    char time_str[16];
} NotifItem;

typedef struct {
    char app_id[128];
    int count;
    long last_used;
} RecentEntry;

typedef struct {
    /* Screen & responsive metrics */
    int mon_x, mon_y, mon_w, mon_h;
    int bar_h;
    int actual_bar_h;
    int icon_px;
    bool has_xcomposite;

    /* Global Super key keycodes */
    KeyCode super_l_kc;
    KeyCode super_r_kc;

    /* Persistent settings (~/.config/hikmah/taskbar.conf) */
    bool dark_theme;
    bool use_custom_color;
    char custom_color[16];
    bool locked;
    bool enable_hover_peek;
    bool dnd_enabled;
    bool tray_show_net;
    bool tray_show_vol;
    bool tray_show_pwr;
    bool tray_show_settings;
    bool tray_show_markaz;

    /* Dynamic CSS provider */
    GtkCssProvider *css_provider;

    /* Taskbar widgets */
    GtkWidget *bar_win;
    GtkWidget *bar_root;
    GtkWidget *start_btn;
    GtkWidget *dock_box;
    GtkWidget *tray_box;
    GtkWidget *overflow_btn;
    GtkWidget *overflow_win;
    GtkWidget *overflow_box;
    GtkWidget *overflow_hdr_lbl;
    int overflow_start_idx;
    bool overflow_ctx_open;
    guint overflow_focus_hide_timer;
    gint64 last_overflow_close_us;
    gint64 overflow_opened_us;
    int ov_last_w, ov_last_h;
    GtkWidget *clk_time_lbl;
    GtkWidget *clk_date_lbl;
    GtkWidget *notif_badge_lbl;
    GtkWidget *peek_btn;
    guint peek_hover_timer;
    bool peek_hover_active;

    /* Live Direct-Slide Drag State (Taskbar only) */
    bool drag_pressed;
    bool drag_active;
    bool drag_just_finished;
    double drag_start_x;
    GtkWidget *drag_btn;
    char drag_key[128];

    /* Debounced Dock Rebuild */
    guint rebuild_idle_id;

    /* Live Hover Preview popup */
    GtkWidget *preview_win;
    GtkWidget *preview_box;
    char preview_group_key[128];
    guint preview_show_timer;
    guint preview_hide_timer;
    bool pointer_in_preview;
    bool pointer_in_dock_btn;
    char pending_hover_key[128];
    GtkWidget *pending_hover_btn;
    int prev_x, prev_y, prev_w, prev_h;

    /* Calendar + Notification Center flyout (GNOME Adwaita Popover) */
    GtkWidget *cal_win;
    GtkWidget *cal_weekday_lbl;
    GtkWidget *cal_big_time;
    GtkWidget *cal_big_date;
    GtkWidget *notif_list_box;
    GtkWidget *dnd_switch;
    gint64 last_cal_close_us;
    gint64 cal_opened_us;
    guint cal_focus_hide_timer;
    int cal_last_placed_w, cal_last_placed_h;

    /* Hidden Status Tray (< Arrow) -> Responsive 1x1..5x5 GNOME Popup Box */
    GtkWidget *tray_arrow_btn;
    GtkWidget *tray_popup_win;
    GtkWidget *tray_grid;
    GtkWidget *tray_scroll;
    gint64 last_tray_close_us;
    gint64 tray_opened_us;
    guint tray_focus_hide_timer;
    int tray_last_w, tray_last_h;
    Window xtray_clients[25];
    int xtray_count;
    Atom atom_tray_sel;
    Atom atom_tray_opcode;
    NotifItem notifs[MAX_NOTIFS];
    int notif_count;
    guint32 next_notif_id;
    guint dbus_owner_id;

    /* Taskbar Settings & User Profile dialogs */
    GtkWidget *settings_win;
    GtkWidget *set_dark_btn;
    GtkWidget *set_light_btn;
    GtkWidget *profile_win;

    /* Start Menu widgets (implemented in hikmah-startmenu.c) */
    GtkWidget *menu_win;
    GtkWidget *sm_scroll;
    GtkWidget *sm_list_box;
    GtkWidget *sm_search_entry;
    GtkWidget *sm_search_ph_lbl;
    GtkWidget *sm_all_btn;
    GtkWidget *sm_all_lbl;
    StartViewMode sm_view;
    bool sm_ctx_open;
    guint sm_focus_hide_timer;
    gint64 last_menu_close_us;
    int sm_last_placed_w, sm_last_placed_h;
    GtkWidget *az_letter_headers[27];

    /* Start Menu Full Keyboard Navigation (Tab Zones + Arrows + Enter) */
    int sm_kb_zone;         /* 0=Search, 1=AppList, 2=AllBtn, 3=RightPane, 4=ShutDown, 5=PowerArrow */
    GtkWidget *sm_rows[MAX_APPS];
    int sm_row_count;
    int sm_sel_idx;
    GtkWidget *sm_right_items[24];
    int sm_right_count;
    int sm_right_idx;
    GtkWidget *sm_sd_main_btn;
    GtkWidget *sm_sd_arr_btn;
    gint64 sm_opened_us;

    /* Start Menu Persistent Pins & Auto-Recent Apps */
    char sm_pins[MAX_PINS][128];
    int sm_pin_count;
    RecentEntry recents[MAX_RECENTS];
    int recent_count;

    /* Core Data */
    WnckScreen *wnck_screen;
    AppEntry apps[MAX_APPS];
    int app_count;

    char tb_pins[MAX_PINS][128];
    int tb_pin_count;

    char group_order[MAX_GROUPS][128];
    int group_order_count;
    TaskGroup groups[MAX_GROUPS];
    int group_count;

    char user_name[64];
    char home_dir[512];
} HikmahShell;

/* Shared utility & sync API (hikmah-taskbar.c) */
int hikmah_effective_bar_h(HikmahShell *sh);
void hikmah_ensure_config_dir(HikmahShell *sh);
void hikmah_spawn_detached(const char *cmd);
void hikmah_open_folder(const char *path);
GtkWidget *hikmah_make_icon(const char *icon_name, int px);
void hikmah_destroy_menu_deferred(GtkWidget *menu);
void hikmah_load_applications(HikmahShell *sh);
const AppEntry *hikmah_find_app_by_id(HikmahShell *sh, const char *id);
bool hikmah_is_taskbar_pinned(HikmahShell *sh, const char *key);
void hikmah_toggle_taskbar_pin(HikmahShell *sh, const char *key);
void hikmah_apply_theme_css(HikmahShell *sh);
void hikmah_save_config(HikmahShell *sh);
void hikmah_open_taskbar_settings(HikmahShell *sh);
void hikmah_open_user_profile(HikmahShell *sh);
void hikmah_hide_popups_except(HikmahShell *sh, const char *keep);
void hikmah_schedule_rebuild_dock(HikmahShell *sh);

/* Start Menu module API (hikmah-startmenu.c) */
void hikmah_startmenu_init(HikmahShell *sh);
void hikmah_startmenu_toggle(HikmahShell *sh);
void hikmah_startmenu_hide(HikmahShell *sh);
void hikmah_startmenu_record_launch(HikmahShell *sh, const char *app_id);

#endif /* HIKMAH_TASKBAR_H */
HDR_EOF

cat << 'SM_EOF' > "$SRC_TB_DIR/hikmah-startmenu.c"
/*
 * Hikmah Start Menu — 100% Mouse-Free Keyboard Navigation & Focus-Safe (Phase 4 Fix 3)
 */

#include "hikmah-taskbar.h"

enum {
    KB_ZONE_SEARCH      = 0,
    KB_ZONE_APPLIST     = 1,
    KB_ZONE_ALL_BTN     = 2,
    KB_ZONE_RIGHT_PANE  = 3,
    KB_ZONE_SHUTDOWN    = 4,
    KB_ZONE_POWER_ARROW = 5
};

static GtkTargetEntry SM_DND_TARGETS[] = {
    { (gchar *)"text/uri-list", 0, 0 }
};

static void render_sm_view(HikmahShell *sh);
static void sm_apply_kb_highlight(HikmahShell *sh);

/* ==================== PERSISTENT START PINS & TOP-4 RECENT ==================== */
static void save_sm_pins(HikmahShell *sh) {
    hikmah_ensure_config_dir(sh);
    char path[640];
    snprintf(path, sizeof(path), "%s/.config/hikmah/start-pins.conf", sh->home_dir);
    FILE *f = fopen(path, "w");
    if (!f) return;
    for (int i = 0; i < sh->sm_pin_count; i++) {
        if (sh->sm_pins[i][0]) fprintf(f, "%s\n", sh->sm_pins[i]);
    }
    fclose(f);
}

static void load_sm_pins(HikmahShell *sh) {
    sh->sm_pin_count = 0;
    char path[640];
    snprintf(path, sizeof(path), "%s/.config/hikmah/start-pins.conf", sh->home_dir);
    FILE *f = fopen(path, "r");
    if (!f) {
        snprintf(sh->sm_pins[sh->sm_pin_count++], 128, "thunar");
        snprintf(sh->sm_pins[sh->sm_pin_count++], 128, "markaz");
        save_sm_pins(sh);
        return;
    }
    char line[160];
    while (fgets(line, sizeof(line), f) && sh->sm_pin_count < MAX_PINS) {
        line[strcspn(line, "\r\n")] = 0;
        if (line[0] && line[0] != '#' && strcasecmp(line, "thunar-bulk-rename") != 0) {
            snprintf(sh->sm_pins[sh->sm_pin_count++], 128, "%.127s", line);
        }
    }
    fclose(f);
}

static bool is_start_pinned(HikmahShell *sh, const char *app_id) {
    if (!app_id || !app_id[0]) return false;
    for (int i = 0; i < sh->sm_pin_count; i++) {
        if (strcasecmp(sh->sm_pins[i], app_id) == 0) return true;
    }
    return false;
}

static void toggle_start_pin(HikmahShell *sh, const char *app_id) {
    if (!app_id || !app_id[0]) return;
    for (int i = 0; i < sh->sm_pin_count; i++) {
        if (strcasecmp(sh->sm_pins[i], app_id) == 0) {
            for (int j = i; j + 1 < sh->sm_pin_count; j++) strcpy(sh->sm_pins[j], sh->sm_pins[j + 1]);
            sh->sm_pin_count--;
            save_sm_pins(sh);
            render_sm_view(sh);
            return;
        }
    }
    if (sh->sm_pin_count < MAX_PINS) {
        snprintf(sh->sm_pins[sh->sm_pin_count++], 128, "%.127s", app_id);
        save_sm_pins(sh);
        render_sm_view(sh);
    }
}

static void save_recents(HikmahShell *sh) {
    hikmah_ensure_config_dir(sh);
    char path[640];
    snprintf(path, sizeof(path), "%s/.config/hikmah/recent-apps.conf", sh->home_dir);
    FILE *f = fopen(path, "w");
    if (!f) return;
    for (int i = 0; i < sh->recent_count; i++) {
        fprintf(f, "%s|%d|%ld\n", sh->recents[i].app_id, sh->recents[i].count, sh->recents[i].last_used);
    }
    fclose(f);
}

static void load_recents(HikmahShell *sh) {
    sh->recent_count = 0;
    char path[640];
    snprintf(path, sizeof(path), "%s/.config/hikmah/recent-apps.conf", sh->home_dir);
    FILE *f = fopen(path, "r");
    if (!f) return;
    char line[256];
    while (fgets(line, sizeof(line), f) && sh->recent_count < MAX_RECENTS) {
        line[strcspn(line, "\r\n")] = 0;
        char *p1 = strchr(line, '|');
        char *p2 = p1 ? strchr(p1 + 1, '|') : NULL;
        if (!p1 || !p2) continue;
        *p1 = 0;
        *p2 = 0;
        if (strcasecmp(line, "thunar-bulk-rename") == 0) continue;
        RecentEntry *r = &sh->recents[sh->recent_count++];
        snprintf(r->app_id, sizeof(r->app_id), "%.127s", line);
        r->count = atoi(p1 + 1);
        r->last_used = atol(p2 + 1);
    }
    fclose(f);
}

static int cmp_recents(const void *a, const void *b) {
    const RecentEntry *ra = (const RecentEntry *)a;
    const RecentEntry *rb = (const RecentEntry *)b;
    if (rb->count != ra->count) return rb->count - ra->count;
    if (rb->last_used > ra->last_used) return 1;
    if (rb->last_used < ra->last_used) return -1;
    return 0;
}

void hikmah_startmenu_record_launch(HikmahShell *sh, const char *app_id) {
    if (!app_id || !app_id[0]) return;
    long now = (long)time(NULL);
    for (int i = 0; i < sh->recent_count; i++) {
        if (strcasecmp(sh->recents[i].app_id, app_id) == 0) {
            sh->recents[i].count++;
            sh->recents[i].last_used = now;
            qsort(sh->recents, (size_t)sh->recent_count, sizeof(RecentEntry), cmp_recents);
            save_recents(sh);
            return;
        }
    }
    if (sh->recent_count >= MAX_RECENTS) sh->recent_count = MAX_RECENTS - 1;
    RecentEntry *r = &sh->recents[sh->recent_count++];
    snprintf(r->app_id, sizeof(r->app_id), "%.127s", app_id);
    r->count = 1;
    r->last_used = now;
    qsort(sh->recents, (size_t)sh->recent_count, sizeof(RecentEntry), cmp_recents);
    save_recents(sh);
}

/* ==================== PIXEL-FLUSH PLACEMENT & BULLETPROOF FOCUS ==================== */
static void place_start_menu_flush(HikmahShell *sh, int actual_h) {
    int bh = hikmah_effective_bar_h(sh);
    int mx = sh->mon_x;
    int my = sh->mon_y + sh->mon_h - bh - actual_h;
    if (my < sh->mon_y) my = sh->mon_y;
    gtk_window_move(GTK_WINDOW(sh->menu_win), mx, my);
}

static void on_sm_size_allocate(GtkWidget *w, GdkRectangle *alloc, gpointer data) {
    (void)w;
    HikmahShell *sh = (HikmahShell *)data;
    if (!gtk_widget_get_visible(sh->menu_win)) return;
    if (alloc->width != sh->sm_last_placed_w || alloc->height != sh->sm_last_placed_h) {
        sh->sm_last_placed_w = alloc->width;
        sh->sm_last_placed_h = alloc->height;
        place_start_menu_flush(sh, alloc->height);
    }
}

static void force_x11_focus_menu(HikmahShell *sh) {
    if (!sh->menu_win || !gtk_widget_get_visible(sh->menu_win)) return;
    gtk_window_present_with_time(GTK_WINDOW(sh->menu_win), GDK_CURRENT_TIME);
    GdkWindow *gw = gtk_widget_get_window(sh->menu_win);
    GdkDisplay *gdpy = gdk_display_get_default();
    if (gw && gdpy) {
        Display *xdpy = gdk_x11_display_get_xdisplay(gdpy);
        Window xid = gdk_x11_window_get_xid(gw);
        if (xdpy && xid) {
            gdk_x11_display_error_trap_push(gdpy);
            XSetInputFocus(xdpy, xid, RevertToParent, CurrentTime);
            XSync(xdpy, False);
            gdk_x11_display_error_trap_pop_ignored(gdpy);
        }
    }
    /* Keep entry unfocused on open so no blinking cursor steals the clean placeholder!
       Typing any letter/number immediately focuses entry and inserts that character. */
    gtk_window_set_focus(GTK_WINDOW(sh->menu_win), NULL);
}

static gboolean sm_post_show_place_idle(gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    if (sh->menu_win && gtk_widget_get_visible(sh->menu_win)) {
        int aw = 0, ah = 0;
        gtk_window_get_size(GTK_WINDOW(sh->menu_win), &aw, &ah);
        if (ah > 0) place_start_menu_flush(sh, ah);
        force_x11_focus_menu(sh);
    }
    return G_SOURCE_REMOVE;
}

void hikmah_startmenu_hide(HikmahShell *sh) {
    if (sh->sm_focus_hide_timer) {
        g_source_remove(sh->sm_focus_hide_timer);
        sh->sm_focus_hide_timer = 0;
    }
    sh->sm_ctx_open = false;
    sh->sm_last_placed_w = 0;
    sh->sm_last_placed_h = 0;
    if (sh->menu_win && gtk_widget_get_visible(sh->menu_win)) {
        gtk_widget_hide(sh->menu_win);
        sh->last_menu_close_us = g_get_monotonic_time();
    }
    if (sh->start_btn) {
        gtk_style_context_remove_class(gtk_widget_get_style_context(sh->start_btn), "active");
    }
}

/* ==================== UNIFIED KEYBOARD HIGHLIGHT ENGINE ==================== */
static void sm_clear_all_kb_highlights(HikmahShell *sh) {
    for (int i = 0; i < sh->sm_row_count; i++) {
        if (sh->sm_rows[i]) {
            gtk_style_context_remove_class(gtk_widget_get_style_context(sh->sm_rows[i]), "kb-selected");
        }
    }
    for (int i = 0; i < sh->sm_right_count; i++) {
        if (sh->sm_right_items[i]) {
            gtk_style_context_remove_class(gtk_widget_get_style_context(sh->sm_right_items[i]), "kb-selected");
        }
    }
    if (sh->sm_all_btn) {
        gtk_style_context_remove_class(gtk_widget_get_style_context(sh->sm_all_btn), "kb-selected");
    }
    if (sh->sm_sd_main_btn) {
        gtk_style_context_remove_class(gtk_widget_get_style_context(sh->sm_sd_main_btn), "kb-selected");
    }
    if (sh->sm_sd_arr_btn) {
        gtk_style_context_remove_class(gtk_widget_get_style_context(sh->sm_sd_arr_btn), "kb-selected");
    }
}

static void sm_scroll_row_into_view(HikmahShell *sh, GtkWidget *w) {
    if (!w || !sh->sm_scroll) return;
    GdkRectangle alloc;
    gtk_widget_get_allocation(w, &alloc);
    GtkAdjustment *vadj = gtk_scrolled_window_get_vadjustment(GTK_SCROLLED_WINDOW(sh->sm_scroll));
    if (vadj && alloc.height > 0) {
        gdouble cur  = gtk_adjustment_get_value(vadj);
        gdouble page = gtk_adjustment_get_page_size(vadj);
        if ((gdouble)alloc.y < cur) {
            gtk_adjustment_set_value(vadj, (gdouble)alloc.y);
        } else if ((gdouble)(alloc.y + alloc.height) > cur + page) {
            gtk_adjustment_set_value(vadj, (gdouble)(alloc.y + alloc.height) - page);
        }
    }
}

static void sm_apply_kb_highlight(HikmahShell *sh) {
    sm_clear_all_kb_highlights(sh);

    if (sh->sm_kb_zone == KB_ZONE_APPLIST) {
        if (sh->sm_row_count > 0) {
            if (sh->sm_sel_idx < 0 || sh->sm_sel_idx >= sh->sm_row_count) sh->sm_sel_idx = 0;
            GtkWidget *w = sh->sm_rows[sh->sm_sel_idx];
            if (w) {
                gtk_style_context_add_class(gtk_widget_get_style_context(w), "kb-selected");
                sm_scroll_row_into_view(sh, w);
            }
        }
    } else if (sh->sm_kb_zone == KB_ZONE_ALL_BTN && sh->sm_all_btn) {
        gtk_style_context_add_class(gtk_widget_get_style_context(sh->sm_all_btn), "kb-selected");
    } else if (sh->sm_kb_zone == KB_ZONE_RIGHT_PANE && sh->sm_right_count > 0) {
        if (sh->sm_right_idx < 0 || sh->sm_right_idx >= sh->sm_right_count) sh->sm_right_idx = 0;
        GtkWidget *w = sh->sm_right_items[sh->sm_right_idx];
        if (w) gtk_style_context_add_class(gtk_widget_get_style_context(w), "kb-selected");
    } else if (sh->sm_kb_zone == KB_ZONE_SHUTDOWN && sh->sm_sd_main_btn) {
        gtk_style_context_add_class(gtk_widget_get_style_context(sh->sm_sd_main_btn), "kb-selected");
    } else if (sh->sm_kb_zone == KB_ZONE_POWER_ARROW && sh->sm_sd_arr_btn) {
        gtk_style_context_add_class(gtk_widget_get_style_context(sh->sm_sd_arr_btn), "kb-selected");
    }
}

/* ==================== ADD TO DESKTOP & DRAG-TO-DESKTOP ==================== */
static void add_app_to_desktop(HikmahShell *sh, const char *app_id) {
    const AppEntry *a = hikmah_find_app_by_id(sh, app_id);
    if (!a || !a->desktop_path[0]) return;

    char dst[640];
    snprintf(dst, sizeof(dst), "%s/Desktop/%s.desktop", sh->home_dir, a->id);
    FILE *in = fopen(a->desktop_path, "rb");
    if (!in) return;
    FILE *out = fopen(dst, "wb");
    if (out) {
        char buf[4096];
        size_t n;
        while ((n = fread(buf, 1, sizeof(buf), in)) > 0) fwrite(buf, 1, n, out);
        fclose(out);
        chmod(dst, 0755);
    }
    fclose(in);
}

static void on_sm_drag_data_get(GtkWidget *w, GdkDragContext *ctx, GtkSelectionData *sel,
                                guint info, guint time_v, gpointer data) {
    (void)ctx; (void)info; (void)time_v; (void)data;
    const char *dpath = (const char *)g_object_get_data(G_OBJECT(w), "desktop-path");
    if (dpath && dpath[0]) {
        gchar *uri = g_filename_to_uri(dpath, NULL, NULL);
        if (uri) {
            gchar *uris[2] = { uri, NULL };
            gtk_selection_data_set_uris(sel, uris);
            g_free(uri);
        }
    }
}

/* ==================== APP ROW CLICK & STAY-OPEN RIGHT-CLICK MENU ==================== */
static void launch_app_entry(HikmahShell *sh, const char *app_id, const char *exec_cmd) {
    hikmah_startmenu_hide(sh);
    if (app_id && app_id[0]) hikmah_startmenu_record_launch(sh, app_id);
    if (exec_cmd && exec_cmd[0]) hikmah_spawn_detached(exec_cmd);
}

static void on_sm_app_click(GtkWidget *btn, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    const char *app_id   = (const char *)g_object_get_data(G_OBJECT(btn), "app-id");
    const char *exec_cmd = (const char *)g_object_get_data(G_OBJECT(btn), "app-exec");
    launch_app_entry(sh, app_id, exec_cmd);
}

static void on_sm_file_click(GtkWidget *btn, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    const char *fpath = (const char *)g_object_get_data(G_OBJECT(btn), "file-path");
    bool is_dir = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(btn), "file-isdir")) != 0;
    hikmah_startmenu_hide(sh);
    if (!fpath) return;
    if (is_dir) {
        hikmah_open_folder(fpath);
    } else {
        gchar *q = g_shell_quote(fpath);
        gchar *cmd = g_strdup_printf("xdg-open %s 2>/dev/null || /usr/bin/thunar %s", q, q);
        hikmah_spawn_detached(cmd);
        g_free(cmd);
        g_free(q);
    }
}

static void on_sm_ctx_deactivate(GtkWidget *menu, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    sh->sm_ctx_open = false;
    hikmah_destroy_menu_deferred(menu);
    if (sh->menu_win && gtk_widget_get_visible(sh->menu_win)) {
        force_x11_focus_menu(sh);
    }
}

static void on_sm_ctx_open(GtkWidget *mi, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    const char *app_id   = (const char *)g_object_get_data(G_OBJECT(mi), "app-id");
    const char *exec_cmd = (const char *)g_object_get_data(G_OBJECT(mi), "app-exec");
    launch_app_entry(sh, app_id, exec_cmd);
}

static void on_sm_ctx_open_root(GtkWidget *mi, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    const char *cmd = (const char *)g_object_get_data(G_OBJECT(mi), "root-cmd");
    hikmah_startmenu_hide(sh);
    if (cmd) hikmah_spawn_detached(cmd);
}

static void on_sm_ctx_pin_start(GtkWidget *mi, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    const char *app_id = (const char *)g_object_get_data(G_OBJECT(mi), "app-id");
    if (app_id) toggle_start_pin(sh, app_id);
}

static void on_sm_ctx_pin_tb(GtkWidget *mi, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    const char *app_id = (const char *)g_object_get_data(G_OBJECT(mi), "app-id");
    if (app_id) hikmah_toggle_taskbar_pin(sh, app_id);
}

static void on_sm_ctx_add_desk(GtkWidget *mi, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    const char *app_id = (const char *)g_object_get_data(G_OBJECT(mi), "app-id");
    if (app_id) add_app_to_desktop(sh, app_id);
}

static gboolean on_sm_app_rclick(GtkWidget *btn, GdkEventButton *ev, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    if (ev->button != 3) return FALSE;

    const char *app_id   = (const char *)g_object_get_data(G_OBJECT(btn), "app-id");
    const char *exec_cmd = (const char *)g_object_get_data(G_OBJECT(btn), "app-exec");
    if (!app_id) return FALSE;

    GtkWidget *menu = gtk_menu_new();

    GtkWidget *m_open = gtk_menu_item_new_with_label("Open");
    g_object_set_data_full(G_OBJECT(m_open), "app-id",   g_strdup(app_id), g_free);
    g_object_set_data_full(G_OBJECT(m_open), "app-exec", g_strdup(exec_cmd ? exec_cmd : ""), g_free);
    g_signal_connect(m_open, "activate", G_CALLBACK(on_sm_ctx_open), sh);
    gtk_menu_shell_append(GTK_MENU_SHELL(menu), m_open);

    if (strcasecmp(app_id, "markaz") == 0) {
        GtkWidget *m_root = gtk_menu_item_new_with_label("Open as Root");
        g_object_set_data_full(G_OBJECT(m_root), "root-cmd",
            g_strdup("/usr/bin/markaz -T 'Markaz (Root)' -e 'echo \"Enter root password:\"; exec su -'"), g_free);
        g_signal_connect(m_root, "activate", G_CALLBACK(on_sm_ctx_open_root), sh);
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), m_root);
    } else if (strcasecmp(app_id, "thunar") == 0) {
        GtkWidget *m_root = gtk_menu_item_new_with_label("Open as Root (/)");
        g_object_set_data_full(G_OBJECT(m_root), "root-cmd",
            g_strdup("/usr/bin/markaz -T 'Thunar Root Auth' -e 'sudo /usr/bin/thunar /'"), g_free);
        g_signal_connect(m_root, "activate", G_CALLBACK(on_sm_ctx_open_root), sh);
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), m_root);
    }

    gtk_menu_shell_append(GTK_MENU_SHELL(menu), gtk_separator_menu_item_new());

    bool sp = is_start_pinned(sh, app_id);
    GtkWidget *m_sp = gtk_menu_item_new_with_label(sp ? "Unpin from Start Menu" : "Pin to Start Menu");
    g_object_set_data_full(G_OBJECT(m_sp), "app-id", g_strdup(app_id), g_free);
    g_signal_connect(m_sp, "activate", G_CALLBACK(on_sm_ctx_pin_start), sh);
    gtk_menu_shell_append(GTK_MENU_SHELL(menu), m_sp);

    bool tp = hikmah_is_taskbar_pinned(sh, app_id);
    GtkWidget *m_tp = gtk_menu_item_new_with_label(tp ? "Unpin from Taskbar" : "Pin to Taskbar");
    g_object_set_data_full(G_OBJECT(m_tp), "app-id", g_strdup(app_id), g_free);
    g_signal_connect(m_tp, "activate", G_CALLBACK(on_sm_ctx_pin_tb), sh);
    gtk_menu_shell_append(GTK_MENU_SHELL(menu), m_tp);

    GtkWidget *m_dk = gtk_menu_item_new_with_label("Add to Desktop");
    g_object_set_data_full(G_OBJECT(m_dk), "app-id", g_strdup(app_id), g_free);
    g_signal_connect(m_dk, "activate", G_CALLBACK(on_sm_ctx_add_desk), sh);
    gtk_menu_shell_append(GTK_MENU_SHELL(menu), m_dk);

    sh->sm_ctx_open = true;
    g_signal_connect(menu, "deactivate", G_CALLBACK(on_sm_ctx_deactivate), sh);
    gtk_widget_show_all(menu);
    gtk_menu_popup_at_pointer(GTK_MENU(menu), (const GdkEvent *)ev);
    return TRUE;
}

static GtkWidget *make_app_row(HikmahShell *sh, const AppEntry *a) {
    GtkWidget *btn = gtk_button_new();
    gtk_button_set_relief(GTK_BUTTON(btn), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(btn, FALSE);
    gtk_style_context_add_class(gtk_widget_get_style_context(btn), "sm-prog-btn");

    GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 9);
    GtkWidget *ic  = hikmah_make_icon(a->icon, 22);
    GtkWidget *lbl = gtk_label_new(a->name);
    gtk_label_set_xalign(GTK_LABEL(lbl), 0.0f);
    gtk_label_set_ellipsize(GTK_LABEL(lbl), PANGO_ELLIPSIZE_END);
    gtk_box_pack_start(GTK_BOX(row), ic, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(row), lbl, TRUE, TRUE, 0);
    gtk_container_add(GTK_CONTAINER(btn), row);

    g_object_set_data_full(G_OBJECT(btn), "app-id",       g_strdup(a->id),           g_free);
    g_object_set_data_full(G_OBJECT(btn), "app-exec",     g_strdup(a->exec),         g_free);
    g_object_set_data_full(G_OBJECT(btn), "desktop-path", g_strdup(a->desktop_path), g_free);
    g_signal_connect(btn, "clicked",            G_CALLBACK(on_sm_app_click), sh);
    g_signal_connect(btn, "button-press-event", G_CALLBACK(on_sm_app_rclick), sh);

    if (a->desktop_path[0]) {
        gtk_drag_source_set(btn, GDK_BUTTON1_MASK, SM_DND_TARGETS, 1, GDK_ACTION_COPY);
        g_signal_connect(btn, "drag-data-get", G_CALLBACK(on_sm_drag_data_get), sh);
    }

    if (sh->sm_row_count < MAX_APPS) sh->sm_rows[sh->sm_row_count++] = btn;
    return btn;
}

/* ==================== A-Z ALPHABET JUMP GRID & UNIVERSAL FILE SEARCH ==================== */
typedef struct {
    HikmahShell *sh;
    int bucket;
} AzJumpCtx;

static gboolean scroll_to_bucket_idle(gpointer data) {
    AzJumpCtx *ctx = (AzJumpCtx *)data;
    HikmahShell *sh = ctx->sh;
    int b = ctx->bucket;
    if (b >= 0 && b < 27 && sh->az_letter_headers[b] && sh->sm_scroll) {
        GdkRectangle alloc;
        gtk_widget_get_allocation(sh->az_letter_headers[b], &alloc);
        GtkAdjustment *vadj = gtk_scrolled_window_get_vadjustment(GTK_SCROLLED_WINDOW(sh->sm_scroll));
        if (vadj) gtk_adjustment_set_value(vadj, (gdouble)alloc.y);
    }
    g_free(ctx);
    return G_SOURCE_REMOVE;
}

static void on_az_header_clicked(GtkWidget *btn, gpointer data) {
    (void)btn;
    HikmahShell *sh = (HikmahShell *)data;
    sh->sm_view = SM_VIEW_AZ_GRID;
    render_sm_view(sh);
}

static void on_az_grid_letter_clicked(GtkWidget *btn, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    int bucket = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(btn), "az-bucket"));
    sh->sm_view = SM_VIEW_ALL_AZ;
    render_sm_view(sh);
    AzJumpCtx *ctx = g_new0(AzJumpCtx, 1);
    ctx->sh = sh;
    ctx->bucket = bucket;
    g_idle_add(scroll_to_bucket_idle, ctx);
}

static int app_az_bucket(const char *name) {
    if (!name || !name[0]) return 0;
    unsigned char c = (unsigned char)toupper((unsigned char)name[0]);
    if (c >= 'A' && c <= 'Z') return (c - 'A') + 1;
    return 0;
}

typedef struct {
    char name[128];
    char path[640];
    bool is_dir;
} FileHit;

static void search_files_rec(const char *dir_path, const char *q, int depth,
                             FileHit *hits, int *hit_cnt, int max_hits) {
    if (depth > 3 || *hit_cnt >= max_hits) return;
    DIR *d = opendir(dir_path);
    if (!d) return;
    struct dirent *de;
    while ((de = readdir(d)) != NULL && *hit_cnt < max_hits) {
        if (de->d_name[0] == '.') continue;
        char full[640];
        snprintf(full, sizeof(full), "%s/%s", dir_path, de->d_name);
        struct stat st;
        if (lstat(full, &st) != 0) continue;
        bool is_dir = S_ISDIR(st.st_mode);
        if (strcasestr(de->d_name, q) != NULL) {
            FileHit *h = &hits[(*hit_cnt)++];
            snprintf(h->name, sizeof(h->name), "%.127s", de->d_name);
            snprintf(h->path, sizeof(h->path), "%.639s", full);
            h->is_dir = is_dir;
        }
        if (is_dir && depth < 3) search_files_rec(full, q, depth + 1, hits, hit_cnt, max_hits);
    }
    closedir(d);
}

static void clear_sm_list(HikmahShell *sh) {
    GList *ch = gtk_container_get_children(GTK_CONTAINER(sh->sm_list_box));
    for (GList *l = ch; l != NULL; l = l->next) gtk_widget_destroy(GTK_WIDGET(l->data));
    g_list_free(ch);
    memset(sh->az_letter_headers, 0, sizeof(sh->az_letter_headers));
    sh->sm_row_count = 0;
    sh->sm_sel_idx = -1;
}

static void add_section_lbl(HikmahShell *sh, const char *txt) {
    GtkWidget *lbl = gtk_label_new(txt);
    gtk_label_set_xalign(GTK_LABEL(lbl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(lbl), "sm-sec-hdr");
    gtk_box_pack_start(GTK_BOX(sh->sm_list_box), lbl, FALSE, FALSE, 1);
}

static void add_divider(HikmahShell *sh) {
    GtkWidget *sep = gtk_separator_new(GTK_ORIENTATION_HORIZONTAL);
    gtk_style_context_add_class(gtk_widget_get_style_context(sep), "sm-sep");
    gtk_box_pack_start(GTK_BOX(sh->sm_list_box), sep, FALSE, FALSE, 2);
}

static void render_sm_view(HikmahShell *sh) {
    clear_sm_list(sh);
    const char *q = sh->sm_search_entry ? gtk_entry_get_text(GTK_ENTRY(sh->sm_search_entry)) : "";

    if (q && q[0] != '\0') sh->sm_view = SM_VIEW_SEARCH;

    if (sh->sm_view == SM_VIEW_SEARCH) {
        gtk_label_set_text(GTK_LABEL(sh->sm_all_lbl), "◂  Clear Search");
        add_section_lbl(sh, "Programs");
        int pcnt = 0;
        for (int i = 0; i < sh->app_count; i++) {
            AppEntry *a = &sh->apps[i];
            if (strcasestr(a->name, q) || strcasestr(a->id, q)) {
                gtk_box_pack_start(GTK_BOX(sh->sm_list_box), make_app_row(sh, a), FALSE, FALSE, 0);
                pcnt++;
            }
        }
        if (pcnt == 0) {
            GtkWidget *np = gtk_label_new("No matching programs");
            gtk_label_set_xalign(GTK_LABEL(np), 0.0f);
            gtk_style_context_add_class(gtk_widget_get_style_context(np), "sm-muted");
            gtk_box_pack_start(GTK_BOX(sh->sm_list_box), np, FALSE, FALSE, 4);
        }

        add_divider(sh);
        add_section_lbl(sh, "Files");
        FileHit hits[12];
        int fcnt = 0;
        search_files_rec(sh->home_dir, q, 0, hits, &fcnt, 12);
        for (int i = 0; i < fcnt; i++) {
            GtkWidget *fbtn = gtk_button_new();
            gtk_button_set_relief(GTK_BUTTON(fbtn), GTK_RELIEF_NONE);
            gtk_widget_set_can_focus(fbtn, FALSE);
            gtk_style_context_add_class(gtk_widget_get_style_context(fbtn), "sm-prog-btn");
            gtk_widget_set_tooltip_text(fbtn, hits[i].path);

            GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 9);
            GtkWidget *ic  = hikmah_make_icon(hits[i].is_dir ? "folder" : "text-x-generic", 18);
            GtkWidget *lbl = gtk_label_new(hits[i].name);
            gtk_label_set_xalign(GTK_LABEL(lbl), 0.0f);
            gtk_label_set_ellipsize(GTK_LABEL(lbl), PANGO_ELLIPSIZE_END);
            gtk_box_pack_start(GTK_BOX(row), ic, FALSE, FALSE, 0);
            gtk_box_pack_start(GTK_BOX(row), lbl, TRUE, TRUE, 0);
            gtk_container_add(GTK_CONTAINER(fbtn), row);

            g_object_set_data_full(G_OBJECT(fbtn), "file-path", g_strdup(hits[i].path), g_free);
            g_object_set_data(G_OBJECT(fbtn), "file-isdir", GINT_TO_POINTER(hits[i].is_dir ? 1 : 0));
            g_signal_connect(fbtn, "clicked", G_CALLBACK(on_sm_file_click), sh);
            gtk_box_pack_start(GTK_BOX(sh->sm_list_box), fbtn, FALSE, FALSE, 0);
            if (sh->sm_row_count < MAX_APPS) sh->sm_rows[sh->sm_row_count++] = fbtn;
        }
        if (fcnt == 0) {
            GtkWidget *nf = gtk_label_new("No matching files");
            gtk_label_set_xalign(GTK_LABEL(nf), 0.0f);
            gtk_style_context_add_class(gtk_widget_get_style_context(nf), "sm-muted");
            gtk_box_pack_start(GTK_BOX(sh->sm_list_box), nf, FALSE, FALSE, 4);
        }
        if (sh->sm_row_count > 0) {
            sh->sm_kb_zone = KB_ZONE_APPLIST;
            sh->sm_sel_idx = 0;
        }
    } else if (sh->sm_view == SM_VIEW_AZ_GRID) {
        gtk_label_set_text(GTK_LABEL(sh->sm_all_lbl), "◂  Back to All Programs");
        bool present[27] = { false };
        for (int i = 0; i < sh->app_count; i++) {
            if (!sh->apps[i].is_settings) present[app_az_bucket(sh->apps[i].name)] = true;
        }

        GtkWidget *grid = gtk_grid_new();
        gtk_grid_set_row_spacing(GTK_GRID(grid), 4);
        gtk_grid_set_column_spacing(GTK_GRID(grid), 4);
        gtk_grid_set_column_homogeneous(GTK_GRID(grid), TRUE);
        gtk_container_set_border_width(GTK_CONTAINER(grid), 8);

        for (int b = 0; b < 27; b++) {
            char lbuf[2] = { (b == 0) ? '#' : (char)('A' + (b - 1)), 0 };
            GtkWidget *lbtn = gtk_button_new_with_label(lbuf);
            gtk_widget_set_can_focus(lbtn, FALSE);
            gtk_style_context_add_class(gtk_widget_get_style_context(lbtn), "az-tile");
            if (present[b]) {
                gtk_style_context_add_class(gtk_widget_get_style_context(lbtn), "active");
                g_object_set_data(G_OBJECT(lbtn), "az-bucket", GINT_TO_POINTER(b));
                g_signal_connect(lbtn, "clicked", G_CALLBACK(on_az_grid_letter_clicked), sh);
            } else {
                gtk_widget_set_sensitive(lbtn, FALSE);
            }
            gtk_grid_attach(GTK_GRID(grid), lbtn, b % 4, b / 4, 1, 1);
        }
        gtk_box_pack_start(GTK_BOX(sh->sm_list_box), grid, TRUE, TRUE, 4);
    } else if (sh->sm_view == SM_VIEW_ALL_AZ) {
        gtk_label_set_text(GTK_LABEL(sh->sm_all_lbl), "◂  Back");
        int last_bucket = -1;
        int total = 0;
        for (int i = 0; i < sh->app_count; i++) {
            AppEntry *a = &sh->apps[i];
            if (a->is_settings) continue;
            int b = app_az_bucket(a->name);
            if (b != last_bucket) {
                char lbuf[2] = { (b == 0) ? '#' : (char)('A' + (b - 1)), 0 };
                GtkWidget *hbtn = gtk_button_new_with_label(lbuf);
                gtk_button_set_relief(GTK_BUTTON(hbtn), GTK_RELIEF_NONE);
                gtk_widget_set_can_focus(hbtn, FALSE);
                gtk_widget_set_halign(hbtn, GTK_ALIGN_START);
                gtk_style_context_add_class(gtk_widget_get_style_context(hbtn), "az-hdr-btn");
                g_signal_connect(hbtn, "clicked", G_CALLBACK(on_az_header_clicked), sh);
                gtk_box_pack_start(GTK_BOX(sh->sm_list_box), hbtn, FALSE, FALSE, 2);
                sh->az_letter_headers[b] = hbtn;
                last_bucket = b;
            }
            gtk_box_pack_start(GTK_BOX(sh->sm_list_box), make_app_row(sh, a), FALSE, FALSE, 0);
            total++;
        }
        if (total == 0) {
            GtkWidget *none = gtk_label_new("No applications installed.");
            gtk_style_context_add_class(gtk_widget_get_style_context(none), "sm-muted");
            gtk_box_pack_start(GTK_BOX(sh->sm_list_box), none, FALSE, FALSE, 8);
        }
    } else {
        gtk_label_set_text(GTK_LABEL(sh->sm_all_lbl), "▸  All Programs");

        int rec_shown = 0;
        for (int i = 0; i < sh->recent_count && rec_shown < 4; i++) {
            const AppEntry *a = hikmah_find_app_by_id(sh, sh->recents[i].app_id);
            if (!a || a->is_settings) continue;
            if (rec_shown == 0) add_section_lbl(sh, "Recent");
            gtk_box_pack_start(GTK_BOX(sh->sm_list_box), make_app_row(sh, a), FALSE, FALSE, 0);
            rec_shown++;
        }
        if (rec_shown == 0) {
            add_section_lbl(sh, "Recent");
            for (int i = 0; i < sh->app_count && rec_shown < 4; i++) {
                if (sh->apps[i].is_settings) continue;
                gtk_box_pack_start(GTK_BOX(sh->sm_list_box), make_app_row(sh, &sh->apps[i]), FALSE, FALSE, 0);
                rec_shown++;
            }
        }

        add_divider(sh);
        add_section_lbl(sh, "Pinned");

        int p_shown = 0;
        for (int i = 0; i < sh->sm_pin_count; i++) {
            const AppEntry *a = hikmah_find_app_by_id(sh, sh->sm_pins[i]);
            if (!a) continue;
            gtk_box_pack_start(GTK_BOX(sh->sm_list_box), make_app_row(sh, a), FALSE, FALSE, 0);
            p_shown++;
        }
        if (p_shown == 0) {
            GtkWidget *np = gtk_label_new("Right-click any app to Pin here");
            gtk_label_set_xalign(GTK_LABEL(np), 0.0f);
            gtk_style_context_add_class(gtk_widget_get_style_context(np), "sm-muted");
            gtk_box_pack_start(GTK_BOX(sh->sm_list_box), np, FALSE, FALSE, 4);
        }
    }

    gtk_widget_show_all(sh->sm_list_box);
    sm_apply_kb_highlight(sh);
}

/* ==================== SEARCH, FULL TAB/ARROW NAVIGATION & SAFE DEACTIVATE ==================== */
static void sm_update_search_placeholder(HikmahShell *sh) {
    if (!sh->sm_search_ph_lbl || !sh->sm_search_entry) return;
    const char *q = gtk_entry_get_text(GTK_ENTRY(sh->sm_search_entry));
    if (q && q[0] != '\0') gtk_widget_hide(sh->sm_search_ph_lbl);
    else gtk_widget_show(sh->sm_search_ph_lbl);
}

static void on_sm_search_changed(GtkEntry *e, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    const char *q = gtk_entry_get_text(e);
    sm_update_search_placeholder(sh);
    if (q && q[0] != '\0') {
        sh->sm_view = SM_VIEW_SEARCH;
    } else {
        if (sh->sm_view == SM_VIEW_SEARCH) {
            sh->sm_view = SM_VIEW_DEFAULT;
            sh->sm_kb_zone = KB_ZONE_SEARCH;
        }
        /* Release cursor cleanly when emptied so placeholder shines without blinking bar */
        if (sh->menu_win) gtk_window_set_focus(GTK_WINDOW(sh->menu_win), NULL);
    }
    render_sm_view(sh);
}

static void on_sm_all_clicked(GtkWidget *b, gpointer data) {
    (void)b;
    HikmahShell *sh = (HikmahShell *)data;
    if (sh->sm_view == SM_VIEW_SEARCH) {
        gtk_entry_set_text(GTK_ENTRY(sh->sm_search_entry), "");
        sh->sm_view = SM_VIEW_DEFAULT;
    } else if (sh->sm_view == SM_VIEW_AZ_GRID) {
        sh->sm_view = SM_VIEW_ALL_AZ;
    } else if (sh->sm_view == SM_VIEW_ALL_AZ) {
        sh->sm_view = SM_VIEW_DEFAULT;
    } else {
        sh->sm_view = SM_VIEW_ALL_AZ;
    }
    sh->sm_kb_zone = KB_ZONE_APPLIST;
    sh->sm_sel_idx = 0;
    render_sm_view(sh);
    if (sh->menu_win) gtk_window_set_focus(GTK_WINDOW(sh->menu_win), NULL);
}

static void sm_activate_current_kb_item(HikmahShell *sh) {
    if (sh->sm_kb_zone == KB_ZONE_ALL_BTN && sh->sm_all_btn) {
        gtk_button_clicked(GTK_BUTTON(sh->sm_all_btn));
        return;
    }
    if (sh->sm_kb_zone == KB_ZONE_RIGHT_PANE && sh->sm_right_idx >= 0 && sh->sm_right_idx < sh->sm_right_count) {
        gtk_button_clicked(GTK_BUTTON(sh->sm_right_items[sh->sm_right_idx]));
        return;
    }
    if (sh->sm_kb_zone == KB_ZONE_SHUTDOWN && sh->sm_sd_main_btn) {
        gtk_button_clicked(GTK_BUTTON(sh->sm_sd_main_btn));
        return;
    }
    if (sh->sm_kb_zone == KB_ZONE_POWER_ARROW && sh->sm_sd_arr_btn) {
        gtk_button_clicked(GTK_BUTTON(sh->sm_sd_arr_btn));
        return;
    }
    if (sh->sm_row_count > 0) {
        int idx = (sh->sm_sel_idx >= 0 && sh->sm_sel_idx < sh->sm_row_count) ? sh->sm_sel_idx : 0;
        GtkWidget *row_w = sh->sm_rows[idx];
        if (row_w) {
            const char *exec_cmd = (const char *)g_object_get_data(G_OBJECT(row_w), "app-exec");
            if (exec_cmd && exec_cmd[0]) {
                const char *app_id = (const char *)g_object_get_data(G_OBJECT(row_w), "app-id");
                launch_app_entry(sh, app_id, exec_cmd);
                return;
            }
            const char *fpath = (const char *)g_object_get_data(G_OBJECT(row_w), "file-path");
            if (fpath && fpath[0]) {
                on_sm_file_click(row_w, sh);
                return;
            }
        }
    }
}

static gboolean on_sm_key_press(GtkWidget *w, GdkEventKey *ev, gpointer data) {
    (void)w;
    HikmahShell *sh = (HikmahShell *)data;

    if (ev->keyval == GDK_KEY_Super_L || ev->keyval == GDK_KEY_Super_R) {
        hikmah_startmenu_hide(sh);
        return TRUE;
    }

    if (ev->keyval == GDK_KEY_Escape) {
        const char *q = gtk_entry_get_text(GTK_ENTRY(sh->sm_search_entry));
        if ((q && q[0]) || sh->sm_view != SM_VIEW_DEFAULT) {
            gtk_entry_set_text(GTK_ENTRY(sh->sm_search_entry), "");
            sh->sm_view = SM_VIEW_DEFAULT;
            sh->sm_kb_zone = KB_ZONE_SEARCH;
            render_sm_view(sh);
            return TRUE;
        }
        hikmah_startmenu_hide(sh);
        return TRUE;
    }

    /* TAB / SHIFT+TAB: Cycle cleanly across ALL Start Menu zones! */
    if (ev->keyval == GDK_KEY_Tab || ev->keyval == GDK_KEY_ISO_Left_Tab) {
        bool rev = (ev->keyval == GDK_KEY_ISO_Left_Tab) || ((ev->state & GDK_SHIFT_MASK) != 0);
        int z = sh->sm_kb_zone;
        for (int tries = 0; tries < 6; tries++) {
            z = rev ? ((z + 5) % 6) : ((z + 1) % 6);
            if (z == KB_ZONE_APPLIST && sh->sm_row_count <= 0) continue;
            if (z == KB_ZONE_RIGHT_PANE && sh->sm_right_count <= 0) continue;
            break;
        }
        sh->sm_kb_zone = z;
        if (z == KB_ZONE_APPLIST && sh->sm_sel_idx < 0) sh->sm_sel_idx = 0;
        if (z == KB_ZONE_RIGHT_PANE && sh->sm_right_idx < 0) sh->sm_right_idx = 0;
        sm_apply_kb_highlight(sh);
        return TRUE;
    }

    /* UP / DOWN ARROWS: Smooth step navigation within Left Pane OR Right Pane */
    if (ev->keyval == GDK_KEY_Down) {
        if (sh->sm_kb_zone == KB_ZONE_SEARCH) {
            if (sh->sm_row_count > 0) { sh->sm_kb_zone = KB_ZONE_APPLIST; sh->sm_sel_idx = 0; }
            else { sh->sm_kb_zone = KB_ZONE_ALL_BTN; }
        } else if (sh->sm_kb_zone == KB_ZONE_APPLIST) {
            if (sh->sm_sel_idx + 1 < sh->sm_row_count) sh->sm_sel_idx++;
            else sh->sm_kb_zone = KB_ZONE_ALL_BTN;
        } else if (sh->sm_kb_zone == KB_ZONE_ALL_BTN) {
            if (sh->sm_row_count > 0) { sh->sm_kb_zone = KB_ZONE_APPLIST; sh->sm_sel_idx = 0; }
        } else if (sh->sm_kb_zone == KB_ZONE_RIGHT_PANE) {
            if (sh->sm_right_idx + 1 < sh->sm_right_count) sh->sm_right_idx++;
            else sh->sm_kb_zone = KB_ZONE_SHUTDOWN;
        } else if (sh->sm_kb_zone == KB_ZONE_SHUTDOWN || sh->sm_kb_zone == KB_ZONE_POWER_ARROW) {
            sh->sm_kb_zone = KB_ZONE_RIGHT_PANE;
            sh->sm_right_idx = 0;
        }
        sm_apply_kb_highlight(sh);
        return TRUE;
    }

    if (ev->keyval == GDK_KEY_Up) {
        if (sh->sm_kb_zone == KB_ZONE_SEARCH) {
            sh->sm_kb_zone = KB_ZONE_ALL_BTN;
        } else if (sh->sm_kb_zone == KB_ZONE_APPLIST) {
            if (sh->sm_sel_idx > 0) sh->sm_sel_idx--;
            else sh->sm_kb_zone = KB_ZONE_ALL_BTN;
        } else if (sh->sm_kb_zone == KB_ZONE_ALL_BTN) {
            if (sh->sm_row_count > 0) { sh->sm_kb_zone = KB_ZONE_APPLIST; sh->sm_sel_idx = sh->sm_row_count - 1; }
        } else if (sh->sm_kb_zone == KB_ZONE_RIGHT_PANE) {
            if (sh->sm_right_idx > 0) sh->sm_right_idx--;
            else sh->sm_kb_zone = KB_ZONE_SHUTDOWN;
        } else if (sh->sm_kb_zone == KB_ZONE_SHUTDOWN || sh->sm_kb_zone == KB_ZONE_POWER_ARROW) {
            sh->sm_kb_zone = KB_ZONE_RIGHT_PANE;
            sh->sm_right_idx = sh->sm_right_count - 1;
        }
        sm_apply_kb_highlight(sh);
        return TRUE;
    }

    /* LEFT / RIGHT ARROWS (when Search box is empty): Jump between Left Pane, Right Pane & Power Arrow */
    const char *cur_q = gtk_entry_get_text(GTK_ENTRY(sh->sm_search_entry));
    bool q_empty = (!cur_q || !cur_q[0]);
    if (q_empty && ev->keyval == GDK_KEY_Right) {
        if (sh->sm_kb_zone == KB_ZONE_SHUTDOWN) {
            sh->sm_kb_zone = KB_ZONE_POWER_ARROW;
        } else if (sh->sm_kb_zone != KB_ZONE_RIGHT_PANE && sh->sm_kb_zone != KB_ZONE_POWER_ARROW) {
            sh->sm_kb_zone = KB_ZONE_RIGHT_PANE;
            if (sh->sm_right_idx < 0) sh->sm_right_idx = 0;
        }
        sm_apply_kb_highlight(sh);
        return TRUE;
    }
    if (q_empty && ev->keyval == GDK_KEY_Left) {
        if (sh->sm_kb_zone == KB_ZONE_POWER_ARROW) {
            sh->sm_kb_zone = KB_ZONE_SHUTDOWN;
        } else if (sh->sm_kb_zone == KB_ZONE_RIGHT_PANE || sh->sm_kb_zone == KB_ZONE_SHUTDOWN) {
            if (sh->sm_row_count > 0) { sh->sm_kb_zone = KB_ZONE_APPLIST; if (sh->sm_sel_idx < 0) sh->sm_sel_idx = 0; }
            else sh->sm_kb_zone = KB_ZONE_ALL_BTN;
        }
        sm_apply_kb_highlight(sh);
        return TRUE;
    }

    if (ev->keyval == GDK_KEY_Return || ev->keyval == GDK_KEY_KP_Enter) {
        sm_activate_current_kb_item(sh);
        return TRUE;
    }

    if (!(ev->state & (GDK_CONTROL_MASK | GDK_MOD1_MASK)) &&
        ev->keyval >= 0x20 && ev->keyval <= 0x7e) {
        sh->sm_kb_zone = KB_ZONE_SEARCH;
        if (!gtk_widget_has_focus(sh->sm_search_entry)) {
            char ch_buf[2] = { (char)ev->keyval, 0 };
            const char *cur = gtk_entry_get_text(GTK_ENTRY(sh->sm_search_entry));
            gchar *next = g_strdup_printf("%s%s", cur ? cur : "", ch_buf);
            gtk_widget_grab_focus(sh->sm_search_entry);
            gtk_entry_set_text(GTK_ENTRY(sh->sm_search_entry), next);
            gtk_editable_set_position(GTK_EDITABLE(sh->sm_search_entry), -1);
            g_free(next);
            return TRUE;
        }
        return FALSE;
    }

    return FALSE;
}

static gboolean sm_check_inactive_cb(gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    sh->sm_focus_hide_timer = 0;
    if (sh->sm_ctx_open || !sh->menu_win || !gtk_widget_get_visible(sh->menu_win)) return G_SOURCE_REMOVE;
    if ((g_get_monotonic_time() - sh->sm_opened_us) < 300000) return G_SOURCE_REMOVE;

    if (!gtk_window_is_active(GTK_WINDOW(sh->menu_win)) &&
        !gtk_window_has_toplevel_focus(GTK_WINDOW(sh->menu_win))) {
        hikmah_startmenu_hide(sh);
    }
    return G_SOURCE_REMOVE;
}

static void on_sm_notify_is_active(GObject *obj, GParamSpec *pspec, gpointer data) {
    (void)obj; (void)pspec;
    HikmahShell *sh = (HikmahShell *)data;
    if (sh->sm_ctx_open || !gtk_widget_get_visible(sh->menu_win)) return;
    if (!gtk_window_is_active(GTK_WINDOW(sh->menu_win))) {
        if (sh->sm_focus_hide_timer) g_source_remove(sh->sm_focus_hide_timer);
        sh->sm_focus_hide_timer = g_timeout_add(110, sm_check_inactive_cb, sh);
    } else if (sh->sm_focus_hide_timer) {
        g_source_remove(sh->sm_focus_hide_timer);
        sh->sm_focus_hide_timer = 0;
    }
}

/* ==================== RIGHT PANE: USER, PLACES, SYSTEM & POWER ==================== */
static void on_sm_user_clicked(GtkWidget *b, gpointer data) {
    (void)b;
    HikmahShell *sh = (HikmahShell *)data;
    hikmah_startmenu_hide(sh);
    hikmah_spawn_detached("/usr/bin/hikmah-control users");
}

static void on_sm_place_clicked(GtkWidget *btn, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    const char *path = (const char *)g_object_get_data(G_OBJECT(btn), "place-path");
    const char *cmd  = (const char *)g_object_get_data(G_OBJECT(btn), "place-cmd");
    hikmah_startmenu_hide(sh);
    if (path) hikmah_open_folder(path);
    else if (cmd) hikmah_spawn_detached(cmd);
}

static void on_sm_settings_clicked(GtkWidget *btn, gpointer data) {
    (void)btn;
    HikmahShell *sh = (HikmahShell *)data;
    hikmah_startmenu_hide(sh);
    hikmah_spawn_detached("/usr/bin/hikmah-control");
}

static void on_sm_power_action(GtkWidget *w, gpointer data) {
    const char *act = (const char *)g_object_get_data(G_OBJECT(w), "pwr-act");
    HikmahShell *sh = (HikmahShell *)data;
    hikmah_startmenu_hide(sh);
    if (!act) return;
    char cmd[128];
    snprintf(cmd, sizeof(cmd), "/usr/bin/hikmah-power %s", act);
    hikmah_spawn_detached(cmd);
}

static void on_sm_power_arrow(GtkWidget *btn, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    GtkWidget *menu = gtk_menu_new();
    const char *items[7][2] = {
        { "Switch user", "logout"   },
        { "Log off",     "logout"   },
        { "Lock",        "lock"     },
        { "---",         NULL       },
        { "Restart",     "reboot"   },
        { "Sleep",       "sleep"    },
        { "Shut down",   "poweroff" }
    };
    for (int i = 0; i < 7; i++) {
        if (strcmp(items[i][0], "---") == 0) {
            gtk_menu_shell_append(GTK_MENU_SHELL(menu), gtk_separator_menu_item_new());
            continue;
        }
        GtkWidget *mi = gtk_menu_item_new_with_label(items[i][0]);
        g_object_set_data(G_OBJECT(mi), "pwr-act", (gpointer)items[i][1]);
        g_signal_connect(mi, "activate", G_CALLBACK(on_sm_power_action), sh);
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), mi);
    }
    sh->sm_ctx_open = true;
    g_signal_connect(menu, "deactivate", G_CALLBACK(on_sm_ctx_deactivate), sh);
    gtk_widget_show_all(menu);
    gtk_menu_popup_at_widget(GTK_MENU(menu), btn, GDK_GRAVITY_NORTH_WEST, GDK_GRAVITY_SOUTH_WEST, NULL);
}

static void register_right_item(HikmahShell *sh, GtkWidget *btn) {
    if (sh->sm_right_count < 24) sh->sm_right_items[sh->sm_right_count++] = btn;
}

static GtkWidget *make_place_btn(HikmahShell *sh, const char *label, const char *path, const char *cmd) {
    GtkWidget *btn = gtk_button_new();
    gtk_button_set_relief(GTK_BUTTON(btn), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(btn, FALSE);
    gtk_style_context_add_class(gtk_widget_get_style_context(btn), "sm-place-btn");
    GtkWidget *lbl = gtk_label_new(label);
    gtk_label_set_xalign(GTK_LABEL(lbl), 0.0f);
    gtk_container_add(GTK_CONTAINER(btn), lbl);
    if (path) g_object_set_data_full(G_OBJECT(btn), "place-path", g_strdup(path), g_free);
    if (cmd)  g_object_set_data_full(G_OBJECT(btn), "place-cmd",  g_strdup(cmd),  g_free);
    g_signal_connect(btn, "clicked", G_CALLBACK(on_sm_place_clicked), sh);
    register_right_item(sh, btn);
    return btn;
}

void hikmah_startmenu_init(HikmahShell *sh) {
    load_sm_pins(sh);
    load_recents(sh);
    sh->sm_right_count = 0;

    sh->menu_win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_widget_set_name(sh->menu_win, "hikmah-start-menu");
    gtk_window_set_decorated(GTK_WINDOW(sh->menu_win), FALSE);
    gtk_window_set_type_hint(GTK_WINDOW(sh->menu_win), GDK_WINDOW_TYPE_HINT_NORMAL);
    gtk_window_set_gravity(GTK_WINDOW(sh->menu_win), GDK_GRAVITY_NORTH_WEST);
    gtk_window_set_skip_taskbar_hint(GTK_WINDOW(sh->menu_win), TRUE);
    gtk_window_set_skip_pager_hint(GTK_WINDOW(sh->menu_win), TRUE);
    gtk_window_set_keep_above(GTK_WINDOW(sh->menu_win), TRUE);
    gtk_window_set_resizable(GTK_WINDOW(sh->menu_win), FALSE);
    gtk_window_stick(GTK_WINDOW(sh->menu_win));

    g_signal_connect(sh->menu_win, "notify::is-active", G_CALLBACK(on_sm_notify_is_active), sh);
    g_signal_connect(sh->menu_win, "key-press-event",   G_CALLBACK(on_sm_key_press), sh);
    g_signal_connect(sh->menu_win, "size-allocate",     G_CALLBACK(on_sm_size_allocate), sh);

    GtkWidget *outer = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    gtk_container_set_border_width(GTK_CONTAINER(outer), 7);
    gtk_container_add(GTK_CONTAINER(sh->menu_win), outer);

    /* ---- LEFT PANE ---- */
    GtkWidget *left = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    gtk_widget_set_name(left, "sm-left-pane");
    gtk_widget_set_size_request(left, 248, -1);
    gtk_box_pack_start(GTK_BOX(outer), left, TRUE, TRUE, 0);

    sh->sm_scroll = gtk_scrolled_window_new(NULL, NULL);
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(sh->sm_scroll), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);
    sh->sm_list_box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 1);
    gtk_container_add(GTK_CONTAINER(sh->sm_scroll), sh->sm_list_box);
    gtk_box_pack_start(GTK_BOX(left), sh->sm_scroll, TRUE, TRUE, 3);

    sh->sm_all_btn = gtk_button_new();
    gtk_button_set_relief(GTK_BUTTON(sh->sm_all_btn), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(sh->sm_all_btn, FALSE);
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->sm_all_btn), "sm-all-btn");
    sh->sm_all_lbl = gtk_label_new("▸  All Programs");
    gtk_label_set_xalign(GTK_LABEL(sh->sm_all_lbl), 0.0f);
    gtk_container_add(GTK_CONTAINER(sh->sm_all_btn), sh->sm_all_lbl);
    g_signal_connect(sh->sm_all_btn, "clicked", G_CALLBACK(on_sm_all_clicked), sh);
    gtk_box_pack_start(GTK_BOX(left), sh->sm_all_btn, FALSE, FALSE, 0);

    GtkWidget *srch_sep = gtk_separator_new(GTK_ORIENTATION_HORIZONTAL);
    gtk_style_context_add_class(gtk_widget_get_style_context(srch_sep), "sm-sep");
    gtk_box_pack_start(GTK_BOX(left), srch_sep, FALSE, FALSE, 0);

    GtkWidget *srch_wrap = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
    gtk_widget_set_name(srch_wrap, "sm-search-wrap");
    GtkWidget *srch_ov = gtk_overlay_new();
    sh->sm_search_entry = gtk_entry_new();
    gtk_widget_set_name(sh->sm_search_entry, "sm-search");
    g_signal_connect(sh->sm_search_entry, "changed",         G_CALLBACK(on_sm_search_changed), sh);
    g_signal_connect(sh->sm_search_entry, "key-press-event", G_CALLBACK(on_sm_key_press), sh);
    gtk_container_add(GTK_CONTAINER(srch_ov), sh->sm_search_entry);

    sh->sm_search_ph_lbl = gtk_label_new("Search programs and files...");
    gtk_widget_set_name(sh->sm_search_ph_lbl, "sm-search-ph");
    gtk_label_set_xalign(GTK_LABEL(sh->sm_search_ph_lbl), 0.0f);
    gtk_widget_set_halign(sh->sm_search_ph_lbl, GTK_ALIGN_START);
    gtk_widget_set_valign(sh->sm_search_ph_lbl, GTK_ALIGN_CENTER);
    gtk_overlay_add_overlay(GTK_OVERLAY(srch_ov), sh->sm_search_ph_lbl);
    gtk_overlay_set_overlay_pass_through(GTK_OVERLAY(srch_ov), sh->sm_search_ph_lbl, TRUE);

    gtk_box_pack_start(GTK_BOX(srch_wrap), srch_ov, TRUE, TRUE, 0);
    gtk_box_pack_start(GTK_BOX(left), srch_wrap, FALSE, FALSE, 0);

    /* ---- RIGHT PANE ---- */
    GtkWidget *right = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    gtk_widget_set_size_request(right, 166, -1);
    gtk_box_pack_end(GTK_BOX(outer), right, FALSE, FALSE, 0);

    GtkWidget *ubtn = gtk_button_new();
    gtk_button_set_relief(GTK_BUTTON(ubtn), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(ubtn, FALSE);
    gtk_style_context_add_class(gtk_widget_get_style_context(ubtn), "sm-user-btn");
    GtkWidget *ucard = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    char init_c[2] = { (char)toupper((unsigned char)sh->user_name[0]), 0 };
    GtkWidget *av = gtk_label_new(init_c);
    gtk_widget_set_name(av, "sm-user-avatar");
    GtkWidget *ucol = gtk_box_new(GTK_ORIENTATION_VERTICAL, 1);
    gtk_widget_set_valign(ucol, GTK_ALIGN_CENTER);
    GtkWidget *ulbl = gtk_label_new(sh->user_name);
    gtk_label_set_xalign(GTK_LABEL(ulbl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(ulbl), "sm-user-name");
    GtkWidget *usub = gtk_label_new("Hikmah OS 2.0");
    gtk_label_set_xalign(GTK_LABEL(usub), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(usub), "sm-user-sub");
    gtk_box_pack_start(GTK_BOX(ucol), ulbl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(ucol), usub, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(ucard), av, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(ucard), ucol, TRUE, TRUE, 0);
    gtk_container_add(GTK_CONTAINER(ubtn), ucard);
    g_signal_connect(ubtn, "clicked", G_CALLBACK(on_sm_user_clicked), sh);
    register_right_item(sh, ubtn);
    gtk_box_pack_start(GTK_BOX(right), ubtn, FALSE, FALSE, 1);

    GtkWidget *sep0 = gtk_separator_new(GTK_ORIENTATION_HORIZONTAL);
    gtk_style_context_add_class(gtk_widget_get_style_context(sep0), "sm-right-sep");
    gtk_box_pack_start(GTK_BOX(right), sep0, FALSE, FALSE, 2);

    char p_doc[600], p_pic[600], p_mus[600], p_dl[600], p_vid[600];
    snprintf(p_doc, sizeof(p_doc), "%s/Documents", sh->home_dir);
    snprintf(p_pic, sizeof(p_pic), "%s/Pictures",  sh->home_dir);
    snprintf(p_mus, sizeof(p_mus), "%s/Music",     sh->home_dir);
    snprintf(p_dl,  sizeof(p_dl),  "%s/Downloads", sh->home_dir);
    snprintf(p_vid, sizeof(p_vid), "%s/Videos",    sh->home_dir);

    gtk_box_pack_start(GTK_BOX(right), make_place_btn(sh, "Documents", p_doc, NULL), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(right), make_place_btn(sh, "Pictures",  p_pic, NULL), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(right), make_place_btn(sh, "Music",     p_mus, NULL), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(right), make_place_btn(sh, "Downloads", p_dl,  NULL), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(right), make_place_btn(sh, "Videos",    p_vid, NULL), FALSE, FALSE, 0);

    GtkWidget *sep1 = gtk_separator_new(GTK_ORIENTATION_HORIZONTAL);
    gtk_style_context_add_class(gtk_widget_get_style_context(sep1), "sm-right-sep");
    gtk_box_pack_start(GTK_BOX(right), sep1, FALSE, FALSE, 2);

    gtk_box_pack_start(GTK_BOX(right), make_place_btn(sh, "File Manager", NULL, "/usr/bin/thunar"), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(right), make_place_btn(sh, "Recycle Bin",  NULL, "/usr/bin/thunar trash:///"), FALSE, FALSE, 0);

    GtkWidget *set_btn = gtk_button_new();
    gtk_button_set_relief(GTK_BUTTON(set_btn), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(set_btn, FALSE);
    gtk_style_context_add_class(gtk_widget_get_style_context(set_btn), "sm-place-btn");
    GtkWidget *set_lbl = gtk_label_new("Settings");
    gtk_label_set_xalign(GTK_LABEL(set_lbl), 0.0f);
    gtk_container_add(GTK_CONTAINER(set_btn), set_lbl);
    g_signal_connect(set_btn, "clicked", G_CALLBACK(on_sm_settings_clicked), sh);
    register_right_item(sh, set_btn);
    gtk_box_pack_start(GTK_BOX(right), set_btn, FALSE, FALSE, 0);

    gtk_box_pack_start(GTK_BOX(right), make_place_btn(sh, "Devices & Printers", NULL, "xfdesktop-settings"), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(right), make_place_btn(sh, "Startup Apps",       NULL, "xfce4-session-settings"), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(right), make_place_btn(sh, "Help & Support",     NULL, "/usr/bin/markaz -T 'Hikmah Help' -e 'neofetch; echo \"Press Enter to close...\"; read'"), FALSE, FALSE, 0);

    GtkWidget *spacer = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    gtk_box_pack_start(GTK_BOX(right), spacer, TRUE, TRUE, 0);

    GtkWidget *sd_box = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
    sh->sm_sd_main_btn = gtk_button_new_with_label("Shut down");
    sh->sm_sd_arr_btn  = gtk_button_new_with_label("▸");
    gtk_widget_set_can_focus(sh->sm_sd_main_btn, FALSE);
    gtk_widget_set_can_focus(sh->sm_sd_arr_btn,  FALSE);
    gtk_widget_set_hexpand(sh->sm_sd_main_btn, TRUE);
    gtk_widget_set_size_request(sh->sm_sd_arr_btn, 26, 28);
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->sm_sd_main_btn), "sd-main");
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->sm_sd_arr_btn),  "sd-arrow");
    g_object_set_data(G_OBJECT(sh->sm_sd_main_btn), "pwr-act", (gpointer)"poweroff");
    g_signal_connect(sh->sm_sd_main_btn, "clicked", G_CALLBACK(on_sm_power_action), sh);
    g_signal_connect(sh->sm_sd_arr_btn,  "clicked", G_CALLBACK(on_sm_power_arrow),  sh);
    gtk_box_pack_start(GTK_BOX(sd_box), sh->sm_sd_main_btn, TRUE, TRUE, 0);
    gtk_box_pack_start(GTK_BOX(sd_box), sh->sm_sd_arr_btn,  FALSE, FALSE, 0);
    gtk_box_pack_end(GTK_BOX(right), sd_box, FALSE, FALSE, 0);
}

void hikmah_startmenu_toggle(HikmahShell *sh) {
    if (gtk_widget_get_visible(sh->menu_win)) {
        hikmah_startmenu_hide(sh);
        return;
    }
    if ((g_get_monotonic_time() - sh->last_menu_close_us) < 220000) return;

    hikmah_hide_popups_except(sh, "start");
    hikmah_load_applications(sh);
    load_sm_pins(sh);
    load_recents(sh);

    sh->sm_view = SM_VIEW_DEFAULT;
    sh->sm_kb_zone = KB_ZONE_SEARCH;
    sh->sm_sel_idx = -1;
    sh->sm_right_idx = 0;
    sh->sm_opened_us = g_get_monotonic_time();

    gtk_entry_set_text(GTK_ENTRY(sh->sm_search_entry), "");
    render_sm_view(sh);

    int bh = hikmah_effective_bar_h(sh);
    int mw = 436;
    int mh = 474;
    if (mh > sh->mon_h - bh - 12) mh = sh->mon_h - bh - 12;

    sh->sm_last_placed_w = 0;
    sh->sm_last_placed_h = 0;
    gtk_widget_set_size_request(sh->menu_win, mw, mh);
    gtk_window_resize(GTK_WINDOW(sh->menu_win), mw, mh);
    place_start_menu_flush(sh, mh);
    gtk_widget_show_all(sh->menu_win);
    sm_update_search_placeholder(sh);
    force_x11_focus_menu(sh);
    g_idle_add(sm_post_show_place_idle, sh);
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->start_btn), "active");
}
SM_EOF

cat << 'TB_EOF' > "$SRC_TB_DIR/hikmah-taskbar.c"
/*
 * Hikmah Docklike Taskbar — Phase 4 Fix 2:
 *   - Global X11 Super (Windows) key grab to toggle Start Menu from anywhere
 *   - REAL Live Window Thumbnails: walks XQueryTree to xfwm4 top-level composited
 *     frame -> XCompositeNameWindowPixmap -> XGetImage -> direct 24-bit RGB Pixbuf
 *     (zero blank/white Cairo alpha bugs; automatic fallback to direct client_xid!)
 *   - Zero hover-vanish & 100% reliable preview clicks:
 *       * Disables overlapping GTK tooltips on running dock buttons
 *       * Ignores GDK_NOTIFY_INFERIOR + checks live pointer bounds before hiding
 *       * Flush positioning above taskbar + crisp symmetric margins
 *       * Direct button-press-event activation with real X11 event timestamp
 */

#include "hikmah-taskbar.h"

static void hide_preview_popup(HikmahShell *sh);
static void hide_calendar_flyout(HikmahShell *sh);
static void hide_overflow_popup(HikmahShell *sh);
static void hide_tray_popup(HikmahShell *sh);
static void populate_tray_grid(HikmahShell *sh);
static void populate_overflow_popup(HikmahShell *sh);
static void rebuild_notif_list_ui(HikmahShell *sh);
static void hikmah_rebuild_dock_now(HikmahShell *sh);

/* ==================== HELPERS ==================== */
int hikmah_effective_bar_h(HikmahShell *sh) {
    if (sh->actual_bar_h >= 24 && sh->actual_bar_h <= 96) return sh->actual_bar_h;
    if (sh->bar_win) {
        int ah = gtk_widget_get_allocated_height(sh->bar_win);
        if (ah >= 24 && ah <= 96) return ah;
    }
    return sh->bar_h > 0 ? sh->bar_h : 40;
}

static gboolean destroy_widget_deferred_cb(gpointer data) {
    GtkWidget *w = GTK_WIDGET(data);
    if (w) gtk_widget_destroy(w);
    return G_SOURCE_REMOVE;
}

void hikmah_destroy_menu_deferred(GtkWidget *menu) {
    if (!menu) return;
    g_timeout_add(120, destroy_widget_deferred_cb, menu);
}

static void on_generic_menu_deactivate(GtkWidget *menu, gpointer data) {
    (void)data;
    hikmah_destroy_menu_deferred(menu);
}

void hikmah_ensure_config_dir(HikmahShell *sh) {
    char dir1[600], dir2[640];
    snprintf(dir1, sizeof(dir1), "%s/.config", sh->home_dir);
    snprintf(dir2, sizeof(dir2), "%s/.config/hikmah", sh->home_dir);
    mkdir(dir1, 0700);
    mkdir(dir2, 0700);
}

static void str_tolower_copy(char *dst, size_t n, const char *src) {
    if (!src) { dst[0] = 0; return; }
    size_t i = 0;
    for (; i + 1 < n && src[i]; i++) dst[i] = (char)tolower((unsigned char)src[i]);
    dst[i] = 0;
}

static void load_config(HikmahShell *sh) {
    sh->dark_theme = true;
    sh->use_custom_color = false;
    snprintf(sh->custom_color, sizeof(sh->custom_color), "#161b22");
    sh->locked = false;
    sh->enable_hover_peek = true;
    sh->dnd_enabled = false;
    sh->tray_show_net = true;
    sh->tray_show_vol = false;
    sh->tray_show_pwr = false;
    sh->tray_show_settings = false;
    sh->tray_show_markaz = false;

    char path[640];
    snprintf(path, sizeof(path), "%s/.config/hikmah/taskbar.conf", sh->home_dir);
    FILE *f = fopen(path, "r");
    if (!f) return;
    char line[256];
    while (fgets(line, sizeof(line), f)) {
        line[strcspn(line, "\r\n")] = 0;
        if (strncmp(line, "THEME=", 6) == 0) {
            sh->dark_theme = (strcasecmp(line + 6, "light") != 0);
        } else if (strncmp(line, "USE_CUSTOM_COLOR=", 17) == 0) {
            sh->use_custom_color = (atoi(line + 17) != 0);
        } else if (strncmp(line, "CUSTOM_COLOR=", 13) == 0 && line[13] == '#') {
            snprintf(sh->custom_color, sizeof(sh->custom_color), "%.15s", line + 13);
        } else if (strncmp(line, "LOCKED=", 7) == 0) {
            sh->locked = (atoi(line + 7) != 0);
        } else if (strncmp(line, "HOVER_PEEK=", 11) == 0) {
            sh->enable_hover_peek = (atoi(line + 11) != 0);
        } else if (strncmp(line, "DND=", 4) == 0) {
            sh->dnd_enabled = (atoi(line + 4) != 0);
        } else if (strncmp(line, "TRAY_NET=", 9) == 0) {
            sh->tray_show_net = (atoi(line + 9) != 0);
        } else if (strncmp(line, "TRAY_VOL=", 9) == 0) {
            sh->tray_show_vol = (atoi(line + 9) != 0);
        } else if (strncmp(line, "TRAY_PWR=", 9) == 0) {
            sh->tray_show_pwr = (atoi(line + 9) != 0);
        } else if (strncmp(line, "TRAY_SET=", 9) == 0) {
            sh->tray_show_settings = (atoi(line + 9) != 0);
        } else if (strncmp(line, "TRAY_MRK=", 9) == 0) {
            sh->tray_show_markaz = (atoi(line + 9) != 0);
        }
    }
    fclose(f);
}

void hikmah_save_config(HikmahShell *sh) {
    hikmah_ensure_config_dir(sh);
    char path[640];
    snprintf(path, sizeof(path), "%s/.config/hikmah/taskbar.conf", sh->home_dir);
    FILE *f = fopen(path, "w");
    if (!f) return;
    fprintf(f, "THEME=%s\n", sh->dark_theme ? "dark" : "light");
    fprintf(f, "USE_CUSTOM_COLOR=%d\n", sh->use_custom_color ? 1 : 0);
    fprintf(f, "CUSTOM_COLOR=%s\n", sh->custom_color);
    fprintf(f, "LOCKED=%d\n", sh->locked ? 1 : 0);
    fprintf(f, "HOVER_PEEK=%d\n", sh->enable_hover_peek ? 1 : 0);
    fprintf(f, "DND=%d\n", sh->dnd_enabled ? 1 : 0);
    fprintf(f, "TRAY_NET=%d\n", sh->tray_show_net ? 1 : 0);
    fprintf(f, "TRAY_VOL=%d\n", sh->tray_show_vol ? 1 : 0);
    fprintf(f, "TRAY_PWR=%d\n", sh->tray_show_pwr ? 1 : 0);
    fprintf(f, "TRAY_SET=%d\n", sh->tray_show_settings ? 1 : 0);
    fprintf(f, "TRAY_MRK=%d\n", sh->tray_show_markaz ? 1 : 0);
    fclose(f);
}

static void save_pins(HikmahShell *sh) {
    hikmah_ensure_config_dir(sh);
    char path[640];
    snprintf(path, sizeof(path), "%s/.config/hikmah/taskbar-pins.conf", sh->home_dir);
    FILE *f = fopen(path, "w");
    if (!f) return;
    for (int i = 0; i < sh->tb_pin_count; i++) {
        if (sh->tb_pins[i][0]) fprintf(f, "%s\n", sh->tb_pins[i]);
    }
    fclose(f);
}

static void load_pins(HikmahShell *sh) {
    sh->tb_pin_count = 0;
    char path[640];
    snprintf(path, sizeof(path), "%s/.config/hikmah/taskbar-pins.conf", sh->home_dir);
    FILE *f = fopen(path, "r");
    if (!f) {
        snprintf(sh->tb_pins[sh->tb_pin_count++], 128, "thunar");
        snprintf(sh->tb_pins[sh->tb_pin_count++], 128, "markaz");
        save_pins(sh);
        return;
    }
    char line[160];
    while (fgets(line, sizeof(line), f) && sh->tb_pin_count < MAX_PINS) {
        line[strcspn(line, "\r\n")] = 0;
        if (line[0] && line[0] != '#' && strcasecmp(line, "thunar-bulk-rename") != 0) {
            snprintf(sh->tb_pins[sh->tb_pin_count++], 128, "%.127s", line);
        }
    }
    fclose(f);
}

bool hikmah_is_taskbar_pinned(HikmahShell *sh, const char *key) {
    if (!key || !key[0]) return false;
    for (int i = 0; i < sh->tb_pin_count; i++) {
        if (strcasecmp(sh->tb_pins[i], key) == 0) return true;
    }
    return false;
}

void hikmah_toggle_taskbar_pin(HikmahShell *sh, const char *key) {
    if (!key || !key[0]) return;
    for (int i = 0; i < sh->tb_pin_count; i++) {
        if (strcasecmp(sh->tb_pins[i], key) == 0) {
            for (int j = i; j + 1 < sh->tb_pin_count; j++) strcpy(sh->tb_pins[j], sh->tb_pins[j + 1]);
            sh->tb_pin_count--;
            save_pins(sh);
            hikmah_schedule_rebuild_dock(sh);
            return;
        }
    }
    if (sh->tb_pin_count < MAX_PINS) {
        snprintf(sh->tb_pins[sh->tb_pin_count++], 128, "%.127s", key);
        save_pins(sh);
        hikmah_schedule_rebuild_dock(sh);
    }
}

void hikmah_spawn_detached(const char *cmd) {
    if (!cmd || !cmd[0]) return;
    gchar *argv[4] = { (gchar *)"/bin/sh", (gchar *)"-c", (gchar *)cmd, NULL };
    g_spawn_async(NULL, argv, NULL, G_SPAWN_SEARCH_PATH, NULL, NULL, NULL, NULL);
}

void hikmah_open_folder(const char *path) {
    if (!path || !path[0]) return;
    gchar *q = g_shell_quote(path);
    gchar *cmd = g_strdup_printf("/usr/bin/thunar %s", q);
    hikmah_spawn_detached(cmd);
    g_free(cmd);
    g_free(q);
}

GtkWidget *hikmah_make_icon(const char *icon_name, int px) {
    if (icon_name && icon_name[0] == '/' && access(icon_name, R_OK) == 0) {
        GdkPixbuf *pb = gdk_pixbuf_new_from_file_at_scale(icon_name, px, px, TRUE, NULL);
        if (pb) {
            GtkWidget *img = gtk_image_new_from_pixbuf(pb);
            g_object_unref(pb);
            return img;
        }
    }
    if (icon_name && strcasecmp(icon_name, "markaz") == 0 && access(MARKAZ_ICON_PNG, R_OK) == 0) {
        GdkPixbuf *pb = gdk_pixbuf_new_from_file_at_scale(MARKAZ_ICON_PNG, px, px, TRUE, NULL);
        if (pb) {
            GtkWidget *img = gtk_image_new_from_pixbuf(pb);
            g_object_unref(pb);
            return img;
        }
    }
    const char *fallback = (icon_name && icon_name[0]) ? icon_name : "application-x-executable";
    GtkWidget *img = gtk_image_new_from_icon_name(fallback, GTK_ICON_SIZE_MENU);
    gtk_image_set_pixel_size(GTK_IMAGE(img), px);
    return img;
}

/* ==================== GLOBAL SUPER (WINDOWS) KEY GRAB ==================== */
static GdkFilterReturn on_x11_root_event(GdkXEvent *xevent, GdkEvent *event, gpointer data) {
    (void)event;
    HikmahShell *sh = (HikmahShell *)data;
    XEvent *xev = (XEvent *)xevent;
    if (xev->type == KeyPress) {
        unsigned int kc = xev->xkey.keycode;
        if ((sh->super_l_kc && kc == sh->super_l_kc) ||
            (sh->super_r_kc && kc == sh->super_r_kc)) {
            hikmah_startmenu_toggle(sh);
            return GDK_FILTER_REMOVE;
        }
    } else if (xev->type == ClientMessage && sh->atom_tray_opcode &&
               xev->xclient.message_type == sh->atom_tray_opcode) {
        /* SYSTEM_TRAY_REQUEST_DOCK = 0 */
        if (xev->xclient.data.l[1] == 0) {
            Window icon_win = (Window)xev->xclient.data.l[2];
            if (icon_win != 0) {
                bool exists = false;
                for (int i = 0; i < sh->xtray_count; i++) {
                    if (sh->xtray_clients[i] == icon_win) { exists = true; break; }
                }
                if (!exists && sh->xtray_count < 25) {
                    sh->xtray_clients[sh->xtray_count++] = icon_win;
                    if (sh->tray_popup_win && gtk_widget_get_visible(sh->tray_popup_win)) {
                        populate_tray_grid(sh);
                    }
                }
            }
            return GDK_FILTER_REMOVE;
        }
    }
    return GDK_FILTER_CONTINUE;
}

static void setup_global_super_key(HikmahShell *sh) {
    GdkDisplay *gdpy = gdk_display_get_default();
    Display *xdpy = gdpy ? gdk_x11_display_get_xdisplay(gdpy) : NULL;
    if (!xdpy) return;

    Window root = DefaultRootWindow(xdpy);
    sh->super_l_kc = XKeysymToKeycode(xdpy, XK_Super_L);
    sh->super_r_kc = XKeysymToKeycode(xdpy, XK_Super_R);

    unsigned int mods[4] = { 0, LockMask, Mod2Mask, LockMask | Mod2Mask };
    gdk_x11_display_error_trap_push(gdpy);
    for (int i = 0; i < 4; i++) {
        if (sh->super_l_kc) XGrabKey(xdpy, (int)sh->super_l_kc, mods[i], root, False, GrabModeAsync, GrabModeAsync);
        if (sh->super_r_kc) XGrabKey(xdpy, (int)sh->super_r_kc, mods[i], root, False, GrabModeAsync, GrabModeAsync);
    }
    XSync(xdpy, False);
    gdk_x11_display_error_trap_pop_ignored(gdpy);

    gdk_window_add_filter(NULL, on_x11_root_event, sh);
}

/* ==================== UNIFIED LIGHT/DARK + CUSTOM COLOR CSS ==================== */
static void update_settings_theme_buttons(HikmahShell *sh) {
    if (sh->set_dark_btn) {
        GtkStyleContext *sc = gtk_widget_get_style_context(sh->set_dark_btn);
        if (sh->dark_theme) gtk_style_context_add_class(sc, "selected");
        else gtk_style_context_remove_class(sc, "selected");
    }
    if (sh->set_light_btn) {
        GtkStyleContext *sc = gtk_widget_get_style_context(sh->set_light_btn);
        if (!sh->dark_theme) gtk_style_context_add_class(sc, "selected");
        else gtk_style_context_remove_class(sc, "selected");
    }
}

void hikmah_apply_theme_css(HikmahShell *sh) {
    bool dk = sh->dark_theme;

    GtkSettings *gs = gtk_settings_get_default();
    if (gs) {
        g_object_set(G_OBJECT(gs), "gtk-application-prefer-dark-theme", dk ? TRUE : FALSE, NULL);
    }

    const char *pane_bg  = dk ? "#12171e" : "#ffffff";
    const char *surf_bg  = dk ? "#18202b" : "#f4f7fb";
    const char *inp_bg   = dk ? "#0d1117" : "#ffffff";
    const char *fg_main  = dk ? "#e6edf3" : "#141b24";
    const char *fg_sub   = dk ? "#9aa7b8" : "#4e5d6f";
    const char *fg_ph    = dk ? "#8593a4" : "#64748b";
    const char *bdr_str  = dk ? "#394658" : "#a8b8ca";
    const char *bdr_sub  = dk ? "#2a3340" : "#cad5e2";
    const char *item_hov = dk ? "#263140" : "#d6e4f5";
    const char *btn_bg   = dk ? "#232c39" : "#ffffff";
    const char *btn_hov  = dk ? "#2d394a" : "#e2ecf7";
    const char *accent   = dk ? "#3b82f6" : "#1d6fd8";

    const char *shell_bg     = sh->use_custom_color ? sh->custom_color : (dk ? "#161b22" : "#e4ebf4");
    const char *shell_fg     = dk ? "#e6edf3" : "#141b24";
    const char *shell_muted  = dk ? "#9aa7b8" : "#4b5a6b";
    const char *shell_bdr    = dk ? "#2b3544" : "#b5c3d3";
    const char *shell_sep    = dk ? "rgba(255, 255, 255, 0.14)" : "rgba(0, 0, 0, 0.14)";
    const char *shell_hov    = dk ? "rgba(255, 255, 255, 0.14)" : "rgba(0, 0, 0, 0.08)";
    const char *shell_btn_bg = dk ? "rgba(255, 255, 255, 0.10)" : "rgba(255, 255, 255, 0.78)";
    const char *shell_btn_hv = dk ? "rgba(255, 255, 255, 0.18)" : "rgba(255, 255, 255, 0.96)";

    const char *run_bg   = dk ? "rgba(255, 255, 255, 0.11)" : "rgba(255, 255, 255, 0.65)";
    const char *run_bdr  = dk ? "rgba(255, 255, 255, 0.28)" : "rgba(35, 70, 115, 0.36)";
    const char *act_bg   = dk ? "rgba(130, 195, 255, 0.24)" : "rgba(180, 218, 255, 0.80)";
    const char *act_bdr  = dk ? "rgba(150, 210, 255, 0.65)" : "rgba(29, 111, 216, 0.72)";
    const char *min_bg   = dk ? "rgba(255, 255, 255, 0.05)" : "rgba(30, 50, 80, 0.09)";

    if (sh->use_custom_color) {
        GdkRGBA rgba;
        if (gdk_rgba_parse(&rgba, sh->custom_color)) {
            double lum = 0.299 * rgba.red + 0.587 * rgba.green + 0.114 * rgba.blue;
            if (lum > 0.56) {
                shell_fg     = "#111822";
                shell_muted  = "#384656";
                shell_bdr    = "rgba(0, 0, 0, 0.24)";
                shell_sep    = "rgba(0, 0, 0, 0.16)";
                shell_hov    = "rgba(0, 0, 0, 0.09)";
                shell_btn_bg = "rgba(255, 255, 255, 0.72)";
                shell_btn_hv = "rgba(255, 255, 255, 0.94)";
                run_bg       = "rgba(255, 255, 255, 0.52)";
                run_bdr      = "rgba(0, 0, 0, 0.28)";
                act_bg       = "rgba(255, 255, 255, 0.82)";
                act_bdr      = "rgba(29, 111, 216, 0.75)";
                min_bg       = "rgba(0, 0, 0, 0.07)";
            } else {
                shell_fg     = "#f0f6fc";
                shell_muted  = "#b9c7d8";
                shell_bdr    = "rgba(255, 255, 255, 0.22)";
                shell_sep    = "rgba(255, 255, 255, 0.16)";
                shell_hov    = "rgba(255, 255, 255, 0.15)";
                shell_btn_bg = "rgba(255, 255, 255, 0.11)";
                shell_btn_hv = "rgba(255, 255, 255, 0.20)";
                run_bg       = "rgba(255, 255, 255, 0.13)";
                run_bdr      = "rgba(255, 255, 255, 0.32)";
                act_bg       = "rgba(140, 200, 255, 0.28)";
                act_bdr      = "rgba(165, 220, 255, 0.70)";
                min_bg       = "rgba(255, 255, 255, 0.06)";
            }
        }
    }

    int start_w = sh->bar_h + 2;
    int dock_w  = sh->icon_px + 10;

    /* Authentic GNOME Adwaita colors for Notification Center & Status Tray Popovers */
    const char *gn_bg    = dk ? "#242424" : "#fafafa";
    const char *gn_card  = dk ? "#323232" : "#ffffff";
    const char *gn_pill  = dk ? "#3c3c3c" : "#e8e8e8";
    const char *gn_phov  = dk ? "#4a4a4a" : "#dadada";
    const char *gn_bdr   = dk ? "rgba(255, 255, 255, 0.11)" : "rgba(0, 0, 0, 0.12)";
    const char *gn_fg    = dk ? "#ffffff" : "#242424";
    const char *gn_sub   = dk ? "#a8a8a8" : "#5e5e5e";

    gchar *css = g_strdup_printf(
        "#hikmah-taskbar, #hikmah-start-menu, #hikmah-cal-flyout, #hikmah-preview-popup, "
        "#hikmah-overflow-popup, #hikmah-tray-popup, #hikmah-tb-settings, #hikmah-profile-win {\n"
        "  background-image: none; text-shadow: none; -gtk-icon-shadow: none;\n"
        "}\n"
        "#hikmah-taskbar button, #hikmah-start-menu button, #hikmah-cal-flyout button, "
        "#hikmah-preview-popup button, #hikmah-overflow-popup button, #hikmah-tray-popup button, #hikmah-tb-settings button, #hikmah-profile-win button {\n"
        "  background-image: none; text-shadow: none; -gtk-icon-shadow: none; outline: none; min-height: 0;\n"
        "}\n"
        /* Taskbar */
        "#hikmah-taskbar { background-color: %s; border-top: 1px solid %s; color: %s; padding: 0; margin: 0; }\n"
        "#start-btn { min-width: %dpx; padding: 0 8px; margin: 0; border-radius: 0; "
        "  background-color: transparent; border: none; border-right: 1px solid %s; box-shadow: none; }\n"
        "#start-btn:hover { background-color: %s; }\n"
        "#start-btn.active { background-color: %s; }\n"
        ".dock-btn { min-width: %dpx; padding: 2px 4px; margin: 2px 1px; border-radius: 3px; "
        "  background-color: transparent; border: 1px solid transparent; box-shadow: none; color: %s; }\n"
        "#overflow-btn { min-width: 26px; padding: 0 5px; margin: 2px 2px; border-radius: 3px; "
        "  background-color: transparent; border: 1px solid transparent; color: %s; font-size: 13px; font-weight: 700; box-shadow: none; }\n"
        "#overflow-btn:hover, #overflow-btn.active { background-color: %s; border-color: %s; }\n"
        "#hikmah-overflow-popup { background-color: %s; border: 1px solid %s; border-bottom: none; border-radius: 0; color: %s; }\n"
        ".ov-hdr { font-size: 10.5px; font-weight: 700; color: %s; padding: 4px 8px 2px 8px; }\n"
        ".ov-list-pane { background-color: %s; border: 1px solid %s; border-radius: 0; padding: 3px; }\n"
        ".ov-row-btn { padding: 5px 8px; margin: 1px 0; border-radius: 2px; background-color: transparent; "
        "  border: 1px solid transparent; color: %s; font-size: 12px; box-shadow: none; }\n"
        ".ov-row-btn:hover { background-color: %s; border-color: %s; }\n"
        ".ov-row-btn.running { background-color: %s; border-color: %s; }\n"
        ".ov-row-btn.active { background-color: %s; border-color: %s; font-weight: 600; }\n"
        ".dock-btn:hover { background-color: %s; border-color: %s; }\n"
        ".dock-btn.running { background-color: %s; border-color: %s; }\n"
        ".dock-btn.active { background-color: %s; border-color: %s; }\n"
        ".dock-btn.minimized { background-color: %s; border-color: %s; }\n"
        ".dock-btn.multi { box-shadow: inset -2px 0 0 %s; }\n"
        ".dock-btn.dragging { background-color: %s; border: 1px solid %s; box-shadow: inset 0 0 0 1px %s; }\n"
        ".dock-count { font-size: 9px; font-weight: 700; color: %s; }\n"
        /* Clock & Peek Strip */
        ".tray-clock-btn { padding: 0 10px; margin: 0; border-radius: 0; background-color: transparent; "
        "  border: none; box-shadow: none; color: %s; }\n"
        ".tray-clock-btn:hover { background-color: %s; }\n"
        ".clk-time { font-size: 11px; font-weight: 600; color: %s; }\n"
        ".clk-date { font-size: 10px; color: %s; }\n"
        ".notif-dot { font-size: 9px; font-weight: 700; padding: 1px 5px; border-radius: 8px; "
        "  background-color: %s; color: #ffffff; }\n"
        "#peek-desktop { min-width: 12px; padding: 0; margin: 0; border-radius: 0; "
        "  background-color: transparent; border: none; border-left: 1px solid %s; box-shadow: none; }\n"
        "#peek-desktop:hover { background-color: %s; }\n"
        /* Crisp, Tightly Aligned Hover Preview Popup */
        "#hikmah-preview-popup { background-color: %s; border: 1px solid %s; border-bottom: none; border-radius: 0; padding: 0; color: %s; }\n"
        ".prev-card { background-color: %s; border: 1px solid %s; border-radius: 2px; padding: 6px; margin: 0; }\n"
        ".prev-card:hover { border-color: %s; }\n"
        ".prev-title { font-size: 11.5px; font-weight: 600; color: %s; }\n"
        ".prev-close { min-width: 20px; min-height: 20px; padding: 0; margin: 0; border-radius: 2px; "
        "  background-color: transparent; border: none; color: %s; font-weight: 700; font-size: 13px; box-shadow: none; }\n"
        ".prev-close:hover { background-color: #d94646; color: #ffffff; }\n"
        ".prev-thumb-box { background-color: #0d1117; border: 1px solid %s; padding: 0; margin: 0; }\n"
        ".prev-thumb-fb { font-size: 11px; color: #9aa7b8; }\n"
        /* Start Menu */
        "#hikmah-start-menu { background-color: %s; border: 1px solid %s; border-bottom: none; border-radius: 0; color: %s; }\n"
        "#sm-left-pane { background-color: %s; border: 1px solid %s; border-radius: 0; }\n"
        ".sm-sec-hdr { font-size: 10px; font-weight: 700; color: %s; padding: 3px 10px 1px 10px; }\n"
        ".sm-muted { font-size: 11px; color: %s; padding: 4px 10px; }\n"
        ".sm-prog-btn { padding: 4px 8px; margin: 1px 4px; border-radius: 2px; background-color: transparent; "
        "  border: 1px solid transparent; color: %s; font-size: 12px; box-shadow: none; }\n"
        ".sm-prog-btn:hover { background-color: %s; border-color: %s; }\n"
        ".sm-prog-btn.kb-selected, .sm-all-btn.kb-selected, .sm-place-btn.kb-selected, .sm-user-btn.kb-selected, .sd-main.kb-selected, .sd-arrow.kb-selected { background-color: %s; border-color: %s; color: #ffffff; }\n"
        ".az-hdr-btn { padding: 2px 10px; margin: 2px 4px; border-radius: 2px; background-color: transparent; "
        "  border: 1px solid transparent; color: %s; font-size: 13px; font-weight: 700; box-shadow: none; }\n"
        ".az-hdr-btn:hover { background-color: %s; }\n"
        ".az-tile { min-height: 34px; border-radius: 2px; background-color: %s; border: 1px solid %s; "
        "  color: %s; font-size: 13px; font-weight: 700; box-shadow: none; }\n"
        ".az-tile.active { background-color: %s; border-color: %s; color: %s; }\n"
        ".az-tile.active:hover { background-color: %s; color: #ffffff; border-color: %s; }\n"
        ".sm-all-btn { padding: 5px 10px; margin: 2px 4px; border-radius: 2px; background-color: transparent; "
        "  border: 1px solid transparent; color: %s; font-size: 12px; font-weight: 600; box-shadow: none; }\n"
        ".sm-all-btn:hover { background-color: %s; }\n"
        "#sm-search-wrap { background-color: %s; padding: 6px 8px; }\n"
        "entry#sm-search { background-image: none; background-color: %s; color: %s; border: 1px solid %s; "
        "  border-radius: 2px; padding: 5px 8px; font-size: 12px; box-shadow: none; outline: none; caret-color: %s; }\n"
        "entry#sm-search:focus { border-color: %s; box-shadow: none; outline: none; }\n"
        "#sm-search-ph { color: %s; font-size: 12px; padding-left: 9px; background-color: transparent; }\n"
        ".sm-user-btn { padding: 4px 6px; margin: 0; border-radius: 2px; background-color: transparent; "
        "  border: 1px solid transparent; box-shadow: none; }\n"
        ".sm-user-btn:hover { background-color: %s; border-color: %s; }\n"
        "#sm-user-avatar { min-width: 34px; min-height: 34px; border-radius: 2px; background-color: %s; "
        "  color: #ffffff; font-weight: 700; font-size: 15px; }\n"
        ".sm-user-name { font-size: 12.5px; font-weight: 700; color: %s; }\n"
        ".sm-user-sub  { font-size: 10px; color: %s; }\n"
        ".sm-place-btn { padding: 4px 8px; margin: 1px 0; border-radius: 2px; background-color: transparent; "
        "  border: 1px solid transparent; color: %s; font-size: 12px; box-shadow: none; }\n"
        ".sm-place-btn:hover { background-color: %s; border-color: %s; }\n"
        ".sm-sep { background-color: %s; min-height: 1px; margin: 3px 4px; }\n"
        ".sm-right-sep { background-color: %s; min-height: 1px; margin: 3px 4px; }\n"
        ".sd-main { padding: 0 10px; min-height: 28px; border-radius: 0; background-color: %s; "
        "  border: 1px solid %s; border-right: none; color: %s; font-size: 12px; font-weight: 600; box-shadow: none; }\n"
        ".sd-arrow { padding: 0 6px; min-height: 28px; border-radius: 0; background-color: %s; "
        "  border: 1px solid %s; color: %s; font-size: 10px; box-shadow: none; }\n"
        ".sd-main:hover, .sd-arrow:hover { background-color: %s; border-color: %s; }\n"
        /* GNOME Adwaita Notification Center + Calendar Popover (RGBA Rounded!) */
        "#hikmah-cal-flyout, #hikmah-tray-popup { background-color: transparent; border: none; }\n"
        "#gnome-cal-shell { background-color: %s; border: 1px solid %s; border-radius: 14px; padding: 14px; color: %s; }\n"
        ".cal-weekday { font-size: 10.5px; font-weight: 700; color: %s; letter-spacing: 1px; }\n"
        ".cal-big-time { font-size: 20px; font-weight: 800; color: %s; }\n"
        ".cal-big-date { font-size: 13px; font-weight: 600; color: %s; margin-bottom: 6px; }\n"
        ".gnome-vsep { background-color: %s; min-width: 1px; margin: 2px 4px; }\n"
        ".notif-pane { background-color: transparent; border: none; padding: 0; }\n"
        ".notif-card { background-color: %s; border: 1px solid %s; border-radius: 10px; padding: 9px 11px; margin-bottom: 7px; }\n"
        ".notif-hdr { font-size: 12.5px; font-weight: 700; color: %s; }\n"
        ".notif-body { font-size: 11.5px; color: %s; }\n"
        ".gnome-pill-btn { padding: 4px 12px; border-radius: 999px; background-color: %s; border: 1px solid %s; color: %s; font-size: 11px; font-weight: 600; box-shadow: none; }\n"
        ".gnome-pill-btn:hover { background-color: %s; }\n"
        "#gnome-cal-shell calendar { background-image: none; background-color: %s; color: %s; border: 1px solid %s; border-radius: 10px; padding: 4px; }\n"
        "#gnome-cal-shell calendar.header { background-color: transparent; border: none; color: %s; font-weight: 700; }\n"
        "#gnome-cal-shell calendar:selected { background-color: #3584e4; color: #ffffff; border-radius: 999px; font-weight: 700; }\n"
        /* Hidden Status Tray '<' Arrow + Responsive 1x1..5x5 GNOME Popup Box */
        "#tray-arrow-btn { min-width: 24px; padding: 0 6px; margin: 0; border-radius: 0; background-color: transparent; border: none; color: %s; font-size: 13px; font-weight: 700; box-shadow: none; }\n"
        "#tray-arrow-btn:hover, #tray-arrow-btn.active { background-color: %s; }\n"
        "#gnome-tray-shell { background-color: %s; border: 1px solid %s; border-radius: 12px; padding: 8px; color: %s; }\n"
        ".tray-tile { min-width: 42px; min-height: 42px; padding: 4px; margin: 0; border-radius: 10px; background-color: %s; border: 1px solid %s; color: %s; box-shadow: none; }\n"
        ".tray-tile:hover { background-color: %s; border-color: #3584e4; }\n"
        /* Settings, Profile & Menus */
        "#hikmah-tb-settings, #hikmah-profile-win { background-color: %s; color: %s; }\n"
        "#hikmah-tb-settings checkbutton { color: %s; }\n"
        ".set-section { font-size: 12px; font-weight: 700; color: %s; margin-top: 4px; }\n"
        ".set-btn { padding: 6px 10px; border-radius: 2px; background-color: %s; border: 1px solid %s; color: %s; box-shadow: none; }\n"
        ".set-btn:hover { background-color: %s; border-color: %s; }\n"
        ".set-btn.selected { background-color: %s; border-color: %s; color: #ffffff; font-weight: 700; }\n"
        "menu { background-image: none; background-color: %s; color: %s; border: 1px solid %s; }\n"
        "menuitem { padding: 5px 14px; color: %s; }\n"
        "menuitem:hover { background-color: %s; color: #ffffff; }\n",
        /* taskbar + overflow */
        shell_bg, shell_bdr, shell_fg,
        start_w, shell_bdr, shell_hov, act_bg,
        dock_w, shell_fg,
        shell_fg, shell_hov, run_bdr,
        shell_bg, shell_bdr, shell_fg,
        shell_muted,
        pane_bg, bdr_sub,
        fg_main, item_hov, bdr_sub,
        run_bg, run_bdr,
        act_bg, act_bdr,
        shell_hov, run_bdr,
        run_bg, run_bdr,
        act_bg, act_bdr,
        min_bg, shell_bdr,
        act_bdr,
        act_bg, accent, accent,
        shell_fg,
        /* clock & peek */
        shell_fg, shell_hov, shell_fg, shell_muted, accent,
        shell_bdr, shell_hov,
        /* preview */
        shell_bg, shell_bdr, shell_fg,
        pane_bg, bdr_sub, accent,
        fg_main, fg_sub, bdr_sub,
        /* start menu */
        shell_bg, shell_bdr, shell_fg,
        pane_bg, bdr_sub,
        fg_sub, fg_sub,
        fg_main, item_hov, bdr_sub,
        accent, accent,
        accent, item_hov,
        surf_bg, bdr_sub, fg_sub,
        btn_bg, bdr_str, fg_main,
        accent, accent,
        fg_main, item_hov,
        surf_bg,
        inp_bg, fg_main, bdr_str, fg_main,
        bdr_str, fg_ph,
        /* start menu right */
        shell_hov, shell_sep, accent, shell_fg, shell_muted,
        shell_fg, shell_hov, shell_sep,
        bdr_sub, shell_sep,
        shell_btn_bg, shell_bdr, shell_fg,
        shell_btn_bg, shell_bdr, shell_muted,
        shell_btn_hv, accent,
        /* GNOME calendar + notifications + status tray */
        gn_bg, gn_bdr, gn_fg,
        gn_sub, gn_fg, gn_fg,
        gn_bdr,
        gn_card, gn_bdr,
        gn_fg, gn_sub,
        gn_pill, gn_bdr, gn_fg, gn_phov,
        gn_card, gn_fg, gn_bdr,
        gn_fg,
        shell_fg, shell_hov,
        gn_bg, gn_bdr, gn_fg,
        gn_card, gn_bdr, gn_fg, gn_phov,
        /* settings */
        surf_bg, fg_main, fg_main, fg_main,
        btn_bg, bdr_str, fg_main,
        btn_hov, accent, accent, accent,
        surf_bg, fg_main, bdr_str,
        fg_main, accent
    );

    if (!sh->css_provider) {
        sh->css_provider = gtk_css_provider_new();
        GdkScreen *scr = gdk_screen_get_default();
        if (scr) {
            gtk_style_context_add_provider_for_screen(
                scr, GTK_STYLE_PROVIDER(sh->css_provider), GTK_STYLE_PROVIDER_PRIORITY_APPLICATION
            );
        }
    }
    gtk_css_provider_load_from_data(sh->css_provider, css, -1, NULL);
    g_free(css);
    update_settings_theme_buttons(sh);
}

/* ==================== DESKTOP APPLICATIONS SCANNER ==================== */
static int cmp_apps(const void *a, const void *b) {
    return strcasecmp(((const AppEntry *)a)->name, ((const AppEntry *)b)->name);
}

static bool app_exists(HikmahShell *sh, const char *id) {
    for (int i = 0; i < sh->app_count; i++) {
        if (strcasecmp(sh->apps[i].id, id) == 0) return true;
    }
    return false;
}

static void clean_exec_codes(char *exec) {
    for (char *p = exec; *p; p++) {
        if (p[0] == '%' && p[1] != '\0') { p[0] = ' '; p[1] = ' '; p++; }
    }
    size_t len = strlen(exec);
    while (len > 0 && isspace((unsigned char)exec[len - 1])) exec[--len] = 0;
}

static void scan_desktop_dir(HikmahShell *sh, const char *dir_path) {
    DIR *d = opendir(dir_path);
    if (!d) return;
    struct dirent *de;
    while ((de = readdir(d)) != NULL && sh->app_count < MAX_APPS) {
        size_t nlen = strlen(de->d_name);
        if (nlen < 9 || strcmp(de->d_name + nlen - 8, ".desktop") != 0) continue;
        if (strcasestr(de->d_name, "bulk-rename") != NULL) continue;

        char fpath[512];
        snprintf(fpath, sizeof(fpath), "%s/%s", dir_path, de->d_name);
        FILE *f = fopen(fpath, "r");
        if (!f) continue;

        AppEntry a;
        memset(&a, 0, sizeof(a));
        snprintf(a.id, sizeof(a.id), "%.*s", (int)(nlen - 8), de->d_name);
        snprintf(a.desktop_path, sizeof(a.desktop_path), "%.511s", fpath);
        snprintf(a.icon, sizeof(a.icon), "application-x-executable");
        bool in_entry = false, nodisplay = false, hidden = false;
        char type[32] = "";

        char line[512];
        while (fgets(line, sizeof(line), f)) {
            line[strcspn(line, "\r\n")] = 0;
            if (line[0] == '[') { in_entry = (strcmp(line, "[Desktop Entry]") == 0); continue; }
            if (!in_entry) continue;
            if (strncmp(line, "Type=", 5) == 0) snprintf(type, sizeof(type), "%.31s", line + 5);
            else if (strncmp(line, "Name=", 5) == 0 && !a.name[0]) snprintf(a.name, sizeof(a.name), "%.127s", line + 5);
            else if (strncmp(line, "Exec=", 5) == 0 && !a.exec[0]) snprintf(a.exec, sizeof(a.exec), "%.511s", line + 5);
            else if (strncmp(line, "Icon=", 5) == 0) snprintf(a.icon, sizeof(a.icon), "%.127s", line + 5);
            else if (strncmp(line, "StartupWMClass=", 15) == 0) snprintf(a.wm_class, sizeof(a.wm_class), "%.127s", line + 15);
            else if (strncmp(line, "Categories=", 11) == 0) snprintf(a.category, sizeof(a.category), "%.127s", line + 11);
            else if (strcmp(line, "NoDisplay=true") == 0) nodisplay = true;
            else if (strcmp(line, "Hidden=true") == 0) hidden = true;
        }
        fclose(f);

        if (strcasestr(a.exec, "--bulk-rename") != NULL) continue;

        if (!nodisplay && !hidden && strcmp(type, "Application") == 0 &&
            a.name[0] && a.exec[0] && !app_exists(sh, a.id)) {
            clean_exec_codes(a.exec);
            a.is_settings = (strstr(a.category, "Settings") != NULL ||
                             strstr(a.category, "DesktopSettings") != NULL ||
                             strstr(a.id, "xfce") != NULL ||
                             strstr(a.id, "xfwm4") != NULL ||
                             strstr(a.id, "xfdesktop") != NULL ||
                             strcasecmp(a.id, "thunar-settings") == 0);
            sh->apps[sh->app_count++] = a;
        }
    }
    closedir(d);
}

void hikmah_load_applications(HikmahShell *sh) {
    sh->app_count = 0;
    scan_desktop_dir(sh, "/usr/share/applications");
    char local_dir[640];
    snprintf(local_dir, sizeof(local_dir), "%s/.local/share/applications", sh->home_dir);
    scan_desktop_dir(sh, local_dir);
    qsort(sh->apps, (size_t)sh->app_count, sizeof(AppEntry), cmp_apps);
}

const AppEntry *hikmah_find_app_by_id(HikmahShell *sh, const char *id) {
    if (!id || !id[0]) return NULL;
    for (int i = 0; i < sh->app_count; i++) {
        if (strcasecmp(sh->apps[i].id, id) == 0) return &sh->apps[i];
    }
    return NULL;
}

static const AppEntry *match_window_to_app(HikmahShell *sh, WnckWindow *w) {
    const char *cls  = wnck_window_get_class_group_name(w);
    const char *inst = wnck_window_get_class_instance_name(w);
    const char *name = wnck_window_get_name(w);

    for (int i = 0; i < sh->app_count; i++) {
        AppEntry *a = &sh->apps[i];
        if (cls && cls[0]) {
            if (strcasecmp(a->id, cls) == 0) return a;
            if (a->wm_class[0] && strcasecmp(a->wm_class, cls) == 0) return a;
        }
        if (inst && inst[0]) {
            if (strcasecmp(a->id, inst) == 0) return a;
            if (a->wm_class[0] && strcasecmp(a->wm_class, inst) == 0) return a;
        }
    }
    for (int i = 0; i < sh->app_count; i++) {
        AppEntry *a = &sh->apps[i];
        char bin[128] = "";
        const char *sp = strchr(a->exec, ' ');
        size_t elen = sp ? (size_t)(sp - a->exec) : strlen(a->exec);
        if (elen >= sizeof(bin)) elen = sizeof(bin) - 1;
        memcpy(bin, a->exec, elen);
        bin[elen] = 0;
        const char *base = strrchr(bin, '/');
        base = base ? base + 1 : bin;
        if (cls && cls[0] && strcasecmp(base, cls) == 0) return a;
        if (inst && inst[0] && strcasecmp(base, inst) == 0) return a;
        if (name && strcasestr(name, a->name) && strcasecmp(a->id, "markaz") == 0) return a;
    }
    return NULL;
}

/* ==================== RESPONSIVE GEOMETRY & X11 STRUT ==================== */
static void update_responsive_metrics(HikmahShell *sh) {
    GdkDisplay *dpy = gdk_display_get_default();
    GdkMonitor *mon = dpy ? gdk_display_get_primary_monitor(dpy) : NULL;
    if (!mon && dpy) mon = gdk_display_get_monitor(dpy, 0);
    GdkRectangle geo = { 0, 0, 1280, 720 };
    if (mon) gdk_monitor_get_geometry(mon, &geo);

    sh->mon_x = geo.x;
    sh->mon_y = geo.y;
    sh->mon_w = (geo.width > 320) ? geo.width : 1280;
    sh->mon_h = (geo.height > 240) ? geo.height : 720;

    if (sh->mon_h <= 768) {
        sh->bar_h = 40;
        sh->icon_px = 22;
    } else if (sh->mon_h <= 1080) {
        sh->bar_h = 42;
        sh->icon_px = 24;
    } else {
        sh->bar_h = 48;
        sh->icon_px = 28;
    }
}

static void apply_x11_strut(HikmahShell *sh, int height) {
    GdkWindow *gw = gtk_widget_get_window(sh->bar_win);
    GdkDisplay *gdpy = gdk_display_get_default();
    if (!gw || !gdpy) return;
    Display *xdpy = gdk_x11_display_get_xdisplay(gdpy);
    Window xwin = gdk_x11_window_get_xid(gw);
    if (!xdpy || !xwin) return;

    gdk_x11_display_error_trap_push(gdpy);
    long strut[12] = { 0 };
    strut[3]  = height;
    strut[10] = sh->mon_x;
    strut[11] = sh->mon_x + sh->mon_w - 1;

    Atom a_part = XInternAtom(xdpy, "_NET_WM_STRUT_PARTIAL", False);
    Atom a_str  = XInternAtom(xdpy, "_NET_WM_STRUT", False);
    XChangeProperty(xdpy, xwin, a_part, XA_CARDINAL, 32, PropModeReplace, (const unsigned char *)strut, 12);
    XChangeProperty(xdpy, xwin, a_str,  XA_CARDINAL, 32, PropModeReplace, (const unsigned char *)strut, 4);
    XSync(xdpy, False);
    gdk_x11_display_error_trap_pop_ignored(gdpy);
}

static void position_taskbar(HikmahShell *sh) {
    update_responsive_metrics(sh);
    hikmah_apply_theme_css(sh);
    int h = sh->bar_h;
    if (sh->actual_bar_h > h) h = sh->actual_bar_h;
    gtk_widget_set_size_request(sh->bar_win, sh->mon_w, sh->bar_h);
    gtk_window_resize(GTK_WINDOW(sh->bar_win), sh->mon_w, h);
    gtk_window_move(GTK_WINDOW(sh->bar_win), sh->mon_x, sh->mon_y + sh->mon_h - h);
    apply_x11_strut(sh, h);
}

static void on_bar_size_allocate(GtkWidget *w, GdkRectangle *alloc, gpointer data) {
    (void)w;
    HikmahShell *sh = (HikmahShell *)data;
    if (alloc->height >= 24 && alloc->height != sh->actual_bar_h) {
        sh->actual_bar_h = alloc->height;
        gtk_window_move(GTK_WINDOW(sh->bar_win), sh->mon_x, sh->mon_y + sh->mon_h - sh->actual_bar_h);
        apply_x11_strut(sh, sh->actual_bar_h);
    }
}

void hikmah_hide_popups_except(HikmahShell *sh, const char *keep) {
    if (!keep || strcmp(keep, "start") != 0)    hikmah_startmenu_hide(sh);
    if (!keep || strcmp(keep, "cal") != 0)      hide_calendar_flyout(sh);
    if (!keep || strcmp(keep, "prev") != 0)     hide_preview_popup(sh);
    if (!keep || strcmp(keep, "overflow") != 0) hide_overflow_popup(sh);
    if (!keep || strcmp(keep, "tray") != 0)     hide_tray_popup(sh);
}

/* ==================== REAL LIVE WINDOW PIXEL CAPTURE (XImage -> RGB Pixbuf) ==================== */
static int mask_shift(unsigned long mask) {
    int s = 0;
    if (!mask) return 0;
    while ((mask & 1UL) == 0) { mask >>= 1; s++; }
    return s;
}

static int mask_bits(unsigned long mask) {
    int b = 0;
    while (mask) { b += (int)(mask & 1UL); mask >>= 1; }
    return b > 0 ? b : 8;
}

static Window find_toplevel_frame(Display *xdpy, Window client) {
    Window cur = client, root = 0, parent = 0, *children = NULL;
    unsigned int nchild = 0;
    for (int depth = 0; depth < 12; depth++) {
        if (!XQueryTree(xdpy, cur, &root, &parent, &children, &nchild)) break;
        if (children) XFree(children);
        if (parent == 0 || parent == root) return cur;
        cur = parent;
    }
    return client;
}

static GdkPixbuf *ximage_to_scaled_rgb_pixbuf(XImage *img, int max_w, int max_h) {
    if (!img || img->width <= 8 || img->height <= 8) return NULL;
    double sx = (double)max_w / (double)img->width;
    double sy = (double)max_h / (double)img->height;
    double sc = (sx < sy) ? sx : sy;
    int tw = (int)(img->width * sc);
    int th = (int)(img->height * sc);
    if (tw < 24) tw = 24;
    if (th < 18) th = 18;
    if (tw > max_w) tw = max_w;
    if (th > max_h) th = max_h;

    GdkPixbuf *pb = gdk_pixbuf_new(GDK_COLORSPACE_RGB, FALSE, 8, tw, th);
    if (!pb) return NULL;

    guchar *pixels = gdk_pixbuf_get_pixels(pb);
    int rowstride = gdk_pixbuf_get_rowstride(pb);

    unsigned long rm = img->red_mask   ? img->red_mask   : 0x00ff0000UL;
    unsigned long gm = img->green_mask ? img->green_mask : 0x0000ff00UL;
    unsigned long bm = img->blue_mask  ? img->blue_mask  : 0x000000ffUL;
    int rs = mask_shift(rm), gs = mask_shift(gm), bs = mask_shift(bm);
    int rb = mask_bits(rm),  gb = mask_bits(gm),  bb = mask_bits(bm);

    unsigned long first_px = XGetPixel(img, img->width / 2, img->height / 2);
    bool all_same = true;

    for (int y = 0; y < th; y++) {
        int src_y = (y * img->height) / th;
        if (src_y >= img->height) src_y = img->height - 1;
        guchar *row = pixels + y * rowstride;
        for (int x = 0; x < tw; x++) {
            int src_x = (x * img->width) / tw;
            if (src_x >= img->width) src_x = img->width - 1;
            unsigned long px = XGetPixel(img, src_x, src_y);
            if (px != first_px) all_same = false;

            unsigned long rv = (px & rm) >> rs;
            unsigned long gv = (px & gm) >> gs;
            unsigned long bv = (px & bm) >> bs;
            if (rb < 8) rv = (rv * 255UL) / ((1UL << rb) - 1UL);
            if (gb < 8) gv = (gv * 255UL) / ((1UL << gb) - 1UL);
            if (bb < 8) bv = (bv * 255UL) / ((1UL << bb) - 1UL);

            row[x * 3 + 0] = (guchar)(rv & 0xff);
            row[x * 3 + 1] = (guchar)(gv & 0xff);
            row[x * 3 + 2] = (guchar)(bv & 0xff);
        }
    }

    /* If image is completely blank/uniform solid color (e.g. dead backing store), reject it */
    if (all_same && (first_px == 0UL || (first_px & 0x00ffffffUL) == 0x00ffffffUL)) {
        g_object_unref(pb);
        return NULL;
    }
    return pb;
}

static GdkPixbuf *try_grab_drawable(Display *xdpy, Drawable d, int w, int h, int max_w, int max_h) {
    if (!d || w <= 16 || h <= 16) return NULL;
    XImage *img = XGetImage(xdpy, d, 0, 0, (unsigned int)w, (unsigned int)h, AllPlanes, ZPixmap);
    if (!img) return NULL;
    GdkPixbuf *pb = ximage_to_scaled_rgb_pixbuf(img, max_w, max_h);
    XDestroyImage(img);
    return pb;
}

static GdkPixbuf *capture_window_thumbnail(HikmahShell *sh, WnckWindow *w, int max_w, int max_h) {
    if (!w || wnck_window_is_minimized(w)) return NULL;

    GdkDisplay *gdpy = gdk_display_get_default();
    Display *xdpy = gdpy ? gdk_x11_display_get_xdisplay(gdpy) : NULL;
    Window client_xid = (Window)wnck_window_get_xid(w);
    if (!xdpy || !client_xid) return NULL;

    GdkPixbuf *result = NULL;
    gdk_x11_display_error_trap_push(gdpy);

    Window frame_xid = find_toplevel_frame(xdpy, client_xid);
    XWindowAttributes fattr, cattr;

    /* 1. Best: Composited top-level xfwm4 frame pixmap (works even for occluded windows!) */
    if (sh->has_xcomposite && XGetWindowAttributes(xdpy, frame_xid, &fattr) &&
        fattr.map_state == IsViewable && fattr.width > 16 && fattr.height > 16) {
        Pixmap pm = XCompositeNameWindowPixmap(xdpy, frame_xid);
        XSync(xdpy, False);
        if (pm != 0) {
            result = try_grab_drawable(xdpy, pm, fattr.width, fattr.height, max_w, max_h);
            XFreePixmap(xdpy, pm);
        }
    }

    /* 2. Fallback: Composited client window pixmap */
    if (!result && sh->has_xcomposite && frame_xid != client_xid &&
        XGetWindowAttributes(xdpy, client_xid, &cattr) &&
        cattr.map_state == IsViewable && cattr.width > 16 && cattr.height > 16) {
        Pixmap pm = XCompositeNameWindowPixmap(xdpy, client_xid);
        XSync(xdpy, False);
        if (pm != 0) {
            result = try_grab_drawable(xdpy, pm, cattr.width, cattr.height, max_w, max_h);
            XFreePixmap(xdpy, pm);
        }
    }

    /* 3. Direct XGetImage on visible client window (guaranteed pixel capture when visible) */
    if (!result && XGetWindowAttributes(xdpy, client_xid, &cattr) &&
        cattr.map_state == IsViewable && cattr.width > 16 && cattr.height > 16) {
        result = try_grab_drawable(xdpy, client_xid, cattr.width, cattr.height, max_w, max_h);
    }

    XSync(xdpy, False);
    gdk_x11_display_error_trap_pop_ignored(gdpy);
    return result;
}

/* ==================== ROCK-SOLID HOVER PREVIEW POPUP (ZERO VANISH!) ==================== */
static bool is_pointer_over_preview_or_anchor(HikmahShell *sh) {
    GdkDisplay *gdpy = gdk_display_get_default();
    GdkSeat *seat = gdpy ? gdk_display_get_default_seat(gdpy) : NULL;
    GdkDevice *ptr = seat ? gdk_seat_get_pointer(seat) : NULL;
    if (!ptr) return false;

    gint mx = 0, my = 0;
    gdk_device_get_position(ptr, NULL, &mx, &my);

    /* Inside preview popup (with 8px bottom bridge down into taskbar!) */
    if (sh->preview_win && gtk_widget_get_visible(sh->preview_win)) {
        if (mx >= sh->prev_x - 4 && mx <= sh->prev_x + sh->prev_w + 4 &&
            my >= sh->prev_y - 4 && my <= sh->prev_y + sh->prev_h + 12) {
            return true;
        }
    }

    /* Inside the hovered dock button */
    if (sh->pending_hover_btn && gtk_widget_get_window(sh->pending_hover_btn)) {
        GdkRectangle alloc;
        int ox = 0, oy = 0;
        gtk_widget_get_allocation(sh->pending_hover_btn, &alloc);
        gdk_window_get_origin(gtk_widget_get_window(sh->pending_hover_btn), &ox, &oy);
        int bx = ox + alloc.x;
        int by = oy + alloc.y;
        if (mx >= bx - 2 && mx <= bx + alloc.width + 2 &&
            my >= by - 8 && my <= by + alloc.height + 4) {
            return true;
        }
    }
    return false;
}

static void hide_preview_popup(HikmahShell *sh) {
    if (sh->preview_show_timer) { g_source_remove(sh->preview_show_timer); sh->preview_show_timer = 0; }
    if (sh->preview_hide_timer) { g_source_remove(sh->preview_hide_timer); sh->preview_hide_timer = 0; }
    if (sh->preview_win && gtk_widget_get_visible(sh->preview_win)) gtk_widget_hide(sh->preview_win);
    sh->preview_group_key[0] = 0;
    sh->pointer_in_preview = false;
}

static gboolean delayed_hide_preview_cb(gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    sh->preview_hide_timer = 0;
    if (!is_pointer_over_preview_or_anchor(sh)) {
        hide_preview_popup(sh);
    } else {
        /* Keep watching gently until pointer actually leaves both preview and dock button */
        sh->preview_hide_timer = g_timeout_add(300, delayed_hide_preview_cb, sh);
    }
    return G_SOURCE_REMOVE;
}

static void schedule_hide_preview(HikmahShell *sh) {
    if (sh->preview_hide_timer) g_source_remove(sh->preview_hide_timer);
    sh->preview_hide_timer = g_timeout_add(260, delayed_hide_preview_cb, sh);
}

static gboolean on_prev_card_press(GtkWidget *w, GdkEventButton *ev, gpointer data) {
    if (ev->button != 1) return FALSE;
    HikmahShell *sh = (HikmahShell *)data;
    WnckWindow *win = (WnckWindow *)g_object_get_data(G_OBJECT(w), "wnck-win");
    guint32 ts = ev->time ? ev->time : gtk_get_current_event_time();
    hide_preview_popup(sh);
    if (win) {
        if (wnck_window_is_minimized(win)) wnck_window_unminimize(win, ts);
        wnck_window_activate(win, ts);
    }
    return TRUE;
}

static gboolean on_prev_close_press(GtkWidget *btn, GdkEventButton *ev, gpointer data) {
    if (ev->button != 1) return FALSE;
    HikmahShell *sh = (HikmahShell *)data;
    WnckWindow *win = (WnckWindow *)g_object_get_data(G_OBJECT(btn), "wnck-win");
    guint32 ts = ev->time ? ev->time : gtk_get_current_event_time();
    if (win) wnck_window_close(win, ts);
    hide_preview_popup(sh);
    return TRUE;
}

static TaskGroup *find_group_by_key(HikmahShell *sh, const char *key) {
    for (int i = 0; i < sh->group_count; i++) {
        if (strcasecmp(sh->groups[i].key, key) == 0) return &sh->groups[i];
    }
    return NULL;
}

static void show_preview_for_group(HikmahShell *sh, const char *key, GtkWidget *anchor_btn) {
    if (sh->drag_active) return;
    TaskGroup *g = find_group_by_key(sh, key);
    if (!g || g->win_count <= 0) { hide_preview_popup(sh); return; }

    GList *ch = gtk_container_get_children(GTK_CONTAINER(sh->preview_box));
    for (GList *l = ch; l != NULL; l = l->next) gtk_widget_destroy(GTK_WIDGET(l->data));
    g_list_free(ch);

    int show_cnt = g->win_count > 5 ? 5 : g->win_count;
    const int card_w = 216;
    const int card_h = 160;
    const int thumb_w = 200;
    const int thumb_h = 122;

    for (int i = 0; i < show_cnt; i++) {
        WnckWindow *w = g->wins[i];
        const char *title = wnck_window_get_name(w);
        if (!title || !title[0]) title = g->display_name;

        GtkWidget *card = gtk_box_new(GTK_ORIENTATION_VERTICAL, 5);
        gtk_style_context_add_class(gtk_widget_get_style_context(card), "prev-card");
        gtk_widget_set_size_request(card, card_w, card_h);

        /* Header row: icon + title (clickable) + flush-right Close '×' */
        GtkWidget *hdr = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
        GtkWidget *hdr_click = gtk_event_box_new();
        gtk_widget_add_events(hdr_click, GDK_BUTTON_PRESS_MASK);
        g_object_set_data(G_OBJECT(hdr_click), "wnck-win", w);
        g_signal_connect(hdr_click, "button-press-event", G_CALLBACK(on_prev_card_press), sh);

        GtkWidget *hdr_left = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
        GdkPixbuf *mini = wnck_window_get_mini_icon(w);
        GtkWidget *ic = mini ? gtk_image_new_from_pixbuf(mini) : hikmah_make_icon(g->icon_name, 16);
        GtkWidget *lbl = gtk_label_new(title);
        gtk_label_set_ellipsize(GTK_LABEL(lbl), PANGO_ELLIPSIZE_END);
        gtk_label_set_max_width_chars(GTK_LABEL(lbl), 21);
        gtk_label_set_xalign(GTK_LABEL(lbl), 0.0f);
        gtk_style_context_add_class(gtk_widget_get_style_context(lbl), "prev-title");
        gtk_box_pack_start(GTK_BOX(hdr_left), ic, FALSE, FALSE, 0);
        gtk_box_pack_start(GTK_BOX(hdr_left), lbl, TRUE, TRUE, 0);
        gtk_container_add(GTK_CONTAINER(hdr_click), hdr_left);

        GtkWidget *cls = gtk_button_new_with_label("×");
        gtk_button_set_relief(GTK_BUTTON(cls), GTK_RELIEF_NONE);
        gtk_widget_set_can_focus(cls, FALSE);
        gtk_widget_add_events(cls, GDK_BUTTON_PRESS_MASK);
        gtk_style_context_add_class(gtk_widget_get_style_context(cls), "prev-close");
        g_object_set_data(G_OBJECT(cls), "wnck-win", w);
        g_signal_connect(cls, "button-press-event", G_CALLBACK(on_prev_close_press), sh);

        gtk_box_pack_start(GTK_BOX(hdr), hdr_click, TRUE, TRUE, 0);
        gtk_box_pack_end(GTK_BOX(hdr), cls, FALSE, FALSE, 0);
        gtk_box_pack_start(GTK_BOX(card), hdr, FALSE, FALSE, 0);

        /* Clickable live thumbnail area using GtkEventBox (100% instant click delivery!) */
        GtkWidget *tev = gtk_event_box_new();
        gtk_widget_add_events(tev, GDK_BUTTON_PRESS_MASK);
        gtk_widget_set_size_request(tev, thumb_w, thumb_h);
        gtk_style_context_add_class(gtk_widget_get_style_context(tev), "prev-thumb-box");

        GdkPixbuf *thumb = capture_window_thumbnail(sh, w, thumb_w - 4, thumb_h - 4);
        if (thumb) {
            GtkWidget *timg = gtk_image_new_from_pixbuf(thumb);
            g_object_unref(thumb);
            gtk_widget_set_halign(timg, GTK_ALIGN_CENTER);
            gtk_widget_set_valign(timg, GTK_ALIGN_CENTER);
            gtk_container_add(GTK_CONTAINER(tev), timg);
        } else {
            GtkWidget *fb = gtk_box_new(GTK_ORIENTATION_VERTICAL, 5);
            gtk_widget_set_halign(fb, GTK_ALIGN_CENTER);
            gtk_widget_set_valign(fb, GTK_ALIGN_CENTER);
            GdkPixbuf *big = wnck_window_get_icon(w);
            GtkWidget *fimg = big ? gtk_image_new_from_pixbuf(big) : hikmah_make_icon(g->icon_name, 40);
            GtkWidget *flbl = gtk_label_new(wnck_window_is_minimized(w) ? "Minimized" : g->display_name);
            gtk_style_context_add_class(gtk_widget_get_style_context(flbl), "prev-thumb-fb");
            gtk_box_pack_start(GTK_BOX(fb), fimg, FALSE, FALSE, 0);
            gtk_box_pack_start(GTK_BOX(fb), flbl, FALSE, FALSE, 0);
            gtk_container_add(GTK_CONTAINER(tev), fb);
        }

        g_object_set_data(G_OBJECT(tev), "wnck-win", w);
        g_signal_connect(tev, "button-press-event", G_CALLBACK(on_prev_card_press), sh);
        gtk_box_pack_start(GTK_BOX(card), tev, TRUE, TRUE, 0);
        gtk_box_pack_start(GTK_BOX(sh->preview_box), card, FALSE, FALSE, 0);
    }

    int bh = hikmah_effective_bar_h(sh);
    int pw = show_cnt * card_w + (show_cnt - 1) * 6 + 14;
    int ph = card_h + 14;
    int px = sh->mon_x + 4;
    if (anchor_btn && gtk_widget_get_window(anchor_btn)) {
        GdkRectangle alloc;
        int ox = 0, oy = 0;
        gtk_widget_get_allocation(anchor_btn, &alloc);
        gdk_window_get_origin(gtk_widget_get_window(anchor_btn), &ox, &oy);
        px = ox + alloc.x + (alloc.width / 2) - (pw / 2);
    }
    if (px < sh->mon_x + 4) px = sh->mon_x + 4;
    if (px + pw > sh->mon_x + sh->mon_w - 4) px = sh->mon_x + sh->mon_w - pw - 4;

    /* Sit flush directly on top edge of taskbar so mouse enters with ZERO gap! */
    int py = sh->mon_y + sh->mon_h - bh - ph;
    sh->prev_x = px; sh->prev_y = py; sh->prev_w = pw; sh->prev_h = ph;
    snprintf(sh->preview_group_key, sizeof(sh->preview_group_key), "%.127s", key);

    gtk_widget_set_size_request(sh->preview_win, pw, ph);
    gtk_window_resize(GTK_WINDOW(sh->preview_win), pw, ph);
    gtk_window_move(GTK_WINDOW(sh->preview_win), px, py);
    gtk_widget_show_all(sh->preview_win);
}

static gboolean delayed_show_preview_cb(gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    sh->preview_show_timer = 0;
    if (!sh->drag_active && sh->pointer_in_dock_btn && sh->pending_hover_key[0] && sh->pending_hover_btn) {
        show_preview_for_group(sh, sh->pending_hover_key, sh->pending_hover_btn);
    }
    return G_SOURCE_REMOVE;
}

static gboolean on_prev_enter(GtkWidget *w, GdkEventCrossing *ev, gpointer data) {
    (void)w; (void)ev;
    HikmahShell *sh = (HikmahShell *)data;
    sh->pointer_in_preview = true;
    if (sh->preview_hide_timer) { g_source_remove(sh->preview_hide_timer); sh->preview_hide_timer = 0; }
    return FALSE;
}

static gboolean on_prev_leave(GtkWidget *w, GdkEventCrossing *ev, gpointer data) {
    (void)w;
    if (ev->detail == GDK_NOTIFY_INFERIOR) return FALSE;
    HikmahShell *sh = (HikmahShell *)data;
    sh->pointer_in_preview = false;
    schedule_hide_preview(sh);
    return FALSE;
}

/* ==================== LIVE-SLIDE DRAG REORDERING ==================== */
static void ensure_in_order(HikmahShell *sh, const char *key) {
    for (int i = 0; i < sh->group_order_count; i++) {
        if (strcasecmp(sh->group_order[i], key) == 0) return;
    }
    if (sh->group_order_count < MAX_GROUPS) {
        snprintf(sh->group_order[sh->group_order_count++], 128, "%.127s", key);
    }
}

static void sync_group_order_from_dock_widgets(HikmahShell *sh) {
    GList *children = gtk_container_get_children(GTK_CONTAINER(sh->dock_box));
    char new_order[MAX_GROUPS][128];
    int no = 0;
    for (GList *l = children; l != NULL && no < MAX_GROUPS; l = l->next) {
        const char *k = (const char *)g_object_get_data(G_OBJECT(l->data), "grp-key");
        if (k && k[0]) snprintf(new_order[no++], 128, "%.127s", k);
    }
    g_list_free(children);

    for (int i = 0; i < sh->group_order_count && no < MAX_GROUPS; i++) {
        bool exists = false;
        for (int j = 0; j < no; j++) if (strcasecmp(new_order[j], sh->group_order[i]) == 0) exists = true;
        if (!exists) snprintf(new_order[no++], 128, "%.127s", sh->group_order[i]);
    }
    sh->group_order_count = no;
    for (int i = 0; i < no; i++) strcpy(sh->group_order[i], new_order[i]);

    char new_pins[MAX_PINS][128];
    int np = 0;
    for (int i = 0; i < sh->group_order_count && np < MAX_PINS; i++) {
        if (hikmah_is_taskbar_pinned(sh, sh->group_order[i])) {
            strcpy(new_pins[np++], sh->group_order[i]);
        }
    }
    sh->tb_pin_count = np;
    for (int i = 0; i < np; i++) strcpy(sh->tb_pins[i], new_pins[i]);
}

static gboolean on_dock_btn_motion(GtkWidget *btn, GdkEventMotion *ev, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    if (!sh->drag_pressed || sh->drag_btn != btn || sh->locked) return FALSE;

    if (!sh->drag_active && fabs(ev->x_root - sh->drag_start_x) > 7.0) {
        sh->drag_active = true;
        hide_preview_popup(sh);
        gtk_style_context_add_class(gtk_widget_get_style_context(btn), "dragging");
    }

    if (sh->drag_active && gtk_widget_get_window(sh->dock_box)) {
        int bx = 0, by = 0;
        gdk_window_get_origin(gtk_widget_get_window(sh->dock_box), &bx, &by);
        int local_x = (int)ev->x_root - bx;

        GList *children = gtk_container_get_children(GTK_CONTAINER(sh->dock_box));
        int cur_idx = -1, idx = 0;
        for (GList *l = children; l != NULL; l = l->next, idx++) {
            if (GTK_WIDGET(l->data) == btn) { cur_idx = idx; break; }
        }

        if (cur_idx >= 0) {
            idx = 0;
            for (GList *l = children; l != NULL; l = l->next, idx++) {
                GtkWidget *sib = GTK_WIDGET(l->data);
                if (sib == btn) continue;
                GdkRectangle alloc;
                gtk_widget_get_allocation(sib, &alloc);
                int mid = alloc.x + (alloc.width / 2);
                if ((idx < cur_idx && local_x < mid) || (idx > cur_idx && local_x > mid)) {
                    gtk_box_reorder_child(GTK_BOX(sh->dock_box), btn, idx);
                    sync_group_order_from_dock_widgets(sh);
                    break;
                }
            }
        }
        g_list_free(children);
    }
    return FALSE;
}

static gboolean on_dock_btn_release(GtkWidget *btn, GdkEventButton *ev, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    if (ev->button != 1) return FALSE;

    if (sh->drag_active && sh->drag_btn == btn) {
        gtk_style_context_remove_class(gtk_widget_get_style_context(btn), "dragging");
        sync_group_order_from_dock_widgets(sh);
        save_pins(sh);
        sh->drag_just_finished = true;
    }
    sh->drag_pressed = false;
    sh->drag_active = false;
    sh->drag_btn = NULL;
    return FALSE;
}

/* ==================== DOCK BUTTON CLICK, HOVER & CONTEXT MENU ==================== */
static gboolean on_dock_btn_enter(GtkWidget *btn, GdkEventCrossing *ev, gpointer data) {
    (void)ev;
    HikmahShell *sh = (HikmahShell *)data;
    if (sh->drag_active) return FALSE;
    const char *key = (const char *)g_object_get_data(G_OBJECT(btn), "grp-key");
    if (!key) return FALSE;
    TaskGroup *g = find_group_by_key(sh, key);
    if (!g || g->win_count <= 0) return FALSE;

    sh->pointer_in_dock_btn = true;
    snprintf(sh->pending_hover_key, sizeof(sh->pending_hover_key), "%.127s", key);
    sh->pending_hover_btn = btn;
    if (sh->preview_hide_timer) { g_source_remove(sh->preview_hide_timer); sh->preview_hide_timer = 0; }
    if (sh->preview_show_timer) g_source_remove(sh->preview_show_timer);
    sh->preview_show_timer = g_timeout_add(160, delayed_show_preview_cb, sh);
    return FALSE;
}

static gboolean on_dock_btn_leave(GtkWidget *btn, GdkEventCrossing *ev, gpointer data) {
    (void)btn;
    if (ev->detail == GDK_NOTIFY_INFERIOR) return FALSE;
    HikmahShell *sh = (HikmahShell *)data;
    sh->pointer_in_dock_btn = false;
    if (sh->preview_show_timer) { g_source_remove(sh->preview_show_timer); sh->preview_show_timer = 0; }
    schedule_hide_preview(sh);
    return FALSE;
}

static void on_dock_btn_clicked(GtkWidget *btn, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    if (sh->drag_just_finished) { sh->drag_just_finished = false; return; }
    const char *key = (const char *)g_object_get_data(G_OBJECT(btn), "grp-key");
    if (!key) return;

    TaskGroup *g = find_group_by_key(sh, key);
    if (!g) return;

    if (g->win_count == 0) {
        hikmah_hide_popups_except(sh, NULL);
        if (g->exec_cmd[0]) {
            hikmah_startmenu_record_launch(sh, g->key);
            hikmah_spawn_detached(g->exec_cmd);
        }
        return;
    }

    guint32 ts = gtk_get_current_event_time();
    if (g->win_count == 1) {
        hikmah_hide_popups_except(sh, NULL);
        WnckWindow *w = g->wins[0];
        WnckWindow *act = wnck_screen_get_active_window(sh->wnck_screen);
        if (w == act && !wnck_window_is_minimized(w)) {
            wnck_window_minimize(w);
        } else {
            if (wnck_window_is_minimized(w)) wnck_window_unminimize(w, ts);
            wnck_window_activate(w, ts);
        }
        return;
    }

    hikmah_hide_popups_except(sh, "prev");
    sh->pending_hover_btn = btn;
    snprintf(sh->pending_hover_key, sizeof(sh->pending_hover_key), "%.127s", key);
    show_preview_for_group(sh, key, btn);
}

static void on_ctx_switch_win(GtkWidget *mi, gpointer data) {
    (void)data;
    WnckWindow *w = (WnckWindow *)g_object_get_data(G_OBJECT(mi), "wnck-win");
    if (!w) return;
    guint32 ts = gtk_get_current_event_time();
    if (wnck_window_is_minimized(w)) wnck_window_unminimize(w, ts);
    wnck_window_activate(w, ts);
}

static void on_ctx_new_window(GtkWidget *mi, gpointer data) {
    (void)data;
    const char *cmd = (const char *)g_object_get_data(G_OBJECT(mi), "exec-cmd");
    if (cmd && cmd[0]) hikmah_spawn_detached(cmd);
}

static void on_ctx_pin_toggle(GtkWidget *mi, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    const char *key = (const char *)g_object_get_data(G_OBJECT(mi), "grp-key");
    if (key) hikmah_toggle_taskbar_pin(sh, key);
}

static void on_ctx_close_all(GtkWidget *mi, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    const char *key = (const char *)g_object_get_data(G_OBJECT(mi), "grp-key");
    TaskGroup *g = key ? find_group_by_key(sh, key) : NULL;
    if (!g) return;
    guint32 ts = gtk_get_current_event_time();
    for (int i = 0; i < g->win_count; i++) wnck_window_close(g->wins[i], ts);
}

static void on_ctx_end_task(GtkWidget *mi, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    const char *key = (const char *)g_object_get_data(G_OBJECT(mi), "grp-key");
    TaskGroup *g = key ? find_group_by_key(sh, key) : NULL;
    if (!g) return;

    pid_t self_pid = getpid();
    int killed_pids[MAX_GROUP_WINS];
    int kp = 0;
    for (int i = 0; i < g->win_count; i++) {
        int pid = wnck_window_get_pid(g->wins[i]);
        if (pid <= 1 || (pid_t)pid == self_pid) {
            wnck_window_close(g->wins[i], gtk_get_current_event_time());
            continue;
        }
        bool seen = false;
        for (int j = 0; j < kp; j++) if (killed_pids[j] == pid) seen = true;
        if (!seen && kp < MAX_GROUP_WINS) {
            killed_pids[kp++] = pid;
            kill((pid_t)pid, SIGTERM);
        }
    }
    for (int j = 0; j < kp; j++) {
        char cmd[96];
        snprintf(cmd, sizeof(cmd), "sleep 0.4; kill -9 %d 2>/dev/null || true", killed_pids[j]);
        hikmah_spawn_detached(cmd);
    }
}

static gboolean on_dock_btn_press(GtkWidget *btn, GdkEventButton *ev, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    const char *key = (const char *)g_object_get_data(G_OBJECT(btn), "grp-key");
    if (!key) return FALSE;

    if (ev->button == 1) {
        sh->drag_pressed = true;
        sh->drag_active = false;
        sh->drag_just_finished = false;
        sh->drag_start_x = ev->x_root;
        sh->drag_btn = btn;
        snprintf(sh->drag_key, sizeof(sh->drag_key), "%.127s", key);
        return FALSE;
    }
    if (ev->button != 3) return FALSE;

    TaskGroup *g = find_group_by_key(sh, key);
    if (!g) return FALSE;

    hide_preview_popup(sh);
    GtkWidget *menu = gtk_menu_new();

    if (g->win_count > 0) {
        for (int i = 0; i < g->win_count; i++) {
            const char *wn = wnck_window_get_name(g->wins[i]);
            char lbl[96];
            snprintf(lbl, sizeof(lbl), "•  %.72s", (wn && wn[0]) ? wn : g->display_name);
            GtkWidget *mi = gtk_menu_item_new_with_label(lbl);
            g_object_set_data(G_OBJECT(mi), "wnck-win", g->wins[i]);
            g_signal_connect(mi, "activate", G_CALLBACK(on_ctx_switch_win), sh);
            gtk_menu_shell_append(GTK_MENU_SHELL(menu), mi);
        }
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), gtk_separator_menu_item_new());
    }

    if (g->exec_cmd[0]) {
        char new_lbl[160];
        snprintf(new_lbl, sizeof(new_lbl), "%s (New Window)", g->display_name);
        GtkWidget *mi_new = gtk_menu_item_new_with_label(new_lbl);
        g_object_set_data_full(G_OBJECT(mi_new), "exec-cmd", g_strdup(g->exec_cmd), g_free);
        g_signal_connect(mi_new, "activate", G_CALLBACK(on_ctx_new_window), sh);
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), mi_new);
    }

    GtkWidget *mi_pin = gtk_menu_item_new_with_label(g->pinned ? "Unpin from Taskbar" : "Pin to Taskbar");
    g_object_set_data_full(G_OBJECT(mi_pin), "grp-key", g_strdup(g->key), g_free);
    g_signal_connect(mi_pin, "activate", G_CALLBACK(on_ctx_pin_toggle), sh);
    gtk_menu_shell_append(GTK_MENU_SHELL(menu), mi_pin);

    if (g->win_count > 0) {
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), gtk_separator_menu_item_new());

        GtkWidget *mi_ca = gtk_menu_item_new_with_label(g->win_count > 1 ? "Close All Windows" : "Close Window");
        g_object_set_data_full(G_OBJECT(mi_ca), "grp-key", g_strdup(g->key), g_free);
        g_signal_connect(mi_ca, "activate", G_CALLBACK(on_ctx_close_all), sh);
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), mi_ca);

        GtkWidget *mi_et = gtk_menu_item_new_with_label("End Task (Kill Process)");
        g_object_set_data_full(G_OBJECT(mi_et), "grp-key", g_strdup(g->key), g_free);
        g_signal_connect(mi_et, "activate", G_CALLBACK(on_ctx_end_task), sh);
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), mi_et);
    }

    g_signal_connect(menu, "deactivate", G_CALLBACK(on_generic_menu_deactivate), NULL);
    gtk_widget_show_all(menu);
    gtk_menu_popup_at_pointer(GTK_MENU(menu), (const GdkEvent *)ev);
    return TRUE;
}

/* ==================== TASKBAR OVERFLOW ARROW & POPUP WINDOW ==================== */
static void place_overflow_flush(HikmahShell *sh, int aw, int ah) {
    int bh = hikmah_effective_bar_h(sh);
    int ox = sh->mon_x + sh->mon_w - aw - 8;
    if (sh->overflow_btn && gtk_widget_get_window(sh->overflow_btn)) {
        GdkRectangle alloc;
        int wx = 0, wy = 0;
        gtk_widget_get_allocation(sh->overflow_btn, &alloc);
        gdk_window_get_origin(gtk_widget_get_window(sh->overflow_btn), &wx, &wy);
        ox = wx + alloc.x + (alloc.width / 2) - (aw / 2);
    }
    if (ox < sh->mon_x + 4) ox = sh->mon_x + 4;
    if (ox + aw > sh->mon_x + sh->mon_w - 4) ox = sh->mon_x + sh->mon_w - aw - 4;
    int oy = sh->mon_y + sh->mon_h - bh - ah;
    if (oy < sh->mon_y) oy = sh->mon_y;
    gtk_window_move(GTK_WINDOW(sh->overflow_win), ox, oy);
}

static void on_ov_size_allocate(GtkWidget *w, GdkRectangle *alloc, gpointer data) {
    (void)w;
    HikmahShell *sh = (HikmahShell *)data;
    if (!gtk_widget_get_visible(sh->overflow_win)) return;
    if (alloc->width != sh->ov_last_w || alloc->height != sh->ov_last_h) {
        sh->ov_last_w = alloc->width;
        sh->ov_last_h = alloc->height;
        place_overflow_flush(sh, alloc->width, alloc->height);
    }
}

static gboolean ov_post_show_idle(gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    if (sh->overflow_win && gtk_widget_get_visible(sh->overflow_win)) {
        int aw = 0, ah = 0;
        gtk_window_get_size(GTK_WINDOW(sh->overflow_win), &aw, &ah);
        if (aw > 0 && ah > 0) place_overflow_flush(sh, aw, ah);
    }
    return G_SOURCE_REMOVE;
}

static void hide_overflow_popup(HikmahShell *sh) {
    if (sh->overflow_focus_hide_timer) {
        g_source_remove(sh->overflow_focus_hide_timer);
        sh->overflow_focus_hide_timer = 0;
    }
    sh->overflow_ctx_open = false;
    sh->ov_last_w = 0;
    sh->ov_last_h = 0;
    if (sh->overflow_win && gtk_widget_get_visible(sh->overflow_win)) {
        gtk_widget_hide(sh->overflow_win);
        sh->last_overflow_close_us = g_get_monotonic_time();
    }
    if (sh->overflow_btn) {
        gtk_style_context_remove_class(gtk_widget_get_style_context(sh->overflow_btn), "active");
    }
}

static gboolean ov_check_inactive_cb(gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    sh->overflow_focus_hide_timer = 0;
    if (sh->overflow_ctx_open || !sh->overflow_win || !gtk_widget_get_visible(sh->overflow_win))
        return G_SOURCE_REMOVE;
    if ((g_get_monotonic_time() - sh->overflow_opened_us) < 260000) return G_SOURCE_REMOVE;
    if (!gtk_window_is_active(GTK_WINDOW(sh->overflow_win)) &&
        !gtk_window_has_toplevel_focus(GTK_WINDOW(sh->overflow_win))) {
        hide_overflow_popup(sh);
    }
    return G_SOURCE_REMOVE;
}

static void on_ov_notify_is_active(GObject *obj, GParamSpec *pspec, gpointer data) {
    (void)obj; (void)pspec;
    HikmahShell *sh = (HikmahShell *)data;
    if (sh->overflow_ctx_open || !gtk_widget_get_visible(sh->overflow_win)) return;
    if (!gtk_window_is_active(GTK_WINDOW(sh->overflow_win))) {
        if (sh->overflow_focus_hide_timer) g_source_remove(sh->overflow_focus_hide_timer);
        sh->overflow_focus_hide_timer = g_timeout_add(110, ov_check_inactive_cb, sh);
    } else if (sh->overflow_focus_hide_timer) {
        g_source_remove(sh->overflow_focus_hide_timer);
        sh->overflow_focus_hide_timer = 0;
    }
}

static gboolean on_ov_key(GtkWidget *w, GdkEventKey *ev, gpointer data) {
    (void)w;
    if (ev->keyval == GDK_KEY_Escape) { hide_overflow_popup((HikmahShell *)data); return TRUE; }
    return FALSE;
}

static void on_ov_ctx_deactivate(GtkWidget *menu, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    sh->overflow_ctx_open = false;
    hikmah_destroy_menu_deferred(menu);
    if (sh->overflow_win && gtk_widget_get_visible(sh->overflow_win)) {
        gtk_window_present_with_time(GTK_WINDOW(sh->overflow_win), GDK_CURRENT_TIME);
    }
}

static void on_ov_item_clicked(GtkWidget *btn, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    const char *key = (const char *)g_object_get_data(G_OBJECT(btn), "grp-key");
    hide_overflow_popup(sh);
    if (!key) return;

    TaskGroup *g = find_group_by_key(sh, key);
    if (!g) return;
    if (g->win_count == 0) {
        if (g->exec_cmd[0]) {
            hikmah_startmenu_record_launch(sh, g->key);
            hikmah_spawn_detached(g->exec_cmd);
        }
        return;
    }
    guint32 ts = gtk_get_current_event_time();
    WnckWindow *w = g->wins[0];
    WnckWindow *act = wnck_screen_get_active_window(sh->wnck_screen);
    if (g->win_count == 1 && w == act && !wnck_window_is_minimized(w)) {
        wnck_window_minimize(w);
    } else {
        /* Pick first non-active window if multiple, or unminimize/activate */
        if (g->win_count > 1 && w == act) w = g->wins[1];
        if (wnck_window_is_minimized(w)) wnck_window_unminimize(w, ts);
        wnck_window_activate(w, ts);
    }
}

static gboolean on_ov_item_rclick(GtkWidget *btn, GdkEventButton *ev, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    if (ev->button != 3) return FALSE;
    const char *key = (const char *)g_object_get_data(G_OBJECT(btn), "grp-key");
    TaskGroup *g = key ? find_group_by_key(sh, key) : NULL;
    if (!g) return FALSE;

    GtkWidget *menu = gtk_menu_new();
    if (g->win_count > 0) {
        for (int i = 0; i < g->win_count; i++) {
            const char *wn = wnck_window_get_name(g->wins[i]);
            char lbl[96];
            snprintf(lbl, sizeof(lbl), "•  %.72s", (wn && wn[0]) ? wn : g->display_name);
            GtkWidget *mi = gtk_menu_item_new_with_label(lbl);
            g_object_set_data(G_OBJECT(mi), "wnck-win", g->wins[i]);
            g_signal_connect(mi, "activate", G_CALLBACK(on_ctx_switch_win), sh);
            gtk_menu_shell_append(GTK_MENU_SHELL(menu), mi);
        }
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), gtk_separator_menu_item_new());
    }
    if (g->exec_cmd[0]) {
        char new_lbl[160];
        snprintf(new_lbl, sizeof(new_lbl), "%s (New Window)", g->display_name);
        GtkWidget *mi_new = gtk_menu_item_new_with_label(new_lbl);
        g_object_set_data_full(G_OBJECT(mi_new), "exec-cmd", g_strdup(g->exec_cmd), g_free);
        g_signal_connect(mi_new, "activate", G_CALLBACK(on_ctx_new_window), sh);
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), mi_new);
    }
    GtkWidget *mi_pin = gtk_menu_item_new_with_label(g->pinned ? "Unpin from Taskbar" : "Pin to Taskbar");
    g_object_set_data_full(G_OBJECT(mi_pin), "grp-key", g_strdup(g->key), g_free);
    g_signal_connect(mi_pin, "activate", G_CALLBACK(on_ctx_pin_toggle), sh);
    gtk_menu_shell_append(GTK_MENU_SHELL(menu), mi_pin);

    if (g->win_count > 0) {
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), gtk_separator_menu_item_new());
        GtkWidget *mi_ca = gtk_menu_item_new_with_label(g->win_count > 1 ? "Close All Windows" : "Close Window");
        g_object_set_data_full(G_OBJECT(mi_ca), "grp-key", g_strdup(g->key), g_free);
        g_signal_connect(mi_ca, "activate", G_CALLBACK(on_ctx_close_all), sh);
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), mi_ca);

        GtkWidget *mi_et = gtk_menu_item_new_with_label("End Task (Kill Process)");
        g_object_set_data_full(G_OBJECT(mi_et), "grp-key", g_strdup(g->key), g_free);
        g_signal_connect(mi_et, "activate", G_CALLBACK(on_ctx_end_task), sh);
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), mi_et);
    }

    sh->overflow_ctx_open = true;
    g_signal_connect(menu, "deactivate", G_CALLBACK(on_ov_ctx_deactivate), sh);
    gtk_widget_show_all(menu);
    gtk_menu_popup_at_pointer(GTK_MENU(menu), (const GdkEvent *)ev);
    return TRUE;
}

static void populate_overflow_popup(HikmahShell *sh) {
    if (!sh->overflow_box) return;
    GList *old = gtk_container_get_children(GTK_CONTAINER(sh->overflow_box));
    for (GList *l = old; l != NULL; l = l->next) gtk_widget_destroy(GTK_WIDGET(l->data));
    g_list_free(old);

    int ov_cnt = sh->group_count - sh->overflow_start_idx;
    if (ov_cnt <= 0) {
        hide_overflow_popup(sh);
        return;
    }

    char hbuf[48];
    snprintf(hbuf, sizeof(hbuf), "More Apps (%d)", ov_cnt);
    if (sh->overflow_hdr_lbl) gtk_label_set_text(GTK_LABEL(sh->overflow_hdr_lbl), hbuf);

    for (int i = sh->overflow_start_idx; i < sh->group_count; i++) {
        TaskGroup *g = &sh->groups[i];
        GtkWidget *btn = gtk_button_new();
        gtk_button_set_relief(GTK_BUTTON(btn), GTK_RELIEF_NONE);
        gtk_widget_set_can_focus(btn, FALSE);
        GtkStyleContext *sc = gtk_widget_get_style_context(btn);
        gtk_style_context_add_class(sc, "ov-row-btn");
        if (g->win_count > 0) {
            gtk_style_context_add_class(sc, g->has_active ? "active" : "running");
        }

        GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
        GtkWidget *ic = NULL;
        if (hikmah_find_app_by_id(sh, g->key) != NULL) {
            ic = hikmah_make_icon(g->icon_name, 20);
        } else if (g->win_count > 0) {
            GdkPixbuf *wpb = wnck_window_get_icon(g->wins[0]);
            if (wpb) {
                GdkPixbuf *sp = gdk_pixbuf_scale_simple(wpb, 20, 20, GDK_INTERP_BILINEAR);
                ic = gtk_image_new_from_pixbuf(sp ? sp : wpb);
                if (sp) g_object_unref(sp);
            }
        }
        if (!ic) ic = hikmah_make_icon(g->icon_name, 20);

        GtkWidget *lbl = gtk_label_new(g->display_name);
        gtk_label_set_xalign(GTK_LABEL(lbl), 0.0f);
        gtk_label_set_ellipsize(GTK_LABEL(lbl), PANGO_ELLIPSIZE_END);
        gtk_box_pack_start(GTK_BOX(row), ic, FALSE, FALSE, 0);
        gtk_box_pack_start(GTK_BOX(row), lbl, TRUE, TRUE, 0);

        if (g->win_count > 1) {
            char cb[12];
            snprintf(cb, sizeof(cb), "(%d)", g->win_count);
            GtkWidget *cl = gtk_label_new(cb);
            gtk_style_context_add_class(gtk_widget_get_style_context(cl), "dock-count");
            gtk_box_pack_end(GTK_BOX(row), cl, FALSE, FALSE, 0);
        }
        gtk_container_add(GTK_CONTAINER(btn), row);

        g_object_set_data_full(G_OBJECT(btn), "grp-key", g_strdup(g->key), g_free);
        g_signal_connect(btn, "clicked",            G_CALLBACK(on_ov_item_clicked), sh);
        g_signal_connect(btn, "button-press-event", G_CALLBACK(on_ov_item_rclick), sh);
        gtk_box_pack_start(GTK_BOX(sh->overflow_box), btn, FALSE, FALSE, 0);
    }
    gtk_widget_show_all(sh->overflow_box);
}

static void on_overflow_btn_clicked(GtkWidget *btn, gpointer data) {
    (void)btn;
    HikmahShell *sh = (HikmahShell *)data;
    if (gtk_widget_get_visible(sh->overflow_win)) {
        hide_overflow_popup(sh);
        return;
    }
    if ((g_get_monotonic_time() - sh->last_overflow_close_us) < 220000) return;
    if (sh->overflow_start_idx >= sh->group_count) return;

    hikmah_hide_popups_except(sh, "overflow");
    sh->overflow_opened_us = g_get_monotonic_time();
    populate_overflow_popup(sh);

    int ov_cnt = sh->group_count - sh->overflow_start_idx;
    int ow = 236;
    int oh = ov_cnt * 36 + 44;
    if (oh > 360) oh = 360;
    if (oh < 84)  oh = 84;

    sh->ov_last_w = 0;
    sh->ov_last_h = 0;
    gtk_widget_set_size_request(sh->overflow_win, ow, oh);
    gtk_window_resize(GTK_WINDOW(sh->overflow_win), ow, oh);
    place_overflow_flush(sh, ow, oh);
    gtk_widget_show_all(sh->overflow_win);
    g_idle_add(ov_post_show_idle, sh);
    gtk_window_present_with_time(GTK_WINDOW(sh->overflow_win), GDK_CURRENT_TIME);
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->overflow_btn), "active");
}

static void build_overflow_popup(HikmahShell *sh) {
    sh->overflow_win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_widget_set_name(sh->overflow_win, "hikmah-overflow-popup");
    gtk_window_set_decorated(GTK_WINDOW(sh->overflow_win), FALSE);
    gtk_window_set_type_hint(GTK_WINDOW(sh->overflow_win), GDK_WINDOW_TYPE_HINT_NORMAL);
    gtk_window_set_gravity(GTK_WINDOW(sh->overflow_win), GDK_GRAVITY_NORTH_WEST);
    gtk_window_set_skip_taskbar_hint(GTK_WINDOW(sh->overflow_win), TRUE);
    gtk_window_set_skip_pager_hint(GTK_WINDOW(sh->overflow_win), TRUE);
    gtk_window_set_keep_above(GTK_WINDOW(sh->overflow_win), TRUE);
    gtk_window_set_resizable(GTK_WINDOW(sh->overflow_win), FALSE);
    gtk_window_stick(GTK_WINDOW(sh->overflow_win));

    g_signal_connect(sh->overflow_win, "notify::is-active", G_CALLBACK(on_ov_notify_is_active), sh);
    g_signal_connect(sh->overflow_win, "key-press-event",   G_CALLBACK(on_ov_key), sh);
    g_signal_connect(sh->overflow_win, "size-allocate",     G_CALLBACK(on_ov_size_allocate), sh);

    GtkWidget *root = gtk_box_new(GTK_ORIENTATION_VERTICAL, 4);
    gtk_container_set_border_width(GTK_CONTAINER(root), 6);
    gtk_container_add(GTK_CONTAINER(sh->overflow_win), root);

    sh->overflow_hdr_lbl = gtk_label_new("More Apps");
    gtk_label_set_xalign(GTK_LABEL(sh->overflow_hdr_lbl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->overflow_hdr_lbl), "ov-hdr");
    gtk_box_pack_start(GTK_BOX(root), sh->overflow_hdr_lbl, FALSE, FALSE, 0);

    GtkWidget *scroll = gtk_scrolled_window_new(NULL, NULL);
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(scroll), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);
    gtk_style_context_add_class(gtk_widget_get_style_context(scroll), "ov-list-pane");
    sh->overflow_box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 1);
    gtk_container_add(GTK_CONTAINER(scroll), sh->overflow_box);
    gtk_box_pack_start(GTK_BOX(root), scroll, TRUE, TRUE, 0);
}

static void hikmah_rebuild_dock_now(HikmahShell *sh) {
    if (!sh->dock_box || sh->drag_active) return;

    if (sh->preview_show_timer) { g_source_remove(sh->preview_show_timer); sh->preview_show_timer = 0; }
    sh->pending_hover_btn = NULL;
    sh->pending_hover_key[0] = 0;

    TaskGroup temp[MAX_GROUPS];
    int tcnt = 0;

    for (int i = 0; i < sh->tb_pin_count && tcnt < MAX_GROUPS; i++) {
        TaskGroup *g = &temp[tcnt++];
        memset(g, 0, sizeof(*g));
        snprintf(g->key, sizeof(g->key), "%.127s", sh->tb_pins[i]);
        g->pinned = true;
        g->all_minimized = true;
        const AppEntry *ae = hikmah_find_app_by_id(sh, g->key);
        if (ae) {
            snprintf(g->display_name, sizeof(g->display_name), "%.127s", ae->name);
            snprintf(g->exec_cmd,     sizeof(g->exec_cmd),     "%.511s", ae->exec);
            snprintf(g->icon_name,    sizeof(g->icon_name),    "%.127s", ae->icon);
        } else if (strcasecmp(g->key, "thunar") == 0) {
            snprintf(g->display_name, sizeof(g->display_name), "Thunar File Manager");
            snprintf(g->exec_cmd,     sizeof(g->exec_cmd),     "/usr/bin/thunar");
            snprintf(g->icon_name,    sizeof(g->icon_name),    "system-file-manager");
        } else {
            snprintf(g->display_name, sizeof(g->display_name), "%.127s", g->key);
            snprintf(g->exec_cmd,     sizeof(g->exec_cmd),     "%.127s", g->key);
            snprintf(g->icon_name,    sizeof(g->icon_name),    "%.127s", g->key);
        }
        ensure_in_order(sh, g->key);
    }

    WnckWindow *active = sh->wnck_screen ? wnck_screen_get_active_window(sh->wnck_screen) : NULL;
    GList *wins = sh->wnck_screen ? wnck_screen_get_windows(sh->wnck_screen) : NULL;

    for (GList *l = wins; l != NULL; l = l->next) {
        WnckWindow *w = (WnckWindow *)l->data;
        if (wnck_window_is_skip_tasklist(w)) continue;
        WnckWindowType wt = wnck_window_get_window_type(w);
        if (wt == WNCK_WINDOW_DESKTOP || wt == WNCK_WINDOW_DOCK) continue;

        const AppEntry *ae = match_window_to_app(sh, w);
        char gkey[128] = "";
        if (ae) {
            snprintf(gkey, sizeof(gkey), "%.127s", ae->id);
        } else {
            const char *cls = wnck_window_get_class_group_name(w);
            if (!cls || !cls[0]) cls = wnck_window_get_class_instance_name(w);
            if (!cls || !cls[0]) cls = "window";
            str_tolower_copy(gkey, sizeof(gkey), cls);
        }

        TaskGroup *g = NULL;
        for (int i = 0; i < tcnt; i++) {
            if (strcasecmp(temp[i].key, gkey) == 0) { g = &temp[i]; break; }
        }
        if (!g && tcnt < MAX_GROUPS) {
            g = &temp[tcnt++];
            memset(g, 0, sizeof(*g));
            snprintf(g->key, sizeof(g->key), "%.127s", gkey);
            g->pinned = hikmah_is_taskbar_pinned(sh, gkey);
            g->all_minimized = true;
            if (ae) {
                snprintf(g->display_name, sizeof(g->display_name), "%.127s", ae->name);
                snprintf(g->exec_cmd,     sizeof(g->exec_cmd),     "%.511s", ae->exec);
                snprintf(g->icon_name,    sizeof(g->icon_name),    "%.127s", ae->icon);
            } else {
                const char *wn = wnck_window_get_name(w);
                snprintf(g->display_name, sizeof(g->display_name), "%.127s", (wn && wn[0]) ? wn : gkey);
                snprintf(g->exec_cmd, sizeof(g->exec_cmd), "%.127s", gkey);
                snprintf(g->icon_name, sizeof(g->icon_name), "%.127s", gkey);
            }
            ensure_in_order(sh, g->key);
        }

        if (g && g->win_count < MAX_GROUP_WINS) {
            g->wins[g->win_count++] = w;
            if (!wnck_window_is_minimized(w)) g->all_minimized = false;
            if (w == active && !wnck_window_is_minimized(w)) g->has_active = true;
        }
    }

    sh->group_count = 0;
    for (int oi = 0; oi < sh->group_order_count && sh->group_count < MAX_GROUPS; oi++) {
        for (int ti = 0; ti < tcnt; ti++) {
            if (strcasecmp(temp[ti].key, sh->group_order[oi]) == 0) {
                sh->groups[sh->group_count++] = temp[ti];
                break;
            }
        }
    }

    GList *old = gtk_container_get_children(GTK_CONTAINER(sh->dock_box));
    for (GList *l = old; l != NULL; l = l->next) gtk_widget_destroy(GTK_WIDGET(l->data));
    g_list_free(old);

    /* Compute how many compact dock icons fit cleanly before showing Overflow Arrow (▴) */
    int start_w = sh->start_btn ? gtk_widget_get_allocated_width(sh->start_btn) : 0;
    if (start_w < 24) start_w = sh->bar_h + 6;
    int tray_w = sh->tray_box ? gtk_widget_get_allocated_width(sh->tray_box) : 0;
    if (tray_w < 60) tray_w = 124;
    int avail_w = sh->mon_w - start_w - tray_w - 14;
    if (avail_w < 80) avail_w = 80;

    int base_slot = (sh->icon_px + 10) + 5;
    int total_need = 0;
    for (int i = 0; i < sh->group_count; i++) {
        total_need += (sh->groups[i].win_count > 1) ? (base_slot + 11) : base_slot;
    }

    int visible_count = sh->group_count;
    if (total_need > avail_w) {
        int lim = avail_w - 34; /* Reserve space for the ▴ overflow arrow button */
        int used = 0;
        visible_count = 0;
        for (int i = 0; i < sh->group_count; i++) {
            int sw = (sh->groups[i].win_count > 1) ? (base_slot + 11) : base_slot;
            if (visible_count > 0 && (used + sw) > lim) break;
            used += sw;
            visible_count++;
        }
    }
    sh->overflow_start_idx = visible_count;

    if (sh->overflow_btn) {
        int extra = sh->group_count - visible_count;
        if (extra > 0) {
            char tip[48];
            snprintf(tip, sizeof(tip), "%d more app%s", extra, extra == 1 ? "" : "s");
            gtk_widget_set_tooltip_text(sh->overflow_btn, tip);
            gtk_widget_show(sh->overflow_btn);
            if (sh->overflow_win && gtk_widget_get_visible(sh->overflow_win)) {
                populate_overflow_popup(sh);
            }
        } else {
            gtk_widget_hide(sh->overflow_btn);
            hide_overflow_popup(sh);
        }
    }

    for (int i = 0; i < visible_count; i++) {
        TaskGroup *g = &sh->groups[i];
        GtkWidget *btn = gtk_button_new();
        gtk_button_set_relief(GTK_BUTTON(btn), GTK_RELIEF_NONE);
        gtk_widget_set_can_focus(btn, FALSE);
        /* Only show tooltip for non-running pinned icons (running icons use Live Hover Preview!) */
        if (g->win_count == 0) {
            gtk_widget_set_tooltip_text(btn, g->display_name);
        }
        gtk_widget_add_events(btn,
            GDK_ENTER_NOTIFY_MASK | GDK_LEAVE_NOTIFY_MASK |
            GDK_BUTTON_PRESS_MASK | GDK_BUTTON_RELEASE_MASK | GDK_POINTER_MOTION_MASK);

        GtkStyleContext *sc = gtk_widget_get_style_context(btn);
        gtk_style_context_add_class(sc, "dock-btn");
        if (g->win_count > 0) {
            if (g->has_active) gtk_style_context_add_class(sc, "active");
            else if (g->all_minimized) gtk_style_context_add_class(sc, "minimized");
            else gtk_style_context_add_class(sc, "running");
            if (g->win_count > 1) gtk_style_context_add_class(sc, "multi");
        }

        GtkWidget *content = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 3);
        gtk_widget_set_halign(content, GTK_ALIGN_CENTER);

        GtkWidget *ic = NULL;
        if (hikmah_find_app_by_id(sh, g->key) != NULL) {
            ic = hikmah_make_icon(g->icon_name, sh->icon_px);
        } else if (g->win_count > 0) {
            GdkPixbuf *wpb = wnck_window_get_icon(g->wins[0]);
            if (wpb) {
                GdkPixbuf *sc_pb = gdk_pixbuf_scale_simple(wpb, sh->icon_px, sh->icon_px, GDK_INTERP_BILINEAR);
                ic = gtk_image_new_from_pixbuf(sc_pb ? sc_pb : wpb);
                if (sc_pb) g_object_unref(sc_pb);
            }
        }
        if (!ic) ic = hikmah_make_icon(g->icon_name, sh->icon_px);
        gtk_box_pack_start(GTK_BOX(content), ic, FALSE, FALSE, 0);

        if (g->win_count > 1) {
            char cbuf[8];
            snprintf(cbuf, sizeof(cbuf), "%d", g->win_count);
            GtkWidget *clbl = gtk_label_new(cbuf);
            gtk_style_context_add_class(gtk_widget_get_style_context(clbl), "dock-count");
            gtk_box_pack_start(GTK_BOX(content), clbl, FALSE, FALSE, 0);
        }
        gtk_container_add(GTK_CONTAINER(btn), content);

        g_object_set_data_full(G_OBJECT(btn), "grp-key", g_strdup(g->key), g_free);
        g_signal_connect(btn, "clicked",              G_CALLBACK(on_dock_btn_clicked), sh);
        g_signal_connect(btn, "button-press-event",   G_CALLBACK(on_dock_btn_press), sh);
        g_signal_connect(btn, "motion-notify-event",  G_CALLBACK(on_dock_btn_motion), sh);
        g_signal_connect(btn, "button-release-event", G_CALLBACK(on_dock_btn_release), sh);
        g_signal_connect(btn, "enter-notify-event",   G_CALLBACK(on_dock_btn_enter), sh);
        g_signal_connect(btn, "leave-notify-event",   G_CALLBACK(on_dock_btn_leave), sh);

        gtk_box_pack_start(GTK_BOX(sh->dock_box), btn, FALSE, FALSE, 0);
    }

    gtk_widget_show_all(sh->dock_box);
}

static gboolean rebuild_dock_idle_cb(gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    sh->rebuild_idle_id = 0;
    hikmah_rebuild_dock_now(sh);
    return G_SOURCE_REMOVE;
}

void hikmah_schedule_rebuild_dock(HikmahShell *sh) {
    if (sh->rebuild_idle_id == 0) {
        sh->rebuild_idle_id = g_idle_add(rebuild_dock_idle_cb, sh);
    }
}

/* ==================== FLUSH CALENDAR + NOTIFICATION CENTER ==================== */
static void place_cal_flush(HikmahShell *sh, int aw, int ah) {
    int bh = hikmah_effective_bar_h(sh);
    int cx = sh->mon_x + sh->mon_w - aw - 6;
    int cy = sh->mon_y + sh->mon_h - bh - ah - 6;
    if (cx < sh->mon_x) cx = sh->mon_x;
    if (cy < sh->mon_y) cy = sh->mon_y;
    gtk_window_move(GTK_WINDOW(sh->cal_win), cx, cy);
}

static void on_cal_size_allocate(GtkWidget *w, GdkRectangle *alloc, gpointer data) {
    (void)w;
    HikmahShell *sh = (HikmahShell *)data;
    if (!gtk_widget_get_visible(sh->cal_win)) return;
    if (alloc->width != sh->cal_last_placed_w || alloc->height != sh->cal_last_placed_h) {
        sh->cal_last_placed_w = alloc->width;
        sh->cal_last_placed_h = alloc->height;
        place_cal_flush(sh, alloc->width, alloc->height);
    }
}

static gboolean cal_post_show_place_idle(gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    if (sh->cal_win && gtk_widget_get_visible(sh->cal_win)) {
        int aw = 0, ah = 0;
        gtk_window_get_size(GTK_WINDOW(sh->cal_win), &aw, &ah);
        if (aw > 0 && ah > 0) place_cal_flush(sh, aw, ah);
    }
    return G_SOURCE_REMOVE;
}

static void update_notif_badge(HikmahShell *sh) {
    if (!sh->notif_badge_lbl) return;
    if (sh->notif_count > 0 && !sh->dnd_enabled) {
        char buf[16];
        snprintf(buf, sizeof(buf), "%d", sh->notif_count);
        gtk_label_set_text(GTK_LABEL(sh->notif_badge_lbl), buf);
        gtk_widget_show_all(sh->notif_badge_lbl);
    } else {
        gtk_widget_hide(sh->notif_badge_lbl);
    }
}

static void on_notif_dismiss(GtkWidget *btn, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    guint32 nid = GPOINTER_TO_UINT(g_object_get_data(G_OBJECT(btn), "nid"));
    for (int i = 0; i < sh->notif_count; i++) {
        if (sh->notifs[i].id == nid) {
            for (int j = i; j + 1 < sh->notif_count; j++) sh->notifs[j] = sh->notifs[j + 1];
            sh->notif_count--;
            break;
        }
    }
    rebuild_notif_list_ui(sh);
    update_notif_badge(sh);
}

static void on_notif_clear_all(GtkWidget *btn, gpointer data) {
    (void)btn;
    HikmahShell *sh = (HikmahShell *)data;
    sh->notif_count = 0;
    rebuild_notif_list_ui(sh);
    update_notif_badge(sh);
}

static gboolean on_dnd_state_set(GtkSwitch *sw, gboolean state, gpointer data) {
    (void)sw;
    HikmahShell *sh = (HikmahShell *)data;
    sh->dnd_enabled = (state != FALSE);
    hikmah_save_config(sh);
    update_notif_badge(sh);
    return FALSE;
}

static void rebuild_notif_list_ui(HikmahShell *sh) {
    if (!sh->notif_list_box) return;
    GList *ch = gtk_container_get_children(GTK_CONTAINER(sh->notif_list_box));
    for (GList *l = ch; l != NULL; l = l->next) gtk_widget_destroy(GTK_WIDGET(l->data));
    g_list_free(ch);

    if (sh->notif_count == 0) {
        GtkWidget *empty = gtk_label_new("No Notifications");
        gtk_style_context_add_class(gtk_widget_get_style_context(empty), "notif-body");
        gtk_widget_set_halign(empty, GTK_ALIGN_CENTER);
        gtk_box_pack_start(GTK_BOX(sh->notif_list_box), empty, TRUE, TRUE, 24);
    } else {
        for (int i = sh->notif_count - 1; i >= 0; i--) {
            NotifItem *ni = &sh->notifs[i];
            GtkWidget *card = gtk_box_new(GTK_ORIENTATION_VERTICAL, 2);
            gtk_style_context_add_class(gtk_widget_get_style_context(card), "notif-card");

            GtkWidget *top = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 4);
            char htxt[180];
            snprintf(htxt, sizeof(htxt), "%s  •  %s", ni->app_name[0] ? ni->app_name : "System", ni->time_str);
            GtkWidget *hlbl = gtk_label_new(htxt);
            gtk_label_set_xalign(GTK_LABEL(hlbl), 0.0f);
            gtk_label_set_ellipsize(GTK_LABEL(hlbl), PANGO_ELLIPSIZE_END);
            gtk_style_context_add_class(gtk_widget_get_style_context(hlbl), "notif-hdr");

            GtkWidget *xbtn = gtk_button_new_with_label("×");
            gtk_button_set_relief(GTK_BUTTON(xbtn), GTK_RELIEF_NONE);
            gtk_widget_set_can_focus(xbtn, FALSE);
            gtk_style_context_add_class(gtk_widget_get_style_context(xbtn), "prev-close");
            g_object_set_data(G_OBJECT(xbtn), "nid", GUINT_TO_POINTER(ni->id));
            g_signal_connect(xbtn, "clicked", G_CALLBACK(on_notif_dismiss), sh);

            gtk_box_pack_start(GTK_BOX(top), hlbl, TRUE, TRUE, 0);
            gtk_box_pack_end(GTK_BOX(top), xbtn, FALSE, FALSE, 0);
            gtk_box_pack_start(GTK_BOX(card), top, FALSE, FALSE, 0);

            if (ni->summary[0]) {
                GtkWidget *slbl = gtk_label_new(ni->summary);
                gtk_label_set_xalign(GTK_LABEL(slbl), 0.0f);
                gtk_label_set_line_wrap(GTK_LABEL(slbl), TRUE);
                gtk_style_context_add_class(gtk_widget_get_style_context(slbl), "notif-hdr");
                gtk_box_pack_start(GTK_BOX(card), slbl, FALSE, FALSE, 0);
            }
            if (ni->body[0]) {
                GtkWidget *blbl = gtk_label_new(ni->body);
                gtk_label_set_xalign(GTK_LABEL(blbl), 0.0f);
                gtk_label_set_line_wrap(GTK_LABEL(blbl), TRUE);
                gtk_style_context_add_class(gtk_widget_get_style_context(blbl), "notif-body");
                gtk_box_pack_start(GTK_BOX(card), blbl, FALSE, FALSE, 0);
            }
            gtk_box_pack_start(GTK_BOX(sh->notif_list_box), card, FALSE, FALSE, 0);
        }
    }
    gtk_widget_show_all(sh->notif_list_box);
}

static const gchar NOTIF_INTROSPECT_XML[] =
    "<node>"
    "  <interface name='org.freedesktop.Notifications'>"
    "    <method name='GetCapabilities'><arg type='as' name='caps' direction='out'/></method>"
    "    <method name='Notify'>"
    "      <arg type='s' name='app_name' direction='in'/>"
    "      <arg type='u' name='replaces_id' direction='in'/>"
    "      <arg type='s' name='app_icon' direction='in'/>"
    "      <arg type='s' name='summary' direction='in'/>"
    "      <arg type='s' name='body' direction='in'/>"
    "      <arg type='as' name='actions' direction='in'/>"
    "      <arg type='a{sv}' name='hints' direction='in'/>"
    "      <arg type='i' name='expire_timeout' direction='in'/>"
    "      <arg type='u' name='id' direction='out'/>"
    "    </method>"
    "    <method name='CloseNotification'><arg type='u' name='id' direction='in'/></method>"
    "    <method name='GetServerInformation'>"
    "      <arg type='s' name='name' direction='out'/>"
    "      <arg type='s' name='vendor' direction='out'/>"
    "      <arg type='s' name='version' direction='out'/>"
    "      <arg type='s' name='spec_version' direction='out'/>"
    "    </method>"
    "  </interface>"
    "</node>";

static void handle_notif_method(GDBusConnection *conn, const gchar *sender, const gchar *obj_path,
                                const gchar *iface, const gchar *method, GVariant *params,
                                GDBusMethodInvocation *inv, gpointer user_data) {
    (void)conn; (void)sender; (void)obj_path; (void)iface;
    HikmahShell *sh = (HikmahShell *)user_data;

    if (strcmp(method, "GetCapabilities") == 0) {
        GVariantBuilder b;
        g_variant_builder_init(&b, G_VARIANT_TYPE("as"));
        g_variant_builder_add(&b, "s", "body");
        g_dbus_method_invocation_return_value(inv, g_variant_new("(as)", &b));
    } else if (strcmp(method, "GetServerInformation") == 0) {
        g_dbus_method_invocation_return_value(inv,
            g_variant_new("(ssss)", "Hikmah Notification Center", "Hikmah OS", "2.0", "1.2"));
    } else if (strcmp(method, "Notify") == 0) {
        const gchar *app_name = "", *app_icon = "", *summary = "", *body = "";
        guint32 replaces_id = 0;
        gint32 timeout = -1;
        GVariant *actions = NULL, *hints = NULL;
        g_variant_get(params, "(&su&s&s&s@as@a{sv}i)",
                      &app_name, &replaces_id, &app_icon, &summary, &body, &actions, &hints, &timeout);
        if (actions) g_variant_unref(actions);
        if (hints) g_variant_unref(hints);

        guint32 nid = (replaces_id > 0) ? replaces_id : (++sh->next_notif_id);
        if (sh->notif_count >= MAX_NOTIFS) {
            memmove(&sh->notifs[0], &sh->notifs[1], sizeof(NotifItem) * (MAX_NOTIFS - 1));
            sh->notif_count = MAX_NOTIFS - 1;
        }
        NotifItem *ni = &sh->notifs[sh->notif_count++];
        memset(ni, 0, sizeof(*ni));
        ni->id = nid;
        snprintf(ni->app_name, sizeof(ni->app_name), "%.95s", app_name ? app_name : "Hikmah OS");
        snprintf(ni->summary,  sizeof(ni->summary),  "%.159s", summary ? summary : "");
        snprintf(ni->body,     sizeof(ni->body),     "%.319s", body ? body : "");
        time_t now = time(NULL);
        struct tm *tm = localtime(&now);
        if (tm) strftime(ni->time_str, sizeof(ni->time_str), "%I:%M %p", tm);

        rebuild_notif_list_ui(sh);
        update_notif_badge(sh);
        g_dbus_method_invocation_return_value(inv, g_variant_new("(u)", nid));
    } else if (strcmp(method, "CloseNotification") == 0) {
        g_dbus_method_invocation_return_value(inv, NULL);
    }
}

static const GDBusInterfaceVTable NOTIF_VTABLE = { handle_notif_method, NULL, NULL, { 0 } };

static void on_dbus_acquired(GDBusConnection *conn, const gchar *name, gpointer data) {
    (void)name;
    GDBusNodeInfo *info = g_dbus_node_info_new_for_xml(NOTIF_INTROSPECT_XML, NULL);
    if (info && info->interfaces && info->interfaces[0]) {
        g_dbus_connection_register_object(conn, "/org/freedesktop/Notifications",
                                          info->interfaces[0], &NOTIF_VTABLE, data, NULL, NULL);
    }
    if (info) g_dbus_node_info_unref(info);
}

static void hide_calendar_flyout(HikmahShell *sh) {
    if (sh->cal_focus_hide_timer) {
        g_source_remove(sh->cal_focus_hide_timer);
        sh->cal_focus_hide_timer = 0;
    }
    sh->cal_last_placed_w = 0;
    sh->cal_last_placed_h = 0;
    if (sh->cal_win && gtk_widget_get_visible(sh->cal_win)) {
        gtk_widget_hide(sh->cal_win);
        sh->last_cal_close_us = g_get_monotonic_time();
    }
}

static gboolean cal_focus_hide_cb(gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    sh->cal_focus_hide_timer = 0;
    if ((g_get_monotonic_time() - sh->cal_opened_us) < 260000) return G_SOURCE_REMOVE;
    if (sh->cal_win && gtk_widget_get_visible(sh->cal_win) &&
        !gtk_window_is_active(GTK_WINDOW(sh->cal_win)) &&
        !gtk_window_has_toplevel_focus(GTK_WINDOW(sh->cal_win))) {
        hide_calendar_flyout(sh);
    }
    return G_SOURCE_REMOVE;
}

static gboolean on_cal_focus_out(GtkWidget *w, GdkEventFocus *ev, gpointer data) {
    (void)w; (void)ev;
    HikmahShell *sh = (HikmahShell *)data;
    if (sh->cal_focus_hide_timer) g_source_remove(sh->cal_focus_hide_timer);
    sh->cal_focus_hide_timer = g_timeout_add(80, cal_focus_hide_cb, sh);
    return FALSE;
}

static gboolean on_cal_key(GtkWidget *w, GdkEventKey *ev, gpointer data) {
    (void)w;
    if (ev->keyval == GDK_KEY_Escape) { hide_calendar_flyout((HikmahShell *)data); return TRUE; }
    return FALSE;
}

static void on_clock_clicked(GtkWidget *btn, gpointer data) {
    (void)btn;
    HikmahShell *sh = (HikmahShell *)data;
    if (gtk_widget_get_visible(sh->cal_win)) { hide_calendar_flyout(sh); return; }
    if ((g_get_monotonic_time() - sh->last_cal_close_us) < 220000) return;

    hikmah_hide_popups_except(sh, "cal");
    rebuild_notif_list_ui(sh);

    int cw = 566, ch = 324;
    if (cw > sh->mon_w - 12) cw = sh->mon_w - 12;
    sh->cal_opened_us = g_get_monotonic_time();
    sh->cal_last_placed_w = 0;
    sh->cal_last_placed_h = 0;

    gtk_widget_set_size_request(sh->cal_win, cw, ch);
    gtk_window_resize(GTK_WINDOW(sh->cal_win), cw, ch);
    place_cal_flush(sh, cw, ch);
    gtk_widget_show_all(sh->cal_win);
    g_idle_add(cal_post_show_place_idle, sh);
    gtk_window_present_with_time(GTK_WINDOW(sh->cal_win), GDK_CURRENT_TIME);
}

static gboolean update_clock_cb(gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    time_t now = time(NULL);
    struct tm *tm = localtime(&now);
    if (!tm) return G_SOURCE_CONTINUE;

    char tbuf[32], dbuf[32], big_t[32], big_d[64], wday[32];
    strftime(tbuf, sizeof(tbuf), "%I:%M %p", tm);
    if (tbuf[0] == '0') memmove(tbuf, tbuf + 1, strlen(tbuf));
    strftime(dbuf, sizeof(dbuf), "%d-%m-%Y", tm);
    strftime(big_t, sizeof(big_t), "%I:%M:%S %p", tm);
    if (big_t[0] == '0') memmove(big_t, big_t + 1, strlen(big_t));
    strftime(big_d, sizeof(big_d), "%B %d %Y", tm);
    strftime(wday, sizeof(wday), "%A", tm);
    for (char *p = wday; *p; p++) *p = (char)toupper((unsigned char)*p);

    gtk_label_set_text(GTK_LABEL(sh->clk_time_lbl), tbuf);
    gtk_label_set_text(GTK_LABEL(sh->clk_date_lbl), dbuf);
    if (sh->cal_weekday_lbl) gtk_label_set_text(GTK_LABEL(sh->cal_weekday_lbl), wday);
    if (sh->cal_big_time)    gtk_label_set_text(GTK_LABEL(sh->cal_big_time), big_t);
    if (sh->cal_big_date)    gtk_label_set_text(GTK_LABEL(sh->cal_big_date), big_d);
    return G_SOURCE_CONTINUE;
}

/* ==================== PEEK DESKTOP STRIP ==================== */
static gboolean peek_hover_timeout_cb(gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    sh->peek_hover_timer = 0;
    if (sh->enable_hover_peek && sh->wnck_screen && !wnck_screen_get_showing_desktop(sh->wnck_screen)) {
        sh->peek_hover_active = true;
        wnck_screen_toggle_showing_desktop(sh->wnck_screen, TRUE);
    }
    return G_SOURCE_REMOVE;
}

static gboolean on_peek_enter(GtkWidget *w, GdkEventCrossing *ev, gpointer data) {
    (void)w; (void)ev;
    HikmahShell *sh = (HikmahShell *)data;
    if (sh->enable_hover_peek) {
        if (sh->peek_hover_timer) g_source_remove(sh->peek_hover_timer);
        sh->peek_hover_timer = g_timeout_add(400, peek_hover_timeout_cb, sh);
    }
    return FALSE;
}

static gboolean on_peek_leave(GtkWidget *w, GdkEventCrossing *ev, gpointer data) {
    (void)w; (void)ev;
    HikmahShell *sh = (HikmahShell *)data;
    if (sh->peek_hover_timer) { g_source_remove(sh->peek_hover_timer); sh->peek_hover_timer = 0; }
    if (sh->peek_hover_active && sh->wnck_screen) {
        sh->peek_hover_active = false;
        wnck_screen_toggle_showing_desktop(sh->wnck_screen, FALSE);
    }
    return FALSE;
}

static void on_peek_clicked(GtkWidget *btn, gpointer data) {
    (void)btn;
    HikmahShell *sh = (HikmahShell *)data;
    if (sh->peek_hover_timer) { g_source_remove(sh->peek_hover_timer); sh->peek_hover_timer = 0; }
    hikmah_hide_popups_except(sh, NULL);
    if (!sh->wnck_screen) return;

    if (sh->peek_hover_active) sh->peek_hover_active = false;
    else {
        gboolean showing = wnck_screen_get_showing_desktop(sh->wnck_screen);
        wnck_screen_toggle_showing_desktop(sh->wnck_screen, !showing);
    }
}

/* ==================== USER PROFILE & TASKBAR SETTINGS ==================== */
static void on_profile_destroyed(GtkWidget *w, gpointer data) {
    (void)w;
    ((HikmahShell *)data)->profile_win = NULL;
}

void hikmah_open_user_profile(HikmahShell *sh) {
    if (sh->profile_win) { gtk_window_present(GTK_WINDOW(sh->profile_win)); return; }
    GtkWidget *win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    sh->profile_win = win;
    gtk_widget_set_name(win, "hikmah-profile-win");
    gtk_window_set_title(GTK_WINDOW(win), "User Account");
    gtk_window_set_default_size(GTK_WINDOW(win), 340, 210);
    gtk_window_set_resizable(GTK_WINDOW(win), FALSE);
    g_signal_connect(win, "destroy", G_CALLBACK(on_profile_destroyed), sh);

    GtkWidget *root = gtk_box_new(GTK_ORIENTATION_VERTICAL, 10);
    gtk_container_set_border_width(GTK_CONTAINER(root), 16);
    gtk_container_add(GTK_CONTAINER(win), root);

    GtkWidget *hdr = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 12);
    char init_c[2] = { (char)toupper((unsigned char)sh->user_name[0]), 0 };
    GtkWidget *av = gtk_label_new(init_c);
    gtk_widget_set_name(av, "sm-user-avatar");
    GtkWidget *col = gtk_box_new(GTK_ORIENTATION_VERTICAL, 2);
    GtkWidget *nl = gtk_label_new(sh->user_name);
    gtk_label_set_xalign(GTK_LABEL(nl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(nl), "set-section");
    GtkWidget *sl = gtk_label_new("Administrator • Hikmah OS 2.0 (Zahida)");
    gtk_label_set_xalign(GTK_LABEL(sl), 0.0f);
    gtk_box_pack_start(GTK_BOX(col), nl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(col), sl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(hdr), av, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(hdr), col, TRUE, TRUE, 0);
    gtk_box_pack_start(GTK_BOX(root), hdr, FALSE, FALSE, 0);

    char hinfo[640];
    snprintf(hinfo, sizeof(hinfo), "Home Directory: %s\nPrivacy Mode: Private (chmod 700)", sh->home_dir);
    GtkWidget *il = gtk_label_new(hinfo);
    gtk_label_set_xalign(GTK_LABEL(il), 0.0f);
    gtk_box_pack_start(GTK_BOX(root), il, FALSE, FALSE, 4);

    GtkWidget *pbtn = gtk_button_new_with_label("Change Password (via Markaz)");
    gtk_style_context_add_class(gtk_widget_get_style_context(pbtn), "set-btn");
    g_signal_connect_swapped(pbtn, "clicked", G_CALLBACK(hikmah_spawn_detached),
                             "/usr/bin/markaz -T 'Change Password' -e 'passwd; echo \"Done. Press Enter...\"; read'");
    gtk_box_pack_end(GTK_BOX(root), pbtn, FALSE, FALSE, 0);
    gtk_widget_show_all(win);
}

static void on_set_dark(GtkWidget *btn, gpointer data) {
    (void)btn;
    HikmahShell *sh = (HikmahShell *)data;
    sh->dark_theme = true;
    hikmah_save_config(sh);
    hikmah_apply_theme_css(sh);
}

static void on_set_light(GtkWidget *btn, gpointer data) {
    (void)btn;
    HikmahShell *sh = (HikmahShell *)data;
    sh->dark_theme = false;
    hikmah_save_config(sh);
    hikmah_apply_theme_css(sh);
}

static void on_set_swatch(GtkWidget *btn, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    const char *hex = (const char *)g_object_get_data(G_OBJECT(btn), "swatch-hex");
    if (!hex) return;
    if (strcmp(hex, "auto") == 0) sh->use_custom_color = false;
    else {
        sh->use_custom_color = true;
        snprintf(sh->custom_color, sizeof(sh->custom_color), "%.15s", hex);
    }
    hikmah_save_config(sh);
    hikmah_apply_theme_css(sh);
}

static void on_set_color_chosen(GtkColorChooser *cc, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    GdkRGBA c;
    gtk_color_chooser_get_rgba(cc, &c);
    sh->use_custom_color = true;
    snprintf(sh->custom_color, sizeof(sh->custom_color), "#%02x%02x%02x",
             (int)(c.red * 255.0 + 0.5), (int)(c.green * 255.0 + 0.5), (int)(c.blue * 255.0 + 0.5));
    hikmah_save_config(sh);
    hikmah_apply_theme_css(sh);
}

static void on_set_lock_toggled(GtkToggleButton *tb, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    sh->locked = (gtk_toggle_button_get_active(tb) != FALSE);
    hikmah_save_config(sh);
}

static void on_set_peek_toggled(GtkToggleButton *tb, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    sh->enable_hover_peek = (gtk_toggle_button_get_active(tb) != FALSE);
    hikmah_save_config(sh);
}

static void on_settings_destroyed(GtkWidget *w, gpointer data) {
    (void)w;
    HikmahShell *sh = (HikmahShell *)data;
    sh->settings_win = NULL;
    sh->set_dark_btn = NULL;
    sh->set_light_btn = NULL;
}

void hikmah_open_taskbar_settings(HikmahShell *sh) {
    if (sh->settings_win) { gtk_window_present(GTK_WINDOW(sh->settings_win)); return; }
    GtkWidget *win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    sh->settings_win = win;
    gtk_widget_set_name(win, "hikmah-tb-settings");
    gtk_window_set_title(GTK_WINDOW(win), "Taskbar Settings");
    gtk_window_set_default_size(GTK_WINDOW(win), 430, 320);
    gtk_window_set_resizable(GTK_WINDOW(win), FALSE);
    g_signal_connect(win, "destroy", G_CALLBACK(on_settings_destroyed), sh);

    GtkWidget *root = gtk_box_new(GTK_ORIENTATION_VERTICAL, 10);
    gtk_container_set_border_width(GTK_CONTAINER(root), 16);
    gtk_container_add(GTK_CONTAINER(win), root);

    GtkWidget *l1 = gtk_label_new("Taskbar & Start Menu Theme");
    gtk_label_set_xalign(GTK_LABEL(l1), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(l1), "set-section");
    gtk_box_pack_start(GTK_BOX(root), l1, FALSE, FALSE, 0);

    GtkWidget *trow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    sh->set_dark_btn  = gtk_button_new_with_label("Dark Theme");
    sh->set_light_btn = gtk_button_new_with_label("Light Theme");
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->set_dark_btn),  "set-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->set_light_btn), "set-btn");
    g_signal_connect(sh->set_dark_btn,  "clicked", G_CALLBACK(on_set_dark),  sh);
    g_signal_connect(sh->set_light_btn, "clicked", G_CALLBACK(on_set_light), sh);
    gtk_box_pack_start(GTK_BOX(trow), sh->set_dark_btn,  TRUE, TRUE, 0);
    gtk_box_pack_start(GTK_BOX(trow), sh->set_light_btn, TRUE, TRUE, 0);
    gtk_box_pack_start(GTK_BOX(root), trow, FALSE, FALSE, 0);

    GtkWidget *l2 = gtk_label_new("Taskbar & Start Menu Color");
    gtk_label_set_xalign(GTK_LABEL(l2), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(l2), "set-section");
    gtk_box_pack_start(GTK_BOX(root), l2, FALSE, FALSE, 0);

    GtkWidget *srow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
    const char *presets[6][2] = {
        { "Auto",     "auto"    },
        { "Slate",    "#161b22" },
        { "Ocean",    "#0f2942" },
        { "Emerald",  "#112b26" },
        { "Charcoal", "#1f1f24" },
        { "Frost",    "#e4ebf4" }
    };
    for (int i = 0; i < 6; i++) {
        GtkWidget *sb = gtk_button_new_with_label(presets[i][0]);
        gtk_style_context_add_class(gtk_widget_get_style_context(sb), "set-btn");
        g_object_set_data(G_OBJECT(sb), "swatch-hex", (gpointer)presets[i][1]);
        g_signal_connect(sb, "clicked", G_CALLBACK(on_set_swatch), sh);
        gtk_box_pack_start(GTK_BOX(srow), sb, TRUE, TRUE, 0);
    }
    gtk_box_pack_start(GTK_BOX(root), srow, FALSE, FALSE, 0);

    GtkWidget *crow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    GtkWidget *clbl = gtk_label_new("Pick Custom Color:");
    gtk_label_set_xalign(GTK_LABEL(clbl), 0.0f);
    GdkRGBA init_c = { 0.09, 0.11, 0.13, 1.0 };
    gdk_rgba_parse(&init_c, sh->custom_color);
    GtkWidget *cbtn = gtk_color_button_new_with_rgba(&init_c);
    g_signal_connect(cbtn, "color-set", G_CALLBACK(on_set_color_chosen), sh);
    gtk_box_pack_start(GTK_BOX(crow), clbl, TRUE, TRUE, 0);
    gtk_box_pack_end(GTK_BOX(crow), cbtn, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(root), crow, FALSE, FALSE, 0);

    GtkWidget *l3 = gtk_label_new("Behavior");
    gtk_label_set_xalign(GTK_LABEL(l3), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(l3), "set-section");
    gtk_box_pack_start(GTK_BOX(root), l3, FALSE, FALSE, 0);

    GtkWidget *chk_lock = gtk_check_button_new_with_label("Lock taskbar (disable live drag-reordering)");
    gtk_toggle_button_set_active(GTK_TOGGLE_BUTTON(chk_lock), sh->locked);
    g_signal_connect(chk_lock, "toggled", G_CALLBACK(on_set_lock_toggled), sh);
    gtk_box_pack_start(GTK_BOX(root), chk_lock, FALSE, FALSE, 0);

    GtkWidget *chk_peek = gtk_check_button_new_with_label("Enable Peek Desktop on right-edge hover");
    gtk_toggle_button_set_active(GTK_TOGGLE_BUTTON(chk_peek), sh->enable_hover_peek);
    g_signal_connect(chk_peek, "toggled", G_CALLBACK(on_set_peek_toggled), sh);
    gtk_box_pack_start(GTK_BOX(root), chk_peek, FALSE, FALSE, 0);

    update_settings_theme_buttons(sh);
    gtk_widget_show_all(win);
}

/* ==================== EMPTY TASKBAR RIGHT-CLICK MENU ==================== */
static void on_tb_ctx_settings(GtkWidget *m, gpointer data) {
    (void)m; (void)data;
    hikmah_spawn_detached("/usr/bin/hikmah-control taskbar");
}

static void on_tb_ctx_lock(GtkWidget *m, gpointer data) {
    (void)m;
    HikmahShell *sh = (HikmahShell *)data;
    sh->locked = !sh->locked;
    hikmah_save_config(sh);
}

static void on_tb_ctx_show_desk(GtkWidget *m, gpointer data) {
    (void)m;
    on_peek_clicked(NULL, data);
}

static void on_tb_ctx_markaz(GtkWidget *m, gpointer data) {
    (void)m; (void)data;
    hikmah_spawn_detached("/usr/bin/markaz");
}

static gboolean on_empty_bar_rclick(GtkWidget *w, GdkEventButton *ev, gpointer data) {
    (void)w;
    HikmahShell *sh = (HikmahShell *)data;
    if (ev->button != 3) return FALSE;
    hikmah_hide_popups_except(sh, NULL);

    GtkWidget *menu = gtk_menu_new();
    GtkWidget *m_set = gtk_menu_item_new_with_label("Taskbar Settings...");
    GtkWidget *m_dsk = gtk_menu_item_new_with_label("Show Desktop");
    GtkWidget *m_lck = gtk_check_menu_item_new_with_label("Lock Taskbar");
    gtk_check_menu_item_set_active(GTK_CHECK_MENU_ITEM(m_lck), sh->locked);
    GtkWidget *m_mrk = gtk_menu_item_new_with_label("Open Markaz Terminal");

    g_signal_connect(m_set, "activate", G_CALLBACK(on_tb_ctx_settings), sh);
    g_signal_connect(m_dsk, "activate", G_CALLBACK(on_tb_ctx_show_desk), sh);
    g_signal_connect(m_lck, "activate", G_CALLBACK(on_tb_ctx_lock), sh);
    g_signal_connect(m_mrk, "activate", G_CALLBACK(on_tb_ctx_markaz), sh);

    gtk_menu_shell_append(GTK_MENU_SHELL(menu), m_set);
    gtk_menu_shell_append(GTK_MENU_SHELL(menu), m_dsk);
    gtk_menu_shell_append(GTK_MENU_SHELL(menu), m_lck);
    gtk_menu_shell_append(GTK_MENU_SHELL(menu), gtk_separator_menu_item_new());
    gtk_menu_shell_append(GTK_MENU_SHELL(menu), m_mrk);

    g_signal_connect(menu, "deactivate", G_CALLBACK(on_generic_menu_deactivate), NULL);
    gtk_widget_show_all(menu);
    gtk_menu_popup_at_pointer(GTK_MENU(menu), (const GdkEvent *)ev);
    return TRUE;
}

/* ==================== WNCK & UI CONSTRUCTION ==================== */
static void on_wnck_win_changed(WnckWindow *w, gpointer data) {
    (void)w;
    hikmah_schedule_rebuild_dock((HikmahShell *)data);
}

static void on_wnck_state_changed(WnckWindow *w, guint m, guint s, gpointer data) {
    (void)w; (void)m; (void)s;
    hikmah_schedule_rebuild_dock((HikmahShell *)data);
}

static void on_wnck_opened(WnckScreen *scr, WnckWindow *w, gpointer data) {
    (void)scr;
    HikmahShell *sh = (HikmahShell *)data;
    g_signal_connect(w, "name-changed",  G_CALLBACK(on_wnck_win_changed), sh);
    g_signal_connect(w, "icon-changed",  G_CALLBACK(on_wnck_win_changed), sh);
    g_signal_connect(w, "state-changed", G_CALLBACK(on_wnck_state_changed), sh);
    hikmah_schedule_rebuild_dock(sh);
}

static void on_wnck_closed(WnckScreen *scr, WnckWindow *w, gpointer data) {
    (void)scr; (void)w;
    HikmahShell *sh = (HikmahShell *)data;
    hide_preview_popup(sh);
    hikmah_schedule_rebuild_dock(sh);
}

static void on_wnck_active(WnckScreen *scr, WnckWindow *prev, gpointer data) {
    (void)scr; (void)prev;
    hikmah_schedule_rebuild_dock((HikmahShell *)data);
}

static void on_start_clicked(GtkWidget *b, gpointer data) {
    (void)b;
    hikmah_startmenu_toggle((HikmahShell *)data);
}

static void on_bar_realize(GtkWidget *w, gpointer data) {
    (void)w;
    position_taskbar((HikmahShell *)data);
}

static void on_screen_resized(GdkScreen *scr, gpointer data) {
    (void)scr;
    HikmahShell *sh = (HikmahShell *)data;
    sh->actual_bar_h = 0;
    position_taskbar(sh);
    hikmah_schedule_rebuild_dock(sh);
}

static gboolean on_sigusr1(gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    load_config(sh);
    hikmah_apply_theme_css(sh);
    if (sh->dnd_switch) gtk_switch_set_active(GTK_SWITCH(sh->dnd_switch), sh->dnd_enabled);
    update_notif_badge(sh);
    if (sh->tray_popup_win && gtk_widget_get_visible(sh->tray_popup_win)) {
        populate_tray_grid(sh);
    }
    return G_SOURCE_CONTINUE;
}

static gboolean on_sigusr2(gpointer data) {
    hikmah_startmenu_toggle((HikmahShell *)data);
    return G_SOURCE_CONTINUE;
}

static void build_preview_popup(HikmahShell *sh) {
    sh->preview_win = gtk_window_new(GTK_WINDOW_POPUP);
    gtk_widget_set_name(sh->preview_win, "hikmah-preview-popup");
    gtk_window_set_decorated(GTK_WINDOW(sh->preview_win), FALSE);
    gtk_window_set_skip_taskbar_hint(GTK_WINDOW(sh->preview_win), TRUE);
    gtk_window_set_skip_pager_hint(GTK_WINDOW(sh->preview_win), TRUE);
    gtk_window_set_keep_above(GTK_WINDOW(sh->preview_win), TRUE);
    gtk_widget_add_events(sh->preview_win, GDK_ENTER_NOTIFY_MASK | GDK_LEAVE_NOTIFY_MASK);
    g_signal_connect(sh->preview_win, "enter-notify-event", G_CALLBACK(on_prev_enter), sh);
    g_signal_connect(sh->preview_win, "leave-notify-event", G_CALLBACK(on_prev_leave), sh);

    sh->preview_box = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
    gtk_container_set_border_width(GTK_CONTAINER(sh->preview_box), 6);
    gtk_container_add(GTK_CONTAINER(sh->preview_win), sh->preview_box);
}

static void apply_rgba_visual(GtkWidget *win) {
    GdkScreen *scr = gdk_screen_get_default();
    GdkVisual *vis = scr ? gdk_screen_get_rgba_visual(scr) : NULL;
    if (vis) {
        gtk_widget_set_visual(win, vis);
        gtk_widget_set_app_paintable(win, TRUE);
    }
}

static void on_cal_notify_is_active(GObject *obj, GParamSpec *pspec, gpointer data) {
    (void)obj; (void)pspec;
    HikmahShell *sh = (HikmahShell *)data;
    if (!gtk_widget_get_visible(sh->cal_win)) return;
    if (!gtk_window_is_active(GTK_WINDOW(sh->cal_win))) {
        if (sh->cal_focus_hide_timer) g_source_remove(sh->cal_focus_hide_timer);
        sh->cal_focus_hide_timer = g_timeout_add(110, cal_focus_hide_cb, sh);
    } else if (sh->cal_focus_hide_timer) {
        g_source_remove(sh->cal_focus_hide_timer);
        sh->cal_focus_hide_timer = 0;
    }
}

static void build_calendar_flyout(HikmahShell *sh) {
    (void)on_cal_focus_out;
    sh->cal_win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_widget_set_name(sh->cal_win, "hikmah-cal-flyout");
    apply_rgba_visual(sh->cal_win);
    gtk_window_set_decorated(GTK_WINDOW(sh->cal_win), FALSE);
    gtk_window_set_type_hint(GTK_WINDOW(sh->cal_win), GDK_WINDOW_TYPE_HINT_NORMAL);
    gtk_window_set_gravity(GTK_WINDOW(sh->cal_win), GDK_GRAVITY_NORTH_WEST);
    gtk_window_set_skip_taskbar_hint(GTK_WINDOW(sh->cal_win), TRUE);
    gtk_window_set_skip_pager_hint(GTK_WINDOW(sh->cal_win), TRUE);
    gtk_window_set_keep_above(GTK_WINDOW(sh->cal_win), TRUE);
    gtk_window_set_resizable(GTK_WINDOW(sh->cal_win), FALSE);
    gtk_window_stick(GTK_WINDOW(sh->cal_win));
    g_signal_connect(sh->cal_win, "notify::is-active", G_CALLBACK(on_cal_notify_is_active), sh);
    g_signal_connect(sh->cal_win, "key-press-event",   G_CALLBACK(on_cal_key), sh);
    g_signal_connect(sh->cal_win, "size-allocate",     G_CALLBACK(on_cal_size_allocate), sh);

    /* Rounded GNOME Adwaita shell container */
    GtkWidget *shell = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 12);
    gtk_widget_set_name(shell, "gnome-cal-shell");
    gtk_container_add(GTK_CONTAINER(sh->cal_win), shell);

    /* Left Column: GNOME Notification List + Do Not Disturb */
    GtkWidget *nleft = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
    gtk_widget_set_size_request(nleft, 250, -1);
    gtk_style_context_add_class(gtk_widget_get_style_context(nleft), "notif-pane");

    GtkWidget *nhdr = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
    GtkWidget *ntitle = gtk_label_new("Notifications");
    gtk_label_set_xalign(GTK_LABEL(ntitle), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(ntitle), "notif-hdr");
    GtkWidget *clr_btn = gtk_button_new_with_label("Clear");
    gtk_style_context_add_class(gtk_widget_get_style_context(clr_btn), "gnome-pill-btn");
    gtk_widget_set_can_focus(clr_btn, FALSE);
    g_signal_connect(clr_btn, "clicked", G_CALLBACK(on_notif_clear_all), sh);
    gtk_box_pack_start(GTK_BOX(nhdr), ntitle, TRUE, TRUE, 0);
    gtk_box_pack_end(GTK_BOX(nhdr), clr_btn, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(nleft), nhdr, FALSE, FALSE, 0);

    GtkWidget *nscroll = gtk_scrolled_window_new(NULL, NULL);
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(nscroll), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);
    sh->notif_list_box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 4);
    gtk_container_add(GTK_CONTAINER(nscroll), sh->notif_list_box);
    gtk_box_pack_start(GTK_BOX(nleft), nscroll, TRUE, TRUE, 0);

    GtkWidget *dnd_row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    GtkWidget *dnd_lbl = gtk_label_new("Do Not Disturb");
    gtk_label_set_xalign(GTK_LABEL(dnd_lbl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(dnd_lbl), "notif-body");
    sh->dnd_switch = gtk_switch_new();
    gtk_switch_set_active(GTK_SWITCH(sh->dnd_switch), sh->dnd_enabled);
    g_signal_connect(sh->dnd_switch, "state-set", G_CALLBACK(on_dnd_state_set), sh);
    gtk_box_pack_start(GTK_BOX(dnd_row), dnd_lbl, TRUE, TRUE, 0);
    gtk_box_pack_end(GTK_BOX(dnd_row), sh->dnd_switch, FALSE, FALSE, 0);
    gtk_box_pack_end(GTK_BOX(nleft), dnd_row, FALSE, FALSE, 0);

    gtk_box_pack_start(GTK_BOX(shell), nleft, TRUE, TRUE, 0);

    GtkWidget *vsep = gtk_separator_new(GTK_ORIENTATION_VERTICAL);
    gtk_style_context_add_class(gtk_widget_get_style_context(vsep), "gnome-vsep");
    gtk_box_pack_start(GTK_BOX(shell), vsep, FALSE, FALSE, 0);

    /* Right Column: GNOME Date Header + Live Clock + Calendar */
    GtkWidget *cright = gtk_box_new(GTK_ORIENTATION_VERTICAL, 3);
    sh->cal_weekday_lbl = gtk_label_new("SATURDAY");
    gtk_label_set_xalign(GTK_LABEL(sh->cal_weekday_lbl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->cal_weekday_lbl), "cal-weekday");

    sh->cal_big_date = gtk_label_new("December 12 2026");
    gtk_label_set_xalign(GTK_LABEL(sh->cal_big_date), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->cal_big_date), "cal-big-date");

    sh->cal_big_time = gtk_label_new("1:15 PM");
    gtk_label_set_xalign(GTK_LABEL(sh->cal_big_time), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->cal_big_time), "cal-big-time");

    GtkWidget *cal = gtk_calendar_new();
    gtk_box_pack_start(GTK_BOX(cright), sh->cal_weekday_lbl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(cright), sh->cal_big_date,    FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(cright), sh->cal_big_time,    FALSE, FALSE, 2);
    gtk_box_pack_start(GTK_BOX(cright), cal, TRUE, TRUE, 0);

    gtk_box_pack_end(GTK_BOX(shell), cright, FALSE, FALSE, 0);
}

/* ==================== HIDDEN STATUS TRAY (< ARROW -> 1x1..5x5 GNOME BOX) ==================== */
static void place_tray_popup_flush(HikmahShell *sh, int aw, int ah) {
    int bh = hikmah_effective_bar_h(sh);
    int tx = sh->mon_x + sh->mon_w - aw - 8;
    if (sh->tray_arrow_btn && gtk_widget_get_window(sh->tray_arrow_btn)) {
        GdkRectangle alloc;
        int wx = 0, wy = 0;
        gtk_widget_get_allocation(sh->tray_arrow_btn, &alloc);
        gdk_window_get_origin(gtk_widget_get_window(sh->tray_arrow_btn), &wx, &wy);
        tx = wx + alloc.x + (alloc.width / 2) - (aw / 2);
    }
    if (tx < sh->mon_x + 4) tx = sh->mon_x + 4;
    if (tx + aw > sh->mon_x + sh->mon_w - 6) tx = sh->mon_x + sh->mon_w - aw - 6;
    int ty = sh->mon_y + sh->mon_h - bh - ah - 6;
    if (ty < sh->mon_y + 4) ty = sh->mon_y + 4;
    gtk_window_move(GTK_WINDOW(sh->tray_popup_win), tx, ty);
}

static void on_tray_size_allocate(GtkWidget *w, GdkRectangle *alloc, gpointer data) {
    (void)w;
    HikmahShell *sh = (HikmahShell *)data;
    if (!gtk_widget_get_visible(sh->tray_popup_win)) return;
    if (alloc->width != sh->tray_last_w || alloc->height != sh->tray_last_h) {
        sh->tray_last_w = alloc->width;
        sh->tray_last_h = alloc->height;
        place_tray_popup_flush(sh, alloc->width, alloc->height);
    }
}

static gboolean tray_post_show_idle(gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    if (sh->tray_popup_win && gtk_widget_get_visible(sh->tray_popup_win)) {
        int aw = 0, ah = 0;
        gtk_window_get_size(GTK_WINDOW(sh->tray_popup_win), &aw, &ah);
        if (aw > 0 && ah > 0) place_tray_popup_flush(sh, aw, ah);
    }
    return G_SOURCE_REMOVE;
}

static void hide_tray_popup(HikmahShell *sh) {
    if (sh->tray_focus_hide_timer) {
        g_source_remove(sh->tray_focus_hide_timer);
        sh->tray_focus_hide_timer = 0;
    }
    sh->tray_last_w = 0;
    sh->tray_last_h = 0;
    if (sh->tray_popup_win && gtk_widget_get_visible(sh->tray_popup_win)) {
        gtk_widget_hide(sh->tray_popup_win);
        sh->last_tray_close_us = g_get_monotonic_time();
    }
    if (sh->tray_arrow_btn) {
        gtk_style_context_remove_class(gtk_widget_get_style_context(sh->tray_arrow_btn), "active");
    }
}

static gboolean tray_check_inactive_cb(gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    sh->tray_focus_hide_timer = 0;
    if (!sh->tray_popup_win || !gtk_widget_get_visible(sh->tray_popup_win)) return G_SOURCE_REMOVE;
    if ((g_get_monotonic_time() - sh->tray_opened_us) < 260000) return G_SOURCE_REMOVE;
    if (!gtk_window_is_active(GTK_WINDOW(sh->tray_popup_win)) &&
        !gtk_window_has_toplevel_focus(GTK_WINDOW(sh->tray_popup_win))) {
        hide_tray_popup(sh);
    }
    return G_SOURCE_REMOVE;
}

static void on_tray_notify_is_active(GObject *obj, GParamSpec *pspec, gpointer data) {
    (void)obj; (void)pspec;
    HikmahShell *sh = (HikmahShell *)data;
    if (!gtk_widget_get_visible(sh->tray_popup_win)) return;
    if (!gtk_window_is_active(GTK_WINDOW(sh->tray_popup_win))) {
        if (sh->tray_focus_hide_timer) g_source_remove(sh->tray_focus_hide_timer);
        sh->tray_focus_hide_timer = g_timeout_add(110, tray_check_inactive_cb, sh);
    } else if (sh->tray_focus_hide_timer) {
        g_source_remove(sh->tray_focus_hide_timer);
        sh->tray_focus_hide_timer = 0;
    }
}

static gboolean on_tray_key(GtkWidget *w, GdkEventKey *ev, gpointer data) {
    (void)w;
    if (ev->keyval == GDK_KEY_Escape) { hide_tray_popup((HikmahShell *)data); return TRUE; }
    return FALSE;
}

static void on_tray_tile_cmd(GtkWidget *b, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    const char *cmd = (const char *)g_object_get_data(G_OBJECT(b), "tile-cmd");
    hide_tray_popup(sh);
    if (cmd && cmd[0]) hikmah_spawn_detached(cmd);
}

static bool is_net_connected(void) {
    DIR *d = opendir("/sys/class/net");
    if (!d) return false;
    struct dirent *de;
    bool up = false;
    while ((de = readdir(d)) != NULL) {
        if (de->d_name[0] == '.' || strcmp(de->d_name, "lo") == 0) continue;
        char p[320], st[32] = "";
        snprintf(p, sizeof(p), "/sys/class/net/%s/operstate", de->d_name);
        FILE *f = fopen(p, "r");
        if (f) {
            if (fgets(st, sizeof(st), f) && strncmp(st, "up", 2) == 0) up = true;
            fclose(f);
        }
        if (up) break;
    }
    closedir(d);
    return up;
}

static GtkWidget *make_tray_tile(HikmahShell *sh, const char *icon_name, const char *tip, const char *cmd) {
    GtkWidget *btn = gtk_button_new();
    gtk_button_set_relief(GTK_BUTTON(btn), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(btn, FALSE);
    gtk_widget_set_tooltip_text(btn, tip);
    gtk_style_context_add_class(gtk_widget_get_style_context(btn), "tray-tile");
    gtk_button_set_image(GTK_BUTTON(btn), hikmah_make_icon(icon_name, 20));
    g_object_set_data_full(G_OBJECT(btn), "tile-cmd", g_strdup(cmd), g_free);
    g_signal_connect(btn, "clicked", G_CALLBACK(on_tray_tile_cmd), sh);
    return btn;
}

static void on_xsocket_plug_removed(GtkWidget *sock, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    Window xid = (Window)(uintptr_t)g_object_get_data(G_OBJECT(sock), "xtray-win");
    for (int i = 0; i < sh->xtray_count; i++) {
        if (sh->xtray_clients[i] == xid) {
            for (int j = i; j + 1 < sh->xtray_count; j++) sh->xtray_clients[j] = sh->xtray_clients[j + 1];
            sh->xtray_count--;
            break;
        }
    }
    if (sh->tray_popup_win && gtk_widget_get_visible(sh->tray_popup_win)) {
        populate_tray_grid(sh);
    }
}

static void populate_tray_grid(HikmahShell *sh) {
    if (!sh->tray_grid) return;
    GList *old = gtk_container_get_children(GTK_CONTAINER(sh->tray_grid));
    for (GList *l = old; l != NULL; l = l->next) gtk_widget_destroy(GTK_WIDGET(l->data));
    g_list_free(old);

    GtkWidget *tiles[32];
    int cnt = 0;

    /* 1. Built-in Live Status Indicators (respecting Control Center toggles) */
    if (sh->tray_show_net && cnt < 32) {
        bool up = is_net_connected();
        tiles[cnt++] = make_tray_tile(sh,
            up ? "network-wired-symbolic" : "network-offline-symbolic",
            up ? "Network: Connected (Click for Settings)" : "Network: Offline (Click for Settings)",
            "/usr/bin/hikmah-control network");
    }
    if ((sh->tray_show_vol || access("/proc/asound/card0", R_OK) == 0) && cnt < 32) {
        tiles[cnt++] = make_tray_tile(sh, "audio-volume-high-symbolic",
            "Audio & Sound", "/usr/bin/hikmah-control");
    }
    if ((sh->tray_show_pwr || access("/sys/class/power_supply/BAT0", R_OK) == 0) && cnt < 32) {
        tiles[cnt++] = make_tray_tile(sh, "system-shutdown-symbolic",
            "Power & System", "/usr/bin/hikmah-control about");
    }
    if (sh->tray_show_settings && cnt < 32) {
        tiles[cnt++] = make_tray_tile(sh, "preferences-system-symbolic",
            "Hikmah Control Center", "/usr/bin/hikmah-control");
    }
    if (sh->tray_show_markaz && cnt < 32) {
        tiles[cnt++] = make_tray_tile(sh, "markaz",
            "Markaz Terminal", "/usr/bin/markaz");
    }

    /* 2. Real X11 System Tray Embedded Clients (_NET_SYSTEM_TRAY_S0) */
    for (int i = 0; i < sh->xtray_count && cnt < 32; i++) {
        GtkWidget *sock = gtk_socket_new();
        gtk_widget_set_size_request(sock, 24, 24);
        gtk_widget_set_halign(sock, GTK_ALIGN_CENTER);
        gtk_widget_set_valign(sock, GTK_ALIGN_CENTER);
        g_object_set_data(G_OBJECT(sock), "xtray-win", (gpointer)(uintptr_t)sh->xtray_clients[i]);
        g_signal_connect(sock, "plug-removed", G_CALLBACK(on_xsocket_plug_removed), sh);

        GtkWidget *wrap = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
        gtk_style_context_add_class(gtk_widget_get_style_context(wrap), "tray-tile");
        gtk_box_pack_start(GTK_BOX(wrap), sock, TRUE, TRUE, 0);
        tiles[cnt++] = wrap;
    }

    /* Fallback if user disabled every single indicator -> show 1x1 Settings tile so box is never blank */
    if (cnt == 0) {
        tiles[cnt++] = make_tray_tile(sh, "preferences-system-symbolic",
            "Customize Status Tray", "/usr/bin/hikmah-control taskbar");
    }

    /* Dynamic Responsive Grid: 1x1 for 1 icon, Nx1 for 2..5, up to 5x5 (max 5 cols!) */
    int cols = (cnt < 5) ? cnt : 5;
    int rows = (cnt + cols - 1) / cols;
    int vis_rows = (rows > 5) ? 5 : rows;

    for (int i = 0; i < cnt; i++) {
        gtk_grid_attach(GTK_GRID(sh->tray_grid), tiles[i], i % cols, i / cols, 1, 1);
    }

    int cell = 44;
    int gap  = 6;
    int pad  = 18;
    int gw = cols * cell + (cols - 1) * gap + pad;
    int gh = vis_rows * cell + (vis_rows - 1) * gap + pad;

    gtk_widget_set_size_request(sh->tray_popup_win, gw, gh);
    gtk_window_resize(GTK_WINDOW(sh->tray_popup_win), gw, gh);
    gtk_widget_show_all(sh->tray_grid);

    /* Attach XEmbed IDs after widgets are realized/shown */
    for (int i = 0; i < cnt; i++) {
        GList *ch = gtk_container_get_children(GTK_CONTAINER(tiles[i]));
        if (ch && ch->data) {
            Window xid = (Window)(uintptr_t)g_object_get_data(G_OBJECT(ch->data), "xtray-win");
            if (xid != 0) gtk_socket_add_id(GTK_SOCKET(ch->data), xid);
        }
        g_list_free(ch);
    }

    if (gtk_widget_get_visible(sh->tray_popup_win)) {
        place_tray_popup_flush(sh, gw, gh);
    }
}

static void on_tray_arrow_clicked(GtkWidget *btn, gpointer data) {
    (void)btn;
    HikmahShell *sh = (HikmahShell *)data;
    if (gtk_widget_get_visible(sh->tray_popup_win)) {
        hide_tray_popup(sh);
        return;
    }
    if ((g_get_monotonic_time() - sh->last_tray_close_us) < 220000) return;

    hikmah_hide_popups_except(sh, "tray");
    sh->tray_opened_us = g_get_monotonic_time();
    sh->tray_last_w = 0;
    sh->tray_last_h = 0;
    populate_tray_grid(sh);

    gtk_widget_show_all(sh->tray_popup_win);
    int aw = 0, ah = 0;
    gtk_window_get_size(GTK_WINDOW(sh->tray_popup_win), &aw, &ah);
    if (aw > 0 && ah > 0) place_tray_popup_flush(sh, aw, ah);
    g_idle_add(tray_post_show_idle, sh);
    gtk_window_present_with_time(GTK_WINDOW(sh->tray_popup_win), GDK_CURRENT_TIME);
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->tray_arrow_btn), "active");
}

static void build_tray_popup(HikmahShell *sh) {
    sh->tray_popup_win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_widget_set_name(sh->tray_popup_win, "hikmah-tray-popup");
    apply_rgba_visual(sh->tray_popup_win);
    gtk_window_set_decorated(GTK_WINDOW(sh->tray_popup_win), FALSE);
    gtk_window_set_type_hint(GTK_WINDOW(sh->tray_popup_win), GDK_WINDOW_TYPE_HINT_NORMAL);
    gtk_window_set_gravity(GTK_WINDOW(sh->tray_popup_win), GDK_GRAVITY_NORTH_WEST);
    gtk_window_set_skip_taskbar_hint(GTK_WINDOW(sh->tray_popup_win), TRUE);
    gtk_window_set_skip_pager_hint(GTK_WINDOW(sh->tray_popup_win), TRUE);
    gtk_window_set_keep_above(GTK_WINDOW(sh->tray_popup_win), TRUE);
    gtk_window_set_resizable(GTK_WINDOW(sh->tray_popup_win), FALSE);
    gtk_window_stick(GTK_WINDOW(sh->tray_popup_win));

    g_signal_connect(sh->tray_popup_win, "notify::is-active", G_CALLBACK(on_tray_notify_is_active), sh);
    g_signal_connect(sh->tray_popup_win, "key-press-event",   G_CALLBACK(on_tray_key), sh);
    g_signal_connect(sh->tray_popup_win, "size-allocate",     G_CALLBACK(on_tray_size_allocate), sh);

    GtkWidget *shell = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    gtk_widget_set_name(shell, "gnome-tray-shell");
    gtk_container_add(GTK_CONTAINER(sh->tray_popup_win), shell);

    sh->tray_scroll = gtk_scrolled_window_new(NULL, NULL);
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(sh->tray_scroll), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);
    sh->tray_grid = gtk_grid_new();
    gtk_grid_set_row_spacing(GTK_GRID(sh->tray_grid), 6);
    gtk_grid_set_column_spacing(GTK_GRID(sh->tray_grid), 6);
    gtk_container_add(GTK_CONTAINER(sh->tray_scroll), sh->tray_grid);
    gtk_box_pack_start(GTK_BOX(shell), sh->tray_scroll, TRUE, TRUE, 0);
}

static void setup_x11_system_tray_owner(HikmahShell *sh) {
    GdkWindow *gw = gtk_widget_get_window(sh->bar_win);
    GdkDisplay *gdpy = gdk_display_get_default();
    if (!gw || !gdpy) return;
    Display *xdpy = gdk_x11_display_get_xdisplay(gdpy);
    Window owner = gdk_x11_window_get_xid(gw);
    if (!xdpy || !owner) return;

    gdk_x11_display_error_trap_push(gdpy);
    char sname[64];
    snprintf(sname, sizeof(sname), "_NET_SYSTEM_TRAY_S%d", DefaultScreen(xdpy));
    sh->atom_tray_sel    = XInternAtom(xdpy, sname, False);
    sh->atom_tray_opcode = XInternAtom(xdpy, "_NET_SYSTEM_TRAY_OPCODE", False);
    Atom atom_mgr        = XInternAtom(xdpy, "MANAGER", False);

    XSetSelectionOwner(xdpy, sh->atom_tray_sel, owner, CurrentTime);
    if (XGetSelectionOwner(xdpy, sh->atom_tray_sel) == owner) {
        XEvent ev;
        memset(&ev, 0, sizeof(ev));
        ev.xclient.type = ClientMessage;
        ev.xclient.window = DefaultRootWindow(xdpy);
        ev.xclient.message_type = atom_mgr;
        ev.xclient.format = 32;
        ev.xclient.data.l[0] = CurrentTime;
        ev.xclient.data.l[1] = (long)sh->atom_tray_sel;
        ev.xclient.data.l[2] = (long)owner;
        XSendEvent(xdpy, DefaultRootWindow(xdpy), False, StructureNotifyMask, &ev);
    }
    XSync(xdpy, False);
    gdk_x11_display_error_trap_pop_ignored(gdpy);
}

static void build_taskbar_window(HikmahShell *sh) {
    sh->bar_win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_widget_set_name(sh->bar_win, "hikmah-taskbar");
    gtk_window_set_title(GTK_WINDOW(sh->bar_win), "Hikmah Taskbar");
    gtk_window_set_decorated(GTK_WINDOW(sh->bar_win), FALSE);
    gtk_window_set_type_hint(GTK_WINDOW(sh->bar_win), GDK_WINDOW_TYPE_HINT_DOCK);
    gtk_window_set_skip_taskbar_hint(GTK_WINDOW(sh->bar_win), TRUE);
    gtk_window_set_skip_pager_hint(GTK_WINDOW(sh->bar_win), TRUE);
    gtk_window_set_keep_above(GTK_WINDOW(sh->bar_win), TRUE);
    gtk_window_set_resizable(GTK_WINDOW(sh->bar_win), FALSE);
    gtk_window_stick(GTK_WINDOW(sh->bar_win));

    g_signal_connect(sh->bar_win, "realize",       G_CALLBACK(on_bar_realize), sh);
    g_signal_connect(sh->bar_win, "size-allocate", G_CALLBACK(on_bar_size_allocate), sh);
    g_signal_connect(sh->bar_win, "destroy",       G_CALLBACK(gtk_main_quit), NULL);

    GtkWidget *evbox = gtk_event_box_new();
    gtk_widget_add_events(evbox, GDK_BUTTON_PRESS_MASK);
    g_signal_connect(evbox, "button-press-event", G_CALLBACK(on_empty_bar_rclick), sh);
    gtk_container_add(GTK_CONTAINER(sh->bar_win), evbox);

    sh->bar_root = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
    gtk_container_add(GTK_CONTAINER(evbox), sh->bar_root);

    sh->start_btn = gtk_button_new();
    gtk_widget_set_name(sh->start_btn, "start-btn");
    gtk_button_set_relief(GTK_BUTTON(sh->start_btn), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(sh->start_btn, FALSE);
    gtk_widget_set_tooltip_text(sh->start_btn, "Hikmah Start (Super)");
    gtk_button_set_image(GTK_BUTTON(sh->start_btn), hikmah_make_icon(START_ICON_PATH, sh->icon_px));
    g_signal_connect(sh->start_btn, "clicked", G_CALLBACK(on_start_clicked), sh);
    gtk_box_pack_start(GTK_BOX(sh->bar_root), sh->start_btn, FALSE, FALSE, 0);

    sh->dock_box = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 1);
    gtk_box_pack_start(GTK_BOX(sh->bar_root), sh->dock_box, FALSE, FALSE, 2);

    sh->overflow_btn = gtk_button_new_with_label("▴");
    gtk_widget_set_name(sh->overflow_btn, "overflow-btn");
    gtk_button_set_relief(GTK_BUTTON(sh->overflow_btn), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(sh->overflow_btn, FALSE);
    gtk_widget_set_no_show_all(sh->overflow_btn, TRUE);
    g_signal_connect(sh->overflow_btn, "clicked", G_CALLBACK(on_overflow_btn_clicked), sh);
    gtk_box_pack_start(GTK_BOX(sh->bar_root), sh->overflow_btn, FALSE, FALSE, 1);

    GtkWidget *tray = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
    sh->tray_box = tray;
    gtk_box_pack_end(GTK_BOX(sh->bar_root), tray, FALSE, FALSE, 0);

    /* Hidden Status Tray '<' Arrow Button (Zero cluttered tray icons on taskbar!) */
    sh->tray_arrow_btn = gtk_button_new_with_label("<");
    gtk_widget_set_name(sh->tray_arrow_btn, "tray-arrow-btn");
    gtk_button_set_relief(GTK_BUTTON(sh->tray_arrow_btn), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(sh->tray_arrow_btn, FALSE);
    gtk_widget_set_tooltip_text(sh->tray_arrow_btn, "Status Tray");
    g_signal_connect(sh->tray_arrow_btn, "clicked", G_CALLBACK(on_tray_arrow_clicked), sh);
    gtk_box_pack_start(GTK_BOX(tray), sh->tray_arrow_btn, FALSE, FALSE, 0);

    GtkWidget *clk_btn = gtk_button_new();
    gtk_button_set_relief(GTK_BUTTON(clk_btn), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(clk_btn, FALSE);
    gtk_widget_set_tooltip_text(clk_btn, "Calendar & Notifications");
    gtk_style_context_add_class(gtk_widget_get_style_context(clk_btn), "tray-clock-btn");

    GtkWidget *clk_row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
    gtk_widget_set_valign(clk_row, GTK_ALIGN_CENTER);

    sh->notif_badge_lbl = gtk_label_new("");
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->notif_badge_lbl), "notif-dot");
    gtk_widget_set_valign(sh->notif_badge_lbl, GTK_ALIGN_CENTER);

    GtkWidget *clk_col = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    gtk_widget_set_valign(clk_col, GTK_ALIGN_CENTER);
    sh->clk_time_lbl = gtk_label_new("12:00 PM");
    sh->clk_date_lbl = gtk_label_new("12-12-2026");
    gtk_label_set_xalign(GTK_LABEL(sh->clk_time_lbl), 0.5f);
    gtk_label_set_xalign(GTK_LABEL(sh->clk_date_lbl), 0.5f);
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->clk_time_lbl), "clk-time");
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->clk_date_lbl), "clk-date");
    gtk_box_pack_start(GTK_BOX(clk_col), sh->clk_time_lbl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(clk_col), sh->clk_date_lbl, FALSE, FALSE, 0);

    gtk_box_pack_start(GTK_BOX(clk_row), sh->notif_badge_lbl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(clk_row), clk_col, FALSE, FALSE, 0);
    gtk_container_add(GTK_CONTAINER(clk_btn), clk_row);
    g_signal_connect(clk_btn, "clicked", G_CALLBACK(on_clock_clicked), sh);
    gtk_box_pack_start(GTK_BOX(tray), clk_btn, FALSE, FALSE, 0);

    sh->peek_btn = gtk_button_new();
    gtk_widget_set_name(sh->peek_btn, "peek-desktop");
    gtk_button_set_relief(GTK_BUTTON(sh->peek_btn), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(sh->peek_btn, FALSE);
    gtk_widget_set_tooltip_text(sh->peek_btn, "Peek / Show Desktop");
    gtk_widget_add_events(sh->peek_btn, GDK_ENTER_NOTIFY_MASK | GDK_LEAVE_NOTIFY_MASK);
    g_signal_connect(sh->peek_btn, "clicked",            G_CALLBACK(on_peek_clicked), sh);
    g_signal_connect(sh->peek_btn, "enter-notify-event", G_CALLBACK(on_peek_enter), sh);
    g_signal_connect(sh->peek_btn, "leave-notify-event", G_CALLBACK(on_peek_leave), sh);
    gtk_box_pack_end(GTK_BOX(tray), sh->peek_btn, FALSE, FALSE, 0);
}

int main(int argc, char **argv) {
    gtk_init(&argc, &argv);
    wnck_set_client_type(WNCK_CLIENT_TYPE_PAGER);

    HikmahShell sh;
    memset(&sh, 0, sizeof(sh));
    sh.next_notif_id = 1;

    const char *un = g_get_user_name();
    const char *hd = g_get_home_dir();
    snprintf(sh.user_name, sizeof(sh.user_name), "%s", (un && un[0]) ? un : "admin");
    snprintf(sh.home_dir,  sizeof(sh.home_dir),  "%s", (hd && hd[0]) ? hd : "/home/admin");

    Display *xdpy = gdk_x11_display_get_xdisplay(gdk_display_get_default());
    int ev_base = 0, err_base = 0;
    sh.has_xcomposite = (xdpy && XCompositeQueryExtension(xdpy, &ev_base, &err_base));

    load_config(&sh);
    hikmah_load_applications(&sh);
    load_pins(&sh);
    update_responsive_metrics(&sh);
    hikmah_apply_theme_css(&sh);

    build_taskbar_window(&sh);
    build_overflow_popup(&sh);
    build_preview_popup(&sh);
    build_calendar_flyout(&sh);
    build_tray_popup(&sh);
    hikmah_startmenu_init(&sh);
    setup_global_super_key(&sh);

    GdkScreen *scr = gdk_screen_get_default();
    if (scr) g_signal_connect(scr, "size-changed", G_CALLBACK(on_screen_resized), &sh);

    sh.wnck_screen = wnck_screen_get_default();
    if (sh.wnck_screen) {
        wnck_screen_force_update(sh.wnck_screen);
        g_signal_connect(sh.wnck_screen, "window-opened", G_CALLBACK(on_wnck_opened), &sh);
        g_signal_connect(sh.wnck_screen, "window-closed", G_CALLBACK(on_wnck_closed), &sh);
        g_signal_connect(sh.wnck_screen, "active-window-changed", G_CALLBACK(on_wnck_active), &sh);

        GList *existing = wnck_screen_get_windows(sh.wnck_screen);
        for (GList *l = existing; l != NULL; l = l->next) {
            WnckWindow *w = (WnckWindow *)l->data;
            g_signal_connect(w, "name-changed",  G_CALLBACK(on_wnck_win_changed), &sh);
            g_signal_connect(w, "icon-changed",  G_CALLBACK(on_wnck_win_changed), &sh);
            g_signal_connect(w, "state-changed", G_CALLBACK(on_wnck_state_changed), &sh);
        }
        hikmah_rebuild_dock_now(&sh);
    }

    sh.dbus_owner_id = g_bus_own_name(
        G_BUS_TYPE_SESSION,
        "org.freedesktop.Notifications",
        G_BUS_NAME_OWNER_FLAGS_REPLACE,
        on_dbus_acquired,
        NULL, NULL, &sh, NULL
    );

    update_clock_cb(&sh);
    update_notif_badge(&sh);
    g_timeout_add_seconds(1, update_clock_cb, &sh);

    g_unix_signal_add(SIGUSR1, on_sigusr1, &sh);
    g_unix_signal_add(SIGUSR2, on_sigusr2, &sh);

    gtk_widget_show_all(sh.bar_win);
    update_notif_badge(&sh);
    position_taskbar(&sh);
    setup_x11_system_tray_owner(&sh);

    gtk_main();
    if (sh.dbus_owner_id) g_bus_unown_name(sh.dbus_owner_id);
    return 0;
}
TB_EOF

# Desktop Entry for GNOME-style Settings (Hikmah Control)
cat << 'DESK_EOF' > "$OVERLAY_DIR/usr/share/applications/hikmah-control.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=Settings
GenericName=Control Center
Comment=Hikmah OS 2.0 GNOME-style System Settings
Exec=/usr/bin/hikmah-control
Icon=preferences-system
Terminal=false
Categories=System;Settings;
StartupNotify=true
DESK_EOF

# ---- 2. Compile BOTH hikmah-control & hikmah-taskbar inside Bookworm Chroot ----
echo "[2/5] Bookworm chroot mein hikmah-control & hikmah-taskbar compile kar raha hoon..."

sudo rm -rf "$ROOTFS_DIR/tmp/p5-build"
sudo mkdir -p "$ROOTFS_DIR/tmp/p5-build/control" "$ROOTFS_DIR/tmp/p5-build/taskbar"
sudo cp -f "$SRC_CTRL_DIR/Makefile" "$SRC_CTRL_DIR/hikmah-control.c" "$ROOTFS_DIR/tmp/p5-build/control/"
sudo cp -f "$SRC_TB_DIR/Makefile" "$SRC_TB_DIR/hikmah-taskbar.h" \
           "$SRC_TB_DIR/hikmah-taskbar.c" "$SRC_TB_DIR/hikmah-startmenu.c" \
           "$ROOTFS_DIR/tmp/p5-build/taskbar/"

sudo mount --bind /dev "$ROOTFS_DIR/dev"
sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
sudo mount --bind /proc "$ROOTFS_DIR/proc"
sudo mount --bind /sys "$ROOTFS_DIR/sys"

sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CHROOT_P5_EOF'
export LANG=C.UTF-8

cd /tmp/p5-build/control
make clean >/dev/null
make
install -m 755 hikmah-control /usr/bin/hikmah-control
echo "  [OK] Compiled /usr/bin/hikmah-control ($(ls -lh /usr/bin/hikmah-control | awk '{print $5}'))"

cd /tmp/p5-build/taskbar
make clean >/dev/null
make
install -m 755 hikmah-taskbar /usr/bin/hikmah-taskbar
echo "  [OK] Compiled /usr/bin/hikmah-taskbar ($(ls -lh /usr/bin/hikmah-taskbar | awk '{print $5}'))"

for bin in /usr/bin/hikmah-control /usr/bin/hikmah-taskbar; do
    if ldd "$bin" | grep -q "not found"; then
        echo "[ERROR] Missing shared library for $bin!"
        ldd "$bin"
        exit 1
    fi
done

rm -rf /tmp/p5-build
CHROOT_P5_EOF

sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"

# ---- 3. Apply Overlay & Refresh Desktop DB ----
echo "[3/5] Overlay apply & desktop database update kar raha hoon..."
(cd "$OVERLAY_DIR" && tar -cf - .) | (cd "$ROOTFS_DIR" && sudo tar --no-same-owner -xf -)
sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CHROOT_DB_EOF'
update-desktop-database /usr/share/applications 2>/dev/null || true
chown -R admin:admin /home/admin
chmod 700 /home/admin
CHROOT_DB_EOF

# ---- 4. Package BOTH hikmah-control v2.0.0 & hikmah-taskbar v2.5.0 into ~/hikmahstore ----
echo "[4/5] hikmah-control & hikmah-taskbar ko ~/hikmahstore mein package kar raha hoon..."
if [ -x "$SCRIPTS_DIR/store-publish.sh" ] && [ -d "$STORE_DIR/.git" ]; then
    # 4A. Publish hikmah-control v2.0.0
    STAGE_CTRL="/tmp/stage-hikmah-control-$$"
    rm -rf "$STAGE_CTRL"
    mkdir -p "$STAGE_CTRL/usr/bin" "$STAGE_CTRL/usr/share/applications"
    sudo cp -f "$ROOTFS_DIR/usr/bin/hikmah-control" "$STAGE_CTRL/usr/bin/hikmah-control"
    cp -f "$OVERLAY_DIR/usr/share/applications/hikmah-control.desktop" "$STAGE_CTRL/usr/share/applications/"
    sudo chmod 755 "$STAGE_CTRL/usr/bin/hikmah-control"
    sudo chown -R "$REAL_USER:$REAL_USER" "$STAGE_CTRL"

    mkdir -p "$STORE_DIR/apps/hikmah-control/src"
    cp -f "$SRC_CTRL_DIR/Makefile" "$SRC_CTRL_DIR/hikmah-control.c" "$STORE_DIR/apps/hikmah-control/src/"

    bash "$SCRIPTS_DIR/store-publish.sh" \
        "hikmah-control" \
        "Hikmah Control Center" \
        "2.0.0" \
        "System" \
        "libgtk-3-0" \
        "GNOME Adwaita-styled native Settings & Control Center for Hikmah OS 2.0" \
        "$STAGE_CTRL" \
        --no-push
    rm -rf "$STAGE_CTRL"

    # 4B. Publish hikmah-taskbar v2.5.0
    STAGE_TB="/tmp/stage-hikmah-taskbar-v250-$$"
    rm -rf "$STAGE_TB"
    mkdir -p "$STAGE_TB/usr/bin" \
             "$STAGE_TB/usr/share/hikmah/icons" \
             "$STAGE_TB/usr/share/pixmaps"
    sudo cp -f "$ROOTFS_DIR/usr/bin/hikmah-taskbar" "$STAGE_TB/usr/bin/hikmah-taskbar"
    sudo cp -f "$OVERLAY_DIR/usr/bin/hikmah-power" "$STAGE_TB/usr/bin/hikmah-power"
    cp -f "$OVERLAY_DIR/usr/share/hikmah/icons/hikmah-start.png" "$STAGE_TB/usr/share/hikmah/icons/hikmah-start.png"
    cp -f "$OVERLAY_DIR/usr/share/hikmah/icons/hikmah-start.png" "$STAGE_TB/usr/share/pixmaps/hikmah-taskbar.png"
    sudo chmod 755 "$STAGE_TB/usr/bin/hikmah-taskbar" "$STAGE_TB/usr/bin/hikmah-power"
    sudo chown -R "$REAL_USER:$REAL_USER" "$STAGE_TB"

    mkdir -p "$STORE_DIR/apps/hikmah-taskbar/src"
    cp -f "$SRC_TB_DIR/Makefile" "$SRC_TB_DIR/hikmah-taskbar.h" \
          "$SRC_TB_DIR/hikmah-taskbar.c" "$SRC_TB_DIR/hikmah-startmenu.c" \
          "$STORE_DIR/apps/hikmah-taskbar/src/"

    bash "$SCRIPTS_DIR/store-publish.sh" \
        "hikmah-taskbar" \
        "Hikmah Taskbar" \
        "2.5.0" \
        "System" \
        "libgtk-3-0, libwnck-3-0, libx11-6, libxcomposite1" \
        "Docklike Taskbar with GNOME Adwaita Notification Center and Responsive 1x1-to-5x5 Status Tray" \
        "$STAGE_TB" \
        --no-push
    rm -rf "$STAGE_TB"
fi

# ---- 5. Repack Persistent 2.5 GB Ext4 Root Disk ----
echo "[5/5] Persistent Root Disk ($ROOT_IMG) repack kar raha hoon (~10s)..."
rm -f "$ROOT_IMG"
truncate -s 2560M "$ROOT_IMG"
mkfs.ext4 -q -F -L HIKMAH_ROOT "$ROOT_IMG"

mkdir -p "$MNT_DIR"
sudo mount -o loop "$ROOT_IMG" "$MNT_DIR"
sudo cp -a "$ROOTFS_DIR"/. "$MNT_DIR"/
sync
sudo umount "$MNT_DIR"
rmdir "$MNT_DIR" 2>/dev/null || true

cp -f "$0" "$SCRIPTS_DIR/p5-gnome-control-tray.sh" 2>/dev/null || true
chmod 755 "$SCRIPTS_DIR/p5-gnome-control-tray.sh" 2>/dev/null || true
sudo chown -R "$REAL_USER:$REAL_USER" "$SRC_CTRL_DIR" "$SRC_TB_DIR" "$OVERLAY_DIR" "$SCRIPTS_DIR" "$OUT_DIR"

echo ""
echo "=================================================================="
echo "  PHASE 5 COMPLETE! GNOME Control Center + GNOME Notif + < Tray."
echo "=================================================================="
echo "  Settings  : /usr/bin/hikmah-control (GNOME Adwaita Dark/Light)"
echo "  Tray      : '<' Arrow -> Dynamic 1x1..5x5 GNOME Rounded Box"
echo "  Run QEMU  : bash $SCRIPTS_DIR/run-hikmah-v2.sh"
echo "  Push Store: cd ~/hikmahstore && git push -u origin main"
echo "  Git Save  : bash $SCRIPTS_DIR/git-save.sh \"Phase 5 Complete: GNOME Control Center, GNOME Notif & < Status Tray\""
echo "=================================================================="
