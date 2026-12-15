#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
ROOTFS_DIR="$V2_DIR/rootfs"
SRC_MON="$V2_DIR/src/hikmah-monitor"
OVERLAY_DIR="$V2_DIR/overlay"
DEB_OUT_DIR="$V2_DIR/out/debs"
SCRIPTS_DIR="$V2_DIR/scripts"
STORE_DIR="$HOME/hikmahstore"
MON_VER="1.0.1"
ST_DEB="/tmp/hikmah-monitor-deb-$$"
ST_HIK="/tmp/hikmah-monitor-hik-$$"

cleanup() {
    set +e
    for mp in "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"; do
        mountpoint -q "$mp" 2>/dev/null && sudo umount -lf "$mp" 2>/dev/null || true
    done
    sudo rm -rf "$ROOTFS_DIR/tmp/mon-build" "$ROOTFS_DIR/tmp/mon-deb" "$ST_DEB" "$ST_HIK" 2>/dev/null || true
}
trap cleanup EXIT

[ -f "$SRC_MON/hikmah-monitor.h" ] && [ -f "$SRC_MON/hm_sys.c" ] && [ -f "$SRC_MON/hm_perf.c" ] && [ -f "$SRC_MON/hm_ui.c" ] || {
    echo "[ERROR] $SRC_MON source files nahi mile!"; exit 1;
}

python3 - "$SRC_MON" "$MON_VER" << 'PY_MON_101'
import os, re, sys

d, ver = sys.argv[1], sys.argv[2]
hp = os.path.join(d, "hikmah-monitor.h")
sp = os.path.join(d, "hm_sys.c")
pp = os.path.join(d, "hm_perf.c")
up = os.path.join(d, "hm_ui.c")

# ---- A. hikmah-monitor.h ----
h = open(hp).read()
h = re.sub(r'#define HM_VER\s+"[^"]+"', f'#define HM_VER            "{ver}"', h, count=1)
if "int perf_stats_cols;" not in h:
    h = h.replace(
        "    bool cpu_logical_view;",
        "    bool cpu_logical_view;\n    int perf_stats_cols;\n    GtkWidget *perf_left_sc;",
        1
    )
if "double gpu_mhz;" not in h:
    h = h.replace(
        "    double gpu_temp_c;",
        "    double gpu_temp_c;\n    double gpu_mhz;\n    double gpu_max_mhz;",
        1
    )
if "int tick_counter;" not in h:
    h = h.replace(
        "    guint resp_tid;",
        "    guint resp_tid;\n    int tick_counter;\n    int min_win_w;\n    int min_win_h;",
        1
    )
if "void hm_perf_update_layout(" not in h:
    h = h.replace(
        "void hm_perf_refresh_ui(MonApp *app);",
        "void hm_perf_refresh_ui(MonApp *app);\nvoid hm_perf_update_layout(MonApp *app, int content_w);",
        1
    )
open(hp, "w").write(h)

# ---- B. hm_sys.c ----
s = open(sp).read()

if "cached_uid_name(" not in s:
    uid_cache = """static const char *cached_uid_name(uid_t uid) {
    static uid_t ids[32];
    static char names[32][64];
    static int cnt = 0;
    for (int i = 0; i < cnt; i++) if (ids[i] == uid) return names[i];
    struct passwd *pw = getpwuid(uid);
    const char *nm = (pw && pw->pw_name) ? pw->pw_name : NULL;
    if (cnt < 32) {
        ids[cnt] = uid;
        if (nm) snprintf(names[cnt], sizeof(names[cnt]), "%.63s", nm);
        else    snprintf(names[cnt], sizeof(names[cnt]), "%u", (unsigned)uid);
        return names[cnt++];
    }
    static char fb[64];
    if (nm) snprintf(fb, sizeof(fb), "%.63s", nm);
    else    snprintf(fb, sizeof(fb), "%u", (unsigned)uid);
    return fb;
}

"""
    s = s.replace("void hm_sample_procs(MonApp *app) {", uid_cache + "void hm_sample_procs(MonApp *app) {", 1)

old_pw = (
    '        struct passwd *pw = getpwuid(pe->uid);\n'
    '        if (pw && pw->pw_name) snprintf(pe->user, sizeof(pe->user), "%.63s", pw->pw_name);\n'
    '        else snprintf(pe->user, sizeof(pe->user), "%u", (unsigned)pe->uid);'
)
if old_pw in s:
    s = s.replace(old_pw, '        snprintf(pe->user, sizeof(pe->user), "%.63s", cached_uid_name(pe->uid));', 1)

old_io = (
    '        char io_path[64];\n'
    '        snprintf(io_path, sizeof(io_path), "/proc/%d/io", pid);\n'
    '        FILE *iof = fopen(io_path, "r");'
)
new_io = (
    '        char io_path[64];\n'
    '        snprintf(io_path, sizeof(io_path), "/proc/%d/io", pid);\n'
    '        FILE *iof = (pe->uid == my_uid || my_uid == 0) ? fopen(io_path, "r") : NULL;'
)
if old_io in s:
    s = s.replace(old_io, new_io, 1)

old_cpu_calc = (
    '            pe->cpu_pct = 100.0 * (double)dp / (double)djiff * (double)app->perf.logical_cores;\n'
    '            if (pe->cpu_pct > 100.0 * app->perf.logical_cores) pe->cpu_pct = 100.0 * app->perf.logical_cores;'
)
new_cpu_calc = (
    '            pe->cpu_pct = 100.0 * (double)dp / (double)djiff;\n'
    '            if (pe->cpu_pct > 100.0) pe->cpu_pct = 100.0;'
)
assert old_cpu_calc in s, "cpu_pct calc not found in hm_sys.c!"
s = s.replace(old_cpu_calc, new_cpu_calc, 1)

old_gpu_sample = """    if (pf->has_gpu) {
        if (read_small_file("/sys/class/drm/card0/device/gpu_busy_percent", tmp, sizeof(tmp)))
            pf->gpu_pct = atof(tmp);
        if (read_small_file("/sys/class/drm/card0/device/mem_info_vram_used", tmp, sizeof(tmp)))
            pf->gpu_vram_used_mb = atof(tmp) / (1024.0 * 1024.0);
        if (read_small_file("/sys/class/drm/card0/device/mem_info_vram_total", tmp, sizeof(tmp)))
            pf->gpu_vram_tot_mb = atof(tmp) / (1024.0 * 1024.0);
        push_hist(pf->hist_gpu, pf->gpu_pct);
    }"""

new_gpu_sample = """    if (pf->has_gpu) {
        bool got_busy = false;
        const char *busy_paths[2] = {
            "/sys/class/drm/card0/device/gpu_busy_percent",
            "/sys/class/drm/card1/device/gpu_busy_percent"
        };
        for (int i = 0; i < 2; i++) {
            if (read_small_file(busy_paths[i], tmp, sizeof(tmp))) {
                pf->gpu_pct = atof(tmp);
                got_busy = true;
                break;
            }
        }
        double cur_f = 0.0, max_f = 0.0, min_f = 0.0;
        if (read_small_file("/sys/class/drm/card0/gt_act_freq_mhz", tmp, sizeof(tmp)) ||
            read_small_file("/sys/class/drm/card0/gt_cur_freq_mhz", tmp, sizeof(tmp)))
            cur_f = atof(tmp);
        if (read_small_file("/sys/class/drm/card0/gt_max_freq_mhz", tmp, sizeof(tmp)) ||
            read_small_file("/sys/class/drm/card0/gt_RP0_freq_mhz", tmp, sizeof(tmp)))
            max_f = atof(tmp);
        if (read_small_file("/sys/class/drm/card0/gt_min_freq_mhz", tmp, sizeof(tmp)) ||
            read_small_file("/sys/class/drm/card0/gt_RPn_freq_mhz", tmp, sizeof(tmp)))
            min_f = atof(tmp);
        pf->gpu_mhz = cur_f;
        pf->gpu_max_mhz = max_f;
        if (!got_busy && max_f > min_f && cur_f >= min_f) {
            pf->gpu_pct = ((cur_f - min_f) / (max_f - min_f)) * 100.0;
            if (pf->gpu_pct < 0.0) pf->gpu_pct = 0.0;
            if (pf->gpu_pct > 100.0) pf->gpu_pct = 100.0;
        }
        if (read_small_file("/sys/class/drm/card0/device/mem_info_vram_used", tmp, sizeof(tmp)))
            pf->gpu_vram_used_mb = atof(tmp) / (1024.0 * 1024.0);
        if (read_small_file("/sys/class/drm/card0/device/mem_info_vram_total", tmp, sizeof(tmp)))
            pf->gpu_vram_tot_mb = atof(tmp) / (1024.0 * 1024.0);
        push_hist(pf->hist_gpu, pf->gpu_pct);
    }"""
assert old_gpu_sample in s, "gpu sample block not found in hm_sys.c!"
s = s.replace(old_gpu_sample, new_gpu_sample, 1)
open(sp, "w").write(s)

# ---- C. hm_perf.c ----
p = open(pp).read()

p = p.replace(
    '    GtkWidget *left_sc = gtk_scrolled_window_new(NULL, NULL);\n'
    '    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(left_sc), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);\n'
    '    gtk_widget_set_size_request(left_sc, 214, -1);',
    '    GtkWidget *left_sc = gtk_scrolled_window_new(NULL, NULL);\n'
    '    app->perf_left_sc = left_sc;\n'
    '    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(left_sc), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);\n'
    '    gtk_widget_set_size_request(left_sc, 184, -1);',
    1
)
p = p.replace('gtk_widget_set_size_request(sp, 58, 40);', 'gtk_widget_set_size_request(sp, 48, 36);', 1)

p = p.replace(
    '    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(right_sc), GTK_POLICY_EXTERNAL, GTK_POLICY_AUTOMATIC);\n'
    '    gtk_scrolled_window_set_propagate_natural_width(GTK_SCROLLED_WINDOW(right_sc), FALSE);',
    '    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(right_sc), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);',
    1
)

p = p.replace('app->cpu_logical_view ? "Overall Utilization" : "Logical Processors"',
              'app->cpu_logical_view ? "Overall Graph" : "Per-Core Graph"')
p = p.replace('app->perf_btn_cores = gtk_button_new_with_label("Logical Processors");',
              'app->perf_btn_cores = gtk_button_new_with_label("Per-Core Graph");')

old_add_stat = 'static void add_stat_cell(GtkWidget *grid, int col, int row, const char *key, const char *val) {'
new_add_stat = """void hm_perf_update_layout(MonApp *app, int content_w) {
    if (!app->perf_root) return;
    int want_cols = (content_w < 740) ? 2 : 4;
    if (app->perf_left_sc) {
        gtk_widget_set_size_request(app->perf_left_sc, (content_w < 740) ? 168 : 192, -1);
    }
    if (want_cols != app->perf_stats_cols) {
        app->perf_stats_cols = want_cols;
        if (app->active_nav == NAV_PERF) hm_perf_refresh_ui(app);
    }
}

static void add_stat_cell_idx(MonApp *app, int idx, const char *key, const char *val) {
    int cols = (app->perf_stats_cols == 2) ? 2 : 4;
    int col = idx % cols;
    int row = idx / cols;
    GtkWidget *vb = gtk_box_new(GTK_ORIENTATION_VERTICAL, 2);
    gtk_widget_set_hexpand(vb, TRUE);
    gtk_style_context_add_class(gtk_widget_get_style_context(vb), "hm-stat-box");

    GtkWidget *lk = gtk_label_new(key);
    gtk_label_set_xalign(GTK_LABEL(lk), 0.0f);
    gtk_style_context_add_class(gtk_widget_get_style_context(lk), "hm-sub");

    GtkWidget *lv = gtk_label_new(val);
    gtk_label_set_xalign(GTK_LABEL(lv), 0.0f);
    gtk_label_set_ellipsize(GTK_LABEL(lv), PANGO_ELLIPSIZE_END);
    gtk_style_context_add_class(gtk_widget_get_style_context(lv), "hm-stat-val");

    gtk_box_pack_start(GTK_BOX(vb), lk, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(vb), lv, FALSE, FALSE, 0);
    gtk_grid_attach(GTK_GRID(app->perf_stats_grid), vb, col, row, 1, 1);
}

static void add_stat_cell(GtkWidget *grid, int col, int row, const char *key, const char *val) {"""
assert old_add_stat in p, "add_stat_cell not found in hm_perf.c!"
p = p.replace(old_add_stat, new_add_stat, 1)

p = p.replace(
    '        snprintf(buf, sizeof(buf), "%.0f%%", pf->gpu_pct);',
    '        if (pf->gpu_mhz > 1.0) snprintf(buf, sizeof(buf), "%.0f%%  %.0f MHz", pf->gpu_pct, pf->gpu_mhz);\n'
    '        else                   snprintf(buf, sizeof(buf), "%.0f%%", pf->gpu_pct);',
    1
)

old_stats_s = '    char v1[64], v2[64], v3[64], v4[64], v5[64], v6[64], v7[64], v8[64];'
old_stats_e = '    gtk_widget_show_all(app->perf_stats_grid);'
i1 = p.find(old_stats_s)
i2 = p.find(old_stats_e, i1)
assert i1 != -1 and i2 != -1, "stats block bounds not found in hm_perf.c!"
i2 += len(old_stats_e)

new_stats_block = """    (void)add_stat_cell;
    char v1[64], v2[64], v3[64], v4[64], v5[64], v6[64], v7[64], v8[64];
    if (app->perf_sel == PERF_CPU) {
        snprintf(v1, sizeof(v1), "%.1f%%", pf->cpu_pct);
        snprintf(v2, sizeof(v2), "%.2f GHz", pf->cpu_ghz);
        snprintf(v3, sizeof(v3), "%d", pf->total_procs);
        snprintf(v4, sizeof(v4), "%d", pf->total_threads);
        hm_fmt_uptime(pf->uptime_sec, v5, sizeof(v5));
        snprintf(v6, sizeof(v6), "%dC / %dT", pf->phys_cores, pf->logical_cores);
        snprintf(v7, sizeof(v7), "%s", pf->cpu_cache);
        if (pf->cpu_temp_c > 1.0) snprintf(v8, sizeof(v8), "%.0f °C · VT %s", pf->cpu_temp_c, strcmp(pf->cpu_virt, "Enabled") == 0 ? "On" : "Off");
        else                      snprintf(v8, sizeof(v8), "VT %s", pf->cpu_virt);

        add_stat_cell_idx(app, 0, "Utilization",  v1);
        add_stat_cell_idx(app, 1, "Speed",        v2);
        add_stat_cell_idx(app, 2, "Processes",    v3);
        add_stat_cell_idx(app, 3, "Threads",      v4);
        add_stat_cell_idx(app, 4, "Up Time",      v5);
        add_stat_cell_idx(app, 5, "Cores",        v6);
        add_stat_cell_idx(app, 6, "Cache",        v7);
        add_stat_cell_idx(app, 7, "Thermal / VT", v8);
    } else if (app->perf_sel == PERF_MEM) {
        snprintf(v1, sizeof(v1), "%.2f GB", pf->mem_used_gb);
        snprintf(v2, sizeof(v2), "%.2f GB", pf->mem_avail_gb);
        snprintf(v3, sizeof(v3), "%.2f GB", pf->mem_cached_gb);
        snprintf(v4, sizeof(v4), "%.2f GB", pf->mem_buffers_gb);
        snprintf(v5, sizeof(v5), "%.1f / %.1f GB", pf->swap_used_gb, pf->swap_total_gb);
        snprintf(v6, sizeof(v6), "%.1f GB", pf->mem_total_gb);
        snprintf(v7, sizeof(v7), "%.1f%%", pf->mem_pct);
        snprintf(v8, sizeof(v8), "%.2f GB", pf->mem_used_gb + pf->swap_used_gb);

        add_stat_cell_idx(app, 0, "In Use",         v1);
        add_stat_cell_idx(app, 1, "Available",      v2);
        add_stat_cell_idx(app, 2, "Cached",         v3);
        add_stat_cell_idx(app, 3, "Buffers",        v4);
        add_stat_cell_idx(app, 4, "Swap Used",      v5);
        add_stat_cell_idx(app, 5, "Total RAM",      v6);
        add_stat_cell_idx(app, 6, "Memory Load",    v7);
        add_stat_cell_idx(app, 7, "Committed",      v8);
    } else if (app->perf_sel == PERF_DISK) {
        snprintf(v1, sizeof(v1), "%.0f%%", pf->disk_active_pct);
        snprintf(v2, sizeof(v2), "%.2f MB/s", pf->disk_read_mbs);
        snprintf(v3, sizeof(v3), "%.2f MB/s", pf->disk_write_mbs);
        snprintf(v4, sizeof(v4), "%s", pf->disk_type);
        snprintf(v5, sizeof(v5), "%.1f GB", pf->disk_cap_gb);
        snprintf(v6, sizeof(v6), "%.1f GB", pf->disk_used_gb);
        snprintf(v7, sizeof(v7), "%.1f GB", pf->disk_free_gb);
        snprintf(v8, sizeof(v8), "/dev/%s", pf->disk_dev);

        add_stat_cell_idx(app, 0, "Active Time", v1);
        add_stat_cell_idx(app, 1, "Read Speed",  v2);
        add_stat_cell_idx(app, 2, "Write Speed", v3);
        add_stat_cell_idx(app, 3, "Drive Type",  v4);
        add_stat_cell_idx(app, 4, "Capacity",    v5);
        add_stat_cell_idx(app, 5, "Root Used",   v6);
        add_stat_cell_idx(app, 6, "Root Free",   v7);
        add_stat_cell_idx(app, 7, "Device",      v8);
    } else if (app->perf_sel == PERF_NET) {
        hm_fmt_speed_kbps(pf->net_rx_kbps, v1, sizeof(v1));
        hm_fmt_speed_kbps(pf->net_tx_kbps, v2, sizeof(v2));
        snprintf(v3, sizeof(v3), "%.1f MB", pf->net_tot_rx_mb);
        snprintf(v4, sizeof(v4), "%.1f MB", pf->net_tot_tx_mb);

        add_stat_cell_idx(app, 0, "Receive",    v1);
        add_stat_cell_idx(app, 1, "Send",       v2);
        add_stat_cell_idx(app, 2, "Total Recv", v3);
        add_stat_cell_idx(app, 3, "Total Sent", v4);
        add_stat_cell_idx(app, 4, "Adapter",    pf->net_iface);
        add_stat_cell_idx(app, 5, "IPv4",       pf->net_ipv4);
        add_stat_cell_idx(app, 6, "MAC",        pf->net_mac);
        add_stat_cell_idx(app, 7, "Link Speed", pf->net_link);
    } else if (app->perf_sel == PERF_GPU) {
        snprintf(v1, sizeof(v1), "%.0f%%", pf->gpu_pct);
        if (pf->gpu_mhz > 1.0 && pf->gpu_max_mhz > 1.0)
            snprintf(v2, sizeof(v2), "%.0f / %.0f MHz", pf->gpu_mhz, pf->gpu_max_mhz);
        else if (pf->gpu_vram_tot_mb > 1.0)
            snprintf(v2, sizeof(v2), "%.0f / %.0f MB", pf->gpu_vram_used_mb, pf->gpu_vram_tot_mb);
        else
            snprintf(v2, sizeof(v2), "Shared System RAM");
        add_stat_cell_idx(app, 0, "GPU Load", v1);
        add_stat_cell_idx(app, 1, pf->gpu_mhz > 1.0 ? "GPU Clock" : "Memory", v2);
        add_stat_cell_idx(app, 2, "Driver",   pf->gpu_driver);
        add_stat_cell_idx(app, 3, "Adapter",  pf->gpu_name);
    }
    gtk_widget_show_all(app->perf_stats_grid);"""
p = p[:i1] + new_stats_block + p[i2:]
open(pp, "w").write(p)

# ---- D. hm_ui.c ----
u = open(up).read()

u = u.replace("#define SIDEBAR_W 228", "#define SIDEBAR_W 208", 1)

old_proc_clear = (
    '    GtkTreeSelection *sel = gtk_tree_view_get_selection(GTK_TREE_VIEW(app->proc_tree));\n'
    '    gtk_list_store_clear(app->proc_store);'
)
new_proc_clear = (
    '    GtkWidget *sc_p = gtk_widget_get_parent(app->proc_tree);\n'
    '    GtkAdjustment *vadj = GTK_IS_SCROLLED_WINDOW(sc_p) ? gtk_scrolled_window_get_vadjustment(GTK_SCROLLED_WINDOW(sc_p)) : NULL;\n'
    '    double saved_y = vadj ? gtk_adjustment_get_value(vadj) : 0.0;\n'
    '    gtk_tree_view_set_model(GTK_TREE_VIEW(app->proc_tree), NULL);\n'
    '    gtk_list_store_clear(app->proc_store);'
)
assert old_proc_clear in u, "proc_store clear anchor not found!"
u = u.replace(old_proc_clear, new_proc_clear, 1)

old_proc_end = '    if (found_sel) gtk_tree_selection_select_iter(sel, &sel_iter);\n    ui_sync_end_task_btn(app);'
new_proc_end = (
    '    gtk_tree_view_set_model(GTK_TREE_VIEW(app->proc_tree), GTK_TREE_MODEL(app->proc_store));\n'
    '    if (found_sel) gtk_tree_selection_select_iter(gtk_tree_view_get_selection(GTK_TREE_VIEW(app->proc_tree)), &sel_iter);\n'
    '    if (vadj) gtk_adjustment_set_value(vadj, saved_y);\n'
    '    ui_sync_end_task_btn(app);'
)
assert old_proc_end in u, "proc_store end anchor not found!"
u = u.replace(old_proc_end, new_proc_end, 1)

old_tick_body = """    hm_sample_perf(app);
    hm_sample_procs(app);"""
new_tick_body = """    hm_sample_perf(app);
    app->tick_counter++;
    if (app->active_nav == NAV_PROCESSES || app->active_nav == NAV_DETAILS || (app->tick_counter % 3 == 1)) {
        hm_sample_procs(app);
    }"""
assert old_tick_body in u, "on_live_tick body not found!"
u = u.replace(old_tick_body, new_tick_body, 1)

old_resp_block = re.compile(
    r'static void update_responsive\(MonApp \*app, int w\) \{.*?static gboolean on_win_state\(GtkWidget \*w, GdkEventWindowState \*ev, gpointer d\) \{.*?\n\}',
    re.S
)
new_resp_block = """static void update_responsive(MonApp *app, int w) {
    if (w <= 0) return;
    bool wide = (w >= 920);
    int cw = wide ? (w - SIDEBAR_W) : w;
    bool narrow_h = (cw < 580);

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
    hm_perf_update_layout(app, cw);
}

static gboolean on_deferred_resp(gpointer data) {
    MonApp *app = (MonApp *)data;
    app->resp_tid = 0;
    if (!app->win) return G_SOURCE_REMOVE;
    int ww = 0, wh = 0;
    gtk_window_get_size(GTK_WINDOW(app->win), &ww, &wh);
    if (ww > 0) update_responsive(app, ww);
    return G_SOURCE_REMOVE;
}

static gboolean on_win_configure(GtkWidget *w, GdkEventConfigure *ev, gpointer d) {
    (void)w; (void)ev;
    MonApp *app = (MonApp *)d;
    if (app->resp_tid > 0) g_source_remove(app->resp_tid);
    app->resp_tid = g_timeout_add(35, on_deferred_resp, app);
    return FALSE;
}

static gboolean on_win_state(GtkWidget *w, GdkEventWindowState *ev, gpointer d) {
    (void)w; (void)ev;
    MonApp *app = (MonApp *)d;
    if (app->resp_tid > 0) g_source_remove(app->resp_tid);
    app->resp_tid = g_timeout_add(50, on_deferred_resp, app);
    return FALSE;
}"""
assert old_resp_block.search(u), "update_responsive..on_win_state block not found!"
u = old_resp_block.sub(new_resp_block, u, count=1)

old_win_sz = """    gtk_window_set_default_size(GTK_WINDOW(app.win), 1020, 650);
    gtk_widget_set_size_request(app.win, 360, 420);
    gtk_window_set_icon_name(GTK_WINDOW(app.win), "hikmah-monitor");
    GdkGeometry gh = { .min_width = 360, .min_height = 420 };
    gtk_window_set_geometry_hints(GTK_WINDOW(app.win), NULL, &gh, GDK_HINT_MIN_SIZE);"""

new_win_sz = """    int mon_w = 1366, mon_h = 768;
    GdkDisplay *gdpy = gdk_display_get_default();
    GdkMonitor *mon  = gdpy ? gdk_display_get_primary_monitor(gdpy) : NULL;
    if (!mon && gdpy) mon = gdk_display_get_monitor(gdpy, 0);
    if (mon) {
        GdkRectangle mg;
        gdk_monitor_get_geometry(mon, &mg);
        if (mg.width > 320 && mg.height > 320) { mon_w = mg.width; mon_h = mg.height; }
    }
    int min_w = (mon_w - 40 < 720) ? (mon_w - 40) : 720;
    int min_h = (mon_h - 76 < 690) ? (mon_h - 76) : 690;
    if (min_w < 480) min_w = 480;
    if (min_h < 460) min_h = 460;
    app.min_win_w = min_w;
    app.min_win_h = min_h;

    int def_w = (mon_w - 80 < 1040) ? (mon_w - 80) : 1040;
    int def_h = (mon_h - 90 < 710)  ? (mon_h - 90) : 710;
    if (def_w < min_w) def_w = min_w;
    if (def_h < min_h) def_h = min_h;

    gtk_window_set_resizable(GTK_WINDOW(app.win), TRUE);
    gtk_window_set_default_size(GTK_WINDOW(app.win), def_w, def_h);
    gtk_widget_set_size_request(app.win, min_w, min_h);
    gtk_window_set_icon_name(GTK_WINDOW(app.win), "hikmah-monitor");"""
assert old_win_sz in u, "window size block not found in hm_ui.c!"
u = u.replace(old_win_sz, new_win_sz, 1)

old_hdr_wrap = """    GtkWidget *hdr_sc = gtk_scrolled_window_new(NULL, NULL);
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(hdr_sc), GTK_POLICY_EXTERNAL, GTK_POLICY_NEVER);
    gtk_scrolled_window_set_propagate_natural_width(GTK_SCROLLED_WINDOW(hdr_sc), FALSE);
    gtk_scrolled_window_set_propagate_natural_height(GTK_SCROLLED_WINDOW(hdr_sc), TRUE);
    gtk_scrolled_window_set_min_content_width(GTK_SCROLLED_WINDOW(hdr_sc), 120);
    gtk_container_add(GTK_CONTAINER(hdr_sc), hdr);"""
if old_hdr_wrap in u:
    u = u.replace(old_hdr_wrap, "    GtkWidget *hdr_sc = hdr;", 1)

u = u.replace('gtk_entry_set_width_chars(GTK_ENTRY(app.search_entry), 14);',
              'gtk_entry_set_width_chars(GTK_ENTRY(app.search_entry), 11);', 1)
u = u.replace("    update_responsive(&app, 1020);", "    update_responsive(&app, def_w);", 1)

open(up, "w").write(u)
print("[OK] Patched hikmah-monitor -> v" + ver)
PY_MON_101

sudo -v
mkdir -p "$DEB_OUT_DIR"

echo "[1/4] Bookworm chroot mein hikmah-monitor v${MON_VER} compile kar raha hoon..."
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

echo "[2/4] hikmah-monitor_${MON_VER}_amd64.deb + .hik build..."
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

echo "[3/4] Host Debian + OG Hikmah OS (rootfs) install..."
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

echo "[4/4] hikmahstore & hikmah-v2 GitHub sync..."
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
        git diff --cached --quiet || git commit -m "Hikmah Task Manager v${MON_VER} (720x690 Screen-Aware Min, Xfwm4 Drag-Unmaximize Resize Fix, Responsive Performance Grid, Live Intel GPU Clock & Low Self-CPU)"
        git pull --rebase origin main || true
        git push -u origin main
        echo "  [OK] $(basename "$REPO") -> $(git log -1 --oneline)"
    fi
done

echo "=================================================================="
echo "  HIKMAH TASK MANAGER v${MON_VER} POLISHED & PUSHED!  Run: taskmgr"
echo "=================================================================="
