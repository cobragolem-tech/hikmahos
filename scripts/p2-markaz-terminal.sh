#!/usr/bin/env bash
# ==============================================================================
# Hikmah OS 2.0 (Zahida) — Phase 2:
#   Markaz Terminal (Native GTK3 + VTE) + Full xterm/uxterm Removal + Privacy Lock
# ==============================================================================
# What Phase 2 builds & configures (~45-90s first build, ~15s rebuild):
#   1. Completely purges xterm, uxterm, lxterm, koi8rxterm & old test files
#   2. Writes tracked native GTK3/VTE source in ~/hikmah-v2/src/markaz/:
#        - Dark-mode default (#0d1117 bg, #e6edf3 fg, #58a6ff cursor, DejaVu Mono 11)
#        - Multi-tab support (Ctrl+Shift+T new tab, Ctrl+Shift+W close, Ctrl+Tab)
#        - Copy/Paste (Ctrl+Shift+C / V), Zoom (Ctrl++ / - / 0), Right-click menu
#        - Supports --working-directory / -d / -e / -x / -T & inherits CWD cleanly
#   3. Compiles /usr/bin/markaz inside Bookworm chroot (100% glibc ABI match!)
#   4. Adds editable Hikmah Startup Banner (/etc/hikmah/markaz-banner.sh):
#        - Displays Welcome to Markaz, Hikmah OS 2.0 (Zahida), Kernel, User/Host
#   5. Wires Markaz as system default terminal:
#        - Desktop Right-Click -> "Open Terminal Here" launches Markaz in exact folder!
#        - update-alternatives x-terminal-emulator -> /usr/bin/markaz
#        - Crisp 64x64 classic Markaz PNG icon + Markaz.desktop entry
#   6. Enforces strict chmod 700 default home privacy for ALL future users
#      (DIR_MODE=0700 in adduser.conf + HOME_MODE 0700 in login.defs)
#
# Usage (run as normal user; script prompts for sudo only where needed):
#   chmod +x ~/Downloads/hikmah-v2-p2-markaz.sh
#   bash ~/Downloads/hikmah-v2-p2-markaz.sh
# ==============================================================================

set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

REAL_USER="${SUDO_USER:-$USER}"
REAL_HOME="$(eval echo "~$REAL_USER")"
V2_DIR="$REAL_HOME/hikmah-v2"
OVERLAY_DIR="$V2_DIR/overlay"
SRC_DIR="$V2_DIR/src/markaz"
ROOTFS_DIR="$V2_DIR/rootfs"
OUT_DIR="$V2_DIR/out"
SCRIPTS_DIR="$V2_DIR/scripts"

ROOT_IMG="$OUT_DIR/hikmah-v2-root.img"
BOOT_ISO="$OUT_DIR/hikmah-v2-boot.iso"
MNT_DIR="/tmp/hikmah-v2-p2-mnt-$$"

cleanup() {
    set +e
    for mp in "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys" "$MNT_DIR"; do
        if mountpoint -q "$mp" 2>/dev/null; then
            sudo umount -lf "$mp" 2>/dev/null || true
        fi
    done
    sudo rm -rf "$ROOTFS_DIR/tmp/markaz-build" 2>/dev/null || true
    rmdir "$MNT_DIR" 2>/dev/null || true
}
trap cleanup EXIT

echo "=================================================================="
echo "  Hikmah OS 2.0 (Zahida) — Phase 2: Markaz Terminal + Privacy"
echo "=================================================================="

if [ ! -x "$ROOTFS_DIR/bin/bash" ] || [ ! -f "$BOOT_ISO" ]; then
    echo "[ERROR] Phase 1 workspace nahi mila ($V2_DIR). Pehle Phase 1 complete karo."
    exit 1
fi

sudo -v

# ---- 1. Write Tracked Markaz C Source & Makefile (GitHub-friendly) ----
echo "[1/5] Native GTK3/VTE Markaz source write kar raha hoon ($SRC_DIR)..."
mkdir -p "$SRC_DIR"

cat << 'MARKAZ_MK_EOF' > "$SRC_DIR/Makefile"
CC := gcc
CFLAGS := -O2 -Wall -Wextra $(shell pkg-config --cflags gtk+-3.0 vte-2.91)
LDFLAGS := $(shell pkg-config --libs gtk+-3.0 vte-2.91)

all: markaz

markaz: markaz.c
	$(CC) $(CFLAGS) markaz.c -o markaz $(LDFLAGS)
	strip --strip-unneeded markaz 2>/dev/null || true

clean:
	rm -f markaz
MARKAZ_MK_EOF

cat << 'MARKAZ_C_EOF' > "$SRC_DIR/markaz.c"
/*
 * Markaz — Official Native GTK3/VTE Terminal Emulator for Hikmah OS 2.0 (Zahida)
 * Clean, lightweight, zero-bloat X11 terminal with tabs, dark theme, zoom,
 * clipboard shortcuts, context menu, and working-directory support.
 */

#include <gtk/gtk.h>
#include <gdk/gdkkeysyms.h>
#include <vte/vte.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define MARKAZ_APP_NAME    "Markaz"
#define MARKAZ_ICON_PATH   "/usr/share/hikmah/icons/markaz.png"
#define MARKAZ_DEFAULT_W   820
#define MARKAZ_DEFAULT_H   500

typedef struct {
    GtkWidget *window;
    GtkWidget *notebook;
    char *custom_title;
} MarkazApp;

static const char *MARKAZ_PALETTE_HEX[16] = {
    "#21262d", /* Black */
    "#ff7b72", /* Red */
    "#3fb950", /* Green */
    "#d29922", /* Yellow */
    "#58a6ff", /* Blue */
    "#bc8cff", /* Magenta */
    "#39c5cf", /* Cyan */
    "#b1bac4", /* White */
    "#6e7681", /* Bright Black */
    "#ffa198", /* Bright Red */
    "#56d364", /* Bright Green */
    "#e3b341", /* Bright Yellow */
    "#79c0ff", /* Bright Blue */
    "#d2a8ff", /* Bright Magenta */
    "#56d4dd", /* Bright Cyan */
    "#f0f6fc"  /* Bright White */
};

static const char *MARKAZ_CSS =
    "window { background-color: #0d1117; color: #e6edf3; }\n"
    "notebook header { background-color: #161b22; border-bottom: 1px solid #30363d; }\n"
    "notebook tab { background-color: #161b22; color: #8b949e; padding: 4px 12px; border: none; }\n"
    "notebook tab:checked { background-color: #0d1117; color: #e6edf3; border-bottom: 2px solid #58a6ff; }\n"
    "menu { background-color: #161b22; color: #e6edf3; border: 1px solid #30363d; }\n"
    "menuitem { padding: 5px 14px; }\n"
    "menuitem:hover { background-color: #1f6feb; color: #ffffff; }\n";

static void add_terminal_tab(MarkazApp *app, const char *workdir, char **cmd_argv);

static VteTerminal *get_active_terminal(MarkazApp *app) {
    gint page = gtk_notebook_get_current_page(GTK_NOTEBOOK(app->notebook));
    if (page < 0) return NULL;
    GtkWidget *scrolled = gtk_notebook_get_nth_page(GTK_NOTEBOOK(app->notebook), page);
    if (!scrolled) return NULL;
    GtkWidget *child = gtk_bin_get_child(GTK_BIN(scrolled));
    return child ? VTE_TERMINAL(child) : NULL;
}

static char *get_terminal_cwd(VteTerminal *term) {
    if (!term) return NULL;
    const char *uri = vte_terminal_get_current_directory_uri(term);
    if (!uri || !uri[0]) return NULL;
    return g_filename_from_uri(uri, NULL, NULL);
}

static void update_tab_visibility(MarkazApp *app) {
    gint count = gtk_notebook_get_n_pages(GTK_NOTEBOOK(app->notebook));
    gtk_notebook_set_show_tabs(GTK_NOTEBOOK(app->notebook), count > 1);
}

static void update_window_title(MarkazApp *app) {
    if (app->custom_title && app->custom_title[0]) {
        gtk_window_set_title(GTK_WINDOW(app->window), app->custom_title);
        return;
    }
    VteTerminal *term = get_active_terminal(app);
    const char *vtitle = term ? vte_terminal_get_window_title(term) : NULL;
    if (vtitle && vtitle[0]) {
        gchar *full = g_strdup_printf("%s — %s", MARKAZ_APP_NAME, vtitle);
        gtk_window_set_title(GTK_WINDOW(app->window), full);
        g_free(full);
    } else {
        gtk_window_set_title(GTK_WINDOW(app->window), MARKAZ_APP_NAME);
    }
}

static void zoom_terminal(VteTerminal *term, double delta, gboolean reset) {
    if (!term) return;
    double scale = reset ? 1.0 : (vte_terminal_get_font_scale(term) + delta);
    if (scale < 0.5) scale = 0.5;
    if (scale > 2.5) scale = 2.5;
    vte_terminal_set_font_scale(term, scale);
}

static void close_tab_widget(MarkazApp *app, GtkWidget *scrolled) {
    gint page = gtk_notebook_page_num(GTK_NOTEBOOK(app->notebook), scrolled);
    if (page >= 0) {
        gtk_notebook_remove_page(GTK_NOTEBOOK(app->notebook), page);
    }
    if (gtk_notebook_get_n_pages(GTK_NOTEBOOK(app->notebook)) <= 0) {
        gtk_main_quit();
    } else {
        update_tab_visibility(app);
        update_window_title(app);
        VteTerminal *active = get_active_terminal(app);
        if (active) gtk_widget_grab_focus(GTK_WIDGET(active));
    }
}

static void on_child_exited(VteTerminal *term, int status, gpointer user_data) {
    (void)status;
    MarkazApp *app = (MarkazApp *)user_data;
    GtkWidget *scrolled = g_object_get_data(G_OBJECT(term), "markaz-scrolled");
    if (scrolled) {
        close_tab_widget(app, scrolled);
    } else {
        gtk_main_quit();
    }
}

static void on_title_changed(VteTerminal *term, gpointer user_data) {
    MarkazApp *app = (MarkazApp *)user_data;
    GtkWidget *scrolled = g_object_get_data(G_OBJECT(term), "markaz-scrolled");
    const char *vtitle = vte_terminal_get_window_title(term);
    if (scrolled) {
        gtk_notebook_set_tab_label_text(
            GTK_NOTEBOOK(app->notebook),
            scrolled,
            (vtitle && vtitle[0]) ? vtitle : MARKAZ_APP_NAME
        );
    }
    if (term == get_active_terminal(app)) {
        update_window_title(app);
    }
}

static void on_switch_page(GtkNotebook *nb, GtkWidget *page, guint page_num, gpointer user_data) {
    (void)nb; (void)page_num;
    MarkazApp *app = (MarkazApp *)user_data;
    if (page) {
        GtkWidget *child = gtk_bin_get_child(GTK_BIN(page));
        if (child) gtk_widget_grab_focus(child);
    }
    update_window_title(app);
}

/* ---- Context Menu Callbacks ---- */
static void ctx_copy(GtkWidget *item, gpointer data) {
    (void)item;
    VteTerminal *t = get_active_terminal((MarkazApp *)data);
    if (t) vte_terminal_copy_clipboard_format(t, VTE_FORMAT_TEXT);
}

static void ctx_paste(GtkWidget *item, gpointer data) {
    (void)item;
    VteTerminal *t = get_active_terminal((MarkazApp *)data);
    if (t) vte_terminal_paste_clipboard(t);
}

static void ctx_select_all(GtkWidget *item, gpointer data) {
    (void)item;
    VteTerminal *t = get_active_terminal((MarkazApp *)data);
    if (t) vte_terminal_select_all(t);
}

static void ctx_new_tab(GtkWidget *item, gpointer data) {
    (void)item;
    MarkazApp *app = (MarkazApp *)data;
    char *cwd = get_terminal_cwd(get_active_terminal(app));
    add_terminal_tab(app, cwd, NULL);
    g_free(cwd);
}

static void ctx_close_tab(GtkWidget *item, gpointer data) {
    (void)item;
    MarkazApp *app = (MarkazApp *)data;
    gint page = gtk_notebook_get_current_page(GTK_NOTEBOOK(app->notebook));
    if (page >= 0) {
        GtkWidget *scrolled = gtk_notebook_get_nth_page(GTK_NOTEBOOK(app->notebook), page);
        if (scrolled) close_tab_widget(app, scrolled);
    }
}

static void ctx_zoom_in(GtkWidget *item, gpointer data) {
    (void)item;
    zoom_terminal(get_active_terminal((MarkazApp *)data), 0.1, FALSE);
}

static void ctx_zoom_out(GtkWidget *item, gpointer data) {
    (void)item;
    zoom_terminal(get_active_terminal((MarkazApp *)data), -0.1, FALSE);
}

static void ctx_zoom_reset(GtkWidget *item, gpointer data) {
    (void)item;
    zoom_terminal(get_active_terminal((MarkazApp *)data), 0.0, TRUE);
}

static void ctx_clear(GtkWidget *item, gpointer data) {
    (void)item;
    VteTerminal *t = get_active_terminal((MarkazApp *)data);
    if (t) vte_terminal_reset(t, FALSE, TRUE);
}

static void add_menu_entry(GtkWidget *menu, const char *label, GCallback cb, gpointer data) {
    GtkWidget *mi = gtk_menu_item_new_with_label(label);
    g_signal_connect(mi, "activate", cb, data);
    gtk_menu_shell_append(GTK_MENU_SHELL(menu), mi);
}

static gboolean on_button_press(GtkWidget *widget, GdkEventButton *ev, gpointer user_data) {
    (void)widget;
    MarkazApp *app = (MarkazApp *)user_data;
    if (ev->button == 3) {
        GtkWidget *menu = gtk_menu_new();
        add_menu_entry(menu, "Copy            Ctrl+Shift+C", G_CALLBACK(ctx_copy), app);
        add_menu_entry(menu, "Paste           Ctrl+Shift+V", G_CALLBACK(ctx_paste), app);
        add_menu_entry(menu, "Select All", G_CALLBACK(ctx_select_all), app);
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), gtk_separator_menu_item_new());
        add_menu_entry(menu, "New Tab         Ctrl+Shift+T", G_CALLBACK(ctx_new_tab), app);
        add_menu_entry(menu, "Close Tab       Ctrl+Shift+W", G_CALLBACK(ctx_close_tab), app);
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), gtk_separator_menu_item_new());
        add_menu_entry(menu, "Zoom In         Ctrl++", G_CALLBACK(ctx_zoom_in), app);
        add_menu_entry(menu, "Zoom Out        Ctrl+-", G_CALLBACK(ctx_zoom_out), app);
        add_menu_entry(menu, "Reset Zoom      Ctrl+0", G_CALLBACK(ctx_zoom_reset), app);
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), gtk_separator_menu_item_new());
        add_menu_entry(menu, "Clear Screen", G_CALLBACK(ctx_clear), app);
        gtk_widget_show_all(menu);
        gtk_menu_popup_at_pointer(GTK_MENU(menu), (const GdkEvent *)ev);
        return TRUE;
    }
    return FALSE;
}

static gboolean on_key_press(GtkWidget *widget, GdkEventKey *ev, gpointer user_data) {
    (void)widget;
    MarkazApp *app = (MarkazApp *)user_data;
    VteTerminal *term = get_active_terminal(app);
    guint mods = ev->state & (GDK_CONTROL_MASK | GDK_SHIFT_MASK | GDK_MOD1_MASK);

    if (mods == (GDK_CONTROL_MASK | GDK_SHIFT_MASK)) {
        if (ev->keyval == GDK_KEY_C || ev->keyval == GDK_KEY_c) {
            if (term) vte_terminal_copy_clipboard_format(term, VTE_FORMAT_TEXT);
            return TRUE;
        }
        if (ev->keyval == GDK_KEY_V || ev->keyval == GDK_KEY_v) {
            if (term) vte_terminal_paste_clipboard(term);
            return TRUE;
        }
        if (ev->keyval == GDK_KEY_T || ev->keyval == GDK_KEY_t) {
            char *cwd = get_terminal_cwd(term);
            add_terminal_tab(app, cwd, NULL);
            g_free(cwd);
            return TRUE;
        }
        if (ev->keyval == GDK_KEY_W || ev->keyval == GDK_KEY_w) {
            ctx_close_tab(NULL, app);
            return TRUE;
        }
        if (ev->keyval == GDK_KEY_plus || ev->keyval == GDK_KEY_equal) {
            zoom_terminal(term, 0.1, FALSE);
            return TRUE;
        }
    }

    if (mods == GDK_CONTROL_MASK) {
        if (ev->keyval == GDK_KEY_plus || ev->keyval == GDK_KEY_equal || ev->keyval == GDK_KEY_KP_Add) {
            zoom_terminal(term, 0.1, FALSE);
            return TRUE;
        }
        if (ev->keyval == GDK_KEY_minus || ev->keyval == GDK_KEY_KP_Subtract) {
            zoom_terminal(term, -0.1, FALSE);
            return TRUE;
        }
        if (ev->keyval == GDK_KEY_0 || ev->keyval == GDK_KEY_KP_0) {
            zoom_terminal(term, 0.0, TRUE);
            return TRUE;
        }
        if (ev->keyval == GDK_KEY_Tab) {
            gtk_notebook_next_page(GTK_NOTEBOOK(app->notebook));
            return TRUE;
        }
    }

    if (mods == (GDK_CONTROL_MASK | GDK_SHIFT_MASK) && ev->keyval == GDK_KEY_ISO_Left_Tab) {
        gtk_notebook_prev_page(GTK_NOTEBOOK(app->notebook));
        return TRUE;
    }

    return FALSE;
}

static void apply_terminal_theme(VteTerminal *term) {
    GdkRGBA fg, bg, cur_bg, cur_fg, pal[16];
    gdk_rgba_parse(&bg, "#0d1117");
    gdk_rgba_parse(&fg, "#e6edf3");
    gdk_rgba_parse(&cur_bg, "#58a6ff");
    gdk_rgba_parse(&cur_fg, "#0d1117");
    for (int i = 0; i < 16; i++) {
        gdk_rgba_parse(&pal[i], MARKAZ_PALETTE_HEX[i]);
    }

    vte_terminal_set_colors(term, &fg, &bg, pal, 16);
    vte_terminal_set_color_cursor(term, &cur_bg);
    vte_terminal_set_color_cursor_foreground(term, &cur_fg);
    vte_terminal_set_cursor_shape(term, VTE_CURSOR_SHAPE_BLOCK);
    vte_terminal_set_cursor_blink_mode(term, VTE_CURSOR_BLINK_ON);
    vte_terminal_set_scrollback_lines(term, 10000);
    vte_terminal_set_scroll_on_output(term, FALSE);
    vte_terminal_set_scroll_on_keystroke(term, TRUE);
    vte_terminal_set_audible_bell(term, FALSE);

    PangoFontDescription *font = pango_font_description_from_string("DejaVu Sans Mono 11");
    if (font) {
        vte_terminal_set_font(term, font);
        pango_font_description_free(font);
    }
}

static void add_terminal_tab(MarkazApp *app, const char *workdir, char **cmd_argv) {
    GtkWidget *term_w = vte_terminal_new();
    VteTerminal *term = VTE_TERMINAL(term_w);
    apply_terminal_theme(term);

    GtkWidget *scrolled = gtk_scrolled_window_new(NULL, NULL);
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(scrolled), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);
    gtk_container_add(GTK_CONTAINER(scrolled), term_w);

    g_object_set_data(G_OBJECT(term), "markaz-scrolled", scrolled);
    g_signal_connect(term_w, "child-exited", G_CALLBACK(on_child_exited), app);
    g_signal_connect(term_w, "window-title-changed", G_CALLBACK(on_title_changed), app);
    g_signal_connect(term_w, "button-press-event", G_CALLBACK(on_button_press), app);

    GtkWidget *tab_lbl = gtk_label_new(MARKAZ_APP_NAME);
    gint page = gtk_notebook_append_page(GTK_NOTEBOOK(app->notebook), scrolled, tab_lbl);
    gtk_widget_show_all(scrolled);
    gtk_notebook_set_current_page(GTK_NOTEBOOK(app->notebook), page);
    update_tab_visibility(app);

    char *default_argv[2];
    char **spawn_argv = cmd_argv;
    if (!spawn_argv || !spawn_argv[0]) {
        const char *sh = g_getenv("SHELL");
        if (!sh || !sh[0] || access(sh, X_OK) != 0) sh = "/bin/bash";
        default_argv[0] = (char *)sh;
        default_argv[1] = NULL;
        spawn_argv = default_argv;
    }

    char **envp = g_get_environ();
    envp = g_environ_setenv(envp, "TERM", "xterm-256color", TRUE);
    envp = g_environ_setenv(envp, "COLORTERM", "truecolor", TRUE);
    envp = g_environ_setenv(envp, "HIKMAH_TERMINAL", "markaz", TRUE);
    envp = g_environ_unsetenv(envp, "MARKAZ_BANNER_SHOWN");

    /* Inherit process CWD when workdir is NULL so "Open Terminal Here" lands in exact folder */
    const char *dir = (workdir && workdir[0] && access(workdir, R_OK | X_OK) == 0)
        ? workdir : NULL;

    vte_terminal_spawn_async(
        term,
        VTE_PTY_DEFAULT,
        dir,
        spawn_argv,
        envp,
        G_SPAWN_SEARCH_PATH,
        NULL, NULL, NULL,
        -1, NULL, NULL, NULL
    );
    g_strfreev(envp);

    gtk_widget_grab_focus(term_w);
    update_window_title(app);
}

int main(int argc, char **argv) {
    gtk_init(&argc, &argv);

    const char *workdir = NULL;
    char *custom_title = NULL;
    char **exec_argv = NULL;
    char *sh_wrap[4] = { NULL, NULL, NULL, NULL };

    for (int i = 1; i < argc; i++) {
        if ((strcmp(argv[i], "--working-directory") == 0 ||
             strcmp(argv[i], "-d") == 0 ||
             strcmp(argv[i], "-D") == 0) && i + 1 < argc) {
            workdir = argv[++i];
        } else if (strncmp(argv[i], "--working-directory=", 20) == 0) {
            workdir = argv[i] + 20;
        } else if ((strcmp(argv[i], "-T") == 0 || strcmp(argv[i], "--title") == 0) && i + 1 < argc) {
            custom_title = argv[++i];
        } else if ((strcmp(argv[i], "-x") == 0 || strcmp(argv[i], "--execute") == 0) && i + 1 < argc) {
            exec_argv = &argv[i + 1];
            break;
        } else if (strcmp(argv[i], "-e") == 0 && i + 1 < argc) {
            if (i + 2 == argc) {
                /* Single string argument: execute via /bin/sh -c */
                sh_wrap[0] = (char *)"/bin/sh";
                sh_wrap[1] = (char *)"-c";
                sh_wrap[2] = argv[i + 1];
                sh_wrap[3] = NULL;
                exec_argv = sh_wrap;
            } else {
                exec_argv = &argv[i + 1];
            }
            break;
        }
    }

    GtkCssProvider *css = gtk_css_provider_new();
    gtk_css_provider_load_from_data(css, MARKAZ_CSS, -1, NULL);
    GdkScreen *scr = gdk_screen_get_default();
    if (scr) {
        gtk_style_context_add_provider_for_screen(
            scr, GTK_STYLE_PROVIDER(css), GTK_STYLE_PROVIDER_PRIORITY_APPLICATION
        );
    }
    g_object_unref(css);

    MarkazApp app;
    memset(&app, 0, sizeof(app));
    app.custom_title = custom_title;

    app.window = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_window_set_title(GTK_WINDOW(app.window), custom_title ? custom_title : MARKAZ_APP_NAME);
    gtk_window_set_default_size(GTK_WINDOW(app.window), MARKAZ_DEFAULT_W, MARKAZ_DEFAULT_H);
    if (access(MARKAZ_ICON_PATH, R_OK) == 0) {
        gtk_window_set_icon_from_file(GTK_WINDOW(app.window), MARKAZ_ICON_PATH, NULL);
    } else {
        gtk_window_set_icon_name(GTK_WINDOW(app.window), "utilities-terminal");
    }

    app.notebook = gtk_notebook_new();
    gtk_notebook_set_scrollable(GTK_NOTEBOOK(app.notebook), TRUE);
    gtk_notebook_set_show_border(GTK_NOTEBOOK(app.notebook), FALSE);
    gtk_notebook_set_show_tabs(GTK_NOTEBOOK(app.notebook), FALSE);
    gtk_container_add(GTK_CONTAINER(app.window), app.notebook);

    g_signal_connect(app.window, "destroy", G_CALLBACK(gtk_main_quit), NULL);
    g_signal_connect(app.window, "key-press-event", G_CALLBACK(on_key_press), &app);
    g_signal_connect(app.notebook, "switch-page", G_CALLBACK(on_switch_page), &app);

    add_terminal_tab(&app, workdir, exec_argv);
    gtk_widget_show_all(app.window);
    gtk_main();
    return 0;
}
MARKAZ_C_EOF

# ---- 2. Purge xterm/uxterm + Compile Markaz inside Bookworm Chroot ----
echo "[2/5] xterm/uxterm purge kar raha hoon & Bookworm chroot mein Markaz compile kar raha hoon..."

sudo cp -f /etc/resolv.conf "$ROOTFS_DIR/etc/resolv.conf" 2>/dev/null || true
sudo rm -rf "$ROOTFS_DIR/tmp/markaz-build"
sudo mkdir -p "$ROOTFS_DIR/tmp/markaz-build"
sudo cp -f "$SRC_DIR/markaz.c" "$SRC_DIR/Makefile" "$ROOTFS_DIR/tmp/markaz-build/"

sudo mount --bind /dev "$ROOTFS_DIR/dev"
sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
sudo mount --bind /proc "$ROOTFS_DIR/proc"
sudo mount --bind /sys "$ROOTFS_DIR/sys"

sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CHROOT_MARKAZ_EOF'
export DEBIAN_FRONTEND=noninteractive
export LANG=C.UTF-8

# Remove xterm / uxterm / koi8rxterm completely
apt-get purge -y xterm 2>/dev/null || true
rm -f /usr/bin/xterm /usr/bin/uxterm /usr/bin/koi8rxterm /usr/bin/lxterm \
      /usr/share/applications/debian-xterm.desktop \
      /usr/share/applications/debian-uxterm.desktop 2>/dev/null || true

# Install GTK3 + VTE 2.91 runtime & build toolchain inside Bookworm chroot
apt-get update -qq
apt-get install -y --no-install-recommends \
    gcc \
    make \
    pkg-config \
    libc6-dev \
    libgtk-3-dev \
    libvte-2.91-dev \
    libvte-2.91-0

# Compile native Markaz binary with strict warnings
cd /tmp/markaz-build
make clean >/dev/null
make
install -m 755 markaz /usr/bin/markaz

echo "  [OK] Compiled /usr/bin/markaz ($(ls -lh /usr/bin/markaz | awk '{print $5}'))"
if ldd /usr/bin/markaz | grep -q "not found"; then
    echo "[ERROR] Missing shared library for markaz!"
    ldd /usr/bin/markaz
    exit 1
fi

# Register Markaz as system default x-terminal-emulator
update-alternatives --install /usr/bin/x-terminal-emulator x-terminal-emulator /usr/bin/markaz 90
update-alternatives --set x-terminal-emulator /usr/bin/markaz

# Enforce strict 0700 privacy for ALL future users created on Hikmah OS 2.0
if [ -f /etc/adduser.conf ]; then
    sed -i 's/^#*DIR_MODE=.*/DIR_MODE=0700/' /etc/adduser.conf
fi
if [ -f /etc/login.defs ]; then
    if grep -q '^HOME_MODE' /etc/login.defs; then
        sed -i 's/^HOME_MODE.*/HOME_MODE\t0700/' /etc/login.defs
    else
        echo -e "HOME_MODE\t0700" >> /etc/login.defs
    fi
fi

apt-get autoremove -y --purge -qq || true
apt-get clean
rm -rf /var/lib/apt/lists/* /tmp/markaz-build
CHROOT_MARKAZ_EOF

sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"

# ---- 3. Generate Crisp 64x64 Markaz Icon + Tracked Overlay Configs ----
echo "[3/5] Markaz icon, startup banner, XFCE helper, & desktop launcher setup kar raha hoon..."
mkdir -p "$OVERLAY_DIR/usr/share/hikmah/icons" \
         "$OVERLAY_DIR/usr/share/pixmaps" \
         "$OVERLAY_DIR/usr/share/applications" \
         "$OVERLAY_DIR/usr/share/xfce4/helpers" \
         "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/xfce4" \
         "$OVERLAY_DIR/etc/hikmah/skel-admin/Desktop"

# Clean old temporary xterm test files from overlay
rm -f "$OVERLAY_DIR/etc/hikmah/skel-admin/.Xresources" \
      "$OVERLAY_DIR/etc/hikmah/skel-admin/Desktop/Terminal-Test.desktop"

python3 - "$OVERLAY_DIR/usr/share/hikmah/icons/markaz.png" << 'MARKAZ_ICON_EOF'
#!/usr/bin/env python3
import os, struct, sys, zlib

out_path = sys.argv[1]
os.makedirs(os.path.dirname(out_path), exist_ok=True)

W, H = 64, 64
buf = bytearray(W * H * 4)

def blend(x, y, r, g, b, a):
    if x < 0 or y < 0 or x >= W or y >= H or a <= 0:
        return
    idx = (y * W + x) * 4
    sr, sg, sb, sa = r / 255.0, g / 255.0, b / 255.0, a / 255.0
    dr, dg, db, da = buf[idx] / 255.0, buf[idx+1] / 255.0, buf[idx+2] / 255.0, buf[idx+3] / 255.0
    oa = sa + da * (1.0 - sa)
    if oa > 0:
        buf[idx]   = int(min(255, ((sr * sa + dr * da * (1.0 - sa)) / oa) * 255))
        buf[idx+1] = int(min(255, ((sg * sa + dg * da * (1.0 - sa)) / oa) * 255))
        buf[idx+2] = int(min(255, ((sb * sa + db * da * (1.0 - sa)) / oa) * 255))
        buf[idx+3] = int(min(255, oa * 255))

def fill_rrect(x0, y0, x1, y1, rad, top, bot=None):
    if bot is None: bot = top
    for y in range(max(0, int(y0)), min(H, int(y1) + 1)):
        t = max(0.0, min(1.0, (y - y0) / max(1.0, (y1 - y0))))
        r = int(top[0] + (bot[0] - top[0]) * t)
        g = int(top[1] + (bot[1] - top[1]) * t)
        b = int(top[2] + (bot[2] - top[2]) * t)
        a = int(top[3] + (bot[3] - top[3]) * t)
        for x in range(max(0, int(x0)), min(W, int(x1) + 1)):
            dx = max(0.0, (x0 + rad) - x, x - (x1 - rad))
            dy = max(0.0, (y0 + rad) - y, y - (y1 - rad))
            d = (dx * dx + dy * dy) ** 0.5
            if d <= rad:
                blend(x, y, r, g, b, a)
            elif d <= rad + 1.0:
                blend(x, y, r, g, b, int(a * (rad + 1.0 - d)))

def draw_seg(x0, y0, x1, y1, th, col):
    steps = max(20, int(((x1 - x0) ** 2 + (y1 - y0) ** 2) ** 0.5 * 3))
    r2 = th * 0.5
    for i in range(steps + 1):
        t = i / steps
        px = x0 + (x1 - x0) * t
        py = y0 + (y1 - y0) * t
        for y in range(int(py - r2 - 2), int(py + r2 + 2)):
            for x in range(int(px - r2 - 2), int(px + r2 + 2)):
                d = ((x - px) ** 2 + (y - py) ** 2) ** 0.5
                if d <= r2:
                    blend(x, y, col[0], col[1], col[2], col[3])
                elif d <= r2 + 1.0:
                    blend(x, y, col[0], col[1], col[2], int(col[3] * (r2 + 1.0 - d)))

# Outer crisp slate frame + deep dark console face
fill_rrect(4, 7, 60, 57, 8.0, (56, 68, 84, 255), (36, 44, 56, 255))
fill_rrect(6, 9, 58, 55, 6.5, (15, 20, 28, 255), (10, 14, 20, 255))
# Subtle top header strip
fill_rrect(6, 9, 58, 19, 6.0, (28, 36, 48, 255), (24, 31, 42, 255))
# Crisp '>' prompt glyph (bright cyan-blue) & '_' underscore bar (soft white)
draw_seg(16, 28, 28, 36, 4.4, (88, 166, 255, 255))
draw_seg(28, 36, 16, 44, 4.4, (88, 166, 255, 255))
fill_rrect(33, 41, 48, 46, 1.5, (230, 237, 243, 255))

raw = bytearray()
for y in range(H):
    raw.append(0)
    raw.extend(buf[y * W * 4 : (y + 1) * W * 4])

def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)

ihdr = struct.pack(">IIBBBBB", W, H, 8, 6, 0, 0, 0)
png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
with open(out_path, "wb") as f:
    f.write(png)
print(f"[OK] Generated Markaz icon: {out_path} ({os.path.getsize(out_path)} bytes)")
MARKAZ_ICON_EOF
cp -f "$OVERLAY_DIR/usr/share/hikmah/icons/markaz.png" "$OVERLAY_DIR/usr/share/pixmaps/markaz.png"

# Editable Startup Banner (/etc/hikmah/markaz-banner.sh)
cat << 'BANNER_EOF' > "$OVERLAY_DIR/etc/hikmah/markaz-banner.sh"
#!/bin/sh
# Hikmah OS 2.0 (Zahida) — Markaz Terminal Startup Banner
# Edit MARKAZ_WEBSITE / MARKAZ_SOCIAL below anytime to customize your branding.

MARKAZ_OS="Hikmah OS 2.0 (Zahida)"
MARKAZ_WEBSITE="hikmahos.org"
MARKAZ_SOCIAL="@hikmahos"

C_RST='\033[0m'
C_CYN='\033[1;36m'
C_BLU='\033[1;34m'
C_WHT='\033[1;37m'
C_DIM='\033[0;90m'
C_GRN='\033[0;32m'

printf "\n"
printf "  ${C_CYN}Welcome to Markaz${C_RST} ${C_DIM}— Hikmah Command Center${C_RST}\n"
printf "  ${C_DIM}──────────────────────────────────────────────${C_RST}\n"
printf "  ${C_BLU}OS      ${C_DIM}:${C_RST} ${C_WHT}%s${C_RST}\n" "$MARKAZ_OS"
printf "  ${C_BLU}Kernel  ${C_DIM}:${C_RST} %s\n" "$(uname -r)"
printf "  ${C_BLU}User    ${C_DIM}:${C_RST} ${C_GRN}%s@%s${C_RST}\n" "$(id -un)" "$(hostname)"
printf "  ${C_BLU}Web     ${C_DIM}:${C_RST} %s  ${C_DIM}|${C_RST}  %s\n" "$MARKAZ_WEBSITE" "$MARKAZ_SOCIAL"
printf "  ${C_DIM}──────────────────────────────────────────────${C_RST}\n"
printf "\n"
BANNER_EOF
chmod 755 "$OVERLAY_DIR/etc/hikmah/markaz-banner.sh"

# Wire Markaz as XFCE TerminalEmulator Helper (Right-Click Desktop -> Open Terminal Here!)
cat << 'HELPER_EOF' > "$OVERLAY_DIR/usr/share/xfce4/helpers/markaz.desktop"
[Desktop Entry]
Version=1.0
Encoding=UTF-8
Icon=markaz
Name=Markaz
StartupNotify=false
Terminal=false
Type=X-XFCE-Helper
X-XFCE-Binaries=markaz;
X-XFCE-Category=TerminalEmulator
X-XFCE-Commands=%B;
X-XFCE-CommandsWithParameter=%B -e "%s";
HELPER_EOF

cat << 'EOF' > "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/xfce4/helpers.rc"
TerminalEmulator=markaz
EOF

# Application Menu Entry + Desktop Launcher for Markaz
cat << 'APP_EOF' > "$OVERLAY_DIR/usr/share/applications/markaz.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=Markaz
GenericName=Terminal
Comment=Hikmah OS Native Command Terminal
Exec=/usr/bin/markaz
Icon=markaz
Terminal=false
Categories=System;TerminalEmulator;
StartupNotify=false
APP_EOF

cp -f "$OVERLAY_DIR/usr/share/applications/markaz.desktop" "$OVERLAY_DIR/etc/hikmah/skel-admin/Desktop/Markaz.desktop"
chmod 755 "$OVERLAY_DIR/etc/hikmah/skel-admin/Desktop/Markaz.desktop"

# Clean .bashrc for admin with Markaz startup banner + OSC7 CWD reporting (for New Tab CWD sync!)
cat << 'BASHRC_EOF' > "$OVERLAY_DIR/etc/hikmah/skel-admin/.bashrc"
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
export LANG=C.UTF-8

# Emit OSC 7 working directory & title so Markaz tabs inherit current folder automatically
__markaz_prompt_hook() {
    printf '\033]7;file://%s%s\007' "$(hostname)" "$PWD"
    printf '\033]0;%s\007' "${PWD/#$HOME/~}"
}
PROMPT_COMMAND="__markaz_prompt_hook"

PS1='\[\033[1;36m\]\u@hikmah\[\033[0m\]:\[\033[1;34m\]\w\[\033[0m\]\$ '
alias ll='ls -alF --color=auto'
alias ls='ls --color=auto'

if [ -t 1 ] && [ "${HIKMAH_TERMINAL:-}" = "markaz" ] && [ -z "${MARKAZ_BANNER_SHOWN:-}" ]; then
    export MARKAZ_BANNER_SHOWN=1
    [ -r /etc/hikmah/markaz-banner.sh ] && sh /etc/hikmah/markaz-banner.sh
fi
BASHRC_EOF

# ---- 4. Apply Overlay to RootFS & Sync Admin/Root Profiles (Strict chmod 700!) ----
echo "[4/5] Overlay apply aur user privacy (chmod 700) sync kar raha hoon..."
(cd "$OVERLAY_DIR" && tar -cf - .) | (cd "$ROOTFS_DIR" && sudo tar --no-same-owner -xf -)
sudo chmod 755 "$ROOTFS_DIR/etc/hikmah/markaz-banner.sh"

sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CHROOT_PROF_EOF'
rm -f /home/admin/.Xresources /home/admin/Desktop/Terminal-Test.desktop
cp -a /etc/hikmah/skel-admin/. /home/admin/
chmod 755 /home/admin/Desktop/Markaz.desktop
chown -R admin:admin /home/admin
chmod 700 /home/admin

cat << 'ROOTRC_EOF' > /root/.bashrc
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
export LANG=C.UTF-8
PS1='\[\033[1;31m\]root@hikmah\[\033[0m\]:\[\033[1;34m\]\w\[\033[0m\]# '
alias ll='ls -alF --color=auto'
alias ls='ls --color=auto'
if [ -t 1 ] && [ "${HIKMAH_TERMINAL:-}" = "markaz" ] && [ -z "${MARKAZ_BANNER_SHOWN:-}" ]; then
    export MARKAZ_BANNER_SHOWN=1
    [ -r /etc/hikmah/markaz-banner.sh ] && sh /etc/hikmah/markaz-banner.sh
fi
ROOTRC_EOF

update-desktop-database /usr/share/applications 2>/dev/null || true
CHROOT_PROF_EOF

# ---- 5. Repack Persistent 2.5 GB Ext4 Root Disk ----
echo "[5/5] Persistent Root Disk ($ROOT_IMG) repack kar raha hoon (~10s)..."
rm -f "$ROOT_IMG"
truncate -s 2560M "$ROOT_IMG"
mkfs.ext4 -q -F -L HIKMAH_ROOT "$ROOT_IMG"

mkdir -p "$MNT_DIR"
sudo mount -o loop "$ROOT_IMG" "$MNT_DIR"
sudo cp -a "$ROOTFS_DIR"/. "$MNT_DIR"/
sync
sudo umount "$MNT_DIR"
rmdir "$MNT_DIR" 2>/dev/null || true

cp -f "$0" "$SCRIPTS_DIR/p2-markaz-terminal.sh" 2>/dev/null || true
chmod 755 "$SCRIPTS_DIR/p2-markaz-terminal.sh" 2>/dev/null || true
sudo chown -R "$REAL_USER:$REAL_USER" "$SRC_DIR" "$OVERLAY_DIR" "$SCRIPTS_DIR" "$OUT_DIR"

echo ""
echo "=================================================================="
echo "  PHASE 2 COMPLETE! Markaz Terminal Ready (xterm/uxterm Purged)."
echo "=================================================================="
echo "  Source    : $SRC_DIR/markaz.c (tracked in Git)"
echo "  Banner    : $OVERLAY_DIR/etc/hikmah/markaz-banner.sh (editable)"
echo "  Root Disk : $ROOT_IMG (virtual 2.5G, actual $(du -h "$ROOT_IMG" | awk '{print $1}'))"
echo "  Run QEMU  : bash $SCRIPTS_DIR/run-hikmah-v2.sh"
echo "  Git Save  : bash $SCRIPTS_DIR/git-save.sh \"Phase 2 Complete: Markaz Terminal\""
echo "  Next      : Phase 3 (Hikmah Files — Rebranded & Patched Thunar)"
echo "=================================================================="
