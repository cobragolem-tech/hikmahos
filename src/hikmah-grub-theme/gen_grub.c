#include <cairo.h>
#include <math.h>
#include <pango/pangocairo.h>
#include <stdio.h>

static void rr(cairo_t *c, double x, double y, double w, double h, double r) {
    cairo_new_sub_path(c);
    cairo_arc(c, x + w - r, y + r,     r, -M_PI * 0.5, 0);
    cairo_arc(c, x + w - r, y + h - r, r, 0,           M_PI * 0.5);
    cairo_arc(c, x + r,     y + h - r, r, M_PI * 0.5,  M_PI);
    cairo_arc(c, x + r,     y + r,     r, M_PI,        M_PI * 1.5);
    cairo_close_path(c);
}

static void draw_txt(cairo_t *c, const char *t, const char *f, double y,
                     double r, double g, double b, double a) {
    PangoLayout *l = pango_cairo_create_layout(c);
    PangoFontDescription *fd = pango_font_description_from_string(f);
    pango_layout_set_font_description(l, fd);
    pango_layout_set_text(l, t, -1);
    int w = 0, h = 0;
    pango_layout_get_pixel_size(l, &w, &h);
    cairo_set_source_rgba(c, r, g, b, a);
    cairo_move_to(c, (1920.0 - w) * 0.5, y);
    pango_cairo_show_layout(c, l);
    pango_font_description_free(fd);
    g_object_unref(l);
}

static void save_png(cairo_surface_t *s, cairo_t *c, const char *dir, const char *name) {
    char p[512];
    snprintf(p, sizeof(p), "%s/%s", dir, name);
    cairo_destroy(c);
    cairo_surface_write_to_png(s, p);
    cairo_surface_destroy(s);
}

static void make_select_slices(const char *dir) {
    const int W = 120, H = 48, CAP = 14;
    cairo_surface_t *full = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, W, H);
    cairo_t *c = cairo_create(full);
    cairo_set_antialias(c, CAIRO_ANTIALIAS_BEST);

    rr(c, 1.5, 2.5, W - 3.0, H - 5.0, 10.0);
    cairo_pattern_t *g = cairo_pattern_create_linear(0, 2, 0, H - 2);
    cairo_pattern_add_color_stop_rgba(g, 0.0, 0.04, 0.56, 0.88, 0.42);
    cairo_pattern_add_color_stop_rgba(g, 1.0, 0.01, 0.36, 0.66, 0.36);
    cairo_set_source(c, g);
    cairo_fill_preserve(c);
    cairo_pattern_destroy(g);
    cairo_set_source_rgba(c, 0.30, 0.82, 1.00, 0.78);
    cairo_set_line_width(c, 1.5);
    cairo_stroke(c);
    cairo_destroy(c);

    cairo_surface_t *sw = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, CAP, H);
    c = cairo_create(sw); cairo_set_source_surface(c, full, 0, 0); cairo_paint(c);
    save_png(sw, c, dir, "select_w.png");

    cairo_surface_t *sc = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, 32, H);
    c = cairo_create(sc); cairo_set_source_surface(c, full, -CAP, 0); cairo_paint(c);
    save_png(sc, c, dir, "select_c.png");

    cairo_surface_t *se = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, CAP, H);
    c = cairo_create(se); cairo_set_source_surface(c, full, -(W - CAP), 0); cairo_paint(c);
    save_png(se, c, dir, "select_e.png");

    cairo_surface_destroy(full);
}

static void make_menu_slices(const char *dir) {
    const int S = 96, R = 16;
    cairo_surface_t *full = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, S, S);
    cairo_t *c = cairo_create(full);
    cairo_set_antialias(c, CAIRO_ANTIALIAS_BEST);

    rr(c, 1.0, 1.0, S - 2.0, S - 2.0, 14.0);
    cairo_set_source_rgba(c, 0.055, 0.085, 0.155, 0.82);
    cairo_fill_preserve(c);
    cairo_set_source_rgba(c, 0.35, 0.55, 0.80, 0.22);
    cairo_set_line_width(c, 1.2);
    cairo_stroke(c);
    cairo_destroy(c);

    struct { const char *n; int x, y, w, h; } parts[9] = {
        { "menu_nw.png", 0,     0,     R,         R         },
        { "menu_n.png",  R,     0,     S - 2 * R, R         },
        { "menu_ne.png", S - R, 0,     R,         R         },
        { "menu_w.png",  0,     R,     R,         S - 2 * R },
        { "menu_c.png",  R,     R,     S - 2 * R, S - 2 * R },
        { "menu_e.png",  S - R, R,     R,         S - 2 * R },
        { "menu_sw.png", 0,     S - R, R,         R         },
        { "menu_s.png",  R,     S - R, S - 2 * R, R         },
        { "menu_se.png", S - R, S - R, R,         R         }
    };
    for (int i = 0; i < 9; i++) {
        cairo_surface_t *p = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, parts[i].w, parts[i].h);
        c = cairo_create(p);
        cairo_set_source_surface(c, full, -parts[i].x, -parts[i].y);
        cairo_paint(c);
        save_png(p, c, dir, parts[i].n);
    }
    cairo_surface_destroy(full);
}

int main(int ac, char **av) {
    if (ac < 2) return 1;
    const char *dir = av[1];

    cairo_surface_t *s = cairo_image_surface_create(CAIRO_FORMAT_RGB24, 1920, 1080);
    cairo_t *c = cairo_create(s);
    cairo_set_antialias(c, CAIRO_ANTIALIAS_BEST);

    cairo_pattern_t *bg = cairo_pattern_create_linear(0, 0, 0, 1080);
    cairo_pattern_add_color_stop_rgb(bg, 0.0, 0.020, 0.036, 0.082);
    cairo_pattern_add_color_stop_rgb(bg, 0.6, 0.024, 0.048, 0.105);
    cairo_pattern_add_color_stop_rgb(bg, 1.0, 0.010, 0.018, 0.042);
    cairo_set_source(c, bg); cairo_paint(c); cairo_pattern_destroy(bg);

    cairo_pattern_t *gl = cairo_pattern_create_radial(960, 210, 15, 960, 210, 480);
    cairo_pattern_add_color_stop_rgba(gl, 0.0, 0.05, 0.54, 0.94, 0.24);
    cairo_pattern_add_color_stop_rgba(gl, 1.0, 0.0, 0.0, 0.0, 0.0);
    cairo_set_source(c, gl); cairo_paint(c); cairo_pattern_destroy(gl);

    draw_txt(c, "Hikmah OS 2.0", "Sans Bold 44", 156, 0.97, 0.99, 1.0, 0.98);
    draw_txt(c, "Zahida Edition  •  Powered by Debian", "Sans 16", 228, 0.62, 0.72, 0.84, 0.88);
    rr(c, 880, 272, 160, 3.5, 1.75);
    cairo_set_source_rgba(c, 0.22, 0.78, 0.99, 0.88); cairo_fill(c);
    draw_txt(c, "↑ / ↓ Select OS   •   Enter Boot   •   E Edit   •   C GRUB Shell",
             "Sans 13", 1004, 0.60, 0.70, 0.82, 0.78);
    save_png(s, c, dir, "background.png");

    make_select_slices(dir);
    make_menu_slices(dir);
    return 0;
}
