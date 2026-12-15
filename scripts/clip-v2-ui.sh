#!/usr/bin/env bash
set -euo pipefail

V2_DIR="$HOME/hikmah-v2"
SRC_CLIP="$V2_DIR/src/hikmah-clipboard"
[ -f "$SRC_CLIP/hikmah-clipboard.h" ] && [ -f "$SRC_CLIP/hc_catalog.h" ] && [ -f "$SRC_CLIP/hc_core.c" ] || {
    echo "[ERROR] Pehle Step 2 (clip-v2-catalog.sh) run karo!"; exit 1;
}

cat << 'HC_P1_EOF' > "$SRC_CLIP/hc_ui.part1"
#include "hikmah-clipboard.h"
#include "hc_catalog.h"

static int g_drag_off_x = 0;
static int g_drag_off_y = 0;

/* ==================== FLUENT-STYLE CAIRO VECTOR ICONS ==================== */
typedef enum {
    HC_IC_CLIP  = 0,
    HC_IC_EMOJI = 1,
    HC_IC_KAO   = 2,
    HC_IC_SYM   = 3,
    HC_IC_PIN   = 4,
    HC_IC_TRASH = 5,
    HC_IC_CLOSE = 6
} HcIconKind;

static gboolean on_rgba_bg_draw(GtkWidget *w, cairo_t *cr, gpointer data) {
    (void)w; (void)data;
    cairo_save(cr);
    cairo_set_operator(cr, CAIRO_OPERATOR_SOURCE);
    cairo_set_source_rgba(cr, 0.0, 0.0, 0.0, 0.0);
    cairo_paint(cr);
    cairo_restore(cr);
    return FALSE;
}

static void hc_set_rgba_visual(GtkWidget *win) {
    GdkScreen *scr = gtk_widget_get_screen(win);
    if (!scr) return;
    GdkVisual *vis = gdk_screen_get_rgba_visual(scr);
    if (vis) {
        gtk_widget_set_visual(win, vis);
        gtk_widget_set_app_paintable(win, TRUE);
        g_signal_connect(win, "draw", G_CALLBACK(on_rgba_bg_draw), NULL);
    }
}

static void hc_rounded_rect(cairo_t *cr, double x, double y, double w, double h, double r) {
    cairo_new_sub_path(cr);
    cairo_arc(cr, x + w - r, y + r,     r, -M_PI * 0.5, 0.0);
    cairo_arc(cr, x + w - r, y + h - r, r,  0.0,        M_PI * 0.5);
    cairo_arc(cr, x + r,     y + h - r, r,  M_PI * 0.5, M_PI);
    cairo_arc(cr, x + r,     y + r,     r,  M_PI,       M_PI * 1.5);
    cairo_close_path(cr);
}

static gboolean on_hc_icon_draw(GtkWidget *w, cairo_t *cr, gpointer data) {
    (void)data;
    HcIconKind k = (HcIconKind)GPOINTER_TO_INT(g_object_get_data(G_OBJECT(w), "hc-ic"));
    bool filled  = (GPOINTER_TO_INT(g_object_get_data(G_OBJECT(w), "hc-fill")) != 0);
    GtkStyleContext *sc = gtk_widget_get_style_context(w);
    GdkRGBA fg;
    gtk_style_context_get_color(sc, gtk_style_context_get_state(sc), &fg);
    cairo_set_source_rgba(cr, fg.red, fg.green, fg.blue, fg.alpha);
    cairo_set_line_cap(cr, CAIRO_LINE_CAP_ROUND);
    cairo_set_line_join(cr, CAIRO_LINE_JOIN_ROUND);

    int aw = gtk_widget_get_allocated_width(w);
    int ah = gtk_widget_get_allocated_height(w);
    cairo_translate(cr, (aw - 16.0) * 0.5, (ah - 16.0) * 0.5);

    if (k == HC_IC_CLIP) {
        cairo_set_line_width(cr, 1.45);
        hc_rounded_rect(cr, 3.0, 3.2, 10.0, 11.2, 2.0);
        cairo_stroke(cr);
        hc_rounded_rect(cr, 5.4, 1.4, 5.2, 2.8, 1.0);
        cairo_fill(cr);
        cairo_set_line_width(cr, 1.3);
        cairo_move_to(cr, 5.4, 7.6);  cairo_line_to(cr, 10.6, 7.6);
        cairo_move_to(cr, 5.4, 10.6); cairo_line_to(cr, 9.2, 10.6);
        cairo_stroke(cr);
    } else if (k == HC_IC_EMOJI) {
        cairo_set_line_width(cr, 1.45);
        cairo_arc(cr, 8.0, 8.0, 6.0, 0, 2.0 * M_PI);
        cairo_stroke(cr);
        cairo_arc(cr, 6.0, 6.8, 0.9, 0, 2.0 * M_PI); cairo_fill(cr);
        cairo_arc(cr, 10.0, 6.8, 0.9, 0, 2.0 * M_PI); cairo_fill(cr);
        cairo_arc(cr, 8.0, 8.2, 3.2, 0.18 * M_PI, 0.82 * M_PI);
        cairo_stroke(cr);
    } else if (k == HC_IC_KAO) {
        cairo_set_line_width(cr, 1.5);
        cairo_arc(cr, 5.2, 6.2, 1.05, 0, 2.0 * M_PI); cairo_fill(cr);
        cairo_move_to(cr, 9.2, 6.2);  cairo_line_to(cr, 12.2, 6.2);
        cairo_stroke(cr);
        cairo_arc(cr, 8.0, 8.8, 3.0, 0.15 * M_PI, 0.85 * M_PI);
        cairo_stroke(cr);
        cairo_arc(cr, 2.2, 8.0, 4.8, -0.35 * M_PI, 0.35 * M_PI);
        cairo_stroke(cr);
        cairo_arc(cr, 13.8, 8.0, 4.8, 0.65 * M_PI, 1.35 * M_PI);
        cairo_stroke(cr);
    } else if (k == HC_IC_SYM) {
        cairo_set_line_width(cr, 1.55);
        cairo_arc(cr, 8.0, 7.2, 4.6, 0.72 * M_PI, 2.28 * M_PI);
        cairo_stroke(cr);
        cairo_move_to(cr, 2.6, 13.0); cairo_line_to(cr, 5.8, 13.0);
        cairo_move_to(cr, 10.2, 13.0); cairo_line_to(cr, 13.4, 13.0);
        cairo_move_to(cr, 5.2, 10.8); cairo_line_to(cr, 5.8, 13.0);
        cairo_move_to(cr, 10.8, 10.8); cairo_line_to(cr, 10.2, 13.0);
        cairo_stroke(cr);
    } else if (k == HC_IC_PIN) {
        cairo_save(cr);
        cairo_translate(cr, 8.0, 8.0);
        cairo_rotate(cr, M_PI * 0.25);
        cairo_set_line_width(cr, 1.45);
        cairo_move_to(cr, -3.0, -5.2);
        cairo_line_to(cr,  3.0, -5.2);
        cairo_line_to(cr,  2.2, -0.4);
        cairo_line_to(cr,  4.0,  1.4);
        cairo_line_to(cr, -4.0,  1.4);
        cairo_line_to(cr, -2.2, -0.4);
        cairo_close_path(cr);
        if (filled) cairo_fill_preserve(cr);
        cairo_stroke(cr);
        cairo_move_to(cr, 0.0, 1.4);
        cairo_line_to(cr, 0.0, 6.2);
        cairo_stroke(cr);
        cairo_restore(cr);
    } else if (k == HC_IC_TRASH) {
        cairo_set_line_width(cr, 1.4);
        cairo_move_to(cr, 2.5, 4.2); cairo_line_to(cr, 13.5, 4.2);
        cairo_move_to(cr, 6.0, 2.2); cairo_line_to(cr, 10.0, 2.2);
        cairo_move_to(cr, 4.0, 4.2); cairo_line_to(cr, 4.8, 13.5);
        cairo_line_to(cr, 11.2, 13.5); cairo_line_to(cr, 12.0, 4.2);
        cairo_move_to(cr, 6.8, 6.8); cairo_line_to(cr, 6.8, 11.2);
        cairo_move_to(cr, 9.2, 6.8); cairo_line_to(cr, 9.2, 11.2);
        cairo_stroke(cr);
    } else if (k == HC_IC_CLOSE) {
        cairo_set_line_width(cr, 1.8);
        cairo_move_to(cr, 4.0, 4.0);  cairo_line_to(cr, 12.0, 12.0);
        cairo_move_to(cr, 12.0, 4.0); cairo_line_to(cr, 4.0, 12.0);
        cairo_stroke(cr);
    }
    return FALSE;
}

static GtkWidget *make_hc_icon_btn(HcIconKind kind, bool filled, const char *text) {
    GtkWidget *btn = gtk_button_new();
    gtk_widget_set_can_focus(btn, FALSE);
    GtkWidget *hb = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, text ? 5 : 0);
    gtk_widget_set_halign(hb, GTK_ALIGN_CENTER);
    GtkWidget *da = gtk_drawing_area_new();
    gtk_widget_set_size_request(da, 16, 16);
    gtk_widget_set_valign(da, GTK_ALIGN_CENTER);
    g_object_set_data(G_OBJECT(da), "hc-ic", GINT_TO_POINTER(kind));
    g_object_set_data(G_OBJECT(da), "hc-fill", GINT_TO_POINTER(filled ? 1 : 0));
    g_signal_connect(da, "draw", G_CALLBACK(on_hc_icon_draw), NULL);
    gtk_box_pack_start(GTK_BOX(hb), da, FALSE, FALSE, 0);
    if (text) {
        GtkWidget *lb = gtk_label_new(text);
        gtk_box_pack_start(GTK_BOX(hb), lb, FALSE, FALSE, 0);
    }
    gtk_container_add(GTK_CONTAINER(btn), hb);
    return btn;
}

/* ==================== CSS (WINDOWS 11 DARK/LIGHT + AUTO-CONTRAST ACCENT) ==================== */
void hc_ui_apply_css(ClipApp *app) {
    bool dk = app->sys_dark;
    const char *win_bg  = dk ? "rgba(22,25,33,0.97)" : "rgba(248,250,253,0.98)";
    const char *card    = dk ? "#20242f" : "#ffffff";
    const char *card_hv = dk ? "#292f3e" : "#eef2f8";
    const char *fg      = dk ? "#f3f4f6" : "#15171c";
    const char *sub     = dk ? "#949cab" : "#616878";
    const char *bdr     = dk ? "#313747" : "#d5dce8";
    const char *grip    = dk ? "rgba(255,255,255,0.22)" : "rgba(0,0,0,0.20)";
    const char *accent  = app->accent_hex[0] ? app->accent_hex : HC_DEFAULT_ACCENT;
    const char *acc_fg  = app->accent_is_light ? "#0b111c" : "#ffffff";

    gchar *css = g_strdup_printf(
        "#hc-win { background-color: transparent; }\n"
        ".hc-root { background-color: %s; color: %s; border: 1.5px solid %s; border-radius: 14px; }\n"
        ".hc-drag-strip { padding: 6px 12px 2px 12px; }\n"
        ".hc-drag-pill { background-color: %s; border-radius: 999px; min-width: 44px; min-height: 4px; }\n"
        ".hc-hdr { padding: 4px 10px 6px 10px; }\n"
        "button.hc-tab-btn { background-color: transparent; background-image: none; color: %s; border: none; border-radius: 999px; padding: 5px 9px; font-size: 12px; font-weight: 700; min-height: 28px; }\n"
        "button.hc-tab-btn:hover { background-color: %s; color: %s; }\n"
        "button.hc-tab-active { background-color: %s; color: %s; }\n"
        "button.hc-tab-active:hover { background-color: %s; color: %s; }\n"
        "button.hc-clear-btn { background-color: transparent; background-image: none; color: %s; border: 1px solid %s; border-radius: 999px; padding: 2px 9px; font-size: 11px; font-weight: 600; min-height: 24px; }\n"
        "button.hc-clear-btn:hover { background-color: rgba(229,57,53,0.18); color: #ff6b72; border-color: rgba(229,57,53,0.45); }\n"
        "button.hc-x-btn { background-color: transparent; background-image: none; color: %s; border: none; border-radius: 999px; min-width: 26px; min-height: 26px; padding: 0; }\n"
        "button.hc-x-btn:hover { background-color: rgba(229,57,53,0.22); color: #ff5c63; }\n"
        ".hc-search { background-color: %s; color: %s; border: 1px solid %s; border-radius: 999px; min-height: 30px; padding: 0 11px; font-size: 12.5px; }\n"
        ".hc-search:focus { border-color: %s; }\n"
        ".hc-cat-title { color: %s; font-size: 11px; font-weight: 700; padding: 2px 12px 4px 12px; }\n"
        "list.hc-list { background-color: transparent; }\n"
        "list.hc-list row { background-color: transparent; padding: 3px 10px; }\n"
        "list.hc-list row:selected { background-color: transparent; }\n"
        ".hc-card { background-color: %s; border: 1px solid %s; border-radius: 10px; padding: 9px 10px; }\n"
        "list.hc-list row:hover .hc-card { background-color: %s; }\n"
        "list.hc-list row:selected .hc-card { border: 1.5px solid %s; background-color: %s; }\n"
        ".hc-card-pinned { border-left: 3.5px solid %s; }\n"
        ".hc-item-text { color: %s; font-size: 12.5px; }\n"
        ".hc-item-meta { color: %s; font-size: 10.5px; font-weight: 600; }\n"
        ".hc-pin-badge { color: %s; font-size: 10.5px; font-weight: 700; }\n"
        ".hc-thumb-wrap { background-color: #0e1016; border: 1px solid %s; border-radius: 7px; padding: 3px; }\n"
        "button.hc-mini-btn { background-color: transparent; background-image: none; color: %s; border: none; border-radius: 7px; min-width: 26px; min-height: 26px; padding: 0; }\n"
        "button.hc-mini-btn:hover { background-color: rgba(128,128,128,0.22); color: %s; }\n"
        "button.hc-pin-on { color: %s; }\n"
        "button.hc-del-btn:hover { background-color: rgba(229,57,53,0.22); color: #ff6b72; }\n"
        "button.hc-emoji-btn { background-color: transparent; background-image: none; color: %s; border: 1px solid transparent; border-radius: 9px; font-size: 21px; min-width: 44px; min-height: 40px; padding: 0; }\n"
        "button.hc-emoji-btn:hover { background-color: %s; border-color: %s; }\n"
        "button.hc-kao-btn { background-color: %s; background-image: none; color: %s; border: 1px solid %s; border-radius: 9px; font-size: 12.5px; padding: 7px 9px; min-height: 34px; }\n"
        "button.hc-kao-btn:hover { background-color: %s; border-color: %s; }\n"
        "button.hc-sym-btn { background-color: %s; background-image: none; color: %s; border: 1px solid %s; border-radius: 9px; font-size: 17px; min-width: 44px; min-height: 38px; padding: 0; }\n"
        "button.hc-sym-btn:hover { background-color: %s; border-color: %s; }\n"
        ".hc-cat-bar { border-top: 1px solid %s; padding: 5px 8px; }\n"
        "button.hc-cat-btn { background-color: transparent; background-image: none; color: %s; border: none; border-radius: 8px; padding: 4px 7px; font-size: 12.5px; font-weight: 700; min-width: 30px; min-height: 28px; }\n"
        "button.hc-cat-btn:hover { background-color: %s; color: %s; }\n"
        "button.hc-cat-active { background-color: %s; color: %s; }\n"
        "button.hc-cat-active:hover { background-color: %s; color: %s; }\n"
        ".hc-empty { color: %s; font-size: 12.5px; padding: 36px 20px; }\n"
        ".hc-footer { border-top: 1px solid %s; padding: 6px 12px; font-size: 11px; color: %s; }\n"
        "scrollbar { background-color: transparent; border: none; }\n"
        "scrollbar trough { background-color: transparent; border: none; min-width: 8px; }\n"
        "scrollbar slider { background-color: rgba(140,148,165,0.32); border-radius: 999px; min-width: 5px; min-height: 32px; margin: 2px; border: none; }\n"
        "scrollbar slider:hover { background-color: rgba(140,148,165,0.58); }\n"
        "button:focus, entry:focus { outline: none; }\n",
        win_bg, fg, bdr,
        grip,
        sub, card_hv, fg, accent, acc_fg, accent, acc_fg,
        sub, bdr,
        sub,
        card, fg, bdr, accent,
        sub,
        card, bdr, card_hv, accent, card_hv, accent,
        fg, sub, accent, bdr,
        sub, fg, accent,
        fg, card_hv, accent,
        card, fg, bdr, card_hv, accent,
        card, fg, bdr, card_hv, accent,
        bdr,
        sub, card_hv, fg, accent, acc_fg, accent, acc_fg,
        sub,
        bdr, sub
    );

    if (!app->css_prov) {
        app->css_prov = gtk_css_provider_new();
        GdkScreen *scr = gdk_screen_get_default();
        if (scr) gtk_style_context_add_provider_for_screen(scr, GTK_STYLE_PROVIDER(app->css_prov), GTK_STYLE_PROVIDER_PRIORITY_USER + 15);
    }
    gtk_css_provider_load_from_data(app->css_prov, css, -1, NULL);
    g_free(css);
}

/* ==================== SEARCH BAR MANUAL-CLICK-ONLY FOCUS ==================== */
static void disarm_search_focus(ClipApp *app) {
    if (!app->search_entry) return;
    gtk_widget_set_can_focus(app->search_entry, FALSE);
    if (app->win) gtk_window_set_focus(GTK_WINDOW(app->win), NULL);
}

static gboolean on_search_clicked(GtkWidget *w, GdkEventButton *ev, gpointer data) {
    (void)ev; (void)data;
    gtk_widget_set_can_focus(w, TRUE);
    gtk_widget_grab_focus(w);
    return FALSE;
}

/* ==================== DRAGGABLE TOP BAR (PRESS/LONG-PRESS/TOUCHPAD DRAG) ==================== */
static gboolean on_drag_press(GtkWidget *w, GdkEventButton *ev, gpointer data) {
    (void)w;
    ClipApp *app = (ClipApp *)data;
    if (ev->button == 3) {
        app->custom_pos = false;
        return TRUE;
    }
    if (ev->button == 1 && (ev->type == GDK_BUTTON_PRESS || ev->type == GDK_2BUTTON_PRESS)) {
        int wx = 0, wy = 0;
        gtk_window_get_position(GTK_WINDOW(app->win), &wx, &wy);
        g_drag_off_x = (int)ev->x_root - wx;
        g_drag_off_y = (int)ev->y_root - wy;
        app->dragging_win = true;
        disarm_search_focus(app);
        return TRUE;
    }
    return FALSE;
}

static gboolean on_drag_motion(GtkWidget *w, GdkEventMotion *ev, gpointer data) {
    (void)w;
    ClipApp *app = (ClipApp *)data;
    if (!app->dragging_win) return FALSE;
    int nx = (int)ev->x_root - g_drag_off_x;
    int ny = (int)ev->y_root - g_drag_off_y;
    gtk_window_move(GTK_WINDOW(app->win), nx, ny);
    app->saved_x = nx;
    app->saved_y = ny;
    app->custom_pos = true;
    return TRUE;
}

static gboolean on_drag_release(GtkWidget *w, GdkEventButton *ev, gpointer data) {
    (void)w;
    ClipApp *app = (ClipApp *)data;
    if (ev->button == 1 && app->dragging_win) {
        app->dragging_win = false;
        return TRUE;
    }
    return FALSE;
}

/* ==================== CLIPBOARD LIST CARDS ==================== */
static void make_preview_snippet(const char *src, char *out, size_t n) {
    size_t j = 0;
    bool prev_ws = false;
    int lines = 0;
    for (size_t i = 0; src && src[i] && j + 4 < n; i++) {
        unsigned char c = (unsigned char)src[i];
        if (c == '\r') continue;
        if (c == '\n') {
            lines++;
            if (lines >= 3) break;
            if (j > 0 && out[j - 1] != '\n') out[j++] = '\n';
            prev_ws = true;
            continue;
        }
        if (c == '\t' || c == ' ') {
            if (!prev_ws && j > 0) out[j++] = ' ';
            prev_ws = true;
            continue;
        }
        out[j++] = (char)c;
        prev_ws = false;
    }
    while (j > 0 && (out[j - 1] == ' ' || out[j - 1] == '\n')) j--;
    out[j] = '\0';
}

static void on_card_pin_clicked(GtkButton *b, gpointer data) {
    ClipApp *app = (ClipApp *)data;
    int idx = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(b), "item-idx"));
    hc_toggle_pin(app, idx);
    hc_ui_rebuild_list(app);
}

static void on_card_del_clicked(GtkButton *b, gpointer data) {
    ClipApp *app = (ClipApp *)data;
    int idx = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(b), "item-idx"));
    hc_delete_item(app, idx);
    hc_ui_rebuild_list(app);
}

static void on_row_activated(GtkListBox *lb, GtkListBoxRow *row, gpointer data) {
    (void)lb;
    if (!row) return;
    ClipApp *app = (ClipApp *)data;
    int idx = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(row), "item-idx"));
    if (idx < 0 || idx >= app->count) return;
    hc_put_item_and_paste(app, idx, true);
}

void hc_ui_rebuild_list(ClipApp *app) {
    if (!app->clip_list_box) return;
    GList *ch = gtk_container_get_children(GTK_CONTAINER(app->clip_list_box));
    for (GList *l = ch; l != NULL; l = l->next) gtk_widget_destroy(GTK_WIDGET(l->data));
    g_list_free(ch);

    const char *q = (app->active_tab == 0 && app->search_entry) ? gtk_entry_get_text(GTK_ENTRY(app->search_entry)) : "";
    int shown = 0;
    int pinned_cnt = 0;

    for (int i = 0; i < app->count; i++) {
        const ClipItem *it = &app->items[i];
        if (it->pinned) pinned_cnt++;

        if (q && q[0]) {
            if (it->kind == CLIP_TEXT) {
                if (!it->text || !strcasestr(it->text, q)) continue;
            } else {
                if (!strcasestr("image screenshot png photo", q)) continue;
            }
        }

        GtkWidget *row = gtk_list_box_row_new();
        g_object_set_data(G_OBJECT(row), "item-idx", GINT_TO_POINTER(i));

        GtkWidget *card = gtk_box_new(GTK_ORIENTATION_VERTICAL, 6);
        gtk_style_context_add_class(gtk_widget_get_style_context(card), "hc-card");
        if (it->pinned) gtk_style_context_add_class(gtk_widget_get_style_context(card), "hc-card-pinned");

        if (it->kind == CLIP_TEXT && it->text) {
            char snip[260];
            make_preview_snippet(it->text, snip, sizeof(snip));
            GtkWidget *lt = gtk_label_new(snip);
            gtk_label_set_xalign(GTK_LABEL(lt), 0.0f);
            gtk_label_set_line_wrap(GTK_LABEL(lt), TRUE);
            gtk_label_set_line_wrap_mode(GTK_LABEL(lt), PANGO_WRAP_WORD_CHAR);
            gtk_label_set_lines(GTK_LABEL(lt), 3);
            gtk_label_set_ellipsize(GTK_LABEL(lt), PANGO_ELLIPSIZE_END);
            gtk_style_context_add_class(gtk_widget_get_style_context(lt), "hc-item-text");
            gtk_box_pack_start(GTK_BOX(card), lt, FALSE, FALSE, 0);
        } else if (it->kind == CLIP_IMAGE) {
            GtkWidget *tw = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
            gtk_widget_set_halign(tw, GTK_ALIGN_CENTER);
            gtk_style_context_add_class(gtk_widget_get_style_context(tw), "hc-thumb-wrap");
            if (it->thumb) {
                GtkWidget *img = gtk_image_new_from_pixbuf(it->thumb);
                gtk_box_pack_start(GTK_BOX(tw), img, FALSE, FALSE, 0);
            }
            gtk_box_pack_start(GTK_BOX(card), tw, FALSE, FALSE, 0);
        }

        GtkWidget *foot = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
        char rel[32], meta[128];
        hc_fmt_rel_time(it->ts, rel, sizeof(rel));
        if (it->kind == CLIP_TEXT) {
            size_t clen = it->text ? strlen(it->text) : 0;
            snprintf(meta, sizeof(meta), "%s  •  %zu chars", rel, clen);
        } else {
            snprintf(meta, sizeof(meta), "%s  •  Image %d×%d", rel, it->img_w, it->img_h);
        }

        if (it->pinned) {
            GtkWidget *lp = gtk_label_new("PINNED  •");
            gtk_style_context_add_class(gtk_widget_get_style_context(lp), "hc-pin-badge");
            gtk_box_pack_start(GTK_BOX(foot), lp, FALSE, FALSE, 0);
        }
        GtkWidget *lm = gtk_label_new(meta);
        gtk_label_set_xalign(GTK_LABEL(lm), 0.0f);
        gtk_style_context_add_class(gtk_widget_get_style_context(lm), "hc-item-meta");

        GtkWidget *b_pin = make_hc_icon_btn(HC_IC_PIN, it->pinned, NULL);
        gtk_widget_set_tooltip_text(b_pin, it->pinned ? "Unpin item" : "Pin item");
        gtk_style_context_add_class(gtk_widget_get_style_context(b_pin), "hc-mini-btn");
        if (it->pinned) gtk_style_context_add_class(gtk_widget_get_style_context(b_pin), "hc-pin-on");
        g_object_set_data(G_OBJECT(b_pin), "item-idx", GINT_TO_POINTER(i));
        g_signal_connect(b_pin, "clicked", G_CALLBACK(on_card_pin_clicked), app);

        GtkWidget *b_del = make_hc_icon_btn(HC_IC_TRASH, false, NULL);
        gtk_widget_set_tooltip_text(b_del, "Delete item");
        gtk_style_context_add_class(gtk_widget_get_style_context(b_del), "hc-mini-btn");
        gtk_style_context_add_class(gtk_widget_get_style_context(b_del), "hc-del-btn");
        g_object_set_data(G_OBJECT(b_del), "item-idx", GINT_TO_POINTER(i));
        g_signal_connect(b_del, "clicked", G_CALLBACK(on_card_del_clicked), app);

        gtk_box_pack_start(GTK_BOX(foot), lm, TRUE, TRUE, 0);
        gtk_box_pack_end(GTK_BOX(foot), b_del, FALSE, FALSE, 0);
        gtk_box_pack_end(GTK_BOX(foot), b_pin, FALSE, FALSE, 0);

        gtk_box_pack_start(GTK_BOX(card), foot, FALSE, FALSE, 0);
        gtk_container_add(GTK_CONTAINER(row), card);
        gtk_list_box_insert(GTK_LIST_BOX(app->clip_list_box), row, -1);
        shown++;
    }

    if (shown == 0) {
        GtkWidget *erow = gtk_list_box_row_new();
        gtk_list_box_row_set_selectable(GTK_LIST_BOX_ROW(erow), FALSE);
        gtk_list_box_row_set_activatable(GTK_LIST_BOX_ROW(erow), FALSE);
        g_object_set_data(G_OBJECT(erow), "item-idx", GINT_TO_POINTER(-1));
        GtkWidget *el = gtk_label_new((q && q[0])
            ? "No matching clipboard items."
            : "Your clipboard is empty.\nCopy text (Ctrl+C) or take a screenshot (PrintScreen).");
        gtk_label_set_justify(GTK_LABEL(el), GTK_JUSTIFY_CENTER);
        gtk_label_set_line_wrap(GTK_LABEL(el), TRUE);
        gtk_style_context_add_class(gtk_widget_get_style_context(el), "hc-empty");
        gtk_container_add(GTK_CONTAINER(erow), el);
        gtk_list_box_insert(GTK_LIST_BOX(app->clip_list_box), erow, -1);
    }

    gtk_widget_show_all(app->clip_list_box);

    if (shown > 0) {
        GtkListBoxRow *first = gtk_list_box_get_row_at_index(GTK_LIST_BOX(app->clip_list_box), 0);
        if (first) gtk_list_box_select_row(GTK_LIST_BOX(app->clip_list_box), first);
    }

    if (app->lbl_footer && app->active_tab == 0) {
        char fb[128];
        snprintf(fb, sizeof(fb), "%d / %d saved  •  %d pinned  •  Super+. for Emoji",
                 app->count, HC_MAX_ITEMS, pinned_cnt);
        gtk_label_set_text(GTK_LABEL(app->lbl_footer), fb);
    }
}

/* ==================== CATALOG GRIDS (EMOJI, KAOMOJI, SYMBOLS) ==================== */
static void clear_container(GtkWidget *box) {
    GList *ch = gtk_container_get_children(GTK_CONTAINER(box));
    for (GList *l = ch; l != NULL; l = l->next) gtk_widget_destroy(GTK_WIDGET(l->data));
    g_list_free(ch);
}

static void on_glyph_clicked(GtkButton *b, gpointer data) {
    ClipApp *app = (ClipApp *)data;
    const char *glyph = (const char *)g_object_get_data(G_OBJECT(b), "hc-glyph");
    if (!glyph || !glyph[0]) return;
    hc_record_recent(app, glyph);
    hc_put_text_and_paste(app, glyph, true);
}

static void rebuild_catalog_grid(ClipApp *app) {
    const char *q = app->search_entry ? gtk_entry_get_text(GTK_ENTRY(app->search_entry)) : "";
    bool searching = (q && q[0] != '\0');

    if (app->active_tab == 1) {
        clear_container(app->emoji_flow);
        int shown = 0;
        if (searching) {
            gtk_label_set_text(GTK_LABEL(app->lbl_cat_title), "Search Results — Emojis");
            for (int i = 0; i < HC_EMOJIS_COUNT; i++) {
                if (!strcasestr(HC_EMOJIS[i].kw, q) && !strstr(HC_EMOJIS[i].glyph, q)) continue;
                GtkWidget *b = gtk_button_new_with_label(HC_EMOJIS[i].glyph);
                gtk_widget_set_can_focus(b, FALSE);
                gtk_widget_set_tooltip_text(b, HC_EMOJIS[i].kw);
                gtk_style_context_add_class(gtk_widget_get_style_context(b), "hc-emoji-btn");
                g_object_set_data(G_OBJECT(b), "hc-glyph", (gpointer)HC_EMOJIS[i].glyph);
                g_signal_connect(b, "clicked", G_CALLBACK(on_glyph_clicked), app);
                gtk_flow_box_insert(GTK_FLOW_BOX(app->emoji_flow), b, -1);
                shown++;
            }
        } else if (app->emoji_cat == 0) {
            gtk_label_set_text(GTK_LABEL(app->lbl_cat_title), HC_EMOJI_CAT_NAMES[0]);
            for (int i = 0; i < app->recent_cnt; i++) {
                GtkWidget *b = gtk_button_new_with_label(app->recents[i]);
                gtk_widget_set_can_focus(b, FALSE);
                gtk_style_context_add_class(gtk_widget_get_style_context(b), "hc-emoji-btn");
                g_object_set_data(G_OBJECT(b), "hc-glyph", (gpointer)app->recents[i]);
                g_signal_connect(b, "clicked", G_CALLBACK(on_glyph_clicked), app);
                gtk_flow_box_insert(GTK_FLOW_BOX(app->emoji_flow), b, -1);
                shown++;
            }
        } else {
            gtk_label_set_text(GTK_LABEL(app->lbl_cat_title), HC_EMOJI_CAT_NAMES[app->emoji_cat]);
            for (int i = 0; i < HC_EMOJIS_COUNT; i++) {
                if (HC_EMOJIS[i].cat != app->emoji_cat) continue;
                GtkWidget *b = gtk_button_new_with_label(HC_EMOJIS[i].glyph);
                gtk_widget_set_can_focus(b, FALSE);
                gtk_widget_set_tooltip_text(b, HC_EMOJIS[i].kw);
                gtk_style_context_add_class(gtk_widget_get_style_context(b), "hc-emoji-btn");
                g_object_set_data(G_OBJECT(b), "hc-glyph", (gpointer)HC_EMOJIS[i].glyph);
                g_signal_connect(b, "clicked", G_CALLBACK(on_glyph_clicked), app);
                gtk_flow_box_insert(GTK_FLOW_BOX(app->emoji_flow), b, -1);
                shown++;
            }
        }
        if (shown == 0) {
            GtkWidget *el = gtk_label_new(searching ? "No matching emojis." : "No recent items yet.\nPick any emoji or symbol to save it here.");
            gtk_label_set_justify(GTK_LABEL(el), GTK_JUSTIFY_CENTER);
            gtk_style_context_add_class(gtk_widget_get_style_context(el), "hc-empty");
            gtk_flow_box_insert(GTK_FLOW_BOX(app->emoji_flow), el, -1);
        }
        gtk_widget_show_all(app->emoji_flow);
    } else if (app->active_tab == 2) {
        clear_container(app->kao_flow);
        int shown = 0;
        gtk_label_set_text(GTK_LABEL(app->lbl_cat_title),
            searching ? "Search Results — Kaomoji" : HC_KAOMOJI_CAT_NAMES[app->kao_cat]);
        for (int i = 0; i < HC_KAOMOJIS_COUNT; i++) {
            if (searching) {
                if (!strcasestr(HC_KAOMOJIS[i].kw, q) && !strstr(HC_KAOMOJIS[i].glyph, q)) continue;
            } else if (HC_KAOMOJIS[i].cat != app->kao_cat) {
                continue;
            }
            GtkWidget *b = gtk_button_new_with_label(HC_KAOMOJIS[i].glyph);
            gtk_widget_set_can_focus(b, FALSE);
            gtk_widget_set_tooltip_text(b, HC_KAOMOJIS[i].kw);
            gtk_style_context_add_class(gtk_widget_get_style_context(b), "hc-kao-btn");
            g_object_set_data(G_OBJECT(b), "hc-glyph", (gpointer)HC_KAOMOJIS[i].glyph);
            g_signal_connect(b, "clicked", G_CALLBACK(on_glyph_clicked), app);
            gtk_flow_box_insert(GTK_FLOW_BOX(app->kao_flow), b, -1);
            shown++;
        }
        if (shown == 0) {
            GtkWidget *el = gtk_label_new("No matching kaomoji.");
            gtk_style_context_add_class(gtk_widget_get_style_context(el), "hc-empty");
            gtk_flow_box_insert(GTK_FLOW_BOX(app->kao_flow), el, -1);
        }
        gtk_widget_show_all(app->kao_flow);
    } else if (app->active_tab == 3) {
        clear_container(app->sym_flow);
        int shown = 0;
        gtk_label_set_text(GTK_LABEL(app->lbl_cat_title),
            searching ? "Search Results — Symbols" : HC_SYM_CAT_NAMES[app->sym_cat]);
        for (int i = 0; i < HC_SYMBOLS_COUNT; i++) {
            if (searching) {
                if (!strcasestr(HC_SYMBOLS[i].kw, q) && !strstr(HC_SYMBOLS[i].glyph, q)) continue;
            } else if (HC_SYMBOLS[i].cat != app->sym_cat) {
                continue;
            }
            GtkWidget *b = gtk_button_new_with_label(HC_SYMBOLS[i].glyph);
            gtk_widget_set_can_focus(b, FALSE);
            gtk_widget_set_tooltip_text(b, HC_SYMBOLS[i].kw);
            gtk_style_context_add_class(gtk_widget_get_style_context(b), "hc-sym-btn");
            g_object_set_data(G_OBJECT(b), "hc-glyph", (gpointer)HC_SYMBOLS[i].glyph);
            g_signal_connect(b, "clicked", G_CALLBACK(on_glyph_clicked), app);
            gtk_flow_box_insert(GTK_FLOW_BOX(app->sym_flow), b, -1);
            shown++;
        }
        if (shown == 0) {
            GtkWidget *el = gtk_label_new("No matching symbols.");
            gtk_style_context_add_class(gtk_widget_get_style_context(el), "hc-empty");
            gtk_flow_box_insert(GTK_FLOW_BOX(app->sym_flow), el, -1);
        }
        gtk_widget_show_all(app->sym_flow);
    }
}

/* ==================== BOTTOM CATEGORY SUB-BAR ==================== */
static void rebuild_cat_bar(ClipApp *app);

static void on_cat_btn_clicked(GtkButton *b, gpointer data) {
    ClipApp *app = (ClipApp *)data;
    int idx = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(b), "cat-idx"));
    if (app->active_tab == 1)      app->emoji_cat = idx;
    else if (app->active_tab == 2) app->kao_cat = idx;
    else if (app->active_tab == 3) app->sym_cat = idx;
    rebuild_cat_bar(app);
    rebuild_catalog_grid(app);
}

static void rebuild_cat_bar(ClipApp *app) {
    if (!app->cat_bar) return;
    clear_container(app->cat_bar);

    if (app->active_tab == 0) {
        gtk_widget_hide(app->cat_bar);
        gtk_widget_hide(app->lbl_cat_title);
        gtk_widget_show(app->lbl_footer);
        return;
    }

    gtk_widget_hide(app->lbl_footer);
    gtk_widget_show(app->lbl_cat_title);
    gtk_widget_show(app->cat_bar);

    static const char *e_icons[9] = { "🕒", "😀", "👋", "🦁", "☕", "🕌", "🎯", "💻", "✅" };
    static const char *k_icons[7] = { "ツ", "^▽^", "ノ", "♥", "T_T", "┻", "⊙" };
    static const char *s_icons[7] = { "§", "₹", "é", "→", "∑", "⌘", "Ω" };

    int cnt = (app->active_tab == 1) ? 9 : 7;
    int cur = (app->active_tab == 1) ? app->emoji_cat : ((app->active_tab == 2) ? app->kao_cat : app->sym_cat);
    const char **lbls = (app->active_tab == 1) ? e_icons : ((app->active_tab == 2) ? k_icons : s_icons);
    const char **tips = (app->active_tab == 1) ? HC_EMOJI_CAT_NAMES : ((app->active_tab == 2) ? HC_KAOMOJI_CAT_NAMES : HC_SYM_CAT_NAMES);

    for (int i = 0; i < cnt; i++) {
        GtkWidget *cb = gtk_button_new_with_label(lbls[i]);
        gtk_widget_set_can_focus(cb, FALSE);
        gtk_widget_set_tooltip_text(cb, tips[i]);
        GtkStyleContext *sc = gtk_widget_get_style_context(cb);
        gtk_style_context_add_class(sc, "hc-cat-btn");
        if (i == cur) gtk_style_context_add_class(sc, "hc-cat-active");
        g_object_set_data(G_OBJECT(cb), "cat-idx", GINT_TO_POINTER(i));
        g_signal_connect(cb, "clicked", G_CALLBACK(on_cat_btn_clicked), app);
        gtk_box_pack_start(GTK_BOX(app->cat_bar), cb, TRUE, TRUE, 1);
    }
    gtk_widget_show_all(app->cat_bar);
}
HC_P1_EOF

echo "=================================================================="
echo "  STEP 3/4 COMPLETE! UI Core Saved ($(wc -l < "$SRC_CLIP/hc_ui.part1") lines)"
echo "=================================================================="
