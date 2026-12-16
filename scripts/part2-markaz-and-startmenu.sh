#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
STORE_DIR="$HOME/hikmahstore"
DEB_OUT_DIR="$V2_DIR/out/debs"
SCRIPTS_DIR="$V2_DIR/scripts"
SRC_MKZ="$V2_DIR/src/markaz"

WORK="/tmp/hikmah-part2-$$"
cleanup() { set +e; rm -rf "$WORK" /tmp/hikmah-p2-*.deb 2>/dev/null || true; }
trap cleanup EXIT
mkdir -p "$WORK" "$DEB_OUT_DIR" "$STORE_DIR/deb"

sudo -v
echo "=================================================================="
echo "  HIKMAH OS 2.0 — PART 2: START MENU GUTTER + MARKAZ UPGRADE"
echo "=================================================================="

# ==============================================================================
# 1. START MENU POWER POPUP LEFT-GUTTER FIX (Switch user / Log off / Shut down)
# ==============================================================================
echo "[1/4] Locating & fixing Start Menu Power Popup left gutter (14px clean padding)..."
PWR_FILE=$(grep -rli "Switch user" "$V2_DIR/src" "$STORE_DIR/apps" 2>/dev/null | grep '\.c$' | head -n 1 || true)

if [ -n "$PWR_FILE" ] && [ -f "$PWR_FILE" ]; then
    echo "  [FOUND] Power menu source: $PWR_FILE"
    PWR_DIR=$(dirname "$PWR_FILE")
    python3 - "$PWR_FILE" << 'PY_PWR_GUTTER'
import re, sys

p = sys.argv[1]
s = open(p).read()
orig = s

def add_no_gutter(m):
    indent, var = m.group(1), m.group(2)
    return m.group(0) + f"\n{indent}gtk_menu_set_reserve_toggle_size(GTK_MENU({var}), FALSE);"

if "gtk_menu_set_reserve_toggle_size" not in s:
    s = re.sub(
        r'^([ \t]*)(?:GtkWidget\s*\*\s*)?([A-Za-z_][A-Za-z0-9_]*)\s*=\s*gtk_menu_new\s*\(\s*\)\s*;',
        add_no_gutter, s, flags=re.M
    )

s = re.sub(
    r'(menu(?:item)?[^{]*\{[^}]*?padding\s*:\s*\d+px\s+\d+px\s+\d+px\s+)(?:2[4-9]|[3-9]\d)px',
    r'\g<1>14px', s, flags=re.S
)

if "hs-pwr-tight" not in s and "Switch user" in s:
    idx = s.find("Switch user")
    fn_start = s.rfind("gtk_menu_new()", 0, idx)
    if fn_start != -1:
        line_start = s.rfind("\n", 0, fn_start) + 1
        line_end = s.find("\n", fn_start)
        mvar = re.search(r'(?:GtkWidget\s*\*\s*)?([A-Za-z_][A-Za-z0-9_]*)\s*=\s*gtk_menu_new', s[line_start:line_end])
        if mvar:
            v = mvar.group(1)
            inject = (
                f"\n    gtk_menu_set_reserve_toggle_size(GTK_MENU({v}), FALSE);\n"
                f"    gtk_style_context_add_class(gtk_widget_get_style_context({v}), \"hs-pwr-tight\");\n"
                f"    {{ static gboolean _pwr_css = FALSE; if (!_pwr_css) {{\n"
                f"        _pwr_css = TRUE;\n"
                f"        GtkCssProvider *_cp = gtk_css_provider_new();\n"
                f"        gtk_css_provider_load_from_data(_cp,\n"
                f"            \"menu.hs-pwr-tight {{ padding: 5px 0; }}\\n\"\n"
                f"            \"menu.hs-pwr-tight > menuitem {{ padding: 7px 16px 7px 14px; margin: 0; }}\\n\"\n"
                f"            \"menu.hs-pwr-tight > menuitem > box {{ margin: 0; padding: 0; }}\\n\"\n"
                f"            \"menu.hs-pwr-tight > separator {{ margin: 4px 12px; }}\\n\", -1, NULL);\n"
                f"        GdkScreen *_sc = gdk_screen_get_default();\n"
                f"        if (_sc) gtk_style_context_add_provider_for_screen(_sc, GTK_STYLE_PROVIDER(_cp), GTK_STYLE_PROVIDER_PRIORITY_USER + 40);\n"
                f"        g_object_unref(_cp);\n"
                f"    }} }}\n"
            )
            s = s[:line_end] + inject + s[line_end:]

if s != orig:
    open(p, "w").write(s)
    print("  [OK] Patched power menu left gutter -> clean 14px padding!")
else:
    print("  [INFO] Power menu already patched.")
PY_PWR_GUTTER

    if [ -f "$PWR_DIR/Makefile" ]; then
        make -C "$PWR_DIR" clean >/dev/null && make -C "$PWR_DIR"
        for bin in hikmah-startmenu hikmah-taskbar hikmah-shell hikmah-controlcenter; do
            if [ -x "$PWR_DIR/$bin" ]; then
                pkill -u "$USER" -x "$bin" 2>/dev/null || true
                sleep 0.2
                sudo cp -f "$PWR_DIR/$bin" "/usr/bin/$bin"
                sudo chmod 755 "/usr/bin/$bin"
                echo "  [OK] Rebuilt & installed /usr/bin/$bin"
                if [ "$bin" = "hikmah-taskbar" ]; then
                    nohup env GDK_BACKEND=x11 /usr/bin/hikmah-taskbar >/tmp/hikmah-taskbar.log 2>&1 </dev/null &
                    disown
                fi
            fi
        done
    fi
else
    echo "  [WARN] 'Switch user' source not found in $V2_DIR/src — applying GTK3 CSS fallback!"
    mkdir -p "$HOME/.config/gtk-3.0"
    if ! grep -q "hikmah-menu-gutter-fix" "$HOME/.config/gtk-3.0/gtk.css" 2>/dev/null; then
        cat << 'CSS_GUT' >> "$HOME/.config/gtk-3.0/gtk.css"

/* hikmah-menu-gutter-fix */
menu > menuitem { padding-left: 14px; padding-right: 16px; }
CSS_GUT
    fi
fi

# ==============================================================================
# 2. MARKAZ TERMINAL UPGRADE (Drag-Scroll Selection Fix + Enhanced Context Menu)
# ==============================================================================
echo ""
echo "[2/4] Upgrading Markaz Terminal (Continuous Drag-Scroll Selection + Enhanced Menu)..."
[ -f "$SRC_MKZ/markaz.c" ] || { echo "[ERROR] $SRC_MKZ/markaz.c not found!"; exit 1; }

python3 - "$SRC_MKZ/markaz.c" << 'PY_MKZ_UPG'
import re, sys

p = sys.argv[1]
s = open(p).read()

if "mkz_drag_autoscroll_tick" in s:
    print("  [OK] markaz.c already upgraded.")
    sys.exit(0)

m_act = re.search(r'static\s+VteTerminal\s*\*\s*([A-Za-z_][A-Za-z0-9_]*)\s*\(\s*MarkazApp\s*\*', s)
act_fn = m_act.group(1) if m_act else "get_active_terminal"
m_win = re.search(r'GtkWidget\s*\*\s*(window|win)\s*;', s)
win_fld = m_win.group(1) if m_win else "window"
print(f"  [INFO] Detected Markaz helpers: {act_fn}(), app->{win_fld}")

helpers = f'''
/* ==================== MARKAZ ENHANCED ACTIONS & CONTINUOUS DRAG-SCROLL ==================== */
static void mkz_get_term_cwd(VteTerminal *term, char *out, size_t n) {{
    out[0] = '\\0';
    if (!term) {{ snprintf(out, n, "%s", g_get_home_dir()); return; }}
    const char *uri = vte_terminal_get_current_directory_uri(term);
    if (uri && uri[0]) {{
        gchar *path = g_filename_from_uri(uri, NULL, NULL);
        if (path && path[0]) {{
            snprintf(out, n, "%s", path);
            g_free(path);
            return;
        }}
        if (path) g_free(path);
    }}
    GPid pid = (GPid)GPOINTER_TO_INT(g_object_get_data(G_OBJECT(term), "mkz-child-pid"));
    if (pid > 0) {{
        char proc_cwd[64];
        snprintf(proc_cwd, sizeof(proc_cwd), "/proc/%d/cwd", (int)pid);
        ssize_t len = readlink(proc_cwd, out, n - 1);
        if (len > 0) {{ out[len] = '\\0'; return; }}
    }}
    snprintf(out, n, "%s", g_get_home_dir());
}}

static void ctx_new_window(GtkMenuItem *item, gpointer data) {{
    (void)item;
    MarkazApp *app = (MarkazApp *)data;
    VteTerminal *term = {act_fn}(app);
    char cwd[512];
    mkz_get_term_cwd(term, cwd, sizeof(cwd));
    gchar *argv[] = {{ (gchar *)"/usr/bin/markaz", NULL }};
    g_spawn_async(cwd[0] ? cwd : NULL, argv, NULL, G_SPAWN_SEARCH_PATH, NULL, NULL, NULL, NULL);
}}

static void ctx_open_fm_here(GtkMenuItem *item, gpointer data) {{
    (void)item;
    MarkazApp *app = (MarkazApp *)data;
    VteTerminal *term = {act_fn}(app);
    char cwd[512];
    mkz_get_term_cwd(term, cwd, sizeof(cwd));
    gchar *q = g_shell_quote(cwd[0] ? cwd : g_get_home_dir());
    gchar *cmd = g_strdup_printf("nautilus --new-window %s >/dev/null 2>&1 &", q);
    gchar *argv[] = {{ (gchar *)"/bin/sh", (gchar *)"-c", cmd, NULL }};
    g_spawn_async(NULL, argv, NULL, G_SPAWN_SEARCH_PATH, NULL, NULL, NULL, NULL);
    g_free(cmd);
    g_free(q);
}}

static void ctx_toggle_fullscreen(GtkMenuItem *item, gpointer data) {{
    (void)item;
    MarkazApp *app = (MarkazApp *)data;
    if (!app || !app->{win_fld}) return;
    GdkWindow *gw = gtk_widget_get_window(app->{win_fld});
    gboolean is_fs = gw && (gdk_window_get_state(gw) & GDK_WINDOW_STATE_FULLSCREEN);
    if (is_fs) gtk_window_unfullscreen(GTK_WINDOW(app->{win_fld}));
    else       gtk_window_fullscreen(GTK_WINDOW(app->{win_fld}));
}}

static void ctx_toggle_readonly(GtkMenuItem *item, gpointer data) {{
    (void)item;
    MarkazApp *app = (MarkazApp *)data;
    VteTerminal *term = {act_fn}(app);
    if (!term) return;
    gboolean en = vte_terminal_get_input_enabled(term);
    vte_terminal_set_input_enabled(term, !en);
}}

static void ctx_send_sigint(GtkMenuItem *item, gpointer data) {{
    (void)item;
    MarkazApp *app = (MarkazApp *)data;
    VteTerminal *term = {act_fn}(app);
    if (!term) return;
    vte_terminal_feed_child(term, "\\x03", 1);
}}

static void ctx_save_output(GtkMenuItem *item, gpointer data) {{
    (void)item;
    MarkazApp *app = (MarkazApp *)data;
    VteTerminal *term = {act_fn}(app);
    if (!term) return;
    GtkWidget *dlg = gtk_file_chooser_dialog_new(
        "Save Terminal Output", GTK_WINDOW(app->{win_fld}), GTK_FILE_CHOOSER_ACTION_SAVE,
        "Cancel", GTK_RESPONSE_CANCEL, "Save", GTK_RESPONSE_ACCEPT, NULL);
    gtk_file_chooser_set_do_overwrite_confirmation(GTK_FILE_CHOOSER(dlg), TRUE);
    gtk_file_chooser_set_current_name(GTK_FILE_CHOOSER(dlg), "markaz-output.txt");
    if (gtk_dialog_run(GTK_DIALOG(dlg)) == GTK_RESPONSE_ACCEPT) {{
        char *fn = gtk_file_chooser_get_filename(GTK_FILE_CHOOSER(dlg));
        if (fn) {{
            GFile *gf = g_file_new_for_path(fn);
            GFileOutputStream *os = g_file_replace(gf, NULL, FALSE, G_FILE_CREATE_NONE, NULL, NULL);
            if (os) {{
                vte_terminal_write_contents_sync(term, G_OUTPUT_STREAM(os), VTE_WRITE_DEFAULT, NULL, NULL);
                g_output_stream_close(G_OUTPUT_STREAM(os), NULL, NULL);
                g_object_unref(os);
            }}
            g_object_unref(gf);
            g_free(fn);
        }}
    }}
    gtk_widget_destroy(dlg);
}}

/* Continuous Drag-to-Scroll Selection: keeps selection alive & extends smoothly through scrollback */
typedef struct {{
    GtkWidget *term_w;
    gboolean selecting;
    double last_x;
    double last_y;
    guint timer_id;
}} MkzDragState;

static gboolean mkz_drag_autoscroll_tick(gpointer d) {{
    MkzDragState *ds = (MkzDragState *)d;
    if (!ds->selecting || !GTK_IS_WIDGET(ds->term_w)) {{
        ds->timer_id = 0;
        return G_SOURCE_REMOVE;
    }}
    GtkAdjustment *vadj = gtk_scrollable_get_vadjustment(GTK_SCROLLABLE(ds->term_w));
    if (!vadj) return G_SOURCE_CONTINUE;

    int ah = gtk_widget_get_allocated_height(ds->term_w);
    double val = gtk_adjustment_get_value(vadj);
    double lo  = gtk_adjustment_get_lower(vadj);
    double hi  = gtk_adjustment_get_upper(vadj) - gtk_adjustment_get_page_size(vadj);
    double step = 0.0;
    double synth_y = ds->last_y;

    if (ds->last_y <= 22.0 && val > lo) {{
        step = (ds->last_y < 0.0) ? -3.0 : -1.5;
        synth_y = 2.0;
    }} else if (ds->last_y >= (double)(ah - 22) && val < hi) {{
        step = (ds->last_y > (double)ah) ? 3.0 : 1.5;
        synth_y = (double)(ah - 3);
    }}

    if (step != 0.0) {{
        double nv = val + step;
        if (nv < lo) nv = lo;
        if (nv > hi) nv = hi;
        gtk_adjustment_set_value(vadj, nv);

        GdkWindow *gw = gtk_widget_get_window(ds->term_w);
        if (gw) {{
            GdkEvent *ev = gdk_event_new(GDK_MOTION_NOTIFY);
            ev->motion.window = g_object_ref(gw);
            ev->motion.send_event = TRUE;
            ev->motion.time = GDK_CURRENT_TIME;
            ev->motion.x = ds->last_x;
            ev->motion.y = synth_y;
            ev->motion.state = GDK_BUTTON1_MASK;
            GdkDisplay *dp = gdk_window_get_display(gw);
            GdkSeat *seat = dp ? gdk_display_get_default_seat(dp) : NULL;
            if (seat) gdk_event_set_device(ev, gdk_seat_get_pointer(seat));
            gtk_widget_event(ds->term_w, ev);
            gdk_event_free(ev);
        }}
    }}
    return G_SOURCE_CONTINUE;
}}

static gboolean on_mkz_drag_press(GtkWidget *w, GdkEventButton *ev, gpointer d) {{
    (void)w;
    MkzDragState *ds = (MkzDragState *)d;
    if (ev->button == 1) {{
        ds->selecting = TRUE;
        ds->last_x = ev->x;
        ds->last_y = ev->y;
        if (!ds->timer_id) ds->timer_id = g_timeout_add(35, mkz_drag_autoscroll_tick, ds);
    }}
    return FALSE;
}}

static gboolean on_mkz_drag_motion(GtkWidget *w, GdkEventMotion *ev, gpointer d) {{
    (void)w;
    MkzDragState *ds = (MkzDragState *)d;
    if (ev->state & GDK_BUTTON1_MASK) {{
        ds->selecting = TRUE;
        ds->last_x = ev->x;
        ds->last_y = ev->y;
    }}
    return FALSE;
}}

static gboolean on_mkz_drag_release(GtkWidget *w, GdkEventButton *ev, gpointer d) {{
    (void)w;
    MkzDragState *ds = (MkzDragState *)d;
    if (ev->button == 1) {{
        ds->selecting = FALSE;
        if (ds->timer_id) {{ g_source_remove(ds->timer_id); ds->timer_id = 0; }}
    }}
    return FALSE;
}}

static void on_mkz_drag_destroy(GtkWidget *w, gpointer d) {{
    (void)w;
    MkzDragState *ds = (MkzDragState *)d;
    ds->selecting = FALSE;
    if (ds->timer_id) {{ g_source_remove(ds->timer_id); ds->timer_id = 0; }}
    g_free(ds);
}}

static void mkz_attach_drag_scroll(GtkWidget *term_w, GtkWidget *scrolled) {{
    if (scrolled && GTK_IS_SCROLLED_WINDOW(scrolled)) {{
        gtk_scrolled_window_set_kinetic_scrolling(GTK_SCROLLED_WINDOW(scrolled), FALSE);
    }}
    MkzDragState *ds = g_new0(MkzDragState, 1);
    ds->term_w = term_w;
    gtk_widget_add_events(term_w, GDK_BUTTON_PRESS_MASK | GDK_BUTTON_RELEASE_MASK | GDK_POINTER_MOTION_MASK);
    g_signal_connect(term_w, "button-press-event",   G_CALLBACK(on_mkz_drag_press),   ds);
    g_signal_connect(term_w, "motion-notify-event",  G_CALLBACK(on_mkz_drag_motion),  ds);
    g_signal_connect(term_w, "button-release-event", G_CALLBACK(on_mkz_drag_release), ds);
    g_signal_connect(term_w, "destroy",              G_CALLBACK(on_mkz_drag_destroy), ds);
}}
'''

assert "static void add_menu_entry(" in s, "add_menu_entry anchor not found in markaz.c!"
s = s.replace("static void add_menu_entry(", helpers + "\nstatic void add_menu_entry(", 1)

old_menu = '''        add_menu_entry(menu, "New Tab",      "Ctrl+Shift+T", G_CALLBACK(ctx_new_tab), app);
        add_menu_entry(menu, "Close Tab",    "Ctrl+Shift+W", G_CALLBACK(ctx_close_tab), app);
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), gtk_separator_menu_item_new());
        add_menu_entry(menu, "Zoom In",      "Ctrl++",       G_CALLBACK(ctx_zoom_in), app);
        add_menu_entry(menu, "Zoom Out",     "Ctrl+-",       G_CALLBACK(ctx_zoom_out), app);
        add_menu_entry(menu, "Reset Zoom",   "Ctrl+0",       G_CALLBACK(ctx_zoom_reset), app);
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), gtk_separator_menu_item_new());
        add_menu_entry(menu, "Clear Screen", NULL,           G_CALLBACK(ctx_clear), app);'''

new_menu = f'''        add_menu_entry(menu, "New Tab",               "Ctrl+Shift+T", G_CALLBACK(ctx_new_tab), app);
        add_menu_entry(menu, "New Window",            NULL,           G_CALLBACK(ctx_new_window), app);
        add_menu_entry(menu, "Open File Manager Here",NULL,           G_CALLBACK(ctx_open_fm_here), app);
        add_menu_entry(menu, "Close Tab",             "Ctrl+Shift+W", G_CALLBACK(ctx_close_tab), app);
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), gtk_separator_menu_item_new());
        VteTerminal *_cur_t = {act_fn}(app);
        GdkWindow *_gw = app->{win_fld} ? gtk_widget_get_window(app->{win_fld}) : NULL;
        gboolean _is_fs = _gw && (gdk_window_get_state(_gw) & GDK_WINDOW_STATE_FULLSCREEN);
        gboolean _is_ro = _cur_t && !vte_terminal_get_input_enabled(_cur_t);
        add_menu_entry(menu, _is_fs ? "Exit Fullscreen" : "Fullscreen", "F11", G_CALLBACK(ctx_toggle_fullscreen), app);
        add_menu_entry(menu, _is_ro ? "Read-Only: ON" : "Read-Only: OFF", NULL, G_CALLBACK(ctx_toggle_readonly), app);
        add_menu_entry(menu, "Send Interrupt",        "Ctrl+C",       G_CALLBACK(ctx_send_sigint), app);
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), gtk_separator_menu_item_new());
        add_menu_entry(menu, "Zoom In",               "Ctrl++",       G_CALLBACK(ctx_zoom_in), app);
        add_menu_entry(menu, "Zoom Out",              "Ctrl+-",       G_CALLBACK(ctx_zoom_out), app);
        add_menu_entry(menu, "Reset Zoom",            "Ctrl+0",       G_CALLBACK(ctx_zoom_reset), app);
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), gtk_separator_menu_item_new());
        add_menu_entry(menu, "Save Output...",        NULL,           G_CALLBACK(ctx_save_output), app);
        add_menu_entry(menu, "Clear Screen",          NULL,           G_CALLBACK(ctx_clear), app);'''

assert old_menu in s, "Exact context menu block not found in markaz.c!"
s = s.replace(old_menu, new_menu, 1)

m_pack = re.search(r'(gtk_container_add\s*\(\s*GTK_CONTAINER\s*\(\s*([A-Za-z_][A-Za-z0-9_]*)\s*\)\s*,\s*term_w\s*\)\s*;)', s)
assert m_pack, "gtk_container_add(scrolled, term_w) not found in markaz.c!"
sc_var = m_pack.group(2)
s = s.replace(m_pack.group(1), m_pack.group(1) + f"\n    mkz_attach_drag_scroll(term_w, {sc_var});", 1)

if "GDK_KEY_F11" not in s and "GDK_KEY_plus" in s:
    s = s.replace(
        "if (ev->keyval == GDK_KEY_plus",
        "if (ev->keyval == GDK_KEY_F11) { ctx_toggle_fullscreen(NULL, app); return TRUE; }\n    if (ev->keyval == GDK_KEY_plus",
        1
    )

open(p, "w").write(s)
print("  [OK] Patched markaz.c (Continuous Edge Drag-Scroll Selection + Enhanced Minimal Context Menu)!")
PY_MKZ_UPG

# Compile, Package & Install Markaz
echo "[3/4] Compiling & packaging Markaz Terminal..."
make -C "$SRC_MKZ" clean >/dev/null && make -C "$SRC_MKZ"
MKZ_BIN="$SRC_MKZ/markaz"
OLD_MKZ_DEB=$(ls -1 "$STORE_DIR"/deb/markaz_*.deb "$DEB_OUT_DIR"/markaz_*.deb 2>/dev/null | head -n 1 || true)
MKZ_VER="2.1.0"
if [ -x "$MKZ_BIN" ] && [ -n "$OLD_MKZ_DEB" ]; then
    mkdir -p "$WORK/mkz_deb"
    dpkg-deb -R "$OLD_MKZ_DEB" "$WORK/mkz_deb"
    cp -f "$MKZ_BIN" "$WORK/mkz_deb/usr/bin/markaz"
    chmod 755 "$WORK/mkz_deb/usr/bin/markaz"
    sed -i "s|^Version:.*|Version: ${MKZ_VER}|" "$WORK/mkz_deb/DEBIAN/control"
    rm -f "$DEB_OUT_DIR"/markaz_*.deb "$STORE_DIR/deb"/markaz_*.deb
    MKZ_DEB="$DEB_OUT_DIR/markaz_${MKZ_VER}_amd64.deb"
    sudo dpkg-deb --build --root-owner-group "$WORK/mkz_deb" "$MKZ_DEB" >/dev/null
    sudo chown "$USER:$USER" "$MKZ_DEB"
    cp -f "$MKZ_DEB" "/tmp/hikmah-p2-mkz.deb"
    sudo apt-get install -y --reinstall "/tmp/hikmah-p2-mkz.deb" >/dev/null
    cp -f "$MKZ_DEB" "$STORE_DIR/deb/"
    echo "  [OK] Installed & packaged Markaz v${MKZ_VER}!"
elif [ -x "$MKZ_BIN" ]; then
    sudo cp -f "$MKZ_BIN" /usr/bin/markaz
    echo "  [OK] Installed /usr/bin/markaz"
fi

# ==============================================================================
# 4. PUBLISH & SELECTIVE GITHUB SYNC
# ==============================================================================
echo "[4/4] Syncing Part 2 updates to GitHub..."
if [ -d "$STORE_DIR" ]; then
    mkdir -p "$STORE_DIR/apps/markaz/src"
    cp -f "$SRC_MKZ/markaz.c" "$STORE_DIR/apps/markaz/src/" 2>/dev/null || true
    if [ -x "$SCRIPTS_DIR/store-publish.sh" ] && [ -x "$MKZ_BIN" ]; then
        ST_M="$WORK/h_mkz"
        mkdir -p "$ST_M/usr/bin"
        cp -f "$MKZ_BIN" "$ST_M/usr/bin/markaz"
        bash "$SCRIPTS_DIR/store-publish.sh" "markaz" "Markaz Terminal" "${MKZ_VER}" "Utilities" \
            "libgtk-3-0, libvte-2.91-0" \
            "Native C/VTE Terminal with Continuous Drag-Scroll Selection, Open Folder Here, Fullscreen, Read-Only & Save Output" \
            "$ST_M" --no-push >/dev/null
    fi
fi

if [ -d "$V2_DIR/.git" ]; then
    cd "$V2_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git add -- src/markaz/markaz.c scripts/part2-markaz-and-startmenu.sh 2>/dev/null || true
    [ -n "$PWR_FILE" ] && git add -- "$PWR_FILE" 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Part 2: Start Menu Power Popup Clean 14px Gutter + Markaz v${MKZ_VER} (Drag-Scroll Selection & Enhanced Menu)"
    git push -u origin main
    echo "  [OK] hikmah-v2 -> $(git log -1 --oneline)"
fi

if [ -d "$STORE_DIR/.git" ]; then
    cd "$STORE_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git add -- deb/markaz_*.deb pool/markaz_*.hik apps/markaz/src/ catalog.json README.md 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Markaz Terminal v${MKZ_VER} (Continuous Drag-Scroll Selection + Enhanced Menu)"
    git push -u origin main
    echo "  [OK] hikmahstore -> $(git log -1 --oneline)"
fi

echo "=================================================================="
echo "  PART 2 COMPLETE! Naya Markaz terminal kholo aur test karo:"
echo "  1) Right-click -> New Window, Open File Manager Here, Fullscreen, Read-Only, Send Interrupt, Save Output"
echo "  2) Lambi output ('seq 1 200') par click-drag karke top edge tak le jao -> continuous scroll-selection!"
echo "  3) Start Menu power popup -> clean 14px left gutter!"
echo "=================================================================="
