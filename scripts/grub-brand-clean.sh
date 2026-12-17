#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
STORE_DIR="$HOME/hikmahstore"
OV="$V2_DIR/overlay"
DEB_OUT="$V2_DIR/out/debs"
SRC_GRUB="$V2_DIR/src/hikmah-grub-theme"
SRC_SET="$V2_DIR/src/hikmah-settings"
GRUB_DIR="/boot/grub/themes/hikmah-grub"
WORK="/tmp/hikmah-s1-$$"
trap 'rm -rf "$WORK" /tmp/hikmah-s1-*.deb 2>/dev/null || true' EXIT
mkdir -p "$WORK" "$SRC_GRUB" "$OV$GRUB_DIR" "$OV/usr/share/hikmah" "$OV/usr/local/bin" "$OV/etc/xdg/fastfetch" "$DEB_OUT" "$STORE_DIR/deb"

sudo -v
echo "[1/5] Purging gnome-software & installing fastfetch..."
sudo DEBIAN_FRONTEND=noninteractive apt-get purge -y gnome-software gnome-software-plugin-flatpak gnome-software-common 2>/dev/null || true
sudo DEBIAN_FRONTEND=noninteractive apt-get autoremove -y >/dev/null 2>&1 || true
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y fastfetch >/dev/null 2>&1 || true

echo "[2/5] Building Hikmah GRUB2 Dark Theme v1.0.0..."
cat << 'GRUB_C' > "$SRC_GRUB/gen_grub.c"
#include <cairo.h>
#include <math.h>
#include <pango/pangocairo.h>
#include <stdio.h>
static void rr(cairo_t *c,double x,double y,double w,double h,double r){
    cairo_new_sub_path(c);cairo_arc(c,x+w-r,y+r,r,-M_PI/2,0);cairo_arc(c,x+w-r,y+h-r,r,0,M_PI/2);
    cairo_arc(c,x+r,y+h-r,r,M_PI/2,M_PI);cairo_arc(c,x+r,y+r,r,M_PI,1.5*M_PI);cairo_close_path(c);
}
static void txt(cairo_t *c,const char *t,const char *f,double y,double r,double g,double b,double a){
    PangoLayout *l=pango_cairo_create_layout(c); PangoFontDescription *fd=pango_font_description_from_string(f);
    pango_layout_set_font_description(l,fd); pango_layout_set_text(l,t,-1);
    int w=0,h=0; pango_layout_get_pixel_size(l,&w,&h);
    cairo_set_source_rgba(c,r,g,b,a); cairo_move_to(c,(1920-w)*0.5,y); pango_cairo_show_layout(c,l);
    pango_font_description_free(fd); g_object_unref(l);
}
int main(int ac,char **av){
    if(ac<2)return 1; char p[512];
    cairo_surface_t *s=cairo_image_surface_create(CAIRO_FORMAT_RGB24,1920,1080); cairo_t *c=cairo_create(s);
    cairo_pattern_t *bg=cairo_pattern_create_linear(0,0,0,1080);
    cairo_pattern_add_color_stop_rgb(bg,0,.02,.035,.08); cairo_pattern_add_color_stop_rgb(bg,1,.01,.02,.045);
    cairo_set_source(c,bg); cairo_paint(c); cairo_pattern_destroy(bg);
    cairo_pattern_t *gl=cairo_pattern_create_radial(960,190,10,960,190,420);
    cairo_pattern_add_color_stop_rgba(gl,0,.06,.52,.92,.22); cairo_pattern_add_color_stop_rgba(gl,1,0,0,0,0);
    cairo_set_source(c,gl); cairo_paint(c); cairo_pattern_destroy(gl);
    txt(c,"Hikmah OS 2.0","Sans Bold 38",150,.96,.98,1,.96);
    txt(c,"Zahida Edition  •  Powered by Debian","Sans 14",214,.58,.68,.80,.82);
    rr(c,890,252,140,3,1.5); cairo_set_source_rgba(c,.22,.74,.97,.8); cairo_fill(c);
    txt(c,"↑ / ↓ Select OS   •   Enter Boot   •   E Edit   •   C Shell","Sans 12",1012,.58,.66,.78,.72);
    snprintf(p,sizeof(p),"%s/background.png",av[1]); cairo_destroy(c); cairo_surface_write_to_png(s,p); cairo_surface_destroy(s);
    s=cairo_image_surface_create(CAIRO_FORMAT_ARGB32,48,40); c=cairo_create(s);
    rr(c,1,2,46,36,8); cairo_set_source_rgba(c,.01,.52,.78,.34); cairo_fill_preserve(c);
    cairo_set_source_rgba(c,.22,.78,.99,.55); cairo_set_line_width(c,1.2); cairo_stroke(c);
    snprintf(p,sizeof(p),"%s/select_c.png",av[1]); cairo_destroy(c); cairo_surface_write_to_png(s,p); cairo_surface_destroy(s);
    s=cairo_image_surface_create(CAIRO_FORMAT_ARGB32,32,32); c=cairo_create(s);
    cairo_set_source_rgba(c,.06,.09,.16,.76); cairo_paint(c);
    snprintf(p,sizeof(p),"%s/menu_c.png",av[1]); cairo_destroy(c); cairo_surface_write_to_png(s,p); cairo_surface_destroy(s);
    return 0;
}
GRUB_C
gcc -O2 "$SRC_GRUB/gen_grub.c" -o "$WORK/gen_grub" $(pkg-config --cflags --libs pangocairo) -lm
"$WORK/gen_grub" "$OV$GRUB_DIR"

cat << 'TH_EOF' > "$OV$GRUB_DIR/theme.txt"
title-text: ""
desktop-image: "background.png"
desktop-color: "#050914"
+ boot_menu {
    left = 24%
    top = 33%
    width = 52%
    height = 42%
    item_color = "#cbd5e1"
    selected_item_color = "#ffffff"
    item_height = 44
    item_padding = 12
    item_spacing = 8
    selected_item_pixmap_style = "select_*.png"
    menu_pixmap_style = "menu_*.png"
    scrollbar = false
}
+ label {
    id = "__timeout__"
    left = 24%
    top = 79%
    width = 52%
    align = "center"
    color = "#38bdf8"
    text = "Booting Hikmah OS in %d seconds..."
}
TH_EOF

mkdir -p "$WORK/gdeb/DEBIAN" "$WORK/gdeb$GRUB_DIR"
cp -a "$OV$GRUB_DIR"/. "$WORK/gdeb$GRUB_DIR/" && chmod 644 "$WORK/gdeb$GRUB_DIR"/*
cat << EOF > "$WORK/gdeb/DEBIAN/control"
Package: hikmah-grub-theme
Version: 1.0.0
Section: admin
Priority: optional
Architecture: all
Maintainer: Cobra Golem Tech <linux@cobragolem.in>
Depends: grub2-common | grub-common
Description: Hikmah OS 2.0 (Zahida) Dark Minimal GRUB2 Theme
EOF
rm -f "$DEB_OUT"/hikmah-grub-theme_*.deb "$STORE_DIR/deb"/hikmah-grub-theme_*.deb
sudo dpkg-deb --build --root-owner-group "$WORK/gdeb" "$DEB_OUT/hikmah-grub-theme_1.0.0_all.deb" >/dev/null
sudo chown "$USER:$USER" "$DEB_OUT/hikmah-grub-theme_1.0.0_all.deb"
cp -f "$DEB_OUT/hikmah-grub-theme_1.0.0_all.deb" /tmp/hikmah-s1-grub.deb
sudo apt-get install -y --reinstall /tmp/hikmah-s1-grub.deb >/dev/null
cp -f "$DEB_OUT/hikmah-grub-theme_1.0.0_all.deb" "$STORE_DIR/deb/"

if [ -f /etc/default/grub ]; then
    sudo python3 - "$GRUB_DIR/theme.txt" << 'PY_G'
import re, sys
p = "/etc/default/grub"; s = open(p).read()
def kv(src, k, v):
    pat = r'^#?' + re.escape(k) + r'=.*$'
    return re.sub(pat, f'{k}={v}', src, count=1, flags=re.M) if re.search(pat, src, re.M) else src.rstrip()+"\n"+f'{k}={v}'+"\n"
for k, v in [("GRUB_TIMEOUT","3"),("GRUB_DISTRIBUTOR",'"Hikmah OS"'),("GRUB_THEME",f'"{sys.argv[1]}"'),("GRUB_GFXMODE","1920x1080,1366x768,auto"),("GRUB_GFXPAYLOAD_LINUX","keep")]:
    s = kv(s, k, v)
s = re.sub(r'^GRUB_TERMINAL=console', '#GRUB_TERMINAL=console', s, flags=re.M)
open(p, "w").write(s)
PY_G
    sudo update-grub >/dev/null 2>&1 || true
fi

echo "[3/5] Installing Hikmah OS neofetch & fastfetch branding..."
cat << 'ASC_EOF' > "$OV/usr/share/hikmah/ascii-logo.txt"
        ▄▄▄▄▄▄▄▄▄▄▄▄▄
     ▄█████████████████▄
    ████▀           ▀████
   ████   ██     ██   ████
   ████   ██     ██   ████
   ████   █████████   ████
   ████   ██     ██   ████
   ████   ██     ██   ████
    ████▄           ▄████
     ▀█████████████████▀
        ▀▀▀▀▀▀▀▀▀▀▀▀▀
       H I K M A H  O S
ASC_EOF
sudo mkdir -p /usr/share/hikmah /etc/xdg/fastfetch
sudo cp -f "$OV/usr/share/hikmah/ascii-logo.txt" /usr/share/hikmah/ascii-logo.txt

cat << 'FF_EOF' > "$OV/etc/xdg/fastfetch/config.jsonc"
{
  "logo": {
    "type": "file",
    "source": "/usr/share/hikmah/ascii-logo.txt",
    "color": { "1": "cyan", "2": "blue" },
    "padding": { "top": 1, "left": 2, "right": 3 }
  },
  "modules": [
    "title", "separator",
    { "type": "os", "key": "OS", "format": "Hikmah OS 2.0 (Zahida) {arch}" },
    "host", "kernel", "uptime", "packages", "shell",
    { "type": "de", "key": "DE", "format": "Hikmah Desktop (XFCE)" },
    "wm", "terminal", "cpu", "gpu", "memory", "disk", "break", "colors"
  ]
}
FF_EOF
sudo cp -f "$OV/etc/xdg/fastfetch/config.jsonc" /etc/xdg/fastfetch/config.jsonc

cat << 'NF_EOF' > "$OV/usr/local/bin/neofetch"
#!/bin/sh
if command -v fastfetch >/dev/null 2>&1; then
    exec fastfetch -c /etc/xdg/fastfetch/config.jsonc "$@"
fi
printf '\033[1;36m'
cat /usr/share/hikmah/ascii-logo.txt
printf '\033[0m\n  OS: Hikmah OS 2.0 (Zahida) %s\n  Kernel: %s\n  Shell: %s\n\n' "$(uname -m)" "$(uname -r)" "$SHELL"
NF_EOF
chmod 755 "$OV/usr/local/bin/neofetch"
sudo cp -f "$OV/usr/local/bin/neofetch" /usr/local/bin/neofetch

echo "[4/5] Filtering redundant XFCE bloat from hikmah-settings v2.1.10..."
if [ -f "$SRC_SET/hikmah-settings.c" ]; then
    python3 - "$SRC_SET/hikmah-settings.c" << 'PY_S'
import sys
p = sys.argv[1]; s = open(p).read()
anc = 'strcasestr(de->d_name, "about") != NULL ||'
if "xfce4-terminal" not in s and anc in s:
    bl = anc + "".join(f'\n            strcasestr(de->d_name, "{k}") != NULL ||' for k in
        ["clipman","color","backdrop","xfdesktop","volman","session","mousepad","thunar","workspace","xfce4-terminal"])
    open(p, "w").write(s.replace(anc, bl, 1))
PY_S
    make -C "$SRC_SET" clean >/dev/null && make -C "$SRC_SET"
    OLD_S=$(ls -1 "$STORE_DIR"/deb/hikmah-settings_*.deb "$DEB_OUT"/hikmah-settings_*.deb 2>/dev/null | head -n 1 || true)
    if [ -n "$OLD_S" ]; then
        mkdir -p "$WORK/sdeb" && dpkg-deb -R "$OLD_S" "$WORK/sdeb"
        cp -f "$SRC_SET/hikmah-settings" "$WORK/sdeb/usr/bin/hikmah-settings" && chmod 755 "$WORK/sdeb/usr/bin/hikmah-settings"
        sed -i 's|^Version:.*|Version: 2.1.10|' "$WORK/sdeb/DEBIAN/control"
        rm -f "$DEB_OUT"/hikmah-settings_*.deb "$STORE_DIR/deb"/hikmah-settings_*.deb
        sudo dpkg-deb --build --root-owner-group "$WORK/sdeb" "$DEB_OUT/hikmah-settings_2.1.10_amd64.deb" >/dev/null
        sudo chown "$USER:$USER" "$DEB_OUT/hikmah-settings_2.1.10_amd64.deb"
        cp -f "$DEB_OUT/hikmah-settings_2.1.10_amd64.deb" /tmp/hikmah-s1-set.deb
        sudo apt-get install -y --reinstall /tmp/hikmah-s1-set.deb >/dev/null
        cp -f "$DEB_OUT/hikmah-settings_2.1.10_amd64.deb" "$STORE_DIR/deb/"
    else
        sudo cp -f "$SRC_SET/hikmah-settings" /usr/bin/hikmah-settings
    fi
fi

echo "[5/5] Pushing GRUB2 Theme + Neofetch Branding + Clean Settings to GitHub..."
cd "$V2_DIR" && git pull --rebase --autostash origin main || true
git add -- src/hikmah-grub-theme/ "overlay$GRUB_DIR/" overlay/usr/share/hikmah/ascii-logo.txt \
           overlay/etc/xdg/fastfetch/config.jsonc overlay/usr/local/bin/neofetch \
           src/hikmah-settings/hikmah-settings.c scripts/grub-brand-clean.sh 2>/dev/null || true
git diff --cached --quiet || git commit -m "Hikmah GRUB2 Dark Theme v1.0.0, Neofetch/Fastfetch Hikmah Branding & Bloat-Free Settings v2.1.10"
git push -u origin main

cd "$STORE_DIR" && git pull --rebase --autostash origin main || true
git add -- deb/hikmah-grub-theme_*.deb deb/hikmah-settings_*.deb 2>/dev/null || true
git diff --cached --quiet || git commit -m "Add hikmah-grub-theme v1.0.0 & hikmah-settings v2.1.10"
git push -u origin main

echo "=== TEST: neofetch ==="
neofetch
