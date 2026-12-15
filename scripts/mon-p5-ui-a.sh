mkdir -p ~/hikmah-v2/scripts
cat << 'SH_P5_EOF' > ~/hikmah-v2/scripts/mon-p5-build.sh
#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
ROOTFS_DIR="$V2_DIR/rootfs"
SRC_MON="$V2_DIR/src/hikmah-monitor"
TDIR="$V2_DIR/src/hikmah-taskbar"
OVERLAY_DIR="$V2_DIR/overlay"
DEB_OUT_DIR="$V2_DIR/out/debs"
SCRIPTS_DIR="$V2_DIR/scripts"
STORE_DIR="$HOME/hikmahstore"
MON_VER="1.0.0"
ST_DEB="/tmp/hikmah-monitor-deb-$$"
ST_HIK="/tmp/hikmah-monitor-hik-$$"

cleanup() {
    set +e
    for mp in "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"; do
        mountpoint -q "$mp" 2>/dev/null && sudo umount -lf "$mp" 2>/dev/null || true
    done
    sudo rm -rf "$ROOTFS_DIR/tmp/mon-build" "$ROOTFS_DIR/tmp/mon-deb" "$ROOTFS_DIR/tmp/tb-tm-build" "$ST_DEB" "$ST_HIK" 2>/dev/null || true
}
trap cleanup EXIT

[ -f "$SRC_MON/hm_sys.c" ] && [ -f "$SRC_MON/hm_perf.c" ] && [ -f "$SRC_MON/hm_ui.part1" ] && [ -f "$SRC_MON/hm_ui.part2" ] || {
    echo "[ERROR] Pehle Part 1, 2, 3 aur 4 scripts run karo!"; exit 1;
}

# 1. Write hm_ui.part3 (Live Tick, Options Menu, Sidebar, Header, Footer & main())
cat << 'UI_P3_EOF' > "$SRC_MON/hm_ui.part3"

/* ==================== LIVE TICK, OPTIONS MENU & FOOTER ==================== */
static void ui_update_footer(MonApp *app) {
    char b[96];
    snprintf(b, sizeof(b), "Processes: %d", app->perf.total_procs);
    gtk_label_set_text(GTK_LABEL(app->lbl_foot_procs), b);

    snprintf(b, sizeof(b), "CPU: %.0f%%", app->perf.cpu_pct);
    gtk_label_set_text(GTK_LABEL(app->lbl_foot_cpu), b);

    snprintf(b, sizeof(b), "Memory: %.0f%% (%.1f / %.1f GB)", app->perf.mem_pct, app->perf.mem_used_gb, app->perf.mem_total_gb);
    gtk_label_set_text(GTK_LABEL(app->lbl_foot_mem), b);

    const char *spd = app->paused ? "Paused" : (app->update_ms <= 500 ? "High (0.5s)" : (app->update_ms >= 2000 ? "Low (2s)" : "Normal (1s)"));
    snprintf(b, sizeof(b), "Speed: %s", spd);
    gtk_label_set_text(GTK_LABEL(app->lbl_foot_speed), b);
}

static gboolean on_live_tick(gpointer data) {
    MonApp *app = (MonApp *)data;

    bool need_th = (g_hm_reload_sys != 0);
    g_hm_reload_sys = 0;
    struct stat st;
    if (!need_th && stat(app->sys_conf, &st) == 0 && st.st_mtime != app->sys_mtime) need_th = true;
    if (need_th) {
        hm_read_sys_theme(app);
        ui_apply_css(app);
    }

    if (app->paused) return G_SOURCE_CONTINUE;

    hm_sample_perf(app);
    hm_sample_procs(app);

    if (app->active_nav == NAV_PROCESSES)    ui_refresh_processes(app);
    else if (app->active_nav == NAV_PERF)    hm_perf_refresh_ui(app);
    else if (app->active_nav == NAV_DETAILS) ui_refresh_details(app);

    ui_update_footer(app);
    return G_SOURCE_CONTINUE;
}

static void ui_restart_timer(MonApp *app) {
    if (app->tick_tid > 0) g_source_remove(app->tick_tid);
    app->tick_tid = g_timeout_add((guint)app->update_ms, on_live_tick, app);
    ui_update_footer(app);
}

static void on_opt_speed(GtkMenuItem *mi, gpointer data) {
    MonApp *app = (MonApp *)data;
    int ms = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(mi), "ms"));
    if (ms == 0) { app->paused = !app->paused; ui_update_footer(app); }
    else { app->paused = false; app->update_ms = ms; ui_restart_timer(app); }
}

static void on_opt_top(GtkCheckMenuItem *mi, gpointer data) {
    MonApp *app = (MonApp *)data;
    app->always_on_top = gtk_check_menu_item_get_active(mi);
    gtk_window_set_keep_above(GTK_WINDOW(app->win), app->always_on_top);
}

static void on_opt_refresh(GtkMenuItem *mi, gpointer data) {
    (void)mi;
    MonApp *app = (MonApp *)data;
    bool was_p = app->paused;
    app->paused = false;
    on_live_tick(app);
    if (app->active_nav == NAV_STARTUP)  ui_refresh_startup(app);
    if (app->active_nav == NAV_SERVICES) ui_refresh_services(app);
    app->paused = was_p;
    ui_update_footer(app);
}

static void on_opt_about(GtkMenuItem *mi, gpointer data) {
    (void)mi;
    MonApp *app = (MonApp *)data;
    GtkWidget *dlg = gtk_message_dialog_new(GTK_WINDOW(app->win), GTK_DIALOG_MODAL,
        GTK_MESSAGE_INFO, GTK_BUTTONS_OK,
        "Hikmah Task Manager v" HM_VER "\n\nWindows 11 style System & Process Monitor for Hikmah OS 2.0 (Zahida)\nCobra Golem Tech  |  linux@cobragolem.in");
    gtk_dialog_run(GTK_DIALOG(dlg));
    gtk_widget_destroy(dlg);
}

static void on_more_btn_clicked(GtkButton *b, gpointer data) {
    MonApp *app = (MonApp *)data;
    GtkWidget *m = gtk_menu_new();
    gtk_menu_set_reserve_toggle_size(GTK_MENU(m), FALSE);

    GtkWidget *mtop = gtk_check_menu_item_new_with_label("Always on top");
    gtk_check_menu_item_set_active(GTK_CHECK_MENU_ITEM(mtop), app->always_on_top);
    g_signal_connect(mtop, "toggled", G_CALLBACK(on_opt_top), app);
    gtk_menu_shell_append(GTK_MENU_SHELL(m), mtop);
    gtk_menu_shell_append(GTK_MENU_SHELL(m), gtk_separator_menu_item_new());

    const char *sl[4] = { "Speed: High (0.5s)", "Speed: Normal (1s)", "Speed: Low (2s)", "Pause / Resume Updates" };
    const int sms[4]  = { 500, 1000, 2000, 0 };
    for (int i = 0; i < 4; i++) {
        GtkWidget *mi = gtk_menu_item_new_with_label(sl[i]);
        g_object_set_data(G_OBJECT(mi), "ms", GINT_TO_POINTER(sms[i]));
        g_signal_connect(mi, "activate", G_CALLBACK(on_opt_speed), app);
        gtk_menu_shell_append(GTK_MENU_SHELL(m), mi);
    }

    gtk_menu_shell_append(GTK_MENU_SHELL(m), gtk_separator_menu_item_new());
    GtkWidget *mref = gtk_menu_item_new_with_label("Refresh Now (F5)");
    g_signal_connect(mref, "activate", G_CALLBACK(on_opt_refresh), app);
    gtk_menu_shell_append(GTK_MENU_SHELL(m), mref);

    GtkWidget *mab = gtk_menu_item_new_with_label("About Task Manager");
    g_signal_connect(mab, "activate", G_CALLBACK(on_opt_about), app);
    gtk_menu_shell_append(GTK_MENU_SHELL(m), mab);

    gtk_widget_show_all(m);
    gtk_menu_popup_at_widget(GTK_MENU(m), GTK_WIDGET(b), GDK_GRAVITY_SOUTH_EAST, GDK_GRAVITY_NORTH_EAST, NULL);
}

/* ==================== NAVIGATION, SEARCH & RESPONSIVE DRAWER ==================== */
static void ui_set_drawer_open(MonApp *app, bool open) {
    if (app->is_wide) {
        gtk_widget_hide(app->drawer_scrim);
        gtk_widget_hide(app->btn_drawer_close);
        gtk_widget_show(app->sidebar_revealer);
        gtk_revealer_set_reveal_child(GTK_REVEALER(app->sidebar_revealer), TRUE);
        return;
    }
    if (open) {
        gtk_widget_show(app->drawer_scrim);
        gtk_widget_show(app->btn_drawer_close);
        gtk_widget_show(app->sidebar_revealer);
        gtk_revealer_set_reveal_child(GTK_REVEALER(app->sidebar_revealer), TRUE);
    } else {
        gtk_widget_hide(app->drawer_scrim);
        gtk_revealer_set_reveal_child(GTK_REVEALER(app->sidebar_revealer), FALSE);
    }
}

static void ui_switch_tab(MonApp *app, MonTab tab) {
    app->active_nav = tab;
    const char *pg[5]  = { "procs", "perf", "startup", "details", "services" };
    const char *ttl[5] = { "Processes", "Performance", "Startup Apps", "Details", "Services" };
    const char *sub[5] = {
        "Active apps & background tasks",
        "Real-time CPU, Memory, Disk & Network telemetry",
        "Applications launched automatically at login",
        "All running PIDs, threads & priorities",
        "Systemd background services"
    };
    gtk_stack_set_visible_child_name(GTK_STACK(app->page_stack), pg[tab]);
    gtk_label_set_text(GTK_LABEL(app->lbl_header), ttl[tab]);
    gtk_label_set_text(GTK_LABEL(app->lbl_subhdr), sub[tab]);

    for (int i = 0; i < 5; i++) {
        GtkStyleContext *sc = gtk_widget_get_style_context(app->nav_btns[i]);
        if (i == (int)tab) gtk_style_context_add_class(sc, "hm-nav-active");
        else               gtk_style_context_remove_class(sc, "hm-nav-active");
    }

    if (tab == NAV_PERF || app->is_narrow_hdr) gtk_widget_hide(app->search_entry);
    else                                       gtk_widget_show(app->search_entry);

    if (tab == NAV_PROCESSES)    ui_refresh_processes(app);
    else if (tab == NAV_PERF)    hm_perf_refresh_ui(app);
    else if (tab == NAV_STARTUP) ui_refresh_startup(app);
    else if (tab == NAV_DETAILS) ui_refresh_details(app);
    else if (tab == NAV_SERVICES) ui_refresh_services(app);

    ui_sync_end_task_btn(app);
    if (!app->is_wide) ui_set_drawer_open(app, false);
}

static void on_nav_btn_clicked(GtkButton *b, gpointer data) {
    MonTab t = (MonTab)GPOINTER_TO_INT(g_object_get_data(G_OBJECT(b), "nav-tab"));
    ui_switch_tab((MonApp *)data, t);
}

static void on_menu_btn(GtkButton *b, gpointer d) {
    (void)b;
    MonApp *app = (MonApp *)d;
    bool cur = gtk_revealer_get_reveal_child(GTK_REVEALER(app->sidebar_revealer));
    ui_set_drawer_open(app, !cur);
}
static void on_drawer_close(GtkButton *b, gpointer d) { (void)b; ui_set_drawer_open((MonApp *)d, false); }
static gboolean on_scrim_press(GtkWidget *w, GdkEventButton *ev, gpointer d) { (void)w; (void)ev; ui_set_drawer_open((MonApp *)d, false); return TRUE; }
static void on_revealer_done(GObject *obj, GParamSpec *ps, gpointer data) {
    (void)ps;
    MonApp *app = (MonApp *)data;
    if (!app->is_wide && !gtk_revealer_get_reveal_child(GTK_REVEALER(obj)) &&
        !gtk_revealer_get_child_revealed(GTK_REVEALER(obj))) {
        gtk_widget_hide(app->sidebar_revealer);
    }
}

static void update_responsive(MonApp *app, int w) {
    if (w <= 0) return;
    bool wide = (w >= 760);
    int cw = wide ? (w - SIDEBAR_W) : w;
    bool narrow_h = (cw < 540);

    bool ch_w = (wide != app->is_wide);
    bool ch_h = (narrow_h != app->is_narrow_hdr);
    app->is_wide = wide;
    app->is_narrow_hdr = narrow_h;

    if (ch_w) {
        if (wide) {
            gtk_widget_hide(app->btn_menu);
            gtk_widget_show(app->left_spacer);
            ui_set_drawer_open(app, true);
        } else {
            gtk_widget_show(app->btn_menu);
            gtk_widget_hide(app->left_spacer);
            ui_set_drawer_open(app, false);
            gtk_widget_hide(app->sidebar_revealer);
        }
    }
    if (ch_h || ch_w) {
        if (narrow_h || app->active_nav == NAV_PERF) gtk_widget_hide(app->search_entry);
        else                                         gtk_widget_show(app->search_entry);
    }
}

static gboolean on_win_configure(GtkWidget *w, GdkEventConfigure *ev, gpointer d) {
    (void)w;
    if (ev && ev->width > 0) update_responsive((MonApp *)d, ev->width);
    return FALSE;
}

static gboolean on_deferred_resp(gpointer data) {
    MonApp *app = (MonApp *)data;
    app->resp_tid = 0;
    int ww = 0, wh = 0;
    gtk_window_get_size(GTK_WINDOW(app->win), &ww, &wh);
    if (ww > 0) update_responsive(app, ww);
    return G_SOURCE_REMOVE;
}

static gboolean on_win_state(GtkWidget *w, GdkEventWindowState *ev, gpointer d) {
    (void)w; (void)ev;
    MonApp *app = (MonApp *)d;
    if (app->resp_tid > 0) g_source_remove(app->resp_tid);
    app->resp_tid = g_timeout_add(40, on_deferred_resp, app);
    return FALSE;
}

static void on_search_changed(GtkSearchEntry *se, gpointer data) {
    (void)se;
    MonApp *app = (MonApp *)data;
    if (app->active_nav == NAV_PROCESSES)     ui_refresh_processes(app);
    else if (app->active_nav == NAV_STARTUP)  ui_refresh_startup(app);
    else if (app->active_nav == NAV_DETAILS)  ui_refresh_details(app);
    else if (app->active_nav == NAV_SERVICES) ui_refresh_services(app);
}

static gboolean on_search_key(GtkWidget *w, GdkEventKey *ev, gpointer data) {
    (void)w;
    if (ev->keyval == GDK_KEY_Escape) {
        MonApp *app = (MonApp *)data;
        gtk_entry_set_text(GTK_ENTRY(app->search_entry), "");
        gtk_window_set_focus(GTK_WINDOW(app->win), NULL);
        return TRUE;
    }
    return FALSE;
}

static gboolean on_clear_init_focus(gpointer data) {
    MonApp *app = (MonApp *)data;
    if (app->win) gtk_window_set_focus(GTK_WINDOW(app->win), NULL);
    return G_SOURCE_REMOVE;
}

static gboolean on_win_key(GtkWidget *w, GdkEventKey *ev, gpointer data) {
    (void)w;
    MonApp *app = (MonApp *)data;
    if (ev->keyval == GDK_KEY_F5) { on_opt_refresh(NULL, app); return TRUE; }
    if ((ev->state & GDK_CONTROL_MASK) && (ev->keyval == GDK_KEY_f || ev->keyval == GDK_KEY_F)) {
        if (app->active_nav != NAV_PERF) {
            gtk_widget_show(app->search_entry);
            gtk_widget_grab_focus(app->search_entry);
            return TRUE;
        }
    }
    if (ev->keyval == GDK_KEY_Delete && (app->active_nav == NAV_PROCESSES || app->active_nav == NAV_DETAILS)) {
        GtkWidget *foc = gtk_window_get_focus(GTK_WINDOW(app->win));
        if (!foc || !GTK_IS_ENTRY(foc)) {
            on_end_task_btn(NULL, app);
            return TRUE;
        }
    }
    return FALSE;
}

static GtkWidget *make_nav_btn(MonApp *app, MonTab tab, const char *icon_name, const char *label) {
    GtkWidget *b = gtk_button_new();
    gtk_button_set_relief(GTK_BUTTON(b), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(b, FALSE);
    gtk_style_context_add_class(gtk_widget_get_style_context(b), "hm-nav-btn");
    GtkWidget *hb = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    GtkWidget *ic = gtk_image_new_from_icon_name(icon_name, GTK_ICON_SIZE_MENU);
    gtk_image_set_pixel_size(GTK_IMAGE(ic), 17);
    GtkWidget *lb = gtk_label_new(label);
    gtk_label_set_xalign(GTK_LABEL(lb), 0.0f);
    gtk_box_pack_start(GTK_BOX(hb), ic, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(hb), lb, TRUE,  TRUE,  0);
    gtk_container_add(GTK_CONTAINER(b), hb);
    g_object_set_data(G_OBJECT(b), "nav-tab", GINT_TO_POINTER(tab));
    g_signal_connect(b, "clicked", G_CALLBACK(on_nav_btn_clicked), app);
    app->nav_btns[tab] = b;
    return b;
}

/* ==================== MAIN ==================== */
int main(int argc, char **argv) {
    gtk_init(&argc, &argv);
    signal(SIGUSR1, on_sigusr1);

    static MonApp app;
    memset(&app, 0, sizeof(app));
    app.update_ms = 1000;
    app.selected_pid = -1;

    const char *hd = g_get_home_dir();
    snprintf(app.home_dir, sizeof(app.home_dir), "%s", (hd && hd[0]) ? hd : "/home/admin");
    snprintf(app.sys_conf, sizeof(app.sys_conf), "%s/.config/hikmah/taskbar.conf", app.home_dir);

    hm_read_sys_theme(&app);
    hm_init_hw_info(&app);
    hm_sample_perf(&app);
    hm_sample_procs(&app);

    app.win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_widget_set_name(app.win, "hm-win");
    gtk_window_set_title(GTK_WINDOW(app.win), "Task Manager");
    gtk_window_set_default_size(GTK_WINDOW(app.win), 1020, 650);
    gtk_widget_set_size_request(app.win, 360, 420);
    gtk_window_set_icon_name(GTK_WINDOW(app.win), "hikmah-monitor");
    GdkGeometry gh = { .min_width = 360, .min_height = 420 };
    gtk_window_set_geometry_hints(GTK_WINDOW(app.win), NULL, &gh, GDK_HINT_MIN_SIZE);
    g_signal_connect(app.win, "destroy",            G_CALLBACK(gtk_main_quit),    NULL);
    g_signal_connect(app.win, "configure-event",    G_CALLBACK(on_win_configure), &app);
    g_signal_connect(app.win, "window-state-event", G_CALLBACK(on_win_state),     &app);
    g_signal_connect(app.win, "key-press-event",    G_CALLBACK(on_win_key),       &app);

    app.overlay   = gtk_overlay_new();
    app.main_hbox = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);

    app.left_spacer = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    gtk_widget_set_size_request(app.left_spacer, SIDEBAR_W, -1);
    gtk_widget_set_no_show_all(app.left_spacer, TRUE);

    app.right_vbox = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);

    GtkWidget *hdr = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    gtk_widget_set_size_request(hdr, -1, 58);
    gtk_style_context_add_class(gtk_widget_get_style_context(hdr), "hm-hdr-bar");

    app.btn_menu = gtk_button_new_from_icon_name("open-menu-symbolic", GTK_ICON_SIZE_BUTTON);
    gtk_button_set_relief(GTK_BUTTON(app.btn_menu), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(app.btn_menu, FALSE);
    gtk_widget_set_valign(app.btn_menu, GTK_ALIGN_CENTER);
    gtk_style_context_add_class(gtk_widget_get_style_context(app.btn_menu), "hm-icon-btn");
    g_signal_connect(app.btn_menu, "clicked", G_CALLBACK(on_menu_btn), &app);

    GtkWidget *tcol = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    gtk_widget_set_valign(tcol, GTK_ALIGN_CENTER);
    app.lbl_header = gtk_label_new("Processes");
    gtk_label_set_xalign(GTK_LABEL(app.lbl_header), 0.0f);
    gtk_label_set_ellipsize(GTK_LABEL(app.lbl_header), PANGO_ELLIPSIZE_END);
    gtk_style_context_add_class(gtk_widget_get_style_context(app.lbl_header), "hm-title");
    app.lbl_subhdr = gtk_label_new("Active apps & background tasks");
    gtk_label_set_xalign(GTK_LABEL(app.lbl_subhdr), 0.0f);
    gtk_label_set_ellipsize(GTK_LABEL(app.lbl_subhdr), PANGO_ELLIPSIZE_END);
    gtk_style_context_add_class(gtk_widget_get_style_context(app.lbl_subhdr), "hm-sub");
    gtk_box_pack_start(GTK_BOX(tcol), app.lbl_header, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(tcol), app.lbl_subhdr, FALSE, FALSE, 0);

    app.search_entry = gtk_search_entry_new();
    gtk_entry_set_placeholder_text(GTK_ENTRY(app.search_entry), "Search name, PID...");
    gtk_entry_set_width_chars(GTK_ENTRY(app.search_entry), 14);
    gtk_widget_set_valign(app.search_entry, GTK_ALIGN_CENTER);
    gtk_style_context_add_class(gtk_widget_get_style_context(app.search_entry), "hm-search");
    g_signal_connect(app.search_entry, "search-changed",  G_CALLBACK(on_search_changed), &app);
    g_signal_connect(app.search_entry, "key-press-event", G_CALLBACK(on_search_key),     &app);

    app.btn_run_task = gtk_button_new_with_label("+ Run task");
    gtk_widget_set_can_focus(app.btn_run_task, FALSE);
    gtk_widget_set_valign(app.btn_run_task, GTK_ALIGN_CENTER);
    gtk_style_context_add_class(gtk_widget_get_style_context(app.btn_run_task), "hm-pill-btn");
    g_signal_connect(app.btn_run_task, "clicked", G_CALLBACK(on_run_new_task), &app);

    app.btn_end_task = gtk_button_new_with_label("End task");
    gtk_widget_set_can_focus(app.btn_end_task, FALSE);
    gtk_widget_set_valign(app.btn_end_task, GTK_ALIGN_CENTER);
    gtk_widget_set_sensitive(app.btn_end_task, FALSE);
    gtk_style_context_add_class(gtk_widget_get_style_context(app.btn_end_task), "hm-danger-btn");
    g_signal_connect(app.btn_end_task, "clicked", G_CALLBACK(on_end_task_btn), &app);

    app.btn_more = gtk_button_new_with_label("⋮");
    gtk_button_set_relief(GTK_BUTTON(app.btn_more), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(app.btn_more, FALSE);
    gtk_widget_set_valign(app.btn_more, GTK_ALIGN_CENTER);
    gtk_style_context_add_class(gtk_widget_get_style_context(app.btn_more), "hm-icon-btn");
    g_signal_connect(app.btn_more, "clicked", G_CALLBACK(on_more_btn_clicked), &app);

    gtk_box_pack_start(GTK_BOX(hdr), app.btn_menu, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(hdr), tcol,         TRUE,  TRUE,  4);
    gtk_box_pack_end(GTK_BOX(hdr), app.btn_more,     FALSE, FALSE, 0);
    gtk_box_pack_end(GTK_BOX(hdr), app.btn_end_task, FALSE, FALSE, 0);
    gtk_box_pack_end(GTK_BOX(hdr), app.btn_run_task, FALSE, FALSE, 0);
    gtk_box_pack_end(GTK_BOX(hdr), app.search_entry, FALSE, FALSE, 2);

    GtkWidget *hdr_sc = gtk_scrolled_window_new(NULL, NULL);
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(hdr_sc), GTK_POLICY_EXTERNAL, GTK_POLICY_NEVER);
    gtk_scrolled_window_set_propagate_natural_width(GTK_SCROLLED_WINDOW(hdr_sc), FALSE);
    gtk_scrolled_window_set_propagate_natural_height(GTK_SCROLLED_WINDOW(hdr_sc), TRUE);
    gtk_scrolled_window_set_min_content_width(GTK_SCROLLED_WINDOW(hdr_sc), 120);
    gtk_container_add(GTK_CONTAINER(hdr_sc), hdr);

    app.page_stack = gtk_stack_new();
    gtk_stack_set_homogeneous(GTK_STACK(app.page_stack), FALSE);
    gtk_stack_set_transition_type(GTK_STACK(app.page_stack), GTK_STACK_TRANSITION_TYPE_CROSSFADE);
    gtk_stack_set_transition_duration(GTK_STACK(app.page_stack), 110);

    gtk_stack_add_named(GTK_STACK(app.page_stack), build_processes_page(&app), "procs");
    gtk_stack_add_named(GTK_STACK(app.page_stack), hm_perf_build_ui(&app),     "perf");
    gtk_stack_add_named(GTK_STACK(app.page_stack), build_startup_page(&app),   "startup");
    gtk_stack_add_named(GTK_STACK(app.page_stack), build_details_page(&app),   "details");
    gtk_stack_add_named(GTK_STACK(app.page_stack), build_services_page(&app),  "services");

    GtkWidget *footer = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 16);
    gtk_style_context_add_class(gtk_widget_get_style_context(footer), "hm-footer");
    app.lbl_foot_procs = gtk_label_new("Processes: 0");
    app.lbl_foot_cpu   = gtk_label_new("CPU: 0%");
    app.lbl_foot_mem   = gtk_label_new("Memory: 0%");
    app.lbl_foot_speed = gtk_label_new("Speed: Normal (1s)");
    gtk_style_context_add_class(gtk_widget_get_style_context(app.lbl_foot_procs), "hm-sub");
    gtk_style_context_add_class(gtk_widget_get_style_context(app.lbl_foot_cpu),   "hm-sub");
    gtk_style_context_add_class(gtk_widget_get_style_context(app.lbl_foot_mem),   "hm-sub");
    gtk_style_context_add_class(gtk_widget_get_style_context(app.lbl_foot_speed), "hm-sub");
    gtk_box_pack_start(GTK_BOX(footer), app.lbl_foot_procs, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(footer), app.lbl_foot_cpu,   FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(footer), app.lbl_foot_mem,   FALSE, FALSE, 0);
    gtk_box_pack_end(GTK_BOX(footer),   app.lbl_foot_speed, FALSE, FALSE, 0);

    gtk_box_pack_start(GTK_BOX(app.right_vbox), hdr_sc,         FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(app.right_vbox), app.page_stack, TRUE,  TRUE,  0);
    gtk_box_pack_end(GTK_BOX(app.right_vbox),   footer,         FALSE, FALSE, 0);

    gtk_box_pack_start(GTK_BOX(app.main_hbox), app.left_spacer, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(app.main_hbox), app.right_vbox,  TRUE,  TRUE,  0);
    gtk_container_add(GTK_CONTAINER(app.overlay), app.main_hbox);

    app.drawer_scrim = gtk_event_box_new();
    gtk_widget_add_events(app.drawer_scrim, GDK_BUTTON_PRESS_MASK);
    gtk_widget_set_no_show_all(app.drawer_scrim, TRUE);
    gtk_style_context_add_class(gtk_widget_get_style_context(app.drawer_scrim), "hm-scrim");
    g_signal_connect(app.drawer_scrim, "button-press-event", G_CALLBACK(on_scrim_press), &app);
    gtk_overlay_add_overlay(GTK_OVERLAY(app.overlay), app.drawer_scrim);

    app.sidebar_revealer = gtk_revealer_new();
    gtk_revealer_set_transition_type(GTK_REVEALER(app.sidebar_revealer), GTK_REVEALER_TRANSITION_TYPE_SLIDE_RIGHT);
    gtk_revealer_set_transition_duration(GTK_REVEALER(app.sidebar_revealer), 190);
    gtk_revealer_set_reveal_child(GTK_REVEALER(app.sidebar_revealer), FALSE);
    gtk_widget_set_halign(app.sidebar_revealer, GTK_ALIGN_START);
    gtk_widget_set_valign(app.sidebar_revealer, GTK_ALIGN_FILL);
    gtk_widget_set_no_show_all(app.sidebar_revealer, TRUE);
    g_signal_connect(app.sidebar_revealer, "notify::child-revealed", G_CALLBACK(on_revealer_done), &app);

    app.sidebar_box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 4);
    gtk_widget_set_size_request(app.sidebar_box, SIDEBAR_W, -1);
    gtk_style_context_add_class(gtk_widget_get_style_context(app.sidebar_box), "hm-sidebar");

    GtkWidget *sb_top = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
    GtkWidget *sb_ttl = gtk_label_new("Task Manager");
    gtk_label_set_xalign(GTK_LABEL(sb_ttl), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(sb_ttl), "hm-title");
    app.btn_drawer_close = gtk_button_new_from_icon_name("window-close-symbolic", GTK_ICON_SIZE_MENU);
    gtk_button_set_relief(GTK_BUTTON(app.btn_drawer_close), GTK_RELIEF_NONE);
    gtk_widget_set_can_focus(app.btn_drawer_close, FALSE);
    gtk_widget_set_no_show_all(app.btn_drawer_close, TRUE);
    gtk_style_context_add_class(gtk_widget_get_style_context(app.btn_drawer_close), "hm-icon-btn");
    g_signal_connect(app.btn_drawer_close, "clicked", G_CALLBACK(on_drawer_close), &app);
    gtk_box_pack_start(GTK_BOX(sb_top), sb_ttl, TRUE, TRUE, 4);
    gtk_box_pack_end(GTK_BOX(sb_top), app.btn_drawer_close, FALSE, FALSE, 0);

    gtk_box_pack_start(GTK_BOX(app.sidebar_box), sb_top, FALSE, FALSE, 6);
    gtk_box_pack_start(GTK_BOX(app.sidebar_box), make_nav_btn(&app, NAV_PROCESSES, "view-grid-symbolic",                "Processes"),    FALSE, FALSE, 1);
    gtk_box_pack_start(GTK_BOX(app.sidebar_box), make_nav_btn(&app, NAV_PERF,      "utilities-system-monitor-symbolic", "Performance"),  FALSE, FALSE, 1);
    gtk_box_pack_start(GTK_BOX(app.sidebar_box), make_nav_btn(&app, NAV_STARTUP,   "media-playback-start-symbolic",     "Startup Apps"), FALSE, FALSE, 1);
    gtk_box_pack_start(GTK_BOX(app.sidebar_box), make_nav_btn(&app, NAV_DETAILS,   "view-list-symbolic",                "Details"),      FALSE, FALSE, 1);
    gtk_box_pack_start(GTK_BOX(app.sidebar_box), make_nav_btn(&app, NAV_SERVICES,  "emblem-system-symbolic",            "Services"),     FALSE, FALSE, 1);

    gtk_widget_show_all(app.sidebar_box);
    gtk_container_add(GTK_CONTAINER(app.sidebar_revealer), app.sidebar_box);
    gtk_overlay_add_overlay(GTK_OVERLAY(app.overlay), app.sidebar_revealer);

    gtk_container_add(GTK_CONTAINER(app.win), app.overlay);

    ui_apply_css(&app);
    gtk_widget_show_all(app.win);
    while (gtk_events_pending()) gtk_main_iteration_do(FALSE);

    update_responsive(&app, 1020);
    if (argc > 1 && strcasecmp(argv[1], "perf") == 0) ui_switch_tab(&app, NAV_PERF);
    else                                              ui_switch_tab(&app, NAV_PROCESSES);

    ui_update_footer(&app);
    ui_restart_timer(&app);
    gtk_window_set_focus(GTK_WINDOW(app.win), NULL);
    g_idle_add(on_clear_init_focus, &app);

    gtk_main();
    return 0;
}
UI_P3_EOF

# 2. Assemble clean hm_ui.c & remove temp .part files
cat "$SRC_MON/hm_ui.part1" "$SRC_MON/hm_ui.part2" "$SRC_MON/hm_ui.part3" > "$SRC_MON/hm_ui.c"
rm -f "$SRC_MON/hm_ui.part1" "$SRC_MON/hm_ui.part2" "$SRC_MON/hm_ui.part3"
echo "[OK] Assembled $SRC_MON/hm_ui.c ($(wc -l < "$SRC_MON/hm_ui.c") lines)"

# 3. Write Desktop Entry
mkdir -p "$OVERLAY_DIR/usr/share/applications" "$DEB_OUT_DIR"
cat << 'DESK_EOF' > "$OVERLAY_DIR/usr/share/applications/hikmah-monitor.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=Task Manager
GenericName=System Monitor
Comment=Windows 11 style Process, Performance, Startup & Services Monitor for Hikmah OS 2.0
Exec=/usr/bin/hikmah-monitor
Icon=hikmah-monitor
Terminal=false
Categories=System;Monitor;Utility;
Keywords=task;manager;monitor;cpu;memory;ram;processes;kill;
StartupNotify=true
DESK_EOF

sudo -v

# 4. Compile hikmah-monitor in Bookworm Chroot (or host fallback)
echo "[1/6] Bookworm chroot mein hikmah-monitor v${MON_VER} compile kar raha hoon..."
BIN_SRC=""
if [ -x "$ROOTFS_DIR/usr/bin/gcc" ]; then
    sudo mount --bind /dev "$ROOTFS_DIR/dev"
    sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
    sudo mount --bind /proc "$ROOTFS_DIR/proc"
    sudo mount --bind /sys "$ROOTFS_DIR/sys"
    sudo rm -rf "$ROOTFS_DIR/tmp/mon-build" && sudo mkdir -p "$ROOTFS_DIR/tmp/mon-build"
    sudo cp -f "$SRC_MON"/* "$ROOTFS_DIR/tmp/mon-build/"
    sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CH_M'
cd /tmp/mon-build
make clean >/dev/null && make
install -m 755 hikmah-monitor /usr/bin/hikmah-monitor
ln -sf /usr/bin/hikmah-monitor /usr/bin/taskmgr
CH_M
    sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"
    BIN_SRC="$ROOTFS_DIR/usr/bin/hikmah-monitor"
else
    make -C "$SRC_MON" clean >/dev/null && make -C "$SRC_MON"
    BIN_SRC="$SRC_MON/hikmah-monitor"
fi

# 5. Build hikmah-monitor_1.0.0_amd64.deb + .hik
echo "[2/6] hikmah-monitor_${MON_VER}_amd64.deb + .hik build kar raha hoon..."
mkdir -p "$ST_DEB/DEBIAN" "$ST_DEB/usr/bin" "$ST_DEB/usr/share/applications" "$ST_DEB/usr/share/icons/hicolor/scalable/apps"
sudo cp -f "$BIN_SRC" "$ST_DEB/usr/bin/hikmah-monitor"
ln -sf /usr/bin/hikmah-monitor "$ST_DEB/usr/bin/taskmgr"
cp -f "$OVERLAY_DIR/usr/share/applications/hikmah-monitor.desktop" "$ST_DEB/usr/share/applications/"
cp -f "$SRC_MON/hikmah-monitor.svg" "$ST_DEB/usr/share/icons/hicolor/scalable/apps/hikmah-monitor.svg"
sudo chmod 755 "$ST_DEB/usr/bin/hikmah-monitor"
chmod 644 "$ST_DEB/usr/share/applications/hikmah-monitor.desktop" "$ST_DEB/usr/share/icons/hicolor/scalable/apps/hikmah-monitor.svg"

KB=$(du -sk "$ST_DEB" | awk '{print $1}')
cat << CTRL_EOF > "$ST_DEB/DEBIAN/control"
Package: hikmah-monitor
Version: ${MON_VER}
Section: utils
Priority: optional
Architecture: amd64
Installed-Size: ${KB}
Maintainer: Cobra Golem Tech <linux@cobragolem.in>
Depends: libgtk-3-0t64 | libgtk-3-0, libx11-6
Description: Task Manager (hikmah-monitor v${MON_VER}) - Windows 11 style Process, Performance, Startup & Services Monitor for Hikmah OS 2.0
CTRL_EOF
printf '#!/bin/sh\nset -e\nupdate-desktop-database /usr/share/applications 2>/dev/null || true\ngtk-update-icon-cache -f /usr/share/icons/hicolor 2>/dev/null || true\nexit 0\n' > "$ST_DEB/DEBIAN/postinst"
chmod 755 "$ST_DEB/DEBIAN/postinst"

rm -f "$DEB_OUT_DIR"/hikmah-monitor_*.deb "$STORE_DIR/deb"/hikmah-monitor_*.deb
MON_DEB="$DEB_OUT_DIR/hikmah-monitor_${MON_VER}_amd64.deb"
sudo dpkg-deb --build --root-owner-group "$ST_DEB" "$MON_DEB" >/dev/null
sudo chown "$USER:$USER" "$MON_DEB"

# 6. Install on Host Debian + OG Hikmah OS (rootfs)
echo "[3/6] Host Debian + OG Hikmah OS (rootfs) mein install kar raha hoon..."
pkill -u "$USER" -x hikmah-monitor 2>/dev/null || true
sudo apt-get install -y --reinstall "$MON_DEB"

if [ -d "$ROOTFS_DIR/usr" ]; then
    sudo mount --bind /dev "$ROOTFS_DIR/dev"
    sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
    sudo mount --bind /proc "$ROOTFS_DIR/proc"
    sudo mount --bind /sys "$ROOTFS_DIR/sys"
    sudo rm -rf "$ROOTFS_DIR/tmp/mon-deb" && sudo mkdir -p "$ROOTFS_DIR/tmp/mon-deb"
    sudo cp -f "$MON_DEB" "$ROOTFS_DIR/tmp/mon-deb/"
    sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CH_I'
dpkg -i --force-overwrite /tmp/mon-deb/*.deb
update-desktop-database /usr/share/applications /usr/local/share/applications 2>/dev/null || true
CH_I
    sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"
fi

# 7. Hook "Task Manager" directly into Hikmah Taskbar Right-Click Menu (Windows 11 style!)
echo "[4/6] Taskbar Right-Click Menu mein 'Task Manager' integrate kar raha hoon..."
if [ -f "$TDIR/hikmah-taskbar.c" ] && ! grep -q "on_tb_ctx_taskmgr" "$TDIR/hikmah-taskbar.c"; then
    python3 - "$TDIR/hikmah-taskbar.c" << 'PY_TB_TM'
import sys

p = sys.argv[1]
c = open(p).read()

old_fn = (
    'static void on_tb_ctx_markaz(GtkWidget *m, gpointer data) {\n'
    '    (void)m; (void)data;\n'
    '    hikmah_spawn_detached(hikmah_terminal_cmd());\n'
    '}'
)
new_fn = (
    'static void on_tb_ctx_taskmgr(GtkWidget *m, gpointer data) {\n'
    '    (void)m; (void)data;\n'
    '    hikmah_spawn_detached("/usr/bin/hikmah-monitor");\n'
    '}\n\n' + old_fn
)
if old_fn in c:
    c = c.replace(old_fn, new_fn, 1)
    c = c.replace(
        '    GtkWidget *m_mrk = gtk_menu_item_new_with_label(access("/usr/bin/markaz", X_OK) == 0 ? "Open Markaz Terminal" : "Open Terminal");',
        '    GtkWidget *m_tm  = gtk_menu_item_new_with_label("Task Manager");\n'
        '    GtkWidget *m_mrk = gtk_menu_item_new_with_label(access("/usr/bin/markaz", X_OK) == 0 ? "Open Markaz Terminal" : "Open Terminal");',
        1
    )
    c = c.replace(
        '    g_signal_connect(m_mrk, "activate", G_CALLBACK(on_tb_ctx_markaz), sh);',
        '    g_signal_connect(m_tm,  "activate", G_CALLBACK(on_tb_ctx_taskmgr), sh);\n'
        '    g_signal_connect(m_mrk, "activate", G_CALLBACK(on_tb_ctx_markaz), sh);',
        1
    )
    c = c.replace(
        '    gtk_menu_shell_append(GTK_MENU_SHELL(menu), m_mrk);',
        '    gtk_menu_shell_append(GTK_MENU_SHELL(menu), m_tm);\n'
        '    gtk_menu_shell_append(GTK_MENU_SHELL(menu), m_mrk);',
        1
    )
    open(p, "w").write(c)
    print("  [OK] Added 'Task Manager' to hikmah-taskbar right-click menu!")
PY_TB_TM

    if [ -x "$ROOTFS_DIR/usr/bin/gcc" ]; then
        sudo mount --bind /dev "$ROOTFS_DIR/dev"
        sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
        sudo mount --bind /proc "$ROOTFS_DIR/proc"
        sudo mount --bind /sys "$ROOTFS_DIR/sys"
        sudo rm -rf "$ROOTFS_DIR/tmp/tb-tm-build" && sudo mkdir -p "$ROOTFS_DIR/tmp/tb-tm-build"
        sudo cp -f "$TDIR"/*.c "$TDIR"/*.h "$TDIR/Makefile" "$ROOTFS_DIR/tmp/tb-tm-build/"
        sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CH_TBTM'
cd /tmp/tb-tm-build
make clean >/dev/null && make hikmah-taskbar
install -m 755 hikmah-taskbar /usr/bin/hikmah-taskbar
CH_TBTM
        sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"
        pkill -u "$USER" -x hikmah-taskbar 2>/dev/null || true
        sudo install -m 755 "$ROOTFS_DIR/usr/bin/hikmah-taskbar" /usr/bin/hikmah-taskbar
        cp -f "$ROOTFS_DIR/usr/bin/hikmah-taskbar" "$TDIR/hikmah-taskbar"
    else
        make -C "$TDIR" hikmah-taskbar
        pkill -u "$USER" -x hikmah-taskbar 2>/dev/null || true
        sudo install -m 755 "$TDIR/hikmah-taskbar" /usr/bin/hikmah-taskbar
    fi
    nohup env GDK_BACKEND=x11 /usr/bin/hikmah-taskbar >/tmp/hikmah-taskbar.log 2>&1 </dev/null &
    disown
    sleep 1
fi

# 8. Register Ctrl+Shift+Esc Global Hotkey (XFCE Host)
echo "[5/6] Global Ctrl+Shift+Esc shortcut register kar raha hoon..."
if command -v xfconf-query >/dev/null 2>&1; then
    xfconf-query -c xfce4-keyboard-shortcuts -p "/commands/custom/<Primary><Shift>Escape" -n -t string -s "/usr/bin/hikmah-monitor" 2>/dev/null || \
    xfconf-query -c xfce4-keyboard-shortcuts -p "/commands/custom/<Primary><Shift>Escape" -s "/usr/bin/hikmah-monitor" 2>/dev/null || true
fi

# 9. Store Publish & GitHub Sync
echo "[6/6] hikmahstore & hikmah-v2 GitHub par sync kar raha hoon..."
if [ -d "$STORE_DIR" ]; then
    mkdir -p "$STORE_DIR/deb" "$STORE_DIR/apps/hikmah-monitor/src"
    cp -f "$MON_DEB" "$STORE_DIR/deb/"
    cp -f "$SRC_MON"/* "$STORE_DIR/apps/hikmah-monitor/src/"
    if [ -x "$SCRIPTS_DIR/store-publish.sh" ]; then
        mkdir -p "$ST_HIK/usr/bin" "$ST_HIK/usr/share/applications" "$ST_HIK/usr/share/icons/hicolor/scalable/apps"
        cp -f "$BIN_SRC" "$ST_HIK/usr/bin/hikmah-monitor"
        ln -sf /usr/bin/hikmah-monitor "$ST_HIK/usr/bin/taskmgr"
        cp -f "$OVERLAY_DIR/usr/share/applications/hikmah-monitor.desktop" "$ST_HIK/usr/share/applications/"
        cp -f "$SRC_MON/hikmah-monitor.svg" "$ST_HIK/usr/share/icons/hicolor/scalable/apps/hikmah-monitor.svg"
        bash "$SCRIPTS_DIR/store-publish.sh" "hikmah-monitor" "Task Manager" "${MON_VER}" "System" \
            "libgtk-3-0, libx11-6" "Windows 11 style Process, Performance, Startup & Services Monitor for Hikmah OS 2.0" "$ST_HIK" --no-push >/dev/null
    fi
fi

for REPO in "$STORE_DIR" "$V2_DIR"; do
    if [ -d "$REPO/.git" ]; then
        cd "$REPO"
        git add -A
        git diff --cached --quiet || git commit -m "Hikmah Task Manager v${MON_VER} (Windows 11 Style — Processes, Performance Graphs, Startup Apps, Details, Services & Taskbar Integration)"
        git pull --rebase origin main || true
        git push -u origin main
        echo "  [OK] $(basename "$REPO") -> $(git log -1 --oneline)"
    fi
done

echo "=================================================================="
echo "  HIKMAH TASK MANAGER v${MON_VER} LIVE & PUSHED TO GITHUB!"
echo "  Run: taskmgr  |  Ctrl+Shift+Esc  |  Right-Click Taskbar -> Task Manager"
echo "=================================================================="
SH_P5_EOF