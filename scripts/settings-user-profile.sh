#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
STORE_DIR="$HOME/hikmahstore"
OVERLAY_DIR="$V2_DIR/overlay"
DEB_OUT_DIR="$V2_DIR/out/debs"
SCRIPTS_DIR="$V2_DIR/scripts"
SRC_SET="$V2_DIR/src/hikmah-settings"
SET_VER="2.1.6"

WORK="/tmp/hikmah-set-prof-$$"
cleanup() { set +e; rm -rf "$WORK" /tmp/hikmah-settings-inst-$$.deb 2>/dev/null || true; }
trap cleanup EXIT
mkdir -p "$WORK"

[ -f "$SRC_SET/page_system.c" ] && [ -f "$SRC_SET/Makefile" ] || {
    echo "[ERROR] $SRC_SET/page_system.c nahi mila!"; exit 1;
}

sudo -v
echo "=================================================================="
echo "  HIKMAH SETTINGS v${SET_VER} — USER PROFILE PHOTO, NAME & MUGSHOT"
echo "=================================================================="

# 1. Install Official XFCE User Profile Tool (mugshot)
echo "[1/4] Installing official XFCE User Profile tool (mugshot)..."
sudo apt-get update -qq
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y mugshot

mkdir -p "$OVERLAY_DIR/usr/share/hikmah/core" "$V2_DIR/config"
if [ -f "$V2_DIR/config/default-thirdparty-apps.list" ] && ! grep -qx "mugshot" "$V2_DIR/config/default-thirdparty-apps.list"; then
    printf '\n# Official XFCE User Profile (About Me)\nmugshot\n' >> "$V2_DIR/config/default-thirdparty-apps.list"
    cp -f "$V2_DIR/config/default-thirdparty-apps.list" "$OVERLAY_DIR/usr/share/hikmah/core/default-thirdparty-apps.list" 2>/dev/null || true
    [ -d "$STORE_DIR" ] && cp -f "$V2_DIR/config/default-thirdparty-apps.list" "$STORE_DIR/default-thirdparty-apps.list" 2>/dev/null || true
fi

# 2. Patch page_system.c -> Native Profile Photo Picker, Remove Photo, Change Full Name & XFCE Mugshot Row
echo "[2/4] Patching hikmah-settings/page_system.c (Native Profile Card + Mugshot)..."
python3 - "$SRC_SET/page_system.c" << 'PY_PROF'
import os, sys

p = sys.argv[1]
s = open(p).read()

if "on_acct_set_avatar" in s:
    print("  [OK] User Profile controls already present in page_system.c.")
    sys.exit(0)

hdr_add = ""
for inc in ("<ctype.h>", "<pwd.h>", "<unistd.h>", "<sys/stat.h>"):
    if inc not in s:
        hdr_add += f"#include {inc}\n"
if hdr_add:
    s = hdr_add + s

prof_code = r"""
/* --- Hikmah OS Native User Profile Photo, Display Name & XFCE Mugshot Integration --- */
static GtkWidget *g_acct_avatar_da = NULL;
static GtkWidget *g_acct_name_lbl  = NULL;

static void acct_resolve_avatar_path(const HikmahSettings *hs, char *out, size_t n) {
    char cands[4][600];
    snprintf(cands[0], sizeof(cands[0]), "/var/cache/hikmah-greeter/avatars/%s", hs->user_name);
    snprintf(cands[1], sizeof(cands[1]), "%s/.face", hs->home_dir);
    snprintf(cands[2], sizeof(cands[2]), "%s/.face.icon", hs->home_dir);
    snprintf(cands[3], sizeof(cands[3]), "/var/lib/AccountsService/icons/%s", hs->user_name);
    out[0] = '\0';
    for (int i = 0; i < 4; i++) {
        struct stat st;
        if (stat(cands[i], &st) == 0 && S_ISREG(st.st_mode) && st.st_size > 0 && access(cands[i], R_OK) == 0) {
            snprintf(out, n, "%s", cands[i]);
            return;
        }
    }
}

static void acct_read_fullname(const HikmahSettings *hs, char *out, size_t n) {
    struct passwd *pw = getpwnam(hs->user_name);
    if (!pw) pw = getpwuid(getuid());
    if (pw && pw->pw_gecos && pw->pw_gecos[0]) {
        snprintf(out, n, "%s", pw->pw_gecos);
        char *comma = strchr(out, ',');
        if (comma) *comma = '\0';
        if (out[0]) return;
    }
    snprintf(out, n, "%s", hs->user_name);
}

static gboolean on_acct_avatar_draw(GtkWidget *w, cairo_t *cr, gpointer d) {
    HikmahSettings *hs = (HikmahSettings *)d;
    int sz = gtk_widget_get_allocated_width(w);
    double r = sz * 0.5 - 2.0, cx = sz * 0.5, cy = sz * 0.5;
    char avp[600] = "";
    acct_resolve_avatar_path(hs, avp, sizeof(avp));

    cairo_save(cr);
    cairo_arc(cr, cx, cy, r, 0, 2.0 * 3.14159265358979323846);
    cairo_clip(cr);

    GdkPixbuf *pb = avp[0] ? gdk_pixbuf_new_from_file(avp, NULL) : NULL;
    if (pb) {
        int pw = gdk_pixbuf_get_width(pb), ph = gdk_pixbuf_get_height(pb);
        double sc = ((double)sz / (double)pw > (double)sz / (double)ph)
                    ? ((double)sz / (double)pw) : ((double)sz / (double)ph);
        cairo_translate(cr, (sz - pw * sc) * 0.5, (sz - ph * sc) * 0.5);
        cairo_scale(cr, sc, sc);
        gdk_cairo_set_source_pixbuf(cr, pb, 0, 0);
        cairo_paint(cr);
        g_object_unref(pb);
    } else {
        cairo_pattern_t *pg = cairo_pattern_create_linear(0, 0, sz, sz);
        cairo_pattern_add_color_stop_rgb(pg, 0.0, 0.10, 0.38, 0.74);
        cairo_pattern_add_color_stop_rgb(pg, 1.0, 0.05, 0.16, 0.36);
        cairo_set_source(cr, pg);
        cairo_paint(cr);
        cairo_pattern_destroy(pg);

        char fn[128] = "";
        acct_read_fullname(hs, fn, sizeof(fn));
        char ini[2] = { (char)toupper((unsigned char)(fn[0] ? fn[0] : 'H')), '\0' };
        cairo_select_font_face(cr, "Sans", CAIRO_FONT_SLANT_NORMAL, CAIRO_FONT_WEIGHT_BOLD);
        cairo_set_font_size(cr, sz * 0.46);
        cairo_text_extents_t ex;
        cairo_text_extents(cr, ini, &ex);
        cairo_set_source_rgba(cr, 0.96, 0.98, 1.0, 0.96);
        cairo_move_to(cr, cx - ex.width * 0.5 - ex.x_bearing, cy - ex.height * 0.5 - ex.y_bearing);
        cairo_show_text(cr, ini);
    }
    cairo_restore(cr);
    return FALSE;
}

static void on_acct_set_avatar(GtkWidget *b, gpointer d) {
    HikmahSettings *hs = (HikmahSettings *)d;
    GtkWindow *parent = GTK_WINDOW(gtk_widget_get_toplevel(b));
    GtkWidget *dlg = gtk_file_chooser_dialog_new(
        "Choose Profile Photo", parent, GTK_FILE_CHOOSER_ACTION_OPEN,
        "Cancel", GTK_RESPONSE_CANCEL, "Set Photo", GTK_RESPONSE_ACCEPT, NULL);
    GtkFileFilter *flt = gtk_file_filter_new();
    gtk_file_filter_set_name(flt, "Images (PNG, JPG, WEBP)");
    gtk_file_filter_add_pixbuf_formats(flt);
    gtk_file_chooser_add_filter(GTK_FILE_CHOOSER(dlg), flt);

    if (gtk_dialog_run(GTK_DIALOG(dlg)) == GTK_RESPONSE_ACCEPT) {
        char *fn = gtk_file_chooser_get_filename(GTK_FILE_CHOOSER(dlg));
        if (fn && fn[0]) {
            gchar *q = g_shell_quote(fn);
            gchar *cmd = g_strdup_printf("/usr/local/bin/hikmah-set-avatar %s >/dev/null 2>&1", q);
            int rc = system(cmd);
            g_free(cmd);
            g_free(q);
            if (rc == 0) {
                if (g_acct_avatar_da) gtk_widget_queue_draw(g_acct_avatar_da);
                hs_show_alert(hs, GTK_MESSAGE_INFO, "Profile Photo Updated",
                              "Your new profile photo is synced to Lock Screen & Login Screen!");
            }
            g_free(fn);
        }
    }
    gtk_widget_destroy(dlg);
}

static void on_acct_clear_avatar(GtkWidget *b, gpointer d) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)d;
    char p1[600], p2[600], p3[600];
    snprintf(p1, sizeof(p1), "%s/.face", hs->home_dir);
    snprintf(p2, sizeof(p2), "%s/.face.icon", hs->home_dir);
    snprintf(p3, sizeof(p3), "/var/cache/hikmah-greeter/avatars/%s", hs->user_name);
    unlink(p1); unlink(p2); unlink(p3);
    if (g_acct_avatar_da) gtk_widget_queue_draw(g_acct_avatar_da);
    hs_show_alert(hs, GTK_MESSAGE_INFO, "Profile Photo Removed",
                  "Reverted to clean bold initial avatar on Lock Screen.");
}

static void on_acct_change_name(GtkWidget *b, gpointer d) {
    HikmahSettings *hs = (HikmahSettings *)d;
    GtkWindow *parent = GTK_WINDOW(gtk_widget_get_toplevel(b));
    GtkWidget *dlg = gtk_dialog_new_with_buttons(
        "Change Display Name", parent, GTK_DIALOG_MODAL | GTK_DIALOG_DESTROY_WITH_PARENT,
        "Cancel", GTK_RESPONSE_CANCEL, "Save Name", GTK_RESPONSE_OK, NULL);
    GtkWidget *box = gtk_dialog_get_content_area(GTK_DIALOG(dlg));
    gtk_container_set_border_width(GTK_CONTAINER(box), 14);
    gtk_box_set_spacing(GTK_BOX(box), 8);

    GtkWidget *lbl = gtk_label_new("Enter your display name (shown on Lock Screen & Login):");
    gtk_label_set_xalign(GTK_LABEL(lbl), 0.0f);
    GtkWidget *ent = gtk_entry_new();
    char cur[128] = "";
    acct_read_fullname(hs, cur, sizeof(cur));
    gtk_entry_set_text(GTK_ENTRY(ent), cur);
    gtk_entry_set_activates_default(GTK_ENTRY(ent), TRUE);
    gtk_dialog_set_default_response(GTK_DIALOG(dlg), GTK_RESPONSE_OK);

    gtk_box_pack_start(GTK_BOX(box), lbl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(box), ent, FALSE, FALSE, 0);
    gtk_widget_show_all(dlg);

    if (gtk_dialog_run(GTK_DIALOG(dlg)) == GTK_RESPONSE_OK) {
        const char *nn = gtk_entry_get_text(GTK_ENTRY(ent));
        if (nn && nn[0]) {
            gchar *qn = g_shell_quote(nn);
            gchar *qu = g_shell_quote(hs->user_name);
            gchar *cmd = g_strdup_printf(
                "pkexec usermod -c %s %s >/dev/null 2>&1 || chfn -f %s %s >/dev/null 2>&1",
                qn, qu, qn, qu);
            int rc = system(cmd);
            g_free(cmd); g_free(qn); g_free(qu);
            if (rc == 0) {
                if (g_acct_name_lbl) {
                    char nb[192];
                    snprintf(nb, sizeof(nb), "%s  (@%s)", nn, hs->user_name);
                    gtk_label_set_text(GTK_LABEL(g_acct_name_lbl), nb);
                }
                if (g_acct_avatar_da) gtk_widget_queue_draw(g_acct_avatar_da);
                hs_show_alert(hs, GTK_MESSAGE_INFO, "Display Name Updated",
                              "Display name updated for Lock Screen & Login!");
            } else {
                hs_show_alert(hs, GTK_MESSAGE_ERROR, "Update Cancelled",
                              "Could not update display name (authentication cancelled).");
            }
        }
    }
    gtk_widget_destroy(dlg);
}

static void on_acct_open_mugshot(GtkWidget *b, gpointer d) {
    (void)b;
    HikmahSettings *hs = (HikmahSettings *)d;
    (void)hs;
    hs_spawn_bg("sh -c 'mugshot; [ -r \"$HOME/.face\" ] && /usr/local/bin/hikmah-set-avatar \"$HOME/.face\" >/dev/null 2>&1 || true'");
}
"""

anchor_hdr = "/* ==================== 4. ACCOUNTS & BACKUP ==================== */"
assert anchor_hdr in s, "ACCOUNTS & BACKUP anchor not found in page_system.c!"
s = s.replace(anchor_hdr, anchor_hdr + "\n" + prof_code, 1)

anchor_row = "    gtk_box_pack_start(GTK_BOX(c1), hs_make_row_text(hs->user_name, sub), FALSE, FALSE, 0);"
assert anchor_row in s, "c1 user_name row anchor not found in page_system.c!"

prof_ui = r"""    /* Live Circular Avatar + Display Name Header */
    GtkWidget *prof_hdr = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 14);
    g_acct_avatar_da = gtk_drawing_area_new();
    gtk_widget_set_size_request(g_acct_avatar_da, 64, 64);
    gtk_widget_set_valign(g_acct_avatar_da, GTK_ALIGN_CENTER);
    g_signal_connect(g_acct_avatar_da, "draw", G_CALLBACK(on_acct_avatar_draw), hs);

    GtkWidget *prof_meta = gtk_box_new(GTK_ORIENTATION_VERTICAL, 3);
    gtk_widget_set_valign(prof_meta, GTK_ALIGN_CENTER);
    char cur_fn[128] = "", fn_lbl[200];
    acct_read_fullname(hs, cur_fn, sizeof(cur_fn));
    snprintf(fn_lbl, sizeof(fn_lbl), "%s  (@%s)", cur_fn, hs->user_name);
    g_acct_name_lbl = gtk_label_new(fn_lbl);
    gtk_label_set_xalign(GTK_LABEL(g_acct_name_lbl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(g_acct_name_lbl), "hs-row-title");
    GtkWidget *prof_sub = gtk_label_new(sub);
    gtk_label_set_xalign(GTK_LABEL(prof_sub), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(prof_sub), "hs-row-sub");
    gtk_box_pack_start(GTK_BOX(prof_meta), g_acct_name_lbl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(prof_meta), prof_sub, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(prof_hdr), g_acct_avatar_da, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(prof_hdr), prof_meta, TRUE, TRUE, 0);
    gtk_box_pack_start(GTK_BOX(c1), prof_hdr, FALSE, FALSE, 4);

    /* Profile Photo & Display Name Buttons */
    GtkWidget *prof_btns = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    GtkWidget *b_av   = gtk_button_new_with_label("Change Profile Photo");
    GtkWidget *b_rmav = gtk_button_new_with_label("Remove Photo");
    GtkWidget *b_name = gtk_button_new_with_label("Change Name");
    g_signal_connect(b_av,   "clicked", G_CALLBACK(on_acct_set_avatar),   hs);
    g_signal_connect(b_rmav, "clicked", G_CALLBACK(on_acct_clear_avatar), hs);
    g_signal_connect(b_name, "clicked", G_CALLBACK(on_acct_change_name),  hs);
    gtk_box_pack_start(GTK_BOX(prof_btns), b_av,   FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(prof_btns), b_rmav, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(prof_btns), b_name, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(c1), prof_btns, FALSE, FALSE, 4);

    /* Official XFCE User Profile (Mugshot) Launcher */
    gtk_box_pack_start(GTK_BOX(c1), hs_make_drill_row(
        "avatar-default-symbolic", "XFCE User Profile (About Me)",
        "Official XFCE profile manager (photo, full name & user details)",
        NULL, G_CALLBACK(on_acct_open_mugshot), hs), FALSE, FALSE, 4);"""

s = s.replace(anchor_row, prof_ui, 1)
open(p, "w").write(s)
print("  [OK] Injected Native Profile Photo/Name Card + XFCE Mugshot into Accounts & Backup!")
PY_PROF

# 3. Compile, Package hikmah-settings v2.1.6 (.deb) & Install
echo "[3/4] Compiling & installing hikmah-settings v${SET_VER}..."
make -C "$SRC_SET" clean >/dev/null && make -C "$SRC_SET"

SET_BIN="$SRC_SET/hikmah-settings"
OLD_SET_DEB=$(ls -1 "$STORE_DIR"/deb/hikmah-settings_*.deb "$DEB_OUT_DIR"/hikmah-settings_*.deb 2>/dev/null | head -n 1 || true)
SET_DEB=""
if [ -x "$SET_BIN" ] && [ -n "$OLD_SET_DEB" ]; then
    mkdir -p "$WORK/set_deb" "$DEB_OUT_DIR" "$STORE_DIR/deb"
    dpkg-deb -R "$OLD_SET_DEB" "$WORK/set_deb"
    cp -f "$SET_BIN" "$WORK/set_deb/usr/bin/hikmah-settings"
    chmod 755 "$WORK/set_deb/usr/bin/hikmah-settings"
    sed -i "s|^Version:.*|Version: ${SET_VER}|" "$WORK/set_deb/DEBIAN/control"
    rm -f "$DEB_OUT_DIR"/hikmah-settings_*.deb "$STORE_DIR/deb"/hikmah-settings_*.deb
    SET_DEB="$DEB_OUT_DIR/hikmah-settings_${SET_VER}_amd64.deb"
    sudo dpkg-deb --build --root-owner-group "$WORK/set_deb" "$SET_DEB" >/dev/null
    sudo chown "$USER:$USER" "$SET_DEB"
    cp -f "$SET_DEB" "/tmp/hikmah-settings-inst-$$.deb"
    sudo apt-get install -y --reinstall "/tmp/hikmah-settings-inst-$$.deb" >/dev/null
    cp -f "$SET_DEB" "$STORE_DIR/deb/"
    echo "  [OK] Installed & packaged hikmah-settings v${SET_VER}!"
elif [ -x "$SET_BIN" ]; then
    sudo cp -f "$SET_BIN" /usr/bin/hikmah-settings
    echo "  [OK] Installed /usr/bin/hikmah-settings"
fi

# 4. Publish to Hikmah Store & Selective GitHub Sync
echo "[4/4] Publishing & syncing hikmah-settings v${SET_VER} to GitHub..."
if [ -d "$STORE_DIR" ] && [ -n "$SET_DEB" ]; then
    mkdir -p "$STORE_DIR/apps/hikmah-settings/src"
    cp -f "$SRC_SET/page_system.c" "$SRC_SET/page_display_style.c" "$STORE_DIR/apps/hikmah-settings/src/" 2>/dev/null || true
    if [ -x "$SCRIPTS_DIR/store-publish.sh" ]; then
        ST_S="$WORK/h_set"
        mkdir -p "$ST_S/usr/bin"
        cp -f "$SET_BIN" "$ST_S/usr/bin/hikmah-settings"
        bash "$SCRIPTS_DIR/store-publish.sh" "hikmah-settings" "Hikmah Settings" "${SET_VER}" "System" \
            "libgtk-3-0, mugshot" \
            "One UI System Settings with Live Lock-Wallpaper Sync, User Profile Photo, Display Name & XFCE Mugshot" \
            "$ST_S" --no-push >/dev/null
    fi
fi

if [ -d "$V2_DIR/.git" ]; then
    cd "$V2_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git add -- src/hikmah-settings/page_system.c config/default-thirdparty-apps.list \
               overlay/usr/share/hikmah/core/default-thirdparty-apps.list \
               scripts/settings-user-profile.sh 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Hikmah Settings v${SET_VER}: Native Profile Photo Picker, Display Name Changer & Official XFCE User Profile (Mugshot)"
    git push -u origin main
    echo "  [OK] hikmah-v2 -> $(git log -1 --oneline)"
fi

if [ -d "$STORE_DIR/.git" ]; then
    cd "$STORE_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git add -- deb/hikmah-settings_${SET_VER}_amd64.deb pool/hikmah-settings_${SET_VER}_amd64.hik \
               apps/hikmah-settings/src/ default-thirdparty-apps.list catalog.json README.md 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Hikmah Settings v${SET_VER} (User Profile Photo, Display Name & Mugshot)"
    git push -u origin main
    echo "  [OK] hikmahstore -> $(git log -1 --oneline)"
fi

echo "=================================================================="
echo "  HIKMAH SETTINGS v${SET_VER} LIVE & SYNCED!"
echo "  Open: hikmah-settings -> Accounts and backup"
echo "  -> Change Profile Photo | Remove Photo | Change Name | XFCE Mugshot!"
echo "=================================================================="
