#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
ROOTFS_DIR="$V2_DIR/rootfs"
SRC_CLIP="$V2_DIR/src/hikmah-clipboard"
OVERLAY_DIR="$V2_DIR/overlay"
DEB_OUT_DIR="$V2_DIR/out/debs"
SCRIPTS_DIR="$V2_DIR/scripts"
STORE_DIR="$HOME/hikmahstore"
CLIP_VER="2.0.0"

WORK="/tmp/hikmah-clip-v2-$$"
ST_DEB="$WORK/deb"
ST_HIK="$WORK/hik"
cleanup() {
    set +e
    for mp in "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"; do
        mountpoint -q "$mp" 2>/dev/null && sudo umount -lf "$mp" 2>/dev/null || true
    done
    sudo rm -rf "$ROOTFS_DIR/tmp/clip-build" "$ROOTFS_DIR/tmp/clip-deb" "$WORK" 2>/dev/null || rm -rf "$WORK" 2>/dev/null || true
}
trap cleanup EXIT

[ -f "$SRC_CLIP/hikmah-clipboard.h" ] && [ -f "$SRC_CLIP/hc_catalog.h" ] && [ -f "$SRC_CLIP/hc_core.c" ] && [ -f "$SRC_CLIP/hc_ui.part1" ] || {
    echo "[ERROR] Pehle Step 2 (clip-v2-catalog.sh) aur Step 3 (clip-v2-ui.sh) run karo!"; exit 1;
}

# 1. Write hc_ui.part2 & assemble clean hc_ui.c
cat << 'HC_P2_EOF' > "$SRC_CLIP/hc_ui.part2"

/* ==================== TABS, SEARCH, KEYBOARD & POPUP CONTROL ==================== */
static void switch_tab(ClipApp *app, int tab) {
    if (tab < 0 || tab > 3) tab = 0;
    app->active_tab = tab;

    static const char *pages[4] = { "clip", "emoji", "kao", "sym" };
    static const char *ph[4] = {
        "Search clipboard history...",
        "Search emojis (e.g. heart, fire, india, coffee)...",
        "Search kaomoji (e.g. shrug, happy, flip, hug)...",
        "Search symbols (e.g. rupee, arrow, pi, sallallahu)..."
    };

    gtk_stack_set_visible_child_name(GTK_STACK(app->stack), pages[tab]);
    if (app->search_entry) {
        gtk_entry_set_placeholder_text(GTK_ENTRY(app->search_entry), ph[tab]);
        gtk_entry_set_text(GTK_ENTRY(app->search_entry), "");
    }
    disarm_search_focus(app);

    for (int i = 0; i < 4; i++) {
        if (!app->tab_btns[i]) continue;
        GtkStyleContext *sc = gtk_widget_get_style_context(app->tab_btns[i]);
        if (i == tab) gtk_style_context_add_class(sc, "hc-tab-active");
        else          gtk_style_context_remove_class(sc, "hc-tab-active");
        gtk_widget_queue_draw(app->tab_btns[i]);
    }

    if (tab == 0) {
        gtk_widget_show(app->btn_clear);
        rebuild_cat_bar(app);
        hc_ui_rebuild_list(app);
    } else {
        gtk_widget_hide(app->btn_clear);
        if (tab == 1 && app->emoji_cat == 0 && app->recent_cnt == 0) app->emoji_cat = 1;
        rebuild_cat_bar(app);
        rebuild_catalog_grid(app);
    }
}

static void on_tab_btn_clicked(GtkButton *b, gpointer d) {
    int t = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(b), "tab-idx"));
    switch_tab((ClipApp *)d, t);
}

static void on_clear_btn(GtkButton *b, gpointer d) { (void)b; ClipApp *a = (ClipApp *)d; hc_clear_unpinned(a); hc_ui_rebuild_list(a); }
static void on_close_btn(GtkButton *b, gpointer d) { (void)b; hc_ui_hide_popup((ClipApp *)d); }

static void on_search_changed(GtkSearchEntry *se, gpointer d) {
    (void)se;
    ClipApp *app = (ClipApp *)d;
    if (app->active_tab == 0) hc_ui_rebuild_list(app);
    else                      rebuild_catalog_grid(app);
}

static gboolean on_win_focus_out(GtkWidget *w, GdkEventFocus *ev, gpointer data) {
    (void)w; (void)ev;
    ClipApp *app = (ClipApp *)data;
    if (app->popup_open && !app->dragging_win) hc_ui_hide_popup(app);
    return FALSE;
}

static gboolean on_win_key(GtkWidget *w, GdkEventKey *ev, gpointer data) {
    (void)w;
    ClipApp *app = (ClipApp *)data;
    if (ev->keyval == GDK_KEY_Escape) {
        if (app->search_entry && gtk_widget_has_focus(app->search_entry)) {
            const char *txt = gtk_entry_get_text(GTK_ENTRY(app->search_entry));
            if (txt && txt[0]) {
                gtk_entry_set_text(GTK_ENTRY(app->search_entry), "");
                return TRUE;
            }
            disarm_search_focus(app);
            return TRUE;
        }
        hc_ui_hide_popup(app);
        return TRUE;
    }

    if (app->active_tab != 0) return FALSE;

    if (ev->keyval == GDK_KEY_Down || ev->keyval == GDK_KEY_Up) {
        GtkListBoxRow *cur = gtk_list_box_get_selected_row(GTK_LIST_BOX(app->clip_list_box));
        int ci = cur ? gtk_list_box_row_get_index(cur) : -1;
        int ni = (ev->keyval == GDK_KEY_Down) ? (ci + 1) : (ci - 1);
        if (ni < 0) ni = 0;
        GtkListBoxRow *nxt = gtk_list_box_get_row_at_index(GTK_LIST_BOX(app->clip_list_box), ni);
        if (nxt && gtk_list_box_row_get_selectable(nxt)) {
            gtk_list_box_select_row(GTK_LIST_BOX(app->clip_list_box), nxt);
        }
        return TRUE;
    }
    if (ev->keyval == GDK_KEY_Return || ev->keyval == GDK_KEY_KP_Enter) {
        GtkListBoxRow *cur = gtk_list_box_get_selected_row(GTK_LIST_BOX(app->clip_list_box));
        if (cur) {
            int idx = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(cur), "item-idx"));
            if (idx >= 0 && idx < app->count) {
                bool auto_p = ((ev->state & GDK_SHIFT_MASK) == 0);
                hc_put_item_and_paste(app, idx, auto_p);
                return TRUE;
            }
        }
    }
    return FALSE;
}

void hc_ui_hide_popup(ClipApp *app) {
    app->popup_open = false;
    app->dragging_win = false;
    disarm_search_focus(app);
    if (app->win) gtk_widget_hide(app->win);
}

void hc_ui_show_popup(ClipApp *app, int target_tab) {
    struct stat st;
    if (stat(app->sys_conf, &st) == 0 && st.st_mtime != app->sys_mtime) {
        hc_read_sys_theme(app);
        hc_ui_apply_css(app);
    }

    if (!app->popup_open) hc_capture_prev_window(app);

    int pw = 394, ph = 508;
    int px = 120, py = 120;
    GdkDisplay *gdpy = gdk_display_get_default();
    GdkSeat *seat = gdpy ? gdk_display_get_default_seat(gdpy) : NULL;
    GdkDevice *ptr = seat ? gdk_seat_get_pointer(seat) : NULL;
    if (app->custom_pos) {
        px = app->saved_x;
        py = app->saved_y;
    } else if (ptr && gdpy) {
        int mx = 0, my = 0;
        gdk_device_get_position(ptr, NULL, &mx, &my);
        GdkMonitor *mon = gdk_display_get_monitor_at_point(gdpy, mx, my);
        GdkRectangle mg = { 0, 0, 1366, 768 };
        if (mon) gdk_monitor_get_geometry(mon, &mg);

        px = mx - 40;
        py = my - 24;
        if (px + pw > mg.x + mg.width - 14)  px = mg.x + mg.width - pw - 14;
        if (py + ph > mg.y + mg.height - 62) py = mg.y + mg.height - ph - 62;
        if (px < mg.x + 12) px = mg.x + 12;
        if (py < mg.y + 12) py = mg.y + 12;
    }

    app->popup_open = true;
    gtk_window_move(GTK_WINDOW(app->win), px, py);
    gtk_widget_show_all(app->win);
    switch_tab(app, target_tab);
    gtk_window_move(GTK_WINDOW(app->win), px, py);
    gtk_window_present_with_time(GTK_WINDOW(app->win), GDK_CURRENT_TIME);
    /* Explicitly NO auto-focus on search bar until user clicks it */
    disarm_search_focus(app);
}

void hc_ui_init(ClipApp *app) {
    app->win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    hc_set_rgba_visual(app->win);
    gtk_widget_set_name(app->win, "hc-win");
    gtk_window_set_title(GTK_WINDOW(app->win), "Hikmah Clipboard");
    gtk_window_set_decorated(GTK_WINDOW(app->win), FALSE);
    gtk_window_set_skip_taskbar_hint(GTK_WINDOW(app->win), TRUE);
    gtk_window_set_skip_pager_hint(GTK_WINDOW(app->win), TRUE);
    gtk_window_set_keep_above(GTK_WINDOW(app->win), TRUE);
    gtk_window_set_type_hint(GTK_WINDOW(app->win), GDK_WINDOW_TYPE_HINT_DIALOG);
    gtk_window_set_default_size(GTK_WINDOW(app->win), 394, 508);
    gtk_widget_set_size_request(app->win, 394, 508);
    g_signal_connect(app->win, "focus-out-event", G_CALLBACK(on_win_focus_out), app);
    g_signal_connect(app->win, "key-press-event", G_CALLBACK(on_win_key),       app);
    g_signal_connect(app->win, "delete-event",    G_CALLBACK(gtk_widget_hide_on_delete), NULL);

    app->card_root = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    gtk_style_context_add_class(gtk_widget_get_style_context(app->card_root), "hc-root");

    /* Top Draggable Grip Strip + Empty Header Area (drag to move, right-click to reset) */
    GtkWidget *drag_eb = gtk_event_box_new();
    gtk_event_box_set_visible_window(GTK_EVENT_BOX(drag_eb), FALSE);
    gtk_widget_add_events(drag_eb, GDK_BUTTON_PRESS_MASK | GDK_BUTTON_RELEASE_MASK | GDK_POINTER_MOTION_MASK);
    gtk_widget_set_tooltip_text(drag_eb, "Drag to move window (Right-click to reset position)");
    g_signal_connect(drag_eb, "button-press-event",   G_CALLBACK(on_drag_press),   app);
    g_signal_connect(drag_eb, "motion-notify-event",  G_CALLBACK(on_drag_motion),  app);
    g_signal_connect(drag_eb, "button-release-event", G_CALLBACK(on_drag_release), app);

    GtkWidget *drag_vb = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    GtkWidget *grip_box = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
    gtk_style_context_add_class(gtk_widget_get_style_context(grip_box), "hc-drag-strip");
    GtkWidget *grip_pill = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
    gtk_widget_set_halign(grip_pill, GTK_ALIGN_CENTER);
    gtk_style_context_add_class(gtk_widget_get_style_context(grip_pill), "hc-drag-pill");
    gtk_box_pack_start(GTK_BOX(grip_box), grip_pill, TRUE, FALSE, 0);

    GtkWidget *hdr = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 3);
    gtk_style_context_add_class(gtk_widget_get_style_context(hdr), "hc-hdr");

    const HcIconKind tics[4] = { HC_IC_CLIP, HC_IC_EMOJI, HC_IC_KAO, HC_IC_SYM };
    const char *tlbls[4]     = { "Clip", "Emoji", "Kaomoji", "Symbols" };
    const char *ttips[4]     = {
        "Clipboard History (Super+V)",
        "Emoji Picker (Super+.)",
        "Kaomoji Faces",
        "Unicode & Islamic/Math Symbols"
    };
    for (int i = 0; i < 4; i++) {
        app->tab_btns[i] = make_hc_icon_btn(tics[i], false, tlbls[i]);
        gtk_widget_set_tooltip_text(app->tab_btns[i], ttips[i]);
        gtk_style_context_add_class(gtk_widget_get_style_context(app->tab_btns[i]), "hc-tab-btn");
        g_object_set_data(G_OBJECT(app->tab_btns[i]), "tab-idx", GINT_TO_POINTER(i));
        g_signal_connect(app->tab_btns[i], "clicked", G_CALLBACK(on_tab_btn_clicked), app);
        gtk_box_pack_start(GTK_BOX(hdr), app->tab_btns[i], FALSE, FALSE, 0);
    }

    GtkWidget *bx = make_hc_icon_btn(HC_IC_CLOSE, false, NULL);
    gtk_widget_set_tooltip_text(bx, "Close (Esc)");
    gtk_style_context_add_class(gtk_widget_get_style_context(bx), "hc-x-btn");
    g_signal_connect(bx, "clicked", G_CALLBACK(on_close_btn), app);
    gtk_box_pack_end(GTK_BOX(hdr), bx, FALSE, FALSE, 0);

    gtk_box_pack_start(GTK_BOX(drag_vb), grip_box, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(drag_vb), hdr,      FALSE, FALSE, 0);
    gtk_container_add(GTK_CONTAINER(drag_eb), drag_vb);

    /* Search Row + Clear All button (Manual-click focus ONLY!) */
    GtkWidget *s_wrap = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
    gtk_widget_set_margin_start(s_wrap, 10);
    gtk_widget_set_margin_end(s_wrap, 10);
    gtk_widget_set_margin_bottom(s_wrap, 6);

    app->search_entry = gtk_search_entry_new();
    gtk_widget_set_can_focus(app->search_entry, FALSE);
    gtk_entry_set_placeholder_text(GTK_ENTRY(app->search_entry), "Search clipboard history...");
    gtk_style_context_add_class(gtk_widget_get_style_context(app->search_entry), "hc-search");
    g_signal_connect(app->search_entry, "button-press-event", G_CALLBACK(on_search_clicked), app);
    g_signal_connect(app->search_entry, "search-changed",     G_CALLBACK(on_search_changed), app);

    app->btn_clear = gtk_button_new_with_label("Clear all");
    gtk_widget_set_can_focus(app->btn_clear, FALSE);
    gtk_widget_set_tooltip_text(app->btn_clear, "Clear all unpinned items");
    gtk_style_context_add_class(gtk_widget_get_style_context(app->btn_clear), "hc-clear-btn");
    g_signal_connect(app->btn_clear, "clicked", G_CALLBACK(on_clear_btn), app);

    gtk_box_pack_start(GTK_BOX(s_wrap), app->search_entry, TRUE,  TRUE,  0);
    gtk_box_pack_end(GTK_BOX(s_wrap),   app->btn_clear,    FALSE, FALSE, 0);

    /* Active Category Title (visible on Emoji / Kaomoji / Symbols tabs) */
    app->lbl_cat_title = gtk_label_new("Smileys & Emotion");
    gtk_label_set_xalign(GTK_LABEL(app->lbl_cat_title), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(app->lbl_cat_title), "hc-cat-title");

    /* Content Stack */
    app->stack = gtk_stack_new();
    gtk_stack_set_transition_type(GTK_STACK(app->stack), GTK_STACK_TRANSITION_TYPE_CROSSFADE);
    gtk_stack_set_transition_duration(GTK_STACK(app->stack), 85);

    /* Page 0: Clipboard List */
    app->clip_scroll = gtk_scrolled_window_new(NULL, NULL);
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(app->clip_scroll), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);
    app->clip_list_box = gtk_list_box_new();
    gtk_list_box_set_selection_mode(GTK_LIST_BOX(app->clip_list_box), GTK_SELECTION_SINGLE);
    gtk_list_box_set_activate_on_single_click(GTK_LIST_BOX(app->clip_list_box), TRUE);
    gtk_style_context_add_class(gtk_widget_get_style_context(app->clip_list_box), "hc-list");
    g_signal_connect(app->clip_list_box, "row-activated", G_CALLBACK(on_row_activated), app);
    gtk_container_add(GTK_CONTAINER(app->clip_scroll), app->clip_list_box);
    gtk_stack_add_named(GTK_STACK(app->stack), app->clip_scroll, "clip");

    /* Page 1: Emoji Grid */
    GtkWidget *esc = gtk_scrolled_window_new(NULL, NULL);
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(esc), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);
    app->emoji_flow = gtk_flow_box_new();
    gtk_flow_box_set_selection_mode(GTK_FLOW_BOX(app->emoji_flow), GTK_SELECTION_NONE);
    gtk_flow_box_set_max_children_per_line(GTK_FLOW_BOX(app->emoji_flow), 7);
    gtk_flow_box_set_min_children_per_line(GTK_FLOW_BOX(app->emoji_flow), 7);
    gtk_flow_box_set_column_spacing(GTK_FLOW_BOX(app->emoji_flow), 3);
    gtk_flow_box_set_row_spacing(GTK_FLOW_BOX(app->emoji_flow), 3);
    gtk_container_set_border_width(GTK_CONTAINER(app->emoji_flow), 8);
    gtk_container_add(GTK_CONTAINER(esc), app->emoji_flow);
    gtk_stack_add_named(GTK_STACK(app->stack), esc, "emoji");

    /* Page 2: Kaomoji Grid */
    GtkWidget *ksc = gtk_scrolled_window_new(NULL, NULL);
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(ksc), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);
    app->kao_flow = gtk_flow_box_new();
    gtk_flow_box_set_selection_mode(GTK_FLOW_BOX(app->kao_flow), GTK_SELECTION_NONE);
    gtk_flow_box_set_max_children_per_line(GTK_FLOW_BOX(app->kao_flow), 3);
    gtk_flow_box_set_min_children_per_line(GTK_FLOW_BOX(app->kao_flow), 2);
    gtk_flow_box_set_column_spacing(GTK_FLOW_BOX(app->kao_flow), 6);
    gtk_flow_box_set_row_spacing(GTK_FLOW_BOX(app->kao_flow), 6);
    gtk_container_set_border_width(GTK_CONTAINER(app->kao_flow), 8);
    gtk_container_add(GTK_CONTAINER(ksc), app->kao_flow);
    gtk_stack_add_named(GTK_STACK(app->stack), ksc, "kao");

    /* Page 3: Symbols Grid */
    GtkWidget *ssc = gtk_scrolled_window_new(NULL, NULL);
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(ssc), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);
    app->sym_flow = gtk_flow_box_new();
    gtk_flow_box_set_selection_mode(GTK_FLOW_BOX(app->sym_flow), GTK_SELECTION_NONE);
    gtk_flow_box_set_max_children_per_line(GTK_FLOW_BOX(app->sym_flow), 7);
    gtk_flow_box_set_min_children_per_line(GTK_FLOW_BOX(app->sym_flow), 7);
    gtk_flow_box_set_column_spacing(GTK_FLOW_BOX(app->sym_flow), 4);
    gtk_flow_box_set_row_spacing(GTK_FLOW_BOX(app->sym_flow), 4);
    gtk_container_set_border_width(GTK_CONTAINER(app->sym_flow), 8);
    gtk_container_add(GTK_CONTAINER(ssc), app->sym_flow);
    gtk_stack_add_named(GTK_STACK(app->stack), ssc, "sym");

    /* Bottom Category Bar (Emoji/Kaomoji/Symbols) + Clipboard Footer */
    app->cat_bar = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 2);
    gtk_style_context_add_class(gtk_widget_get_style_context(app->cat_bar), "hc-cat-bar");

    app->lbl_footer = gtk_label_new("0 / 30 saved");
    gtk_label_set_xalign(GTK_LABEL(app->lbl_footer), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(app->lbl_footer), "hc-footer");

    gtk_box_pack_start(GTK_BOX(app->card_root), drag_eb,            FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(app->card_root), s_wrap,             FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(app->card_root), app->lbl_cat_title, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(app->card_root), app->stack,         TRUE,  TRUE,  0);
    gtk_box_pack_end(GTK_BOX(app->card_root),   app->cat_bar,       FALSE, FALSE, 0);
    gtk_box_pack_end(GTK_BOX(app->card_root),   app->lbl_footer,    FALSE, FALSE, 0);
    gtk_container_add(GTK_CONTAINER(app->win), app->card_root);

    hc_ui_apply_css(app);
}

/* ==================== BACKGROUND X11 CLIPBOARD MONITOR ==================== */
static void on_clip_image_got(GtkClipboard *cb, GdkPixbuf *pb, gpointer data) {
    (void)cb;
    ClipApp *app = (ClipApp *)data;
    if (!pb || app->self_setting) return;
    hc_add_image_pixbuf(app, pb, false, time(NULL));
    hc_save_persistent(app);
    if (app->popup_open && app->active_tab == 0) hc_ui_rebuild_list(app);
}

static void on_clip_text_got(GtkClipboard *cb, const gchar *text, gpointer data) {
    (void)cb;
    ClipApp *app = (ClipApp *)data;
    if (!text || !text[0] || app->self_setting) return;
    hc_add_text(app, text, false, time(NULL));
    hc_save_persistent(app);
    if (app->popup_open && app->active_tab == 0) hc_ui_rebuild_list(app);
}

static void on_clip_targets_got(GtkClipboard *cb, GdkAtom *atoms, gint n_atoms, gpointer data) {
    ClipApp *app = (ClipApp *)data;
    if (app->self_setting || !atoms || n_atoms <= 0) return;

    bool has_img = false, has_txt = false;
    for (gint i = 0; i < n_atoms; i++) {
        gchar *name = gdk_atom_name(atoms[i]);
        if (!name) continue;
        if (strcmp(name, "image/png") == 0 || strcmp(name, "image/jpeg") == 0 || strcmp(name, "image/bmp") == 0)
            has_img = true;
        else if (strcmp(name, "UTF8_STRING") == 0 || strcmp(name, "text/plain;charset=utf-8") == 0 ||
                 strcmp(name, "text/plain") == 0 || strcmp(name, "STRING") == 0)
            has_txt = true;
        g_free(name);
    }

    if (has_img)      gtk_clipboard_request_image(cb, on_clip_image_got, app);
    else if (has_txt) gtk_clipboard_request_text(cb,  on_clip_text_got,  app);
}

static void on_clip_owner_change(GtkClipboard *cb, GdkEvent *ev, gpointer data) {
    (void)ev;
    ClipApp *app = (ClipApp *)data;
    if (app->self_setting) return;
    gtk_clipboard_request_targets(cb, on_clip_targets_got, app);
}

/* ==================== SIGNAL HANDLERS & SINGLE-INSTANCE MAIN ==================== */
static void on_sigusr1(int s) { (void)s; g_hc_toggle_req = 1; }
static void on_sigusr2(int s) { (void)s; g_hc_emoji_req  = 1; }
static void on_sigterm(int s) { (void)s; g_hc_quit_req   = 1; }

static gboolean on_signal_poll(gpointer data) {
    ClipApp *app = (ClipApp *)data;
    if (g_hc_quit_req) {
        g_hc_quit_req = 0;
        hc_save_persistent(app);
        unlink(app->pid_file);
        gtk_main_quit();
        return G_SOURCE_REMOVE;
    }
    if (g_hc_toggle_req) {
        g_hc_toggle_req = 0;
        if (app->popup_open && app->active_tab == 0) hc_ui_hide_popup(app);
        else                                         hc_ui_show_popup(app, 0);
    }
    if (g_hc_emoji_req) {
        g_hc_emoji_req = 0;
        if (app->popup_open && app->active_tab == 1) hc_ui_hide_popup(app);
        else                                         hc_ui_show_popup(app, 1);
    }
    return G_SOURCE_CONTINUE;
}

static pid_t read_running_daemon_pid(const char *pid_file) {
    FILE *f = fopen(pid_file, "r");
    if (!f) return 0;
    long p = 0;
    if (fscanf(f, "%ld", &p) != 1) p = 0;
    fclose(f);
    if (p > 1 && kill((pid_t)p, 0) == 0) return (pid_t)p;
    return 0;
}

int main(int argc, char **argv) {
    bool daemon_only = false;
    bool open_emoji  = false;
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--daemon") == 0)     daemon_only = true;
        else if (strcmp(argv[i], "--emoji") == 0) open_emoji  = true;
    }

    char pid_file[256];
    snprintf(pid_file, sizeof(pid_file), "/tmp/hikmah-clipboard-%d.pid", (int)getuid());

    pid_t existing = read_running_daemon_pid(pid_file);
    if (existing > 0) {
        if (!daemon_only) kill(existing, open_emoji ? SIGUSR2 : SIGUSR1);
        return 0;
    }

    gtk_init(&argc, &argv);
    signal(SIGUSR1, on_sigusr1);
    signal(SIGUSR2, on_sigusr2);
    signal(SIGTERM, on_sigterm);
    signal(SIGINT,  on_sigterm);

    static ClipApp app;
    memset(&app, 0, sizeof(app));
    app.emoji_cat = 1;
    snprintf(app.pid_file, sizeof(app.pid_file), "%s", pid_file);

    const char *hd = g_get_home_dir();
    snprintf(app.home_dir, sizeof(app.home_dir), "%s", (hd && hd[0]) ? hd : "/home/admin");
    snprintf(app.sys_conf, sizeof(app.sys_conf), "%s/.config/hikmah/taskbar.conf", app.home_dir);

    char d1[600], d2[620], d3[640];
    snprintf(d1, sizeof(d1), "%s/.local", app.home_dir);                   mkdir(d1, 0755);
    snprintf(d2, sizeof(d2), "%s/.local/share", app.home_dir);             mkdir(d2, 0755);
    snprintf(d3, sizeof(d3), "%s/.local/share/hikmah", app.home_dir);      mkdir(d3, 0755);
    snprintf(app.data_dir,    sizeof(app.data_dir),    "%s/clipboard", d3); mkdir(app.data_dir, 0700);
    snprintf(app.store_file,  sizeof(app.store_file),  "%s/history.bin", app.data_dir);
    snprintf(app.recent_file, sizeof(app.recent_file), "%s/recent.dat",  app.data_dir);

    FILE *pf = fopen(app.pid_file, "w");
    if (pf) { fprintf(pf, "%d\n", (int)getpid()); fclose(pf); }

    hc_read_sys_theme(&app);
    hc_load_persistent(&app);
    hc_load_recents(&app);
    hc_ui_init(&app);

    GtkClipboard *cb = gtk_clipboard_get(GDK_SELECTION_CLIPBOARD);
    if (cb) {
        g_signal_connect(cb, "owner-change", G_CALLBACK(on_clip_owner_change), &app);
        gtk_clipboard_request_targets(cb, on_clip_targets_got, &app);
    }

    g_timeout_add(35, on_signal_poll, &app);

    if (!daemon_only) hc_ui_show_popup(&app, open_emoji ? 1 : 0);

    gtk_main();

    hc_free_all(&app);
    unlink(app.pid_file);
    return 0;
}
HC_P2_EOF

cat "$SRC_CLIP/hc_ui.part1" "$SRC_CLIP/hc_ui.part2" > "$SRC_CLIP/hc_ui.c"
rm -f "$SRC_CLIP/hc_ui.part1" "$SRC_CLIP/hc_ui.part2"
echo "[OK] Assembled $SRC_CLIP/hc_ui.c ($(wc -l < "$SRC_CLIP/hc_ui.c") lines)"

# 2. Update Desktop Entries + Autostart
mkdir -p "$OVERLAY_DIR/usr/share/applications" "$OVERLAY_DIR/etc/xdg/autostart" "$DEB_OUT_DIR" "$STORE_DIR/deb"

cat << 'DESK_EOF' > "$OVERLAY_DIR/usr/share/applications/hikmah-clipboard.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=Clipboard & Emoji
GenericName=Clipboard Manager & Emoji Picker
Comment=Windows 11 style Super+V Clipboard History, Super+. Emoji, Kaomoji & Unicode Symbols for Hikmah OS 2.0
Exec=/usr/bin/hikmah-clipboard
Icon=hikmah-clipboard
Terminal=false
Categories=Utility;System;
Keywords=clipboard;history;paste;copy;pin;emoji;kaomoji;symbols;
StartupNotify=false
DESK_EOF

cat << 'AUTO_EOF' > "$OVERLAY_DIR/etc/xdg/autostart/hikmah-clipboard.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=Hikmah Clipboard Daemon
Comment=Background Clipboard History & Emoji Picker Service for Hikmah OS 2.0
Exec=/usr/bin/hikmah-clipboard --daemon
Icon=hikmah-clipboard
Terminal=false
NoDisplay=true
X-GNOME-Autostart-enabled=true
AUTO_EOF

sudo -v

# 3. Compile hikmah-clipboard v2.0.0
echo "[1/6] Compiling hikmah-clipboard v${CLIP_VER}..."
BIN_SRC=""
if [ -x "$ROOTFS_DIR/usr/bin/gcc" ] && sudo chroot "$ROOTFS_DIR" pkg-config --exists gtk+-3.0 x11 xtst 2>/dev/null; then
    sudo mount --bind /dev "$ROOTFS_DIR/dev"
    sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
    sudo mount --bind /proc "$ROOTFS_DIR/proc"
    sudo mount --bind /sys "$ROOTFS_DIR/sys"
    sudo rm -rf "$ROOTFS_DIR/tmp/clip-build" && sudo mkdir -p "$ROOTFS_DIR/tmp/clip-build"
    sudo cp -f "$SRC_CLIP"/* "$ROOTFS_DIR/tmp/clip-build/"
    sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CH_C'
cd /tmp/clip-build
make clean >/dev/null && make
install -m 755 hikmah-clipboard /usr/bin/hikmah-clipboard
ln -sf /usr/bin/hikmah-clipboard /usr/bin/clip
CH_C
    sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"
    BIN_SRC="$ROOTFS_DIR/usr/bin/hikmah-clipboard"
    cp -f "$BIN_SRC" "$SRC_CLIP/hikmah-clipboard"
else
    if ! pkg-config --exists gtk+-3.0 x11 xtst 2>/dev/null; then
        sudo apt-get update -qq
        sudo apt-get install -y build-essential pkg-config libgtk-3-dev libx11-dev libxtst-dev
    fi
    make -C "$SRC_CLIP" clean >/dev/null && make -C "$SRC_CLIP"
    BIN_SRC="$SRC_CLIP/hikmah-clipboard"
fi

# 4. Build Essential/Protected hikmah-clipboard_2.0.0_amd64.deb + .hik
echo "[2/6] Building Essential Protected Package: hikmah-clipboard_${CLIP_VER}_amd64.deb..."
mkdir -p "$ST_DEB/DEBIAN" "$ST_DEB/usr/bin" "$ST_DEB/usr/share/applications" "$ST_DEB/etc/xdg/autostart" "$ST_DEB/usr/share/icons/hicolor/scalable/apps"
sudo cp -f "$BIN_SRC" "$ST_DEB/usr/bin/hikmah-clipboard"
ln -sf /usr/bin/hikmah-clipboard "$ST_DEB/usr/bin/clip"
printf '#!/bin/sh\nexec /usr/bin/hikmah-clipboard --emoji "$@"\n' > "$ST_DEB/usr/bin/hikmah-emoji"
chmod 755 "$ST_DEB/usr/bin/hikmah-emoji"
cp -f "$OVERLAY_DIR/usr/share/applications/hikmah-clipboard.desktop" "$ST_DEB/usr/share/applications/"
cp -f "$OVERLAY_DIR/etc/xdg/autostart/hikmah-clipboard.desktop" "$ST_DEB/etc/xdg/autostart/"
cp -f "$SRC_CLIP/hikmah-clipboard.svg" "$ST_DEB/usr/share/icons/hicolor/scalable/apps/hikmah-clipboard.svg"
sudo chmod 755 "$ST_DEB/usr/bin/hikmah-clipboard"
chmod 644 "$ST_DEB/usr/share/applications/hikmah-clipboard.desktop" \
          "$ST_DEB/etc/xdg/autostart/hikmah-clipboard.desktop" \
          "$ST_DEB/usr/share/icons/hicolor/scalable/apps/hikmah-clipboard.svg"

KB=$(du -sk --exclude=DEBIAN "$ST_DEB" | awk '{print $1}')
cat << CTRL_EOF > "$ST_DEB/DEBIAN/control"
Package: hikmah-clipboard
Version: ${CLIP_VER}
Section: utils
Priority: required
Essential: yes
Protected: yes
Architecture: amd64
Installed-Size: ${KB}
Maintainer: Cobra Golem Tech <linux@cobragolem.in>
Depends: libgtk-3-0t64 | libgtk-3-0, libx11-6, libxtst6, hikmah-core-assets
Description: Clipboard & Emoji Suite (hikmah-clipboard v${CLIP_VER}) - Essential System Utility with Super+V History, Super+. Emoji, Kaomoji, 7-Category Symbols & Draggable UI
CTRL_EOF
printf '#!/bin/sh\nset -e\nupdate-desktop-database /usr/share/applications 2>/dev/null || true\ngtk-update-icon-cache -f /usr/share/icons/hicolor 2>/dev/null || true\nexit 0\n' > "$ST_DEB/DEBIAN/postinst"
chmod 755 "$ST_DEB/DEBIAN/postinst"

rm -f "$DEB_OUT_DIR"/hikmah-clipboard_*.deb "$STORE_DIR/deb"/hikmah-clipboard_*.deb
CLIP_DEB="$DEB_OUT_DIR/hikmah-clipboard_${CLIP_VER}_amd64.deb"
sudo dpkg-deb --build --root-owner-group "$ST_DEB" "$CLIP_DEB" >/dev/null
sudo chown "$USER:$USER" "$CLIP_DEB"

# 5. Install on Host + OG rootfs (if present)
echo "[3/6] Installing Essential hikmah-clipboard v${CLIP_VER} on Host..."
pkill -u "$USER" -x hikmah-clipboard 2>/dev/null || true
rm -f "/tmp/hikmah-clipboard-$(id -u).pid"
sudo apt-get install -y --reinstall "$CLIP_DEB"

if [ -d "$ROOTFS_DIR/usr" ] && [ -x "$ROOTFS_DIR/usr/bin/dpkg" ]; then
    sudo mount --bind /dev "$ROOTFS_DIR/dev"
    sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
    sudo mount --bind /proc "$ROOTFS_DIR/proc"
    sudo mount --bind /sys "$ROOTFS_DIR/sys"
    sudo rm -rf "$ROOTFS_DIR/tmp/clip-deb" && sudo mkdir -p "$ROOTFS_DIR/tmp/clip-deb"
    sudo cp -f "$CLIP_DEB" "$ROOTFS_DIR/tmp/clip-deb/"
    sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CH_I'
dpkg -i --force-overwrite /tmp/clip-deb/*.deb 2>/dev/null || true
update-desktop-database /usr/share/applications /usr/local/share/applications 2>/dev/null || true
CH_I
    sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"
fi

# 6. Register Global Shortcuts: Super+V (Clipboard) & Super+. / Super+; (Direct Emoji)
echo "[4/6] Binding Super+V (Clipboard) & Super+. (Emoji) shortcuts & restarting daemon..."
if command -v xfconf-query >/dev/null 2>&1; then
    bind_key() {
        local prop="$1" cmd="$2"
        xfconf-query -c xfce4-keyboard-shortcuts -p "$prop" -n -t string -s "$cmd" 2>/dev/null || \
        xfconf-query -c xfce4-keyboard-shortcuts -p "$prop" -s "$cmd" 2>/dev/null || true
    }
    bind_key "/commands/custom/<Super>v"         "/usr/bin/hikmah-clipboard"
    bind_key "/commands/custom/<Super>V"         "/usr/bin/hikmah-clipboard"
    bind_key "/commands/custom/<Super>period"    "/usr/bin/hikmah-clipboard --emoji"
    bind_key "/commands/custom/<Super>semicolon" "/usr/bin/hikmah-clipboard --emoji"
    echo "  [OK] Bound: Super+V (Clipboard) | Super+. & Super+; (Direct Emoji Picker)"
fi

nohup env GDK_BACKEND=x11 /usr/bin/hikmah-clipboard --daemon >/tmp/hikmah-clipboard.log 2>&1 </dev/null &
disown
sleep 0.6
if pgrep -u "$USER" -x hikmah-clipboard >/dev/null 2>&1; then
    echo "  [OK] Daemon LIVE (PID: $(pgrep -u "$USER" -x hikmah-clipboard | head -n 1))"
else
    echo "  [WARN] Daemon start log:"
    cat /tmp/hikmah-clipboard.log 2>/dev/null || true
fi

# 7. Store Publish & GitHub Sync
echo "[5/6] Publishing hikmah-clipboard v${CLIP_VER} to hikmahstore..."
if [ -d "$STORE_DIR" ]; then
    mkdir -p "$STORE_DIR/deb" "$STORE_DIR/apps/hikmah-clipboard/src"
    cp -f "$CLIP_DEB" "$STORE_DIR/deb/"
    cp -f "$SRC_CLIP"/* "$STORE_DIR/apps/hikmah-clipboard/src/"
    if [ -x "$SCRIPTS_DIR/store-publish.sh" ]; then
        mkdir -p "$ST_HIK/usr/bin" "$ST_HIK/usr/share/applications" "$ST_HIK/etc/xdg/autostart" "$ST_HIK/usr/share/icons/hicolor/scalable/apps"
        cp -f "$BIN_SRC" "$ST_HIK/usr/bin/hikmah-clipboard"
        ln -sf /usr/bin/hikmah-clipboard "$ST_HIK/usr/bin/clip"
        printf '#!/bin/sh\nexec /usr/bin/hikmah-clipboard --emoji "$@"\n' > "$ST_HIK/usr/bin/hikmah-emoji"
        chmod 755 "$ST_HIK/usr/bin/hikmah-emoji"
        cp -f "$OVERLAY_DIR/usr/share/applications/hikmah-clipboard.desktop" "$ST_HIK/usr/share/applications/"
        cp -f "$OVERLAY_DIR/etc/xdg/autostart/hikmah-clipboard.desktop" "$ST_HIK/etc/xdg/autostart/"
        cp -f "$SRC_CLIP/hikmah-clipboard.svg" "$ST_HIK/usr/share/icons/hicolor/scalable/apps/hikmah-clipboard.svg"
        bash "$SCRIPTS_DIR/store-publish.sh" "hikmah-clipboard" "Clipboard & Emoji" "${CLIP_VER}" "System" \
            "libgtk-3-0, libx11-6, libxtst6, hikmah-core-assets" "Essential Windows 11 style Super+V Clipboard, Super+. Emoji, Kaomoji & 7-Category Unicode Symbols" "$ST_HIK" --no-push >/dev/null
    fi
fi

echo "[6/6] Syncing hikmahstore & hikmah-v2 to GitHub..."
for REPO in "$STORE_DIR" "$V2_DIR"; do
    if [ -d "$REPO/.git" ]; then
        cd "$REPO"
        git add -A
        git diff --cached --quiet || git commit -m "Hikmah Clipboard v${CLIP_VER} (Essential System Lock, 4-Tab Emoji/Kaomoji/Symbols, Super+. Hotkey, Draggable Header & Manual-Click Search)"
        git pull --rebase origin main || true
        git push -u origin main
        echo "  [OK] $(basename "$REPO") -> $(git log -1 --oneline)"
    fi
done

dpkg-query -W -f='  Package Lock: ${Package} v${Version} | Essential=${Essential} | Protected=${Protected}\n' hikmah-clipboard
echo "=================================================================="
echo "  STEP 4/4 COMPLETE! HIKMAH CLIPBOARD & EMOJI v${CLIP_VER} IS LIVE!"
echo "  - Super + V  -> Clipboard History (Text + Snip Thumbnails)"
echo "  - Super + .  -> Direct Emoji / Kaomoji / 7-Category Symbols"
echo "  - Top Bar    -> Drag anywhere to move (Right-click to reset)"
echo "=================================================================="
