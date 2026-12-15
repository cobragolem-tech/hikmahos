#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
ROOTFS_DIR="$V2_DIR/rootfs"
SRC_SNIP="$V2_DIR/src/hikmah-snip"
OVERLAY_DIR="$V2_DIR/overlay"
DEB_OUT_DIR="$V2_DIR/out/debs"
SCRIPTS_DIR="$V2_DIR/scripts"
STORE_DIR="$HOME/hikmahstore"
SNIP_VER="1.0.2"

WORK="/tmp/hikmah-snip-v102-$$"
ST_DEB="$WORK/deb"
ST_HIK="$WORK/hik"
cleanup() {
    set +e
    for mp in "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"; do
        mountpoint -q "$mp" 2>/dev/null && sudo umount -lf "$mp" 2>/dev/null || true
    done
    sudo rm -rf "$ROOTFS_DIR/tmp/snip-build" "$ROOTFS_DIR/tmp/snip-deb" "$WORK" 2>/dev/null || rm -rf "$WORK" 2>/dev/null || true
}
trap cleanup EXIT

[ -f "$SRC_SNIP/hikmah-snip.h" ] && [ -f "$SRC_SNIP/hs_ui.c" ] || {
    echo "[ERROR] $SRC_SNIP source files nahi mile!"; exit 1;
}

# 1. Patch hikmah-snip.h & hs_ui.c -> v1.0.2
python3 - "$SRC_SNIP" "$SNIP_VER" << 'PY_SNIP_102'
import os, re, sys

d, ver = sys.argv[1], sys.argv[2]
hp = os.path.join(d, "hikmah-snip.h")
up = os.path.join(d, "hs_ui.c")

# ---- A. hikmah-snip.h ----
h = open(hp).read()
h = re.sub(r'#define HS_VER\s+"[^"]+"', f'#define HS_VER            "{ver}"', h, count=1)
if "GtkWidget *lbl_delay;" not in h:
    h = h.replace(
        "    GtkWidget *btn_autosave;",
        "    GtkWidget *btn_autosave;\n    GtkWidget *lbl_delay;\n    GtkWidget *lbl_autosave;",
        1
    )
if "bool accent_is_light;" not in h:
    h = h.replace(
        "    double acc_r, acc_g, acc_b;",
        "    double acc_r, acc_g, acc_b;\n    bool accent_is_light;\n    bool has_grab;",
        1
    )
open(hp, "w").write(h)

# ---- B. hs_ui.c ----
u = open(up).read()

# Fix minor indentation warnings
u = u.replace(
    "    if (ix < 0) ix = 0; if (ix >= app->scr_w) ix = app->scr_w - 1;\n"
    "    if (iy < 0) iy = 0; if (iy >= app->scr_h) iy = app->scr_h - 1;",
    "    if (ix < 0) ix = 0;\n"
    "    if (ix >= app->scr_w) ix = app->scr_w - 1;\n"
    "    if (iy < 0) iy = 0;\n"
    "    if (iy >= app->scr_h) iy = app->scr_h - 1;"
)
u = u.replace(
    "    if (tw < 24) tw = 24; if (th < 24) th = 24;",
    "    if (tw < 24) tw = 24;\n"
    "    if (th < 24) th = 24;"
)

# Inject Fluent Cairo Vector Icon Engine + RGBA Helper + X11 Top-Layer Grab Helpers
icon_and_grab_code = r"""
/* ==================== FLUENT CAIRO VECTOR ICONS & X11 TOP-MOST GRAB ==================== */
typedef enum {
    HS_IC_RECT = 0,
    HS_IC_FREE = 1,
    HS_IC_WIN  = 2,
    HS_IC_FULL = 3,
    HS_IC_TIME = 4,
    HS_IC_SAVE = 5,
    HS_IC_CLOSE = 6
} HsIconKind;

static gboolean on_rgba_bg_draw(GtkWidget *w, cairo_t *cr, gpointer data) {
    (void)w; (void)data;
    cairo_save(cr);
    cairo_set_operator(cr, CAIRO_OPERATOR_SOURCE);
    cairo_set_source_rgba(cr, 0.0, 0.0, 0.0, 0.0);
    cairo_paint(cr);
    cairo_restore(cr);
    return FALSE;
}

static void hs_set_rgba_visual(GtkWidget *win) {
    GdkScreen *scr = gtk_widget_get_screen(win);
    if (!scr) return;
    GdkVisual *vis = gdk_screen_get_rgba_visual(scr);
    if (vis) {
        gtk_widget_set_visual(win, vis);
        gtk_widget_set_app_paintable(win, TRUE);
        g_signal_connect(win, "draw", G_CALLBACK(on_rgba_bg_draw), NULL);
    }
}

static void hs_raise_x11_top(GtkWidget *win) {
    if (!win) return;
    GdkWindow *gw = gtk_widget_get_window(win);
    if (!gw) return;
    gdk_window_raise(gw);
    GdkDisplay *gdpy = gdk_window_get_display(gw);
    if (gdpy && GDK_IS_X11_DISPLAY(gdpy)) {
        Display *xdpy = gdk_x11_display_get_xdisplay(gdpy);
        Window xw = gdk_x11_window_get_xid(gw);
        if (xdpy && xw) {
            XRaiseWindow(xdpy, xw);
            XFlush(xdpy);
        }
    }
}

static void hs_grab_overlay_input(SnipApp *app) {
    if (!app || !app->ov_win) return;
    GdkWindow *gw = gtk_widget_get_window(app->ov_win);
    if (!gw) return;
    hs_raise_x11_top(app->ov_win);

    GdkDisplay *gdpy = gdk_window_get_display(gw);
    GdkSeat *seat = gdpy ? gdk_display_get_default_seat(gdpy) : NULL;
    GdkCursor *cur = gdk_cursor_new_for_display(gdpy, GDK_CROSSHAIR);

    if (seat) {
        for (int attempt = 0; attempt < 6; attempt++) {
            GdkGrabStatus st = gdk_seat_grab(
                seat, gw,
                GDK_SEAT_CAPABILITY_ALL_POINTING | GDK_SEAT_CAPABILITY_KEYBOARD,
                TRUE, cur, NULL, NULL, NULL
            );
            if (st == GDK_GRAB_SUCCESS) {
                app->has_grab = true;
                break;
            }
            g_usleep(12000);
        }
    }
    if (cur) g_object_unref(cur);

    if (gdpy && GDK_IS_X11_DISPLAY(gdpy)) {
        Display *xdpy = gdk_x11_display_get_xdisplay(gdpy);
        Window xw = gdk_x11_window_get_xid(gw);
        if (xdpy && xw) {
            XSetInputFocus(xdpy, xw, RevertToPointerRoot, CurrentTime);
            XFlush(xdpy);
        }
    }
}

static void hs_ungrab_overlay_input(SnipApp *app) {
    if (!app || !app->has_grab) return;
    GdkDisplay *gdpy = gdk_display_get_default();
    GdkSeat *seat = gdpy ? gdk_display_get_default_seat(gdpy) : NULL;
    if (seat) gdk_seat_ungrab(seat);
    app->has_grab = false;
}

static gboolean on_hs_icon_draw(GtkWidget *w, cairo_t *cr, gpointer data) {
    (void)data;
    HsIconKind k = (HsIconKind)GPOINTER_TO_INT(g_object_get_data(G_OBJECT(w), "hs-ic"));
    GtkStyleContext *sc = gtk_widget_get_style_context(w);
    GdkRGBA fg;
    gtk_style_context_get_color(sc, gtk_style_context_get_state(sc), &fg);
    cairo_set_source_rgba(cr, fg.red, fg.green, fg.blue, fg.alpha);
    cairo_set_line_cap(cr, CAIRO_LINE_CAP_ROUND);
    cairo_set_line_join(cr, CAIRO_LINE_JOIN_ROUND);

    int aw = gtk_widget_get_allocated_width(w);
    int ah = gtk_widget_get_allocated_height(w);
    double ox = (aw - 18.0) * 0.5;
    double oy = (ah - 18.0) * 0.5;
    cairo_translate(cr, ox, oy);

    if (k == HS_IC_RECT) {
        cairo_set_line_width(cr, 1.45);
        double dash[2] = { 2.4, 2.2 };
        cairo_set_dash(cr, dash, 2, 0.0);
        cairo_move_to(cr, 5.5, 2.5);  cairo_line_to(cr, 12.5, 2.5);
        cairo_move_to(cr, 15.5, 5.5); cairo_line_to(cr, 15.5, 9.8);
        cairo_move_to(cr, 2.5, 5.5);  cairo_line_to(cr, 2.5, 12.5);
        cairo_move_to(cr, 5.5, 15.5); cairo_line_to(cr, 9.8, 15.5);
        cairo_stroke(cr);
        cairo_set_dash(cr, NULL, 0, 0.0);

        cairo_set_line_width(cr, 1.85);
        cairo_move_to(cr, 2.5, 5.5);  cairo_line_to(cr, 2.5, 2.5);  cairo_line_to(cr, 5.5, 2.5);
        cairo_move_to(cr, 12.5, 2.5); cairo_line_to(cr, 15.5, 2.5); cairo_line_to(cr, 15.5, 5.5);
        cairo_move_to(cr, 2.5, 12.5); cairo_line_to(cr, 2.5, 15.5); cairo_line_to(cr, 5.5, 15.5);
        cairo_move_to(cr, 14.0, 11.2); cairo_line_to(cr, 14.0, 16.8);
        cairo_move_to(cr, 11.2, 14.0); cairo_line_to(cr, 16.8, 14.0);
        cairo_stroke(cr);
    } else if (k == HS_IC_FREE) {
        cairo_set_line_width(cr, 1.65);
        double dash[2] = { 3.0, 2.3 };
        cairo_set_dash(cr, dash, 2, 0.0);
        cairo_move_to(cr, 4.2, 6.2);
        cairo_curve_to(cr, 3.0, 2.5, 9.5, 1.5, 12.8, 3.6);
        cairo_curve_to(cr, 16.5, 5.8, 15.8, 10.6, 12.2, 12.2);
        cairo_curve_to(cr, 9.2, 13.5, 7.6, 16.0, 4.2, 14.6);
        cairo_curve_to(cr, 1.4, 13.4, 1.8, 9.0, 4.2, 6.2);
        cairo_stroke(cr);
        cairo_set_dash(cr, NULL, 0, 0.0);

        cairo_set_line_width(cr, 1.8);
        cairo_move_to(cr, 14.2, 11.5); cairo_line_to(cr, 14.2, 16.5);
        cairo_move_to(cr, 11.7, 14.0); cairo_line_to(cr, 16.7, 14.0);
        cairo_stroke(cr);
    } else if (k == HS_IC_WIN) {
        cairo_set_line_width(cr, 1.6);
        rounded_rect(cr, 2.0, 3.0, 14.0, 12.0, 2.5);
        cairo_stroke(cr);
        cairo_set_line_width(cr, 1.35);
        cairo_move_to(cr, 2.4, 6.8); cairo_line_to(cr, 15.6, 6.8);
        cairo_stroke(cr);
        cairo_arc(cr, 4.6, 4.9, 0.85, 0, 2.0 * M_PI); cairo_fill(cr);
        cairo_arc(cr, 7.2, 4.9, 0.85, 0, 2.0 * M_PI); cairo_fill(cr);
        cairo_arc(cr, 13.2, 4.9, 0.85, 0, 2.0 * M_PI); cairo_fill(cr);
    } else if (k == HS_IC_FULL) {
        cairo_set_line_width(cr, 1.85);
        cairo_move_to(cr, 2.0, 6.2);  cairo_line_to(cr, 2.0, 2.2);  cairo_line_to(cr, 6.0, 2.2);
        cairo_move_to(cr, 12.0, 2.2); cairo_line_to(cr, 16.0, 2.2); cairo_line_to(cr, 16.0, 6.2);
        cairo_move_to(cr, 2.0, 11.8); cairo_line_to(cr, 2.0, 15.8); cairo_line_to(cr, 6.0, 15.8);
        cairo_move_to(cr, 12.0, 15.8); cairo_line_to(cr, 16.0, 15.8); cairo_line_to(cr, 16.0, 11.8);
        cairo_stroke(cr);
        cairo_set_line_width(cr, 1.25);
        cairo_set_source_rgba(cr, fg.red, fg.green, fg.blue, fg.alpha * 0.55);
        rounded_rect(cr, 5.2, 5.4, 7.6, 7.2, 1.2);
        cairo_stroke(cr);
    } else if (k == HS_IC_TIME) {
        cairo_set_line_width(cr, 1.6);
        cairo_arc(cr, 9.0, 10.2, 5.7, 0, 2.0 * M_PI);
        cairo_stroke(cr);
        cairo_move_to(cr, 7.0, 2.2); cairo_line_to(cr, 11.0, 2.2);
        cairo_move_to(cr, 9.0, 2.2); cairo_line_to(cr, 9.0, 4.4);
        cairo_move_to(cr, 13.4, 5.0); cairo_line_to(cr, 14.8, 3.8);
        cairo_move_to(cr, 9.0, 10.2); cairo_line_to(cr, 9.0, 7.0);
        cairo_move_to(cr, 9.0, 10.2); cairo_line_to(cr, 11.4, 11.2);
        cairo_stroke(cr);
    } else if (k == HS_IC_SAVE) {
        cairo_set_line_width(cr, 1.55);
        cairo_move_to(cr, 3.0, 2.5);
        cairo_line_to(cr, 12.5, 2.5);
        cairo_line_to(cr, 15.5, 5.5);
        cairo_line_to(cr, 15.5, 14.5);
        cairo_arc(cr, 14.5, 14.5, 1.0, 0, M_PI * 0.5);
        cairo_line_to(cr, 3.5, 15.5);
        cairo_arc(cr, 3.5, 14.5, 1.0, M_PI * 0.5, M_PI);
        cairo_line_to(cr, 2.5, 3.5);
        cairo_arc(cr, 3.5, 3.5, 1.0, M_PI, M_PI * 1.5);
        cairo_stroke(cr);
        cairo_set_line_width(cr, 1.3);
        cairo_rectangle(cr, 5.5, 2.6, 5.6, 3.6);
        cairo_rectangle(cr, 5.2, 10.2, 7.6, 5.2);
        cairo_stroke(cr);
    } else if (k == HS_IC_CLOSE) {
        cairo_set_line_width(cr, 2.0);
        cairo_move_to(cr, 4.5, 4.5); cairo_line_to(cr, 13.5, 13.5);
        cairo_move_to(cr, 13.5, 4.5); cairo_line_to(cr, 4.5, 13.5);
        cairo_stroke(cr);
    }
    return FALSE;
}

static GtkWidget *make_icon_btn(HsIconKind kind, const char *text, GtkWidget **out_lbl) {
    GtkWidget *btn = gtk_button_new();
    gtk_widget_set_can_focus(btn, FALSE);
    GtkWidget *hb = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, text ? 7 : 0);
    gtk_widget_set_halign(hb, GTK_ALIGN_CENTER);
    GtkWidget *da = gtk_drawing_area_new();
    gtk_widget_set_size_request(da, 18, 18);
    gtk_widget_set_valign(da, GTK_ALIGN_CENTER);
    g_object_set_data(G_OBJECT(da), "hs-ic", GINT_TO_POINTER(kind));
    g_signal_connect(da, "draw", G_CALLBACK(on_hs_icon_draw), NULL);
    gtk_box_pack_start(GTK_BOX(hb), da, FALSE, FALSE, 0);
    if (text) {
        GtkWidget *lb = gtk_label_new(text);
        gtk_box_pack_start(GTK_BOX(hb), lb, FALSE, FALSE, 0);
        if (out_lbl) *out_lbl = lb;
    }
    gtk_container_add(GTK_CONTAINER(btn), hb);
    return btn;
}
"""

if "HS_IC_RECT" not in u:
    anchor = "/* ==================== CSS (DARK/LIGHT + ACCENT SYNC) ==================== */"
    assert anchor in u, "CSS anchor not found!"
    u = u.replace(anchor, icon_and_grab_code + "\n" + anchor, 1)

old_css_fn = re.compile(r'static void ui_apply_css\(SnipApp \*app\) \{.*?\n\}', re.S)
new_css_fn = r"""static void ui_apply_css(SnipApp *app) {
    bool dk = app->sys_dark;
    const char *card    = dk ? "#1b1e26" : "#ffffff";
    const char *card_hv = dk ? "#292e3b" : "#eaeef5";
    const char *fg      = dk ? "#f3f4f6" : "#15171c";
    const char *sub     = dk ? "#9aa1b0" : "#5e6472";
    const char *bdr     = dk ? "#303646" : "#d4dae6";
    const char *accent  = app->accent_hex[0] ? app->accent_hex : HS_DEFAULT_ACCENT;

    double lum = 0.299 * app->acc_r + 0.587 * app->acc_g + 0.114 * app->acc_b;
    app->accent_is_light = (lum > 0.58);
    const char *acc_fg = app->accent_is_light ? "#0b111c" : "#ffffff";

    gchar *css = g_strdup_printf(
        ".hs-pill-bar { background-color: rgba(20,23,31,0.95); border: 1px solid rgba(255,255,255,0.18); border-radius: 999px; padding: 5px 8px; }\n"
        ".hs-pill-sep { background-color: rgba(255,255,255,0.18); min-width: 1px; margin: 5px 3px; }\n"
        "button.hs-mode-btn { background-color: transparent; background-image: none; color: #e5e7eb; border: none; border-radius: 999px; padding: 5px 12px; font-size: 12.5px; font-weight: 600; min-height: 28px; }\n"
        "button.hs-mode-btn:hover { background-color: rgba(255,255,255,0.14); color: #ffffff; }\n"
        "button.hs-mode-active { background-color: %s; color: %s; }\n"
        "button.hs-mode-active:hover { background-color: %s; color: %s; }\n"
        "button.hs-close-btn { background-color: rgba(229,57,53,0.22); background-image: none; color: #ff6b72; border: none; border-radius: 999px; min-width: 30px; min-height: 30px; padding: 0; }\n"
        "button.hs-close-btn:hover { background-color: #e53935; color: #ffffff; }\n"
        "#hs-cd-win { background-color: transparent; }\n"
        ".hs-cd-card { background-color: rgba(20,23,31,0.94); border: 2px solid %s; border-radius: 18px; }\n"
        ".hs-cd-lbl { color: #ffffff; font-size: 36px; font-weight: 800; padding: 14px 26px; }\n"
        "#hs-toast { background-color: transparent; }\n"
        ".hs-toast-card { background-color: %s; color: %s; border: 1.5px solid %s; border-radius: 14px; }\n"
        ".hs-t-title { font-size: 13.5px; font-weight: 700; color: %s; }\n"
        ".hs-t-sub { font-size: 11.5px; color: %s; }\n"
        ".hs-t-badge { background-color: rgba(128,128,128,0.18); color: %s; border-radius: 6px; padding: 2px 7px; font-size: 11px; font-weight: 700; }\n"
        ".hs-thumb-frame { background-color: #0e1015; border: 1px solid %s; border-radius: 9px; padding: 4px; }\n"
        "button.hs-act-btn { background-color: %s; background-image: none; color: %s; border: 1px solid %s; border-radius: 999px; padding: 5px 11px; font-size: 12px; font-weight: 600; min-height: 28px; }\n"
        "button.hs-act-btn:hover { background-color: %s; color: %s; border-color: %s; }\n"
        "button.hs-act-primary { background-color: %s; background-image: none; color: %s; border: 1px solid %s; border-radius: 999px; padding: 5px 12px; font-size: 12px; font-weight: 700; min-height: 28px; }\n"
        "button.hs-act-primary:hover { opacity: 0.90; }\n"
        "button.hs-t-x { background-color: transparent; background-image: none; color: %s; border: none; border-radius: 999px; min-width: 26px; min-height: 26px; padding: 0; font-weight: 700; }\n"
        "button.hs-t-x:hover { background-color: rgba(229,57,53,0.22); color: #ff5c63; }\n"
        "progressbar.hs-prog trough { background-color: rgba(128,128,128,0.16); min-height: 3px; border-radius: 99px; border: none; }\n"
        "progressbar.hs-prog progress { background-color: %s; min-height: 3px; border-radius: 99px; border: none; }\n"
        "button:focus { outline: none; }\n",
        accent, acc_fg, accent, acc_fg,
        accent,
        card, fg, bdr,
        fg, sub, sub,
        bdr,
        card_hv, fg, bdr, accent, acc_fg, accent,
        accent, acc_fg, accent,
        sub,
        accent
    );

    if (!app->css_prov) {
        app->css_prov = gtk_css_provider_new();
        GdkScreen *scr = gdk_screen_get_default();
        if (scr) gtk_style_context_add_provider_for_screen(scr, GTK_STYLE_PROVIDER(app->css_prov), GTK_STYLE_PROVIDER_PRIORITY_USER + 15);
    }
    gtk_css_provider_load_from_data(app->css_prov, css, -1, NULL);
    g_free(css);
}"""
m_css = old_css_fn.search(u)
assert m_css, "ui_apply_css not found!"
u = u[:m_css.start()] + new_css_fn + u[m_css.end():]

# Release grab cleanly before hiding/destroying ov_win or quitting
u = u.replace(
    "    if (app->ov_win) {\n"
    "        gtk_widget_hide(app->ov_win);",
    "    hs_ungrab_overlay_input(app);\n"
    "    if (app->ov_win) {\n"
    "        gtk_widget_hide(app->ov_win);",
    1
)
u = u.replace(
    "    if (next > 0) {\n"
    "        if (app->ov_win) { gtk_widget_hide(app->ov_win);",
    "    if (next > 0) {\n"
    "        hs_ungrab_overlay_input(app);\n"
    "        if (app->ov_win) { gtk_widget_hide(app->ov_win);",
    1
)
u = u.replace(
    '    } else if (app->btn_delay) {\n'
    '        gtk_button_set_label(GTK_BUTTON(app->btn_delay), "⏱ 0s");\n'
    '    }',
    '    } else if (app->lbl_delay) {\n'
    '        gtk_label_set_text(GTK_LABEL(app->lbl_delay), "0s");\n'
    '    }',
    1
)
u = u.replace(
    '    gtk_button_set_label(GTK_BUTTON(app->btn_autosave), app->auto_save ? "Auto-Save: On" : "Auto-Save: Off");',
    '    if (app->lbl_autosave) gtk_label_set_text(GTK_LABEL(app->lbl_autosave), app->auto_save ? "Auto-Save: On" : "Auto-Save: Off");',
    1
)
u = u.replace(
    "static void on_ov_cancel_btn(GtkButton *b, gpointer data) { (void)b; (void)data; gtk_main_quit(); }",
    "static void on_ov_cancel_btn(GtkButton *b, gpointer data) { (void)b; hs_ungrab_overlay_input((SnipApp *)data); gtk_main_quit(); }",
    1
)
u = u.replace(
    "    if (ev->keyval == GDK_KEY_Escape) { gtk_main_quit(); return TRUE; }",
    "    if (ev->keyval == GDK_KEY_Escape) { hs_ungrab_overlay_input(app); gtk_main_quit(); return TRUE; }",
    1
)
u = u.replace(
    "    if (ev->button == 3) { gtk_main_quit(); return TRUE; }",
    "    if (ev->button == 3) { hs_ungrab_overlay_input(app); gtk_main_quit(); return TRUE; }",
    1
)

# Countdown window RGBA visual + inner card
old_cd = """    app->cd_win = gtk_window_new(GTK_WINDOW_POPUP);
    gtk_widget_set_name(app->cd_win, "hs-cd-win");
    gtk_window_set_keep_above(GTK_WINDOW(app->cd_win), TRUE);

    char b[32];
    snprintf(b, sizeof(b), "Snip in %d...", secs);
    app->cd_lbl = gtk_label_new(b);
    gtk_style_context_add_class(gtk_widget_get_style_context(app->cd_lbl), "hs-cd-lbl");
    gtk_container_add(GTK_CONTAINER(app->cd_win), app->cd_lbl);"""
new_cd = """    app->cd_win = gtk_window_new(GTK_WINDOW_POPUP);
    hs_set_rgba_visual(app->cd_win);
    gtk_widget_set_name(app->cd_win, "hs-cd-win");
    gtk_window_set_keep_above(GTK_WINDOW(app->cd_win), TRUE);

    GtkWidget *cd_card = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
    gtk_style_context_add_class(gtk_widget_get_style_context(cd_card), "hs-cd-card");
    char b[32];
    snprintf(b, sizeof(b), "Snip in %d...", secs);
    app->cd_lbl = gtk_label_new(b);
    gtk_style_context_add_class(gtk_widget_get_style_context(app->cd_lbl), "hs-cd-lbl");
    gtk_box_pack_start(GTK_BOX(cd_card), app->cd_lbl, TRUE, TRUE, 0);
    gtk_container_add(GTK_CONTAINER(app->cd_win), cd_card);"""
assert old_cd in u, "cd_win block not found!"
u = u.replace(old_cd, new_cd, 1)

# Top-most GTK_WINDOW_POPUP (override_redirect) + Seat Grab above Taskbar & Start Menu
old_ov_win = """    app->ov_win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_window_set_decorated(GTK_WINDOW(app->ov_win), FALSE);
    gtk_window_set_skip_taskbar_hint(GTK_WINDOW(app->ov_win), TRUE);
    gtk_window_set_skip_pager_hint(GTK_WINDOW(app->ov_win), TRUE);
    gtk_window_set_keep_above(GTK_WINDOW(app->ov_win), TRUE);
    gtk_window_set_default_size(GTK_WINDOW(app->ov_win), app->scr_w, app->scr_h);
    gtk_window_move(GTK_WINDOW(app->ov_win), 0, 0);
    gtk_window_fullscreen(GTK_WINDOW(app->ov_win));
    g_signal_connect(app->ov_win, "key-press-event", G_CALLBACK(on_ov_key), app);"""

new_ov_win = """    /* GTK_WINDOW_POPUP sets X11 override_redirect so overlay sits ABOVE Taskbar & Start Menu */
    app->ov_win = gtk_window_new(GTK_WINDOW_POPUP);
    gtk_window_set_decorated(GTK_WINDOW(app->ov_win), FALSE);
    gtk_window_set_skip_taskbar_hint(GTK_WINDOW(app->ov_win), TRUE);
    gtk_window_set_skip_pager_hint(GTK_WINDOW(app->ov_win), TRUE);
    gtk_window_set_keep_above(GTK_WINDOW(app->ov_win), TRUE);
    gtk_window_set_accept_focus(GTK_WINDOW(app->ov_win), TRUE);
    gtk_window_set_default_size(GTK_WINDOW(app->ov_win), app->scr_w, app->scr_h);
    gtk_window_resize(GTK_WINDOW(app->ov_win), app->scr_w, app->scr_h);
    gtk_window_move(GTK_WINDOW(app->ov_win), 0, 0);
    gtk_widget_add_events(app->ov_win, GDK_KEY_PRESS_MASK);
    g_signal_connect(app->ov_win, "key-press-event", G_CALLBACK(on_ov_key), app);"""
assert old_ov_win in u, "ov_win setup block not found!"
u = u.replace(old_ov_win, new_ov_win, 1)

old_ov_show = """    /* Crosshair cursor on canvas */
    GdkWindow *gw = gtk_widget_get_window(app->ov_area);
    if (gw) {
        GdkCursor *cur = gdk_cursor_new_for_display(gdk_window_get_display(gw), GDK_CROSSHAIR);
        if (cur) { gdk_window_set_cursor(gw, cur); g_object_unref(cur); }
    }
    gtk_window_present(GTK_WINDOW(app->ov_win));"""

new_ov_show = """    /* Raise above Taskbar & Start Menu and grab pointer+keyboard so menus underneath never intercept clicks */
    GdkWindow *gw = gtk_widget_get_window(app->ov_area);
    if (gw) {
        GdkCursor *cur = gdk_cursor_new_for_display(gdk_window_get_display(gw), GDK_CROSSHAIR);
        if (cur) { gdk_window_set_cursor(gw, cur); g_object_unref(cur); }
    }
    hs_grab_overlay_input(app);"""
assert old_ov_show in u, "ov_win show block not found!"
u = u.replace(old_ov_show, new_ov_show, 1)

# Floating pill bar with crisp Cairo vector icons
old_bar = """    const char *mlbls[4] = { "▭ Rect", "✎ Freeform", "❏ Window", "⛶ Fullscreen" };
    const char *mtips[4] = { "Rectangular Snip (1)", "Freeform Lasso Snip (2)", "Window Snip (3)", "Capture Fullscreen Now (4)" };
    for (int i = 0; i < 4; i++) {
        app->mode_btns[i] = gtk_button_new_with_label(mlbls[i]);
        gtk_widget_set_can_focus(app->mode_btns[i], FALSE);
        gtk_widget_set_tooltip_text(app->mode_btns[i], mtips[i]);
        gtk_style_context_add_class(gtk_widget_get_style_context(app->mode_btns[i]), "hs-mode-btn");
        g_object_set_data(G_OBJECT(app->mode_btns[i]), "snip-mode", GINT_TO_POINTER(i));
        g_signal_connect(app->mode_btns[i], "clicked", G_CALLBACK(on_mode_btn_clicked), app);
        gtk_box_pack_start(GTK_BOX(app->bar_box), app->mode_btns[i], FALSE, FALSE, 0);
    }

    gtk_box_pack_start(GTK_BOX(app->bar_box), gtk_separator_new(GTK_ORIENTATION_VERTICAL), FALSE, FALSE, 4);

    char dlbl[24];
    snprintf(dlbl, sizeof(dlbl), "⏱ %ds", app->delay_sec);
    app->btn_delay = gtk_button_new_with_label(dlbl);
    gtk_widget_set_can_focus(app->btn_delay, FALSE);
    gtk_widget_set_tooltip_text(app->btn_delay, "Delay capture (cycles 0s / 3s / 5s)");
    gtk_style_context_add_class(gtk_widget_get_style_context(app->btn_delay), "hs-mode-btn");
    g_signal_connect(app->btn_delay, "clicked", G_CALLBACK(on_delay_btn_clicked), app);
    gtk_box_pack_start(GTK_BOX(app->bar_box), app->btn_delay, FALSE, FALSE, 0);

    app->btn_autosave = gtk_button_new_with_label(app->auto_save ? "Auto-Save: On" : "Auto-Save: Off");
    gtk_widget_set_can_focus(app->btn_autosave, FALSE);
    gtk_widget_set_tooltip_text(app->btn_autosave, "Automatically save every snip to ~/Pictures/Screenshots");
    gtk_style_context_add_class(gtk_widget_get_style_context(app->btn_autosave), "hs-mode-btn");
    if (app->auto_save) gtk_style_context_add_class(gtk_widget_get_style_context(app->btn_autosave), "hs-mode-active");
    g_signal_connect(app->btn_autosave, "clicked", G_CALLBACK(on_autosave_toggled), app);
    gtk_box_pack_start(GTK_BOX(app->bar_box), app->btn_autosave, FALSE, FALSE, 0);

    GtkWidget *b_x = gtk_button_new_with_label("✕");
    gtk_widget_set_can_focus(b_x, FALSE);
    gtk_widget_set_tooltip_text(b_x, "Cancel (Esc)");
    gtk_style_context_add_class(gtk_widget_get_style_context(b_x), "hs-close-btn");
    g_signal_connect(b_x, "clicked", G_CALLBACK(on_ov_cancel_btn), app);
    gtk_box_pack_start(GTK_BOX(app->bar_box), b_x, FALSE, FALSE, 2);"""

new_bar = """    const char *mlbls[4]     = { "Rect", "Freeform", "Window", "Fullscreen" };
    const HsIconKind mics[4] = { HS_IC_RECT, HS_IC_FREE, HS_IC_WIN, HS_IC_FULL };
    const char *mtips[4]     = { "Rectangular Snip (1)", "Freeform Lasso Snip (2)", "Window Snip (3)", "Capture Fullscreen Now (4)" };
    for (int i = 0; i < 4; i++) {
        app->mode_btns[i] = make_icon_btn(mics[i], mlbls[i], NULL);
        gtk_widget_set_tooltip_text(app->mode_btns[i], mtips[i]);
        gtk_style_context_add_class(gtk_widget_get_style_context(app->mode_btns[i]), "hs-mode-btn");
        g_object_set_data(G_OBJECT(app->mode_btns[i]), "snip-mode", GINT_TO_POINTER(i));
        g_signal_connect(app->mode_btns[i], "clicked", G_CALLBACK(on_mode_btn_clicked), app);
        gtk_box_pack_start(GTK_BOX(app->bar_box), app->mode_btns[i], FALSE, FALSE, 0);
    }

    GtkWidget *sep1 = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    gtk_style_context_add_class(gtk_widget_get_style_context(sep1), "hs-pill-sep");
    gtk_box_pack_start(GTK_BOX(app->bar_box), sep1, FALSE, FALSE, 2);

    char dlbl[16];
    snprintf(dlbl, sizeof(dlbl), "%ds", app->delay_sec);
    app->btn_delay = make_icon_btn(HS_IC_TIME, dlbl, &app->lbl_delay);
    gtk_widget_set_tooltip_text(app->btn_delay, "Delay capture (cycles 0s / 3s / 5s)");
    gtk_style_context_add_class(gtk_widget_get_style_context(app->btn_delay), "hs-mode-btn");
    g_signal_connect(app->btn_delay, "clicked", G_CALLBACK(on_delay_btn_clicked), app);
    gtk_box_pack_start(GTK_BOX(app->bar_box), app->btn_delay, FALSE, FALSE, 0);

    app->btn_autosave = make_icon_btn(HS_IC_SAVE, app->auto_save ? "Auto-Save: On" : "Auto-Save: Off", &app->lbl_autosave);
    gtk_widget_set_tooltip_text(app->btn_autosave, "Automatically save every snip to ~/Pictures/Screenshots");
    gtk_style_context_add_class(gtk_widget_get_style_context(app->btn_autosave), "hs-mode-btn");
    if (app->auto_save) gtk_style_context_add_class(gtk_widget_get_style_context(app->btn_autosave), "hs-mode-active");
    g_signal_connect(app->btn_autosave, "clicked", G_CALLBACK(on_autosave_toggled), app);
    gtk_box_pack_start(GTK_BOX(app->bar_box), app->btn_autosave, FALSE, FALSE, 0);

    GtkWidget *sep2 = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    gtk_style_context_add_class(gtk_widget_get_style_context(sep2), "hs-pill-sep");
    gtk_box_pack_start(GTK_BOX(app->bar_box), sep2, FALSE, FALSE, 2);

    GtkWidget *b_x = make_icon_btn(HS_IC_CLOSE, NULL, NULL);
    gtk_widget_set_tooltip_text(b_x, "Cancel (Esc)");
    gtk_style_context_add_class(gtk_widget_get_style_context(b_x), "hs-close-btn");
    g_signal_connect(b_x, "clicked", G_CALLBACK(on_ov_cancel_btn), app);
    gtk_box_pack_start(GTK_BOX(app->bar_box), b_x, FALSE, FALSE, 2);"""
assert old_bar in u, "Floating pill bar block not found!"
u = u.replace(old_bar, new_bar, 1)

# Upgrade Toast Window with RGBA visual + clean rounded card + XRaiseWindow above taskbar
old_toast_win = """    app->toast_win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_widget_set_name(app->toast_win, "hs-toast");"""
new_toast_win = """    app->toast_win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    hs_set_rgba_visual(app->toast_win);
    gtk_widget_set_name(app->toast_win, "hs-toast");"""
assert old_toast_win in u, "toast_win anchor not found!"
u = u.replace(old_toast_win, new_toast_win, 1)

old_toast_vb = """    GtkWidget *vb = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
    gtk_container_set_border_width(GTK_CONTAINER(vb), 12);
    gtk_widget_set_size_request(vb, 344, -1);"""
new_toast_vb = """    GtkWidget *vb = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
    gtk_container_set_border_width(GTK_CONTAINER(vb), 12);
    gtk_widget_set_size_request(vb, 348, -1);
    gtk_style_context_add_class(gtk_widget_get_style_context(vb), "hs-toast-card");"""
assert old_toast_vb in u, "toast vb anchor not found!"
u = u.replace(old_toast_vb, new_toast_vb, 1)

u = u.replace(
    "    gtk_window_move(GTK_WINDOW(app->toast_win), px, py);\n",
    "    gtk_window_move(GTK_WINDOW(app->toast_win), px, py);\n    hs_raise_x11_top(app->toast_win);\n",
    1
)

u = u.replace(
    'else                     gtk_style_context_remove_class(sc, "hs-mode-active");',
    'else                     gtk_style_context_remove_class(sc, "hs-mode-active");\n'
    '        gtk_widget_queue_draw(app->mode_btns[i]);',
    1
)

open(up, "w").write(u)
print("[OK] Patched hikmah-snip -> v" + ver + " (Top-Most Override-Redirect Overlay + Seat Grab + Crisp 18x18 Cairo Vector Icons)")
PY_SNIP_102

sudo -v
mkdir -p "$DEB_OUT_DIR" "$STORE_DIR/deb"

echo "[1/4] Compiling hikmah-snip v${SNIP_VER}..."
BIN_SRC=""
if [ -x "$ROOTFS_DIR/usr/bin/gcc" ] && sudo chroot "$ROOTFS_DIR" pkg-config --exists gtk+-3.0 x11 2>/dev/null; then
    sudo mount --bind /dev "$ROOTFS_DIR/dev"
    sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
    sudo mount --bind /proc "$ROOTFS_DIR/proc"
    sudo mount --bind /sys "$ROOTFS_DIR/sys"
    sudo rm -rf "$ROOTFS_DIR/tmp/snip-build" && sudo mkdir -p "$ROOTFS_DIR/tmp/snip-build"
    sudo cp -f "$SRC_SNIP"/* "$ROOTFS_DIR/tmp/snip-build/"
    sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CH_S'
cd /tmp/snip-build
make clean >/dev/null && make
install -m 755 hikmah-snip /usr/bin/hikmah-snip
ln -sf /usr/bin/hikmah-snip /usr/bin/snip
CH_S
    sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"
    BIN_SRC="$ROOTFS_DIR/usr/bin/hikmah-snip"
    cp -f "$BIN_SRC" "$SRC_SNIP/hikmah-snip"
else
    make -C "$SRC_SNIP" clean >/dev/null && make -C "$SRC_SNIP"
    BIN_SRC="$SRC_SNIP/hikmah-snip"
fi

echo "[2/4] Building hikmah-snip_${SNIP_VER}_amd64.deb + .hik..."
mkdir -p "$ST_DEB/DEBIAN" "$ST_DEB/usr/bin" "$ST_DEB/usr/share/applications" "$ST_DEB/usr/share/icons/hicolor/scalable/apps"
sudo cp -f "$BIN_SRC" "$ST_DEB/usr/bin/hikmah-snip"
ln -sf /usr/bin/hikmah-snip "$ST_DEB/usr/bin/snip"
cp -f "$OVERLAY_DIR/usr/share/applications/hikmah-snip.desktop" "$ST_DEB/usr/share/applications/"
cp -f "$SRC_SNIP/hikmah-snip.svg" "$ST_DEB/usr/share/icons/hicolor/scalable/apps/hikmah-snip.svg"
sudo chmod 755 "$ST_DEB/usr/bin/hikmah-snip"
chmod 644 "$ST_DEB/usr/share/applications/hikmah-snip.desktop" "$ST_DEB/usr/share/icons/hicolor/scalable/apps/hikmah-snip.svg"

KB=$(du -sk --exclude=DEBIAN "$ST_DEB" | awk '{print $1}')
cat << CTRL_EOF > "$ST_DEB/DEBIAN/control"
Package: hikmah-snip
Version: ${SNIP_VER}
Section: utils
Priority: optional
Architecture: amd64
Installed-Size: ${KB}
Maintainer: Cobra Golem Tech <linux@cobragolem.in>
Depends: libgtk-3-0t64 | libgtk-3-0, libx11-6, xclip
Recommends: tesseract-ocr, hikmah-gallery
Description: Snipping Tool (hikmah-snip v${SNIP_VER}) - Windows 10/11 style Top-Most Screenshot Overlay with Crisp Vector Icons, 2x Magnifier & OCR
CTRL_EOF
printf '#!/bin/sh\nset -e\nupdate-desktop-database /usr/share/applications 2>/dev/null || true\ngtk-update-icon-cache -f /usr/share/icons/hicolor 2>/dev/null || true\nexit 0\n' > "$ST_DEB/DEBIAN/postinst"
chmod 755 "$ST_DEB/DEBIAN/postinst"

rm -f "$DEB_OUT_DIR"/hikmah-snip_*.deb "$STORE_DIR/deb"/hikmah-snip_*.deb
SNIP_DEB="$DEB_OUT_DIR/hikmah-snip_${SNIP_VER}_amd64.deb"
sudo dpkg-deb --build --root-owner-group "$ST_DEB" "$SNIP_DEB" >/dev/null
sudo chown "$USER:$USER" "$SNIP_DEB"

echo "[3/4] Installing hikmah-snip v${SNIP_VER} on Host (and OG rootfs if present)..."
pkill -u "$USER" -x hikmah-snip 2>/dev/null || true
sudo apt-get install -y --reinstall "$SNIP_DEB"

if [ -d "$ROOTFS_DIR/usr" ] && [ -x "$ROOTFS_DIR/usr/bin/dpkg" ]; then
    sudo mount --bind /dev "$ROOTFS_DIR/dev"
    sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
    sudo mount --bind /proc "$ROOTFS_DIR/proc"
    sudo mount --bind /sys "$ROOTFS_DIR/sys"
    sudo rm -rf "$ROOTFS_DIR/tmp/snip-deb" && sudo mkdir -p "$ROOTFS_DIR/tmp/snip-deb"
    sudo cp -f "$SNIP_DEB" "$ROOTFS_DIR/tmp/snip-deb/"
    sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CH_I'
dpkg -i --force-overwrite /tmp/snip-deb/*.deb 2>/dev/null || true
update-desktop-database /usr/share/applications /usr/local/share/applications 2>/dev/null || true
CH_I
    sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"
fi

echo "[4/4] Syncing hikmahstore & hikmah-v2 to GitHub..."
if [ -d "$STORE_DIR" ]; then
    mkdir -p "$STORE_DIR/deb" "$STORE_DIR/apps/hikmah-snip/src"
    cp -f "$SNIP_DEB" "$STORE_DIR/deb/"
    cp -f "$SRC_SNIP"/* "$STORE_DIR/apps/hikmah-snip/src/"
    if [ -x "$SCRIPTS_DIR/store-publish.sh" ]; then
        mkdir -p "$ST_HIK/usr/bin" "$ST_HIK/usr/share/applications" "$ST_HIK/usr/share/icons/hicolor/scalable/apps"
        cp -f "$BIN_SRC" "$ST_HIK/usr/bin/hikmah-snip"
        ln -sf /usr/bin/hikmah-snip "$ST_HIK/usr/bin/snip"
        cp -f "$OVERLAY_DIR/usr/share/applications/hikmah-snip.desktop" "$ST_HIK/usr/share/applications/"
        cp -f "$SRC_SNIP/hikmah-snip.svg" "$ST_HIK/usr/share/icons/hicolor/scalable/apps/hikmah-snip.svg"
        bash "$SCRIPTS_DIR/store-publish.sh" "hikmah-snip" "Snipping Tool" "${SNIP_VER}" "Utility" \
            "libgtk-3-0, libx11-6, xclip" "Windows 10/11 style Top-Most Screen Capture with Crisp Vector Icons, 2x Magnifier & OCR" "$ST_HIK" --no-push >/dev/null
    fi
fi

for REPO in "$STORE_DIR" "$V2_DIR"; do
    if [ -d "$REPO/.git" ]; then
        cd "$REPO"
        git add -A
        git diff --cached --quiet || git commit -m "Hikmah Snip v${SNIP_VER} (Top-Most Override-Redirect Overlay Above Taskbar & Start Menu, Seat Grab, Crisp 18x18 Cairo Vector Icons)"
        git pull --rebase origin main || true
        git push -u origin main
        echo "  [OK] $(basename "$REPO") -> $(git log -1 --oneline)"
    fi
done

echo "=================================================================="
echo "  HIKMAH SNIP v${SNIP_VER} LIVE & PUSHED!  Test: PrintScreen ya snip"
echo "=================================================================="
