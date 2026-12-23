// Módulo de GTK 3 (GTK_MODULES=bc-esquinas): las ventanas de las apps que no son de BC llevan las cuatro esquinas
// redondeadas, como las de macOS, también sin aceleración 3D.
// GTK 3 redondea la barra de título pero no puede recortar el contenido: abajo quedaban en ángulo recto (Mousepad…).
// Aquí se dibuja la ventana como siempre y después se borran las esquinas; cuesta cuatro trazos por repintado.
// Con Hyprland las redondea el compositor; aquí solo se atiende el botón de minimizar.
#include <gtk/gtk.h>
#include <gmodule.h>
#include <string.h>

#define RADIO 16      // Theme.windowRadius

static gboolean (*dibujar_gtk)(GtkWidget *, cairo_t *);

static void unir(GtkWidget *w, gpointer data) {
    GtkAllocation a, *t = data;
    if (!gtk_widget_get_visible(w)) return;
    gtk_widget_get_allocation(w, &a);
    if (a.width <= 1 || a.height <= 1) return;
    if (t->width == 0) *t = a; else gdk_rectangle_union(t, &a, t);
}

static void esquina(cairo_t *cr, double x, double y, double dx, double dy) {   // (x, y) = vértice; dx, dy hacia dentro
    const double cx = x + dx * RADIO, cy = y + dy * RADIO;
    cairo_move_to(cr, x, y);
    cairo_line_to(cr, x, cy);
    // Arco del lado vertical al horizontal
    const double a0 = dx > 0 ? G_PI : 0, a1 = dy > 0 ? -G_PI / 2 : G_PI / 2;
    if ((dx > 0) == (dy > 0)) cairo_arc(cr, cx, cy, RADIO, dx > 0 ? G_PI : 0, dy > 0 ? 3 * G_PI / 2 : G_PI / 2);
    else cairo_arc_negative(cr, cx, cy, RADIO, a0, a1);
    cairo_close_path(cr);
}

static gboolean dibujar(GtkWidget *w, cairo_t *cr) {
    const gboolean r = dibujar_gtk(w, cr);
    GtkStyleContext *c = gtk_widget_get_style_context(w);
    GdkWindow *g = gtk_widget_get_window(w);
    if (!g || gtk_window_get_window_type(GTK_WINDOW(w)) != GTK_WINDOW_TOPLEVEL || !gtk_style_context_has_class(c, "csd")
        || (gdk_window_get_state(g) & (GDK_WINDOW_STATE_MAXIMIZED | GDK_WINDOW_STATE_FULLSCREEN | GDK_WINDOW_STATE_TILED)))
        return r;
    GtkAllocation t = {0, 0, 0, 0};
    gtk_container_forall(GTK_CONTAINER(w), unir, &t);          // barra de título + contenido, sin la sombra
    if (t.width < 4 * RADIO || t.height < 4 * RADIO) return r;
    const double x0 = t.x, y0 = t.y, x1 = t.x + t.width, y1 = t.y + t.height;
    cairo_save(cr);
    cairo_set_operator(cr, CAIRO_OPERATOR_DEST_OUT);
    cairo_set_source_rgba(cr, 0, 0, 0, 1);
    esquina(cr, x0, y0, 1, 1); esquina(cr, x1, y0, -1, 1); esquina(cr, x0, y1, 1, -1); esquina(cr, x1, y1, -1, -1);
    cairo_fill(cr);
    cairo_restore(cr);
    // En el hueco va la sombra del tema, con la forma redondeada (la que había la tapaba el contenido)
    static GQuark q;
    if (!q) q = g_quark_from_static_string("bc-esquinas");
    GtkStyleContext *d = g_object_get_qdata(G_OBJECT(w), q);
    if (!d) {
        GtkWidgetPath *p = gtk_widget_path_copy(gtk_widget_get_path(w));
        const gint k = gtk_widget_path_append_type(p, GTK_TYPE_BIN);
        gtk_widget_path_iter_set_object_name(p, k, "decoration");
        d = gtk_style_context_new();
        gtk_style_context_set_path(d, p);
        gtk_style_context_set_parent(d, c);
        gtk_widget_path_unref(p);
        g_object_set_qdata_full(G_OBJECT(w), q, d, g_object_unref);
    }
    gtk_style_context_set_state(d, gtk_style_context_get_state(c));
    cairo_save(cr);
    esquina(cr, x0, y0, 1, 1); esquina(cr, x1, y0, -1, 1); esquina(cr, x0, y1, 1, -1); esquina(cr, x1, y1, -1, -1);
    cairo_clip(cr);
    cairo_set_operator(cr, CAIRO_OPERATOR_DEST_OVER);
    gtk_render_background(d, cr, t.x, t.y, t.width, t.height);
    cairo_restore(cr);
    return r;
}

// Semáforo de las apps GTK 3: sway no atiende sus peticiones de minimizar ni maximizar (y Hyprland, la de minimizar), así
// que se le piden al panel de BC. Solo se mira el clic en esos dos botones y el doble clic en la barra de título.
static void pedir(const char *que) {
    char *orden[] = {"bc-ctl", (char *)que, NULL};
    g_spawn_async(NULL, orden, NULL, G_SPAWN_SEARCH_PATH | G_SPAWN_STDOUT_TO_DEV_NULL | G_SPAWN_STDERR_TO_DEV_NULL, NULL, NULL, NULL, NULL);
}

static gboolean al_pulsar(GSignalInvocationHint *h, guint n, const GValue *v, gpointer data) {
    (void)h; (void)n; (void)data;
    GtkWidget *b = g_value_get_object(v);
    GtkStyleContext *c = gtk_widget_get_style_context(b);
    if (!gtk_style_context_has_class(c, "titlebutton")) return TRUE;
    if (gtk_style_context_has_class(c, "minimize")) pedir("minimize");
    else if (gtk_style_context_has_class(c, "maximize") && !g_getenv("HYPRLAND_INSTANCE_SIGNATURE")) pedir("zoom");
    return TRUE;
}

G_MODULE_EXPORT void gtk_module_init(gint *argc, gchar ***argv) {
    (void)argc; (void)argv;
    const char *n = g_get_prgname();
    // Firefox y Thunderbird dibujan su propia ventana (bc-firefox.css)
    if (n && (strstr(n, "firefox") || strstr(n, "thunderbird"))) return;
    if (!gdk_screen_get_default()) return;
    g_type_class_ref(GTK_TYPE_BUTTON);
    g_signal_add_emission_hook(g_signal_lookup("clicked", GTK_TYPE_BUTTON), 0, al_pulsar, NULL, NULL);
    // Fallo del tema MacTahoe: una regla pensada para otra app deja transparente el papel del editor de Mousepad (texto
    // claro sobre blanco, ilegible en el aspecto oscuro)
    GtkCssProvider *f = gtk_css_provider_new();
    gtk_css_provider_load_from_data(f,
        "window.background.csd > box.vertical > notebook > stack > scrolledwindow.frame > textview > text"
        " { background-color: @theme_base_color; border-radius: 0; }", -1, NULL);
    gtk_style_context_add_provider_for_screen(gdk_screen_get_default(), GTK_STYLE_PROVIDER(f), GTK_STYLE_PROVIDER_PRIORITY_USER - 1);
    g_object_unref(f);
    if (g_getenv("HYPRLAND_INSTANCE_SIGNATURE")) return;      // el compositor ya redondea
    // Las clases derivadas copian esta función al crearse: hay que ponerla antes de que exista ninguna ventana
    GtkWidgetClass *k = GTK_WIDGET_CLASS(g_type_class_ref(GTK_TYPE_WINDOW));
    dibujar_gtk = k->draw;
    k->draw = dibujar;
    // El tema también lo sabe: sombra con la misma forma y esquinas marcadas como transparentes para el compositor
    GtkCssProvider *p = gtk_css_provider_new();
    gtk_css_provider_load_from_data(p,
        "window.csd:not(.solid-csd) decoration { border-radius: 16px; }"
        "window.csd:not(.solid-csd) { border-radius: 0 0 16px 16px; }"
        "window.csd:not(.solid-csd) > .titlebar, window.csd:not(.solid-csd) headerbar.titlebar { border-radius: 16px 16px 0 0; }"
        "window.csd.maximized decoration, window.csd.fullscreen decoration, window.csd.tiled decoration,"
        "window.csd.maximized, window.csd.fullscreen, window.csd.tiled,"
        "window.csd.maximized > .titlebar, window.csd.fullscreen > .titlebar, window.csd.tiled > .titlebar { border-radius: 0; }", -1, NULL);
    gtk_style_context_add_provider_for_screen(gdk_screen_get_default(), GTK_STYLE_PROVIDER(p), GTK_STYLE_PROVIDER_PRIORITY_USER - 1);
    g_object_unref(p);
}

G_MODULE_EXPORT const char *g_module_check_init(GModule *m) { g_module_make_resident(m); return NULL; }
