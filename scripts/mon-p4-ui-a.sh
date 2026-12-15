mkdir -p ~/hikmah-v2/scripts
cat << 'SH_P4_EOF' > ~/hikmah-v2/scripts/mon-p4-ui-b.sh
#!/usr/bin/env bash
set -euo pipefail

V2_DIR="$HOME/hikmah-v2"
SRC_MON="$V2_DIR/src/hikmah-monitor"
[ -f "$SRC_MON/hm_ui.part1" ] || {
    echo "[ERROR] Pehle Part 3 (mon-p3-ui-a.sh) run karo!"; exit 1;
}

cat << 'UI_P2_EOF' > "$SRC_MON/hm_ui.part2"

/* ==================== TAB 2: STARTUP APPS ==================== */
static void ui_refresh_startup(MonApp *app) {
    if (!app->startup_store) return;
    hm_scan_startup(app);
    const char *q = app->search_entry ? gtk_entry_get_text(GTK_ENTRY(app->search_entry)) : "";

    gtk_list_store_clear(app->startup_store);
    for (int i = 0; i < app->startup_count; i++) {
        const StartupItem *it = &app->startups[i];
        if (q && q[0] && !strcasestr(it->name, q) && !strcasestr(it->exec_cmd, q)) continue;
        GtkTreeIter iter;
        gtk_list_store_append(app->startup_store, &iter);
        gtk_list_store_set(app->startup_store, &iter,
            SCOL_IDX,        i,
            SCOL_NAME,       it->name,
            SCOL_STATUS,     it->enabled ? "Enabled" : "Disabled",
            SCOL_SCOPE,      it->is_system ? "System" : "User",
            SCOL_CMD,        it->exec_cmd,
            SCOL_STAT_COLOR, it->enabled ? "#22c55e" : "#94a3b8",
            -1);
    }
}

static int get_selected_startup_idx(MonApp *app) {
    GtkTreeSelection *sel = gtk_tree_view_get_selection(GTK_TREE_VIEW(app->startup_tree));
    GtkTreeModel *m = NULL; GtkTreeIter it;
    if (sel && gtk_tree_selection_get_selected(sel, &m, &it)) {
        gint idx = -1;
        gtk_tree_model_get(m, &it, SCOL_IDX, &idx, -1);
        return (int)idx;
    }
    return -1;
}

static void on_startup_toggle_btn(GtkButton *b, gpointer data) {
    (void)b;
    MonApp *app = (MonApp *)data;
    int idx = get_selected_startup_idx(app);
    if (idx >= 0 && hm_toggle_startup(app, idx)) ui_refresh_startup(app);
}

static void on_startup_row_act(GtkTreeView *tv, GtkTreePath *p, GtkTreeViewColumn *c, gpointer data) {
    (void)tv; (void)p; (void)c;
    on_startup_toggle_btn(NULL, data);
}

static void on_startup_open_loc(GtkButton *b, gpointer data) {
    (void)b;
    MonApp *app = (MonApp *)data;
    int idx = get_selected_startup_idx(app);
    if (idx >= 0 && idx < app->startup_count) hm_open_file_location(app->startups[idx].desktop_path);
}

static void on_startup_add_btn(GtkButton *b, gpointer data) {
    (void)b;
    MonApp *app = (MonApp *)data;
    GtkWidget *dlg = gtk_dialog_new_with_buttons(
        "Add Startup App", GTK_WINDOW(app->win), GTK_DIALOG_MODAL,
        "Cancel", GTK_RESPONSE_CANCEL, "Add", GTK_RESPONSE_ACCEPT, NULL);
    gtk_dialog_set_default_response(GTK_DIALOG(dlg), GTK_RESPONSE_ACCEPT);
    gtk_window_set_default_size(GTK_WINDOW(dlg), 390, -1);

    GtkWidget *ca = gtk_dialog_get_content_area(GTK_DIALOG(dlg));
    GtkWidget *vb = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
    gtk_container_set_border_width(GTK_CONTAINER(vb), 16);

    GtkWidget *en_n = gtk_entry_new();
    gtk_entry_set_placeholder_text(GTK_ENTRY(en_n), "App Name (e.g. Hikmah Notes)");
    GtkWidget *en_c = gtk_entry_new();
    gtk_entry_set_placeholder_text(GTK_ENTRY(en_c), "Command (e.g. /usr/bin/hikmah-notes)");
    gtk_entry_set_activates_default(GTK_ENTRY(en_c), TRUE);

    gtk_box_pack_start(GTK_BOX(vb), gtk_label_new("Name:"), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(vb), en_n, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(vb), gtk_label_new("Command:"), FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(vb), en_c, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(ca), vb, TRUE, TRUE, 0);
    gtk_widget_show_all(ca);

    if (gtk_dialog_run(GTK_DIALOG(dlg)) == GTK_RESPONSE_ACCEPT) {
        if (hm_add_startup_app(app, gtk_entry_get_text(GTK_ENTRY(en_n)), gtk_entry_get_text(GTK_ENTRY(en_c))))
            ui_refresh_startup(app);
    }
    gtk_widget_destroy(dlg);
}

static void on_startup_refresh_btn(GtkButton *b, gpointer data) { (void)b; ui_refresh_startup((MonApp *)data); }

static GtkWidget *build_startup_page(MonApp *app) {
    GtkWidget *vb = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);

    GtkWidget *bar = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    gtk_style_context_add_class(gtk_widget_get_style_context(bar), "hm-subbar");

    GtkWidget *b_tog = gtk_button_new_with_label("Enable / Disable");
    GtkWidget *b_add = gtk_button_new_with_label("+ Add Startup App");
    GtkWidget *b_loc = gtk_button_new_with_label("Open File Location");
    GtkWidget *b_ref = gtk_button_new_with_label("Refresh");
    GtkWidget *btns[4] = { b_tog, b_add, b_loc, b_ref };
    GCallback cbs[4]   = { G_CALLBACK(on_startup_toggle_btn), G_CALLBACK(on_startup_add_btn),
                           G_CALLBACK(on_startup_open_loc),   G_CALLBACK(on_startup_refresh_btn) };
    for (int i = 0; i < 4; i++) {
        gtk_widget_set_can_focus(btns[i], FALSE);
        gtk_style_context_add_class(gtk_widget_get_style_context(btns[i]), "hm-pill-btn");
        g_signal_connect(btns[i], "clicked", cbs[i], app);
        gtk_box_pack_start(GTK_BOX(bar), btns[i], FALSE, FALSE, 0);
    }

    GtkWidget *sc = gtk_scrolled_window_new(NULL, NULL);
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(sc), GTK_POLICY_AUTOMATIC, GTK_POLICY_AUTOMATIC);

    app->startup_store = gtk_list_store_new(SCOL_N, G_TYPE_INT, G_TYPE_STRING, G_TYPE_STRING, G_TYPE_STRING, G_TYPE_STRING, G_TYPE_STRING);
    app->startup_tree  = gtk_tree_view_new_with_model(GTK_TREE_MODEL(app->startup_store));
    gtk_tree_view_set_grid_lines(GTK_TREE_VIEW(app->startup_tree), GTK_TREE_VIEW_GRID_LINES_HORIZONTAL);
    g_signal_connect(app->startup_tree, "row-activated", G_CALLBACK(on_startup_row_act), app);

    struct { const char *t; int col; int fg_col; int w; bool exp; } scols[4] = {
        { "App Name", SCOL_NAME,   -1,              210, false },
        { "Status",   SCOL_STATUS, SCOL_STAT_COLOR,  95, false },
        { "Scope",    SCOL_SCOPE,  -1,               80, false },
        { "Command",  SCOL_CMD,    -1,              240, true  }
    };
    for (int i = 0; i < 4; i++) {
        GtkCellRenderer *r = gtk_cell_renderer_text_new();
        g_object_set(r, "xpad", 8, "ypad", 6, "ellipsize", PANGO_ELLIPSIZE_END, NULL);
        GtkTreeViewColumn *c = gtk_tree_view_column_new();
        gtk_tree_view_column_set_title(c, scols[i].t);
        gtk_tree_view_column_pack_start(c, r, TRUE);
        gtk_tree_view_column_add_attribute(c, r, "text", scols[i].col);
        if (scols[i].fg_col >= 0) gtk_tree_view_column_add_attribute(c, r, "foreground", scols[i].fg_col);
        gtk_tree_view_column_set_min_width(c, scols[i].w);
        gtk_tree_view_column_set_resizable(c, TRUE);
        gtk_tree_view_column_set_expand(c, scols[i].exp);
        gtk_tree_view_append_column(GTK_TREE_VIEW(app->startup_tree), c);
    }

    gtk_container_add(GTK_CONTAINER(sc), app->startup_tree);
    gtk_box_pack_start(GTK_BOX(vb), bar, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(vb), sc,  TRUE,  TRUE,  0);
    return vb;
}

/* ==================== TAB 3: DETAILS (FLAT POWER-USER TABLE) ==================== */
static void ui_refresh_details(MonApp *app) {
    if (!app->detail_store) return;
    int keep_pid = get_selected_pid(app);
    const char *q = app->search_entry ? gtk_entry_get_text(GTK_ENTRY(app->search_entry)) : "";

    SortItem arr[HM_MAX_PROCS];
    int shown = 0;
    for (int i = 0; i < app->proc_count; i++) {
        const ProcEntry *p = &app->procs[i];
        if (q && q[0]) {
            char pbuf[24]; snprintf(pbuf, sizeof(pbuf), "%d", p->pid);
            if (!strcasestr(p->name, q) && !strcasestr(p->cmdline, q) && !strcasestr(p->user, q) && !strstr(pbuf, q))
                continue;
        }
        arr[shown].p    = p;
        arr[shown].col  = app->det_sort_col;
        arr[shown].desc = app->det_sort_desc;
        shown++;
    }
    if (shown > 1) qsort(arr, (size_t)shown, sizeof(SortItem), cmp_proc_items);

    GtkTreeSelection *sel = gtk_tree_view_get_selection(GTK_TREE_VIEW(app->detail_tree));
    gtk_list_store_clear(app->detail_store);
    GtkTreeIter sel_it; bool found = false;

    for (int i = 0; i < shown; i++) {
        const ProcEntry *p = arr[i].p;
        char cs[24], ms[32];
        snprintf(cs, sizeof(cs), "%.1f%%", p->cpu_pct);
        snprintf(ms, sizeof(ms), "%.1f MB", p->mem_mb);
        GtkTreeIter it;
        gtk_list_store_append(app->detail_store, &it);
        gtk_list_store_set(app->detail_store, &it,
            DCOL_PID,     p->pid,
            DCOL_NAME,    p->name,
            DCOL_STATUS,  p->state_str,
            DCOL_USER,    p->user,
            DCOL_CPU_STR, cs,
            DCOL_MEM_STR, ms,
            DCOL_THREADS, p->threads,
            DCOL_NICE,    p->nice_val,
            DCOL_CMD,     p->cmdline,
            -1);
        if (p->pid == keep_pid) { sel_it = it; found = true; }
    }
    if (found) gtk_tree_selection_select_iter(sel, &sel_it);
    ui_sync_end_task_btn(app);
}

static void on_det_col_clicked(GtkTreeViewColumn *col, gpointer data) {
    MonApp *app = (MonApp *)data;
    int cid = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(col), "sort-id"));
    if (app->det_sort_col == cid) app->det_sort_desc = !app->det_sort_desc;
    else { app->det_sort_col = cid; app->det_sort_desc = (cid == 3 || cid == 4 || cid == 7); }
    ui_refresh_details(app);
}

static GtkWidget *build_details_page(MonApp *app) {
    app->det_sort_col  = 1;
    app->det_sort_desc = false;

    GtkWidget *sc = gtk_scrolled_window_new(NULL, NULL);
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(sc), GTK_POLICY_AUTOMATIC, GTK_POLICY_AUTOMATIC);

    app->detail_store = gtk_list_store_new(DCOL_N,
        G_TYPE_INT, G_TYPE_STRING, G_TYPE_STRING, G_TYPE_STRING,
        G_TYPE_STRING, G_TYPE_STRING, G_TYPE_INT, G_TYPE_INT, G_TYPE_STRING);

    app->detail_tree = gtk_tree_view_new_with_model(GTK_TREE_MODEL(app->detail_store));
    gtk_tree_view_set_headers_clickable(GTK_TREE_VIEW(app->detail_tree), TRUE);
    gtk_tree_view_set_grid_lines(GTK_TREE_VIEW(app->detail_tree), GTK_TREE_VIEW_GRID_LINES_HORIZONTAL);
    g_signal_connect(app->detail_tree, "button-press-event", G_CALLBACK(on_proc_tree_button), app);
    g_signal_connect(gtk_tree_view_get_selection(GTK_TREE_VIEW(app->detail_tree)), "changed", G_CALLBACK(on_tree_sel_changed), app);

    struct { const char *t; int col; int sid; int w; float xa; bool exp; } dcols[9] = {
        { "Name",    DCOL_NAME,    0, 145, 0.0f, false },
        { "PID",     DCOL_PID,     1,  64, 1.0f, false },
        { "Status",  DCOL_STATUS,  2,  82, 0.0f, false },
        { "User",    DCOL_USER,    6,  76, 0.0f, false },
        { "CPU",     DCOL_CPU_STR, 3,  68, 1.0f, false },
        { "Memory",  DCOL_MEM_STR, 4,  84, 1.0f, false },
        { "Threads", DCOL_THREADS, 7,  68, 1.0f, false },
        { "Nice",    DCOL_NICE,    8,  54, 1.0f, false },
        { "Command", DCOL_CMD,     0, 220, 0.0f, true  }
    };
    for (int i = 0; i < 9; i++) {
        GtkCellRenderer *r = gtk_cell_renderer_text_new();
        g_object_set(r, "xalign", dcols[i].xa, "xpad", 7, "ypad", 4, "ellipsize", PANGO_ELLIPSIZE_END, NULL);
        GtkTreeViewColumn *c = gtk_tree_view_column_new();
        gtk_tree_view_column_set_title(c, dcols[i].t);
        gtk_tree_view_column_pack_start(c, r, TRUE);
        gtk_tree_view_column_add_attribute(c, r, "text", dcols[i].col);
        gtk_tree_view_column_set_min_width(c, dcols[i].w);
        gtk_tree_view_column_set_resizable(c, TRUE);
        gtk_tree_view_column_set_expand(c, dcols[i].exp);
        gtk_tree_view_column_set_clickable(c, TRUE);
        g_object_set_data(G_OBJECT(c), "sort-id", GINT_TO_POINTER(dcols[i].sid));
        g_signal_connect(c, "clicked", G_CALLBACK(on_det_col_clicked), app);
        gtk_tree_view_append_column(GTK_TREE_VIEW(app->detail_tree), c);
    }

    gtk_container_add(GTK_CONTAINER(sc), app->detail_tree);
    return sc;
}

/* ==================== TAB 4: SYSTEMD SERVICES ==================== */
static void ui_refresh_services(MonApp *app) {
    if (!app->svc_store) return;
    hm_scan_services(app);
    const char *q = app->search_entry ? gtk_entry_get_text(GTK_ENTRY(app->search_entry)) : "";

    gtk_list_store_clear(app->svc_store);
    for (int i = 0; i < app->service_count; i++) {
        const ServiceItem *sv = &app->services[i];
        if (q && q[0] && !strcasestr(sv->name, q) && !strcasestr(sv->desc, q) && !strcasestr(sv->active_state, q))
            continue;
        const char *col = (strcmp(sv->active_state, "active") == 0) ? "#22c55e"
                        : (strcmp(sv->active_state, "failed") == 0 ? "#ef4444" : "#94a3b8");
        GtkTreeIter it;
        gtk_list_store_append(app->svc_store, &it);
        gtk_list_store_set(app->svc_store, &it,
            VCOL_NAME,  sv->name,
            VCOL_STATE, sv->active_state,
            VCOL_SUB,   sv->sub_state,
            VCOL_DESC,  sv->desc,
            VCOL_COLOR, col,
            -1);
    }
}

static bool get_selected_service(MonApp *app, char *out, size_t n) {
    out[0] = '\0';
    GtkTreeSelection *sel = gtk_tree_view_get_selection(GTK_TREE_VIEW(app->svc_tree));
    GtkTreeModel *m = NULL; GtkTreeIter it;
    if (sel && gtk_tree_selection_get_selected(sel, &m, &it)) {
        gchar *s = NULL;
        gtk_tree_model_get(m, &it, VCOL_NAME, &s, -1);
        if (s) { snprintf(out, n, "%s", s); g_free(s); return true; }
    }
    return false;
}

static void on_svc_action_btn(GtkButton *b, gpointer data) {
    MonApp *app = (MonApp *)data;
    const char *act = (const char *)g_object_get_data(G_OBJECT(b), "svc-act");
    char unit[160];
    if (act && get_selected_service(app, unit, sizeof(unit))) {
        hm_control_service(unit, act);
    }
}
static void on_svc_refresh_btn(GtkButton *b, gpointer data) { (void)b; ui_refresh_services((MonApp *)data); }

static GtkWidget *build_services_page(MonApp *app) {
    GtkWidget *vb = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);

    GtkWidget *bar = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    gtk_style_context_add_class(gtk_widget_get_style_context(bar), "hm-subbar");

    const char *lbls[3] = { "Start", "Stop", "Restart" };
    const char *acts[3] = { "start", "stop", "restart" };
    for (int i = 0; i < 3; i++) {
        GtkWidget *bt = gtk_button_new_with_label(lbls[i]);
        gtk_widget_set_can_focus(bt, FALSE);
        gtk_style_context_add_class(gtk_widget_get_style_context(bt), (i == 1) ? "hm-danger-btn" : "hm-pill-btn");
        g_object_set_data(G_OBJECT(bt), "svc-act", (gpointer)acts[i]);
        g_signal_connect(bt, "clicked", G_CALLBACK(on_svc_action_btn), app);
        gtk_box_pack_start(GTK_BOX(bar), bt, FALSE, FALSE, 0);
    }
    GtkWidget *bref = gtk_button_new_with_label("Refresh");
    gtk_widget_set_can_focus(bref, FALSE);
    gtk_style_context_add_class(gtk_widget_get_style_context(bref), "hm-pill-btn");
    g_signal_connect(bref, "clicked", G_CALLBACK(on_svc_refresh_btn), app);
    gtk_box_pack_end(GTK_BOX(bar), bref, FALSE, FALSE, 0);

    GtkWidget *sc = gtk_scrolled_window_new(NULL, NULL);
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(sc), GTK_POLICY_AUTOMATIC, GTK_POLICY_AUTOMATIC);

    app->svc_store = gtk_list_store_new(VCOL_N, G_TYPE_STRING, G_TYPE_STRING, G_TYPE_STRING, G_TYPE_STRING, G_TYPE_STRING);
    app->svc_tree  = gtk_tree_view_new_with_model(GTK_TREE_MODEL(app->svc_store));
    gtk_tree_view_set_grid_lines(GTK_TREE_VIEW(app->svc_tree), GTK_TREE_VIEW_GRID_LINES_HORIZONTAL);

    struct { const char *t; int col; int fg_col; int w; bool exp; } vcols[4] = {
        { "Service",     VCOL_NAME,  -1,         220, false },
        { "Status",      VCOL_STATE, VCOL_COLOR,  86, false },
        { "Sub-State",   VCOL_SUB,   -1,          86, false },
        { "Description", VCOL_DESC,  -1,         260, true  }
    };
    for (int i = 0; i < 4; i++) {
        GtkCellRenderer *r = gtk_cell_renderer_text_new();
        g_object_set(r, "xpad", 8, "ypad", 5, "ellipsize", PANGO_ELLIPSIZE_END, NULL);
        GtkTreeViewColumn *c = gtk_tree_view_column_new();
        gtk_tree_view_column_set_title(c, vcols[i].t);
        gtk_tree_view_column_pack_start(c, r, TRUE);
        gtk_tree_view_column_add_attribute(c, r, "text", vcols[i].col);
        if (vcols[i].fg_col >= 0) gtk_tree_view_column_add_attribute(c, r, "foreground", vcols[i].fg_col);
        gtk_tree_view_column_set_min_width(c, vcols[i].w);
        gtk_tree_view_column_set_resizable(c, TRUE);
        gtk_tree_view_column_set_expand(c, vcols[i].exp);
        gtk_tree_view_append_column(GTK_TREE_VIEW(app->svc_tree), c);
    }

    gtk_container_add(GTK_CONTAINER(sc), app->svc_tree);
    gtk_box_pack_start(GTK_BOX(vb), bar, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(vb), sc,  TRUE,  TRUE,  0);
    return vb;
}
UI_P2_EOF

echo "=================================================================="
echo "  TASK MANAGER v1.0.0 PART 4/5 SAVED! (hm_ui.part2 — Startup, Details, Services)"
echo "=================================================================="
SH_P4_EOF