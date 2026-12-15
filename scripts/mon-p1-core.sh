#!/usr/bin/env bash
set -euo pipefail

V2_DIR="$HOME/hikmah-v2"
SRC_MON="$V2_DIR/src/hikmah-monitor"
mkdir -p "$SRC_MON"

# 1. Makefile
cat << 'MK_EOF' > "$SRC_MON/Makefile"
CC      := gcc
CFLAGS  := -O2 -Wall -Wextra -Wno-deprecated-declarations $(shell pkg-config --cflags gtk+-3.0 x11)
LDFLAGS := $(shell pkg-config --libs gtk+-3.0 x11) -lm
SRCS    := hm_sys.c hm_perf.c hm_ui.c

all: hikmah-monitor

hikmah-monitor: $(SRCS) hikmah-monitor.h
	$(CC) $(CFLAGS) $(SRCS) -o hikmah-monitor $(LDFLAGS)
	strip --strip-unneeded hikmah-monitor 2>/dev/null || true

clean:
	rm -f hikmah-monitor
MK_EOF

# 2. Custom Hikmah Task Manager SVG Icon (Dark Teal/Cyan Pulse + Grid Squircle)
cat << 'SVG_EOF' > "$SRC_MON/hikmah-monitor.svg"
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#0f2b42"/>
      <stop offset="100%" stop-color="#091522"/>
    </linearGradient>
    <linearGradient id="wave" x1="0" y1="0" x2="1" y2="0">
      <stop offset="0%" stop-color="#22d3ee"/>
      <stop offset="60%" stop-color="#38bdf8"/>
      <stop offset="100%" stop-color="#818cf8"/>
    </linearGradient>
  </defs>
  <rect x="6" y="6" width="116" height="116" rx="26" fill="url(#bg)" stroke="#1e496b" stroke-width="3"/>
  <g stroke="rgba(56,189,248,0.16)" stroke-width="1.5">
    <line x1="22" y1="36" x2="106" y2="36"/>
    <line x1="22" y1="64" x2="106" y2="64"/>
    <line x1="22" y1="92" x2="106" y2="92"/>
    <line x1="42" y1="22" x2="42" y2="106"/>
    <line x1="64" y1="22" x2="64" y2="106"/>
    <line x1="86" y1="22" x2="86" y2="106"/>
  </g>
  <polyline points="18,74 38,74 49,44 61,88 75,34 88,68 110,68"
            fill="none" stroke="url(#wave)" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="75" cy="34" r="5.5" fill="#e0f2fe"/>
</svg>
SVG_EOF

# 3. hikmah-monitor.h
cat << 'H_EOF' > "$SRC_MON/hikmah-monitor.h"
#ifndef HIKMAH_MONITOR_H
#define HIKMAH_MONITOR_H

#define _GNU_SOURCE
#include <arpa/inet.h>
#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <gdk/gdkkeysyms.h>
#include <gdk/gdkx.h>
#include <gtk/gtk.h>
#include <ifaddrs.h>
#include <math.h>
#include <netinet/in.h>
#include <pwd.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <sys/statvfs.h>
#include <sys/types.h>
#include <time.h>
#include <unistd.h>
#include <X11/Xatom.h>
#include <X11/Xlib.h>

#define HM_VER            "1.0.0"
#define HM_DEFAULT_ACCENT "#0078d7"
#define HM_MAX_PROCS      1024
#define HM_MAX_CORES      64
#define HM_HIST_LEN       60
#define HM_MAX_STARTUP    128
#define HM_MAX_SERVICES   512

typedef enum {
    NAV_PROCESSES = 0,
    NAV_PERF      = 1,
    NAV_STARTUP   = 2,
    NAV_DETAILS   = 3,
    NAV_SERVICES  = 4
} MonTab;

typedef enum {
    PERF_CPU  = 0,
    PERF_MEM  = 1,
    PERF_DISK = 2,
    PERF_NET  = 3,
    PERF_GPU  = 4
} PerfKind;

typedef struct {
    int pid;
    int ppid;
    int threads;
    int nice_val;
    uid_t uid;
    char name[128];
    char user[64];
    char state_str[24];
    char cmdline[512];
    char exe_path[512];
    char state_ch;
    bool is_gui_app;
    bool is_system;
    double cpu_pct;
    double mem_mb;
    double disk_kbps;
    unsigned long long cpu_ticks;
    unsigned long long io_bytes;
} ProcEntry;

typedef struct {
    int pid;
    unsigned long long cpu_ticks;
    unsigned long long io_bytes;
} PrevProcSample;

typedef struct {
    /* CPU */
    char cpu_model[160];
    char cpu_cache[64];
    char cpu_virt[32];
    int phys_cores;
    int logical_cores;
    int total_procs;
    int total_threads;
    double cpu_pct;
    double cpu_ghz;
    double cpu_base_ghz;
    double cpu_temp_c;
    double uptime_sec;
    double core_pct[HM_MAX_CORES];
    unsigned long long prev_cpu_total;
    unsigned long long prev_cpu_idle;
    unsigned long long prev_core_total[HM_MAX_CORES];
    unsigned long long prev_core_idle[HM_MAX_CORES];
    double hist_cpu[HM_HIST_LEN];
    double hist_core[HM_MAX_CORES][HM_HIST_LEN];

    /* Memory */
    double mem_total_gb;
    double mem_used_gb;
    double mem_avail_gb;
    double mem_cached_gb;
    double mem_buffers_gb;
    double swap_total_gb;
    double swap_used_gb;
    double mem_pct;
    double hist_mem[HM_HIST_LEN];

    /* Primary Disk */
    char disk_dev[64];
    char disk_model[128];
    char disk_type[16];
    double disk_cap_gb;
    double disk_used_gb;
    double disk_free_gb;
    double disk_read_mbs;
    double disk_write_mbs;
    double disk_active_pct;
    unsigned long long prev_disk_rsec;
    unsigned long long prev_disk_wsec;
    unsigned long long prev_disk_iotime;
    double hist_disk[HM_HIST_LEN];

    /* Primary Network */
    char net_iface[64];
    char net_type[24];
    char net_ipv4[64];
    char net_mac[32];
    char net_link[32];
    double net_rx_kbps;
    double net_tx_kbps;
    double net_tot_rx_mb;
    double net_tot_tx_mb;
    unsigned long long prev_net_rx;
    unsigned long long prev_net_tx;
    double hist_net_rx[HM_HIST_LEN];
    double hist_net_tx[HM_HIST_LEN];

    /* GPU (Optional) */
    bool has_gpu;
    char gpu_name[160];
    char gpu_driver[64];
    double gpu_pct;
    double gpu_vram_used_mb;
    double gpu_vram_tot_mb;
    double gpu_temp_c;
    double hist_gpu[HM_HIST_LEN];

    double last_sample_time;
    int hist_count;
} PerfState;

typedef struct {
    char name[128];
    char exec_cmd[512];
    char desktop_path[640];
    char filename[160];
    bool enabled;
    bool is_system;
} StartupItem;

typedef struct {
    char name[160];
    char active_state[32];
    char sub_state[32];
    char desc[256];
} ServiceItem;

typedef struct {
    GtkWidget *win;
    GtkWidget *overlay;
    GtkWidget *main_hbox;
    GtkWidget *left_spacer;
    GtkWidget *drawer_scrim;
    GtkWidget *sidebar_revealer;
    GtkWidget *sidebar_box;
    GtkWidget *btn_drawer_close;
    GtkWidget *nav_btns[5];

    GtkWidget *right_vbox;
    GtkWidget *btn_menu;
    GtkWidget *lbl_header;
    GtkWidget *lbl_subhdr;
    GtkWidget *search_entry;
    GtkWidget *btn_run_task;
    GtkWidget *btn_end_task;
    GtkWidget *btn_more;
    GtkWidget *page_stack;

    GtkWidget *lbl_foot_procs;
    GtkWidget *lbl_foot_cpu;
    GtkWidget *lbl_foot_mem;
    GtkWidget *lbl_foot_speed;

    /* Tab 0: Processes */
    GtkListStore *proc_store;
    GtkWidget *proc_tree;
    GtkWidget *proc_cat_btns[4];
    int proc_filter_cat;
    int proc_sort_col;
    bool proc_sort_desc;
    int selected_pid;

    /* Tab 1: Performance */
    GtkWidget *perf_root;
    GtkWidget *perf_cards[5];
    GtkWidget *perf_sparks[5];
    GtkWidget *perf_card_sub[5];
    GtkWidget *perf_lbl_title;
    GtkWidget *perf_lbl_hw;
    GtkWidget *perf_btn_cores;
    GtkWidget *perf_big_canvas;
    GtkWidget *perf_mem_bar;
    GtkWidget *perf_stats_grid;
    PerfKind perf_sel;
    bool cpu_logical_view;

    /* Tab 2: Startup Apps */
    GtkListStore *startup_store;
    GtkWidget *startup_tree;

    /* Tab 3: Details */
    GtkListStore *detail_store;
    GtkWidget *detail_tree;
    int det_sort_col;
    bool det_sort_desc;

    /* Tab 4: Services */
    GtkListStore *svc_store;
    GtkWidget *svc_tree;

    GtkCssProvider *css_prov;

    MonTab active_nav;
    bool is_wide;
    bool is_narrow_hdr;
    bool always_on_top;
    bool paused;
    int update_ms;
    guint tick_tid;
    guint resp_tid;

    char home_dir[512];
    char sys_conf[640];
    time_t sys_mtime;
    bool sys_dark;
    char accent_hex[16];

    PerfState perf;
    ProcEntry procs[HM_MAX_PROCS];
    int proc_count;
    PrevProcSample prev_procs[HM_MAX_PROCS];
    int prev_proc_count;
    unsigned long long prev_proc_total_jiffies;

    StartupItem startups[HM_MAX_STARTUP];
    int startup_count;

    ServiceItem services[HM_MAX_SERVICES];
    int service_count;
} MonApp;

extern volatile sig_atomic_t g_hm_reload_sys;

void hm_read_sys_theme(MonApp *app);
void hm_init_hw_info(MonApp *app);
void hm_sample_perf(MonApp *app);
void hm_sample_procs(MonApp *app);
bool hm_proc_signal(int pid, int sig);
bool hm_proc_set_nice(int pid, int nice_val);
void hm_open_file_location(const char *path);
void hm_scan_startup(MonApp *app);
bool hm_toggle_startup(MonApp *app, int idx);
bool hm_add_startup_app(MonApp *app, const char *name, const char *exec_cmd);
void hm_scan_services(MonApp *app);
void hm_control_service(const char *unit, const char *action);
void hm_fmt_uptime(double sec, char *out, size_t n);
void hm_fmt_speed_kbps(double kbps, char *out, size_t n);

GtkWidget *hm_perf_build_ui(MonApp *app);
void hm_perf_refresh_ui(MonApp *app);

#endif
H_EOF

# 4. hm_sys.c — Pure C Linux /proc, /sys, X11, Autostart & Systemd Backend
cat << 'SYS_EOF' > "$SRC_MON/hm_sys.c"
#include "hikmah-monitor.h"

volatile sig_atomic_t g_hm_reload_sys = 0;

static double mono_now(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec + (double)ts.tv_nsec * 1e-9;
}

static bool read_small_file(const char *path, char *buf, size_t sz) {
    buf[0] = '\0';
    FILE *f = fopen(path, "r");
    if (!f) return false;
    size_t nr = fread(buf, 1, sz - 1, f);
    fclose(f);
    buf[nr] = '\0';
    while (nr > 0 && (buf[nr - 1] == '\n' || buf[nr - 1] == '\r' || buf[nr - 1] == ' ')) {
        buf[--nr] = '\0';
    }
    return nr > 0;
}

static void push_hist(double *arr, double val) {
    memmove(&arr[0], &arr[1], sizeof(double) * (HM_HIST_LEN - 1));
    arr[HM_HIST_LEN - 1] = val;
}

void hm_fmt_uptime(double sec, char *out, size_t n) {
    unsigned long s = (sec > 0.0) ? (unsigned long)sec : 0;
    unsigned long d = s / 86400; s %= 86400;
    unsigned long h = s / 3600;  s %= 3600;
    unsigned long m = s / 60;    s %= 60;
    snprintf(out, n, "%lu:%02lu:%02lu:%02lu", d, h, m, s);
}

void hm_fmt_speed_kbps(double kbps, char *out, size_t n) {
    if (kbps >= 1024.0) snprintf(out, n, "%.2f MB/s", kbps / 1024.0);
    else if (kbps >= 1.0) snprintf(out, n, "%.1f KB/s", kbps);
    else snprintf(out, n, "0 KB/s");
}

void hm_read_sys_theme(MonApp *app) {
    bool dk = true;
    char acc[16] = HM_DEFAULT_ACCENT;
    struct stat st;
    app->sys_mtime = (stat(app->sys_conf, &st) == 0) ? st.st_mtime : 0;

    FILE *f = fopen(app->sys_conf, "r");
    if (f) {
        char line[256];
        while (fgets(line, sizeof(line), f)) {
            line[strcspn(line, "\r\n")] = '\0';
            if (strncmp(line, "THEME=", 6) == 0)
                dk = (strcasecmp(line + 6, "light") != 0);
            else if (strncmp(line, "ACCENT_COLOR=", 13) == 0 && line[13] == '#' && strlen(line + 13) >= 4)
                snprintf(acc, sizeof(acc), "%.15s", line + 13);
        }
        fclose(f);
    }
    app->sys_dark = dk;
    snprintf(app->accent_hex, sizeof(app->accent_hex), "%s", acc);
}

void hm_init_hw_info(MonApp *app) {
    PerfState *pf = &app->perf;
    snprintf(pf->cpu_model, sizeof(pf->cpu_model), "Unknown Processor");
    snprintf(pf->cpu_cache, sizeof(pf->cpu_cache), "N/A");
    snprintf(pf->cpu_virt,  sizeof(pf->cpu_virt),  "Disabled");
    pf->logical_cores = (int)sysconf(_SC_NPROCESSORS_ONLN);
    if (pf->logical_cores < 1) pf->logical_cores = 1;
    if (pf->logical_cores > HM_MAX_CORES) pf->logical_cores = HM_MAX_CORES;
    pf->phys_cores = pf->logical_cores;

    FILE *f = fopen("/proc/cpuinfo", "r");
    if (f) {
        char line[512];
        bool got_model = false, got_cache = false, got_cores = false;
        while (fgets(line, sizeof(line), f)) {
            if (!got_model && strncmp(line, "model name", 10) == 0) {
                char *c = strchr(line, ':');
                if (c) {
                    c++;
                    while (*c == ' ' || *c == '\t') c++;
                    line[strcspn(line, "\r\n")] = '\0';
                    snprintf(pf->cpu_model, sizeof(pf->cpu_model), "%.159s", c);
                    got_model = true;
                }
            } else if (!got_cache && strncmp(line, "cache size", 10) == 0) {
                char *c = strchr(line, ':');
                if (c) {
                    c++;
                    while (*c == ' ' || *c == '\t') c++;
                    line[strcspn(line, "\r\n")] = '\0';
                    snprintf(pf->cpu_cache, sizeof(pf->cpu_cache), "%.63s", c);
                    got_cache = true;
                }
            } else if (!got_cores && strncmp(line, "cpu cores", 9) == 0) {
                char *c = strchr(line, ':');
                if (c) {
                    int pc = atoi(c + 1);
                    if (pc > 0) { pf->phys_cores = pc; got_cores = true; }
                }
            } else if (strncmp(line, "flags", 5) == 0) {
                if (strstr(line, " vmx") || strstr(line, " svm"))
                    snprintf(pf->cpu_virt, sizeof(pf->cpu_virt), "Enabled");
            }
        }
        fclose(f);
    }

    char tmp[256];
    if (read_small_file("/sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq", tmp, sizeof(tmp))) {
        double khz = atof(tmp);
        if (khz > 100000.0) pf->cpu_base_ghz = khz / 1000000.0;
    }

    snprintf(pf->disk_dev,   sizeof(pf->disk_dev),   "sda");
    snprintf(pf->disk_model, sizeof(pf->disk_model), "System Disk");
    snprintf(pf->disk_type,  sizeof(pf->disk_type),  "SSD");
    DIR *bd = opendir("/sys/block");
    if (bd) {
        struct dirent *de;
        while ((de = readdir(bd)) != NULL) {
            const char *dn = de->d_name;
            if (dn[0] == '.' || strncmp(dn, "loop", 4) == 0 || strncmp(dn, "ram", 3) == 0 ||
                strncmp(dn, "dm-", 3) == 0 || strncmp(dn, "sr", 2) == 0 || strncmp(dn, "zram", 4) == 0)
                continue;
            snprintf(pf->disk_dev, sizeof(pf->disk_dev), "%.63s", dn);
            char p[256];
            snprintf(p, sizeof(p), "/sys/block/%s/device/model", dn);
            if (read_small_file(p, tmp, sizeof(tmp)))
                snprintf(pf->disk_model, sizeof(pf->disk_model), "%.127s", tmp);
            else
                snprintf(pf->disk_model, sizeof(pf->disk_model), "%s", dn);
            snprintf(p, sizeof(p), "/sys/block/%s/queue/rotational", dn);
            if (read_small_file(p, tmp, sizeof(tmp)))
                snprintf(pf->disk_type, sizeof(pf->disk_type), "%s", atoi(tmp) == 0 ? (strncmp(dn, "nvme", 4) == 0 ? "NVMe SSD" : "SSD") : "HDD");
            snprintf(p, sizeof(p), "/sys/block/%s/size", dn);
            if (read_small_file(p, tmp, sizeof(tmp))) {
                unsigned long long secs = strtoull(tmp, NULL, 10);
                pf->disk_cap_gb = (double)secs * 512.0 / (1024.0 * 1024.0 * 1024.0);
            }
            break;
        }
        closedir(bd);
    }

    snprintf(pf->net_iface, sizeof(pf->net_iface), "eth0");
    snprintf(pf->net_type,  sizeof(pf->net_type),  "Ethernet");
    snprintf(pf->net_ipv4,  sizeof(pf->net_ipv4),  "Not connected");
    snprintf(pf->net_mac,   sizeof(pf->net_mac),   "—");
    snprintf(pf->net_link,  sizeof(pf->net_link),  "—");
    DIR *nd = opendir("/sys/class/net");
    if (nd) {
        struct dirent *de;
        char fallback[64] = "";
        while ((de = readdir(nd)) != NULL) {
            const char *in = de->d_name;
            if (in[0] == '.' || strcmp(in, "lo") == 0 || strncmp(in, "docker", 6) == 0 ||
                strncmp(in, "veth", 4) == 0 || strncmp(in, "br-", 3) == 0)
                continue;
            if (!fallback[0]) snprintf(fallback, sizeof(fallback), "%.63s", in);
            char op_p[256];
            snprintf(op_p, sizeof(op_p), "/sys/class/net/%s/operstate", in);
            if (read_small_file(op_p, tmp, sizeof(tmp)) && strcasecmp(tmp, "up") == 0) {
                snprintf(pf->net_iface, sizeof(pf->net_iface), "%.63s", in);
                break;
            }
        }
        closedir(nd);
        if (strcmp(pf->net_iface, "eth0") == 0 && fallback[0])
            snprintf(pf->net_iface, sizeof(pf->net_iface), "%s", fallback);

        char wp[256];
        snprintf(wp, sizeof(wp), "/sys/class/net/%s/wireless", pf->net_iface);
        if (access(wp, F_OK) == 0 || strncmp(pf->net_iface, "wl", 2) == 0)
            snprintf(pf->net_type, sizeof(pf->net_type), "Wi-Fi");
        else
            snprintf(pf->net_type, sizeof(pf->net_type), "Ethernet");

        snprintf(wp, sizeof(wp), "/sys/class/net/%s/address", pf->net_iface);
        if (read_small_file(wp, tmp, sizeof(tmp))) snprintf(pf->net_mac, sizeof(pf->net_mac), "%.31s", tmp);

        snprintf(wp, sizeof(wp), "/sys/class/net/%s/speed", pf->net_iface);
        if (read_small_file(wp, tmp, sizeof(tmp)) && atoi(tmp) > 0)
            snprintf(pf->net_link, sizeof(pf->net_link), "%d Mbps", atoi(tmp));
    }

    pf->has_gpu = false;
    FILE *gp = popen("lspci 2>/dev/null | grep -iE 'vga|3d|display' | head -n 1", "r");
    if (gp) {
        if (fgets(tmp, sizeof(tmp), gp)) {
            char *col = strstr(tmp, ": ");
            if (col) {
                tmp[strcspn(tmp, "\r\n")] = '\0';
                snprintf(pf->gpu_name, sizeof(pf->gpu_name), "%.159s", col + 2);
                if (access("/sys/class/drm/card0/device/gpu_busy_percent", R_OK) == 0 ||
                    (strcasestr(pf->gpu_name, "bochs") == NULL && strcasestr(pf->gpu_name, "virtio") == NULL &&
                     strcasestr(pf->gpu_name, "qxl") == NULL)) {
                    pf->has_gpu = true;
                    snprintf(pf->gpu_driver, sizeof(pf->gpu_driver), "Linux DRM");
                    char drv_r[256];
                    ssize_t rl = readlink("/sys/class/drm/card0/device/driver", drv_r, sizeof(drv_r) - 1);
                    if (rl > 0) {
                        drv_r[rl] = '\0';
                        char *sl = strrchr(drv_r, '/');
                        if (sl) snprintf(pf->gpu_driver, sizeof(pf->gpu_driver), "%.63s", sl + 1);
                    }
                }
            }
        }
        pclose(gp);
    }
}

void hm_sample_perf(MonApp *app) {
    PerfState *pf = &app->perf;
    double now = mono_now();
    double dt = (pf->last_sample_time > 0.0) ? (now - pf->last_sample_time) : 1.0;
    if (dt < 0.1) dt = 0.1;
    pf->last_sample_time = now;

    FILE *f = fopen("/proc/stat", "r");
    if (f) {
        char line[512];
        while (fgets(line, sizeof(line), f)) {
            if (strncmp(line, "cpu ", 4) == 0) {
                unsigned long long u=0, n=0, s=0, id=0, iw=0, irq=0, sirq=0, st=0;
                sscanf(line + 4, "%llu %llu %llu %llu %llu %llu %llu %llu", &u, &n, &s, &id, &iw, &irq, &sirq, &st);
                unsigned long long idle = id + iw;
                unsigned long long tot  = u + n + s + idle + irq + sirq + st;
                if (pf->prev_cpu_total > 0 && tot > pf->prev_cpu_total) {
                    unsigned long long d_tot  = tot - pf->prev_cpu_total;
                    unsigned long long d_idle = (idle >= pf->prev_cpu_idle) ? (idle - pf->prev_cpu_idle) : 0;
                    pf->cpu_pct = 100.0 * (double)(d_tot - d_idle) / (double)d_tot;
                    if (pf->cpu_pct < 0.0) pf->cpu_pct = 0.0;
                    if (pf->cpu_pct > 100.0) pf->cpu_pct = 100.0;
                }
                pf->prev_cpu_total = tot;
                pf->prev_cpu_idle  = idle;
                push_hist(pf->hist_cpu, pf->cpu_pct);
            } else if (strncmp(line, "cpu", 3) == 0 && isdigit((unsigned char)line[3])) {
                int ci = atoi(line + 3);
                if (ci >= 0 && ci < HM_MAX_CORES) {
                    char *sp = strchr(line, ' ');
                    if (sp) {
                        unsigned long long u=0, n=0, s=0, id=0, iw=0, irq=0, sirq=0, st=0;
                        sscanf(sp + 1, "%llu %llu %llu %llu %llu %llu %llu %llu", &u, &n, &s, &id, &iw, &irq, &sirq, &st);
                        unsigned long long idle = id + iw;
                        unsigned long long tot  = u + n + s + idle + irq + sirq + st;
                        if (pf->prev_core_total[ci] > 0 && tot > pf->prev_core_total[ci]) {
                            unsigned long long d_tot  = tot - pf->prev_core_total[ci];
                            unsigned long long d_idle = (idle >= pf->prev_core_idle[ci]) ? (idle - pf->prev_core_idle[ci]) : 0;
                            double pct = 100.0 * (double)(d_tot - d_idle) / (double)d_tot;
                            if (pct < 0.0) pct = 0.0;
                            if (pct > 100.0) pct = 100.0;
                            pf->core_pct[ci] = pct;
                        }
                        pf->prev_core_total[ci] = tot;
                        pf->prev_core_idle[ci]  = idle;
                        push_hist(pf->hist_core[ci], pf->core_pct[ci]);
                    }
                }
            }
        }
        fclose(f);
    }

    char tmp[128];
    if (read_small_file("/sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq", tmp, sizeof(tmp))) {
        pf->cpu_ghz = atof(tmp) / 1000000.0;
    } else {
        FILE *cf = fopen("/proc/cpuinfo", "r");
        if (cf) {
            char ln[256];
            while (fgets(ln, sizeof(ln), cf)) {
                if (strncmp(ln, "cpu MHz", 7) == 0) {
                    char *cl = strchr(ln, ':');
                    if (cl) { pf->cpu_ghz = atof(cl + 1) / 1000.0; break; }
                }
            }
            fclose(cf);
        }
    }
    if (read_small_file("/proc/uptime", tmp, sizeof(tmp))) pf->uptime_sec = atof(tmp);

    pf->cpu_temp_c = 0.0;
    for (int z = 0; z < 8; z++) {
        char tp[128];
        snprintf(tp, sizeof(tp), "/sys/class/thermal/thermal_zone%d/temp", z);
        if (read_small_file(tp, tmp, sizeof(tmp))) {
            double tc = atof(tmp) / 1000.0;
            if (tc > 15.0 && tc < 120.0) { pf->cpu_temp_c = tc; break; }
        }
    }

    f = fopen("/proc/meminfo", "r");
    if (f) {
        unsigned long long mt=0, ma=0, mf=0, mb=0, mc=0, sr=0, st=0, sf=0;
        char ln[256];
        while (fgets(ln, sizeof(ln), f)) {
            if (strncmp(ln, "MemTotal:", 9) == 0)      sscanf(ln + 9, "%llu", &mt);
            else if (strncmp(ln, "MemAvailable:", 13) == 0) sscanf(ln + 13, "%llu", &ma);
            else if (strncmp(ln, "MemFree:", 8) == 0)  sscanf(ln + 8, "%llu", &mf);
            else if (strncmp(ln, "Buffers:", 8) == 0)  sscanf(ln + 8, "%llu", &mb);
            else if (strncmp(ln, "Cached:", 7) == 0)   sscanf(ln + 7, "%llu", &mc);
            else if (strncmp(ln, "SReclaimable:", 13) == 0) sscanf(ln + 13, "%llu", &sr);
            else if (strncmp(ln, "SwapTotal:", 10) == 0) sscanf(ln + 10, "%llu", &st);
            else if (strncmp(ln, "SwapFree:", 9) == 0) sscanf(ln + 9, "%llu", &sf);
        }
        fclose(f);
        if (mt > 0) {
            double div = 1024.0 * 1024.0;
            if (ma == 0) ma = mf + mb + mc;
            unsigned long long used = (mt > ma) ? (mt - ma) : 0;
            pf->mem_total_gb   = (double)mt / div;
            pf->mem_avail_gb   = (double)ma / div;
            pf->mem_used_gb    = (double)used / div;
            pf->mem_cached_gb  = (double)(mc + sr) / div;
            pf->mem_buffers_gb = (double)mb / div;
            pf->swap_total_gb  = (double)st / div;
            pf->swap_used_gb   = (st > sf) ? (double)(st - sf) / div : 0.0;
            pf->mem_pct        = 100.0 * (double)used / (double)mt;
            push_hist(pf->hist_mem, pf->mem_pct);
        }
    }

    struct statvfs vfs;
    if (statvfs("/", &vfs) == 0) {
        double tot = (double)vfs.f_blocks * (double)vfs.f_frsize / (1024.0 * 1024.0 * 1024.0);
        double fr  = (double)vfs.f_bavail * (double)vfs.f_frsize / (1024.0 * 1024.0 * 1024.0);
        if (pf->disk_cap_gb < 0.1) pf->disk_cap_gb = tot;
        pf->disk_free_gb = fr;
        pf->disk_used_gb = (tot > fr) ? (tot - fr) : 0.0;
    }
    f = fopen("/proc/diskstats", "r");
    if (f) {
        char ln[512];
        while (fgets(ln, sizeof(ln), f)) {
            int maj=0, min=0;
            char dev[64] = "";
            unsigned long long r_ios=0, r_mrg=0, r_sec=0, r_ms=0;
            unsigned long long w_ios=0, w_mrg=0, w_sec=0, w_ms=0, in_prog=0, io_ms=0;
            int got = sscanf(ln, "%d %d %63s %llu %llu %llu %llu %llu %llu %llu %llu %llu %llu",
                             &maj, &min, dev, &r_ios, &r_mrg, &r_sec, &r_ms,
                             &w_ios, &w_mrg, &w_sec, &w_ms, &in_prog, &io_ms);
            if (got >= 13 && strcmp(dev, pf->disk_dev) == 0) {
                if (pf->prev_disk_rsec > 0 || pf->prev_disk_wsec > 0) {
                    unsigned long long dr = (r_sec >= pf->prev_disk_rsec) ? (r_sec - pf->prev_disk_rsec) : 0;
                    unsigned long long dw = (w_sec >= pf->prev_disk_wsec) ? (w_sec - pf->prev_disk_wsec) : 0;
                    unsigned long long di = (io_ms >= pf->prev_disk_iotime) ? (io_ms - pf->prev_disk_iotime) : 0;
                    pf->disk_read_mbs  = ((double)dr * 512.0 / (1024.0 * 1024.0)) / dt;
                    pf->disk_write_mbs = ((double)dw * 512.0 / (1024.0 * 1024.0)) / dt;
                    pf->disk_active_pct = ((double)di / (dt * 1000.0)) * 100.0;
                    if (pf->disk_active_pct > 100.0) pf->disk_active_pct = 100.0;
                }
                pf->prev_disk_rsec   = r_sec;
                pf->prev_disk_wsec   = w_sec;
                pf->prev_disk_iotime = io_ms;
                push_hist(pf->hist_disk, pf->disk_active_pct);
                break;
            }
        }
        fclose(f);
    }

    f = fopen("/proc/net/dev", "r");
    if (f) {
        char ln[512];
        while (fgets(ln, sizeof(ln), f)) {
            char *col = strchr(ln, ':');
            if (!col) continue;
            *col = '\0';
            char *ifn = ln;
            while (*ifn == ' ' || *ifn == '\t') ifn++;
            if (strcmp(ifn, pf->net_iface) == 0) {
                unsigned long long rx_b=0, rx_p=0, rx_e=0, rx_d=0, rx_fi=0, rx_fr=0, rx_c=0, rx_m=0, tx_b=0;
                sscanf(col + 1, "%llu %llu %llu %llu %llu %llu %llu %llu %llu",
                       &rx_b, &rx_p, &rx_e, &rx_d, &rx_fi, &rx_fr, &rx_c, &rx_m, &tx_b);
                if (pf->prev_net_rx > 0 || pf->prev_net_tx > 0) {
                    unsigned long long drx = (rx_b >= pf->prev_net_rx) ? (rx_b - pf->prev_net_rx) : 0;
                    unsigned long long dtx = (tx_b >= pf->prev_net_tx) ? (tx_b - pf->prev_net_tx) : 0;
                    pf->net_rx_kbps = ((double)drx / 1024.0) / dt;
                    pf->net_tx_kbps = ((double)dtx / 1024.0) / dt;
                }
                pf->prev_net_rx   = rx_b;
                pf->prev_net_tx   = tx_b;
                pf->net_tot_rx_mb = (double)rx_b / (1024.0 * 1024.0);
                pf->net_tot_tx_mb = (double)tx_b / (1024.0 * 1024.0);
                push_hist(pf->hist_net_rx, pf->net_rx_kbps);
                push_hist(pf->hist_net_tx, pf->net_tx_kbps);
                break;
            }
        }
        fclose(f);
    }

    struct ifaddrs *ifa = NULL;
    if (getifaddrs(&ifa) == 0) {
        bool found_ip = false;
        for (struct ifaddrs *p = ifa; p != NULL; p = p->ifa_next) {
            if (!p->ifa_addr || !p->ifa_name || strcmp(p->ifa_name, pf->net_iface) != 0) continue;
            if (p->ifa_addr->sa_family == AF_INET) {
                struct sockaddr_in *sa = (struct sockaddr_in *)p->ifa_addr;
                inet_ntop(AF_INET, &sa->sin_addr, pf->net_ipv4, sizeof(pf->net_ipv4));
                found_ip = true;
                break;
            }
        }
        if (!found_ip) snprintf(pf->net_ipv4, sizeof(pf->net_ipv4), "Not connected");
        freeifaddrs(ifa);
    }

    if (pf->has_gpu) {
        if (read_small_file("/sys/class/drm/card0/device/gpu_busy_percent", tmp, sizeof(tmp)))
            pf->gpu_pct = atof(tmp);
        if (read_small_file("/sys/class/drm/card0/device/mem_info_vram_used", tmp, sizeof(tmp)))
            pf->gpu_vram_used_mb = atof(tmp) / (1024.0 * 1024.0);
        if (read_small_file("/sys/class/drm/card0/device/mem_info_vram_total", tmp, sizeof(tmp)))
            pf->gpu_vram_tot_mb = atof(tmp) / (1024.0 * 1024.0);
        push_hist(pf->hist_gpu, pf->gpu_pct);
    }

    if (pf->hist_count < HM_HIST_LEN) pf->hist_count++;
}

static int collect_x11_gui_pids(int *out_pids, int max_pids) {
    int cnt = 0;
    GdkDisplay *gdpy = gdk_display_get_default();
    if (!gdpy || !GDK_IS_X11_DISPLAY(gdpy)) return 0;
    Display *xdpy = gdk_x11_display_get_xdisplay(gdpy);
    if (!xdpy) return 0;

    gdk_x11_display_error_trap_push(gdpy);
    Window root = DefaultRootWindow(xdpy);
    Atom a_list = XInternAtom(xdpy, "_NET_CLIENT_LIST", False);
    Atom a_pid  = XInternAtom(xdpy, "_NET_WM_PID", False);
    Atom type = None; int fmt = 0; unsigned long nitems = 0, after = 0;
    unsigned char *data = NULL;

    if (XGetWindowProperty(xdpy, root, a_list, 0, 1024, False, XA_WINDOW,
                           &type, &fmt, &nitems, &after, &data) == Success && data) {
        Window *wins = (Window *)data;
        for (unsigned long i = 0; i < nitems && cnt < max_pids; i++) {
            Atom pt = None; int pf = 0; unsigned long pn = 0, pa = 0;
            unsigned char *pd = NULL;
            if (XGetWindowProperty(xdpy, wins[i], a_pid, 0, 1, False, XA_CARDINAL,
                                   &pt, &pf, &pn, &pa, &pd) == Success && pd) {
                if (pn >= 1) {
                    int pid = (int)(*(unsigned long *)pd);
                    bool dup = false;
                    for (int k = 0; k < cnt; k++) if (out_pids[k] == pid) { dup = true; break; }
                    if (!dup && pid > 0) out_pids[cnt++] = pid;
                }
                XFree(pd);
            }
        }
        XFree(data);
    }
    gdk_x11_display_error_trap_pop_ignored(gdpy);
    return cnt;
}

static const PrevProcSample *find_prev_proc(const MonApp *app, int pid) {
    for (int i = 0; i < app->prev_proc_count; i++) {
        if (app->prev_procs[i].pid == pid) return &app->prev_procs[i];
    }
    return NULL;
}

static const char *proc_state_label(char ch) {
    switch (ch) {
        case 'R': return "Running";
        case 'S': return "Sleeping";
        case 'D': return "Disk Wait";
        case 'T': case 't': return "Suspended";
        case 'Z': return "Zombie";
        case 'I': return "Idle";
        default:  return "Active";
    }
}

void hm_sample_procs(MonApp *app) {
    int gui_pids[256];
    int gui_cnt = collect_x11_gui_pids(gui_pids, 256);

    unsigned long long cur_jiffies = app->perf.prev_cpu_total;
    unsigned long long djiff = (app->prev_proc_total_jiffies > 0 && cur_jiffies > app->prev_proc_total_jiffies)
                               ? (cur_jiffies - app->prev_proc_total_jiffies) : 0;
    double dt = (app->update_ms > 0) ? ((double)app->update_ms / 1000.0) : 1.0;

    DIR *d = opendir("/proc");
    if (!d) return;

    int count = 0;
    int total_threads = 0;
    uid_t my_uid = getuid();
    struct dirent *de;

    while ((de = readdir(d)) != NULL && count < HM_MAX_PROCS) {
        if (!isdigit((unsigned char)de->d_name[0])) continue;
        int pid = atoi(de->d_name);
        if (pid <= 0) continue;

        char pstat[64], buf[1024];
        snprintf(pstat, sizeof(pstat), "/proc/%d/stat", pid);
        if (!read_small_file(pstat, buf, sizeof(buf))) continue;

        char *lp = strchr(buf, '(');
        char *rp = strrchr(buf, ')');
        if (!lp || !rp || rp <= lp) continue;

        ProcEntry *pe = &app->procs[count];
        memset(pe, 0, sizeof(*pe));
        pe->pid = pid;

        size_t nlen = (size_t)(rp - lp - 1);
        if (nlen >= sizeof(pe->name)) nlen = sizeof(pe->name) - 1;
        memcpy(pe->name, lp + 1, nlen);
        pe->name[nlen] = '\0';

        char st_ch = 'S';
        int ppid = 0, nice_v = 0, threads = 1;
        unsigned long long utime = 0, stime = 0;
        long rss_pages = 0;
        long dummy_l; unsigned long long dummy_u;
        int parsed = sscanf(rp + 2,
            "%c %d %ld %ld %ld %ld %llu %llu %llu %llu %llu %llu %llu %ld %ld %ld %d %d %ld %llu %llu %ld",
            &st_ch, &ppid, &dummy_l, &dummy_l, &dummy_l, &dummy_l, &dummy_u,
            &dummy_u, &dummy_u, &dummy_u, &dummy_u, &utime, &stime,
            &dummy_l, &dummy_l, &dummy_l, &nice_v, &threads, &dummy_l, &dummy_u, &dummy_u, &rss_pages);
        if (parsed < 18) continue;

        pe->state_ch  = st_ch;
        pe->ppid      = ppid;
        pe->nice_val  = nice_v;
        pe->threads   = (threads > 0) ? threads : 1;
        pe->cpu_ticks = utime + stime;
        snprintf(pe->state_str, sizeof(pe->state_str), "%s", proc_state_label(st_ch));
        total_threads += pe->threads;

        long page_sz = sysconf(_SC_PAGESIZE);
        if (rss_pages > 0 && page_sz > 0) pe->mem_mb = ((double)rss_pages * (double)page_sz) / (1024.0 * 1024.0);

        char st_path[64];
        snprintf(st_path, sizeof(st_path), "/proc/%d/status", pid);
        FILE *sf = fopen(st_path, "r");
        if (sf) {
            char sl[256];
            while (fgets(sl, sizeof(sl), sf)) {
                if (strncmp(sl, "Uid:", 4) == 0) {
                    unsigned int u = 0;
                    if (sscanf(sl + 4, "%u", &u) == 1) pe->uid = (uid_t)u;
                } else if (strncmp(sl, "VmRSS:", 6) == 0) {
                    unsigned long long kb = 0;
                    if (sscanf(sl + 6, "%llu", &kb) == 1) pe->mem_mb = (double)kb / 1024.0;
                }
            }
            fclose(sf);
        }

        struct passwd *pw = getpwuid(pe->uid);
        if (pw && pw->pw_name) snprintf(pe->user, sizeof(pe->user), "%.63s", pw->pw_name);
        else snprintf(pe->user, sizeof(pe->user), "%u", (unsigned)pe->uid);

        char cp_path[64];
        snprintf(cp_path, sizeof(cp_path), "/proc/%d/cmdline", pid);
        FILE *cf = fopen(cp_path, "rb");
        if (cf) {
            size_t nr = fread(pe->cmdline, 1, sizeof(pe->cmdline) - 1, cf);
            fclose(cf);
            for (size_t i = 0; i < nr; i++) if (pe->cmdline[i] == '\0') pe->cmdline[i] = ' ';
            while (nr > 0 && pe->cmdline[nr - 1] == ' ') nr--;
            pe->cmdline[nr] = '\0';
        }
        if (!pe->cmdline[0]) snprintf(pe->cmdline, sizeof(pe->cmdline), "[%s]", pe->name);

        char ep_path[64];
        snprintf(ep_path, sizeof(ep_path), "/proc/%d/exe", pid);
        ssize_t rl = readlink(ep_path, pe->exe_path, sizeof(pe->exe_path) - 1);
        if (rl > 0) pe->exe_path[rl] = '\0';

        char io_path[64];
        snprintf(io_path, sizeof(io_path), "/proc/%d/io", pid);
        FILE *iof = fopen(io_path, "r");
        if (iof) {
            char il[128];
            unsigned long long rb = 0, wb = 0;
            while (fgets(il, sizeof(il), iof)) {
                if (strncmp(il, "read_bytes:", 11) == 0)  sscanf(il + 11, "%llu", &rb);
                else if (strncmp(il, "write_bytes:", 12) == 0) sscanf(il + 12, "%llu", &wb);
            }
            fclose(iof);
            pe->io_bytes = rb + wb;
        }

        const PrevProcSample *prev = find_prev_proc(app, pid);
        if (prev && djiff > 0 && pe->cpu_ticks >= prev->cpu_ticks) {
            unsigned long long dp = pe->cpu_ticks - prev->cpu_ticks;
            pe->cpu_pct = 100.0 * (double)dp / (double)djiff * (double)app->perf.logical_cores;
            if (pe->cpu_pct > 100.0 * app->perf.logical_cores) pe->cpu_pct = 100.0 * app->perf.logical_cores;
        }
        if (prev && pe->io_bytes >= prev->io_bytes && dt > 0.05) {
            pe->disk_kbps = ((double)(pe->io_bytes - prev->io_bytes) / 1024.0) / dt;
        }

        for (int k = 0; k < gui_cnt; k++) {
            if (gui_pids[k] == pid) { pe->is_gui_app = true; break; }
        }
        pe->is_system = (pe->uid != my_uid) || (pe->cmdline[0] == '[');

        count++;
    }
    closedir(d);

    app->proc_count = count;
    app->perf.total_procs   = count;
    app->perf.total_threads = total_threads;

    app->prev_proc_count = count;
    for (int i = 0; i < count; i++) {
        app->prev_procs[i].pid       = app->procs[i].pid;
        app->prev_procs[i].cpu_ticks = app->procs[i].cpu_ticks;
        app->prev_procs[i].io_bytes  = app->procs[i].io_bytes;
    }
    app->prev_proc_total_jiffies = cur_jiffies;
}

bool hm_proc_signal(int pid, int sig) {
    if (pid <= 1) return false;
    return (kill((pid_t)pid, sig) == 0);
}

bool hm_proc_set_nice(int pid, int nice_val) {
    if (pid <= 1) return false;
    return (setpriority(PRIO_PROCESS, (id_t)pid, nice_val) == 0);
}

void hm_open_file_location(const char *path) {
    if (!path || !path[0]) return;
    char dir[768];
    snprintf(dir, sizeof(dir), "%s", path);
    char *sl = strrchr(dir, '/');
    if (sl && sl != dir) *sl = '\0';
    else strcpy(dir, "/");

    if (access("/usr/bin/thunar", X_OK) == 0) {
        gchar *argv[] = { (gchar *)"/usr/bin/thunar", (gchar *)path, NULL };
        g_spawn_async(NULL, argv, NULL, G_SPAWN_SEARCH_PATH, NULL, NULL, NULL, NULL);
    } else {
        gchar *argv[] = { (gchar *)"xdg-open", (gchar *)dir, NULL };
        g_spawn_async(NULL, argv, NULL, G_SPAWN_SEARCH_PATH, NULL, NULL, NULL, NULL);
    }
}

static void parse_autostart_dir(MonApp *app, const char *dir, bool is_sys) {
    DIR *d = opendir(dir);
    if (!d) return;
    struct dirent *de;
    while ((de = readdir(d)) != NULL && app->startup_count < HM_MAX_STARTUP) {
        size_t l = strlen(de->d_name);
        if (l < 9 || strcmp(de->d_name + l - 8, ".desktop") != 0) continue;

        bool dup = false;
        for (int i = 0; i < app->startup_count; i++) {
            if (strcmp(app->startups[i].filename, de->d_name) == 0) { dup = true; break; }
        }
        if (dup) continue;

        char full[640];
        snprintf(full, sizeof(full), "%s/%s", dir, de->d_name);
        FILE *f = fopen(full, "r");
        if (!f) continue;

        StartupItem *it = &app->startups[app->startup_count];
        memset(it, 0, sizeof(*it));
        snprintf(it->filename,     sizeof(it->filename),     "%.159s", de->d_name);
        snprintf(it->desktop_path, sizeof(it->desktop_path), "%.639s", full);
        snprintf(it->name,         sizeof(it->name),         "%.127s", de->d_name);
        it->enabled   = true;
        it->is_system = is_sys;

        char ln[512];
        while (fgets(ln, sizeof(ln), f)) {
            ln[strcspn(ln, "\r\n")] = '\0';
            if (strncmp(ln, "Name=", 5) == 0 && ln[5])
                snprintf(it->name, sizeof(it->name), "%.127s", ln + 5);
            else if (strncmp(ln, "Exec=", 5) == 0 && ln[5])
                snprintf(it->exec_cmd, sizeof(it->exec_cmd), "%.511s", ln + 5);
            else if (strcasecmp(ln, "Hidden=true") == 0 || strcasecmp(ln, "X-GNOME-Autostart-enabled=false") == 0)
                it->enabled = false;
        }
        fclose(f);
        app->startup_count++;
    }
    closedir(d);
}

void hm_scan_startup(MonApp *app) {
    app->startup_count = 0;
    char user_dir[640];
    snprintf(user_dir, sizeof(user_dir), "%s/.config/autostart", app->home_dir);
    parse_autostart_dir(app, user_dir, false);
    parse_autostart_dir(app, "/etc/xdg/autostart", true);
}

bool hm_toggle_startup(MonApp *app, int idx) {
    if (idx < 0 || idx >= app->startup_count) return false;
    StartupItem *it = &app->startups[idx];
    bool new_en = !it->enabled;

    char udir[640], dst[820];
    snprintf(udir, sizeof(udir), "%s/.config", app->home_dir);           mkdir(udir, 0755);
    snprintf(udir, sizeof(udir), "%s/.config/autostart", app->home_dir); mkdir(udir, 0755);
    snprintf(dst,  sizeof(dst),  "%s/%s", udir, it->filename);

    GString *out = g_string_new(NULL);
    FILE *rf = fopen(it->desktop_path, "r");
    bool has_header = false;
    if (rf) {
        char ln[512];
        while (fgets(ln, sizeof(ln), rf)) {
            if (strncmp(ln, "[Desktop Entry]", 15) == 0) has_header = true;
            if (strncasecmp(ln, "Hidden=", 7) == 0 || strncasecmp(ln, "X-GNOME-Autostart-enabled=", 26) == 0)
                continue;
            g_string_append(out, ln);
        }
        fclose(rf);
    }
    if (!has_header) {
        g_string_printf(out, "[Desktop Entry]\nType=Application\nName=%s\nExec=%s\n", it->name, it->exec_cmd);
    }
    g_string_append_printf(out, "Hidden=%s\nX-GNOME-Autostart-enabled=%s\n",
                           new_en ? "false" : "true", new_en ? "true" : "false");

    FILE *wf = fopen(dst, "w");
    bool ok = false;
    if (wf) {
        fwrite(out->str, 1, out->len, wf);
        fclose(wf);
        it->enabled = new_en;
        it->is_system = false;
        snprintf(it->desktop_path, sizeof(it->desktop_path), "%.639s", dst);
        ok = true;
    }
    g_string_free(out, TRUE);
    return ok;
}

bool hm_add_startup_app(MonApp *app, const char *name, const char *exec_cmd) {
    if (!name || !name[0] || !exec_cmd || !exec_cmd[0]) return false;
    char udir[640], safe[96], dst[820];
    snprintf(udir, sizeof(udir), "%s/.config", app->home_dir);           mkdir(udir, 0755);
    snprintf(udir, sizeof(udir), "%s/.config/autostart", app->home_dir); mkdir(udir, 0755);

    size_t j = 0;
    for (size_t i = 0; name[i] && j + 1 < sizeof(safe); i++) {
        char c = name[i];
        safe[j++] = (isalnum((unsigned char)c) || c == '-' || c == '_') ? (char)tolower((unsigned char)c) : '-';
    }
    safe[j] = '\0';
    if (!safe[0]) strcpy(safe, "custom-app");
    snprintf(dst, sizeof(dst), "%s/%s.desktop", udir, safe);

    FILE *f = fopen(dst, "w");
    if (!f) return false;
    fprintf(f,
        "[Desktop Entry]\n"
        "Type=Application\n"
        "Name=%s\n"
        "Exec=%s\n"
        "Hidden=false\n"
        "X-GNOME-Autostart-enabled=true\n",
        name, exec_cmd);
    fclose(f);
    return true;
}

void hm_scan_services(MonApp *app) {
    app->service_count = 0;
    FILE *pf = popen("systemctl list-units --type=service --all --no-pager --no-legend --plain 2>/dev/null", "r");
    if (!pf) return;
    char ln[512];
    while (fgets(ln, sizeof(ln), pf) && app->service_count < HM_MAX_SERVICES) {
        ln[strcspn(ln, "\r\n")] = '\0';
        char unit[160] = "", load[32] = "", act[32] = "", sub[32] = "";
        int pos = 0;
        if (sscanf(ln, "%159s %31s %31s %31s %n", unit, load, act, sub, &pos) >= 4) {
            ServiceItem *sv = &app->services[app->service_count++];
            snprintf(sv->name,         sizeof(sv->name),         "%s", unit);
            snprintf(sv->active_state, sizeof(sv->active_state), "%s", act);
            snprintf(sv->sub_state,    sizeof(sv->sub_state),    "%s", sub);
            const char *desc = (pos > 0 && ln[pos]) ? (ln + pos) : "";
            while (*desc == ' ') desc++;
            snprintf(sv->desc, sizeof(sv->desc), "%.255s", desc);
        }
    }
    pclose(pf);
}

void hm_control_service(const char *unit, const char *action) {
    if (!unit || !unit[0] || !action || !action[0]) return;
    if (strcmp(action, "start") != 0 && strcmp(action, "stop") != 0 && strcmp(action, "restart") != 0) return;
    for (size_t i = 0; unit[i]; i++) {
        char c = unit[i];
        if (!isalnum((unsigned char)c) && c != '.' && c != '-' && c != '_' && c != '@') return;
    }
    if (access("/usr/bin/pkexec", X_OK) == 0) {
        gchar *argv[] = { (gchar *)"/usr/bin/pkexec", (gchar *)"systemctl", (gchar *)action, (gchar *)unit, NULL };
        g_spawn_async(NULL, argv, NULL, G_SPAWN_SEARCH_PATH, NULL, NULL, NULL, NULL);
    } else {
        gchar *argv[] = { (gchar *)"sudo", (gchar *)"-n", (gchar *)"systemctl", (gchar *)action, (gchar *)unit, NULL };
        g_spawn_async(NULL, argv, NULL, G_SPAWN_SEARCH_PATH, NULL, NULL, NULL, NULL);
    }
}
SYS_EOF

echo "=================================================================="
echo "  TASK MANAGER v1.0.0 PART 1/3 SAVED! (Makefile + SVG + Header + hm_sys.c)"
echo "=================================================================="
