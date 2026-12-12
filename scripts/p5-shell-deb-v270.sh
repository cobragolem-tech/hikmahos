#!/usr/bin/env bash
# ==============================================================================
# Hikmah Shell v2.7.0 — Android 4-Card Toast Stack + Universal Debian .deb +
#                       School Debian PC Install (Removes xfce4-panel)
# ==============================================================================
# What this script does:
#   1. Upgrades Hikmah Shell (Taskbar + Start Menu + Control Center + Notif
#      Center + Status Tray) to v2.7.0 with:
#        - Android-style compact floating Notification Toast Stack (bottom-right
#          above taskbar, max 4 cards: new enters at bottom, older shifts up,
#          5th pushes oldest off the top!)
#        - Left-click toast  -> hides toast & opens notifying app / Notif Center
#        - Right-click toast -> hides toast ONLY (stays saved in Clock Center)
#        - Swipe-right drag  -> hides toast cleanly
#        - Dual-compatible hikmah-power & portable Debian fallbacks (works on
#          BOTH Hikmah OS 2.0 AND standard Debian 12/13 XFCE!)
#   2. Recompiles /usr/bin/hikmah-taskbar inside Bookworm chroot & updates
#      Hikmah OS 2.0 rootfs + ~/hikmahstore (.hik) + persistent root disk.
#   3. Builds standalone Debian package:
#        ~/hikmah-v2/out/hikmah-shell_2.7.0_amd64.deb
#        (also copied to ~/Desktop/ & ~/hikmahstore/deb/)
#   4. Installs hikmah-shell_2.7.0_amd64.deb right onto this Debian PC, safely
#      removes xfce4-panel & disables conflicting xfce4-notifyd, and launches
#      Hikmah Shell live! (Pass --no-host-install if you only want the .deb.)
#
# Usage:
#   chmod +x ~/Downloads/hikmah-v2-shell-deb-final.sh
#   bash ~/Downloads/hikmah-v2-shell-deb-final.sh
# ==============================================================================

set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

INSTALL_HOST=1
if [ "${1:-}" = "--no-host-install" ]; then
    INSTALL_HOST=0
fi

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
DEB_VER="2.7.1"
DEB_OUT="$OUT_DIR/hikmah-shell_${DEB_VER}_amd64.deb"
MNT_DIR="/tmp/hikmah-v2-v270-mnt-$$"
DEB_STAGE="/tmp/hikmah-shell-deb-$$"

cleanup() {
    set +e
    for mp in "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys" "$MNT_DIR"; do
        if mountpoint -q "$mp" 2>/dev/null; then
            sudo umount -lf "$mp" 2>/dev/null || true
        fi
    done
    sudo rm -rf "$ROOTFS_DIR/tmp/taskbar-build" "$DEB_STAGE" 2>/dev/null || true
    rmdir "$MNT_DIR" 2>/dev/null || true
}
trap cleanup EXIT

echo "=================================================================="
echo "  Hikmah Shell v${DEB_VER} — Android Toasts + .deb + Debian Install"
echo "=================================================================="

if [ ! -x "$ROOTFS_DIR/usr/bin/markaz" ] || [ ! -f "$BOOT_ISO" ]; then
    echo "[ERROR] Workspace nahi mila ($V2_DIR)."
    exit 1
fi

sudo -v

# ---- 1. Write v2.7.0 Sources & Dual-Compatible hikmah-power ----
echo "[1/6] v2.7.0 sources (Android 4-Card Toasts + Debian compat) write kar raha hoon..."
mkdir -p "$SRC_DIR" "$OVERLAY_DIR/usr/bin"

cat << 'PWR_EOF' > "$OVERLAY_DIR/usr/bin/hikmah-power"
#!/bin/sh
# Dual-compatible Power Helper: works on standard systemd Debian AND Hikmah OS 2.0!
HAS_SYSTEMD=0
[ -d /run/systemd/system ] && command -v systemctl >/dev/null 2>&1 && HAS_SYSTEMD=1

case "$1" in
    poweroff)
        sync
        if [ "$HAS_SYSTEMD" -eq 1 ]; then
            systemctl poweroff 2>/dev/null || sudo -n systemctl poweroff
        else
            exec sudo -n /usr/sbin/poweroff -f 2>/dev/null || exec sudo -n /bin/busybox poweroff -f
        fi
        ;;
    reboot)
        sync
        if [ "$HAS_SYSTEMD" -eq 1 ]; then
            systemctl reboot 2>/dev/null || sudo -n systemctl reboot
        else
            exec sudo -n /usr/sbin/reboot -f 2>/dev/null || exec sudo -n /bin/busybox reboot -f
        fi
        ;;
    sleep)
        sync
        if [ "$HAS_SYSTEMD" -eq 1 ]; then
            systemctl suspend 2>/dev/null || sudo -n systemctl suspend
        else
            sudo -n sh -c 'echo mem > /sys/power/state' 2>/dev/null || xset dpms force standby 2>/dev/null || true
        fi
        ;;
    lock)
        if command -v xflock4 >/dev/null 2>&1; then
            xflock4 2>/dev/null || xset dpms force off 2>/dev/null || true
        elif command -v dm-tool >/dev/null 2>&1; then
            dm-tool lock 2>/dev/null || xset dpms force off 2>/dev/null || true
        else
            xset dpms force off 2>/dev/null || true
        fi
        ;;
    logout)
        if command -v xfce4-session-logout >/dev/null 2>&1 && pgrep -u "$(id -un)" xfce4-session >/dev/null 2>&1; then
            xfce4-session-logout --logout --fast 2>/dev/null || true
        else
            pkill -u "$(id -un)" xfdesktop 2>/dev/null || true
            pkill -u "$(id -un)" xfwm4 2>/dev/null || true
        fi
        exit 0
        ;;
    *)
        echo "Usage: hikmah-power {poweroff|reboot|sleep|lock|logout}"
        exit 1
        ;;
esac
PWR_EOF
chmod 755 "$OVERLAY_DIR/usr/bin/hikmah-power"
sudo cp -f "$OVERLAY_DIR/usr/bin/hikmah-power" "$ROOTFS_DIR/usr/bin/hikmah-power"
sudo chmod 755 "$ROOTFS_DIR/usr/bin/hikmah-power"

cat << 'HDR_EOF' > "$SRC_DIR/hikmah-taskbar.h"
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
#define MAX_TOASTS       4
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
    guint32 id;
    char app_name[96];
    char app_icon[128];
    char summary[160];
    char body[320];
    char time_str[16];
    guint expire_timer;
    bool swiping;
    double swipe_start_x;
} ToastItem;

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

    /* Persistent Control Center prefs */
    int power_mode;         /* 0=Power Saving, 1=Normal, 2=Performance */
    bool eye_comfort_on;
    bool airplane_on;
    bool location_on;
    char hotspot_ssid[64];
    char hotspot_pass[64];
    char hotspot_sec[32];

    /* Live Hardware Presence & Telemetry (probed by hikmah-controlcenter.c) */
    bool has_wifi;
    bool has_bt;
    bool has_battery;
    bool has_brightness;
    bool has_location;
    bool wifi_on;
    bool wifi_connected;
    char wifi_ssid[128];
    int wifi_signal;
    bool eth_connected;
    char eth_ifname[64];
    char eth_ip[64];
    bool bt_on;
    bool bt_connected;
    char bt_dev_name[128];
    bool hotspot_on;
    int volume_pct;
    bool volume_muted;
    bool has_alsa;
    int brightness_pct;
    char backlight_dir[256];
    int bat_pct;
    bool bat_charging;
    char bat_time_str[64];

    /* Taskbar Control Center Pill (Right side, left of Clock) */
    GtkWidget *cc_pill_ev;
    GtkWidget *cc_pill_bt_ev;
    GtkWidget *cc_pill_bt_img;
    GtkWidget *cc_pill_eth_ev;
    GtkWidget *cc_pill_eth_img;
    GtkWidget *cc_pill_wifi_ev;
    GtkWidget *cc_pill_wifi_img;
    GtkWidget *cc_pill_air_ev;
    GtkWidget *cc_pill_air_img;
    GtkWidget *cc_pill_vol_ev;
    GtkWidget *cc_pill_vol_img;
    GtkWidget *cc_pill_bat_ev;
    GtkWidget *cc_pill_bat_img;
    GtkWidget *cc_pill_bat_lbl;

    /* Custom Above-Taskbar Ghost Tooltip (ALWAYS opens cleanly above taskbar top edge!) */
    GtkWidget *cc_tip_win;
    GtkWidget *cc_tip_lbl;
    GtkWidget *cc_tip_anchor;
    guint cc_tip_timer;

    /* Control Center Popup Window (Windows 10 Metro Classic) */
    GtkWidget *cc_win;
    GtkWidget *cc_stack;
    GtkWidget *cc_tiles_grid;
    GtkWidget *cc_bright_row;
    GtkWidget *cc_bright_scale;
    GtkWidget *cc_bright_pct_lbl;
    GtkWidget *cc_vol_icon_btn;
    GtkWidget *cc_vol_img;
    GtkWidget *cc_vol_scale;
    GtkWidget *cc_vol_pct_lbl;
    GtkWidget *cc_foot_bat_box;
    GtkWidget *cc_foot_bat_img;
    GtkWidget *cc_foot_bat_lbl;
    GtkWidget *cc_foot_pwr_btn;
    GtkWidget *cc_wifi_list;
    GtkWidget *cc_wifi_sw;
    GtkWidget *cc_wifi_status_lbl;
    GtkWidget *cc_bt_list;
    GtkWidget *cc_bt_sw;
    GtkWidget *cc_bt_status_lbl;
    GtkWidget *cc_hs_sw;
    GtkWidget *cc_hs_ssid_entry;
    GtkWidget *cc_hs_pass_entry;
    GtkWidget *cc_hs_sec_combo;
    GtkWidget *cc_hs_status_lbl;
    GtkWidget *cc_pwr_cards[3];
    bool cc_updating_ui;
    bool cc_ctx_open;
    guint cc_focus_hide_timer;
    gint64 cc_opened_us;
    gint64 last_cc_close_us;
    int cc_last_w, cc_last_h;

    /* Hidden Status Tray (< Arrow — STRICTLY Background X11 Tray Apps!) */
    GtkWidget *tray_arrow_btn;
    GtkWidget *tray_popup_win;
    GtkWidget *tray_grid;
    GtkWidget *tray_empty_lbl;
    gint64 last_tray_close_us;
    gint64 tray_opened_us;
    guint tray_focus_hide_timer;
    int tray_last_w, tray_last_h;
    Window xtray_clients[25];
    int xtray_count;
    Atom atom_tray_sel;
    Atom atom_tray_opcode;

    /* Calendar + Notification Center flyout */
    gint64 cal_opened_us;
    GtkWidget *cal_win;
    GtkWidget *cal_big_time;
    GtkWidget *cal_big_date;
    GtkWidget *notif_list_box;
    GtkWidget *dnd_switch;
    gint64 last_cal_close_us;
    guint cal_focus_hide_timer;
    int cal_last_placed_w, cal_last_placed_h;
    NotifItem notifs[MAX_NOTIFS];
    int notif_count;
    guint32 next_notif_id;
    guint dbus_owner_id;

    /* Android-style Compact Bottom-Right Notification Toast Stack (Max 4) */
    GtkWidget *toast_win;
    GtkWidget *toast_box;
    ToastItem toasts[MAX_TOASTS];
    int toast_count;
    int toast_last_w, toast_last_h;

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
    char os_pretty[64];
} HikmahShell;

/* Shared utility & sync API (hikmah-taskbar.c) */
int hikmah_effective_bar_h(HikmahShell *sh);
void hikmah_ensure_config_dir(HikmahShell *sh);
void hikmah_spawn_detached(const char *cmd);
void hikmah_open_folder(const char *path);
const char *hikmah_terminal_cmd(void);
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

/* Shared Sync Helpers (hikmah-taskbar.c) */
void hikmah_sync_dnd_ui(HikmahShell *sh);
void hikmah_run_cmd_capture(const char *cmd, char *out, size_t out_sz);

/* Control Center module API (hikmah-controlcenter.c) */
void hikmah_cc_init(HikmahShell *sh);
GtkWidget *hikmah_cc_build_pill(HikmahShell *sh);
void hikmah_cc_toggle(HikmahShell *sh);
void hikmah_cc_hide(HikmahShell *sh);
void hikmah_cc_refresh_all(HikmahShell *sh);

/* Start Menu module API (hikmah-startmenu.c) */
void hikmah_startmenu_init(HikmahShell *sh);
void hikmah_startmenu_toggle(HikmahShell *sh);
void hikmah_startmenu_hide(HikmahShell *sh);
void hikmah_startmenu_record_launch(HikmahShell *sh, const char *app_id);

#endif /* HIKMAH_TASKBAR_H */
HDR_EOF

cat << 'TB_EOF' > "$SRC_DIR/hikmah-taskbar.c"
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
static void update_notif_badge(HikmahShell *sh);
static void toast_push(HikmahShell *sh, guint32 nid, const char *app_name, const char *app_icon, const char *summary, const char *body, const char *time_str, gint32 timeout_ms);
static void toast_hide_all(HikmahShell *sh);
static void on_clock_clicked(GtkWidget *btn, gpointer data);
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


void hikmah_run_cmd_capture(const char *cmd, char *out, size_t out_sz) {
    if (!out || out_sz == 0) return;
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

void hikmah_sync_dnd_ui(HikmahShell *sh) {
    if (sh->dnd_switch) {
        sh->cc_updating_ui = true;
        gtk_switch_set_active(GTK_SWITCH(sh->dnd_switch), sh->dnd_enabled ? TRUE : FALSE);
        sh->cc_updating_ui = false;
    }
    if (sh->dnd_enabled) toast_hide_all(sh);
    update_notif_badge(sh);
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
    sh->power_mode = 1;
    sh->eye_comfort_on = false;
    sh->airplane_on = false;
    sh->location_on = false;
    snprintf(sh->hotspot_ssid, sizeof(sh->hotspot_ssid), "Hikmah-Hotspot");
    snprintf(sh->hotspot_pass, sizeof(sh->hotspot_pass), "hikmah1234");
    snprintf(sh->hotspot_sec,  sizeof(sh->hotspot_sec),  "WPA2-PSK");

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
        } else if (strncmp(line, "POWER_MODE=", 11) == 0) {
            sh->power_mode = atoi(line + 11);
        } else if (strncmp(line, "EYE_COMFORT=", 12) == 0) {
            sh->eye_comfort_on = (atoi(line + 12) != 0);
        } else if (strncmp(line, "AIRPLANE=", 9) == 0) {
            sh->airplane_on = (atoi(line + 9) != 0);
        } else if (strncmp(line, "LOCATION=", 9) == 0) {
            sh->location_on = (atoi(line + 9) != 0);
        } else if (strncmp(line, "HOTSPOT_SSID=", 13) == 0 && line[13]) {
            snprintf(sh->hotspot_ssid, sizeof(sh->hotspot_ssid), "%.63s", line + 13);
        } else if (strncmp(line, "HOTSPOT_PASS=", 13) == 0 && line[13]) {
            snprintf(sh->hotspot_pass, sizeof(sh->hotspot_pass), "%.63s", line + 13);
        } else if (strncmp(line, "HOTSPOT_SEC=", 12) == 0 && line[12]) {
            snprintf(sh->hotspot_sec, sizeof(sh->hotspot_sec), "%.31s", line + 12);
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
    fprintf(f, "POWER_MODE=%d\n", sh->power_mode);
    fprintf(f, "EYE_COMFORT=%d\n", sh->eye_comfort_on ? 1 : 0);
    fprintf(f, "AIRPLANE=%d\n", sh->airplane_on ? 1 : 0);
    fprintf(f, "LOCATION=%d\n", sh->location_on ? 1 : 0);
    fprintf(f, "HOTSPOT_SSID=%s\n", sh->hotspot_ssid);
    fprintf(f, "HOTSPOT_PASS=%s\n", sh->hotspot_pass);
    fprintf(f, "HOTSPOT_SEC=%s\n", sh->hotspot_sec);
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
        if (access("/usr/bin/markaz", X_OK) == 0)
            snprintf(sh->tb_pins[sh->tb_pin_count++], 128, "markaz");
        else
            snprintf(sh->tb_pins[sh->tb_pin_count++], 128, "xfce4-terminal");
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

const char *hikmah_terminal_cmd(void) {
    if (access("/usr/bin/markaz", X_OK) == 0) return "/usr/bin/markaz";
    if (access("/usr/bin/xfce4-terminal", X_OK) == 0) return "/usr/bin/xfce4-terminal";
    return "/usr/bin/x-terminal-emulator";
}

void hikmah_open_folder(const char *path) {
    if (!path || !path[0]) return;
    gchar *q = g_shell_quote(path);
    const char *fm = (access("/usr/bin/thunar", X_OK) == 0) ? "/usr/bin/thunar" : "xdg-open";
    gchar *cmd = g_strdup_printf("%s %s", fm, q);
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

    gchar *css = g_strdup_printf(
        "#hikmah-taskbar, #hikmah-start-menu, #hikmah-cal-flyout, #hikmah-preview-popup, "
        "#hikmah-overflow-popup, #hikmah-cc-win, #hikmah-tray-popup, #hikmah-ghost-tip, #hikmah-toast-win, #hikmah-tb-settings, #hikmah-profile-win {\n"
        "  background-image: none; text-shadow: none; -gtk-icon-shadow: none;\n"
        "}\n"
        "#hikmah-taskbar button, #hikmah-start-menu button, #hikmah-cal-flyout button, "
        "#hikmah-preview-popup button, #hikmah-overflow-popup button, #hikmah-cc-win button, #hikmah-tray-popup button, #hikmah-tb-settings button, #hikmah-profile-win button {\n"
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
        ".tray-clock-btn { padding: 0 5px; margin: 0; border-radius: 0; background-color: transparent; "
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
        /* Calendar + Notification Center */
        "#hikmah-cal-flyout { background-color: %s; border: 1px solid %s; border-bottom: none; border-radius: 0; color: %s; }\n"
        ".cal-big-time { font-size: 22px; font-weight: 700; color: %s; }\n"
        ".cal-big-date { font-size: 11.5px; color: %s; }\n"
        ".notif-pane { background-color: %s; border: 1px solid %s; padding: 8px; }\n"
        ".notif-card { background-color: %s; border: 1px solid %s; padding: 6px 8px; margin-bottom: 5px; }\n"
        ".notif-hdr { font-size: 12px; font-weight: 700; color: %s; }\n"
        ".notif-body { font-size: 11px; color: %s; }\n"
        "calendar { background-image: none; background-color: %s; color: %s; border: 1px solid %s; }\n"
        "calendar:selected { background-color: %s; color: #ffffff; }\n"
        /* Control Center Pill (Transparent until Hovered — Whole Pill Highlights!) */
        "#tray-arrow-btn { min-width: 22px; padding: 0 5px; margin: 2px 1px; border-radius: 2px; "
        "  background-color: transparent; border: 1px solid transparent; color: %s; font-size: 12px; font-weight: 700; box-shadow: none; }\n"
        "#tray-arrow-btn:hover, #tray-arrow-btn.active { background-color: %s; border-color: %s; }\n"
        "#cc-pill { padding: 0; margin: 3px 3px; border-radius: 3px; background-color: transparent; border: 1px solid transparent; color: %s; }\n"
        "#cc-pill.hovered, #cc-pill.active { background-color: %s; border-color: %s; }\n"
        "#hikmah-ghost-tip { background-color: %s; border: 1px solid %s; border-radius: 2px; color: %s; padding: 0; }\n"
        ".ghost-tip-lbl { font-size: 11px; font-weight: 500; color: %s; padding: 5px 10px; }\n"
        ".cc-pill-bat { font-size: 10.5px; font-weight: 600; color: %s; }\n"
        ".cc-bt-conn { color: %s; }\n"
        /* Windows 10 Metro Classic Control Center Popup */
        "#hikmah-cc-win { background-color: %s; border: 1px solid %s; border-bottom: none; border-radius: 0; color: %s; }\n"
        ".cc-split-tile { background-color: %s; border: 1px solid %s; border-radius: 2px; }\n"
        ".cc-split-tile.on { background-color: %s; border-color: %s; }\n"
        ".cc-tile-left { padding: 4px; margin: 0; border-radius: 0; background-color: transparent; "
        "  border: none; border-right: 1px solid %s; color: %s; box-shadow: none; }\n"
        ".cc-tile-left:hover { background-color: %s; }\n"
        ".cc-tile-right { padding: 4px 8px; margin: 0; border-radius: 0; background-color: transparent; "
        "  border: none; color: %s; box-shadow: none; }\n"
        ".cc-tile-right:hover { background-color: %s; }\n"
        ".cc-split-tile.on .cc-tile-left, .cc-split-tile.on .cc-tile-right, "
        ".cc-split-tile.on .cc-tile-lbl, .cc-split-tile.on .cc-tile-sub, .cc-split-tile.on .cc-tile-arr { color: #ffffff; }\n"
        ".cc-tile { padding: 6px 8px; border-radius: 2px; background-color: %s; border: 1px solid %s; color: %s; box-shadow: none; }\n"
        ".cc-tile:hover { background-color: %s; border-color: %s; }\n"
        ".cc-tile.on { background-color: %s; border-color: %s; color: #ffffff; }\n"
        ".cc-tile.on .cc-tile-lbl, .cc-tile.on .cc-tile-sub, .cc-tile.on .cc-tile-arr { color: #ffffff; }\n"
        ".cc-tile-lbl { font-size: 11.5px; font-weight: 600; color: %s; }\n"
        ".cc-tile-sub { font-size: 10px; color: %s; }\n"
        ".cc-tile-arr { font-size: 14px; font-weight: 700; color: %s; }\n"
        ".cc-sub-title { font-size: 13px; font-weight: 700; color: %s; }\n"
        ".cc-sliders-box { background-color: %s; border: 1px solid %s; border-radius: 2px; padding: 8px 10px; }\n"
        "#hikmah-cc-win scale trough { min-height: 4px; border-radius: 0; background-color: %s; }\n"
        "#hikmah-cc-win scale highlight { background-color: %s; border-radius: 0; }\n"
        "#hikmah-cc-win scale slider { min-width: 12px; min-height: 16px; border-radius: 1px; background-color: %s; border: 1px solid %s; }\n"
        ".cc-sep { background-color: %s; min-height: 1px; }\n"
        ".cc-icon-btn { min-width: 28px; min-height: 28px; padding: 2px 6px; border-radius: 2px; "
        "  background-color: transparent; border: 1px solid transparent; color: %s; box-shadow: none; }\n"
        ".cc-icon-btn:hover { background-color: %s; border-color: %s; }\n"
        ".cc-foot-lbl { font-size: 11.5px; font-weight: 600; color: %s; }\n"
        ".cc-list-card { background-color: %s; border: 1px solid %s; border-radius: 2px; padding: 6px 8px; }\n"
        ".cc-list-btn { padding: 2px; background-color: transparent; border: none; box-shadow: none; }\n"
        ".cc-act-btn { padding: 4px 10px; border-radius: 2px; background-color: %s; border: 1px solid %s; color: %s; font-size: 11px; font-weight: 600; box-shadow: none; }\n"
        ".cc-act-btn:hover { background-color: %s; border-color: %s; }\n"
        ".cc-act-btn.primary { background-color: %s; border-color: %s; color: #ffffff; }\n"
        "entry.cc-entry { background-image: none; background-color: %s; color: %s; border: 1px solid %s; border-radius: 2px; padding: 4px 8px; font-size: 11.5px; box-shadow: none; }\n"
        /* Windows 10 Metro Classic Hidden Status Tray Popup (< Arrow) */
        "#hikmah-tray-popup { background-color: %s; border: 1px solid %s; border-bottom: none; border-radius: 0; color: %s; }\n"
        ".tray-cell { min-width: 34px; min-height: 34px; padding: 3px; border-radius: 2px; background-color: %s; border: 1px solid %s; }\n"
        ".tray-empty { font-size: 11.5px; color: %s; padding: 8px 12px; }\n"
        /* Android-Style Compact Bottom-Right Notification Toasts (Max 4) */
        "#hikmah-toast-win { background-color: transparent; border: none; padding: 0; }\n"
        ".toast-card { background-color: %s; border: 1px solid %s; border-left: 3px solid %s; border-radius: 6px; color: %s; padding: 0; margin: 0; }\n"
        ".toast-card:hover { background-color: %s; border-color: %s; }\n"
        ".toast-app { font-size: 9.5px; font-weight: 700; color: %s; }\n"
        ".toast-time { font-size: 9px; color: %s; }\n"
        ".toast-sum { font-size: 11px; font-weight: 700; color: %s; }\n"
        ".toast-body { font-size: 10.5px; color: %s; }\n"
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
        /* calendar */
        shell_bg, shell_bdr, shell_fg,
        shell_fg, shell_muted,
        pane_bg, bdr_sub,
        surf_bg, bdr_sub,
        fg_main, fg_sub,
        pane_bg, fg_main, bdr_sub, accent,
        /* control center pill + metro classic cc + status tray */
        shell_fg, shell_hov, run_bdr,
        shell_fg, shell_hov, run_bdr,
        pane_bg, bdr_str, fg_main, fg_main,
        shell_fg, accent,
        shell_bg, shell_bdr, shell_fg,
        pane_bg, bdr_sub,
        accent, accent,
        bdr_sub, fg_main, item_hov,
        fg_main, item_hov,
        pane_bg, bdr_sub, fg_main,
        item_hov, bdr_str,
        accent, accent,
        fg_main, fg_sub, fg_sub,
        shell_fg,
        pane_bg, bdr_sub,
        bdr_str, accent, fg_main, bdr_str,
        shell_sep,
        shell_fg, shell_hov, shell_bdr,
        shell_fg,
        pane_bg, bdr_sub,
        btn_bg, bdr_str, fg_main,
        btn_hov, accent,
        accent, accent,
        inp_bg, fg_main, bdr_str,
        shell_bg, shell_bdr, shell_fg,
        pane_bg, bdr_sub,
        shell_muted,
        /* android compact toasts */
        pane_bg, bdr_str, accent, fg_main,
        item_hov, accent,
        accent, fg_sub,
        fg_main, fg_sub,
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
    if (!keep || strcmp(keep, "cc") != 0)       hikmah_cc_hide(sh);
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
            char cb[16];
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
            char cbuf[16];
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
    int cx = sh->mon_x + sh->mon_w - aw;
    int cy = sh->mon_y + sh->mon_h - bh - ah;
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
    if (sh->dnd_enabled) toast_hide_all(sh);
    update_notif_badge(sh);
}

static void on_notif_clear_all(GtkWidget *btn, gpointer data) {
    (void)btn;
    HikmahShell *sh = (HikmahShell *)data;
    sh->notif_count = 0;
    rebuild_notif_list_ui(sh);
    if (sh->dnd_enabled) toast_hide_all(sh);
    update_notif_badge(sh);
}

static gboolean on_dnd_state_set(GtkSwitch *sw, gboolean state, gpointer data) {
    (void)sw;
    HikmahShell *sh = (HikmahShell *)data;
    if (sh->cc_updating_ui) return FALSE;
    sh->dnd_enabled = (state != FALSE);
    hikmah_save_config(sh);
    update_notif_badge(sh);
    hikmah_cc_refresh_all(sh);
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


/* ==================== ANDROID-STYLE COMPACT 4-CARD TOAST STACK ==================== */
static void toast_place_flush(HikmahShell *sh, int aw, int ah) {
    int bh = hikmah_effective_bar_h(sh);
    int tx = sh->mon_x + sh->mon_w - aw - 8;
    int ty = sh->mon_y + sh->mon_h - bh - ah - 6;
    if (tx < sh->mon_x + 4) tx = sh->mon_x + 4;
    if (ty < sh->mon_y + 4) ty = sh->mon_y + 4;
    gtk_window_move(GTK_WINDOW(sh->toast_win), tx, ty);
}

static void on_toast_size_allocate(GtkWidget *w, GdkRectangle *alloc, gpointer data) {
    (void)w;
    HikmahShell *sh = (HikmahShell *)data;
    if (!sh->toast_win || !gtk_widget_get_visible(sh->toast_win)) return;
    if (alloc->width != sh->toast_last_w || alloc->height != sh->toast_last_h) {
        sh->toast_last_w = alloc->width;
        sh->toast_last_h = alloc->height;
        toast_place_flush(sh, alloc->width, alloc->height);
    }
}

static gboolean toast_post_show_idle(gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    if (sh->toast_win && gtk_widget_get_visible(sh->toast_win)) {
        int aw = 0, ah = 0;
        gtk_window_get_size(GTK_WINDOW(sh->toast_win), &aw, &ah);
        if (aw > 0 && ah > 0) toast_place_flush(sh, aw, ah);
    }
    return G_SOURCE_REMOVE;
}

static void toast_rebuild_ui(HikmahShell *sh);

static void toast_dismiss_index(HikmahShell *sh, int idx) {
    if (idx < 0 || idx >= sh->toast_count) return;
    if (sh->toasts[idx].expire_timer) {
        g_source_remove(sh->toasts[idx].expire_timer);
        sh->toasts[idx].expire_timer = 0;
    }
    for (int j = idx; j + 1 < sh->toast_count; j++) sh->toasts[j] = sh->toasts[j + 1];
    sh->toast_count--;
    toast_rebuild_ui(sh);
}

static void toast_dismiss_by_id(HikmahShell *sh, guint32 nid) {
    for (int i = 0; i < sh->toast_count; i++) {
        if (sh->toasts[i].id == nid) {
            toast_dismiss_index(sh, i);
            return;
        }
    }
}

static void toast_hide_all(HikmahShell *sh) {
    for (int i = 0; i < sh->toast_count; i++) {
        if (sh->toasts[i].expire_timer) {
            g_source_remove(sh->toasts[i].expire_timer);
            sh->toasts[i].expire_timer = 0;
        }
    }
    sh->toast_count = 0;
    sh->toast_last_w = 0;
    sh->toast_last_h = 0;
    if (sh->toast_win && gtk_widget_get_visible(sh->toast_win)) {
        gtk_widget_hide(sh->toast_win);
    }
}

typedef struct {
    HikmahShell *sh;
    guint32 nid;
} ToastExpireCtx;

static gboolean toast_expire_cb(gpointer data) {
    ToastExpireCtx *ctx = (ToastExpireCtx *)data;
    HikmahShell *sh = ctx->sh;
    guint32 nid = ctx->nid;
    g_free(ctx);
    for (int i = 0; i < sh->toast_count; i++) {
        if (sh->toasts[i].id == nid) {
            sh->toasts[i].expire_timer = 0;
            toast_dismiss_index(sh, i);
            break;
        }
    }
    return G_SOURCE_REMOVE;
}

static void toast_open_target(HikmahShell *sh, const char *app_name) {
    /* 1. Try activating a matching open window for the notifying app */
    if (sh->wnck_screen && app_name && app_name[0] &&
        strcasecmp(app_name, "notify-send") != 0 &&
        strcasecmp(app_name, "Hikmah OS") != 0 &&
        strcasecmp(app_name, "System") != 0) {
        GList *wins = wnck_screen_get_windows(sh->wnck_screen);
        for (GList *l = wins; l != NULL; l = l->next) {
            WnckWindow *w = (WnckWindow *)l->data;
            if (wnck_window_is_skip_tasklist(w)) continue;
            const char *cls  = wnck_window_get_class_group_name(w);
            const char *inst = wnck_window_get_class_instance_name(w);
            const char *wn   = wnck_window_get_name(w);
            if ((cls  && strcasestr(cls, app_name))  ||
                (inst && strcasestr(inst, app_name)) ||
                (wn   && strcasestr(wn, app_name))) {
                guint32 ts = gtk_get_current_event_time();
                if (wnck_window_is_minimized(w)) wnck_window_unminimize(w, ts);
                wnck_window_activate(w, ts);
                return;
            }
        }
    }
    /* 2. Otherwise open Notification Center so user sees full notification details */
    if (sh->cal_win && !gtk_widget_get_visible(sh->cal_win)) {
        on_clock_clicked(NULL, sh);
    }
}

static gboolean on_toast_press(GtkWidget *card, GdkEventButton *ev, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    guint32 nid = GPOINTER_TO_UINT(g_object_get_data(G_OBJECT(card), "toast-nid"));

    if (ev->button == 3) {
        /* Right-click: HIDE toast only (do NOT open anything; kept in Notification Center!) */
        toast_dismiss_by_id(sh, nid);
        return TRUE;
    }
    if (ev->button == 1) {
        for (int i = 0; i < sh->toast_count; i++) {
            if (sh->toasts[i].id == nid) {
                sh->toasts[i].swiping = true;
                sh->toasts[i].swipe_start_x = ev->x_root;
                break;
            }
        }
        return TRUE;
    }
    return FALSE;
}

static gboolean on_toast_motion(GtkWidget *card, GdkEventMotion *ev, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    guint32 nid = GPOINTER_TO_UINT(g_object_get_data(G_OBJECT(card), "toast-nid"));
    for (int i = 0; i < sh->toast_count; i++) {
        if (sh->toasts[i].id == nid && sh->toasts[i].swiping) {
            if ((ev->x_root - sh->toasts[i].swipe_start_x) > 42.0) {
                /* Swiped right -> dismiss cleanly without opening! */
                sh->toasts[i].swiping = false;
                toast_dismiss_index(sh, i);
                return TRUE;
            }
            break;
        }
    }
    return FALSE;
}

static gboolean on_toast_release(GtkWidget *card, GdkEventButton *ev, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    if (ev->button != 1) return FALSE;
    guint32 nid = GPOINTER_TO_UINT(g_object_get_data(G_OBJECT(card), "toast-nid"));
    char app_copy[96] = "";
    bool found = false;
    for (int i = 0; i < sh->toast_count; i++) {
        if (sh->toasts[i].id == nid) {
            found = sh->toasts[i].swiping;
            sh->toasts[i].swiping = false;
            snprintf(app_copy, sizeof(app_copy), "%.95s", sh->toasts[i].app_name);
            break;
        }
    }
    if (found) {
        /* Left-click: HIDE toast AND OPEN app / full Notification Center! */
        toast_dismiss_by_id(sh, nid);
        toast_open_target(sh, app_copy);
        return TRUE;
    }
    return FALSE;
}

static void toast_rebuild_ui(HikmahShell *sh) {
    if (!sh->toast_box || !sh->toast_win) return;
    GList *old = gtk_container_get_children(GTK_CONTAINER(sh->toast_box));
    for (GList *l = old; l != NULL; l = l->next) gtk_widget_destroy(GTK_WIDGET(l->data));
    g_list_free(old);

    if (sh->toast_count <= 0) {
        sh->toast_last_w = 0;
        sh->toast_last_h = 0;
        gtk_widget_hide(sh->toast_win);
        return;
    }

    /* Order: index 0 (oldest visible) at TOP -> index toast_count-1 (newest) at BOTTOM above taskbar! */
    for (int i = 0; i < sh->toast_count; i++) {
        ToastItem *ti = &sh->toasts[i];
        GtkWidget *ev = gtk_event_box_new();
        gtk_widget_add_events(ev, GDK_BUTTON_PRESS_MASK | GDK_BUTTON_RELEASE_MASK | GDK_POINTER_MOTION_MASK);
        gtk_style_context_add_class(gtk_widget_get_style_context(ev), "toast-card");
        gtk_widget_set_size_request(ev, 304, -1);

        GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
        gtk_widget_set_margin_start(row, 10);
        gtk_widget_set_margin_end(row, 12);
        gtk_widget_set_margin_top(row, 8);
        gtk_widget_set_margin_bottom(row, 8);
        const char *ic_name = ti->app_icon[0] ? ti->app_icon : "preferences-system-notifications-symbolic";
        GtkWidget *ic = hikmah_make_icon(ic_name, 18);
        gtk_widget_set_valign(ic, GTK_ALIGN_CENTER);

        GtkWidget *col = gtk_box_new(GTK_ORIENTATION_VERTICAL, 2);
        GtkWidget *top = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
        GtkWidget *albl = gtk_label_new(ti->app_name[0] ? ti->app_name : "Notification");
        gtk_label_set_xalign(GTK_LABEL(albl), 0.0f);
        gtk_label_set_ellipsize(GTK_LABEL(albl), PANGO_ELLIPSIZE_END);
        gtk_style_context_add_class(gtk_widget_get_style_context(albl), "toast-app");

        GtkWidget *tlbl = gtk_label_new(ti->time_str);
        gtk_style_context_add_class(gtk_widget_get_style_context(tlbl), "toast-time");
        gtk_box_pack_start(GTK_BOX(top), albl, TRUE, TRUE, 0);
        gtk_box_pack_end(GTK_BOX(top), tlbl, FALSE, FALSE, 0);
        gtk_box_pack_start(GTK_BOX(col), top, FALSE, FALSE, 0);

        if (ti->summary[0]) {
            GtkWidget *sl = gtk_label_new(ti->summary);
            gtk_label_set_xalign(GTK_LABEL(sl), 0.0f);
            gtk_label_set_ellipsize(GTK_LABEL(sl), PANGO_ELLIPSIZE_END);
            gtk_label_set_max_width_chars(GTK_LABEL(sl), 34);
            gtk_style_context_add_class(gtk_widget_get_style_context(sl), "toast-sum");
            gtk_box_pack_start(GTK_BOX(col), sl, FALSE, FALSE, 0);
        }
        if (ti->body[0]) {
            GtkWidget *bl = gtk_label_new(ti->body);
            gtk_label_set_xalign(GTK_LABEL(bl), 0.0f);
            gtk_label_set_ellipsize(GTK_LABEL(bl), PANGO_ELLIPSIZE_END);
            gtk_label_set_max_width_chars(GTK_LABEL(bl), 36);
            gtk_style_context_add_class(gtk_widget_get_style_context(bl), "toast-body");
            gtk_box_pack_start(GTK_BOX(col), bl, FALSE, FALSE, 0);
        }

        gtk_box_pack_start(GTK_BOX(row), ic, FALSE, FALSE, 0);
        gtk_box_pack_start(GTK_BOX(row), col, TRUE, TRUE, 0);
        gtk_container_add(GTK_CONTAINER(ev), row);

        g_object_set_data(G_OBJECT(ev), "toast-nid", GUINT_TO_POINTER(ti->id));
        g_signal_connect(ev, "button-press-event",   G_CALLBACK(on_toast_press),   sh);
        g_signal_connect(ev, "motion-notify-event",  G_CALLBACK(on_toast_motion),  sh);
        g_signal_connect(ev, "button-release-event", G_CALLBACK(on_toast_release), sh);

        gtk_box_pack_start(GTK_BOX(sh->toast_box), ev, FALSE, FALSE, 0);
    }

    sh->toast_last_w = 0;
    sh->toast_last_h = 0;
    gtk_window_resize(GTK_WINDOW(sh->toast_win), 304, 1);
    gtk_widget_show_all(sh->toast_win);
    int aw = 304, ah = 64;
    gtk_window_get_size(GTK_WINDOW(sh->toast_win), &aw, &ah);
    toast_place_flush(sh, aw, ah);
    g_idle_add(toast_post_show_idle, sh);
}

static void toast_push(HikmahShell *sh, guint32 nid, const char *app_name, const char *app_icon,
                       const char *summary, const char *body, const char *time_str, gint32 timeout_ms) {
    if (sh->dnd_enabled) return;
    /* If Notification Center is already open, user is viewing it live — no duplicate toast */
    if (sh->cal_win && gtk_widget_get_visible(sh->cal_win)) return;

    int ms = 5500;
    if (timeout_ms >= 2000 && timeout_ms <= 12000) ms = timeout_ms;

    /* Replace existing toast if same ID */
    int slot = -1;
    for (int i = 0; i < sh->toast_count; i++) {
        if (sh->toasts[i].id == nid) {
            if (sh->toasts[i].expire_timer) {
                g_source_remove(sh->toasts[i].expire_timer);
                sh->toasts[i].expire_timer = 0;
            }
            slot = i;
            break;
        }
    }

    if (slot < 0) {
        if (sh->toast_count >= MAX_TOASTS) {
            /* Max 4 visible: oldest at index 0 vanishes off top, older shift up, newest enters bottom! */
            if (sh->toasts[0].expire_timer) {
                g_source_remove(sh->toasts[0].expire_timer);
                sh->toasts[0].expire_timer = 0;
            }
            memmove(&sh->toasts[0], &sh->toasts[1], sizeof(ToastItem) * (MAX_TOASTS - 1));
            sh->toast_count = MAX_TOASTS - 1;
        }
        slot = sh->toast_count++;
    }

    ToastItem *ti = &sh->toasts[slot];
    memset(ti, 0, sizeof(*ti));
    ti->id = nid;
    snprintf(ti->app_name, sizeof(ti->app_name), "%.95s",  (app_name && app_name[0]) ? app_name : "System");
    snprintf(ti->app_icon, sizeof(ti->app_icon), "%.127s", (app_icon && app_icon[0]) ? app_icon : "");
    snprintf(ti->summary,  sizeof(ti->summary),  "%.159s", summary  ? summary  : "");
    snprintf(ti->body,     sizeof(ti->body),     "%.319s", body     ? body     : "");
    snprintf(ti->time_str, sizeof(ti->time_str), "%.15s",  time_str ? time_str : "");

    ToastExpireCtx *ctx = g_new0(ToastExpireCtx, 1);
    ctx->sh = sh;
    ctx->nid = nid;
    ti->expire_timer = g_timeout_add((guint)ms, toast_expire_cb, ctx);

    toast_rebuild_ui(sh);
}

static void build_toast_window(HikmahShell *sh) {
    sh->toast_win = gtk_window_new(GTK_WINDOW_POPUP);
    gtk_widget_set_name(sh->toast_win, "hikmah-toast-win");
    {
        GdkScreen *scr = gdk_screen_get_default();
        GdkVisual *vis = scr ? gdk_screen_get_rgba_visual(scr) : NULL;
        if (vis) {
            gtk_widget_set_visual(sh->toast_win, vis);
            gtk_widget_set_app_paintable(sh->toast_win, TRUE);
        }
    }
    gtk_window_set_decorated(GTK_WINDOW(sh->toast_win), FALSE);
    gtk_window_set_gravity(GTK_WINDOW(sh->toast_win), GDK_GRAVITY_NORTH_WEST);
    gtk_window_set_skip_taskbar_hint(GTK_WINDOW(sh->toast_win), TRUE);
    gtk_window_set_skip_pager_hint(GTK_WINDOW(sh->toast_win), TRUE);
    gtk_window_set_keep_above(GTK_WINDOW(sh->toast_win), TRUE);
    gtk_window_set_resizable(GTK_WINDOW(sh->toast_win), FALSE);
    gtk_window_stick(GTK_WINDOW(sh->toast_win));
    g_signal_connect(sh->toast_win, "size-allocate", G_CALLBACK(on_toast_size_allocate), sh);

    sh->toast_box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 5);
    gtk_container_add(GTK_CONTAINER(sh->toast_win), sh->toast_box);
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
        toast_push(sh, nid, ni->app_name, app_icon, ni->summary, ni->body, ni->time_str, timeout);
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

    toast_hide_all(sh);
    hikmah_hide_popups_except(sh, "cal");
    rebuild_notif_list_ui(sh);

    int cw = 520, ch = 296;
    if (cw > sh->mon_w - 8) cw = sh->mon_w - 8;
    sh->cal_opened_us = g_get_monotonic_time();
    sh->cal_last_placed_w = 0;
    sh->cal_last_placed_h = 0;

    gtk_widget_set_size_request(sh->cal_win, cw, ch);
    gtk_window_resize(GTK_WINDOW(sh->cal_win), cw, ch);
    place_cal_flush(sh, cw, ch);
    gtk_widget_show_all(sh->cal_win);
    g_idle_add(cal_post_show_place_idle, sh);
    gtk_window_present_with_time(GTK_WINDOW(sh->cal_win), gtk_get_current_event_time());
}

static gboolean update_clock_cb(gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    time_t now = time(NULL);
    struct tm *tm = localtime(&now);
    if (!tm) return G_SOURCE_CONTINUE;

    char tbuf[32], dbuf[32], big_t[32], big_d[64];
    strftime(tbuf, sizeof(tbuf), "%I:%M %p", tm);
    if (tbuf[0] == '0') memmove(tbuf, tbuf + 1, strlen(tbuf));
    strftime(dbuf, sizeof(dbuf), "%d-%m-%Y", tm);
    strftime(big_t, sizeof(big_t), "%I:%M:%S %p", tm);
    if (big_t[0] == '0') memmove(big_t, big_t + 1, strlen(big_t));
    strftime(big_d, sizeof(big_d), "%A, %d %B %Y", tm);

    gtk_label_set_text(GTK_LABEL(sh->clk_time_lbl), tbuf);
    gtk_label_set_text(GTK_LABEL(sh->clk_date_lbl), dbuf);
    if (sh->cal_big_time) gtk_label_set_text(GTK_LABEL(sh->cal_big_time), big_t);
    if (sh->cal_big_date) gtk_label_set_text(GTK_LABEL(sh->cal_big_date), big_d);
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
    char osbuf[96];
    snprintf(osbuf, sizeof(osbuf), "User • %s", sh->os_pretty);
    GtkWidget *sl = gtk_label_new(osbuf);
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
    (void)m;
    hikmah_open_taskbar_settings((HikmahShell *)data);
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
    hikmah_spawn_detached(hikmah_terminal_cmd());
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
    GtkWidget *m_mrk = gtk_menu_item_new_with_label(access("/usr/bin/markaz", X_OK) == 0 ? "Open Markaz Terminal" : "Open Terminal");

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

/* ==================== HIDDEN STATUS TRAY (< ARROW — STRICTLY BACKGROUND APPS) ==================== */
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
    if (tx + aw > sh->mon_x + sh->mon_w - 4) tx = sh->mon_x + sh->mon_w - aw - 4;
    int ty = sh->mon_y + sh->mon_h - bh - ah;
    if (ty < sh->mon_y) ty = sh->mon_y;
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

    int cnt = sh->xtray_count;
    if (cnt <= 0) {
        /* Zero running background tray apps -> Clean empty message! */
        gtk_widget_show(sh->tray_empty_lbl);
        gtk_widget_hide(sh->tray_grid);
        int gw = 166, gh = 40;
        gtk_widget_set_size_request(sh->tray_popup_win, gw, gh);
        gtk_window_resize(GTK_WINDOW(sh->tray_popup_win), gw, gh);
        if (gtk_widget_get_visible(sh->tray_popup_win)) place_tray_popup_flush(sh, gw, gh);
        return;
    }

    gtk_widget_hide(sh->tray_empty_lbl);
    gtk_widget_show(sh->tray_grid);

    /* Responsive auto-sizing: 1 icon = 1x1, 2..5 = Nx1, 6..25 = 5xN (max 5x5 grid!) */
    int cols = (cnt < 5) ? cnt : 5;
    int rows = (cnt + cols - 1) / cols;
    int vis_rows = (rows > 5) ? 5 : rows;

    GtkWidget *socks[25];
    for (int i = 0; i < cnt && i < 25; i++) {
        GtkWidget *sock = gtk_socket_new();
        gtk_widget_set_size_request(sock, 22, 22);
        gtk_widget_set_halign(sock, GTK_ALIGN_CENTER);
        gtk_widget_set_valign(sock, GTK_ALIGN_CENTER);
        g_object_set_data(G_OBJECT(sock), "xtray-win", (gpointer)(uintptr_t)sh->xtray_clients[i]);
        g_signal_connect(sock, "plug-removed", G_CALLBACK(on_xsocket_plug_removed), sh);
        socks[i] = sock;

        GtkWidget *cell = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
        gtk_style_context_add_class(gtk_widget_get_style_context(cell), "tray-cell");
        gtk_box_pack_start(GTK_BOX(cell), sock, TRUE, TRUE, 0);
        gtk_grid_attach(GTK_GRID(sh->tray_grid), cell, i % cols, i / cols, 1, 1);
    }

    int cell_px = 36, gap = 4, pad = 14;
    int gw = cols * cell_px + (cols - 1) * gap + pad;
    int gh = vis_rows * cell_px + (vis_rows - 1) * gap + pad;

    gtk_widget_set_size_request(sh->tray_popup_win, gw, gh);
    gtk_window_resize(GTK_WINDOW(sh->tray_popup_win), gw, gh);
    gtk_widget_show_all(sh->tray_grid);

    for (int i = 0; i < cnt && i < 25; i++) {
        gtk_socket_add_id(GTK_SOCKET(socks[i]), sh->xtray_clients[i]);
    }
    if (gtk_widget_get_visible(sh->tray_popup_win)) place_tray_popup_flush(sh, gw, gh);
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

    gtk_widget_show(sh->tray_popup_win);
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

    GtkWidget *box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    gtk_container_set_border_width(GTK_CONTAINER(box), 6);
    gtk_container_add(GTK_CONTAINER(sh->tray_popup_win), box);

    sh->tray_empty_lbl = gtk_label_new("No background apps");
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->tray_empty_lbl), "tray-empty");
    gtk_widget_set_halign(sh->tray_empty_lbl, GTK_ALIGN_CENTER);
    gtk_box_pack_start(GTK_BOX(box), sh->tray_empty_lbl, TRUE, TRUE, 0);

    sh->tray_grid = gtk_grid_new();
    gtk_grid_set_row_spacing(GTK_GRID(sh->tray_grid), 4);
    gtk_grid_set_column_spacing(GTK_GRID(sh->tray_grid), 4);
    gtk_box_pack_start(GTK_BOX(box), sh->tray_grid, TRUE, TRUE, 0);
    gtk_widget_show(box);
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

static void build_calendar_flyout(HikmahShell *sh) {
    sh->cal_win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_widget_set_name(sh->cal_win, "hikmah-cal-flyout");
    gtk_window_set_decorated(GTK_WINDOW(sh->cal_win), FALSE);
    gtk_window_set_type_hint(GTK_WINDOW(sh->cal_win), GDK_WINDOW_TYPE_HINT_NORMAL);
    gtk_window_set_gravity(GTK_WINDOW(sh->cal_win), GDK_GRAVITY_NORTH_WEST);
    gtk_window_set_skip_taskbar_hint(GTK_WINDOW(sh->cal_win), TRUE);
    gtk_window_set_skip_pager_hint(GTK_WINDOW(sh->cal_win), TRUE);
    gtk_window_set_keep_above(GTK_WINDOW(sh->cal_win), TRUE);
    gtk_window_set_resizable(GTK_WINDOW(sh->cal_win), FALSE);
    gtk_window_stick(GTK_WINDOW(sh->cal_win));
    (void)on_cal_focus_out;
    g_signal_connect(sh->cal_win, "notify::is-active", G_CALLBACK(on_cal_notify_is_active), sh);
    g_signal_connect(sh->cal_win, "key-press-event", G_CALLBACK(on_cal_key), sh);
    g_signal_connect(sh->cal_win, "size-allocate",   G_CALLBACK(on_cal_size_allocate), sh);

    GtkWidget *split = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    gtk_container_set_border_width(GTK_CONTAINER(split), 10);
    gtk_container_add(GTK_CONTAINER(sh->cal_win), split);

    GtkWidget *nleft = gtk_box_new(GTK_ORIENTATION_VERTICAL, 6);
    gtk_widget_set_size_request(nleft, 236, -1);
    gtk_style_context_add_class(gtk_widget_get_style_context(nleft), "notif-pane");

    GtkWidget *nhdr = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
    GtkWidget *ntitle = gtk_label_new("Notifications");
    gtk_label_set_xalign(GTK_LABEL(ntitle), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(ntitle), "notif-hdr");
    GtkWidget *clr_btn = gtk_button_new_with_label("Clear All");
    gtk_style_context_add_class(gtk_widget_get_style_context(clr_btn), "set-btn");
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

    GtkWidget *dnd_row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
    GtkWidget *dnd_lbl = gtk_label_new("Do Not Disturb");
    gtk_label_set_xalign(GTK_LABEL(dnd_lbl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(dnd_lbl), "notif-body");
    sh->dnd_switch = gtk_switch_new();
    gtk_switch_set_active(GTK_SWITCH(sh->dnd_switch), sh->dnd_enabled);
    g_signal_connect(sh->dnd_switch, "state-set", G_CALLBACK(on_dnd_state_set), sh);
    gtk_box_pack_start(GTK_BOX(dnd_row), dnd_lbl, TRUE, TRUE, 0);
    gtk_box_pack_end(GTK_BOX(dnd_row), sh->dnd_switch, FALSE, FALSE, 0);
    gtk_box_pack_end(GTK_BOX(nleft), dnd_row, FALSE, FALSE, 2);

    gtk_box_pack_start(GTK_BOX(split), nleft, TRUE, TRUE, 0);

    GtkWidget *cright = gtk_box_new(GTK_ORIENTATION_VERTICAL, 4);
    sh->cal_big_time = gtk_label_new("12:00:00 PM");
    gtk_label_set_xalign(GTK_LABEL(sh->cal_big_time), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->cal_big_time), "cal-big-time");

    sh->cal_big_date = gtk_label_new("Saturday, 12 December 2026");
    gtk_label_set_xalign(GTK_LABEL(sh->cal_big_date), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->cal_big_date), "cal-big-date");

    GtkWidget *cal = gtk_calendar_new();
    gtk_box_pack_start(GTK_BOX(cright), sh->cal_big_time, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(cright), sh->cal_big_date, FALSE, FALSE, 2);
    gtk_box_pack_start(GTK_BOX(cright), cal, TRUE, TRUE, 0);

    gtk_box_pack_end(GTK_BOX(split), cright, FALSE, FALSE, 0);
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

    /* 1. Hidden Background Apps Status Tray '<' Arrow */
    sh->tray_arrow_btn = gtk_button_new_with_label("<");
    gtk_widget_set_name(sh->tray_arrow_btn, "tray-arrow-btn");
    gtk_button_set_relief(GTK_BUTTON(sh->tray_arrow_btn), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(sh->tray_arrow_btn, FALSE);
    gtk_widget_set_tooltip_text(sh->tray_arrow_btn, "Hidden Background Apps");
    g_signal_connect(sh->tray_arrow_btn, "clicked", G_CALLBACK(on_tray_arrow_clicked), sh);
    gtk_box_pack_start(GTK_BOX(tray), sh->tray_arrow_btn, FALSE, FALSE, 0);

    /* 2. Unified Control Center Pill (Bluetooth / Eth+Wi-Fi / Airplane / Volume / Battery) */
    gtk_box_pack_start(GTK_BOX(tray), hikmah_cc_build_pill(sh), FALSE, FALSE, 0);

    /* 3. Clock & Date (Notification Center + Calendar) */
    GtkWidget *clk_btn = gtk_button_new();
    gtk_button_set_relief(GTK_BUTTON(clk_btn), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(clk_btn, FALSE);
    gtk_widget_set_tooltip_text(clk_btn, "Calendar & Notifications");
    gtk_style_context_add_class(gtk_widget_get_style_context(clk_btn), "tray-clock-btn");

    GtkWidget *clk_row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 5);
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

    gtk_box_pack_start(GTK_BOX(clk_row), clk_col, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(clk_row), sh->notif_badge_lbl, FALSE, FALSE, 0);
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
    snprintf(sh.os_pretty, sizeof(sh.os_pretty), "Hikmah OS 2.0");
    {
        FILE *osf = fopen("/etc/os-release", "r");
        if (osf) {
            char line[256];
            while (fgets(line, sizeof(line), osf)) {
                if (strncmp(line, "PRETTY_NAME=", 12) == 0) {
                    char *v = line + 12;
                    v[strcspn(v, "\r\n")] = 0;
                    if (v[0] == '"') v++;
                    size_t l = strlen(v);
                    if (l > 0 && v[l - 1] == '"') v[l - 1] = 0;
                    if (v[0]) snprintf(sh.os_pretty, sizeof(sh.os_pretty), "%.26s", v);
                    break;
                }
            }
            fclose(osf);
        }
    }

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
    build_toast_window(&sh);
    build_tray_popup(&sh);
    hikmah_cc_init(&sh);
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
    hikmah_cc_refresh_all(&sh);

    gtk_main();
    if (sh.dbus_owner_id) g_bus_unown_name(sh.dbus_owner_id);
    return 0;
}
TB_EOF

cat << 'SM_EOF' > "$SRC_DIR/hikmah-startmenu.c"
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
        if (access("/usr/bin/markaz", X_OK) == 0)
            snprintf(sh->sm_pins[sh->sm_pin_count++], 128, "markaz");
        else
            snprintf(sh->sm_pins[sh->sm_pin_count++], 128, "xfce4-terminal");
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

    char dst[768];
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
    hikmah_open_user_profile(sh);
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
    hikmah_open_taskbar_settings(sh);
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
    GtkWidget *usub = gtk_label_new(sh->os_pretty[0] ? sh->os_pretty : "Hikmah Shell");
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
    const char *help_cmd = (access("/usr/bin/markaz", X_OK) == 0)
        ? "/usr/bin/markaz -T 'Hikmah Help' -e 'neofetch; echo \"Press Enter to close...\"; read'"
        : "x-terminal-emulator -e sh -c 'uname -a; lsb_release -a 2>/dev/null || cat /etc/os-release; echo; read -p \"Press Enter...\" _'";
    gtk_box_pack_start(GTK_BOX(right), make_place_btn(sh, "Help & Support",     NULL, help_cmd), FALSE, FALSE, 0);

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

cat << 'CC_EOF' > "$SRC_DIR/hikmah-controlcenter.c"
/*
 * Hikmah Control Center — Windows 10 Metro Classic Quick Action Center & Status Pill
 *
 * Implements:
 *   - Unified Taskbar System Status Pill (transparent until hovered; whole pill highlights,
 *     while EACH individual icon displays its own ghost tooltip!):
 *       [Bluetooth (if ON)] [Ethernet (if connected or no net)] [Wi-Fi (if connected)]
 *       [Airplane (replaces Eth/Wi-Fi)] [Volume (ALWAYS visible)] [Battery + % (laptop only)]
 *   - Metro Classic Control Center Popup (same lightweight instant popup model as Start Menu):
 *       * Top: 2-column auto-arranging tiles (hardware missing -> tile omitted, no empty gaps):
 *           1. Wi-Fi (split: icon toggles | text + '>' opens live scan/password/connect/forget)
 *           2. Bluetooth (split: icon toggles | text + '>' opens live scan/pair/unpair/connect)
 *           3. Airplane Mode (always visible toggle; keeps Bluetooth independent)
 *           4. Wi-Fi Hotspot (flexible if Wi-Fi exists; split: icon toggles | '>' SSID/pass/sec)
 *           5. Power Mode (always visible opener -> Power Saving / Normal / Power Mode)
 *           6. Location (flexible — only if GPS/location hardware exists)
 *           7. Eye Comfort (always visible blue-light xrandr gamma toggle)
 *           8. Do Not Disturb (always visible toggle, synced live with Notification Center)
 *       * Middle: Brightness Slider (flexible — hidden if unsupported) + Volume Slider (always + mute)
 *       * Footer: Thin horizontal divider -> [Battery % (laptop) + Power Menu] ... [Settings Gear]
 */

#include "hikmah-taskbar.h"

static void cc_rebuild_tiles(HikmahShell *sh);
static void cc_update_pill_ui(HikmahShell *sh);
static void cc_update_sliders_and_footer(HikmahShell *sh);
static void cc_populate_wifi_list(HikmahShell *sh);
static void cc_populate_bt_list(HikmahShell *sh);
static void cc_refresh_power_cards(HikmahShell *sh);


/* Force-show a widget that has no_show_all=TRUE (GTK3 show_all skips no_show_all widgets!) */
static void show_slot_force(GtkWidget *w) {
    if (!w) return;
    gtk_widget_set_no_show_all(w, FALSE);
    gtk_widget_show_all(w);
    gtk_widget_set_no_show_all(w, TRUE);
}

/* Guarantee valid symbolic icon name in Debian Bookworm Adwaita icon theme */
static const char *cc_pick_icon(const char *a, const char *b, const char *c) {
    GtkIconTheme *th = gtk_icon_theme_get_default();
    if (th) {
        if (a && a[0] && gtk_icon_theme_has_icon(th, a)) return a;
        if (b && b[0] && gtk_icon_theme_has_icon(th, b)) return b;
        if (c && c[0] && gtk_icon_theme_has_icon(th, c)) return c;
    }
    return a ? a : (b ? b : "applications-system-symbolic");
}


/* ==================== ABOVE-TASKBAR GHOST TOOLTIP ==================== */
static void cc_tip_hide(HikmahShell *sh) {
    if (sh->cc_tip_timer) {
        g_source_remove(sh->cc_tip_timer);
        sh->cc_tip_timer = 0;
    }
    sh->cc_tip_anchor = NULL;
    if (sh->cc_tip_win && gtk_widget_get_visible(sh->cc_tip_win)) {
        gtk_widget_hide(sh->cc_tip_win);
    }
}

static gboolean cc_tip_show_cb(gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    sh->cc_tip_timer = 0;
    if (!sh->cc_tip_anchor || !sh->cc_tip_win || !sh->cc_tip_lbl) return G_SOURCE_REMOVE;
    /* Don't overlap if Control Center popup itself is already open */
    if (sh->cc_win && gtk_widget_get_visible(sh->cc_win)) return G_SOURCE_REMOVE;

    const char *txt = (const char *)g_object_get_data(G_OBJECT(sh->cc_tip_anchor), "ghost-tip");
    if (!txt || !txt[0]) return G_SOURCE_REMOVE;

    gtk_label_set_text(GTK_LABEL(sh->cc_tip_lbl), txt);
    gtk_window_resize(GTK_WINDOW(sh->cc_tip_win), 1, 1);
    gtk_widget_show_all(sh->cc_tip_win);

    int tw = 0, th = 0;
    gtk_window_get_size(GTK_WINDOW(sh->cc_tip_win), &tw, &th);
    if (tw < 40) tw = 120;
    if (th < 18) th = 26;

    int bh = hikmah_effective_bar_h(sh);
    int tx = sh->mon_x + sh->mon_w - tw - 8;
    if (gtk_widget_get_window(sh->cc_tip_anchor)) {
        GdkRectangle alloc;
        int wx = 0, wy = 0;
        gtk_widget_get_allocation(sh->cc_tip_anchor, &alloc);
        gdk_window_get_origin(gtk_widget_get_window(sh->cc_tip_anchor), &wx, &wy);
        tx = wx + alloc.x + (alloc.width / 2) - (tw / 2);
    }
    if (tx < sh->mon_x + 4) tx = sh->mon_x + 4;
    if (tx + tw > sh->mon_x + sh->mon_w - 4) tx = sh->mon_x + sh->mon_w - tw - 4;

    /* Always open cleanly ABOVE the taskbar top edge! */
    int ty = sh->mon_y + sh->mon_h - bh - th - 4;
    if (ty < sh->mon_y + 4) ty = sh->mon_y + 4;

    gtk_window_move(GTK_WINDOW(sh->cc_tip_win), tx, ty);
    return G_SOURCE_REMOVE;
}

static void cc_tip_set_text(GtkWidget *slot, const char *txt) {
    if (!slot) return;
    g_object_set_data_full(G_OBJECT(slot), "ghost-tip", g_strdup(txt ? txt : ""), g_free);
}

static void cc_tip_schedule(HikmahShell *sh, GtkWidget *slot) {
    if (sh->cc_tip_timer) g_source_remove(sh->cc_tip_timer);
    sh->cc_tip_anchor = slot;
    if (sh->cc_tip_win && gtk_widget_get_visible(sh->cc_tip_win)) {
        /* Already visible while sliding across pill icons -> update immediately! */
        cc_tip_show_cb(sh);
    } else {
        sh->cc_tip_timer = g_timeout_add(180, cc_tip_show_cb, sh);
    }
}

static void cc_fit_window_height(HikmahShell *sh) {
    if (!sh->cc_win || !gtk_widget_get_visible(sh->cc_win)) return;
    sh->cc_last_w = 0;
    sh->cc_last_h = 0;
    gtk_window_resize(GTK_WINDOW(sh->cc_win), 336, 1);
}

/* ==================== LOW-LEVEL SYSTEM PROBES ==================== */
static bool read_file_str(const char *path, char *buf, size_t sz) {
    buf[0] = 0;
    FILE *f = fopen(path, "r");
    if (!f) return false;
    size_t n = fread(buf, 1, sz - 1, f);
    buf[n] = 0;
    fclose(f);
    while (n > 0 && (buf[n - 1] == '\n' || buf[n - 1] == '\r' || buf[n - 1] == ' ')) buf[--n] = 0;
    return true;
}

static long read_file_long(const char *path, long def_val) {
    char buf[64];
    if (!read_file_str(path, buf, sizeof(buf)) || !buf[0]) return def_val;
    return atol(buf);
}

static void probe_battery(HikmahShell *sh) {
    sh->has_battery = false;
    sh->bat_pct = 100;
    sh->bat_charging = false;
    sh->bat_time_str[0] = 0;

    DIR *d = opendir("/sys/class/power_supply");
    if (!d) return;
    struct dirent *de;
    char bat_dir[320] = "";
    while ((de = readdir(d)) != NULL) {
        if (de->d_name[0] == '.') continue;
        char tpath[384], type[32];
        snprintf(tpath, sizeof(tpath), "/sys/class/power_supply/%s/type", de->d_name);
        if (read_file_str(tpath, type, sizeof(type)) && strcasecmp(type, "Battery") == 0) {
            snprintf(bat_dir, sizeof(bat_dir), "/sys/class/power_supply/%s", de->d_name);
            break;
        }
    }
    closedir(d);
    if (!bat_dir[0]) return;

    char p[384], st[64] = "";
    snprintf(p, sizeof(p), "%s/capacity", bat_dir);
    long cap = read_file_long(p, -1);
    if (cap < 0) return;

    sh->has_battery = true;
    sh->bat_pct = (int)(cap > 100 ? 100 : cap);
    snprintf(p, sizeof(p), "%s/status", bat_dir);
    read_file_str(p, st, sizeof(st));
    sh->bat_charging = (strcasecmp(st, "Charging") == 0);

    /* Estimate remaining hours/minutes if power_now/energy_now are reported */
    snprintf(p, sizeof(p), "%s/energy_now", bat_dir);
    long e_now = read_file_long(p, -1);
    snprintf(p, sizeof(p), "%s/energy_full", bat_dir);
    long e_full = read_file_long(p, -1);
    snprintf(p, sizeof(p), "%s/power_now", bat_dir);
    long p_now = read_file_long(p, -1);

    if (e_now < 0) {
        snprintf(p, sizeof(p), "%s/charge_now", bat_dir);
        e_now = read_file_long(p, -1);
        snprintf(p, sizeof(p), "%s/charge_full", bat_dir);
        e_full = read_file_long(p, -1);
        snprintf(p, sizeof(p), "%s/current_now", bat_dir);
        p_now = read_file_long(p, -1);
    }

    if (strcasecmp(st, "Full") == 0) {
        snprintf(sh->bat_time_str, sizeof(sh->bat_time_str), "Fully charged");
    } else if (p_now > 100 && e_now >= 0) {
        double hrs = 0.0;
        if (sh->bat_charging && e_full > e_now) {
            hrs = (double)(e_full - e_now) / (double)p_now;
            int total_m = (int)(hrs * 60.0 + 0.5);
            if (total_m > 0 && total_m < 3000) {
                snprintf(sh->bat_time_str, sizeof(sh->bat_time_str), "%dh %dm until full", total_m / 60, total_m % 60);
            }
        } else if (!sh->bat_charging) {
            hrs = (double)e_now / (double)p_now;
            int total_m = (int)(hrs * 60.0 + 0.5);
            if (total_m > 0 && total_m < 3000) {
                snprintf(sh->bat_time_str, sizeof(sh->bat_time_str), "%dh %dm remaining", total_m / 60, total_m % 60);
            }
        }
    }
    if (!sh->bat_time_str[0]) {
        snprintf(sh->bat_time_str, sizeof(sh->bat_time_str), "%s", st[0] ? st : "On Battery");
    }
}

static void probe_brightness(HikmahShell *sh) {
    sh->has_brightness = false;
    sh->backlight_dir[0] = 0;

    DIR *d = opendir("/sys/class/backlight");
    if (!d) return;
    struct dirent *de;
    while ((de = readdir(d)) != NULL) {
        if (de->d_name[0] == '.') continue;
        snprintf(sh->backlight_dir, sizeof(sh->backlight_dir), "/sys/class/backlight/%.200s", de->d_name);
        break;
    }
    closedir(d);
    if (!sh->backlight_dir[0]) return;

    char p1[320], p2[320];
    snprintf(p1, sizeof(p1), "%s/brightness", sh->backlight_dir);
    snprintf(p2, sizeof(p2), "%s/max_brightness", sh->backlight_dir);
    long cur = read_file_long(p1, -1);
    long mx  = read_file_long(p2, 0);
    if (cur >= 0 && mx > 0) {
        sh->has_brightness = true;
        int pct = (int)((cur * 100L + (mx / 2)) / mx);
        if (pct < 1) pct = 1;
        if (pct > 100) pct = 100;
        sh->brightness_pct = pct;
    }
}

static void probe_volume(HikmahShell *sh) {
    char out[256] = "";
    hikmah_run_cmd_capture(
        "amixer sget Master 2>/dev/null || amixer sget PCM 2>/dev/null || true",
        out, sizeof(out));
    if (!out[0] || !strchr(out, '[')) {
        sh->has_alsa = false;
        if (sh->volume_pct <= 0 && !sh->volume_muted) sh->volume_pct = 70;
        return;
    }
    sh->has_alsa = true;
    /* Parse first [XX%] and check for [off] */
    const char *p = strchr(out, '[');
    while (p) {
        if (isdigit((unsigned char)p[1])) {
            int v = atoi(p + 1);
            if (v >= 0 && v <= 100) { sh->volume_pct = v; break; }
        }
        p = strchr(p + 1, '[');
    }
    sh->volume_muted = (strstr(out, "[off]") != NULL);
}

static void probe_network_and_bt(HikmahShell *sh) {
    /* 1. Detect Wi-Fi & Ethernet hardware from /sys/class/net */
    sh->has_wifi = false;
    sh->eth_connected = false;
    sh->eth_ifname[0] = 0;
    sh->eth_ip[0] = 0;

    DIR *d = opendir("/sys/class/net");
    if (d) {
        struct dirent *de;
        while ((de = readdir(d)) != NULL) {
            if (de->d_name[0] == '.' || strcmp(de->d_name, "lo") == 0) continue;
            if (strncmp(de->d_name, "virbr", 5) == 0 || strncmp(de->d_name, "docker", 6) == 0 ||
                strncmp(de->d_name, "veth", 4) == 0) continue;

            char wpath[320], spath[320], st[32] = "";
            snprintf(wpath, sizeof(wpath), "/sys/class/net/%s/wireless", de->d_name);
            if (access(wpath, F_OK) == 0) {
                sh->has_wifi = true;
            } else {
                snprintf(spath, sizeof(spath), "/sys/class/net/%s/operstate", de->d_name);
                if (read_file_str(spath, st, sizeof(st)) && strncmp(st, "up", 2) == 0) {
                    sh->eth_connected = true;
                    snprintf(sh->eth_ifname, sizeof(sh->eth_ifname), "%.63s", de->d_name);
                }
            }
        }
        closedir(d);
    }

    if (sh->eth_connected && sh->eth_ifname[0]) {
        char cmd[160];
        snprintf(cmd, sizeof(cmd), "ip -4 -o addr show dev %s 2>/dev/null | awk '{print $4}' | head -n1", sh->eth_ifname);
        hikmah_run_cmd_capture(cmd, sh->eth_ip, sizeof(sh->eth_ip));
    }

    /* 2. Query Wi-Fi radio, active SSID, signal % & hotspot via nmcli if Wi-Fi exists */
    sh->wifi_on = false;
    sh->wifi_connected = false;
    sh->wifi_ssid[0] = 0;
    sh->wifi_signal = 0;
    sh->hotspot_on = false;

    if (sh->has_wifi) {
        char out[256] = "";
        hikmah_run_cmd_capture("nmcli -t -f WIFI g 2>/dev/null || true", out, sizeof(out));
        sh->wifi_on = (strncasecmp(out, "enabled", 7) == 0);

        if (sh->wifi_on) {
            out[0] = 0;
            hikmah_run_cmd_capture("nmcli -t -f IN-USE,SSID,SIGNAL dev wifi 2>/dev/null | grep '^\\*:' | head -n1 || true", out, sizeof(out));
            if (out[0] == '*') {
                char *p1 = strchr(out, ':');
                char *p2 = p1 ? strrchr(p1 + 1, ':') : NULL;
                if (p1 && p2 && p2 > p1) {
                    size_t slen = (size_t)(p2 - (p1 + 1));
                    if (slen >= sizeof(sh->wifi_ssid)) slen = sizeof(sh->wifi_ssid) - 1;
                    memcpy(sh->wifi_ssid, p1 + 1, slen);
                    sh->wifi_ssid[slen] = 0;
                    sh->wifi_signal = atoi(p2 + 1);
                    sh->wifi_connected = true;
                }
            }
            char hs[128] = "";
            hikmah_run_cmd_capture("nmcli -t -f NAME,TYPE con show --active 2>/dev/null | grep -iE 'hotspot|ap' | head -n1 || true", hs, sizeof(hs));
            sh->hotspot_on = (hs[0] != 0);
        }
    }

    /* 3. Bluetooth hardware check (/sys/class/bluetooth/hci*) */
    sh->has_bt = false;
    sh->bt_on = false;
    sh->bt_connected = false;
    sh->bt_dev_name[0] = 0;

    DIR *bd = opendir("/sys/class/bluetooth");
    if (bd) {
        struct dirent *de;
        while ((de = readdir(bd)) != NULL) {
            if (strncmp(de->d_name, "hci", 3) == 0) { sh->has_bt = true; break; }
        }
        closedir(bd);
    }
    if (sh->has_bt) {
        char bout[256] = "";
        hikmah_run_cmd_capture("bluetoothctl show 2>/dev/null | grep -i 'Powered:' | head -n1 || true", bout, sizeof(bout));
        sh->bt_on = (strcasestr(bout, "yes") != NULL);
        if (sh->bt_on) {
            char bdev[256] = "";
            hikmah_run_cmd_capture("bluetoothctl devices Connected 2>/dev/null | head -n1 || true", bdev, sizeof(bdev));
            if (strncmp(bdev, "Device ", 7) == 0) {
                char *sp = strchr(bdev + 7, ' ');
                if (sp && sp[1]) {
                    sh->bt_connected = true;
                    snprintf(sh->bt_dev_name, sizeof(sh->bt_dev_name), "%.127s", sp + 1);
                }
            }
        }
    }

    /* 4. Location hardware check (GPS / GNSS only; omitted cleanly on PCs without it) */
    sh->has_location = (access("/dev/gps0", F_OK) == 0 || access("/dev/gnss0", F_OK) == 0);
}

static void cc_probe_all(HikmahShell *sh) {
    probe_battery(sh);
    probe_brightness(sh);
    probe_volume(sh);
    probe_network_and_bt(sh);
}

/* ==================== ICON NAME HELPERS ==================== */
static const char *wifi_signal_icon_name(int sig) {
    if (sig >= 80) return "network-wireless-signal-excellent-symbolic";
    if (sig >= 55) return "network-wireless-signal-good-symbolic";
    if (sig >= 30) return "network-wireless-signal-ok-symbolic";
    if (sig > 0)   return "network-wireless-signal-weak-symbolic";
    return "network-wireless-signal-none-symbolic";
}

static const char *volume_icon_name(int pct, bool muted) {
    if (muted || pct <= 0) return "audio-volume-muted-symbolic";
    if (pct < 34)          return "audio-volume-low-symbolic";
    if (pct < 67)          return "audio-volume-medium-symbolic";
    return "audio-volume-high-symbolic";
}

static const char *battery_icon_name(int pct, bool charging) {
    if (charging) {
        if (pct >= 90) return "battery-full-charging-symbolic";
        if (pct >= 50) return "battery-good-charging-symbolic";
        if (pct >= 20) return "battery-low-charging-symbolic";
        return "battery-caution-charging-symbolic";
    }
    if (pct >= 90) return "battery-full-symbolic";
    if (pct >= 50) return "battery-good-symbolic";
    if (pct >= 20) return "battery-low-symbolic";
    if (pct >= 10) return "battery-caution-symbolic";
    return "battery-empty-symbolic";
}

/* ==================== TASKBAR CONTROL CENTER PILL ==================== */
static gboolean on_pill_enter(GtkWidget *w, GdkEventCrossing *ev, gpointer data) {
    (void)w; (void)ev;
    HikmahShell *sh = (HikmahShell *)data;
    if (sh->cc_pill_ev) gtk_style_context_add_class(gtk_widget_get_style_context(sh->cc_pill_ev), "hovered");
    return FALSE;
}

static gboolean on_pill_leave(GtkWidget *w, GdkEventCrossing *ev, gpointer data) {
    (void)w;
    if (ev->detail == GDK_NOTIFY_INFERIOR) return FALSE;
    HikmahShell *sh = (HikmahShell *)data;
    if (sh->cc_pill_ev) gtk_style_context_remove_class(gtk_widget_get_style_context(sh->cc_pill_ev), "hovered");
    cc_tip_hide(sh);
    return FALSE;
}

static gboolean on_pill_press(GtkWidget *w, GdkEventButton *ev, gpointer data) {
    (void)w;
    if (ev->button != 1) return FALSE;
    HikmahShell *sh = (HikmahShell *)data;
    cc_tip_hide(sh);
    hikmah_cc_toggle(sh);
    return TRUE;
}

static gboolean on_pill_slot_enter(GtkWidget *slot, GdkEventCrossing *ev, gpointer data) {
    (void)ev;
    HikmahShell *sh = (HikmahShell *)data;
    if (sh->cc_pill_ev) gtk_style_context_add_class(gtk_widget_get_style_context(sh->cc_pill_ev), "hovered");
    cc_tip_schedule(sh, slot);
    return FALSE;
}

static gboolean on_pill_slot_leave(GtkWidget *slot, GdkEventCrossing *ev, gpointer data) {
    (void)slot;
    if (ev->detail == GDK_NOTIFY_INFERIOR) return FALSE;
    HikmahShell *sh = (HikmahShell *)data;
    if (sh->cc_tip_anchor == slot) cc_tip_hide(sh);
    return FALSE;
}

static GtkWidget *make_pill_slot(HikmahShell *sh, GtkWidget *child) {
    GtkWidget *ev = gtk_event_box_new();
    gtk_event_box_set_visible_window(GTK_EVENT_BOX(ev), FALSE);
    gtk_widget_add_events(ev, GDK_BUTTON_PRESS_MASK | GDK_ENTER_NOTIFY_MASK | GDK_LEAVE_NOTIFY_MASK);
    gtk_widget_set_no_show_all(ev, TRUE);
    g_signal_connect(ev, "button-press-event", G_CALLBACK(on_pill_press), sh);
    g_signal_connect(ev, "enter-notify-event", G_CALLBACK(on_pill_slot_enter), sh);
    g_signal_connect(ev, "leave-notify-event", G_CALLBACK(on_pill_slot_leave), sh);
    gtk_container_add(GTK_CONTAINER(ev), child);
    return ev;
}

GtkWidget *hikmah_cc_build_pill(HikmahShell *sh) {
    sh->cc_pill_ev = gtk_event_box_new();
    gtk_widget_set_name(sh->cc_pill_ev, "cc-pill");
    gtk_widget_add_events(sh->cc_pill_ev, GDK_BUTTON_PRESS_MASK | GDK_ENTER_NOTIFY_MASK | GDK_LEAVE_NOTIFY_MASK);
    g_signal_connect(sh->cc_pill_ev, "enter-notify-event", G_CALLBACK(on_pill_enter), sh);
    g_signal_connect(sh->cc_pill_ev, "leave-notify-event", G_CALLBACK(on_pill_leave), sh);
    g_signal_connect(sh->cc_pill_ev, "button-press-event", G_CALLBACK(on_pill_press), sh);

    /* Generous left/right breathing margin + clean spacing inside the hover pill */
    GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 9);
    gtk_widget_set_valign(row, GTK_ALIGN_CENTER);
    gtk_widget_set_margin_start(row, 10);
    gtk_widget_set_margin_end(row, 10);
    gtk_container_add(GTK_CONTAINER(sh->cc_pill_ev), row);

    /* 1. Bluetooth (Flexible: hidden when OFF or no BT adapter) */
    sh->cc_pill_bt_img = gtk_image_new_from_icon_name("bluetooth-active-symbolic", GTK_ICON_SIZE_MENU);
    gtk_image_set_pixel_size(GTK_IMAGE(sh->cc_pill_bt_img), 16);
    sh->cc_pill_bt_ev = make_pill_slot(sh, sh->cc_pill_bt_img);
    gtk_box_pack_start(GTK_BOX(row), sh->cc_pill_bt_ev, FALSE, FALSE, 0);

    /* 2A. Airplane Mode (Replaces Eth/Wi-Fi when ON; BT remains independent!) */
    sh->cc_pill_air_img = gtk_image_new_from_icon_name(cc_pick_icon("airplane-mode-symbolic", "network-offline-symbolic", "action-unavailable-symbolic"), GTK_ICON_SIZE_MENU);
    gtk_image_set_pixel_size(GTK_IMAGE(sh->cc_pill_air_img), 16);
    sh->cc_pill_air_ev = make_pill_slot(sh, sh->cc_pill_air_img);
    gtk_box_pack_start(GTK_BOX(row), sh->cc_pill_air_ev, FALSE, FALSE, 0);

    /* 2B. Ethernet (Left of Wi-Fi when both connected; crossed Ethernet when no net!) */
    sh->cc_pill_eth_img = gtk_image_new_from_icon_name(cc_pick_icon("network-wired-disconnected-symbolic", "network-wired-offline-symbolic", "network-offline-symbolic"), GTK_ICON_SIZE_MENU);
    gtk_image_set_pixel_size(GTK_IMAGE(sh->cc_pill_eth_img), 16);
    sh->cc_pill_eth_ev = make_pill_slot(sh, sh->cc_pill_eth_img);
    gtk_box_pack_start(GTK_BOX(row), sh->cc_pill_eth_ev, FALSE, FALSE, 0);

    /* 2C. Wi-Fi Signal Range Icon */
    sh->cc_pill_wifi_img = gtk_image_new_from_icon_name("network-wireless-signal-good-symbolic", GTK_ICON_SIZE_MENU);
    gtk_image_set_pixel_size(GTK_IMAGE(sh->cc_pill_wifi_img), 16);
    sh->cc_pill_wifi_ev = make_pill_slot(sh, sh->cc_pill_wifi_img);
    gtk_box_pack_start(GTK_BOX(row), sh->cc_pill_wifi_ev, FALSE, FALSE, 0);

    /* 3. Volume (ALWAYS visible — dynamic waves/mute!) */
    sh->cc_pill_vol_img = gtk_image_new_from_icon_name("audio-volume-high-symbolic", GTK_ICON_SIZE_MENU);
    gtk_image_set_pixel_size(GTK_IMAGE(sh->cc_pill_vol_img), 16);
    sh->cc_pill_vol_ev = make_pill_slot(sh, sh->cc_pill_vol_img);
    gtk_box_pack_start(GTK_BOX(row), sh->cc_pill_vol_ev, FALSE, FALSE, 0);

    /* 4. Battery (Flexible — hidden on Desktop PC; dynamic icon + % on Laptop!) */
    GtkWidget *bat_box = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 3);
    sh->cc_pill_bat_img = gtk_image_new_from_icon_name("battery-good-symbolic", GTK_ICON_SIZE_MENU);
    gtk_image_set_pixel_size(GTK_IMAGE(sh->cc_pill_bat_img), 16);
    sh->cc_pill_bat_lbl = gtk_label_new("100%");
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->cc_pill_bat_lbl), "cc-pill-bat");
    gtk_box_pack_start(GTK_BOX(bat_box), sh->cc_pill_bat_img, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(bat_box), sh->cc_pill_bat_lbl, FALSE, FALSE, 0);
    sh->cc_pill_bat_ev = make_pill_slot(sh, bat_box);
    gtk_box_pack_start(GTK_BOX(row), sh->cc_pill_bat_ev, FALSE, FALSE, 0);

    return sh->cc_pill_ev;
}

static void cc_update_pill_ui(HikmahShell *sh) {
    if (!sh->cc_pill_ev) return;

    /* 1. Bluetooth */
    if (sh->has_bt && sh->bt_on) {
        gtk_image_set_from_icon_name(GTK_IMAGE(sh->cc_pill_bt_img),
            sh->bt_connected ? "bluetooth-active-symbolic" : "bluetooth-active-symbolic",
            GTK_ICON_SIZE_MENU);
        char tip[192];
        if (sh->bt_connected) {
            snprintf(tip, sizeof(tip), "Bluetooth: Connected (%s)", sh->bt_dev_name);
            gtk_style_context_add_class(gtk_widget_get_style_context(sh->cc_pill_bt_img), "cc-bt-conn");
        } else {
            snprintf(tip, sizeof(tip), "Bluetooth: On (Not connected)");
            gtk_style_context_remove_class(gtk_widget_get_style_context(sh->cc_pill_bt_img), "cc-bt-conn");
        }
        cc_tip_set_text(sh->cc_pill_bt_ev, tip);
        show_slot_force(sh->cc_pill_bt_ev);
    } else {
        gtk_widget_hide(sh->cc_pill_bt_ev);
    }

    /* 2. Network: Airplane / Ethernet / Wi-Fi */
    if (sh->airplane_on) {
        cc_tip_set_text(sh->cc_pill_air_ev, "Airplane Mode: On");
        show_slot_force(sh->cc_pill_air_ev);
        gtk_widget_hide(sh->cc_pill_eth_ev);
        gtk_widget_hide(sh->cc_pill_wifi_ev);
    } else {
        gtk_widget_hide(sh->cc_pill_air_ev);

        if (sh->eth_connected && sh->wifi_connected) {
            /* BOTH connected: Ethernet on left, Wi-Fi range on right */
            char etip[160], wtip[192];
            snprintf(etip, sizeof(etip), "Ethernet: Connected (%s%s%s)",
                     sh->eth_ifname, sh->eth_ip[0] ? " • " : "", sh->eth_ip);
            snprintf(wtip, sizeof(wtip), "Wi-Fi: %s (Signal: %d%%)",
                     sh->wifi_ssid[0] ? sh->wifi_ssid : "Connected", sh->wifi_signal);
            gtk_image_set_from_icon_name(GTK_IMAGE(sh->cc_pill_eth_img), "network-wired-symbolic", GTK_ICON_SIZE_MENU);
            cc_tip_set_text(sh->cc_pill_eth_ev, etip);
            show_slot_force(sh->cc_pill_eth_ev);

            gtk_image_set_from_icon_name(GTK_IMAGE(sh->cc_pill_wifi_img), wifi_signal_icon_name(sh->wifi_signal), GTK_ICON_SIZE_MENU);
            cc_tip_set_text(sh->cc_pill_wifi_ev, wtip);
            show_slot_force(sh->cc_pill_wifi_ev);
        } else if (sh->wifi_connected) {
            /* Only Wi-Fi connected: hide crossed Ethernet, show Wi-Fi signal range! */
            char wtip[192];
            snprintf(wtip, sizeof(wtip), "Wi-Fi: %s (Signal: %d%%)",
                     sh->wifi_ssid[0] ? sh->wifi_ssid : "Connected", sh->wifi_signal);
            gtk_widget_hide(sh->cc_pill_eth_ev);
            gtk_image_set_from_icon_name(GTK_IMAGE(sh->cc_pill_wifi_img), wifi_signal_icon_name(sh->wifi_signal), GTK_ICON_SIZE_MENU);
            cc_tip_set_text(sh->cc_pill_wifi_ev, wtip);
            show_slot_force(sh->cc_pill_wifi_ev);
        } else if (sh->eth_connected) {
            /* Only Ethernet connected */
            char etip[160];
            snprintf(etip, sizeof(etip), "Ethernet: Connected (%s%s%s)",
                     sh->eth_ifname, sh->eth_ip[0] ? " • " : "", sh->eth_ip);
            gtk_image_set_from_icon_name(GTK_IMAGE(sh->cc_pill_eth_img), "network-wired-symbolic", GTK_ICON_SIZE_MENU);
            cc_tip_set_text(sh->cc_pill_eth_ev, etip);
            show_slot_force(sh->cc_pill_eth_ev);
            gtk_widget_hide(sh->cc_pill_wifi_ev);
        } else {
            /* Neither connected: crossed/slashed Ethernet icon */
            gtk_image_set_from_icon_name(GTK_IMAGE(sh->cc_pill_eth_img), cc_pick_icon("network-wired-disconnected-symbolic", "network-wired-offline-symbolic", "network-offline-symbolic"), GTK_ICON_SIZE_MENU);
            cc_tip_set_text(sh->cc_pill_eth_ev, "Network: Disconnected (No Internet)");
            show_slot_force(sh->cc_pill_eth_ev);
            gtk_widget_hide(sh->cc_pill_wifi_ev);
        }
    }

    /* 3. Volume (ALWAYS visible) */
    gtk_image_set_from_icon_name(GTK_IMAGE(sh->cc_pill_vol_img),
        volume_icon_name(sh->volume_pct, sh->volume_muted), GTK_ICON_SIZE_MENU);
    char vtip[64];
    if (sh->volume_muted || sh->volume_pct <= 0) snprintf(vtip, sizeof(vtip), "Volume: Muted");
    else snprintf(vtip, sizeof(vtip), "Volume: %d%%", sh->volume_pct);
    cc_tip_set_text(sh->cc_pill_vol_ev, vtip);
    show_slot_force(sh->cc_pill_vol_ev);

    /* 4. Battery (Flexible: hidden on Desktop PC) */
    if (sh->has_battery) {
        char bbuf[16], btip[128];
        snprintf(bbuf, sizeof(bbuf), "%d%%", sh->bat_pct);
        snprintf(btip, sizeof(btip), "Battery: %d%% (%s)", sh->bat_pct, sh->bat_time_str);
        gtk_image_set_from_icon_name(GTK_IMAGE(sh->cc_pill_bat_img),
            battery_icon_name(sh->bat_pct, sh->bat_charging), GTK_ICON_SIZE_MENU);
        gtk_label_set_text(GTK_LABEL(sh->cc_pill_bat_lbl), bbuf);
        cc_tip_set_text(sh->cc_pill_bat_ev, btip);
        show_slot_force(sh->cc_pill_bat_ev);
    } else {
        gtk_widget_hide(sh->cc_pill_bat_ev);
    }
}

/* ==================== HARDWARE ACTIONS ==================== */
static void apply_eye_comfort_gamma(bool on) {
    if (on) {
        hikmah_spawn_detached(
            "OUT=$(xrandr 2>/dev/null | awk '/ connected/{print $1; exit}'); "
            "[ -n \"$OUT\" ] && xrandr --output \"$OUT\" --gamma 1.0:0.86:0.68 2>/dev/null || true");
    } else {
        hikmah_spawn_detached(
            "OUT=$(xrandr 2>/dev/null | awk '/ connected/{print $1; exit}'); "
            "[ -n \"$OUT\" ] && xrandr --output \"$OUT\" --gamma 1.0:1.0:1.0 2>/dev/null || true");
    }
}

static void apply_power_mode_hw(HikmahShell *sh, int mode) {
    if (mode < 0 || mode > 2) mode = 1;
    sh->power_mode = mode;
    hikmah_save_config(sh);
    const char *arg = (mode == 0) ? "powersave" : (mode == 2 ? "performance" : "normal");
    char cmd[128];
    snprintf(cmd, sizeof(cmd), "sudo -n /usr/bin/hikmah-powermode %s 2>/dev/null || true", arg);
    hikmah_spawn_detached(cmd);
    cc_refresh_power_cards(sh);
    cc_rebuild_tiles(sh);
}

static gboolean cc_delayed_refresh_cb(gpointer data) {
    hikmah_cc_refresh_all((HikmahShell *)data);
    return G_SOURCE_REMOVE;
}

static void toggle_wifi_radio(HikmahShell *sh, bool target_on) {
    sh->wifi_on = target_on;
    if (target_on && sh->airplane_on) {
        sh->airplane_on = false;
        hikmah_spawn_detached("sudo -n rfkill unblock wifi 2>/dev/null || true");
    }
    hikmah_spawn_detached(target_on
        ? "sudo -n nmcli radio wifi on 2>/dev/null || nmcli radio wifi on 2>/dev/null || true"
        : "sudo -n nmcli radio wifi off 2>/dev/null || nmcli radio wifi off 2>/dev/null || true");
    hikmah_save_config(sh);
    cc_update_pill_ui(sh);
    cc_rebuild_tiles(sh);
    g_timeout_add(900, cc_delayed_refresh_cb, sh);
}

static void toggle_bt_radio(HikmahShell *sh, bool target_on) {
    sh->bt_on = target_on;
    hikmah_spawn_detached(target_on
        ? "(sudo -n rfkill unblock bluetooth 2>/dev/null || true); bluetoothctl power on 2>/dev/null || true"
        : "bluetoothctl power off 2>/dev/null || true");
    cc_update_pill_ui(sh);
    cc_rebuild_tiles(sh);
    g_timeout_add(900, cc_delayed_refresh_cb, sh);
}

static void toggle_airplane(HikmahShell *sh) {
    sh->airplane_on = !sh->airplane_on;
    if (sh->airplane_on) {
        /* Block Wi-Fi/WWAN & disable networking; Bluetooth stays independent! */
        hikmah_spawn_detached(
            "(sudo -n rfkill block wifi wwan 2>/dev/null || true); "
            "(sudo -n nmcli radio wifi off 2>/dev/null || nmcli radio wifi off 2>/dev/null || true)");
        sh->wifi_on = false;
        sh->wifi_connected = false;
        sh->hotspot_on = false;
    } else {
        hikmah_spawn_detached(
            "(sudo -n rfkill unblock wifi wwan 2>/dev/null || true); "
            "(sudo -n nmcli radio wifi on 2>/dev/null || nmcli radio wifi on 2>/dev/null || true)");
    }
    hikmah_save_config(sh);
    cc_update_pill_ui(sh);
    cc_rebuild_tiles(sh);
    g_timeout_add(900, cc_delayed_refresh_cb, sh);
}

static void toggle_hotspot(HikmahShell *sh, bool target_on) {
    if (!sh->has_wifi) return;
    sh->hotspot_on = target_on;
    if (target_on) {
        gchar *q_ssid = g_shell_quote(sh->hotspot_ssid[0] ? sh->hotspot_ssid : "Hikmah-Hotspot");
        gchar *q_pass = g_shell_quote(sh->hotspot_pass[0] ? sh->hotspot_pass : "hikmah1234");
        gchar *cmd;
        if (strcasecmp(sh->hotspot_sec, "Open") == 0) {
            cmd = g_strdup_printf(
                "sudo -n nmcli con delete Hikmah-Hotspot 2>/dev/null || true; "
                "sudo -n nmcli dev wifi hotspot con-name Hikmah-Hotspot ssid %s 2>/dev/null || true",
                q_ssid);
        } else {
            cmd = g_strdup_printf(
                "sudo -n nmcli con delete Hikmah-Hotspot 2>/dev/null || true; "
                "sudo -n nmcli dev wifi hotspot con-name Hikmah-Hotspot ssid %s password %s 2>/dev/null || true",
                q_ssid, q_pass);
        }
        hikmah_spawn_detached(cmd);
        g_free(cmd); g_free(q_ssid); g_free(q_pass);
    } else {
        hikmah_spawn_detached("sudo -n nmcli con down Hikmah-Hotspot 2>/dev/null || true");
    }
    cc_rebuild_tiles(sh);
    g_timeout_add(1200, cc_delayed_refresh_cb, sh);
}

/* ==================== POPUP PLACEMENT & SAFE FOCUS ==================== */
static void place_cc_flush(HikmahShell *sh, int aw, int ah) {
    int bh = hikmah_effective_bar_h(sh);
    int cx = sh->mon_x + sh->mon_w - aw;
    int cy = sh->mon_y + sh->mon_h - bh - ah;
    if (cx < sh->mon_x) cx = sh->mon_x;
    if (cy < sh->mon_y) cy = sh->mon_y;
    gtk_window_move(GTK_WINDOW(sh->cc_win), cx, cy);
}

static void on_cc_size_allocate(GtkWidget *w, GdkRectangle *alloc, gpointer data) {
    (void)w;
    HikmahShell *sh = (HikmahShell *)data;
    if (!gtk_widget_get_visible(sh->cc_win)) return;
    if (alloc->width != sh->cc_last_w || alloc->height != sh->cc_last_h) {
        sh->cc_last_w = alloc->width;
        sh->cc_last_h = alloc->height;
        place_cc_flush(sh, alloc->width, alloc->height);
    }
}

static gboolean cc_post_show_idle(gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    if (sh->cc_win && gtk_widget_get_visible(sh->cc_win)) {
        int aw = 0, ah = 0;
        gtk_window_get_size(GTK_WINDOW(sh->cc_win), &aw, &ah);
        if (aw > 0 && ah > 0) place_cc_flush(sh, aw, ah);
    }
    return G_SOURCE_REMOVE;
}

void hikmah_cc_hide(HikmahShell *sh) {
    cc_tip_hide(sh);
    if (sh->cc_focus_hide_timer) {
        g_source_remove(sh->cc_focus_hide_timer);
        sh->cc_focus_hide_timer = 0;
    }
    sh->cc_ctx_open = false;
    sh->cc_last_w = 0;
    sh->cc_last_h = 0;
    if (sh->cc_win && gtk_widget_get_visible(sh->cc_win)) {
        gtk_widget_hide(sh->cc_win);
        sh->last_cc_close_us = g_get_monotonic_time();
    }
    if (sh->cc_pill_ev) {
        gtk_style_context_remove_class(gtk_widget_get_style_context(sh->cc_pill_ev), "active");
    }
}

static gboolean cc_check_inactive_cb(gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    sh->cc_focus_hide_timer = 0;
    if (sh->cc_ctx_open || !sh->cc_win || !gtk_widget_get_visible(sh->cc_win)) return G_SOURCE_REMOVE;
    if ((g_get_monotonic_time() - sh->cc_opened_us) < 280000) return G_SOURCE_REMOVE;
    if (!gtk_window_is_active(GTK_WINDOW(sh->cc_win)) &&
        !gtk_window_has_toplevel_focus(GTK_WINDOW(sh->cc_win))) {
        hikmah_cc_hide(sh);
    }
    return G_SOURCE_REMOVE;
}

static void on_cc_notify_is_active(GObject *obj, GParamSpec *pspec, gpointer data) {
    (void)obj; (void)pspec;
    HikmahShell *sh = (HikmahShell *)data;
    if (sh->cc_ctx_open || !gtk_widget_get_visible(sh->cc_win)) return;
    if (!gtk_window_is_active(GTK_WINDOW(sh->cc_win))) {
        if (sh->cc_focus_hide_timer) g_source_remove(sh->cc_focus_hide_timer);
        sh->cc_focus_hide_timer = g_timeout_add(110, cc_check_inactive_cb, sh);
    } else if (sh->cc_focus_hide_timer) {
        g_source_remove(sh->cc_focus_hide_timer);
        sh->cc_focus_hide_timer = 0;
    }
}

static gboolean on_cc_key(GtkWidget *w, GdkEventKey *ev, gpointer data) {
    (void)w;
    HikmahShell *sh = (HikmahShell *)data;
    if (ev->keyval == GDK_KEY_Escape) {
        const char *cur = gtk_stack_get_visible_child_name(GTK_STACK(sh->cc_stack));
        if (cur && strcmp(cur, "main") != 0) {
            gtk_stack_set_visible_child_name(GTK_STACK(sh->cc_stack), "main");
            cc_fit_window_height(sh);
            return TRUE;
        }
        hikmah_cc_hide(sh);
        return TRUE;
    }
    return FALSE;
}

static void on_cc_back_clicked(GtkWidget *b, gpointer data) {
    (void)b;
    HikmahShell *sh = (HikmahShell *)data;
    gtk_stack_set_visible_child_name(GTK_STACK(sh->cc_stack), "main");
    cc_rebuild_tiles(sh);
    cc_fit_window_height(sh);
}

/* ==================== SUB-PAGE 1: WI-FI (LIVE SCAN + INLINE PASSWORD + FORGET) ==================== */
static void on_wifi_connect_exec(GtkWidget *btn, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    const char *ssid = (const char *)g_object_get_data(G_OBJECT(btn), "ssid");
    GtkWidget *pass_e = (GtkWidget *)g_object_get_data(G_OBJECT(btn), "pass-entry");
    if (!ssid || !ssid[0]) return;

    const char *pass = pass_e ? gtk_entry_get_text(GTK_ENTRY(pass_e)) : "";
    gchar *q_ssid = g_shell_quote(ssid);
    gchar *cmd;
    if (pass && pass[0]) {
        gchar *q_pass = g_shell_quote(pass);
        cmd = g_strdup_printf("sudo -n nmcli dev wifi connect %s password %s 2>/dev/null || nmcli dev wifi connect %s password %s 2>/dev/null || true",
                              q_ssid, q_pass, q_ssid, q_pass);
        g_free(q_pass);
    } else {
        cmd = g_strdup_printf("sudo -n nmcli dev wifi connect %s 2>/dev/null || nmcli dev wifi connect %s 2>/dev/null || true",
                              q_ssid, q_ssid);
    }
    if (sh->cc_wifi_status_lbl) gtk_label_set_text(GTK_LABEL(sh->cc_wifi_status_lbl), "Connecting...");
    hikmah_spawn_detached(cmd);
    g_free(cmd);
    g_free(q_ssid);
    g_timeout_add(1600, cc_delayed_refresh_cb, sh);
}

static void on_wifi_disconnect_exec(GtkWidget *btn, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    const char *ssid = (const char *)g_object_get_data(G_OBJECT(btn), "ssid");
    if (!ssid || !ssid[0]) return;
    gchar *q = g_shell_quote(ssid);
    gchar *cmd = g_strdup_printf("sudo -n nmcli con down id %s 2>/dev/null || nmcli con down id %s 2>/dev/null || true", q, q);
    hikmah_spawn_detached(cmd);
    g_free(cmd); g_free(q);
    g_timeout_add(900, cc_delayed_refresh_cb, sh);
}

static void on_wifi_forget_exec(GtkWidget *btn, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    const char *ssid = (const char *)g_object_get_data(G_OBJECT(btn), "ssid");
    if (!ssid || !ssid[0]) return;
    gchar *q = g_shell_quote(ssid);
    gchar *cmd = g_strdup_printf("sudo -n nmcli con delete id %s 2>/dev/null || nmcli con delete id %s 2>/dev/null || true", q, q);
    hikmah_spawn_detached(cmd);
    g_free(cmd); g_free(q);
    g_timeout_add(900, cc_delayed_refresh_cb, sh);
}

static void on_wifi_row_toggle_expand(GtkWidget *btn, gpointer data) {
    (void)data;
    GtkWidget *drawer = (GtkWidget *)g_object_get_data(G_OBJECT(btn), "drawer");
    if (!drawer) return;
    if (gtk_widget_get_visible(drawer)) gtk_widget_hide(drawer);
    else show_slot_force(drawer);
}

static void cc_populate_wifi_list(HikmahShell *sh) {
    if (!sh->cc_wifi_list) return;
    GList *old = gtk_container_get_children(GTK_CONTAINER(sh->cc_wifi_list));
    for (GList *l = old; l != NULL; l = l->next) gtk_widget_destroy(GTK_WIDGET(l->data));
    g_list_free(old);

    sh->cc_updating_ui = true;
    if (sh->cc_wifi_sw) gtk_switch_set_active(GTK_SWITCH(sh->cc_wifi_sw), sh->wifi_on);
    sh->cc_updating_ui = false;

    if (!sh->wifi_on) {
        if (sh->cc_wifi_status_lbl) gtk_label_set_text(GTK_LABEL(sh->cc_wifi_status_lbl), "Wi-Fi is turned off");
        gtk_widget_show_all(sh->cc_wifi_list);
        return;
    }

    if (sh->cc_wifi_status_lbl) {
        gtk_label_set_text(GTK_LABEL(sh->cc_wifi_status_lbl),
            sh->wifi_connected ? "Live networks (Connected)" : "Scanning available networks...");
    }

    FILE *fp = popen("nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY dev wifi list --rescan auto 2>/dev/null | head -n 20", "r");
    if (!fp) return;

    char seen[24][128];
    int scnt = 0;
    char line[320];
    while (fgets(line, sizeof(line), fp) && scnt < 24) {
        line[strcspn(line, "\r\n")] = 0;
        char *p1 = strchr(line, ':');
        if (!p1) continue;
        *p1 = 0;
        bool in_use = (line[0] == '*');
        char *rest = p1 + 1;
        char *p3 = strrchr(rest, ':');
        if (!p3) continue;
        *p3 = 0;
        char *sec = p3 + 1;
        char *p2 = strrchr(rest, ':');
        if (!p2) continue;
        *p2 = 0;
        char *ssid = rest;
        int sig = atoi(p2 + 1);
        if (!ssid[0]) continue;

        bool dup = false;
        for (int i = 0; i < scnt; i++) if (strcmp(seen[i], ssid) == 0) dup = true;
        if (dup) continue;
        snprintf(seen[scnt++], 128, "%.127s", ssid);

        GtkWidget *item = gtk_box_new(GTK_ORIENTATION_VERTICAL, 4);
        gtk_style_context_add_class(gtk_widget_get_style_context(item), "cc-list-card");

        GtkWidget *hdr_btn = gtk_button_new();
        gtk_button_set_relief(GTK_BUTTON(hdr_btn), GTK_RELIEF_NONE);
        gtk_widget_set_can_focus(hdr_btn, FALSE);
        gtk_style_context_add_class(gtk_widget_get_style_context(hdr_btn), "cc-list-btn");

        GtkWidget *hrow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
        GtkWidget *ic = hikmah_make_icon(wifi_signal_icon_name(sig), 16);
        GtkWidget *col = gtk_box_new(GTK_ORIENTATION_VERTICAL, 1);
        GtkWidget *nl = gtk_label_new(ssid);
        gtk_label_set_xalign(GTK_LABEL(nl), 0.0f);
        gtk_label_set_ellipsize(GTK_LABEL(nl), PANGO_ELLIPSIZE_END);
        gtk_style_context_add_class(gtk_widget_get_style_context(nl), "cc-tile-lbl");
        char sub[96];
        snprintf(sub, sizeof(sub), "%s • %d%% • %s",
                 in_use ? "Connected" : "Available", sig, (sec[0] && strcmp(sec, "--") != 0) ? sec : "Open");
        GtkWidget *sl = gtk_label_new(sub);
        gtk_label_set_xalign(GTK_LABEL(sl), 0.0f);
        gtk_style_context_add_class(gtk_widget_get_style_context(sl), "cc-tile-sub");
        gtk_box_pack_start(GTK_BOX(col), nl, FALSE, FALSE, 0);
        gtk_box_pack_start(GTK_BOX(col), sl, FALSE, FALSE, 0);
        gtk_box_pack_start(GTK_BOX(hrow), ic, FALSE, FALSE, 0);
        gtk_box_pack_start(GTK_BOX(hrow), col, TRUE, TRUE, 0);
        gtk_container_add(GTK_CONTAINER(hdr_btn), hrow);
        gtk_box_pack_start(GTK_BOX(item), hdr_btn, FALSE, FALSE, 0);

        /* Expandable Inline Dropdown Drawer (Password + Connect / Disconnect + Forget) */
        GtkWidget *drawer = gtk_box_new(GTK_ORIENTATION_VERTICAL, 6);
        gtk_widget_set_no_show_all(drawer, TRUE);
        if (in_use) {
            GtkWidget *act = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
            GtkWidget *b_dis = gtk_button_new_with_label("Disconnect");
            GtkWidget *b_fgt = gtk_button_new_with_label("Forget");
            gtk_style_context_add_class(gtk_widget_get_style_context(b_dis), "cc-act-btn");
            gtk_style_context_add_class(gtk_widget_get_style_context(b_fgt), "cc-act-btn");
            g_object_set_data_full(G_OBJECT(b_dis), "ssid", g_strdup(ssid), g_free);
            g_object_set_data_full(G_OBJECT(b_fgt), "ssid", g_strdup(ssid), g_free);
            g_signal_connect(b_dis, "clicked", G_CALLBACK(on_wifi_disconnect_exec), sh);
            g_signal_connect(b_fgt, "clicked", G_CALLBACK(on_wifi_forget_exec), sh);
            gtk_box_pack_start(GTK_BOX(act), b_dis, TRUE, TRUE, 0);
            gtk_box_pack_start(GTK_BOX(act), b_fgt, FALSE, FALSE, 0);
            gtk_box_pack_start(GTK_BOX(drawer), act, FALSE, FALSE, 0);
        } else {
            GtkWidget *pass_e = NULL;
            bool is_secured = (sec[0] && strcmp(sec, "--") != 0);
            if (is_secured) {
                pass_e = gtk_entry_new();
                gtk_entry_set_placeholder_text(GTK_ENTRY(pass_e), "Enter Wi-Fi password...");
                gtk_entry_set_visibility(GTK_ENTRY(pass_e), FALSE);
                gtk_style_context_add_class(gtk_widget_get_style_context(pass_e), "cc-entry");
                gtk_box_pack_start(GTK_BOX(drawer), pass_e, FALSE, FALSE, 0);
            }
            GtkWidget *act = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
            GtkWidget *b_con = gtk_button_new_with_label("Connect");
            GtkWidget *b_fgt = gtk_button_new_with_label("Forget");
            gtk_style_context_add_class(gtk_widget_get_style_context(b_con), "cc-act-btn");
            gtk_style_context_add_class(gtk_widget_get_style_context(b_con), "primary");
            gtk_style_context_add_class(gtk_widget_get_style_context(b_fgt), "cc-act-btn");
            g_object_set_data_full(G_OBJECT(b_con), "ssid", g_strdup(ssid), g_free);
            g_object_set_data(G_OBJECT(b_con), "pass-entry", pass_e);
            g_object_set_data_full(G_OBJECT(b_fgt), "ssid", g_strdup(ssid), g_free);
            g_signal_connect(b_con, "clicked", G_CALLBACK(on_wifi_connect_exec), sh);
            g_signal_connect(b_fgt, "clicked", G_CALLBACK(on_wifi_forget_exec), sh);
            gtk_box_pack_start(GTK_BOX(act), b_con, TRUE, TRUE, 0);
            gtk_box_pack_start(GTK_BOX(act), b_fgt, FALSE, FALSE, 0);
            gtk_box_pack_start(GTK_BOX(drawer), act, FALSE, FALSE, 0);
        }

        g_object_set_data(G_OBJECT(hdr_btn), "drawer", drawer);
        g_signal_connect(hdr_btn, "clicked", G_CALLBACK(on_wifi_row_toggle_expand), sh);
        gtk_box_pack_start(GTK_BOX(item), drawer, FALSE, FALSE, 0);
        gtk_box_pack_start(GTK_BOX(sh->cc_wifi_list), item, FALSE, FALSE, 0);
    }
    pclose(fp);

    if (scnt == 0) {
        GtkWidget *empty = gtk_label_new("No Wi-Fi networks found");
        gtk_style_context_add_class(gtk_widget_get_style_context(empty), "cc-tile-sub");
        gtk_box_pack_start(GTK_BOX(sh->cc_wifi_list), empty, FALSE, FALSE, 12);
    }
    gtk_widget_show_all(sh->cc_wifi_list);
}

static gboolean on_wifi_sub_sw(GtkSwitch *sw, gboolean state, gpointer data) {
    (void)sw;
    HikmahShell *sh = (HikmahShell *)data;
    if (sh->cc_updating_ui) return FALSE;
    toggle_wifi_radio(sh, state != FALSE);
    cc_populate_wifi_list(sh);
    return FALSE;
}

static void on_wifi_refresh_btn(GtkWidget *b, gpointer data) {
    (void)b;
    HikmahShell *sh = (HikmahShell *)data;
    probe_network_and_bt(sh);
    cc_populate_wifi_list(sh);
}

/* ==================== SUB-PAGE 2: BLUETOOTH (SCAN / PAIR / UNPAIR / CONNECT) ==================== */
static void on_bt_dev_action(GtkWidget *btn, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    const char *mac = (const char *)g_object_get_data(G_OBJECT(btn), "bt-mac");
    const char *act = (const char *)g_object_get_data(G_OBJECT(btn), "bt-act");
    if (!mac || !act) return;
    char cmd[192];
    if (strcmp(act, "pair") == 0) {
        snprintf(cmd, sizeof(cmd), "bluetoothctl pair %s && bluetoothctl trust %s && bluetoothctl connect %s", mac, mac, mac);
    } else if (strcmp(act, "unpair") == 0) {
        snprintf(cmd, sizeof(cmd), "bluetoothctl remove %s", mac);
    } else if (strcmp(act, "connect") == 0) {
        snprintf(cmd, sizeof(cmd), "bluetoothctl connect %s", mac);
    } else {
        snprintf(cmd, sizeof(cmd), "bluetoothctl disconnect %s", mac);
    }
    hikmah_spawn_detached(cmd);
    g_timeout_add(1200, cc_delayed_refresh_cb, sh);
}

static void cc_populate_bt_list(HikmahShell *sh) {
    if (!sh->cc_bt_list) return;
    GList *old = gtk_container_get_children(GTK_CONTAINER(sh->cc_bt_list));
    for (GList *l = old; l != NULL; l = l->next) gtk_widget_destroy(GTK_WIDGET(l->data));
    g_list_free(old);

    sh->cc_updating_ui = true;
    if (sh->cc_bt_sw) gtk_switch_set_active(GTK_SWITCH(sh->cc_bt_sw), sh->bt_on);
    sh->cc_updating_ui = false;

    if (!sh->bt_on) {
        if (sh->cc_bt_status_lbl) gtk_label_set_text(GTK_LABEL(sh->cc_bt_status_lbl), "Bluetooth is turned off");
        gtk_widget_show_all(sh->cc_bt_list);
        return;
    }

    if (sh->cc_bt_status_lbl) {
        gtk_label_set_text(GTK_LABEL(sh->cc_bt_status_lbl),
            sh->bt_connected ? "Connected device active" : "Ready — Click Scan to find devices");
    }

    char paired_buf[2048] = "", conn_buf[2048] = "";
    hikmah_run_cmd_capture("bluetoothctl devices Paired 2>/dev/null || true", paired_buf, sizeof(paired_buf));
    hikmah_run_cmd_capture("bluetoothctl devices Connected 2>/dev/null || true", conn_buf, sizeof(conn_buf));

    FILE *fp = popen("bluetoothctl devices 2>/dev/null | head -n 20", "r");
    if (!fp) return;
    int cnt = 0;
    char line[256];
    while (fgets(line, sizeof(line), fp)) {
        line[strcspn(line, "\r\n")] = 0;
        if (strncmp(line, "Device ", 7) != 0) continue;
        char *mac = line + 7;
        char *sp = strchr(mac, ' ');
        if (!sp) continue;
        *sp = 0;
        const char *name = sp + 1;
        bool is_paired = (strstr(paired_buf, mac) != NULL);
        bool is_conn   = (strstr(conn_buf, mac) != NULL);

        GtkWidget *card = gtk_box_new(GTK_ORIENTATION_VERTICAL, 5);
        gtk_style_context_add_class(gtk_widget_get_style_context(card), "cc-list-card");

        GtkWidget *top = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
        GtkWidget *nl = gtk_label_new(name[0] ? name : mac);
        gtk_label_set_xalign(GTK_LABEL(nl), 0.0f);
        gtk_label_set_ellipsize(GTK_LABEL(nl), PANGO_ELLIPSIZE_END);
        gtk_style_context_add_class(gtk_widget_get_style_context(nl), "cc-tile-lbl");
        GtkWidget *st = gtk_label_new(is_conn ? "Connected" : (is_paired ? "Paired" : "Available"));
        gtk_style_context_add_class(gtk_widget_get_style_context(st), "cc-tile-sub");
        gtk_box_pack_start(GTK_BOX(top), nl, TRUE, TRUE, 0);
        gtk_box_pack_end(GTK_BOX(top), st, FALSE, FALSE, 0);
        gtk_box_pack_start(GTK_BOX(card), top, FALSE, FALSE, 0);

        GtkWidget *act = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
        GtkWidget *b1 = gtk_button_new_with_label(is_conn ? "Disconnect" : (is_paired ? "Connect" : "Pair"));
        gtk_style_context_add_class(gtk_widget_get_style_context(b1), "cc-act-btn");
        if (!is_conn) gtk_style_context_add_class(gtk_widget_get_style_context(b1), "primary");
        g_object_set_data_full(G_OBJECT(b1), "bt-mac", g_strdup(mac), g_free);
        g_object_set_data(G_OBJECT(b1), "bt-act", (gpointer)(is_conn ? "disconnect" : (is_paired ? "connect" : "pair")));
        g_signal_connect(b1, "clicked", G_CALLBACK(on_bt_dev_action), sh);
        gtk_box_pack_start(GTK_BOX(act), b1, TRUE, TRUE, 0);

        if (is_paired) {
            GtkWidget *b2 = gtk_button_new_with_label("Unpair");
            gtk_style_context_add_class(gtk_widget_get_style_context(b2), "cc-act-btn");
            g_object_set_data_full(G_OBJECT(b2), "bt-mac", g_strdup(mac), g_free);
            g_object_set_data(G_OBJECT(b2), "bt-act", (gpointer)"unpair");
            g_signal_connect(b2, "clicked", G_CALLBACK(on_bt_dev_action), sh);
            gtk_box_pack_start(GTK_BOX(act), b2, FALSE, FALSE, 0);
        }
        gtk_box_pack_start(GTK_BOX(card), act, FALSE, FALSE, 0);
        gtk_box_pack_start(GTK_BOX(sh->cc_bt_list), card, FALSE, FALSE, 0);
        cnt++;
    }
    pclose(fp);

    if (cnt == 0) {
        GtkWidget *empty = gtk_label_new("No Bluetooth devices found");
        gtk_style_context_add_class(gtk_widget_get_style_context(empty), "cc-tile-sub");
        gtk_box_pack_start(GTK_BOX(sh->cc_bt_list), empty, FALSE, FALSE, 12);
    }
    gtk_widget_show_all(sh->cc_bt_list);
}

static gboolean on_bt_sub_sw(GtkSwitch *sw, gboolean state, gpointer data) {
    (void)sw;
    HikmahShell *sh = (HikmahShell *)data;
    if (sh->cc_updating_ui) return FALSE;
    toggle_bt_radio(sh, state != FALSE);
    cc_populate_bt_list(sh);
    return FALSE;
}

static void on_bt_scan_btn(GtkWidget *b, gpointer data) {
    (void)b;
    HikmahShell *sh = (HikmahShell *)data;
    if (sh->cc_bt_status_lbl) gtk_label_set_text(GTK_LABEL(sh->cc_bt_status_lbl), "Scanning (5s)...");
    hikmah_spawn_detached("bluetoothctl --timeout 5 scan on 2>/dev/null || true");
    g_timeout_add(2500, cc_delayed_refresh_cb, sh);
}

/* ==================== SUB-PAGE 3: WI-FI HOTSPOT ==================== */
static gboolean on_hs_sub_sw(GtkSwitch *sw, gboolean state, gpointer data) {
    (void)sw;
    HikmahShell *sh = (HikmahShell *)data;
    if (sh->cc_updating_ui) return FALSE;
    toggle_hotspot(sh, state != FALSE);
    return FALSE;
}

static void on_hs_save_apply(GtkWidget *b, gpointer data) {
    (void)b;
    HikmahShell *sh = (HikmahShell *)data;
    const char *ssid = gtk_entry_get_text(GTK_ENTRY(sh->cc_hs_ssid_entry));
    const char *pass = gtk_entry_get_text(GTK_ENTRY(sh->cc_hs_pass_entry));
    gchar *sec = gtk_combo_box_text_get_active_text(GTK_COMBO_BOX_TEXT(sh->cc_hs_sec_combo));

    if (ssid && ssid[0]) snprintf(sh->hotspot_ssid, sizeof(sh->hotspot_ssid), "%.63s", ssid);
    if (pass && pass[0]) snprintf(sh->hotspot_pass, sizeof(sh->hotspot_pass), "%.63s", pass);
    if (sec && sec[0])   snprintf(sh->hotspot_sec,  sizeof(sh->hotspot_sec),  "%.31s", sec);
    g_free(sec);

    if (strcasecmp(sh->hotspot_sec, "Open") != 0 && strlen(sh->hotspot_pass) < 8) {
        if (sh->cc_hs_status_lbl) gtk_label_set_text(GTK_LABEL(sh->cc_hs_status_lbl), "Password must be 8+ characters for WPA");
        return;
    }

    hikmah_save_config(sh);
    if (sh->cc_hs_status_lbl) gtk_label_set_text(GTK_LABEL(sh->cc_hs_status_lbl), "Saved & Hotspot applied!");
    toggle_hotspot(sh, true);
    sh->cc_updating_ui = true;
    if (sh->cc_hs_sw) gtk_switch_set_active(GTK_SWITCH(sh->cc_hs_sw), TRUE);
    sh->cc_updating_ui = false;
}

/* ==================== SUB-PAGE 4: POWER MODE (SAVING / NORMAL / POWER) ==================== */
static void cc_refresh_power_cards(HikmahShell *sh) {
    for (int i = 0; i < 3; i++) {
        if (!sh->cc_pwr_cards[i]) continue;
        GtkStyleContext *sc = gtk_widget_get_style_context(sh->cc_pwr_cards[i]);
        if (sh->power_mode == i) gtk_style_context_add_class(sc, "on");
        else gtk_style_context_remove_class(sc, "on");
    }
}

static void on_pwr_card_clicked(GtkWidget *btn, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    int mode = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(btn), "pwr-mode"));
    apply_power_mode_hw(sh, mode);
}

/* ==================== MAIN PAGE: 2-COLUMN AUTO-ARRANGING TILES ==================== */
static void on_tile_wifi_toggle(GtkWidget *b, gpointer d) { (void)b; HikmahShell *sh = d; toggle_wifi_radio(sh, !sh->wifi_on); }
static void on_tile_wifi_open(GtkWidget *b, gpointer d) {
    (void)b; HikmahShell *sh = d;
    cc_populate_wifi_list(sh);
    gtk_stack_set_visible_child_name(GTK_STACK(sh->cc_stack), "wifi");
    cc_fit_window_height(sh);
}
static void on_tile_bt_toggle(GtkWidget *b, gpointer d) { (void)b; HikmahShell *sh = d; toggle_bt_radio(sh, !sh->bt_on); }
static void on_tile_bt_open(GtkWidget *b, gpointer d) {
    (void)b; HikmahShell *sh = d;
    cc_populate_bt_list(sh);
    gtk_stack_set_visible_child_name(GTK_STACK(sh->cc_stack), "bluetooth");
    cc_fit_window_height(sh);
}
static void on_tile_airplane(GtkWidget *b, gpointer d) { (void)b; toggle_airplane((HikmahShell *)d); }
static void on_tile_hs_toggle(GtkWidget *b, gpointer d) { (void)b; HikmahShell *sh = d; toggle_hotspot(sh, !sh->hotspot_on); }
static void on_tile_hs_open(GtkWidget *b, gpointer d) {
    (void)b; HikmahShell *sh = d;
    sh->cc_updating_ui = true;
    if (sh->cc_hs_sw) gtk_switch_set_active(GTK_SWITCH(sh->cc_hs_sw), sh->hotspot_on);
    if (sh->cc_hs_ssid_entry) gtk_entry_set_text(GTK_ENTRY(sh->cc_hs_ssid_entry), sh->hotspot_ssid);
    if (sh->cc_hs_pass_entry) gtk_entry_set_text(GTK_ENTRY(sh->cc_hs_pass_entry), sh->hotspot_pass);
    sh->cc_updating_ui = false;
    gtk_stack_set_visible_child_name(GTK_STACK(sh->cc_stack), "hotspot");
    cc_fit_window_height(sh);
}
static void on_tile_power_open(GtkWidget *b, gpointer d) {
    (void)b; HikmahShell *sh = d;
    cc_refresh_power_cards(sh);
    gtk_stack_set_visible_child_name(GTK_STACK(sh->cc_stack), "power");
    cc_fit_window_height(sh);
}
static void on_tile_location(GtkWidget *b, gpointer d) {
    (void)b; HikmahShell *sh = d;
    sh->location_on = !sh->location_on;
    hikmah_save_config(sh);
    cc_rebuild_tiles(sh);
}
static void on_tile_eye_comfort(GtkWidget *b, gpointer d) {
    (void)b; HikmahShell *sh = d;
    sh->eye_comfort_on = !sh->eye_comfort_on;
    apply_eye_comfort_gamma(sh->eye_comfort_on);
    hikmah_save_config(sh);
    cc_rebuild_tiles(sh);
}
static void on_tile_dnd(GtkWidget *b, gpointer d) {
    (void)b; HikmahShell *sh = d;
    sh->dnd_enabled = !sh->dnd_enabled;
    hikmah_save_config(sh);
    hikmah_sync_dnd_ui(sh);
    cc_rebuild_tiles(sh);
}

static GtkWidget *make_split_tile(HikmahShell *sh, const char *icon_name, const char *title,
                                  const char *sub, bool is_on, GCallback toggle_cb, GCallback open_cb) {
    GtkWidget *box = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
    GtkStyleContext *bsc = gtk_widget_get_style_context(box);
    gtk_style_context_add_class(bsc, "cc-split-tile");
    if (is_on) gtk_style_context_add_class(bsc, "on");

    /* Left 30%: Icon button (Toggles On/Off) */
    GtkWidget *ibtn = gtk_button_new();
    gtk_button_set_relief(GTK_BUTTON(ibtn), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(ibtn, FALSE);
    gtk_widget_set_size_request(ibtn, 42, 46);
    gtk_style_context_add_class(gtk_widget_get_style_context(ibtn), "cc-tile-left");
    gtk_button_set_image(GTK_BUTTON(ibtn), hikmah_make_icon(icon_name, 18));
    g_signal_connect(ibtn, "clicked", toggle_cb, sh);

    /* Right 70%: Label + subtle '>' arrow (Enters Sub-page) */
    GtkWidget *rbtn = gtk_button_new();
    gtk_button_set_relief(GTK_BUTTON(rbtn), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(rbtn, FALSE);
    gtk_widget_set_hexpand(rbtn, TRUE);
    gtk_style_context_add_class(gtk_widget_get_style_context(rbtn), "cc-tile-right");

    GtkWidget *rrow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 4);
    GtkWidget *tcol = gtk_box_new(GTK_ORIENTATION_VERTICAL, 1);
    gtk_widget_set_valign(tcol, GTK_ALIGN_CENTER);
    GtkWidget *tl = gtk_label_new(title);
    gtk_label_set_xalign(GTK_LABEL(tl), 0.0f);
    gtk_label_set_ellipsize(GTK_LABEL(tl), PANGO_ELLIPSIZE_END);
    gtk_style_context_add_class(gtk_widget_get_style_context(tl), "cc-tile-lbl");
    gtk_box_pack_start(GTK_BOX(tcol), tl, FALSE, FALSE, 0);
    if (sub && sub[0]) {
        GtkWidget *sl = gtk_label_new(sub);
        gtk_label_set_xalign(GTK_LABEL(sl), 0.0f);
        gtk_label_set_ellipsize(GTK_LABEL(sl), PANGO_ELLIPSIZE_END);
        gtk_style_context_add_class(gtk_widget_get_style_context(sl), "cc-tile-sub");
        gtk_box_pack_start(GTK_BOX(tcol), sl, FALSE, FALSE, 0);
    }
    GtkWidget *arr = gtk_label_new("›");
    gtk_style_context_add_class(gtk_widget_get_style_context(arr), "cc-tile-arr");
    gtk_box_pack_start(GTK_BOX(rrow), tcol, TRUE, TRUE, 0);
    gtk_box_pack_end(GTK_BOX(rrow), arr, FALSE, FALSE, 2);
    gtk_container_add(GTK_CONTAINER(rbtn), rrow);
    g_signal_connect(rbtn, "clicked", open_cb, sh);

    gtk_box_pack_start(GTK_BOX(box), ibtn, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(box), rbtn, TRUE, TRUE, 0);
    return box;
}

static GtkWidget *make_full_tile(HikmahShell *sh, const char *icon_name, const char *title,
                                 const char *sub, bool is_on, bool has_arrow, GCallback cb) {
    GtkWidget *btn = gtk_button_new();
    gtk_button_set_relief(GTK_BUTTON(btn), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(btn, FALSE);
    gtk_widget_set_size_request(btn, -1, 46);
    gtk_widget_set_hexpand(btn, TRUE);
    GtkStyleContext *sc = gtk_widget_get_style_context(btn);
    gtk_style_context_add_class(sc, "cc-tile");
    if (is_on) gtk_style_context_add_class(sc, "on");

    GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    GtkWidget *ic  = hikmah_make_icon(icon_name, 18);
    GtkWidget *col = gtk_box_new(GTK_ORIENTATION_VERTICAL, 1);
    gtk_widget_set_valign(col, GTK_ALIGN_CENTER);
    GtkWidget *tl = gtk_label_new(title);
    gtk_label_set_xalign(GTK_LABEL(tl), 0.0f);
    gtk_label_set_ellipsize(GTK_LABEL(tl), PANGO_ELLIPSIZE_END);
    gtk_style_context_add_class(gtk_widget_get_style_context(tl), "cc-tile-lbl");
    gtk_box_pack_start(GTK_BOX(col), tl, FALSE, FALSE, 0);
    if (sub && sub[0]) {
        GtkWidget *sl = gtk_label_new(sub);
        gtk_label_set_xalign(GTK_LABEL(sl), 0.0f);
        gtk_label_set_ellipsize(GTK_LABEL(sl), PANGO_ELLIPSIZE_END);
        gtk_style_context_add_class(gtk_widget_get_style_context(sl), "cc-tile-sub");
        gtk_box_pack_start(GTK_BOX(col), sl, FALSE, FALSE, 0);
    }
    gtk_box_pack_start(GTK_BOX(row), ic, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(row), col, TRUE, TRUE, 0);
    if (has_arrow) {
        GtkWidget *arr = gtk_label_new("›");
        gtk_style_context_add_class(gtk_widget_get_style_context(arr), "cc-tile-arr");
        gtk_box_pack_end(GTK_BOX(row), arr, FALSE, FALSE, 2);
    }
    gtk_container_add(GTK_CONTAINER(btn), row);
    g_signal_connect(btn, "clicked", cb, sh);
    return btn;
}

static void cc_rebuild_tiles(HikmahShell *sh) {
    if (!sh->cc_tiles_grid) return;
    GList *old = gtk_container_get_children(GTK_CONTAINER(sh->cc_tiles_grid));
    for (GList *l = old; l != NULL; l = l->next) gtk_widget_destroy(GTK_WIDGET(l->data));
    g_list_free(old);

    GtkWidget *tiles[12];
    int cnt = 0;

    /* 1. Wi-Fi (Flexible — omitted cleanly if no Wi-Fi card) */
    if (sh->has_wifi) {
        const char *wsub = sh->wifi_connected ? (sh->wifi_ssid[0] ? sh->wifi_ssid : "Connected")
                                              : (sh->wifi_on ? "On" : "Off");
        tiles[cnt++] = make_split_tile(sh,
            sh->wifi_connected ? wifi_signal_icon_name(sh->wifi_signal) : "network-wireless-offline-symbolic",
            "Wi-Fi", wsub, sh->wifi_on,
            G_CALLBACK(on_tile_wifi_toggle), G_CALLBACK(on_tile_wifi_open));
    }

    /* 2. Bluetooth (Flexible — omitted cleanly if no Bluetooth adapter) */
    if (sh->has_bt) {
        const char *bsub = sh->bt_connected ? sh->bt_dev_name : (sh->bt_on ? "On" : "Off");
        tiles[cnt++] = make_split_tile(sh, "bluetooth-active-symbolic",
            "Bluetooth", bsub, sh->bt_on,
            G_CALLBACK(on_tile_bt_toggle), G_CALLBACK(on_tile_bt_open));
    }

    /* 3. Airplane Mode (ALWAYS visible — auto-promotes to top-left on PC!) */
    tiles[cnt++] = make_full_tile(sh, cc_pick_icon("airplane-mode-symbolic", "network-offline-symbolic", "action-unavailable-symbolic"),
        "Airplane Mode", sh->airplane_on ? "On" : "Off", sh->airplane_on, false,
        G_CALLBACK(on_tile_airplane));

    /* 4. Wi-Fi Hotspot (Flexible — auto-removed if no Wi-Fi card) */
    if (sh->has_wifi) {
        tiles[cnt++] = make_split_tile(sh, cc_pick_icon("network-wireless-hotspot-symbolic", "network-wireless-signal-excellent-symbolic", "network-wireless-symbolic"),
            "Hotspot", sh->hotspot_on ? sh->hotspot_ssid : "Off", sh->hotspot_on,
            G_CALLBACK(on_tile_hs_toggle), G_CALLBACK(on_tile_hs_open));
    }

    /* 5. Power Mode (ALWAYS visible — opens 3-mode selector, NOT a toggle!) */
    const char *pm_lbl = (sh->power_mode == 0) ? "Power Saving" : (sh->power_mode == 2 ? "Power Mode" : "Normal");
    tiles[cnt++] = make_full_tile(sh, cc_pick_icon("power-profile-balanced-symbolic", "preferences-system-power-symbolic", "utilities-system-monitor-symbolic"),
        "Power Mode", pm_lbl, (sh->power_mode != 1), true,
        G_CALLBACK(on_tile_power_open));

    /* 6. Location (Flexible — only if location hardware exists) */
    if (sh->has_location) {
        tiles[cnt++] = make_full_tile(sh, "find-location-symbolic",
            "Location", sh->location_on ? "On" : "Off", sh->location_on, false,
            G_CALLBACK(on_tile_location));
    }

    /* 7. Eye Comfort (ALWAYS visible — blue light warm filter) */
    tiles[cnt++] = make_full_tile(sh, cc_pick_icon("night-light-symbolic", "weather-clear-night-symbolic", "display-brightness-symbolic"),
        "Eye Comfort", sh->eye_comfort_on ? "On" : "Off", sh->eye_comfort_on, false,
        G_CALLBACK(on_tile_eye_comfort));

    /* 8. Do Not Disturb (ALWAYS visible — live-synced with Notification Center) */
    tiles[cnt++] = make_full_tile(sh, cc_pick_icon("notifications-disabled-symbolic", "action-unavailable-symbolic", "audio-volume-muted-symbolic"),
        "Do Not Disturb", sh->dnd_enabled ? "On" : "Off", sh->dnd_enabled, false,
        G_CALLBACK(on_tile_dnd));

    for (int i = 0; i < cnt; i++) {
        gtk_grid_attach(GTK_GRID(sh->cc_tiles_grid), tiles[i], i % 2, i / 2, 1, 1);
    }
    gtk_widget_show_all(sh->cc_tiles_grid);
    if (sh->cc_win && gtk_widget_get_visible(sh->cc_win)) {
        const char *cur = gtk_stack_get_visible_child_name(GTK_STACK(sh->cc_stack));
        if (cur && strcmp(cur, "main") == 0) cc_fit_window_height(sh);
    }
}

/* ==================== SLIDERS & FOOTER HANDLERS ==================== */
static void on_vol_scale_changed(GtkRange *range, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    if (sh->cc_updating_ui) return;
    int v = (int)(gtk_range_get_value(range) + 0.5);
    if (v < 0) v = 0;
    if (v > 100) v = 100;
    sh->volume_pct = v;
    if (v > 0) sh->volume_muted = false;

    if (sh->has_alsa) {
        char cmd[128];
        snprintf(cmd, sizeof(cmd),
            "amixer -q sset Master %d%% unmute 2>/dev/null || amixer -q sset PCM %d%% unmute 2>/dev/null || true", v, v);
        hikmah_spawn_detached(cmd);
    }
    cc_update_sliders_and_footer(sh);
    cc_update_pill_ui(sh);
}

static void on_vol_mute_clicked(GtkWidget *b, gpointer data) {
    (void)b;
    HikmahShell *sh = (HikmahShell *)data;
    sh->volume_muted = !sh->volume_muted;
    if (sh->has_alsa) {
        hikmah_spawn_detached(sh->volume_muted
            ? "amixer -q sset Master mute 2>/dev/null || true"
            : "amixer -q sset Master unmute 2>/dev/null || true");
    }
    cc_update_sliders_and_footer(sh);
    cc_update_pill_ui(sh);
}

static void on_bright_scale_changed(GtkRange *range, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    if (sh->cc_updating_ui || !sh->has_brightness) return;
    int v = (int)(gtk_range_get_value(range) + 0.5);
    if (v < 5) v = 5;
    if (v > 100) v = 100;
    sh->brightness_pct = v;
    char cmd[128];
    snprintf(cmd, sizeof(cmd), "sudo -n brightnessctl -q set %d%% 2>/dev/null || brightnessctl -q set %d%% 2>/dev/null || true", v, v);
    hikmah_spawn_detached(cmd);
    char pbuf[16];
    snprintf(pbuf, sizeof(pbuf), "%d%%", v);
    if (sh->cc_bright_pct_lbl) gtk_label_set_text(GTK_LABEL(sh->cc_bright_pct_lbl), pbuf);
}

static void on_cc_pwr_menu_deactivate(GtkWidget *menu, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    sh->cc_ctx_open = false;
    hikmah_destroy_menu_deferred(menu);
    if (sh->cc_win && gtk_widget_get_visible(sh->cc_win)) {
        gtk_window_present_with_time(GTK_WINDOW(sh->cc_win), GDK_CURRENT_TIME);
    }
}

static void on_cc_pwr_exec(GtkWidget *mi, gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    const char *act = (const char *)g_object_get_data(G_OBJECT(mi), "pwr-act");
    hikmah_cc_hide(sh);
    if (!act) return;
    char cmd[128];
    snprintf(cmd, sizeof(cmd), "/usr/bin/hikmah-power %s", act);
    hikmah_spawn_detached(cmd);
}

static void on_cc_footer_power_clicked(GtkWidget *btn, gpointer data) {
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
        g_signal_connect(mi, "activate", G_CALLBACK(on_cc_pwr_exec), sh);
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), mi);
    }
    sh->cc_ctx_open = true;
    g_signal_connect(menu, "deactivate", G_CALLBACK(on_cc_pwr_menu_deactivate), sh);
    gtk_widget_show_all(menu);
    gtk_menu_popup_at_widget(GTK_MENU(menu), btn, GDK_GRAVITY_NORTH_WEST, GDK_GRAVITY_SOUTH_WEST, NULL);
}

static void on_cc_footer_settings_clicked(GtkWidget *btn, gpointer data) {
    (void)btn;
    HikmahShell *sh = (HikmahShell *)data;
    hikmah_cc_hide(sh);
    hikmah_open_taskbar_settings(sh);
}

static void cc_update_sliders_and_footer(HikmahShell *sh) {
    sh->cc_updating_ui = true;

    /* Brightness row (Flexible: hidden completely if unsupported) */
    if (sh->cc_bright_row) {
        if (sh->has_brightness) {
            gtk_range_set_value(GTK_RANGE(sh->cc_bright_scale), (gdouble)sh->brightness_pct);
            char bbuf[16];
            snprintf(bbuf, sizeof(bbuf), "%d%%", sh->brightness_pct);
            gtk_label_set_text(GTK_LABEL(sh->cc_bright_pct_lbl), bbuf);
            show_slot_force(sh->cc_bright_row);
        } else {
            gtk_widget_hide(sh->cc_bright_row);
        }
    }

    /* Volume row (ALWAYS visible) */
    if (sh->cc_vol_scale) {
        gtk_range_set_value(GTK_RANGE(sh->cc_vol_scale), (gdouble)sh->volume_pct);
        gtk_image_set_from_icon_name(GTK_IMAGE(sh->cc_vol_img),
            volume_icon_name(sh->volume_pct, sh->volume_muted), GTK_ICON_SIZE_MENU);
        char vbuf[16];
        if (sh->volume_muted) snprintf(vbuf, sizeof(vbuf), "Mute");
        else snprintf(vbuf, sizeof(vbuf), "%d%%", sh->volume_pct);
        gtk_label_set_text(GTK_LABEL(sh->cc_vol_pct_lbl), vbuf);
    }

    /* Footer Left: Battery (if laptop) + Power button */
    if (sh->cc_foot_bat_box) {
        if (sh->has_battery) {
            char bbuf[24];
            snprintf(bbuf, sizeof(bbuf), "%d%%", sh->bat_pct);
            gtk_image_set_from_icon_name(GTK_IMAGE(sh->cc_foot_bat_img),
                battery_icon_name(sh->bat_pct, sh->bat_charging), GTK_ICON_SIZE_MENU);
            gtk_label_set_text(GTK_LABEL(sh->cc_foot_bat_lbl), bbuf);
            show_slot_force(sh->cc_foot_bat_box);
        } else {
            gtk_widget_hide(sh->cc_foot_bat_box);
        }
    }

    sh->cc_updating_ui = false;
}

/* ==================== SUB-PAGE BUILDERS ==================== */
static GtkWidget *make_sub_header(HikmahShell *sh, const char *title, GtkWidget **out_switch, GCallback sw_cb) {
    GtkWidget *bar = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    GtkWidget *back = gtk_button_new_with_label("◂");
    gtk_button_set_relief(GTK_BUTTON(back), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(back, FALSE);
    gtk_style_context_add_class(gtk_widget_get_style_context(back), "cc-icon-btn");
    g_signal_connect(back, "clicked", G_CALLBACK(on_cc_back_clicked), sh);

    GtkWidget *lbl = gtk_label_new(title);
    gtk_label_set_xalign(GTK_LABEL(lbl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(lbl), "cc-sub-title");

    gtk_box_pack_start(GTK_BOX(bar), back, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(bar), lbl, TRUE, TRUE, 0);

    if (out_switch) {
        GtkWidget *sw = gtk_switch_new();
        gtk_widget_set_valign(sw, GTK_ALIGN_CENTER);
        if (sw_cb) g_signal_connect(sw, "state-set", sw_cb, sh);
        gtk_box_pack_end(GTK_BOX(bar), sw, FALSE, FALSE, 0);
        *out_switch = sw;
    }
    return bar;
}

static GtkWidget *build_wifi_subpage(HikmahShell *sh) {
    GtkWidget *pg = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
    gtk_box_pack_start(GTK_BOX(pg), make_sub_header(sh, "Wi-Fi", &sh->cc_wifi_sw, G_CALLBACK(on_wifi_sub_sw)), FALSE, FALSE, 0);

    GtkWidget *srow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
    sh->cc_wifi_status_lbl = gtk_label_new("Networks");
    gtk_label_set_xalign(GTK_LABEL(sh->cc_wifi_status_lbl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->cc_wifi_status_lbl), "cc-tile-sub");
    GtkWidget *rbtn = gtk_button_new_with_label("Scan");
    gtk_style_context_add_class(gtk_widget_get_style_context(rbtn), "cc-act-btn");
    g_signal_connect(rbtn, "clicked", G_CALLBACK(on_wifi_refresh_btn), sh);
    gtk_box_pack_start(GTK_BOX(srow), sh->cc_wifi_status_lbl, TRUE, TRUE, 0);
    gtk_box_pack_end(GTK_BOX(srow), rbtn, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(pg), srow, FALSE, FALSE, 0);

    GtkWidget *sc = gtk_scrolled_window_new(NULL, NULL);
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(sc), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);
    gtk_widget_set_size_request(sc, -1, 220);
    sh->cc_wifi_list = gtk_box_new(GTK_ORIENTATION_VERTICAL, 4);
    gtk_container_add(GTK_CONTAINER(sc), sh->cc_wifi_list);
    gtk_box_pack_start(GTK_BOX(pg), sc, TRUE, TRUE, 0);
    return pg;
}

static GtkWidget *build_bt_subpage(HikmahShell *sh) {
    GtkWidget *pg = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
    gtk_box_pack_start(GTK_BOX(pg), make_sub_header(sh, "Bluetooth", &sh->cc_bt_sw, G_CALLBACK(on_bt_sub_sw)), FALSE, FALSE, 0);

    GtkWidget *srow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
    sh->cc_bt_status_lbl = gtk_label_new("Devices");
    gtk_label_set_xalign(GTK_LABEL(sh->cc_bt_status_lbl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->cc_bt_status_lbl), "cc-tile-sub");
    GtkWidget *sbtn = gtk_button_new_with_label("Scan");
    gtk_style_context_add_class(gtk_widget_get_style_context(sbtn), "cc-act-btn");
    g_signal_connect(sbtn, "clicked", G_CALLBACK(on_bt_scan_btn), sh);
    gtk_box_pack_start(GTK_BOX(srow), sh->cc_bt_status_lbl, TRUE, TRUE, 0);
    gtk_box_pack_end(GTK_BOX(srow), sbtn, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(pg), srow, FALSE, FALSE, 0);

    GtkWidget *sc = gtk_scrolled_window_new(NULL, NULL);
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(sc), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);
    gtk_widget_set_size_request(sc, -1, 220);
    sh->cc_bt_list = gtk_box_new(GTK_ORIENTATION_VERTICAL, 4);
    gtk_container_add(GTK_CONTAINER(sc), sh->cc_bt_list);
    gtk_box_pack_start(GTK_BOX(pg), sc, TRUE, TRUE, 0);
    return pg;
}

static GtkWidget *build_hotspot_subpage(HikmahShell *sh) {
    GtkWidget *pg = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
    gtk_box_pack_start(GTK_BOX(pg), make_sub_header(sh, "Wi-Fi Hotspot", &sh->cc_hs_sw, G_CALLBACK(on_hs_sub_sw)), FALSE, FALSE, 0);

    GtkWidget *l1 = gtk_label_new("Network Name (SSID)");
    gtk_label_set_xalign(GTK_LABEL(l1), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(l1), "cc-tile-sub");
    sh->cc_hs_ssid_entry = gtk_entry_new();
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->cc_hs_ssid_entry), "cc-entry");
    gtk_entry_set_text(GTK_ENTRY(sh->cc_hs_ssid_entry), sh->hotspot_ssid);

    GtkWidget *l2 = gtk_label_new("Password (8+ characters)");
    gtk_label_set_xalign(GTK_LABEL(l2), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(l2), "cc-tile-sub");
    sh->cc_hs_pass_entry = gtk_entry_new();
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->cc_hs_pass_entry), "cc-entry");
    gtk_entry_set_text(GTK_ENTRY(sh->cc_hs_pass_entry), sh->hotspot_pass);

    GtkWidget *l3 = gtk_label_new("Security");
    gtk_label_set_xalign(GTK_LABEL(l3), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(l3), "cc-tile-sub");
    sh->cc_hs_sec_combo = gtk_combo_box_text_new();
    gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(sh->cc_hs_sec_combo), "WPA2-PSK");
    gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(sh->cc_hs_sec_combo), "WPA3-SAE");
    gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(sh->cc_hs_sec_combo), "Open");
    gtk_combo_box_set_active(GTK_COMBO_BOX(sh->cc_hs_sec_combo), 0);

    sh->cc_hs_status_lbl = gtk_label_new("");
    gtk_label_set_xalign(GTK_LABEL(sh->cc_hs_status_lbl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->cc_hs_status_lbl), "cc-tile-sub");

    GtkWidget *abtn = gtk_button_new_with_label("Save & Start Hotspot");
    gtk_style_context_add_class(gtk_widget_get_style_context(abtn), "cc-act-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(abtn), "primary");
    g_signal_connect(abtn, "clicked", G_CALLBACK(on_hs_save_apply), sh);

    gtk_box_pack_start(GTK_BOX(pg), l1, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(pg), sh->cc_hs_ssid_entry, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(pg), l2, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(pg), sh->cc_hs_pass_entry, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(pg), l3, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(pg), sh->cc_hs_sec_combo, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(pg), sh->cc_hs_status_lbl, FALSE, FALSE, 0);
    gtk_box_pack_end(GTK_BOX(pg), abtn, FALSE, FALSE, 2);
    return pg;
}

static GtkWidget *build_power_subpage(HikmahShell *sh) {
    GtkWidget *pg = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
    gtk_box_pack_start(GTK_BOX(pg), make_sub_header(sh, "Power Mode", NULL, NULL), FALSE, FALSE, 0);

    const char *modes[3][3] = {
        { "battery-low-symbolic",               "Power Saving", "Reduce CPU frequency to extend battery life" },
        { cc_pick_icon("power-profile-balanced-symbolic", "preferences-system-power-symbolic", "utilities-system-monitor-symbolic"),    "Normal",       "Balanced performance and power efficiency"   },
        { cc_pick_icon("power-profile-performance-symbolic", "battery-full-charged-symbolic", "weather-clear-symbolic"), "Power Mode",   "Maximum CPU clock and responsiveness"        }
    };
    for (int i = 0; i < 3; i++) {
        GtkWidget *btn = gtk_button_new();
        gtk_button_set_relief(GTK_BUTTON(btn), GTK_RELIEF_NONE);
        gtk_widget_set_can_focus(btn, FALSE);
        gtk_style_context_add_class(gtk_widget_get_style_context(btn), "cc-tile");

        GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
        GtkWidget *ic  = hikmah_make_icon(modes[i][0], 20);
        GtkWidget *col = gtk_box_new(GTK_ORIENTATION_VERTICAL, 2);
        GtkWidget *tl  = gtk_label_new(modes[i][1]);
        gtk_label_set_xalign(GTK_LABEL(tl), 0.0f);
        gtk_style_context_add_class(gtk_widget_get_style_context(tl), "cc-tile-lbl");
        GtkWidget *sl  = gtk_label_new(modes[i][2]);
        gtk_label_set_xalign(GTK_LABEL(sl), 0.0f);
        gtk_label_set_line_wrap(GTK_LABEL(sl), TRUE);
        gtk_style_context_add_class(gtk_widget_get_style_context(sl), "cc-tile-sub");
        gtk_box_pack_start(GTK_BOX(col), tl, FALSE, FALSE, 0);
        gtk_box_pack_start(GTK_BOX(col), sl, FALSE, FALSE, 0);
        gtk_box_pack_start(GTK_BOX(row), ic, FALSE, FALSE, 0);
        gtk_box_pack_start(GTK_BOX(row), col, TRUE, TRUE, 0);
        gtk_container_add(GTK_CONTAINER(btn), row);

        g_object_set_data(G_OBJECT(btn), "pwr-mode", GINT_TO_POINTER(i));
        g_signal_connect(btn, "clicked", G_CALLBACK(on_pwr_card_clicked), sh);
        sh->cc_pwr_cards[i] = btn;
        gtk_box_pack_start(GTK_BOX(pg), btn, FALSE, FALSE, 0);
    }
    return pg;
}

/* ==================== INIT, PERIODIC POLL & TOGGLE ==================== */
static gboolean cc_periodic_poll_cb(gpointer data) {
    HikmahShell *sh = (HikmahShell *)data;
    cc_probe_all(sh);
    cc_update_pill_ui(sh);
    if (sh->cc_win && gtk_widget_get_visible(sh->cc_win)) {
        cc_update_sliders_and_footer(sh);
        const char *cur = gtk_stack_get_visible_child_name(GTK_STACK(sh->cc_stack));
        if (cur && strcmp(cur, "main") == 0) cc_rebuild_tiles(sh);
    }
    return G_SOURCE_CONTINUE;
}

void hikmah_cc_refresh_all(HikmahShell *sh) {
    cc_probe_all(sh);
    cc_update_pill_ui(sh);
    cc_update_sliders_and_footer(sh);
    cc_rebuild_tiles(sh);
    if (sh->cc_win && gtk_widget_get_visible(sh->cc_win)) {
        const char *cur = gtk_stack_get_visible_child_name(GTK_STACK(sh->cc_stack));
        if (cur && strcmp(cur, "wifi") == 0) cc_populate_wifi_list(sh);
        else if (cur && strcmp(cur, "bluetooth") == 0) cc_populate_bt_list(sh);
    }
}

void hikmah_cc_init(HikmahShell *sh) {
    sh->cc_win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_widget_set_name(sh->cc_win, "hikmah-cc-win");
    gtk_window_set_decorated(GTK_WINDOW(sh->cc_win), FALSE);
    gtk_window_set_type_hint(GTK_WINDOW(sh->cc_win), GDK_WINDOW_TYPE_HINT_NORMAL);
    gtk_window_set_gravity(GTK_WINDOW(sh->cc_win), GDK_GRAVITY_NORTH_WEST);
    gtk_window_set_skip_taskbar_hint(GTK_WINDOW(sh->cc_win), TRUE);
    gtk_window_set_skip_pager_hint(GTK_WINDOW(sh->cc_win), TRUE);
    gtk_window_set_keep_above(GTK_WINDOW(sh->cc_win), TRUE);
    gtk_window_set_resizable(GTK_WINDOW(sh->cc_win), FALSE);
    gtk_window_stick(GTK_WINDOW(sh->cc_win));

    g_signal_connect(sh->cc_win, "notify::is-active", G_CALLBACK(on_cc_notify_is_active), sh);
    g_signal_connect(sh->cc_win, "key-press-event",   G_CALLBACK(on_cc_key), sh);
    g_signal_connect(sh->cc_win, "size-allocate",     G_CALLBACK(on_cc_size_allocate), sh);

    GtkWidget *root = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    gtk_container_set_border_width(GTK_CONTAINER(root), 10);
    gtk_container_add(GTK_CONTAINER(sh->cc_win), root);

    /* Stack: Main Control Center + Sub-pages (Instant switch, zero heavy animation!) */
    /* Custom Above-Taskbar Ghost Tooltip Popup (never clipped below taskbar!) */
    sh->cc_tip_win = gtk_window_new(GTK_WINDOW_POPUP);
    gtk_widget_set_name(sh->cc_tip_win, "hikmah-ghost-tip");
    gtk_window_set_decorated(GTK_WINDOW(sh->cc_tip_win), FALSE);
    gtk_window_set_skip_taskbar_hint(GTK_WINDOW(sh->cc_tip_win), TRUE);
    gtk_window_set_skip_pager_hint(GTK_WINDOW(sh->cc_tip_win), TRUE);
    gtk_window_set_keep_above(GTK_WINDOW(sh->cc_tip_win), TRUE);
    sh->cc_tip_lbl = gtk_label_new("");
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->cc_tip_lbl), "ghost-tip-lbl");
    gtk_container_add(GTK_CONTAINER(sh->cc_tip_win), sh->cc_tip_lbl);

    sh->cc_stack = gtk_stack_new();
    gtk_stack_set_transition_type(GTK_STACK(sh->cc_stack), GTK_STACK_TRANSITION_TYPE_NONE);
    /* CRITICAL: vhomogeneous=FALSE eliminates the empty bottom gap! Window shrinks/grows
       tightly to fit active page and anchors flush bottom-to-top above the taskbar. */
    gtk_stack_set_vhomogeneous(GTK_STACK(sh->cc_stack), FALSE);
    gtk_box_pack_start(GTK_BOX(root), sh->cc_stack, FALSE, FALSE, 0);

    /* ---- MAIN PAGE ---- */
    GtkWidget *main_pg = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);

    /* Section A: 2-Column Auto-Arranging Tiles */
    sh->cc_tiles_grid = gtk_grid_new();
    gtk_grid_set_row_spacing(GTK_GRID(sh->cc_tiles_grid), 6);
    gtk_grid_set_column_spacing(GTK_GRID(sh->cc_tiles_grid), 6);
    gtk_grid_set_column_homogeneous(GTK_GRID(sh->cc_tiles_grid), TRUE);
    gtk_box_pack_start(GTK_BOX(main_pg), sh->cc_tiles_grid, FALSE, FALSE, 0);

    /* Section B: Sliders (Brightness TOP if supported + Volume BOTTOM always) */
    GtkWidget *sl_box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 6);
    gtk_style_context_add_class(gtk_widget_get_style_context(sl_box), "cc-sliders-box");

    /* Brightness row (Flexible) */
    sh->cc_bright_row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    gtk_widget_set_no_show_all(sh->cc_bright_row, TRUE);
    GtkWidget *bic = hikmah_make_icon("display-brightness-symbolic", 16);
    sh->cc_bright_scale = gtk_scale_new_with_range(GTK_ORIENTATION_HORIZONTAL, 5.0, 100.0, 1.0);
    gtk_scale_set_draw_value(GTK_SCALE(sh->cc_bright_scale), FALSE);
    gtk_widget_set_hexpand(sh->cc_bright_scale, TRUE);
    g_signal_connect(sh->cc_bright_scale, "value-changed", G_CALLBACK(on_bright_scale_changed), sh);
    sh->cc_bright_pct_lbl = gtk_label_new("100%");
    gtk_widget_set_size_request(sh->cc_bright_pct_lbl, 34, -1);
    gtk_label_set_xalign(GTK_LABEL(sh->cc_bright_pct_lbl), 1.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->cc_bright_pct_lbl), "cc-tile-sub");
    gtk_box_pack_start(GTK_BOX(sh->cc_bright_row), bic, FALSE, FALSE, 4);
    gtk_box_pack_start(GTK_BOX(sh->cc_bright_row), sh->cc_bright_scale, TRUE, TRUE, 0);
    gtk_box_pack_end(GTK_BOX(sh->cc_bright_row), sh->cc_bright_pct_lbl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(sl_box), sh->cc_bright_row, FALSE, FALSE, 0);

    /* Volume row (Always visible + clickable icon to Mute/Unmute) */
    GtkWidget *vrow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
    sh->cc_vol_icon_btn = gtk_button_new();
    gtk_button_set_relief(GTK_BUTTON(sh->cc_vol_icon_btn), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(sh->cc_vol_icon_btn, FALSE);
    gtk_widget_set_tooltip_text(sh->cc_vol_icon_btn, "Mute / Unmute");
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->cc_vol_icon_btn), "cc-icon-btn");
    sh->cc_vol_img = gtk_image_new_from_icon_name("audio-volume-high-symbolic", GTK_ICON_SIZE_MENU);
    gtk_image_set_pixel_size(GTK_IMAGE(sh->cc_vol_img), 16);
    gtk_button_set_image(GTK_BUTTON(sh->cc_vol_icon_btn), sh->cc_vol_img);
    g_signal_connect(sh->cc_vol_icon_btn, "clicked", G_CALLBACK(on_vol_mute_clicked), sh);

    sh->cc_vol_scale = gtk_scale_new_with_range(GTK_ORIENTATION_HORIZONTAL, 0.0, 100.0, 1.0);
    gtk_scale_set_draw_value(GTK_SCALE(sh->cc_vol_scale), FALSE);
    gtk_widget_set_hexpand(sh->cc_vol_scale, TRUE);
    g_signal_connect(sh->cc_vol_scale, "value-changed", G_CALLBACK(on_vol_scale_changed), sh);

    sh->cc_vol_pct_lbl = gtk_label_new("70%");
    gtk_widget_set_size_request(sh->cc_vol_pct_lbl, 34, -1);
    gtk_label_set_xalign(GTK_LABEL(sh->cc_vol_pct_lbl), 1.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->cc_vol_pct_lbl), "cc-tile-sub");

    gtk_box_pack_start(GTK_BOX(vrow), sh->cc_vol_icon_btn, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(vrow), sh->cc_vol_scale, TRUE, TRUE, 0);
    gtk_box_pack_end(GTK_BOX(vrow), sh->cc_vol_pct_lbl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(sl_box), vrow, FALSE, FALSE, 0);

    gtk_box_pack_start(GTK_BOX(main_pg), sl_box, FALSE, FALSE, 0);

    gtk_stack_add_named(GTK_STACK(sh->cc_stack), main_pg,                  "main");
    gtk_stack_add_named(GTK_STACK(sh->cc_stack), build_wifi_subpage(sh),   "wifi");
    gtk_stack_add_named(GTK_STACK(sh->cc_stack), build_bt_subpage(sh),     "bluetooth");
    gtk_stack_add_named(GTK_STACK(sh->cc_stack), build_hotspot_subpage(sh),"hotspot");
    gtk_stack_add_named(GTK_STACK(sh->cc_stack), build_power_subpage(sh),  "power");

    /* Section C: Thin Horizontal Divider + Footer Bar (Battery + Power ... Settings) */
    GtkWidget *fsep = gtk_separator_new(GTK_ORIENTATION_HORIZONTAL);
    gtk_style_context_add_class(gtk_widget_get_style_context(fsep), "cc-sep");
    gtk_box_pack_start(GTK_BOX(root), fsep, FALSE, FALSE, 5);

    GtkWidget *foot = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);

    /* Laptop Battery Info (Hidden on Desktop PC) */
    sh->cc_foot_bat_box = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 5);
    gtk_widget_set_no_show_all(sh->cc_foot_bat_box, TRUE);
    sh->cc_foot_bat_img = gtk_image_new_from_icon_name("battery-good-symbolic", GTK_ICON_SIZE_MENU);
    gtk_image_set_pixel_size(GTK_IMAGE(sh->cc_foot_bat_img), 16);
    sh->cc_foot_bat_lbl = gtk_label_new("100%");
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->cc_foot_bat_lbl), "cc-foot-lbl");
    gtk_box_pack_start(GTK_BOX(sh->cc_foot_bat_box), sh->cc_foot_bat_img, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(sh->cc_foot_bat_box), sh->cc_foot_bat_lbl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(foot), sh->cc_foot_bat_box, FALSE, FALSE, 2);

    /* Power Menu Button (Bottom-Left on PC, next to Battery on Laptop!) */
    sh->cc_foot_pwr_btn = gtk_button_new();
    gtk_button_set_relief(GTK_BUTTON(sh->cc_foot_pwr_btn), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(sh->cc_foot_pwr_btn, FALSE);
    gtk_widget_set_tooltip_text(sh->cc_foot_pwr_btn, "Power");
    gtk_style_context_add_class(gtk_widget_get_style_context(sh->cc_foot_pwr_btn), "cc-icon-btn");
    gtk_button_set_image(GTK_BUTTON(sh->cc_foot_pwr_btn), hikmah_make_icon("system-shutdown-symbolic", 16));
    g_signal_connect(sh->cc_foot_pwr_btn, "clicked", G_CALLBACK(on_cc_footer_power_clicked), sh);
    gtk_box_pack_start(GTK_BOX(foot), sh->cc_foot_pwr_btn, FALSE, FALSE, 0);

    /* Settings Button (Bottom-Right -> opens Taskbar Settings until full Settings app is built) */
    GtkWidget *set_btn = gtk_button_new();
    gtk_button_set_relief(GTK_BUTTON(set_btn), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(set_btn, FALSE);
    gtk_widget_set_tooltip_text(set_btn, "Taskbar & Theme Settings");
    gtk_style_context_add_class(gtk_widget_get_style_context(set_btn), "cc-icon-btn");
    gtk_button_set_image(GTK_BUTTON(set_btn), hikmah_make_icon("emblem-system-symbolic", 16));
    g_signal_connect(set_btn, "clicked", G_CALLBACK(on_cc_footer_settings_clicked), sh);
    gtk_box_pack_end(GTK_BOX(foot), set_btn, FALSE, FALSE, 0);

    gtk_box_pack_end(GTK_BOX(root), foot, FALSE, FALSE, 0);

    /* Initial live hardware probe + 3-second polling */
    cc_probe_all(sh);
    if (sh->eye_comfort_on) apply_eye_comfort_gamma(true);
    cc_update_pill_ui(sh);
    cc_update_sliders_and_footer(sh);
    cc_rebuild_tiles(sh);
    g_timeout_add_seconds(3, cc_periodic_poll_cb, sh);
}

void hikmah_cc_toggle(HikmahShell *sh) {
    if (gtk_widget_get_visible(sh->cc_win)) {
        hikmah_cc_hide(sh);
        return;
    }
    if ((g_get_monotonic_time() - sh->last_cc_close_us) < 220000) return;

    hikmah_hide_popups_except(sh, "cc");
    sh->cc_opened_us = g_get_monotonic_time();
    sh->cc_last_w = 0;
    sh->cc_last_h = 0;

    cc_probe_all(sh);
    cc_update_pill_ui(sh);
    cc_rebuild_tiles(sh);
    cc_update_sliders_and_footer(sh);
    gtk_stack_set_visible_child_name(GTK_STACK(sh->cc_stack), "main");

    int cw = 336;
    gtk_widget_set_size_request(sh->cc_win, cw, -1);
    gtk_window_resize(GTK_WINDOW(sh->cc_win), cw, 1);
    gtk_widget_show_all(sh->cc_win);
    /* Re-apply flexible visibility (no_show_all children) */
    cc_update_sliders_and_footer(sh);

    int aw = cw, ah = 300;
    gtk_window_get_size(GTK_WINDOW(sh->cc_win), &aw, &ah);
    place_cc_flush(sh, aw, ah);
    g_idle_add(cc_post_show_idle, sh);
    gtk_window_present_with_time(GTK_WINDOW(sh->cc_win), GDK_CURRENT_TIME);
    if (sh->cc_pill_ev) gtk_style_context_add_class(gtk_widget_get_style_context(sh->cc_pill_ev), "active");
}
CC_EOF

# ---- 2. Compile hikmah-taskbar v2.7.0 inside Bookworm Chroot ----
echo "[2/6] Bookworm chroot mein hikmah-taskbar v${DEB_VER} compile kar raha hoon..."

sudo rm -rf "$ROOTFS_DIR/tmp/taskbar-build"
sudo mkdir -p "$ROOTFS_DIR/tmp/taskbar-build"
sudo cp -f "$SRC_DIR/Makefile" "$SRC_DIR/hikmah-taskbar.h" \
           "$SRC_DIR/hikmah-taskbar.c" "$SRC_DIR/hikmah-startmenu.c" \
           "$SRC_DIR/hikmah-controlcenter.c" \
           "$ROOTFS_DIR/tmp/taskbar-build/"

sudo mount --bind /dev "$ROOTFS_DIR/dev"
sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
sudo mount --bind /proc "$ROOTFS_DIR/proc"
sudo mount --bind /sys "$ROOTFS_DIR/sys"

sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CHROOT_V270_EOF'
export LANG=C.UTF-8
cd /tmp/taskbar-build
make clean >/dev/null
make
install -m 755 hikmah-taskbar /usr/bin/hikmah-taskbar
echo "  [OK] Compiled /usr/bin/hikmah-taskbar ($(ls -lh /usr/bin/hikmah-taskbar | awk '{print $5}'))"
if ldd /usr/bin/hikmah-taskbar | grep -q "not found"; then
    echo "[ERROR] Missing shared library!"
    ldd /usr/bin/hikmah-taskbar
    exit 1
fi
rm -rf /tmp/taskbar-build
CHROOT_V270_EOF

sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"

# ---- 3. Build Standalone Universal Debian Package (hikmah-shell_2.7.0_amd64.deb) ----
echo "[3/6] Universal Debian .deb package ($DEB_OUT) build kar raha hoon..."

rm -rf "$DEB_STAGE"
mkdir -p "$DEB_STAGE/DEBIAN" \
         "$DEB_STAGE/usr/bin" \
         "$DEB_STAGE/usr/share/hikmah/icons" \
         "$DEB_STAGE/usr/share/pixmaps" \
         "$DEB_STAGE/etc/xdg/autostart" \
         "$DEB_STAGE/etc/sudoers.d"

sudo cp -f "$ROOTFS_DIR/usr/bin/hikmah-taskbar"   "$DEB_STAGE/usr/bin/hikmah-taskbar"
sudo cp -f "$ROOTFS_DIR/usr/bin/hikmah-power"     "$DEB_STAGE/usr/bin/hikmah-power"
sudo cp -f "$ROOTFS_DIR/usr/bin/hikmah-powermode" "$DEB_STAGE/usr/bin/hikmah-powermode"
sudo cp -f "$ROOTFS_DIR/usr/bin/hikmah-services"  "$DEB_STAGE/usr/bin/hikmah-services"
cp -f "$OVERLAY_DIR/usr/share/hikmah/icons/hikmah-start.png" "$DEB_STAGE/usr/share/hikmah/icons/hikmah-start.png"
cp -f "$OVERLAY_DIR/usr/share/hikmah/icons/hikmah-start.png" "$DEB_STAGE/usr/share/pixmaps/hikmah-taskbar.png"

# Session wrapper: ensures conflicting xfce4-notifyd/xfce4-panel stay out of the way on Debian
cat << 'SESS_EOF' > "$DEB_STAGE/usr/bin/hikmah-shell-session"
#!/bin/sh
# Stop conflicting notification daemon & old panel before launching Hikmah Shell
pkill -u "$(id -un)" -x xfce4-notifyd 2>/dev/null || true
pkill -u "$(id -un)" -x dunst 2>/dev/null || true
if ! pgrep -u "$(id -un)" -x hikmah-taskbar >/dev/null 2>&1; then
    exec /usr/bin/hikmah-taskbar
fi
SESS_EOF

# Helper CLI for any Debian user to enable/restore Hikmah Shell cleanly
cat << 'SW_EOF' > "$DEB_STAGE/usr/bin/hikmah-shell-switch"
#!/bin/sh
MODE="${1:-enable}"
case "$MODE" in
    enable)
        mkdir -p "$HOME/.config/autostart"
        # Disable xfce4-notifyd autostart so Hikmah Android Toasts & Notif Center own D-Bus
        cat << 'E_EOF' > "$HOME/.config/autostart/xfce4-notifyd.desktop"
[Desktop Entry]
Hidden=true
E_EOF
        pkill -u "$(id -un)" -x xfce4-panel 2>/dev/null || true
        pkill -u "$(id -un)" -x xfce4-notifyd 2>/dev/null || true
        pkill -u "$(id -un)" -x hikmah-taskbar 2>/dev/null || true
        rm -f "$HOME/.cache/sessions/"* 2>/dev/null || true
        sleep 0.3
        nohup /usr/bin/hikmah-taskbar >/tmp/hikmah-taskbar.log 2>&1 &
        echo "[OK] Hikmah Shell enabled! (To restore stock XFCE panel: hikmah-shell-switch restore)"
        ;;
    restore)
        pkill -u "$(id -un)" -x hikmah-taskbar 2>/dev/null || true
        rm -f "$HOME/.config/autostart/xfce4-notifyd.desktop"
        if command -v xfce4-panel >/dev/null 2>&1; then
            nohup xfce4-panel >/dev/null 2>&1 &
            echo "[OK] Stock xfce4-panel restored."
        else
            echo "[INFO] xfce4-panel is not installed. Run: sudo apt install xfce4-panel"
        fi
        ;;
    *)
        echo "Usage: hikmah-shell-switch {enable|restore}"
        exit 1
        ;;
esac
SW_EOF

# XDG Autostart for any Debian Desktop (XFCE / Openbox / LXDE / MATE)
cat << 'AUTO_EOF' > "$DEB_STAGE/etc/xdg/autostart/hikmah-taskbar.desktop"
[Desktop Entry]
Type=Application
Name=Hikmah Shell
Comment=Hikmah OS Taskbar, Start Menu, Control Center & Notification Center
Exec=/usr/bin/hikmah-shell-session
Icon=hikmah-taskbar
Terminal=false
OnlyShowIn=XFCE;LXDE;MATE;Openbox;
X-GNOME-Autostart-enabled=true
AUTO_EOF

# Passwordless sudoers rules for Control Center toggles (Debian compatible)
cat << 'SUDO_EOF' > "$DEB_STAGE/etc/sudoers.d/hikmah-control-center"
%sudo ALL=(root) NOPASSWD: /usr/bin/nmcli, /usr/sbin/rfkill, /usr/bin/rfkill, /usr/bin/bluetoothctl, /usr/bin/brightnessctl, /usr/bin/hikmah-powermode, /usr/bin/hikmah-services
SUDO_EOF

sudo chmod 755 "$DEB_STAGE/usr/bin/hikmah-taskbar" \
          "$DEB_STAGE/usr/bin/hikmah-power" \
          "$DEB_STAGE/usr/bin/hikmah-powermode" \
          "$DEB_STAGE/usr/bin/hikmah-services" \
          "$DEB_STAGE/usr/bin/hikmah-shell-session" \
          "$DEB_STAGE/usr/bin/hikmah-shell-switch"
chmod 644 "$DEB_STAGE/etc/xdg/autostart/hikmah-taskbar.desktop" \
          "$DEB_STAGE/usr/share/hikmah/icons/hikmah-start.png" \
          "$DEB_STAGE/usr/share/pixmaps/hikmah-taskbar.png"
chmod 440 "$DEB_STAGE/etc/sudoers.d/hikmah-control-center"

INST_KB=$(du -sk "$DEB_STAGE" | awk '{print $1}')

cat << CTRL_EOF > "$DEB_STAGE/DEBIAN/control"
Package: hikmah-shell
Version: ${DEB_VER}
Section: x11
Priority: optional
Architecture: amd64
Installed-Size: ${INST_KB}
Maintainer: Cobra Golem Tech <linux@cobragolem.in>
Depends: libgtk-3-0t64 | libgtk-3-0, libwnck-3-0, libx11-6, libxcomposite1, libnotify-bin
Recommends: network-manager, rfkill, bluez, alsa-utils, brightnessctl
Description: Hikmah OS Desktop Shell (Taskbar, Start Menu, Control & Notification Center)
 Native GTK3/C desktop shell from Hikmah OS 2.0 (Zahida), packaged for Debian.
 Includes a compact docklike taskbar with live window hover previews and
 overflow popup, mouse-free Windows 7/Metro Start Menu with universal search,
 Metro Classic Control Center with status pill, Android-style 4-card compact
 notification toasts, Notification Center + Calendar, and hidden background
 status tray (<).
CTRL_EOF

cat << 'POST_EOF' > "$DEB_STAGE/DEBIAN/postinst"
#!/bin/sh
set -e
chmod 440 /etc/sudoers.d/hikmah-control-center 2>/dev/null || true
if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database /usr/share/applications 2>/dev/null || true
fi
echo ""
echo "=================================================================="
echo "  Hikmah Shell installed!"
echo "  Run 'hikmah-shell-switch enable' as your desktop user to start."
echo "=================================================================="
exit 0
POST_EOF
chmod 755 "$DEB_STAGE/DEBIAN/postinst"

sudo chown -R root:root "$DEB_STAGE"
sudo dpkg-deb --build --root-owner-group "$DEB_STAGE" "$DEB_OUT" >/dev/null
sudo chown "$REAL_USER:$REAL_USER" "$DEB_OUT"
echo "  [OK] Built Debian Package: $DEB_OUT ($(ls -lh "$DEB_OUT" | awk '{print $5}'))"

# Copy .deb to Desktop & ~/hikmahstore/deb for easy sharing!
if [ -d "$REAL_HOME/Desktop" ]; then
    cp -f "$DEB_OUT" "$REAL_HOME/Desktop/hikmah-shell_${DEB_VER}_amd64.deb"
    chown "$REAL_USER:$REAL_USER" "$REAL_HOME/Desktop/hikmah-shell_${DEB_VER}_amd64.deb"
fi
if [ -d "$STORE_DIR" ]; then
    mkdir -p "$STORE_DIR/deb"
    cp -f "$DEB_OUT" "$STORE_DIR/deb/hikmah-shell_${DEB_VER}_amd64.deb"
    chown -R "$REAL_USER:$REAL_USER" "$STORE_DIR/deb"
fi

# ---- 4. Publish hikmah-taskbar v2.7.0 (.hik) into ~/hikmahstore ----
echo "[4/6] hikmah-taskbar v${DEB_VER} ko ~/hikmahstore mein package kar raha hoon..."
if [ -x "$SCRIPTS_DIR/store-publish.sh" ] && [ -d "$STORE_DIR/.git" ]; then
    STAGE_TB="/tmp/stage-hikmah-taskbar-v270-$$"
    rm -rf "$STAGE_TB"
    mkdir -p "$STAGE_TB/usr/bin" \
             "$STAGE_TB/usr/share/hikmah/icons" \
             "$STAGE_TB/usr/share/pixmaps"
    sudo cp -f "$ROOTFS_DIR/usr/bin/hikmah-taskbar" "$STAGE_TB/usr/bin/hikmah-taskbar"
    sudo cp -f "$ROOTFS_DIR/usr/bin/hikmah-power" "$STAGE_TB/usr/bin/hikmah-power"
    sudo cp -f "$ROOTFS_DIR/usr/bin/hikmah-powermode" "$STAGE_TB/usr/bin/hikmah-powermode"
    sudo cp -f "$ROOTFS_DIR/usr/bin/hikmah-services" "$STAGE_TB/usr/bin/hikmah-services"
    cp -f "$OVERLAY_DIR/usr/share/hikmah/icons/hikmah-start.png" "$STAGE_TB/usr/share/hikmah/icons/hikmah-start.png"
    cp -f "$OVERLAY_DIR/usr/share/hikmah/icons/hikmah-start.png" "$STAGE_TB/usr/share/pixmaps/hikmah-taskbar.png"
    sudo chmod 755 "$STAGE_TB/usr/bin/"*
    sudo chown -R "$REAL_USER:$REAL_USER" "$STAGE_TB"

    mkdir -p "$STORE_DIR/apps/hikmah-taskbar/src"
    cp -f "$SRC_DIR/Makefile" "$SRC_DIR/hikmah-taskbar.h" \
          "$SRC_DIR/hikmah-taskbar.c" "$SRC_DIR/hikmah-startmenu.c" \
          "$SRC_DIR/hikmah-controlcenter.c" \
          "$STORE_DIR/apps/hikmah-taskbar/src/"

    bash "$SCRIPTS_DIR/store-publish.sh" \
        "hikmah-taskbar" \
        "Hikmah Taskbar" \
        "${DEB_VER}" \
        "System" \
        "libgtk-3-0, libwnck-3-0, libx11-6, libxcomposite1, network-manager, rfkill, bluez, alsa-utils, brightnessctl" \
        "Hikmah Shell v2.7.0: Metro Taskbar, Start Menu, Control Center & Android 4-Card Notification Toasts" \
        "$STAGE_TB" \
        --no-push
    rm -rf "$STAGE_TB"
fi

# ---- 5. Repack Hikmah OS 2.0 Persistent Root Disk ----
echo "[5/6] Hikmah OS 2.0 Root Disk ($ROOT_IMG) repack kar raha hoon (~10s)..."
rm -f "$ROOT_IMG"
truncate -s 2560M "$ROOT_IMG"
mkfs.ext4 -q -F -L HIKMAH_ROOT "$ROOT_IMG"

mkdir -p "$MNT_DIR"
sudo mount -o loop "$ROOT_IMG" "$MNT_DIR"
sudo cp -a "$ROOTFS_DIR"/. "$MNT_DIR"/
sync
sudo umount "$MNT_DIR"
rmdir "$MNT_DIR" 2>/dev/null || true

cp -f "$0" "$SCRIPTS_DIR/p5-shell-deb-v270.sh" 2>/dev/null || true
chmod 755 "$SCRIPTS_DIR/p5-shell-deb-v270.sh" 2>/dev/null || true
sudo chown -R "$REAL_USER:$REAL_USER" "$SRC_DIR" "$OVERLAY_DIR" "$SCRIPTS_DIR" "$OUT_DIR"

# ---- 6. Install hikmah-shell .deb on THIS School Debian PC & Remove xfce4-panel ----
if [ "$INSTALL_HOST" -eq 1 ]; then
    echo "[6/6] School Debian PC par hikmah-shell_${DEB_VER}_amd64.deb install & xfce4-panel remove kar raha hoon..."

    # Install .deb cleanly via apt (resolves all dependencies automatically!)
    sudo apt-get install -y --reinstall "$DEB_OUT"

    # Stop old panel & conflicting xfce4-notifyd first
    pkill -u "$REAL_USER" -x xfce4-panel 2>/dev/null || true
    pkill -u "$REAL_USER" -x xfce4-notifyd 2>/dev/null || true
    pkill -u "$REAL_USER" -x hikmah-taskbar 2>/dev/null || true

    # Safely remove xfce4-panel ONLY if apt simulation confirms xfwm4 & xfdesktop4 stay intact
    if dpkg -s xfce4-panel >/dev/null 2>&1; then
        SIM_OUT=$(apt-get -s remove xfce4-panel 2>/dev/null || true)
        if echo "$SIM_OUT" | grep -qE "Remv (xfwm4|xfdesktop4|xfce4-session)\b"; then
            echo "  [SAFE] xfce4-panel purge skipped (dependency guard); disabling via autostart/session instead."
            mkdir -p "$REAL_HOME/.config/autostart"
            printf "[Desktop Entry]\nHidden=true\n" > "$REAL_HOME/.config/autostart/xfce4-panel.desktop"
        else
            echo "  [OK] Safely removing xfce4-panel (xfwm4 & xfdesktop4 intact)..."
            sudo apt-get remove -y xfce4-panel
        fi
    fi

    # Disable xfce4-notifyd autostart for current user so Hikmah Android Toasts own D-Bus cleanly
    mkdir -p "$REAL_HOME/.config/autostart"
    printf "[Desktop Entry]\nHidden=true\n" > "$REAL_HOME/.config/autostart/xfce4-notifyd.desktop"
    rm -f "$REAL_HOME/.cache/sessions/"* 2>/dev/null || true
    chown -R "$REAL_USER:$REAL_USER" "$REAL_HOME/.config/autostart"

    # Remove xfce4-panel entry from XFCE session Failsafe list if xfconf-query is available
    if command -v xfconf-query >/dev/null 2>&1 && [ -n "${DISPLAY:-}" ]; then
        for i in 0 1 2 3 4; do
            val=$(xfconf-query -c xfce4-session -p "/sessions/Failsafe/Client${i}_Command" 2>/dev/null || true)
            if echo "$val" | grep -q "xfce4-panel"; then
                xfconf-query -c xfce4-session -p "/sessions/Failsafe/Client${i}_Command" -r 2>/dev/null || true
            fi
        done
    fi

    # Launch Hikmah Shell live right now on the current X11 desktop!
    if [ -n "${DISPLAY:-}" ]; then
        nohup /usr/bin/hikmah-taskbar >/tmp/hikmah-taskbar.log 2>&1 &
        sleep 0.6
        if pgrep -u "$REAL_USER" -x hikmah-taskbar >/dev/null 2>&1; then
            echo "  [OK] Hikmah Shell LIVE on your Debian desktop!"
            notify-send "Hikmah Shell v${DEB_VER}" "Installed on Debian! Right-click to dismiss, Left-click to open." 2>/dev/null || true
        fi
    fi
else
    echo "[6/6] Host install skipped (--no-host-install)."
fi

echo ""
echo "=================================================================="
echo "  HIKMAH SHELL v${DEB_VER} COMPLETE!"
echo "=================================================================="
echo "  Debian .deb : $DEB_OUT"
echo "  Desktop Copy: $REAL_HOME/Desktop/hikmah-shell_${DEB_VER}_amd64.deb"
echo "  Test Toasts : for i in 1 2 3 4 5; do notify-send \"Test \$i\" \"Compact Android toast #\$i\"; sleep 0.5; done"
echo "  Test QEMU   : bash $SCRIPTS_DIR/run-hikmah-v2.sh"
echo "  Push Store  : cd ~/hikmahstore && git add -A && git commit -m \"Add hikmah-shell v${DEB_VER} .deb\" && git push -u origin main"
echo "  Git Save    : bash $SCRIPTS_DIR/git-save.sh \"Phase 5 Final v${DEB_VER}: Android 4-Card Toasts & Universal Debian .deb\""
echo "=================================================================="
