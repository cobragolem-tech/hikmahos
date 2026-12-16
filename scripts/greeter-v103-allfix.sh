#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
STORE_DIR="$HOME/hikmahstore"
OVERLAY_DIR="$V2_DIR/overlay"
DEB_OUT_DIR="$V2_DIR/out/debs"
SCRIPTS_DIR="$V2_DIR/scripts"
SRC_GR="$V2_DIR/src/hikmah-greeter"

NF_VER="1.0.1"
GR_VER="1.0.3"
WORK="/tmp/hikmah-v103-$$"
cleanup() { set +e; rm -rf "$WORK" /tmp/hikmah-*-inst-$$.deb 2>/dev/null || true; }
trap cleanup EXIT
mkdir -p "$WORK"

sudo -v
echo "=================================================================="
echo "  HIKMAH OS 2.0 — GREETER v${GR_VER} (INSTANT LOCK + CURSOR + UX)"
echo "                + NAUTILUS REBOOT-PROOF SCHEMA & STORE SYNC"
echo "=================================================================="

# 1. Install libpam0g-dev + x11-xserver-utils
echo "[1/6] Installing libpam0g-dev & cursor tools..."
sudo apt-get update -qq
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y libpam0g-dev x11-xserver-utils

# 2. System-wide Nautilus GSettings Schema + Reboot-Proof systemd --user services
echo "[2/6] Compiling Nautilus schema system-wide & locking reboot-proof D-Bus..."
mkdir -p \
    "$HOME/.local/share/glib-2.0/schemas" \
    "$HOME/.local/share/nautilus-python/extensions" \
    "$OVERLAY_DIR/usr/share/glib-2.0/schemas" \
    "$OVERLAY_DIR/etc/skel/.local/share/nautilus-python/extensions" \
    "$OVERLAY_DIR/etc/systemd/user" \
    "$OVERLAY_DIR/etc/xdg/autostart" \
    "$HOME/.config/systemd/user"

SCHEMA_SRC=$(find "$HOME/.local/share/glib-2.0/schemas" /usr/share/glib-2.0/schemas \
             -name "*nautilus-my-computer*.gschema.xml" 2>/dev/null | head -n 1 || true)
if [ -n "$SCHEMA_SRC" ] && [ -s "$SCHEMA_SRC" ]; then
    SNAME=$(basename "$SCHEMA_SRC")
    [ "$SCHEMA_SRC" = "$HOME/.local/share/glib-2.0/schemas/$SNAME" ] || cp -f "$SCHEMA_SRC" "$HOME/.local/share/glib-2.0/schemas/$SNAME"
    [ "$SCHEMA_SRC" = "$OVERLAY_DIR/usr/share/glib-2.0/schemas/$SNAME" ] || cp -f "$SCHEMA_SRC" "$OVERLAY_DIR/usr/share/glib-2.0/schemas/$SNAME"
    [ "$SCHEMA_SRC" = "/usr/share/glib-2.0/schemas/$SNAME" ] || sudo cp -f "$SCHEMA_SRC" "/usr/share/glib-2.0/schemas/$SNAME"
    sudo chmod 644 "/usr/share/glib-2.0/schemas/$SNAME"
    glib-compile-schemas "$HOME/.local/share/glib-2.0/schemas/"
    sudo glib-compile-schemas /usr/share/glib-2.0/schemas/
    echo "  [OK] Schema compiled: /usr/share/glib-2.0/schemas/$SNAME"
fi
[ -n "$(ls -A "$HOME/.local/share/nautilus-python/extensions" 2>/dev/null)" ] && \
    cp -a "$HOME/.local/share/nautilus-python/extensions"/. "$OVERLAY_DIR/etc/skel/.local/share/nautilus-python/extensions/"

cat << 'SD_N' > "$OVERLAY_DIR/etc/systemd/user/hikmah-nautilus.service"
[Unit]
Description=Hikmah OS Nautilus FileManager1 Service
After=dbus.service graphical-session.target
[Service]
Type=simple
PassEnvironment=DISPLAY XAUTHORITY XDG_RUNTIME_DIR
ExecStart=/usr/bin/nautilus --gapplication-service
Restart=on-failure
RestartSec=2
[Install]
WantedBy=default.target
SD_N

cat << 'SD_B' > "$OVERLAY_DIR/etc/systemd/user/hikmah-fm-bridge.service"
[Unit]
Description=Hikmah OS XFCE-to-Nautilus FileManager D-Bus Bridge
After=dbus.service graphical-session.target
[Service]
Type=simple
PassEnvironment=DISPLAY XAUTHORITY XDG_RUNTIME_DIR
ExecStartPre=-/usr/bin/pkill -x thunar
ExecStartPre=-/usr/bin/pkill -x Thunar
ExecStart=/usr/local/bin/hikmah-fm-bridge
Restart=always
RestartSec=1
[Install]
WantedBy=default.target
SD_B

cat << 'AUTO_I' > "$OVERLAY_DIR/etc/xdg/autostart/hikmah-fm-init.desktop"
[Desktop Entry]
Type=Application
Name=Hikmah FileManager Session Init
Exec=/bin/sh -c "dbus-update-activation-environment --systemd DISPLAY XAUTHORITY 2>/dev/null || true; systemctl --user import-environment DISPLAY XAUTHORITY 2>/dev/null || true; systemctl --user restart hikmah-fm-bridge.service hikmah-nautilus.service hikmah-trash-watcher.service 2>/dev/null || true"
Terminal=false
NoDisplay=true
X-GNOME-Autostart-enabled=true
AUTO_I
sudo cp -f "$OVERLAY_DIR/etc/xdg/autostart/hikmah-fm-init.desktop" /etc/xdg/autostart/

for svc in hikmah-fm-bridge.service hikmah-nautilus.service; do
    sudo cp -f "$OVERLAY_DIR/etc/systemd/user/$svc" /etc/systemd/user/
    cp -f "$OVERLAY_DIR/etc/systemd/user/$svc" "$HOME/.config/systemd/user/"
done
dbus-update-activation-environment --systemd DISPLAY XAUTHORITY 2>/dev/null || true
systemctl --user import-environment DISPLAY XAUTHORITY 2>/dev/null || true
systemctl --user daemon-reload
pkill -u "$USER" -x thunar 2>/dev/null || pkill -u "$USER" -x Thunar 2>/dev/null || true
pkill -9 -u "$USER" -x nautilus 2>/dev/null || true
sleep 0.3
systemctl --user enable --now hikmah-fm-bridge.service hikmah-nautilus.service hikmah-trash-watcher.service
systemctl --user restart hikmah-fm-bridge.service hikmah-nautilus.service
sleep 0.8

# 3. Rebuild hikmah-files v1.0.1 (bundles GSettings schema for Hikmah Store)
echo "[3/6] Packaging hikmah-files v${NF_VER}..."
NFD="$WORK/nf"
mkdir -p "$NFD/DEBIAN" "$NFD/usr/local/bin" "$NFD/usr/local/share/dbus-1/services" \
         "$NFD/etc/systemd/user" "$NFD/etc/xdg/autostart" "$NFD/usr/share/glib-2.0/schemas" \
         "$NFD/usr/share/icons/hicolor/scalable/apps" "$NFD/usr/share/hikmah/files-bundle/extensions"
cp -f /usr/local/bin/hikmah-fm-bridge /usr/local/bin/hikmah-trash-open "$NFD/usr/local/bin/"
[ -x /usr/local/bin/hikmah-trash-watcher ] && cp -f /usr/local/bin/hikmah-trash-watcher "$NFD/usr/local/bin/"
cp -f "$OVERLAY_DIR/usr/local/share/dbus-1/services/"*.service "$NFD/usr/local/share/dbus-1/services/"
cp -f "$OVERLAY_DIR/etc/systemd/user/"hikmah-*.service "$NFD/etc/systemd/user/"
cp -f "$OVERLAY_DIR/etc/xdg/autostart/hikmah-fm-init.desktop" "$NFD/etc/xdg/autostart/"
cp -f "$OVERLAY_DIR/usr/share/glib-2.0/schemas/"*.gschema.xml "$NFD/usr/share/glib-2.0/schemas/" 2>/dev/null || true
for ic in hikmah-mycomputer.svg hikmah-trash-empty.svg hikmah-trash-full.svg hikmah-trash.svg; do
    [ -f "$OVERLAY_DIR/usr/share/icons/hicolor/scalable/apps/$ic" ] && \
        cp -f "$OVERLAY_DIR/usr/share/icons/hicolor/scalable/apps/$ic" "$NFD/usr/share/icons/hicolor/scalable/apps/"
done
cp -f "$OVERLAY_DIR/usr/share/icons/hicolor/scalable/apps/hikmah-mycomputer.svg" "$NFD/usr/share/icons/hicolor/scalable/apps/hikmah-files.svg" 2>/dev/null || true
[ -n "$(ls -A "$OVERLAY_DIR/etc/skel/.local/share/nautilus-python/extensions" 2>/dev/null)" ] && \
    cp -a "$OVERLAY_DIR/etc/skel/.local/share/nautilus-python/extensions"/. "$NFD/usr/share/hikmah/files-bundle/extensions/"

KB=$(du -sk --exclude=DEBIAN "$NFD" | awk '{print $1}')
cat << CTRL_NF > "$NFD/DEBIAN/control"
Package: hikmah-files
Version: ${NF_VER}
Section: utils
Priority: optional
Architecture: amd64
Installed-Size: ${KB}
Maintainer: Cobra Golem Tech <linux@cobragolem.in>
Depends: nautilus, python3-nautilus, python3-gi, gir1.2-gtk-4.0, gir1.2-adw-1, gvfs-backends, gvfs-fuse, dconf-cli
Description: Hikmah Files (Nautilus + My Computer + GSettings Schema + Reboot-Proof Bridge)
CTRL_NF
printf '#!/bin/sh\nset -e\nglib-compile-schemas /usr/share/glib-2.0/schemas 2>/dev/null || true\ngtk-update-icon-cache -f /usr/share/icons/hicolor 2>/dev/null || true\nexit 0\n' > "$NFD/DEBIAN/postinst"
chmod 755 "$NFD/DEBIAN/postinst"

mkdir -p "$DEB_OUT_DIR" "$STORE_DIR/deb"
rm -f "$DEB_OUT_DIR"/hikmah-files_*.deb "$STORE_DIR/deb"/hikmah-files_*.deb
NF_DEB="$DEB_OUT_DIR/hikmah-files_${NF_VER}_amd64.deb"
sudo dpkg-deb --build --root-owner-group "$NFD" "$NF_DEB" >/dev/null
sudo chown "$USER:$USER" "$NF_DEB"
cp -f "$NF_DEB" "/tmp/hikmah-files-inst-$$.deb"
sudo apt-get install -y --reinstall "/tmp/hikmah-files-inst-$$.deb" >/dev/null

# 4. Patch hikmah-greeter -> v1.0.3 (Instant Zero-Flash --lock PAM, Visible Cursor, No Session Switcher, Zero Key Leak)
echo "[4/6] Patching hikmah-greeter -> v${GR_VER}..."
sed -i 's|^LDFLAGS :=.*|LDFLAGS := $(shell pkg-config --libs gtk+-3.0 liblightdm-gobject-1) -lm -lpam -lpthread|' "$SRC_GR/Makefile"

python3 - "$SRC_GR" "$GR_VER" << 'PY_GR103'
import os, re, sys

d, ver = sys.argv[1], sys.argv[2]
hp = os.path.join(d, "hikmah-greeter.h")
mp = os.path.join(d, "hg_greeter.c")

h = open(hp).read()
h = re.sub(r'#define HG_VER\s+"[^"]+"', f'#define HG_VER              "{ver}"', h, count=1)
if "bool entry_ready;" not in h:
    h = h.replace("    bool waiting_prompt;", "    bool waiting_prompt;\n    bool entry_ready;", 1)
open(hp, "w").write(h)

m = open(mp).read()

if "<security/pam_appl.h>" not in m:
    m = m.replace(
        '#include "hikmah-greeter.h"',
        '#include "hikmah-greeter.h"\n#include <pthread.h>\n#include <security/pam_appl.h>',
        1
    )

if "static bool g_lock_mode" not in m:
    m = m.replace(
        "static bool g_preview = false;",
        "static bool g_preview = false;\nstatic bool g_lock_mode = false;\n"
        "static bool g_grabbed = false;\nstatic int g_grab_tries = 0;",
        1
    )

helpers = '''
static void apply_visible_cursor(GtkWidget *w, gpointer d) {
    (void)d;
    GdkDisplay *dp = gdk_display_get_default();
    if (!dp) return;
    GdkCursor *cur = gdk_cursor_new_for_display(dp, GDK_LEFT_PTR);
    if (!cur) cur = gdk_cursor_new_from_name(dp, "left_ptr");
    if (!cur) cur = gdk_cursor_new_from_name(dp, "default");
    if (!cur) return;
    GdkWindow *rw = gdk_get_default_root_window();
    if (rw) gdk_window_set_cursor(rw, cur);
    GdkWindow *ww = gtk_widget_get_window(w);
    if (ww) gdk_window_set_cursor(ww, cur);
    g_object_unref(cur);
}

static gboolean try_grab_seat_cb(gpointer d) {
    GreeterApp *a = (GreeterApp *)d;
    if (!g_lock_mode || g_grabbed) return G_SOURCE_REMOVE;
    GdkWindow *ww = gtk_widget_get_window(a->win);
    GdkDisplay *dp = gdk_display_get_default();
    GdkSeat *seat = dp ? gdk_display_get_default_seat(dp) : NULL;
    if (!ww || !seat) return G_SOURCE_CONTINUE;
    GdkCursor *cur = gdk_cursor_new_for_display(dp, GDK_LEFT_PTR);
    GdkGrabStatus st = gdk_seat_grab(seat, ww, GDK_SEAT_CAPABILITY_ALL, TRUE, cur, NULL, NULL, NULL);
    if (cur) g_object_unref(cur);
    if (st == GDK_GRAB_SUCCESS) {
        g_grabbed = true;
        gdk_window_focus(ww, GDK_CURRENT_TIME);
        apply_visible_cursor(a->win, NULL);
        return G_SOURCE_REMOVE;
    }
    return (++g_grab_tries > 40) ? G_SOURCE_REMOVE : G_SOURCE_CONTINUE;
}

static gboolean on_win_mapped(GtkWidget *w, GdkEvent *ev, gpointer d) {
    (void)ev;
    apply_visible_cursor(w, NULL);
    if (g_lock_mode && !g_grabbed) { g_grab_tries = 0; g_timeout_add(40, try_grab_seat_cb, d); }
    return FALSE;
}

static void release_lock_grab(void) {
    if (!g_grabbed) return;
    GdkDisplay *dp = gdk_display_get_default();
    GdkSeat *seat = dp ? gdk_display_get_default_seat(dp) : NULL;
    if (seat) gdk_seat_ungrab(seat);
    g_grabbed = false;
}

typedef struct { GreeterApp *app; char user[64]; char pass[256]; bool ok; } PamJob;
static void fail_pw(GreeterApp *a, const char *msg);

static int pam_conv_fn(int n, const struct pam_message **msg, struct pam_response **resp, void *ud) {
    if (n <= 0 || !ud) return PAM_CONV_ERR;
    struct pam_response *r = calloc((size_t)n, sizeof(struct pam_response));
    if (!r) return PAM_BUF_ERR;
    for (int i = 0; i < n; i++) {
        if (msg[i]->msg_style == PAM_PROMPT_ECHO_OFF || msg[i]->msg_style == PAM_PROMPT_ECHO_ON)
            r[i].resp = strdup((const char *)ud);
    }
    *resp = r;
    return PAM_SUCCESS;
}

static gboolean on_pam_done_idle(gpointer d) {
    PamJob *j = (PamJob *)d; GreeterApp *a = j->app; bool ok = j->ok;
    memset(j->pass, 0, sizeof(j->pass)); free(j);
    if (ok) {
        gtk_spinner_stop(GTK_SPINNER(a->spinner)); gtk_widget_hide(a->spinner);
        gtk_label_set_text(GTK_LABEL(a->lbl_error), "");
        if (a->osk_visible) { a->osk_visible = false; gtk_widget_hide(a->osk_box); }
        a->unlocking = true; a->unlock_fade = 0.0;
    } else fail_pw(a, "Incorrect password. Please try again.");
    return G_SOURCE_REMOVE;
}

static void *pam_thread_fn(void *arg) {
    PamJob *j = (PamJob *)arg;
    struct pam_conv conv = { pam_conv_fn, j->pass };
    pam_handle_t *pamh = NULL;
    const char *svc = (access("/etc/pam.d/hikmah-lock", R_OK) == 0) ? "hikmah-lock" : "login";
    int rc = pam_start(svc, j->user, &conv, &pamh);
    if (rc == PAM_SUCCESS) {
        rc = pam_authenticate(pamh, 0);
        if (rc == PAM_SUCCESS) pam_acct_mgmt(pamh, 0);
        pam_end(pamh, rc);
    }
    j->ok = (rc == PAM_SUCCESS);
    memset(j->pass, 0, sizeof(j->pass));
    g_idle_add(on_pam_done_idle, j);
    return NULL;
}
'''
if "apply_visible_cursor" not in m:
    m = m.replace("static void start_session(GreeterApp *a) {", helpers + "\nstatic void start_session(GreeterApp *a) {", 1)

old_ss = '''static void start_session(GreeterApp *a) {
    if (g_preview) { gtk_main_quit(); return; }
    const char *sk = (a->sess_cnt > 0 && a->cur_sess < a->sess_cnt)
        ? a->sessions[a->cur_sess].key
        : (a->user_cnt > 0 && a->users[a->cur_user].session_key[0]
           ? a->users[a->cur_user].session_key : NULL);'''
new_ss = '''static void start_session(GreeterApp *a) {
    if (g_preview || g_lock_mode) { release_lock_grab(); gtk_main_quit(); return; }
    const char *sk = "xfce";
    bool has_xfce = false;
    for (int i = 0; i < a->sess_cnt; i++) {
        if (strcasecmp(a->sessions[i].key, "xfce") == 0) { has_xfce = true; break; }
    }
    if (!has_xfce) {
        const char *def = lightdm_greeter_get_default_session_hint(a->greeter);
        sk = (def && def[0]) ? def : ((a->sess_cnt > 0) ? a->sessions[0].key : NULL);
    }'''
if old_ss in m:
    m = m.replace(old_ss, new_ss, 1)

old_anim = '''    if (!a->unlocking) {
        if (a->curtain_prog > 0.16) {
            if (!gtk_widget_get_visible(a->auth_box)) gtk_widget_show(a->auth_box);
            gtk_widget_set_opacity(a->auth_box, fmin(1.0, (a->curtain_prog - 0.16) / 0.68));
            if (a->btn_back) gtk_widget_show(a->btn_back);
        } else {
            if (gtk_widget_get_visible(a->auth_box)) gtk_widget_hide(a->auth_box);
            if (a->btn_back) gtk_widget_hide(a->btn_back);
        }
    }'''
new_anim = '''    if (!a->unlocking) {
        if (a->curtain_prog > 0.16) {
            if (!gtk_widget_get_visible(a->auth_box)) gtk_widget_show(a->auth_box);
            gtk_widget_set_opacity(a->auth_box, fmin(1.0, (a->curtain_prog - 0.16) / 0.68));
            if (a->btn_back) gtk_widget_show(a->btn_back);
            if (a->curtain_target > 0.5 && a->curtain_prog >= 0.90 && !a->entry_ready && !a->auth_busy) {
                a->entry_ready = true;
                gtk_widget_set_sensitive(a->pass_entry, TRUE);
                gtk_widget_set_can_focus(a->pass_entry, TRUE);
                gtk_widget_grab_focus(a->pass_entry);
                update_caps(a);
            }
        } else {
            if (gtk_widget_get_visible(a->auth_box)) gtk_widget_hide(a->auth_box);
            if (a->btn_back) gtk_widget_hide(a->btn_back);
            if (a->entry_ready) {
                a->entry_ready = false;
                gtk_widget_set_can_focus(a->pass_entry, FALSE);
                gtk_widget_set_sensitive(a->pass_entry, FALSE);
                gtk_window_set_focus(GTK_WINDOW(a->win), NULL);
            }
        }
    }'''
if old_anim in m:
    m = m.replace(old_anim, new_anim, 1)

m = m.replace(
    '    gtk_widget_show(a->auth_box);\n    gtk_widget_grab_focus(a->pass_entry);\n    update_caps(a);',
    '    gtk_widget_show(a->auth_box);\n    update_caps(a);',
    1
)
if "a->entry_ready = false;" not in m.split("static void close_signin")[1][:300]:
    m = m.replace(
        'static void close_signin(GreeterApp *a) {\n    if (a->auth_busy || a->unlocking) return;\n    a->curtain_target = 0.0;',
        'static void close_signin(GreeterApp *a) {\n    if (a->auth_busy || a->unlocking) return;\n    a->curtain_target = 0.0;\n'
        '    a->entry_ready = false;\n    gtk_widget_set_can_focus(a->pass_entry, FALSE);\n'
        '    gtk_widget_set_sensitive(a->pass_entry, FALSE);\n    gtk_window_set_focus(GTK_WINDOW(a->win), NULL);',
        1
    )

old_press = '''static gboolean on_press(GtkWidget *w, GdkEventButton *ev, gpointer d) {
    (void)w; GreeterApp *a = (GreeterApp *)d;
    if (a->unlocking || ev->button != 1) return FALSE;
    a->last_activity = time(NULL);
    if (a->curtain_prog < 0.85) {
        a->dragging = true;
        a->drag_start_y = ev->y;
        a->drag_start_prog = a->curtain_prog;
        return TRUE;
    }
    return FALSE;
}'''
new_press = '''static gboolean on_press(GtkWidget *w, GdkEventButton *ev, gpointer d) {
    (void)w; GreeterApp *a = (GreeterApp *)d;
    if (a->unlocking || ev->button != 1) return FALSE;
    a->last_activity = time(NULL);
    if (a->curtain_prog < 0.85) {
        a->dragging = true;
        a->drag_start_y = ev->y;
        a->drag_start_prog = a->curtain_prog;
        return TRUE;
    }
    gtk_window_set_focus(GTK_WINDOW(a->win), NULL);
    return TRUE;
}
static gboolean on_scroll(GtkWidget *w, GdkEventScroll *ev, gpointer d) {
    (void)w; GreeterApp *a = (GreeterApp *)d;
    if (a->unlocking) return FALSE;
    a->last_activity = time(NULL);
    if (a->curtain_target < 0.5 &&
        (ev->direction == GDK_SCROLL_UP || ev->direction == GDK_SCROLL_SMOOTH)) {
        open_signin(a); return TRUE;
    }
    return FALSE;
}'''
if "on_scroll(" not in m and old_press in m:
    m = m.replace(old_press, new_press, 1)

old_key = '''    if (a->curtain_target < 0.5) {
        open_signin(a);
        guint32 uc = gdk_keyval_to_unicode(ev->keyval);
        if (uc >= 32 && uc < 127 && !(ev->state & (GDK_CONTROL_MASK | GDK_MOD1_MASK))) {
            char ch[2] = { (char)uc, '\\0' }; gint pos = -1;
            gtk_editable_insert_text(GTK_EDITABLE(a->pass_entry), ch, 1, &pos);
            gtk_editable_set_position(GTK_EDITABLE(a->pass_entry), -1);
            return TRUE;
        }
        if (ev->keyval == GDK_KEY_space || ev->keyval == GDK_KEY_Return ||
            ev->keyval == GDK_KEY_KP_Enter) return TRUE;
    }'''
new_key = '''    if (a->curtain_target < 0.5 || !a->entry_ready) {
        if (a->curtain_target < 0.5) open_signin(a);
        return TRUE;
    }'''
if old_key in m:
    m = m.replace(old_key, new_key, 1)

m = m.replace("if (!g_preview && a->greeter && a->user_cnt > 0)", "if (!g_preview && !g_lock_mode && a->greeter && a->user_cnt > 0)")
m = m.replace("if (!g_preview && a->greeter) {", "if (!g_preview && !g_lock_mode && a->greeter) {")

if "if (g_lock_mode) {\n        PamJob *j" not in m:
    m = m.replace(
        '    snprintf(g_pend_pw, sizeof(g_pend_pw), "%s", pw);',
        '    if (g_lock_mode) {\n'
        '        PamJob *j = calloc(1, sizeof(PamJob));\n'
        '        if (!j) { fail_pw(a, "Memory error"); return; }\n'
        '        j->app = a;\n'
        '        snprintf(j->user, sizeof(j->user), "%s", a->user_cnt > 0 ? a->users[a->cur_user].username : "root");\n'
        '        snprintf(j->pass, sizeof(j->pass), "%s", pw);\n'
        '        pthread_t th;\n'
        '        if (pthread_create(&th, NULL, pam_thread_fn, j) == 0) pthread_detach(th);\n'
        '        else { free(j); fail_pw(a, "Auth error"); }\n'
        '        return;\n'
        '    }\n'
        '    snprintf(g_pend_pw, sizeof(g_pend_pw), "%s", pw);',
        1
    )

if "systemctl poweroff" not in m:
    m = m.replace(
        '    if (!strcmp(ac, "sleep")) lightdm_suspend(NULL);',
        '    if (g_lock_mode) {\n'
        '        if (!strcmp(ac, "sleep")) (void)system("systemctl suspend >/dev/null 2>&1 &");\n'
        '        else if (!strcmp(ac, "restart")) (void)system("systemctl reboot >/dev/null 2>&1 &");\n'
        '        else if (!strcmp(ac, "shutdown")) (void)system("systemctl poweroff >/dev/null 2>&1 &");\n'
        '        return;\n'
        '    }\n'
        '    if (!strcmp(ac, "sleep")) lightdm_suspend(NULL);',
        1
    )

m = m.replace(
    '    for (int i = 1; i < argc; i++) if (!strcmp(argv[i], "--preview")) g_preview = true;\n    gtk_init(&argc, &argv);',
    '    for (int i = 1; i < argc; i++) {\n'
    '        if (!strcmp(argv[i], "--preview")) g_preview = true;\n'
    '        else if (!strcmp(argv[i], "--lock")) g_lock_mode = true;\n'
    '    }\n'
    '    setenv("XCURSOR_SIZE", "24", 0);\n'
    '    if (!g_preview && !g_lock_mode) (void)system("xsetroot -cursor_name left_ptr >/dev/null 2>&1 || true");\n'
    '    gtk_init(&argc, &argv);',
    1
)
m = m.replace("    if (!g_preview) {\n        app.greeter = lightdm_greeter_new();",
              "    if (!g_preview && !g_lock_mode) {\n        app.greeter = lightdm_greeter_new();", 1)
m = m.replace("hg_load_users_and_sessions(&app, g_preview);",
              "hg_load_users_and_sessions(&app, g_preview || g_lock_mode);", 1)
m = m.replace("app.win = gtk_window_new(GTK_WINDOW_TOPLEVEL);",
              "app.win = gtk_window_new(g_lock_mode ? GTK_WINDOW_POPUP : GTK_WINDOW_TOPLEVEL);", 1)
m = m.replace("        gtk_window_fullscreen(GTK_WINDOW(app.win));",
              "        gtk_window_set_keep_above(GTK_WINDOW(app.win), TRUE);\n"
              "        if (!g_lock_mode) gtk_window_fullscreen(GTK_WINDOW(app.win));", 1)

if 'G_CALLBACK(on_win_mapped)' not in m:
    m = m.replace(
        '    g_signal_connect(app.win, "destroy", G_CALLBACK(gtk_main_quit), NULL);',
        '    g_signal_connect(app.win, "destroy", G_CALLBACK(gtk_main_quit), NULL);\n'
        '    g_signal_connect(app.win, "realize", G_CALLBACK(apply_visible_cursor), NULL);\n'
        '    g_signal_connect(app.win, "map-event", G_CALLBACK(on_win_mapped), &app);',
        1
    )
    m = m.replace(
        'GDK_BUTTON_PRESS_MASK | GDK_BUTTON_RELEASE_MASK | GDK_POINTER_MOTION_MASK);',
        'GDK_BUTTON_PRESS_MASK | GDK_BUTTON_RELEASE_MASK | GDK_POINTER_MOTION_MASK | GDK_SCROLL_MASK | GDK_SMOOTH_SCROLL_MASK);',
        1
    )
    m = m.replace(
        '    g_signal_connect(app.bg_canvas, "button-release-event", G_CALLBACK(on_release), &app);',
        '    g_signal_connect(app.bg_canvas, "button-release-event", G_CALLBACK(on_release), &app);\n'
        '    g_signal_connect(app.bg_canvas, "scroll-event", G_CALLBACK(on_scroll), &app);\n'
        '    g_signal_connect(app.bg_canvas, "realize", G_CALLBACK(apply_visible_cursor), NULL);',
        1
    )

if 'gtk_widget_set_can_focus(app.pass_entry, FALSE);' not in m:
    m = m.replace(
        '    gtk_widget_hide(app.lbl_caps); gtk_widget_hide(app.btn_back);',
        '    gtk_widget_hide(app.lbl_caps); gtk_widget_hide(app.btn_back);\n'
        '    gtk_widget_set_can_focus(app.pass_entry, FALSE);\n'
        '    gtk_widget_set_sensitive(app.pass_entry, FALSE);\n'
        '    gtk_window_set_focus(GTK_WINDOW(app.win), NULL);\n'
        '    apply_visible_cursor(app.win, NULL);',
        1
    )
m = m.replace("    gtk_main();\n    return 0;", "    gtk_main();\n    release_lock_grab();\n    return 0;", 1)

sb = re.search(r'\n    if \(app\.sess_cnt > 1\) \{.*?\n    \}\n', m, re.S)
if sb:
    m = m[:sb.start()] + "\n    /* Session switcher removed */\n" + m[sb.end():]
m = re.sub(r'static void on_spick\(GtkButton \*b, gpointer d\) \{.*?\n\}\n', '', m, flags=re.S)

open(mp, "w").write(m)
print("[OK] Patched hikmah-greeter -> v" + ver)
PY_GR103

# PAM rule + Instant Zero-Flash hikmah-lock script
mkdir -p "$OVERLAY_DIR/etc/pam.d" "$OVERLAY_DIR/usr/local/bin"
printf '#%%PAM-1.0\n@include common-auth\n' > "$OVERLAY_DIR/etc/pam.d/hikmah-lock"
sudo cp -f "$OVERLAY_DIR/etc/pam.d/hikmah-lock" /etc/pam.d/hikmah-lock
sudo chmod 644 /etc/pam.d/hikmah-lock

cat << 'LOCK_EOF' > "$OVERLAY_DIR/usr/local/bin/hikmah-lock"
#!/bin/sh
pgrep -u "$(id -u)" -f "hikmah-greeter --lock" >/dev/null 2>&1 && exit 0
WP=$(xfconf-query -c xfce4-desktop -l 2>/dev/null | grep -E 'last-image$' | head -n 1 | xargs -r xfconf-query -c xfce4-desktop -p 2>/dev/null || true)
if [ -n "$WP" ] && [ -r "$WP" ] && [ -d /var/cache/hikmah-greeter ]; then
    cp -f "$WP" /var/cache/hikmah-greeter/current-wallpaper.tmp 2>/dev/null && \
    chmod 644 /var/cache/hikmah-greeter/current-wallpaper.tmp 2>/dev/null && \
    mv -f /var/cache/hikmah-greeter/current-wallpaper.tmp /var/cache/hikmah-greeter/current-wallpaper 2>/dev/null || true
fi
exec /usr/sbin/hikmah-greeter --lock
LOCK_EOF
chmod 755 "$OVERLAY_DIR/usr/local/bin/hikmah-lock"
sudo cp -f "$OVERLAY_DIR/usr/local/bin/hikmah-lock" /usr/local/bin/hikmah-lock

# 5. Compile, Package & Install hikmah-greeter v1.0.3
echo "[5/6] Compiling & installing hikmah-greeter v${GR_VER}..."
make -C "$SRC_GR" clean >/dev/null && make -C "$SRC_GR"

GRD="$WORK/gr"
mkdir -p "$GRD/DEBIAN" "$GRD/usr/sbin" "$GRD/usr/bin" "$GRD/usr/local/bin" \
         "$GRD/usr/share/xgreeters" "$GRD/usr/share/hikmah/wallpapers" \
         "$GRD/etc/pam.d" "$GRD/var/cache/hikmah-greeter"
cp -f "$SRC_GR/hikmah-greeter" "$GRD/usr/sbin/hikmah-greeter"
ln -sf /usr/sbin/hikmah-greeter "$GRD/usr/bin/hikmah-greeter"
cp -f "$OVERLAY_DIR/usr/local/bin/hikmah-lock" "$GRD/usr/local/bin/hikmah-lock"
cp -f "$OVERLAY_DIR/etc/pam.d/hikmah-lock" "$GRD/etc/pam.d/hikmah-lock"
cp -f "$OVERLAY_DIR/usr/share/xgreeters/hikmah-greeter.desktop" "$GRD/usr/share/xgreeters/"
cp -f "$OVERLAY_DIR/usr/share/hikmah/wallpapers/hikmah-lock-default.svg" "$GRD/usr/share/hikmah/wallpapers/"
chmod 755 "$GRD/usr/sbin/hikmah-greeter" "$GRD/usr/local/bin/hikmah-lock"
chmod 644 "$GRD/etc/pam.d/hikmah-lock" "$GRD/usr/share/xgreeters/hikmah-greeter.desktop" \
          "$GRD/usr/share/hikmah/wallpapers/hikmah-lock-default.svg"
chmod 1777 "$GRD/var/cache/hikmah-greeter"

KB=$(du -sk --exclude=DEBIAN "$GRD" | awk '{print $1}')
cat << CTRL_GR > "$GRD/DEBIAN/control"
Package: hikmah-greeter
Version: ${GR_VER}
Section: x11
Priority: optional
Architecture: amd64
Installed-Size: ${KB}
Maintainer: Cobra Golem Tech <linux@cobragolem.in>
Depends: libgtk-3-0t64 | libgtk-3-0, liblightdm-gobject-1-0, libpam0g, lightdm, x11-xserver-utils
Description: Hikmah OS 2.0 Lock & Login Screen (v${GR_VER}) - Instant Zero-Flash Lock, Visible Cursor, Forced Session & Zero Key Leak
CTRL_GR

rm -f "$DEB_OUT_DIR"/hikmah-greeter_*.deb "$STORE_DIR/deb"/hikmah-greeter_*.deb
GR_DEB="$DEB_OUT_DIR/hikmah-greeter_${GR_VER}_amd64.deb"
sudo dpkg-deb --build --root-owner-group "$GRD" "$GR_DEB" >/dev/null
sudo chown "$USER:$USER" "$GR_DEB"
cp -f "$GR_DEB" "/tmp/hikmah-greeter-inst-$$.deb"
sudo apt-get install -y --reinstall "/tmp/hikmah-greeter-inst-$$.deb" >/dev/null

# Stop light-locker so Super+L never triggers VT-switch black screen + underscore
pkill -u "$USER" -x light-locker 2>/dev/null || true
sudo rm -f /etc/xdg/autostart/hikmah-light-locker.desktop "$OVERLAY_DIR/etc/xdg/autostart/hikmah-light-locker.desktop" 2>/dev/null || true

# 6. Publish to Hikmah Store & Selective GitHub Sync
echo "[6/6] Publishing & syncing v${GR_VER} + hikmah-files v${NF_VER} to GitHub..."
if [ -d "$STORE_DIR" ]; then
    mkdir -p "$STORE_DIR/deb" "$STORE_DIR/apps/hikmah-greeter/src" "$STORE_DIR/apps/hikmah-files/src"
    cp -f "$NF_DEB" "$GR_DEB" "$STORE_DIR/deb/"
    cp -f "$SRC_GR/Makefile" "$SRC_GR/hikmah-greeter.h" "$SRC_GR/hg_gfx.c" "$SRC_GR/hg_osk.c" "$SRC_GR/hg_greeter.c" \
          "$STORE_DIR/apps/hikmah-greeter/src/"
    if [ -x "$SCRIPTS_DIR/store-publish.sh" ]; then
        ST_NF="$WORK/h_nf"; ST_GR="$WORK/h_gr"
        mkdir -p "$ST_NF/usr/local/bin" "$ST_NF/usr/share/glib-2.0/schemas"
        cp -f "$NFD/usr/local/bin/"* "$ST_NF/usr/local/bin/"
        cp -f "$NFD/usr/share/glib-2.0/schemas/"* "$ST_NF/usr/share/glib-2.0/schemas/" 2>/dev/null || true
        bash "$SCRIPTS_DIR/store-publish.sh" "hikmah-files" "Hikmah Files (Nautilus)" "${NF_VER}" "Utilities" \
            "nautilus, python3-nautilus, python3-gi, gir1.2-gtk-4.0, gir1.2-adw-1, gvfs-backends" \
            "GNOME Files (Nautilus) + My Computer Extension + Compiled GSettings Schema + Reboot-Proof Bridge" \
            "$ST_NF" --no-push >/dev/null

        mkdir -p "$ST_GR/usr/sbin" "$ST_GR/usr/bin" "$ST_GR/usr/local/bin" "$ST_GR/etc/pam.d" "$ST_GR/usr/share/xgreeters" "$ST_GR/usr/share/hikmah/wallpapers"
        cp -f "$SRC_GR/hikmah-greeter" "$ST_GR/usr/sbin/hikmah-greeter"
        ln -sf /usr/sbin/hikmah-greeter "$ST_GR/usr/bin/hikmah-greeter"
        cp -f "$OVERLAY_DIR/usr/local/bin/hikmah-lock" "$ST_GR/usr/local/bin/"
        cp -f "$OVERLAY_DIR/etc/pam.d/hikmah-lock" "$ST_GR/etc/pam.d/"
        cp -f "$OVERLAY_DIR/usr/share/xgreeters/hikmah-greeter.desktop" "$ST_GR/usr/share/xgreeters/"
        cp -f "$OVERLAY_DIR/usr/share/hikmah/wallpapers/hikmah-lock-default.svg" "$ST_GR/usr/share/hikmah/wallpapers/"
        bash "$SCRIPTS_DIR/store-publish.sh" "hikmah-greeter" "Hikmah Lock Screen" "${GR_VER}" "System" \
            "libgtk-3-0, liblightdm-gobject-1-0, libpam0g, x11-xserver-utils" \
            "Windows 11 Style Swipe-Up Lock & Login Screen (Zero-Flash Super+L, Visible Cursor, Forced Session & Dark OSK)" \
            "$ST_GR" --no-push >/dev/null
    fi
fi

if [ -d "$V2_DIR/.git" ]; then
    cd "$V2_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git rm -q --ignore-unmatch overlay/etc/xdg/autostart/hikmah-light-locker.desktop 2>/dev/null || true
    git add -- src/hikmah-greeter/ overlay/etc/pam.d/hikmah-lock overlay/usr/local/bin/hikmah-lock \
               overlay/usr/share/glib-2.0/schemas/ overlay/etc/systemd/user/ \
               overlay/etc/xdg/autostart/hikmah-fm-init.desktop \
               overlay/etc/skel/.local/share/nautilus-python/extensions/ \
               scripts/greeter-v103-allfix.sh 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Hikmah Greeter v${GR_VER} (Zero-Flash Super+L Lock, Visible Cursor, No Session Switcher, Zero Key Leak) + hikmah-files v${NF_VER}"
    git push -u origin main
    echo "  [OK] hikmah-v2 -> $(git log -1 --oneline)"
fi

if [ -d "$STORE_DIR/.git" ]; then
    cd "$STORE_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git rm -q --ignore-unmatch deb/hikmah-greeter_1.0.1_amd64.deb deb/hikmah-greeter_1.0.2_amd64.deb deb/hikmah-files_1.0.0_amd64.deb 2>/dev/null || true
    git add -- deb/hikmah-files_${NF_VER}_amd64.deb pool/hikmah-files_${NF_VER}_amd64.hik \
               deb/hikmah-greeter_${GR_VER}_amd64.deb pool/hikmah-greeter_${GR_VER}_amd64.hik \
               apps/hikmah-greeter/src/ apps/hikmah-files/src/ catalog.json README.md 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Hikmah Greeter v${GR_VER} & hikmah-files v${NF_VER}"
    git push -u origin main
    echo "  [OK] hikmahstore -> $(git log -1 --oneline)"
fi

echo ""
echo "=== LIVE VERIFICATION ==="
echo "  GSettings schema             : $(gsettings list-schemas | grep -i nautilus-my-computer || echo 'NOT FOUND')"
systemctl --user --no-pager is-active hikmah-fm-bridge.service hikmah-nautilus.service hikmah-trash-watcher.service | paste - - - | sed 's/^/  systemd --user services      : /'
echo "  org.xfce.FileManager         -> $(gdbus call --session --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus --method org.freedesktop.DBus.GetNameOwner org.xfce.FileManager 2>/dev/null || echo NONE)"
echo "  org.freedesktop.FileManager1 -> $(gdbus call --session --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus --method org.freedesktop.DBus.GetNameOwner org.freedesktop.FileManager1 2>/dev/null || echo NONE)"
echo "  Installed Greeter Version    : $(dpkg-query -W -f='${Version}' hikmah-greeter 2>/dev/null)"
echo "=================================================================="
echo "  DONE! Ab Super + L dabao -> Instant Zero-Flash Lock Screen!"
echo "=================================================================="
