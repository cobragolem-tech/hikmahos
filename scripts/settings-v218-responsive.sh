#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
STORE_DIR="$HOME/hikmahstore"
DEB_OUT_DIR="$V2_DIR/out/debs"
SCRIPTS_DIR="$V2_DIR/scripts"
SRC_SET="$V2_DIR/src/hikmah-settings"
SET_VER="2.1.8"

WORK="/tmp/hikmah-set-v218-$$"
cleanup() { set +e; rm -rf "$WORK" /tmp/hikmah-settings-inst-$$.deb 2>/dev/null || true; }
trap cleanup EXIT
mkdir -p "$WORK" "$DEB_OUT_DIR" "$STORE_DIR/deb"

[ -f "$SRC_SET/hikmah-settings.c" ] || { echo "[ERROR] $SRC_SET/hikmah-settings.c nahi mila!"; exit 1; }

sudo -v
echo "=================================================================="
echo "  HIKMAH SETTINGS v${SET_VER} — 485px MIN + BACK BUTTON + FULL-WIDTH LIST"
echo "=================================================================="

echo "[1/3] Patching hikmah-settings.c (485px lock, 709px breakpoint, visible Back btn, full-width menu)..."
python3 - "$SRC_SET/hikmah-settings.c" << 'PY_SET_218'
import re, sys

p = sys.argv[1]
s = open(p).read()

# 1. Exact minimum window width = 485px
s = re.sub(
    r'_g\.min_width\s*=\s*\d+\s*;\s*_g\.min_height\s*=\s*\d+\s*;',
    '_g.min_width = 485; _g.min_height = 420;',
    s, count=1
)

# 2. Fix invisible Back button (ensure children of top_bar are shown BEFORE enabling no_show_all)
old_tb = '''    gtk_widget_show_all(hs.top_bar);
    gtk_widget_hide(hs.top_bar);'''
new_tb = '''    gtk_widget_set_no_show_all(hs.top_bar, FALSE);
    gtk_widget_show_all(hs.top_bar);
    gtk_widget_set_no_show_all(hs.top_bar, TRUE);
    gtk_widget_hide(hs.top_bar);'''
if old_tb in s:
    s = s.replace(old_tb, new_tb, 1)

s = s.replace('gtk_button_new_with_label("‹ Back")', 'gtk_button_new_with_label("← Back")')

# 3. Replace update_responsive() & on_win_alloc()
old_resp = re.search(
    r'static void update_responsive\(HikmahSettings \*hs\) \{.*?\n\}\n\nstatic void on_win_alloc\(GtkWidget \*w, GdkRectangle \*alloc, gpointer d\) \{.*?\n\}',
    s, re.S
)
new_resp = '''static void update_responsive(HikmahSettings *hs) {
    if (!hs->sidebar_wrap || !hs->right_wrap || !hs->top_bar) return;
    if (hs->narrow_mode) {
        if (hs->mobile_in_detail) {
            gtk_widget_hide(hs->sidebar_wrap);
            gtk_box_set_child_packing(GTK_BOX(hs->content_split), hs->sidebar_wrap, FALSE, FALSE, 0, GTK_PACK_START);
            gtk_box_set_child_packing(GTK_BOX(hs->content_split), hs->right_wrap,   TRUE,  TRUE,  0, GTK_PACK_START);
            if (hs->back_btn)      gtk_widget_show(hs->back_btn);
            if (hs->top_title_lbl) {
                gtk_label_set_text(GTK_LABEL(hs->top_title_lbl), hs->active_title[0] ? hs->active_title : "Settings");
                gtk_widget_show(hs->top_title_lbl);
            }
            gtk_widget_show(hs->top_bar);
            gtk_widget_show(hs->right_wrap);
        } else {
            gtk_widget_hide(hs->top_bar);
            gtk_widget_hide(hs->right_wrap);
            gtk_widget_set_size_request(hs->sidebar_wrap, -1, -1);
            gtk_widget_set_hexpand(hs->sidebar_wrap, TRUE);
            gtk_widget_set_halign(hs->sidebar_wrap, GTK_ALIGN_FILL);
            gtk_box_set_child_packing(GTK_BOX(hs->content_split), hs->sidebar_wrap, TRUE,  TRUE,  0, GTK_PACK_START);
            gtk_box_set_child_packing(GTK_BOX(hs->content_split), hs->right_wrap,   FALSE, FALSE, 0, GTK_PACK_START);
            gtk_widget_show(hs->sidebar_wrap);
        }
    } else {
        gtk_widget_hide(hs->top_bar);
        gtk_widget_set_hexpand(hs->sidebar_wrap, FALSE);
        gtk_widget_set_halign(hs->sidebar_wrap, GTK_ALIGN_FILL);
        gtk_widget_set_size_request(hs->sidebar_wrap, 224, -1);
        gtk_box_set_child_packing(GTK_BOX(hs->content_split), hs->sidebar_wrap, FALSE, FALSE, 0, GTK_PACK_START);
        gtk_box_set_child_packing(GTK_BOX(hs->content_split), hs->right_wrap,   TRUE,  TRUE,  0, GTK_PACK_START);
        gtk_widget_show(hs->sidebar_wrap);
        gtk_widget_show(hs->right_wrap);
    }
}

static void on_win_alloc(GtkWidget *w, GdkRectangle *alloc, gpointer d) {
    (void)w;
    HikmahSettings *hs = (HikmahSettings *)d;
    /* 485px min content + 224px sidebar = 709px exact threshold */
    bool n = (alloc->width <= 709);
    if (n != hs->narrow_mode) {
        if (n && !hs->narrow_mode) hs->mobile_in_detail = true;
        hs->narrow_mode = n;
        update_responsive(hs);
    }
}'''

assert old_resp is not None, "update_responsive + on_win_alloc block not found!"
s = s[:old_resp.start()] + new_resp + s[old_resp.end():]

if 'gtk_widget_set_halign(hs.nav_list, GTK_ALIGN_FILL);' not in s:
    s = s.replace(
        '    gtk_widget_set_name(hs.nav_list, "hs-nav-list");',
        '    gtk_widget_set_name(hs.nav_list, "hs-nav-list");\n'
        '    gtk_widget_set_hexpand(hs.nav_list, TRUE);\n'
        '    gtk_widget_set_halign(hs.nav_list, GTK_ALIGN_FILL);',
        1
    )

if '/* hs-v218-topbar */' not in s:
    s = s.replace(
        '"#hikmah-settings-win scrollbar {',
        '"/* hs-v218-topbar */\\n"\n'
        '        "#hs-topbar { padding: 8px 12px; border-bottom: 1px solid rgba(148,163,184,0.18); }\\n"\n'
        '        "#hs-back-btn { padding: 6px 14px; border-radius: 10px; font-weight: 700; font-size: 13px; }\\n"\n'
        '        "#hikmah-settings-win scrollbar {',
        1
    )

open(p, "w").write(s)
print("  [OK] Patched hikmah-settings.c -> v2.1.8!")
PY_SET_218

# 2. Compile, Package & Install hikmah-settings v2.1.8
echo "[2/3] Compiling & installing hikmah-settings v${SET_VER}..."
make -C "$SRC_SET" clean >/dev/null && make -C "$SRC_SET"

SET_BIN="$SRC_SET/hikmah-settings"
OLD_SET_DEB=$(ls -1 "$STORE_DIR"/deb/hikmah-settings_*.deb "$DEB_OUT_DIR"/hikmah-settings_*.deb 2>/dev/null | head -n 1 || true)
if [ -x "$SET_BIN" ] && [ -n "$OLD_SET_DEB" ]; then
    mkdir -p "$WORK/set_deb"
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
else
    sudo cp -f "$SET_BIN" /usr/bin/hikmah-settings
fi

# 3. Publish & Selective GitHub Sync + Print hikmah-store.h for Part 2
echo "[3/3] Syncing hikmah-settings v${SET_VER} to GitHub..."
if [ -d "$STORE_DIR" ] && [ -x "$SCRIPTS_DIR/store-publish.sh" ]; then
    mkdir -p "$STORE_DIR/apps/hikmah-settings/src" "$WORK/h_set/usr/bin"
    cp -f "$SRC_SET/hikmah-settings.c" "$STORE_DIR/apps/hikmah-settings/src/" 2>/dev/null || true
    cp -f "$SET_BIN" "$WORK/h_set/usr/bin/hikmah-settings"
    bash "$SCRIPTS_DIR/store-publish.sh" "hikmah-settings" "Hikmah Settings" "${SET_VER}" "System" \
        "libgtk-3-0, mugshot" \
        "One UI System Settings (485px Responsive Mode, Back Button, Full-Width List & Live Lock-Wallpaper Sync)" \
        "$WORK/h_set" --no-push >/dev/null
fi

if [ -d "$V2_DIR/.git" ]; then
    cd "$V2_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git add -- src/hikmah-settings/hikmah-settings.c scripts/settings-v218-responsive.sh 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Hikmah Settings v${SET_VER}: 485px Min Width, 709px Breakpoint, Visible Top Back Button & Full-Width Narrow Menu"
    git push -u origin main
    echo "  [OK] hikmah-v2 -> $(git log -1 --oneline)"
fi
if [ -d "$STORE_DIR/.git" ]; then
    cd "$STORE_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git add -- deb/hikmah-settings_*.deb pool/hikmah-settings_*.hik apps/hikmah-settings/src/ \
               catalog.json README.md 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Hikmah Settings v${SET_VER} (Responsive Back Button + 485px Lock)"
    git push -u origin main
    echo "  [OK] hikmahstore -> $(git log -1 --oneline)"
fi

echo ""
echo "=== PART 2 PREP: hikmah-store.h ==="
cat "$V2_DIR/src/hikmah-store/hikmah-store.h"
echo "=================================================================="
echo "  HIKMAH SETTINGS v${SET_VER} LIVE! Test resize + Back + Full-Width Menu!"
echo "=================================================================="
