// Abrir y Guardar de las apps GTK 3 (parte de bc-esquinas). Las que usan el diálogo antiguo (GtkFileChooserDialog: Mousepad,
// LibreOffice, Atril…) no preguntan al sistema: les salía el de GTK, que parece otro gestor de archivos. Aquí, cuando van a
// enseñarlo, se abre en su lugar el nativo (GtkFileChooserNative: el portal, el panel de BC) con lo mismo que habían pedido, y
// lo elegido se les devuelve como si lo hubieran hecho en el suyo: la app no se entera.
#include "dialogos.h"
#include <stdlib.h>
#include <string.h>

// El principio de la interfaz (gtkfilechooserprivate.h; GTK 3 está cerrado y ya no cambia): lo que se mira y lo que se responde
typedef struct {
    GTypeInterface base;
    gboolean (*set_current_folder)(GtkFileChooser *, GFile *, GError **);
    GFile *(*get_current_folder)(GtkFileChooser *);
    void (*set_current_name)(GtkFileChooser *, const char *);
    char *(*get_current_name)(GtkFileChooser *);
    gboolean (*select_file)(GtkFileChooser *, GFile *, GError **);
    void (*unselect_file)(GtkFileChooser *, GFile *);
    void (*select_all)(GtkFileChooser *);
    void (*unselect_all)(GtkFileChooser *);
    GSList *(*get_files)(GtkFileChooser *);
} Interfaz;

typedef struct { GtkFileChooserNative *panel; GFile *carpeta, *archivo; char *nombre; GSList *elegidos; GPtrArray *suyo; } Pedido;

static Interfaz gtk;                                  // las funciones de siempre
static void (*mostrar_gtk)(GtkWidget *);
static gboolean nativo;                               // GTK está sacando el nativo: si no hay portal, usa por dentro este mismo diálogo

static void olvidar(Pedido *p) { g_slist_free_full(p->elegidos, g_object_unref); p->elegidos = NULL; }
static void soltar(gpointer d) {
    Pedido *p = d;
    if (p->suyo) g_ptr_array_unref(p->suyo);
    if (p->panel) { gtk_native_dialog_hide(GTK_NATIVE_DIALOG(p->panel)); g_object_unref(p->panel); }
    g_clear_object(&p->carpeta); g_clear_object(&p->archivo); g_free(p->nombre); olvidar(p); g_free(p);
}
static Pedido *pedido(gpointer dialogo) {
    static GQuark q;
    if (!q) q = g_quark_from_static_string("bc-dialogo");
    Pedido *p = g_object_get_qdata(dialogo, q);
    if (!p) g_object_set_qdata_full(dialogo, q, p = g_new0(Pedido, 1), soltar);
    return p;
}

static gboolean poner_carpeta(GtkFileChooser *c, GFile *f, GError **e) { Pedido *p = pedido(c); g_set_object(&p->carpeta, f); return gtk.set_current_folder(c, f, e); }
static void poner_nombre(GtkFileChooser *c, const char *n) { Pedido *p = pedido(c); g_free(p->nombre); p->nombre = g_strdup(n); gtk.set_current_name(c, n); }
static gboolean poner_archivo(GtkFileChooser *c, GFile *f, GError **e) { Pedido *p = pedido(c); olvidar(p); g_set_object(&p->archivo, f); return gtk.select_file(c, f, e); }
static void quitar_todo(GtkFileChooser *c) { Pedido *p = pedido(c); olvidar(p); g_clear_object(&p->archivo); gtk.unselect_all(c); }
static GSList *archivos(GtkFileChooser *c) {
    Pedido *p = pedido(c);
    return p->elegidos ? g_slist_copy_deep(p->elegidos, (GCopyFunc)(void (*)(void))g_object_ref, NULL) : gtk.get_files(c);
}
static GFile *carpeta(GtkFileChooser *c) {
    Pedido *p = pedido(c);
    GFile *f = p->elegidos ? g_file_get_parent(p->elegidos->data) : NULL;
    return f ? f : gtk.get_current_folder(c);
}

// Con qué botón dice la app que sí, y con cuál que no
static int respuesta(GtkDialog *d, gboolean si) {
    static const int sies[] = { GTK_RESPONSE_ACCEPT, GTK_RESPONSE_OK, GTK_RESPONSE_YES, GTK_RESPONSE_APPLY }, noes[] = { GTK_RESPONSE_CANCEL, GTK_RESPONSE_REJECT, GTK_RESPONSE_CLOSE, GTK_RESPONSE_NO };
    for (int i = 0; i < 4; i++) if (gtk_dialog_get_widget_for_response(d, si ? sies[i] : noes[i])) return si ? sies[i] : noes[i];
    return si ? GTK_RESPONSE_NONE : GTK_RESPONSE_DELETE_EVENT;
}

// El portal no admite un filtro sin patrones y, si se le pasa uno, GTK se queda callado y la app esperando para siempre.
// LibreOffice los trae así (decide con una función suya): van con las extensiones de su nombre, «Documento ODF (.odt)», o con todo
static GtkFileFilter *filtro(GtkFileFilter *suyo) {
    const char *nombre = gtk_file_filter_get_name(suyo);
    if (nombre && *nombre) {
        GVariant *v = g_variant_ref_sink(gtk_file_filter_to_gvariant(suyo)), *reglas = g_variant_get_child_value(v, 1);
        const gboolean vale = g_variant_n_children(reglas) > 0;
        g_variant_unref(reglas); g_variant_unref(v);
        if (vale) return suyo;
    }
    GtkFileFilter *f = gtk_file_filter_new();
    gtk_file_filter_set_name(f, nombre && *nombre ? nombre : "*");
    const char *a = nombre ? strrchr(nombre, '(') : NULL;
    int puestas = 0;
    char **l = g_strsplit_set(a ? a + 1 : "", " ;,|)", -1);
    for (int i = 0; l[i]; i++) {
        const char *e = l[i][0] == '*' ? l[i] + 1 : l[i];
        if (e[0] != '.' || !e[1]) continue;
        char *q = g_strconcat("*", e, NULL);
        gtk_file_filter_add_pattern(f, q);
        g_free(q); puestas++;
    }
    g_strfreev(l);
    if (!puestas) gtk_file_filter_add_pattern(f, "*");
    g_object_set_data(G_OBJECT(f), "bc-suyo", suyo);
    return f;
}

// Lo que la app añade al diálogo (en LibreOffice, «Guardar con contraseña»; en GIMP, comprimir más) va en el panel como opciones,
// y lo elegido vuelve a su sitio. Solo lo que se ve y se puede tocar. Devuelve FALSE si hay algo que el panel no sabe enseñar
static int columna(GtkComboBox *c) {
    GtkTreeModel *m = gtk_combo_box_get_model(c);
    for (int i = 0; m && i < gtk_tree_model_get_n_columns(m); i++) if (gtk_tree_model_get_column_type(m, i) == G_TYPE_STRING) return i;
    return -1;
}
static char *limpio(const char *t) {      // sin la raya de la tecla de acceso ni los dos puntos del final
    char *s = NULL;
    if (!t || !pango_parse_markup(t, -1, '_', NULL, &s, NULL, NULL)) s = g_strdup(t ? t : "");
    g_strstrip(s);
    if (g_str_has_suffix(s, ":")) s[strlen(s) - 1] = 0;
    return s;
}
typedef struct { GPtrArray *cosas; GtkFileChooser *panel; char *rotulo; gboolean raro; } Repaso;
static void repasar(GtkWidget *w, gpointer d) {
    Repaso *r = d;
    if (!gtk_widget_get_visible(w)) return;
    char id[16];
    g_snprintf(id, sizeof id, "bc%u", r->cosas->len);
    if (GTK_IS_LABEL(w)) { g_free(r->rotulo); r->rotulo = limpio(gtk_label_get_text(GTK_LABEL(w))); return; }
    if (GTK_IS_ENTRY(w) || GTK_IS_RADIO_BUTTON(w) || (GTK_IS_COMBO_BOX(w) && gtk_combo_box_get_has_entry(GTK_COMBO_BOX(w)))) { r->raro = r->raro || gtk_widget_is_sensitive(w); return; }
    if (GTK_IS_CHECK_BUTTON(w)) {
        const char *t = gtk_button_get_label(GTK_BUTTON(w));
        if (!t || !*t || !gtk_widget_is_sensitive(w)) return;
        char *s = gtk_button_get_use_underline(GTK_BUTTON(w)) ? limpio(t) : g_strdup(t);
        if (r->panel) { gtk_file_chooser_add_choice(r->panel, id, s, NULL, NULL); gtk_file_chooser_set_choice(r->panel, id, gtk_toggle_button_get_active(GTK_TOGGLE_BUTTON(w)) ? "true" : "false"); }
        g_free(s); g_ptr_array_add(r->cosas, g_object_ref(w));
        return;
    }
    if (GTK_IS_COMBO_BOX(w)) {
        GtkComboBox *c = GTK_COMBO_BOX(w);
        GtkTreeModel *m = gtk_combo_box_get_model(c);
        const int col = columna(c), n = m ? gtk_tree_model_iter_n_children(m, NULL) : 0;
        if (col < 0 || n < 2 || n > 200 || !gtk_widget_is_sensitive(w)) return;
        GPtrArray *ids = g_ptr_array_new_with_free_func(g_free), *textos = g_ptr_array_new_with_free_func(g_free);
        GtkTreeIter i;
        gboolean hay = gtk_tree_model_get_iter_first(m, &i);
        for (int k = 0; hay; k++, hay = gtk_tree_model_iter_next(m, &i)) {
            char *t = NULL;
            gtk_tree_model_get(m, &i, col, &t, -1);
            if (t && *t) { g_ptr_array_add(ids, g_strdup_printf("%d", k)); g_ptr_array_add(textos, t); } else g_free(t);
        }
        g_ptr_array_add(ids, NULL); g_ptr_array_add(textos, NULL);
        if (r->panel && ids->len > 1) {
            char *ahora = g_strdup_printf("%d", MAX(0, gtk_combo_box_get_active(c)));
            gtk_file_chooser_add_choice(r->panel, id, r->rotulo ? r->rotulo : "", (const char **)ids->pdata, (const char **)textos->pdata);
            gtk_file_chooser_set_choice(r->panel, id, ahora);
            g_free(ahora);
        }
        if (ids->len > 1) g_ptr_array_add(r->cosas, g_object_ref(w));
        g_ptr_array_unref(ids); g_ptr_array_unref(textos);
        g_clear_pointer(&r->rotulo, g_free);
        return;
    }
    if (GTK_IS_CONTAINER(w)) gtk_container_foreach(GTK_CONTAINER(w), repasar, d);
}
static gboolean opciones(GtkFileChooser *suyo, GtkFileChooser *panel, GPtrArray **cosas) {
    GtkWidget *w = gtk_file_chooser_get_extra_widget(suyo);
    Repaso r = { g_ptr_array_new_with_free_func(g_object_unref), panel, NULL, FALSE };
    if (w) repasar(w, &r);
    g_free(r.rotulo);
    if (cosas) { if (*cosas) g_ptr_array_unref(*cosas); *cosas = r.cosas; } else g_ptr_array_unref(r.cosas);
    return !r.raro;
}
static void devolver(GPtrArray *cosas, GtkFileChooser *panel) {
    for (guint k = 0; cosas && k < cosas->len; k++) {
        GtkWidget *w = cosas->pdata[k];
        char id[16];
        g_snprintf(id, sizeof id, "bc%u", k);
        const char *v = gtk_file_chooser_get_choice(panel, id);
        if (!v || !gtk_widget_is_sensitive(w)) continue;      // el formato elegido puede no admitirla
        if (GTK_IS_TOGGLE_BUTTON(w)) gtk_toggle_button_set_active(GTK_TOGGLE_BUTTON(w), !strcmp(v, "true"));
        else gtk_combo_box_set_active(GTK_COMBO_BOX(w), atoi(v));
    }
}

static void al_elegir(GtkNativeDialog *n, int r, gpointer dialogo) {
    Pedido *p = pedido(dialogo);
    const gboolean si = r == GTK_RESPONSE_ACCEPT;
    olvidar(p);
    if (si) {
        p->elegidos = gtk_file_chooser_get_files(GTK_FILE_CHOOSER(n));
        GtkFileFilter *f = gtk_file_chooser_get_filter(GTK_FILE_CHOOSER(n));
        GSList *suyos = gtk_file_chooser_list_filters(dialogo);
        if (f && g_object_get_data(G_OBJECT(f), "bc-suyo")) f = g_object_get_data(G_OBJECT(f), "bc-suyo");
        if (f && g_slist_find(suyos, f)) gtk_file_chooser_set_filter(dialogo, f);
        g_slist_free(suyos);
        devolver(p->suyo, GTK_FILE_CHOOSER(n));
    }
    p->panel = NULL;
    g_object_ref(dialogo);
    // Lo primero que oye el diálogo es su propia comprobación (¿hay un nombre escrito?, ¿se reemplaza?): ya la ha hecho el panel
    const gulong suya = si ? g_signal_handler_find(dialogo, G_SIGNAL_MATCH_ID | G_SIGNAL_MATCH_DATA, g_signal_lookup("response", GTK_TYPE_DIALOG), 0, NULL, NULL, dialogo) : 0;
    if (suya) g_signal_handler_block(dialogo, suya);
    gtk_dialog_response(dialogo, respuesta(dialogo, si && p->elegidos));
    if (suya && g_signal_handler_is_connected(dialogo, suya)) g_signal_handler_unblock(dialogo, suya);
    g_object_unref(dialogo);
    g_object_unref(n);
}

static void mostrar(GtkWidget *w) {
    GtkDialog *d = GTK_DIALOG(w);
    GtkFileChooser *c = GTK_FILE_CHOOSER(w);
    // Uno con botones propios (o el que GTK usa por dentro cuando no hay portal) se deja como está
    if (nativo || respuesta(d, TRUE) == GTK_RESPONSE_NONE || !opciones(c, NULL, NULL)) { mostrar_gtk(w); return; }
    Pedido *p = pedido(w);
    if (p->panel) return;
    const GtkFileChooserAction que = gtk_file_chooser_get_action(c);
    GtkWidget *b = gtk_dialog_get_widget_for_response(d, respuesta(d, TRUE));
    const char *texto = GTK_IS_BUTTON(b) ? gtk_button_get_label(GTK_BUTTON(b)) : NULL;
    if (texto && g_str_has_prefix(texto, "gtk-")) texto = NULL;
    p->panel = gtk_file_chooser_native_new(gtk_window_get_title(GTK_WINDOW(w)), gtk_window_get_transient_for(GTK_WINDOW(w)), que, texto, NULL);
    GtkFileChooser *n = GTK_FILE_CHOOSER(p->panel);
    gtk_native_dialog_set_modal(GTK_NATIVE_DIALOG(p->panel), TRUE);
    gtk_file_chooser_set_local_only(n, gtk_file_chooser_get_local_only(c));
    gtk_file_chooser_set_do_overwrite_confirmation(n, TRUE);
    if (que == GTK_FILE_CHOOSER_ACTION_OPEN || que == GTK_FILE_CHOOSER_ACTION_SELECT_FOLDER) gtk_file_chooser_set_select_multiple(n, gtk_file_chooser_get_select_multiple(c));
    GSList *l = gtk_file_chooser_list_filters(c);
    for (GSList *i = l; i; i = i->next) {
        GtkFileFilter *f = filtro(i->data);
        gtk_file_chooser_add_filter(n, f);
        if (i->data == gtk_file_chooser_get_filter(c)) gtk_file_chooser_set_filter(n, f);
    }
    g_slist_free(l);
    olvidar(p);
    if (p->carpeta) gtk_file_chooser_set_current_folder_file(n, p->carpeta, NULL);
    if (p->archivo) gtk_file_chooser_set_file(n, p->archivo, NULL);
    if (p->nombre && que == GTK_FILE_CHOOSER_ACTION_SAVE) gtk_file_chooser_set_current_name(n, p->nombre);
    opciones(c, n, &p->suyo);
    g_signal_connect(p->panel, "response", G_CALLBACK(al_elegir), w);
    nativo = TRUE;
    gtk_native_dialog_show(GTK_NATIVE_DIALOG(p->panel));
    nativo = FALSE;
}

void bc_dialogos(void) {
    // Las clases derivadas copian estas funciones al crearse: hay que ponerlas antes de que exista ningún diálogo
    GtkWidgetClass *k = GTK_WIDGET_CLASS(g_type_class_ref(GTK_TYPE_FILE_CHOOSER_DIALOG));
    Interfaz *i = g_type_interface_peek(k, GTK_TYPE_FILE_CHOOSER);
    if (!i) return;
    mostrar_gtk = k->show;
    k->show = mostrar;
    gtk = *i;
    i->set_current_folder = poner_carpeta; i->get_current_folder = carpeta; i->set_current_name = poner_nombre;
    i->select_file = poner_archivo; i->unselect_all = quitar_todo; i->get_files = archivos;
}
