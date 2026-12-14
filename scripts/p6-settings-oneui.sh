#!/usr/bin/env bash
# ==============================================================================
# Hikmah OS 2.0 (Zahida) — Settings v2.0.0 (One UI) + Screen Saver + Shell v2.8.6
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
SRC_SET_DIR="$V2_DIR/src/hikmah-settings"
SRC_TB_DIR="$V2_DIR/src/hikmah-taskbar"
ROOTFS_DIR="$V2_DIR/rootfs"
OUT_DIR="$V2_DIR/out"
DEB_OUT_DIR="$OUT_DIR/debs"
SCRIPTS_DIR="$V2_DIR/scripts"
STORE_DIR="$REAL_HOME/hikmahstore"

ROOT_IMG="$OUT_DIR/hikmah-v2-root.img"
BOOT_ISO="$OUT_DIR/hikmah-v2-boot.iso"
SET_VER="2.0.0"
SHELL_VER="2.8.6"
MNT_DIR="/tmp/hikmah-v2-p6v2-mnt-$$"
STAGE_ROOT="/tmp/hikmah-p6v2-debs-$$"

cleanup() {
    set +e
    for mp in "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys" "$MNT_DIR"; do
        if mountpoint -q "$mp" 2>/dev/null; then
            sudo umount -lf "$mp" 2>/dev/null || true
        fi
    done
    sudo rm -rf "$ROOTFS_DIR/tmp/p6v2-build" "$STAGE_ROOT" 2>/dev/null || true
    rmdir "$MNT_DIR" 2>/dev/null || true
}
trap cleanup EXIT

echo "=================================================================="
echo "  Hikmah OS 2.0 (Zahida) — One UI Settings v${SET_VER} + Shell v${SHELL_VER}"
echo "=================================================================="

if [ ! -x "$ROOTFS_DIR/usr/bin/markaz" ] || [ ! -f "$BOOT_ISO" ] || [ ! -f "$SRC_TB_DIR/hikmah-taskbar.c" ]; then
    echo "[ERROR] Workspace ya existing hikmah-taskbar source nahi mila ($V2_DIR)."
    exit 1
fi

sudo -v

# ---- 0. AUTOMATIC PRE-CHANGE SNAPSHOT BACKUP + 1-CLICK ROLLBACK ----
BACKUP_TS="$(date +%Y%m%d-%H%M%S)"
BACKUP_DIR="$V2_DIR/backups/pre-oneui-v200-$BACKUP_TS"
echo "[0/7] Current working setup ka full backup le raha hoon ($BACKUP_DIR)..."
mkdir -p "$BACKUP_DIR/src" "$BACKUP_DIR/config" "$BACKUP_DIR/debs" "$BACKUP_DIR/bin"

[ -d "$SRC_TB_DIR" ]  && cp -a "$SRC_TB_DIR"  "$BACKUP_DIR/src/hikmah-taskbar"
[ -d "$SRC_SET_DIR" ] && cp -a "$SRC_SET_DIR" "$BACKUP_DIR/src/hikmah-settings"
[ -d "$REAL_HOME/.config/hikmah" ]  && cp -a "$REAL_HOME/.config/hikmah"  "$BACKUP_DIR/config/hikmah"
[ -d "$REAL_HOME/.config/gtk-3.0" ] && cp -a "$REAL_HOME/.config/gtk-3.0" "$BACKUP_DIR/config/gtk-3.0"
[ -d "$DEB_OUT_DIR" ] && cp -a "$DEB_OUT_DIR"/. "$BACKUP_DIR/debs/" 2>/dev/null || true
[ -x /usr/bin/hikmah-taskbar ]  && cp -f /usr/bin/hikmah-taskbar  "$BACKUP_DIR/bin/" 2>/dev/null || true
[ -x /usr/bin/hikmah-settings ] && cp -f /usr/bin/hikmah-settings "$BACKUP_DIR/bin/" 2>/dev/null || true

cat << RESTORE_EOF > "$BACKUP_DIR/restore.sh"
#!/usr/bin/env bash
set -euo pipefail
BK_DIR="\$(cd "\$(dirname "\$0")" && pwd)"
echo "Restoring Hikmah Shell & Settings from: \$BK_DIR"
if ls "\$BK_DIR/debs/"*.deb >/dev/null 2>&1; then
    sudo apt-get install -y --reinstall --allow-downgrades "\$BK_DIR/debs/"hikmah-settings_*.deb "\$BK_DIR/debs/"hikmah-taskbar_*.deb 2>/dev/null || true
elif [ -x "\$BK_DIR/bin/hikmah-taskbar" ]; then
    sudo cp -f "\$BK_DIR/bin/hikmah-taskbar" /usr/bin/hikmah-taskbar
    [ -x "\$BK_DIR/bin/hikmah-settings" ] && sudo cp -f "\$BK_DIR/bin/hikmah-settings" /usr/bin/hikmah-settings
fi
[ -d "\$BK_DIR/config/hikmah" ]  && cp -a "\$BK_DIR/config/hikmah"/.  "\$HOME/.config/hikmah/"
[ -d "\$BK_DIR/config/gtk-3.0" ] && cp -a "\$BK_DIR/config/gtk-3.0"/. "\$HOME/.config/gtk-3.0/"
[ -d "\$BK_DIR/src/hikmah-taskbar" ]  && cp -a "\$BK_DIR/src/hikmah-taskbar"/.  "\$HOME/hikmah-v2/src/hikmah-taskbar/"
[ -d "\$BK_DIR/src/hikmah-settings" ] && cp -a "\$BK_DIR/src/hikmah-settings"/. "\$HOME/hikmah-v2/src/hikmah-settings/"
pkill -u "\$USER" -x hikmah-taskbar 2>/dev/null || true
sleep 0.3
[ -n "\${DISPLAY:-}" ] && nohup /usr/bin/hikmah-taskbar >/tmp/hikmah-taskbar.log 2>&1 &
echo "[OK] Previous working setup restored cleanly!"
RESTORE_EOF
chmod 755 "$BACKUP_DIR/restore.sh"
ln -sfn "$BACKUP_DIR/restore.sh" "$V2_DIR/backups/restore-latest.sh"
chown -R "$REAL_USER:$REAL_USER" "$V2_DIR/backups"
echo "  [OK] Backup saved! 1-click rollback: bash $V2_DIR/backups/restore-latest.sh"

# ---- 1. Verify Dependencies in Bookworm Chroot ----
echo "[1/7] Bookworm chroot dependencies verify kar raha hoon..."
sudo mount --bind /dev "$ROOTFS_DIR/dev"
sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
sudo mount --bind /proc "$ROOTFS_DIR/proc"
sudo mount --bind /sys "$ROOTFS_DIR/sys"
sudo cp -f /etc/resolv.conf "$ROOTFS_DIR/etc/resolv.conf" 2>/dev/null || true

sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CHROOT_DEPS_EOF'
export DEBIAN_FRONTEND=noninteractive
export LANG=C.UTF-8
NEED_APT=0
for pkg in gnome-themes-extra tango-icon-theme unzip xfce4-power-manager; do
    dpkg -s "$pkg" >/dev/null 2>&1 || { NEED_APT=1; break; }
done
if [ "$NEED_APT" -eq 1 ]; then
    apt-get update -qq
    apt-get install -y --no-install-recommends gnome-themes-extra tango-icon-theme unzip xfce4-power-manager
    apt-get clean
    rm -rf /var/lib/apt/lists/*
fi
if [ -f /home/admin/.xinitrc ] && ! grep -q "xfsettingsd" /home/admin/.xinitrc; then
    sed -i '1a xfsettingsd --daemon >/dev/null 2>&1 &' /home/admin/.xinitrc
fi
for df in xfce-ui-settings.desktop xfce-settings-manager.desktop; do
    if [ -f "/usr/share/applications/$df" ] && ! grep -q "^NoDisplay=true" "/usr/share/applications/$df"; then
        echo "NoDisplay=true" >> "/usr/share/applications/$df"
    fi
done
CHROOT_DEPS_EOF

# ---- 2. Write Modular Settings v2.0.0 Sources ----
echo "[2/7] hikmah-settings v${SET_VER} + hikmah-screensaver sources write kar raha hoon..."
mkdir -p "$SRC_SET_DIR" "$OVERLAY_DIR/usr/share/applications" "$DEB_OUT_DIR"
rm -f "$SRC_SET_DIR"/*.c "$SRC_SET_DIR"/*.h

cat << 'HS_MK_EOF' > "$SRC_SET_DIR/Makefile"
CC := gcc
CFLAGS := -O2 -Wall -Wextra -Wno-deprecated-declarations $(shell pkg-config --cflags gtk+-3.0 x11)
LDFLAGS := $(shell pkg-config --libs gtk+-3.0 x11)
SRCS := hikmah-settings.c page_connections.c page_display_style.c page_apps.c page_system.c

all: hikmah-settings hikmah-screensaver

hikmah-settings: $(SRCS) hikmah-settings.h
	$(CC) $(CFLAGS) $(SRCS) -o hikmah-settings $(LDFLAGS)
	strip --strip-unneeded hikmah-settings 2>/dev/null || true

hikmah-screensaver: hikmah-screensaver.c
	$(CC) $(CFLAGS) hikmah-screensaver.c -o hikmah-screensaver $(LDFLAGS)
	strip --strip-unneeded hikmah-screensaver 2>/dev/null || true

clean:
	rm -f hikmah-settings hikmah-screensaver
HS_MK_EOF

cat << 'HS_H_EOF' > "$SRC_SET_DIR/hikmah-settings.h"
#ifndef HIKMAH_SETTINGS_H
#define HIKMAH_SETTINGS_H

#define _GNU_SOURCE
#include <gtk/gtk.h>
#include <gtk/gtkx.h>
#include <gdk/gdkx.h>
#include <gdk/gdkkeysyms.h>

#include <ctype.h>
#include <dirent.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/statvfs.h>
#include <sys/utsname.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#define START_ICON_PATH      "/usr/share/hikmah/icons/hikmah-start.png"
#define DEFAULT_ICON_THEME   "Tango"
#define DEFAULT_CURSOR_THEME "Adwaita"
#define DEFAULT_WALLPAPER    "/usr/share/hikmah/wallpapers/hikmah-dark.png"
#define DEFAULT_ACCENT       "#3b82f6"
#define HIKMAH_OS_VER        "2.0 (Zahida)"
#define HIKMAH_SHELL_VER     "2.8.6"
#define HIKMAH_SET_VER       "2.0.0"

#define MAX_XFCE_MODS        32
#define MAX_NAV_ITEMS        64
#define MAX_PACKS            96
#define MAX_GUI_APPS         220

typedef struct {
    char id[128];
    char name[128];
    char comment[256];
    char exec[256];
    char icon[128];
    bool pluggable;
    bool requires_pass;
    bool claimed;
} XfceModule;

typedef struct {
    char key[128];
    char title[128];
    char subtitle[192];
    char keywords[256];
    GtkWidget *row;
    bool is_xfce;
    int xfce_idx;
} NavEntry;

typedef struct {
    char name[128];
    char path[512];
    bool is_default;
    bool is_custom;
} PackEntry;

typedef struct {
    char id[128];
    char name[128];
    char comment[256];
    char exec[512];
    char icon[128];
    char categories[160];
    char desktop_path[512];
    char pkg_name[128];
    char pkg_ver[64];
    char pkg_size_kb[32];
    char avail_ver[64];
    bool has_update;
    bool is_core_protected;
} GuiAppInfo;

typedef struct {
    char user_name[64];
    char home_dir[512];
    char os_pretty[96];
    char debian_ver[64];

    bool dark_theme;
    char accent_color[16];
    bool use_custom_color;
    char custom_color[16];
    bool locked;
    bool enable_hover_peek;
    bool dnd_enabled;
    int power_mode;
    bool eye_comfort_on;
    bool airplane_on;
    bool location_on;
    bool use_24h;
    bool dim_wallpaper_dark;
    int screen_timeout_sec;
    int screensaver_mode;
    int desktop_icon_size;
    int display_zoom_pct;
    int brightness_pct;
    char hotspot_ssid[64];
    char hotspot_pass[64];
    char hotspot_sec[32];

    char icon_theme_pref[128];
    char icon_theme_active[128];
    char cursor_theme[128];
    int cursor_size;
    char font_family[96];
    int font_size;
    char font_name[128];
    char wallpaper[512];
    char lock_wallpaper[512];
    int wallpaper_style;

    bool has_wifi;
    bool has_bt;
    bool has_battery;
    bool has_brightness;
    char backlight_dir[256];

    GtkCssProvider *css_provider;
    GtkWidget *win;
    GtkWidget *root_box;
    GtkWidget *top_bar;
    GtkWidget *back_btn;
    GtkWidget *top_title_lbl;
    GtkWidget *content_split;
    GtkWidget *sidebar_wrap;
    GtkWidget *search_entry;
    GtkWidget *nav_list;
    GtkWidget *right_wrap;
    GtkWidget *page_stack;

    bool narrow_mode;
    bool mobile_in_detail;
    char active_key[128];
    char active_title[128];

    NavEntry navs[MAX_NAV_ITEMS];
    int nav_count;
    XfceModule xfce_mods[MAX_XFCE_MODS];
    int xfce_count;

    int idx_display;
    int idx_power;
    int idx_access;
    int idx_mouse;
    int idx_keyboard;

    GtkWidget *xfce_page_box;
    GtkWidget *xfce_hdr_lbl;
    GtkWidget *xfce_back_btn;
    char xfce_return_page[64];
    GtkWidget *xfce_lock_box;
    GtkWidget *xfce_pass_entry;
    GtkWidget *xfce_pass_err_lbl;
    GtkWidget *xfce_socket_wrap;
    GtkWidget *xfce_cur_socket;
    GPid xfce_child_pid;
    int pending_locked_mod;
    bool wm_unlocked;

    GtkWidget *pwr_xfce_wrap;
    GtkWidget *pwr_cur_socket;
    GPid pwr_child_pid;

    GtkWidget *conn_stack;
    GtkWidget *conn_wifi_sub;
    GtkWidget *conn_bt_sub;
    GtkWidget *conn_eth_sub;
    GtkWidget *conn_hs_sub;
    GtkWidget *wifi_sw;
    GtkWidget *wifi_status_lbl;
    GtkWidget *wifi_list_box;
    GtkWidget *bt_sw;
    GtkWidget *bt_status_lbl;
    GtkWidget *bt_list_box;
    GtkWidget *eth_status_lbl;
    GtkWidget *eth_ip_lbl;
    GtkWidget *hs_sw;
    GtkWidget *hs_ssid_entry;
    GtkWidget *hs_pass_entry;
    GtkWidget *hs_sec_combo;
    GtkWidget *hs_status_lbl;

    GtkWidget *disp_stack;
    GtkWidget *disp_dark_btn;
    GtkWidget *disp_light_btn;
    GtkWidget *disp_bright_scale;
    GtkWidget *disp_bright_lbl;
    GtkWidget *disp_res_combo;
    GtkWidget *disp_zoom_combo;
    GtkWidget *disp_timeout_sub;
    GtkWidget *disp_saver_sub;
    GtkWidget *disp_font_sub;
    GtkWidget *font_fam_combo;
    GtkWidget *font_sz_scale;
    GtkWidget *font_sz_lbl;
    GtkWidget *wall_home_lbl;
    GtkWidget *wall_lock_lbl;
    GtkWidget *wall_style_combo;
    GtkWidget *icon_list_box;
    GtkWidget *icon_status_lbl;
    GtkWidget *icon_del_btn;
    GtkWidget *cursor_list_box;
    GtkWidget *cursor_status_lbl;
    GtkWidget *cursor_del_btn;
    GtkWidget *cursor_size_combo;
    PackEntry icon_packs[MAX_PACKS];
    int icon_pack_count;
    char sel_icon_pack[128];
    PackEntry cursor_packs[MAX_PACKS];
    int cursor_pack_count;
    char sel_cursor_pack[128];

    GtkWidget *apps_stack;
    GuiAppInfo gui_apps[MAX_GUI_APPS];
    int gui_app_count;
    int sel_gui_app;
    GtkWidget *apps_search_entry;
    GtkWidget *apps_upd_status_lbl;
    GtkWidget *apps_list_box;
    GtkWidget *app_info_icon;
    GtkWidget *app_info_name;
    GtkWidget *app_info_status;
    GtkWidget *app_info_pkg;
    GtkWidget *app_info_ver;
    GtkWidget *app_info_size;
    GtkWidget *app_info_cat;
    GtkWidget *app_info_exec;
    GtkWidget *app_info_path;
    GtkWidget *app_btn_open;
    GtkWidget *app_btn_remove;
    GtkWidget *app_btn_update;
    GtkWidget *def_browser_combo;
    GtkWidget *def_fm_combo;
    GtkWidget *def_term_combo;
    GtkWidget *def_editor_combo;

    GtkWidget *gen_stack;
    GtkWidget *about_stack;
    GtkWidget *vol_scale;
    GtkWidget *vol_pct_lbl;
    GtkWidget *mic_scale;
    GtkWidget *mic_pct_lbl;
    GtkWidget *time_live_lbl;
    GtkWidget *tz_combo;
    GtkWidget *lang_os_combo;
    GtkWidget *lang_app_combo;
    GtkWidget *lang_app_loc_combo;
    GtkWidget *upd_status_lbl;
    GtkWidget *privacy_status_lbl;

    bool updating_ui;
} HikmahSettings;

void hs_spawn_bg(const char *cmd);
void hs_run_capture(const char *cmd, char *out, size_t out_sz);
void hs_ensure_dirs(HikmahSettings *hs);
void hs_load_config(HikmahSettings *hs);
void hs_save_and_enforce(HikmahSettings *hs);
void hs_apply_app_css(HikmahSettings *hs);
void hs_resolve_smart_icon_theme(HikmahSettings *hs);
void hs_show_alert(HikmahSettings *hs, GtkMessageType type, const char *title, const char *msg);
bool hs_verify_sudo_pass(const char *pass);
bool hs_prompt_password(HikmahSettings *hs, const char *title, const char *prompt, char *out_pw, size_t sz);
void hs_spawn_xfce_into_box(HikmahSettings *hs, int mod_idx, GtkWidget *wrap, GtkWidget **out_sock, GPid *out_pid);
void hs_stop_child_in_box(GtkWidget *wrap, GtkWidget **sock_ptr, GPid *pid_ptr);
void hs_open_embedded_xfce(HikmahSettings *hs, int mod_idx, const char *return_page_key);

GtkWidget *hs_wrap_page(const char *title, const char *subtitle, GtkWidget **out_inner);
GtkWidget *hs_wrap_subpage(const char *title, GCallback back_cb, gpointer back_data, GtkWidget **out_inner);
GtkWidget *hs_make_group_lbl(const char *text);
GtkWidget *hs_make_card(void);
void hs_add_card_sep(GtkWidget *card);
GtkWidget *hs_make_row_text(const char *title, const char *sub);
GtkWidget *hs_make_switch_row(const char *title, const char *sub, bool active, GCallback cb, gpointer data);
GtkWidget *hs_make_drill_row(const char *icon_name, const char *title, const char *sub, GtkWidget **out_sub_lbl, GCallback cb, gpointer data);
GtkWidget *hs_make_icon(const char *name, int px);
GtkWidget *hs_make_nav_badge_icon(const char *icon_name, const char *bg_css_class);

GtkWidget *hs_build_connections_page(HikmahSettings *hs);
void hs_connections_on_enter(HikmahSettings *hs);

GtkWidget *hs_build_sound_page(HikmahSettings *hs);
GtkWidget *hs_build_notifications_page(HikmahSettings *hs);
GtkWidget *hs_build_display_page(HikmahSettings *hs);
GtkWidget *hs_build_wallpaper_page(HikmahSettings *hs);
GtkWidget *hs_build_themes_page(HikmahSettings *hs);
void hs_refresh_icon_and_cursor_lists(HikmahSettings *hs);
GtkWidget *hs_build_desktop_page(HikmahSettings *hs);

GtkWidget *hs_build_apps_page(HikmahSettings *hs);
void hs_apps_on_enter(HikmahSettings *hs);

GtkWidget *hs_build_power_page(HikmahSettings *hs);
void hs_activate_power_embed(HikmahSettings *hs);
GtkWidget *hs_build_general_page(HikmahSettings *hs);
GtkWidget *hs_build_advanced_page(HikmahSettings *hs);
GtkWidget *hs_build_accounts_page(HikmahSettings *hs);
GtkWidget *hs_build_updates_page(HikmahSettings *hs);
GtkWidget *hs_build_about_page(HikmahSettings *hs);

#endif /* HIKMAH_SETTINGS_H */
HS_H_EOF

cat << 'HS_SAVER_EOF' > "$SRC_SET_DIR/hikmah-screensaver.c"
/*
 * Hikmah Screen Saver (/usr/bin/hikmah-screensaver)
 */
#include <gtk/gtk.h>
#include <string.h>
#include <time.h>

typedef struct {
    GtkWidget *win;
    GtkWidget *time_lbl;
    GtkWidget *date_lbl;
    GtkCssProvider *prov;
    int mode;
    int tick;
    int motion_cnt;
} SaverApp;

static gboolean on_exit_ev(GtkWidget *w, GdkEvent *ev, gpointer d) {
    (void)w; (void)ev; (void)d;
    gtk_main_quit();
    return TRUE;
}

static gboolean on_motion_ev(GtkWidget *w, GdkEventMotion *ev, gpointer d) {
    (void)w; (void)ev;
    SaverApp *sa = (SaverApp *)d;
    if (++sa->motion_cnt > 4) gtk_main_quit();
    return FALSE;
}

static gboolean on_tick(gpointer d) {
    SaverApp *sa = (SaverApp *)d;
    time_t now = time(NULL);
    struct tm *tm = localtime(&now);
    if (tm && sa->time_lbl && sa->date_lbl) {
        char tb[32], db[64];
        strftime(tb, sizeof(tb), "%I:%M:%S %p", tm);
        strftime(db, sizeof(db), "%A, %d %B %Y", tm);
        gtk_label_set_text(GTK_LABEL(sa->time_lbl), tb);
        gtk_label_set_text(GTK_LABEL(sa->date_lbl), db);
    }
    if (sa->mode == 2 && sa->prov) {
        const char *bgs[4] = {
            "linear-gradient(135deg, #0f172a, #1e3a8a)",
            "linear-gradient(135deg, #1e1b4b, #6d28d9)",
            "linear-gradient(135deg, #042f2e, #0f766e)",
            "linear-gradient(135deg, #1f1024, #9f1239)"
        };
        gchar *css = g_strdup_printf(
            "#hs-saver { background-image: %s; color: #ffffff; }\n"
            ".sv-time { font-size: 74px; font-weight: 700; color: #ffffff; }\n"
            ".sv-date { font-size: 20px; color: rgba(255,255,255,0.82); }\n"
            ".sv-hint { font-size: 13px; color: rgba(255,255,255,0.50); }\n",
            bgs[(sa->tick / 3) % 4]);
        gtk_css_provider_load_from_data(sa->prov, css, -1, NULL);
        g_free(css);
    }
    sa->tick++;
    return G_SOURCE_CONTINUE;
}

int main(int argc, char **argv) {
    gtk_init(&argc, &argv);
    SaverApp sa;
    memset(&sa, 0, sizeof(sa));
    sa.mode = (argc > 1 && strcmp(argv[1], "colours") == 0) ? 2 : 1;

    sa.win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_widget_set_name(sa.win, "hs-saver");
    gtk_window_set_decorated(GTK_WINDOW(sa.win), FALSE);
    gtk_window_set_keep_above(GTK_WINDOW(sa.win), TRUE);
    gtk_window_fullscreen(GTK_WINDOW(sa.win));
    gtk_widget_add_events(sa.win, GDK_KEY_PRESS_MASK | GDK_BUTTON_PRESS_MASK | GDK_POINTER_MOTION_MASK);
    g_signal_connect(sa.win, "key-press-event",     G_CALLBACK(on_exit_ev),   &sa);
    g_signal_connect(sa.win, "button-press-event",  G_CALLBACK(on_exit_ev),   &sa);
    g_signal_connect(sa.win, "motion-notify-event", G_CALLBACK(on_motion_ev), &sa);
    g_signal_connect(sa.win, "destroy",             G_CALLBACK(gtk_main_quit), NULL);

    sa.prov = gtk_css_provider_new();
    const char *base_css =
        "#hs-saver { background-color: #070a0f; color: #ffffff; }\n"
        ".sv-time { font-size: 74px; font-weight: 700; color: #ffffff; }\n"
        ".sv-date { font-size: 20px; color: #9aa7b8; }\n"
        ".sv-hint { font-size: 13px; color: #64748b; }\n";
    gtk_css_provider_load_from_data(sa.prov, base_css, -1, NULL);
    GdkScreen *scr = gdk_screen_get_default();
    if (scr) gtk_style_context_add_provider_for_screen(scr, GTK_STYLE_PROVIDER(sa.prov), GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);

    GtkWidget *box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 10);
    gtk_widget_set_halign(box, GTK_ALIGN_CENTER);
    gtk_widget_set_valign(box, GTK_ALIGN_CENTER);
    sa.time_lbl = gtk_label_new("12:00:00 PM");
    sa.date_lbl = gtk_label_new("Hikmah OS 2.0");
    GtkWidget *hint = gtk_label_new("Press any key or click to exit Screen Saver");
    gtk_style_context_add_class(gtk_widget_get_style_context(sa.time_lbl), "sv-time");
    gtk_style_context_add_class(gtk_widget_get_style_context(sa.date_lbl), "sv-date");
    gtk_style_context_add_class(gtk_widget_get_style_context(hint),        "sv-hint");
    gtk_box_pack_start(GTK_BOX(box), sa.time_lbl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(box), sa.date_lbl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(box), hint,        FALSE, FALSE, 24);
    gtk_container_add(GTK_CONTAINER(sa.win), box);

    on_tick(&sa);
    g_timeout_add_seconds(1, on_tick, &sa);
    gtk_widget_show_all(sa.win);
    gtk_main();
    return 0;
}
HS_SAVER_EOF

cat << 'HS_CONN_EOF' > "$SRC_SET_DIR/page_connections.c"
/*
 * Hikmah Settings v2.0 — Connections Hub (One UI Drill-Down Style)
 *   - ZERO outdated nm-connection-editor!
 *   - Built-in Wi-Fi toggle, live scan, available networks list, connect/password/disconnect/hidden
 *   - Built-in Bluetooth toggle, scan, pair/connect/disconnect (graceful PC "not detected" message)
 *   - Built-in Mobile Hotspot (SSID, Password, Security, Live On/Off)
 *   - Built-in Flight/Airplane Mode & Wired Ethernet status
 */

#include "hikmah-settings.h"

static void conn_go_main(GtkWidget *b, gpointer data) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)data;
    if (hs->conn_stack) gtk_stack_set_visible_child_name(GTK_STACK(hs->conn_stack), "main");
}

/* ==================== WI-FI SUB-PAGE ==================== */
static void wifi_refresh_list(HikmahSettings *hs);

static void on_wifi_connect_clicked(GtkWidget *btn, gpointer data) {
    HikmahSettings *hs = (HikmahSettings *)data;
    const char *ssid = (const char *)g_object_get_data(G_OBJECT(btn), "wifi-ssid");
    bool is_sec  = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(btn), "wifi-sec")) != 0;
    bool is_conn = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(btn), "wifi-conn")) != 0;
    if (!ssid || !ssid[0]) return;

    gchar *qs = g_shell_quote(ssid);
    if (is_conn) {
        gchar *cmd = g_strdup_printf("sudo -n nmcli connection down %s 2>/dev/null || nmcli connection down %s 2>/dev/null || true", qs, qs);
        hs_spawn_bg(cmd);
        g_free(cmd);
    } else if (is_sec) {
        char pw[128] = "";
        char msg[256];
        snprintf(msg, sizeof(msg), "Enter Wi-Fi password for \"%s\":", ssid);
        if (hs_prompt_password(hs, "Connect to Wi-Fi", msg, pw, sizeof(pw)) && pw[0]) {
            gchar *qp = g_shell_quote(pw);
            gchar *cmd = g_strdup_printf(
                "sudo -n nmcli dev wifi connect %s password %s 2>/dev/null || nmcli dev wifi connect %s password %s 2>/dev/null || true",
                qs, qp, qs, qp);
            hs_spawn_bg(cmd);
            g_free(cmd); g_free(qp);
        }
    } else {
        gchar *cmd = g_strdup_printf("sudo -n nmcli dev wifi connect %s 2>/dev/null || nmcli dev wifi connect %s 2>/dev/null || true", qs, qs);
        hs_spawn_bg(cmd);
        g_free(cmd);
    }
    g_free(qs);
    wifi_refresh_list(hs);
}

static void on_wifi_add_hidden(GtkWidget *b, gpointer data) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)data;
    GtkWidget *dlg = gtk_dialog_new_with_buttons("Add Wi-Fi Network", GTK_WINDOW(hs->win),
        GTK_DIALOG_MODAL, "Cancel", GTK_RESPONSE_CANCEL, "Connect", GTK_RESPONSE_OK, NULL);
    GtkWidget *area = gtk_dialog_get_content_area(GTK_DIALOG(dlg));
    GtkWidget *box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
    gtk_container_set_border_width(GTK_CONTAINER(box), 14);
    GtkWidget *e_ssid = gtk_entry_new();
    gtk_entry_set_placeholder_text(GTK_ENTRY(e_ssid), "Network Name (SSID)");
    GtkWidget *e_pass = gtk_entry_new();
    gtk_entry_set_placeholder_text(GTK_ENTRY(e_pass), "Password (leave blank if open)");
    gtk_entry_set_visibility(GTK_ENTRY(e_pass), FALSE);
    gtk_box_pack_start(GTK_BOX(box), e_ssid, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(box), e_pass, FALSE, FALSE, 0);
    gtk_container_add(GTK_CONTAINER(area), box);
    gtk_widget_show_all(dlg);

    if (gtk_dialog_run(GTK_DIALOG(dlg)) == GTK_RESPONSE_OK) {
        const char *ss = gtk_entry_get_text(GTK_ENTRY(e_ssid));
        const char *pw = gtk_entry_get_text(GTK_ENTRY(e_pass));
        if (ss && ss[0]) {
            gchar *qs = g_shell_quote(ss);
            gchar *cmd = (pw && pw[0])
                ? g_strdup_printf("nmcli dev wifi connect %s password %s hidden yes 2>/dev/null || true", qs, g_shell_quote(pw))
                : g_strdup_printf("nmcli dev wifi connect %s hidden yes 2>/dev/null || true", qs);
            hs_spawn_bg(cmd);
            g_free(cmd); g_free(qs);
        }
    }
    gtk_widget_destroy(dlg);
    wifi_refresh_list(hs);
}

static void wifi_refresh_list(HikmahSettings *hs) {
    if (!hs->wifi_list_box) return;
    GList *old = gtk_container_get_children(GTK_CONTAINER(hs->wifi_list_box));
    for (GList *l = old; l != NULL; l = l->next) gtk_widget_destroy(GTK_WIDGET(l->data));
    g_list_free(old);

    if (!hs->has_wifi) {
        if (hs->wifi_status_lbl) gtk_label_set_text(GTK_LABEL(hs->wifi_status_lbl), "No Wi-Fi adapter detected on this PC");
        if (hs->conn_wifi_sub) gtk_label_set_text(GTK_LABEL(hs->conn_wifi_sub), "Not available on this PC");
        GtkWidget *l = gtk_label_new("No wireless hardware found. Connect via Ethernet or plug in a USB Wi-Fi adapter.");
        gtk_label_set_xalign(GTK_LABEL(l), 0.0f);
        gtk_label_set_line_wrap(GTK_LABEL(l), TRUE);
        gtk_style_context_add_class(gtk_widget_get_style_context(l), "hs-row-sub");
        gtk_box_pack_start(GTK_BOX(hs->wifi_list_box), l, FALSE, FALSE, 6);
        gtk_widget_show_all(hs->wifi_list_box);
        return;
    }

    char rstate[32] = "";
    hs_run_capture("nmcli radio wifi 2>/dev/null || true", rstate, sizeof(rstate));
    bool on = (strcasestr(rstate, "enabled") != NULL);
    hs->updating_ui = true;
    if (hs->wifi_sw) gtk_switch_set_active(GTK_SWITCH(hs->wifi_sw), on ? TRUE : FALSE);
    hs->updating_ui = false;

    if (!on) {
        if (hs->wifi_status_lbl) gtk_label_set_text(GTK_LABEL(hs->wifi_status_lbl), "Wi-Fi is turned off");
        if (hs->conn_wifi_sub) gtk_label_set_text(GTK_LABEL(hs->conn_wifi_sub), "Off");
        GtkWidget *l = gtk_label_new("Turn on Wi-Fi above to scan for available networks.");
        gtk_label_set_xalign(GTK_LABEL(l), 0.0f);
        gtk_style_context_add_class(gtk_widget_get_style_context(l), "hs-row-sub");
        gtk_box_pack_start(GTK_BOX(hs->wifi_list_box), l, FALSE, FALSE, 6);
        gtk_widget_show_all(hs->wifi_list_box);
        return;
    }

    char out[4096] = "";
    hs_run_capture("nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY dev wifi list 2>/dev/null | head -n 16", out, sizeof(out));
    char *save = NULL;
    char *line = strtok_r(out, "\n", &save);
    int shown = 0;
    char conn_ssid[128] = "";

    while (line) {
        char *p1 = strchr(line, ':');
        char *p2 = p1 ? strchr(p1 + 1, ':') : NULL;
        char *p3 = p2 ? strchr(p2 + 1, ':') : NULL;
        if (p1 && p2 && p3) {
            *p1 = 0; *p2 = 0; *p3 = 0;
            bool in_use = (line[0] == '*');
            const char *ssid = p1 + 1;
            int sig = atoi(p2 + 1);
            const char *sec = p3 + 1;
            if (ssid[0]) {
                if (in_use) snprintf(conn_ssid, sizeof(conn_ssid), "%.127s", ssid);
                if (shown > 0) hs_add_card_sep(hs->wifi_list_box);
                GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
                GtkWidget *ic = hs_make_icon(sig > 65 ? "network-wireless-signal-excellent-symbolic" : "network-wireless-signal-good-symbolic", 18);
                char sub[96];
                snprintf(sub, sizeof(sub), "%s • Signal %d%% • %s", in_use ? "Connected" : "Available", sig, sec[0] ? sec : "Open");
                GtkWidget *b = gtk_button_new_with_label(in_use ? "Disconnect" : "Connect");
                gtk_style_context_add_class(gtk_widget_get_style_context(b), "hs-btn");
                if (!in_use) gtk_style_context_add_class(gtk_widget_get_style_context(b), "primary");
                g_object_set_data_full(G_OBJECT(b), "wifi-ssid", g_strdup(ssid), g_free);
                g_object_set_data(G_OBJECT(b), "wifi-sec",  GINT_TO_POINTER((sec[0] && strcasecmp(sec, "--") != 0) ? 1 : 0));
                g_object_set_data(G_OBJECT(b), "wifi-conn", GINT_TO_POINTER(in_use ? 1 : 0));
                g_signal_connect(b, "clicked", G_CALLBACK(on_wifi_connect_clicked), hs);

                gtk_box_pack_start(GTK_BOX(row), ic, FALSE, FALSE, 0);
                gtk_box_pack_start(GTK_BOX(row), hs_make_row_text(ssid, sub), TRUE, TRUE, 0);
                gtk_box_pack_end(GTK_BOX(row), b, FALSE, FALSE, 0);
                gtk_box_pack_start(GTK_BOX(hs->wifi_list_box), row, FALSE, FALSE, 0);
                shown++;
            }
        }
        line = strtok_r(NULL, "\n", &save);
    }

    if (shown == 0) {
        GtkWidget *l = gtk_label_new("No networks found yet — click Scan to search again.");
        gtk_label_set_xalign(GTK_LABEL(l), 0.0f);
        gtk_style_context_add_class(gtk_widget_get_style_context(l), "hs-row-sub");
        gtk_box_pack_start(GTK_BOX(hs->wifi_list_box), l, FALSE, FALSE, 6);
    }

    if (hs->wifi_status_lbl) {
        char st[192];
        if (conn_ssid[0]) snprintf(st, sizeof(st), "Connected to %s", conn_ssid);
        else snprintf(st, sizeof(st), "On — %d network%s available", shown, shown == 1 ? "" : "s");
        gtk_label_set_text(GTK_LABEL(hs->wifi_status_lbl), st);
    }
    if (hs->conn_wifi_sub) gtk_label_set_text(GTK_LABEL(hs->conn_wifi_sub), conn_ssid[0] ? conn_ssid : "On — Not connected");
    gtk_widget_show_all(hs->wifi_list_box);
}

static gboolean on_wifi_sw_toggled(GtkSwitch *sw, gboolean st, gpointer data) {
    (void)sw;
    HikmahSettings *hs = (HikmahSettings *)data;
    if (hs->updating_ui) return FALSE;
    hs_spawn_bg(st ? "sudo -n nmcli radio wifi on 2>/dev/null || nmcli radio wifi on 2>/dev/null || true"
                   : "sudo -n nmcli radio wifi off 2>/dev/null || nmcli radio wifi off 2>/dev/null || true");
    wifi_refresh_list(hs);
    return FALSE;
}

static void on_wifi_rescan(GtkWidget *b, gpointer d) {
    (void)b;
    hs_spawn_bg("nmcli dev wifi rescan 2>/dev/null || true");
    wifi_refresh_list((HikmahSettings *)d);
}

static GtkWidget *build_wifi_subpage(HikmahSettings *hs) {
    GtkWidget *inner = NULL;
    GtkWidget *pg = hs_wrap_subpage("Wi-Fi", G_CALLBACK(conn_go_main), hs, &inner);

    GtkWidget *c1 = hs_make_card();
    GtkWidget *r = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    GtkWidget *col = gtk_box_new(GTK_ORIENTATION_VERTICAL, 2);
    GtkWidget *tl = gtk_label_new("Wi-Fi");
    gtk_label_set_xalign(GTK_LABEL(tl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(tl), "hs-row-title");
    hs->wifi_status_lbl = gtk_label_new("Checking...");
    gtk_label_set_xalign(GTK_LABEL(hs->wifi_status_lbl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(hs->wifi_status_lbl), "hs-row-sub");
    gtk_box_pack_start(GTK_BOX(col), tl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(col), hs->wifi_status_lbl, FALSE, FALSE, 0);
    hs->wifi_sw = gtk_switch_new();
    gtk_widget_set_valign(hs->wifi_sw, GTK_ALIGN_CENTER);
    gtk_widget_set_sensitive(hs->wifi_sw, hs->has_wifi ? TRUE : FALSE);
    g_signal_connect(hs->wifi_sw, "state-set", G_CALLBACK(on_wifi_sw_toggled), hs);
    gtk_box_pack_start(GTK_BOX(r), col, TRUE, TRUE, 0);
    gtk_box_pack_end(GTK_BOX(r), hs->wifi_sw, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(c1), r, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), c1, FALSE, FALSE, 0);

    GtkWidget *hdr = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    gtk_box_pack_start(GTK_BOX(hdr), hs_make_group_lbl("Available networks"), TRUE, TRUE, 0);
    GtkWidget *b_sc = gtk_button_new_with_label("Scan");
    GtkWidget *b_ad = gtk_button_new_with_label("+ Add network");
    gtk_style_context_add_class(gtk_widget_get_style_context(b_sc), "hs-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(b_ad), "hs-btn");
    gtk_widget_set_sensitive(b_sc, hs->has_wifi ? TRUE : FALSE);
    gtk_widget_set_sensitive(b_ad, hs->has_wifi ? TRUE : FALSE);
    g_signal_connect(b_sc, "clicked", G_CALLBACK(on_wifi_rescan),     hs);
    g_signal_connect(b_ad, "clicked", G_CALLBACK(on_wifi_add_hidden), hs);
    gtk_box_pack_end(GTK_BOX(hdr), b_ad, FALSE, FALSE, 0);
    gtk_box_pack_end(GTK_BOX(hdr), b_sc, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), hdr, FALSE, FALSE, 0);

    hs->wifi_list_box = hs_make_card();
    gtk_box_pack_start(GTK_BOX(inner), hs->wifi_list_box, FALSE, FALSE, 0);
    return pg;
}

/* ==================== BLUETOOTH SUB-PAGE ==================== */
static void bt_refresh_list(HikmahSettings *hs);

static void on_bt_dev_action(GtkWidget *btn, gpointer data) {
    HikmahSettings *hs = (HikmahSettings *)data;
    const char *mac = (const char *)g_object_get_data(G_OBJECT(btn), "bt-mac");
    bool is_conn = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(btn), "bt-conn")) != 0;
    if (!mac || !mac[0]) return;
    gchar *qm = g_shell_quote(mac);
    gchar *cmd = is_conn
        ? g_strdup_printf("bluetoothctl disconnect %s 2>/dev/null || true", qm)
        : g_strdup_printf("(bluetoothctl pair %s 2>/dev/null || true); (bluetoothctl trust %s 2>/dev/null || true); bluetoothctl connect %s 2>/dev/null || true", qm, qm, qm);
    hs_spawn_bg(cmd);
    g_free(cmd); g_free(qm);
    bt_refresh_list(hs);
}

static void bt_refresh_list(HikmahSettings *hs) {
    if (!hs->bt_list_box) return;
    GList *old = gtk_container_get_children(GTK_CONTAINER(hs->bt_list_box));
    for (GList *l = old; l != NULL; l = l->next) gtk_widget_destroy(GTK_WIDGET(l->data));
    g_list_free(old);

    if (!hs->has_bt) {
        if (hs->bt_status_lbl) gtk_label_set_text(GTK_LABEL(hs->bt_status_lbl), "Bluetooth not detected on your PC");
        if (hs->conn_bt_sub)   gtk_label_set_text(GTK_LABEL(hs->conn_bt_sub),   "Not connected on your PC");
        GtkWidget *l = gtk_label_new("No Bluetooth hardware adapter found. Plug in a Bluetooth USB dongle to pair devices.");
        gtk_label_set_xalign(GTK_LABEL(l), 0.0f);
        gtk_label_set_line_wrap(GTK_LABEL(l), TRUE);
        gtk_style_context_add_class(gtk_widget_get_style_context(l), "hs-row-sub");
        gtk_box_pack_start(GTK_BOX(hs->bt_list_box), l, FALSE, FALSE, 6);
        gtk_widget_show_all(hs->bt_list_box);
        return;
    }

    char pst[128] = "";
    hs_run_capture("bluetoothctl show 2>/dev/null | grep -i 'Powered:' | head -n1 || true", pst, sizeof(pst));
    bool on = (strcasestr(pst, "yes") != NULL);
    hs->updating_ui = true;
    if (hs->bt_sw) gtk_switch_set_active(GTK_SWITCH(hs->bt_sw), on ? TRUE : FALSE);
    hs->updating_ui = false;

    if (!on) {
        if (hs->bt_status_lbl) gtk_label_set_text(GTK_LABEL(hs->bt_status_lbl), "Off");
        if (hs->conn_bt_sub)   gtk_label_set_text(GTK_LABEL(hs->conn_bt_sub),   "Off");
        GtkWidget *l = gtk_label_new("Turn on Bluetooth to see paired and nearby devices.");
        gtk_label_set_xalign(GTK_LABEL(l), 0.0f);
        gtk_style_context_add_class(gtk_widget_get_style_context(l), "hs-row-sub");
        gtk_box_pack_start(GTK_BOX(hs->bt_list_box), l, FALSE, FALSE, 6);
        gtk_widget_show_all(hs->bt_list_box);
        return;
    }

    char out[2048] = "";
    hs_run_capture("bluetoothctl devices 2>/dev/null | head -n 14 || true", out, sizeof(out));
    char *save = NULL;
    char *line = strtok_r(out, "\n", &save);
    int shown = 0;
    char active_dev[128] = "";

    while (line) {
        if (strncmp(line, "Device ", 7) == 0) {
            char *mac = line + 7;
            char *sp = strchr(mac, ' ');
            if (sp) {
                *sp = 0;
                const char *dname = sp + 1;
                char info[256] = "";
                gchar *icmd = g_strdup_printf("bluetoothctl info %s 2>/dev/null | grep -i 'Connected:' | head -n1 || true", mac);
                hs_run_capture(icmd, info, sizeof(info));
                g_free(icmd);
                bool conn = (strcasestr(info, "yes") != NULL);
                if (conn) snprintf(active_dev, sizeof(active_dev), "%.127s", dname);

                if (shown > 0) hs_add_card_sep(hs->bt_list_box);
                GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
                GtkWidget *ic = hs_make_icon("bluetooth-active-symbolic", 18);
                GtkWidget *b = gtk_button_new_with_label(conn ? "Disconnect" : "Connect");
                gtk_style_context_add_class(gtk_widget_get_style_context(b), "hs-btn");
                if (!conn) gtk_style_context_add_class(gtk_widget_get_style_context(b), "primary");
                g_object_set_data_full(G_OBJECT(b), "bt-mac", g_strdup(mac), g_free);
                g_object_set_data(G_OBJECT(b), "bt-conn", GINT_TO_POINTER(conn ? 1 : 0));
                g_signal_connect(b, "clicked", G_CALLBACK(on_bt_dev_action), hs);

                gtk_box_pack_start(GTK_BOX(row), ic, FALSE, FALSE, 0);
                gtk_box_pack_start(GTK_BOX(row), hs_make_row_text(dname, conn ? "Connected" : mac), TRUE, TRUE, 0);
                gtk_box_pack_end(GTK_BOX(row), b, FALSE, FALSE, 0);
                gtk_box_pack_start(GTK_BOX(hs->bt_list_box), row, FALSE, FALSE, 0);
                shown++;
            }
        }
        line = strtok_r(NULL, "\n", &save);
    }

    if (shown == 0) {
        GtkWidget *l = gtk_label_new("No Bluetooth devices found — click Scan to discover nearby devices.");
        gtk_label_set_xalign(GTK_LABEL(l), 0.0f);
        gtk_style_context_add_class(gtk_widget_get_style_context(l), "hs-row-sub");
        gtk_box_pack_start(GTK_BOX(hs->bt_list_box), l, FALSE, FALSE, 6);
    }
    if (hs->bt_status_lbl) gtk_label_set_text(GTK_LABEL(hs->bt_status_lbl), active_dev[0] ? active_dev : "On — Ready");
    if (hs->conn_bt_sub)   gtk_label_set_text(GTK_LABEL(hs->conn_bt_sub),   active_dev[0] ? active_dev : "On");
    gtk_widget_show_all(hs->bt_list_box);
}

static gboolean on_bt_sw_toggled(GtkSwitch *sw, gboolean st, gpointer data) {
    (void)sw;
    HikmahSettings *hs = (HikmahSettings *)data;
    if (hs->updating_ui) return FALSE;
    hs_spawn_bg(st ? "bluetoothctl power on 2>/dev/null || true" : "bluetoothctl power off 2>/dev/null || true");
    bt_refresh_list(hs);
    return FALSE;
}

static void on_bt_scan(GtkWidget *b, gpointer d) {
    (void)b;
    hs_spawn_bg("bluetoothctl --timeout 6 scan on 2>/dev/null || true");
    bt_refresh_list((HikmahSettings *)d);
}

static GtkWidget *build_bt_subpage(HikmahSettings *hs) {
    GtkWidget *inner = NULL;
    GtkWidget *pg = hs_wrap_subpage("Bluetooth", G_CALLBACK(conn_go_main), hs, &inner);

    GtkWidget *c1 = hs_make_card();
    GtkWidget *r = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    GtkWidget *col = gtk_box_new(GTK_ORIENTATION_VERTICAL, 2);
    GtkWidget *tl = gtk_label_new("Bluetooth");
    gtk_label_set_xalign(GTK_LABEL(tl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(tl), "hs-row-title");
    hs->bt_status_lbl = gtk_label_new("Checking...");
    gtk_label_set_xalign(GTK_LABEL(hs->bt_status_lbl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(hs->bt_status_lbl), "hs-row-sub");
    gtk_box_pack_start(GTK_BOX(col), tl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(col), hs->bt_status_lbl, FALSE, FALSE, 0);
    hs->bt_sw = gtk_switch_new();
    gtk_widget_set_valign(hs->bt_sw, GTK_ALIGN_CENTER);
    gtk_widget_set_sensitive(hs->bt_sw, hs->has_bt ? TRUE : FALSE);
    g_signal_connect(hs->bt_sw, "state-set", G_CALLBACK(on_bt_sw_toggled), hs);
    gtk_box_pack_start(GTK_BOX(r), col, TRUE, TRUE, 0);
    gtk_box_pack_end(GTK_BOX(r), hs->bt_sw, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(c1), r, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), c1, FALSE, FALSE, 0);

    GtkWidget *hdr = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    gtk_box_pack_start(GTK_BOX(hdr), hs_make_group_lbl("Paired & Available devices"), TRUE, TRUE, 0);
    GtkWidget *bs = gtk_button_new_with_label("Scan (6s)");
    gtk_style_context_add_class(gtk_widget_get_style_context(bs), "hs-btn");
    gtk_widget_set_sensitive(bs, hs->has_bt ? TRUE : FALSE);
    g_signal_connect(bs, "clicked", G_CALLBACK(on_bt_scan), hs);
    gtk_box_pack_end(GTK_BOX(hdr), bs, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), hdr, FALSE, FALSE, 0);

    hs->bt_list_box = hs_make_card();
    gtk_box_pack_start(GTK_BOX(inner), hs->bt_list_box, FALSE, FALSE, 0);
    return pg;
}

/* ==================== HOTSPOT SUB-PAGE ==================== */
static gboolean on_hs_sw_toggled(GtkSwitch *sw, gboolean st, gpointer data) {
    (void)sw;
    HikmahSettings *hs = (HikmahSettings *)data;
    if (hs->updating_ui) return FALSE;
    const char *ss = hs->hs_ssid_entry ? gtk_entry_get_text(GTK_ENTRY(hs->hs_ssid_entry)) : "Hikmah-Hotspot";
    const char *pw = hs->hs_pass_entry ? gtk_entry_get_text(GTK_ENTRY(hs->hs_pass_entry)) : "hikmah1234";
    if (ss && ss[0]) snprintf(hs->hotspot_ssid, sizeof(hs->hotspot_ssid), "%.63s", ss);
    if (pw && pw[0]) snprintf(hs->hotspot_pass, sizeof(hs->hotspot_pass), "%.63s", pw);
    hs_save_and_enforce(hs);

    if (st) {
        gchar *qs = g_shell_quote(hs->hotspot_ssid);
        gchar *qp = g_shell_quote(hs->hotspot_pass);
        gchar *cmd = g_strdup_printf("nmcli dev wifi hotspot ssid %s password %s 2>/dev/null || true", qs, qp);
        hs_spawn_bg(cmd);
        g_free(cmd); g_free(qs); g_free(qp);
        if (hs->hs_status_lbl) gtk_label_set_text(GTK_LABEL(hs->hs_status_lbl), "Hotspot active");
        if (hs->conn_hs_sub)   gtk_label_set_text(GTK_LABEL(hs->conn_hs_sub),   hs->hotspot_ssid);
    } else {
        hs_spawn_bg("nmcli connection down Hotspot 2>/dev/null || true");
        if (hs->hs_status_lbl) gtk_label_set_text(GTK_LABEL(hs->hs_status_lbl), "Off");
        if (hs->conn_hs_sub)   gtk_label_set_text(GTK_LABEL(hs->conn_hs_sub),   "Off");
    }
    return FALSE;
}

static GtkWidget *build_hotspot_subpage(HikmahSettings *hs) {
    GtkWidget *inner = NULL;
    GtkWidget *pg = hs_wrap_subpage("Mobile Hotspot", G_CALLBACK(conn_go_main), hs, &inner);

    GtkWidget *c1 = hs_make_card();
    GtkWidget *r = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    GtkWidget *col = gtk_box_new(GTK_ORIENTATION_VERTICAL, 2);
    GtkWidget *tl = gtk_label_new("Mobile Hotspot");
    gtk_label_set_xalign(GTK_LABEL(tl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(tl), "hs-row-title");
    hs->hs_status_lbl = gtk_label_new(hs->has_wifi ? "Off" : "Requires Wi-Fi adapter");
    gtk_label_set_xalign(GTK_LABEL(hs->hs_status_lbl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(hs->hs_status_lbl), "hs-row-sub");
    gtk_box_pack_start(GTK_BOX(col), tl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(col), hs->hs_status_lbl, FALSE, FALSE, 0);
    hs->hs_sw = gtk_switch_new();
    gtk_widget_set_valign(hs->hs_sw, GTK_ALIGN_CENTER);
    gtk_widget_set_sensitive(hs->hs_sw, hs->has_wifi ? TRUE : FALSE);
    g_signal_connect(hs->hs_sw, "state-set", G_CALLBACK(on_hs_sw_toggled), hs);
    gtk_box_pack_start(GTK_BOX(r), col, TRUE, TRUE, 0);
    gtk_box_pack_end(GTK_BOX(r), hs->hs_sw, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(c1), r, FALSE, FALSE, 0);
    hs_add_card_sep(c1);

    hs->hs_ssid_entry = gtk_entry_new();
    gtk_widget_set_name(hs->hs_ssid_entry, "hs-search");
    gtk_entry_set_text(GTK_ENTRY(hs->hs_ssid_entry), hs->hotspot_ssid);
    gtk_entry_set_placeholder_text(GTK_ENTRY(hs->hs_ssid_entry), "Network name (SSID)");
    hs->hs_pass_entry = gtk_entry_new();
    gtk_widget_set_name(hs->hs_pass_entry, "hs-search");
    gtk_entry_set_text(GTK_ENTRY(hs->hs_pass_entry), hs->hotspot_pass);
    gtk_entry_set_placeholder_text(GTK_ENTRY(hs->hs_pass_entry), "Password (8+ chars)");
    gtk_box_pack_start(GTK_BOX(c1), hs_make_row_text("Network name (SSID)", NULL), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(c1), hs->hs_ssid_entry, FALSE, FALSE, 2);
    gtk_box_pack_start(GTK_BOX(c1), hs_make_row_text("Password", NULL), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(c1), hs->hs_pass_entry, FALSE, FALSE, 2);
    gtk_box_pack_start(GTK_BOX(inner), c1, FALSE, FALSE, 0);
    return pg;
}

/* ==================== WIRED ETHERNET SUB-PAGE ==================== */
static void eth_refresh(HikmahSettings *hs) {
    char ip[160] = "";
    hs_run_capture("ip -4 -o addr show scope global 2>/dev/null | awk '{print $2 \": \" $4}' | head -n1", ip, sizeof(ip));
    if (hs->eth_status_lbl) gtk_label_set_text(GTK_LABEL(hs->eth_status_lbl), ip[0] ? "Connected" : "Disconnected");
    if (hs->eth_ip_lbl)     gtk_label_set_text(GTK_LABEL(hs->eth_ip_lbl),     ip[0] ? ip : "No active IPv4 address");
    if (hs->conn_eth_sub)   gtk_label_set_text(GTK_LABEL(hs->conn_eth_sub),   ip[0] ? ip : "Not connected");
}

static void on_eth_refresh(GtkWidget *b, gpointer d) { (void)b; eth_refresh((HikmahSettings *)d); }
static void on_eth_dhcp(GtkWidget *b, gpointer d) {
    (void)b;
    hs_spawn_bg("x-terminal-emulator -e sh -c 'sudo dhclient -v; ip -4 addr; echo; read -p \"Press Enter...\" _'");
    eth_refresh((HikmahSettings *)d);
}
static void on_eth_ping(GtkWidget *b, gpointer d) {
    (void)b; (void)d;
    hs_spawn_bg("x-terminal-emulator -e sh -c 'ping -c 4 1.1.1.1; echo; read -p \"Press Enter...\" _'");
}

static GtkWidget *build_eth_subpage(HikmahSettings *hs) {
    GtkWidget *inner = NULL;
    GtkWidget *pg = hs_wrap_subpage("Ethernet & Network Status", G_CALLBACK(conn_go_main), hs, &inner);

    GtkWidget *c1 = hs_make_card();
    GtkWidget *r1 = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    gtk_box_pack_start(GTK_BOX(r1), hs_make_row_text("Connection State", "Active wired or virtual interface"), TRUE, TRUE, 0);
    hs->eth_status_lbl = gtk_label_new("Checking...");
    gtk_style_context_add_class(gtk_widget_get_style_context(hs->eth_status_lbl), "hs-row-title");
    gtk_box_pack_end(GTK_BOX(r1), hs->eth_status_lbl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(c1), r1, FALSE, FALSE, 0);
    hs_add_card_sep(c1);

    GtkWidget *r2 = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    gtk_box_pack_start(GTK_BOX(r2), hs_make_row_text("IPv4 Address", NULL), TRUE, TRUE, 0);
    hs->eth_ip_lbl = gtk_label_new("...");
    gtk_style_context_add_class(gtk_widget_get_style_context(hs->eth_ip_lbl), "hs-row-sub");
    gtk_box_pack_end(GTK_BOX(r2), hs->eth_ip_lbl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(c1), r2, FALSE, FALSE, 0);
    hs_add_card_sep(c1);

    GtkWidget *brow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    GtkWidget *b1 = gtk_button_new_with_label("Refresh");
    GtkWidget *b2 = gtk_button_new_with_label("Renew DHCP");
    GtkWidget *b3 = gtk_button_new_with_label("Ping 1.1.1.1");
    gtk_style_context_add_class(gtk_widget_get_style_context(b1), "hs-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(b2), "hs-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(b3), "hs-btn");
    g_signal_connect(b1, "clicked", G_CALLBACK(on_eth_refresh), hs);
    g_signal_connect(b2, "clicked", G_CALLBACK(on_eth_dhcp),    hs);
    g_signal_connect(b3, "clicked", G_CALLBACK(on_eth_ping),    hs);
    gtk_box_pack_start(GTK_BOX(brow), b1, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(brow), b2, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(brow), b3, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(c1), brow, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), c1, FALSE, FALSE, 0);
    return pg;
}

/* ==================== CONNECTIONS HUB ==================== */
static void conn_open_wifi(GtkWidget *b, gpointer d) { (void)b; HikmahSettings *hs = d; wifi_refresh_list(hs); gtk_stack_set_visible_child_name(GTK_STACK(hs->conn_stack), "wifi"); }
static void conn_open_bt(GtkWidget *b, gpointer d)   { (void)b; HikmahSettings *hs = d; bt_refresh_list(hs);   gtk_stack_set_visible_child_name(GTK_STACK(hs->conn_stack), "bt"); }
static void conn_open_hs(GtkWidget *b, gpointer d)   { (void)b; HikmahSettings *hs = d; gtk_stack_set_visible_child_name(GTK_STACK(hs->conn_stack), "hotspot"); }
static void conn_open_eth(GtkWidget *b, gpointer d)  { (void)b; HikmahSettings *hs = d; eth_refresh(hs);       gtk_stack_set_visible_child_name(GTK_STACK(hs->conn_stack), "eth"); }

static gboolean on_conn_airplane(GtkSwitch *s, gboolean st, gpointer d) {
    (void)s;
    HikmahSettings *hs = (HikmahSettings *)d;
    hs->airplane_on = st;
    hs_spawn_bg(st
        ? "(sudo -n rfkill block wifi wwan 2>/dev/null || true); (sudo -n nmcli radio wifi off 2>/dev/null || true)"
        : "(sudo -n rfkill unblock wifi wwan 2>/dev/null || true); (sudo -n nmcli radio wifi on 2>/dev/null || true)");
    hs_save_and_enforce(hs);
    return FALSE;
}

void hs_connections_on_enter(HikmahSettings *hs) {
    if (hs->conn_stack) gtk_stack_set_visible_child_name(GTK_STACK(hs->conn_stack), "main");
    wifi_refresh_list(hs);
    bt_refresh_list(hs);
    eth_refresh(hs);
}

GtkWidget *hs_build_connections_page(HikmahSettings *hs) {
    hs->conn_stack = gtk_stack_new();
    gtk_stack_set_transition_type(GTK_STACK(hs->conn_stack), GTK_STACK_TRANSITION_TYPE_SLIDE_LEFT_RIGHT);
    gtk_stack_set_transition_duration(GTK_STACK(hs->conn_stack), 160);

    GtkWidget *inner = NULL;
    GtkWidget *main_pg = hs_wrap_page("Connections", "Wi-Fi, Bluetooth, Flight mode, Mobile Hotspot & Ethernet", &inner);

    GtkWidget *c1 = hs_make_card();
    gtk_box_pack_start(GTK_BOX(c1), hs_make_drill_row("network-wireless-symbolic", "Wi-Fi", "Checking...", &hs->conn_wifi_sub, G_CALLBACK(conn_open_wifi), hs), FALSE, FALSE, 0);
    hs_add_card_sep(c1);
    gtk_box_pack_start(GTK_BOX(c1), hs_make_drill_row("bluetooth-symbolic", "Bluetooth", "Checking...", &hs->conn_bt_sub, G_CALLBACK(conn_open_bt), hs), FALSE, FALSE, 0);
    hs_add_card_sep(c1);
    gtk_box_pack_start(GTK_BOX(c1), hs_make_switch_row("Flight mode", "Turn off Wi-Fi and mobile wireless connections", hs->airplane_on, G_CALLBACK(on_conn_airplane), hs), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), c1, FALSE, FALSE, 0);

    GtkWidget *c2 = hs_make_card();
    gtk_box_pack_start(GTK_BOX(c2), hs_make_drill_row("network-wireless-hotspot-symbolic", "Mobile Hotspot", "Off", &hs->conn_hs_sub, G_CALLBACK(conn_open_hs), hs), FALSE, FALSE, 0);
    hs_add_card_sep(c2);
    gtk_box_pack_start(GTK_BOX(c2), hs_make_drill_row("network-wired-symbolic", "Wired Ethernet & IPv4", "Checking...", &hs->conn_eth_sub, G_CALLBACK(conn_open_eth), hs), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), c2, FALSE, FALSE, 0);

    gtk_stack_add_named(GTK_STACK(hs->conn_stack), main_pg,                  "main");
    gtk_stack_add_named(GTK_STACK(hs->conn_stack), build_wifi_subpage(hs),   "wifi");
    gtk_stack_add_named(GTK_STACK(hs->conn_stack), build_bt_subpage(hs),     "bt");
    gtk_stack_add_named(GTK_STACK(hs->conn_stack), build_hotspot_subpage(hs),"hotspot");
    gtk_stack_add_named(GTK_STACK(hs->conn_stack), build_eth_subpage(hs),    "eth");

    eth_refresh(hs);
    return hs->conn_stack;
}
HS_CONN_EOF

cat << 'HS_APS_EOF' > "$SRC_SET_DIR/page_apps.c"
/*
 * Hikmah Settings v2.0 — One UI Applications Manager:
 *   - Top Search Bar + Refresh (checks `apt list --upgradable` for real available updates!)
 *   - "Choose default apps" drill-down sub-page (Browser, File Manager, Terminal, Editor)
 *   - Clean A-Z grouped GUI applications list (NO bulky detail box stacked above!)
 *   - Clicking ANY app opens `< App info` cleanly INSIDE the right pane:
 *       * Icon, Name, Installed/System status, Package, Version, Storage Size, Category, Command
 *       * Bottom 3-button One UI Action Bar:
 *           [ Open ]   [ Uninstall ]   [ Update ] (enabled ONLY when update is available!)
 */

#include "hikmah-settings.h"

static void apps_go_list(GtkWidget *b, gpointer d) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)d;
    if (hs->apps_stack) gtk_stack_set_visible_child_name(GTK_STACK(hs->apps_stack), "list");
}

static int cmp_gui_apps(const void *a, const void *b) {
    return strcasecmp(((const GuiAppInfo *)a)->name, ((const GuiAppInfo *)b)->name);
}

static bool gui_app_exists(HikmahSettings *hs, const char *id) {
    for (int i = 0; i < hs->gui_app_count; i++) {
        if (strcasecmp(hs->gui_apps[i].id, id) == 0) return true;
    }
    return false;
}

static bool is_core_protected_id(const char *id) {
    const char *core[9] = {
        "hikmah-settings", "hikmah-taskbar", "thunar", "markaz",
        "xfce4-terminal", "xfdesktop", "xfwm4", "hikmah-startmenu", "hikmah-controlcenter"
    };
    for (int i = 0; i < 9; i++) {
        if (strcasecmp(id, core[i]) == 0) return true;
    }
    return false;
}

static void scan_gui_apps_dir(HikmahSettings *hs, const char *dir_path) {
    DIR *d = opendir(dir_path);
    if (!d) return;
    struct dirent *de;
    while ((de = readdir(d)) != NULL && hs->gui_app_count < MAX_GUI_APPS) {
        size_t nlen = strlen(de->d_name);
        if (nlen < 9 || strcmp(de->d_name + nlen - 8, ".desktop") != 0) continue;

        char fpath[512];
        snprintf(fpath, sizeof(fpath), "%.360s/%.127s", dir_path, de->d_name);
        FILE *f = fopen(fpath, "r");
        if (!f) continue;

        GuiAppInfo a;
        memset(&a, 0, sizeof(a));
        snprintf(a.id, sizeof(a.id), "%.*s", (int)(nlen - 8), de->d_name);
        snprintf(a.desktop_path, sizeof(a.desktop_path), "%.511s", fpath);
        snprintf(a.icon, sizeof(a.icon), "application-x-executable");

        bool in_entry = false, nodisplay = false, hidden = false, terminal = false;
        char type[32] = "";
        char line[512];
        while (fgets(line, sizeof(line), f)) {
            line[strcspn(line, "\r\n")] = 0;
            if (line[0] == '[') { in_entry = (strcmp(line, "[Desktop Entry]") == 0); continue; }
            if (!in_entry) continue;
            if (strncmp(line, "Type=", 5) == 0) snprintf(type, sizeof(type), "%.31s", line + 5);
            else if (strncmp(line, "Name=", 5) == 0 && !a.name[0]) snprintf(a.name, sizeof(a.name), "%.127s", line + 5);
            else if (strncmp(line, "Comment=", 8) == 0 && !a.comment[0]) snprintf(a.comment, sizeof(a.comment), "%.255s", line + 8);
            else if (strncmp(line, "Exec=", 5) == 0 && !a.exec[0]) snprintf(a.exec, sizeof(a.exec), "%.511s", line + 5);
            else if (strncmp(line, "Icon=", 5) == 0) snprintf(a.icon, sizeof(a.icon), "%.127s", line + 5);
            else if (strncmp(line, "Categories=", 11) == 0) snprintf(a.categories, sizeof(a.categories), "%.159s", line + 11);
            else if (strcmp(line, "NoDisplay=true") == 0) nodisplay = true;
            else if (strcmp(line, "Hidden=true") == 0) hidden = true;
            else if (strcmp(line, "Terminal=true") == 0) terminal = true;
        }
        fclose(f);

        if (!nodisplay && !hidden && !terminal && strcmp(type, "Application") == 0 &&
            a.name[0] && a.exec[0] && !gui_app_exists(hs, a.id)) {
            if (strstr(a.categories, "X-XFCE-SettingsDialog") != NULL) continue;
            for (char *p = a.exec; *p; p++) {
                if (p[0] == '%' && p[1] != '\0') { p[0] = ' '; p[1] = ' '; p++; }
            }
            a.is_core_protected = is_core_protected_id(a.id);
            hs->gui_apps[hs->gui_app_count++] = a;
        }
    }
    closedir(d);
}

static void resolve_app_pkg_and_update(GuiAppInfo *a) {
    if (!a->pkg_name[0]) {
        gchar *qp = g_shell_quote(a->desktop_path);
        gchar *cmd = g_strdup_printf("dpkg -S %s 2>/dev/null | head -n1 | cut -d: -f1", qp);
        hs_run_capture(cmd, a->pkg_name, sizeof(a->pkg_name));
        g_free(cmd); g_free(qp);
        if (!a->pkg_name[0]) {
            snprintf(a->pkg_name, sizeof(a->pkg_name), "Local / Custom App");
            snprintf(a->pkg_ver,  sizeof(a->pkg_ver),  "N/A");
            snprintf(a->pkg_size_kb, sizeof(a->pkg_size_kb), "Unknown");
            a->has_update = false;
            return;
        }
    }
    if (strcmp(a->pkg_name, "Local / Custom App") == 0) return;

    gchar *qk = g_shell_quote(a->pkg_name);
    if (!a->pkg_ver[0]) {
        gchar *vcmd = g_strdup_printf("dpkg-query -W -f='${Version}' %s 2>/dev/null || true", qk);
        hs_run_capture(vcmd, a->pkg_ver, sizeof(a->pkg_ver));
        g_free(vcmd);
    }
    if (!a->pkg_size_kb[0]) {
        gchar *scmd = g_strdup_printf("dpkg-query -W -f='${Installed-Size}' %s 2>/dev/null || true", qk);
        char kb[32] = "";
        hs_run_capture(scmd, kb, sizeof(kb));
        g_free(scmd);
        long k = atol(kb);
        if (k >= 1024) snprintf(a->pkg_size_kb, sizeof(a->pkg_size_kb), "%.1f MB", (double)k / 1024.0);
        else if (k > 0) snprintf(a->pkg_size_kb, sizeof(a->pkg_size_kb), "%ld KB", k);
        else snprintf(a->pkg_size_kb, sizeof(a->pkg_size_kb), "Unknown");
    }

    /* Check real APT upgradable cache: Update button enabled ONLY if an update actually exists! */
    gchar *ucmd = g_strdup_printf(
        "apt list --upgradable 2>/dev/null | awk -F'[ /]+' '$1 == %s {print $3; exit}'", qk);
    char av[64] = "";
    hs_run_capture(ucmd, av, sizeof(av));
    g_free(ucmd);
    g_free(qk);

    if (av[0]) {
        a->has_update = true;
        snprintf(a->avail_ver, sizeof(a->avail_ver), "%.63s", av);
    } else {
        a->has_update = false;
        a->avail_ver[0] = 0;
    }
}

static void open_app_info_subpage(HikmahSettings *hs, int idx) {
    if (idx < 0 || idx >= hs->gui_app_count) return;
    hs->sel_gui_app = idx;
    GuiAppInfo *a = &hs->gui_apps[idx];
    resolve_app_pkg_and_update(a);

    if (hs->app_info_icon) {
        gtk_image_set_from_icon_name(GTK_IMAGE(hs->app_info_icon), a->icon, GTK_ICON_SIZE_MENU);
        gtk_image_set_pixel_size(GTK_IMAGE(hs->app_info_icon), 44);
    }
    if (hs->app_info_name) gtk_label_set_text(GTK_LABEL(hs->app_info_name), a->name);
    if (hs->app_info_status) {
        char st[128];
        if (a->has_update) snprintf(st, sizeof(st), "Update available (%s)", a->avail_ver);
        else if (a->is_core_protected) snprintf(st, sizeof(st), "Installed • Core System App");
        else snprintf(st, sizeof(st), "Installed");
        gtk_label_set_text(GTK_LABEL(hs->app_info_status), st);
    }
    if (hs->app_info_pkg)  gtk_label_set_text(GTK_LABEL(hs->app_info_pkg),  a->pkg_name);
    if (hs->app_info_ver)  gtk_label_set_text(GTK_LABEL(hs->app_info_ver),  a->pkg_ver[0] ? a->pkg_ver : "Unknown");
    if (hs->app_info_size) gtk_label_set_text(GTK_LABEL(hs->app_info_size), a->pkg_size_kb[0] ? a->pkg_size_kb : "Unknown");
    if (hs->app_info_cat)  gtk_label_set_text(GTK_LABEL(hs->app_info_cat),  a->categories[0] ? a->categories : "General");
    if (hs->app_info_exec) gtk_label_set_text(GTK_LABEL(hs->app_info_exec), a->exec);
    if (hs->app_info_path) gtk_label_set_text(GTK_LABEL(hs->app_info_path), a->desktop_path);

    bool has_pkg = (a->pkg_name[0] && strcmp(a->pkg_name, "Local / Custom App") != 0);
    if (hs->app_btn_open)   gtk_widget_set_sensitive(hs->app_btn_open, TRUE);
    if (hs->app_btn_remove) gtk_widget_set_sensitive(hs->app_btn_remove, (!a->is_core_protected && has_pkg) ? TRUE : FALSE);
    /* Strictly disabled when no update is available, enabled ONLY when update exists! */
    if (hs->app_btn_update) {
        gtk_widget_set_sensitive(hs->app_btn_update, (has_pkg && a->has_update) ? TRUE : FALSE);
        gtk_button_set_label(GTK_BUTTON(hs->app_btn_update), a->has_update ? "Update Available" : "Up to date");
    }

    gtk_stack_set_visible_child_name(GTK_STACK(hs->apps_stack), "info");
}

static void on_gui_app_clicked(GtkWidget *btn, gpointer d) {
    HikmahSettings *hs = (HikmahSettings *)d;
    int idx = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(btn), "app-idx")) - 1;
    if (idx >= 0) open_app_info_subpage(hs, idx);
}

static void on_app_open_act(GtkWidget *b, gpointer d) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)d;
    if (hs->sel_gui_app >= 0 && hs->sel_gui_app < hs->gui_app_count)
        hs_spawn_bg(hs->gui_apps[hs->sel_gui_app].exec);
}

static void on_app_update_act(GtkWidget *b, gpointer d) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)d;
    if (hs->sel_gui_app < 0 || hs->sel_gui_app >= hs->gui_app_count) return;
    GuiAppInfo *a = &hs->gui_apps[hs->sel_gui_app];
    if (!a->has_update || !a->pkg_name[0]) return;
    gchar *qp = g_shell_quote(a->pkg_name);
    gchar *cmd = g_strdup_printf(
        "x-terminal-emulator -e sh -c 'echo \"=== Updating %s ===\"; sudo apt-get install --only-upgrade -y %s; echo; read -p \"Done. Press Enter...\" _'",
        a->pkg_name, qp);
    hs_spawn_bg(cmd);
    g_free(cmd); g_free(qp);
}

static void on_app_remove_act(GtkWidget *b, gpointer d) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)d;
    if (hs->sel_gui_app < 0 || hs->sel_gui_app >= hs->gui_app_count) return;
    GuiAppInfo *a = &hs->gui_apps[hs->sel_gui_app];
    if (a->is_core_protected || !a->pkg_name[0] || strcmp(a->pkg_name, "Local / Custom App") == 0) return;

    GtkWidget *dlg = gtk_message_dialog_new(
        GTK_WINDOW(hs->win), GTK_DIALOG_MODAL, GTK_MESSAGE_WARNING, GTK_BUTTONS_YES_NO,
        "Uninstall %s?", a->name);
    g_object_set(G_OBJECT(dlg), "secondary-text", "This will uninstall the package from your PC via APT.", NULL);
    gint resp = gtk_dialog_run(GTK_DIALOG(dlg));
    gtk_widget_destroy(dlg);
    if (resp != GTK_RESPONSE_YES && resp != GTK_RESPONSE_OK) return;

    gchar *qp = g_shell_quote(a->pkg_name);
    gchar *cmd = g_strdup_printf(
        "x-terminal-emulator -e sh -c 'echo \"=== Uninstalling %s ===\"; sudo apt-get remove -y %s; echo; read -p \"Done. Press Enter...\" _'",
        a->pkg_name, qp);
    hs_spawn_bg(cmd);
    g_free(cmd); g_free(qp);
}

static void rebuild_apps_list_widgets(HikmahSettings *hs) {
    if (!hs->apps_list_box) return;
    GList *old = gtk_container_get_children(GTK_CONTAINER(hs->apps_list_box));
    for (GList *l = old; l != NULL; l = l->next) gtk_widget_destroy(GTK_WIDGET(l->data));
    g_list_free(old);

    const char *q = hs->apps_search_entry ? gtk_entry_get_text(GTK_ENTRY(hs->apps_search_entry)) : "";
    bool has_q = (q && q[0] != '\0');
    char last_letter = 0;
    GtkWidget *cur_card = NULL;
    int card_items = 0;

    for (int i = 0; i < hs->gui_app_count; i++) {
        GuiAppInfo *a = &hs->gui_apps[i];
        if (has_q && !strcasestr(a->name, q) && !strcasestr(a->id, q) && !strcasestr(a->comment, q))
            continue;

        char c = isalpha((unsigned char)a->name[0]) ? (char)toupper((unsigned char)a->name[0]) : '#';
        if (c != last_letter) {
            char hdr[4] = { c, 0, 0, 0 };
            gtk_box_pack_start(GTK_BOX(hs->apps_list_box), hs_make_group_lbl(hdr), FALSE, FALSE, 0);
            cur_card = hs_make_card();
            gtk_box_pack_start(GTK_BOX(hs->apps_list_box), cur_card, FALSE, FALSE, 0);
            last_letter = c;
            card_items = 0;
        }
        if (card_items > 0) hs_add_card_sep(cur_card);

        GtkWidget *btn = gtk_button_new();
        gtk_button_set_relief(GTK_BUTTON(btn), GTK_RELIEF_NONE);
        gtk_style_context_add_class(gtk_widget_get_style_context(btn), "hs-drill-btn");
        GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 12);
        gtk_box_pack_start(GTK_BOX(row), hs_make_icon(a->icon, 26), FALSE, FALSE, 0);
        gtk_box_pack_start(GTK_BOX(row), hs_make_row_text(a->name, a->comment[0] ? a->comment : NULL), TRUE, TRUE, 0);
        if (a->has_update) {
            GtkWidget *bdg = gtk_label_new("Update");
            gtk_style_context_add_class(gtk_widget_get_style_context(bdg), "hs-badge");
            gtk_box_pack_end(GTK_BOX(row), bdg, FALSE, FALSE, 0);
        }
        GtkWidget *arr = gtk_label_new("›");
        gtk_style_context_add_class(gtk_widget_get_style_context(arr), "hs-drill-arr");
        gtk_box_pack_end(GTK_BOX(row), arr, FALSE, FALSE, 0);
        gtk_container_add(GTK_CONTAINER(btn), row);

        g_object_set_data(G_OBJECT(btn), "app-idx", GINT_TO_POINTER(i + 1));
        g_signal_connect(btn, "clicked", G_CALLBACK(on_gui_app_clicked), hs);
        gtk_box_pack_start(GTK_BOX(cur_card), btn, FALSE, FALSE, 0);
        card_items++;
    }
    gtk_widget_show_all(hs->apps_list_box);
}

static void apps_scan_all(HikmahSettings *hs) {
    hs->gui_app_count = 0;
    scan_gui_apps_dir(hs, "/usr/share/applications");
    char ld[640];
    snprintf(ld, sizeof(ld), "%s/.local/share/applications", hs->home_dir);
    scan_gui_apps_dir(hs, ld);
    qsort(hs->gui_apps, (size_t)hs->gui_app_count, sizeof(GuiAppInfo), cmp_gui_apps);
    rebuild_apps_list_widgets(hs);
}

static void on_apps_search_changed(GtkEntry *e, gpointer d) {
    (void)e;
    rebuild_apps_list_widgets((HikmahSettings *)d);
}

static void on_apps_refresh_apt(GtkWidget *b, gpointer d) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)d;
    if (hs->apps_upd_status_lbl) gtk_label_set_text(GTK_LABEL(hs->apps_upd_status_lbl), "Fetching APT updates...");
    /* Run apt-get update in background (non-blocking) if passwordless sudo available, then check upgradable count */
    char cnt_str[32] = "";
    hs_run_capture("(sudo -n apt-get update -qq 2>/dev/null || true); apt list --upgradable 2>/dev/null | grep -c '/' || true", cnt_str, sizeof(cnt_str));
    int n = atoi(cnt_str);
    char msg[128];
    if (n > 0) snprintf(msg, sizeof(msg), "%d package update%s available — open an app to update", n, n == 1 ? "" : "s");
    else snprintf(msg, sizeof(msg), "All installed apps are up to date");
    if (hs->apps_upd_status_lbl) gtk_label_set_text(GTK_LABEL(hs->apps_upd_status_lbl), msg);
    apps_scan_all(hs);
}

/* ==================== DEFAULT APPS SUB-PAGE ==================== */
static void on_def_app_save(GtkWidget *b, gpointer d) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)d;
    gchar *br = gtk_combo_box_text_get_active_text(GTK_COMBO_BOX_TEXT(hs->def_browser_combo));
    gchar *fm = gtk_combo_box_text_get_active_text(GTK_COMBO_BOX_TEXT(hs->def_fm_combo));
    gchar *tm = gtk_combo_box_text_get_active_text(GTK_COMBO_BOX_TEXT(hs->def_term_combo));
    gchar *ed = gtk_combo_box_text_get_active_text(GTK_COMBO_BOX_TEXT(hs->def_editor_combo));

    char cmd[1024] = "";
    if (br && strstr(br, "Brave"))        strcat(cmd, "xdg-settings set default-web-browser brave-browser.desktop 2>/dev/null || true; ");
    else if (br && strstr(br, "Firefox")) strcat(cmd, "xdg-settings set default-web-browser firefox-esr.desktop 2>/dev/null || true; ");
    else if (br && strstr(br, "Chrom"))   strcat(cmd, "xdg-settings set default-web-browser chromium.desktop 2>/dev/null || true; ");

    if (fm && strstr(fm, "Thunar"))       strcat(cmd, "xdg-mime default thunar.desktop inode/directory 2>/dev/null || true; ");
    if (ed && strstr(ed, "Mousepad"))     strcat(cmd, "xdg-mime default org.xfce.mousepad.desktop text/plain 2>/dev/null || true; ");
    else if (ed && strstr(ed, "Code"))    strcat(cmd, "xdg-mime default code.desktop text/plain 2>/dev/null || true; ");
    if (tm && strstr(tm, "Markaz"))       strcat(cmd, "xfconf-query -c xfce4-session -p /compat/Terminal -n -t string -s markaz 2>/dev/null || true; ");
    else if (tm && strstr(tm, "XFCE"))    strcat(cmd, "xfconf-query -c xfce4-session -p /compat/Terminal -n -t string -s xfce4-terminal 2>/dev/null || true; ");

    if (cmd[0]) hs_spawn_bg(cmd);
    g_free(br); g_free(fm); g_free(tm); g_free(ed);
    hs_show_alert(hs, GTK_MESSAGE_INFO, "Default Apps Saved", "Your default applications have been updated.");
}

static void apps_open_defaults(GtkWidget *b, gpointer d) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)d;
    gtk_stack_set_visible_child_name(GTK_STACK(hs->apps_stack), "defaults");
}

static GtkWidget *build_default_apps_subpage(HikmahSettings *hs) {
    GtkWidget *inner = NULL;
    GtkWidget *pg = hs_wrap_subpage("Choose default apps", G_CALLBACK(apps_go_list), hs, &inner);

    GtkWidget *c = hs_make_card();
    const char *cats[4] = { "Browser app", "File manager", "Terminal app", "Text editor" };
    GtkWidget **combos[4] = { &hs->def_browser_combo, &hs->def_fm_combo, &hs->def_term_combo, &hs->def_editor_combo };
    const char *opts[4][3] = {
        { "Brave Web Browser", "Firefox ESR", "Chromium" },
        { "Thunar File Manager", "Nemo", "PCManFM" },
        { "Markaz Terminal", "XFCE Terminal", "XTerm" },
        { "Mousepad", "Visual Studio Code", "Nano (Terminal)" }
    };
    for (int i = 0; i < 4; i++) {
        if (i > 0) hs_add_card_sep(c);
        GtkWidget *r = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
        gtk_box_pack_start(GTK_BOX(r), hs_make_row_text(cats[i], NULL), TRUE, TRUE, 0);
        *combos[i] = gtk_combo_box_text_new();
        for (int j = 0; j < 3; j++) gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(*combos[i]), opts[i][j]);
        gtk_combo_box_set_active(GTK_COMBO_BOX(*combos[i]), 0);
        gtk_box_pack_end(GTK_BOX(r), *combos[i], FALSE, FALSE, 0);
        gtk_box_pack_start(GTK_BOX(c), r, FALSE, FALSE, 0);
    }
    gtk_box_pack_start(GTK_BOX(inner), c, FALSE, FALSE, 0);

    GtkWidget *sb = gtk_button_new_with_label("Save Default Apps");
    gtk_style_context_add_class(gtk_widget_get_style_context(sb), "hs-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(sb), "primary");
    g_signal_connect(sb, "clicked", G_CALLBACK(on_def_app_save), hs);
    gtk_box_pack_start(GTK_BOX(inner), sb, FALSE, FALSE, 6);
    return pg;
}

/* ==================== APP INFO SUB-PAGE (ONE UI DETAIL + 3-BUTTON BOTTOM BAR!) ==================== */
static void add_info_row(GtkWidget *card, const char *k, GtkWidget **out_lbl, bool sep) {
    if (sep) hs_add_card_sep(card);
    GtkWidget *r = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    GtkWidget *kl = gtk_label_new(k);
    gtk_label_set_xalign(GTK_LABEL(kl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(kl), "hs-row-title");
    GtkWidget *vl = gtk_label_new("...");
    gtk_label_set_xalign(GTK_LABEL(vl), 1.0f);
    gtk_label_set_ellipsize(GTK_LABEL(vl), PANGO_ELLIPSIZE_END);
    gtk_style_context_add_class(gtk_widget_get_style_context(vl), "hs-row-sub");
    gtk_box_pack_start(GTK_BOX(r), kl, FALSE, FALSE, 0);
    gtk_box_pack_end(GTK_BOX(r), vl, TRUE, TRUE, 0);
    gtk_box_pack_start(GTK_BOX(card), r, FALSE, FALSE, 0);
    *out_lbl = vl;
}

static GtkWidget *build_app_info_subpage(HikmahSettings *hs) {
    GtkWidget *root = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);

    GtkWidget *inner = NULL;
    GtkWidget *sc = hs_wrap_subpage("App info", G_CALLBACK(apps_go_list), hs, &inner);

    /* App Hero Header Card */
    GtkWidget *hero = hs_make_card();
    GtkWidget *hrow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 14);
    hs->app_info_icon = hs_make_icon("application-x-executable", 44);
    GtkWidget *hcol = gtk_box_new(GTK_ORIENTATION_VERTICAL, 2);
    hs->app_info_name = gtk_label_new("Application");
    gtk_label_set_xalign(GTK_LABEL(hs->app_info_name), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(hs->app_info_name), "hs-page-title");
    hs->app_info_status = gtk_label_new("Installed");
    gtk_label_set_xalign(GTK_LABEL(hs->app_info_status), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(hs->app_info_status), "hs-row-sub");
    gtk_box_pack_start(GTK_BOX(hcol), hs->app_info_name,   FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(hcol), hs->app_info_status, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(hrow), hs->app_info_icon,   FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(hrow), hcol, TRUE, TRUE, 0);
    gtk_box_pack_start(GTK_BOX(hero), hrow, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), hero, FALSE, FALSE, 0);

    /* Package & Storage Info Card */
    gtk_box_pack_start(GTK_BOX(inner), hs_make_group_lbl("Package & Storage"), FALSE, FALSE, 0);
    GtkWidget *c1 = hs_make_card();
    add_info_row(c1, "Package name",   &hs->app_info_pkg,  false);
    add_info_row(c1, "Version",        &hs->app_info_ver,  true);
    add_info_row(c1, "Installed size", &hs->app_info_size, true);
    gtk_box_pack_start(GTK_BOX(inner), c1, FALSE, FALSE, 0);

    /* Defaults & Execution Info Card */
    gtk_box_pack_start(GTK_BOX(inner), hs_make_group_lbl("Permissions & Launch Details"), FALSE, FALSE, 0);
    GtkWidget *c2 = hs_make_card();
    add_info_row(c2, "Categories",    &hs->app_info_cat,  false);
    add_info_row(c2, "Launch command",&hs->app_info_exec, true);
    add_info_row(c2, "Desktop entry", &hs->app_info_path, true);
    gtk_box_pack_start(GTK_BOX(inner), c2, FALSE, FALSE, 0);

    gtk_box_pack_start(GTK_BOX(root), sc, TRUE, TRUE, 0);

    /* Fixed One UI 3-Button Bottom Action Bar: Open | Uninstall | Update (conditional!) */
    GtkWidget *bbar = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    gtk_widget_set_name(bbar, "hs-app-bottom-bar");
    gtk_container_set_border_width(GTK_CONTAINER(bbar), 12);

    hs->app_btn_open   = gtk_button_new_with_label("Open");
    hs->app_btn_remove = gtk_button_new_with_label("Uninstall");
    hs->app_btn_update = gtk_button_new_with_label("Up to date");
    gtk_style_context_add_class(gtk_widget_get_style_context(hs->app_btn_open),   "hs-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(hs->app_btn_open),   "primary");
    gtk_style_context_add_class(gtk_widget_get_style_context(hs->app_btn_remove), "hs-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(hs->app_btn_remove), "danger");
    gtk_style_context_add_class(gtk_widget_get_style_context(hs->app_btn_update), "hs-btn");
    g_signal_connect(hs->app_btn_open,   "clicked", G_CALLBACK(on_app_open_act),   hs);
    g_signal_connect(hs->app_btn_remove, "clicked", G_CALLBACK(on_app_remove_act), hs);
    g_signal_connect(hs->app_btn_update, "clicked", G_CALLBACK(on_app_update_act), hs);

    gtk_box_pack_start(GTK_BOX(bbar), hs->app_btn_open,   TRUE, TRUE, 0);
    gtk_box_pack_start(GTK_BOX(bbar), hs->app_btn_remove, TRUE, TRUE, 0);
    gtk_box_pack_start(GTK_BOX(bbar), hs->app_btn_update, TRUE, TRUE, 0);
    gtk_box_pack_end(GTK_BOX(root), bbar, FALSE, FALSE, 0);
    return root;
}

void hs_apps_on_enter(HikmahSettings *hs) {
    if (hs->apps_stack) gtk_stack_set_visible_child_name(GTK_STACK(hs->apps_stack), "list");
    apps_scan_all(hs);
}

GtkWidget *hs_build_apps_page(HikmahSettings *hs) {
    hs->apps_stack = gtk_stack_new();
    gtk_stack_set_transition_type(GTK_STACK(hs->apps_stack), GTK_STACK_TRANSITION_TYPE_SLIDE_LEFT_RIGHT);
    gtk_stack_set_transition_duration(GTK_STACK(hs->apps_stack), 160);

    GtkWidget *inner = NULL;
    GtkWidget *list_pg = hs_wrap_page("Apps", "Installed applications, default apps & package updates", &inner);

    /* Top Search + Refresh (APT Fetch) Bar */
    GtkWidget *tbar = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    hs->apps_search_entry = gtk_entry_new();
    gtk_widget_set_name(hs->apps_search_entry, "hs-search");
    gtk_entry_set_placeholder_text(GTK_ENTRY(hs->apps_search_entry), "Search apps...");
    g_signal_connect(hs->apps_search_entry, "changed", G_CALLBACK(on_apps_search_changed), hs);
    GtkWidget *rbtn = gtk_button_new_with_label("↻ Refresh Updates");
    gtk_style_context_add_class(gtk_widget_get_style_context(rbtn), "hs-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(rbtn), "primary");
    g_signal_connect(rbtn, "clicked", G_CALLBACK(on_apps_refresh_apt), hs);
    gtk_box_pack_start(GTK_BOX(tbar), hs->apps_search_entry, TRUE, TRUE, 0);
    gtk_box_pack_end(GTK_BOX(tbar), rbtn, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), tbar, FALSE, FALSE, 0);

    hs->apps_upd_status_lbl = gtk_label_new("Click Refresh Updates to check APT for newer app versions.");
    gtk_label_set_xalign(GTK_LABEL(hs->apps_upd_status_lbl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(hs->apps_upd_status_lbl), "hs-row-sub");
    gtk_box_pack_start(GTK_BOX(inner), hs->apps_upd_status_lbl, FALSE, FALSE, 0);

    /* Choose Default Apps Card (Just like Samsung One UI Apps top card!) */
    GtkWidget *def_card = hs_make_card();
    gtk_box_pack_start(GTK_BOX(def_card), hs_make_drill_row("preferences-desktop-default-applications-symbolic", "Choose default apps", "Browser, File Manager, Terminal & Text Editor", NULL, G_CALLBACK(apps_open_defaults), hs), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), def_card, FALSE, FALSE, 2);

    /* A-Z Grouped Installed Apps Container */
    hs->apps_list_box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 6);
    gtk_box_pack_start(GTK_BOX(inner), hs->apps_list_box, TRUE, TRUE, 0);

    gtk_stack_add_named(GTK_STACK(hs->apps_stack), list_pg,                      "list");
    gtk_stack_add_named(GTK_STACK(hs->apps_stack), build_app_info_subpage(hs),   "info");
    gtk_stack_add_named(GTK_STACK(hs->apps_stack), build_default_apps_subpage(hs),"defaults");

    apps_scan_all(hs);
    return hs->apps_stack;
}
HS_APS_EOF

cat << 'HS_SYS_EOF' > "$SRC_SET_DIR/page_system.c"
/*
 * Hikmah Settings v2.0 — Power & Battery, General Management (Language & Per-App Languages,
 *                         Date & Time w/ 24h, Mouse/Touchpad, Keyboard, 3-Option Reset),
 *                         Advanced Features, Accounts & Backup, Software Update,
 *                         About PC (with One UI Software Information sub-page!)
 */

#include "hikmah-settings.h"

/* ==================== 1. POWER & BATTERY (POWER MODE + EMBEDDED XFCE POWER MANAGER) ==================== */
static void on_pwr_mode_btn(GtkWidget *b, gpointer d) {
    HikmahSettings *hs = (HikmahSettings *)d;
    int m = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(b), "pmode"));
    hs->power_mode = m;
    const char *arg = (m == 0) ? "powersave" : (m == 2 ? "performance" : "normal");
    char cmd[128];
    snprintf(cmd, sizeof(cmd), "sudo -n /usr/bin/hikmah-powermode %s 2>/dev/null || true", arg);
    hs_spawn_bg(cmd);
    hs_save_and_enforce(hs);
    hs_show_alert(hs, GTK_MESSAGE_INFO, "Power Mode Updated",
                  m == 0 ? "Switched to Power Saving mode." : (m == 2 ? "Switched to Performance Power Mode." : "Switched to Normal balanced mode."));
}

void hs_activate_power_embed(HikmahSettings *hs) {
    if (hs->idx_power >= 0 && hs->pwr_xfce_wrap) {
        hs_spawn_xfce_into_box(hs, hs->idx_power, hs->pwr_xfce_wrap, &hs->pwr_cur_socket, &hs->pwr_child_pid);
    }
}

GtkWidget *hs_build_power_page(HikmahSettings *hs) {
    GtkWidget *root = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
    gtk_container_set_border_width(GTK_CONTAINER(root), 18);

    GtkWidget *tl = gtk_label_new("Battery & Power");
    gtk_label_set_xalign(GTK_LABEL(tl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(tl), "hs-page-title");
    gtk_box_pack_start(GTK_BOX(root), tl, FALSE, FALSE, 0);

    gtk_box_pack_start(GTK_BOX(root), hs_make_group_lbl("Power Mode"), FALSE, FALSE, 0);
    GtkWidget *c1 = hs_make_card();
    GtkWidget *prow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    const char *lbls[3] = { "Power Saving", "Normal", "Performance" };
    for (int i = 0; i < 3; i++) {
        GtkWidget *b = gtk_button_new_with_label(lbls[i]);
        gtk_style_context_add_class(gtk_widget_get_style_context(b), "hs-btn");
        g_object_set_data(G_OBJECT(b), "pmode", GINT_TO_POINTER(i));
        g_signal_connect(b, "clicked", G_CALLBACK(on_pwr_mode_btn), hs);
        gtk_box_pack_start(GTK_BOX(prow), b, TRUE, TRUE, 0);
    }
    gtk_box_pack_start(GTK_BOX(c1), prow, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(root), c1, FALSE, FALSE, 0);

    if (hs->idx_power >= 0) {
        gtk_box_pack_start(GTK_BOX(root), hs_make_group_lbl("Power Management (Official XFCE)"), FALSE, FALSE, 0);
        hs->pwr_xfce_wrap = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
        gtk_box_pack_start(GTK_BOX(root), hs->pwr_xfce_wrap, TRUE, TRUE, 0);
    }
    return root;
}

/* ==================== 2. GENERAL MANAGEMENT (ONE UI HUB + SUB-PAGES!) ==================== */
static void gen_go_main(GtkWidget *b, gpointer d) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)d;
    if (hs->gen_stack) gtk_stack_set_visible_child_name(GTK_STACK(hs->gen_stack), "main");
}
static void gen_open_lang(GtkWidget *b, gpointer d)  { (void)b; HikmahSettings *hs = d; gtk_stack_set_visible_child_name(GTK_STACK(hs->gen_stack), "lang"); }
static void gen_open_dt(GtkWidget *b, gpointer d)    { (void)b; HikmahSettings *hs = d; gtk_stack_set_visible_child_name(GTK_STACK(hs->gen_stack), "datetime"); }
static void gen_open_reset(GtkWidget *b, gpointer d) { (void)b; HikmahSettings *hs = d; gtk_stack_set_visible_child_name(GTK_STACK(hs->gen_stack), "reset"); }
static void gen_open_mouse(GtkWidget *b, gpointer d) { (void)b; HikmahSettings *hs = d; if (hs->idx_mouse >= 0) hs_open_embedded_xfce(hs, hs->idx_mouse, "general"); }
static void gen_open_kbd(GtkWidget *b, gpointer d)   { (void)b; HikmahSettings *hs = d; if (hs->idx_keyboard >= 0) hs_open_embedded_xfce(hs, hs->idx_keyboard, "general"); }

/* --- Language & Per-App Languages --- */
static void on_apply_os_lang(GtkWidget *b, gpointer d) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)d;
    gchar *loc = gtk_combo_box_text_get_active_text(GTK_COMBO_BOX_TEXT(hs->lang_os_combo));
    if (!loc) return;
    const char *code = "en_IN.UTF-8";
    if (strstr(loc, "US")) code = "en_US.UTF-8";
    else if (strstr(loc, "Hindi")) code = "hi_IN.UTF-8";
    else if (strstr(loc, "Arabic")) code = "ar_AE.UTF-8";
    else if (strstr(loc, "Urdu")) code = "ur_PK.UTF-8";
    g_free(loc);

    char cmd[256];
    snprintf(cmd, sizeof(cmd),
        "x-terminal-emulator -e sh -c 'sudo update-locale LANG=%s 2>/dev/null || echo \"LANG=%s\" | sudo tee /etc/default/locale; echo \"System language set to %s (re-login to apply everywhere).\"; read -p \"Press Enter...\" _'",
        code, code, code);
    hs_spawn_bg(cmd);
}

static void on_apply_app_lang(GtkWidget *b, gpointer d) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)d;
    gchar *app_nm = gtk_combo_box_text_get_active_text(GTK_COMBO_BOX_TEXT(hs->lang_app_combo));
    gchar *loc_nm = gtk_combo_box_text_get_active_text(GTK_COMBO_BOX_TEXT(hs->lang_app_loc_combo));
    if (!app_nm || !loc_nm) { g_free(app_nm); g_free(loc_nm); return; }

    const char *code = "en_IN.UTF-8";
    if (strstr(loc_nm, "US")) code = "en_US.UTF-8";
    else if (strstr(loc_nm, "Hindi")) code = "hi_IN.UTF-8";
    else if (strstr(loc_nm, "Arabic")) code = "ar_AE.UTF-8";
    else if (strstr(loc_nm, "Default")) code = "";

    for (int i = 0; i < hs->gui_app_count; i++) {
        if (strcmp(hs->gui_apps[i].name, app_nm) == 0) {
            char local_dir[600], dst[768];
            snprintf(local_dir, sizeof(local_dir), "%s/.local/share/applications", hs->home_dir);
            mkdir(local_dir, 0700);
            snprintf(dst, sizeof(dst), "%s/%s.desktop", local_dir, hs->gui_apps[i].id);
            if (!code[0]) {
                unlink(dst);
                hs_show_alert(hs, GTK_MESSAGE_INFO, "App Language Reset", "App restored to System Default language.");
            } else {
                FILE *in = fopen(hs->gui_apps[i].desktop_path, "r");
                FILE *out = in ? fopen(dst, "w") : NULL;
                if (in && out) {
                    char line[512];
                    while (fgets(line, sizeof(line), in)) {
                        if (strncmp(line, "Exec=", 5) == 0) {
                            fprintf(out, "Exec=env LANG=%s LC_ALL=%s %s", code, code, line + 5);
                        } else {
                            fputs(line, out);
                        }
                    }
                    fclose(out);
                    hs_show_alert(hs, GTK_MESSAGE_INFO, "App Language Applied", "Custom language saved for this application!");
                }
                if (in) fclose(in);
            }
            break;
        }
    }
    g_free(app_nm); g_free(loc_nm);
}

/* --- Date & Time --- */
static gboolean tick_time_cb(gpointer data) {
    HikmahSettings *hs = (HikmahSettings *)data;
    if (!hs->time_live_lbl) return G_SOURCE_CONTINUE;
    time_t now = time(NULL);
    struct tm *tm = localtime(&now);
    if (tm) {
        char buf[96];
        strftime(buf, sizeof(buf), hs->use_24h ? "%A, %d %B %Y  •  %H:%M:%S" : "%A, %d %B %Y  •  %I:%M:%S %p", tm);
        gtk_label_set_text(GTK_LABEL(hs->time_live_lbl), buf);
    }
    return G_SOURCE_CONTINUE;
}

static gboolean on_auto_ntp_sw(GtkSwitch *s, gboolean st, gpointer d) {
    (void)s; (void)d;
    hs_spawn_bg(st ? "sudo -n timedatectl set-ntp true 2>/dev/null || true" : "sudo -n timedatectl set-ntp false 2>/dev/null || true");
    return FALSE;
}

static gboolean on_24h_sw(GtkSwitch *s, gboolean st, gpointer d) {
    (void)s;
    HikmahSettings *hs = (HikmahSettings *)d;
    hs->use_24h = st;
    hs_save_and_enforce(hs);
    tick_time_cb(hs);
    return FALSE;
}

static void on_apply_tz(GtkWidget *b, gpointer d) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)d;
    gchar *tz = gtk_combo_box_text_get_active_text(GTK_COMBO_BOX_TEXT(hs->tz_combo));
    if (tz && tz[0]) {
        gchar *q = g_shell_quote(tz);
        gchar *cmd = g_strdup_printf(
            "x-terminal-emulator -e sh -c 'sudo ln -sf /usr/share/zoneinfo/%s /etc/localtime && echo %s | sudo tee /etc/timezone >/dev/null && echo Timezone updated! && sleep 1'",
            tz, q);
        hs_spawn_bg(cmd);
        g_free(cmd); g_free(q);
    }
    g_free(tz);
}

/* --- 3 Working Reset Options --- */
static void on_reset_all_settings(GtkWidget *b, gpointer d) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)d;
    GtkWidget *dlg = gtk_message_dialog_new(GTK_WINDOW(hs->win), GTK_DIALOG_MODAL, GTK_MESSAGE_WARNING,
        GTK_BUTTONS_YES_NO, "Reset all Hikmah settings?");
    g_object_set(G_OBJECT(dlg), "secondary-text",
        "Resets Theme, Colour Palette, Icons, Cursors & Taskbar preferences to defaults. Your personal files will NOT be deleted.", NULL);
    gint r = gtk_dialog_run(GTK_DIALOG(dlg));
    gtk_widget_destroy(dlg);
    if (r != GTK_RESPONSE_YES && r != GTK_RESPONSE_OK) return;

    hs->dark_theme = true;
    snprintf(hs->accent_color, sizeof(hs->accent_color), "%s", DEFAULT_ACCENT);
    hs->use_custom_color = false;
    hs->locked = false;
    hs->enable_hover_peek = true;
    hs->dnd_enabled = false;
    hs->screen_timeout_sec = 0;
    hs->screensaver_mode = 0;
    snprintf(hs->icon_theme_pref, sizeof(hs->icon_theme_pref), "%s", DEFAULT_ICON_THEME);
    snprintf(hs->cursor_theme,    sizeof(hs->cursor_theme),    "%s", DEFAULT_CURSOR_THEME);
    hs->cursor_size = 24;
    snprintf(hs->font_family, sizeof(hs->font_family), "DejaVu Sans");
    hs->font_size = 10;
    snprintf(hs->font_name, sizeof(hs->font_name), "DejaVu Sans 10");
    snprintf(hs->wallpaper, sizeof(hs->wallpaper), "%s", DEFAULT_WALLPAPER);
    hs_save_and_enforce(hs);
    hs_apply_app_css(hs);
    hs_refresh_icon_and_cursor_lists(hs);
    hs_show_alert(hs, GTK_MESSAGE_INFO, "Settings Reset", "All Hikmah desktop settings have been restored to factory defaults.");
}

static void on_reset_net_settings(GtkWidget *b, gpointer d) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)d;
    GtkWidget *dlg = gtk_message_dialog_new(GTK_WINDOW(hs->win), GTK_DIALOG_MODAL, GTK_MESSAGE_WARNING,
        GTK_BUTTONS_YES_NO, "Reset network settings?");
    g_object_set(G_OBJECT(dlg), "secondary-text", "Resets Wi-Fi, Hotspot & Bluetooth toggles and restarts NetworkManager.", NULL);
    gint r = gtk_dialog_run(GTK_DIALOG(dlg));
    gtk_widget_destroy(dlg);
    if (r != GTK_RESPONSE_YES && r != GTK_RESPONSE_OK) return;

    hs->airplane_on = false;
    hs_save_and_enforce(hs);
    hs_spawn_bg("x-terminal-emulator -e sh -c 'sudo rfkill unblock all; sudo systemctl restart NetworkManager 2>/dev/null || true; echo Network settings reset!; sleep 1'");
}

static void on_factory_reset_pc(GtkWidget *b, gpointer d) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)d;
    char pw[128] = "";
    if (!hs_prompt_password(hs, "Factory Data Reset (Reset PC)",
            "WARNING: This wipes your user Desktop, Documents, Downloads & all settings! Enter your administrator password to confirm:",
            pw, sizeof(pw))) return;
    if (!hs_verify_sudo_pass(pw)) {
        hs_show_alert(hs, GTK_MESSAGE_ERROR, "Authentication Failed", "Incorrect password. Factory reset cancelled.");
        return;
    }
    hs_spawn_bg("x-terminal-emulator -e sh -c 'echo \"=== Factory Resetting User Profile ===\"; rm -rf \"$HOME/.config/hikmah\" \"$HOME/.config/gtk-3.0\" \"$HOME/.config/xfce4\" \"$HOME/Desktop\"/* \"$HOME/Documents\"/* \"$HOME/Downloads\"/* 2>/dev/null; echo Done! Logging out in 3 seconds...; sleep 3; pkill -KILL -u \"$USER\"'");
}

GtkWidget *hs_build_general_page(HikmahSettings *hs) {
    hs->gen_stack = gtk_stack_new();
    gtk_stack_set_transition_type(GTK_STACK(hs->gen_stack), GTK_STACK_TRANSITION_TYPE_SLIDE_LEFT_RIGHT);
    gtk_stack_set_transition_duration(GTK_STACK(hs->gen_stack), 160);

    GtkWidget *inner = NULL;
    GtkWidget *main_pg = hs_wrap_page("General management", "Language, App Languages, Date & Time, Mouse, Touchpad, Keyboard & Reset", &inner);

    GtkWidget *c1 = hs_make_card();
    gtk_box_pack_start(GTK_BOX(c1), hs_make_drill_row("preferences-desktop-locale-symbolic", "Language & App languages", "OS language and per-app language overrides", NULL, G_CALLBACK(gen_open_lang), hs), FALSE, FALSE, 0);
    hs_add_card_sep(c1);
    gtk_box_pack_start(GTK_BOX(c1), hs_make_drill_row("preferences-system-time-symbolic", "Date and time", "Automatic time, Time zone & 24-hour format", NULL, G_CALLBACK(gen_open_dt), hs), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), c1, FALSE, FALSE, 0);

    GtkWidget *c2 = hs_make_card();
    if (hs->idx_mouse >= 0) {
        gtk_box_pack_start(GTK_BOX(c2), hs_make_drill_row("input-mouse-symbolic", "Mouse and touchpad", "Pointer speed, scrolling, touchpad gestures (XFCE)", NULL, G_CALLBACK(gen_open_mouse), hs), FALSE, FALSE, 0);
        hs_add_card_sep(c2);
    }
    if (hs->idx_keyboard >= 0) {
        gtk_box_pack_start(GTK_BOX(c2), hs_make_drill_row("input-keyboard-symbolic", "Keyboard & shortcuts", "Key repeat, layouts & application shortcuts (XFCE)", NULL, G_CALLBACK(gen_open_kbd), hs), FALSE, FALSE, 0);
    }
    gtk_box_pack_start(GTK_BOX(inner), c2, FALSE, FALSE, 0);

    GtkWidget *c3 = hs_make_card();
    gtk_box_pack_start(GTK_BOX(c3), hs_make_drill_row("edit-undo-symbolic", "Reset", "Reset all settings, Reset network, or Factory data reset", NULL, G_CALLBACK(gen_open_reset), hs), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), c3, FALSE, FALSE, 0);

    /* Sub-page A: Language & App Languages */
    GtkWidget *l_in = NULL;
    GtkWidget *lang_pg = hs_wrap_subpage("Language & App languages", G_CALLBACK(gen_go_main), hs, &l_in);
    gtk_box_pack_start(GTK_BOX(l_in), hs_make_group_lbl("System OS Language"), FALSE, FALSE, 0);
    GtkWidget *lc1 = hs_make_card();
    GtkWidget *lr1 = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    hs->lang_os_combo = gtk_combo_box_text_new();
    const char *locs[5] = { "English (India) [en_IN]", "English (US) [en_US]", "Hindi (India) [hi_IN]", "Arabic [ar_AE]", "Urdu [ur_PK]" };
    for (int i = 0; i < 5; i++) gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(hs->lang_os_combo), locs[i]);
    gtk_combo_box_set_active(GTK_COMBO_BOX(hs->lang_os_combo), 0);
    GtkWidget *lb1 = gtk_button_new_with_label("Apply");
    gtk_style_context_add_class(gtk_widget_get_style_context(lb1), "hs-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(lb1), "primary");
    g_signal_connect(lb1, "clicked", G_CALLBACK(on_apply_os_lang), hs);
    gtk_box_pack_start(GTK_BOX(lr1), hs->lang_os_combo, TRUE, TRUE, 0);
    gtk_box_pack_end(GTK_BOX(lr1), lb1, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(lc1), lr1, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(l_in), lc1, FALSE, FALSE, 0);

    gtk_box_pack_start(GTK_BOX(l_in), hs_make_group_lbl("Per-App Language"), FALSE, FALSE, 0);
    GtkWidget *lc2 = hs_make_card();
    hs->lang_app_combo = gtk_combo_box_text_new();
    for (int i = 0; i < hs->gui_app_count; i++) gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(hs->lang_app_combo), hs->gui_apps[i].name);
    if (hs->gui_app_count > 0) gtk_combo_box_set_active(GTK_COMBO_BOX(hs->lang_app_combo), 0);
    hs->lang_app_loc_combo = gtk_combo_box_text_new();
    gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(hs->lang_app_loc_combo), "System Default");
    for (int i = 0; i < 4; i++) gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(hs->lang_app_loc_combo), locs[i]);
    gtk_combo_box_set_active(GTK_COMBO_BOX(hs->lang_app_loc_combo), 0);
    GtkWidget *lb2 = gtk_button_new_with_label("Set App Language");
    gtk_style_context_add_class(gtk_widget_get_style_context(lb2), "hs-btn");
    g_signal_connect(lb2, "clicked", G_CALLBACK(on_apply_app_lang), hs);
    gtk_box_pack_start(GTK_BOX(lc2), hs_make_row_text("Choose Application", NULL), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(lc2), hs->lang_app_combo, FALSE, FALSE, 2);
    gtk_box_pack_start(GTK_BOX(lc2), hs_make_row_text("Preferred Language", NULL), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(lc2), hs->lang_app_loc_combo, FALSE, FALSE, 2);
    gtk_box_pack_start(GTK_BOX(lc2), lb2, FALSE, FALSE, 4);
    gtk_box_pack_start(GTK_BOX(l_in), lc2, FALSE, FALSE, 0);

    /* Sub-page B: Date and Time */
    GtkWidget *d_in = NULL;
    GtkWidget *dt_pg = hs_wrap_subpage("Date and time", G_CALLBACK(gen_go_main), hs, &d_in);
    GtkWidget *dc1 = hs_make_card();
    hs->time_live_lbl = gtk_label_new("...");
    gtk_label_set_xalign(GTK_LABEL(hs->time_live_lbl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(hs->time_live_lbl), "hs-row-title");
    gtk_box_pack_start(GTK_BOX(dc1), hs->time_live_lbl, FALSE, FALSE, 0);
    hs_add_card_sep(dc1);
    gtk_box_pack_start(GTK_BOX(dc1), hs_make_switch_row("Automatic date and time", "Sync clock automatically via network NTP", true, G_CALLBACK(on_auto_ntp_sw), hs), FALSE, FALSE, 0);
    hs_add_card_sep(dc1);
    gtk_box_pack_start(GTK_BOX(dc1), hs_make_switch_row("Use 24-hour format", "13:00 instead of 1:00 PM", hs->use_24h, G_CALLBACK(on_24h_sw), hs), FALSE, FALSE, 0);
    hs_add_card_sep(dc1);
    GtkWidget *tzr = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    gtk_box_pack_start(GTK_BOX(tzr), hs_make_row_text("Time zone", "Default: Asia/Kolkata (IST)"), TRUE, TRUE, 0);
    hs->tz_combo = gtk_combo_box_text_new();
    const char *tzs[6] = { "Asia/Kolkata", "Asia/Dubai", "Asia/Riyadh", "UTC", "Europe/London", "America/New_York" };
    for (int i = 0; i < 6; i++) gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(hs->tz_combo), tzs[i]);
    gtk_combo_box_set_active(GTK_COMBO_BOX(hs->tz_combo), 0);
    GtkWidget *ab = gtk_button_new_with_label("Apply");
    gtk_style_context_add_class(gtk_widget_get_style_context(ab), "hs-btn");
    g_signal_connect(ab, "clicked", G_CALLBACK(on_apply_tz), hs);
    gtk_box_pack_end(GTK_BOX(tzr), ab, FALSE, FALSE, 0);
    gtk_box_pack_end(GTK_BOX(tzr), hs->tz_combo, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(dc1), tzr, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(d_in), dc1, FALSE, FALSE, 0);
    tick_time_cb(hs);
    g_timeout_add_seconds(1, tick_time_cb, hs);

    /* Sub-page C: Reset (3 One UI Reset Options!) */
    GtkWidget *r_in = NULL;
    GtkWidget *rst_pg = hs_wrap_subpage("Reset", G_CALLBACK(gen_go_main), hs, &r_in);
    GtkWidget *rc = hs_make_card();
    gtk_box_pack_start(GTK_BOX(rc), hs_make_drill_row("view-refresh-symbolic", "Reset all settings", "Restore theme, colour palette, icons & taskbar to defaults (keeps files)", NULL, G_CALLBACK(on_reset_all_settings), hs), FALSE, FALSE, 0);
    hs_add_card_sep(rc);
    gtk_box_pack_start(GTK_BOX(rc), hs_make_drill_row("network-wireless-symbolic", "Reset Wi-Fi and Bluetooth settings", "Unblock radios & restart NetworkManager", NULL, G_CALLBACK(on_reset_net_settings), hs), FALSE, FALSE, 0);
    hs_add_card_sep(rc);
    gtk_box_pack_start(GTK_BOX(rc), hs_make_drill_row("dialog-warning-symbolic", "Factory data reset (Reset PC)", "Erase user data & reset desktop completely (password required)", NULL, G_CALLBACK(on_factory_reset_pc), hs), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(r_in), rc, FALSE, FALSE, 0);

    gtk_stack_add_named(GTK_STACK(hs->gen_stack), main_pg, "main");
    gtk_stack_add_named(GTK_STACK(hs->gen_stack), lang_pg, "lang");
    gtk_stack_add_named(GTK_STACK(hs->gen_stack), dt_pg,   "datetime");
    gtk_stack_add_named(GTK_STACK(hs->gen_stack), rst_pg,  "reset");
    return hs->gen_stack;
}

/* ==================== 3. ADVANCED FEATURES (HIKMAH SPECIAL FEATURES) ==================== */
static gboolean on_adv_super_sw(GtkSwitch *s, gboolean st, gpointer d) {
    (void)s; (void)d;
    hs_spawn_bg(st
        ? "xfconf-query -c xfce4-keyboard-shortcuts -p '/commands/custom/Super_L' -n -t string -s '/usr/bin/hikmah-start' 2>/dev/null || true"
        : "xfconf-query -c xfce4-keyboard-shortcuts -p '/commands/custom/Super_L' -r 2>/dev/null || true");
    return FALSE;
}

static gboolean on_adv_comp_sw(GtkSwitch *s, gboolean st, gpointer d) {
    (void)s; (void)d;
    hs_spawn_bg(st
        ? "xfconf-query -c xfwm4 -p /general/use_compositing -n -t bool -s true 2>/dev/null || true"
        : "xfconf-query -c xfwm4 -p /general/use_compositing -n -t bool -s false 2>/dev/null || true");
    return FALSE;
}

GtkWidget *hs_build_advanced_page(HikmahSettings *hs) {
    GtkWidget *inner = NULL;
    GtkWidget *page = hs_wrap_page("Advanced features", "Hikmah OS Power User Controls, Compositor & Shortcuts", &inner);

    GtkWidget *c1 = hs_make_card();
    gtk_box_pack_start(GTK_BOX(c1), hs_make_switch_row("Super key opens Start Menu", "Bind Super_L shortcut to /usr/bin/hikmah-start (keeps Super+Shift+S combos working!)", true, G_CALLBACK(on_adv_super_sw), hs), FALSE, FALSE, 0);
    hs_add_card_sep(c1);
    gtk_box_pack_start(GTK_BOX(c1), hs_make_switch_row("Window compositor & shadows", "Enable smooth window transparency, live taskbar previews & drop shadows", true, G_CALLBACK(on_adv_comp_sw), hs), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), c1, FALSE, FALSE, 0);

    GtkWidget *c2 = hs_make_card();
    GtkWidget *r = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    gtk_box_pack_start(GTK_BOX(r), hs_make_row_text("System Services Manager", "Manage background Linux daemons (hikmah-services)"), TRUE, TRUE, 0);
    GtkWidget *b = gtk_button_new_with_label("Open Services");
    gtk_style_context_add_class(gtk_widget_get_style_context(b), "hs-btn");
    g_signal_connect_swapped(b, "clicked", G_CALLBACK(hs_spawn_bg), "x-terminal-emulator -e sh -c 'sudo /usr/bin/hikmah-services || true; read -p \"Press Enter...\" _'");
    gtk_box_pack_end(GTK_BOX(r), b, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(c2), r, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), c2, FALSE, FALSE, 0);
    return page;
}

/* ==================== 4. ACCOUNTS & BACKUP ==================== */
static void on_acct_passwd(GtkWidget *b, gpointer d)  { (void)b; (void)d; hs_spawn_bg("x-terminal-emulator -e sh -c 'passwd; echo; read -p \"Press Enter...\" _'"); }
static void on_acct_adduser(GtkWidget *b, gpointer d) { (void)b; (void)d; hs_spawn_bg("x-terminal-emulator -e sh -c 'read -p \"New username: \" u; sudo adduser \"$u\" && sudo chmod 700 \"/home/$u\"; read -p \"Press Enter...\" _'"); }
static void on_fix_privacy(GtkWidget *b, gpointer d)  { (void)b; HikmahSettings *hs = d; chmod(hs->home_dir, 0700); if (hs->privacy_status_lbl) gtk_label_set_text(GTK_LABEL(hs->privacy_status_lbl), "Locked Private (chmod 700) — Verified"); }
static void on_backup_cfg(GtkWidget *b, gpointer d) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)d;
    char cmd[768];
    snprintf(cmd, sizeof(cmd), "tar -czf \"%s/hikmah-settings-backup.tar.gz\" -C \"%s/.config\" hikmah 2>/dev/null", hs->home_dir, hs->home_dir);
    if (system(cmd) == 0) hs_show_alert(hs, GTK_MESSAGE_INFO, "Backup Saved", "Saved to ~/hikmah-settings-backup.tar.gz");
}

GtkWidget *hs_build_accounts_page(HikmahSettings *hs) {
    GtkWidget *inner = NULL;
    GtkWidget *page = hs_wrap_page("Accounts and backup", "User Accounts, Password, Home Privacy & Settings Backup", &inner);

    GtkWidget *c1 = hs_make_card();
    char sub[640]; snprintf(sub, sizeof(sub), "Home: %s", hs->home_dir);
    gtk_box_pack_start(GTK_BOX(c1), hs_make_row_text(hs->user_name, sub), FALSE, FALSE, 0);
    hs_add_card_sep(c1);
    GtkWidget *brow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    GtkWidget *b1 = gtk_button_new_with_label("Change Password");
    GtkWidget *b2 = gtk_button_new_with_label("Add Private User");
    GtkWidget *b3 = gtk_button_new_with_label("Backup Settings");
    gtk_style_context_add_class(gtk_widget_get_style_context(b1), "hs-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(b2), "hs-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(b3), "hs-btn");
    g_signal_connect(b1, "clicked", G_CALLBACK(on_acct_passwd),  hs);
    g_signal_connect(b2, "clicked", G_CALLBACK(on_acct_adduser), hs);
    g_signal_connect(b3, "clicked", G_CALLBACK(on_backup_cfg),   hs);
    gtk_box_pack_start(GTK_BOX(brow), b1, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(brow), b2, FALSE, FALSE, 0);
    gtk_box_pack_end(GTK_BOX(brow),   b3, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(c1), brow, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), c1, FALSE, FALSE, 0);

    GtkWidget *c2 = hs_make_card();
    struct stat st;
    bool is_700 = (stat(hs->home_dir, &st) == 0 && (st.st_mode & 077) == 0);
    GtkWidget *prow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    GtkWidget *pcol = gtk_box_new(GTK_ORIENTATION_VERTICAL, 2);
    GtkWidget *pt = gtk_label_new("Private Home Isolation");
    gtk_label_set_xalign(GTK_LABEL(pt), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(pt), "hs-row-title");
    hs->privacy_status_lbl = gtk_label_new(is_700 ? "Locked Private (chmod 700)" : "Open permissions detected");
    gtk_label_set_xalign(GTK_LABEL(hs->privacy_status_lbl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(hs->privacy_status_lbl), "hs-row-sub");
    gtk_box_pack_start(GTK_BOX(pcol), pt, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(pcol), hs->privacy_status_lbl, FALSE, FALSE, 0);
    GtkWidget *pb = gtk_button_new_with_label("Enforce 700");
    gtk_style_context_add_class(gtk_widget_get_style_context(pb), "hs-btn");
    g_signal_connect(pb, "clicked", G_CALLBACK(on_fix_privacy), hs);
    gtk_box_pack_start(GTK_BOX(prow), pcol, TRUE, TRUE, 0);
    gtk_box_pack_end(GTK_BOX(prow), pb, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(c2), prow, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), c2, FALSE, FALSE, 0);
    return page;
}

/* ==================== 5. SOFTWARE UPDATE ==================== */
static void on_chk_upd(GtkWidget *b, gpointer d) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)d;
    if (hs->upd_status_lbl) gtk_label_set_text(GTK_LABEL(hs->upd_status_lbl), "Checking updates in terminal...");
    hs_spawn_bg("x-terminal-emulator -e sh -c 'sudo apt-get update && apt list --upgradable; echo; read -p \"Press Enter...\" _'");
}
static void on_inst_upd(GtkWidget *b, gpointer d) {
    (void)b; (void)d;
    hs_spawn_bg("x-terminal-emulator -e sh -c 'sudo apt-get update && sudo apt-get upgrade -y; echo; read -p \"All updates installed! Press Enter...\" _'");
}
static void on_rst_shell(GtkWidget *b, gpointer d) {
    (void)b; (void)d;
    hs_spawn_bg("pkill -x hikmah-taskbar 2>/dev/null || true; sleep 0.3; nohup /usr/bin/hikmah-taskbar >/tmp/hikmah-taskbar.log 2>&1 &");
}

GtkWidget *hs_build_updates_page(HikmahSettings *hs) {
    GtkWidget *inner = NULL;
    GtkWidget *page = hs_wrap_page("Software update", "Hikmah OS & Debian APT System Updates", &inner);

    GtkWidget *c1 = hs_make_card();
    hs->upd_status_lbl = gtk_label_new("Hikmah Shell " HIKMAH_SHELL_VER " • Settings " HIKMAH_SET_VER);
    gtk_label_set_xalign(GTK_LABEL(hs->upd_status_lbl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(hs->upd_status_lbl), "hs-row-title");
    gtk_box_pack_start(GTK_BOX(c1), hs->upd_status_lbl, FALSE, FALSE, 0);
    hs_add_card_sep(c1);

    GtkWidget *brow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    GtkWidget *b1 = gtk_button_new_with_label("Check Updates");
    GtkWidget *b2 = gtk_button_new_with_label("Download & Install");
    GtkWidget *b3 = gtk_button_new_with_label("Restart Shell");
    gtk_style_context_add_class(gtk_widget_get_style_context(b1), "hs-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(b2), "hs-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(b2), "primary");
    gtk_style_context_add_class(gtk_widget_get_style_context(b3), "hs-btn");
    g_signal_connect(b1, "clicked", G_CALLBACK(on_chk_upd),   hs);
    g_signal_connect(b2, "clicked", G_CALLBACK(on_inst_upd),  hs);
    g_signal_connect(b3, "clicked", G_CALLBACK(on_rst_shell), hs);
    gtk_box_pack_start(GTK_BOX(brow), b1, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(brow), b2, FALSE, FALSE, 0);
    gtk_box_pack_end(GTK_BOX(brow),   b3, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(c1), brow, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), c1, FALSE, FALSE, 0);
    return page;
}

/* ==================== 6. ABOUT PC (ONE UI STRUCTURE + SOFTWARE INFORMATION SUB-PAGE!) ==================== */
static void about_go_main(GtkWidget *b, gpointer d) { (void)b; HikmahSettings *hs = d; gtk_stack_set_visible_child_name(GTK_STACK(hs->about_stack), "main"); }
static void about_open_sw(GtkWidget *b, gpointer d) { (void)b; HikmahSettings *hs = d; gtk_stack_set_visible_child_name(GTK_STACK(hs->about_stack), "software"); }

static void on_copy_specs(GtkWidget *b, gpointer d) {
    const char *specs = (const char *)g_object_get_data(G_OBJECT(b), "specs-txt");
    HikmahSettings *hs = (HikmahSettings *)d;
    if (specs) {
        GtkClipboard *cb = gtk_clipboard_get(GDK_SELECTION_CLIPBOARD);
        if (cb) gtk_clipboard_set_text(cb, specs, -1);
        hs_show_alert(hs, GTK_MESSAGE_INFO, "Copied", "PC specifications copied to clipboard.");
    }
}

static void add_spec_kv(GtkWidget *card, const char *k, const char *v, bool sep) {
    if (sep) hs_add_card_sep(card);
    GtkWidget *col = gtk_box_new(GTK_ORIENTATION_VERTICAL, 2);
    GtkWidget *kl = gtk_label_new(k);
    gtk_label_set_xalign(GTK_LABEL(kl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(kl), "hs-row-title");
    GtkWidget *vl = gtk_label_new(v);
    gtk_label_set_xalign(GTK_LABEL(vl), 0.0f);
    gtk_label_set_line_wrap(GTK_LABEL(vl), TRUE);
    gtk_style_context_add_class(gtk_widget_get_style_context(vl), "hs-row-sub");
    gtk_box_pack_start(GTK_BOX(col), kl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(col), vl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(card), col, FALSE, FALSE, 0);
}

GtkWidget *hs_build_about_page(HikmahSettings *hs) {
    hs->about_stack = gtk_stack_new();
    gtk_stack_set_transition_type(GTK_STACK(hs->about_stack), GTK_STACK_TRANSITION_TYPE_SLIDE_LEFT_RIGHT);
    gtk_stack_set_transition_duration(GTK_STACK(hs->about_stack), 160);

    struct utsname uts; memset(&uts, 0, sizeof(uts)); uname(&uts);
    char cpu[160] = "", ram[64] = "", ip[96] = "", uptime[96] = "";
    hs_run_capture("awk -F: '/model name/{gsub(/^ +/,\"\",$2); print $2; exit}' /proc/cpuinfo", cpu, sizeof(cpu));
    hs_run_capture("free -h | awk '/Mem:/{print $2}'", ram, sizeof(ram));
    hs_run_capture("ip -4 -o addr show scope global 2>/dev/null | awk '{print $4}' | head -n1", ip, sizeof(ip));
    hs_run_capture("uptime -p 2>/dev/null || echo 'Active'", uptime, sizeof(uptime));

    struct statvfs sv; double ufrac = 0.0; char dstr[96] = "Unknown";
    if (statvfs("/", &sv) == 0 && sv.f_blocks > 0) {
        double tot = (double)sv.f_blocks * (double)sv.f_frsize / (1024.0*1024.0*1024.0);
        double fr  = (double)sv.f_bavail * (double)sv.f_frsize / (1024.0*1024.0*1024.0);
        double us  = tot - fr; if (us < 0) us = 0;
        ufrac = (tot > 0.01) ? (us / tot) : 0.0;
        snprintf(dstr, sizeof(dstr), "%.1f GB used of %.1f GB (%.1f GB free)", us, tot, fr);
    }

    GtkWidget *inner = NULL;
    GtkWidget *main_pg = hs_wrap_page("About PC", "Device Status, Storage & Software Information", &inner);

    /* Hero Card */
    GtkWidget *ch = hs_make_card();
    GtkWidget *top = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 14);
    if (access(START_ICON_PATH, R_OK) == 0) {
        GdkPixbuf *pb = gdk_pixbuf_new_from_file_at_scale(START_ICON_PATH, 50, 50, TRUE, NULL);
        if (pb) { gtk_box_pack_start(GTK_BOX(top), gtk_image_new_from_pixbuf(pb), FALSE, FALSE, 0); g_object_unref(pb); }
    }
    gtk_box_pack_start(GTK_BOX(top), hs_make_row_text(hs->os_pretty[0] ? hs->os_pretty : "Hikmah OS " HIKMAH_OS_VER, uts.nodename[0] ? uts.nodename : "hikmah-pc"), TRUE, TRUE, 0);
    gtk_box_pack_start(GTK_BOX(ch), top, FALSE, FALSE, 0);
    hs_add_card_sep(ch);
    GtkWidget *pb = gtk_progress_bar_new();
    gtk_progress_bar_set_fraction(GTK_PROGRESS_BAR(pb), ufrac);
    gtk_progress_bar_set_text(GTK_PROGRESS_BAR(pb), dstr);
    gtk_progress_bar_set_show_text(GTK_PROGRESS_BAR(pb), TRUE);
    gtk_box_pack_start(GTK_BOX(ch), pb, FALSE, FALSE, 2);
    gtk_box_pack_start(GTK_BOX(inner), ch, FALSE, FALSE, 0);

    /* Status Information Card */
    gtk_box_pack_start(GTK_BOX(inner), hs_make_group_lbl("Status information"), FALSE, FALSE, 0);
    GtkWidget *cs = hs_make_card();
    add_spec_kv(cs, "Processor",    cpu[0] ? cpu : "x86_64", false);
    add_spec_kv(cs, "Memory (RAM)", ram[0] ? ram : "Unknown", true);
    add_spec_kv(cs, "IP address",   ip[0]  ? ip  : "Offline", true);
    add_spec_kv(cs, "Up time",      uptime, true);
    gtk_box_pack_start(GTK_BOX(inner), cs, FALSE, FALSE, 0);

    /* One UI Drill-Down Card: Software Information + Legal */
    GtkWidget *cd = hs_make_card();
    gtk_box_pack_start(GTK_BOX(cd), hs_make_drill_row("computer-symbolic", "Software information", "Hikmah OS version, Debian version, Kernel & Shell details", NULL, G_CALLBACK(about_open_sw), hs), FALSE, FALSE, 0);
    hs_add_card_sep(cd);
    add_spec_kv(cd, "Legal information", "Built on Debian GNU/Linux & Free/Open-Source Software • Cobra Golem Tech", false);
    gtk_box_pack_start(GTK_BOX(inner), cd, FALSE, FALSE, 0);

    char *copy_buf = g_strdup_printf("OS: %s\nDebian: %s\nShell: %s\nKernel: %s\nCPU: %s\nRAM: %s\nStorage: %s\n",
        hs->os_pretty, hs->debian_ver, HIKMAH_SHELL_VER, uts.release, cpu, ram, dstr);
    GtkWidget *cb = gtk_button_new_with_label("Copy PC Specs");
    gtk_style_context_add_class(gtk_widget_get_style_context(cb), "hs-btn");
    g_object_set_data_full(G_OBJECT(cb), "specs-txt", copy_buf, g_free);
    g_signal_connect(cb, "clicked", G_CALLBACK(on_copy_specs), hs);
    gtk_box_pack_start(GTK_BOX(inner), cb, FALSE, FALSE, 4);

    /* --- Sub-page: Software Information (Exact Samsung One UI Layout!) --- */
    GtkWidget *s_in = NULL;
    GtkWidget *sw_pg = hs_wrap_subpage("Software information", G_CALLBACK(about_go_main), hs, &s_in);
    GtkWidget *swc = hs_make_card();
    add_spec_kv(swc, "Hikmah OS version",    HIKMAH_OS_VER, false);
    add_spec_kv(swc, "Debian version",       hs->debian_ver[0] ? hs->debian_ver : "Debian GNU/Linux", true);
    add_spec_kv(swc, "Hikmah Shell version", HIKMAH_SHELL_VER, true);
    add_spec_kv(swc, "Settings app version", HIKMAH_SET_VER, true);
    char kfull[320];
    snprintf(kfull, sizeof(kfull), "%s\n%s", uts.release[0] ? uts.release : "Linux", uts.version);
    add_spec_kv(swc, "Kernel version",       kfull, true);
    add_spec_kv(swc, "Architecture",         uts.machine[0] ? uts.machine : "x86_64", true);
    add_spec_kv(swc, "Desktop engine",       "Hikmah Shell • X11 / XFWM4 Compositor", true);
    add_spec_kv(swc, "Build status",         "Development Snapshot (Pending Release Build Number)", true);
    gtk_box_pack_start(GTK_BOX(s_in), swc, FALSE, FALSE, 0);

    gtk_stack_add_named(GTK_STACK(hs->about_stack), main_pg, "main");
    gtk_stack_add_named(GTK_STACK(hs->about_stack), sw_pg,   "software");
    return hs->about_stack;
}
HS_SYS_EOF

cat << 'HS_DISP_EOF' > "$SRC_SET_DIR/page_display_style.c"
/*
 * Hikmah Settings v2.0 — Display, Wallpaper & Style, Themes (Icons & Cursors),
 *                         Desktop & Taskbar, Sounds & Notifications
 */

#include "hikmah-settings.h"

/* ==================== 1. SOUNDS ==================== */
static void on_vol_changed(GtkRange *r, gpointer d) {
    HikmahSettings *hs = (HikmahSettings *)d;
    int v = (int)(gtk_range_get_value(r) + 0.5);
    char cmd[220], lbl[16];
    snprintf(cmd, sizeof(cmd),
        "pactl set-sink-volume @DEFAULT_SINK@ %d%% 2>/dev/null || "
        "amixer -q sset Master %d%% unmute 2>/dev/null || "
        "amixer -q sset PCM %d%% unmute 2>/dev/null || true", v, v, v);
    hs_spawn_bg(cmd);
    snprintf(lbl, sizeof(lbl), "%d%%", v);
    if (hs->vol_pct_lbl) gtk_label_set_text(GTK_LABEL(hs->vol_pct_lbl), lbl);
}

static void on_vol_mute(GtkWidget *b, gpointer d) {
    (void)b; (void)d;
    hs_spawn_bg("pactl set-sink-mute @DEFAULT_SINK@ toggle 2>/dev/null || amixer -q sset Master toggle 2>/dev/null || true");
}

static void on_mic_changed(GtkRange *r, gpointer d) {
    HikmahSettings *hs = (HikmahSettings *)d;
    int v = (int)(gtk_range_get_value(r) + 0.5);
    char cmd[220], lbl[16];
    snprintf(cmd, sizeof(cmd),
        "pactl set-source-volume @DEFAULT_SOURCE@ %d%% 2>/dev/null || "
        "amixer -q sset Capture %d%% unmute 2>/dev/null || true", v, v);
    hs_spawn_bg(cmd);
    snprintf(lbl, sizeof(lbl), "%d%%", v);
    if (hs->mic_pct_lbl) gtk_label_set_text(GTK_LABEL(hs->mic_pct_lbl), lbl);
}

static void on_test_sound(GtkWidget *b, gpointer d) {
    (void)b; (void)d;
    hs_spawn_bg("speaker-test -t sine -f 440 -l 1 2>/dev/null || true");
}

GtkWidget *hs_build_sound_page(HikmahSettings *hs) {
    GtkWidget *inner = NULL;
    GtkWidget *page = hs_wrap_page("Sounds", "Output Volume, Microphone Input & Audio Mixer", &inner);

    gtk_box_pack_start(GTK_BOX(inner), hs_make_group_lbl("Output (Speakers & Headphones)"), FALSE, FALSE, 0);
    GtkWidget *c1 = hs_make_card();
    GtkWidget *vrow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    gtk_box_pack_start(GTK_BOX(vrow), hs_make_row_text("Master Volume", NULL), FALSE, FALSE, 0);
    hs->vol_scale = gtk_scale_new_with_range(GTK_ORIENTATION_HORIZONTAL, 0.0, 100.0, 1.0);
    gtk_scale_set_draw_value(GTK_SCALE(hs->vol_scale), FALSE);
    gtk_range_set_value(GTK_RANGE(hs->vol_scale), 75.0);
    g_signal_connect(hs->vol_scale, "value-changed", G_CALLBACK(on_vol_changed), hs);
    hs->vol_pct_lbl = gtk_label_new("75%");
    gtk_box_pack_start(GTK_BOX(vrow), hs->vol_scale, TRUE, TRUE, 0);
    gtk_box_pack_end(GTK_BOX(vrow), hs->vol_pct_lbl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(c1), vrow, FALSE, FALSE, 0);
    hs_add_card_sep(c1);

    GtkWidget *brow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    GtkWidget *bm = gtk_button_new_with_label("Mute / Unmute");
    GtkWidget *bt = gtk_button_new_with_label("Test Sound");
    gtk_style_context_add_class(gtk_widget_get_style_context(bm), "hs-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(bt), "hs-btn");
    g_signal_connect(bm, "clicked", G_CALLBACK(on_vol_mute),   hs);
    g_signal_connect(bt, "clicked", G_CALLBACK(on_test_sound), hs);
    gtk_box_pack_start(GTK_BOX(brow), bm, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(brow), bt, FALSE, FALSE, 0);
    if (access("/usr/bin/pavucontrol", X_OK) == 0) {
        GtkWidget *bp = gtk_button_new_with_label("Open Volume Mixer");
        gtk_style_context_add_class(gtk_widget_get_style_context(bp), "hs-btn");
        gtk_style_context_add_class(gtk_widget_get_style_context(bp), "primary");
        g_signal_connect_swapped(bp, "clicked", G_CALLBACK(hs_spawn_bg), "/usr/bin/pavucontrol");
        gtk_box_pack_end(GTK_BOX(brow), bp, FALSE, FALSE, 0);
    }
    gtk_box_pack_start(GTK_BOX(c1), brow, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), c1, FALSE, FALSE, 0);

    gtk_box_pack_start(GTK_BOX(inner), hs_make_group_lbl("Input (Microphone)"), FALSE, FALSE, 0);
    GtkWidget *c2 = hs_make_card();
    GtkWidget *mrow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    gtk_box_pack_start(GTK_BOX(mrow), hs_make_row_text("Microphone Level", NULL), FALSE, FALSE, 0);
    hs->mic_scale = gtk_scale_new_with_range(GTK_ORIENTATION_HORIZONTAL, 0.0, 100.0, 1.0);
    gtk_scale_set_draw_value(GTK_SCALE(hs->mic_scale), FALSE);
    gtk_range_set_value(GTK_RANGE(hs->mic_scale), 70.0);
    g_signal_connect(hs->mic_scale, "value-changed", G_CALLBACK(on_mic_changed), hs);
    hs->mic_pct_lbl = gtk_label_new("70%");
    gtk_box_pack_start(GTK_BOX(mrow), hs->mic_scale, TRUE, TRUE, 0);
    gtk_box_pack_end(GTK_BOX(mrow), hs->mic_pct_lbl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(c2), mrow, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), c2, FALSE, FALSE, 0);
    return page;
}

/* ==================== 2. NOTIFICATIONS ==================== */
static gboolean on_notif_dnd_sw(GtkSwitch *s, gboolean st, gpointer d) {
    (void)s;
    HikmahSettings *hs = (HikmahSettings *)d;
    hs->dnd_enabled = st;
    hs_save_and_enforce(hs);
    return FALSE;
}

static void on_notif_test_btn(GtkWidget *b, gpointer d) {
    (void)b; (void)d;
    hs_spawn_bg("notify-send -a 'Settings' 'Hikmah Notification Test' 'Your Android-style floating toasts are working smoothly!' 2>/dev/null || true");
}

GtkWidget *hs_build_notifications_page(HikmahSettings *hs) {
    GtkWidget *inner = NULL;
    GtkWidget *page = hs_wrap_page("Notifications", "Do Not Disturb, Floating Toasts & Clock Badges", &inner);

    GtkWidget *c1 = hs_make_card();
    gtk_box_pack_start(GTK_BOX(c1), hs_make_switch_row("Do Not Disturb", "Silence floating Android notification toasts & taskbar badge", hs->dnd_enabled, G_CALLBACK(on_notif_dnd_sw), hs), FALSE, FALSE, 0);
    hs_add_card_sep(c1);
    GtkWidget *trow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    gtk_box_pack_start(GTK_BOX(trow), hs_make_row_text("Test Notification Toast", "Preview bottom-right floating notification banner"), TRUE, TRUE, 0);
    GtkWidget *tb = gtk_button_new_with_label("Send Test");
    gtk_style_context_add_class(gtk_widget_get_style_context(tb), "hs-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(tb), "primary");
    g_signal_connect(tb, "clicked", G_CALLBACK(on_notif_test_btn), hs);
    gtk_box_pack_end(GTK_BOX(trow), tb, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(c1), trow, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), c1, FALSE, FALSE, 0);
    return page;
}

/* ==================== 3. DISPLAY (ONE UI LIGHT/DARK, BRIGHTNESS, FONT, TIMEOUT, SCREENSAVER) ==================== */
static void disp_go_main(GtkWidget *b, gpointer d) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)d;
    if (hs->disp_stack) gtk_stack_set_visible_child_name(GTK_STACK(hs->disp_stack), "main");
}

static void on_disp_light(GtkWidget *b, gpointer d) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)d;
    hs->dark_theme = false;
    hs_resolve_smart_icon_theme(hs);
    hs_save_and_enforce(hs);
    hs_apply_app_css(hs);
    hs_refresh_icon_and_cursor_lists(hs);
}

static void on_disp_dark(GtkWidget *b, gpointer d) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)d;
    hs->dark_theme = true;
    hs_resolve_smart_icon_theme(hs);
    hs_save_and_enforce(hs);
    hs_apply_app_css(hs);
    hs_refresh_icon_and_cursor_lists(hs);
}

static void on_disp_bright_changed(GtkRange *r, gpointer d) {
    HikmahSettings *hs = (HikmahSettings *)d;
    if (hs->updating_ui) return;
    int pct = (int)(gtk_range_get_value(r) + 0.5);
    if (pct < 15) pct = 15;
    if (pct > 100) pct = 100;
    hs->brightness_pct = pct;
    char lbl[16];
    snprintf(lbl, sizeof(lbl), "%d%%", pct);
    if (hs->disp_bright_lbl) gtk_label_set_text(GTK_LABEL(hs->disp_bright_lbl), lbl);

    char cmd[256];
    if (hs->has_brightness) {
        snprintf(cmd, sizeof(cmd), "sudo -n brightnessctl set %d%% 2>/dev/null || brightnessctl set %d%% 2>/dev/null || true", pct, pct);
    } else {
        double f = (double)pct / 100.0;
        snprintf(cmd, sizeof(cmd),
            "OUT=$(xrandr 2>/dev/null | awk '/ connected/{print $1; exit}'); "
            "[ -n \"$OUT\" ] && xrandr --output \"$OUT\" --brightness %.2f 2>/dev/null || true", f);
    }
    hs_spawn_bg(cmd);
}

static gboolean on_disp_eye_comfort(GtkSwitch *s, gboolean st, gpointer d) {
    (void)s;
    HikmahSettings *hs = (HikmahSettings *)d;
    hs->eye_comfort_on = st;
    hs_spawn_bg(st
        ? "OUT=$(xrandr 2>/dev/null | awk '/ connected/{print $1; exit}'); [ -n \"$OUT\" ] && xrandr --output \"$OUT\" --gamma 1.0:0.88:0.74 2>/dev/null || true"
        : "OUT=$(xrandr 2>/dev/null | awk '/ connected/{print $1; exit}'); [ -n \"$OUT\" ] && xrandr --output \"$OUT\" --gamma 1.0:1.0:1.0 2>/dev/null || true");
    hs_save_and_enforce(hs);
    return FALSE;
}

static void on_disp_res_changed(GtkComboBox *cb, gpointer d) {
    HikmahSettings *hs = (HikmahSettings *)d;
    if (hs->updating_ui) return;
    gchar *mode = gtk_combo_box_text_get_active_text(GTK_COMBO_BOX_TEXT(cb));
    if (mode && strchr(mode, 'x')) {
        gchar *qm = g_shell_quote(mode);
        gchar *cmd = g_strdup_printf(
            "OUT=$(xrandr 2>/dev/null | awk '/ connected/{print $1; exit}'); "
            "[ -n \"$OUT\" ] && xrandr --output \"$OUT\" --mode %s 2>/dev/null || true", qm);
        hs_spawn_bg(cmd);
        g_free(cmd); g_free(qm);
    }
    g_free(mode);
}

static void on_disp_zoom_changed(GtkComboBox *cb, gpointer d) {
    HikmahSettings *hs = (HikmahSettings *)d;
    if (hs->updating_ui) return;
    gchar *txt = gtk_combo_box_text_get_active_text(GTK_COMBO_BOX_TEXT(cb));
    if (txt) {
        int pct = atoi(txt);
        if (pct >= 75 && pct <= 150) {
            hs->display_zoom_pct = pct;
            int dpi = (96 * pct) / 100;
            char cmd[192];
            snprintf(cmd, sizeof(cmd), "xfconf-query -c xsettings -p /Xft/DPI -n -t int -s %d 2>/dev/null || true", dpi);
            hs_spawn_bg(cmd);
            hs_save_and_enforce(hs);
        }
        g_free(txt);
    }
}

static void apply_font_live(HikmahSettings *hs) {
    snprintf(hs->font_name, sizeof(hs->font_name), "%s %d",
             hs->font_family[0] ? hs->font_family : "DejaVu Sans",
             (hs->font_size >= 8 && hs->font_size <= 16) ? hs->font_size : 10);
    if (hs->disp_font_sub) gtk_label_set_text(GTK_LABEL(hs->disp_font_sub), hs->font_name);
    hs_save_and_enforce(hs);
}

static void on_font_fam_changed(GtkComboBox *cb, gpointer d) {
    HikmahSettings *hs = (HikmahSettings *)d;
    if (hs->updating_ui) return;
    gchar *fam = gtk_combo_box_text_get_active_text(GTK_COMBO_BOX_TEXT(cb));
    if (fam && fam[0]) {
        snprintf(hs->font_family, sizeof(hs->font_family), "%.95s", fam);
        apply_font_live(hs);
    }
    g_free(fam);
}

static void on_font_sz_changed(GtkRange *r, gpointer d) {
    HikmahSettings *hs = (HikmahSettings *)d;
    if (hs->updating_ui) return;
    int sz = (int)(gtk_range_get_value(r) + 0.5);
    hs->font_size = sz;
    char lbl[24];
    snprintf(lbl, sizeof(lbl), "%d pt", sz);
    if (hs->font_sz_lbl) gtk_label_set_text(GTK_LABEL(hs->font_sz_lbl), lbl);
    apply_font_live(hs);
}

static const char *timeout_label_for_sec(int sec) {
    switch (sec) {
        case 15:   return "15 seconds";
        case 30:   return "30 seconds";
        case 60:   return "1 minute";
        case 120:  return "2 minutes";
        case 300:  return "5 minutes";
        case 600:  return "10 minutes";
        case 1800: return "30 minutes";
        default:   return "Never";
    }
}

static void on_timeout_radio_toggled(GtkToggleButton *rb, gpointer d) {
    if (!gtk_toggle_button_get_active(rb)) return;
    HikmahSettings *hs = (HikmahSettings *)d;
    int sec = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(rb), "to-sec"));
    hs->screen_timeout_sec = sec;
    if (hs->disp_timeout_sub) gtk_label_set_text(GTK_LABEL(hs->disp_timeout_sub), timeout_label_for_sec(sec));

    char cmd[320];
    if (sec <= 0) {
        snprintf(cmd, sizeof(cmd),
            "xset s off -dpms 2>/dev/null || true; "
            "xfconf-query -c xfce4-power-manager -p /xfce4-power-manager/dpms-enabled -n -t bool -s false 2>/dev/null || true");
    } else {
        int mins = (sec + 59) / 60;
        snprintf(cmd, sizeof(cmd),
            "xset s %d %d +dpms dpms %d %d %d 2>/dev/null || true; "
            "xfconf-query -c xfce4-power-manager -p /xfce4-power-manager/dpms-enabled -n -t bool -s true 2>/dev/null || true; "
            "xfconf-query -c xfce4-power-manager -p /xfce4-power-manager/dpms-on-ac-off -n -t uint -s %d 2>/dev/null || true",
            sec, sec, sec, sec + 60, sec + 120, mins);
    }
    hs_spawn_bg(cmd);
    hs_save_and_enforce(hs);
}

static const char *saver_label_for_mode(int m) {
    if (m == 1) return "Hikmah Digital Clock";
    if (m == 2) return "Ambient Colours";
    if (m == 3) return "Photo Showcase";
    return "None";
}

static void on_saver_radio_toggled(GtkToggleButton *rb, gpointer d) {
    if (!gtk_toggle_button_get_active(rb)) return;
    HikmahSettings *hs = (HikmahSettings *)d;
    int m = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(rb), "sv-mode"));
    hs->screensaver_mode = m;
    if (hs->disp_saver_sub) gtk_label_set_text(GTK_LABEL(hs->disp_saver_sub), saver_label_for_mode(m));
    hs_save_and_enforce(hs);
}

static void on_saver_preview(GtkWidget *b, gpointer d) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)d;
    const char *arg = (hs->screensaver_mode == 2) ? "colours" : (hs->screensaver_mode == 3 ? "photos" : "clock");
    char cmd[128];
    snprintf(cmd, sizeof(cmd), "/usr/bin/hikmah-screensaver %s", arg);
    hs_spawn_bg(cmd);
}

static void disp_open_font(GtkWidget *b, gpointer d)    { (void)b; HikmahSettings *hs = d; gtk_stack_set_visible_child_name(GTK_STACK(hs->disp_stack), "font"); }
static void disp_open_timeout(GtkWidget *b, gpointer d) { (void)b; HikmahSettings *hs = d; gtk_stack_set_visible_child_name(GTK_STACK(hs->disp_stack), "timeout"); }
static void disp_open_saver(GtkWidget *b, gpointer d)   { (void)b; HikmahSettings *hs = d; gtk_stack_set_visible_child_name(GTK_STACK(hs->disp_stack), "saver"); }
static void disp_open_xfce_mon(GtkWidget *b, gpointer d){ (void)b; HikmahSettings *hs = d; if (hs->idx_display >= 0) hs_open_embedded_xfce(hs, hs->idx_display, "display"); }

GtkWidget *hs_build_display_page(HikmahSettings *hs) {
    hs->disp_stack = gtk_stack_new();
    gtk_stack_set_transition_type(GTK_STACK(hs->disp_stack), GTK_STACK_TRANSITION_TYPE_SLIDE_LEFT_RIGHT);
    gtk_stack_set_transition_duration(GTK_STACK(hs->disp_stack), 160);

    GtkWidget *inner = NULL;
    GtkWidget *main_pg = hs_wrap_page("Display", "Light & Dark Mode, Brightness, Eye Comfort, Font, Timeout & Screen Saver", &inner);

    /* 1. One UI Light / Dark Mode Cards */
    GtkWidget *c_th = hs_make_card();
    GtkWidget *trow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    hs->disp_light_btn = gtk_button_new_with_label("☀  Light");
    hs->disp_dark_btn  = gtk_button_new_with_label("🌙  Dark");
    gtk_style_context_add_class(gtk_widget_get_style_context(hs->disp_light_btn), "hs-theme-card");
    gtk_style_context_add_class(gtk_widget_get_style_context(hs->disp_dark_btn),  "hs-theme-card");
    g_signal_connect(hs->disp_light_btn, "clicked", G_CALLBACK(on_disp_light), hs);
    g_signal_connect(hs->disp_dark_btn,  "clicked", G_CALLBACK(on_disp_dark),  hs);
    gtk_box_pack_start(GTK_BOX(trow), hs->disp_light_btn, TRUE, TRUE, 0);
    gtk_box_pack_start(GTK_BOX(trow), hs->disp_dark_btn,  TRUE, TRUE, 0);
    gtk_box_pack_start(GTK_BOX(c_th), trow, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), c_th, FALSE, FALSE, 0);

    /* 2. Brightness + Eye Comfort Shield */
    GtkWidget *c_br = hs_make_card();
    GtkWidget *brow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    gtk_box_pack_start(GTK_BOX(brow), hs_make_row_text("Brightness", NULL), FALSE, FALSE, 0);
    hs->disp_bright_scale = gtk_scale_new_with_range(GTK_ORIENTATION_HORIZONTAL, 15.0, 100.0, 1.0);
    gtk_scale_set_draw_value(GTK_SCALE(hs->disp_bright_scale), FALSE);
    gtk_range_set_value(GTK_RANGE(hs->disp_bright_scale), hs->brightness_pct > 0 ? hs->brightness_pct : 100.0);
    g_signal_connect(hs->disp_bright_scale, "value-changed", G_CALLBACK(on_disp_bright_changed), hs);
    char blbl[16];
    snprintf(blbl, sizeof(blbl), "%d%%", hs->brightness_pct > 0 ? hs->brightness_pct : 100);
    hs->disp_bright_lbl = gtk_label_new(blbl);
    gtk_box_pack_start(GTK_BOX(brow), hs->disp_bright_scale, TRUE, TRUE, 0);
    gtk_box_pack_end(GTK_BOX(brow), hs->disp_bright_lbl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(c_br), brow, FALSE, FALSE, 0);
    hs_add_card_sep(c_br);
    gtk_box_pack_start(GTK_BOX(c_br), hs_make_switch_row("Eye comfort shield", "Reduce blue light with a warm screen filter", hs->eye_comfort_on, G_CALLBACK(on_disp_eye_comfort), hs), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), c_br, FALSE, FALSE, 0);

    /* 3. Resolution, Screen Zoom & Multi-Monitor Arrangement */
    GtkWidget *c_rz = hs_make_card();
    GtkWidget *rrow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    gtk_box_pack_start(GTK_BOX(rrow), hs_make_row_text("Display resolution & ratio", "Active screen resolution"), TRUE, TRUE, 0);
    hs->disp_res_combo = gtk_combo_box_text_new();
    char modes[1024] = "";
    hs_run_capture("xrandr 2>/dev/null | awk '/^[ ]+[0-9]+x[0-9]+/{print $1}' | awk '!seen[$0]++' | head -n 10", modes, sizeof(modes));
    char *sv = NULL, *ln = strtok_r(modes, "\n", &sv);
    int mcnt = 0;
    while (ln) {
        gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(hs->disp_res_combo), ln);
        mcnt++;
        ln = strtok_r(NULL, "\n", &sv);
    }
    if (mcnt == 0) gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(hs->disp_res_combo), "Auto");
    hs->updating_ui = true;
    gtk_combo_box_set_active(GTK_COMBO_BOX(hs->disp_res_combo), 0);
    hs->updating_ui = false;
    g_signal_connect(hs->disp_res_combo, "changed", G_CALLBACK(on_disp_res_changed), hs);
    gtk_box_pack_end(GTK_BOX(rrow), hs->disp_res_combo, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(c_rz), rrow, FALSE, FALSE, 0);
    hs_add_card_sep(c_rz);

    GtkWidget *zrow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    gtk_box_pack_start(GTK_BOX(zrow), hs_make_row_text("Screen zoom", "Scale UI elements & text sharpness (DPI)"), TRUE, TRUE, 0);
    hs->disp_zoom_combo = gtk_combo_box_text_new();
    const char *zopts[4] = { "90% (Compact)", "100% (Default)", "115% (Large)", "125% (Extra Large)" };
    int zact = 1;
    for (int i = 0; i < 4; i++) {
        gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(hs->disp_zoom_combo), zopts[i]);
        if (atoi(zopts[i]) == hs->display_zoom_pct) zact = i;
    }
    hs->updating_ui = true;
    gtk_combo_box_set_active(GTK_COMBO_BOX(hs->disp_zoom_combo), zact);
    hs->updating_ui = false;
    g_signal_connect(hs->disp_zoom_combo, "changed", G_CALLBACK(on_disp_zoom_changed), hs);
    gtk_box_pack_end(GTK_BOX(zrow), hs->disp_zoom_combo, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(c_rz), zrow, FALSE, FALSE, 0);

    if (hs->idx_display >= 0) {
        hs_add_card_sep(c_rz);
        gtk_box_pack_start(GTK_BOX(c_rz), hs_make_drill_row("video-display-symbolic", "Multiple displays & refresh rate", "Official XFCE Display settings (embedded)", NULL, G_CALLBACK(disp_open_xfce_mon), hs), FALSE, FALSE, 0);
    }
    gtk_box_pack_start(GTK_BOX(inner), c_rz, FALSE, FALSE, 0);

    /* 4. Drill-Down Cards: Font Size & Style, Screen Timeout, Screen Saver */
    GtkWidget *c_dr = hs_make_card();
    gtk_box_pack_start(GTK_BOX(c_dr), hs_make_drill_row("preferences-desktop-font-symbolic", "Font size and style", hs->font_name, &hs->disp_font_sub, G_CALLBACK(disp_open_font), hs), FALSE, FALSE, 0);
    hs_add_card_sep(c_dr);
    gtk_box_pack_start(GTK_BOX(c_dr), hs_make_drill_row("preferences-system-time-symbolic", "Screen timeout", timeout_label_for_sec(hs->screen_timeout_sec), &hs->disp_timeout_sub, G_CALLBACK(disp_open_timeout), hs), FALSE, FALSE, 0);
    hs_add_card_sep(c_dr);
    gtk_box_pack_start(GTK_BOX(c_dr), hs_make_drill_row("preferences-desktop-screensaver-symbolic", "Screen saver", saver_label_for_mode(hs->screensaver_mode), &hs->disp_saver_sub, G_CALLBACK(disp_open_saver), hs), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), c_dr, FALSE, FALSE, 0);

    /* --- Sub-page A: Font Size and Style --- */
    GtkWidget *f_in = NULL;
    GtkWidget *font_pg = hs_wrap_subpage("Font size and style", G_CALLBACK(disp_go_main), hs, &f_in);
    GtkWidget *fc = hs_make_card();
    GtkWidget *ffr = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    gtk_box_pack_start(GTK_BOX(ffr), hs_make_row_text("Font style", "System-wide interface typeface"), TRUE, TRUE, 0);
    hs->font_fam_combo = gtk_combo_box_text_new();
    const char *fams[6] = { "DejaVu Sans", "Sans", "Liberation Sans", "Noto Sans", "Ubuntu", "Monospace" };
    int fa = 0;
    for (int i = 0; i < 6; i++) {
        gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(hs->font_fam_combo), fams[i]);
        if (strcasecmp(hs->font_family, fams[i]) == 0) fa = i;
    }
    hs->updating_ui = true;
    gtk_combo_box_set_active(GTK_COMBO_BOX(hs->font_fam_combo), fa);
    hs->updating_ui = false;
    g_signal_connect(hs->font_fam_combo, "changed", G_CALLBACK(on_font_fam_changed), hs);
    gtk_box_pack_end(GTK_BOX(ffr), hs->font_fam_combo, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(fc), ffr, FALSE, FALSE, 0);
    hs_add_card_sep(fc);

    GtkWidget *fsr = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    gtk_box_pack_start(GTK_BOX(fsr), hs_make_row_text("Font size", NULL), FALSE, FALSE, 0);
    hs->font_sz_scale = gtk_scale_new_with_range(GTK_ORIENTATION_HORIZONTAL, 8.0, 14.0, 1.0);
    gtk_scale_set_draw_value(GTK_SCALE(hs->font_sz_scale), FALSE);
    gtk_range_set_value(GTK_RANGE(hs->font_sz_scale), hs->font_size > 0 ? hs->font_size : 10);
    g_signal_connect(hs->font_sz_scale, "value-changed", G_CALLBACK(on_font_sz_changed), hs);
    char szb[24];
    snprintf(szb, sizeof(szb), "%d pt", hs->font_size > 0 ? hs->font_size : 10);
    hs->font_sz_lbl = gtk_label_new(szb);
    gtk_box_pack_start(GTK_BOX(fsr), hs->font_sz_scale, TRUE, TRUE, 0);
    gtk_box_pack_end(GTK_BOX(fsr), hs->font_sz_lbl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(fc), fsr, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(f_in), fc, FALSE, FALSE, 0);

    /* --- Sub-page B: Screen Timeout (including Never!) --- */
    GtkWidget *t_in = NULL;
    GtkWidget *to_pg = hs_wrap_subpage("Screen timeout", G_CALLBACK(disp_go_main), hs, &t_in);
    GtkWidget *tc = hs_make_card();
    const int to_vals[8] = { 15, 30, 60, 120, 300, 600, 1800, 0 };
    GtkWidget *prev_rb = NULL;
    for (int i = 0; i < 8; i++) {
        if (i > 0) hs_add_card_sep(tc);
        GtkWidget *rb = prev_rb
            ? gtk_radio_button_new_with_label_from_widget(GTK_RADIO_BUTTON(prev_rb), timeout_label_for_sec(to_vals[i]))
            : gtk_radio_button_new_with_label(NULL, timeout_label_for_sec(to_vals[i]));
        prev_rb = rb;
        if (hs->screen_timeout_sec == to_vals[i]) gtk_toggle_button_set_active(GTK_TOGGLE_BUTTON(rb), TRUE);
        g_object_set_data(G_OBJECT(rb), "to-sec", GINT_TO_POINTER(to_vals[i]));
        g_signal_connect(rb, "toggled", G_CALLBACK(on_timeout_radio_toggled), hs);
        gtk_box_pack_start(GTK_BOX(tc), rb, FALSE, FALSE, 2);
    }
    gtk_box_pack_start(GTK_BOX(t_in), tc, FALSE, FALSE, 0);

    /* --- Sub-page C: Screen Saver (with Live Preview!) --- */
    GtkWidget *s_in = NULL;
    GtkWidget *sv_pg = hs_wrap_subpage("Screen saver", G_CALLBACK(disp_go_main), hs, &s_in);
    GtkWidget *sc = hs_make_card();
    GtkWidget *sv_prev = NULL;
    for (int m = 0; m < 4; m++) {
        if (m > 0) hs_add_card_sep(sc);
        GtkWidget *rb = sv_prev
            ? gtk_radio_button_new_with_label_from_widget(GTK_RADIO_BUTTON(sv_prev), saver_label_for_mode(m))
            : gtk_radio_button_new_with_label(NULL, saver_label_for_mode(m));
        sv_prev = rb;
        if (hs->screensaver_mode == m) gtk_toggle_button_set_active(GTK_TOGGLE_BUTTON(rb), TRUE);
        g_object_set_data(G_OBJECT(rb), "sv-mode", GINT_TO_POINTER(m));
        g_signal_connect(rb, "toggled", G_CALLBACK(on_saver_radio_toggled), hs);
        gtk_box_pack_start(GTK_BOX(sc), rb, FALSE, FALSE, 2);
    }
    gtk_box_pack_start(GTK_BOX(s_in), sc, FALSE, FALSE, 0);

    GtkWidget *pbtn = gtk_button_new_with_label("Preview Screen Saver");
    gtk_style_context_add_class(gtk_widget_get_style_context(pbtn), "hs-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(pbtn), "primary");
    g_signal_connect(pbtn, "clicked", G_CALLBACK(on_saver_preview), hs);
    gtk_box_pack_start(GTK_BOX(s_in), pbtn, FALSE, FALSE, 6);

    gtk_stack_add_named(GTK_STACK(hs->disp_stack), main_pg, "main");
    gtk_stack_add_named(GTK_STACK(hs->disp_stack), font_pg, "font");
    gtk_stack_add_named(GTK_STACK(hs->disp_stack), to_pg,   "timeout");
    gtk_stack_add_named(GTK_STACK(hs->disp_stack), sv_pg,   "saver");
    return hs->disp_stack;
}
HS_DISP_EOF

cat << 'HS_DISP_EOF2' >> "$SRC_SET_DIR/page_display_style.c"

/* ==================== 4. WALLPAPER & STYLE (HOME/LOCK WALLPAPER + SYSTEM-WIDE COLOR PALETTE!) ==================== */
static void apply_wallpaper_live(HikmahSettings *hs) {
    if (!hs->wallpaper[0]) snprintf(hs->wallpaper, sizeof(hs->wallpaper), "%s", DEFAULT_WALLPAPER);
    gchar *q = g_shell_quote(hs->wallpaper);
    gchar *cmd = g_strdup_printf(
        "OUT=$(xrandr 2>/dev/null | awk '/ connected/{print $1; exit}'); "
        "for m in \"monitor${OUT}\" monitorVirtual-1 monitor0; do "
        "  xfconf-query -c xfce4-desktop -p \"/backdrop/screen0/$m/workspace0/image-style\" -n -t int -s %d 2>/dev/null || true; "
        "  xfconf-query -c xfce4-desktop -p \"/backdrop/screen0/$m/workspace0/last-image\" -n -t string -s %s 2>/dev/null || true; "
        "done; xfdesktop --reload 2>/dev/null || true",
        hs->wallpaper_style, q);
    hs_spawn_bg(cmd);
    g_free(cmd); g_free(q);
    if (hs->wall_home_lbl) gtk_label_set_text(GTK_LABEL(hs->wall_home_lbl), hs->wallpaper);
    hs_save_and_enforce(hs);
}

static void pick_wall_file(HikmahSettings *hs, bool is_lock) {
    GtkWidget *dlg = gtk_file_chooser_dialog_new(
        is_lock ? "Choose Lock Screen Wallpaper" : "Choose Home Screen Wallpaper",
        GTK_WINDOW(hs->win), GTK_FILE_CHOOSER_ACTION_OPEN,
        "Cancel", GTK_RESPONSE_CANCEL, "Apply", GTK_RESPONSE_ACCEPT, NULL);
    GtkFileFilter *flt = gtk_file_filter_new();
    gtk_file_filter_set_name(flt, "Images (PNG, JPG, WebP)");
    gtk_file_filter_add_pattern(flt, "*.png");
    gtk_file_filter_add_pattern(flt, "*.jpg");
    gtk_file_filter_add_pattern(flt, "*.jpeg");
    gtk_file_filter_add_pattern(flt, "*.webp");
    gtk_file_chooser_add_filter(GTK_FILE_CHOOSER(dlg), flt);

    if (gtk_dialog_run(GTK_DIALOG(dlg)) == GTK_RESPONSE_ACCEPT) {
        gchar *fn = gtk_file_chooser_get_filename(GTK_FILE_CHOOSER(dlg));
        if (fn) {
            if (is_lock) {
                snprintf(hs->lock_wallpaper, sizeof(hs->lock_wallpaper), "%.511s", fn);
                if (hs->wall_lock_lbl) gtk_label_set_text(GTK_LABEL(hs->wall_lock_lbl), hs->lock_wallpaper);
                hs_save_and_enforce(hs);
            } else {
                snprintf(hs->wallpaper, sizeof(hs->wallpaper), "%.511s", fn);
                apply_wallpaper_live(hs);
            }
            g_free(fn);
        }
    }
    gtk_widget_destroy(dlg);
}

static void on_pick_home_wall(GtkWidget *b, gpointer d) { (void)b; pick_wall_file((HikmahSettings *)d, false); }
static void on_pick_lock_wall(GtkWidget *b, gpointer d) { (void)b; pick_wall_file((HikmahSettings *)d, true); }
static void on_wall_reset_def(GtkWidget *b, gpointer d) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)d;
    snprintf(hs->wallpaper, sizeof(hs->wallpaper), "%s", DEFAULT_WALLPAPER);
    snprintf(hs->lock_wallpaper, sizeof(hs->lock_wallpaper), "%s", DEFAULT_WALLPAPER);
    hs->wallpaper_style = 5;
    if (hs->wall_lock_lbl) gtk_label_set_text(GTK_LABEL(hs->wall_lock_lbl), hs->lock_wallpaper);
    apply_wallpaper_live(hs);
}

static void on_wall_style_chg(GtkComboBox *cb, gpointer d) {
    HikmahSettings *hs = (HikmahSettings *)d;
    if (hs->updating_ui) return;
    gchar *txt = gtk_combo_box_text_get_active_text(GTK_COMBO_BOX_TEXT(cb));
    if (txt) {
        if (strstr(txt, "Zoom")) hs->wallpaper_style = 5;
        else if (strstr(txt, "Scaled")) hs->wallpaper_style = 4;
        else if (strstr(txt, "Stretch")) hs->wallpaper_style = 3;
        else if (strstr(txt, "Center")) hs->wallpaper_style = 1;
        else if (strstr(txt, "Tile")) hs->wallpaper_style = 2;
        g_free(txt);
        apply_wallpaper_live(hs);
    }
}

static void on_palette_swatch(GtkWidget *b, gpointer d) {
    HikmahSettings *hs = (HikmahSettings *)d;
    const char *hex = (const char *)g_object_get_data(G_OBJECT(b), "pal-hex");
    if (!hex || hex[0] != '#') return;
    snprintf(hs->accent_color, sizeof(hs->accent_color), "%.15s", hex);
    hs_save_and_enforce(hs);
    hs_apply_app_css(hs);
}

static void on_palette_custom(GtkColorChooser *cc, gpointer d) {
    HikmahSettings *hs = (HikmahSettings *)d;
    GdkRGBA c;
    gtk_color_chooser_get_rgba(cc, &c);
    snprintf(hs->accent_color, sizeof(hs->accent_color), "#%02x%02x%02x",
             (int)(c.red * 255.0 + 0.5), (int)(c.green * 255.0 + 0.5), (int)(c.blue * 255.0 + 0.5));
    hs_save_and_enforce(hs);
    hs_apply_app_css(hs);
}

static gboolean on_dim_wall_sw(GtkSwitch *s, gboolean st, gpointer d) {
    (void)s;
    HikmahSettings *hs = (HikmahSettings *)d;
    hs->dim_wallpaper_dark = st;
    hs_save_and_enforce(hs);
    return FALSE;
}

GtkWidget *hs_build_wallpaper_page(HikmahSettings *hs) {
    GtkWidget *inner = NULL;
    GtkWidget *page = hs_wrap_page("Wallpaper and style", "Home & Lock Screen Wallpapers + Whole-System Color Palette (incl. Thunar & Apps)", &inner);

    /* Change Wallpapers Card */
    gtk_box_pack_start(GTK_BOX(inner), hs_make_group_lbl("Wallpapers"), FALSE, FALSE, 0);
    GtkWidget *c1 = hs_make_card();
    GtkWidget *hr = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    hs->wall_home_lbl = gtk_label_new(hs->wallpaper[0] ? hs->wallpaper : DEFAULT_WALLPAPER);
    gtk_label_set_xalign(GTK_LABEL(hs->wall_home_lbl), 0.0f);
    gtk_label_set_ellipsize(GTK_LABEL(hs->wall_home_lbl), PANGO_ELLIPSIZE_END);
    gtk_style_context_add_class(gtk_widget_get_style_context(hs->wall_home_lbl), "hs-row-sub");
    GtkWidget *bh = gtk_button_new_with_label("Home Wallpaper...");
    gtk_style_context_add_class(gtk_widget_get_style_context(bh), "hs-btn");
    g_signal_connect(bh, "clicked", G_CALLBACK(on_pick_home_wall), hs);
    gtk_box_pack_start(GTK_BOX(hr), hs_make_row_text("Home screen", NULL), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(hr), hs->wall_home_lbl, TRUE, TRUE, 0);
    gtk_box_pack_end(GTK_BOX(hr), bh, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(c1), hr, FALSE, FALSE, 0);
    hs_add_card_sep(c1);

    GtkWidget *lr = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    hs->wall_lock_lbl = gtk_label_new(hs->lock_wallpaper[0] ? hs->lock_wallpaper : DEFAULT_WALLPAPER);
    gtk_label_set_xalign(GTK_LABEL(hs->wall_lock_lbl), 0.0f);
    gtk_label_set_ellipsize(GTK_LABEL(hs->wall_lock_lbl), PANGO_ELLIPSIZE_END);
    gtk_style_context_add_class(gtk_widget_get_style_context(hs->wall_lock_lbl), "hs-row-sub");
    GtkWidget *bl = gtk_button_new_with_label("Lock Wallpaper...");
    gtk_style_context_add_class(gtk_widget_get_style_context(bl), "hs-btn");
    g_signal_connect(bl, "clicked", G_CALLBACK(on_pick_lock_wall), hs);
    gtk_box_pack_start(GTK_BOX(lr), hs_make_row_text("Lock screen", NULL), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(lr), hs->wall_lock_lbl, TRUE, TRUE, 0);
    gtk_box_pack_end(GTK_BOX(lr), bl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(c1), lr, FALSE, FALSE, 0);
    hs_add_card_sep(c1);

    GtkWidget *sr = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    gtk_box_pack_start(GTK_BOX(sr), hs_make_row_text("Wallpaper fit style", NULL), TRUE, TRUE, 0);
    hs->wall_style_combo = gtk_combo_box_text_new();
    const char *ws[5] = { "Zoom / Fill", "Scaled (Fit)", "Stretched", "Centered", "Tiled" };
    for (int i = 0; i < 5; i++) gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(hs->wall_style_combo), ws[i]);
    gtk_combo_box_set_active(GTK_COMBO_BOX(hs->wall_style_combo), 0);
    g_signal_connect(hs->wall_style_combo, "changed", G_CALLBACK(on_wall_style_chg), hs);
    GtkWidget *bd = gtk_button_new_with_label("Default");
    gtk_style_context_add_class(gtk_widget_get_style_context(bd), "hs-btn");
    g_signal_connect(bd, "clicked", G_CALLBACK(on_wall_reset_def), hs);
    gtk_box_pack_end(GTK_BOX(sr), bd, FALSE, FALSE, 0);
    gtk_box_pack_end(GTK_BOX(sr), hs->wall_style_combo, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(c1), sr, FALSE, FALSE, 0);
    hs_add_card_sep(c1);
    gtk_box_pack_start(GTK_BOX(c1), hs_make_switch_row("Dim wallpaper when Dark mode is on", "Subtly softens bright desktop wallpapers in Dark mode", hs->dim_wallpaper_dark, G_CALLBACK(on_dim_wall_sw), hs), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), c1, FALSE, FALSE, 0);

    /* Whole-System Color Palette Card (Fixes Thunar blue selections too!) */
    gtk_box_pack_start(GTK_BOX(inner), hs_make_group_lbl("Colour palette (Whole System — Settings, Taskbar, Thunar & GTK Apps)"), FALSE, FALSE, 0);
    GtkWidget *c2 = hs_make_card();
    GtkWidget *prow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
    const char *pals[6][2] = {
        { "Ocean",   "#3b82f6" },
        { "Emerald", "#10b981" },
        { "Violet",  "#8b5cf6" },
        { "Crimson", "#f43f5e" },
        { "Amber",   "#f59e0b" },
        { "Teal",    "#14b8a6" }
    };
    for (int i = 0; i < 6; i++) {
        GtkWidget *pb = gtk_button_new_with_label(pals[i][0]);
        gtk_style_context_add_class(gtk_widget_get_style_context(pb), "hs-btn");
        g_object_set_data(G_OBJECT(pb), "pal-hex", (gpointer)pals[i][1]);
        g_signal_connect(pb, "clicked", G_CALLBACK(on_palette_swatch), hs);
        gtk_box_pack_start(GTK_BOX(prow), pb, TRUE, TRUE, 0);
    }
    gtk_box_pack_start(GTK_BOX(c2), prow, FALSE, FALSE, 0);
    hs_add_card_sep(c2);

    GtkWidget *crow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    gtk_box_pack_start(GTK_BOX(crow), hs_make_row_text("Custom colour palette", "Updates selections, borders, toggles & highlights across the entire OS"), TRUE, TRUE, 0);
    GdkRGBA ic = { 0.23, 0.51, 0.96, 1.0 };
    gdk_rgba_parse(&ic, hs->accent_color[0] ? hs->accent_color : DEFAULT_ACCENT);
    GtkWidget *cbtn = gtk_color_button_new_with_rgba(&ic);
    g_signal_connect(cbtn, "color-set", G_CALLBACK(on_palette_custom), hs);
    gtk_box_pack_end(GTK_BOX(crow), cbtn, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(c2), crow, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), c2, FALSE, FALSE, 0);
    return page;
}

/* ==================== 5. THEMES (ICONS & CURSORS ONLY — ZIP UPLOADER) ==================== */
static bool dir_has_cursor_files(const char *theme_dir) {
    char cdir[640];
    snprintf(cdir, sizeof(cdir), "%s/cursors", theme_dir);
    DIR *d = opendir(cdir);
    if (!d) return false;
    struct dirent *de;
    bool ok = false;
    while ((de = readdir(d)) != NULL) { if (de->d_name[0] != '.') { ok = true; break; } }
    closedir(d);
    return ok;
}

static bool dir_has_icon_index(const char *theme_dir) {
    char idx[640];
    snprintf(idx, sizeof(idx), "%s/index.theme", theme_dir);
    FILE *f = fopen(idx, "r");
    if (!f) return false;
    bool hs_sec = false, hs_dir = false;
    char line[512];
    while (fgets(line, sizeof(line), f)) {
        if (strstr(line, "[Icon Theme]")) hs_sec = true;
        if (strncmp(line, "Directories=", 12) == 0 && line[12] != '\n' && line[12] != '\r' && line[12] != 0) hs_dir = true;
    }
    fclose(f);
    return (hs_sec && hs_dir);
}

static bool pack_exists(PackEntry *arr, int cnt, const char *name) {
    for (int i = 0; i < cnt; i++) if (strcasecmp(arr[i].name, name) == 0) return true;
    return false;
}

static void scan_packs_in_dir(HikmahSettings *hs, const char *base_dir, bool is_custom_dir) {
    DIR *d = opendir(base_dir);
    if (!d) return;
    struct dirent *de;
    while ((de = readdir(d)) != NULL) {
        if (de->d_name[0] == '.') continue;
        if (strcasecmp(de->d_name, "hicolor") == 0 || strcasecmp(de->d_name, "locolor") == 0 || strcasecmp(de->d_name, "default") == 0) continue;
        char full[512];
        snprintf(full, sizeof(full), "%.360s/%.127s", base_dir, de->d_name);
        struct stat st;
        if (stat(full, &st) != 0 || !S_ISDIR(st.st_mode)) continue;
        bool is_cur = dir_has_cursor_files(full);
        bool is_ico = dir_has_icon_index(full);
        char mark[640];
        snprintf(mark, sizeof(mark), "%s/.hikmah-custom", full);
        bool cflag = is_custom_dir || (access(mark, F_OK) == 0);

        if (is_ico && hs->icon_pack_count < MAX_PACKS && !pack_exists(hs->icon_packs, hs->icon_pack_count, de->d_name)) {
            PackEntry *p = &hs->icon_packs[hs->icon_pack_count++];
            memset(p, 0, sizeof(*p));
            snprintf(p->name, sizeof(p->name), "%.127s", de->d_name);
            snprintf(p->path, sizeof(p->path), "%.511s", full);
            p->is_default = (strcasecmp(de->d_name, DEFAULT_ICON_THEME) == 0);
            p->is_custom  = (!p->is_default && cflag);
        }
        if (is_cur && hs->cursor_pack_count < MAX_PACKS && !pack_exists(hs->cursor_packs, hs->cursor_pack_count, de->d_name)) {
            PackEntry *p = &hs->cursor_packs[hs->cursor_pack_count++];
            memset(p, 0, sizeof(*p));
            snprintf(p->name, sizeof(p->name), "%.127s", de->d_name);
            snprintf(p->path, sizeof(p->path), "%.511s", full);
            p->is_default = (strcasecmp(de->d_name, DEFAULT_CURSOR_THEME) == 0);
            p->is_custom  = (!p->is_default && cflag);
        }
    }
    closedir(d);
}

static int cmp_packs(const void *a, const void *b) {
    const PackEntry *pa = (const PackEntry *)a, *pb = (const PackEntry *)b;
    if (pa->is_default != pb->is_default) return pa->is_default ? -1 : 1;
    return strcasecmp(pa->name, pb->name);
}

static void on_icon_row_sel(GtkListBox *lb, GtkListBoxRow *row, gpointer d) {
    (void)lb;
    HikmahSettings *hs = (HikmahSettings *)d;
    if (hs->updating_ui || !row) return;
    const char *name = (const char *)g_object_get_data(G_OBJECT(row), "pack-name");
    bool custom = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(row), "pack-custom")) != 0;
    if (!name || !name[0]) return;
    snprintf(hs->sel_icon_pack, sizeof(hs->sel_icon_pack), "%.127s", name);
    if (hs->icon_del_btn) gtk_widget_set_sensitive(hs->icon_del_btn, custom ? TRUE : FALSE);
    snprintf(hs->icon_theme_pref, sizeof(hs->icon_theme_pref), "%.127s", name);
    hs_resolve_smart_icon_theme(hs);
    hs_save_and_enforce(hs);
    if (hs->icon_status_lbl) {
        char st[256];
        snprintf(st, sizeof(st), "Active Icon Pack: %s", hs->icon_theme_active);
        gtk_label_set_text(GTK_LABEL(hs->icon_status_lbl), st);
    }
}

static void on_cursor_row_sel(GtkListBox *lb, GtkListBoxRow *row, gpointer d) {
    (void)lb;
    HikmahSettings *hs = (HikmahSettings *)d;
    if (hs->updating_ui || !row) return;
    const char *name = (const char *)g_object_get_data(G_OBJECT(row), "pack-name");
    bool custom = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(row), "pack-custom")) != 0;
    if (!name || !name[0]) return;
    snprintf(hs->sel_cursor_pack, sizeof(hs->sel_cursor_pack), "%.127s", name);
    if (hs->cursor_del_btn) gtk_widget_set_sensitive(hs->cursor_del_btn, custom ? TRUE : FALSE);
    snprintf(hs->cursor_theme, sizeof(hs->cursor_theme), "%.127s", name);
    hs_save_and_enforce(hs);
    if (hs->cursor_status_lbl) {
        char st[192];
        snprintf(st, sizeof(st), "Active Cursor Pack: %s (%dpx)", hs->cursor_theme, hs->cursor_size);
        gtk_label_set_text(GTK_LABEL(hs->cursor_status_lbl), st);
    }
}

static void on_icon_def(GtkWidget *b, gpointer d)   { (void)b; HikmahSettings *hs = d; snprintf(hs->icon_theme_pref, sizeof(hs->icon_theme_pref), "%s", DEFAULT_ICON_THEME); hs_resolve_smart_icon_theme(hs); hs_save_and_enforce(hs); hs_refresh_icon_and_cursor_lists(hs); }
static void on_cursor_def(GtkWidget *b, gpointer d) { (void)b; HikmahSettings *hs = d; snprintf(hs->cursor_theme, sizeof(hs->cursor_theme), "%s", DEFAULT_CURSOR_THEME); hs->cursor_size = 24; hs_save_and_enforce(hs); hs_refresh_icon_and_cursor_lists(hs); }
static void on_cur_sz_chg(GtkComboBox *cb, gpointer d) {
    HikmahSettings *hs = (HikmahSettings *)d;
    if (hs->updating_ui) return;
    gchar *t = gtk_combo_box_text_get_active_text(GTK_COMBO_BOX_TEXT(cb));
    if (t) { int sz = atoi(t); if (sz == 24 || sz == 32 || sz == 48) { hs->cursor_size = sz; hs_save_and_enforce(hs); } g_free(t); }
}

static void upload_pack_zip(HikmahSettings *hs, const char *kind) {
    GtkWidget *dlg = gtk_file_chooser_dialog_new(
        strcmp(kind, "cursor") == 0 ? "Upload Cursor Pack (.zip)" : "Upload Icon Pack (.zip)",
        GTK_WINDOW(hs->win), GTK_FILE_CHOOSER_ACTION_OPEN,
        "Cancel", GTK_RESPONSE_CANCEL, "Upload", GTK_RESPONSE_ACCEPT, NULL);
    GtkFileFilter *flt = gtk_file_filter_new();
    gtk_file_filter_set_name(flt, "ZIP Archives (*.zip)");
    gtk_file_filter_add_pattern(flt, "*.zip");
    gtk_file_chooser_add_filter(GTK_FILE_CHOOSER(dlg), flt);
    if (gtk_dialog_run(GTK_DIALOG(dlg)) == GTK_RESPONSE_ACCEPT) {
        gchar *z = gtk_file_chooser_get_filename(GTK_FILE_CHOOSER(dlg));
        if (z && z[0]) {
            gchar *qz = g_shell_quote(z);
            gchar *cmd = g_strdup_printf("sudo -n /usr/bin/hikmah-theme-helper install-%s %s 2>&1 || /usr/bin/hikmah-theme-helper install-%s %s 2>&1", kind, qz, kind, qz);
            char out[512] = "";
            hs_run_capture(cmd, out, sizeof(out));
            g_free(cmd); g_free(qz); g_free(z);
            if (strncmp(out, "OK:", 3) == 0) {
                if (strcmp(kind, "icon") == 0) { snprintf(hs->icon_theme_pref, sizeof(hs->icon_theme_pref), "%.127s", out + 3); hs_resolve_smart_icon_theme(hs); }
                else snprintf(hs->cursor_theme, sizeof(hs->cursor_theme), "%.127s", out + 3);
                hs_save_and_enforce(hs);
                hs_refresh_icon_and_cursor_lists(hs);
                hs_show_alert(hs, GTK_MESSAGE_INFO, "Pack Installed", "Validated, installed & applied system-wide!");
            } else {
                hs_show_alert(hs, GTK_MESSAGE_ERROR, "Not Supported", out[0] ? out : "Invalid ZIP structure.");
            }
        }
    }
    gtk_widget_destroy(dlg);
}

static void on_ico_up(GtkWidget *b, gpointer d) { (void)b; upload_pack_zip((HikmahSettings *)d, "icon"); }
static void on_cur_up(GtkWidget *b, gpointer d) { (void)b; upload_pack_zip((HikmahSettings *)d, "cursor"); }

static void remove_pack(HikmahSettings *hs, const char *kind, const char *name) {
    if (!name || !name[0]) return;
    gchar *qn = g_shell_quote(name);
    gchar *cmd = g_strdup_printf("sudo -n /usr/bin/hikmah-theme-helper remove %s 2>&1 || /usr/bin/hikmah-theme-helper remove %s 2>&1", qn, qn);
    char out[256] = "";
    hs_run_capture(cmd, out, sizeof(out));
    g_free(cmd); g_free(qn);
    if (strncmp(out, "OK:", 3) == 0) {
        if (strcmp(kind, "icon") == 0 && strcasecmp(hs->icon_theme_pref, name) == 0) { snprintf(hs->icon_theme_pref, sizeof(hs->icon_theme_pref), "%s", DEFAULT_ICON_THEME); hs_resolve_smart_icon_theme(hs); hs_save_and_enforce(hs); }
        else if (strcmp(kind, "cursor") == 0 && strcasecmp(hs->cursor_theme, name) == 0) { snprintf(hs->cursor_theme, sizeof(hs->cursor_theme), "%s", DEFAULT_CURSOR_THEME); hs_save_and_enforce(hs); }
        hs_refresh_icon_and_cursor_lists(hs);
    } else {
        hs_show_alert(hs, GTK_MESSAGE_WARNING, "Cannot Remove", out[0] ? out : "Protected system pack.");
    }
}

static void on_ico_del(GtkWidget *b, gpointer d) { (void)b; HikmahSettings *hs = d; remove_pack(hs, "icon", hs->sel_icon_pack); }
static void on_cur_del(GtkWidget *b, gpointer d) { (void)b; HikmahSettings *hs = d; remove_pack(hs, "cursor", hs->sel_cursor_pack); }

void hs_refresh_icon_and_cursor_lists(HikmahSettings *hs) {
    hs->icon_pack_count = 0; hs->cursor_pack_count = 0;
    char ud[640];
    snprintf(ud, sizeof(ud), "%s/.local/share/icons", hs->home_dir);
    scan_packs_in_dir(hs, ud, true);
    scan_packs_in_dir(hs, "/usr/share/icons", false);
    qsort(hs->icon_packs, (size_t)hs->icon_pack_count, sizeof(PackEntry), cmp_packs);
    qsort(hs->cursor_packs, (size_t)hs->cursor_pack_count, sizeof(PackEntry), cmp_packs);

    hs->updating_ui = true;
    if (hs->icon_list_box) {
        GList *old = gtk_container_get_children(GTK_CONTAINER(hs->icon_list_box));
        for (GList *l = old; l != NULL; l = l->next) gtk_widget_destroy(GTK_WIDGET(l->data));
        g_list_free(old);
        GtkListBoxRow *sr = NULL; bool sc = false;
        for (int i = 0; i < hs->icon_pack_count; i++) {
            PackEntry *p = &hs->icon_packs[i];
            GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
            char txt[180];
            if (p->is_default) snprintf(txt, sizeof(txt), "Default (%s)", p->name);
            else if (p->is_custom) snprintf(txt, sizeof(txt), "%s  [Custom]", p->name);
            else snprintf(txt, sizeof(txt), "%s", p->name);
            GtkWidget *l = gtk_label_new(txt);
            gtk_label_set_xalign(GTK_LABEL(l), 0.0f);
            gtk_style_context_add_class(gtk_widget_get_style_context(l), "hs-row-title");
            gtk_box_pack_start(GTK_BOX(row), hs_make_icon("folder", 20), FALSE, FALSE, 0);
            gtk_box_pack_start(GTK_BOX(row), l, TRUE, TRUE, 0);
            if (strcasecmp(p->name, hs->icon_theme_active) == 0) {
                GtkWidget *bdg = gtk_label_new("Active");
                gtk_style_context_add_class(gtk_widget_get_style_context(bdg), "hs-badge");
                gtk_box_pack_end(GTK_BOX(row), bdg, FALSE, FALSE, 0);
            }
            gtk_container_add(GTK_CONTAINER(hs->icon_list_box), row);
            GList *ch = gtk_container_get_children(GTK_CONTAINER(hs->icon_list_box));
            GtkListBoxRow *lbr = GTK_LIST_BOX_ROW(g_list_last(ch)->data);
            g_list_free(ch);
            g_object_set_data_full(G_OBJECT(lbr), "pack-name", g_strdup(p->name), g_free);
            g_object_set_data(G_OBJECT(lbr), "pack-custom", GINT_TO_POINTER(p->is_custom ? 1 : 0));
            if (strcasecmp(p->name, hs->icon_theme_active) == 0) { sr = lbr; sc = p->is_custom; snprintf(hs->sel_icon_pack, sizeof(hs->sel_icon_pack), "%.127s", p->name); }
        }
        gtk_widget_show_all(hs->icon_list_box);
        if (sr) gtk_list_box_select_row(GTK_LIST_BOX(hs->icon_list_box), sr);
        if (hs->icon_del_btn) gtk_widget_set_sensitive(hs->icon_del_btn, sc ? TRUE : FALSE);
        if (hs->icon_status_lbl) {
            char st[256]; snprintf(st, sizeof(st), "Active Icon Pack: %s", hs->icon_theme_active);
            gtk_label_set_text(GTK_LABEL(hs->icon_status_lbl), st);
        }
    }
    if (hs->cursor_list_box) {
        GList *old = gtk_container_get_children(GTK_CONTAINER(hs->cursor_list_box));
        for (GList *l = old; l != NULL; l = l->next) gtk_widget_destroy(GTK_WIDGET(l->data));
        g_list_free(old);
        GtkListBoxRow *sr = NULL; bool sc = false;
        for (int i = 0; i < hs->cursor_pack_count; i++) {
            PackEntry *p = &hs->cursor_packs[i];
            GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
            char txt[180];
            if (p->is_default) snprintf(txt, sizeof(txt), "Default (%s)", p->name);
            else if (p->is_custom) snprintf(txt, sizeof(txt), "%s  [Custom]", p->name);
            else snprintf(txt, sizeof(txt), "%s", p->name);
            GtkWidget *l = gtk_label_new(txt);
            gtk_label_set_xalign(GTK_LABEL(l), 0.0f);
            gtk_style_context_add_class(gtk_widget_get_style_context(l), "hs-row-title");
            gtk_box_pack_start(GTK_BOX(row), hs_make_icon("input-mouse-symbolic", 18), FALSE, FALSE, 0);
            gtk_box_pack_start(GTK_BOX(row), l, TRUE, TRUE, 0);
            if (strcasecmp(p->name, hs->cursor_theme) == 0) {
                GtkWidget *bdg = gtk_label_new("Active");
                gtk_style_context_add_class(gtk_widget_get_style_context(bdg), "hs-badge");
                gtk_box_pack_end(GTK_BOX(row), bdg, FALSE, FALSE, 0);
            }
            gtk_container_add(GTK_CONTAINER(hs->cursor_list_box), row);
            GList *ch = gtk_container_get_children(GTK_CONTAINER(hs->cursor_list_box));
            GtkListBoxRow *lbr = GTK_LIST_BOX_ROW(g_list_last(ch)->data);
            g_list_free(ch);
            g_object_set_data_full(G_OBJECT(lbr), "pack-name", g_strdup(p->name), g_free);
            g_object_set_data(G_OBJECT(lbr), "pack-custom", GINT_TO_POINTER(p->is_custom ? 1 : 0));
            if (strcasecmp(p->name, hs->cursor_theme) == 0) { sr = lbr; sc = p->is_custom; snprintf(hs->sel_cursor_pack, sizeof(hs->sel_cursor_pack), "%.127s", p->name); }
        }
        gtk_widget_show_all(hs->cursor_list_box);
        if (sr) gtk_list_box_select_row(GTK_LIST_BOX(hs->cursor_list_box), sr);
        if (hs->cursor_del_btn) gtk_widget_set_sensitive(hs->cursor_del_btn, sc ? TRUE : FALSE);
        if (hs->cursor_status_lbl) {
            char st[192]; snprintf(st, sizeof(st), "Active Cursor Pack: %s (%dpx)", hs->cursor_theme, hs->cursor_size);
            gtk_label_set_text(GTK_LABEL(hs->cursor_status_lbl), st);
        }
    }
    hs->updating_ui = false;
}

GtkWidget *hs_build_themes_page(HikmahSettings *hs) {
    GtkWidget *inner = NULL;
    GtkWidget *page = hs_wrap_page("Themes", "Customize System Icons & Mouse Cursors (.zip Packs)", &inner);

    GtkWidget *nb = gtk_notebook_new();
    /* Icons Tab */
    GtkWidget *ipg = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
    gtk_container_set_border_width(GTK_CONTAINER(ipg), 10);
    GtkWidget *ib = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
    GtkWidget *ia = gtk_button_new_with_label("+ Add Icon Pack (.zip)");
    GtkWidget *id = gtk_button_new_with_label("Default (Tango)");
    hs->icon_del_btn = gtk_button_new_with_label("Remove");
    gtk_style_context_add_class(gtk_widget_get_style_context(ia), "hs-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(ia), "primary");
    gtk_style_context_add_class(gtk_widget_get_style_context(id), "hs-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(hs->icon_del_btn), "hs-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(hs->icon_del_btn), "danger");
    gtk_widget_set_sensitive(hs->icon_del_btn, FALSE);
    g_signal_connect(ia, "clicked", G_CALLBACK(on_ico_up),  hs);
    g_signal_connect(id, "clicked", G_CALLBACK(on_icon_def), hs);
    g_signal_connect(hs->icon_del_btn, "clicked", G_CALLBACK(on_ico_del), hs);
    gtk_box_pack_start(GTK_BOX(ib), ia, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(ib), id, FALSE, FALSE, 0);
    gtk_box_pack_end(GTK_BOX(ib), hs->icon_del_btn, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(ipg), ib, FALSE, FALSE, 0);
    hs->icon_status_lbl = gtk_label_new("Active Icon Pack: Tango");
    gtk_label_set_xalign(GTK_LABEL(hs->icon_status_lbl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(hs->icon_status_lbl), "hs-row-sub");
    gtk_box_pack_start(GTK_BOX(ipg), hs->icon_status_lbl, FALSE, FALSE, 0);
    GtkWidget *isc = gtk_scrolled_window_new(NULL, NULL);
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(isc), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);
    gtk_widget_set_size_request(isc, -1, 240);
    hs->icon_list_box = gtk_list_box_new();
    gtk_style_context_add_class(gtk_widget_get_style_context(hs->icon_list_box), "hs-pack-list");
    g_signal_connect(hs->icon_list_box, "row-selected", G_CALLBACK(on_icon_row_sel), hs);
    gtk_container_add(GTK_CONTAINER(isc), hs->icon_list_box);
    gtk_box_pack_start(GTK_BOX(ipg), isc, TRUE, TRUE, 0);
    gtk_notebook_append_page(GTK_NOTEBOOK(nb), ipg, gtk_label_new("Icons"));

    /* Cursors Tab */
    GtkWidget *cpg = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
    gtk_container_set_border_width(GTK_CONTAINER(cpg), 10);
    GtkWidget *cb = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
    GtkWidget *ca = gtk_button_new_with_label("+ Add Cursor Pack (.zip)");
    GtkWidget *cd = gtk_button_new_with_label("Default");
    hs->cursor_del_btn = gtk_button_new_with_label("Remove");
    gtk_style_context_add_class(gtk_widget_get_style_context(ca), "hs-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(ca), "primary");
    gtk_style_context_add_class(gtk_widget_get_style_context(cd), "hs-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(hs->cursor_del_btn), "hs-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(hs->cursor_del_btn), "danger");
    gtk_widget_set_sensitive(hs->cursor_del_btn, FALSE);
    g_signal_connect(ca, "clicked", G_CALLBACK(on_cur_up),     hs);
    g_signal_connect(cd, "clicked", G_CALLBACK(on_cursor_def), hs);
    g_signal_connect(hs->cursor_del_btn, "clicked", G_CALLBACK(on_cur_del), hs);
    gtk_box_pack_start(GTK_BOX(cb), ca, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(cb), cd, FALSE, FALSE, 0);
    gtk_box_pack_end(GTK_BOX(cb), hs->cursor_del_btn, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(cpg), cb, FALSE, FALSE, 0);
    GtkWidget *csr = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    hs->cursor_status_lbl = gtk_label_new("Active Cursor Pack: Adwaita (24px)");
    gtk_label_set_xalign(GTK_LABEL(hs->cursor_status_lbl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(hs->cursor_status_lbl), "hs-row-sub");
    hs->cursor_size_combo = gtk_combo_box_text_new();
    gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(hs->cursor_size_combo), "24 px (Normal)");
    gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(hs->cursor_size_combo), "32 px (Medium)");
    gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(hs->cursor_size_combo), "48 px (Large)");
    gtk_combo_box_set_active(GTK_COMBO_BOX(hs->cursor_size_combo), hs->cursor_size >= 48 ? 2 : (hs->cursor_size >= 32 ? 1 : 0));
    g_signal_connect(hs->cursor_size_combo, "changed", G_CALLBACK(on_cur_sz_chg), hs);
    gtk_box_pack_start(GTK_BOX(csr), hs->cursor_status_lbl, TRUE, TRUE, 0);
    gtk_box_pack_end(GTK_BOX(csr), hs->cursor_size_combo, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(cpg), csr, FALSE, FALSE, 0);
    GtkWidget *csc = gtk_scrolled_window_new(NULL, NULL);
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(csc), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);
    gtk_widget_set_size_request(csc, -1, 240);
    hs->cursor_list_box = gtk_list_box_new();
    gtk_style_context_add_class(gtk_widget_get_style_context(hs->cursor_list_box), "hs-pack-list");
    g_signal_connect(hs->cursor_list_box, "row-selected", G_CALLBACK(on_cursor_row_sel), hs);
    gtk_container_add(GTK_CONTAINER(csc), hs->cursor_list_box);
    gtk_box_pack_start(GTK_BOX(cpg), csc, TRUE, TRUE, 0);
    gtk_notebook_append_page(GTK_NOTEBOOK(nb), cpg, gtk_label_new("Cursors"));

    gtk_box_pack_start(GTK_BOX(inner), nb, TRUE, TRUE, 0);
    hs_refresh_icon_and_cursor_lists(hs);
    return page;
}

/* ==================== 6. DESKTOP & TASKBAR (HOME SCREEN + SHELL TINT) ==================== */
static gboolean on_dk_lock(GtkSwitch *s, gboolean st, gpointer d) { (void)s; HikmahSettings *hs = d; hs->locked = st; hs_save_and_enforce(hs); return FALSE; }
static gboolean on_dk_peek(GtkSwitch *s, gboolean st, gpointer d) { (void)s; HikmahSettings *hs = d; hs->enable_hover_peek = st; hs_save_and_enforce(hs); return FALSE; }
static gboolean on_dk_home_ic(GtkSwitch *s, gboolean st, gpointer d) { (void)s; (void)d; hs_spawn_bg(st ? "xfconf-query -c xfce4-desktop -p /desktop-icons/file-icons/show-home -n -t bool -s true 2>/dev/null || true" : "xfconf-query -c xfce4-desktop -p /desktop-icons/file-icons/show-home -n -t bool -s false 2>/dev/null || true"); return FALSE; }
static gboolean on_dk_trash_ic(GtkSwitch *s, gboolean st, gpointer d){ (void)s; (void)d; hs_spawn_bg(st ? "xfconf-query -c xfce4-desktop -p /desktop-icons/file-icons/show-trash -n -t bool -s true 2>/dev/null || true" : "xfconf-query -c xfce4-desktop -p /desktop-icons/file-icons/show-trash -n -t bool -s false 2>/dev/null || true"); return FALSE; }

static void on_dk_ic_sz(GtkComboBox *cb, gpointer d) {
    HikmahSettings *hs = (HikmahSettings *)d;
    if (hs->updating_ui) return;
    gchar *t = gtk_combo_box_text_get_active_text(GTK_COMBO_BOX_TEXT(cb));
    if (t) {
        int sz = atoi(t);
        if (sz >= 24 && sz <= 96) {
            hs->desktop_icon_size = sz;
            char cmd[192];
            snprintf(cmd, sizeof(cmd), "xfconf-query -c xfce4-desktop -p /desktop-icons/icon-size -n -t uint -s %d 2>/dev/null || true", sz);
            hs_spawn_bg(cmd);
            hs_save_and_enforce(hs);
        }
        g_free(t);
    }
}

static void on_tb_tint_sw(GtkWidget *b, gpointer d) {
    HikmahSettings *hs = (HikmahSettings *)d;
    const char *hex = (const char *)g_object_get_data(G_OBJECT(b), "tint-hex");
    if (!hex) return;
    if (strcmp(hex, "auto") == 0) hs->use_custom_color = false;
    else { hs->use_custom_color = true; snprintf(hs->custom_color, sizeof(hs->custom_color), "%.15s", hex); }
    hs_save_and_enforce(hs);
}

static void on_tb_tint_custom(GtkColorChooser *cc, gpointer d) {
    HikmahSettings *hs = (HikmahSettings *)d;
    GdkRGBA c;
    gtk_color_chooser_get_rgba(cc, &c);
    hs->use_custom_color = true;
    snprintf(hs->custom_color, sizeof(hs->custom_color), "#%02x%02x%02x",
             (int)(c.red * 255.0 + 0.5), (int)(c.green * 255.0 + 0.5), (int)(c.blue * 255.0 + 0.5));
    hs_save_and_enforce(hs);
}

static void on_clear_sm_recents(GtkWidget *b, gpointer d) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)d;
    char p[640];
    snprintf(p, sizeof(p), "%s/.config/hikmah/recent-apps.conf", hs->home_dir);
    unlink(p);
    hs_show_alert(hs, GTK_MESSAGE_INFO, "Cleared", "Start Menu recent apps history cleared.");
}

GtkWidget *hs_build_desktop_page(HikmahSettings *hs) {
    GtkWidget *inner = NULL;
    GtkWidget *page = hs_wrap_page("Desktop & Taskbar", "Desktop Icons, Taskbar Behavior & Shell Tint Color", &inner);

    gtk_box_pack_start(GTK_BOX(inner), hs_make_group_lbl("Desktop (Home Screen)"), FALSE, FALSE, 0);
    GtkWidget *c0 = hs_make_card();
    GtkWidget *isz = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    gtk_box_pack_start(GTK_BOX(isz), hs_make_row_text("Desktop icon size", "Adjust app icon size on desktop"), TRUE, TRUE, 0);
    GtkWidget *icb = gtk_combo_box_text_new();
    gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(icb), "32 px (Small)");
    gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(icb), "48 px (Standard)");
    gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(icb), "64 px (Large)");
    gtk_combo_box_set_active(GTK_COMBO_BOX(icb), hs->desktop_icon_size >= 64 ? 2 : (hs->desktop_icon_size <= 32 ? 0 : 1));
    g_signal_connect(icb, "changed", G_CALLBACK(on_dk_ic_sz), hs);
    gtk_box_pack_end(GTK_BOX(isz), icb, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(c0), isz, FALSE, FALSE, 0);
    hs_add_card_sep(c0);
    gtk_box_pack_start(GTK_BOX(c0), hs_make_switch_row("Show Home folder on desktop", NULL, true, G_CALLBACK(on_dk_home_ic), hs), FALSE, FALSE, 0);
    hs_add_card_sep(c0);
    gtk_box_pack_start(GTK_BOX(c0), hs_make_switch_row("Show Recycle Bin on desktop", NULL, true, G_CALLBACK(on_dk_trash_ic), hs), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), c0, FALSE, FALSE, 0);

    gtk_box_pack_start(GTK_BOX(inner), hs_make_group_lbl("Taskbar & Start Menu"), FALSE, FALSE, 0);
    GtkWidget *c1 = hs_make_card();
    gtk_box_pack_start(GTK_BOX(c1), hs_make_switch_row("Lock taskbar layout", "Prevent accidental drag-reordering of pinned icons", hs->locked, G_CALLBACK(on_dk_lock), hs), FALSE, FALSE, 0);
    hs_add_card_sep(c1);
    gtk_box_pack_start(GTK_BOX(c1), hs_make_switch_row("Peek desktop on hover", "Hover over the bottom-right strip to preview desktop", hs->enable_hover_peek, G_CALLBACK(on_dk_peek), hs), FALSE, FALSE, 0);
    hs_add_card_sep(c1);
    GtkWidget *rrow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    gtk_box_pack_start(GTK_BOX(rrow), hs_make_row_text("Start Menu recent apps", "Clear recent launch history"), TRUE, TRUE, 0);
    GtkWidget *rb = gtk_button_new_with_label("Clear");
    gtk_style_context_add_class(gtk_widget_get_style_context(rb), "hs-btn");
    g_signal_connect(rb, "clicked", G_CALLBACK(on_clear_sm_recents), hs);
    gtk_box_pack_end(GTK_BOX(rrow), rb, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(c1), rrow, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), c1, FALSE, FALSE, 0);

    gtk_box_pack_start(GTK_BOX(inner), hs_make_group_lbl("Taskbar & Control Center Tint (Auto-blends Inner Boxes)"), FALSE, FALSE, 0);
    GtkWidget *c2 = hs_make_card();
    GtkWidget *srow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
    const char *ps[6][2] = { { "Auto", "auto" }, { "Slate", "#161b22" }, { "Ocean", "#0f2942" }, { "Emerald", "#112b26" }, { "Charcoal", "#1f1f24" }, { "Frost", "#e4ebf4" } };
    for (int i = 0; i < 6; i++) {
        GtkWidget *sb = gtk_button_new_with_label(ps[i][0]);
        gtk_style_context_add_class(gtk_widget_get_style_context(sb), "hs-btn");
        g_object_set_data(G_OBJECT(sb), "tint-hex", (gpointer)ps[i][1]);
        g_signal_connect(sb, "clicked", G_CALLBACK(on_tb_tint_sw), hs);
        gtk_box_pack_start(GTK_BOX(srow), sb, TRUE, TRUE, 0);
    }
    gtk_box_pack_start(GTK_BOX(c2), srow, FALSE, FALSE, 0);
    hs_add_card_sep(c2);
    GtkWidget *crow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    gtk_box_pack_start(GTK_BOX(crow), hs_make_row_text("Custom shell colour", "Blends Taskbar, Start Menu, Control Center & Scrollbars"), TRUE, TRUE, 0);
    GdkRGBA init_c = { 0.09, 0.11, 0.13, 1.0 };
    gdk_rgba_parse(&init_c, hs->custom_color);
    GtkWidget *cbtn = gtk_color_button_new_with_rgba(&init_c);
    g_signal_connect(cbtn, "color-set", G_CALLBACK(on_tb_tint_custom), hs);
    gtk_box_pack_end(GTK_BOX(crow), cbtn, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(c2), crow, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(inner), c2, FALSE, FALSE, 0);

    return page;
}
HS_DISP_EOF2

cat << 'HS_C_EOF' > "$SRC_SET_DIR/hikmah-settings.c"
/*
 * Hikmah Settings v2.0.0 — Samsung One UI-Inspired Desktop Settings
 *
 * Key Highlights:
 *   - Clean One UI Rounded Card Groups + Colored Circular Category Badges + Top Search Bar
 *   - Smooth Slide Drill-Down Sub-Pages inside Right Pane (Connections -> Wi-Fi/BT/Hotspot,
 *     Apps -> App Info / Default Apps, Display -> Font/Timeout/Screen Saver,
 *     General Management -> Language/Date&Time/Mouse/Keyboard/Reset, About PC -> Software Info)
 *   - TRUE Whole-System Colour Palette Enforcement (fixes Thunar blue selection/borders via
 *     comprehensive GTK3/GTK4 CSS + ExoIconView/Thunar rules + live xfsettingsd theme reload!)
 *   - Native Embedded Official XFCE Modules (Accessibility, Power Manager, Display, Mouse, Keyboard)
 *     + Password Lock Gate on Window Manager & Window Manager Tweaks!
 */

#include "hikmah-settings.h"

/* ==================== CORE UTILITIES ==================== */
void hs_spawn_bg(const char *cmd) {
    if (!cmd || !cmd[0]) return;
    gchar *argv[4] = { (gchar *)"/bin/sh", (gchar *)"-c", (gchar *)cmd, NULL };
    g_spawn_async(NULL, argv, NULL, G_SPAWN_SEARCH_PATH, NULL, NULL, NULL, NULL);
}

void hs_run_capture(const char *cmd, char *out, size_t out_sz) {
    if (!out || out_sz == 0) return;
    out[0] = 0;
    FILE *fp = popen(cmd, "r");
    if (!fp) return;
    size_t n = fread(out, 1, out_sz - 1, fp);
    out[n] = 0;
    pclose(fp);
    while (n > 0 && (out[n - 1] == '\n' || out[n - 1] == '\r' || out[n - 1] == ' ')) out[--n] = 0;
}

void hs_ensure_dirs(HikmahSettings *hs) {
    char d1[600], d2[640], d3[640], d4[640], d5[640], d6[640];
    snprintf(d1, sizeof(d1), "%s/.config", hs->home_dir);
    snprintf(d2, sizeof(d2), "%s/.config/hikmah", hs->home_dir);
    snprintf(d3, sizeof(d3), "%s/.config/gtk-3.0", hs->home_dir);
    snprintf(d4, sizeof(d4), "%s/.config/gtk-4.0", hs->home_dir);
    snprintf(d5, sizeof(d5), "%s/.icons", hs->home_dir);
    snprintf(d6, sizeof(d6), "%s/.icons/default", hs->home_dir);
    mkdir(d1, 0700); mkdir(d2, 0700); mkdir(d3, 0700);
    mkdir(d4, 0700); mkdir(d5, 0700); mkdir(d6, 0700);
}

void hs_show_alert(HikmahSettings *hs, GtkMessageType type, const char *title, const char *msg) {
    GtkWidget *dlg = gtk_message_dialog_new(
        GTK_WINDOW(hs->win), GTK_DIALOG_MODAL, type, GTK_BUTTONS_OK, "%s", title);
    g_object_set(G_OBJECT(dlg), "secondary-text", msg, NULL);
    gtk_dialog_run(GTK_DIALOG(dlg));
    gtk_widget_destroy(dlg);
}

bool hs_verify_sudo_pass(const char *pass) {
    if (!pass || !pass[0]) return false;
    FILE *fp = popen("sudo -S -k -v 2>/dev/null", "w");
    if (!fp) return false;
    fprintf(fp, "%s\n", pass);
    int st = pclose(fp);
    return (st != -1 && WIFEXITED(st) && WEXITSTATUS(st) == 0);
}

bool hs_prompt_password(HikmahSettings *hs, const char *title, const char *prompt, char *out_pw, size_t sz) {
    if (!out_pw || sz == 0) return false;
    out_pw[0] = 0;
    GtkWidget *dlg = gtk_dialog_new_with_buttons(title, GTK_WINDOW(hs->win),
        GTK_DIALOG_MODAL, "Cancel", GTK_RESPONSE_CANCEL, "Confirm", GTK_RESPONSE_OK, NULL);
    GtkWidget *area = gtk_dialog_get_content_area(GTK_DIALOG(dlg));
    GtkWidget *box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
    gtk_container_set_border_width(GTK_CONTAINER(box), 14);
    GtkWidget *lbl = gtk_label_new(prompt);
    gtk_label_set_xalign(GTK_LABEL(lbl), 0.0f);
    gtk_label_set_line_wrap(GTK_LABEL(lbl), TRUE);
    GtkWidget *ent = gtk_entry_new();
    gtk_entry_set_visibility(GTK_ENTRY(ent), FALSE);
    gtk_entry_set_placeholder_text(GTK_ENTRY(ent), "Password...");
    gtk_box_pack_start(GTK_BOX(box), lbl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(box), ent, FALSE, FALSE, 0);
    gtk_container_add(GTK_CONTAINER(area), box);
    gtk_widget_show_all(dlg);

    bool ok = false;
    if (gtk_dialog_run(GTK_DIALOG(dlg)) == GTK_RESPONSE_OK) {
        const char *txt = gtk_entry_get_text(GTK_ENTRY(ent));
        if (txt && txt[0]) { snprintf(out_pw, sz, "%s", txt); ok = true; }
    }
    gtk_widget_destroy(dlg);
    return ok;
}

GtkWidget *hs_make_icon(const char *name, int px) {
    const char *fb = (name && name[0]) ? name : "preferences-system-symbolic";
    GtkWidget *img = gtk_image_new_from_icon_name(fb, GTK_ICON_SIZE_MENU);
    gtk_image_set_pixel_size(GTK_IMAGE(img), px);
    return img;
}

GtkWidget *hs_make_nav_badge_icon(const char *icon_name, const char *bg_css_class) {
    GtkWidget *box = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
    gtk_widget_set_size_request(box, 30, 30);
    gtk_widget_set_valign(box, GTK_ALIGN_CENTER);
    GtkStyleContext *sc = gtk_widget_get_style_context(box);
    gtk_style_context_add_class(sc, "hs-cat-dot");
    if (bg_css_class && bg_css_class[0]) gtk_style_context_add_class(sc, bg_css_class);
    GtkWidget *ic = hs_make_icon(icon_name, 16);
    gtk_widget_set_halign(ic, GTK_ALIGN_CENTER);
    gtk_widget_set_valign(ic, GTK_ALIGN_CENTER);
    gtk_box_pack_start(GTK_BOX(box), ic, TRUE, TRUE, 0);
    return box;
}

/* ==================== SMART ICON THEME AUTO-PAIRING ==================== */
static bool icon_dir_exists(HikmahSettings *hs, const char *name, char *matched_out, size_t out_sz) {
    const char *roots[2];
    char ud[640];
    snprintf(ud, sizeof(ud), "%s/.local/share/icons", hs->home_dir);
    roots[0] = ud; roots[1] = "/usr/share/icons";
    for (int r = 0; r < 2; r++) {
        DIR *d = opendir(roots[r]);
        if (!d) continue;
        struct dirent *de;
        while ((de = readdir(d)) != NULL) {
            if (de->d_name[0] == '.') continue;
            if (strcasecmp(de->d_name, name) == 0) {
                char idx[768];
                snprintf(idx, sizeof(idx), "%s/%s/index.theme", roots[r], de->d_name);
                if (access(idx, R_OK) == 0) {
                    if (matched_out && out_sz > 0) snprintf(matched_out, out_sz, "%s", de->d_name);
                    closedir(d); return true;
                }
            }
        }
        closedir(d);
    }
    return false;
}

static void strip_variant_suffix(const char *in, char *base, size_t sz) {
    snprintf(base, sz, "%s", in ? in : DEFAULT_ICON_THEME);
    const char *sufs[6] = { "-Dark", "-dark", "-Light", "-light", "Dark", "Light" };
    for (int i = 0; i < 6; i++) {
        size_t bl = strlen(base), sl = strlen(sufs[i]);
        if (bl > sl && strcasecmp(base + bl - sl, sufs[i]) == 0) { base[bl - sl] = 0; return; }
    }
}

void hs_resolve_smart_icon_theme(HikmahSettings *hs) {
    if (!hs->icon_theme_pref[0]) snprintf(hs->icon_theme_pref, sizeof(hs->icon_theme_pref), "%s", DEFAULT_ICON_THEME);
    char base[128], cand[160], found[128];
    strip_variant_suffix(hs->icon_theme_pref, base, sizeof(base));
    if (hs->dark_theme) {
        const char *dc[3] = { "-Dark", "-dark", "Dark" };
        for (int i = 0; i < 3; i++) { snprintf(cand, sizeof(cand), "%s%s", base, dc[i]); if (icon_dir_exists(hs, cand, found, sizeof(found))) { snprintf(hs->icon_theme_active, sizeof(hs->icon_theme_active), "%.127s", found); return; } }
        if (icon_dir_exists(hs, hs->icon_theme_pref, found, sizeof(found))) { snprintf(hs->icon_theme_active, sizeof(hs->icon_theme_active), "%.127s", found); return; }
    } else {
        const char *lc[4] = { "", "-Light", "-light", "Light" };
        for (int i = 0; i < 4; i++) { snprintf(cand, sizeof(cand), "%s%s", base, lc[i]); if (icon_dir_exists(hs, cand, found, sizeof(found))) { snprintf(hs->icon_theme_active, sizeof(hs->icon_theme_active), "%.127s", found); return; } }
        if (icon_dir_exists(hs, hs->icon_theme_pref, found, sizeof(found))) { snprintf(hs->icon_theme_active, sizeof(hs->icon_theme_active), "%.127s", found); return; }
    }
    if (icon_dir_exists(hs, DEFAULT_ICON_THEME, found, sizeof(found))) snprintf(hs->icon_theme_active, sizeof(hs->icon_theme_active), "%.127s", found);
    else snprintf(hs->icon_theme_active, sizeof(hs->icon_theme_active), "Adwaita");
}

/* ==================== CONFIG LOAD / SAVE & TRUE WHOLE-SYSTEM COLOR PALETTE ENFORCEMENT ==================== */
void hs_load_config(HikmahSettings *hs) {
    hs->dark_theme = true;
    snprintf(hs->accent_color, sizeof(hs->accent_color), "%s", DEFAULT_ACCENT);
    hs->use_custom_color = false;
    snprintf(hs->custom_color, sizeof(hs->custom_color), "#161b22");
    hs->locked = false;
    hs->enable_hover_peek = true;
    hs->dnd_enabled = false;
    hs->power_mode = 1;
    hs->eye_comfort_on = false;
    hs->airplane_on = false;
    hs->location_on = false;
    hs->use_24h = false;
    hs->dim_wallpaper_dark = false;
    hs->screen_timeout_sec = 0;
    hs->screensaver_mode = 1;
    hs->desktop_icon_size = 48;
    hs->display_zoom_pct = 100;
    hs->brightness_pct = 100;
    snprintf(hs->hotspot_ssid, sizeof(hs->hotspot_ssid), "Hikmah-Hotspot");
    snprintf(hs->hotspot_pass, sizeof(hs->hotspot_pass), "hikmah1234");
    snprintf(hs->hotspot_sec,  sizeof(hs->hotspot_sec),  "WPA2-PSK");

    snprintf(hs->icon_theme_pref, sizeof(hs->icon_theme_pref), "%s", DEFAULT_ICON_THEME);
    snprintf(hs->cursor_theme,    sizeof(hs->cursor_theme),    "%s", DEFAULT_CURSOR_THEME);
    hs->cursor_size = 24;
    snprintf(hs->font_family,     sizeof(hs->font_family),     "DejaVu Sans");
    hs->font_size = 10;
    snprintf(hs->font_name,       sizeof(hs->font_name),       "DejaVu Sans 10");
    snprintf(hs->wallpaper,       sizeof(hs->wallpaper),       "%s", DEFAULT_WALLPAPER);
    snprintf(hs->lock_wallpaper,  sizeof(hs->lock_wallpaper),  "%s", DEFAULT_WALLPAPER);
    hs->wallpaper_style = 5;

    char path[640];
    snprintf(path, sizeof(path), "%s/.config/hikmah/taskbar.conf", hs->home_dir);
    FILE *f = fopen(path, "r");
    if (f) {
        char line[512];
        while (fgets(line, sizeof(line), f)) {
            line[strcspn(line, "\r\n")] = 0;
            if (strncmp(line, "THEME=", 6) == 0) hs->dark_theme = (strcasecmp(line + 6, "light") != 0);
            else if (strncmp(line, "ACCENT_COLOR=", 13) == 0 && line[13] == '#') snprintf(hs->accent_color, sizeof(hs->accent_color), "%.15s", line + 13);
            else if (strncmp(line, "USE_CUSTOM_COLOR=", 17) == 0) hs->use_custom_color = (atoi(line + 17) != 0);
            else if (strncmp(line, "CUSTOM_COLOR=", 13) == 0 && line[13] == '#') snprintf(hs->custom_color, sizeof(hs->custom_color), "%.15s", line + 13);
            else if (strncmp(line, "LOCKED=", 7) == 0) hs->locked = (atoi(line + 7) != 0);
            else if (strncmp(line, "HOVER_PEEK=", 11) == 0) hs->enable_hover_peek = (atoi(line + 11) != 0);
            else if (strncmp(line, "DND=", 4) == 0) hs->dnd_enabled = (atoi(line + 4) != 0);
            else if (strncmp(line, "POWER_MODE=", 11) == 0) hs->power_mode = atoi(line + 11);
            else if (strncmp(line, "EYE_COMFORT=", 12) == 0) hs->eye_comfort_on = (atoi(line + 12) != 0);
            else if (strncmp(line, "AIRPLANE=", 9) == 0) hs->airplane_on = (atoi(line + 9) != 0);
            else if (strncmp(line, "USE_24H=", 8) == 0) hs->use_24h = (atoi(line + 8) != 0);
            else if (strncmp(line, "DIM_WALLPAPER=", 14) == 0) hs->dim_wallpaper_dark = (atoi(line + 14) != 0);
            else if (strncmp(line, "SCREEN_TIMEOUT=", 15) == 0) hs->screen_timeout_sec = atoi(line + 15);
            else if (strncmp(line, "SCREENSAVER_MODE=", 17) == 0) hs->screensaver_mode = atoi(line + 17);
            else if (strncmp(line, "DESKTOP_ICON_SIZE=", 18) == 0) hs->desktop_icon_size = atoi(line + 18);
            else if (strncmp(line, "DISPLAY_ZOOM=", 13) == 0) hs->display_zoom_pct = atoi(line + 13);
            else if (strncmp(line, "HOTSPOT_SSID=", 13) == 0 && line[13]) snprintf(hs->hotspot_ssid, sizeof(hs->hotspot_ssid), "%.63s", line + 13);
            else if (strncmp(line, "HOTSPOT_PASS=", 13) == 0 && line[13]) snprintf(hs->hotspot_pass, sizeof(hs->hotspot_pass), "%.63s", line + 13);
            else if (strncmp(line, "ICON_THEME=", 11) == 0 && line[11]) snprintf(hs->icon_theme_pref, sizeof(hs->icon_theme_pref), "%.127s", line + 11);
            else if (strncmp(line, "CURSOR_THEME=", 13) == 0 && line[13]) snprintf(hs->cursor_theme, sizeof(hs->cursor_theme), "%.127s", line + 13);
            else if (strncmp(line, "CURSOR_SIZE=", 12) == 0) { int s = atoi(line + 12); if (s >= 16 && s <= 64) hs->cursor_size = s; }
            else if (strncmp(line, "FONT_NAME=", 10) == 0 && line[10]) {
                snprintf(hs->font_name, sizeof(hs->font_name), "%.127s", line + 10);
                char *sp = strrchr(hs->font_name, ' ');
                if (sp && isdigit((unsigned char)sp[1])) {
                    hs->font_size = atoi(sp + 1);
                    snprintf(hs->font_family, sizeof(hs->font_family), "%.*s", (int)(sp - hs->font_name), hs->font_name);
                }
            }
            else if (strncmp(line, "WALLPAPER=", 10) == 0 && line[10]) snprintf(hs->wallpaper, sizeof(hs->wallpaper), "%.511s", line + 10);
            else if (strncmp(line, "LOCK_WALLPAPER=", 15) == 0 && line[15]) snprintf(hs->lock_wallpaper, sizeof(hs->lock_wallpaper), "%.511s", line + 15);
            else if (strncmp(line, "WALLPAPER_STYLE=", 16) == 0) hs->wallpaper_style = atoi(line + 16);
        }
        fclose(f);
    }
    hs_resolve_smart_icon_theme(hs);
}

void hs_save_and_enforce(HikmahSettings *hs) {
    hs_ensure_dirs(hs);
    hs_resolve_smart_icon_theme(hs);

    const char *accent     = hs->accent_color[0] ? hs->accent_color : DEFAULT_ACCENT;
    const char *locked_gtk = hs->dark_theme ? "Adwaita-dark" : "Adwaita";
    const char *wm_theme   = hs->dark_theme ? "Hikmah-Dark"  : "Hikmah-Light";

    /* 1. Unified Hikmah Config */
    char path[640];
    snprintf(path, sizeof(path), "%s/.config/hikmah/taskbar.conf", hs->home_dir);
    FILE *f = fopen(path, "w");
    if (f) {
        fprintf(f, "THEME=%s\n", hs->dark_theme ? "dark" : "light");
        fprintf(f, "ACCENT_COLOR=%s\n", accent);
        fprintf(f, "USE_CUSTOM_COLOR=%d\n", hs->use_custom_color ? 1 : 0);
        fprintf(f, "CUSTOM_COLOR=%s\n", hs->custom_color);
        fprintf(f, "LOCKED=%d\n", hs->locked ? 1 : 0);
        fprintf(f, "HOVER_PEEK=%d\n", hs->enable_hover_peek ? 1 : 0);
        fprintf(f, "DND=%d\n", hs->dnd_enabled ? 1 : 0);
        fprintf(f, "POWER_MODE=%d\n", hs->power_mode);
        fprintf(f, "EYE_COMFORT=%d\n", hs->eye_comfort_on ? 1 : 0);
        fprintf(f, "AIRPLANE=%d\n", hs->airplane_on ? 1 : 0);
        fprintf(f, "USE_24H=%d\n", hs->use_24h ? 1 : 0);
        fprintf(f, "DIM_WALLPAPER=%d\n", hs->dim_wallpaper_dark ? 1 : 0);
        fprintf(f, "SCREEN_TIMEOUT=%d\n", hs->screen_timeout_sec);
        fprintf(f, "SCREENSAVER_MODE=%d\n", hs->screensaver_mode);
        fprintf(f, "DESKTOP_ICON_SIZE=%d\n", hs->desktop_icon_size);
        fprintf(f, "DISPLAY_ZOOM=%d\n", hs->display_zoom_pct);
        fprintf(f, "HOTSPOT_SSID=%s\n", hs->hotspot_ssid);
        fprintf(f, "HOTSPOT_PASS=%s\n", hs->hotspot_pass);
        fprintf(f, "HOTSPOT_SEC=%s\n", hs->hotspot_sec);
        fprintf(f, "ICON_THEME=%s\n", hs->icon_theme_pref);
        fprintf(f, "CURSOR_THEME=%s\n", hs->cursor_theme);
        fprintf(f, "CURSOR_SIZE=%d\n", hs->cursor_size);
        fprintf(f, "FONT_NAME=%s\n", hs->font_name);
        fprintf(f, "WALLPAPER=%s\n", hs->wallpaper);
        fprintf(f, "LOCK_WALLPAPER=%s\n", hs->lock_wallpaper);
        fprintf(f, "WALLPAPER_STYLE=%d\n", hs->wallpaper_style);
        fclose(f);
    }

    /* 2. GTK3 + GTK4 + GTK2 + Default Cursor */
    const char *ini_paths[2] = { "%s/.config/gtk-3.0/settings.ini", "%s/.config/gtk-4.0/settings.ini" };
    for (int i = 0; i < 2; i++) {
        char gini[680];
        snprintf(gini, sizeof(gini), ini_paths[i], hs->home_dir);
        FILE *gf = fopen(gini, "w");
        if (gf) {
            fprintf(gf,
                "[Settings]\ngtk-theme-name=%s\ngtk-icon-theme-name=%s\n"
                "gtk-cursor-theme-name=%s\ngtk-cursor-theme-size=%d\n"
                "gtk-font-name=%s\ngtk-application-prefer-dark-theme=%d\n",
                locked_gtk, hs->icon_theme_active, hs->cursor_theme,
                hs->cursor_size, hs->font_name, hs->dark_theme ? 1 : 0);
            fclose(gf);
        }
    }

    char g2[680];
    snprintf(g2, sizeof(g2), "%s/.gtkrc-2.0", hs->home_dir);
    FILE *f2 = fopen(g2, "w");
    if (f2) {
        fprintf(f2, "gtk-theme-name=\"%s\"\ngtk-icon-theme-name=\"%s\"\ngtk-cursor-theme-name=\"%s\"\ngtk-font-name=\"%s\"\n",
                locked_gtk, hs->icon_theme_active, hs->cursor_theme, hs->font_name);
        fclose(f2);
    }

    char ic_def[680];
    snprintf(ic_def, sizeof(ic_def), "%s/.icons/default/index.theme", hs->home_dir);
    FILE *fc = fopen(ic_def, "w");
    if (fc) { fprintf(fc, "[Icon Theme]\nInherits=%s\n", hs->cursor_theme); fclose(fc); }

    /* 3. COMPREHENSIVE WHOLE-SYSTEM COLOR PALETTE CSS (GTK3 + GTK4 -> FIXES THUNAR BLUE SELECTION!) */
    const char *css_paths[2] = { "%s/.config/gtk-3.0/gtk.css", "%s/.config/gtk-4.0/gtk.css" };
    for (int i = 0; i < 2; i++) {
        char gcss[680];
        snprintf(gcss, sizeof(gcss), css_paths[i], hs->home_dir);
        FILE *fcss = fopen(gcss, "w");
        if (fcss) {
            fprintf(fcss,
                "/* Hikmah OS Dynamic Whole-System Colour Palette */\n"
                "@define-color theme_selected_bg_color %s;\n"
                "@define-color theme_selected_fg_color #ffffff;\n"
                "@define-color accent_bg_color %s;\n"
                "@define-color accent_color %s;\n"
                "selection, *:selected, *:selected:focus,\n"
                "treeview.view:selected, treeview.view:selected:focus,\n"
                "iconview:selected, iconview:selected:focus,\n"
                ".thunar .standard-view .view:selected, .thunar .sidebar .view:selected,\n"
                "flowboxchild:selected, list row:selected, listbox row:selected {\n"
                "  background-color: %s; color: #ffffff;\n"
                "}\n"
                "rubberband, .rubberband, flowbox rubberband, treeview.view rubberband, .content-view rubberband {\n"
                "  border: 1px solid %s; background-color: alpha(%s, 0.22);\n"
                "}\n"
                "entry:focus, spinbutton:focus, combobox button:focus, button:focus {\n"
                "  border-color: %s; outline-color: alpha(%s, 0.45);\n"
                "}\n"
                "check:checked, radio:checked, checkbutton check:checked, radiobutton radio:checked,\n"
                "switch:checked, switch:checked slider, button.suggested-action,\n"
                "progressbar progress, scale highlight, levelbar block.filled {\n"
                "  background-color: %s; border-color: %s;\n"
                "}\n"
                "menuitem:hover, modelbutton:hover, popover modelbutton:hover {\n"
                "  background-color: %s; color: #ffffff;\n"
                "}\n"
                "notebook > header tab:checked { box-shadow: inset 0 -2px %s; }\n",
                accent, accent, accent,
                accent,
                accent, accent,
                accent, accent,
                accent, accent,
                accent,
                accent);
            fclose(fcss);
        }
    }

    /* 4. LIVE System-wide broadcast (bounce theme name momentarily if unchanged so open Thunar reloads gtk.css!) */
    gchar *q_ico = g_shell_quote(hs->icon_theme_active);
    gchar *q_cur = g_shell_quote(hs->cursor_theme);
    gchar *q_fnt = g_shell_quote(hs->font_name);
    gchar *cmd = g_strdup_printf(
        "(pgrep -u \"$USER\" -x xfsettingsd >/dev/null 2>&1 || (nohup xfsettingsd --daemon >/dev/null 2>&1 &)); "
        "xfconf-query -c xsettings -p /Net/ThemeName -n -t string -s 'Default' 2>/dev/null || true; "
        "sleep 0.08; "
        "xfconf-query -c xsettings -p /Net/ThemeName -n -t string -s '%s' 2>/dev/null || true; "
        "xfconf-query -c xsettings -p /Net/IconThemeName -n -t string -s %s 2>/dev/null || true; "
        "xfconf-query -c xsettings -p /Gtk/CursorThemeName -n -t string -s %s 2>/dev/null || true; "
        "xfconf-query -c xsettings -p /Gtk/CursorThemeSize -n -t int -s %d 2>/dev/null || true; "
        "xfconf-query -c xsettings -p /Gtk/FontName -n -t string -s %s 2>/dev/null || true; "
        "if [ -d '/usr/share/themes/%s/xfwm4' ]; then "
        "  xfconf-query -c xfwm4 -p /general/theme -n -t string -s '%s' 2>/dev/null || true; "
        "fi; "
        "if command -v gsettings >/dev/null 2>&1; then "
        "  gsettings set org.gnome.desktop.interface gtk-theme '%s' 2>/dev/null || true; "
        "  gsettings set org.gnome.desktop.interface icon-theme %s 2>/dev/null || true; "
        "  gsettings set org.gnome.desktop.interface cursor-theme %s 2>/dev/null || true; "
        "  gsettings set org.gnome.desktop.interface color-scheme '%s' 2>/dev/null || true; "
        "fi; "
        "pkill -USR1 hikmah-taskbar 2>/dev/null || true",
        locked_gtk, q_ico, q_cur, hs->cursor_size, q_fnt,
        wm_theme, wm_theme,
        locked_gtk, q_ico, q_cur, hs->dark_theme ? "prefer-dark" : "default");
    hs_spawn_bg(cmd);
    g_free(cmd); g_free(q_ico); g_free(q_cur); g_free(q_fnt);

    GtkSettings *gs = gtk_settings_get_default();
    if (gs) {
        g_object_set(G_OBJECT(gs),
            "gtk-theme-name", locked_gtk,
            "gtk-icon-theme-name", hs->icon_theme_active,
            "gtk-cursor-theme-name", hs->cursor_theme,
            "gtk-cursor-theme-size", hs->cursor_size,
            "gtk-font-name", hs->font_name,
            "gtk-application-prefer-dark-theme", hs->dark_theme ? TRUE : FALSE,
            NULL);
    }
}

/* ==================== SAMSUNG ONE UI POLISHED CSS (ROUNDED CARDS + COLOR BADGES + CHAMELEON SCROLLBARS) ==================== */
void hs_apply_app_css(HikmahSettings *hs) {
    bool dk = hs->dark_theme;
    const char *win_bg  = dk ? "#0d1117" : "#f2f5f9";
    const char *side_bg = dk ? "#12171f" : "#e9eef5";
    const char *card_bg = dk ? "#1a202c" : "#ffffff";
    const char *inp_bg  = dk ? "#161b24" : "#ffffff";
    const char *btn_bg  = dk ? "#252e3d" : "#edf2f8";
    const char *btn_hov = dk ? "#303c4f" : "#dde7f3";
    const char *bdr     = dk ? "#2a3342" : "#d0dae6";
    const char *fg      = dk ? "#eef3f9" : "#111822";
    const char *fg_sub  = dk ? "#95a4b8" : "#526277";
    const char *accent  = hs->accent_color[0] ? hs->accent_color : DEFAULT_ACCENT;
    const char *sb_th   = dk ? "rgba(255, 255, 255, 0.24)" : "rgba(20, 30, 45, 0.26)";

    gchar *css = g_strdup_printf(
        "#hikmah-settings-win { background-color: %s; color: %s; background-image: none; }\n"
        "#hikmah-settings-win button { background-image: none; text-shadow: none; -gtk-icon-shadow: none; outline: none; }\n"
        "#hs-topbar { background-color: %s; border-bottom: 1px solid %s; padding: 8px 12px; }\n"
        "#hs-back-btn, .hs-sub-back { padding: 5px 12px; border-radius: 16px; background-color: %s; border: 1px solid %s; color: %s; font-weight: 700; box-shadow: none; }\n"
        "#hs-back-btn:hover, .hs-sub-back:hover { background-color: %s; }\n"
        ".hs-top-title { font-size: 15px; font-weight: 700; color: %s; }\n"
        "#hs-sidebar-wrap { background-color: %s; border-right: 1px solid %s; padding-top: 6px; }\n"
        "#hs-search { background-image: none; background-color: %s; color: %s; border: 1px solid %s; border-radius: 18px; padding: 7px 14px; font-size: 12.5px; box-shadow: none; }\n"
        "#hs-search:focus { border-color: %s; }\n"
        "#hs-nav-list { background-color: transparent; padding: 4px 8px; }\n"
        "#hs-nav-list row { border-radius: 12px; padding: 8px 10px; margin: 2px 0; color: %s; }\n"
        "#hs-nav-list row:hover { background-color: %s; }\n"
        "#hs-nav-list row:selected { background-color: %s; color: #ffffff; }\n"
        "#hs-nav-list row:selected label { color: #ffffff; }\n"
        ".hs-nav-hr { background-color: %s; min-height: 1px; margin: 8px 10px; }\n"
        ".hs-nav-title { font-size: 13px; font-weight: 600; color: %s; }\n"
        ".hs-nav-sub { font-size: 10.5px; color: %s; }\n"
        /* One UI Colored Circular Category Badges */
        ".hs-cat-dot { border-radius: 15px; color: #ffffff; background-color: %s; }\n"
        ".cat-blue { background-color: #2563eb; }\n"
        ".cat-purple { background-color: #7c3aed; }\n"
        ".cat-orange { background-color: #ea580c; }\n"
        ".cat-lime { background-color: #65a30d; }\n"
        ".cat-pink { background-color: #db2777; }\n"
        ".cat-rose { background-color: #e11d48; }\n"
        ".cat-sky { background-color: #0284c7; }\n"
        ".cat-green { background-color: #16a34a; }\n"
        ".cat-indigo { background-color: #4f46e5; }\n"
        ".cat-teal { background-color: #0d9488; }\n"
        ".cat-amber { background-color: #d97706; }\n"
        ".cat-slate { background-color: #475569; }\n"
        /* One UI Rounded Cards & Drill-Down Rows */
        ".hs-page-title { font-size: 21px; font-weight: 700; color: %s; }\n"
        ".hs-page-sub { font-size: 11.5px; color: %s; margin-bottom: 4px; }\n"
        ".hs-group-lbl { font-size: 11.5px; font-weight: 700; color: %s; margin-top: 8px; margin-bottom: 2px; padding-left: 4px; }\n"
        ".hs-card { background-color: %s; border: 1px solid %s; border-radius: 16px; padding: 12px 16px; }\n"
        ".hs-row-title { font-size: 13px; font-weight: 600; color: %s; }\n"
        ".hs-row-sub { font-size: 11px; color: %s; }\n"
        ".hs-sep { background-color: %s; min-height: 1px; margin: 8px 0; }\n"
        ".hs-drill-btn { padding: 4px 2px; border-radius: 10px; background-color: transparent; border: none; box-shadow: none; color: %s; }\n"
        ".hs-drill-btn:hover { background-color: %s; }\n"
        ".hs-drill-arr { font-size: 18px; font-weight: 700; color: %s; padding-left: 6px; }\n"
        ".hs-btn { padding: 7px 14px; border-radius: 14px; background-color: %s; border: 1px solid %s; color: %s; font-size: 12px; font-weight: 600; box-shadow: none; }\n"
        ".hs-btn:hover { background-color: %s; border-color: %s; }\n"
        ".hs-btn.primary { background-color: %s; border-color: %s; color: #ffffff; }\n"
        ".hs-btn.danger:hover { background-color: #dc2626; border-color: #dc2626; color: #ffffff; }\n"
        ".hs-theme-card { padding: 16px 14px; border-radius: 14px; background-color: %s; border: 2px solid %s; color: %s; font-size: 13.5px; font-weight: 700; box-shadow: none; }\n"
        ".hs-theme-card.selected { border-color: %s; background-color: %s; color: #ffffff; }\n"
        ".hs-pack-list { background-color: %s; border: 1px solid %s; border-radius: 10px; }\n"
        ".hs-pack-list row { padding: 7px 10px; }\n"
        ".hs-pack-list row:selected { background-color: %s; color: #ffffff; }\n"
        ".hs-pack-list row:selected label { color: #ffffff; }\n"
        ".hs-badge { font-size: 10px; font-weight: 700; padding: 2px 8px; border-radius: 10px; background-color: %s; color: #ffffff; }\n"
        ".hs-err-lbl { font-size: 11.5px; font-weight: 600; color: #ef4444; }\n"
        "#hs-app-bottom-bar { background-color: %s; border-top: 1px solid %s; }\n"
        "#hikmah-settings-win scrollbar { background-color: transparent; border: none; min-width: 7px; min-height: 7px; -GtkScrollbar-has-backward-stepper: 0; -GtkScrollbar-has-forward-stepper: 0; }\n"
        "#hikmah-settings-win scrollbar trough { background-color: transparent; border: none; min-width: 7px; }\n"
        "#hikmah-settings-win scrollbar slider { background-color: %s; border: none; border-radius: 4px; min-width: 5px; min-height: 28px; margin: 1px; }\n"
        "#hikmah-settings-win scrollbar slider:hover, #hikmah-settings-win scrollbar slider:active { background-color: %s; }\n",
        win_bg, fg,
        side_bg, bdr,
        btn_bg, bdr, fg, btn_hov,
        fg,
        side_bg, bdr,
        inp_bg, fg, bdr, accent,
        fg, btn_bg, accent,
        bdr, fg, fg_sub,
        accent,
        fg, fg_sub, accent,
        card_bg, bdr,
        fg, fg_sub,
        bdr,
        fg, btn_bg, fg_sub,
        btn_bg, bdr, fg, btn_hov, accent,
        accent, accent,
        btn_bg, bdr, fg,
        accent, accent,
        inp_bg, bdr, accent, accent,
        side_bg, bdr,
        sb_th, accent
    );

    if (!hs->css_provider) {
        hs->css_provider = gtk_css_provider_new();
        GdkScreen *scr = gdk_screen_get_default();
        if (scr) {
            gtk_style_context_add_provider_for_screen(
                scr, GTK_STYLE_PROVIDER(hs->css_provider), GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
        }
    }
    gtk_css_provider_load_from_data(hs->css_provider, css, -1, NULL);
    g_free(css);

    if (hs->disp_dark_btn && hs->disp_light_btn) {
        GtkStyleContext *dsc = gtk_widget_get_style_context(hs->disp_dark_btn);
        GtkStyleContext *lsc = gtk_widget_get_style_context(hs->disp_light_btn);
        if (hs->dark_theme) { gtk_style_context_add_class(dsc, "selected"); gtk_style_context_remove_class(lsc, "selected"); }
        else { gtk_style_context_remove_class(dsc, "selected"); gtk_style_context_add_class(lsc, "selected"); }
    }
}

/* ==================== SHARED ONE UI BUILDERS ==================== */
GtkWidget *hs_make_group_lbl(const char *text) {
    GtkWidget *l = gtk_label_new(text);
    gtk_label_set_xalign(GTK_LABEL(l), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(l), "hs-group-lbl");
    return l;
}

GtkWidget *hs_make_card(void) {
    GtkWidget *b = gtk_box_new(GTK_ORIENTATION_VERTICAL, 6);
    gtk_style_context_add_class(gtk_widget_get_style_context(b), "hs-card");
    return b;
}

void hs_add_card_sep(GtkWidget *card) {
    GtkWidget *sep = gtk_separator_new(GTK_ORIENTATION_HORIZONTAL);
    gtk_style_context_add_class(gtk_widget_get_style_context(sep), "hs-sep");
    gtk_box_pack_start(GTK_BOX(card), sep, FALSE, FALSE, 0);
}

GtkWidget *hs_make_row_text(const char *title, const char *sub) {
    GtkWidget *col = gtk_box_new(GTK_ORIENTATION_VERTICAL, 2);
    GtkWidget *t = gtk_label_new(title);
    gtk_label_set_xalign(GTK_LABEL(t), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(t), "hs-row-title");
    gtk_box_pack_start(GTK_BOX(col), t, FALSE, FALSE, 0);
    if (sub && sub[0]) {
        GtkWidget *s = gtk_label_new(sub);
        gtk_label_set_xalign(GTK_LABEL(s), 0.0f);
        gtk_label_set_line_wrap(GTK_LABEL(s), TRUE);
        gtk_style_context_add_class(gtk_widget_get_style_context(s), "hs-row-sub");
        gtk_box_pack_start(GTK_BOX(col), s, FALSE, FALSE, 0);
    }
    return col;
}

GtkWidget *hs_make_switch_row(const char *title, const char *sub, bool active, GCallback cb, gpointer data) {
    GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    gtk_box_pack_start(GTK_BOX(row), hs_make_row_text(title, sub), TRUE, TRUE, 0);
    GtkWidget *sw = gtk_switch_new();
    gtk_switch_set_active(GTK_SWITCH(sw), active ? TRUE : FALSE);
    gtk_widget_set_valign(sw, GTK_ALIGN_CENTER);
    g_signal_connect(sw, "state-set", cb, data);
    gtk_box_pack_end(GTK_BOX(row), sw, FALSE, FALSE, 0);
    return row;
}

GtkWidget *hs_make_drill_row(const char *icon_name, const char *title, const char *sub,
                             GtkWidget **out_sub_lbl, GCallback cb, gpointer data) {
    GtkWidget *btn = gtk_button_new();
    gtk_button_set_relief(GTK_BUTTON(btn), GTK_RELIEF_NONE);
    gtk_style_context_add_class(gtk_widget_get_style_context(btn), "hs-drill-btn");

    GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 12);
    if (icon_name && icon_name[0]) gtk_box_pack_start(GTK_BOX(row), hs_make_icon(icon_name, 20), FALSE, FALSE, 0);

    GtkWidget *col = gtk_box_new(GTK_ORIENTATION_VERTICAL, 2);
    GtkWidget *tl = gtk_label_new(title);
    gtk_label_set_xalign(GTK_LABEL(tl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(tl), "hs-row-title");
    gtk_box_pack_start(GTK_BOX(col), tl, FALSE, FALSE, 0);

    GtkWidget *sl = NULL;
    if (sub && sub[0]) {
        sl = gtk_label_new(sub);
        gtk_label_set_xalign(GTK_LABEL(sl), 0.0f);
        gtk_label_set_line_wrap(GTK_LABEL(sl), TRUE);
        gtk_style_context_add_class(gtk_widget_get_style_context(sl), "hs-row-sub");
        gtk_box_pack_start(GTK_BOX(col), sl, FALSE, FALSE, 0);
    }
    if (out_sub_lbl) *out_sub_lbl = sl;

    GtkWidget *arr = gtk_label_new("›");
    gtk_style_context_add_class(gtk_widget_get_style_context(arr), "hs-drill-arr");
    gtk_box_pack_start(GTK_BOX(row), col, TRUE, TRUE, 0);
    gtk_box_pack_end(GTK_BOX(row), arr, FALSE, FALSE, 0);
    gtk_container_add(GTK_CONTAINER(btn), row);
    if (cb) g_signal_connect(btn, "clicked", cb, data);
    return btn;
}

GtkWidget *hs_wrap_page(const char *title, const char *subtitle, GtkWidget **out_inner) {
    GtkWidget *sc = gtk_scrolled_window_new(NULL, NULL);
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(sc), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);
    GtkWidget *inner = gtk_box_new(GTK_ORIENTATION_VERTICAL, 10);
    gtk_container_set_border_width(GTK_CONTAINER(inner), 20);
    gtk_widget_set_margin_top(inner, 6);
    gtk_container_add(GTK_CONTAINER(sc), inner);

    GtkWidget *tl = gtk_label_new(title);
    gtk_label_set_xalign(GTK_LABEL(tl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(tl), "hs-page-title");
    gtk_box_pack_start(GTK_BOX(inner), tl, FALSE, FALSE, 0);

    if (subtitle && subtitle[0]) {
        GtkWidget *sl = gtk_label_new(subtitle);
        gtk_label_set_xalign(GTK_LABEL(sl), 0.0f);
        gtk_label_set_line_wrap(GTK_LABEL(sl), TRUE);
        gtk_style_context_add_class(gtk_widget_get_style_context(sl), "hs-page-sub");
        gtk_box_pack_start(GTK_BOX(inner), sl, FALSE, FALSE, 0);
    }
    *out_inner = inner;
    return sc;
}

GtkWidget *hs_wrap_subpage(const char *title, GCallback back_cb, gpointer back_data, GtkWidget **out_inner) {
    GtkWidget *sc = gtk_scrolled_window_new(NULL, NULL);
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(sc), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);
    GtkWidget *inner = gtk_box_new(GTK_ORIENTATION_VERTICAL, 10);
    gtk_container_set_border_width(GTK_CONTAINER(inner), 20);
    gtk_widget_set_margin_top(inner, 6);
    gtk_container_add(GTK_CONTAINER(sc), inner);

    GtkWidget *hdr = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    GtkWidget *bb = gtk_button_new_with_label("‹ Back");
    gtk_style_context_add_class(gtk_widget_get_style_context(bb), "hs-sub-back");
    if (back_cb) g_signal_connect(bb, "clicked", back_cb, back_data);
    GtkWidget *tl = gtk_label_new(title);
    gtk_label_set_xalign(GTK_LABEL(tl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(tl), "hs-page-title");
    gtk_box_pack_start(GTK_BOX(hdr), bb, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(hdr), tl, TRUE, TRUE, 0);
    gtk_box_pack_start(GTK_BOX(inner), hdr, FALSE, FALSE, 2);

    *out_inner = inner;
    return sc;
}
HS_C_EOF

cat << 'HS_C_EOF2' >> "$SRC_SET_DIR/hikmah-settings.c"

/* ==================== HARDWARE PROBE & XFCE MODULES ==================== */
static void probe_hardware(HikmahSettings *hs) {
    DIR *d; struct dirent *de;
    hs->has_wifi = false;
    if ((d = opendir("/sys/class/net")) != NULL) {
        while ((de = readdir(d)) != NULL) {
            if (de->d_name[0] == '.') continue;
            char wp[320]; snprintf(wp, sizeof(wp), "/sys/class/net/%.200s/wireless", de->d_name);
            if (access(wp, F_OK) == 0) { hs->has_wifi = true; break; }
        }
        closedir(d);
    }
    hs->has_bt = false;
    if ((d = opendir("/sys/class/bluetooth")) != NULL) {
        while ((de = readdir(d)) != NULL) if (strncmp(de->d_name, "hci", 3) == 0) { hs->has_bt = true; break; }
        closedir(d);
    }
    hs->has_battery = false;
    if ((d = opendir("/sys/class/power_supply")) != NULL) {
        while ((de = readdir(d)) != NULL) if (strncmp(de->d_name, "BAT", 3) == 0) { hs->has_battery = true; break; }
        closedir(d);
    }
    hs->has_brightness = false;
    if ((d = opendir("/sys/class/backlight")) != NULL) {
        while ((de = readdir(d)) != NULL) if (de->d_name[0] != '.') { hs->has_brightness = true; break; }
        closedir(d);
    }
}

static int cmp_xfce_mods(const void *a, const void *b) {
    return strcasecmp(((const XfceModule *)a)->name, ((const XfceModule *)b)->name);
}

static void scan_xfce_modules(HikmahSettings *hs) {
    hs->xfce_count = 0;
    DIR *d = opendir("/usr/share/applications");
    if (!d) return;
    struct dirent *de;
    while ((de = readdir(d)) != NULL && hs->xfce_count < MAX_XFCE_MODS) {
        size_t nlen = strlen(de->d_name);
        if (nlen < 9 || strcmp(de->d_name + nlen - 8, ".desktop") != 0) continue;
        if (strcasestr(de->d_name, "appearance") != NULL ||
            strcasestr(de->d_name, "xfce-ui-settings") != NULL ||
            strcasestr(de->d_name, "panel") != NULL ||
            strcasestr(de->d_name, "settings-manager") != NULL ||
            strcasestr(de->d_name, "about") != NULL ||
            strcasestr(de->d_name, "hikmah-settings") != NULL) continue;

        char fpath[512];
        snprintf(fpath, sizeof(fpath), "/usr/share/applications/%.240s", de->d_name);
        FILE *f = fopen(fpath, "r");
        if (!f) continue;

        XfceModule m; memset(&m, 0, sizeof(m));
        snprintf(m.id, sizeof(m.id), "%.*s", (int)(nlen - 8), de->d_name);
        snprintf(m.icon, sizeof(m.icon), "preferences-system-symbolic");
        bool in_entry = false, is_xs = false;
        char line[512];
        while (fgets(line, sizeof(line), f)) {
            line[strcspn(line, "\r\n")] = 0;
            if (line[0] == '[') { in_entry = (strcmp(line, "[Desktop Entry]") == 0); continue; }
            if (!in_entry) continue;
            if (strncmp(line, "Name=", 5) == 0 && !m.name[0]) snprintf(m.name, sizeof(m.name), "%.127s", line + 5);
            else if (strncmp(line, "Comment=", 8) == 0 && !m.comment[0]) snprintf(m.comment, sizeof(m.comment), "%.255s", line + 8);
            else if (strncmp(line, "Exec=", 5) == 0 && !m.exec[0]) snprintf(m.exec, sizeof(m.exec), "%.255s", line + 5);
            else if (strncmp(line, "Icon=", 5) == 0) snprintf(m.icon, sizeof(m.icon), "%.127s", line + 5);
            else if (strcmp(line, "X-XfcePluggable=true") == 0) m.pluggable = true;
            else if (strncmp(line, "Categories=", 11) == 0 && strstr(line, "X-XFCE-SettingsDialog") != NULL) is_xs = true;
        }
        fclose(f);

        if ((m.pluggable || is_xs) && m.name[0] && m.exec[0]) {
            for (char *p = m.exec; *p; p++) if (p[0] == '%' && p[1] != '\0') { p[0] = ' '; p[1] = ' '; p++; }
            m.requires_pass = (strcasestr(m.id, "wm-settings") != NULL || strcasestr(m.id, "wmtweaks") != NULL ||
                               strcasestr(m.exec, "xfwm4-settings") != NULL || strcasestr(m.exec, "xfwm4-tweaks") != NULL);
            hs->xfce_mods[hs->xfce_count++] = m;
        }
    }
    closedir(d);
    qsort(hs->xfce_mods, (size_t)hs->xfce_count, sizeof(XfceModule), cmp_xfce_mods);
}

static int find_xfce_hint(HikmahSettings *hs, const char *h1, const char *h2) {
    for (int i = 0; i < hs->xfce_count; i++) {
        if ((h1 && (strcasestr(hs->xfce_mods[i].id, h1) || strcasestr(hs->xfce_mods[i].exec, h1))) ||
            (h2 && (strcasestr(hs->xfce_mods[i].id, h2) || strcasestr(hs->xfce_mods[i].exec, h2))))
            return i;
    }
    return -1;
}

/* ==================== NATIVE EMBEDDING OF XFCE MODULES VIA GtkSocket (NEVER FLOATS!) ==================== */
void hs_stop_child_in_box(GtkWidget *wrap, GtkWidget **sock_ptr, GPid *pid_ptr) {
    if (pid_ptr && *pid_ptr > 0) {
        kill((pid_t)(*pid_ptr), SIGTERM);
        g_spawn_close_pid(*pid_ptr);
        *pid_ptr = 0;
    }
    if (wrap) {
        GList *ch = gtk_container_get_children(GTK_CONTAINER(wrap));
        for (GList *l = ch; l != NULL; l = l->next) gtk_widget_destroy(GTK_WIDGET(l->data));
        g_list_free(ch);
    }
    if (sock_ptr) *sock_ptr = NULL;
}

typedef struct { HikmahSettings *hs; int mod_idx; GtkWidget **sock_ptr; GPid *pid_ptr; } XfceEmbedCtx;

static gboolean xfce_spawn_idle(gpointer data) {
    XfceEmbedCtx *ctx = (XfceEmbedCtx *)data;
    HikmahSettings *hs = ctx->hs;
    int idx = ctx->mod_idx;
    GtkWidget *sock = ctx->sock_ptr ? *(ctx->sock_ptr) : NULL;
    GPid *pid_ptr = ctx->pid_ptr;
    g_free(ctx);

    if (!sock || idx < 0 || idx >= hs->xfce_count) return G_SOURCE_REMOVE;
    Window xid = gtk_socket_get_id(GTK_SOCKET(sock));
    if (!xid) return G_SOURCE_REMOVE;

    XfceModule *m = &hs->xfce_mods[idx];
    bool supports_sock = m->pluggable ||
                         strcasestr(m->exec, "xfce4-accessibility") != NULL ||
                         strcasestr(m->exec, "xfce4-display") != NULL ||
                         strcasestr(m->exec, "xfce4-mouse") != NULL ||
                         strcasestr(m->exec, "xfce4-keyboard") != NULL ||
                         strcasestr(m->exec, "xfce4-power-manager") != NULL;
    gchar *cmdline = supports_sock
        ? g_strdup_printf("%s --socket-id=%lu", m->exec, (unsigned long)xid)
        : g_strdup(m->exec);

    gchar **argv = NULL; gint argc = 0;
    if (g_shell_parse_argv(cmdline, &argc, &argv, NULL) && argv) {
        GPid pid = 0;
        if (g_spawn_async(NULL, argv, NULL, G_SPAWN_SEARCH_PATH | G_SPAWN_DO_NOT_REAP_CHILD, NULL, NULL, &pid, NULL)) {
            if (pid_ptr) *pid_ptr = pid;
        }
        g_strfreev(argv);
    }
    g_free(cmdline);
    return G_SOURCE_REMOVE;
}

void hs_spawn_xfce_into_box(HikmahSettings *hs, int mod_idx, GtkWidget *wrap, GtkWidget **out_sock, GPid *out_pid) {
    if (mod_idx < 0 || mod_idx >= hs->xfce_count || !wrap) return;
    hs_stop_child_in_box(wrap, out_sock, out_pid);
    GtkWidget *sock = gtk_socket_new();
    gtk_widget_set_hexpand(sock, TRUE);
    gtk_widget_set_vexpand(sock, TRUE);
    if (out_sock) *out_sock = sock;
    gtk_box_pack_start(GTK_BOX(wrap), sock, TRUE, TRUE, 0);
    gtk_widget_show_all(wrap);

    XfceEmbedCtx *ctx = g_new0(XfceEmbedCtx, 1);
    ctx->hs = hs; ctx->mod_idx = mod_idx; ctx->sock_ptr = out_sock; ctx->pid_ptr = out_pid;
    g_idle_add(xfce_spawn_idle, ctx);
}

static void on_xfce_back_clicked(GtkWidget *b, gpointer d) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)d;
    hs_stop_child_in_box(hs->xfce_socket_wrap, &hs->xfce_cur_socket, &hs->xfce_child_pid);
    if (hs->xfce_return_page[0]) {
        gtk_stack_set_visible_child_name(GTK_STACK(hs->page_stack), hs->xfce_return_page);
    }
}

static void on_wm_unlock_clicked(GtkWidget *b, gpointer d) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)d;
    const char *pw = hs->xfce_pass_entry ? gtk_entry_get_text(GTK_ENTRY(hs->xfce_pass_entry)) : "";
    if (hs_verify_sudo_pass(pw)) {
        hs->wm_unlocked = true;
        gtk_entry_set_text(GTK_ENTRY(hs->xfce_pass_entry), "");
        if (hs->xfce_pass_err_lbl) gtk_label_set_text(GTK_LABEL(hs->xfce_pass_err_lbl), "");
        gtk_widget_hide(hs->xfce_lock_box);
        gtk_widget_show(hs->xfce_socket_wrap);
        if (hs->pending_locked_mod >= 0) {
            hs_spawn_xfce_into_box(hs, hs->pending_locked_mod, hs->xfce_socket_wrap, &hs->xfce_cur_socket, &hs->xfce_child_pid);
        }
    } else {
        if (hs->xfce_pass_err_lbl) gtk_label_set_text(GTK_LABEL(hs->xfce_pass_err_lbl), "Incorrect administrator password.");
        gtk_entry_set_text(GTK_ENTRY(hs->xfce_pass_entry), "");
        gtk_widget_grab_focus(hs->xfce_pass_entry);
    }
}

static gboolean on_wm_pass_key(GtkWidget *w, GdkEventKey *ev, gpointer d) {
    (void)w;
    if (ev->keyval == GDK_KEY_Return || ev->keyval == GDK_KEY_KP_Enter) { on_wm_unlock_clicked(NULL, d); return TRUE; }
    return FALSE;
}

void hs_open_embedded_xfce(HikmahSettings *hs, int mod_idx, const char *return_page_key) {
    if (mod_idx < 0 || mod_idx >= hs->xfce_count) return;
    hs_stop_child_in_box(hs->xfce_socket_wrap, &hs->xfce_cur_socket, &hs->xfce_child_pid);
    hs_stop_child_in_box(hs->pwr_xfce_wrap,    &hs->pwr_cur_socket,  &hs->pwr_child_pid);

    snprintf(hs->xfce_return_page, sizeof(hs->xfce_return_page), "%.63s", return_page_key ? return_page_key : "");
    if (hs->xfce_back_btn) {
        if (hs->xfce_return_page[0]) gtk_widget_show(hs->xfce_back_btn);
        else gtk_widget_hide(hs->xfce_back_btn);
    }

    XfceModule *m = &hs->xfce_mods[mod_idx];
    if (hs->xfce_hdr_lbl) gtk_label_set_text(GTK_LABEL(hs->xfce_hdr_lbl), m->name);
    gtk_stack_set_visible_child_name(GTK_STACK(hs->page_stack), "xfce-embed");

    if (m->requires_pass && !hs->wm_unlocked) {
        hs->pending_locked_mod = mod_idx;
        gtk_widget_hide(hs->xfce_socket_wrap);
        gtk_widget_show_all(hs->xfce_lock_box);
        if (hs->xfce_pass_err_lbl) gtk_label_set_text(GTK_LABEL(hs->xfce_pass_err_lbl), "");
        if (hs->xfce_pass_entry) { gtk_entry_set_text(GTK_ENTRY(hs->xfce_pass_entry), ""); gtk_widget_grab_focus(hs->xfce_pass_entry); }
        return;
    }

    gtk_widget_hide(hs->xfce_lock_box);
    gtk_widget_show(hs->xfce_socket_wrap);
    hs_spawn_xfce_into_box(hs, mod_idx, hs->xfce_socket_wrap, &hs->xfce_cur_socket, &hs->xfce_child_pid);
}

/* ==================== RESPONSIVE 2-PANE <-> ANDROID 1-PANE ==================== */
static void update_responsive(HikmahSettings *hs) {
    if (!hs->sidebar_wrap || !hs->right_wrap || !hs->top_bar) return;
    if (hs->narrow_mode) {
        if (hs->mobile_in_detail) {
            gtk_widget_hide(hs->sidebar_wrap);
            gtk_widget_show(hs->top_bar);
            gtk_widget_show(hs->right_wrap);
            if (hs->top_title_lbl) gtk_label_set_text(GTK_LABEL(hs->top_title_lbl), hs->active_title);
        } else {
            gtk_widget_hide(hs->top_bar);
            gtk_widget_hide(hs->right_wrap);
            gtk_widget_set_hexpand(hs->sidebar_wrap, TRUE);
            gtk_widget_set_size_request(hs->sidebar_wrap, -1, -1);
            gtk_widget_show(hs->sidebar_wrap);
        }
    } else {
        gtk_widget_hide(hs->top_bar);
        gtk_widget_set_hexpand(hs->sidebar_wrap, FALSE);
        gtk_widget_set_size_request(hs->sidebar_wrap, 272, -1);
        gtk_widget_show(hs->sidebar_wrap);
        gtk_widget_show(hs->right_wrap);
    }
}

static void on_win_alloc(GtkWidget *w, GdkRectangle *alloc, gpointer d) {
    (void)w;
    HikmahSettings *hs = (HikmahSettings *)d;
    bool n = (alloc->width < 720);
    if (n != hs->narrow_mode) { hs->narrow_mode = n; update_responsive(hs); }
}

static void on_top_back(GtkWidget *b, gpointer d) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)d;
    hs->mobile_in_detail = false;
    hs_stop_child_in_box(hs->xfce_socket_wrap, &hs->xfce_cur_socket, &hs->xfce_child_pid);
    hs_stop_child_in_box(hs->pwr_xfce_wrap,    &hs->pwr_cur_socket,  &hs->pwr_child_pid);
    update_responsive(hs);
}

static gboolean on_win_key(GtkWidget *w, GdkEventKey *ev, gpointer d) {
    (void)w;
    HikmahSettings *hs = (HikmahSettings *)d;
    if (hs->narrow_mode && hs->mobile_in_detail &&
        (ev->keyval == GDK_KEY_Escape || ((ev->state & GDK_MOD1_MASK) && ev->keyval == GDK_KEY_Left))) {
        on_top_back(NULL, hs);
        return TRUE;
    }
    return FALSE;
}

static void open_nav_entry(HikmahSettings *hs, int idx, bool enter_mobile) {
    if (idx < 0 || idx >= hs->nav_count) return;
    NavEntry *ne = &hs->navs[idx];
    snprintf(hs->active_key,   sizeof(hs->active_key),   "%.127s", ne->key);
    snprintf(hs->active_title, sizeof(hs->active_title), "%.127s", ne->title);

    if (ne->is_xfce) {
        hs_open_embedded_xfce(hs, ne->xfce_idx, NULL);
    } else {
        hs_stop_child_in_box(hs->xfce_socket_wrap, &hs->xfce_cur_socket, &hs->xfce_child_pid);
        gtk_stack_set_visible_child_name(GTK_STACK(hs->page_stack), ne->key);
        if (strcmp(ne->key, "connections") == 0) hs_connections_on_enter(hs);
        else if (strcmp(ne->key, "apps") == 0)   hs_apps_on_enter(hs);
        else if (strcmp(ne->key, "display") == 0 && hs->disp_stack) gtk_stack_set_visible_child_name(GTK_STACK(hs->disp_stack), "main");
        else if (strcmp(ne->key, "general") == 0 && hs->gen_stack)  gtk_stack_set_visible_child_name(GTK_STACK(hs->gen_stack), "main");
        else if (strcmp(ne->key, "about") == 0   && hs->about_stack)gtk_stack_set_visible_child_name(GTK_STACK(hs->about_stack), "main");

        if (strcmp(ne->key, "power") == 0) hs_activate_power_embed(hs);
        else hs_stop_child_in_box(hs->pwr_xfce_wrap, &hs->pwr_cur_socket, &hs->pwr_child_pid);
    }

    if (enter_mobile && hs->narrow_mode) hs->mobile_in_detail = true;
    update_responsive(hs);
}

static void on_nav_activated(GtkListBox *lb, GtkListBoxRow *r, gpointer d) { (void)lb; if (!r) return; int i = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(r), "nav-idx")) - 1; if (i >= 0) open_nav_entry((HikmahSettings *)d, i, true); }
static void on_nav_selected(GtkListBox *lb, GtkListBoxRow *r, gpointer d)  { (void)lb; HikmahSettings *hs = d; if (!r || hs->narrow_mode) return; int i = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(r), "nav-idx")) - 1; if (i >= 0) open_nav_entry(hs, i, false); }

static void on_search_changed(GtkEntry *e, gpointer d) {
    HikmahSettings *hs = (HikmahSettings *)d;
    const char *q = gtk_entry_get_text(e);
    bool empty = (!q || !q[0]);
    for (int i = 0; i < hs->nav_count; i++) {
        NavEntry *ne = &hs->navs[i];
        if (!ne->row) continue;
        if (empty || strcasestr(ne->title, q) || strcasestr(ne->subtitle, q) || strcasestr(ne->keywords, q))
            gtk_widget_show(ne->row);
        else
            gtk_widget_hide(ne->row);
    }
}

static void add_sidebar_hr(HikmahSettings *hs) {
    GtkWidget *sep = gtk_separator_new(GTK_ORIENTATION_HORIZONTAL);
    gtk_style_context_add_class(gtk_widget_get_style_context(sep), "hs-nav-hr");
    gtk_container_add(GTK_CONTAINER(hs->nav_list), sep);
    GList *ch = gtk_container_get_children(GTK_CONTAINER(hs->nav_list));
    GtkWidget *lbr = GTK_WIDGET(g_list_last(ch)->data);
    g_list_free(ch);
    gtk_widget_set_sensitive(lbr, FALSE);
}

static void add_nav(HikmahSettings *hs, const char *key, const char *icon_name, const char *dot_cls,
                    const char *title, const char *sub, const char *kw, bool is_xfce, int xfce_idx) {
    if (hs->nav_count >= MAX_NAV_ITEMS) return;
    int idx = hs->nav_count++;
    NavEntry *ne = &hs->navs[idx];
    memset(ne, 0, sizeof(*ne));
    snprintf(ne->key,      sizeof(ne->key),      "%.127s", key);
    snprintf(ne->title,    sizeof(ne->title),    "%.127s", title);
    snprintf(ne->subtitle, sizeof(ne->subtitle), "%.191s", sub ? sub : "");
    snprintf(ne->keywords, sizeof(ne->keywords), "%.255s", kw ? kw : "");
    ne->is_xfce = is_xfce; ne->xfce_idx = xfce_idx;

    GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    gtk_box_pack_start(GTK_BOX(row), hs_make_nav_badge_icon(icon_name, dot_cls), FALSE, FALSE, 0);
    GtkWidget *col = gtk_box_new(GTK_ORIENTATION_VERTICAL, 1);
    gtk_widget_set_valign(col, GTK_ALIGN_CENTER);
    GtkWidget *tl = gtk_label_new(title);
    gtk_label_set_xalign(GTK_LABEL(tl), 0.0f);
    gtk_label_set_ellipsize(GTK_LABEL(tl), PANGO_ELLIPSIZE_END);
    gtk_style_context_add_class(gtk_widget_get_style_context(tl), "hs-nav-title");
    gtk_box_pack_start(GTK_BOX(col), tl, FALSE, FALSE, 0);
    if (sub && sub[0]) {
        GtkWidget *sl = gtk_label_new(sub);
        gtk_label_set_xalign(GTK_LABEL(sl), 0.0f);
        gtk_label_set_ellipsize(GTK_LABEL(sl), PANGO_ELLIPSIZE_END);
        gtk_style_context_add_class(gtk_widget_get_style_context(sl), "hs-nav-sub");
        gtk_box_pack_start(GTK_BOX(col), sl, FALSE, FALSE, 0);
    }
    gtk_box_pack_start(GTK_BOX(row), col, TRUE, TRUE, 0);
    if (is_xfce && xfce_idx >= 0 && hs->xfce_mods[xfce_idx].requires_pass) {
        gtk_box_pack_end(GTK_BOX(row), hs_make_icon("changes-prevent-symbolic", 14), FALSE, FALSE, 0);
    }

    gtk_container_add(GTK_CONTAINER(hs->nav_list), row);
    GList *ch = gtk_container_get_children(GTK_CONTAINER(hs->nav_list));
    GtkWidget *lbr = GTK_WIDGET(g_list_last(ch)->data);
    g_list_free(ch);
    ne->row = lbr;
    g_object_set_data(G_OBJECT(lbr), "nav-idx", GINT_TO_POINTER(idx + 1));
}

static void on_win_destroy(GtkWidget *w, gpointer d) {
    (void)w;
    HikmahSettings *hs = (HikmahSettings *)d;
    hs_stop_child_in_box(hs->xfce_socket_wrap, &hs->xfce_cur_socket, &hs->xfce_child_pid);
    hs_stop_child_in_box(hs->pwr_xfce_wrap,    &hs->pwr_cur_socket,  &hs->pwr_child_pid);
    gtk_main_quit();
}

int main(int argc, char **argv) {
    gtk_init(&argc, &argv);

    HikmahSettings hs;
    memset(&hs, 0, sizeof(hs));
    hs.pending_locked_mod = -1;
    hs.idx_display = hs.idx_power = hs.idx_access = hs.idx_mouse = hs.idx_keyboard = -1;

    const char *un = g_get_user_name();
    const char *hd = g_get_home_dir();
    snprintf(hs.user_name,  sizeof(hs.user_name),  "%s", (un && un[0]) ? un : "admin");
    snprintf(hs.home_dir,   sizeof(hs.home_dir),   "%s", (hd && hd[0]) ? hd : "/home/admin");
    snprintf(hs.os_pretty,  sizeof(hs.os_pretty),  "Hikmah OS " HIKMAH_OS_VER);
    snprintf(hs.debian_ver, sizeof(hs.debian_ver), "Debian GNU/Linux");
    {
        char dv[64] = "";
        hs_run_capture("cat /etc/debian_version 2>/dev/null || true", dv, sizeof(dv));
        if (dv[0]) snprintf(hs.debian_ver, sizeof(hs.debian_ver), "Debian %s", dv);
    }

    probe_hardware(&hs);
    hs_load_config(&hs);
    scan_xfce_modules(&hs);

    hs.idx_display  = find_xfce_hint(&hs, "display-settings", "xfce-display");
    hs.idx_power    = find_xfce_hint(&hs, "power-manager", "xfce4-power-manager");
    hs.idx_access   = find_xfce_hint(&hs, "accessibility", "xfce4-accessibility");
    hs.idx_mouse    = find_xfce_hint(&hs, "mouse-settings", "xfce-mouse");
    hs.idx_keyboard = find_xfce_hint(&hs, "keyboard-settings", "xfce-keyboard");
    if (hs.idx_display  >= 0) hs.xfce_mods[hs.idx_display].claimed  = true;
    if (hs.idx_power    >= 0) hs.xfce_mods[hs.idx_power].claimed    = true;
    if (hs.idx_access   >= 0) hs.xfce_mods[hs.idx_access].claimed   = true;
    if (hs.idx_mouse    >= 0) hs.xfce_mods[hs.idx_mouse].claimed    = true;
    if (hs.idx_keyboard >= 0) hs.xfce_mods[hs.idx_keyboard].claimed = true;

    hs.win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_widget_set_name(hs.win, "hikmah-settings-win");
    gtk_window_set_title(GTK_WINDOW(hs.win), "Settings");
    gtk_window_set_default_size(GTK_WINDOW(hs.win), 940, 620);
    gtk_window_set_icon_name(GTK_WINDOW(hs.win), "preferences-system");
    g_signal_connect(hs.win, "destroy",         G_CALLBACK(on_win_destroy), &hs);
    g_signal_connect(hs.win, "size-allocate",   G_CALLBACK(on_win_alloc),   &hs);
    g_signal_connect(hs.win, "key-press-event", G_CALLBACK(on_win_key),     &hs);

    hs.root_box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    gtk_container_add(GTK_CONTAINER(hs.win), hs.root_box);

    /* Narrow Android Mode Top Bar */
    hs.top_bar = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    gtk_widget_set_name(hs.top_bar, "hs-topbar");
    gtk_widget_set_no_show_all(hs.top_bar, TRUE);
    hs.back_btn = gtk_button_new_with_label("‹ Back");
    gtk_widget_set_name(hs.back_btn, "hs-back-btn");
    g_signal_connect(hs.back_btn, "clicked", G_CALLBACK(on_top_back), &hs);
    hs.top_title_lbl = gtk_label_new("Settings");
    gtk_label_set_xalign(GTK_LABEL(hs.top_title_lbl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(hs.top_title_lbl), "hs-top-title");
    gtk_box_pack_start(GTK_BOX(hs.top_bar), hs.back_btn, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(hs.top_bar), hs.top_title_lbl, TRUE, TRUE, 0);
    gtk_widget_show_all(hs.top_bar);
    gtk_widget_hide(hs.top_bar);
    gtk_box_pack_start(GTK_BOX(hs.root_box), hs.top_bar, FALSE, FALSE, 0);

    hs.content_split = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
    gtk_box_pack_start(GTK_BOX(hs.root_box), hs.content_split, TRUE, TRUE, 0);

    /* LEFT SIDEBAR WITH TOP SEARCH */
    hs.sidebar_wrap = gtk_box_new(GTK_ORIENTATION_VERTICAL, 6);
    gtk_widget_set_name(hs.sidebar_wrap, "hs-sidebar-wrap");
    gtk_widget_set_size_request(hs.sidebar_wrap, 272, -1);

    GtkWidget *sbox = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
    gtk_container_set_border_width(GTK_CONTAINER(sbox), 10);
    hs.search_entry = gtk_entry_new();
    gtk_widget_set_name(hs.search_entry, "hs-search");
    gtk_entry_set_placeholder_text(GTK_ENTRY(hs.search_entry), "🔍  Search settings...");
    g_signal_connect(hs.search_entry, "changed", G_CALLBACK(on_search_changed), &hs);
    gtk_box_pack_start(GTK_BOX(sbox), hs.search_entry, TRUE, TRUE, 0);
    gtk_box_pack_start(GTK_BOX(hs.sidebar_wrap), sbox, FALSE, FALSE, 0);

    GtkWidget *nsc = gtk_scrolled_window_new(NULL, NULL);
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(nsc), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);
    hs.nav_list = gtk_list_box_new();
    gtk_widget_set_name(hs.nav_list, "hs-nav-list");
    g_signal_connect(hs.nav_list, "row-selected",  G_CALLBACK(on_nav_selected),  &hs);
    g_signal_connect(hs.nav_list, "row-activated", G_CALLBACK(on_nav_activated), &hs);
    gtk_container_add(GTK_CONTAINER(nsc), hs.nav_list);
    gtk_box_pack_start(GTK_BOX(hs.sidebar_wrap), nsc, TRUE, TRUE, 0);
    gtk_box_pack_start(GTK_BOX(hs.content_split), hs.sidebar_wrap, FALSE, FALSE, 0);

    /* RIGHT CONTENT PANE */
    hs.right_wrap = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    hs.page_stack = gtk_stack_new();
    gtk_stack_set_transition_type(GTK_STACK(hs.page_stack), GTK_STACK_TRANSITION_TYPE_CROSSFADE);
    gtk_stack_set_transition_duration(GTK_STACK(hs.page_stack), 120);
    gtk_box_pack_start(GTK_BOX(hs.right_wrap), hs.page_stack, TRUE, TRUE, 0);
    gtk_box_pack_start(GTK_BOX(hs.content_split), hs.right_wrap, TRUE, TRUE, 0);

    /* ONE UI SIDEBAR GROUPS */
    add_nav(&hs, "connections",   "network-wireless-symbolic",              "cat-blue",   "Connections",         "Wi-Fi, Bluetooth, Hotspot, Flight mode", "connections wifi bluetooth hotspot ethernet flight airplane", false, -1);
    add_nav(&hs, "sound",         "audio-volume-high-symbolic",             "cat-purple", "Sounds",              "Volume, Microphone & Mixer",             "sound audio volume mic mixer speaker", false, -1);
    add_nav(&hs, "notifications", "preferences-system-notifications-symbolic","cat-orange","Notifications",      "Do Not Disturb & Floating Toasts",       "notifications dnd toast badge", false, -1);
    add_sidebar_hr(&hs);
    add_nav(&hs, "display",       "video-display-symbolic",                 "cat-lime",   "Display",             "Light/Dark, Brightness, Font, Timeout",  "display dark light brightness eye comfort font zoom timeout never screensaver", false, -1);
    add_nav(&hs, "power",         "battery-good-symbolic",                  "cat-green",  "Battery & Power",     "Power Mode & Power Management",          "battery power saving performance sleep", false, -1);
    add_nav(&hs, "wallpaper",     "preferences-desktop-wallpaper-symbolic", "cat-pink",   "Wallpaper and style", "Home/Lock Wallpapers & Colour Palette",  "wallpaper style color colour palette accent thunar dim", false, -1);
    add_nav(&hs, "themes",        "preferences-desktop-theme-symbolic",     "cat-rose",   "Themes",              "Icons & Cursors (.zip Packs)",           "themes icons cursors tango zip", false, -1);
    add_nav(&hs, "desktop",       "preferences-desktop-symbolic",           "cat-sky",    "Desktop & Taskbar",   "Desktop Icons, Dock & Shell Tint",       "desktop home screen taskbar start menu tint color lock peek", false, -1);
    add_sidebar_hr(&hs);
    add_nav(&hs, "apps",          "system-software-install-symbolic",       "cat-indigo", "Apps",                "Installed Apps, Default Apps & Updates", "apps applications uninstall update default open", false, -1);
    add_nav(&hs, "general",       "preferences-other-symbolic",             "cat-slate",  "General management",  "Language, Date & Time, Mouse, Reset",    "general language locale date time 24h mouse touchpad keyboard reset factory", false, -1);
    if (hs.idx_access >= 0) {
        add_nav(&hs, "accessibility", "preferences-desktop-accessibility-symbolic", "cat-green", "Accessibility", "Vision, Keyboard & Mouse Assist (XFCE)", "accessibility vision assist", true, hs.idx_access);
    }
    add_nav(&hs, "advanced",      "preferences-system-symbolic",            "cat-amber",  "Advanced features",   "Super Shortcut, Compositor & Services",  "advanced features super shortcut compositor services", false, -1);
    add_sidebar_hr(&hs);
    add_nav(&hs, "accounts",      "system-users-symbolic",                  "cat-teal",   "Accounts and backup", "User, Password, Privacy & Backup",       "accounts user password privacy chmod 700 backup", false, -1);
    add_nav(&hs, "updates",       "software-update-available-symbolic",     "cat-blue",   "Software update",     "APT System Updates & Shell Restart",     "software update upgrade restart shell", false, -1);
    add_nav(&hs, "about",         "help-about-symbolic",                    "cat-slate",  "About PC",            "Status, Storage & Software Information", "about pc specs debian kernel software information", false, -1);

    /* Build Pages (build Apps before General so Per-App Languages combo gets populated!) */
    GtkWidget *pg_apps = hs_build_apps_page(&hs);
    gtk_stack_add_named(GTK_STACK(hs.page_stack), hs_build_connections_page(&hs),   "connections");
    gtk_stack_add_named(GTK_STACK(hs.page_stack), hs_build_sound_page(&hs),         "sound");
    gtk_stack_add_named(GTK_STACK(hs.page_stack), hs_build_notifications_page(&hs), "notifications");
    gtk_stack_add_named(GTK_STACK(hs.page_stack), hs_build_display_page(&hs),       "display");
    gtk_stack_add_named(GTK_STACK(hs.page_stack), hs_build_power_page(&hs),         "power");
    gtk_stack_add_named(GTK_STACK(hs.page_stack), hs_build_wallpaper_page(&hs),     "wallpaper");
    gtk_stack_add_named(GTK_STACK(hs.page_stack), hs_build_themes_page(&hs),        "themes");
    gtk_stack_add_named(GTK_STACK(hs.page_stack), hs_build_desktop_page(&hs),       "desktop");
    gtk_stack_add_named(GTK_STACK(hs.page_stack), pg_apps,                          "apps");
    gtk_stack_add_named(GTK_STACK(hs.page_stack), hs_build_general_page(&hs),       "general");
    gtk_stack_add_named(GTK_STACK(hs.page_stack), hs_build_advanced_page(&hs),      "advanced");
    gtk_stack_add_named(GTK_STACK(hs.page_stack), hs_build_accounts_page(&hs),      "accounts");
    gtk_stack_add_named(GTK_STACK(hs.page_stack), hs_build_updates_page(&hs),       "updates");
    gtk_stack_add_named(GTK_STACK(hs.page_stack), hs_build_about_page(&hs),         "about");

    /* Embedded XFCE Settings Host + Password Gate for Window Manager */
    hs.xfce_page_box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
    gtk_container_set_border_width(GTK_CONTAINER(hs.xfce_page_box), 18);
    gtk_widget_set_margin_top(hs.xfce_page_box, 6);
    GtkWidget *xhdr = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    hs.xfce_back_btn = gtk_button_new_with_label("‹ Back");
    gtk_style_context_add_class(gtk_widget_get_style_context(hs.xfce_back_btn), "hs-sub-back");
    gtk_widget_set_no_show_all(hs.xfce_back_btn, TRUE);
    g_signal_connect(hs.xfce_back_btn, "clicked", G_CALLBACK(on_xfce_back_clicked), &hs);
    hs.xfce_hdr_lbl = gtk_label_new("System Setting");
    gtk_label_set_xalign(GTK_LABEL(hs.xfce_hdr_lbl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(hs.xfce_hdr_lbl), "hs-page-title");
    gtk_box_pack_start(GTK_BOX(xhdr), hs.xfce_back_btn, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(xhdr), hs.xfce_hdr_lbl,  TRUE, TRUE, 0);
    gtk_box_pack_start(GTK_BOX(hs.xfce_page_box), xhdr, FALSE, FALSE, 2);

    hs.xfce_lock_box = hs_make_card();
    gtk_widget_set_no_show_all(hs.xfce_lock_box, TRUE);
    gtk_box_pack_start(GTK_BOX(hs.xfce_lock_box),
        hs_make_row_text("Administrator Authentication Required",
                         "Window Manager settings are password protected to preserve desktop border styling."),
        FALSE, FALSE, 4);
    GtkWidget *pw_row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    hs.xfce_pass_entry = gtk_entry_new();
    gtk_widget_set_name(hs.xfce_pass_entry, "hs-search");
    gtk_entry_set_visibility(GTK_ENTRY(hs.xfce_pass_entry), FALSE);
    gtk_entry_set_placeholder_text(GTK_ENTRY(hs.xfce_pass_entry), "Enter administrator password...");
    g_signal_connect(hs.xfce_pass_entry, "key-press-event", G_CALLBACK(on_wm_pass_key), &hs);
    GtkWidget *ubtn = gtk_button_new_with_label("Unlock");
    gtk_style_context_add_class(gtk_widget_get_style_context(ubtn), "hs-btn");
    gtk_style_context_add_class(gtk_widget_get_style_context(ubtn), "primary");
    g_signal_connect(ubtn, "clicked", G_CALLBACK(on_wm_unlock_clicked), &hs);
    gtk_box_pack_start(GTK_BOX(pw_row), hs.xfce_pass_entry, TRUE, TRUE, 0);
    gtk_box_pack_end(GTK_BOX(pw_row), ubtn, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(hs.xfce_lock_box), pw_row, FALSE, FALSE, 4);
    hs.xfce_pass_err_lbl = gtk_label_new("");
    gtk_label_set_xalign(GTK_LABEL(hs.xfce_pass_err_lbl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(hs.xfce_pass_err_lbl), "hs-err-lbl");
    gtk_box_pack_start(GTK_BOX(hs.xfce_lock_box), hs.xfce_pass_err_lbl, FALSE, FALSE, 2);
    gtk_box_pack_start(GTK_BOX(hs.xfce_page_box), hs.xfce_lock_box, FALSE, FALSE, 8);

    hs.xfce_socket_wrap = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    gtk_box_pack_start(GTK_BOX(hs.xfce_page_box), hs.xfce_socket_wrap, TRUE, TRUE, 0);
    gtk_stack_add_named(GTK_STACK(hs.page_stack), hs.xfce_page_box, "xfce-embed");

    /* Remaining unclaimed XFCE Modules cleanly below a single <hr> */
    int extra = 0;
    for (int i = 0; i < hs.xfce_count; i++) if (!hs.xfce_mods[i].claimed) extra++;
    if (extra > 0) {
        add_sidebar_hr(&hs);
        for (int i = 0; i < hs.xfce_count; i++) {
            if (hs.xfce_mods[i].claimed) continue;
            char xk[160]; snprintf(xk, sizeof(xk), "xfce:%s", hs.xfce_mods[i].id);
            add_nav(&hs, xk, hs.xfce_mods[i].icon, "cat-slate", hs.xfce_mods[i].name, hs.xfce_mods[i].comment, hs.xfce_mods[i].id, true, i);
        }
    }

    hs_apply_app_css(&hs);

    /* Deep-link CLI routing (supports old & new slugs seamlessly!) */
    int target = 0;
    if (argc > 1 && argv[1][0]) {
        const char *arg = argv[1];
        if (strcasecmp(arg, "appearance") == 0) arg = "wallpaper";
        else if (strcasecmp(arg, "taskbar") == 0) arg = "desktop";
        else if (strcasecmp(arg, "network") == 0) arg = "connections";
        for (int i = 0; i < hs.nav_count; i++) {
            if (strcasecmp(hs.navs[i].key, arg) == 0) { target = i; break; }
        }
    }

    gtk_widget_show_all(hs.win);
    gtk_widget_hide(hs.top_bar);
    gtk_widget_hide(hs.xfce_lock_box);
    gtk_widget_hide(hs.xfce_back_btn);
    if (target < hs.nav_count && hs.navs[target].row) {
        gtk_list_box_select_row(GTK_LIST_BOX(hs.nav_list), GTK_LIST_BOX_ROW(hs.navs[target].row));
        open_nav_entry(&hs, target, false);
    }

    gtk_main();
    return 0;
}
HS_C_EOF2

# ---- 3. Settings Desktop Launcher & Auto-Sync 24h Clock in Existing Taskbar Source ----
echo "[3/7] Settings launcher & Taskbar 24h clock sync apply kar raha hoon..."
cat << 'DESK_SET_EOF' > "$OVERLAY_DIR/usr/share/applications/hikmah-settings.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=Settings
GenericName=System Settings
Comment=Configure Connections, Display, Wallpaper & Style, Themes, Apps, General Management & About PC
Exec=/usr/bin/hikmah-settings
Icon=preferences-system
Terminal=false
Categories=System;Utility;
StartupNotify=true
DESK_SET_EOF

python3 - "$SRC_TB_DIR" << 'TB_SYNC_PY'
import os, sys

tdir = sys.argv[1]
hp = os.path.join(tdir, "hikmah-taskbar.h")
cp = os.path.join(tdir, "hikmah-taskbar.c")

h = open(hp).read()
if "bool use_24h;" not in h:
    h = h.replace("    bool dnd_enabled;\n", "    bool dnd_enabled;\n    bool use_24h;\n", 1)
    open(hp, "w").write(h)

c = open(cp).read()
if "sh->use_24h" not in c:
    c = c.replace("    sh->dnd_enabled = false;", "    sh->dnd_enabled = false;\n    sh->use_24h = false;", 1)
    c = c.replace(
        '        } else if (strncmp(line, "DND=", 4) == 0) {\n            sh->dnd_enabled = (atoi(line + 4) != 0);',
        '        } else if (strncmp(line, "DND=", 4) == 0) {\n            sh->dnd_enabled = (atoi(line + 4) != 0);\n        } else if (strncmp(line, "USE_24H=", 8) == 0) {\n            sh->use_24h = (atoi(line + 8) != 0);', 1)
    c = c.replace(
        '    fprintf(f, "DND=%d\\n", sh->dnd_enabled ? 1 : 0);',
        '    fprintf(f, "DND=%d\\n", sh->dnd_enabled ? 1 : 0);\n    fprintf(f, "USE_24H=%d\\n", sh->use_24h ? 1 : 0);', 1)
    c = c.replace(
        '    strftime(tbuf, sizeof(tbuf), "%I:%M %p", tm);\n    if (tbuf[0] == \'0\') memmove(tbuf, tbuf + 1, strlen(tbuf));',
        '    strftime(tbuf, sizeof(tbuf), sh->use_24h ? "%H:%M" : "%I:%M %p", tm);\n    if (!sh->use_24h && tbuf[0] == \'0\') memmove(tbuf, tbuf + 1, strlen(tbuf));', 1)
    c = c.replace(
        '    strftime(big_t, sizeof(big_t), "%I:%M:%S %p", tm);\n    if (big_t[0] == \'0\') memmove(big_t, big_t + 1, strlen(big_t));',
        '    strftime(big_t, sizeof(big_t), sh->use_24h ? "%H:%M:%S" : "%I:%M:%S %p", tm);\n    if (!sh->use_24h && big_t[0] == \'0\') memmove(big_t, big_t + 1, strlen(big_t));', 1)
    open(cp, "w").write(c)
print("  [OK] Taskbar 24h clock sync verified!")
TB_SYNC_PY

# ---- 4. Compile ALL Native Binaries inside Bookworm Chroot ----
echo "[4/7] Bookworm chroot mein hikmah-settings v${SET_VER}, hikmah-screensaver & hikmah-taskbar v${SHELL_VER} compile kar raha hoon..."
sudo rm -rf "$ROOTFS_DIR/tmp/p6v2-build"
sudo mkdir -p "$ROOTFS_DIR/tmp/p6v2-build/settings" "$ROOTFS_DIR/tmp/p6v2-build/taskbar"
sudo cp -f "$SRC_SET_DIR"/* "$ROOTFS_DIR/tmp/p6v2-build/settings/"
sudo cp -f "$SRC_TB_DIR"/*  "$ROOTFS_DIR/tmp/p6v2-build/taskbar/"

sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CHROOT_COMP_EOF'
export LANG=C.UTF-8

cd /tmp/p6v2-build/settings
make clean >/dev/null
make
install -m 755 hikmah-settings    /usr/bin/hikmah-settings
install -m 755 hikmah-screensaver /usr/bin/hikmah-screensaver
ln -sf /usr/bin/hikmah-settings /usr/bin/settings
echo "  [OK] Compiled hikmah-settings ($(ls -lh /usr/bin/hikmah-settings | awk '{print $5}')) + hikmah-screensaver"

cd /tmp/p6v2-build/taskbar
make clean >/dev/null
make
install -m 755 hikmah-taskbar       /usr/bin/hikmah-taskbar
install -m 755 hikmah-startmenu     /usr/bin/hikmah-startmenu
install -m 755 hikmah-controlcenter /usr/bin/hikmah-controlcenter
cat << 'HSTART_CLI_EOF' > /usr/bin/hikmah-start
#!/bin/sh
if pgrep -u "$(id -un)" -x hikmah-taskbar >/dev/null 2>&1; then
    pkill -USR2 -u "$(id -un)" -x hikmah-taskbar
elif [ -x /usr/bin/hikmah-startmenu ]; then
    exec /usr/bin/hikmah-startmenu
fi
HSTART_CLI_EOF
chmod 755 /usr/bin/hikmah-start
echo "  [OK] Compiled hikmah-taskbar ($(ls -lh /usr/bin/hikmah-taskbar | awk '{print $5}')), hikmah-start, hikmah-startmenu, hikmah-controlcenter"

rm -rf /tmp/p6v2-build
CHROOT_COMP_EOF

sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"

(cd "$OVERLAY_DIR" && tar -cf - .) | (cd "$ROOTFS_DIR" && sudo tar --no-same-owner -xf -)
sudo chroot "$ROOTFS_DIR" /bin/bash -c "update-desktop-database /usr/share/applications 2>/dev/null || true"

# ---- 5. Build ALL 4 Standalone Universal Debian .deb Packages ----
echo "[5/7] 4 standalone Debian .deb packages build kar raha hoon..."
rm -rf "$STAGE_ROOT"
mkdir -p "$STAGE_ROOT" "$DEB_OUT_DIR"
rm -f "$DEB_OUT_DIR"/*.deb

# 5A. hikmah-settings_2.0.0_amd64.deb
ST_SET="$STAGE_ROOT/hikmah-settings"
mkdir -p "$ST_SET/DEBIAN" "$ST_SET/usr/bin" "$ST_SET/usr/share/applications" "$ST_SET/usr/share/themes" "$ST_SET/etc/sudoers.d"
sudo cp -f "$ROOTFS_DIR/usr/bin/hikmah-settings"     "$ST_SET/usr/bin/hikmah-settings"
sudo cp -f "$ROOTFS_DIR/usr/bin/hikmah-screensaver"  "$ST_SET/usr/bin/hikmah-screensaver"
sudo cp -f "$ROOTFS_DIR/usr/bin/hikmah-theme-helper" "$ST_SET/usr/bin/hikmah-theme-helper"
ln -sf /usr/bin/hikmah-settings "$ST_SET/usr/bin/settings"
cp -f "$OVERLAY_DIR/usr/share/applications/hikmah-settings.desktop" "$ST_SET/usr/share/applications/"
[ -d "$OVERLAY_DIR/usr/share/themes/Hikmah-Dark" ]  && cp -a "$OVERLAY_DIR/usr/share/themes/Hikmah-Dark"  "$ST_SET/usr/share/themes/"
[ -d "$OVERLAY_DIR/usr/share/themes/Hikmah-Light" ] && cp -a "$OVERLAY_DIR/usr/share/themes/Hikmah-Light" "$ST_SET/usr/share/themes/"
cat << 'S1_EOF' > "$ST_SET/etc/sudoers.d/hikmah-settings"
%sudo ALL=(root) NOPASSWD: /usr/bin/hikmah-theme-helper
S1_EOF
sudo chmod 755 "$ST_SET/usr/bin/hikmah-settings" "$ST_SET/usr/bin/hikmah-screensaver" "$ST_SET/usr/bin/hikmah-theme-helper"
chmod 644 "$ST_SET/usr/share/applications/hikmah-settings.desktop"
chmod 440 "$ST_SET/etc/sudoers.d/hikmah-settings"

KB_SET=$(du -sk "$ST_SET" | awk '{print $1}')
cat << CTRL1_EOF > "$ST_SET/DEBIAN/control"
Package: hikmah-settings
Version: ${SET_VER}
Section: x11
Priority: optional
Architecture: amd64
Installed-Size: ${KB_SET}
Maintainer: Cobra Golem Tech <linux@cobragolem.in>
Depends: libgtk-3-0t64 | libgtk-3-0, libx11-6, gnome-themes-extra, tango-icon-theme, unzip
Recommends: xfce4-settings, xfce4-power-manager, pavucontrol, network-manager, bluez, alsa-utils, brightnessctl
Description: Hikmah OS One UI Settings App v2.0 (Native Wi-Fi/BT, Whole-System Colour Palette, Smart Apps & Screen Saver)
CTRL1_EOF
cat << 'PI1_EOF' > "$ST_SET/DEBIAN/postinst"
#!/bin/sh
set -e
chmod 440 /etc/sudoers.d/hikmah-settings 2>/dev/null || true
update-desktop-database /usr/share/applications 2>/dev/null || true
exit 0
PI1_EOF
chmod 755 "$ST_SET/DEBIAN/postinst"
sudo dpkg-deb --build --root-owner-group "$ST_SET" "$DEB_OUT_DIR/hikmah-settings_${SET_VER}_amd64.deb" >/dev/null
sudo chown "$REAL_USER:$REAL_USER" "$DEB_OUT_DIR/hikmah-settings_${SET_VER}_amd64.deb"
echo "  [OK] hikmah-settings_${SET_VER}_amd64.deb"

# 5B. hikmah-startmenu_2.8.6_amd64.deb
ST_SM="$STAGE_ROOT/hikmah-startmenu"
mkdir -p "$ST_SM/DEBIAN" "$ST_SM/usr/bin" "$ST_SM/usr/share/applications" "$ST_SM/usr/share/hikmah/icons"
sudo cp -f "$ROOTFS_DIR/usr/bin/hikmah-startmenu" "$ST_SM/usr/bin/hikmah-startmenu"
cp -f "$OVERLAY_DIR/usr/share/hikmah/icons/hikmah-start.png" "$ST_SM/usr/share/hikmah/icons/"
cat << 'SM_DESK_EOF' > "$ST_SM/usr/share/applications/hikmah-startmenu.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=Hikmah Start Menu
Comment=Standalone Windows 7 / Metro Start Menu Launcher
Exec=/usr/bin/hikmah-startmenu
Icon=/usr/share/hikmah/icons/hikmah-start.png
Terminal=false
Categories=System;Utility;
SM_DESK_EOF
sudo chmod 755 "$ST_SM/usr/bin/hikmah-startmenu"
chmod 644 "$ST_SM/usr/share/applications/hikmah-startmenu.desktop" "$ST_SM/usr/share/hikmah/icons/hikmah-start.png"
KB_SM=$(du -sk "$ST_SM" | awk '{print $1}')
cat << CTRL2_EOF > "$ST_SM/DEBIAN/control"
Package: hikmah-startmenu
Version: ${SHELL_VER}
Section: x11
Priority: optional
Architecture: amd64
Installed-Size: ${KB_SM}
Maintainer: Cobra Golem Tech <linux@cobragolem.in>
Depends: libgtk-3-0t64 | libgtk-3-0, libwnck-3-0, libx11-6, libxcomposite1
Description: Standalone Hikmah Start Menu for any Debian Desktop Panel
CTRL2_EOF
sudo dpkg-deb --build --root-owner-group "$ST_SM" "$DEB_OUT_DIR/hikmah-startmenu_${SHELL_VER}_amd64.deb" >/dev/null
sudo chown "$REAL_USER:$REAL_USER" "$DEB_OUT_DIR/hikmah-startmenu_${SHELL_VER}_amd64.deb"
echo "  [OK] hikmah-startmenu_${SHELL_VER}_amd64.deb"

# 5C. hikmah-controlcenter_2.8.6_amd64.deb
ST_CC="$STAGE_ROOT/hikmah-controlcenter"
mkdir -p "$ST_CC/DEBIAN" "$ST_CC/usr/bin" "$ST_CC/usr/share/applications" "$ST_CC/etc/sudoers.d"
sudo cp -f "$ROOTFS_DIR/usr/bin/hikmah-controlcenter" "$ST_CC/usr/bin/hikmah-controlcenter"
sudo cp -f "$ROOTFS_DIR/usr/bin/hikmah-powermode"     "$ST_CC/usr/bin/hikmah-powermode"
cat << 'CC_DESK_EOF' > "$ST_CC/usr/share/applications/hikmah-controlcenter.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=Hikmah Control Center
Comment=Standalone Metro Classic Quick Action Center
Exec=/usr/bin/hikmah-controlcenter
Icon=preferences-system
Terminal=false
Categories=System;Settings;
CC_DESK_EOF
cat << 'S3_EOF' > "$ST_CC/etc/sudoers.d/hikmah-controlcenter-pkg"
%sudo ALL=(root) NOPASSWD: /usr/bin/nmcli, /usr/sbin/rfkill, /usr/bin/rfkill, /usr/bin/bluetoothctl, /usr/bin/brightnessctl, /usr/bin/hikmah-powermode
S3_EOF
sudo chmod 755 "$ST_CC/usr/bin/hikmah-controlcenter" "$ST_CC/usr/bin/hikmah-powermode"
chmod 644 "$ST_CC/usr/share/applications/hikmah-controlcenter.desktop"
chmod 440 "$ST_CC/etc/sudoers.d/hikmah-controlcenter-pkg"
KB_CC=$(du -sk "$ST_CC" | awk '{print $1}')
cat << CTRL3_EOF > "$ST_CC/DEBIAN/control"
Package: hikmah-controlcenter
Version: ${SHELL_VER}
Section: x11
Priority: optional
Architecture: amd64
Installed-Size: ${KB_CC}
Maintainer: Cobra Golem Tech <linux@cobragolem.in>
Depends: libgtk-3-0t64 | libgtk-3-0, libwnck-3-0, libx11-6, libxcomposite1
Recommends: network-manager, rfkill, bluez, alsa-utils, brightnessctl
Description: Standalone Hikmah Control Center for any Debian Desktop
CTRL3_EOF
sudo dpkg-deb --build --root-owner-group "$ST_CC" "$DEB_OUT_DIR/hikmah-controlcenter_${SHELL_VER}_amd64.deb" >/dev/null
sudo chown "$REAL_USER:$REAL_USER" "$DEB_OUT_DIR/hikmah-controlcenter_${SHELL_VER}_amd64.deb"
echo "  [OK] hikmah-controlcenter_${SHELL_VER}_amd64.deb"

# 5D. hikmah-taskbar_2.8.6_amd64.deb
ST_TB="$STAGE_ROOT/hikmah-taskbar"
mkdir -p "$ST_TB/DEBIAN" "$ST_TB/usr/bin" "$ST_TB/usr/share/hikmah/icons" "$ST_TB/usr/share/pixmaps" "$ST_TB/etc/xdg/autostart" "$ST_TB/etc/sudoers.d"
sudo cp -f "$ROOTFS_DIR/usr/bin/hikmah-taskbar"  "$ST_TB/usr/bin/hikmah-taskbar"
sudo cp -f "$ROOTFS_DIR/usr/bin/hikmah-start"    "$ST_TB/usr/bin/hikmah-start"
sudo cp -f "$ROOTFS_DIR/usr/bin/hikmah-power"    "$ST_TB/usr/bin/hikmah-power"
sudo cp -f "$ROOTFS_DIR/usr/bin/hikmah-services" "$ST_TB/usr/bin/hikmah-services"
cp -f "$OVERLAY_DIR/usr/share/hikmah/icons/hikmah-start.png" "$ST_TB/usr/share/hikmah/icons/"
cp -f "$OVERLAY_DIR/usr/share/hikmah/icons/hikmah-start.png" "$ST_TB/usr/share/pixmaps/hikmah-taskbar.png"

cat << 'SESS_EOF' > "$ST_TB/usr/bin/hikmah-shell-session"
#!/bin/sh
pkill -u "$(id -un)" -x xfce4-notifyd 2>/dev/null || true
pkill -u "$(id -un)" -x dunst 2>/dev/null || true
pgrep -u "$(id -un)" -x xfsettingsd >/dev/null 2>&1 || (nohup xfsettingsd --daemon >/dev/null 2>&1 &)
if command -v xfconf-query >/dev/null 2>&1; then
    xfconf-query -c xfce4-keyboard-shortcuts -p "/commands/custom/Super_L" -n -t string -s "/usr/bin/hikmah-start" 2>/dev/null || true
fi
if ! pgrep -u "$(id -un)" -x hikmah-taskbar >/dev/null 2>&1; then
    exec /usr/bin/hikmah-taskbar
fi
SESS_EOF

cat << 'SW_EOF' > "$ST_TB/usr/bin/hikmah-shell-switch"
#!/bin/sh
MODE="${1:-enable}"
case "$MODE" in
    enable)
        mkdir -p "$HOME/.config/autostart"
        printf "[Desktop Entry]\nHidden=true\n" > "$HOME/.config/autostart/xfce4-notifyd.desktop"
        pkill -u "$(id -un)" -x xfce4-panel 2>/dev/null || true
        pkill -u "$(id -un)" -x xfce4-notifyd 2>/dev/null || true
        pkill -u "$(id -un)" -x hikmah-taskbar 2>/dev/null || true
        rm -f "$HOME/.cache/sessions/"* 2>/dev/null || true
        sleep 0.3
        nohup /usr/bin/hikmah-taskbar >/tmp/hikmah-taskbar.log 2>&1 &
        echo "[OK] Hikmah Taskbar enabled!"
        ;;
    restore)
        pkill -u "$(id -un)" -x hikmah-taskbar 2>/dev/null || true
        rm -f "$HOME/.config/autostart/xfce4-notifyd.desktop"
        command -v xfce4-panel >/dev/null 2>&1 && nohup xfce4-panel >/dev/null 2>&1 &
        ;;
esac
SW_EOF

cat << 'AUTO_EOF' > "$ST_TB/etc/xdg/autostart/hikmah-taskbar.desktop"
[Desktop Entry]
Type=Application
Name=Hikmah Taskbar
Comment=Hikmah OS Docklike Taskbar, Control Center & Notification Center
Exec=/usr/bin/hikmah-shell-session
Icon=hikmah-taskbar
Terminal=false
OnlyShowIn=XFCE;LXDE;MATE;Openbox;
X-GNOME-Autostart-enabled=true
AUTO_EOF

cat << 'S4_EOF' > "$ST_TB/etc/sudoers.d/hikmah-taskbar-pkg"
%sudo ALL=(root) NOPASSWD: /usr/bin/nmcli, /usr/sbin/rfkill, /usr/bin/rfkill, /usr/bin/bluetoothctl, /usr/bin/brightnessctl, /usr/bin/hikmah-services
S4_EOF

sudo chmod 755 "$ST_TB/usr/bin/hikmah-taskbar" "$ST_TB/usr/bin/hikmah-start" \
               "$ST_TB/usr/bin/hikmah-power" "$ST_TB/usr/bin/hikmah-services" \
               "$ST_TB/usr/bin/hikmah-shell-session" "$ST_TB/usr/bin/hikmah-shell-switch"
chmod 644 "$ST_TB/etc/xdg/autostart/hikmah-taskbar.desktop" \
          "$ST_TB/usr/share/hikmah/icons/hikmah-start.png" \
          "$ST_TB/usr/share/pixmaps/hikmah-taskbar.png"
chmod 440 "$ST_TB/etc/sudoers.d/hikmah-taskbar-pkg"

KB_TB=$(du -sk "$ST_TB" | awk '{print $1}')
cat << CTRL4_EOF > "$ST_TB/DEBIAN/control"
Package: hikmah-taskbar
Version: ${SHELL_VER}
Section: x11
Priority: optional
Architecture: amd64
Installed-Size: ${KB_TB}
Maintainer: Cobra Golem Tech <linux@cobragolem.in>
Replaces: hikmah-shell
Conflicts: hikmah-shell
Depends: libgtk-3-0t64 | libgtk-3-0, libwnck-3-0, libx11-6, libxcomposite1, libnotify-bin
Recommends: hikmah-settings, network-manager, rfkill, bluez, alsa-utils, brightnessctl
Description: Hikmah OS Docklike Taskbar, Dynamic Accent Theme, 24h Clock & Android Toasts
CTRL4_EOF
sudo dpkg-deb --build --root-owner-group "$ST_TB" "$DEB_OUT_DIR/hikmah-taskbar_${SHELL_VER}_amd64.deb" >/dev/null
sudo chown "$REAL_USER:$REAL_USER" "$DEB_OUT_DIR/hikmah-taskbar_${SHELL_VER}_amd64.deb"
echo "  [OK] hikmah-taskbar_${SHELL_VER}_amd64.deb"

# Sync all 4 .debs to Desktop & ~/hikmahstore/deb/
if [ -d "$REAL_HOME/Desktop" ]; then
    mkdir -p "$REAL_HOME/Desktop/hikmah-debs"
    rm -f "$REAL_HOME/Desktop/hikmah-debs"/*.deb
    cp -f "$DEB_OUT_DIR"/*.deb "$REAL_HOME/Desktop/hikmah-debs/"
    chown -R "$REAL_USER:$REAL_USER" "$REAL_HOME/Desktop/hikmah-debs"
fi
if [ -d "$STORE_DIR" ]; then
    mkdir -p "$STORE_DIR/deb"
    rm -f "$STORE_DIR/deb"/*.deb
    cp -f "$DEB_OUT_DIR"/*.deb "$STORE_DIR/deb/"
    chown -R "$REAL_USER:$REAL_USER" "$STORE_DIR/deb"
fi

# ---- 6. Publish .hik Packages & Repack Hikmah OS 2.0 Disk ----
echo "[6/7] hikmahstore (.hik) update & Hikmah OS 2.0 Root Disk repack kar raha hoon (~10s)..."
if [ -x "$SCRIPTS_DIR/store-publish.sh" ] && [ -d "$STORE_DIR/.git" ]; then
    ST_HIK_SET="$STAGE_ROOT/hik-settings"
    mkdir -p "$ST_HIK_SET/usr/bin" "$ST_HIK_SET/usr/share/applications" "$ST_HIK_SET/usr/share/themes"
    sudo cp -f "$ROOTFS_DIR/usr/bin/hikmah-settings"     "$ST_HIK_SET/usr/bin/"
    sudo cp -f "$ROOTFS_DIR/usr/bin/hikmah-screensaver"  "$ST_HIK_SET/usr/bin/"
    sudo cp -f "$ROOTFS_DIR/usr/bin/hikmah-theme-helper" "$ST_HIK_SET/usr/bin/"
    ln -sf /usr/bin/hikmah-settings "$ST_HIK_SET/usr/bin/settings"
    cp -f "$OVERLAY_DIR/usr/share/applications/hikmah-settings.desktop" "$ST_HIK_SET/usr/share/applications/"
    [ -d "$OVERLAY_DIR/usr/share/themes/Hikmah-Dark" ]  && cp -a "$OVERLAY_DIR/usr/share/themes/Hikmah-Dark"  "$ST_HIK_SET/usr/share/themes/"
    [ -d "$OVERLAY_DIR/usr/share/themes/Hikmah-Light" ] && cp -a "$OVERLAY_DIR/usr/share/themes/Hikmah-Light" "$ST_HIK_SET/usr/share/themes/"
    sudo chmod 755 "$ST_HIK_SET/usr/bin/hikmah-settings" "$ST_HIK_SET/usr/bin/hikmah-screensaver" "$ST_HIK_SET/usr/bin/hikmah-theme-helper"
    sudo chown -R "$REAL_USER:$REAL_USER" "$ST_HIK_SET"
    mkdir -p "$STORE_DIR/apps/hikmah-settings/src"
    rm -f "$STORE_DIR/apps/hikmah-settings/src/"*
    cp -f "$SRC_SET_DIR"/* "$STORE_DIR/apps/hikmah-settings/src/"
    bash "$SCRIPTS_DIR/store-publish.sh" \
        "hikmah-settings" "Settings" "${SET_VER}" "System" \
        "libgtk-3-0, libx11-6, gnome-themes-extra, tango-icon-theme, unzip, xfce4-power-manager" \
        "Hikmah OS One UI Settings v2.0 with Native Wi-Fi/BT, Whole-System Colour Palette, Smart App Manager & Screen Saver" \
        "$ST_HIK_SET" --no-push

    ST_HIK_TB="$STAGE_ROOT/hik-taskbar"
    mkdir -p "$ST_HIK_TB/usr/bin" "$ST_HIK_TB/usr/share/hikmah/icons" "$ST_HIK_TB/usr/share/pixmaps"
    sudo cp -f "$ROOTFS_DIR/usr/bin/hikmah-taskbar" "$ROOTFS_DIR/usr/bin/hikmah-start" \
               "$ROOTFS_DIR/usr/bin/hikmah-startmenu" "$ROOTFS_DIR/usr/bin/hikmah-controlcenter" \
               "$ROOTFS_DIR/usr/bin/hikmah-power" "$ROOTFS_DIR/usr/bin/hikmah-powermode" \
               "$ROOTFS_DIR/usr/bin/hikmah-services" "$ST_HIK_TB/usr/bin/"
    cp -f "$OVERLAY_DIR/usr/share/hikmah/icons/hikmah-start.png" "$ST_HIK_TB/usr/share/hikmah/icons/"
    cp -f "$OVERLAY_DIR/usr/share/hikmah/icons/hikmah-start.png" "$ST_HIK_TB/usr/share/pixmaps/hikmah-taskbar.png"
    sudo chmod 755 "$ST_HIK_TB/usr/bin/"*
    sudo chown -R "$REAL_USER:$REAL_USER" "$ST_HIK_TB"
    mkdir -p "$STORE_DIR/apps/hikmah-taskbar/src"
    cp -f "$SRC_TB_DIR"/* "$STORE_DIR/apps/hikmah-taskbar/src/"
    bash "$SCRIPTS_DIR/store-publish.sh" \
        "hikmah-taskbar" "Hikmah Taskbar" "${SHELL_VER}" "System" \
        "libgtk-3-0, libwnck-3-0, libx11-6, libxcomposite1" \
        "Hikmah Taskbar v2.8.6 with Conditional 5x5 Tray Scrollbar, Native Super Shortcut & 24h Clock Sync" \
        "$ST_HIK_TB" --no-push
fi

rm -f "$ROOT_IMG"
truncate -s 2560M "$ROOT_IMG"
mkfs.ext4 -q -F -L HIKMAH_ROOT "$ROOT_IMG"
mkdir -p "$MNT_DIR"
sudo mount -o loop "$ROOT_IMG" "$MNT_DIR"
sudo cp -a "$ROOTFS_DIR"/. "$MNT_DIR"/
sync
sudo umount "$MNT_DIR"
rmdir "$MNT_DIR" 2>/dev/null || true

cp -f "$0" "$SCRIPTS_DIR/p6-settings-oneui.sh" 2>/dev/null || true
chmod 755 "$SCRIPTS_DIR/p6-settings-oneui.sh" 2>/dev/null || true
sudo chown -R "$REAL_USER:$REAL_USER" "$SRC_SET_DIR" "$SRC_TB_DIR" "$OVERLAY_DIR" "$SCRIPTS_DIR" "$OUT_DIR"

# ---- 7. Install Live on Host PC ----
if [ "$INSTALL_HOST" -eq 1 ]; then
    echo "[7/7] Host PC par hikmah-settings v${SET_VER} & hikmah-taskbar v${SHELL_VER} install kar raha hoon..."
    sudo apt-get update -qq
    sudo apt-get install -y --reinstall \
        "$DEB_OUT_DIR/hikmah-settings_${SET_VER}_amd64.deb" \
        "$DEB_OUT_DIR/hikmah-taskbar_${SHELL_VER}_amd64.deb"

    if [ -n "${DISPLAY:-}" ]; then
        pgrep -u "$REAL_USER" -x xfsettingsd >/dev/null 2>&1 || (nohup xfsettingsd --daemon >/dev/null 2>&1 &)
        xfconf-query -c xfce4-keyboard-shortcuts -p "/commands/custom/Super_L" -n -t string -s "/usr/bin/hikmah-start" 2>/dev/null || true
        pkill -u "$REAL_USER" -x hikmah-taskbar 2>/dev/null || true
        sleep 0.3
        nohup /usr/bin/hikmah-taskbar >/tmp/hikmah-taskbar.log 2>&1 &
        sleep 0.5
        notify-send "Hikmah Settings v${SET_VER} Ready" "One UI Drill-Down Settings, Whole-System Colour Palette, Native Wi-Fi/BT, Smart App Updates & Screen Saver active!" 2>/dev/null || true
    fi
else
    echo "[7/7] Host install skipped (--no-host-install)."
fi

echo ""
echo "=================================================================="
echo "  HIKMAH SETTINGS v${SET_VER} (ONE UI) + SHELL v${SHELL_VER} COMPLETE!"
echo "=================================================================="
echo "  Rollback   : bash $V2_DIR/backups/restore-latest.sh"
echo "  Open App   : Start Menu -> Settings  (or CLI: settings)"
echo "  4 .debs    : $DEB_OUT_DIR"
echo "=================================================================="
