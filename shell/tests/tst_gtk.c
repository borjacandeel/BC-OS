// tst_gtk <libbc-esquinas.so> — una ventana GTK 3 sin cabecera propia (como Mousepad) con el módulo de BC: la barra de título mide lo
// mismo que la que pone el compositor a las demás (33 px), los botones respiran y el texto no empieza pegado al borde
#include <gtk/gtk.h>
#include <gmodule.h>
#include <string.h>

static GtkWidget *barra, *boton, *botones[8];
static int nb;
static void busca(GtkWidget *w, gpointer d) {
    GtkStyleContext *c = gtk_widget_get_style_context(w);
    if (!barra && gtk_style_context_has_class(c, "titlebar")) barra = w;
    if (!boton && gtk_style_context_has_class(c, "titlebutton") && gtk_widget_get_mapped(w)) boton = w;
    if (nb < 8 && gtk_style_context_has_class(c, "titlebutton") && gtk_widget_get_mapped(w)) botones[nb++] = w;
    if (g_getenv("DETALLE")) { char *s = gtk_style_context_to_string(c, 0); g_print("%s%s", (char *)d, s); g_free(s); }
    if (GTK_IS_CONTAINER(w)) gtk_container_forall(GTK_CONTAINER(w), busca, d);
}
static gboolean fin(gpointer d) { (void)d; gtk_main_quit(); return FALSE; }

int main(int argc, char **argv) {
    g_setenv("GTK_CSD", "1", TRUE); g_unsetenv("GTK_MODULES"); g_unsetenv("GTK_THEME");
    if (argc < 2) return 2;
    if (!gtk_init_check(&argc, &argv)) { g_print("sin pantalla\n"); return 77; }
    g_set_prgname("org.xfce.mousepad");
    GModule *m = g_module_open(argv[1], 0);
    void (*inicio)(gint *, gchar ***) = NULL;
    if (!m || !g_module_symbol(m, "gtk_module_init", (gpointer *)&inicio)) { g_print("FALLO no se carga: %s\n", g_module_error()); return 1; }
    inicio(&argc, &argv);
    int mal = 0;
    // 0: la barra que dibuja GTK (si el escritorio no pone la suya) · 1: la de Mousepad, con su clase y su altura cero
    for (int k = 0; k < 2; k++) {
        GtkWidget *w = gtk_window_new(GTK_WINDOW_TOPLEVEL), *s = gtk_scrolled_window_new(NULL, NULL), *t = gtk_text_view_new();
        gtk_window_set_title(GTK_WINDOW(w), "Nota.txt"); gtk_window_set_default_size(GTK_WINDOW(w), 500, 300);
        gtk_container_add(GTK_CONTAINER(s), t); gtk_container_add(GTK_CONTAINER(w), s);
        if (k == 1) {
            GtkWidget *h = gtk_header_bar_new();
            GtkCssProvider *p = gtk_css_provider_new();
            gtk_css_provider_load_from_data(p, "headerbar { min-height: 0; padding: 0 2px; }", -1, NULL);
            gtk_style_context_add_provider(gtk_widget_get_style_context(h), GTK_STYLE_PROVIDER(p), GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
            gtk_header_bar_set_show_close_button(GTK_HEADER_BAR(h), TRUE); gtk_header_bar_set_has_subtitle(GTK_HEADER_BAR(h), FALSE); gtk_header_bar_set_title(GTK_HEADER_BAR(h), "Nota.txt"); gtk_widget_show(h);
            gtk_window_set_titlebar(GTK_WINDOW(w), h); gtk_style_context_add_class(gtk_widget_get_style_context(w), "mousepad");
        }
        gtk_widget_show_all(w);
        g_timeout_add(600, fin, NULL); gtk_main();
        barra = boton = NULL;
        gtk_container_forall(GTK_CONTAINER(w), busca, "");
        if (!barra && k == 0) { g_print("la barra la pone el compositor\n"); gtk_widget_destroy(w); continue; }
        int y = 0, alto = barra ? gtk_widget_get_allocated_height(barra) : 0, ab = boton ? gtk_widget_get_allocated_height(boton) : 0;
        if (alto != 33) { g_print("FALLO (%d) la barra mide %d px y tiene que medir 33\n", k, alto); mal = 1; }
        if (!boton) { g_print("FALLO (%d) sin botones\n", k); mal = 1; }
        else if (gtk_widget_translate_coordinates(boton, barra, 0, 0, NULL, &y) && ABS(y + ab / 2.0 - alto / 2.0) > 1) { g_print("FALLO (%d) los botones no están centrados (%d + %d de %d)\n", k, y, ab, alto); mal = 1; }
        if (gtk_text_view_get_left_margin(GTK_TEXT_VIEW(t)) < 8) { g_print("FALLO (%d) el texto empieza pegado al borde\n", k); mal = 1; }
        // El puntero en un botón enciende los símbolos de los tres, como en macOS; al salir se apagan
        if (boton && barra) {
            GdkEvent *e = gdk_event_new(GDK_ENTER_NOTIFY);
            gboolean r;
            g_signal_emit_by_name(boton, "enter-notify-event", e, &r);
            if (!gtk_style_context_has_class(gtk_widget_get_style_context(barra), "bc-encima")) { g_print("FALLO (%d) al pasar por el semáforo no salen los símbolos\n", k); mal = 1; }
            for (int i = 0; i < nb; i++) { GdkRGBA c; gtk_style_context_get_color(gtk_widget_get_style_context(botones[i]), GTK_STATE_FLAG_NORMAL, &c); if (c.alpha < 0.3) { g_print("FALLO (%d) botón %d sin símbolo\n", k, i); mal = 1; } }
            g_signal_emit_by_name(boton, "leave-notify-event", e, &r);
            g_timeout_add(300, fin, NULL); gtk_main();
            if (gtk_style_context_has_class(gtk_widget_get_style_context(barra), "bc-encima")) { g_print("FALLO (%d) los símbolos se quedan encendidos\n", k); mal = 1; }
            gdk_event_free(e);
        }
        nb = 0;
        gtk_widget_destroy(w);
    }
    // Los avisos, como en macOS: sin barra de título a la vista y con el botón de Intro en azul
    GtkWidget *av = gtk_message_dialog_new(NULL, 0, GTK_MESSAGE_QUESTION, GTK_BUTTONS_NONE, "¿Guardar?");
    gtk_dialog_add_buttons(GTK_DIALOG(av), "Cancelar", 1, "Guardar", 2, NULL); gtk_dialog_set_default_response(GTK_DIALOG(av), 2);
    gtk_widget_show_all(av); g_timeout_add(300, fin, NULL); gtk_main();
    GtkWidget *bg = gtk_dialog_get_widget_for_response(GTK_DIALOG(av), 2), *bc = gtk_dialog_get_widget_for_response(GTK_DIALOG(av), 1);
    GdkRGBA *g = NULL, *c = NULL; gtk_style_context_get(gtk_widget_get_style_context(bg), GTK_STATE_FLAG_NORMAL, "background-color", &g, NULL);
    gtk_style_context_get(gtk_widget_get_style_context(bc), GTK_STATE_FLAG_NORMAL, "background-color", &c, NULL);
    if (g->blue < 0.9 || g->red > 0.3) { g_print("FALLO el botón principal de un aviso no es azul\n"); mal = 1; }
    if (c->alpha < 0.05 || c->alpha > 0.3) { g_print("FALLO el otro botón de un aviso no se distingue (%.2f)\n", c->alpha); mal = 1; }
    GtkWidget *t = gtk_window_get_titlebar(GTK_WINDOW(av));
    if (t && gtk_widget_get_allocated_height(t) > 20) { g_print("FALLO un aviso lleva barra de título (%d px)\n", gtk_widget_get_allocated_height(t)); mal = 1; }
    gtk_widget_destroy(av);
    return mal;
}
