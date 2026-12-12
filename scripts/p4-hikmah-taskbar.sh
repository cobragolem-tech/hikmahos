#!/usr/bin/env bash
# ==============================================================================
# Hikmah OS 2.0 (Zahida) — Phase 4:
#   Native GTK3/C Taskbar & Classic 7 Solid Dark Start Menu (hikmah-taskbar)
# ==============================================================================
# What Phase 4 builds & installs (~30-60 seconds):
#   1. Writes tracked native GTK3/C + libwnck source in ~/hikmah-v2/src/hikmah-taskbar/
#   2. Generates unique 64x64 Hikmah OS 8-Point Geometric Start Orb Emblem
#      (/usr/share/hikmah/icons/hikmah-start.png)
#   3. Compiles /usr/bin/hikmah-taskbar inside Bookworm chroot (exact glibc ABI):
#        - 40px solid dark bottom taskbar with real X11 _NET_WM_STRUT_PARTIAL dock
#          reservation (maximized xfwm4 windows never hide behind the taskbar!)
#        - Unique circular Hikmah Start Orb + Quick-Launch pins (Thunar, Markaz)
#        - Live libwnck X11 Window List (focus/minimize/restore + right-click menu)
#        - System Tray: Network status, Digital Clock + Calendar Popup, Show Desktop
#          (NO Light/Dark toggle button — clean solid dark aesthetic)
#        - Classic 7 Solid Dark Start Menu: Left apps list + "All Programs" toggle +
#          live Search bar; Right user badge + Places + System Shortcuts + Shut down
#          split button (Shut down / Restart / Log out)
#   4. Installs /usr/bin/hikmah-power + NOPASSWD sudoers rule so Shutdown/Restart work
#   5. Wires hikmah-taskbar into /usr/bin/hikmah-session
#   6. Publishes hikmah-taskbar v2.0.0 (.hik) into ~/hikmahstore (ready for git push!)
#   7. Repacks ~/hikmah-v2/out/hikmah-v2-root.img (strict chmod 700 /home/admin)
#
# Usage:
#   chmod +x ~/Downloads/hikmah-v2-p4-taskbar.sh
#   bash ~/Downloads/hikmah-v2-p4-taskbar.sh
# ==============================================================================

set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

REAL_USER="${SUDO_USER:-$USER}"
REAL_HOME="$(eval echo "~$REAL_USER")"
V2_DIR="$REAL_HOME/hikmah-v2"
OVERLAY_DIR="$V2_DIR/overlay"
SRC_DIR="$V2_DIR/src/hikmah-taskbar"
ROOTFS_DIR="$V2_DIR/rootfs"
OUT_DIR="$V2_DIR/out"
SCRIPTS_DIR="$V2_DIR/scripts"
STORE_DIR="$REAL_HOME/hikmahstore"

ROOT_IMG="$OUT_DIR/hikmah-v2-root.img"
BOOT_ISO="$OUT_DIR/hikmah-v2-boot.iso"
MNT_DIR="/tmp/hikmah-v2-p4-mnt-$$"

cleanup() {
    set +e
    for mp in "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys" "$MNT_DIR"; do
        if mountpoint -q "$mp" 2>/dev/null; then
            sudo umount -lf "$mp" 2>/dev/null || true
        fi
    done
    sudo rm -rf "$ROOTFS_DIR/tmp/taskbar-build" 2>/dev/null || true
    rmdir "$MNT_DIR" 2>/dev/null || true
}
trap cleanup EXIT

echo "=================================================================="
echo "  Hikmah OS 2.0 (Zahida) — Phase 4: Taskbar & Start Menu"
echo "=================================================================="

if [ ! -x "$ROOTFS_DIR/usr/bin/markaz" ] || [ ! -f "$BOOT_ISO" ]; then
    echo "[ERROR] Phase 1-3 workspace nahi mila ($V2_DIR)."
    exit 1
fi

sudo -v

# ---- 1. Write Tracked C Source, Makefile & Unique Hikmah Start Emblem ----
echo "[1/6] hikmah-taskbar C source & unique Hikmah Start Emblem prepare kar raha hoon..."
mkdir -p "$SRC_DIR" \
         "$OVERLAY_DIR/usr/bin" \
         "$OVERLAY_DIR/usr/share/hikmah/icons" \
         "$OVERLAY_DIR/usr/share/pixmaps" \
         "$OVERLAY_DIR/etc/hikmah" \
         "$OVERLAY_DIR/etc/sudoers.d"

cat << 'TB_MK_EOF' > "$SRC_DIR/Makefile"
CC := gcc
CFLAGS := -O2 -Wall -Wextra $(shell pkg-config --cflags gtk+-3.0 libwnck-3.0 x11)
LDFLAGS := $(shell pkg-config --libs gtk+-3.0 libwnck-3.0 x11)

all: hikmah-taskbar

hikmah-taskbar: hikmah-taskbar.c
	$(CC) $(CFLAGS) hikmah-taskbar.c -o hikmah-taskbar $(LDFLAGS)
	strip --strip-unneeded hikmah-taskbar 2>/dev/null || true

clean:
	rm -f hikmah-taskbar
TB_MK_EOF

cat << 'TB_C_EOF' > "$SRC_DIR/hikmah-taskbar.c"
/*
 * Hikmah Taskbar & Start Menu — Native GTK3/C + libwnck Shell for Hikmah OS 2.0 (Zahida)
 *
 * Features:
 *   - 40px solid dark bottom taskbar with real X11 _NET_WM_STRUT_PARTIAL reservation
 *   - Unique custom Hikmah 8-Point Geometric Start Orb (/usr/share/hikmah/icons/hikmah-start.png)
 *   - Pinned Quick-Launch (Thunar, Markaz) + Live libwnck X11 Window List with right-click menu
 *   - System Tray: Live Network indicator, Clock + Calendar popup, Show Desktop strip
 *     (No Light/Dark theme toggle button in tray — clean solid dark aesthetic)
 *   - Solid Dark Classic 7 Start Menu (default), plus shell.conf layout support
 *     for minimal10 and centered11 (ready for Phase 5 Hikmah Control!)
 */

#define _GNU_SOURCE
#define WNCK_I_KNOW_THIS_IS_UNSTABLE

#include <gtk/gtk.h>
#include <gdk/gdkx.h>
#include <gdk/gdkkeysyms.h>
#include <glib-unix.h>
#include <libwnck/libwnck.h>
#include <X11/Xlib.h>
#include <X11/Xatom.h>

#include <ctype.h>
#include <dirent.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#define TASKBAR_H       40
#define START_ICON_PATH "/usr/share/hikmah/icons/hikmah-start.png"
#define MARKAZ_ICON_PNG "/usr/share/hikmah/icons/markaz.png"
#define MAX_APPS        128

typedef enum {
    STYLE_CLASSIC7 = 0,
    STYLE_MINIMAL10 = 1,
    STYLE_CENTERED11 = 2
} ShellStyle;

typedef struct {
    char id[128];
    char name[128];
    char exec[512];
    char icon[128];
    char category[64];
} AppEntry;

typedef struct {
    /* Screen geometry */
    int mon_x, mon_y, mon_w, mon_h;
    ShellStyle style;

    /* Taskbar widgets */
    GtkWidget *bar_win;
    GtkWidget *bar_root;
    GtkWidget *bar_left_group;
    GtkWidget *start_btn;
    GtkWidget *winlist_box;
    GtkWidget *net_icon;
    GtkWidget *clk_time_lbl;
    GtkWidget *clk_date_lbl;
    GtkWidget *show_desk_btn;

    /* Start Menu widgets */
    GtkWidget *menu_win;
    GtkWidget *menu_outer;
    GtkWidget *sm_right_pane;
    GtkWidget *sm_list_box;
    GtkWidget *sm_all_btn;
    GtkWidget *sm_all_lbl;
    GtkWidget *sm_search_entry;
    gboolean showing_all_programs;
    gboolean power_menu_open;
    gint64 last_menu_close_us;

    /* Calendar popup */
    GtkWidget *cal_win;
    gint64 last_cal_close_us;

    /* Data */
    WnckScreen *wnck_screen;
    AppEntry apps[MAX_APPS];
    int app_count;
    char user_name[64];
    char home_dir[512];
} HikmahBar;

static const char *HIKMAH_BAR_CSS =
    /* ==================== SOLID DARK CLASSIC 7 PALETTE ==================== */
    "#hikmah-taskbar {\n"
    "  background-color: #161b22;\n"
    "  border-top: 1px solid #2a3340;\n"
    "  color: #e6edf3;\n"
    "}\n"
    "#start-orb {\n"
    "  min-width: 34px;\n"
    "  min-height: 34px;\n"
    "  padding: 0;\n"
    "  margin: 2px 6px 2px 6px;\n"
    "  border-radius: 999px;\n"
    "  background-color: #1b2838;\n"
    "  border: 1px solid #355275;\n"
    "  box-shadow: none;\n"
    "}\n"
    "#start-orb:hover {\n"
    "  background-color: #233852;\n"
    "  border-color: #4c8bf5;\n"
    "}\n"
    "#start-orb.active {\n"
    "  background-color: #28466b;\n"
    "  border-color: #58a6ff;\n"
    "}\n"
    ".pin-btn {\n"
    "  min-width: 38px;\n"
    "  min-height: 34px;\n"
    "  padding: 2px 6px;\n"
    "  margin: 2px 1px;\n"
    "  border-radius: 4px;\n"
    "  background-color: transparent;\n"
    "  border: 1px solid transparent;\n"
    "  box-shadow: none;\n"
    "}\n"
    ".pin-btn:hover {\n"
    "  background-color: #263140;\n"
    "  border-color: #2f3b4c;\n"
    "}\n"
    ".tb-sep {\n"
    "  background-color: #2a3340;\n"
    "  min-width: 1px;\n"
    "  margin: 8px 5px;\n"
    "}\n"
    ".win-btn {\n"
    "  min-height: 32px;\n"
    "  padding: 2px 10px;\n"
    "  margin: 3px 2px;\n"
    "  border-radius: 4px;\n"
    "  background-color: #1d2430;\n"
    "  border: 1px solid #2a3340;\n"
    "  border-bottom: 2px solid #566375;\n"
    "  color: #cdd6e0;\n"
    "  font-size: 12px;\n"
    "  box-shadow: none;\n"
    "}\n"
    ".win-btn:hover {\n"
    "  background-color: #263140;\n"
    "  border-color: #394658;\n"
    "  color: #ffffff;\n"
    "}\n"
    ".win-btn.active {\n"
    "  background-color: #27364a;\n"
    "  border-color: #3a4e68;\n"
    "  border-bottom: 2px solid #3b82f6;\n"
    "  color: #ffffff;\n"
    "  font-weight: 600;\n"
    "}\n"
    ".win-btn.minimized {\n"
    "  background-color: transparent;\n"
    "  border-color: transparent;\n"
    "  border-bottom: 2px solid #394658;\n"
    "  color: #8b949e;\n"
    "}\n"
    ".tray-btn {\n"
    "  padding: 2px 8px;\n"
    "  margin: 2px 1px;\n"
    "  border-radius: 4px;\n"
    "  background-color: transparent;\n"
    "  border: 1px solid transparent;\n"
    "  color: #e6edf3;\n"
    "  box-shadow: none;\n"
    "}\n"
    ".tray-btn:hover {\n"
    "  background-color: #263140;\n"
    "  border-color: #2f3b4c;\n"
    "}\n"
    ".clk-time { font-size: 11px; font-weight: 600; color: #e6edf3; }\n"
    ".clk-date { font-size: 10px; color: #9aa7b8; }\n"
    "#show-desktop {\n"
    "  min-width: 12px;\n"
    "  padding: 0;\n"
    "  margin: 0;\n"
    "  border-radius: 0;\n"
    "  background-color: #1c232d;\n"
    "  border: none;\n"
    "  border-left: 1px solid #2a3340;\n"
    "  box-shadow: none;\n"
    "}\n"
    "#show-desktop:hover {\n"
    "  background-color: #2c3a4d;\n"
    "}\n"
    /* ==================== SOLID DARK START MENU ==================== */
    "#hikmah-start-menu {\n"
    "  background-color: #1b222c;\n"
    "  padding: 8px;\n"
    "  border: 1px solid #394658;\n"
    "  border-radius: 6px 6px 0 0;\n"
    "  color: #e6edf3;\n"
    "}\n"
    "#hikmah-start-menu.centered-menu {\n"
    "  border-radius: 8px;\n"
    "}\n"
    "#sm-left-pane {\n"
    "  background-color: #12171e;\n"
    "  border: 1px solid #2a3340;\n"
    "  border-radius: 5px;\n"
    "}\n"
    ".sm-prog-btn {\n"
    "  padding: 6px 8px;\n"
    "  margin: 1px 4px;\n"
    "  border-radius: 4px;\n"
    "  background-color: transparent;\n"
    "  border: 1px solid transparent;\n"
    "  color: #e6edf3;\n"
    "  font-size: 12px;\n"
    "  box-shadow: none;\n"
    "}\n"
    ".sm-prog-btn:hover {\n"
    "  background-color: #263140;\n"
    "  border-color: #324154;\n"
    "}\n"
    ".sm-all-btn {\n"
    "  padding: 6px 10px;\n"
    "  margin: 3px 5px 5px 5px;\n"
    "  border-radius: 4px;\n"
    "  background-color: transparent;\n"
    "  border: 1px solid transparent;\n"
    "  color: #cdd6e0;\n"
    "  font-size: 12px;\n"
    "  font-weight: 600;\n"
    "  box-shadow: none;\n"
    "}\n"
    ".sm-all-btn:hover {\n"
    "  background-color: #263140;\n"
    "  border-color: #324154;\n"
    "  color: #ffffff;\n"
    "}\n"
    "#sm-search-wrap {\n"
    "  background-color: #161c24;\n"
    "  border-top: 1px solid #2a3340;\n"
    "  padding: 8px;\n"
    "}\n"
    "#sm-search {\n"
    "  background-color: #0d1117;\n"
    "  color: #e6edf3;\n"
    "  border: 1px solid #394658;\n"
    "  border-radius: 4px;\n"
    "  padding: 5px 8px;\n"
    "  font-size: 12px;\n"
    "  caret-color: #3b82f6;\n"
    "}\n"
    "#sm-search:focus {\n"
    "  border-color: #3b82f6;\n"
    "}\n"
    "#sm-user-card {\n"
    "  padding: 8px 6px 10px 6px;\n"
    "}\n"
    "#sm-user-avatar {\n"
    "  min-width: 38px;\n"
    "  min-height: 38px;\n"
    "  border-radius: 8px;\n"
    "  background-color: #2563eb;\n"
    "  color: #ffffff;\n"
    "  font-weight: 700;\n"
    "  font-size: 16px;\n"
    "}\n"
    ".sm-user-name { font-size: 13px; font-weight: 700; color: #e6edf3; }\n"
    ".sm-user-sub  { font-size: 10px; color: #7d8a99; }\n"
    ".sm-place-btn {\n"
    "  padding: 6px 10px;\n"
    "  margin: 1px 0;\n"
    "  border-radius: 4px;\n"
    "  background-color: transparent;\n"
    "  border: 1px solid transparent;\n"
    "  color: #dde5ee;\n"
    "  font-size: 12px;\n"
    "  box-shadow: none;\n"
    "}\n"
    ".sm-place-btn:hover {\n"
    "  background-color: #263140;\n"
    "  border-color: #324154;\n"
    "  color: #ffffff;\n"
    "}\n"
    ".sm-sep {\n"
    "  background-color: #2a3340;\n"
    "  min-height: 1px;\n"
    "  margin: 5px 6px;\n"
    "}\n"
    ".sd-main {\n"
    "  padding: 5px 10px;\n"
    "  border-radius: 4px 0 0 4px;\n"
    "  background-color: #232c39;\n"
    "  border: 1px solid #394658;\n"
    "  border-right: none;\n"
    "  color: #e6edf3;\n"
    "  font-size: 11.5px;\n"
    "  font-weight: 600;\n"
    "  box-shadow: none;\n"
    "}\n"
    ".sd-arrow {\n"
    "  padding: 5px 8px;\n"
    "  border-radius: 0 4px 4px 0;\n"
    "  background-color: #232c39;\n"
    "  border: 1px solid #394658;\n"
    "  color: #b4c0ce;\n"
    "  font-size: 10px;\n"
    "  box-shadow: none;\n"
    "}\n"
    ".sd-main:hover, .sd-arrow:hover {\n"
    "  background-color: #2d394a;\n"
    "  border-color: #3b82f6;\n"
    "  color: #ffffff;\n"
    "}\n"
    /* ==================== CALENDAR & MENUS ==================== */
    "#hikmah-cal-popup {\n"
    "  background-color: #1f2733;\n"
    "  border: 1px solid #394658;\n"
    "  border-radius: 6px;\n"
    "  padding: 8px;\n"
    "}\n"
    "calendar {\n"
    "  background-color: #12171e;\n"
    "  color: #e6edf3;\n"
    "  border: 1px solid #2a3340;\n"
    "  border-radius: 4px;\n"
    "}\n"
    "calendar:selected { background-color: #3b82f6; color: #ffffff; }\n"
    "menu {\n"
    "  background-color: #1f2733;\n"
    "  color: #e6edf3;\n"
    "  border: 1px solid #394658;\n"
    "}\n"
    "menuitem { padding: 5px 14px; }\n"
    "menuitem:hover { background-color: #2563eb; color: #ffffff; }\n";

/* ==================== HELPERS ==================== */
static void spawn_detached(const char *cmd) {
    if (!cmd || !cmd[0]) return;
    gchar *argv[4] = { (gchar *)"/bin/sh", (gchar *)"-c", (gchar *)cmd, NULL };
    g_spawn_async(NULL, argv, NULL, G_SPAWN_SEARCH_PATH, NULL, NULL, NULL, NULL);
}

static void open_folder(const char *path) {
    if (!path || !path[0]) return;
    gchar *q = g_shell_quote(path);
    gchar *cmd = g_strdup_printf("/usr/bin/thunar %s", q);
    spawn_detached(cmd);
    g_free(cmd);
    g_free(q);
}

static GtkWidget *make_icon_widget(const char *icon_name, int px) {
    if (icon_name && icon_name[0] == '/' && access(icon_name, R_OK) == 0) {
        GdkPixbuf *pb = gdk_pixbuf_new_from_file_at_scale(icon_name, px, px, TRUE, NULL);
        if (pb) {
            GtkWidget *img = gtk_image_new_from_pixbuf(pb);
            g_object_unref(pb);
            return img;
        }
    }
    if (icon_name && strcmp(icon_name, "markaz") == 0 && access(MARKAZ_ICON_PNG, R_OK) == 0) {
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

static void parse_shell_conf_file(HikmahBar *hb, const char *path) {
    FILE *f = fopen(path, "r");
    if (!f) return;
    char line[256];
    while (fgets(line, sizeof(line), f)) {
        line[strcspn(line, "\r\n")] = 0;
        if (strncmp(line, "STYLE=", 6) == 0) {
            const char *v = line + 6;
            if (strcasecmp(v, "minimal10") == 0) hb->style = STYLE_MINIMAL10;
            else if (strcasecmp(v, "centered11") == 0) hb->style = STYLE_CENTERED11;
            else hb->style = STYLE_CLASSIC7;
        }
    }
    fclose(f);
}

static void load_shell_style(HikmahBar *hb) {
    hb->style = STYLE_CLASSIC7;
    parse_shell_conf_file(hb, "/etc/hikmah/shell.conf");
    char upath[640];
    snprintf(upath, sizeof(upath), "%s/.config/hikmah/shell.conf", hb->home_dir);
    parse_shell_conf_file(hb, upath);
}

/* ==================== DESKTOP APP SCANNER ==================== */
static int cmp_apps(const void *a, const void *b) {
    return strcasecmp(((const AppEntry *)a)->name, ((const AppEntry *)b)->name);
}

static bool app_already_loaded(HikmahBar *hb, const char *id) {
    for (int i = 0; i < hb->app_count; i++) {
        if (strcmp(hb->apps[i].id, id) == 0) return true;
    }
    return false;
}

static void strip_exec_field_codes(char *exec) {
    char *p = exec;
    while (*p) {
        if (p[0] == '%' && p[1] != '\0') {
            p[0] = ' ';
            p[1] = ' ';
            p += 2;
        } else {
            p++;
        }
    }
    size_t len = strlen(exec);
    while (len > 0 && isspace((unsigned char)exec[len - 1])) exec[--len] = 0;
}

static void scan_desktop_dir(HikmahBar *hb, const char *dir_path) {
    DIR *d = opendir(dir_path);
    if (!d) return;
    struct dirent *de;
    while ((de = readdir(d)) != NULL && hb->app_count < MAX_APPS) {
        size_t nlen = strlen(de->d_name);
        if (nlen < 9 || strcmp(de->d_name + nlen - 8, ".desktop") != 0) continue;

        char fpath[640];
        snprintf(fpath, sizeof(fpath), "%s/%s", dir_path, de->d_name);
        FILE *f = fopen(fpath, "r");
        if (!f) continue;

        AppEntry a;
        memset(&a, 0, sizeof(a));
        snprintf(a.id, sizeof(a.id), "%.*s", (int)(nlen - 8), de->d_name);
        snprintf(a.icon, sizeof(a.icon), "application-x-executable");
        bool in_entry = false, nodisplay = false, hidden = false;
        char type[32] = "";

        char line[512];
        while (fgets(line, sizeof(line), f)) {
            line[strcspn(line, "\r\n")] = 0;
            if (line[0] == '[') {
                in_entry = (strcmp(line, "[Desktop Entry]") == 0);
                continue;
            }
            if (!in_entry) continue;
            if (strncmp(line, "Type=", 5) == 0) snprintf(type, sizeof(type), "%.31s", line + 5);
            else if (strncmp(line, "Name=", 5) == 0 && !a.name[0]) snprintf(a.name, sizeof(a.name), "%.127s", line + 5);
            else if (strncmp(line, "Exec=", 5) == 0 && !a.exec[0]) snprintf(a.exec, sizeof(a.exec), "%.511s", line + 5);
            else if (strncmp(line, "Icon=", 5) == 0) snprintf(a.icon, sizeof(a.icon), "%.127s", line + 5);
            else if (strncmp(line, "Categories=", 11) == 0) snprintf(a.category, sizeof(a.category), "%.63s", line + 11);
            else if (strcmp(line, "NoDisplay=true") == 0) nodisplay = true;
            else if (strcmp(line, "Hidden=true") == 0) hidden = true;
        }
        fclose(f);

        if (!nodisplay && !hidden && strcmp(type, "Application") == 0 &&
            a.name[0] && a.exec[0] && !app_already_loaded(hb, a.id)) {
            strip_exec_field_codes(a.exec);
            hb->apps[hb->app_count++] = a;
        }
    }
    closedir(d);
}

static void load_applications(HikmahBar *hb) {
    hb->app_count = 0;
    scan_desktop_dir(hb, "/usr/share/applications");
    char local_dir[640];
    snprintf(local_dir, sizeof(local_dir), "%s/.local/share/applications", hb->home_dir);
    scan_desktop_dir(hb, local_dir);
    qsort(hb->apps, (size_t)hb->app_count, sizeof(AppEntry), cmp_apps);
}

/* ==================== X11 STRUT & GEOMETRY ==================== */
static void update_monitor_geometry(HikmahBar *hb) {
    GdkDisplay *dpy = gdk_display_get_default();
    GdkMonitor *mon = dpy ? gdk_display_get_primary_monitor(dpy) : NULL;
    if (!mon && dpy) mon = gdk_display_get_monitor(dpy, 0);
    GdkRectangle geo = { 0, 0, 1280, 720 };
    if (mon) gdk_monitor_get_geometry(mon, &geo);
    hb->mon_x = geo.x;
    hb->mon_y = geo.y;
    hb->mon_w = (geo.width > 320) ? geo.width : 1280;
    hb->mon_h = (geo.height > 240) ? geo.height : 720;
}

static void apply_x11_strut(HikmahBar *hb) {
    GdkWindow *gw = gtk_widget_get_window(hb->bar_win);
    if (!gw) return;
    Display *xdpy = gdk_x11_display_get_xdisplay(gdk_display_get_default());
    Window xwin = gdk_x11_window_get_xid(gw);
    if (!xdpy || !xwin) return;

    long strut_partial[12] = { 0 };
    strut_partial[3]  = TASKBAR_H;                       /* bottom */
    strut_partial[10] = hb->mon_x;                       /* bottom_start_x */
    strut_partial[11] = hb->mon_x + hb->mon_w - 1;       /* bottom_end_x */

    Atom atom_partial = XInternAtom(xdpy, "_NET_WM_STRUT_PARTIAL", False);
    Atom atom_strut   = XInternAtom(xdpy, "_NET_WM_STRUT", False);
    XChangeProperty(xdpy, xwin, atom_partial, XA_CARDINAL, 32, PropModeReplace,
                    (const unsigned char *)strut_partial, 12);
    XChangeProperty(xdpy, xwin, atom_strut, XA_CARDINAL, 32, PropModeReplace,
                    (const unsigned char *)strut_partial, 4);
    XFlush(xdpy);
}

static void position_taskbar(HikmahBar *hb) {
    update_monitor_geometry(hb);
    gtk_widget_set_size_request(hb->bar_win, hb->mon_w, TASKBAR_H);
    gtk_window_resize(GTK_WINDOW(hb->bar_win), hb->mon_w, TASKBAR_H);
    gtk_window_move(GTK_WINDOW(hb->bar_win), hb->mon_x, hb->mon_y + hb->mon_h - TASKBAR_H);
    apply_x11_strut(hb);
}

/* ==================== START MENU CONTROL ==================== */
static void hide_start_menu(HikmahBar *hb) {
    if (gtk_widget_get_visible(hb->menu_win)) {
        gtk_widget_hide(hb->menu_win);
        hb->last_menu_close_us = g_get_monotonic_time();
    }
    gtk_style_context_remove_class(gtk_widget_get_style_context(hb->start_btn), "active");
}

static void hide_calendar(HikmahBar *hb) {
    if (gtk_widget_get_visible(hb->cal_win)) {
        gtk_widget_hide(hb->cal_win);
        hb->last_cal_close_us = g_get_monotonic_time();
    }
}

static void on_app_item_clicked(GtkWidget *btn, gpointer data) {
    HikmahBar *hb = (HikmahBar *)data;
    const char *exec_cmd = (const char *)g_object_get_data(G_OBJECT(btn), "app-exec");
    hide_start_menu(hb);
    if (exec_cmd) spawn_detached(exec_cmd);
}

static void populate_start_list(HikmahBar *hb, const char *filter) {
    GList *children = gtk_container_get_children(GTK_CONTAINER(hb->sm_list_box));
    for (GList *l = children; l != NULL; l = l->next) {
        gtk_widget_destroy(GTK_WIDGET(l->data));
    }
    g_list_free(children);

    bool has_filter = (filter && filter[0] != '\0');
    int added = 0;

    for (int i = 0; i < hb->app_count; i++) {
        AppEntry *a = &hb->apps[i];
        if (has_filter) {
            if (!strcasestr(a->name, filter) && !strcasestr(a->id, filter)) continue;
        } else if (!hb->showing_all_programs && hb->style == STYLE_CLASSIC7) {
            /* Pinned / frequent primary view: show up to 9 core apps cleanly */
            if (added >= 9) break;
        }

        GtkWidget *btn = gtk_button_new();
        gtk_button_set_relief(GTK_BUTTON(btn), GTK_RELIEF_NONE);
        gtk_style_context_add_class(gtk_widget_get_style_context(btn), "sm-prog-btn");
        gtk_widget_set_can_focus(btn, FALSE);

        GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 9);
        GtkWidget *ic  = make_icon_widget(a->icon, 24);
        GtkWidget *lbl = gtk_label_new(a->name);
        gtk_label_set_xalign(GTK_LABEL(lbl), 0.0f);
        gtk_label_set_ellipsize(GTK_LABEL(lbl), PANGO_ELLIPSIZE_END);
        gtk_box_pack_start(GTK_BOX(row), ic, FALSE, FALSE, 0);
        gtk_box_pack_start(GTK_BOX(row), lbl, TRUE, TRUE, 0);
        gtk_container_add(GTK_CONTAINER(btn), row);

        g_object_set_data_full(G_OBJECT(btn), "app-exec", g_strdup(a->exec), g_free);
        g_signal_connect(btn, "clicked", G_CALLBACK(on_app_item_clicked), hb);
        gtk_box_pack_start(GTK_BOX(hb->sm_list_box), btn, FALSE, FALSE, 0);
        added++;
    }

    if (added == 0) {
        GtkWidget *empty = gtk_label_new("No matching programs found.");
        gtk_label_set_xalign(GTK_LABEL(empty), 0.0f);
        gtk_widget_set_size_request(empty, -1, 32);
        gtk_box_pack_start(GTK_BOX(hb->sm_list_box), empty, FALSE, FALSE, 6);
    }

    gtk_widget_show_all(hb->sm_list_box);
}

static void apply_shell_layout(HikmahBar *hb) {
    /* Adjust taskbar alignment & start menu visibility based on active style */
    if (hb->style == STYLE_CENTERED11) {
        gtk_widget_set_halign(hb->bar_left_group, GTK_ALIGN_CENTER);
        gtk_style_context_add_class(gtk_widget_get_style_context(hb->menu_win), "centered-menu");
        gtk_widget_show_all(hb->sm_right_pane);
    } else if (hb->style == STYLE_MINIMAL10) {
        gtk_widget_set_halign(hb->bar_left_group, GTK_ALIGN_START);
        gtk_style_context_remove_class(gtk_widget_get_style_context(hb->menu_win), "centered-menu");
        gtk_widget_hide(hb->sm_right_pane);
    } else {
        /* Default: Classic 7 Solid Dark (exact layout from Salim Bhai's HTML design) */
        gtk_widget_set_halign(hb->bar_left_group, GTK_ALIGN_START);
        gtk_style_context_remove_class(gtk_widget_get_style_context(hb->menu_win), "centered-menu");
        gtk_widget_show_all(hb->sm_right_pane);
    }
}

static void show_start_menu(HikmahBar *hb) {
    hide_calendar(hb);
    load_applications(hb);
    hb->showing_all_programs = (hb->style == STYLE_MINIMAL10);
    gtk_label_set_text(GTK_LABEL(hb->sm_all_lbl),
        hb->showing_all_programs ? "◂  Back" : "▸  All Programs");
    gtk_entry_set_text(GTK_ENTRY(hb->sm_search_entry), "");
    populate_start_list(hb, "");

    int mw = (hb->style == STYLE_MINIMAL10) ? 286 : 416;
    int mh = 486;
    if (mh > hb->mon_h - TASKBAR_H - 16) mh = hb->mon_h - TASKBAR_H - 16;

    int mx = hb->mon_x;
    int my = hb->mon_y + hb->mon_h - TASKBAR_H - mh;
    if (hb->style == STYLE_CENTERED11) {
        mx = hb->mon_x + (hb->mon_w - mw) / 2;
        my -= 8;
    }

    gtk_widget_set_size_request(hb->menu_win, mw, mh);
    gtk_window_resize(GTK_WINDOW(hb->menu_win), mw, mh);
    gtk_window_move(GTK_WINDOW(hb->menu_win), mx, my);
    gtk_widget_show_all(hb->menu_win);
    apply_shell_layout(hb);
    gtk_window_present(GTK_WINDOW(hb->menu_win));
    gtk_widget_grab_focus(hb->sm_search_entry);
    gtk_style_context_add_class(gtk_widget_get_style_context(hb->start_btn), "active");
}

static void toggle_start_menu(GtkWidget *w, gpointer data) {
    (void)w;
    HikmahBar *hb = (HikmahBar *)data;
    if (gtk_widget_get_visible(hb->menu_win)) {
        hide_start_menu(hb);
        return;
    }
    /* Avoid focus-out + click bounce reopening the menu immediately */
    if ((g_get_monotonic_time() - hb->last_menu_close_us) < 220000) {
        return;
    }
    show_start_menu(hb);
}

static gboolean on_menu_focus_out(GtkWidget *w, GdkEventFocus *ev, gpointer data) {
    (void)w; (void)ev;
    HikmahBar *hb = (HikmahBar *)data;
    if (!hb->power_menu_open) {
        hide_start_menu(hb);
    }
    return FALSE;
}

static gboolean on_menu_key_press(GtkWidget *w, GdkEventKey *ev, gpointer data) {
    (void)w;
    HikmahBar *hb = (HikmahBar *)data;
    if (ev->keyval == GDK_KEY_Escape) {
        hide_start_menu(hb);
        return TRUE;
    }
    if (ev->keyval == GDK_KEY_Return || ev->keyval == GDK_KEY_KP_Enter) {
        GList *children = gtk_container_get_children(GTK_CONTAINER(hb->sm_list_box));
        if (children) {
            GtkWidget *first = GTK_WIDGET(children->data);
            const char *exec_cmd = (const char *)g_object_get_data(G_OBJECT(first), "app-exec");
            if (exec_cmd) {
                hide_start_menu(hb);
                spawn_detached(exec_cmd);
            }
            g_list_free(children);
        }
        return TRUE;
    }
    return FALSE;
}

static void on_search_changed(GtkEntry *entry, gpointer data) {
    HikmahBar *hb = (HikmahBar *)data;
    populate_start_list(hb, gtk_entry_get_text(entry));
}

static void on_all_programs_clicked(GtkWidget *btn, gpointer data) {
    (void)btn;
    HikmahBar *hb = (HikmahBar *)data;
    hb->showing_all_programs = !hb->showing_all_programs;
    gtk_label_set_text(GTK_LABEL(hb->sm_all_lbl),
        hb->showing_all_programs ? "◂  Back" : "▸  All Programs");
    gtk_entry_set_text(GTK_ENTRY(hb->sm_search_entry), "");
    populate_start_list(hb, "");
}

/* ==================== PLACES & POWER ACTIONS ==================== */
static void on_place_clicked(GtkWidget *btn, gpointer data) {
    HikmahBar *hb = (HikmahBar *)data;
    const char *path = (const char *)g_object_get_data(G_OBJECT(btn), "place-path");
    const char *cmd  = (const char *)g_object_get_data(G_OBJECT(btn), "place-cmd");
    hide_start_menu(hb);
    if (path) open_folder(path);
    else if (cmd) spawn_detached(cmd);
}

static void on_power_shutdown(GtkWidget *w, gpointer data) {
    (void)w;
    hide_start_menu((HikmahBar *)data);
    spawn_detached("/usr/bin/hikmah-power poweroff");
}

static void on_power_reboot(GtkWidget *w, gpointer data) {
    (void)w;
    hide_start_menu((HikmahBar *)data);
    spawn_detached("/usr/bin/hikmah-power reboot");
}

static void on_power_logout(GtkWidget *w, gpointer data) {
    (void)w;
    hide_start_menu((HikmahBar *)data);
    spawn_detached("/usr/bin/hikmah-power logout");
}

static void on_power_menu_done(GtkWidget *menu, gpointer data) {
    (void)menu;
    HikmahBar *hb = (HikmahBar *)data;
    hb->power_menu_open = FALSE;
}

static void on_power_arrow_clicked(GtkWidget *btn, gpointer data) {
    HikmahBar *hb = (HikmahBar *)data;
    GtkWidget *menu = gtk_menu_new();

    GtkWidget *mi_reb = gtk_menu_item_new_with_label("Restart");
    GtkWidget *mi_log = gtk_menu_item_new_with_label("Log out");
    GtkWidget *mi_off = gtk_menu_item_new_with_label("Shut down");

    g_signal_connect(mi_reb, "activate", G_CALLBACK(on_power_reboot), hb);
    g_signal_connect(mi_log, "activate", G_CALLBACK(on_power_logout), hb);
    g_signal_connect(mi_off, "activate", G_CALLBACK(on_power_shutdown), hb);

    gtk_menu_shell_append(GTK_MENU_SHELL(menu), mi_reb);
    gtk_menu_shell_append(GTK_MENU_SHELL(menu), mi_log);
    gtk_menu_shell_append(GTK_MENU_SHELL(menu), gtk_separator_menu_item_new());
    gtk_menu_shell_append(GTK_MENU_SHELL(menu), mi_off);

    hb->power_menu_open = TRUE;
    g_signal_connect(menu, "deactivate", G_CALLBACK(on_power_menu_done), hb);
    gtk_widget_show_all(menu);
    gtk_menu_popup_at_widget(GTK_MENU(menu), btn, GDK_GRAVITY_NORTH_WEST, GDK_GRAVITY_SOUTH_WEST, NULL);
}

/* ==================== LIVE X11 WINDOW LIST (libwnck) ==================== */
static void on_win_ctx_min(GtkWidget *m, gpointer data) {
    (void)m;
    WnckWindow *win = (WnckWindow *)data;
    if (wnck_window_is_minimized(win)) wnck_window_unminimize(win, 0);
    else wnck_window_minimize(win);
}

static void on_win_ctx_max(GtkWidget *m, gpointer data) {
    (void)m;
    WnckWindow *win = (WnckWindow *)data;
    if (wnck_window_is_maximized(win)) wnck_window_unmaximize(win);
    else wnck_window_maximize(win);
}

static void on_win_ctx_close(GtkWidget *m, gpointer data) {
    (void)m;
    wnck_window_close((WnckWindow *)data, 0);
}

static gboolean on_win_btn_press(GtkWidget *btn, GdkEventButton *ev, gpointer data) {
    (void)data;
    WnckWindow *win = (WnckWindow *)g_object_get_data(G_OBJECT(btn), "wnck-win");
    if (!win) return FALSE;

    if (ev->button == 3) {
        GtkWidget *menu = gtk_menu_new();
        GtkWidget *m_min = gtk_menu_item_new_with_label(wnck_window_is_minimized(win) ? "Restore" : "Minimize");
        GtkWidget *m_max = gtk_menu_item_new_with_label(wnck_window_is_maximized(win) ? "Unmaximize" : "Maximize");
        GtkWidget *m_cls = gtk_menu_item_new_with_label("Close");

        g_signal_connect(m_min, "activate", G_CALLBACK(on_win_ctx_min), win);
        g_signal_connect(m_max, "activate", G_CALLBACK(on_win_ctx_max), win);
        g_signal_connect(m_cls, "activate", G_CALLBACK(on_win_ctx_close), win);

        gtk_menu_shell_append(GTK_MENU_SHELL(menu), m_min);
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), m_max);
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), gtk_separator_menu_item_new());
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), m_cls);
        gtk_widget_show_all(menu);
        gtk_menu_popup_at_pointer(GTK_MENU(menu), (const GdkEvent *)ev);
        return TRUE;
    }
    return FALSE;
}

static void on_win_btn_clicked(GtkWidget *btn, gpointer data) {
    HikmahBar *hb = (HikmahBar *)data;
    WnckWindow *win = (WnckWindow *)g_object_get_data(G_OBJECT(btn), "wnck-win");
    if (!win) return;
    hide_start_menu(hb);
    hide_calendar(hb);

    WnckWindow *active = wnck_screen_get_active_window(hb->wnck_screen);
    if (win == active && !wnck_window_is_minimized(win)) {
        wnck_window_minimize(win);
    } else {
        if (wnck_window_is_minimized(win)) wnck_window_unminimize(win, 0);
        wnck_window_activate(win, 0);
    }
}

static void rebuild_window_list(HikmahBar *hb) {
    if (!hb->winlist_box || !hb->wnck_screen) return;

    GList *old = gtk_container_get_children(GTK_CONTAINER(hb->winlist_box));
    for (GList *l = old; l != NULL; l = l->next) {
        gtk_widget_destroy(GTK_WIDGET(l->data));
    }
    g_list_free(old);

    WnckWindow *active = wnck_screen_get_active_window(hb->wnck_screen);
    GList *wins = wnck_screen_get_windows(hb->wnck_screen);

    for (GList *l = wins; l != NULL; l = l->next) {
        WnckWindow *w = (WnckWindow *)l->data;
        if (wnck_window_is_skip_tasklist(w)) continue;
        WnckWindowType wt = wnck_window_get_window_type(w);
        if (wt == WNCK_WINDOW_DESKTOP || wt == WNCK_WINDOW_DOCK) continue;

        const char *title = wnck_window_get_name(w);
        if (!title || !title[0]) title = "Window";

        GtkWidget *btn = gtk_button_new();
        gtk_button_set_relief(GTK_BUTTON(btn), GTK_RELIEF_NONE);
        gtk_widget_set_can_focus(btn, FALSE);
        gtk_widget_set_tooltip_text(btn, title);

        GtkStyleContext *sc = gtk_widget_get_style_context(btn);
        gtk_style_context_add_class(sc, "win-btn");
        if (w == active && !wnck_window_is_minimized(w)) gtk_style_context_add_class(sc, "active");
        else if (wnck_window_is_minimized(w)) gtk_style_context_add_class(sc, "minimized");

        GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
        GdkPixbuf *mini = wnck_window_get_mini_icon(w);
        GtkWidget *ic = NULL;
        if (mini) {
            GdkPixbuf *scaled = gdk_pixbuf_scale_simple(mini, 18, 18, GDK_INTERP_BILINEAR);
            ic = gtk_image_new_from_pixbuf(scaled ? scaled : mini);
            if (scaled) g_object_unref(scaled);
        } else {
            ic = make_icon_widget("application-x-executable", 18);
        }

        GtkWidget *lbl = gtk_label_new(title);
        gtk_label_set_ellipsize(GTK_LABEL(lbl), PANGO_ELLIPSIZE_END);
        gtk_label_set_max_width_chars(GTK_LABEL(lbl), 18);
        gtk_label_set_xalign(GTK_LABEL(lbl), 0.0f);

        gtk_box_pack_start(GTK_BOX(row), ic, FALSE, FALSE, 0);
        gtk_box_pack_start(GTK_BOX(row), lbl, TRUE, TRUE, 0);
        gtk_container_add(GTK_CONTAINER(btn), row);

        g_object_set_data(G_OBJECT(btn), "wnck-win", w);
        g_signal_connect(btn, "clicked", G_CALLBACK(on_win_btn_clicked), hb);
        g_signal_connect(btn, "button-press-event", G_CALLBACK(on_win_btn_press), hb);
        gtk_box_pack_start(GTK_BOX(hb->winlist_box), btn, FALSE, FALSE, 0);
    }

    gtk_widget_show_all(hb->winlist_box);
}

static void on_wnck_win_event(WnckWindow *win, gpointer data) {
    (void)win;
    rebuild_window_list((HikmahBar *)data);
}

static void on_wnck_state_changed(WnckWindow *win, guint mask, guint state, gpointer data) {
    (void)win; (void)mask; (void)state;
    rebuild_window_list((HikmahBar *)data);
}

static void on_wnck_window_opened(WnckScreen *scr, WnckWindow *win, gpointer data) {
    (void)scr;
    HikmahBar *hb = (HikmahBar *)data;
    g_signal_connect(win, "name-changed", G_CALLBACK(on_wnck_win_event), hb);
    g_signal_connect(win, "icon-changed", G_CALLBACK(on_wnck_win_event), hb);
    g_signal_connect(win, "state-changed", G_CALLBACK(on_wnck_state_changed), hb);
    rebuild_window_list(hb);
}

static void on_wnck_window_closed(WnckScreen *scr, WnckWindow *win, gpointer data) {
    (void)scr; (void)win;
    rebuild_window_list((HikmahBar *)data);
}

static void on_wnck_active_changed(WnckScreen *scr, WnckWindow *prev, gpointer data) {
    (void)scr; (void)prev;
    rebuild_window_list((HikmahBar *)data);
}

/* ==================== SYSTEM TRAY (CLOCK, CALENDAR, NETWORK, SHOW DESKTOP) ==================== */
static gboolean update_clock_cb(gpointer data) {
    HikmahBar *hb = (HikmahBar *)data;
    time_t now = time(NULL);
    struct tm *tm = localtime(&now);
    if (!tm) return G_SOURCE_CONTINUE;

    char tbuf[32], dbuf[32];
    strftime(tbuf, sizeof(tbuf), "%I:%M %p", tm);
    if (tbuf[0] == '0') memmove(tbuf, tbuf + 1, strlen(tbuf));
    strftime(dbuf, sizeof(dbuf), "%d-%m-%Y", tm);

    gtk_label_set_text(GTK_LABEL(hb->clk_time_lbl), tbuf);
    gtk_label_set_text(GTK_LABEL(hb->clk_date_lbl), dbuf);
    return G_SOURCE_CONTINUE;
}

static gboolean update_network_cb(gpointer data) {
    HikmahBar *hb = (HikmahBar *)data;
    bool connected = false;
    DIR *d = opendir("/sys/class/net");
    if (d) {
        struct dirent *de;
        while ((de = readdir(d)) != NULL) {
            if (de->d_name[0] == '.' || strcmp(de->d_name, "lo") == 0) continue;
            char p[320], st[32] = "";
            snprintf(p, sizeof(p), "/sys/class/net/%s/operstate", de->d_name);
            FILE *f = fopen(p, "r");
            if (f) {
                if (fgets(st, sizeof(st), f)) {
                    if (strncmp(st, "up", 2) == 0) connected = true;
                }
                fclose(f);
            }
            if (connected) break;
        }
        closedir(d);
    }

    gtk_image_set_from_icon_name(GTK_IMAGE(hb->net_icon),
        connected ? "network-wired-symbolic" : "network-offline-symbolic", GTK_ICON_SIZE_MENU);
    gtk_image_set_pixel_size(GTK_IMAGE(hb->net_icon), 16);
    gtk_widget_set_tooltip_text(hb->net_icon, connected ? "Network: Connected" : "Network: Offline");
    return G_SOURCE_CONTINUE;
}

static void on_clock_clicked(GtkWidget *btn, gpointer data) {
    (void)btn;
    HikmahBar *hb = (HikmahBar *)data;
    hide_start_menu(hb);
    if (gtk_widget_get_visible(hb->cal_win)) {
        hide_calendar(hb);
        return;
    }
    if ((g_get_monotonic_time() - hb->last_cal_close_us) < 220000) return;

    int cw = 268, ch = 228;
    gtk_window_resize(GTK_WINDOW(hb->cal_win), cw, ch);
    gtk_window_move(GTK_WINDOW(hb->cal_win),
        hb->mon_x + hb->mon_w - cw - 8,
        hb->mon_y + hb->mon_h - TASKBAR_H - ch - 6);
    gtk_widget_show_all(hb->cal_win);
    gtk_window_present(GTK_WINDOW(hb->cal_win));
}

static gboolean on_cal_focus_out(GtkWidget *w, GdkEventFocus *ev, gpointer data) {
    (void)w; (void)ev;
    hide_calendar((HikmahBar *)data);
    return FALSE;
}

static void on_show_desktop_clicked(GtkWidget *btn, gpointer data) {
    (void)btn;
    HikmahBar *hb = (HikmahBar *)data;
    hide_start_menu(hb);
    hide_calendar(hb);
    if (hb->wnck_screen) {
        gboolean showing = wnck_screen_get_showing_desktop(hb->wnck_screen);
        wnck_screen_toggle_showing_desktop(hb->wnck_screen, !showing);
    }
}

static void on_pin_clicked(GtkWidget *btn, gpointer data) {
    HikmahBar *hb = (HikmahBar *)data;
    const char *cmd = (const char *)g_object_get_data(G_OBJECT(btn), "pin-cmd");
    hide_start_menu(hb);
    hide_calendar(hb);
    if (cmd) spawn_detached(cmd);
}

/* ==================== SIGNALS & BUILD UI ==================== */
static gboolean on_sigusr1(gpointer data) {
    HikmahBar *hb = (HikmahBar *)data;
    load_shell_style(hb);
    apply_shell_layout(hb);
    return G_SOURCE_CONTINUE;
}

static gboolean on_sigusr2(gpointer data) {
    toggle_start_menu(NULL, data);
    return G_SOURCE_CONTINUE;
}

static void on_bar_realize(GtkWidget *w, gpointer data) {
    (void)w;
    position_taskbar((HikmahBar *)data);
}

static void on_screen_size_changed(GdkScreen *scr, gpointer data) {
    (void)scr;
    position_taskbar((HikmahBar *)data);
}

static GtkWidget *make_place_btn(HikmahBar *hb, const char *label, const char *path, const char *cmd) {
    GtkWidget *btn = gtk_button_new();
    gtk_button_set_relief(GTK_BUTTON(btn), GTK_RELIEF_NONE);
    gtk_style_context_add_class(gtk_widget_get_style_context(btn), "sm-place-btn");
    gtk_widget_set_can_focus(btn, FALSE);
    GtkWidget *lbl = gtk_label_new(label);
    gtk_label_set_xalign(GTK_LABEL(lbl), 0.0f);
    gtk_container_add(GTK_CONTAINER(btn), lbl);
    if (path) g_object_set_data_full(G_OBJECT(btn), "place-path", g_strdup(path), g_free);
    if (cmd)  g_object_set_data_full(G_OBJECT(btn), "place-cmd",  g_strdup(cmd),  g_free);
    g_signal_connect(btn, "clicked", G_CALLBACK(on_place_clicked), hb);
    return btn;
}

static void build_start_menu(HikmahBar *hb) {
    hb->menu_win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_widget_set_name(hb->menu_win, "hikmah-start-menu");
    gtk_window_set_decorated(GTK_WINDOW(hb->menu_win), FALSE);
    gtk_window_set_type_hint(GTK_WINDOW(hb->menu_win), GDK_WINDOW_TYPE_HINT_DIALOG);
    gtk_window_set_skip_taskbar_hint(GTK_WINDOW(hb->menu_win), TRUE);
    gtk_window_set_skip_pager_hint(GTK_WINDOW(hb->menu_win), TRUE);
    gtk_window_set_keep_above(GTK_WINDOW(hb->menu_win), TRUE);
    gtk_window_set_resizable(GTK_WINDOW(hb->menu_win), FALSE);
    gtk_window_stick(GTK_WINDOW(hb->menu_win));

    g_signal_connect(hb->menu_win, "focus-out-event", G_CALLBACK(on_menu_focus_out), hb);
    g_signal_connect(hb->menu_win, "key-press-event", G_CALLBACK(on_menu_key_press), hb);

    hb->menu_outer = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    gtk_widget_set_size_request(hb->menu_outer, 400, 470);
    gtk_container_add(GTK_CONTAINER(hb->menu_win), hb->menu_outer);

    /* ---- Left Pane: Programs List + All Programs + Search ---- */
    GtkWidget *left = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    gtk_widget_set_name(left, "sm-left-pane");
    gtk_widget_set_size_request(left, 246, -1);
    gtk_box_pack_start(GTK_BOX(hb->menu_outer), left, TRUE, TRUE, 0);

    GtkWidget *scroll = gtk_scrolled_window_new(NULL, NULL);
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(scroll), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);
    hb->sm_list_box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 1);
    gtk_container_add(GTK_CONTAINER(scroll), hb->sm_list_box);
    gtk_box_pack_start(GTK_BOX(left), scroll, TRUE, TRUE, 4);

    hb->sm_all_btn = gtk_button_new();
    gtk_button_set_relief(GTK_BUTTON(hb->sm_all_btn), GTK_RELIEF_NONE);
    gtk_style_context_add_class(gtk_widget_get_style_context(hb->sm_all_btn), "sm-all-btn");
    gtk_widget_set_can_focus(hb->sm_all_btn, FALSE);
    hb->sm_all_lbl = gtk_label_new("▸  All Programs");
    gtk_label_set_xalign(GTK_LABEL(hb->sm_all_lbl), 0.0f);
    gtk_container_add(GTK_CONTAINER(hb->sm_all_btn), hb->sm_all_lbl);
    g_signal_connect(hb->sm_all_btn, "clicked", G_CALLBACK(on_all_programs_clicked), hb);
    gtk_box_pack_start(GTK_BOX(left), hb->sm_all_btn, FALSE, FALSE, 0);

    GtkWidget *srch_wrap = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
    gtk_widget_set_name(srch_wrap, "sm-search-wrap");
    hb->sm_search_entry = gtk_entry_new();
    gtk_widget_set_name(hb->sm_search_entry, "sm-search");
    gtk_entry_set_placeholder_text(GTK_ENTRY(hb->sm_search_entry), "Search programs and files");
    g_signal_connect(hb->sm_search_entry, "changed", G_CALLBACK(on_search_changed), hb);
    gtk_box_pack_start(GTK_BOX(srch_wrap), hb->sm_search_entry, TRUE, TRUE, 0);
    gtk_box_pack_start(GTK_BOX(left), srch_wrap, FALSE, FALSE, 0);

    /* ---- Right Pane: User Profile + Places + Shut Down Split Button ---- */
    hb->sm_right_pane = gtk_box_new(GTK_ORIENTATION_VERTICAL, 2);
    gtk_widget_set_size_request(hb->sm_right_pane, 148, -1);
    gtk_box_pack_end(GTK_BOX(hb->menu_outer), hb->sm_right_pane, FALSE, FALSE, 0);

    /* User Avatar + Name */
    GtkWidget *ucard = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    gtk_widget_set_name(ucard, "sm-user-card");
    char init_str[2] = { (char)toupper((unsigned char)hb->user_name[0]), 0 };
    GtkWidget *av = gtk_label_new(init_str);
    gtk_widget_set_name(av, "sm-user-avatar");
    GtkWidget *uinfo = gtk_box_new(GTK_ORIENTATION_VERTICAL, 1);
    GtkWidget *uname = gtk_label_new(hb->user_name);
    gtk_label_set_xalign(GTK_LABEL(uname), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(uname), "sm-user-name");
    GtkWidget *usub = gtk_label_new("Hikmah OS 2.0");
    gtk_label_set_xalign(GTK_LABEL(usub), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(usub), "sm-user-sub");
    gtk_box_pack_start(GTK_BOX(uinfo), uname, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(uinfo), usub, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(ucard), av, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(ucard), uinfo, TRUE, TRUE, 0);
    gtk_box_pack_start(GTK_BOX(hb->sm_right_pane), ucard, FALSE, FALSE, 2);

    char p_desk[600], p_doc[600], p_dl[600], p_pic[600], p_mus[600];
    snprintf(p_desk, sizeof(p_desk), "%s/Desktop", hb->home_dir);
    snprintf(p_doc,  sizeof(p_doc),  "%s/Documents", hb->home_dir);
    snprintf(p_dl,   sizeof(p_dl),   "%s/Downloads", hb->home_dir);
    snprintf(p_pic,  sizeof(p_pic),  "%s/Pictures", hb->home_dir);
    snprintf(p_mus,  sizeof(p_mus),  "%s/Music", hb->home_dir);

    gtk_box_pack_start(GTK_BOX(hb->sm_right_pane), make_place_btn(hb, hb->user_name, hb->home_dir, NULL), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(hb->sm_right_pane), make_place_btn(hb, "Desktop",     p_desk,       NULL), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(hb->sm_right_pane), make_place_btn(hb, "Documents",   p_doc,        NULL), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(hb->sm_right_pane), make_place_btn(hb, "Downloads",   p_dl,         NULL), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(hb->sm_right_pane), make_place_btn(hb, "Pictures",    p_pic,        NULL), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(hb->sm_right_pane), make_place_btn(hb, "Music",       p_mus,        NULL), FALSE, FALSE, 0);

    GtkWidget *sep1 = gtk_separator_new(GTK_ORIENTATION_HORIZONTAL);
    gtk_style_context_add_class(gtk_widget_get_style_context(sep1), "sm-sep");
    gtk_box_pack_start(GTK_BOX(hb->sm_right_pane), sep1, FALSE, FALSE, 2);

    gtk_box_pack_start(GTK_BOX(hb->sm_right_pane), make_place_btn(hb, "Markaz Terminal", NULL, "/usr/bin/markaz"), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(hb->sm_right_pane), make_place_btn(hb, "Desktop Settings", NULL, "xfdesktop-settings"), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(hb->sm_right_pane), make_place_btn(hb, "Window Manager", NULL, "xfwm4-settings"), FALSE, FALSE, 0);

    /* Spacer pushes Shut down button cleanly to bottom */
    GtkWidget *spacer = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    gtk_box_pack_start(GTK_BOX(hb->sm_right_pane), spacer, TRUE, TRUE, 0);

    GtkWidget *sd_box = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
    GtkWidget *sd_main = gtk_button_new_with_label("Shut down");
    GtkWidget *sd_arr  = gtk_button_new_with_label("▸");
    gtk_widget_set_can_focus(sd_main, FALSE);
    gtk_widget_set_can_focus(sd_arr, FALSE);
    gtk_style_context_add_class(gtk_widget_get_style_context(sd_main), "sd-main");
    gtk_style_context_add_class(gtk_widget_get_style_context(sd_arr),  "sd-arrow");
    g_signal_connect(sd_main, "clicked", G_CALLBACK(on_power_shutdown), hb);
    g_signal_connect(sd_arr,  "clicked", G_CALLBACK(on_power_arrow_clicked), hb);
    gtk_box_pack_start(GTK_BOX(sd_box), sd_main, TRUE, TRUE, 0);
    gtk_box_pack_start(GTK_BOX(sd_box), sd_arr,  FALSE, FALSE, 0);
    gtk_box_pack_end(GTK_BOX(hb->sm_right_pane), sd_box, FALSE, FALSE, 6);
}

static void build_calendar_popup(HikmahBar *hb) {
    hb->cal_win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_widget_set_name(hb->cal_win, "hikmah-cal-popup");
    gtk_window_set_decorated(GTK_WINDOW(hb->cal_win), FALSE);
    gtk_window_set_type_hint(GTK_WINDOW(hb->cal_win), GDK_WINDOW_TYPE_HINT_DIALOG);
    gtk_window_set_skip_taskbar_hint(GTK_WINDOW(hb->cal_win), TRUE);
    gtk_window_set_skip_pager_hint(GTK_WINDOW(hb->cal_win), TRUE);
    gtk_window_set_keep_above(GTK_WINDOW(hb->cal_win), TRUE);
    gtk_window_set_resizable(GTK_WINDOW(hb->cal_win), FALSE);
    gtk_window_stick(GTK_WINDOW(hb->cal_win));
    g_signal_connect(hb->cal_win, "focus-out-event", G_CALLBACK(on_cal_focus_out), hb);

    GtkWidget *cal = gtk_calendar_new();
    gtk_container_add(GTK_CONTAINER(hb->cal_win), cal);
}

static GtkWidget *make_pin_btn(HikmahBar *hb, const char *icon_name, const char *tip, const char *cmd) {
    GtkWidget *btn = gtk_button_new();
    gtk_button_set_relief(GTK_BUTTON(btn), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(btn, FALSE);
    gtk_widget_set_tooltip_text(btn, tip);
    gtk_style_context_add_class(gtk_widget_get_style_context(btn), "pin-btn");
    gtk_button_set_image(GTK_BUTTON(btn), make_icon_widget(icon_name, 22));
    g_object_set_data_full(G_OBJECT(btn), "pin-cmd", g_strdup(cmd), g_free);
    g_signal_connect(btn, "clicked", G_CALLBACK(on_pin_clicked), hb);
    return btn;
}

static void build_taskbar(HikmahBar *hb) {
    hb->bar_win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_widget_set_name(hb->bar_win, "hikmah-taskbar");
    gtk_window_set_title(GTK_WINDOW(hb->bar_win), "Hikmah Taskbar");
    gtk_window_set_decorated(GTK_WINDOW(hb->bar_win), FALSE);
    gtk_window_set_type_hint(GTK_WINDOW(hb->bar_win), GDK_WINDOW_TYPE_HINT_DOCK);
    gtk_window_set_skip_taskbar_hint(GTK_WINDOW(hb->bar_win), TRUE);
    gtk_window_set_skip_pager_hint(GTK_WINDOW(hb->bar_win), TRUE);
    gtk_window_set_keep_above(GTK_WINDOW(hb->bar_win), TRUE);
    gtk_window_set_resizable(GTK_WINDOW(hb->bar_win), FALSE);
    gtk_window_stick(GTK_WINDOW(hb->bar_win));

    g_signal_connect(hb->bar_win, "realize", G_CALLBACK(on_bar_realize), hb);
    g_signal_connect(hb->bar_win, "destroy", G_CALLBACK(gtk_main_quit), NULL);

    hb->bar_root = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
    gtk_container_add(GTK_CONTAINER(hb->bar_win), hb->bar_root);

    /* Left/Center Group: Unique Start Orb + Pinned Apps + Live Window List */
    hb->bar_left_group = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 2);
    gtk_box_pack_start(GTK_BOX(hb->bar_root), hb->bar_left_group, TRUE, TRUE, 0);

    hb->start_btn = gtk_button_new();
    gtk_widget_set_name(hb->start_btn, "start-orb");
    gtk_button_set_relief(GTK_BUTTON(hb->start_btn), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(hb->start_btn, FALSE);
    gtk_widget_set_tooltip_text(hb->start_btn, "Hikmah Start");
    gtk_button_set_image(GTK_BUTTON(hb->start_btn), make_icon_widget(START_ICON_PATH, 22));
    g_signal_connect(hb->start_btn, "clicked", G_CALLBACK(toggle_start_menu), hb);
    gtk_box_pack_start(GTK_BOX(hb->bar_left_group), hb->start_btn, FALSE, FALSE, 0);

    /* Quick-Launch Pinned Apps (Thunar + Markaz) */
    gtk_box_pack_start(GTK_BOX(hb->bar_left_group),
        make_pin_btn(hb, "system-file-manager", "File Manager (Thunar)", "/usr/bin/thunar"), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(hb->bar_left_group),
        make_pin_btn(hb, "markaz", "Markaz Terminal", "/usr/bin/markaz"), FALSE, FALSE, 0);

    GtkWidget *sep = gtk_separator_new(GTK_ORIENTATION_VERTICAL);
    gtk_style_context_add_class(gtk_widget_get_style_context(sep), "tb-sep");
    gtk_box_pack_start(GTK_BOX(hb->bar_left_group), sep, FALSE, FALSE, 0);

    /* Live X11 Window List (clipped cleanly so System Tray NEVER overflows!) */
    GtkWidget *wl_scroll = gtk_scrolled_window_new(NULL, NULL);
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(wl_scroll), GTK_POLICY_EXTERNAL, GTK_POLICY_NEVER);
    hb->winlist_box = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 2);
    gtk_container_add(GTK_CONTAINER(wl_scroll), hb->winlist_box);
    gtk_box_pack_start(GTK_BOX(hb->bar_left_group), wl_scroll, TRUE, TRUE, 0);

    /* Right System Tray: Network + Clock/Calendar + Show Desktop (NO Light/Dark toggle!) */
    GtkWidget *tray = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 2);
    gtk_box_pack_end(GTK_BOX(hb->bar_root), tray, FALSE, FALSE, 0);

    GtkWidget *net_btn = gtk_button_new();
    gtk_button_set_relief(GTK_BUTTON(net_btn), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(net_btn, FALSE);
    gtk_style_context_add_class(gtk_widget_get_style_context(net_btn), "tray-btn");
    hb->net_icon = gtk_image_new_from_icon_name("network-wired-symbolic", GTK_ICON_SIZE_MENU);
    gtk_image_set_pixel_size(GTK_IMAGE(hb->net_icon), 16);
    gtk_container_add(GTK_CONTAINER(net_btn), hb->net_icon);
    gtk_box_pack_start(GTK_BOX(tray), net_btn, FALSE, FALSE, 0);

    GtkWidget *clk_btn = gtk_button_new();
    gtk_button_set_relief(GTK_BUTTON(clk_btn), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(clk_btn, FALSE);
    gtk_style_context_add_class(gtk_widget_get_style_context(clk_btn), "tray-btn");
    GtkWidget *clk_box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    hb->clk_time_lbl = gtk_label_new("12:00 PM");
    hb->clk_date_lbl = gtk_label_new("12-12-2026");
    gtk_style_context_add_class(gtk_widget_get_style_context(hb->clk_time_lbl), "clk-time");
    gtk_style_context_add_class(gtk_widget_get_style_context(hb->clk_date_lbl), "clk-date");
    gtk_box_pack_start(GTK_BOX(clk_box), hb->clk_time_lbl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(clk_box), hb->clk_date_lbl, FALSE, FALSE, 0);
    gtk_container_add(GTK_CONTAINER(clk_btn), clk_box);
    g_signal_connect(clk_btn, "clicked", G_CALLBACK(on_clock_clicked), hb);
    gtk_box_pack_start(GTK_BOX(tray), clk_btn, FALSE, FALSE, 2);

    hb->show_desk_btn = gtk_button_new();
    gtk_widget_set_name(hb->show_desk_btn, "show-desktop");
    gtk_button_set_relief(GTK_BUTTON(hb->show_desk_btn), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(hb->show_desk_btn, FALSE);
    gtk_widget_set_tooltip_text(hb->show_desk_btn, "Show Desktop");
    g_signal_connect(hb->show_desk_btn, "clicked", G_CALLBACK(on_show_desktop_clicked), hb);
    gtk_box_pack_end(GTK_BOX(tray), hb->show_desk_btn, FALSE, FALSE, 0);
}

int main(int argc, char **argv) {
    gtk_init(&argc, &argv);
    wnck_set_client_type(WNCK_CLIENT_TYPE_PAGER);

    HikmahBar hb;
    memset(&hb, 0, sizeof(hb));

    const char *un = g_get_user_name();
    const char *hd = g_get_home_dir();
    snprintf(hb.user_name, sizeof(hb.user_name), "%s", (un && un[0]) ? un : "admin");
    snprintf(hb.home_dir,  sizeof(hb.home_dir),  "%s", (hd && hd[0]) ? hd : "/home/admin");

    load_shell_style(&hb);
    load_applications(&hb);

    GtkCssProvider *css = gtk_css_provider_new();
    gtk_css_provider_load_from_data(css, HIKMAH_BAR_CSS, -1, NULL);
    GdkScreen *scr = gdk_screen_get_default();
    if (scr) {
        gtk_style_context_add_provider_for_screen(
            scr, GTK_STYLE_PROVIDER(css), GTK_STYLE_PROVIDER_PRIORITY_APPLICATION
        );
        g_signal_connect(scr, "size-changed", G_CALLBACK(on_screen_size_changed), &hb);
    }
    g_object_unref(css);

    build_taskbar(&hb);
    build_start_menu(&hb);
    build_calendar_popup(&hb);
    apply_shell_layout(&hb);

    /* Hook live X11 window manager state via libwnck */
    hb.wnck_screen = wnck_screen_get_default();
    if (hb.wnck_screen) {
        wnck_screen_force_update(hb.wnck_screen);
        g_signal_connect(hb.wnck_screen, "window-opened", G_CALLBACK(on_wnck_window_opened), &hb);
        g_signal_connect(hb.wnck_screen, "window-closed", G_CALLBACK(on_wnck_window_closed), &hb);
        g_signal_connect(hb.wnck_screen, "active-window-changed", G_CALLBACK(on_wnck_active_changed), &hb);

        GList *existing = wnck_screen_get_windows(hb.wnck_screen);
        for (GList *l = existing; l != NULL; l = l->next) {
            WnckWindow *w = (WnckWindow *)l->data;
            g_signal_connect(w, "name-changed", G_CALLBACK(on_wnck_win_event), &hb);
            g_signal_connect(w, "icon-changed", G_CALLBACK(on_wnck_win_event), &hb);
            g_signal_connect(w, "state-changed", G_CALLBACK(on_wnck_state_changed), &hb);
        }
        rebuild_window_list(&hb);
    }

    update_clock_cb(&hb);
    update_network_cb(&hb);
    g_timeout_add_seconds(1, update_clock_cb, &hb);
    g_timeout_add_seconds(5, update_network_cb, &hb);

    g_unix_signal_add(SIGUSR1, on_sigusr1, &hb);
    g_unix_signal_add(SIGUSR2, on_sigusr2, &hb);

    gtk_widget_show_all(hb.bar_win);
    position_taskbar(&hb);

    gtk_main();
    return 0;
}
TB_C_EOF

python3 - "$OVERLAY_DIR/usr/share/hikmah/icons/hikmah-start.png" << 'START_ICON_EOF'
#!/usr/bin/env python3
import math, os, struct, sys, zlib

out_path = sys.argv[1]
os.makedirs(os.path.dirname(out_path), exist_ok=True)

W, H = 64, 64
buf = bytearray(W * H * 4)

def blend(x, y, r, g, b, a):
    if x < 0 or y < 0 or x >= W or y >= H or a <= 0:
        return
    idx = (y * W + x) * 4
    sr, sg, sb, sa = r / 255.0, g / 255.0, b / 255.0, a / 255.0
    dr, dg, db, da = buf[idx] / 255.0, buf[idx+1] / 255.0, buf[idx+2] / 255.0, buf[idx+3] / 255.0
    oa = sa + da * (1.0 - sa)
    if oa > 0:
        buf[idx]   = int(min(255, ((sr * sa + dr * da * (1.0 - sa)) / oa) * 255))
        buf[idx+1] = int(min(255, ((sg * sa + dg * da * (1.0 - sa)) / oa) * 255))
        buf[idx+2] = int(min(255, ((sb * sa + db * da * (1.0 - sa)) / oa) * 255))
        buf[idx+3] = int(min(255, oa * 255))

cx, cy = 31.5, 31.5

# Render high-precision supersampled (2x2) unique Hikmah 8-Point Geometric Star + Inner Diamond Emblem
for y in range(H):
    for x in range(W):
        acc_r = acc_g = acc_b = acc_a = 0.0
        for sy in (0.25, 0.75):
            for sx in (0.25, 0.75):
                px = x + sx - cx
                py = y + sy - cy
                dist = math.hypot(px, py)

                # Two rotated squares forming a crisp Rub el Hizb (Islamic 8-point geometric star)
                # Square 1 (axis-aligned)
                s1 = max(abs(px), abs(py))
                # Square 2 (45 deg rotated)
                rx = (px + py) * 0.70710678
                ry = (py - px) * 0.70710678
                s2 = max(abs(rx), abs(ry))

                # Outer star ring (hollow crisp band for geometric elegance)
                star_outer = min(s1, s2)
                in_outer = star_outer <= 21.5
                in_inner_cut = star_outer <= 15.2

                # Inner core diamond (aligned 45 deg, bright cyan-azure jewel)
                in_core = s2 <= 9.2
                # Tiny bright center star-dot
                in_dot = dist <= 3.1

                r = g = b = a = 0.0
                if in_outer and not in_inner_cut:
                    # Smooth vertical gradient: crisp ice-cyan top -> royal sapphire bottom
                    t = max(0.0, min(1.0, (py + 22.0) / 44.0))
                    r = 96 + (37 - 96) * t
                    g = 210 + (122 - 210) * t
                    b = 255 + (245 - 255) * t
                    a = 255.0
                elif in_core:
                    t = max(0.0, min(1.0, (py + 10.0) / 20.0))
                    if in_dot:
                        r, g, b, a = 240.0, 249.0, 255.0, 255.0
                    else:
                        r = 56 + (29 - 56) * t
                        g = 189 + (111 - 189) * t
                        b = 248 + (216 - 248) * t
                        a = 255.0

                acc_r += r * (a / 255.0)
                acc_g += g * (a / 255.0)
                acc_b += b * (a / 255.0)
                acc_a += a / 255.0

        oa = acc_a / 4.0
        if oa > 0.001:
            blend(x, y, acc_r / acc_a, acc_g / acc_a, acc_b / acc_a, oa * 255.0)

raw = bytearray()
for y in range(H):
    raw.append(0)
    raw.extend(buf[y * W * 4 : (y + 1) * W * 4])

def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)

ihdr = struct.pack(">IIBBBBB", W, H, 8, 6, 0, 0, 0)
png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
with open(out_path, "wb") as f:
    f.write(png)
print(f"[OK] Generated unique Hikmah Start Emblem: {out_path} ({os.path.getsize(out_path)} bytes)")
START_ICON_EOF
cp -f "$OVERLAY_DIR/usr/share/hikmah/icons/hikmah-start.png" "$OVERLAY_DIR/usr/share/pixmaps/hikmah-start.png"

# Default Shell Config (Classic 7 Solid Dark)
cat << 'EOF' > "$OVERLAY_DIR/etc/hikmah/shell.conf"
STYLE=classic7
EOF

# Power Action Helper (/usr/bin/hikmah-power) — works cleanly with custom hikmah-init PID 1
cat << 'PWR_EOF' > "$OVERLAY_DIR/usr/bin/hikmah-power"
#!/bin/sh
case "$1" in
    poweroff)
        sync
        exec sudo -n /usr/sbin/poweroff -f 2>/dev/null || exec sudo -n /bin/busybox poweroff -f
        ;;
    reboot)
        sync
        exec sudo -n /usr/sbin/reboot -f 2>/dev/null || exec sudo -n /bin/busybox reboot -f
        ;;
    logout)
        pkill -u "$(id -un)" xfdesktop 2>/dev/null || true
        pkill -u "$(id -un)" xfwm4 2>/dev/null || true
        exit 0
        ;;
    *)
        echo "Usage: hikmah-power {poweroff|reboot|logout}"
        exit 1
        ;;
esac
PWR_EOF
chmod 755 "$OVERLAY_DIR/usr/bin/hikmah-power"

# Passwordless sudo rule ONLY for poweroff/reboot so Start Menu Shut down works seamlessly
cat << 'SUDO_EOF' > "$OVERLAY_DIR/etc/sudoers.d/hikmah-power"
%sudo ALL=(root) NOPASSWD: /usr/sbin/poweroff, /usr/sbin/reboot, /sbin/poweroff, /sbin/reboot, /bin/busybox poweroff -f, /bin/busybox reboot -f
SUDO_EOF
chmod 644 "$OVERLAY_DIR/etc/sudoers.d/hikmah-power"

# ---- 2. Compile hikmah-taskbar inside Bookworm Chroot ----
echo "[2/6] libwnck-3 install & Bookworm chroot mein hikmah-taskbar compile kar raha hoon..."

sudo cp -f /etc/resolv.conf "$ROOTFS_DIR/etc/resolv.conf" 2>/dev/null || true
sudo rm -rf "$ROOTFS_DIR/tmp/taskbar-build"
sudo mkdir -p "$ROOTFS_DIR/tmp/taskbar-build"
sudo cp -f "$SRC_DIR/hikmah-taskbar.c" "$SRC_DIR/Makefile" "$ROOTFS_DIR/tmp/taskbar-build/"

sudo mount --bind /dev "$ROOTFS_DIR/dev"
sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
sudo mount --bind /proc "$ROOTFS_DIR/proc"
sudo mount --bind /sys "$ROOTFS_DIR/sys"

sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CHROOT_TB_EOF'
export DEBIAN_FRONTEND=noninteractive
export LANG=C.UTF-8

apt-get update -qq
apt-get install -y --no-install-recommends \
    gcc \
    make \
    pkg-config \
    libgtk-3-dev \
    libwnck-3-dev \
    libwnck-3-0 \
    libx11-dev

cd /tmp/taskbar-build
make clean >/dev/null
make
install -m 755 hikmah-taskbar /usr/bin/hikmah-taskbar

echo "  [OK] Compiled /usr/bin/hikmah-taskbar ($(ls -lh /usr/bin/hikmah-taskbar | awk '{print $5}'))"
if ldd /usr/bin/hikmah-taskbar | grep -q "not found"; then
    echo "[ERROR] Missing shared library for hikmah-taskbar!"
    ldd /usr/bin/hikmah-taskbar
    exit 1
fi

apt-get clean
rm -rf /var/lib/apt/lists/* /tmp/taskbar-build
CHROOT_TB_EOF

sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"

# ---- 3. Wire hikmah-taskbar into /usr/bin/hikmah-session ----
echo "[3/6] hikmah-session mein hikmah-taskbar auto-launch wire kar raha hoon..."
cat << 'XSESS_EOF' > "$OVERLAY_DIR/usr/bin/hikmah-session"
#!/bin/sh
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
export DISPLAY="${DISPLAY:-:0}"
export LANG=C.UTF-8
export XDG_CURRENT_DESKTOP="XFCE"
export XDG_CONFIG_HOME="$HOME/.config"
export XDG_CACHE_HOME="$HOME/.cache"
export GTK_THEME="Adwaita:dark"

mkdir -p "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"

xsetroot -cursor_name left_ptr 2>/dev/null || true
xsetroot -solid "#0f141c" 2>/dev/null || true

OUT_NAME="$(xrandr 2>/dev/null | awk '/ connected/{print $1; exit}')"
if [ -n "$OUT_NAME" ]; then
    xrandr --output "$OUT_NAME" --mode 1280x720 2>/dev/null || \
        xrandr --output "$OUT_NAME" --preferred 2>/dev/null || true
fi

if [ -x /usr/lib/x86_64-linux-gnu/xfce4/xfconf/xfconfd ]; then
    /usr/lib/x86_64-linux-gnu/xfce4/xfconf/xfconfd &
    sleep 0.35
fi

# 1. Start XFCE Window Manager (xfwm4)
xfwm4 --compositor=off &
WM_PID=$!
sleep 0.4

# 2. Start Stock Thunar DBus Daemon (for Desktop double-click launchers)
/usr/bin/thunar --daemon >/tmp/hikmah-thunar-daemon.log 2>&1 &
sleep 0.25

# 3. Start xfdesktop (Desktop Icons & Wallpaper)
xfdesktop --disable-wm-check >/tmp/hikmah-xfdesktop.log 2>&1 &
DESKTOP_PID=$!

# 4. Bind Hikmah dark wallpaper dynamically
(
    sleep 1.0
    if [ -n "$OUT_NAME" ]; then
        xfconf-query -c xfce4-desktop -p "/backdrop/screen0/monitor${OUT_NAME}/workspace0/image-style" -n -t int -s 5 2>/dev/null || true
        xfconf-query -c xfce4-desktop -p "/backdrop/screen0/monitor${OUT_NAME}/workspace0/last-image" -n -t string -s "/usr/share/hikmah/wallpapers/hikmah-dark.png" 2>/dev/null || true
        xfdesktop --reload 2>/dev/null || true
    fi
) &

# 5. Start Native Hikmah Taskbar & Start Menu
sleep 0.3
/usr/bin/hikmah-taskbar >/tmp/hikmah-taskbar.log 2>&1 &
BAR_PID=$!

# Keep session alive while desktop runs
wait "$DESKTOP_PID"
kill "$BAR_PID" "$WM_PID" 2>/dev/null || true
XSESS_EOF
chmod 755 "$OVERLAY_DIR/usr/bin/hikmah-session"

# ---- 4. Apply Overlay to RootFS (Strict sudoers 0440 & /home/admin 0700) ----
echo "[4/6] Overlay apply & permissions verify kar raha hoon..."
(cd "$OVERLAY_DIR" && tar -cf - .) | (cd "$ROOTFS_DIR" && sudo tar --no-same-owner -xf -)
sudo chmod 755 "$ROOTFS_DIR/usr/bin/hikmah-session" "$ROOTFS_DIR/usr/bin/hikmah-power"
sudo chown root:root "$ROOTFS_DIR/etc/sudoers.d/hikmah-power"
sudo chmod 440 "$ROOTFS_DIR/etc/sudoers.d/hikmah-power"
sudo chroot "$ROOTFS_DIR" chmod 700 /home/admin

# ---- 5. Stage & Package hikmah-taskbar v2.0.0 into ~/hikmahstore ----
echo "[5/6] Compiled hikmah-taskbar ko ~/hikmahstore mein package kar raha hoon..."
if [ -x "$SCRIPTS_DIR/store-publish.sh" ] && [ -d "$STORE_DIR/.git" ]; then
    STAGE_TB="/tmp/stage-hikmah-taskbar-$$"
    rm -rf "$STAGE_TB"
    mkdir -p "$STAGE_TB/usr/bin" \
             "$STAGE_TB/usr/share/hikmah/icons" \
             "$STAGE_TB/usr/share/pixmaps" \
             "$STAGE_TB/etc/hikmah"
    sudo cp -f "$ROOTFS_DIR/usr/bin/hikmah-taskbar" "$STAGE_TB/usr/bin/hikmah-taskbar"
    cp -f "$OVERLAY_DIR/usr/bin/hikmah-power" "$STAGE_TB/usr/bin/hikmah-power"
    cp -f "$OVERLAY_DIR/usr/share/hikmah/icons/hikmah-start.png" "$STAGE_TB/usr/share/hikmah/icons/hikmah-start.png"
    cp -f "$OVERLAY_DIR/usr/share/hikmah/icons/hikmah-start.png" "$STAGE_TB/usr/share/pixmaps/hikmah-taskbar.png"
    cp -f "$OVERLAY_DIR/etc/hikmah/shell.conf" "$STAGE_TB/etc/hikmah/shell.conf"
    sudo chmod 755 "$STAGE_TB/usr/bin/hikmah-taskbar" "$STAGE_TB/usr/bin/hikmah-power"
    sudo chown -R "$REAL_USER:$REAL_USER" "$STAGE_TB"

    mkdir -p "$STORE_DIR/apps/hikmah-taskbar/src"
    cp -f "$SRC_DIR/hikmah-taskbar.c" "$SRC_DIR/Makefile" "$STORE_DIR/apps/hikmah-taskbar/src/"

    bash "$SCRIPTS_DIR/store-publish.sh" \
        "hikmah-taskbar" \
        "Hikmah Taskbar" \
        "2.0.0" \
        "System" \
        "libgtk-3-0, libwnck-3-0, libx11-6" \
        "Native GTK3/C Taskbar and Classic 7 Solid Dark Start Menu for Hikmah OS 2.0" \
        "$STAGE_TB" \
        --no-push
    rm -rf "$STAGE_TB"
    echo "  [OK] hikmah-taskbar_2.0.0_amd64.hik staged in ~/hikmahstore!"
fi

# ---- 6. Repack Persistent 2.5 GB Ext4 Root Disk ----
echo "[6/6] Persistent Root Disk ($ROOT_IMG) repack kar raha hoon (~10s)..."
rm -f "$ROOT_IMG"
truncate -s 2560M "$ROOT_IMG"
mkfs.ext4 -q -F -L HIKMAH_ROOT "$ROOT_IMG"

mkdir -p "$MNT_DIR"
sudo mount -o loop "$ROOT_IMG" "$MNT_DIR"
sudo cp -a "$ROOTFS_DIR"/. "$MNT_DIR"/
sync
sudo umount "$MNT_DIR"
rmdir "$MNT_DIR" 2>/dev/null || true

cp -f "$0" "$SCRIPTS_DIR/p4-hikmah-taskbar.sh" 2>/dev/null || true
chmod 755 "$SCRIPTS_DIR/p4-hikmah-taskbar.sh" 2>/dev/null || true
sudo chown -R "$REAL_USER:$REAL_USER" "$SRC_DIR" "$OVERLAY_DIR" "$SCRIPTS_DIR" "$OUT_DIR"

echo ""
echo "=================================================================="
echo "  PHASE 4 COMPLETE! Native Hikmah Taskbar & Start Menu Ready."
echo "=================================================================="
echo "  Binary    : /usr/bin/hikmah-taskbar (GTK3 + libwnck + X11 Strut)"
echo "  Source    : $SRC_DIR/hikmah-taskbar.c (tracked in Git)"
echo "  Store Pkg : $STORE_DIR/pool/hikmah-taskbar_2.0.0_amd64.hik"
echo "  Run QEMU  : bash $SCRIPTS_DIR/run-hikmah-v2.sh"
echo "  Push Store: cd ~/hikmahstore && git push -u origin main"
echo "  Git Save  : bash $SCRIPTS_DIR/git-save.sh \"Phase 4 Complete: Taskbar & Start Menu\""
echo "=================================================================="
