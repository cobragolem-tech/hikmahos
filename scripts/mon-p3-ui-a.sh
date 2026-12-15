#!/usr/bin/env bash
set -euo pipefail

V2_DIR="$HOME/hikmah-v2"
SRC_MON="$V2_DIR/src/hikmah-monitor"
[ -f "$SRC_MON/hm_sys.c" ] && [ -f "$SRC_MON/hm_perf.c" ] || {
    echo "[ERROR] Pehle Part 1 (mon-p1-core.sh) aur Part 2 (mon-p2-graphs.sh) run karo!"; exit 1;
}

cat << 'UI_P1_EOF' > "$SRC_MON/hm_ui.part1"
#include "hikmah-monitor.h"

#define SIDEBAR_W 228

/* Process TreeView columns */
enum {
    PCOL_PID = 0,
    PCOL_NAME,
    PCOL_STATUS,
    PCOL_CPU_STR,
    PCOL_MEM_STR,
    PCOL_DISK_STR,
    PCOL_USER,
    PCOL_CPU_BG,
    PCOL_MEM_BG,
    PCOL_CPU_VAL,
    PCOL_MEM_VAL,
    PCOL_DISK_VAL,
    PCOL_N
};

/* Startup TreeView columns */
enum {
    SCOL_IDX = 0,
    SCOL_NAME,
    SCOL_STATUS,
    SCOL_SCOPE,
    SCOL_CMD,
    SCOL_STAT_COLOR,
    SCOL_N
};

/* Details TreeView columns */
enum {
    DCOL_PID = 0,
    DCOL_NAME,
    DCOL_STATUS,
    DCOL_USER,
    DCOL_CPU_STR,
    DCOL_MEM_STR,
    DCOL_THREADS,
    DCOL_NICE,
    DCOL_CMD,
    DCOL_N
};

/* Services TreeView columns */
enum {
    VCOL_NAME = 0,
    VCOL_STATE,
    VCOL_SUB,
    VCOL_DESC,
    VCOL_COLOR,
    VCOL_N
};

static void ui_apply_css(MonApp *app);
static void ui_set_drawer_open(MonApp *app, bool open);
static void ui_switch_tab(MonApp *app, MonTab tab);
static void ui_refresh_processes(MonApp *app);
static void ui_refresh_details(MonApp *app);
static void ui_refresh_startup(MonApp *app);
static void ui_refresh_services(MonApp *app);
static void ui_update_footer(MonApp *app);
static void ui_restart_timer(MonApp *app);

static void on_sigusr1(int sig) { (void)sig; g_hm_reload_sys = 1; }

/* ==================== CSS (WINDOWS 11 DARK/LIGHT SYNC) ==================== */
static void ui_apply_css(MonApp *app) {
    bool dk = app->sys_dark;
    const char *bg       = dk ? "#121316" : "#f3f5f9";
    const char *panel    = dk ? "#1a1c22" : "#ffffff";
    const char *card     = dk ? "#20232b" : "#ffffff";
    const char *card_hv  = dk ? "#2a2e39" : "#eaeef5";
    const char *fg       = dk ? "#f3f4f6" : "#15171c";
    const char *sub      = dk ? "#989eab" : "#626875";
    const char *bdr      = dk ? "#2e3340" : "#d6dbe5";
    const char *row_alt  = dk ? "#171920" : "#f8f9fc";
    const char *menu_bg  = dk ? "#23262f" : "#ffffff";
    const char *accent   = app->accent_hex[0] ? app->accent_hex : HM_DEFAULT_ACCENT;

    gchar *css = g_strdup_printf(
        "#hm-win { background-color: %s; color: %s; }\n"
        ".hm-sidebar { background-color: %s; border-right: 1px solid %s; padding: 14px 10px; }\n"
        ".hm-scrim { background-color: rgba(0,0,0,0.48); }\n"
        ".hm-hdr-bar { min-height: 58px; padding: 0 14px; border-bottom: 1px solid %s; }\n"
        ".hm-title { font-size: 17.5px; font-weight: 700; color: %s; }\n"
        ".hm-big-title { font-size: 22px; font-weight: 700; color: %s; }\n"
        ".hm-card-title { font-size: 13.5px; font-weight: 700; color: %s; }\n"
        ".hm-sub { font-size: 11.5px; color: %s; }\n"
        ".hm-stat-val { font-size: 14.5px; font-weight: 700; color: %s; }\n"
        ".hm-stat-box { background-color: %s; border: 1px solid %s; border-radius: 10px; padding: 8px 10px; }\n"
        "button.hm-nav-btn { background-color: transparent; background-image: none; color: %s; border: none; border-radius: 10px; padding: 9px 12px; font-size: 13px; font-weight: 600; }\n"
        "button.hm-nav-btn:hover { background-color: %s; }\n"
        "button.hm-nav-active { background-color: %s; color: #ffffff; }\n"
        "button.hm-nav-active:hover { background-color: %s; color: #ffffff; }\n"
        "button.hm-icon-btn { background-color: transparent; background-image: none; color: %s; border: none; border-radius: 999px; min-width: 34px; min-height: 34px; padding: 0; font-size: 18px; font-weight: 800; }\n"
        "button.hm-icon-btn:hover { background-color: rgba(128,128,128,0.22); }\n"
        "button.hm-pill-btn { background-color: %s; background-image: none; color: %s; border: 1px solid %s; border-radius: 999px; min-height: 30px; padding: 0 13px; font-size: 12px; font-weight: 600; }\n"
        "button.hm-pill-btn:hover { background-color: %s; color: #ffffff; border-color: %s; }\n"
        "button.hm-pill-btn:disabled { opacity: 0.40; }\n"
        "button.hm-pill-active { background-color: %s; background-image: none; color: #ffffff; border: 1px solid %s; }\n"
        "button.hm-danger-btn { background-color: rgba(229,57,53,0.16); background-image: none; color: #ff5c63; border: 1px solid rgba(229,57,53,0.45); border-radius: 999px; min-height: 30px; padding: 0 13px; font-size: 12px; font-weight: 700; }\n"
        "button.hm-danger-btn:hover { background-color: #e53935; color: #ffffff; }\n"
        "button.hm-danger-btn:disabled { opacity: 0.35; }\n"
        "button.hm-perf-card { background-color: %s; background-image: none; border: 1.5px solid %s; border-radius: 10px; padding: 8px; }\n"
        "button.hm-perf-card:hover { background-color: %s; }\n"
        "button.hm-perf-active { border: 2px solid %s; background-color: %s; }\n"
        ".hm-search { background-color: %s; color: %s; border: 1px solid %s; border-radius: 999px; min-height: 30px; padding: 0 12px; }\n"
        ".hm-subbar { background-color: %s; border-bottom: 1px solid %s; padding: 7px 12px; }\n"
        ".hm-footer { background-color: %s; border-top: 1px solid %s; padding: 5px 14px; }\n"
        "treeview.view { background-color: %s; color: %s; font-size: 12.5px; }\n"
        "treeview.view:selected { background-color: %s; color: #ffffff; }\n"
        "treeview.view header button { background-color: %s; background-image: none; color: %s; border: none; border-bottom: 1px solid %s; border-right: 1px solid rgba(128,128,128,0.12); padding: 6px 8px; font-size: 12px; font-weight: 700; }\n"
        "treeview.view header button:hover { background-color: %s; }\n"
        "scrollbar { background-color: transparent; border: none; }\n"
        "scrollbar trough { background-color: transparent; border: none; min-width: 8px; min-height: 8px; }\n"
        "scrollbar slider { background-color: rgba(140,148,165,0.30); border-radius: 999px; min-width: 6px; min-height: 36px; margin: 2px; border: none; }\n"
        "scrollbar slider:hover { background-color: rgba(140,148,165,0.55); }\n"
        "menu { background-color: %s; color: %s; border: 1px solid %s; border-radius: 8px; padding: 6px 0; min-width: 195px; }\n"
        "menu > menuitem { padding: 7px 16px; color: %s; font-size: 12.5px; }\n"
        "menu > menuitem:hover { background-color: %s; color: #ffffff; }\n"
        "menu > separator { background-color: %s; min-height: 1px; margin: 4px 0; }\n"
        "#hm-win button:focus, #hm-win entry:focus { outline: none; }\n",
        bg, fg,
        panel, bdr,
        bdr,
        fg, fg, fg, sub, fg,
        card, bdr,
        fg, card_hv, accent, accent,
        fg,
        card, fg, bdr, accent, accent,
        accent, accent,
        card, bdr, card_hv, accent, card_hv,
        card, fg, bdr,
        panel, bdr,
        panel, bdr,
        row_alt, fg, accent,
        panel, sub, bdr, card_hv,
        menu_bg, fg, bdr, fg, accent, bdr
    );

    if (!app->css_prov) {
        app->css_prov = gtk_css_provider_new();
        GdkScreen *scr = gdk_screen_get_default();
        if (scr) gtk_style_context_add_provider_for_screen(scr, GTK_STYLE_PROVIDER(app->css_prov), GTK_STYLE_PROVIDER_PRIORITY_USER + 10);
    }
    gtk_css_provider_load_from_data(app->css_prov, css, -1, NULL);
    g_free(css);
}

/* ==================== PROCESS HELPERS & SORTING ==================== */
static const ProcEntry *find_proc_by_pid(const MonApp *app, int pid) {
    for (int i = 0; i < app->proc_count; i++) {
        if (app->procs[i].pid == pid) return &app->procs[i];
    }
    return NULL;
}

static int get_selected_pid(MonApp *app) {
    GtkWidget *tv = (app->active_nav == NAV_DETAILS) ? app->detail_tree : app->proc_tree;
    if (!tv) return -1;
    GtkTreeSelection *sel = gtk_tree_view_get_selection(GTK_TREE_VIEW(tv));
    GtkTreeModel *model = NULL;
    GtkTreeIter iter;
    if (sel && gtk_tree_selection_get_selected(sel, &model, &iter)) {
        gint pid = -1;
        gtk_tree_model_get(model, &iter, 0, &pid, -1);
        return (int)pid;
    }
    return -1;
}

static void ui_sync_end_task_btn(MonApp *app) {
    bool on_proc_tab = (app->active_nav == NAV_PROCESSES || app->active_nav == NAV_DETAILS);
    if (!on_proc_tab) {
        gtk_widget_hide(app->btn_end_task);
        return;
    }
    gtk_widget_show(app->btn_end_task);
    int pid = get_selected_pid(app);
    app->selected_pid = pid;
    gtk_widget_set_sensitive(app->btn_end_task, pid > 1);
}

static const char *heatmap_bg_cpu(double pct, bool dark) {
    if (pct >= 45.0) return dark ? "#5c251c" : "#ffc9bd";
    if (pct >= 18.0) return dark ? "#4a3316" : "#ffe0b2";
    if (pct >= 5.0)  return dark ? "#332917" : "#fff2cc";
    return NULL;
}

static const char *heatmap_bg_mem(double mb, double tot_gb, bool dark) {
    double pct = (tot_gb > 0.1) ? (mb / (tot_gb * 1024.0) * 100.0) : 0.0;
    if (pct >= 15.0 || mb >= 800.0) return dark ? "#5c251c" : "#ffc9bd";
    if (pct >= 6.0  || mb >= 300.0) return dark ? "#4a3316" : "#ffe0b2";
    if (pct >= 2.0  || mb >= 120.0) return dark ? "#332917" : "#fff2cc";
    return NULL;
}

typedef struct {
    const ProcEntry *p;
    int col;
    bool desc;
} SortItem;

static int cmp_proc_items(const void *a, const void *b) {
    const SortItem *sa = (const SortItem *)a;
    const SortItem *sb = (const SortItem *)b;
    const ProcEntry *pa = sa->p, *pb = sb->p;
    int r = 0;
    switch (sa->col) {
        case 0: r = strcasecmp(pa->name, pb->name); break;
        case 1: r = (pa->pid > pb->pid) - (pa->pid < pb->pid); break;
        case 2: r = strcasecmp(pa->state_str, pb->state_str); break;
        case 3: r = (pa->cpu_pct > pb->cpu_pct) - (pa->cpu_pct < pb->cpu_pct); break;
        case 4: r = (pa->mem_mb > pb->mem_mb) - (pa->mem_mb < pb->mem_mb); break;
        case 5: r = (pa->disk_kbps > pb->disk_kbps) - (pa->disk_kbps < pb->disk_kbps); break;
        case 6: r = strcasecmp(pa->user, pb->user); break;
        case 7: r = (pa->threads > pb->threads) - (pa->threads < pb->threads); break;
        case 8: r = (pa->nice_val > pb->nice_val) - (pa->nice_val < pb->nice_val); break;
        default: r = (pa->cpu_pct > pb->cpu_pct) - (pa->cpu_pct < pb->cpu_pct); break;
    }
    if (r == 0) r = (pa->mem_mb > pb->mem_mb) - (pa->mem_mb < pb->mem_mb);
    if (r == 0) r = (pa->pid > pb->pid) - (pa->pid < pb->pid);
    return sa->desc ? -r : r;
}

/* ==================== RUN NEW TASK & PROCESS ACTIONS ==================== */
static void on_run_new_task(GtkButton *b, gpointer data) {
    (void)b;
    MonApp *app = (MonApp *)data;
    GtkWidget *dlg = gtk_dialog_new_with_buttons(
        "Create New Task", GTK_WINDOW(app->win), GTK_DIALOG_MODAL,
        "Cancel", GTK_RESPONSE_CANCEL, "Run", GTK_RESPONSE_ACCEPT, NULL);
    gtk_dialog_set_default_response(GTK_DIALOG(dlg), GTK_RESPONSE_ACCEPT);
    gtk_window_set_default_size(GTK_WINDOW(dlg), 400, -1);

    GtkWidget *ca = gtk_dialog_get_content_area(GTK_DIALOG(dlg));
    GtkWidget *vb = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
    gtk_container_set_border_width(GTK_CONTAINER(vb), 16);

    GtkWidget *lbl = gtk_label_new("Type the name of a program or command, and Hikmah OS will open it:");
    gtk_label_set_xalign(GTK_LABEL(lbl), 0.0f);
    gtk_label_set_line_wrap(GTK_LABEL(lbl), TRUE);

    GtkWidget *en = gtk_entry_new();
    gtk_entry_set_placeholder_text(GTK_ENTRY(en), "e.g., thunar, markaz, gallery, notes, xterm");
    gtk_entry_set_activates_default(GTK_ENTRY(en), TRUE);

    gtk_box_pack_start(GTK_BOX(vb), lbl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(vb), en,  FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(ca), vb,  TRUE,  TRUE,  0);
    gtk_widget_show_all(ca);
    gtk_widget_grab_focus(en);

    if (gtk_dialog_run(GTK_DIALOG(dlg)) == GTK_RESPONSE_ACCEPT) {
        const char *cmd = gtk_entry_get_text(GTK_ENTRY(en));
        if (cmd && cmd[0]) {
            gchar *argv[] = { (gchar *)"/bin/sh", (gchar *)"-c", (gchar *)cmd, NULL };
            g_spawn_async(NULL, argv, NULL, G_SPAWN_SEARCH_PATH, NULL, NULL, NULL, NULL);
        }
    }
    gtk_widget_destroy(dlg);
}

static void do_end_process(MonApp *app, int pid, int sig) {
    if (pid <= 1) return;
    if (pid == (int)getpid()) { gtk_main_quit(); return; }
    if (!hm_proc_signal(pid, sig)) {
        GtkWidget *er = gtk_message_dialog_new(GTK_WINDOW(app->win), GTK_DIALOG_MODAL,
            GTK_MESSAGE_ERROR, GTK_BUTTONS_OK,
            "Could not stop PID %d (%s).\nSystem/root processes require elevated privileges.",
            pid, strerror(errno));
        gtk_dialog_run(GTK_DIALOG(er));
        gtk_widget_destroy(er);
    } else {
        hm_sample_procs(app);
        ui_refresh_processes(app);
        ui_refresh_details(app);
    }
}

static void on_end_task_btn(GtkButton *b, gpointer data) {
    (void)b;
    MonApp *app = (MonApp *)data;
    int pid = get_selected_pid(app);
    if (pid > 1) do_end_process(app, pid, SIGTERM);
}

static void show_proc_properties(MonApp *app, int pid) {
    const ProcEntry *pe = find_proc_by_pid(app, pid);
    if (!pe) return;
    char body[1600];
    snprintf(body, sizeof(body),
        "Process Name:  %s\n"
        "PID:  %d   |   Parent PID:  %d\n"
        "User:  %s   |   Status:  %s\n"
        "CPU Usage:  %.1f%%   |   Memory (RSS):  %.2f MB\n"
        "Threads:  %d   |   Priority (Nice):  %d\n"
        "Executable:  %s\n"
        "Command Line:\n%s",
        pe->name, pe->pid, pe->ppid,
        pe->user, pe->state_str,
        pe->cpu_pct, pe->mem_mb,
        pe->threads, pe->nice_val,
        pe->exe_path[0] ? pe->exe_path : "(kernel / unavailable)",
        pe->cmdline);

    GtkWidget *dlg = gtk_dialog_new_with_buttons(
        "Process Properties", GTK_WINDOW(app->win), GTK_DIALOG_MODAL,
        "Close", GTK_RESPONSE_CLOSE, NULL);
    gtk_window_set_default_size(GTK_WINDOW(dlg), 480, -1);
    GtkWidget *ca = gtk_dialog_get_content_area(GTK_DIALOG(dlg));
    GtkWidget *lbl = gtk_label_new(body);
    gtk_label_set_selectable(GTK_LABEL(lbl), TRUE);
    gtk_label_set_xalign(GTK_LABEL(lbl), 0.0f);
    gtk_label_set_line_wrap(GTK_LABEL(lbl), TRUE);
    gtk_container_set_border_width(GTK_CONTAINER(ca), 16);
    gtk_box_pack_start(GTK_BOX(ca), lbl, TRUE, TRUE, 0);
    gtk_widget_show_all(ca);
    gtk_dialog_run(GTK_DIALOG(dlg));
    gtk_widget_destroy(dlg);
}

/* Process Right-Click Callbacks */
static void on_pctx_term(GtkMenuItem *m, gpointer d) { int p = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(m), "pid")); do_end_process((MonApp *)d, p, SIGTERM); }
static void on_pctx_kill(GtkMenuItem *m, gpointer d) { int p = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(m), "pid")); do_end_process((MonApp *)d, p, SIGKILL); }
static void on_pctx_susp(GtkMenuItem *m, gpointer d) { int p = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(m), "pid")); do_end_process((MonApp *)d, p, SIGSTOP); }
static void on_pctx_cont(GtkMenuItem *m, gpointer d) { int p = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(m), "pid")); do_end_process((MonApp *)d, p, SIGCONT); }
static void on_pctx_nice(GtkMenuItem *m, gpointer d) {
    MonApp *app = (MonApp *)d;
    int pid = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(m), "pid"));
    int nv  = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(m), "nice"));
    if (!hm_proc_set_nice(pid, nv)) {
        GtkWidget *er = gtk_message_dialog_new(GTK_WINDOW(app->win), GTK_DIALOG_MODAL,
            GTK_MESSAGE_WARNING, GTK_BUTTONS_OK,
            "Priority change failed for PID %d (%s).\nRaising priority below 0 requires root.", pid, strerror(errno));
        gtk_dialog_run(GTK_DIALOG(er));
        gtk_widget_destroy(er);
    } else {
        hm_sample_procs(app);
        ui_refresh_details(app);
    }
}
static void on_pctx_loc(GtkMenuItem *m, gpointer d) {
    MonApp *app = (MonApp *)d;
    int pid = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(m), "pid"));
    const ProcEntry *pe = find_proc_by_pid(app, pid);
    if (pe && pe->exe_path[0]) hm_open_file_location(pe->exe_path);
}
static void on_pctx_cppid(GtkMenuItem *m, gpointer d) {
    (void)d;
    int pid = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(m), "pid"));
    char b[32]; snprintf(b, sizeof(b), "%d", pid);
    gtk_clipboard_set_text(gtk_clipboard_get(GDK_SELECTION_CLIPBOARD), b, -1);
}
static void on_pctx_cpcmd(GtkMenuItem *m, gpointer d) {
    MonApp *app = (MonApp *)d;
    int pid = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(m), "pid"));
    const ProcEntry *pe = find_proc_by_pid(app, pid);
    if (pe) gtk_clipboard_set_text(gtk_clipboard_get(GDK_SELECTION_CLIPBOARD), pe->cmdline, -1);
}
static void on_pctx_prop(GtkMenuItem *m, gpointer d) {
    int pid = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(m), "pid"));
    show_proc_properties((MonApp *)d, pid);
}

static GtkWidget *add_pmi(GtkWidget *menu, const char *lbl, int pid, GCallback cb, MonApp *app) {
    GtkWidget *mi = gtk_menu_item_new_with_label(lbl);
    g_object_set_data(G_OBJECT(mi), "pid", GINT_TO_POINTER(pid));
    g_signal_connect(mi, "activate", cb, app);
    gtk_menu_shell_append(GTK_MENU_SHELL(menu), mi);
    return mi;
}

static gboolean on_proc_tree_button(GtkWidget *tv, GdkEventButton *ev, gpointer data) {
    MonApp *app = (MonApp *)data;
    if (app->win) gtk_window_set_focus(GTK_WINDOW(app->win), NULL);
    if (ev->button != 3 || ev->type != GDK_BUTTON_PRESS) return FALSE;

    GtkTreePath *path = NULL;
    if (!gtk_tree_view_get_path_at_pos(GTK_TREE_VIEW(tv), (gint)ev->x, (gint)ev->y, &path, NULL, NULL, NULL))
        return FALSE;

    GtkTreeSelection *sel = gtk_tree_view_get_selection(GTK_TREE_VIEW(tv));
    gtk_tree_selection_select_path(sel, path);
    GtkTreeModel *model = gtk_tree_view_get_model(GTK_TREE_VIEW(tv));
    GtkTreeIter iter;
    gint pid = -1;
    if (gtk_tree_model_get_iter(model, &iter, path)) gtk_tree_model_get(model, &iter, 0, &pid, -1);
    gtk_tree_path_free(path);
    if (pid <= 1) return FALSE;

    const ProcEntry *pe = find_proc_by_pid(app, pid);
    GtkWidget *m = gtk_menu_new();
    gtk_menu_set_reserve_toggle_size(GTK_MENU(m), FALSE);

    add_pmi(m, "End task (Clean)", pid, G_CALLBACK(on_pctx_term), app);
    add_pmi(m, "Force kill (SIGKILL)", pid, G_CALLBACK(on_pctx_kill), app);
    gtk_menu_shell_append(GTK_MENU_SHELL(m), gtk_separator_menu_item_new());
    if (pe && (pe->state_ch == 'T' || pe->state_ch == 't'))
        add_pmi(m, "Resume process", pid, G_CALLBACK(on_pctx_cont), app);
    else
        add_pmi(m, "Suspend process", pid, G_CALLBACK(on_pctx_susp), app);

    GtkWidget *m_prio = gtk_menu_item_new_with_label("Set Priority");
    GtkWidget *sub = gtk_menu_new();
    gtk_menu_set_reserve_toggle_size(GTK_MENU(sub), FALSE);
    const char *plbls[5] = { "High (-10)", "Above Normal (-5)", "Normal (0)", "Below Normal (+5)", "Low (+10)" };
    const int pvals[5]   = { -10, -5, 0, 5, 10 };
    for (int i = 0; i < 5; i++) {
        GtkWidget *pi = gtk_menu_item_new_with_label(plbls[i]);
        g_object_set_data(G_OBJECT(pi), "pid",  GINT_TO_POINTER(pid));
        g_object_set_data(G_OBJECT(pi), "nice", GINT_TO_POINTER(pvals[i]));
        g_signal_connect(pi, "activate", G_CALLBACK(on_pctx_nice), app);
        gtk_menu_shell_append(GTK_MENU_SHELL(sub), pi);
    }
    gtk_menu_item_set_submenu(GTK_MENU_ITEM(m_prio), sub);
    gtk_menu_shell_append(GTK_MENU_SHELL(m), m_prio);

    gtk_menu_shell_append(GTK_MENU_SHELL(m), gtk_separator_menu_item_new());
    if (pe && pe->exe_path[0]) add_pmi(m, "Open file location", pid, G_CALLBACK(on_pctx_loc), app);
    add_pmi(m, "Copy PID",          pid, G_CALLBACK(on_pctx_cppid), app);
    add_pmi(m, "Copy Command Line", pid, G_CALLBACK(on_pctx_cpcmd), app);
    gtk_menu_shell_append(GTK_MENU_SHELL(m), gtk_separator_menu_item_new());
    add_pmi(m, "Properties...",     pid, G_CALLBACK(on_pctx_prop), app);

    gtk_widget_show_all(m);
    gtk_menu_popup_at_pointer(GTK_MENU(m), (GdkEvent *)ev);
    return TRUE;
}

static void on_tree_sel_changed(GtkTreeSelection *sel, gpointer data) {
    (void)sel;
    ui_sync_end_task_btn((MonApp *)data);
}

/* ==================== TAB 0: PROCESSES REFRESH & BUILD ==================== */
static void ui_refresh_processes(MonApp *app) {
    if (!app->proc_store) return;
    int keep_pid = get_selected_pid(app);
    if (keep_pid <= 0) keep_pid = app->selected_pid;

    const char *q = app->search_entry ? gtk_entry_get_text(GTK_ENTRY(app->search_entry)) : "";

    int cnt_all = 0, cnt_apps = 0, cnt_bg = 0, cnt_sys = 0;
    SortItem arr[HM_MAX_PROCS];
    int shown = 0;

    for (int i = 0; i < app->proc_count; i++) {
        const ProcEntry *p = &app->procs[i];
        cnt_all++;
        if (p->is_gui_app) cnt_apps++;
        else if (p->is_system) cnt_sys++;
        else cnt_bg++;

        if (app->proc_filter_cat == 1 && !p->is_gui_app) continue;
        if (app->proc_filter_cat == 2 && (p->is_gui_app || p->is_system)) continue;
        if (app->proc_filter_cat == 3 && !p->is_system) continue;

        if (q && q[0]) {
            char pbuf[24]; snprintf(pbuf, sizeof(pbuf), "%d", p->pid);
            if (!strcasestr(p->name, q) && !strcasestr(p->cmdline, q) &&
                !strcasestr(p->user, q) && !strstr(pbuf, q))
                continue;
        }
        arr[shown].p    = p;
        arr[shown].col  = app->proc_sort_col;
        arr[shown].desc = app->proc_sort_desc;
        shown++;
    }

    char lb[48];
    snprintf(lb, sizeof(lb), "All (%d)", cnt_all);        gtk_button_set_label(GTK_BUTTON(app->proc_cat_btns[0]), lb);
    snprintf(lb, sizeof(lb), "Apps (%d)", cnt_apps);      gtk_button_set_label(GTK_BUTTON(app->proc_cat_btns[1]), lb);
    snprintf(lb, sizeof(lb), "Background (%d)", cnt_bg);  gtk_button_set_label(GTK_BUTTON(app->proc_cat_btns[2]), lb);
    snprintf(lb, sizeof(lb), "System (%d)", cnt_sys);     gtk_button_set_label(GTK_BUTTON(app->proc_cat_btns[3]), lb);

    if (shown > 1) qsort(arr, (size_t)shown, sizeof(SortItem), cmp_proc_items);

    GtkTreeSelection *sel = gtk_tree_view_get_selection(GTK_TREE_VIEW(app->proc_tree));
    gtk_list_store_clear(app->proc_store);

    GtkTreeIter sel_iter;
    bool found_sel = false;

    for (int i = 0; i < shown; i++) {
        const ProcEntry *p = arr[i].p;
        char cs[24], ms[32], ds[32];
        snprintf(cs, sizeof(cs), "%.1f%%", p->cpu_pct);
        if (p->mem_mb >= 1024.0) snprintf(ms, sizeof(ms), "%.2f GB", p->mem_mb / 1024.0);
        else                     snprintf(ms, sizeof(ms), "%.1f MB", p->mem_mb);
        hm_fmt_speed_kbps(p->disk_kbps, ds, sizeof(ds));

        const char *cbg = heatmap_bg_cpu(p->cpu_pct, app->sys_dark);
        const char *mbg = heatmap_bg_mem(p->mem_mb, app->perf.mem_total_gb, app->sys_dark);

        GtkTreeIter it;
        gtk_list_store_append(app->proc_store, &it);
        gtk_list_store_set(app->proc_store, &it,
            PCOL_PID,      p->pid,
            PCOL_NAME,     p->name,
            PCOL_STATUS,   p->state_str,
            PCOL_CPU_STR,  cs,
            PCOL_MEM_STR,  ms,
            PCOL_DISK_STR, ds,
            PCOL_USER,     p->user,
            PCOL_CPU_BG,   cbg,
            PCOL_MEM_BG,   mbg,
            PCOL_CPU_VAL,  p->cpu_pct,
            PCOL_MEM_VAL,  p->mem_mb,
            PCOL_DISK_VAL, p->disk_kbps,
            -1);
        if (p->pid == keep_pid) { sel_iter = it; found_sel = true; }
    }

    if (found_sel) gtk_tree_selection_select_iter(sel, &sel_iter);
    ui_sync_end_task_btn(app);
}

static void on_proc_cat_btn(GtkButton *b, gpointer data) {
    MonApp *app = (MonApp *)data;
    int cat = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(b), "cat-id"));
    app->proc_filter_cat = cat;
    for (int i = 0; i < 4; i++) {
        GtkStyleContext *sc = gtk_widget_get_style_context(app->proc_cat_btns[i]);
        if (i == cat) gtk_style_context_add_class(sc, "hm-pill-active");
        else          gtk_style_context_remove_class(sc, "hm-pill-active");
    }
    ui_refresh_processes(app);
}

static void on_proc_col_clicked(GtkTreeViewColumn *col, gpointer data) {
    MonApp *app = (MonApp *)data;
    int cid = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(col), "sort-id"));
    if (app->proc_sort_col == cid) app->proc_sort_desc = !app->proc_sort_desc;
    else { app->proc_sort_col = cid; app->proc_sort_desc = (cid >= 3 && cid <= 5); }
    ui_refresh_processes(app);
}

static GtkWidget *build_processes_page(MonApp *app) {
    app->proc_sort_col  = 3;
    app->proc_sort_desc = true;

    GtkWidget *vb = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);

    GtkWidget *subbar = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
    gtk_style_context_add_class(gtk_widget_get_style_context(subbar), "hm-subbar");
    const char *clbls[4] = { "All", "Apps", "Background", "System" };
    for (int i = 0; i < 4; i++) {
        app->proc_cat_btns[i] = gtk_button_new_with_label(clbls[i]);
        gtk_widget_set_can_focus(app->proc_cat_btns[i], FALSE);
        gtk_style_context_add_class(gtk_widget_get_style_context(app->proc_cat_btns[i]), "hm-pill-btn");
        if (i == 0) gtk_style_context_add_class(gtk_widget_get_style_context(app->proc_cat_btns[i]), "hm-pill-active");
        g_object_set_data(G_OBJECT(app->proc_cat_btns[i]), "cat-id", GINT_TO_POINTER(i));
        g_signal_connect(app->proc_cat_btns[i], "clicked", G_CALLBACK(on_proc_cat_btn), app);
        gtk_box_pack_start(GTK_BOX(subbar), app->proc_cat_btns[i], FALSE, FALSE, 0);
    }

    GtkWidget *sc = gtk_scrolled_window_new(NULL, NULL);
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(sc), GTK_POLICY_AUTOMATIC, GTK_POLICY_AUTOMATIC);

    app->proc_store = gtk_list_store_new(PCOL_N,
        G_TYPE_INT, G_TYPE_STRING, G_TYPE_STRING, G_TYPE_STRING,
        G_TYPE_STRING, G_TYPE_STRING, G_TYPE_STRING,
        G_TYPE_STRING, G_TYPE_STRING,
        G_TYPE_DOUBLE, G_TYPE_DOUBLE, G_TYPE_DOUBLE);

    app->proc_tree = gtk_tree_view_new_with_model(GTK_TREE_MODEL(app->proc_store));
    gtk_tree_view_set_headers_clickable(GTK_TREE_VIEW(app->proc_tree), TRUE);
    gtk_tree_view_set_grid_lines(GTK_TREE_VIEW(app->proc_tree), GTK_TREE_VIEW_GRID_LINES_HORIZONTAL);
    g_signal_connect(app->proc_tree, "button-press-event", G_CALLBACK(on_proc_tree_button), app);
    g_signal_connect(gtk_tree_view_get_selection(GTK_TREE_VIEW(app->proc_tree)), "changed", G_CALLBACK(on_tree_sel_changed), app);

    struct { const char *title; int col; int bg_col; int sort_id; int min_w; float xalign; bool expand; } cols[7] = {
        { "Name",   PCOL_NAME,     -1,          0, 190, 0.0f, true  },
        { "PID",    PCOL_PID,      -1,          1,  68, 1.0f, false },
        { "Status", PCOL_STATUS,   -1,          2,  90, 0.0f, false },
        { "CPU",    PCOL_CPU_STR,  PCOL_CPU_BG, 3,  84, 1.0f, false },
        { "Memory", PCOL_MEM_STR,  PCOL_MEM_BG, 4,  96, 1.0f, false },
        { "Disk",   PCOL_DISK_STR, -1,          5,  90, 1.0f, false },
        { "User",   PCOL_USER,     -1,          6,  86, 0.0f, false }
    };

    for (int i = 0; i < 7; i++) {
        GtkCellRenderer *r = gtk_cell_renderer_text_new();
        g_object_set(r, "xalign", cols[i].xalign, "xpad", 8, "ypad", 5,
                     "ellipsize", PANGO_ELLIPSIZE_END, NULL);
        GtkTreeViewColumn *c = gtk_tree_view_column_new();
        gtk_tree_view_column_set_title(c, cols[i].title);
        gtk_tree_view_column_pack_start(c, r, TRUE);
        gtk_tree_view_column_add_attribute(c, r, "text", cols[i].col);
        if (cols[i].bg_col >= 0) gtk_tree_view_column_add_attribute(c, r, "cell-background", cols[i].bg_col);
        gtk_tree_view_column_set_min_width(c, cols[i].min_w);
        gtk_tree_view_column_set_resizable(c, TRUE);
        gtk_tree_view_column_set_expand(c, cols[i].expand);
        gtk_tree_view_column_set_clickable(c, TRUE);
        g_object_set_data(G_OBJECT(c), "sort-id", GINT_TO_POINTER(cols[i].sort_id));
        g_signal_connect(c, "clicked", G_CALLBACK(on_proc_col_clicked), app);
        gtk_tree_view_append_column(GTK_TREE_VIEW(app->proc_tree), c);
    }

    gtk_container_add(GTK_CONTAINER(sc), app->proc_tree);
    gtk_box_pack_start(GTK_BOX(vb), subbar, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(vb), sc,     TRUE,  TRUE,  0);
    return vb;
}
UI_P1_EOF

echo "=================================================================="
echo "  TASK MANAGER v1.0.0 PART 3/5 SAVED! (hm_ui.part1 — CSS & Processes Tab)"
echo "=================================================================="
