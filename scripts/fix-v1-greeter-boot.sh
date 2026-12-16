#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
STORE_DIR="$HOME/hikmahstore"
OVERLAY_DIR="$V2_DIR/overlay"
DEB_OUT_DIR="$V2_DIR/out/debs"
SCRIPTS_DIR="$V2_DIR/scripts"
SRC_GR="$V2_DIR/src/hikmah-greeter"
SRC_SET="$V2_DIR/src/hikmah-settings"

GR_VER="1.0.6"
WORK="/tmp/hikmah-v1-fix-$$"
cleanup() { set +e; rm -rf "$WORK" /tmp/hikmah-*-inst-$$.deb 2>/dev/null || true; }
trap cleanup EXIT
mkdir -p "$WORK"

[ -f "$SRC_GR/hikmah-greeter.h" ] && [ -f "$SRC_GR/hg_gfx.c" ] && [ -f "$SRC_GR/hg_greeter.c" ] || {
    echo "[ERROR] $SRC_GR files nahi mile!"; exit 1;
}

sudo -v
mkdir -p \
    "$OVERLAY_DIR/usr/local/bin" \
    "$OVERLAY_DIR/etc/xdg/autostart" \
    "$OVERLAY_DIR/etc/X11/xorg.conf.d" \
    "$OVERLAY_DIR/etc/pam.d" \
    "$DEB_OUT_DIR" "$STORE_DIR/deb"

sudo mkdir -p /var/cache/hikmah-greeter/avatars /etc/X11/xorg.conf.d
sudo chmod 1777 /var/cache/hikmah-greeter /var/cache/hikmah-greeter/avatars

echo "=================================================================="
echo "  HIKMAH OS 2.0 — FIX AVATAR + BOOT + TOUCHPAD + SETTINGS SYNC"
echo "=================================================================="

# 1. Create hikmah-set-avatar + hikmah-lock + avatar-sync autostart + touchpad config
echo "[1/5] Installing hikmah-set-avatar, hikmah-lock & touchpad tap config..."
cat << 'SETAV_EOF' > "$OVERLAY_DIR/usr/local/bin/hikmah-set-avatar"
#!/bin/sh
set -e
IMG="$1"
if [ -z "$IMG" ] || [ ! -r "$IMG" ]; then
    echo "Usage: hikmah-set-avatar /path/to/photo.png"
    exit 1
fi
cp -f "$IMG" "$HOME/.face"
chmod 644 "$HOME/.face" 2>/dev/null || true
if [ -d /var/cache/hikmah-greeter/avatars ]; then
    cp -f "$IMG" "/var/cache/hikmah-greeter/avatars/$USER"
    chmod 644 "/var/cache/hikmah-greeter/avatars/$USER" 2>/dev/null || true
fi
if [ -w "/var/lib/AccountsService/icons" ]; then
    cp -f "$IMG" "/var/lib/AccountsService/icons/$USER" 2>/dev/null || true
    chmod 644 "/var/lib/AccountsService/icons/$USER" 2>/dev/null || true
fi
echo "[OK] Profile avatar updated for $USER!"
SETAV_EOF
chmod 755 "$OVERLAY_DIR/usr/local/bin/hikmah-set-avatar"
sudo cp -f "$OVERLAY_DIR/usr/local/bin/hikmah-set-avatar" /usr/local/bin/hikmah-set-avatar

cat << 'LOCK_EOF' > "$OVERLAY_DIR/usr/local/bin/hikmah-lock"
#!/bin/sh
pgrep -u "$(id -u)" -f "hikmah-greeter --lock" >/dev/null 2>&1 && exit 0

WP=$(xfconf-query -c xfce4-desktop -l 2>/dev/null | grep -E 'last-image$' | head -n 1 | xargs -r xfconf-query -c xfce4-desktop -p 2>/dev/null || true)
if [ -n "$WP" ] && [ -r "$WP" ] && [ -d /var/cache/hikmah-greeter ]; then
    cp -f "$WP" /var/cache/hikmah-greeter/current-wallpaper.tmp 2>/dev/null && \
    chmod 644 /var/cache/hikmah-greeter/current-wallpaper.tmp 2>/dev/null && \
    mv -f /var/cache/hikmah-greeter/current-wallpaper.tmp /var/cache/hikmah-greeter/current-wallpaper 2>/dev/null || true
fi

if [ -d /var/cache/hikmah-greeter/avatars ]; then
    for AV in "$HOME/.face" "$HOME/.face.icon" "$HOME/.config/hikmah/avatar.png" "$HOME/.config/hikmah/avatar.jpg" "/var/lib/AccountsService/icons/$USER"; do
        if [ -r "$AV" ] && [ -s "$AV" ]; then
            cp -f "$AV" "/var/cache/hikmah-greeter/avatars/$USER.tmp" 2>/dev/null && \
            chmod 644 "/var/cache/hikmah-greeter/avatars/$USER.tmp" 2>/dev/null && \
            mv -f "/var/cache/hikmah-greeter/avatars/$USER.tmp" "/var/cache/hikmah-greeter/avatars/$USER" 2>/dev/null || true
            break
        fi
    done
fi

exec /usr/sbin/hikmah-greeter --lock
LOCK_EOF
chmod 755 "$OVERLAY_DIR/usr/local/bin/hikmah-lock"
sudo cp -f "$OVERLAY_DIR/usr/local/bin/hikmah-lock" /usr/local/bin/hikmah-lock

cat << 'AV_AUTO_EOF' > "$OVERLAY_DIR/etc/xdg/autostart/hikmah-avatar-sync.desktop"
[Desktop Entry]
Type=Application
Name=Hikmah Profile Avatar Sync
Exec=/bin/sh -c 'for AV in "$HOME/.face" "$HOME/.face.icon" "$HOME/.config/hikmah/avatar.png" "$HOME/.config/hikmah/avatar.jpg" "/var/lib/AccountsService/icons/$USER"; do if [ -r "$AV" ] && [ -s "$AV" ] && [ -d /var/cache/hikmah-greeter/avatars ]; then cp -f "$AV" "/var/cache/hikmah-greeter/avatars/$USER" 2>/dev/null; chmod 644 "/var/cache/hikmah-greeter/avatars/$USER" 2>/dev/null; break; fi; done'
Terminal=false
NoDisplay=true
X-GNOME-Autostart-enabled=true
AV_AUTO_EOF
sudo cp -f "$OVERLAY_DIR/etc/xdg/autostart/hikmah-avatar-sync.desktop" /etc/xdg/autostart/

for AV in "$HOME/.face" "$HOME/.face.icon" "/var/lib/AccountsService/icons/$USER"; do
    if [ -r "$AV" ] && [ -s "$AV" ]; then
        cp -f "$AV" "/var/cache/hikmah-greeter/avatars/$USER" 2>/dev/null || true
        chmod 644 "/var/cache/hikmah-greeter/avatars/$USER" 2>/dev/null || true
        break
    fi
done

cat << 'TP_EOF' > "$OVERLAY_DIR/etc/X11/xorg.conf.d/40-hikmah-touchpad.conf"
Section "InputClass"
    Identifier "Hikmah OS Touchpad Defaults"
    MatchIsTouchpad "on"
    Driver "libinput"
    Option "Tapping" "on"
    Option "TappingDrag" "on"
    Option "TappingDragLock" "off"
    Option "ScrollMethod" "twofinger"
    Option "DisableWhileTyping" "true"
EndSection
TP_EOF
sudo cp -f "$OVERLAY_DIR/etc/X11/xorg.conf.d/40-hikmah-touchpad.conf" /etc/X11/xorg.conf.d/

# 2. Clean hg_osk.c (Fetchable Avatar Resolver + Zero Warnings + Multi-User Loader)
echo "[2/5] Updating hg_osk.c & hg_greeter.c (Bold Initial Text Circle + Soft Drop Shadow, No White Ring)..."
cat << 'OSK_106_EOF' > "$SRC_GR/hg_osk.c"
#include "hikmah-greeter.h"
#include <pwd.h>

void hg_add_cls(GtkWidget *w, const char *c) {
    gtk_style_context_add_class(gtk_widget_get_style_context(w), c);
}

static void update_osk_labels(GreeterApp *a) {
    static const char *sym[26] = {
        "!","@","#","$","%","^","&","*","(",")",
        "-","_","=","+","[","]","{","}",";",":",
        "'","\"",",",".","/","?"
    };
    for (int i = 0; i < 26; i++) {
        if (!a->osk_letter_btns[i]) continue;
        char lb[4];
        if (a->osk_sym) snprintf(lb, sizeof(lb), "%s", sym[i]);
        else snprintf(lb, sizeof(lb), "%c", (a->osk_shift ? 'A' : 'a') + i);
        gtk_button_set_label(GTK_BUTTON(a->osk_letter_btns[i]), lb);
    }
}

static void on_osk_key(GtkButton *b, gpointer d) {
    GreeterApp *a = (GreeterApp *)d;
    a->last_activity = time(NULL);
    const char *ac = (const char *)g_object_get_data(G_OBJECT(b), "ka");
    if (ac) {
        if (!strcmp(ac, "BK")) {
            int n = gtk_entry_get_text_length(GTK_ENTRY(a->pass_entry));
            if (n > 0) gtk_editable_delete_text(GTK_EDITABLE(a->pass_entry), n - 1, n);
        } else if (!strcmp(ac, "EN")) {
            hg_submit_password(a);
        } else if (!strcmp(ac, "SH")) {
            a->osk_shift = !a->osk_shift;
            if (a->osk_shift) hg_add_cls(GTK_WIDGET(b), "hg-key-on");
            else gtk_style_context_remove_class(gtk_widget_get_style_context(GTK_WIDGET(b)), "hg-key-on");
            update_osk_labels(a);
        } else if (!strcmp(ac, "SY")) {
            a->osk_sym = !a->osk_sym;
            gtk_button_set_label(b, a->osk_sym ? "ABC" : "!@#");
            update_osk_labels(a);
        } else if (!strcmp(ac, "SP")) {
            gint p = -1;
            gtk_editable_insert_text(GTK_EDITABLE(a->pass_entry), " ", 1, &p);
            gtk_editable_set_position(GTK_EDITABLE(a->pass_entry), -1);
        }
        return;
    }
    const char *tx = gtk_button_get_label(b);
    if (tx && tx[0]) {
        gint p = -1;
        gtk_editable_insert_text(GTK_EDITABLE(a->pass_entry), tx, (gint)strlen(tx), &p);
        gtk_editable_set_position(GTK_EDITABLE(a->pass_entry), -1);
    }
}

static GtkWidget *mk_key(const char *l, const char *ac, int mw, GreeterApp *a) {
    GtkWidget *b = gtk_button_new_with_label(l);
    gtk_widget_set_can_focus(b, FALSE);
    hg_add_cls(b, "hg-key");
    gtk_widget_set_size_request(b, mw, 38);
    if (ac) g_object_set_data(G_OBJECT(b), "ka", (gpointer)ac);
    g_signal_connect(b, "clicked", G_CALLBACK(on_osk_key), a);
    return b;
}

GtkWidget *hg_build_osk(GreeterApp *a) {
    GtkWidget *vb = gtk_box_new(GTK_ORIENTATION_VERTICAL, 6);
    gtk_widget_set_halign(vb, GTK_ALIGN_CENTER);
    gtk_widget_set_valign(vb, GTK_ALIGN_END);
    gtk_widget_set_margin_bottom(vb, 68);
    hg_add_cls(vb, "hg-osk");

    GtkWidget *r0 = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 5);
    const char *nums = "1234567890";
    for (int i = 0; nums[i]; i++) {
        char s[2] = { nums[i], 0 };
        gtk_box_pack_start(GTK_BOX(r0), mk_key(s, NULL, 42, a), FALSE, FALSE, 0);
    }
    gtk_box_pack_start(GTK_BOX(r0), mk_key("Bksp", "BK", 68, a), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(vb), r0, FALSE, FALSE, 0);

    const char *rows[3] = { "qwertyuiop", "asdfghjkl", "zxcvbnm" };
    for (int r = 0; r < 3; r++) {
        GtkWidget *hb = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 5);
        gtk_widget_set_halign(hb, GTK_ALIGN_CENTER);
        if (r == 2) gtk_box_pack_start(GTK_BOX(hb), mk_key("Shift", "SH", 64, a), FALSE, FALSE, 0);
        for (int i = 0; rows[r][i]; i++) {
            char c = rows[r][i], s[2] = { c, 0 };
            GtkWidget *kb = mk_key(s, NULL, 42, a);
            a->osk_letter_btns[c - 'a'] = kb;
            gtk_box_pack_start(GTK_BOX(hb), kb, FALSE, FALSE, 0);
        }
        if (r == 1) gtk_box_pack_start(GTK_BOX(hb), mk_key("Enter", "EN", 74, a), FALSE, FALSE, 0);
        if (r == 2) {
            gtk_box_pack_start(GTK_BOX(hb), mk_key("!@#",   "SY", 56, a), FALSE, FALSE, 0);
            gtk_box_pack_start(GTK_BOX(hb), mk_key("Space", "SP", 86, a), FALSE, FALSE, 0);
        }
        gtk_box_pack_start(GTK_BOX(vb), hb, FALSE, FALSE, 0);
    }
    return vb;
}

GtkWidget *hg_make_pop_item(HgIconKind ic, const char *tx, bool danger, GreeterApp *a) {
    GtkWidget *b = gtk_button_new();
    gtk_widget_set_can_focus(b, FALSE);
    hg_add_cls(b, "hg-pitem");
    if (danger) hg_add_cls(b, "hg-pdanger");
    GtkWidget *hb = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    gtk_box_pack_start(GTK_BOX(hb), hg_make_icon_widget(ic, 16, a), FALSE, FALSE, 0);
    GtkWidget *lb = gtk_label_new(tx);
    gtk_label_set_xalign(GTK_LABEL(lb), 0.0f);
    gtk_box_pack_start(GTK_BOX(hb), lb, TRUE, TRUE, 0);
    gtk_container_add(GTK_CONTAINER(b), hb);
    return b;
}

GtkWidget *hg_make_bar_icon_btn(HgIconKind ic, int px, const char *tip, GreeterApp *a) {
    GtkWidget *b = gtk_button_new();
    gtk_widget_set_can_focus(b, FALSE);
    hg_add_cls(b, "hg-bbtn");
    if (tip) gtk_widget_set_tooltip_text(b, tip);
    gtk_container_add(GTK_CONTAINER(b), hg_make_icon_widget(ic, px, a));
    return b;
}

static void resolve_user_avatar(const char *username, const char *home_dir,
                                const char *ldm_img, char *out, size_t n) {
    char cand[7][320];
    int cnt = 0;
    snprintf(cand[cnt++], sizeof(cand[0]), "/var/cache/hikmah-greeter/avatars/%s", username);
    snprintf(cand[cnt++], sizeof(cand[0]), "/var/lib/AccountsService/icons/%s", username);
    if (ldm_img && ldm_img[0]) snprintf(cand[cnt++], sizeof(cand[0]), "%s", ldm_img);
    if (home_dir && home_dir[0]) {
        snprintf(cand[cnt++], sizeof(cand[0]), "%s/.face", home_dir);
        snprintf(cand[cnt++], sizeof(cand[0]), "%s/.face.icon", home_dir);
        snprintf(cand[cnt++], sizeof(cand[0]), "%s/.config/hikmah/avatar.png", home_dir);
        snprintf(cand[cnt++], sizeof(cand[0]), "%s/.config/hikmah/avatar.jpg", home_dir);
    }
    out[0] = '\0';
    for (int i = 0; i < cnt; i++) {
        struct stat st;
        if (stat(cand[i], &st) == 0 && S_ISREG(st.st_mode) && st.st_size > 0 && access(cand[i], R_OK) == 0) {
            snprintf(out, n, "%s", cand[i]);
            return;
        }
    }
}

static bool is_login_shell(const char *sh) {
    if (!sh || !sh[0]) return false;
    return !strstr(sh, "nologin") && !strstr(sh, "/false") && !strstr(sh, "/sync");
}

static void fill_pw_user(HgUserInfo *u, const struct passwd *pw) {
    memset(u, 0, sizeof(*u));
    const char *un = (pw && pw->pw_name && pw->pw_name[0]) ? pw->pw_name : "user";
    snprintf(u->username, sizeof(u->username), "%s", un);
    const char *dn = (pw && pw->pw_gecos && pw->pw_gecos[0]) ? pw->pw_gecos : un;
    snprintf(u->display_name, sizeof(u->display_name), "%s", dn);
    char *c = strchr(u->display_name, ',');
    if (c) *c = '\0';
    if (!u->display_name[0]) snprintf(u->display_name, sizeof(u->display_name), "%s", un);
    resolve_user_avatar(un, pw ? pw->pw_dir : NULL, NULL, u->image_path, sizeof(u->image_path));
}

void hg_load_users_and_sessions(GreeterApp *a, bool local_mode) {
    a->user_cnt = 0;
    a->sess_cnt = 0;

    if (local_mode) {
        uid_t my_uid = getuid();
        struct passwd *me = getpwuid(my_uid);
        if (me) fill_pw_user(&a->users[a->user_cnt++], me);
        setpwent();
        struct passwd *pw;
        while ((pw = getpwent()) != NULL && a->user_cnt < HG_MAX_USERS) {
            if (pw->pw_uid < 1000 || pw->pw_uid >= 60000 || pw->pw_uid == my_uid) continue;
            if (!is_login_shell(pw->pw_shell)) continue;
            fill_pw_user(&a->users[a->user_cnt++], pw);
        }
        endpwent();
        snprintf(a->sessions[0].key,  sizeof(a->sessions[0].key),  "xfce");
        snprintf(a->sessions[0].name, sizeof(a->sessions[0].name), "Hikmah OS");
        a->sess_cnt = 1;
        return;
    }

    LightDMUserList *ul = lightdm_user_list_get_instance();
    for (const GList *l = ul ? lightdm_user_list_get_users(ul) : NULL; l && a->user_cnt < HG_MAX_USERS; l = l->next) {
        LightDMUser *lu = LIGHTDM_USER(l->data);
        HgUserInfo *u = &a->users[a->user_cnt++];
        memset(u, 0, sizeof(*u));
        const char *un = lightdm_user_get_name(lu);
        const char *dn = lightdm_user_get_display_name(lu);
        const char *im = lightdm_user_get_image(lu);
        const char *bg = lightdm_user_get_background(lu);
        const char *sk = lightdm_user_get_session(lu);
        const char *hd = lightdm_user_get_home_directory(lu);
        const char *safe_un = (un && un[0]) ? un : "user";
        snprintf(u->username,     sizeof(u->username),     "%s", safe_un);
        snprintf(u->display_name, sizeof(u->display_name), "%s", (dn && dn[0]) ? dn : safe_un);
        resolve_user_avatar(safe_un, hd, im, u->image_path, sizeof(u->image_path));
        if (bg) snprintf(u->bg_path,     sizeof(u->bg_path),     "%s", bg);
        if (sk) snprintf(u->session_key, sizeof(u->session_key), "%s", sk);
    }

    for (const GList *l = lightdm_get_sessions(); l && a->sess_cnt < HG_MAX_SESSIONS; l = l->next) {
        LightDMSession *ls = LIGHTDM_SESSION(l->data);
        HgSessionInfo *s = &a->sessions[a->sess_cnt++];
        snprintf(s->key,  sizeof(s->key),  "%s", lightdm_session_get_key(ls));
        snprintf(s->name, sizeof(s->name), "%s", lightdm_session_get_name(ls));
    }
}
OSK_106_EOF

python3 - "$SRC_GR" "$GR_VER" << 'PY_GR106_FIX'
import os, re, sys

d, ver = sys.argv[1], sys.argv[2]
hp = os.path.join(d, "hikmah-greeter.h")
mp = os.path.join(d, "hg_greeter.c")

h = open(hp).read()
h = re.sub(r'#define HG_VER\s+"[^"]+"', f'#define HG_VER              "{ver}"', h, count=1)
h = re.sub(r'^[ \t]*double lock_fade;[ \t]*\n?', '', h, flags=re.M)
open(hp, "w").write(h)

m = open(mp).read()

# A. Guarantee v1.0.4 fade code is completely removed
m = re.sub(r'^[ \t]*double ent_off = [^\n]+\n', '', m, flags=re.M)
m = m.replace(" + ent_off;", ";")
m = re.sub(r'^[ \t]*if \(a->lock_fade < 1\.0\) \{.*?\n[ \t]*\}[ \t]*\n?', '', m, flags=re.M | re.S)
m = re.sub(r'^[ \t]*if \(g_lock_mode\) gtk_widget_set_opacity\(a->win,[^\n]+\n?', '', m, flags=re.M)
m = re.sub(r'^[ \t]*app\.lock_fade = [^\n]+\n?', '', m, flags=re.M)
m = re.sub(r'^[ \t]*if \(g_lock_mode\) gtk_widget_set_opacity\(app\.win,[^\n]+\n?', '', m, flags=re.M)

# B. Borderless Shadow Avatar: Real photo OR crisp Bold First-Letter Text (NO white ring!)
old_av = re.search(r'static gboolean on_avatar_draw\(GtkWidget \*w, cairo_t \*cr, gpointer d\) \{.*?\n\}', m, re.S)
new_av = '''static gboolean on_avatar_draw(GtkWidget *w, cairo_t *cr, gpointer d) {
    GreeterApp *a = (GreeterApp *)d;
    int aw = gtk_widget_get_allocated_width(w);
    int ah = gtk_widget_get_allocated_height(w);
    double cx = aw * 0.5;
    double cy = ah * 0.5 - 2.0;
    double r  = 60.0;

    /* Clean soft drop shadow, ZERO white border ring */
    cairo_pattern_t *sh = cairo_pattern_create_radial(cx, cy + 6.0, r * 0.72, cx, cy + 6.0, r + 14.0);
    cairo_pattern_add_color_stop_rgba(sh, 0.0, 0.0, 0.0, 0.0, 0.58);
    cairo_pattern_add_color_stop_rgba(sh, 0.72, 0.0, 0.0, 0.0, 0.24);
    cairo_pattern_add_color_stop_rgba(sh, 1.0, 0.0, 0.0, 0.0, 0.0);
    cairo_set_source(cr, sh);
    cairo_arc(cr, cx, cy + 6.0, r + 14.0, 0, 2.0 * M_PI);
    cairo_fill(cr);
    cairo_pattern_destroy(sh);

    cairo_save(cr);
    cairo_arc(cr, cx, cy, r, 0, 2.0 * M_PI);
    cairo_clip(cr);
    if (a->avatar_surf) {
        cairo_set_source_surface(cr, a->avatar_surf, cx - r, cy - r);
        cairo_paint(cr);
    } else {
        cairo_pattern_t *pg = cairo_pattern_create_linear(cx - r, cy - r, cx + r, cy + r);
        cairo_pattern_add_color_stop_rgb(pg, 0.0, 0.10, 0.38, 0.74);
        cairo_pattern_add_color_stop_rgb(pg, 1.0, 0.05, 0.16, 0.36);
        cairo_set_source(cr, pg);
        cairo_paint(cr);
        cairo_pattern_destroy(pg);

        const char *dn = (a->user_cnt > 0) ? a->users[a->cur_user].display_name : "H";
        char ini[2] = { (char)toupper((unsigned char)(dn[0] ? dn[0] : 'H')), '\\0' };
        cairo_select_font_face(cr, "Sans", CAIRO_FONT_SLANT_NORMAL, CAIRO_FONT_WEIGHT_BOLD);
        cairo_set_font_size(cr, 54.0);
        cairo_text_extents_t ex;
        cairo_text_extents(cr, ini, &ex);
        double tx = cx - ex.width * 0.5 - ex.x_bearing;
        double ty = cy - ex.height * 0.5 - ex.y_bearing;
        cairo_set_source_rgba(cr, 0.0, 0.0, 0.0, 0.30);
        cairo_move_to(cr, tx, ty + 2.0);
        cairo_show_text(cr, ini);
        cairo_set_source_rgba(cr, 0.96, 0.98, 1.0, 0.96);
        cairo_move_to(cr, tx, ty);
        cairo_show_text(cr, ini);
    }
    cairo_restore(cr);
    return FALSE;
}'''
assert old_av, "on_avatar_draw not found!"
m = m[:old_av.start()] + new_av + m[old_av.end():]

m = m.replace(
    "    if (a->avatar_surf) { gtk_widget_show(a->avatar_da); gtk_widget_queue_draw(a->avatar_da); }\n"
    "    else { gtk_widget_hide(a->avatar_da); }",
    "    gtk_widget_show(a->avatar_da);\n    gtk_widget_queue_draw(a->avatar_da);"
)

# C. Ensure CSS has .hg-menu-card + Bottom-Left User Button ('username' or 'Users  >' with right-side popup)
if ".hg-menu-card" not in m:
    m = m.replace(
        '"button:focus { outline: none; }\\n";',
        '".hg-menu-card { background-color: rgba(15,23,42,0.96);\\n"\n'
        '        "  border: 1px solid rgba(255,255,255,0.20); border-radius: 13px;\\n"\n'
        '        "  padding: 6px; box-shadow: 0 14px 36px rgba(0,0,0,0.65); }\\n"\n'
        '        "button:focus { outline: none; }\\n";',
        1
    )

if "on_toggle_user_menu" not in m:
    old_upick = re.search(r'static void on_upick\(GtkButton \*b, gpointer d\) \{.*?\n\}', m, re.S)
    new_upick = '''static void on_upick(GtkButton *b, gpointer d) {
    GreeterApp *a = (GreeterApp *)d;
    int idx = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(b), "ui"));
    if (a->user_pop) gtk_widget_hide(a->user_pop);
    if (idx < 0 || idx >= a->user_cnt) return;
    if (g_lock_mode && idx != 0) {
        char cmd[192];
        snprintf(cmd, sizeof(cmd), "dm-tool switch-to-user '%s' >/dev/null 2>&1 &", a->users[idx].username);
        release_lock_grab();
        (void)system(cmd);
        gtk_main_quit();
        return;
    }
    select_user(a, idx);
    open_signin(a);
}

static void on_toggle_user_menu(GtkButton *b, gpointer d) {
    (void)b;
    GreeterApp *a = (GreeterApp *)d;
    a->last_activity = time(NULL);
    if (!a->user_pop) return;
    if (gtk_widget_get_visible(a->user_pop)) gtk_widget_hide(a->user_pop);
    else gtk_widget_show_all(a->user_pop);
}'''
    if old_upick:
        m = m[:old_upick.start()] + new_upick + m[old_upick.end():]

m = m.replace(
    '    if (a->lbl_users_btn) gtk_label_set_text(GTK_LABEL(a->lbl_users_btn), u->display_name);',
    '    if (a->lbl_users_btn && a->user_cnt <= 1) gtk_label_set_text(GTK_LABEL(a->lbl_users_btn), u->username);',
    1
)

if 'app.lbl_users_btn = gtk_label_new("Users  >");' not in m:
    user_blk = re.search(
        r'    if \(app\.user_cnt > 1.*?gtk_box_pack_start\(GTK_BOX\(app\.bottom_bar\), app\.btn_users, FALSE, FALSE, 0\);\n    \}',
        m, re.S
    )
    new_user_blk = '''    /* Bottom-Left User Button: Single user -> username | Multi-user -> "Users  >" + Right-Side Popup */
    if (app.user_cnt == 1) {
        GtkWidget *upill = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 7);
        hg_add_cls(upill, "hg-stat");
        app.lbl_users_btn = gtk_label_new(app.users[0].username);
        gtk_box_pack_start(GTK_BOX(upill), hg_make_icon_widget(HG_IC_USER, 16, &app), FALSE, FALSE, 0);
        gtk_box_pack_start(GTK_BOX(upill), app.lbl_users_btn, FALSE, FALSE, 0);
        gtk_box_pack_start(GTK_BOX(app.bottom_bar), upill, FALSE, FALSE, 0);
    } else if (app.user_cnt > 1) {
        app.btn_users = gtk_button_new();
        gtk_widget_set_can_focus(app.btn_users, FALSE);
        hg_add_cls(app.btn_users, "hg-bbtn");
        GtkWidget *uh = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 7);
        app.lbl_users_btn = gtk_label_new("Users  >");
        gtk_box_pack_start(GTK_BOX(uh), hg_make_icon_widget(HG_IC_USER, 16, &app), FALSE, FALSE, 0);
        gtk_box_pack_start(GTK_BOX(uh), app.lbl_users_btn, FALSE, FALSE, 0);
        gtk_container_add(GTK_CONTAINER(app.btn_users), uh);
        gtk_box_pack_start(GTK_BOX(app.bottom_bar), app.btn_users, FALSE, FALSE, 0);

        app.user_pop = gtk_box_new(GTK_ORIENTATION_VERTICAL, 3);
        gtk_widget_set_halign(app.user_pop, GTK_ALIGN_START);
        gtk_widget_set_valign(app.user_pop, GTK_ALIGN_END);
        gtk_widget_set_margin_start(app.user_pop, 156);
        gtk_widget_set_margin_bottom(app.user_pop, 14);
        hg_add_cls(app.user_pop, "hg-menu-card");
        for (int i = 0; i < app.user_cnt; i++) {
            char ulbl[128];
            snprintf(ulbl, sizeof(ulbl), "%s (@%s)", app.users[i].display_name, app.users[i].username);
            GtkWidget *ui = hg_make_pop_item(HG_IC_USER, ulbl, false, &app);
            g_object_set_data(G_OBJECT(ui), "ui", GINT_TO_POINTER(i));
            g_signal_connect(ui, "clicked", G_CALLBACK(on_upick), &app);
            gtk_box_pack_start(GTK_BOX(app.user_pop), ui, FALSE, FALSE, 0);
        }
        gtk_overlay_add_overlay(GTK_OVERLAY(app.overlay), app.user_pop);
        g_signal_connect(app.btn_users, "clicked", G_CALLBACK(on_toggle_user_menu), &app);
    }'''
    if user_blk:
        m = m[:user_blk.start()] + new_user_blk + m[user_blk.end():]

if "if (app.user_pop) gtk_widget_hide(app.user_pop);" not in m.split("gtk_widget_show_all(app.win);")[1]:
    m = m.replace(
        "    gtk_widget_hide(app.auth_box);",
        "    gtk_widget_hide(app.auth_box);\n    if (app.user_pop) gtk_widget_hide(app.user_pop);",
        1
    )

open(mp, "w").write(m)
print("[OK] hikmah-greeter v" + ver + " updated (Shadow Avatar + Bold Initial Text + Users > Switcher)!")
PY_GR106_FIX

# 3. Compile, Package & Install hikmah-greeter v1.0.6
echo "[3/5] Compiling & installing hikmah-greeter v${GR_VER}..."
make -C "$SRC_GR" clean >/dev/null && make -C "$SRC_GR"

GRD="$WORK/gr"
mkdir -p "$GRD/DEBIAN" "$GRD/usr/sbin" "$GRD/usr/bin" "$GRD/usr/local/bin" \
         "$GRD/usr/share/xgreeters" "$GRD/usr/share/hikmah/wallpapers" \
         "$GRD/etc/pam.d" "$GRD/etc/xdg/autostart" "$GRD/etc/X11/xorg.conf.d" \
         "$GRD/var/cache/hikmah-greeter/avatars"
cp -f "$SRC_GR/hikmah-greeter" "$GRD/usr/sbin/hikmah-greeter"
ln -sf /usr/sbin/hikmah-greeter "$GRD/usr/bin/hikmah-greeter"
cp -f "$OVERLAY_DIR/usr/local/bin/hikmah-lock" "$OVERLAY_DIR/usr/local/bin/hikmah-set-avatar" "$GRD/usr/local/bin/"
cp -f "$OVERLAY_DIR/etc/pam.d/hikmah-lock" "$GRD/etc/pam.d/"
cp -f "$OVERLAY_DIR/etc/xdg/autostart/hikmah-avatar-sync.desktop" "$GRD/etc/xdg/autostart/"
cp -f "$OVERLAY_DIR/etc/X11/xorg.conf.d/40-hikmah-touchpad.conf" "$GRD/etc/X11/xorg.conf.d/"
cp -f "$OVERLAY_DIR/usr/share/xgreeters/hikmah-greeter.desktop" "$GRD/usr/share/xgreeters/"
cp -f "$OVERLAY_DIR/usr/share/hikmah/wallpapers/hikmah-lock-default.svg" "$GRD/usr/share/hikmah/wallpapers/"
chmod 755 "$GRD/usr/sbin/hikmah-greeter" "$GRD/usr/local/bin/hikmah-lock" "$GRD/usr/local/bin/hikmah-set-avatar"
chmod 644 "$GRD/etc/pam.d/hikmah-lock" "$GRD/etc/xdg/autostart/hikmah-avatar-sync.desktop" \
          "$GRD/etc/X11/xorg.conf.d/40-hikmah-touchpad.conf" \
          "$GRD/usr/share/xgreeters/hikmah-greeter.desktop" \
          "$GRD/usr/share/hikmah/wallpapers/hikmah-lock-default.svg"
chmod 1777 "$GRD/var/cache/hikmah-greeter" "$GRD/var/cache/hikmah-greeter/avatars"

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
Description: Hikmah OS 2.0 Lock & Login Screen (v${GR_VER}) - Shadow Avatar, Bold Initial, Touchpad Tap & Settings Wallpaper Sync
CTRL_GR

rm -f "$DEB_OUT_DIR"/hikmah-greeter_*.deb "$STORE_DIR/deb"/hikmah-greeter_*.deb
GR_DEB="$DEB_OUT_DIR/hikmah-greeter_${GR_VER}_amd64.deb"
sudo dpkg-deb --build --root-owner-group "$GRD" "$GR_DEB" >/dev/null
sudo chown "$USER:$USER" "$GR_DEB"
cp -f "$GR_DEB" "/tmp/hikmah-greeter-inst-$$.deb"
sudo apt-get install -y --reinstall "/tmp/hikmah-greeter-inst-$$.deb" >/dev/null

# 4. Sync Hikmah Settings Lock Wallpaper + Rebuild initramfs (Zero-Flash Boot)
echo "[4/5] Syncing hikmah-settings Lock Wallpaper & rebuilding initramfs (10-20s)..."
if [ -f "$SRC_SET/page_display_style.c" ]; then
    python3 - "$SRC_SET/page_display_style.c" << 'PY_SET_SYNC'
import sys
p = sys.argv[1]
s = open(p).read()
helper = '''static void sync_lock_wallpaper_live(const char *src) {
    if (!src || !src[0]) {
        unlink("/var/cache/hikmah-greeter/lock-wallpaper");
        return;
    }
    FILE *in = fopen(src, "rb");
    if (!in) return;
    const char *tmp = "/var/cache/hikmah-greeter/lock-wallpaper.tmp";
    const char *dst = "/var/cache/hikmah-greeter/lock-wallpaper";
    FILE *out = fopen(tmp, "wb");
    if (!out) { fclose(in); return; }
    char buf[16384];
    size_t n;
    while ((n = fread(buf, 1, sizeof(buf), in)) > 0) fwrite(buf, 1, n, out);
    fclose(in);
    fclose(out);
    chmod(tmp, 0644);
    rename(tmp, dst);
}

'''
if "sync_lock_wallpaper_live" not in s:
    s = s.replace("static void pick_wall_file(HikmahSettings *hs, bool is_lock) {",
                  helper + "static void pick_wall_file(HikmahSettings *hs, bool is_lock) {", 1)
    s = s.replace(
        'snprintf(hs->lock_wallpaper, sizeof(hs->lock_wallpaper), "%.511s", fn);\n'
        '                if (hs->wall_lock_lbl) gtk_label_set_text(GTK_LABEL(hs->wall_lock_lbl), hs->lock_wallpaper);',
        'snprintf(hs->lock_wallpaper, sizeof(hs->lock_wallpaper), "%.511s", fn);\n'
        '                sync_lock_wallpaper_live(hs->lock_wallpaper);\n'
        '                if (hs->wall_lock_lbl) gtk_label_set_text(GTK_LABEL(hs->wall_lock_lbl), hs->lock_wallpaper);',
        1
    )
    s = s.replace(
        '    snprintf(hs->lock_wallpaper, sizeof(hs->lock_wallpaper), "%s", DEFAULT_WALLPAPER);\n'
        '    hs->wallpaper_style = 5;\n'
        '    if (hs->wall_lock_lbl) gtk_label_set_text(GTK_LABEL(hs->wall_lock_lbl), hs->lock_wallpaper);',
        '    snprintf(hs->lock_wallpaper, sizeof(hs->lock_wallpaper), "%s", DEFAULT_WALLPAPER);\n'
        '    sync_lock_wallpaper_live(NULL);\n'
        '    hs->wallpaper_style = 5;\n'
        '    if (hs->wall_lock_lbl) gtk_label_set_text(GTK_LABEL(hs->wall_lock_lbl), hs->lock_wallpaper);',
        1
    )
    open(p, "w").write(s)
PY_SET_SYNC
    make -C "$SRC_SET" clean >/dev/null && make -C "$SRC_SET"
    sudo cp -f "$SRC_SET/hikmah-settings" /usr/bin/hikmah-settings
    echo "  [OK] hikmah-settings updated with live Lock Wallpaper sync!"
fi

sudo update-initramfs -u >/dev/null 2>&1 || sudo plymouth-set-default-theme -R hikmah-boot

# 5. Publish & Selective GitHub Sync + Audit Hikmah Settings Users Page
echo "[5/5] Publishing & syncing to GitHub..."
if [ -d "$STORE_DIR" ]; then
    mkdir -p "$STORE_DIR/apps/hikmah-greeter/src"
    cp -f "$GR_DEB" "$STORE_DIR/deb/"
    cp -f "$SRC_GR/Makefile" "$SRC_GR/hikmah-greeter.h" "$SRC_GR/hg_gfx.c" "$SRC_GR/hg_osk.c" "$SRC_GR/hg_greeter.c" \
          "$STORE_DIR/apps/hikmah-greeter/src/"
    if [ -x "$SCRIPTS_DIR/store-publish.sh" ]; then
        ST_GR="$WORK/h_gr"
        mkdir -p "$ST_GR/usr/sbin" "$ST_GR/usr/bin" "$ST_GR/usr/local/bin" "$ST_GR/etc/pam.d" \
                 "$ST_GR/etc/X11/xorg.conf.d" "$ST_GR/usr/share/xgreeters" "$ST_GR/usr/share/hikmah/wallpapers"
        cp -f "$SRC_GR/hikmah-greeter" "$ST_GR/usr/sbin/hikmah-greeter"
        ln -sf /usr/sbin/hikmah-greeter "$ST_GR/usr/bin/hikmah-greeter"
        cp -f "$OVERLAY_DIR/usr/local/bin/hikmah-lock" "$OVERLAY_DIR/usr/local/bin/hikmah-set-avatar" "$ST_GR/usr/local/bin/"
        cp -f "$OVERLAY_DIR/etc/pam.d/hikmah-lock" "$ST_GR/etc/pam.d/"
        cp -f "$OVERLAY_DIR/etc/X11/xorg.conf.d/40-hikmah-touchpad.conf" "$ST_GR/etc/X11/xorg.conf.d/"
        cp -f "$OVERLAY_DIR/usr/share/xgreeters/hikmah-greeter.desktop" "$ST_GR/usr/share/xgreeters/"
        cp -f "$OVERLAY_DIR/usr/share/hikmah/wallpapers/hikmah-lock-default.svg" "$ST_GR/usr/share/hikmah/wallpapers/"
        bash "$SCRIPTS_DIR/store-publish.sh" "hikmah-greeter" "Hikmah Lock Screen" "${GR_VER}" "System" \
            "libgtk-3-0, liblightdm-gobject-1-0, libpam0g, x11-xserver-utils" \
            "Windows 11 Style Swipe-Up Lock Screen (Shadow Avatar, Bold Initial, Touchpad Tap & Settings Wallpaper Sync)" \
            "$ST_GR" --no-push >/dev/null
    fi
fi

if [ -d "$V2_DIR/.git" ]; then
    cd "$V2_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git add -- src/hikmah-greeter/ src/hikmah-settings/page_display_style.c \
               overlay/etc/plymouth/plymouthd.conf overlay/etc/sysctl.d/20-hikmah-quiet-boot.conf \
               overlay/etc/X11/xorg.conf.d/40-hikmah-touchpad.conf \
               overlay/etc/xdg/autostart/hikmah-avatar-sync.desktop \
               overlay/usr/local/bin/hikmah-lock overlay/usr/local/bin/hikmah-set-avatar \
               scripts/fix-v1-greeter-boot.sh 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Fix hikmah-greeter v${GR_VER} (Shadow Avatar + Bold Initial + hikmah-set-avatar) & Complete Silent Boot"
    git push -u origin main
    echo "  [OK] hikmah-v2 -> $(git log -1 --oneline)"
fi
if [ -d "$STORE_DIR/.git" ]; then
    cd "$STORE_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git rm -q --ignore-unmatch deb/hikmah-greeter_1.0.5_amd64.deb deb/hikmah-greeter_1.0.4_amd64.deb 2>/dev/null || true
    git add -- deb/hikmah-greeter_${GR_VER}_amd64.deb pool/hikmah-greeter_${GR_VER}_amd64.hik \
               apps/hikmah-greeter/src/ catalog.json README.md 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Hikmah Greeter v${GR_VER} (Shadow Avatar + Bold Initial + Touchpad Tap)"
    git push -u origin main
    echo "  [OK] hikmahstore -> $(git log -1 --oneline)"
fi

echo ""
echo "=== AUDIT FOR NEXT STEP: HIKMAH SETTINGS USERS PAGE & XFCE USER PROFILE TOOL ==="
grep -rn -iE "passwd|password|user|account|mugshot|embed|socket" "$SRC_SET/" 2>/dev/null | head -n 50 || true
echo "--- Available APT User Profile Tools ---"
apt-cache policy mugshot gnome-system-tools 2>/dev/null | grep -E "^[a-z]|Candidate:" || true
echo "=================================================================="
echo "  ALL DONE! Ab Reboot karke Silent Boot + Touchpad + Shadow Avatar check karo!"
echo "=================================================================="
