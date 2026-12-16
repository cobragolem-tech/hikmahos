#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
STORE_DIR="$HOME/hikmahstore"
OVERLAY_DIR="$V2_DIR/overlay"
DEB_OUT_DIR="$V2_DIR/out/debs"
SCRIPTS_DIR="$V2_DIR/scripts"
SRC_PLY="$V2_DIR/src/hikmah-plymouth"
PLY_VER="1.0.0"
THEME_NAME="hikmah-boot"
THEME_DIR="/usr/share/plymouth/themes/$THEME_NAME"

WORK="/tmp/hikmah-ply-$$"
cleanup() { set +e; rm -rf "$WORK" /tmp/hikmah-plymouth-inst-$$.deb 2>/dev/null || true; }
trap cleanup EXIT
mkdir -p "$WORK" "$SRC_PLY" "$OVERLAY_DIR$THEME_DIR" "$DEB_OUT_DIR" "$STORE_DIR/deb"

sudo -v
echo "=================================================================="
echo "  HIKMAH OS 2.0 — ANDROID-STYLE BOOT ANIMATION (PLYMOUTH v${PLY_VER})"
echo "  ('Hikmah OS' + Neon Loading Bar + 'Powered by Debian')"
echo "=================================================================="

# 1. Install Plymouth + Script Engine + Pango/Cairo headers
echo "[1/5] Installing Plymouth & script theme engine..."
sudo apt-get update -qq
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y plymouth plymouth-themes libgtk-3-dev

# 2. Pure-C Pango+Cairo High-DPI Asset Generator
echo "[2/5] Generating crisp boot assets (Hikmah OS + 48 neon bar frames + Powered by Debian)..."
cat << 'GEN_C_EOF' > "$SRC_PLY/gen_assets.c"
#define _GNU_SOURCE
#include <cairo.h>
#include <math.h>
#include <pango/pangocairo.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void rrect(cairo_t *cr, double x, double y, double w, double h, double r) {
    if (r > h * 0.5) r = h * 0.5;
    if (r > w * 0.5) r = w * 0.5;
    cairo_new_sub_path(cr);
    cairo_arc(cr, x + w - r, y + r,     r, -M_PI * 0.5, 0);
    cairo_arc(cr, x + w - r, y + h - r, r, 0,           M_PI * 0.5);
    cairo_arc(cr, x + r,     y + h - r, r, M_PI * 0.5,  M_PI);
    cairo_arc(cr, x + r,     y + r,     r, M_PI,        M_PI * 1.5);
    cairo_close_path(cr);
}

static void render_text_png(const char *out_path, int w, int h,
                            const char *text, const char *font_desc,
                            double r, double g, double b, double a,
                            int glow) {
    cairo_surface_t *s = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, w, h);
    cairo_t *cr = cairo_create(s);
    cairo_set_operator(cr, CAIRO_OPERATOR_CLEAR);
    cairo_paint(cr);
    cairo_set_operator(cr, CAIRO_OPERATOR_OVER);

    if (glow) {
        cairo_pattern_t *gp = cairo_pattern_create_radial(w * 0.5, h * 0.52, 8, w * 0.5, h * 0.52, w * 0.44);
        cairo_pattern_add_color_stop_rgba(gp, 0.0, 0.14, 0.55, 0.98, 0.24);
        cairo_pattern_add_color_stop_rgba(gp, 0.55, 0.08, 0.32, 0.78, 0.08);
        cairo_pattern_add_color_stop_rgba(gp, 1.0, 0.0, 0.0, 0.0, 0.0);
        cairo_set_source(cr, gp);
        cairo_paint(cr);
        cairo_pattern_destroy(gp);
    }

    PangoLayout *lay = pango_cairo_create_layout(cr);
    PangoFontDescription *fd = pango_font_description_from_string(font_desc);
    pango_layout_set_font_description(lay, fd);
    pango_layout_set_text(lay, text, -1);

    int tw = 0, th = 0;
    pango_layout_get_pixel_size(lay, &tw, &th);
    double ox = (w - tw) * 0.5;
    double oy = (h - th) * 0.5;

    if (glow) {
        cairo_set_source_rgba(cr, 0.22, 0.74, 0.97, 0.28);
        for (int dx = -2; dx <= 2; dx += 2) {
            for (int dy = -2; dy <= 2; dy += 2) {
                cairo_move_to(cr, ox + dx, oy + dy);
                pango_cairo_show_layout(cr, lay);
            }
        }
    }

    cairo_set_source_rgba(cr, r, g, b, a);
    cairo_move_to(cr, ox, oy);
    pango_cairo_show_layout(cr, lay);

    pango_font_description_free(fd);
    g_object_unref(lay);
    cairo_destroy(cr);
    cairo_surface_write_to_png(s, out_path);
    cairo_surface_destroy(s);
}

static void render_powered_by(const char *out_path) {
    int w = 420, h = 64;
    cairo_surface_t *s = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, w, h);
    cairo_t *cr = cairo_create(s);
    cairo_set_operator(cr, CAIRO_OPERATOR_CLEAR);
    cairo_paint(cr);
    cairo_set_operator(cr, CAIRO_OPERATOR_OVER);

    PangoLayout *l1 = pango_cairo_create_layout(cr);
    PangoFontDescription *f1 = pango_font_description_from_string("Sans 13");
    pango_layout_set_font_description(l1, f1);
    pango_layout_set_text(l1, "Powered by ", -1);

    PangoLayout *l2 = pango_cairo_create_layout(cr);
    PangoFontDescription *f2 = pango_font_description_from_string("Sans Bold 14");
    pango_layout_set_font_description(l2, f2);
    pango_layout_set_text(l2, "Debian", -1);

    int w1 = 0, h1 = 0, w2 = 0, h2 = 0;
    pango_layout_get_pixel_size(l1, &w1, &h1);
    pango_layout_get_pixel_size(l2, &w2, &h2);
    double x0 = (w - (w1 + w2)) * 0.5;

    cairo_set_source_rgba(cr, 0.72, 0.78, 0.86, 0.72);
    cairo_move_to(cr, x0, (h - h1) * 0.5 + 1.0);
    pango_cairo_show_layout(cr, l1);

    cairo_set_source_rgba(cr, 0.94, 0.97, 1.0, 0.94);
    cairo_move_to(cr, x0 + w1, (h - h2) * 0.5);
    pango_cairo_show_layout(cr, l2);

    pango_font_description_free(f1);
    pango_font_description_free(f2);
    g_object_unref(l1);
    g_object_unref(l2);
    cairo_destroy(cr);
    cairo_surface_write_to_png(s, out_path);
    cairo_surface_destroy(s);
}

static void render_bar_frames(const char *out_dir) {
    int w = 320, h = 26;
    double tx = 20.0, ty = 10.0, tw = 280.0, th = 6.0;
    const int N = 48;

    for (int i = 0; i < N; i++) {
        double t = (double)i / (double)N;
        double ease = 0.5 - 0.5 * cos(t * 2.0 * M_PI);
        double pill_w = 56.0 + 96.0 * sin(t * M_PI);
        double pos = -pill_w + (tw + pill_w) * (t * 0.85 + 0.15 * ease);

        cairo_surface_t *s = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, w, h);
        cairo_t *cr = cairo_create(s);
        cairo_set_operator(cr, CAIRO_OPERATOR_CLEAR);
        cairo_paint(cr);
        cairo_set_operator(cr, CAIRO_OPERATOR_OVER);

        /* Subtle dark track */
        rrect(cr, tx, ty, tw, th, 3.0);
        cairo_set_source_rgba(cr, 0.16, 0.22, 0.34, 0.78);
        cairo_fill(cr);

        double bx1 = tx + pos;
        double bx2 = bx1 + pill_w;
        double cx1 = bx1 < tx ? tx : bx1;
        double cx2 = bx2 > (tx + tw) ? (tx + tw) : bx2;
        if (cx2 > cx1 + 1.0) {
            /* Outer neon cyan-blue glow */
            cairo_save(cr);
            rrect(cr, cx1 - 4.0, ty - 5.0, (cx2 - cx1) + 8.0, th + 10.0, 8.0);
            cairo_pattern_t *gg = cairo_pattern_create_linear(cx1, 0, cx2, 0);
            cairo_pattern_add_color_stop_rgba(gg, 0.0, 0.05, 0.65, 0.91, 0.08);
            cairo_pattern_add_color_stop_rgba(gg, 0.5, 0.22, 0.82, 0.99, 0.36);
            cairo_pattern_add_color_stop_rgba(gg, 1.0, 0.38, 0.65, 0.98, 0.08);
            cairo_set_source(cr, gg);
            cairo_fill(cr);
            cairo_pattern_destroy(gg);
            cairo_restore(cr);

            /* Crisp inner sliding neon pill */
            cairo_save(cr);
            rrect(cr, tx, ty, tw, th, 3.0);
            cairo_clip(cr);
            rrect(cr, bx1, ty, pill_w, th, 3.0);
            cairo_pattern_t *pg = cairo_pattern_create_linear(bx1, 0, bx2, 0);
            cairo_pattern_add_color_stop_rgba(pg, 0.0, 0.02, 0.52, 0.84, 0.95);
            cairo_pattern_add_color_stop_rgba(pg, 0.55, 0.22, 0.86, 0.99, 1.0);
            cairo_pattern_add_color_stop_rgba(pg, 1.0, 0.60, 0.93, 1.0, 1.0);
            cairo_set_source(cr, pg);
            cairo_fill(cr);
            cairo_pattern_destroy(pg);
            cairo_restore(cr);
        }

        char fp[512];
        snprintf(fp, sizeof(fp), "%s/bar-%02d.png", out_dir, i);
        cairo_destroy(cr);
        cairo_surface_write_to_png(s, fp);
        cairo_surface_destroy(s);
    }
}

int main(int argc, char **argv) {
    if (argc < 2) return 1;
    const char *dir = argv[1];
    char p[512];

    snprintf(p, sizeof(p), "%s/logo.png", dir);
    render_text_png(p, 560, 120, "Hikmah OS", "Sans Bold 46", 1.0, 1.0, 1.0, 0.98, 1);

    snprintf(p, sizeof(p), "%s/powered.png", dir);
    render_powered_by(p);

    snprintf(p, sizeof(p), "%s/msg-shutdown.png", dir);
    render_text_png(p, 320, 40, "Shutting down...", "Sans 12", 0.72, 0.80, 0.90, 0.82, 0);

    snprintf(p, sizeof(p), "%s/msg-reboot.png", dir);
    render_text_png(p, 320, 40, "Restarting...", "Sans 12", 0.72, 0.80, 0.90, 0.82, 0);

    render_bar_frames(dir);
    return 0;
}
GEN_C_EOF

gcc -O2 -Wall -Wextra "$SRC_PLY/gen_assets.c" -o "$WORK/gen_assets" \
    $(pkg-config --cflags --libs pangocairo) -lm
"$WORK/gen_assets" "$OVERLAY_DIR$THEME_DIR"
echo "  [OK] Generated $(ls -1 "$OVERLAY_DIR$THEME_DIR"/*.png | wc -l) PNG assets ($(du -sh "$OVERLAY_DIR$THEME_DIR" | awk '{print $1}'))"

# 3. Plymouth Theme Descriptor & 60fps Script
echo "[3/5] Writing hikmah-boot.plymouth & hikmah-boot.script..."
cat << 'PLY_DESC_EOF' > "$OVERLAY_DIR$THEME_DIR/hikmah-boot.plymouth"
[Plymouth Theme]
Name=Hikmah OS Boot
Description=Android/Samsung Style Hikmah OS 2.0 Boot Splash (Neon Bar + Powered by Debian)
ModuleName=script

[script]
ImageDir=/usr/share/plymouth/themes/hikmah-boot
ScriptFile=/usr/share/plymouth/themes/hikmah-boot/hikmah-boot.script
PLY_DESC_EOF

cat << 'PLY_SCR_EOF' > "$OVERLAY_DIR$THEME_DIR/hikmah-boot.script"
# Hikmah OS 2.0 (Zahida) — Android/Samsung Style Boot Animation
Window.SetBackgroundTopColor(0.0, 0.0, 0.0);
Window.SetBackgroundBottomColor(0.0, 0.0, 0.0);

scr_w = Window.GetWidth();
scr_h = Window.GetHeight();

# 1. Center-Upper 'Hikmah OS' Glowing Wordmark
logo_img = Image("logo.png");
logo_spr = Sprite(logo_img);
logo_spr.SetX(scr_w / 2 - logo_img.GetWidth() / 2);
logo_spr.SetY(scr_h * 0.44 - logo_img.GetHeight() / 2);
logo_spr.SetZ(10);
logo_spr.SetOpacity(0.0);

# 2. Animated Cyan-Blue Android/ChromeOS Neon Loading Bar (48 smooth frames)
bar_frames_count = 48;
for (i = 0; i < bar_frames_count; i++) {
    if (i < 10)
        bar_img[i] = Image("bar-0" + i + ".png");
    else
        bar_img[i] = Image("bar-" + i + ".png");
}
bar_spr = Sprite(bar_img[0]);
bar_spr.SetX(scr_w / 2 - bar_img[0].GetWidth() / 2);
bar_spr.SetY(scr_h * 0.56 - bar_img[0].GetHeight() / 2);
bar_spr.SetZ(10);
bar_spr.SetOpacity(0.0);

# 3. Bottom 'Powered by Debian' Badge
pwr_img = Image("powered.png");
pwr_spr = Sprite(pwr_img);
pwr_spr.SetX(scr_w / 2 - pwr_img.GetWidth() / 2);
pwr_spr.SetY(scr_h - pwr_img.GetHeight() - 42);
pwr_spr.SetZ(10);
pwr_spr.SetOpacity(0.0);

# 4. Shutdown / Reboot Label
mode = Plymouth.GetMode();
msg_spr = Sprite();
if (mode == "shutdown") {
    m_img = Image("msg-shutdown.png");
    msg_spr.SetImage(m_img);
    msg_spr.SetX(scr_w / 2 - m_img.GetWidth() / 2);
    msg_spr.SetY(scr_h * 0.56 + 26);
    msg_spr.SetZ(10);
} else if (mode == "reboot") {
    m_img = Image("msg-reboot.png");
    msg_spr.SetImage(m_img);
    msg_spr.SetX(scr_w / 2 - m_img.GetWidth() / 2);
    msg_spr.SetY(scr_h * 0.56 + 26);
    msg_spr.SetZ(10);
}

tick = 0;
fade_in = 0.0;

fun refresh_callback() {
    tick++;
    if (fade_in < 1.0) {
        fade_in = fade_in + 0.045;
        if (fade_in > 1.0) fade_in = 1.0;
        logo_spr.SetOpacity(fade_in);
        bar_spr.SetOpacity(fade_in);
        pwr_spr.SetOpacity(fade_in);
    }
    idx = Math.Int(tick / 1.2) % bar_frames_count;
    bar_spr.SetImage(bar_img[idx]);
}
Plymouth.SetRefreshFunction(refresh_callback);

fun quit_callback() {
    logo_spr.SetOpacity(0.0);
    bar_spr.SetOpacity(0.0);
    pwr_spr.SetOpacity(0.0);
}
Plymouth.SetQuitFunction(quit_callback);
PLY_SCR_EOF

# 4. Build hikmah-plymouth_1.0.0_all.deb, Install, Set Default & Enable GRUB 'quiet splash'
echo "[4/5] Building hikmah-plymouth v${PLY_VER} & activating Plymouth + GRUB splash..."
PLD="$WORK/ply_deb"
mkdir -p "$PLD/DEBIAN" "$PLD$THEME_DIR"
cp -a "$OVERLAY_DIR$THEME_DIR"/. "$PLD$THEME_DIR/"
chmod 644 "$PLD$THEME_DIR"/*

KB=$(du -sk --exclude=DEBIAN "$PLD" | awk '{print $1}')
cat << CTRL_PLY > "$PLD/DEBIAN/control"
Package: hikmah-plymouth
Version: ${PLY_VER}
Section: misc
Priority: optional
Architecture: all
Installed-Size: ${KB}
Maintainer: Cobra Golem Tech <linux@cobragolem.in>
Depends: plymouth, plymouth-themes
Description: Hikmah OS 2.0 Android-Style Boot Animation (Hikmah OS + Neon Loading Bar + Powered by Debian)
CTRL_PLY

cat << 'POST_PLY' > "$PLD/DEBIAN/postinst"
#!/bin/sh
set -e
if command -v plymouth-set-default-theme >/dev/null 2>&1; then
    plymouth-set-default-theme hikmah-boot || true
fi
exit 0
POST_PLY
chmod 755 "$PLD/DEBIAN/postinst"

rm -f "$DEB_OUT_DIR"/hikmah-plymouth_*.deb "$STORE_DIR/deb"/hikmah-plymouth_*.deb
PLY_DEB="$DEB_OUT_DIR/hikmah-plymouth_${PLY_VER}_all.deb"
sudo dpkg-deb --build --root-owner-group "$PLD" "$PLY_DEB" >/dev/null
sudo chown "$USER:$USER" "$PLY_DEB"
cp -f "$PLY_DEB" "/tmp/hikmah-plymouth-inst-$$.deb"
sudo apt-get install -y --reinstall "/tmp/hikmah-plymouth-inst-$$.deb" >/dev/null

if [ -f /etc/default/grub ]; then
    sudo cp -f /etc/default/grub /etc/default/grub.hikmah.bak
    if ! grep -E '^GRUB_CMDLINE_LINUX_DEFAULT=.*splash' /etc/default/grub >/dev/null; then
        sudo python3 - << 'PY_GRUB'
import re
p = "/etc/default/grub"
s = open(p).read()
def add_splash(m):
    toks = m.group(1).strip().split()
    for t in ("quiet", "splash"):
        if t not in toks:
            toks.append(t)
    return 'GRUB_CMDLINE_LINUX_DEFAULT="' + " ".join(toks) + '"'
if re.search(r'^GRUB_CMDLINE_LINUX_DEFAULT="([^"]*)"', s, re.M):
    s = re.sub(r'^GRUB_CMDLINE_LINUX_DEFAULT="([^"]*)"', add_splash, s, count=1, flags=re.M)
else:
    s += '\nGRUB_CMDLINE_LINUX_DEFAULT="quiet splash"\n'
open(p, "w").write(s)
PY_GRUB
        sudo update-grub >/dev/null 2>&1 || true
        echo "  [OK] GRUB updated with 'quiet splash'"
    else
        echo "  [OK] GRUB already has 'splash' enabled"
    fi
fi

echo "  [*] Setting default Plymouth theme & rebuilding initramfs (10-20s)..."
sudo plymouth-set-default-theme -R "$THEME_NAME"

# 5. Publish to Hikmah Store & Selective GitHub Sync
echo "[5/5] Publishing & syncing hikmah-plymouth v${PLY_VER} to GitHub..."
if [ -d "$STORE_DIR" ]; then
    mkdir -p "$STORE_DIR/deb" "$STORE_DIR/apps/hikmah-plymouth/src"
    cp -f "$PLY_DEB" "$STORE_DIR/deb/"
    cp -f "$SRC_PLY/gen_assets.c" "$OVERLAY_DIR$THEME_DIR/hikmah-boot.plymouth" \
          "$OVERLAY_DIR$THEME_DIR/hikmah-boot.script" "$STORE_DIR/apps/hikmah-plymouth/src/"
    if [ -x "$SCRIPTS_DIR/store-publish.sh" ]; then
        ST_PL="$WORK/h_pl"
        mkdir -p "$ST_PL$THEME_DIR"
        cp -a "$OVERLAY_DIR$THEME_DIR"/. "$ST_PL$THEME_DIR/"
        bash "$SCRIPTS_DIR/store-publish.sh" "hikmah-plymouth" "Hikmah Boot Animation" "${PLY_VER}" "System" \
            "plymouth, plymouth-themes" \
            "Android/Samsung Style Hikmah OS 2.0 Boot Splash (Neon Loading Bar + Powered by Debian)" \
            "$ST_PL" --no-push >/dev/null
    fi
fi

if [ -d "$V2_DIR/.git" ]; then
    cd "$V2_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git add -- src/hikmah-plymouth/ "overlay$THEME_DIR/" scripts/plymouth-hikmah-android.sh 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Hikmah OS 2.0 Android-Style Plymouth Boot Animation v${PLY_VER} (Hikmah OS + Neon Bar + Powered by Debian)"
    git push -u origin main
    echo "  [OK] hikmah-v2 -> $(git log -1 --oneline)"
fi
if [ -d "$STORE_DIR/.git" ]; then
    cd "$STORE_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git add -- deb/hikmah-plymouth_${PLY_VER}_all.deb pool/hikmah-plymouth_${PLY_VER}_all.hik \
               apps/hikmah-plymouth/src/ catalog.json README.md 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Hikmah Boot Animation v${PLY_VER} (Android Neon Bar + Powered by Debian)"
    git push -u origin main
    echo "  [OK] hikmahstore -> $(git log -1 --oneline)"
fi

echo "=================================================================="
echo "  HIKMAH BOOT ANIMATION v${PLY_VER} INSTALLED & SYNCED!"
echo "  Active Plymouth Theme : $(plymouth-set-default-theme)"
echo "  Reboot karke live Android-style boot & shutdown screen dekho!"
echo "=================================================================="
