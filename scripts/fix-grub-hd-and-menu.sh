#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
STORE_DIR="$HOME/hikmahstore"
OV="$V2_DIR/overlay"
DEB_OUT="$V2_DIR/out/debs"
SRC_GRUB="$V2_DIR/src/hikmah-grub-theme"
SRC_TB="$V2_DIR/src/hikmah-taskbar"
ISO_SH="$V2_DIR/iso-builder/build-hikmah-iso.sh"
GRUB_DIR="/boot/grub/themes/hikmah-grub"

WORK="/tmp/hikmah-hd-menu-$$"
cleanup() { set +e; rm -rf "$WORK" /tmp/hikmah-hd-*.deb 2>/dev/null || true; }
trap cleanup EXIT
mkdir -p "$WORK" "$SRC_GRUB" "$OV$GRUB_DIR" "$OV/usr/local/share/applications" "$DEB_OUT" "$STORE_DIR/deb"

sudo -v
echo "=================================================================="
echo "  HIKMAH OS 2.0 — HD GRUB2 THEME v1.1.0 + START MENU CLEANUP"
echo "=================================================================="

# 1. Build Crisp Full-HD GRUB2 Theme v1.1.0 (3-Slice Pill + 9-Slice Card + Crisp PF2 Fonts)
echo "[1/4] Building Crisp Full-HD GRUB2 Theme v1.1.0..."
rm -f "$OV$GRUB_DIR"/*.png "$OV$GRUB_DIR"/*.pf2

cat << 'GRUB_HD_C' > "$SRC_GRUB/gen_grub.c"
#include <cairo.h>
#include <math.h>
#include <pango/pangocairo.h>
#include <stdio.h>

static void rr(cairo_t *c, double x, double y, double w, double h, double r) {
    cairo_new_sub_path(c);
    cairo_arc(c, x + w - r, y + r,     r, -M_PI * 0.5, 0);
    cairo_arc(c, x + w - r, y + h - r, r, 0,           M_PI * 0.5);
    cairo_arc(c, x + r,     y + h - r, r, M_PI * 0.5,  M_PI);
    cairo_arc(c, x + r,     y + r,     r, M_PI,        M_PI * 1.5);
    cairo_close_path(c);
}

static void draw_txt(cairo_t *c, const char *t, const char *f, double y,
                     double r, double g, double b, double a) {
    PangoLayout *l = pango_cairo_create_layout(c);
    PangoFontDescription *fd = pango_font_description_from_string(f);
    pango_layout_set_font_description(l, fd);
    pango_layout_set_text(l, t, -1);
    int w = 0, h = 0;
    pango_layout_get_pixel_size(l, &w, &h);
    cairo_set_source_rgba(c, r, g, b, a);
    cairo_move_to(c, (1920.0 - w) * 0.5, y);
    pango_cairo_show_layout(c, l);
    pango_font_description_free(fd);
    g_object_unref(l);
}

static void save_png(cairo_surface_t *s, cairo_t *c, const char *dir, const char *name) {
    char p[512];
    snprintf(p, sizeof(p), "%s/%s", dir, name);
    cairo_destroy(c);
    cairo_surface_write_to_png(s, p);
    cairo_surface_destroy(s);
}

static void make_select_slices(const char *dir) {
    const int W = 120, H = 48, CAP = 14;
    cairo_surface_t *full = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, W, H);
    cairo_t *c = cairo_create(full);
    cairo_set_antialias(c, CAIRO_ANTIALIAS_BEST);

    rr(c, 1.5, 2.5, W - 3.0, H - 5.0, 10.0);
    cairo_pattern_t *g = cairo_pattern_create_linear(0, 2, 0, H - 2);
    cairo_pattern_add_color_stop_rgba(g, 0.0, 0.04, 0.56, 0.88, 0.42);
    cairo_pattern_add_color_stop_rgba(g, 1.0, 0.01, 0.36, 0.66, 0.36);
    cairo_set_source(c, g);
    cairo_fill_preserve(c);
    cairo_pattern_destroy(g);
    cairo_set_source_rgba(c, 0.30, 0.82, 1.00, 0.78);
    cairo_set_line_width(c, 1.5);
    cairo_stroke(c);
    cairo_destroy(c);

    cairo_surface_t *sw = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, CAP, H);
    c = cairo_create(sw); cairo_set_source_surface(c, full, 0, 0); cairo_paint(c);
    save_png(sw, c, dir, "select_w.png");

    cairo_surface_t *sc = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, 32, H);
    c = cairo_create(sc); cairo_set_source_surface(c, full, -CAP, 0); cairo_paint(c);
    save_png(sc, c, dir, "select_c.png");

    cairo_surface_t *se = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, CAP, H);
    c = cairo_create(se); cairo_set_source_surface(c, full, -(W - CAP), 0); cairo_paint(c);
    save_png(se, c, dir, "select_e.png");

    cairo_surface_destroy(full);
}

static void make_menu_slices(const char *dir) {
    const int S = 96, R = 16;
    cairo_surface_t *full = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, S, S);
    cairo_t *c = cairo_create(full);
    cairo_set_antialias(c, CAIRO_ANTIALIAS_BEST);

    rr(c, 1.0, 1.0, S - 2.0, S - 2.0, 14.0);
    cairo_set_source_rgba(c, 0.055, 0.085, 0.155, 0.82);
    cairo_fill_preserve(c);
    cairo_set_source_rgba(c, 0.35, 0.55, 0.80, 0.22);
    cairo_set_line_width(c, 1.2);
    cairo_stroke(c);
    cairo_destroy(c);

    struct { const char *n; int x, y, w, h; } parts[9] = {
        { "menu_nw.png", 0,     0,     R,         R         },
        { "menu_n.png",  R,     0,     S - 2 * R, R         },
        { "menu_ne.png", S - R, 0,     R,         R         },
        { "menu_w.png",  0,     R,     R,         S - 2 * R },
        { "menu_c.png",  R,     R,     S - 2 * R, S - 2 * R },
        { "menu_e.png",  S - R, R,     R,         S - 2 * R },
        { "menu_sw.png", 0,     S - R, R,         R         },
        { "menu_s.png",  R,     S - R, S - 2 * R, R         },
        { "menu_se.png", S - R, S - R, R,         R         }
    };
    for (int i = 0; i < 9; i++) {
        cairo_surface_t *p = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, parts[i].w, parts[i].h);
        c = cairo_create(p);
        cairo_set_source_surface(c, full, -parts[i].x, -parts[i].y);
        cairo_paint(c);
        save_png(p, c, dir, parts[i].n);
    }
    cairo_surface_destroy(full);
}

int main(int ac, char **av) {
    if (ac < 2) return 1;
    const char *dir = av[1];

    cairo_surface_t *s = cairo_image_surface_create(CAIRO_FORMAT_RGB24, 1920, 1080);
    cairo_t *c = cairo_create(s);
    cairo_set_antialias(c, CAIRO_ANTIALIAS_BEST);

    cairo_pattern_t *bg = cairo_pattern_create_linear(0, 0, 0, 1080);
    cairo_pattern_add_color_stop_rgb(bg, 0.0, 0.020, 0.036, 0.082);
    cairo_pattern_add_color_stop_rgb(bg, 0.6, 0.024, 0.048, 0.105);
    cairo_pattern_add_color_stop_rgb(bg, 1.0, 0.010, 0.018, 0.042);
    cairo_set_source(c, bg); cairo_paint(c); cairo_pattern_destroy(bg);

    cairo_pattern_t *gl = cairo_pattern_create_radial(960, 210, 15, 960, 210, 480);
    cairo_pattern_add_color_stop_rgba(gl, 0.0, 0.05, 0.54, 0.94, 0.24);
    cairo_pattern_add_color_stop_rgba(gl, 1.0, 0.0, 0.0, 0.0, 0.0);
    cairo_set_source(c, gl); cairo_paint(c); cairo_pattern_destroy(gl);

    draw_txt(c, "Hikmah OS 2.0", "Sans Bold 44", 156, 0.97, 0.99, 1.0, 0.98);
    draw_txt(c, "Zahida Edition  •  Powered by Debian", "Sans 16", 228, 0.62, 0.72, 0.84, 0.88);
    rr(c, 880, 272, 160, 3.5, 1.75);
    cairo_set_source_rgba(c, 0.22, 0.78, 0.99, 0.88); cairo_fill(c);
    draw_txt(c, "↑ / ↓ Select OS   •   Enter Boot   •   E Edit   •   C GRUB Shell",
             "Sans 13", 1004, 0.60, 0.70, 0.82, 0.78);
    save_png(s, c, dir, "background.png");

    make_select_slices(dir);
    make_menu_slices(dir);
    return 0;
}
GRUB_HD_C

gcc -O2 -Wall -Wextra "$SRC_GRUB/gen_grub.c" -o "$WORK/gen_grub" $(pkg-config --cflags --libs pangocairo) -lm
"$WORK/gen_grub" "$OV$GRUB_DIR"

FONT_R=$(find /usr/share/fonts -name "DejaVuSans.ttf" 2>/dev/null | head -n 1 || true)
FONT_B=$(find /usr/share/fonts -name "DejaVuSans-Bold.ttf" 2>/dev/null | head -n 1 || true)
if command -v grub-mkfont >/dev/null 2>&1 && [ -n "$FONT_R" ]; then
    grub-mkfont -s 20 -n "HikmahUI"      -o "$OV$GRUB_DIR/hikmah-20.pf2" "$FONT_R"
    grub-mkfont -s 16 -n "HikmahUI Bold" -o "$OV$GRUB_DIR/hikmah-16.pf2" "${FONT_B:-$FONT_R}"
    echo "  [OK] Generated crisp PF2 fonts: hikmah-20.pf2 & hikmah-16.pf2"
fi

cat << 'TH_HD_EOF' > "$OV$GRUB_DIR/theme.txt"
# Hikmah OS 2.0 (Zahida) — Crisp Full-HD Dark Minimal GRUB2 Theme v1.1.0
title-text: ""
desktop-image: "background.png"
desktop-image-scale-method: "crop"
desktop-image-h-align: "center"
desktop-image-v-align: "center"
desktop-color: "#050914"
terminal-font: "HikmahUI Regular 20"

+ boot_menu {
    left = 26%
    top = 34%
    width = 48%
    height = 38%
    item_font = "HikmahUI Regular 20"
    item_color = "#cbd5e1"
    selected_item_color = "#ffffff"
    item_height = 48
    item_padding = 14
    item_spacing = 10
    selected_item_pixmap_style = "select_*.png"
    menu_pixmap_style = "menu_*.png"
    scrollbar = false
}

+ label {
    id = "__timeout__"
    left = 26%
    top = 77%
    width = 48%
    align = "center"
    font = "HikmahUI Bold Regular 16"
    color = "#38bdf8"
    text = "Booting Hikmah OS in %d seconds..."
}
TH_HD_EOF

mkdir -p "$WORK/gdeb/DEBIAN" "$WORK/gdeb$GRUB_DIR"
cp -a "$OV$GRUB_DIR"/. "$WORK/gdeb$GRUB_DIR/" && chmod 644 "$WORK/gdeb$GRUB_DIR"/*
cat << CTRL_G > "$WORK/gdeb/DEBIAN/control"
Package: hikmah-grub-theme
Version: 1.1.0
Section: admin
Priority: optional
Architecture: all
Maintainer: Cobra Golem Tech <linux@cobragolem.in>
Depends: grub2-common | grub-common
Description: Hikmah OS 2.0 (Zahida) Crisp Full-HD GRUB2 Theme (3-Slice Pill + 9-Slice Card + PF2 Fonts)
CTRL_G
rm -f "$DEB_OUT"/hikmah-grub-theme_*.deb "$STORE_DIR/deb"/hikmah-grub-theme_*.deb
sudo dpkg-deb --build --root-owner-group "$WORK/gdeb" "$DEB_OUT/hikmah-grub-theme_1.1.0_all.deb" >/dev/null
sudo chown "$USER:$USER" "$DEB_OUT/hikmah-grub-theme_1.1.0_all.deb"
cp -f "$DEB_OUT/hikmah-grub-theme_1.1.0_all.deb" /tmp/hikmah-hd-grub.deb
sudo apt-get install -y --reinstall /tmp/hikmah-hd-grub.deb >/dev/null
cp -f "$DEB_OUT/hikmah-grub-theme_1.1.0_all.deb" "$STORE_DIR/deb/"
echo "  [OK] Packaged & installed hikmah-grub-theme v1.1.0!"

# 2. Permanently Filter 'Hikmah Start Menu' & 'mpv Media Player' in hikmah-startmenu.c + .desktop (v2.9.3)
echo "[2/4] Filtering 'Hikmah Start Menu' & 'mpv Media Player' in hikmah-startmenu v2.9.3..."
if [ -f "$SRC_TB/hikmah-startmenu.c" ]; then
    python3 - "$SRC_TB/hikmah-startmenu.c" << 'PY_SM_HIDE'
import re, sys

p = sys.argv[1]
s = open(p).read()

if "hikmah_is_hidden_app" not in s:
    helper = (
        'static bool hikmah_is_hidden_app(const char *id, const char *name) {\n'
        '    if (id && (strcasestr(id, "hikmah-startmenu") || strcasestr(id, "hikmah-start-menu") ||\n'
        '               strcasestr(id, "hikmah-taskbar") || strcasestr(id, "hikmah-panel") ||\n'
        '               strcasestr(id, "hikmah-controlcenter") || strcasecmp(id, "mpv.desktop") == 0 ||\n'
        '               strcasecmp(id, "mpv") == 0 || strcasestr(id, "xfce-workspaces"))) return true;\n'
        '    if (name && (strcasecmp(name, "Hikmah Start Menu") == 0 ||\n'
        '                 strcasecmp(name, "mpv Media Player") == 0 ||\n'
        '                 strcasecmp(name, "Workspaces") == 0)) return true;\n'
        '    return false;\n'
        '}\n\n'
    )
    if '#include "hikmah-taskbar.h"' in s:
        s = s.replace('#include "hikmah-taskbar.h"', '#include "hikmah-taskbar.h"\n\n' + helper, 1)
    else:
        s = helper + s

    m_ai = re.search(r'(const char \*([a-zA-Z0-9_]+)\s*=\s*g_app_info_get_name\(([a-zA-Z0-9_]+)\);)', s)
    if m_ai:
        var_nm, var_ai = m_ai.group(2), m_ai.group(3)
        hook = (
            f"{m_ai.group(1)}\n"
            f"        const char *_hid = g_app_info_get_id({var_ai});\n"
            f"        if (hikmah_is_hidden_app(_hid, {var_nm})) continue;"
        )
        s = s.replace(m_ai.group(1), hook, 1)
        print("  [OK] Hooked hikmah_is_hidden_app() into hikmah-startmenu.c!")
    open(p, "w").write(s)
else:
    print("  [OK] hikmah-startmenu.c filter already present.")
PY_SM_HIDE

    if make -C "$SRC_TB" clean >/dev/null 2>&1 && make -C "$SRC_TB"; then
        SM_VER="2.9.3"
        for pkg in hikmah-taskbar hikmah-startmenu hikmah-controlcenter; do
            BIN="$SRC_TB/$pkg"
            OLD_D=$(ls -1 "$STORE_DIR/deb/${pkg}_"*.deb "$DEB_OUT/${pkg}_"*.deb 2>/dev/null | sort -V | tail -n 1 || true)
            if [ -x "$BIN" ] && [ -n "$OLD_D" ]; then
                WPKG="$WORK/$pkg"
                mkdir -p "$WPKG"
                dpkg-deb -R "$OLD_D" "$WPKG"
                if [ -f "$WPKG/usr/bin/$pkg" ]; then cp -f "$BIN" "$WPKG/usr/bin/$pkg" && chmod 755 "$WPKG/usr/bin/$pkg"
                else mkdir -p "$WPKG/usr/bin" && cp -f "$BIN" "$WPKG/usr/bin/$pkg" && chmod 755 "$WPKG/usr/bin/$pkg"; fi
                for df in "$WPKG"/usr/share/applications/*startmenu*.desktop "$WPKG"/usr/share/applications/*start-menu*.desktop; do
                    [ -f "$df" ] || continue
                    grep -q '^NoDisplay=' "$df" && sed -i 's|^NoDisplay=.*|NoDisplay=true|' "$df" || echo 'NoDisplay=true' >> "$df"
                done
                sed -i "s|^Version:.*|Version: ${SM_VER}|" "$WPKG/DEBIAN/control"
                rm -f "$DEB_OUT/${pkg}_"*.deb "$STORE_DIR/deb/${pkg}_"*.deb
                NEW_D="$DEB_OUT/${pkg}_${SM_VER}_amd64.deb"
                sudo dpkg-deb --build --root-owner-group "$WPKG" "$NEW_D" >/dev/null
                sudo chown "$USER:$USER" "$NEW_D"
                cp -f "$NEW_D" "/tmp/hikmah-hd-${pkg}.deb"
                sudo apt-get install -y --reinstall "/tmp/hikmah-hd-${pkg}.deb" >/dev/null
                cp -f "$NEW_D" "$STORE_DIR/deb/"
                echo "  [OK] Packaged & installed ${pkg} v${SM_VER}!"
            fi
        done
    else
        echo "  [WARN] make skipped in $SRC_TB — direct .desktop NoDisplay applied."
    fi
fi

for dfile in mpv.desktop hikmah-startmenu.desktop hikmah-start-menu.desktop xfce-workspaces-settings.desktop; do
    if [ -f "/usr/share/applications/$dfile" ]; then
        grep -q '^NoDisplay=' "/usr/share/applications/$dfile" \
            && sudo sed -i 's|^NoDisplay=.*|NoDisplay=true|' "/usr/share/applications/$dfile" \
            || echo 'NoDisplay=true' | sudo tee -a "/usr/share/applications/$dfile" >/dev/null
    fi
    printf '[Desktop Entry]\nType=Application\nName=%s\nNoDisplay=true\n' "${dfile%.desktop}" > "$OV/usr/local/share/applications/$dfile"
    sudo cp -f "$OV/usr/local/share/applications/$dfile" "/usr/local/share/applications/$dfile"
done
sudo update-desktop-database /usr/share/applications /usr/local/share/applications 2>/dev/null || true

# 3. Patch build-hikmah-iso.sh -> v4.2 (Full-HD 1920x1080 GRUB + Direct /usr/share/applications Hide)
echo "[3/4] Patching build-hikmah-iso.sh -> v4.2 (Full-HD GRUB + Direct Menu Hide)..."
if [ -f "$ISO_SH" ]; then
    python3 - "$ISO_SH" << 'PY_ISO_HD'
import sys

p = sys.argv[1]
s = open(p).read()

s = s.replace(
    "set gfxmode=1024x768x32,1280x720x32,1920x1080x32,auto",
    "set gfxmode=1920x1080x32,1920x1080,1600x900x32,1366x768x32,1280x800x32,1280x720x32,auto"
)

old_fload = (
    'if [ -f ($root)/boot/grub/themes/hikmah-grub/hikmah-18.pf2 ]; then\n'
    '    loadfont ($root)/boot/grub/themes/hikmah-grub/hikmah-18.pf2\n'
    'fi'
)
new_fload = (
    'if [ -f ($root)/boot/grub/themes/hikmah-grub/hikmah-20.pf2 ]; then\n'
    '    loadfont ($root)/boot/grub/themes/hikmah-grub/hikmah-20.pf2\n'
    'fi\n'
    'if [ -f ($root)/boot/grub/themes/hikmah-grub/hikmah-16.pf2 ]; then\n'
    '    loadfont ($root)/boot/grub/themes/hikmah-grub/hikmah-16.pf2\n'
    'fi'
)
if old_fload in s:
    s = s.replace(old_fload, new_fload, 1)

s = s.replace(
    '    grub-mkfont -s 18 -o "$STAGE/boot/grub/themes/hikmah-grub/hikmah-18.pf2" "$TTF_CH" 2>/dev/null || true',
    '    [ -f "$STAGE/boot/grub/themes/hikmah-grub/hikmah-20.pf2" ] || grub-mkfont -s 20 -n "HikmahUI" -o "$STAGE/boot/grub/themes/hikmah-grub/hikmah-20.pf2" "$TTF_CH" 2>/dev/null || true\n'
    '    [ -f "$STAGE/boot/grub/themes/hikmah-grub/hikmah-16.pf2" ] || grub-mkfont -s 16 -n "HikmahUI Bold" -o "$STAGE/boot/grub/themes/hikmah-grub/hikmah-16.pf2" "$TTF_CH" 2>/dev/null || true'
)

old_hide_end = '    fi\ndone\n\nmkdir -p /etc/skel/.config/xfce4'
new_hide_end = (
    '    fi\n'
    'done\n'
    'for df in /usr/share/applications/mpv.desktop /usr/share/applications/*startmenu*.desktop /usr/share/applications/*start-menu*.desktop /usr/share/applications/*workspaces*.desktop; do\n'
    '    [ -f "$df" ] || continue\n'
    '    grep -q "^NoDisplay=" "$df" && sed -i "s|^NoDisplay=.*|NoDisplay=true|" "$df" || echo "NoDisplay=true" >> "$df"\n'
    'done\n\n'
    'mkdir -p /etc/skel/.config/xfce4'
)
if "/usr/share/applications/mpv.desktop" not in s and old_hide_end in s:
    s = s.replace(old_hide_end, new_hide_end, 1)

open(p, "w").write(s)
print("  [OK] build-hikmah-iso.sh upgraded -> v4.2!")
PY_ISO_HD
fi

# 4. Push Everything Cleanly to BOTH GitHub Repos
echo "[4/4] Syncing HD GRUB2 Theme v1.1.0 + Menu Fixes to GitHub..."
cd "$V2_DIR"
git fetch origin main && git pull --rebase --autostash origin main || true
git add -- src/hikmah-grub-theme/ "overlay$GRUB_DIR/" src/hikmah-taskbar/ \
           overlay/usr/local/share/applications/ iso-builder/build-hikmah-iso.sh \
           scripts/fix-grub-hd-and-menu.sh 2>/dev/null || true
git diff --cached --quiet || git commit -m "HD GRUB2 Theme v1.1.0 (1920x1080 + 3-Slice Pill + Crisp PF2 Fonts) & Hide Start Menu / mpv Permanently (v2.9.3)"
git push -u origin main
echo "  [OK] hikmahos    -> $(git log -1 --oneline)"

cd "$STORE_DIR"
git fetch origin main && git pull --rebase --autostash origin main || true
git rm -q --ignore-unmatch deb/hikmah-grub-theme_1.0.0_all.deb \
    deb/hikmah-taskbar_2.9.2_amd64.deb deb/hikmah-startmenu_2.9.2_amd64.deb \
    deb/hikmah-controlcenter_2.9.2_amd64.deb 2>/dev/null || true
git add -- deb/*.deb 2>/dev/null || true
git diff --cached --quiet || git commit -m "Sync hikmah-grub-theme v1.1.0 (Full-HD) & hikmah-startmenu/taskbar/cc v2.9.3 (Hide StartMenu/mpv)"
git push -u origin main
echo "  [OK] hikmahstore -> $(git log -1 --oneline)"

echo "=================================================================="
echo "  HD GRUB2 THEME v1.1.0 + MENU CLEANUP SYNCED TO GITHUB!"
echo "=================================================================="
