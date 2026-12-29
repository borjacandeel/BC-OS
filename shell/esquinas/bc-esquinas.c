// Módulo de GTK 3 (GTK_MODULES=bc-esquinas): las ventanas de las apps que no son de BC llevan las cuatro esquinas
// redondeadas, como las de macOS, también sin aceleración 3D.
// GTK 3 redondea la barra de título pero no puede recortar el contenido: abajo quedaban en ángulo recto (Mousepad…).
// Aquí se dibuja la ventana como siempre y después se borran las esquinas; cuesta cuatro trazos por repintado.
// Con Hyprland las redondea el compositor; aquí solo se atiende el botón de minimizar.
// Sus diálogos de Abrir y Guardar son los de BC (dialogos.c).
// También le pasa sus menús a la barra de arriba, si la hay (appmenu-gtk-module): es aquí donde se decide, al abrirse la app,
// porque sin nadie que los enseñe la app se quedaría sin ellos.
#include <gtk/gtk.h>
#ifdef GDK_WINDOWING_WAYLAND
#include <gdk/gdkwayland.h>
#endif
#include <gmodule.h>
#include <string.h>
#include "dialogos.h"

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

// Los tres símbolos del semáforo salen a la vez, como en macOS (GTK solo sabe del botón señalado), y al dejar el puntero en el
// verde el panel saca el menú para organizar la ventana
static guint verde, fuera;
static gboolean ofrecido;
static gboolean ofrecer(gpointer b) {
    GtkWidget *cab = gtk_widget_get_ancestor(b, GTK_TYPE_HEADER_BAR);
    int x = 0, y = 0;
    char *orden[] = {"bc-ctl", "green", NULL, NULL};
    verde = 0;
    if (!cab || !gtk_widget_translate_coordinates(b, cab, gtk_widget_get_allocated_width(b) / 2, gtk_widget_get_allocated_height(b) / 2, &x, &y)) return G_SOURCE_REMOVE;
    ofrecido = TRUE;
    orden[2] = g_strdup_printf("%d,%d", x, y);
    g_spawn_async(NULL, orden, NULL, G_SPAWN_SEARCH_PATH | G_SPAWN_STDOUT_TO_DEV_NULL | G_SPAWN_STDERR_TO_DEV_NULL, NULL, NULL, NULL, NULL);
    g_free(orden[2]);
    return G_SOURCE_REMOVE;
}
static void retirar(const char *como) {
    char *orden[] = {"bc-ctl", "green", (char *)como, NULL};
    if (verde) g_source_remove(verde);
    if (ofrecido) g_spawn_async(NULL, orden, NULL, G_SPAWN_SEARCH_PATH | G_SPAWN_STDOUT_TO_DEV_NULL | G_SPAWN_STDERR_TO_DEV_NULL, NULL, NULL, NULL, NULL);
    verde = 0; ofrecido = FALSE;
}
static gboolean apagar(gpointer cab) { fuera = 0; gtk_style_context_remove_class(gtk_widget_get_style_context(cab), "bc-encima"); return G_SOURCE_REMOVE; }
static gboolean al_pasar(GSignalInvocationHint *h, guint n, const GValue *v, gpointer entra) {
    (void)h; (void)n;
    GtkWidget *b = g_value_get_object(v), *cab;
    if (!GTK_IS_BUTTON(b) || !gtk_style_context_has_class(gtk_widget_get_style_context(b), "titlebutton") || !(cab = gtk_widget_get_ancestor(b, GTK_TYPE_HEADER_BAR))) return TRUE;
    const gboolean es_verde = gtk_style_context_has_class(gtk_widget_get_style_context(b), "maximize");
    GtkWidget *w = gtk_widget_get_toplevel(b);
    if (fuera) { g_source_remove(fuera); fuera = 0; }
    if (entra) gtk_style_context_add_class(gtk_widget_get_style_context(cab), "bc-encima");
    // De un botón a otro hay un hueco: los símbolos no se apagan por cruzarlo
    else fuera = g_timeout_add_full(G_PRIORITY_DEFAULT, 90, apagar, g_object_ref(cab), g_object_unref);
    if (es_verde && !entra) retirar("out");
    else if (es_verde && !verde && GTK_IS_WINDOW(w) && gtk_window_is_active(GTK_WINDOW(w))) verde = g_timeout_add_full(G_PRIORITY_DEFAULT, 700, ofrecer, g_object_ref(b), g_object_unref);
    return TRUE;
}

static gboolean al_pulsar(GSignalInvocationHint *h, guint n, const GValue *v, gpointer data) {
    (void)h; (void)n; (void)data;
    GtkWidget *b = g_value_get_object(v);
    GtkStyleContext *c = gtk_widget_get_style_context(b);
    if (!gtk_style_context_has_class(c, "titlebutton")) return TRUE;
    if (gtk_style_context_has_class(c, "maximize")) retirar("off");
    if (gtk_style_context_has_class(c, "minimize")) pedir("minimize");
    else if (gtk_style_context_has_class(c, "maximize") && !g_getenv("HYPRLAND_INSTANCE_SIGNATURE")) pedir("zoom");
    return TRUE;
}

// ¿Hay barra de BC, y el compositor sabe decirle de qué ventana es cada menú?
static gboolean hay_barra(void) {
    GDBusConnection *bus = g_bus_get_sync(G_BUS_TYPE_SESSION, NULL, NULL);
    if (!bus) return FALSE;
    gboolean ok = FALSE;
    GVariant *r = g_dbus_connection_call_sync(bus, "org.freedesktop.DBus", "/", "org.freedesktop.DBus", "NameHasOwner",
        g_variant_new("(s)", "com.canonical.AppMenu.Registrar"), G_VARIANT_TYPE("(b)"), G_DBUS_CALL_FLAGS_NONE, 500, NULL, NULL);
    if (r) { g_variant_get(r, "(b)", &ok); g_variant_unref(r); }
    g_object_unref(bus);
#ifdef GDK_WINDOWING_WAYLAND
    GdkDisplay *d = gdk_display_get_default();
    if (ok && GDK_IS_WAYLAND_DISPLAY(d)) ok = gdk_wayland_display_query_registry(d, "org_kde_kwin_appmenu_manager");
#endif
    return ok;
}

// Atajos de los menús. appmenu-gtk-module los pierde por el camino (los apunta como «x-canonical-accel» y su traductor busca
// «accel»), así que el panel se los pregunta aquí: org.bcos.Atajos.Lista → { "Archivo\tNuevo": "<Primary>n" }
static gboolean es_el(GtkAccelKey *k, GClosure *c, gpointer d) { (void)k; return c == d; }

static char *atajo_de(GtkWidget *item) {
    guint tecla = 0;
    GdkModifierType mods = 0;
    GtkAccelKey k;
    const char *ruta = gtk_menu_item_get_accel_path(GTK_MENU_ITEM(item));
    if (ruta && gtk_accel_map_lookup_entry(ruta, &k)) { tecla = k.accel_key; mods = k.accel_mods; }
    if (!tecla) {
        GList *l = gtk_widget_list_accel_closures(item);
        for (GList *i = l; i && !tecla; i = i->next) {
            GtkAccelGroup *g = gtk_accel_group_from_accel_closure(i->data);
            GtkAccelKey *f = g ? gtk_accel_group_find(g, es_el, i->data) : NULL;
            if (f) { tecla = f->accel_key; mods = f->accel_mods; }
        }
        g_list_free(l);
    }
    GtkWidget *t = gtk_bin_get_child(GTK_BIN(item));
    if (!tecla && GTK_IS_ACCEL_LABEL(t)) gtk_accel_label_get_accel(GTK_ACCEL_LABEL(t), &tecla, &mods);
    return tecla ? gtk_accelerator_name(tecla, mods) : NULL;
}

typedef struct { GVariantBuilder *b; const char *ruta; int hondo; } Paso;
static void apuntar(GtkWidget *w, gpointer data) {
    Paso *p = data;
    if (!GTK_IS_MENU_ITEM(w)) return;
    const char *nombre = gtk_menu_item_get_label(GTK_MENU_ITEM(w));
    if (!nombre || !*nombre || p->hondo > 6) return;
    char *ruta = p->ruta ? g_strconcat(p->ruta, "\t", nombre, NULL) : g_strdup(nombre), *a = atajo_de(w);
    if (a) g_variant_builder_add(p->b, "{ss}", ruta, a);
    GtkWidget *sub = gtk_menu_item_get_submenu(GTK_MENU_ITEM(w));
    Paso q = { p->b, ruta, p->hondo + 1 };
    if (sub) gtk_container_forall(GTK_CONTAINER(sub), apuntar, &q);
    g_free(a); g_free(ruta);
}
static void buscar_barra(GtkWidget *w, gpointer data) {
    if (GTK_IS_MENU_BAR(w)) gtk_container_forall(GTK_CONTAINER(w), apuntar, data);
    else if (GTK_IS_CONTAINER(w)) gtk_container_forall(GTK_CONTAINER(w), buscar_barra, data);
}
// Apps cuya barra es un GMenuModel (GtkApplication): el atajo va con la acción
static void recorrer(GtkApplication *app, GMenuModel *m, const char *ruta, int hondo, GVariantBuilder *b) {
    for (int i = 0, n = g_menu_model_get_n_items(m); i < n && hondo < 12; i++) {
        char *nombre = NULL, *accion = NULL, *a = NULL;
        g_menu_model_get_item_attribute(m, i, G_MENU_ATTRIBUTE_LABEL, "s", &nombre);
        g_menu_model_get_item_attribute(m, i, "accel", "s", &a);
        char *q = nombre && *nombre ? (ruta ? g_strconcat(ruta, "\t", nombre, NULL) : g_strdup(nombre)) : g_strdup(ruta);
        if (!a && g_menu_model_get_item_attribute(m, i, G_MENU_ATTRIBUTE_ACTION, "s", &accion)) {
            GVariant *v = g_menu_model_get_item_attribute_value(m, i, G_MENU_ATTRIBUTE_TARGET, NULL);
            char *entera = g_action_print_detailed_name(accion, v), **l = gtk_application_get_accels_for_action(app, entera);
            if (l && l[0]) a = g_strdup(l[0]);
            g_strfreev(l); g_free(entera);
            if (v) g_variant_unref(v);
        }
        if (a && q) g_variant_builder_add(b, "{ss}", q, a);
        for (int k = 0; k < 2; k++) {
            GMenuModel *h = g_menu_model_get_item_link(m, i, k ? G_MENU_LINK_SUBMENU : G_MENU_LINK_SECTION);
            if (h) { recorrer(app, h, q, hondo + 1, b); g_object_unref(h); }
        }
        g_free(nombre); g_free(accion); g_free(a); g_free(q);
    }
}

static void lista(GDBusConnection *c, const char *quien, const char *ruta, const char *iface, const char *m, GVariant *args, GDBusMethodInvocation *inv, gpointer d) {
    (void)c; (void)quien; (void)ruta; (void)iface; (void)m; (void)args; (void)d;
    GVariantBuilder b;
    g_variant_builder_init(&b, G_VARIANT_TYPE("a{ss}"));
    Paso p = { &b, NULL, 0 };
    GList *l = gtk_window_list_toplevels();
    for (GList *i = l; i; i = i->next) buscar_barra(i->data, &p);
    g_list_free(l);
    GApplication *app = g_application_get_default();
    GMenuModel *barra = GTK_IS_APPLICATION(app) ? gtk_application_get_menubar(GTK_APPLICATION(app)) : NULL;
    if (barra) recorrer(GTK_APPLICATION(app), barra, NULL, 0, &b);
    g_dbus_method_invocation_return_value(inv, g_variant_new("(a{ss})", &b));
}
static void contar_atajos(void) {
    static const GDBusInterfaceVTable tabla = { .method_call = lista };
    GDBusNodeInfo *n = g_dbus_node_info_new_for_xml("<node><interface name='org.bcos.Atajos'><method name='Lista'><arg type='a{ss}' direction='out'/></method></interface></node>", NULL);
    GDBusConnection *bus = g_bus_get_sync(G_BUS_TYPE_SESSION, NULL, NULL);
    if (n && bus) g_dbus_connection_register_object(bus, "/org/bcos/Atajos", n->interfaces[0], &tabla, NULL, NULL, NULL);
}

static void menus_en_la_barra(gint *argc, gchar ***argv) {
    typedef void (*Inicio)(gint *, gchar ***);
    Inicio inicio;
    if (!hay_barra()) return;
    GModule *m = g_module_open("/usr/lib/gtk-3.0/modules/libappmenu-gtk-module.so", G_MODULE_BIND_LAZY | G_MODULE_BIND_LOCAL);
    if (!m) return;
    g_module_make_resident(m);
    if (!g_module_symbol(m, "gtk_module_init", (gpointer *)&inicio) || !inicio) return;
    g_setenv("UBUNTU_MENUPROXY", "1", TRUE);
    inicio(argc, argv);
    g_object_set(gtk_settings_get_default(), "gtk-shell-shows-menubar", TRUE, NULL);
    contar_atajos();
}

// Barra de título de las ventanas GTK 3 que solo llevan el nombre: la de GTK y la de Mousepad, que se pone una suya de 17 px con los
// botones tocando los bordes. Igual que la que pone el compositor a las demás: 33 px, sus colores (/etc/bc/sway) y su letra
static void barra_de_titulo(GObject *ajustes, GParamSpec *cual, gpointer d) {
    static GtkCssProvider *p;
    (void)cual; (void)d;
    char *tema = NULL;
    gboolean oscuro = FALSE;
    g_object_get(ajustes, "gtk-theme-name", &tema, "gtk-application-prefer-dark-theme", &oscuro, NULL);
    const char *fijo = g_getenv("GTK_THEME");
    const char *t = fijo && *fijo ? fijo : tema ? tema : "";
    // Al cambiar de aspecto, una app abierta seguía pidiendo la versión oscura del tema claro: se quedaba a oscuras hasta reabrirla.
    // Si es la app quien quiere ir siempre a oscuras (un reproductor), se respeta
    static int antes = -1;
    const gboolean noche = strstr(t, "ark") != NULL;
    if (antes >= 0 && antes != noche && oscuro == antes) { antes = noche; g_free(tema); g_object_set(ajustes, "gtk-application-prefer-dark-theme", noche, NULL); return; }
    antes = noche;
    oscuro = oscuro || noche;
    #define BOTON(x) "headerbar.titlebar button.titlebutton" x
    #define ENCIMA(x) "headerbar.titlebar.bc-encima button.titlebutton" x
    #define CIRCULO(c) " { background-color: " c "; }"
    #define ACCION(x) "messagedialog .dialog-action-area button" x
    #define BARRAS(x) "headerbar.titlebar.default-decoration" x ", .mousepad > headerbar.titlebar" x
    char *css = g_strdup_printf(
        BARRAS("") " { min-height: 33px; padding: 0 6px; margin: 0; border: none; box-shadow: none; background: %s; color: %s; }"
        BARRAS(":backdrop") " { background: %s; color: %s; }"
        BARRAS(" .title") " { font-size: 13px; font-weight: 600; color: inherit; padding: 0 12px; }"
        // El semáforo, con los colores y la separación del de las demás ventanas; al pasar por encima, su símbolo
        BOTON("") " { min-width: 14px; min-height: 14px; padding: 0; border: 1px solid transparent; border-radius: 8px; background-clip: padding-box; box-shadow: none; margin: 0 0 0 1px; opacity: 1; color: transparent; -gtk-icon-transform: scale(0.62); transition: none; background-image: none; background-color: %s; }"
        BOTON(" image") " { margin: -1px; }"
        BOTON(".minimize") " { -gtk-icon-transform: translate(0, -3px) scale(0.62); }"      // el dibujo del tema va pegado abajo
        BOTON(".close:not(:backdrop)") CIRCULO("#FF5F57") BOTON(".minimize:not(:backdrop)") CIRCULO("#FEBC2E")
        BOTON(".maximize:not(:backdrop)") CIRCULO("#28C840")
        ENCIMA(".close") CIRCULO("#FF5F57") ENCIMA(".minimize") CIRCULO("#FEBC2E") ENCIMA(".maximize") CIRCULO("#28C840")
        ENCIMA("") " { color: rgba(0,0,0,0.55); }"
        // El verde, con las dos flechas de «pantalla completa» y no con un cuadrado
        ENCIMA(".maximize") " image { opacity: 0; }"
        ENCIMA(".maximize") " { background-image: -gtk-icontheme(\"view-fullscreen-symbolic\"); background-size: 10px 10px; background-position: center; background-repeat: no-repeat; }"
        BOTON(":active") " { opacity: 0.75; }"
        // Los avisos («¿Quiere guardar los cambios?»), como en macOS: sin barra de título (el tema la dejaba encima del texto), botones
        // en cápsula que se leen y el que pulsa Intro en azul. Esc los cierra
        "messagedialog .titlebar { min-height: 10px; padding: 0; } messagedialog .titlebar .title { font-size: 0; }"
        "messagedialog .titlebar button.titlebutton { opacity: 0; min-height: 0; min-width: 0; margin: 0; }"
        ACCION("") " { min-height: 20px; padding: 5px 14px; border-radius: 15px; border: none; box-shadow: none; background-image: none; background-color: %s; color: %s; font-weight: 500; transition: background-color 120ms; }"
        ACCION(":hover") " { background-color: %s; }"
        ACCION(".default") ", " ACCION(".suggested-action") " { background-color: #0A84FF; color: #FFFFFF; }"
        ACCION(".default:hover") ", " ACCION(".suggested-action:hover") " { background-color: #2B95FF; }"
        ACCION(".destructive-action") " { background-color: %s; color: #FF453A; }"
        ACCION(":active") " { background-color: %s; }",
        oscuro ? "#2C2C31" : "#ECECEE", oscuro ? "#ECECEE" : "#1D1D1F", oscuro ? "#1F1F23" : "#F6F6F7", oscuro ? "#7D7D83" : "#A1A1A6",
        oscuro ? "rgba(255,255,255,0.22)" : "rgba(0,0,0,0.18)",
        oscuro ? "rgba(255,255,255,0.13)" : "rgba(0,0,0,0.075)", oscuro ? "#ECECEE" : "#1D1D1F", oscuro ? "rgba(255,255,255,0.19)" : "rgba(0,0,0,0.12)",
        oscuro ? "rgba(255,69,58,0.18)" : "rgba(255,59,48,0.12)", oscuro ? "rgba(255,255,255,0.26)" : "rgba(0,0,0,0.18)");
    if (!p) {
        p = gtk_css_provider_new();
        gtk_style_context_add_provider_for_screen(gdk_screen_get_default(), GTK_STYLE_PROVIDER(p), GTK_STYLE_PROVIDER_PRIORITY_USER - 1);
    }
    gtk_css_provider_load_from_data(p, css, -1, NULL);
    g_free(css); g_free(tema);
}
// El texto de Mousepad empezaba pegado al borde de la ventana
// GTK dice al compositor «ponme tú el marco» también en las ventanas que no quieren ninguno (pantallas de bienvenida, avisos):
// se le corrige, o saldrían con barra de título
static gboolean al_salir(GSignalInvocationHint *i, guint n, const GValue *v, gpointer d) {
    (void)i; (void)n; (void)d;
#ifdef GDK_WINDOWING_WAYLAND
    GtkWidget *w = g_value_get_object(v);
    GdkWindow *g = GTK_IS_WINDOW(w) ? gtk_widget_get_window(w) : NULL;
    if (g && gtk_window_get_window_type(GTK_WINDOW(w)) == GTK_WINDOW_TOPLEVEL && !gtk_window_get_decorated(GTK_WINDOW(w)) && GDK_IS_WAYLAND_WINDOW(g)) gdk_wayland_window_announce_csd(g);
#endif
    return TRUE;
}
static gboolean al_nacer(GSignalInvocationHint *i, guint n, const GValue *v, gpointer d) {
    (void)i; (void)n; (void)d;
    GObject *o = g_value_get_object(v);
    if (!GTK_IS_TEXT_VIEW(o) || !strstr(g_get_prgname() ? g_get_prgname() : "", "mousepad")) return TRUE;
    GtkTextView *t = GTK_TEXT_VIEW(o);
    if (gtk_text_view_get_left_margin(t) < 12) { gtk_text_view_set_left_margin(t, 12); gtk_text_view_set_right_margin(t, 12); }
    if (gtk_text_view_get_top_margin(t) < 10) { gtk_text_view_set_top_margin(t, 10); gtk_text_view_set_bottom_margin(t, 10); }
    return TRUE;
}

static void esquinas_redondas(void) {
    g_type_class_ref(GTK_TYPE_BUTTON);
    g_signal_add_emission_hook(g_signal_lookup("clicked", GTK_TYPE_BUTTON), 0, al_pulsar, NULL, NULL);
    g_type_class_ref(GTK_TYPE_WIDGET);
    g_signal_add_emission_hook(g_signal_lookup("enter-notify-event", GTK_TYPE_WIDGET), 0, al_pasar, GINT_TO_POINTER(1), NULL);
    g_signal_add_emission_hook(g_signal_lookup("leave-notify-event", GTK_TYPE_WIDGET), 0, al_pasar, NULL, NULL);
    // Fallo del tema MacTahoe: una regla pensada para otra app deja transparente el papel del editor de Mousepad (texto
    // claro sobre blanco, ilegible en el aspecto oscuro)
    GtkCssProvider *f = gtk_css_provider_new();
    gtk_css_provider_load_from_data(f,
        "window.background.csd > box.vertical > notebook > stack > scrolledwindow.frame > textview > text"
        " { background-color: @theme_base_color; border-radius: 0; }", -1, NULL);
    gtk_style_context_add_provider_for_screen(gdk_screen_get_default(), GTK_STYLE_PROVIDER(f), GTK_STYLE_PROVIDER_PRIORITY_USER - 1);
    g_object_unref(f);
    GtkSettings *aj = gtk_settings_get_default();
    barra_de_titulo(G_OBJECT(aj), NULL, NULL);
    g_signal_connect(aj, "notify::gtk-theme-name", G_CALLBACK(barra_de_titulo), NULL);
    g_signal_connect(aj, "notify::gtk-application-prefer-dark-theme", G_CALLBACK(barra_de_titulo), NULL);
    g_signal_add_emission_hook(g_signal_lookup("realize", GTK_TYPE_WIDGET), 0, al_nacer, NULL, NULL);
    g_signal_add_emission_hook(g_signal_lookup("map", GTK_TYPE_WIDGET), 0, al_salir, NULL, NULL);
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

G_MODULE_EXPORT void gtk_module_init(gint *argc, gchar ***argv) {
    const char *n = g_get_prgname();
    // Firefox y Thunderbird dibujan su propia ventana (bc-firefox.css)
    if (n && (strstr(n, "firefox") || strstr(n, "thunderbird"))) return;
    if (!gdk_screen_get_default()) return;
    // Las esquinas, antes: el módulo de los menús crea sus clases de ventana al cargarse y se quedarían sin el recorte
    esquinas_redondas();
    bc_dialogos();
    menus_en_la_barra(argc, argv);
}

G_MODULE_EXPORT const char *g_module_check_init(GModule *m) { g_module_make_resident(m); return NULL; }
