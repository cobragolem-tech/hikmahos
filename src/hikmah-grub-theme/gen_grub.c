#include <cairo.h>
#include <math.h>
#include <pango/pangocairo.h>
#include <stdio.h>
static void rr(cairo_t *c,double x,double y,double w,double h,double r){
    cairo_new_sub_path(c);cairo_arc(c,x+w-r,y+r,r,-M_PI/2,0);cairo_arc(c,x+w-r,y+h-r,r,0,M_PI/2);
    cairo_arc(c,x+r,y+h-r,r,M_PI/2,M_PI);cairo_arc(c,x+r,y+r,r,M_PI,1.5*M_PI);cairo_close_path(c);
}
static void txt(cairo_t *c,const char *t,const char *f,double y,double r,double g,double b,double a){
    PangoLayout *l=pango_cairo_create_layout(c); PangoFontDescription *fd=pango_font_description_from_string(f);
    pango_layout_set_font_description(l,fd); pango_layout_set_text(l,t,-1);
    int w=0,h=0; pango_layout_get_pixel_size(l,&w,&h);
    cairo_set_source_rgba(c,r,g,b,a); cairo_move_to(c,(1920-w)*0.5,y); pango_cairo_show_layout(c,l);
    pango_font_description_free(fd); g_object_unref(l);
}
int main(int ac,char **av){
    if(ac<2)return 1; char p[512];
    cairo_surface_t *s=cairo_image_surface_create(CAIRO_FORMAT_RGB24,1920,1080); cairo_t *c=cairo_create(s);
    cairo_pattern_t *bg=cairo_pattern_create_linear(0,0,0,1080);
    cairo_pattern_add_color_stop_rgb(bg,0,.02,.035,.08); cairo_pattern_add_color_stop_rgb(bg,1,.01,.02,.045);
    cairo_set_source(c,bg); cairo_paint(c); cairo_pattern_destroy(bg);
    cairo_pattern_t *gl=cairo_pattern_create_radial(960,190,10,960,190,420);
    cairo_pattern_add_color_stop_rgba(gl,0,.06,.52,.92,.22); cairo_pattern_add_color_stop_rgba(gl,1,0,0,0,0);
    cairo_set_source(c,gl); cairo_paint(c); cairo_pattern_destroy(gl);
    txt(c,"Hikmah OS 2.0","Sans Bold 38",150,.96,.98,1,.96);
    txt(c,"Zahida Edition  •  Powered by Debian","Sans 14",214,.58,.68,.80,.82);
    rr(c,890,252,140,3,1.5); cairo_set_source_rgba(c,.22,.74,.97,.8); cairo_fill(c);
    txt(c,"↑ / ↓ Select OS   •   Enter Boot   •   E Edit   •   C Shell","Sans 12",1012,.58,.66,.78,.72);
    snprintf(p,sizeof(p),"%s/background.png",av[1]); cairo_destroy(c); cairo_surface_write_to_png(s,p); cairo_surface_destroy(s);
    s=cairo_image_surface_create(CAIRO_FORMAT_ARGB32,48,40); c=cairo_create(s);
    rr(c,1,2,46,36,8); cairo_set_source_rgba(c,.01,.52,.78,.34); cairo_fill_preserve(c);
    cairo_set_source_rgba(c,.22,.78,.99,.55); cairo_set_line_width(c,1.2); cairo_stroke(c);
    snprintf(p,sizeof(p),"%s/select_c.png",av[1]); cairo_destroy(c); cairo_surface_write_to_png(s,p); cairo_surface_destroy(s);
    s=cairo_image_surface_create(CAIRO_FORMAT_ARGB32,32,32); c=cairo_create(s);
    cairo_set_source_rgba(c,.06,.09,.16,.76); cairo_paint(c);
    snprintf(p,sizeof(p),"%s/menu_c.png",av[1]); cairo_destroy(c); cairo_surface_write_to_png(s,p); cairo_surface_destroy(s);
    return 0;
}
