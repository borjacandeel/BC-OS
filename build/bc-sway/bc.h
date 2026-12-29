#ifndef _SWAY_BC_H
#define _SWAY_BC_H
// BC OS: marco de ventana de macOS para cualquier app (esquinas, sombra, filo y semáforo)
#include <stdbool.h>
#include <stdint.h>
#include <wayland-server-core.h>
#include <wlr/util/box.h>

struct sway_container;
struct sway_node;
struct sway_keyboard;
struct sway_binding;
struct sway_view;
struct sway_seat;
struct wlr_scene_tree;
struct wlr_scene_buffer;
struct wlr_scene_rect;
struct wlr_surface;
struct border_colors;
struct sway_output;
struct sway_workspace;
struct bc_ghost;

#define BC_SHADES 72

struct bc_anim {
	float v, from, to;
	int64_t t0;
	int ms;
};

struct bc_deco {
	bool ready;  // la ventana ya se ha enseñado
	bool own;    // es de BC Shell: dibuja su propio marco
	bool frame;  // barra de título de BC, con semáforo
	bool bare;   // la app dibuja su barra, pero ni sombra ni esquinas
	bool active; // va redondeada y con sombra ahora mismo

	struct wlr_scene_tree *shadow, *rim, *dots;
	struct wlr_scene_buffer *shade[BC_SHADES];
	struct wlr_scene_rect *edge[4];
	struct wlr_scene_buffer *corner[4];
	struct wlr_scene_buffer *off, *on, *glyph, *press[3];
	float scale;
	bool light;
	int width, height;

	struct bc_anim open, color, hover, down, lift;
	int pressed; // botón pulsado, o -1

	bool painted;
	float shown[20], from[20], to[20]; // struct border_colors: cinco colores
	struct bc_anim mix;

	// Cambio de tamaño suave: la imagen de antes se estira hasta el sitio nuevo y ahí deja paso a la ventana
	struct bc_ghost *old, *rest; // rest: lo de alrededor, al entrar en pantalla completa
	struct wlr_box was;
	struct bc_anim morph;
	int morphing; // 0 no, 1 a la espera de que cambie, 2 en marcha
	bool full;    // entra o sale de pantalla completa
	bool over;    // la imagen de antes va por encima (al encoger)

	struct wl_list link; // bc.c: lo que se está moviendo
	size_t owner; // panel de Abrir y Guardar: la ventana (su nodo) que estaba delante al salir, de la que cuelga
	int checks;
	struct wl_event_source *check;
};

// Menús de las apps para la barra (org_kde_kwin_appmenu): dónde publica los suyos cada ventana. El panel lo lee en el árbol
struct wlr_output_state;
void bc_menu_init(struct wl_display *display);
bool bc_menu_of(struct wlr_surface *surface, const char **service, const char **path);

// Telón al arrancar (BC_TELON: imagen de lo que se veía, o «negro»): se levanta cuando ya hay fondo de pantalla o una ventana
void bc_curtain_init(void);
void bc_curtain_lift(void);
bool bc_curtain_up(void); // mientras no se levanta tampoco se ve el puntero
void bc_curtain_frame(struct sway_output *output, const struct wlr_output_state *state);
void bc_curtain_arrange(void);

void bc_container_init(struct sway_container *con);
void bc_container_finish(struct sway_container *con);
void bc_view_map(struct sway_view *view);
void bc_view_unmap(struct sway_view *view);
void bc_arrange(struct sway_container *con, int width, int height, bool whole);
struct border_colors *bc_colors(struct sway_container *con, struct border_colors *colors);
void bc_apply_opacity(struct sway_container *con, struct wlr_scene_tree *tree, float opacity);
bool bc_ghost_opacity(struct wlr_scene_tree *tree);
void bc_morph_begin(struct sway_container *con, bool full);
void bc_fullscreen_arranged(struct sway_container *con);
// Cambio de escritorio: las ventanas de uno se van por un lado y las del otro entran por el contrario
void bc_workspace_leaves(struct sway_output *output, struct sway_workspace *next);
float bc_open(struct sway_container *con);
int bc_title_margin(struct sway_container *con);
void bc_pointer_motion(struct sway_seat *seat, struct sway_container *con,
	struct wlr_surface *surface, double lx, double ly);
bool bc_pointer_button(struct sway_seat *seat, struct sway_container *con,
	struct wlr_surface *surface, double lx, double ly, uint32_t button, bool down);
// Bordes para cambiar el tamaño con el ratón: una franja por fuera de la ventana
bool bc_find_edge(struct sway_container *con, struct wlr_surface *surface, double lx, double ly,
	uint32_t *edge);
// ¿El puntero está en el filo de dentro de una ventana ajena? Entonces no es de la app: sirve para cambiarle el tamaño
bool bc_rim(struct sway_node *node, struct wlr_surface *surface, double lx, double ly);
// ⌘+letra de «exec bc-cmd …»: la tecla llega a la app con Ctrl en vez de ⌘. Devuelve true si ya está atendida
bool bc_command_key(struct sway_keyboard *keyboard, struct sway_binding *binding, uint32_t time_msec, uint32_t keycode);
// Se suelta la tecla, se suelta ⌘ o se pulsa otra: la app deja de verla pulsada y vuelve a ver los modificadores de verdad
void bc_command_end(struct sway_keyboard *keyboard, uint32_t time_msec);
// Sitio útil (sin barra de menús ni Dock): lo dice el panel con «bc_area x y ancho alto»
bool bc_usable_area(struct sway_container *con, struct wlr_box *box);
void bc_cascade(struct sway_container *con);
// El panel de Abrir y Guardar es de la ventana que lo ha pedido: sale centrado sobre ella, por encima aunque esté a pantalla
// completa, y mientras está es él quien tiene el teclado y los clics
bool bc_owned_by(struct sway_container *child, struct sway_container *owner);
struct sway_container *bc_sheet_of(struct sway_container *con);
struct sway_node *bc_in_front(struct sway_node *node);
int bc_air(struct sway_container *con);
// Al arrastrar una ventana, su barra de título no se mete bajo la de menús, como en macOS
double bc_below_bar(struct sway_container *con, double lx, double ly, double y);

#endif
