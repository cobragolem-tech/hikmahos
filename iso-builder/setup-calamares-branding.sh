#!/usr/bin/env bash
set -euo pipefail

ISO_DIR="$HOME/hikmah-v2/iso-builder"
CAL_DIR="$ISO_DIR/calamares"
BR_DIR="$CAL_DIR/branding/hikmah"
MOD_DIR="$CAL_DIR/modules"
mkdir -p "$BR_DIR" "$MOD_DIR"

echo "[1/3] Generating Hikmah OS 2.0 Calamares Dark Branding Assets..."
cat << 'CAL_GFX_C' > /tmp/gen_cal_gfx.c
#include <cairo.h>
#include <math.h>
#include <pango/pangocairo.h>
#include <stdio.h>
static void rr(cairo_t *c,double x,double y,double w,double h,double r){
    cairo_new_sub_path(c);cairo_arc(c,x+w-r,y+r,r,-M_PI/2,0);cairo_arc(c,x+w-r,y+h-r,r,0,M_PI/2);
    cairo_arc(c,x+r,y+h-r,r,M_PI/2,M_PI);cairo_arc(c,x+r,y+r,r,M_PI,1.5*M_PI);cairo_close_path(c);
}
static void draw_txt(cairo_t *c,const char *t,const char *f,double x,double y,int cw,double r,double g,double b,double a){
    PangoLayout *l=pango_cairo_create_layout(c); PangoFontDescription *fd=pango_font_description_from_string(f);
    pango_layout_set_font_description(l,fd); pango_layout_set_text(l,t,-1);
    int tw=0,th=0; pango_layout_get_pixel_size(l,&tw,&th);
    cairo_set_source_rgba(c,r,g,b,a); cairo_move_to(c, cw>0 ? (cw-tw)*0.5 : x, y); pango_cairo_show_layout(c,l);
    pango_font_description_free(fd); g_object_unref(l);
}
int main(int ac,char **av){
    if(ac<2) return 1; char p[512];
    cairo_surface_t *s=cairo_image_surface_create(CAIRO_FORMAT_ARGB32,128,128); cairo_t *c=cairo_create(s);
    rr(c,8,8,112,112,26);
    cairo_pattern_t *g=cairo_pattern_create_linear(0,0,128,128);
    cairo_pattern_add_color_stop_rgb(g,0,.02,.52,.85); cairo_pattern_add_color_stop_rgb(g,1,.05,.18,.42);
    cairo_set_source(c,g); cairo_fill(c); cairo_pattern_destroy(g);
    draw_txt(c,"H","Sans Bold 54",0,24,128,1,1,1,.96);
    snprintf(p,sizeof(p),"%s/logo.png",av[1]); cairo_destroy(c); cairo_surface_write_to_png(s,p); cairo_surface_destroy(s);

    s=cairo_image_surface_create(CAIRO_FORMAT_RGB24,800,360); c=cairo_create(s);
    cairo_pattern_t *bg=cairo_pattern_create_linear(0,0,800,360);
    cairo_pattern_add_color_stop_rgb(bg,0,.04,.07,.14); cairo_pattern_add_color_stop_rgb(bg,1,.07,.13,.24);
    cairo_set_source(c,bg); cairo_paint(c); cairo_pattern_destroy(bg);
    cairo_pattern_t *gl=cairo_pattern_create_radial(400,150,20,400,150,280);
    cairo_pattern_add_color_stop_rgba(gl,0,.04,.55,.92,.24); cairo_pattern_add_color_stop_rgba(gl,1,0,0,0,0);
    cairo_set_source(c,gl); cairo_paint(c); cairo_pattern_destroy(gl);
    draw_txt(c,"Hikmah OS 2.0","Sans Bold 34",0,108,800,.96,.98,1,.98);
    draw_txt(c,"Zahida Edition  •  Lean, Fast & Native Linux","Sans 14",0,166,800,.62,.74,.88,.90);
    rr(c,340,206,120,3,1.5); cairo_set_source_rgba(c,.22,.78,.99,.85); cairo_fill(c);
    draw_txt(c,"Cobra Golem Tech  •  Powered by Debian 13","Sans 11",0,236,800,.54,.64,.76,.80);
    snprintf(p,sizeof(p),"%s/welcome.png",av[1]); cairo_destroy(c); cairo_surface_write_to_png(s,p); cairo_surface_destroy(s);
    return 0;
}
CAL_GFX_C
gcc -O2 /tmp/gen_cal_gfx.c -o /tmp/gen_cal_gfx $(pkg-config --cflags --libs pangocairo) -lm
/tmp/gen_cal_gfx "$BR_DIR"
rm -f /tmp/gen_cal_gfx /tmp/gen_cal_gfx.c

echo "[2/3] Writing Calamares settings.conf, branding.desc & Dark QSS..."
cat << 'SET_YML' > "$CAL_DIR/settings.conf"
modules-search: [ local ]

instances:
- id:       hikmah-postinstall
  module:   shellprocess
  config:   shellprocess_hikmah-postinstall.conf

sequence:
- show:
  - welcome
  - locale
  - keyboard
  - partition
  - users
  - summary
- exec:
  - partition
  - mount
  - unpackfs
  - machineid
  - fstab
  - locale
  - keyboard
  - localecfg
  - users
  - displaymanager
  - networkcfg
  - hwclock
  - services-systemd
  - initramfscfg
  - initramfs
  - grubcfg
  - bootloader
  - shellprocess@hikmah-postinstall
  - umount
- show:
  - finished

branding: hikmah
prompt-install: true
dont-chroot: false
oem-setup: false
disable-cancel: false
disable-cancel-during-exec: true
quit-at-end: false
SET_YML

cat << 'BR_DESC' > "$BR_DIR/branding.desc"
componentName: hikmah
welcomeStyleCalamares: false
welcomeExpandingLogo: true
windowExpanding: normal
windowSize: 960px,600px
windowPlacement: center
sidebar: widget
navigation: widget

strings:
    productName:         "Hikmah OS 2.0 (Zahida)"
    shortProductName:    "Hikmah OS"
    version:             "2.0"
    shortVersion:        "2.0"
    versionedName:       "Hikmah OS 2.0 (Zahida)"
    shortVersionedName:  "Hikmah OS 2.0"
    bootloaderEntryName: "Hikmah OS"
    productUrl:          "https://linux.cobragolem.in/"
    supportUrl:          "https://github.com/cobragolem-tech/hikmahos"
    knownIssuesUrl:      "https://github.com/cobragolem-tech/hikmahos/issues"

images:
    productLogo:         "logo.png"
    productIcon:         "logo.png"
    productWelcome:      "welcome.png"

slideshow:               "show.qml"
slideshowAPI:            2

style:
    SidebarBackground:        "#111827"
    SidebarText:              "#cbd5e1"
    SidebarTextCurrent:       "#ffffff"
    SidebarBackgroundCurrent: "#0284c7"
BR_DESC

cat << 'QML_EOF' > "$BR_DIR/show.qml"
import QtQuick 2.0
import calamares.slideshow 1.0
Presentation {
    id: presentation
    Image { anchors.fill: parent; source: "welcome.png"; fillMode: Image.PreserveAspectCrop }
}
QML_EOF

cat << 'QSS_EOF' > "$BR_DIR/stylesheet.qss"
QWidget { background-color: #0d1117; color: #f1f5f9; font-family: "Sans"; font-size: 13px; }
QPushButton { background-color: #161d2b; color: #f1f5f9; border: 1px solid #2b3648; border-radius: 8px; padding: 7px 16px; font-weight: bold; }
QPushButton:hover { background-color: #1f2a3d; border-color: #0284c7; }
QPushButton:default { background-color: #0284c7; border: none; color: #ffffff; }
QLineEdit, QComboBox, QListView, QTreeView { background-color: #161d2b; color: #f1f5f9; border: 1px solid #2b3648; border-radius: 6px; padding: 5px; }
QProgressBar { background-color: #161d2b; border: 1px solid #2b3648; border-radius: 6px; text-align: center; color: #ffffff; }
QProgressBar::chunk { background-color: #0284c7; border-radius: 5px; }
QSS_EOF

echo "[3/3] Writing Calamares module configs..."
cat << 'M_UNPACK' > "$MOD_DIR/unpackfs.conf"
unpack:
  - source: "/run/live/medium/live/filesystem.squashfs"
    sourcefs: "squashfs"
    destination: ""
M_UNPACK

cat << 'M_USERS' > "$MOD_DIR/users.conf"
defaultGroups:
  - cdrom
  - floppy
  - sudo
  - audio
  - dip
  - video
  - plugdev
  - netdev
  - lpadmin
autologinGroup: autologin
doAutologin: false
sudoersGroup: sudo
setRootPassword: false
doReusePassword: true
userShell: /bin/bash
M_USERS

cat << 'M_DM' > "$MOD_DIR/displaymanager.conf"
displaymanagers:
  - lightdm
defaultDesktopEnvironment:
    executable: "/usr/local/bin/hikmah-session"
    desktopFile: "hikmah"
M_DM

cat << 'M_GRUB' > "$MOD_DIR/grubcfg.conf"
overwrite: false
keepDistributor: true
defaults:
    GRUB_TIMEOUT: 3
    GRUB_DISTRIBUTOR: "Hikmah OS"
    GRUB_THEME: "/boot/grub/themes/hikmah-grub/theme.txt"
    GRUB_GFXMODE: "1920x1080,1366x768,auto"
    GRUB_GFXPAYLOAD_LINUX: "keep"
    GRUB_CMDLINE_LINUX_DEFAULT: "quiet splash loglevel=0 rd.systemd.show_status=false udev.log_level=0 vt.global_cursor_default=0"
M_GRUB

cat << 'M_BOOT' > "$MOD_DIR/bootloader.conf"
efiBootLoader: "grub"
grubInstall: "grub-install"
grubMkconfig: "grub-mkconfig"
grubCfg: "/boot/grub/grub.cfg"
grubProbe: "grub-probe"
efiBootMgr: "efibootmgr"
installEFIFallback: true
M_BOOT

cat << 'M_POST' > "$MOD_DIR/shellprocess_hikmah-postinstall.conf"
dontChroot: false
timeout: 120
script:
  - "userdel -rf hikmah 2>/dev/null || true"
  - "rm -f /etc/sudoers.d/hikmah-live /etc/lightdm/lightdm.conf.d/99-hikmah-live-autologin.conf"
  - "apt-get purge -y calamares live-boot live-config live-config-systemd 2>/dev/null || true"
  - "apt-get autoremove -y 2>/dev/null || true"
  - "sed -i 's/^[[:space:]]*quiet_boot=\"0\"/quiet_boot=\"1\"/' /etc/grub.d/10_linux 2>/dev/null || true"
  - "plymouth-set-default-theme -R hikmah-boot 2>/dev/null || true"
  - "update-grub 2>/dev/null || true"
M_POST

echo "[OK] Calamares Hikmah Dark Installer configs ready in $CAL_DIR!"
