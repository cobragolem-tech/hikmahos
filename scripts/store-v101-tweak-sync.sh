#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
SRC_STORE="$V2_DIR/src/hikmah-store"
OVERLAY_DIR="$V2_DIR/overlay"
DEB_OUT_DIR="$V2_DIR/out/debs"
SCRIPTS_DIR="$V2_DIR/scripts"
STORE_DIR="$HOME/hikmahstore"
ST_VER="1.0.1"

WORK="/tmp/hikmah-store-v101-$$"
ST_DEB="$WORK/deb"
ST_HIK="$WORK/hik"
cleanup() {
    set +e
    rm -rf "$WORK" /tmp/hikmah-store-install-$$.deb 2>/dev/null || true
}
trap cleanup EXIT

[ -f "$SRC_STORE/hikmah-store.h" ] && [ -f "$SRC_STORE/hs_icons.c" ] && \
[ -f "$SRC_STORE/hs_backend.c" ] && [ -f "$SRC_STORE/hs_store_ui.c" ] || {
    echo "[ERROR] $SRC_STORE source files nahi mile! Pehle git pull karo ya store-p1/p2/p3 run karo."; exit 1;
}

# 1. Patch hikmah-store -> v1.0.1
python3 - "$SRC_STORE" "$ST_VER" << 'PY_ST_101'
import os, re, sys

d, ver = sys.argv[1], sys.argv[2]
hp = os.path.join(d, "hikmah-store.h")
ip = os.path.join(d, "hs_icons.c")
bp = os.path.join(d, "hs_backend.c")
up = os.path.join(d, "hs_store_ui.c")

# ---- A. hikmah-store.h ----
h = open(hp).read()
h = re.sub(r'#define HSTORE_VER\s+"[^"]+"', f'#define HSTORE_VER            "{ver}"', h, count=1)
h = h.replace(
    "GtkWidget *hstore_make_app_badge_icon(const char *pkg_id, const char *category);",
    "GtkWidget *hstore_make_app_badge_icon(const StoreApp *app, const char *pkg_id, const char *category);",
    1
)
open(hp, "w").write(h)

# ---- B. hs_icons.c (5-Tier Smart Icon Loader) ----
ic = open(ip).read()
anchor = "GtkWidget *hstore_make_app_badge_icon("
idx = ic.find(anchor)
assert idx != -1, "hstore_make_app_badge_icon not found in hs_icons.c!"

new_badge_fn = r"""static bool read_desktop_icon_name(const char *pkg_id, char *out, size_t n) {
    char dpath[256];
    snprintf(dpath, sizeof(dpath), "/usr/share/applications/%s.desktop", pkg_id);
    FILE *f = fopen(dpath, "r");
    if (!f) return false;
    char ln[256];
    bool ok = false;
    while (fgets(ln, sizeof(ln), f)) {
        if (strncmp(ln, "Icon=", 5) == 0) {
            ln[strcspn(ln, "\r\n")] = '\0';
            if (ln[5]) { snprintf(out, n, "%s", ln + 5); ok = true; break; }
        }
    }
    fclose(f);
    return ok;
}

static GtkWidget *try_load_svg_file(const char *path) {
    if (!path || !path[0] || access(path, R_OK) != 0) return NULL;
    GdkPixbuf *pb = gdk_pixbuf_new_from_file_at_scale(path, 42, 42, TRUE, NULL);
    if (!pb) return NULL;
    GtkWidget *img = gtk_image_new_from_pixbuf(pb);
    g_object_unref(pb);
    return img;
}

static GtkWidget *try_load_theme_icon(GtkIconTheme *th, const char *name) {
    if (!th || !name || !name[0]) return NULL;
    if (name[0] == '/') return try_load_svg_file(name);
    if (!gtk_icon_theme_has_icon(th, name)) return NULL;
    GdkPixbuf *pb = gtk_icon_theme_load_icon(th, name, 42, GTK_ICON_LOOKUP_FORCE_SIZE, NULL);
    if (!pb) return NULL;
    GtkWidget *img = gtk_image_new_from_pixbuf(pb);
    g_object_unref(pb);
    return img;
}

GtkWidget *hstore_make_app_badge_icon(const StoreApp *app, const char *pkg_id, const char *category) {
    GtkIconTheme *th = gtk_icon_theme_get_default();
    GtkWidget *w = NULL;

    if (pkg_id && pkg_id[0]) {
        /* 1. Direct system SVG/PNG paths */
        char p[768];
        snprintf(p, sizeof(p), "/usr/share/icons/hicolor/scalable/apps/%s.svg", pkg_id);
        if ((w = try_load_svg_file(p))) return w;
        snprintf(p, sizeof(p), "/usr/share/pixmaps/%s.svg", pkg_id);
        if ((w = try_load_svg_file(p))) return w;
        snprintf(p, sizeof(p), "/usr/share/pixmaps/%s.png", pkg_id);
        if ((w = try_load_svg_file(p))) return w;

        /* 2. Theme icon by pkg_id */
        if ((w = try_load_theme_icon(th, pkg_id))) return w;

        /* 3. Icon= from installed .desktop (fixes Calculator, Notes, Settings, etc.) */
        char desk_ic[160] = "";
        if (read_desktop_icon_name(pkg_id, desk_ic, sizeof(desk_ic))) {
            if ((w = try_load_theme_icon(th, desk_ic))) return w;
        }

        /* 4. Cached GitHub SVG or local ~/hikmahstore source SVG (works for UNINSTALLED apps!) */
        if (app) {
            snprintf(p, sizeof(p), "%s/icons/%s.svg", app->cache_dir, pkg_id);
            if ((w = try_load_svg_file(p))) return w;
            snprintf(p, sizeof(p), "%s/apps/%s/src/%s.svg", app->local_store, pkg_id, pkg_id);
            if ((w = try_load_svg_file(p))) return w;
        }
    }

    /* 5. Fallback crisp Cairo vector category icon */
    StoreIconKind k = ST_IC_UTILS;
    if (category && strcasestr(category, "system")) k = ST_IC_SYSTEM;
    else if (category && (strcasestr(category, "media") || strcasestr(category, "graphic"))) k = ST_IC_MEDIA;
    return hstore_make_icon(k, 32);
}
"""

ic = ic[:idx] + new_badge_fn
open(ip, "w").write(ic)

# ---- C. hs_backend.c (Cache-busting catalog.json + Auto-cache SVG icons from GitHub) ----
be = open(bp).read()

old_curl = """    snprintf(cmd, sizeof(cmd),
             "curl -fsSL --connect-timeout 8 --max-time 15 '%s/catalog.json' -o '%s' 2>/dev/null",
             HSTORE_REPO_RAW, tmp_json);"""
new_curl = """    snprintf(cmd, sizeof(cmd),
             "curl -fsSL -H 'Cache-Control: no-cache' --connect-timeout 8 --max-time 15 '%s/catalog.json?t=%ld' -o '%s' 2>/dev/null",
             HSTORE_REPO_RAW, (long)time(NULL), tmp_json);"""
if old_curl in be:
    be = be.replace(old_curl, new_curl, 1)

if "hstore_cache_missing_icons" not in be:
    icon_cache_fn = r"""
static void hstore_cache_missing_icons(const StoreApp *app) {
    char idir[700];
    snprintf(idir, sizeof(idir), "%s/icons", app->cache_dir);
    mkdir(idir, 0755);

    for (int i = 0; i < app->app_cnt; i++) {
        const char *id = app->apps[i].id;
        char sys1[256], csvg[768];
        snprintf(sys1, sizeof(sys1), "/usr/share/icons/hicolor/scalable/apps/%s.svg", id);
        snprintf(csvg, sizeof(csvg), "%s/%s.svg", idir, id);
        if (access(sys1, R_OK) == 0 || access(csvg, R_OK) == 0) continue;

        char cmd[1024];
        snprintf(cmd, sizeof(cmd),
                 "curl -fsSL --connect-timeout 3 --max-time 6 '%s/apps/%s/src/%s.svg' -o '%s.tmp' 2>/dev/null "
                 "&& grep -qi '<svg' '%s.tmp' 2>/dev/null && mv -f '%s.tmp' '%s' || rm -f '%s.tmp'",
                 HSTORE_REPO_RAW, id, id, csvg, csvg, csvg, csvg, csvg);
        (void)system(cmd);
    }
}
"""
    be = be.replace("bool hstore_fetch_catalog(", icon_cache_fn + "\nbool hstore_fetch_catalog(", 1)
    be = be.replace(
        "    hstore_refresh_installed_state(app);\n    if (err_buf) snprintf(err_buf, err_n, online_ok ?",
        "    hstore_refresh_installed_state(app);\n    if (online_ok) hstore_cache_missing_icons(app);\n    if (err_buf) snprintf(err_buf, err_n, online_ok ?",
        1
    )

open(bp, "w").write(be)

# ---- D. hs_store_ui.c (Fix vertical card stretching + pass app to badge icon) ----
ui = open(up).read()

ui = ui.replace(
    "hstore_make_app_badge_icon(e->id, e->category)",
    "hstore_make_app_badge_icon(a, e->id, e->category)"
)

if "gtk_widget_set_valign(card, GTK_ALIGN_START);" not in ui:
    ui = ui.replace(
        'gtk_widget_set_size_request(card, 285, 146);',
        'gtk_widget_set_size_request(card, 290, 152);\n        gtk_widget_set_valign(card, GTK_ALIGN_START);',
        1
    )
    ui = ui.replace(
        'gtk_widget_set_size_request(card, 290, 148);',
        'gtk_widget_set_size_request(card, 290, 152);\n        gtk_widget_set_valign(card, GTK_ALIGN_START);',
        1
    )

if "gtk_widget_set_valign(app.apps_flow, GTK_ALIGN_START);" not in ui:
    ui = ui.replace(
        "gtk_flow_box_set_homogeneous(GTK_FLOW_BOX(app.apps_flow), TRUE);",
        "gtk_flow_box_set_homogeneous(GTK_FLOW_BOX(app.apps_flow), TRUE);\n"
        "    gtk_widget_set_valign(app.apps_flow, GTK_ALIGN_START);",
        1
    )

if "gtk_widget_set_vexpand(fbc, FALSE);" not in ui:
    ui = ui.replace(
        "gtk_flow_box_insert(GTK_FLOW_BOX(a->apps_flow), card, -1);",
        "gtk_flow_box_insert(GTK_FLOW_BOX(a->apps_flow), card, -1);\n"
        "        GtkWidget *fbc = gtk_widget_get_parent(card);\n"
        "        if (fbc) { gtk_widget_set_valign(fbc, GTK_ALIGN_START); gtk_widget_set_vexpand(fbc, FALSE); }",
        1
    )

open(up, "w").write(ui)
print("[OK] Patched hikmah-store -> v" + ver + " (No Card Stretching + 5-Tier Real Icons + Cache-Busted Live Sync)")
PY_ST_101

sudo -v
mkdir -p "$DEB_OUT_DIR" "$STORE_DIR/deb"

# 2. Compile hikmah-store v1.0.1 (Modular Host Build — fast & clean)
echo "[1/4] Compiling hikmah-store v${ST_VER}..."
make -C "$SRC_STORE" clean >/dev/null && make -C "$SRC_STORE"
BIN_SRC="$SRC_STORE/hikmah-store"

# 3. Build Essential/Protected .deb + .hik
echo "[2/4] Building hikmah-store_${ST_VER}_amd64.deb + .hik..."
mkdir -p "$ST_DEB/DEBIAN" "$ST_DEB/usr/bin" "$ST_DEB/usr/share/applications" "$ST_DEB/usr/share/icons/hicolor/scalable/apps"
cp -f "$BIN_SRC" "$ST_DEB/usr/bin/hikmah-store"
cp -f "$OVERLAY_DIR/usr/share/applications/hikmah-store.desktop" "$ST_DEB/usr/share/applications/"
cp -f "$SRC_STORE/hikmah-store.svg" "$ST_DEB/usr/share/icons/hicolor/scalable/apps/hikmah-store.svg"
chmod 755 "$ST_DEB/usr/bin/hikmah-store"
chmod 644 "$ST_DEB/usr/share/applications/hikmah-store.desktop" "$ST_DEB/usr/share/icons/hicolor/scalable/apps/hikmah-store.svg"

KB=$(du -sk --exclude=DEBIAN "$ST_DEB" | awk '{print $1}')
cat << CTRL_EOF > "$ST_DEB/DEBIAN/control"
Package: hikmah-store
Version: ${ST_VER}
Section: admin
Priority: required
Essential: yes
Protected: yes
Architecture: amd64
Installed-Size: ${KB}
Maintainer: Cobra Golem Tech <linux@cobragolem.in>
Depends: libgtk-3-0t64 | libgtk-3-0, curl
Recommends: pkexec
Description: Hikmah Store (v${ST_VER}) - Official Native GTK3 App Store with Auto-Icon Sync, Fixed Card Grid & Live GitHub Updates
CTRL_EOF
printf '#!/bin/sh\nset -e\nupdate-desktop-database /usr/share/applications 2>/dev/null || true\ngtk-update-icon-cache -f /usr/share/icons/hicolor 2>/dev/null || true\nexit 0\n' > "$ST_DEB/DEBIAN/postinst"
chmod 755 "$ST_DEB/DEBIAN/postinst"

rm -f "$DEB_OUT_DIR"/hikmah-store_*.deb "$STORE_DIR/deb"/hikmah-store_*.deb
STORE_DEB="$DEB_OUT_DIR/hikmah-store_${ST_VER}_amd64.deb"
sudo dpkg-deb --build --root-owner-group "$ST_DEB" "$STORE_DEB" >/dev/null
sudo chown "$USER:$USER" "$STORE_DEB"

# 4. Install on Host (via /tmp -> zero _apt notice)
echo "[3/4] Installing hikmah-store v${ST_VER} on Host..."
pkill -u "$USER" -x hikmah-store 2>/dev/null || true
cp -f "$STORE_DEB" "/tmp/hikmah-store-install-$$.deb"
sudo apt-get install -y --reinstall "/tmp/hikmah-store-install-$$.deb"
rm -f "/tmp/hikmah-store-install-$$.deb"

# 5. Publish to hikmahstore + Selective Sync ALL Current Modules to GitHub
echo "[4/4] Publishing hikmah-store v${ST_VER} & Syncing All Modules to GitHub..."
if [ -d "$STORE_DIR" ]; then
    mkdir -p "$STORE_DIR/deb" "$STORE_DIR/apps/hikmah-store/src"
    cp -f "$STORE_DEB" "$STORE_DIR/deb/"
    cp -f "$SRC_STORE/Makefile" "$SRC_STORE/hikmah-store.h" "$SRC_STORE/hs_icons.c" \
          "$SRC_STORE/hs_backend.c" "$SRC_STORE/hs_store_ui.c" "$SRC_STORE/hikmah-store.svg" \
          "$STORE_DIR/apps/hikmah-store/src/"
    if [ -x "$SCRIPTS_DIR/store-publish.sh" ]; then
        mkdir -p "$ST_HIK/usr/bin" "$ST_HIK/usr/share/applications" "$ST_HIK/usr/share/icons/hicolor/scalable/apps"
        cp -f "$BIN_SRC" "$ST_HIK/usr/bin/hikmah-store"
        cp -f "$OVERLAY_DIR/usr/share/applications/hikmah-store.desktop" "$ST_HIK/usr/share/applications/"
        cp -f "$SRC_STORE/hikmah-store.svg" "$ST_HIK/usr/share/icons/hicolor/scalable/apps/hikmah-store.svg"
        bash "$SCRIPTS_DIR/store-publish.sh" "hikmah-store" "Hikmah Store" "${ST_VER}" "System" \
            "libgtk-3-0, curl" "Official Native GTK3 App Store with Auto-Icon Sync, Fixed Card Grid & Live GitHub Updates" "$ST_HIK" --no-push >/dev/null
    fi
fi

# Refresh Nautilus extension backup into overlay before push
if [ -d "$HOME/.local/share/nautilus-python/extensions" ] && [ -n "$(ls -A "$HOME/.local/share/nautilus-python/extensions" 2>/dev/null)" ]; then
    mkdir -p "$OVERLAY_DIR/etc/skel/.local/share/nautilus-python/extensions"
    cp -a "$HOME/.local/share/nautilus-python/extensions"/. "$OVERLAY_DIR/etc/skel/.local/share/nautilus-python/extensions/"
fi

if [ -d "$V2_DIR/.git" ]; then
    cd "$V2_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git add -- \
        src/hikmah-store/ \
        src/hikmah-trash-watcher/hikmah-trash-watcher.c \
        overlay/usr/share/applications/hikmah-store.desktop \
        overlay/usr/share/icons/hicolor/scalable/apps/hikmah-mycomputer.svg \
        overlay/usr/share/icons/hicolor/scalable/apps/hikmah-trash-empty.svg \
        overlay/usr/share/icons/hicolor/scalable/apps/hikmah-trash-full.svg \
        overlay/usr/share/icons/hicolor/scalable/apps/hikmah-trash.svg \
        "overlay/etc/skel/Desktop/My PC.desktop" \
        "overlay/etc/skel/Desktop/Trash.desktop" \
        overlay/etc/skel/.local/share/dbus-1/services/ \
        overlay/etc/skel/.local/share/nautilus-python/extensions/ \
        overlay/etc/skel/.config/xfce4/helpers.rc \
        overlay/etc/xdg/autostart/hikmah-nautilus-service.desktop \
        overlay/etc/xdg/autostart/hikmah-fm-bridge.desktop \
        overlay/etc/xdg/autostart/hikmah-trash-watcher.desktop \
        overlay/usr/local/bin/hikmah-trash-open \
        overlay/usr/local/bin/hikmah-fm-bridge \
        config/default-thirdparty-apps.list \
        scripts/store-v101-tweak-sync.sh 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Hikmah Store v${ST_VER} (Fixed Card Height, 5-Tier Real Icons, Cache-Busted Live Sync) + Module Sync"
    git push -u origin main
    echo "  [OK] hikmah-v2 -> $(git log -1 --oneline)"
fi

if [ -d "$STORE_DIR/.git" ]; then
    cd "$STORE_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git rm -q --ignore-unmatch deb/hikmah-store_1.0.0_amd64.deb 2>/dev/null || true
    git add -- \
        catalog.json README.md default-thirdparty-apps.list \
        deb/hikmah-store_${ST_VER}_amd64.deb \
        pool/hikmah-store_${ST_VER}_amd64.hik \
        apps/hikmah-store/src/ \
        deb/hikmah-camera_1.0.1_amd64.deb \
        deb/hikmah-snip_1.0.3_amd64.deb 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Hikmah Store v${ST_VER} (Card Layout + Real Icons + Instant GitHub Sync)"
    git push -u origin main
    echo "  [OK] hikmahstore -> $(git log -1 --oneline)"
fi

echo "=================================================================="
echo "  HIKMAH STORE v${ST_VER} LIVE & ALL MODULES SYNCED TO GITHUB!"
echo "  Launch: hikmah-store &"
echo "=================================================================="
