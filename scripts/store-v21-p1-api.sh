#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
OVERLAY_DIR="$V2_DIR/overlay"
SRC_ST="$V2_DIR/src/hikmah-store"
[ -d "$SRC_ST" ] || { echo "[ERROR] $SRC_ST nahi mila!"; exit 1; }

sudo -v
mkdir -p "$OVERLAY_DIR/usr/local/bin"

echo "=================================================================="
echo "  HIKMAH STORE v2.1.0 — PART 1/2 (FULL FLATHUB API + SCREENSHOTS + ODRS)"
echo "=================================================================="

# 1. Install zero-dependency Flathub AppStream + Screenshots + ODRS Reviews helper
echo "[1/3] Installing /usr/local/bin/hikmah-flathub-api..."
cat << 'PY_API_EOF' > "$OVERLAY_DIR/usr/local/bin/hikmah-flathub-api"
#!/usr/bin/env python3
import concurrent.futures
import gzip
import hashlib
import json
import os
import re
import sys
import urllib.error
import urllib.request
import xml.etree.ElementTree as ET

APPSTREAM_PATHS = [
    "/var/lib/flatpak/appstream/flathub/x86_64/active/appstream.xml.gz",
    os.path.expanduser("~/.local/share/flatpak/appstream/flathub/x86_64/active/appstream.xml.gz"),
]
CACHE_DIR = os.path.expanduser("~/.cache/hikmah-store")
INDEX_TSV = os.path.join(CACHE_DIR, "flathub-index.tsv")
SHOTS_DIR = os.path.join(CACHE_DIR, "shots")

CAT_MAP = {
    "Network": "Internet", "WebBrowser": "Internet", "Email": "Internet",
    "InstantMessaging": "Internet", "Chat": "Internet",
    "AudioVideo": "Media & Graphics", "Audio": "Media & Graphics",
    "Video": "Media & Graphics", "Graphics": "Media & Graphics",
    "Photography": "Media & Graphics",
    "Office": "Productivity", "TextEditor": "Productivity",
    "Calendar": "Productivity", "Finance": "Productivity",
    "Education": "Productivity",
    "Development": "Developer", "IDE": "Developer", "Building": "Developer",
    "RevisionControl": "Developer", "Science": "Developer",
    "Game": "Games", "Emulator": "Games",
    "Utility": "Utilities", "System": "Utilities",
    "FileTools": "Utilities", "Archiving": "Utilities",
}

def clean_txt(s):
    if not s:
        return ""
    s = re.sub(r"<[^>]+>", " ", s)
    s = re.sub(r"[\t\r\n]+", " ", s)
    return re.sub(r"\s+", " ", s).strip()

def find_appstream():
    for p in APPSTREAM_PATHS:
        if os.path.isfile(p):
            return p
    return None

def map_category(cats):
    for c in cats:
        if c in CAT_MAP:
            return CAT_MAP[c]
    return "Utilities"

def parse_appstream_to_index(force=False):
    os.makedirs(CACHE_DIR, exist_ok=True)
    as_path = find_appstream()
    if not as_path:
        return []
    if not force and os.path.isfile(INDEX_TSV):
        if os.path.getmtime(INDEX_TSV) >= os.path.getmtime(as_path) and os.path.getsize(INDEX_TSV) > 2000:
            rows = []
            with open(INDEX_TSV, "r", encoding="utf-8", errors="ignore") as f:
                for ln in f:
                    parts = ln.rstrip("\n").split("\t")
                    if len(parts) >= 6:
                        rows.append(parts)
            if rows:
                return rows

    rows = []
    try:
        with gzip.open(as_path, "rb") as gz:
            for _, elem in ET.iterparse(gz, events=("end",)):
                if elem.tag != "component":
                    continue
                if elem.attrib.get("type", "") not in ("desktop", "desktop-application"):
                    elem.clear()
                    continue
                cid = name = summary = ""
                ver = "Flathub"
                cats, shots = [], []
                for ch in elem:
                    t = ch.tag
                    if t == "id" and ch.text:
                        cid = ch.text.strip()
                        if cid.endswith(".desktop"):
                            cid = cid[:-8]
                    elif t == "name" and not ch.attrib.get("{http://www.w3.org/XML/1998/namespace}lang"):
                        if ch.text:
                            name = clean_txt(ch.text)
                    elif t == "summary" and not ch.attrib.get("{http://www.w3.org/XML/1998/namespace}lang"):
                        if ch.text:
                            summary = clean_txt(ch.text)
                    elif t == "categories":
                        for c in ch:
                            if c.tag == "category" and c.text:
                                cats.append(c.text.strip())
                    elif t == "releases":
                        for rel in ch:
                            v = rel.attrib.get("version", "").strip()
                            if v:
                                ver = v
                                break
                    elif t == "screenshots":
                        for sh in ch:
                            best = ""
                            for im in sh:
                                if im.tag == "image" and im.text:
                                    u = im.text.strip()
                                    if u.startswith("http"):
                                        if not best or im.attrib.get("type") == "thumbnail":
                                            best = u
                            if best and len(shots) < 4:
                                shots.append(best)
                if cid and "." in cid and name:
                    rows.append([cid, name, map_category(cats), summary or "Flathub Linux application", ver, "|".join(shots)])
                elem.clear()
    except Exception:
        return []

    rows.sort(key=lambda r: r[1].lower())
    tmp = INDEX_TSV + ".tmp"
    with open(tmp, "w", encoding="utf-8") as out:
        for r in rows:
            out.write("\t".join(r[:6]) + "\n")
    os.replace(tmp, INDEX_TSV)
    return rows

def cmd_category(cat, offset, limit):
    rows = parse_appstream_to_index()
    cl = cat.lower()
    matched = [r for r in rows if cl == "all" or r[2].lower() == cl]
    print(f"TOTAL\t{len(matched)}")
    for r in matched[offset:offset + limit]:
        print("\t".join(r[:5]))

def cmd_search(query, limit):
    rows = parse_appstream_to_index()
    q = query.strip().lower()
    if not q:
        print("TOTAL\t0")
        return
    scored = []
    for r in rows:
        cid, name, cat, summ = r[0].lower(), r[1].lower(), r[2].lower(), r[3].lower()
        sc = 100 if name == q else 80 if name.startswith(q) else 60 if q in name else 45 if q in cid else 25 if q in summ else 15 if q in cat else 0
        if sc > 0:
            scored.append((sc, r))
    scored.sort(key=lambda x: (-x[0], x[1][1].lower()))
    print(f"TOTAL\t{len(scored)}")
    for _, r in scored[:limit]:
        print("\t".join(r[:5]))

def http_get_json(url, data=None, timeout=6):
    hdr = {"User-Agent": "HikmahStore/2.1 (Linux; Debian)", "Accept": "application/json"}
    if data is not None:
        hdr["Content-Type"] = "application/json; charset=utf-8"
        req = urllib.request.Request(url, data=json.dumps(data).encode("utf-8"), headers=hdr, method="POST")
    else:
        req = urllib.request.Request(url, headers=hdr, method="GET")
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8", errors="ignore"))

def download_shot(args):
    url, dst = args
    if os.path.isfile(dst) and os.path.getsize(dst) > 1024:
        return dst
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "HikmahStore/2.1"})
        with urllib.request.urlopen(req, timeout=7) as resp:
            blob = resp.read()
        if len(blob) > 512:
            tmp = dst + ".tmp"
            with open(tmp, "wb") as f:
                f.write(blob)
            os.replace(tmp, dst)
            return dst
    except Exception:
        pass
    return ""

def cmd_detail(app_id):
    os.makedirs(SHOTS_DIR, exist_ok=True)
    desc = ver = lic = ""
    shot_urls = []
    try:
        js = http_get_json(f"https://flathub.org/api/v2/appstream/{app_id}", timeout=6)
        if isinstance(js, dict):
            desc = clean_txt(js.get("description") or js.get("summary") or "")
            lic = clean_txt(js.get("project_license") or "")
            rels = js.get("releases") or []
            if rels and isinstance(rels, list) and isinstance(rels[0], dict):
                ver = clean_txt(rels[0].get("version") or "")
            for sh in (js.get("screenshots") or [])[:4]:
                if not isinstance(sh, dict):
                    continue
                sizes = sh.get("sizes") or []
                pick = ""
                if isinstance(sizes, list):
                    for sz in sizes:
                        if isinstance(sz, dict) and sz.get("src"):
                            w = int(sz.get("width") or 0)
                            if 480 <= w <= 900:
                                pick = sz["src"]
                                break
                    if not pick and sizes and isinstance(sizes[0], dict):
                        pick = sizes[0].get("src", "")
                elif isinstance(sizes, dict):
                    for k in ("624x351", "752x423", "1248x702"):
                        if k in sizes:
                            pick = sizes[k]
                            break
                    if not pick and sizes:
                        pick = next(iter(sizes.values()))
                if pick and pick.startswith("http"):
                    shot_urls.append(pick)
    except Exception:
        pass

    if not shot_urls:
        for r in parse_appstream_to_index():
            if r[0] == app_id and len(r) >= 6 and r[5]:
                shot_urls = [u for u in r[5].split("|") if u.startswith("http")][:4]
                break

    safe_id = re.sub(r"[^A-Za-z0-9._-]", "_", app_id)
    dl_jobs = [(u, os.path.join(SHOTS_DIR, f"{safe_id}_{i}.png")) for i, u in enumerate(shot_urls[:4])]
    local_shots = []
    if dl_jobs:
        with concurrent.futures.ThreadPoolExecutor(max_workers=4) as ex:
            for p in ex.map(download_shot, dl_jobs):
                if p:
                    local_shots.append(p)

    avg_stars, total_ratings, reviews = 0.0, 0, []
    try:
        rt = http_get_json(f"https://odrs.gnome.org/1.0/reviews/api/ratings/{app_id}", timeout=5)
        if not rt or not rt.get("total"):
            rt = http_get_json(f"https://odrs.gnome.org/1.0/reviews/api/ratings/{app_id}.desktop", timeout=5)
        if isinstance(rt, dict) and rt.get("total", 0) > 0:
            total_ratings = int(rt.get("total", 0))
            weighted = sum(i * int(rt.get(f"star{i}", 0)) for i in range(1, 6))
            avg_stars = round(weighted / float(total_ratings), 1)
    except Exception:
        pass

    try:
        uhash = hashlib.sha1(f"hikmah-os-{os.getenv('USER', 'user')}".encode()).hexdigest()
        revs = http_get_json("https://odrs.gnome.org/1.0/reviews/api/fetch", data={
            "app_id": app_id, "distro": "Debian", "locale": "en_US",
            "user_hash": uhash, "version": ver or "1.0", "limit": 6,
            "compat_ids": [f"{app_id}.desktop"]
        }, timeout=6)
        if isinstance(revs, list):
            for rv in revs:
                if not isinstance(rv, dict):
                    continue
                rating = int(rv.get("rating") or 0)
                stars = max(1, min(5, round(rating / 20.0))) if rating > 0 else 0
                user = clean_txt(rv.get("user_display") or "Linux User")
                summ = clean_txt(rv.get("summary") or "")
                body = clean_txt(rv.get("description") or "")
                if summ or body:
                    reviews.append((stars, user, summ, body))
                if len(reviews) >= 5:
                    break
            if total_ratings == 0 and reviews:
                total_ratings = len(reviews)
                avg_stars = round(sum(r[0] for r in reviews) / float(len(reviews)), 1)
    except Exception:
        pass

    if desc: print(f"DESC\t{desc[:1200]}")
    if ver:  print(f"VER\t{ver}")
    if lic:  print(f"LIC\t{lic}")
    print(f"RATING\t{avg_stars:.1f}\t{total_ratings}")
    for p in local_shots:
        print(f"SHOT\t{p}")
    for st, usr, sm, bd in reviews:
        print(f"REV\t{st}\t{usr}\t{sm}\t{bd[:320]}")

if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(1)
    c = sys.argv[1]
    if c == "index":
        rows = parse_appstream_to_index(force=(len(sys.argv) > 2 and sys.argv[2] == "--force"))
        print(f"COUNT\t{len(rows)}")
    elif c == "category" and len(sys.argv) >= 3:
        cmd_category(sys.argv[2], int(sys.argv[3]) if len(sys.argv) > 3 else 0, int(sys.argv[4]) if len(sys.argv) > 4 else 36)
    elif c == "search" and len(sys.argv) >= 3:
        cmd_search(sys.argv[2], int(sys.argv[3]) if len(sys.argv) > 3 else 60)
    elif c == "detail" and len(sys.argv) >= 3:
        cmd_detail(sys.argv[2])
PY_API_EOF
chmod 755 "$OVERLAY_DIR/usr/local/bin/hikmah-flathub-api"
sudo cp -f "$OVERLAY_DIR/usr/local/bin/hikmah-flathub-api" /usr/local/bin/hikmah-flathub-api

# 2. Update hikmah-store.h & hs_flathub.c -> v2.1.0
echo "[2/3] Writing hikmah-store.h & hs_flathub.c v2.1.0..."
cat << 'H_V21_EOF' > "$SRC_ST/hikmah-store.h"
#ifndef HIKMAH_STORE_H
#define HIKMAH_STORE_H

#define _GNU_SOURCE
#include <ctype.h>
#include <errno.h>
#include <gdk/gdkkeysyms.h>
#include <gtk/gtk.h>
#include <math.h>
#include <pthread.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#define HSTORE_VER            "2.1.0"
#define HSTORE_DEFAULT_ACCENT "#0078d7"
#define HSTORE_REPO_RAW       "https://raw.githubusercontent.com/cobragolem-tech/hikmahstore/main"
#define HSTORE_MAX_APPS       128
#define HSTORE_MAX_FP_APPS    512
#define HSTORE_MAX_PROT       64
#define HSTORE_MAX_SHOTS      4
#define HSTORE_MAX_REVIEWS    5

typedef enum {
    ST_IC_STORE = 0, ST_IC_ALL = 1, ST_IC_SYSTEM = 2, ST_IC_UTILS = 3,
    ST_IC_MEDIA = 4, ST_IC_INSTALLED = 5, ST_IC_UPDATES = 6, ST_IC_REFRESH = 7,
    ST_IC_SHIELD = 8, ST_IC_DOWNLOAD = 9, ST_IC_TRASH = 10, ST_IC_CHECK = 11
} StoreIconKind;

typedef struct {
    char id[64];
    char name[96];
    char version[32];
    char category[48];
    char desc[320];
    char hik_file[192];
    char deb_file[192];
    char size_str[32];
    char deps[256];
    bool installed;
    bool update_avail;
    bool is_protected;
    char installed_ver[32];

    bool is_flatpak;
    char flatpak_id[128];
    char license[64];
    char runtime[96];
} StoreAppEntry;

typedef struct {
    int stars;
    char user[64];
    char summary[128];
    char body[340];
} StoreReview;

typedef struct {
    bool loaded;
    char app_id[128];
    char full_desc[1280];
    char version[64];
    char download_size[64];
    char license[96];
    char runtime[128];
    double avg_stars;
    int total_ratings;
    char shot_paths[HSTORE_MAX_SHOTS][320];
    int shot_cnt;
    StoreReview reviews[HSTORE_MAX_REVIEWS];
    int rev_cnt;
} StoreDetailData;

typedef enum {
    NAV_DISCOVER  = 0,
    NAV_HIKMAH    = 1,
    NAV_INSTALLED = 2,
    NAV_UPDATES   = 3,
    NAV_COUNT     = 4
} StoreNavTab;

typedef struct {
    GtkWidget *win;
    GtkWidget *sidebar_btns[6];
    GtkWidget *search_entry;
    GtkWidget *btn_refresh;
    GtkWidget *btn_update_all;
    GtkWidget *lbl_header_title;
    GtkWidget *lbl_header_sub;
    GtkWidget *apps_flow;
    GtkWidget *status_bar;
    GtkWidget *lbl_status;
    GtkWidget *prog_bar;
    GtkCssProvider *css_prov;

    char home_dir[512];
    char sys_conf[640];
    char cache_dir[640];
    char local_store[640];
    bool sys_dark;
    char accent_hex[16];
    double acc_r, acc_g, acc_b;
    bool accent_is_light;

    char prot_pkgs[HSTORE_MAX_PROT][64];
    int prot_cnt;

    StoreAppEntry apps[HSTORE_MAX_APPS];
    int app_cnt;
    int active_cat;
    bool busy;
    char busy_pkg[128];
    char last_msg[256];

    StoreAppEntry fp_featured[64];
    int fp_feat_cnt;
    StoreAppEntry fp_installed[256];
    int fp_inst_cnt;
    StoreAppEntry fp_view[HSTORE_MAX_FP_APPS];
    int fp_view_cnt;
    int fp_view_total;
    int fp_cat_limit;
    int fp_index_total;

    bool search_mode;
    char search_query[128];

    int active_nav;
    int sub_cat;
    bool narrow_mode;
    bool drawer_open;
    bool in_detail;
    StoreAppEntry detail_entry;
    StoreDetailData detail_data;

    GtkWidget *root_overlay;
    GtkWidget *sidebar_box;
    GtkWidget *drawer_scrim;
    GtkWidget *btn_drawer_toggle;
    GtkWidget *hdr_wrap;
    GtkWidget *search_row;
    GtkWidget *search_back_row;
    GtkWidget *lbl_search_info;
    GtkWidget *cat_strip_scroll;
    GtkWidget *cat_strip_box;
    GtkWidget *cat_combo;
    GtkWidget *btn_load_more;
    GtkWidget *main_stack;
    GtkWidget *detail_box;
    GtkWidget *nav_count_lbls[NAV_COUNT];
} StoreApp;

GtkWidget *hstore_make_icon(StoreIconKind kind, int px);
GtkWidget *hstore_make_icon_btn(StoreIconKind kind, const char *text, int px);
GtkWidget *hstore_make_app_badge_icon(const StoreApp *app, const char *pkg_id, const char *category);

void hstore_load_theme(StoreApp *app);
void hstore_load_protected_list(StoreApp *app);
bool hstore_is_protected(const StoreApp *app, const char *pkg_id);
int  hstore_ver_cmp(const char *v1, const char *v2);
void hstore_refresh_installed_state(StoreApp *app);
bool hstore_fetch_catalog(StoreApp *app, char *err_buf, size_t err_n);
bool hstore_install_or_update(StoreApp *app, const StoreAppEntry *e, char *err_buf, size_t err_n);
bool hstore_remove_pkg(StoreApp *app, const StoreAppEntry *e, char *err_buf, size_t err_n);

bool hstore_flatpak_available(void);
void hstore_fp_build_index(StoreApp *app);
void hstore_fp_load_featured(StoreApp *app);
void hstore_fp_refresh_installed(StoreApp *app);
void hstore_fp_sync_flags_on_list(StoreApp *app, StoreAppEntry *arr, int cnt);
void hstore_fp_load_category(StoreApp *app, const char *cat, int limit);
void hstore_fp_search(StoreApp *app, const char *query);
bool hstore_fp_install_or_update(const StoreAppEntry *e, bool is_update, char *err_buf, size_t err_n);
bool hstore_fp_remove(const StoreAppEntry *e, char *err_buf, size_t err_n);
void hstore_fp_launch(const StoreAppEntry *e);
void hstore_fp_fetch_full_detail(const char *app_id, StoreDetailData *out);
GtkWidget *hstore_make_fp_icon(const StoreApp *app, const StoreAppEntry *e, int px);

#endif
H_V21_EOF

cat << 'FP_V21_EOF' > "$SRC_ST/hs_flathub.c"
#include "hikmah-store.h"

typedef struct { const char *id, *name, *cat, *desc; } FpCurated;

static const FpCurated g_recommended[] = {
    { "org.mozilla.firefox",             "Firefox",            "Internet",         "Fast, private open-source web browser from Mozilla" },
    { "com.brave.Browser",               "Brave Browser",      "Internet",         "Privacy-focused browser with built-in ad & tracker blocker" },
    { "org.telegram.desktop",            "Telegram Desktop",   "Internet",         "Fast, cloud-synced messaging for desktop" },
    { "org.videolan.VLC",                "VLC Media Player",   "Media & Graphics", "Plays almost any video, audio, or network stream" },
    { "com.obsproject.Studio",           "OBS Studio",         "Media & Graphics", "Free screen recording and live streaming studio" },
    { "org.gimp.GIMP",                   "GIMP",               "Media & Graphics", "Pro-grade open-source image editor" },
    { "org.kde.krita",                   "Krita",              "Media & Graphics", "Digital painting, illustration & 2D animation" },
    { "org.inkscape.Inkscape",           "Inkscape",           "Media & Graphics", "Vector graphics editor for logos, icons & UI" },
    { "org.libreoffice.LibreOffice",     "LibreOffice",        "Productivity",     "Complete office suite: Writer, Calc, Impress & PDF" },
    { "md.obsidian.Obsidian",            "Obsidian",           "Productivity",     "Private local-first Markdown notes & knowledge base" },
    { "com.visualstudio.code",           "Visual Studio Code", "Developer",        "Code editor with Git, debugging & extensions" },
    { "org.localsend.localsend_app",     "LocalSend",          "Utilities",        "Share files offline over Wi-Fi (Android / iOS / PC)" },
    { "com.bitwarden.desktop",           "Bitwarden",          "Utilities",        "Open-source password manager & encrypted vault" },
    { "com.github.tchx84.Flatseal",      "Flatseal",           "Utilities",        "Manage permissions cleanly for all Flatpak apps" },
    { "com.valvesoftware.Steam",         "Steam",              "Games",            "PC gaming store, launcher & Proton hub" }
};

bool hstore_flatpak_available(void) {
    return (access("/usr/bin/flatpak", X_OK) == 0 || access("/bin/flatpak", X_OK) == 0);
}

static void trim_nl(char *s) {
    if (!s) return;
    size_t l = strlen(s);
    while (l > 0 && (s[l - 1] == '\n' || s[l - 1] == '\r' || s[l - 1] == ' ' || s[l - 1] == '\t'))
        s[--l] = '\0';
}

void hstore_fp_build_index(StoreApp *app) {
    app->fp_index_total = 0;
    if (access("/usr/local/bin/hikmah-flathub-api", X_OK) != 0) return;
    FILE *fp = popen("/usr/local/bin/hikmah-flathub-api index 2>/dev/null", "r");
    if (!fp) return;
    char ln[128];
    if (fgets(ln, sizeof(ln), fp) && strncmp(ln, "COUNT\t", 6) == 0)
        app->fp_index_total = atoi(ln + 6);
    pclose(fp);
}

void hstore_fp_load_featured(StoreApp *app) {
    app->fp_feat_cnt = 0;
    size_t n = sizeof(g_recommended) / sizeof(g_recommended[0]);
    for (size_t i = 0; i < n && app->fp_feat_cnt < 64; i++) {
        StoreAppEntry *e = &app->fp_featured[app->fp_feat_cnt++];
        memset(e, 0, sizeof(*e));
        e->is_flatpak = true;
        snprintf(e->flatpak_id, sizeof(e->flatpak_id), "%s", g_recommended[i].id);
        snprintf(e->id,         sizeof(e->id),         "%.63s", g_recommended[i].id);
        snprintf(e->name,       sizeof(e->name),       "%s", g_recommended[i].name);
        snprintf(e->category,   sizeof(e->category),   "%s", g_recommended[i].cat);
        snprintf(e->desc,       sizeof(e->desc),       "%s", g_recommended[i].desc);
        snprintf(e->version,    sizeof(e->version),    "Flathub");
    }
    hstore_fp_sync_flags_on_list(app, app->fp_featured, app->fp_feat_cnt);
}

static StoreAppEntry *find_inst_fp(StoreApp *app, const char *fp_id) {
    for (int i = 0; i < app->fp_inst_cnt; i++)
        if (strcmp(app->fp_installed[i].flatpak_id, fp_id) == 0) return &app->fp_installed[i];
    return NULL;
}

void hstore_fp_sync_flags_on_list(StoreApp *app, StoreAppEntry *arr, int cnt) {
    for (int i = 0; i < cnt; i++) {
        StoreAppEntry *in = find_inst_fp(app, arr[i].flatpak_id);
        if (in) {
            arr[i].installed = true;
            arr[i].update_avail = in->update_avail;
            snprintf(arr[i].installed_ver, sizeof(arr[i].installed_ver), "%.31s", in->installed_ver);
            if (in->version[0] && strcmp(in->version, "Flathub") != 0)
                snprintf(arr[i].version, sizeof(arr[i].version), "%.31s", in->version);
        } else {
            arr[i].installed = false;
            arr[i].update_avail = false;
            arr[i].installed_ver[0] = '\0';
        }
    }
}

void hstore_fp_refresh_installed(StoreApp *app) {
    app->fp_inst_cnt = 0;
    if (!hstore_flatpak_available()) return;

    FILE *fp = popen("flatpak list --app --columns=application,version,name,description 2>/dev/null", "r");
    if (fp) {
        char line[768];
        while (fgets(line, sizeof(line), fp) && app->fp_inst_cnt < 256) {
            trim_nl(line);
            if (!line[0]) continue;
            char *t1 = strchr(line, '\t'); if (!t1) continue; *t1++ = '\0';
            char *t2 = strchr(t1, '\t');
            char *ver = t1, *name = line, *desc = "";
            if (t2) {
                *t2++ = '\0'; name = t2;
                char *t3 = strchr(t2, '\t');
                if (t3) { *t3++ = '\0'; desc = t3; }
            }
            StoreAppEntry *e = &app->fp_installed[app->fp_inst_cnt++];
            memset(e, 0, sizeof(*e));
            e->is_flatpak = true; e->installed = true;
            snprintf(e->flatpak_id,    sizeof(e->flatpak_id),    "%.127s", line);
            snprintf(e->id,            sizeof(e->id),            "%.63s",  line);
            snprintf(e->name,          sizeof(e->name),          "%.95s",  name[0] ? name : line);
            snprintf(e->category,      sizeof(e->category),      "Flatpak");
            snprintf(e->desc,          sizeof(e->desc),          "%.319s", desc[0] ? desc : "Installed Flatpak application");
            snprintf(e->installed_ver, sizeof(e->installed_ver), "%.31s",  ver[0] ? ver : "installed");
            snprintf(e->version,       sizeof(e->version),       "%.31s",  ver[0] ? ver : "Flatpak");
        }
        pclose(fp);
    }

    FILE *up = popen("flatpak remote-ls --updates --app --columns=application,version 2>/dev/null", "r");
    if (up) {
        char line[256];
        while (fgets(line, sizeof(line), up)) {
            trim_nl(line);
            if (!line[0]) continue;
            char *tab = strchr(line, '\t'); char *nver = "";
            if (tab) { *tab++ = '\0'; nver = tab; }
            StoreAppEntry *e = find_inst_fp(app, line);
            if (e) { e->update_avail = true; if (nver[0]) snprintf(e->version, sizeof(e->version), "%.31s", nver); }
        }
        pclose(up);
    }

    hstore_fp_sync_flags_on_list(app, app->fp_featured, app->fp_feat_cnt);
    hstore_fp_sync_flags_on_list(app, app->fp_view,     app->fp_view_cnt);
}

static void parse_api_rows_into_view(StoreApp *app, FILE *fp) {
    app->fp_view_cnt = 0;
    app->fp_view_total = 0;
    if (!fp) return;
    char line[1024];
    while (fgets(line, sizeof(line), fp)) {
        trim_nl(line);
        if (!line[0]) continue;
        if (strncmp(line, "TOTAL\t", 6) == 0) { app->fp_view_total = atoi(line + 6); continue; }
        if (app->fp_view_cnt >= HSTORE_MAX_FP_APPS) continue;
        char *p1 = strchr(line, '\t'); if (!p1) continue; *p1++ = '\0';
        char *p2 = strchr(p1,   '\t'); if (!p2) continue; *p2++ = '\0';
        char *p3 = strchr(p2,   '\t'); if (!p3) continue; *p3++ = '\0';
        char *p4 = strchr(p3,   '\t');
        char *ver = "Flathub";
        if (p4) { *p4++ = '\0'; if (*p4) ver = p4; }
        StoreAppEntry *e = &app->fp_view[app->fp_view_cnt++];
        memset(e, 0, sizeof(*e));
        e->is_flatpak = true;
        snprintf(e->flatpak_id, sizeof(e->flatpak_id), "%.127s", line);
        snprintf(e->id,         sizeof(e->id),         "%.63s",  line);
        snprintf(e->name,       sizeof(e->name),       "%.95s",  p1);
        snprintf(e->category,   sizeof(e->category),   "%.47s",  p2);
        snprintf(e->desc,       sizeof(e->desc),       "%.319s", p3);
        snprintf(e->version,    sizeof(e->version),    "%.31s",  ver);
    }
    hstore_fp_sync_flags_on_list(app, app->fp_view, app->fp_view_cnt);
}

void hstore_fp_load_category(StoreApp *app, const char *cat, int limit) {
    if (limit < 12) limit = 36;
    if (limit > HSTORE_MAX_FP_APPS) limit = HSTORE_MAX_FP_APPS;
    gchar *qc = g_shell_quote(cat ? cat : "All");
    gchar *cmd = g_strdup_printf("/usr/local/bin/hikmah-flathub-api category %s 0 %d 2>/dev/null", qc, limit);
    g_free(qc);
    FILE *fp = popen(cmd, "r");
    g_free(cmd);
    parse_api_rows_into_view(app, fp);
    if (fp) pclose(fp);
}

void hstore_fp_search(StoreApp *app, const char *query) {
    app->fp_view_cnt = 0; app->fp_view_total = 0;
    if (!query || !query[0]) return;
    gchar *q = g_shell_quote(query);
    if (access("/usr/local/bin/hikmah-flathub-api", X_OK) == 0) {
        gchar *cmd = g_strdup_printf("/usr/local/bin/hikmah-flathub-api search %s 60 2>/dev/null", q);
        FILE *fp = popen(cmd, "r"); g_free(cmd);
        parse_api_rows_into_view(app, fp);
        if (fp) pclose(fp);
    }
    if (app->fp_view_cnt == 0 && hstore_flatpak_available()) {
        gchar *cmd = g_strdup_printf(
            "flatpak search --columns=application,name,description,version %s 2>/dev/null | head -n 45", q);
        FILE *fp = popen(cmd, "r"); g_free(cmd);
        if (fp) {
            char line[768];
            while (fgets(line, sizeof(line), fp) && app->fp_view_cnt < HSTORE_MAX_FP_APPS) {
                trim_nl(line);
                if (!line[0] || strstr(line, "No matches found")) continue;
                char *t1 = strchr(line, '\t'); if (!t1) continue; *t1++ = '\0';
                char *name = t1, *desc = "", *ver = "Flathub";
                char *t2 = strchr(t1, '\t');
                if (t2) {
                    *t2++ = '\0'; desc = t2;
                    char *t3 = strchr(t2, '\t');
                    if (t3) { *t3++ = '\0'; if (*t3) ver = t3; }
                }
                if (!strchr(line, '.')) continue;
                StoreAppEntry *e = &app->fp_view[app->fp_view_cnt++];
                memset(e, 0, sizeof(*e));
                e->is_flatpak = true;
                snprintf(e->flatpak_id, sizeof(e->flatpak_id), "%.127s", line);
                snprintf(e->id,         sizeof(e->id),         "%.63s",  line);
                snprintf(e->name,       sizeof(e->name),       "%.95s",  name);
                snprintf(e->category,   sizeof(e->category),   "App");
                snprintf(e->desc,       sizeof(e->desc),       "%.319s", desc);
                snprintf(e->version,    sizeof(e->version),    "%.31s",  ver);
            }
            pclose(fp);
            app->fp_view_total = app->fp_view_cnt;
            hstore_fp_sync_flags_on_list(app, app->fp_view, app->fp_view_cnt);
        }
    }
    g_free(q);
}

bool hstore_fp_install_or_update(const StoreAppEntry *e, bool is_update, char *err_buf, size_t err_n) {
    if (!e || !e->flatpak_id[0]) return false;
    gchar *qid = g_shell_quote(e->flatpak_id);
    gchar *cmd = is_update
        ? g_strdup_printf("flatpak update -y --noninteractive %s 2>&1", qid)
        : g_strdup_printf("flatpak install -y --noninteractive flathub %s 2>&1", qid);
    g_free(qid);
    FILE *fp = popen(cmd, "r"); g_free(cmd);
    if (!fp) { snprintf(err_buf, err_n, "Failed to start flatpak"); return false; }
    char last[256] = "", line[256];
    while (fgets(line, sizeof(line), fp)) { trim_nl(line); if (line[0]) snprintf(last, sizeof(last), "%.255s", line); }
    int st = pclose(fp);
    bool ok = (WIFEXITED(st) && WEXITSTATUS(st) == 0);
    if (!ok) snprintf(err_buf, err_n, "%s", last[0] ? last : "Flatpak install/update failed");
    return ok;
}

bool hstore_fp_remove(const StoreAppEntry *e, char *err_buf, size_t err_n) {
    if (!e || !e->flatpak_id[0]) return false;
    gchar *qid = g_shell_quote(e->flatpak_id);
    gchar *cmd = g_strdup_printf("flatpak uninstall -y --noninteractive %s 2>&1", qid);
    g_free(qid);
    FILE *fp = popen(cmd, "r"); g_free(cmd);
    if (!fp) { snprintf(err_buf, err_n, "Failed to start flatpak uninstall"); return false; }
    char last[256] = "", line[256];
    while (fgets(line, sizeof(line), fp)) { trim_nl(line); if (line[0]) snprintf(last, sizeof(last), "%.255s", line); }
    int st = pclose(fp);
    bool ok = (WIFEXITED(st) && WEXITSTATUS(st) == 0);
    if (!ok) snprintf(err_buf, err_n, "%s", last[0] ? last : "Flatpak uninstall failed");
    return ok;
}

void hstore_fp_launch(const StoreAppEntry *e) {
    if (!e || !e->flatpak_id[0]) return;
    gchar *argv[] = { (gchar *)"flatpak", (gchar *)"run", (gchar *)e->flatpak_id, NULL };
    g_spawn_async(NULL, argv, NULL, G_SPAWN_SEARCH_PATH, NULL, NULL, NULL, NULL);
}

void hstore_fp_fetch_full_detail(const char *app_id, StoreDetailData *out) {
    memset(out, 0, sizeof(*out));
    if (!app_id || !app_id[0]) return;
    snprintf(out->app_id, sizeof(out->app_id), "%.127s", app_id);
    gchar *q = g_shell_quote(app_id);

    if (hstore_flatpak_available()) {
        gchar *cmd = g_strdup_printf("flatpak remote-info flathub %s 2>/dev/null", q);
        FILE *fp = popen(cmd, "r"); g_free(cmd);
        if (fp) {
            char ln[320];
            while (fgets(ln, sizeof(ln), fp)) {
                trim_nl(ln);
                char *p = ln; while (*p == ' ' || *p == '\t') p++;
                if (strncmp(p, "Version:", 8) == 0)       { p += 8; while (*p == ' ') p++; snprintf(out->version, sizeof(out->version), "%.63s", p); }
                else if (strncmp(p, "Download:", 9) == 0) { p += 9; while (*p == ' ') p++; snprintf(out->download_size, sizeof(out->download_size), "%.63s", p); }
                else if (strncmp(p, "License:", 8) == 0)  { p += 8; while (*p == ' ') p++; snprintf(out->license, sizeof(out->license), "%.95s", p); }
                else if (strncmp(p, "Runtime:", 8) == 0)  { p += 8; while (*p == ' ') p++; snprintf(out->runtime, sizeof(out->runtime), "%.127s", p); }
            }
            pclose(fp);
        }
    }

    if (access("/usr/local/bin/hikmah-flathub-api", X_OK) == 0) {
        gchar *cmd = g_strdup_printf("/usr/local/bin/hikmah-flathub-api detail %s 2>/dev/null", q);
        FILE *fp = popen(cmd, "r"); g_free(cmd);
        if (fp) {
            char ln[1500];
            while (fgets(ln, sizeof(ln), fp)) {
                trim_nl(ln);
                if (strncmp(ln, "DESC\t", 5) == 0)      snprintf(out->full_desc, sizeof(out->full_desc), "%.1279s", ln + 5);
                else if (strncmp(ln, "VER\t", 4) == 0 && !out->version[0]) snprintf(out->version, sizeof(out->version), "%.63s", ln + 4);
                else if (strncmp(ln, "LIC\t", 4) == 0 && !out->license[0]) snprintf(out->license, sizeof(out->license), "%.95s", ln + 4);
                else if (strncmp(ln, "RATING\t", 7) == 0) sscanf(ln + 7, "%lf\t%d", &out->avg_stars, &out->total_ratings);
                else if (strncmp(ln, "SHOT\t", 5) == 0 && out->shot_cnt < HSTORE_MAX_SHOTS)
                    snprintf(out->shot_paths[out->shot_cnt++], 320, "%.319s", ln + 5);
                else if (strncmp(ln, "REV\t", 4) == 0 && out->rev_cnt < HSTORE_MAX_REVIEWS) {
                    char *s1 = ln + 4;
                    char *s2 = strchr(s1, '\t'); if (!s2) continue; *s2++ = '\0';
                    char *s3 = strchr(s2, '\t'); if (!s3) continue; *s3++ = '\0';
                    char *s4 = strchr(s3, '\t');
                    StoreReview *rv = &out->reviews[out->rev_cnt++];
                    rv->stars = atoi(s1);
                    snprintf(rv->user, sizeof(rv->user), "%.63s", s2);
                    if (s4) { *s4++ = '\0'; snprintf(rv->summary, sizeof(rv->summary), "%.127s", s3); snprintf(rv->body, sizeof(rv->body), "%.339s", s4); }
                    else    { snprintf(rv->summary, sizeof(rv->summary), "%.127s", s3); rv->body[0] = '\0'; }
                }
            }
            pclose(fp);
        }
    }
    g_free(q);
    out->loaded = true;
}

GtkWidget *hstore_make_fp_icon(const StoreApp *app, const StoreAppEntry *e, int px) {
    if (e && e->flatpak_id[0]) {
        const char *dirs[] = {
            "/var/lib/flatpak/appstream/flathub/x86_64/active/icons/128x128",
            "/var/lib/flatpak/appstream/flathub/x86_64/active/icons/64x64",
            "/var/lib/flatpak/exports/share/icons/hicolor/128x128/apps",
            "/var/lib/flatpak/exports/share/icons/hicolor/scalable/apps"
        };
        char path[512];
        for (size_t i = 0; i < sizeof(dirs) / sizeof(dirs[0]); i++) {
            snprintf(path, sizeof(path), "%s/%s.png", dirs[i], e->flatpak_id);
            if (access(path, R_OK) == 0) {
                GdkPixbuf *pb = gdk_pixbuf_new_from_file_at_scale(path, px, px, TRUE, NULL);
                if (pb) { GtkWidget *img = gtk_image_new_from_pixbuf(pb); g_object_unref(pb); return img; }
            }
            snprintf(path, sizeof(path), "%s/%s.svg", dirs[i], e->flatpak_id);
            if (access(path, R_OK) == 0) {
                GdkPixbuf *pb = gdk_pixbuf_new_from_file_at_scale(path, px, px, TRUE, NULL);
                if (pb) { GtkWidget *img = gtk_image_new_from_pixbuf(pb); g_object_unref(pb); return img; }
            }
        }
    }
    return hstore_make_app_badge_icon(app, e ? e->id : "", e ? e->category : "Utilities");
}
FP_V21_EOF

# 3. Build local full Flathub index right now (~2,800+ apps!)
echo "[3/3] Indexing full local Flathub AppStream catalog..."
/usr/local/bin/hikmah-flathub-api index --force || true
echo "=================================================================="
echo "  HIKMAH STORE v2.1.0 PART 1/2 READY!"
echo "  Reply 'part 2' -> Fixed Grid + Screenshots + ODRS Reviews + Build!"
echo "=================================================================="
