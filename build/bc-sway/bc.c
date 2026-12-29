// BC OS: el marco de las ventanas de macOS para CUALQUIER app, lo dibuje quien lo dibuje.
//   · Las cuatro esquinas redondas (las recorta wlroots, ver wlr_scene_tree_set_rounded; si la app ya las trae, no se tocan),
//     la misma sombra que las apps de BC y el filo de un píxel.
//   · Semáforo a la izquierda. Si la app ya enseña el suyo (GTK y Firefox con el tema de BC), se queda el suyo; si no, lleva
//     la barra de título de BC. Se mira la propia ventana, no una lista de apps: vale para lo que se instale mañana.
//   · Nada de golpe: aparece y se va con un fundido, los botones y los colores de la barra cambian poco a poco.
#define _USE_MATH_DEFINES
#include <assert.h>
#include <cairo.h>
#include <drm_fourcc.h>
#include <linux/input-event-codes.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <wlr/interfaces/wlr_buffer.h>
#include <wlr/render/wlr_texture.h>
#include <wlr/types/wlr_buffer.h>
#include <wlr/types/wlr_compositor.h>
#include <wlr/types/wlr_scene.h>
#include <wlr/types/wlr_xdg_decoration_v1.h>
#include "log.h"
#include "sway/desktop/transaction.h"
#include "sway/bc.h"
#include "sway/commands.h"
#include "sway/config.h"
#include "sway/input/cursor.h"
#include "sway/input/keyboard.h"
#include "sway/input/seat.h"
#include "sway/ipc-server.h"
#include "sway/output.h"
#include "sway/scene_descriptor.h"
#include "sway/server.h"
#include "sway/tree/arrange.h"
#include "sway/tree/container.h"
#include "sway/tree/root.h"
#include "sway/tree/view.h"
#include "sway/tree/workspace.h"
#include "sway/decoration.h"
#include "sway/xdg_decoration.h"
#include "util.h"
#if WLR_HAS_XWAYLAND
#include <wlr/xwayland.h>
#endif

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

#define LEFT 18  // primer botón (Theme.trafficLeft)
#define DOT 14
#define GAP 9
#define GROUP (3 * DOT + 2 * GAP)
#define SHADE_OUT 32 // margen de la imagen de la sombra
#define SHADE_C 64   // esquina
#define SHADE_E 40   // grosor de los lados
#define TILE 1024
#define GRAB 7 // franja para cambiar el tamaño

static struct wl_list moving; // bc_deco.link
static struct wl_list ghosts; // bc_ghost.link
static struct wl_event_source *ticker, *hold;
static struct sway_container *hovered, *held, *green;
static struct wlr_box area;
static int radius = -1;
static float slow = 1; // BC_LENTO: animaciones a cámara lenta, para revisarlas

// Copia quieta de algo que se ve (una ventana, la pantalla): se desvanece, se estira o se desliza sin contar con la app
struct bc_ghost {
	struct wl_list link;
	struct wlr_scene_tree *tree;
	struct wl_listener destroy;
	struct bc_anim fade;
	struct sway_container *con; // la que cambia de tamaño, o NULL
	struct wl_array pieces;
};

struct piece {
	struct wlr_scene_node *node;
	double x, y, w, h;
	struct wlr_box round;
	int radius;
};

static struct wlr_scene_tree *front; // por encima de la pantalla completa
static struct {
	struct bc_ghost *old;
	struct sway_output *output;
	struct bc_anim at;
	int dir;
} slide;

// Telón: lo último que se veía antes de arrancar (el login, el arranque…) sigue en pantalla hasta que hay algo que enseñar
// (el fondo del escritorio, o la ventana del login), y se funde con ello. Sin imagen, en negro
struct shot {
	char name[33]; // pantalla
	int w, h;
	struct wlr_buffer *buffer;
};
struct cover {
	char name[33];
	struct wlr_scene_buffer *image;
	struct wlr_scene_rect *black;
};
static struct {
	struct wlr_scene_tree *tree;
	struct shot shots[8];
	struct cover covers[8];
	int nshots, ncovers;
	struct bc_anim fade; // 1: puesto
	struct wl_event_source *late;
	int64_t last, until;
	struct sway_container *con; // la primera ventana: se levanta cuando ya está entera debajo
} curtain;

// ---- Tiempo -------------------------------------------------------------------------------------------------------

static int64_t now_ms(void) {
	struct timespec t;
	clock_gettime(CLOCK_MONOTONIC, &t);
	return (int64_t)t.tv_sec * 1000 + t.tv_nsec / 1000000;
}

static void start_ticking(void);

static bool step(struct bc_anim *a, int64_t t) {
	if (a->v == a->to) {
		return false;
	}
	float k = a->ms > 0 ? (float)(t - a->t0) / a->ms : 1;
	if (k >= 1) {
		a->v = a->to;
	} else {
		k = 1 - fmaxf(k, 0);
		a->v = a->from + (a->to - a->from) * (1 - k * k * k);
	}
	return true;
}

static void go(struct sway_container *con, struct bc_anim *a, float to, int ms) {
	if (a->to == to) {
		return;
	}
	a->from = a->v;
	a->to = to;
	a->ms = ms * slow;
	a->t0 = now_ms();
	if (con && wl_list_empty(&con->bc.link)) {
		wl_list_insert(&moving, &con->bc.link);
	}
	start_ticking();
}

// ---- Dibujos ------------------------------------------------------------------------------------------------------

struct cairo_buffer {
	struct wlr_buffer base;
	cairo_surface_t *surface;
};

static void buffer_destroy(struct wlr_buffer *base) {
	struct cairo_buffer *b = wl_container_of(base, b, base);
	wlr_buffer_finish(base);
	cairo_surface_destroy(b->surface);
	free(b);
}

static bool buffer_begin(struct wlr_buffer *base, uint32_t flags, void **data,
		uint32_t *format, size_t *stride) {
	struct cairo_buffer *b = wl_container_of(base, b, base);
	*data = cairo_image_surface_get_data(b->surface);
	*stride = cairo_image_surface_get_stride(b->surface);
	*format = DRM_FORMAT_ARGB8888;
	return true;
}

static void buffer_end(struct wlr_buffer *base) {
}

static const struct wlr_buffer_impl buffer_impl = {
	.destroy = buffer_destroy,
	.begin_data_ptr_access = buffer_begin,
	.end_data_ptr_access = buffer_end,
};

static struct wlr_buffer *buffer_from(cairo_surface_t *s) {
	cairo_surface_flush(s);
	struct cairo_buffer *b = calloc(1, sizeof(*b));
	if (!b) {
		cairo_surface_destroy(s);
		return NULL;
	}
	b->surface = s;
	wlr_buffer_init(&b->base, &buffer_impl, cairo_image_surface_get_width(s),
		cairo_image_surface_get_height(s));
	return &b->base;
}

static bool no_input(struct wlr_scene_buffer *buffer, double *sx, double *sy) {
	return false;
}

static struct wlr_scene_buffer *new_buffer(struct wlr_scene_tree *parent) {
	struct wlr_scene_buffer *b = wlr_scene_buffer_create(parent, NULL);
	if (b) {
		b->point_accepts_input = no_input;
	}
	return b;
}

static void put(struct wlr_scene_buffer *node, cairo_surface_t *s, int w, int h) {
	struct wlr_buffer *b = buffer_from(s);
	if (!b) {
		return;
	}
	wlr_scene_buffer_set_buffer(node, b);
	wlr_scene_buffer_set_dest_size(node, w, h);
	wlr_buffer_drop(b);
}

static cairo_t *canvas(int w, int h, float scale, cairo_surface_t **s) {
	*s = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, ceilf(w * scale), ceilf(h * scale));
	cairo_t *c = cairo_create(*s);
	cairo_scale(c, scale, scale);
	return c;
}

static void circle(cairo_t *c, int i, double r) {
	cairo_new_path(c);
	cairo_arc(c, i * (DOT + GAP) + DOT / 2.0, DOT / 2.0, r, 0, 2 * M_PI);
}

static void draw_dots(struct bc_deco *bc) {
	static const double color[3][3] = {
		{ 1, 0x5F / 255., 0x57 / 255. }, { 0xFE / 255., 0xBC / 255., 0x2E / 255. }, { 0x28 / 255., 0xC8 / 255., 0x40 / 255. },
	};
	cairo_surface_t *s;
	for (int lit = 0; lit < 2; lit++) {
		cairo_t *c = canvas(GROUP, DOT, bc->scale, &s);
		for (int i = 0; i < 3; i++) {
			circle(c, i, DOT / 2.0);
			if (lit) {
				cairo_set_source_rgb(c, color[i][0], color[i][1], color[i][2]);
			} else if (bc->light) {
				cairo_set_source_rgba(c, 0, 0, 0, 0.18);
			} else {
				cairo_set_source_rgba(c, 1, 1, 1, 0.22);
			}
			cairo_fill(c);
			if (lit) {
				circle(c, i, DOT / 2.0 - 0.5);
				cairo_set_source_rgba(c, 0, 0, 0, 0.12);
				cairo_set_line_width(c, 1);
				cairo_stroke(c);
			}
		}
		cairo_destroy(c);
		put(lit ? bc->on : bc->off, s, GROUP, DOT);
	}

	cairo_t *c = canvas(GROUP, DOT, bc->scale, &s);
	const double m = DOT / 2.0, a = 2.6;
	cairo_set_source_rgba(c, 0, 0, 0, 0.55);
	cairo_set_line_width(c, 1.7);
	cairo_set_line_cap(c, CAIRO_LINE_CAP_ROUND);
	cairo_move_to(c, m - a, m - a);
	cairo_line_to(c, m + a, m + a);
	cairo_move_to(c, m + a, m - a);
	cairo_line_to(c, m - a, m + a);
	cairo_stroke(c);
	double x = m + DOT + GAP;
	cairo_move_to(c, x - 3.4, m);
	cairo_line_to(c, x + 3.4, m);
	cairo_stroke(c);
	x += DOT + GAP;
	for (int k = -1; k <= 1; k += 2) {
		cairo_move_to(c, x + k * 3.6, m - k * 3.6);
		cairo_line_to(c, x + k * 3.6, m + k * 1.4);
		cairo_line_to(c, x - k * 1.4, m - k * 3.6);
		cairo_close_path(c);
		cairo_fill(c);
	}
	cairo_destroy(c);
	put(bc->glyph, s, GROUP, DOT);

	for (int i = 0; i < 3; i++) {
		c = canvas(DOT, DOT, bc->scale, &s);
		circle(c, 0, DOT / 2.0);
		cairo_set_source_rgba(c, 0, 0, 0, 0.22);
		cairo_fill(c);
		cairo_destroy(c);
		put(bc->press[i], s, DOT, DOT);
	}
}

static void draw_rim(struct bc_deco *bc) {
	for (int i = 0; i < 4; i++) {
		cairo_surface_t *s;
		cairo_t *c = canvas(radius, radius, bc->scale, &s);
		double cx = i & 1 ? 0 : radius, cy = i & 2 ? 0 : radius;
		static const double from[] = { M_PI, -M_PI / 2, M_PI / 2, 0 };
		cairo_arc(c, cx, cy, radius - 0.5, from[i], from[i] + M_PI / 2);
		cairo_set_line_width(c, 1);
		cairo_set_source_rgba(c, bc->light ? 0 : 1, bc->light ? 0 : 1, bc->light ? 0 : 1, bc->light ? 0.16 : 0.14);
		cairo_stroke(c);
		cairo_destroy(c);
		put(bc->corner[i], s, radius, radius);
	}
}

// Sombra: la imagen de las apps de BC. Los lados son iguales de punta a punta, así que se guardan ya estirados y solo
// hay que copiarlos (estirarlos en cada fotograma iría píxel a píxel)
static struct {
	bool tried;
	struct wlr_buffer *image, *across[2], *down[2];
} shade;

static bool load_shade(void) {
	if (shade.tried) {
		return shade.image != NULL;
	}
	shade.tried = true;
	const char *path = getenv("BC_SHADOW");
	cairo_surface_t *s = cairo_image_surface_create_from_png(path ? path : BC_DATA "/sombra.png");
	if (cairo_surface_status(s) != CAIRO_STATUS_SUCCESS || cairo_image_surface_get_format(s) != CAIRO_FORMAT_ARGB32
			|| cairo_image_surface_get_width(s) != 200 || cairo_image_surface_get_height(s) != 200) {
		sway_log(SWAY_ERROR, "BC: sin la imagen de la sombra");
		cairo_surface_destroy(s);
		return false;
	}
	const uint32_t *in = (const uint32_t *)cairo_image_surface_get_data(s);
	const int row = cairo_image_surface_get_stride(s) / 4;
	for (int far = 0; far < 2; far++) {
		cairo_surface_t *h = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, TILE, SHADE_E);
		cairo_surface_t *v = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, SHADE_E, TILE);
		uint32_t *ph = (uint32_t *)cairo_image_surface_get_data(h), *pv = (uint32_t *)cairo_image_surface_get_data(v);
		const int rh = cairo_image_surface_get_stride(h) / 4, rv = cairo_image_surface_get_stride(v) / 4;
		for (int e = 0; e < SHADE_E; e++) {
			const int at = far ? 200 - SHADE_E + e : e;
			for (int k = 0; k < TILE; k++) {
				ph[e * rh + k] = in[at * row + 100];
				pv[k * rv + e] = in[100 * row + at];
			}
		}
		cairo_surface_mark_dirty(h);
		cairo_surface_mark_dirty(v);
		shade.across[far] = buffer_from(h);
		shade.down[far] = buffer_from(v);
	}
	shade.image = buffer_from(s);
	return shade.image != NULL;
}

// Solo la franja más cercana a la ventana recibe el ratón (para cambiar su tamaño); el resto de la sombra, no
static bool grab_input(struct wlr_scene_buffer *buffer, double *sx, double *sy) {
	struct sway_container *con = scene_descriptor_try_get(&buffer->node.parent->node, SWAY_SCENE_DESC_BC);
	if (!con || !con->bc.active || !container_is_floating(con)) {
		return false;
	}
	double x = buffer->node.x + *sx, y = buffer->node.y + *sy;
	return x >= -GRAB && y >= -GRAB && x < con->bc.width + GRAB && y < con->bc.height + GRAB;
}

static void shade_piece(struct bc_deco *bc, int *n, struct wlr_buffer *b, int x, int y, int w, int h,
		double fx, double fy) {
	if (*n >= BC_SHADES || w <= 0 || h <= 0 || !b) {
		return;
	}
	struct wlr_scene_buffer *node = bc->shade[*n];
	if (!node) {
		node = bc->shade[*n] = wlr_scene_buffer_create(bc->shadow, NULL);
		if (!node) {
			return;
		}
		node->point_accepts_input = grab_input;
	}
	(*n)++;
	if (node->buffer != b) {
		wlr_scene_buffer_set_buffer(node, b);
	}
	wlr_scene_buffer_set_source_box(node, &(struct wlr_fbox){ fx, fy, w, h });
	wlr_scene_buffer_set_dest_size(node, w, h);
	wlr_scene_node_set_position(&node->node, x, y);
	wlr_scene_node_set_enabled(&node->node, true);
}

static void arrange_shadow(struct bc_deco *bc, int w, int h) {
	int n = 0;
	if (load_shade()) {
		const int W = w + 2 * SHADE_OUT, H = h + 2 * SHADE_OUT, o = -SHADE_OUT;
		const int cx = MIN(SHADE_C, W / 2), cy = MIN(SHADE_C, H / 2);
		for (int i = 0; i < 4; i++) {
			bool r = i & 1, b = i & 2;
			shade_piece(bc, &n, shade.image, o + (r ? W - cx : 0), o + (b ? H - cy : 0), cx, cy,
				r ? 200 - cx : 0, b ? 200 - cy : 0);
		}
		for (int far = 0; far < 2; far++) {
			for (int at = cx; at < W - cx; at += TILE) {
				shade_piece(bc, &n, shade.across[far], o + at, o + (far ? H - SHADE_E : 0),
					MIN(TILE, W - cx - at), SHADE_E, 0, 0);
			}
			for (int at = cy; at < H - cy; at += TILE) {
				shade_piece(bc, &n, shade.down[far], o + (far ? W - SHADE_E : 0), o + at,
					SHADE_E, MIN(TILE, H - cy - at), 0, 0);
			}
		}
	}
	for (; n < BC_SHADES && bc->shade[n]; n++) {
		wlr_scene_node_set_enabled(&bc->shade[n]->node, false);
	}
}

// ---- ¿Quién dibuja el semáforo? -----------------------------------------------------------------------------------

static bool is_bc(struct sway_view *view) {
	const char *id = view_get_app_id(view);
	return id && strncmp(id, "bc-", 3) == 0;
}

static uint32_t *read_corner(struct sway_view *view, int *w, int *h) {
	struct wlr_surface *s = view->surface;
	if (!s || !s->buffer || !s->buffer->texture || s->current.transform != WL_OUTPUT_TRANSFORM_NORMAL) {
		return NULL;
	}
	const float k = s->current.width > 0 ? (float)s->current.buffer_width / s->current.width : 1;
	struct wlr_box b = { roundf(view->geometry.x * k), roundf(view->geometry.y * k), 110 * k, 60 * k };
	struct wlr_box all = { 0, 0, s->buffer->texture->width, s->buffer->texture->height };
	if (!wlr_box_intersection(&b, &b, &all)) {
		return NULL;
	}
	uint32_t *data = calloc((size_t)b.width * b.height, 4);
	if (data && !wlr_texture_read_pixels(s->buffer->texture, &(struct wlr_texture_read_pixels_options){
			.data = data, .format = DRM_FORMAT_ARGB8888, .stride = b.width * 4, .src_box = b })) {
		free(data);
		return NULL;
	}
	*w = b.width;
	*h = b.height;
	return data;
}

// El semáforo con los colores del tema de BC, arriba a la izquierda: rojo, amarillo y verde en la misma línea
static bool shows_dots(const uint32_t *p, int w, int h) {
	for (int y = 2; y < h; y += 2) {
		int state = 0, at = 0;
		for (int x = 2; x < w; x++) {
			const uint32_t c = p[y * w + x];
			const int r = c >> 16 & 255, g = c >> 8 & 255, b = c & 255;
			if (state == 0 && r > 215 && g < 125 && b < 120 && g > 50) {
				state = 1;
				at = x;
			} else if (state == 1 && x > at + 6 && r > 215 && g > 150 && g < 215 && b < 95) {
				state = 2;
				at = x;
			} else if (state == 2 && x > at + 6 && r < 100 && g > 165 && b < 125) {
				return true;
			}
		}
	}
	return false;
}

enum toolkit { TK_OTHER, TK_THEMED, TK_GTK3, TK_CHROMIUM };

// GTK y Firefox dibujan su barra con el tema de BC; Chromium y Electron cargan GTK, pero la barra puede ser suya
static enum toolkit toolkit_of(pid_t pid) {
	char path[64], line[512];
	snprintf(path, sizeof(path), "/proc/%d/maps", (int)pid);
	FILE *f = pid > 0 ? fopen(path, "re") : NULL;
	enum toolkit t = TK_OTHER;
	while (f && t != TK_CHROMIUM && fgets(line, sizeof(line), f)) {
		if (strstr(line, "_100_percent.pak") || strstr(line, "v8_context_snapshot") || strstr(line, "libcef.so")
				|| strstr(line, "icudtl.dat")) {
			t = TK_CHROMIUM;
		} else if (strstr(line, "/libgtk-3.so")) {
			t = TK_GTK3;
		} else if (t == TK_OTHER && (strstr(line, "/libgtk-4.so") || strstr(line, "/libxul.so"))) {
			t = TK_THEMED;
		}
	}
	if (f) {
		fclose(f);
	}
	return t;
}

static bool wants_server_side(struct sway_view *view) {
#if WLR_HAS_XWAYLAND
	if (view->type == SWAY_VIEW_XWAYLAND) {
		return view->wlr_xwayland_surface->decorations == WLR_XWAYLAND_SURFACE_DECORATIONS_ALL;
	}
#endif
	return view->xdg_decoration && view->xdg_decoration->wlr_xdg_decoration->requested_mode
		!= WLR_XDG_TOPLEVEL_DECORATION_V1_MODE_CLIENT_SIDE;
}

// GTK 3 pide el marco con el protocolo de KDE cuando no se lo dibuja él. LibreOffice lo hace siempre: sin mirarlo se quedaba
// sin semáforo, sin esquinas y sin sombra. (Las que no quieren ninguno, como una pantalla de bienvenida, lo dicen: bc-esquinas)
static bool gtk_wants_frame(struct sway_view *view) {
	struct sway_server_decoration *d = decoration_from_surface(view->surface);
	return d && d->wlr_server_decoration->mode == WLR_SERVER_DECORATION_MANAGER_MODE_SERVER;
}

// Ventanas X11 que no son «ventanas»: pantallas de bienvenida, avisos, menús…
static bool is_loose(struct sway_view *view) {
#if WLR_HAS_XWAYLAND
	if (view->type == SWAY_VIEW_XWAYLAND) {
		static const enum wlr_xwayland_net_wm_window_type types[] = {
			WLR_XWAYLAND_NET_WM_WINDOW_TYPE_SPLASH, WLR_XWAYLAND_NET_WM_WINDOW_TYPE_MENU,
			WLR_XWAYLAND_NET_WM_WINDOW_TYPE_DROPDOWN_MENU, WLR_XWAYLAND_NET_WM_WINDOW_TYPE_POPUP_MENU,
			WLR_XWAYLAND_NET_WM_WINDOW_TYPE_TOOLTIP, WLR_XWAYLAND_NET_WM_WINDOW_TYPE_NOTIFICATION,
			WLR_XWAYLAND_NET_WM_WINDOW_TYPE_COMBO, WLR_XWAYLAND_NET_WM_WINDOW_TYPE_DND,
			WLR_XWAYLAND_NET_WM_WINDOW_TYPE_DOCK, WLR_XWAYLAND_NET_WM_WINDOW_TYPE_DESKTOP,
		};
		for (size_t i = 0; i < sizeof(types) / sizeof(types[0]); i++) {
			if (wlr_xwayland_surface_has_window_type(view->wlr_xwayland_surface, types[i])) {
				return true;
			}
		}
	}
#endif
	return false;
}

static bool look(struct sway_view *view, bool *bare) {
	int w, h;
	uint32_t *p = read_corner(view, &w, &h);
	*bare = false;
	if (!p) {
		return false;
	}
	bool dots = shows_dots(p, w, h);
	*bare = p[0] >> 24 >= 0x80;
	free(p);
	return dots;
}

static void set_frame(struct sway_container *con, bool frame) {
	struct sway_view *view = con->view;
	con->bc.frame = frame;
	con->pending.border_thickness = 0;
	if (frame) {
		view_set_csd_from_server(view, false);
		con->pending.border = B_NORMAL;
	} else if (view->xdg_decoration || view->using_csd) {
		view_set_csd_from_server(view, true);
		con->saved_border = B_NONE;
		con->pending.border = B_CSD;
	} else {
		con->pending.border = B_NONE;
	}
	if (container_is_floating(con)) {
		container_set_geometry_from_content(con);
	}
}

// La primera imagen de una app puede salir en blanco (Electron): se vuelve a mirar un par de veces
static int check_again(void *data) {
	struct sway_container *con = data;
	struct bc_deco *bc = &con->bc;
	if (!con->view || !con->view->surface || con->node.destroying) {
		return 0;
	}
	bool bare, dots = look(con->view, &bare);
	if (dots && bc->frame) {
		bc->bare = bare;
		set_frame(con, false);
		container_update_representation(con);
		arrange_container(con);
		transaction_commit_dirty();
	} else if (!dots && --bc->checks > 0) {
		wl_event_source_timer_update(bc->check, 700);
	}
	return 0;
}

void bc_view_map(struct sway_view *view) {
	struct sway_container *con = view->container;
	struct bc_deco *bc = &con->bc;
	if (bc_curtain_up() && !curtain.con) {
		curtain.con = con;
		wl_event_source_timer_update(curtain.late, 16);
	}
	// Se apunta ahora: al cerrarse, la ventana sigue en pantalla unos fotogramas cuando la app ya no está para preguntarle
	bc->ready = true;
	bc->own = is_bc(view);
	if (bc->own) {
		return;
	}
	bool bare = false, dots = false;
	if (is_loose(view)) {
		set_frame(con, false);
	} else {
		enum toolkit tk = TK_OTHER;
		if (!wants_server_side(view)) {
			dots = look(view, &bare);
			tk = toolkit_of(view->pid);
		}
		set_frame(con, !dots && tk != TK_THEMED && (tk != TK_GTK3 || gtk_wants_frame(view)));
		if (tk == TK_CHROMIUM && !dots) {
			bc->checks = 4;
			bc->check = wl_event_loop_add_timer(server.wl_event_loop, check_again, con);
			wl_event_source_timer_update(bc->check, 400);
		}
	}
	bc->bare = bare;
	bc->open.v = bc->open.from = 0;
	bc->open.to = 0;
	go(con, &bc->open, 1, 200);
}

// ---- Al cerrar ----------------------------------------------------------------------------------------------------

static void remember(struct wl_array *pieces, struct wlr_scene_node *copy, double w, double h,
		const struct wlr_box *round, int r) {
	struct piece *p = wl_array_add(pieces, sizeof(*p));
	if (p) {
		*p = (struct piece){ copy, copy->x, copy->y, w, h, round ? *round : (struct wlr_box){ 0 }, r };
	}
}

static void copy_tree(struct wlr_scene_tree *from, struct wlr_scene_tree *to, struct wl_array *pieces,
		struct wlr_scene_node *skip) {
	wlr_scene_tree_set_rounded(to, &from->round_box, from->round_radius);
	struct wlr_scene_node *node;
	wl_list_for_each(node, &from->children, link) {
		// (nunca otras copias: al copiar la pantalla entera se copiaría a sí misma sin fin)
		if (!node->enabled || node == skip || (front && node == &front->node)
				|| scene_descriptor_try_get(node, SWAY_SCENE_DESC_BC_GHOST)) {
			continue;
		}
		struct wlr_scene_node *copy = NULL;
		if (node->type == WLR_SCENE_NODE_TREE) {
			struct wlr_scene_tree *t = wlr_scene_tree_create(to);
			if (t) {
				struct wlr_scene_tree *n = wlr_scene_tree_from_node(node);
				copy = &t->node;
				wlr_scene_node_set_position(copy, node->x, node->y);
				remember(pieces, copy, 0, 0, &n->round_box, n->round_radius);
				copy_tree(n, t, pieces, skip);
			}
		} else if (node->type == WLR_SCENE_NODE_RECT) {
			struct wlr_scene_rect *r = wlr_scene_rect_from_node(node);
			struct wlr_scene_rect *c = r->width > 0 && r->height > 0
				? wlr_scene_rect_create(to, r->width, r->height, r->color) : NULL;
			if (c) {
				copy = &c->node;
				wlr_scene_node_set_position(copy, node->x, node->y);
				remember(pieces, copy, r->width, r->height, NULL, 0);
			}
		} else {
			struct wlr_scene_buffer *b = wlr_scene_buffer_from_node(node);
			struct wlr_scene_buffer *c = b->buffer ? wlr_scene_buffer_create(to, b->buffer) : NULL;
			if (c) {
				int w = b->dst_width, h = b->dst_height;
				if (w <= 0 || h <= 0) {
					const bool turned = b->transform & WL_OUTPUT_TRANSFORM_90;
					w = turned ? b->buffer->height : b->buffer->width;
					h = turned ? b->buffer->width : b->buffer->height;
				}
				copy = &c->node;
				c->point_accepts_input = no_input;
				wlr_scene_buffer_set_source_box(c, &b->src_box);
				wlr_scene_buffer_set_dest_size(c, w, h);
				wlr_scene_buffer_set_transform(c, b->transform);
				wlr_scene_buffer_set_opaque_region(c, &b->opaque_region);
				wlr_scene_buffer_set_opacity(c, b->opacity);
				wlr_scene_node_set_position(copy, node->x, node->y);
				remember(pieces, copy, w, h, NULL, 0);
			}
		}
	}
}

static void ghost_free(struct bc_ghost *g) {
	if (g->con && g->con->bc.old == g) {
		g->con->bc.old = NULL;
	}
	if (g->con && g->con->bc.rest == g) {
		g->con->bc.rest = NULL;
	}
	if (slide.old == g) {
		slide.old = NULL;
	}
	wl_list_remove(&g->link);
	wl_list_remove(&g->destroy.link);
	wl_array_release(&g->pieces);
	free(g);
}

static void ghost_handle_destroy(struct wl_listener *listener, void *data) {
	struct bc_ghost *g = wl_container_of(listener, g, destroy);
	ghost_free(g);
}

static struct bc_ghost *ghost_create(struct wlr_scene_tree *parent) {
	struct bc_ghost *g = calloc(1, sizeof(*g));
	struct wlr_scene_tree *t = g ? wlr_scene_tree_create(parent) : NULL;
	if (!t || !scene_descriptor_assign(&t->node, SWAY_SCENE_DESC_BC_GHOST, g)) {
		if (t) {
			wlr_scene_node_destroy(&t->node);
		}
		free(g);
		return NULL;
	}
	g->tree = t;
	wl_array_init(&g->pieces);
	g->fade.v = g->fade.to = 1;
	g->destroy.notify = ghost_handle_destroy;
	wl_signal_add(&t->node.events.destroy, &g->destroy);
	wl_list_insert(&ghosts, &g->link);
	return g;
}

static void ghost_vanish(struct bc_ghost *g, int ms) {
	go(NULL, &g->fade, 0, ms);
}

// Estirada de lo que medía a lo que toca ahora. Se calcula siempre desde el original: sin huecos ni errores que se sumen
static void ghost_scale(struct bc_ghost *g, double kx, double ky) {
	struct piece *p;
	// Lo que la app decía que tapa era con su tamaño: estirada, su sombra cae ahí y lo de debajo no se repintaba (dejaba rayas)
	pixman_region32_t nothing;
	pixman_region32_init(&nothing);
	wl_array_for_each(p, &g->pieces) {
		const int x = lround(p->x * kx), y = lround(p->y * ky);
		const int w = MAX(1, lround((p->x + p->w) * kx) - x), h = MAX(1, lround((p->y + p->h) * ky) - y);
		wlr_scene_node_set_position(p->node, x, y);
		if (p->node->type == WLR_SCENE_NODE_BUFFER) {
			wlr_scene_buffer_set_opaque_region(wlr_scene_buffer_from_node(p->node), &nothing);
			wlr_scene_buffer_set_dest_size(wlr_scene_buffer_from_node(p->node), w, h);
		} else if (p->node->type == WLR_SCENE_NODE_RECT) {
			wlr_scene_rect_set_size(wlr_scene_rect_from_node(p->node), w, h);
		} else if (p->radius > 0) {
			const struct wlr_box box = { lround(p->round.x * kx), lround(p->round.y * ky),
				lround(p->round.width * kx), lround(p->round.height * ky) };
			wlr_scene_tree_set_rounded(wlr_scene_tree_from_node(p->node), &box, p->radius);
		}
	}
	pixman_region32_fini(&nothing);
}

static void morph_end(struct sway_container *con) {
	struct bc_deco *bc = &con->bc;
	const bool ran = bc->morphing == 2;
	bc->morphing = 0;
	bc->morph.v = bc->morph.to = 1;
	if (bc->old) {
		wlr_scene_node_destroy(&bc->old->tree->node);
	}
	if (bc->rest) {
		wlr_scene_node_destroy(&bc->rest->tree->node);
	}
	if (ran && bc->shadow) {
		wlr_scene_node_reparent(&bc->shadow->node, con->scene_tree);
		wlr_scene_node_lower_to_bottom(&bc->shadow->node);
		wlr_scene_node_set_position(&bc->shadow->node, 0, 0);
		if (bc->active) {
			arrange_shadow(bc, bc->width, bc->height);
		}
	}
}

// Una ventana oculta no está en ningún escritorio
static bool on_screen(struct sway_container *con) {
	return con->current.workspace && workspace_is_visible(con->current.workspace);
}

// La ventana se va de aquí: queda su imagen, que se apaga
static void leave_image(struct sway_container *con) {
	int x, y;
	morph_end(con);
	if (!con->bc.ready || con->pending.fullscreen_mode || !con->scene_tree->node.parent || bc_open(con) < 0.1
			|| con->alpha < 0.1 || !wlr_scene_node_coords(&con->scene_tree->node, &x, &y)) {
		return;
	}
	struct bc_ghost *g = ghost_create(con->scene_tree->node.parent);
	if (!g) {
		return;
	}
	copy_tree(con->scene_tree, g->tree, &g->pieces, NULL);
	wlr_scene_node_set_position(&g->tree->node, con->scene_tree->node.x, con->scene_tree->node.y);
	wlr_scene_node_place_above(&g->tree->node, &con->scene_tree->node);
	ghost_vanish(g, 170);
}

void bc_view_unmap(struct sway_view *view) {
	if (view->container) {
		view->container->bc.owner = 0; // ya no: el teclado tiene que poder volver a su ventana
	}
	if (view->container && view->container->bc.own) {
		morph_end(view->container); // las de BC animan ellas su cierre
	} else if (view->container) {
		leave_image(view->container);
	}
}

static void fade_tree(struct wlr_scene_tree *tree, float k) {
	struct wlr_scene_node *node;
	wl_list_for_each(node, &tree->children, link) {
		if (node->type == WLR_SCENE_NODE_TREE) {
			fade_tree(wlr_scene_tree_from_node(node), k);
		} else if (node->type == WLR_SCENE_NODE_BUFFER) {
			struct wlr_scene_buffer *b = wlr_scene_buffer_from_node(node);
			wlr_scene_buffer_set_opacity(b, b->opacity * k);
		} else {
			struct wlr_scene_rect *r = wlr_scene_rect_from_node(node);
			wlr_scene_rect_set_color(r, (float[4]){ r->color[0] * k, r->color[1] * k, r->color[2] * k, r->color[3] * k });
		}
	}
}

// ---- Latido -------------------------------------------------------------------------------------------------------

static float mix(float a, float b, float k) {
	return a + (b - a) * k;
}

static float opening(struct sway_container *con) {
	return con->bc.open.to == 1 ? con->bc.open.v : 1;
}

static float part(float v, float from, float to) {
	const float k = fmaxf(0, fminf(1, (v - from) / (to - from)));
	return k * k * (3 - 2 * k);
}

static void set_ghost_opacity(struct bc_ghost *g, float v) {
	if (g->fade.v != v && g->fade.v > 0) {
		fade_tree(g->tree, v / g->fade.v);
		g->fade.v = g->fade.to = v;
	}
}

// Un paso del cambio de tamaño
static bool morph_step(struct sway_container *con, int64_t t) {
	struct bc_deco *bc = &con->bc;
	if (bc->morphing == 1 && t - bc->morph.t0 > 600) {
		morph_end(con); // no ha cambiado de tamaño
	}
	if (!bc->morphing || !bc->old) {
		return false;
	}
	if (bc->morphing == 1) {
		return true;
	}
	step(&bc->morph, t);
	const float v = bc->morph.v;
	const struct wlr_box *a = &bc->was;
	const double x = mix(a->x, con->current.x, v), y = mix(a->y, con->current.y, v);
	const double w = mix(a->width, con->current.width, v), h = mix(a->height, con->current.height, v);
	if (bc->morph.v == bc->morph.to) {
		morph_end(con);
		return true;
	}
	ghost_scale(bc->old, w / a->width, h / a->height);
	wlr_scene_node_set_position(&bc->old->tree->node, lround(x), lround(y));
	if (bc->over) {
		set_ghost_opacity(bc->old, fmaxf(0.02, 1 - part(v, 0.8, 1)));
		if (bc->rest) {
			set_ghost_opacity(bc->rest, bc->old->fade.v);
		}
	}
	if (!bc->full && bc->active) {
		arrange_shadow(bc, lround(w), lround(h));
		wlr_scene_node_set_position(&bc->shadow->node, lround(x), lround(y));
		bc_apply_opacity(con, bc->shadow, 1);
	}
	return true;
}

static void slide_place(void) {
	struct wlr_box box;
	const bool one = root->outputs->length == 1 && slide.output;
	double w = 0;
	if (one) {
		wlr_output_layout_get_box(root->output_layout, slide.output->wlr_output, &box);
		w = box.width;
	}
	const int in = lround(slide.dir * w * (1 - slide.at.v)), out = lround(-slide.dir * w * slide.at.v);
	wlr_scene_node_set_position(&root->layers.floating->node, in, 0);
	wlr_scene_node_set_position(&root->layers.tiling->node, in, 0);
	if (slide.old) {
		wlr_scene_node_set_position(&slide.old->tree->node, out, 0);
	}
}

static bool slide_step(int64_t t) {
	if (!slide.output) {
		return false;
	}
	step(&slide.at, t);
	slide_place();
	if (slide.at.v == slide.at.to) {
		slide.output = NULL;
		if (slide.old) {
			wlr_scene_node_destroy(&slide.old->tree->node);
		}
	}
	return true;
}

static void curtain_opacity(float v) {
	for (int i = 0; i < curtain.ncovers; i++) {
		if (curtain.covers[i].image) {
			wlr_scene_buffer_set_opacity(curtain.covers[i].image, v);
		}
		if (curtain.covers[i].black) {
			wlr_scene_rect_set_color(curtain.covers[i].black, (const float[]){ 0, 0, 0, v });
		}
	}
}

static void curtain_free(void) {
	wlr_scene_node_destroy(&curtain.tree->node);
	curtain.tree = NULL;
	for (int i = 0; i < curtain.nshots; i++) {
		wlr_buffer_drop(curtain.shots[i].buffer);
	}
	curtain.nshots = curtain.ncovers = 0;
}

static int tick(void *data) {
	const int64_t t = now_ms();
	struct bc_deco *bc, *tmp;
	wl_list_for_each_safe(bc, tmp, &moving, link) {
		struct sway_container *con = wl_container_of(bc, con, bc);
		bool more = step(&bc->open, t);
		more |= step(&bc->color, t);
		more |= step(&bc->hover, t);
		more |= step(&bc->down, t);
		more |= step(&bc->lift, t);
		more |= morph_step(con, t);
		if (step(&bc->mix, t)) {
			more = true;
			for (int i = 0; i < 20; i++) {
				bc->shown[i] = mix(bc->from[i], bc->to[i], bc->mix.v);
			}
		}
		if (more) {
			container_update(con);
			output_configure_scene(NULL, &con->scene_tree->node, 1);
		} else {
			wl_list_remove(&bc->link);
			wl_list_init(&bc->link);
		}
	}
	const bool sliding = slide_step(t);
	bool fading = false;
	struct bc_ghost *g, *gtmp;
	wl_list_for_each_safe(g, gtmp, &ghosts, link) {
		if (g->fade.to != 0) {
			continue;
		}
		fading = true;
		const float before = g->fade.v;
		if (step(&g->fade, t) && g->fade.v > 0.01) {
			fade_tree(g->tree, g->fade.v / before);
		} else {
			wlr_scene_node_destroy(&g->tree->node);
		}
	}
	bool lifting = false;
	if (curtain.tree && !curtain.late) {
		// Al entrar arranca todo a la vez y puede haber parones: el fundido avanza por fotogramas, sin saltarse un trozo
		if (t - curtain.last > 40) {
			curtain.fade.t0 += t - curtain.last - 40;
		}
		curtain.last = t;
		lifting = step(&curtain.fade, t) && curtain.fade.v > 0;
		if (lifting) {
			curtain_opacity(curtain.fade.v);
		} else {
			curtain_free();
		}
	}
	if (!wl_list_empty(&moving) || fading || sliding || lifting) {
		wl_event_source_timer_update(ticker, 14);
	}
	return 0;
}

static void start_ticking(void) {
	if (!ticker) {
		ticker = wl_event_loop_add_timer(server.wl_event_loop, tick, NULL);
	}
	wl_event_source_timer_update(ticker, 8);
}

static void begin(void) {
	if (moving.next) {
		return;
	}
	wl_list_init(&moving);
	wl_list_init(&ghosts);
	const char *r = getenv("BC_RADIO");
	radius = r ? atoi(r) : 16;
	const char *l = getenv("BC_LENTO");
	slow = l ? fmaxf(1, atof(l)) : 1;
}

void bc_curtain_lift(void) {
	if (!curtain.tree || !curtain.late) {
		return;
	}
	wl_event_source_remove(curtain.late);
	curtain.late = NULL;
	go(NULL, &curtain.fade, 0, 420);
	curtain.last = curtain.fade.t0;
	struct sway_seat *seat;
	wl_list_for_each(seat, &server.input->seats, link) {
		seat->cursor->hidden = true;
		cursor_unhide(seat->cursor);
	}
}

bool bc_curtain_up(void) {
	return curtain.tree && curtain.late;
}

static int curtain_late(void *data) {
	// Recién abierta aún no tiene su medida (pantalla completa, por ejemplo): por debajo se vería negro
	const struct sway_container *con = curtain.con;
	if (con && con->view && con->view->surface && now_ms() < curtain.until && (con->current.content_width < 1 ||
			con->view->geometry.width < con->current.content_width - 1 || con->view->geometry.height < con->current.content_height - 1)) {
		wl_event_source_timer_update(curtain.late, 16);
		return 0;
	}
	bc_curtain_lift();
	return 0;
}

// La imagen que ha guardado bc-telon (el formato está explicado en shell/telon/bc-telon.c)
static void read_shots(const char *path) {
	FILE *f = fopen(path, "re");
	char magic[8];
	uint32_t n = 0, size[2];
	if (!f) {
		return;
	}
	if (fread(magic, 8, 1, f) != 1 || memcmp(magic, "BCTELON1", 8) != 0 || fread(&n, 4, 1, f) != 1) {
		n = 0;
	}
	for (uint32_t i = 0; i < n && i < 8; i++) {
		struct shot *shot = &curtain.shots[curtain.nshots];
		if (fread(shot->name, 32, 1, f) != 1 || fread(size, 8, 1, f) != 1 || size[0] < 1 || size[1] < 1 ||
				size[0] > 16384 || size[1] > 16384) {
			break;
		}
		shot->w = size[0];
		shot->h = size[1];
		cairo_surface_t *s = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, shot->w, shot->h);
		if (cairo_surface_status(s) != CAIRO_STATUS_SUCCESS) {
			cairo_surface_destroy(s);
			break;
		}
		unsigned char *data = cairo_image_surface_get_data(s);
		const int stride = cairo_image_surface_get_stride(s);
		bool ok = true;
		for (int y = 0; y < shot->h && ok; y++) {
			uint32_t *row = (uint32_t *)(data + (size_t)y * stride);
			ok = fread(row, 4, shot->w, f) == (size_t)shot->w;
			for (int x = 0; x < shot->w; x++) {
				row[x] |= 0xff000000; // la pantalla no tiene transparencia, y ese byte trae cualquier cosa
			}
		}
		cairo_surface_mark_dirty(s);
		if (!ok) {
			cairo_surface_destroy(s);
			break;
		}
		shot->buffer = buffer_from(s);
		curtain.nshots += shot->buffer != NULL;
	}
	fclose(f);
}

void bc_curtain_init(void) {
	const char *what = getenv("BC_TELON");
	if (!what || !*what) {
		return;
	}
	begin(); // el telón se mueve antes de que haya ninguna ventana
	curtain.tree = wlr_scene_tree_create(root->layer_tree);
	if (!curtain.tree) {
		return;
	}
	read_shots(what);
	curtain.fade = (struct bc_anim){ .v = 1, .to = 1 };
	// Sin fondo (falta swaybg, o tarda demasiado) se levanta igual
	curtain.late = wl_event_loop_add_timer(server.wl_event_loop, curtain_late, NULL);
	wl_event_source_timer_update(curtain.late, 10000);
	curtain.until = now_ms() + 10000;
}

static struct cover *cover_for(struct wlr_output *output) {
	struct cover *c = curtain.covers;
	for (int i = 0; i < curtain.ncovers; i++, c++) {
		if (strcmp(c->name, output->name) == 0) {
			return c;
		}
	}
	if (curtain.ncovers == 8) {
		return NULL;
	}
	*c = (struct cover){ 0 };
	snprintf(c->name, sizeof(c->name), "%s", output->name);
	for (int i = 0; i < curtain.nshots; i++) {
		// Con una sola pantalla, la suya aunque cambie de nombre (de un controlador a otro pasa)
		if (strcmp(curtain.shots[i].name, output->name) == 0 || (curtain.nshots == 1 && root->outputs->length < 2)) {
			c->image = new_buffer(curtain.tree);
			if (c->image) {
				wlr_scene_buffer_set_buffer(c->image, curtain.shots[i].buffer);
			}
			break;
		}
	}
	if (!c->image) {
		c->black = wlr_scene_rect_create(curtain.tree, 0, 0, (const float[]){ 0, 0, 0, 1 });
	}
	curtain.ncovers++;
	return c;
}

static void cover_place(struct cover *c, int x, int y, int w, int h) {
	if (c->black) {
		wlr_scene_rect_set_size(c->black, w, h);
		wlr_scene_node_set_position(&c->black->node, x, y);
	} else if (c->image && c->image->buffer && w > 0 && h > 0) {
		// Si la pantalla tiene ahora otras proporciones, la llena sin deformarse, como el fondo
		const double bw = c->image->buffer->width, bh = c->image->buffer->height, k = fmin(bw / w, bh / h);
		struct wlr_fbox part = { .x = (bw - w * k) / 2, .y = (bh - h * k) / 2, .width = w * k, .height = h * k };
		wlr_scene_buffer_set_source_box(c->image, &part);
		wlr_scene_buffer_set_dest_size(c->image, w, h);
		wlr_scene_node_set_position(&c->image->node, x, y);
	}
}

static void cover_show(struct cover *c, bool on) {
	if (c->image) {
		wlr_scene_node_set_enabled(&c->image->node, on);
	}
	if (c->black) {
		wlr_scene_node_set_enabled(&c->black->node, on);
	}
}

void bc_curtain_frame(struct sway_output *output, const struct wlr_output_state *state) {
	struct wlr_output *o = output->wlr_output;
	struct cover *c = curtain.tree ? cover_for(o) : NULL;
	if (!c) {
		return;
	}
	int w = o->width, h = o->height;
	if (state->committed & WLR_OUTPUT_STATE_MODE) {
		const bool fixed = state->mode_type == WLR_OUTPUT_STATE_MODE_FIXED;
		w = fixed ? state->mode->width : state->custom_mode.width;
		h = fixed ? state->mode->height : state->custom_mode.height;
	}
	const float scale = state->committed & WLR_OUTPUT_STATE_SCALE ? state->scale : o->scale;
	// Aún no se sabe dónde va cada pantalla (todas en 0,0): en esta, solo la suya
	for (int i = 0; i < curtain.ncovers; i++) {
		cover_show(&curtain.covers[i], &curtain.covers[i] == c);
	}
	cover_place(c, output->scene_output->x, output->scene_output->y, ceil(w / scale), ceil(h / scale));
}

void bc_curtain_arrange(void) {
	for (int i = 0; curtain.tree && i < root->outputs->length; i++) {
		struct sway_output *output = root->outputs->items[i];
		struct cover *c = cover_for(output->wlr_output);
		if (c) {
			cover_place(c, output->lx, output->ly, output->width, output->height);
			cover_show(c, true);
		}
	}
}

float bc_open(struct sway_container *con) {
	const struct bc_deco *bc = &con->bc;
	float k = opening(con);
	if (bc->morphing == 2 && bc->old) {
		// Al crecer, la imagen de antes va debajo y la ventana aparece sobre ella; al encoger va encima, y es ella la que se va
		k *= bc->over ? bc->morph.v >= 0.8 : part(bc->morph.v, 0.72, 0.99);
	}
	return k;
}

// ---- Cambio de tamaño ---------------------------------------------------------------------------------------------

void bc_morph_begin(struct sway_container *con, bool full) {
	struct bc_deco *bc = &con->bc;
	if (!con->view || !con->view->surface || radius < 0 || config->reloading || con->current.width < 1 || con->current.height < 1
			|| (!full && !container_is_floating(con)) || !on_screen(con)) {
		return;
	}
	morph_end(con);
	struct wlr_scene_tree *from = con->scene_tree, *parent = con->scene_tree->node.parent;
	if (full) {
		if (!front) {
			front = wlr_scene_tree_create(root->layer_tree);
			if (!front) {
				return;
			}
			wlr_scene_node_place_above(&front->node, &root->layers.fullscreen_global->node);
		}
		parent = front;
		if (con->current.fullscreen_mode) {
			from = con->view->scene_tree;
		}
	}
	if (!parent) {
		return;
	}
	if (full && !con->current.fullscreen_mode) {
		// Lo de alrededor (barra de menús, Dock, fondo) se va con un fundido
		bc->rest = ghost_create(parent);
		if (bc->rest) {
			bc->rest->con = con;
			copy_tree(root->layer_tree, bc->rest->tree, &bc->rest->pieces, &con->scene_tree->node);
		}
	}
	bc->old = ghost_create(parent);
	if (!bc->old) {
		return;
	}
	bc->old->con = con;
	bc->was = (struct wlr_box){ con->current.x, con->current.y, con->current.width, con->current.height };
	copy_tree(from, bc->old->tree, &bc->old->pieces, bc->shadow ? &bc->shadow->node : NULL);
	wlr_scene_node_set_position(&bc->old->tree->node, bc->was.x, bc->was.y);
	wlr_scene_node_set_enabled(&bc->old->tree->node, full);
	bc->full = full;
	bc->morphing = 1;
	bc->morph = (struct bc_anim){ .t0 = now_ms() };
	if (wl_list_empty(&bc->link)) {
		wl_list_insert(&moving, &bc->link);
	}
	start_ticking();
}

static void morph_start(struct sway_container *con) {
	struct bc_deco *bc = &con->bc;
	const struct wlr_box *a = &bc->was;
	if (bc->morphing != 1 || !bc->old || (a->x == con->current.x && a->y == con->current.y
			&& a->width == con->current.width && a->height == con->current.height)) {
		return;
	}
	bc->morphing = 2;
	bc->morph.v = bc->morph.from = bc->morph.to = 0;
	go(con, &bc->morph, 1, bc->full ? 340 : 280);
	bc->over = bc->full || (int64_t)con->current.width * con->current.height < (int64_t)a->width * a->height;
	if (!bc->full) {
		if (bc->over) {
			wlr_scene_node_place_above(&bc->old->tree->node, &con->scene_tree->node);
		} else {
			wlr_scene_node_place_below(&bc->old->tree->node, &con->scene_tree->node);
		}
		wlr_scene_node_set_enabled(&bc->old->tree->node, true);
		if (bc->shadow) {
			wlr_scene_node_reparent(&bc->shadow->node, con->scene_tree->node.parent);
			wlr_scene_node_place_below(&bc->shadow->node, bc->over ? &con->scene_tree->node : &bc->old->tree->node);
		}
	}
	morph_step(con, now_ms());
}

void bc_fullscreen_arranged(struct sway_container *con) {
	morph_start(con);
}

// Ocultar y volver a mostrar con un fundido: «bc_fade out, move scratchpad» y «scratchpad show, bc_fade in»
struct cmd_results *cmd_bc_fade(int argc, char **argv) {
	struct sway_container *con = config->handler_context.container;
	struct cmd_results *error = NULL;
	if ((error = checkarg(argc, "bc_fade", EXPECTED_EQUAL_TO, 1))) {
		return error;
	}
	if (!con || !con->view) {
		return cmd_results_new(CMD_FAILURE, "sin ventana");
	}
	if (strcmp(argv[0], "out") == 0) {
		if (on_screen(con)) {
			leave_image(con);
		}
	} else {
		con->bc.open.v = con->bc.open.from = con->bc.open.to = 0;
		go(con, &con->bc.open, 1, 200);
	}
	return cmd_results_new(CMD_SUCCESS, NULL);
}

struct cmd_results *cmd_bc_morph(int argc, char **argv) {
	struct sway_container *con = config->handler_context.container;
	if (!con) {
		return cmd_results_new(CMD_FAILURE, "sin ventana");
	}
	bc_morph_begin(con, false);
	return cmd_results_new(CMD_SUCCESS, NULL);
}

// ---- Cambio de escritorio -----------------------------------------------------------------------------------------

void bc_workspace_leaves(struct sway_output *output, struct sway_workspace *next) {
	struct sway_workspace *ws = output->current.active_workspace;
	if (!ws || !next || ws == next || radius < 0 || root->fullscreen_global || !output->current.workspaces) {
		return;
	}
	if (slide.old) {
		wlr_scene_node_destroy(&slide.old->tree->node);
	}
	struct bc_ghost *g = ghost_create(root->layer_tree);
	if (!g) {
		return;
	}
	wlr_scene_node_place_above(&g->tree->node, &root->layers.floating->node);
	if (ws->current.fullscreen) {
		wlr_scene_node_place_above(&g->tree->node, &root->layers.fullscreen->node);
		struct wlr_scene_tree *t = wlr_scene_tree_create(g->tree);
		if (t) {
			wlr_scene_node_set_position(&t->node, output->lx, output->ly);
			copy_tree(ws->layers.fullscreen, t, &g->pieces, NULL);
		}
	} else {
		struct wlr_scene_tree *t = wlr_scene_tree_create(g->tree);
		if (t) {
			int x, y;
			wlr_scene_node_coords(&ws->layers.tiling->node, &x, &y);
			wlr_scene_node_set_position(&t->node, x, y);
			copy_tree(ws->layers.tiling, t, &g->pieces, NULL);
		}
		// Las flotantes, en su orden: las del escritorio que se va
		struct wlr_scene_node *node;
		wl_list_for_each(node, &root->layers.floating->children, link) {
			for (int i = 0; node->enabled && i < ws->current.floating->length; i++) {
				struct sway_container *con = ws->current.floating->items[i];
				if (&con->scene_tree->node == node && (t = wlr_scene_tree_create(g->tree))) {
					wlr_scene_node_set_position(&t->node, node->x, node->y);
					copy_tree(con->scene_tree, t, &g->pieces, NULL);
				}
			}
		}
	}
	int a = 0, b = 0;
	for (int i = 0; i < output->workspaces->length; i++) {
		if (output->workspaces->items[i] == ws) {
			a = i;
		} else if (output->workspaces->items[i] == next) {
			b = i;
		}
	}
	slide.old = g;
	slide.output = output;
	slide.dir = b > a || strcmp(ws->name, next->name) < 0 ? 1 : -1;
	slide.at = (struct bc_anim){ 0 };
	if (root->outputs->length != 1 || ws->current.fullscreen || next->current.fullscreen) {
		// Con varias pantallas las ventanas comparten capa: se funden, sin arrastrar las de las demás
		slide.output = NULL;
		slide.old = NULL;
		ghost_vanish(g, 240);
		return;
	}
	go(NULL, &slide.at, 1, 380);
	slide_place();
}

bool bc_ghost_opacity(struct wlr_scene_tree *tree) {
	return tree == curtain.tree || scene_descriptor_try_get(&tree->node, SWAY_SCENE_DESC_BC_GHOST) != NULL;
}

// ---- Vida del contenedor ------------------------------------------------------------------------------------------

void bc_container_init(struct sway_container *con) {
	begin();

	struct bc_deco *bc = &con->bc;
	wl_list_init(&bc->link);
	bc->pressed = -1;
	bc->open.v = bc->open.to = 1;
	bc->mix.v = bc->mix.to = 1;
	const char *id = con->view ? view_get_app_id(con->view) : NULL;
	if (id && strcmp(id, "bc-chooser") == 0) {
		struct sway_container *front = seat_get_focused_container(input_manager_current_seat());
		bc->owner = front && front->view ? front->node.id : 0;
	}
}

void bc_container_finish(struct sway_container *con) {
	morph_end(con);
	wl_list_remove(&con->bc.link);
	wl_list_init(&con->bc.link);
	if (con->bc.check) {
		wl_event_source_remove(con->bc.check);
		con->bc.check = NULL;
	}
	if (curtain.con == con) {
		curtain.con = NULL;
	}
	if (hovered == con) {
		hovered = NULL;
	}
	if (held == con) {
		held = NULL;
	}
	if (green == con) {
		green = NULL;
	}
}

static bool build(struct sway_container *con) {
	struct bc_deco *bc = &con->bc;
	if (bc->shadow) {
		return true;
	}
	bc->shadow = wlr_scene_tree_create(con->scene_tree);
	bc->rim = wlr_scene_tree_create(con->scene_tree);
	bc->dots = wlr_scene_tree_create(con->title_bar.tree);
	if (!bc->shadow || !bc->rim || !bc->dots) {
		return false;
	}
	wlr_scene_node_lower_to_bottom(&bc->shadow->node);
	scene_descriptor_assign(&bc->shadow->node, SWAY_SCENE_DESC_BC, con);
	scene_descriptor_assign(&bc->rim->node, SWAY_SCENE_DESC_BC, con);
	scene_descriptor_assign(&bc->dots->node, SWAY_SCENE_DESC_BC, con);
	for (int i = 0; i < 4; i++) {
		bc->edge[i] = wlr_scene_rect_create(bc->rim, 0, 0, (float[4]){ 0 });
		bc->corner[i] = new_buffer(bc->rim);
	}
	bc->off = new_buffer(bc->dots);
	bc->on = new_buffer(bc->dots);
	for (int i = 0; i < 3; i++) {
		bc->press[i] = new_buffer(bc->dots);
		wlr_scene_node_set_position(&bc->press[i]->node, i * (DOT + GAP), 0);
	}
	bc->glyph = new_buffer(bc->dots);
	return true;
}

static float luminance(const float c[4]) {
	return 0.3f * c[0] + 0.59f * c[1] + 0.11f * c[2];
}

void bc_arrange(struct sway_container *con, int width, int height, bool whole) {
	struct bc_deco *bc = &con->bc;
	if (con->view) {
		morph_start(con);
	}
	if (!con->view || !bc->ready || bc->own) {
		return;
	}
	const bool on = whole && radius > 0 && width > 2 * radius && height > 2 * radius && con->current.border != B_NONE;
	const struct wlr_box box = { 0, 0, width, height };
	wlr_scene_tree_set_rounded(con->title_bar.tree, &box, on ? radius : 0);
	wlr_scene_tree_set_rounded(con->border.tree, &box, on ? radius : 0);
	if (!build(con)) {
		return;
	}
	const bool ours = on && (con->current.border != B_CSD || bc->bare);
	bc->active = ours;
	wlr_scene_node_set_enabled(&bc->shadow->node, ours);
	wlr_scene_node_set_enabled(&bc->rim->node, ours);
	wlr_scene_node_set_enabled(&bc->dots->node, bc->frame && con->current.border == B_NORMAL);

	struct sway_workspace *ws = con->current.workspace;
	const float scale = ws && ws->output && ws->output->wlr_output ? ws->output->wlr_output->scale : 1;
	const bool light = luminance(config->border_colors.focused.background) > 0.5;
	if (bc->scale != scale || bc->light != light) {
		bc->scale = scale;
		bc->light = light;
		draw_dots(bc);
		draw_rim(bc);
	}
	wlr_scene_node_set_position(&bc->dots->node, LEFT, (container_titlebar_height() - DOT) / 2);
	if (bc->width != width || bc->height != height) {
		bc->width = width;
		bc->height = height;
		if (bc->morphing != 2) {
			arrange_shadow(bc, width, height);
		}
		const int r = radius;
		wlr_scene_rect_set_size(bc->edge[0], MAX(0, width - 2 * r), 1);
		wlr_scene_node_set_position(&bc->edge[0]->node, r, 0);
		wlr_scene_rect_set_size(bc->edge[1], MAX(0, width - 2 * r), 1);
		wlr_scene_node_set_position(&bc->edge[1]->node, r, height - 1);
		wlr_scene_rect_set_size(bc->edge[2], 1, MAX(0, height - 2 * r));
		wlr_scene_node_set_position(&bc->edge[2]->node, 0, r);
		wlr_scene_rect_set_size(bc->edge[3], 1, MAX(0, height - 2 * r));
		wlr_scene_node_set_position(&bc->edge[3]->node, width - 1, r);
		for (int i = 0; i < 4; i++) {
			wlr_scene_node_set_position(&bc->corner[i]->node, i & 1 ? width - r : 0, i & 2 ? height - r : 0);
		}
	}
	const bool lit = con->current.focused || hovered == con;
	if (bc->open.v == 0) {
		bc->color.v = bc->color.to = lit;
	}
	go(con, &bc->color, lit, 160);
	go(con, &bc->lift, con->current.focused, 160);
	output_configure_scene(NULL, &con->scene_tree->node, 1);
}

void bc_apply_opacity(struct sway_container *con, struct wlr_scene_tree *tree, float opacity) {
	struct bc_deco *bc = &con->bc;
	if (tree == bc->shadow) {
		const float k = con->alpha * opening(con) * mix(0.5, 0.85, bc->lift.v);
		for (int i = 0; i < BC_SHADES && bc->shade[i]; i++) {
			wlr_scene_buffer_set_opacity(bc->shade[i], k);
		}
	} else if (tree == bc->rim) {
		const float a = opacity * (bc->light ? 0.16 : 0.14), c = bc->light ? 0 : a;
		for (int i = 0; i < 4; i++) {
			wlr_scene_rect_set_color(bc->edge[i], (float[4]){ c, c, c, a });
			wlr_scene_buffer_set_opacity(bc->corner[i], opacity);
		}
	} else if (tree == bc->dots) {
		wlr_scene_buffer_set_opacity(bc->off, opacity * (1 - bc->color.v));
		wlr_scene_buffer_set_opacity(bc->on, opacity * bc->color.v);
		wlr_scene_buffer_set_opacity(bc->glyph, opacity * bc->hover.v);
		for (int i = 0; i < 3; i++) {
			wlr_scene_buffer_set_opacity(bc->press[i], i == bc->pressed ? opacity * bc->down.v : 0);
		}
	}
}

struct border_colors *bc_colors(struct sway_container *con, struct border_colors *colors) {
	struct bc_deco *bc = &con->bc;
	if (!con->view) {
		return colors;
	}
	static_assert(sizeof(*colors) == sizeof(bc->shown), "border_colors");
	if (!bc->painted || bc->open.v == 0) {
		memcpy(bc->shown, colors, sizeof(bc->shown));
		memcpy(bc->to, colors, sizeof(bc->to));
		bc->painted = true;
	} else if (memcmp(bc->to, colors, sizeof(bc->to)) != 0) {
		memcpy(bc->from, bc->shown, sizeof(bc->from));
		memcpy(bc->to, colors, sizeof(bc->to));
		bc->mix.v = 0;
		bc->mix.to = 0;
		go(con, &bc->mix, 1, 160);
	}
	return (struct border_colors *)bc->shown;
}

// ---- Ratón --------------------------------------------------------------------------------------------------------

int bc_title_margin(struct sway_container *con) {
	return con->bc.frame ? LEFT + GROUP + 10 : 0;
}

static int button_at(struct sway_container *con, double lx, double ly, bool *group) {
	const double x = lx - con->current.x - LEFT, y = ly - con->current.y - (container_titlebar_height() - DOT) / 2;
	*group = x >= -4 && x < GROUP + 4 && y >= -6 && y < DOT + 6;
	if (!*group) {
		return -1;
	}
	for (int i = 0; i < 3; i++) {
		if (x >= i * (DOT + GAP) - 4 && x < i * (DOT + GAP) + DOT + 4 && y >= -4 && y < DOT + 4) {
			return i;
		}
	}
	return -1;
}

static void hover(struct sway_container *con) {
	if (hovered == con) {
		return;
	}
	struct sway_container *old = hovered;
	hovered = con;
	if (old) {
		go(old, &old->bc.hover, 0, 120);
		go(old, &old->bc.color, old->current.focused, 160);
	}
	if (con) {
		go(con, &con->bc.hover, 1, 120);
		go(con, &con->bc.color, 1, 120);
	}
}

// El puntero, quieto sobre el botón verde: el panel saca el menú para organizar la ventana, como en macOS; al apartarlo, se va
static struct wl_event_source *dwell;
static bool offered, spent; // spent: ya se ha pulsado; hasta que no salga y vuelva no se ofrece otra vez

static int offer(void *data) {
	if (green && green->view) {
		offered = true;
		ipc_event_window(green, "bc-tile-near");
	}
	return 0;
}

static void over_green(struct sway_container *con) {
	if (green == con) {
		return;
	}
	if (offered && green && green->view) {
		ipc_event_window(green, "bc-tile-out");
	}
	offered = false;
	green = con;
	if (con && !dwell) {
		dwell = wl_event_loop_add_timer(server.wl_event_loop, offer, NULL);
	}
	if (dwell) {
		wl_event_source_timer_update(dwell, con ? 700 : 0);
	}
}

void bc_pointer_motion(struct sway_seat *seat, struct sway_container *con,
		struct wlr_surface *surface, double lx, double ly) {
	bool group = false;
	int i = -1;
	if (con && con->view && con->bc.frame && !surface && !con->pending.fullscreen_mode) {
		i = button_at(con, lx, ly, &group);
	}
	hover(group ? con : NULL);
	spent = spent && i == 2;
	over_green(i == 2 && !spent && con->current.focused ? con : NULL);
	if (held) {
		go(held, &held->bc.down, held == con && i == held->bc.pressed, 80);
	}
}

static void act(struct sway_container *con, int button, bool menu) {
	if (menu) {
		ipc_event_window(con, "bc-tile");
	} else if (button == 0) {
		view_close(con->view);
	} else {
		ipc_event_window(con, button == 1 ? "bc-minimize" : "bc-zoom");
	}
}

static int long_press(void *data) {
	if (held && held->bc.pressed == 2 && held->bc.down.to == 1) {
		struct sway_container *con = held;
		go(con, &con->bc.down, 0, 120);
		held = NULL;
		act(con, 2, true);
	}
	return 0;
}

bool bc_pointer_button(struct sway_seat *seat, struct sway_container *con,
		struct wlr_surface *surface, double lx, double ly, uint32_t button, bool down) {
	if (!down && held && button == BTN_LEFT) {
		struct sway_container *was = held;
		held = NULL;
		const bool hit = was->bc.down.to == 1;
		go(was, &was->bc.down, 0, 120);
		if (hit && was->view && !was->node.destroying) {
			act(was, was->bc.pressed, false);
		}
		return true;
	}
	// Con su «Guardar como» delante, la ventana no se toca: el clic se lo lleva el panel (y su parte de soltar, nadie)
	static uint32_t eaten;
	if (!down && eaten == button) {
		eaten = 0;
		return true;
	}
	struct sway_container *sheet = down && con ? bc_sheet_of(con) : NULL;
	if (sheet) {
		eaten = button;
		container_raise_floating(sheet);
		seat_set_focus_container(seat, sheet);
		transaction_commit_dirty();
		return true;
	}
	bool group = false;
	if (!down || !con || !con->view || !con->bc.frame || surface || con->pending.fullscreen_mode) {
		return false;
	}
	const int i = button_at(con, lx, ly, &group);
	if (i < 0) {
		return group;
	}
	spent = i == 2;
	over_green(NULL);
	if (button == BTN_RIGHT && i == 2) {
		act(con, i, true);
	} else if (button == BTN_LEFT) {
		held = con;
		con->bc.pressed = i;
		go(con, &con->bc.down, 1, 60);
		if (!hold) {
			hold = wl_event_loop_add_timer(server.wl_event_loop, long_press, NULL);
		}
		wl_event_source_timer_update(hold, 400);
	}
	return true;
}

bool bc_find_edge(struct sway_container *con, struct wlr_surface *surface, double lx, double ly, uint32_t *edge) {
	// Las que se dibujan su marco (GTK, Firefox) ya se agarran por fuera ellas; por dentro, no
	const bool alien = con->view && !con->bc.own && (con->bc.active || con->current.border == B_CSD);
	if (!alien || surface || !container_is_floating(con)) {
		return false;
	}
	const double x = lx - con->current.x, y = ly - con->current.y, w = con->current.width, h = con->current.height;
	// El filo se agarra por fuera y 3 px por dentro; cerca de una esquina, de las dos direcciones a la vez
	const double in = 3, c = radius + 4, arc = radius * 0.3;
	const bool left = x < in, right = x >= w - in, top = y < in, bottom = y >= h - in;
	const bool corner = y < arc && (x < arc || x >= w - arc);      // las de la barra de título, que están redondeadas
	*edge = 0;
	if (left || ((top || bottom || corner) && x < c)) {
		*edge |= WLR_EDGE_LEFT;
	} else if (right || ((top || bottom || corner) && x >= w - c)) {
		*edge |= WLR_EDGE_RIGHT;
	}
	if (top || ((left || right || corner) && y < c)) {
		*edge |= WLR_EDGE_TOP;
	} else if (bottom || ((left || right) && y >= h - c)) {
		*edge |= WLR_EDGE_BOTTOM;
	}
	return true;
}

bool bc_rim(struct sway_node *node, struct wlr_surface *surface, double lx, double ly) {
	struct sway_container *con = node && node->type == N_CONTAINER ? node->sway_container : NULL;
	uint32_t edge;
	return surface && con && con->view && !con->pending.fullscreen_mode
		&& wlr_surface_get_root_surface(surface) == con->view->surface      // un menú de la app que asoma por ahí es suyo
		&& bc_find_edge(con, NULL, lx, ly, &edge) && edge;
}

bool bc_owned_by(struct sway_container *child, struct sway_container *owner) {
	return child && owner && child->bc.owner && child->bc.owner == owner->node.id;
}

struct sway_container *bc_sheet_of(struct sway_container *con) {
	struct sway_workspace *ws = con->view ? con->pending.workspace : NULL;
	for (int i = ws ? ws->floating->length - 1 : -1; i >= 0; --i) {
		struct sway_container *other = ws->floating->items[i];
		if (other->view && other->view->surface && !other->node.destroying && bc_owned_by(other, con)) {
			return other;
		}
	}
	return NULL;
}

struct sway_node *bc_in_front(struct sway_node *node) {
	struct sway_container *sheet = node && node->type == N_CONTAINER ? bc_sheet_of(node->sway_container) : NULL;
	return sheet ? &sheet->node : node;
}

// Centrado sobre su ventana, sin salirse del escritorio
static bool over_owner(struct sway_container *con) {
	struct sway_workspace *ws = con->pending.workspace;
	struct sway_container *owner = NULL;
	for (int i = 0; !owner && i < ws->floating->length; ++i) {
		struct sway_container *other = ws->floating->items[i];
		owner = bc_owned_by(con, other) ? other : NULL;
	}
	if (!owner || owner->pending.fullscreen_mode) {
		return false;
	}
	const int air = bc_air(con);
	const double w = con->pending.width - 2 * air, h = con->pending.height - 2 * air;
	double x = owner->pending.x + (owner->pending.width - w) / 2, y = owner->pending.y + (owner->pending.height - h) / 2;
	x = fmax(ws->x, fmin(x, ws->x + ws->width - w));
	y = fmax(ws->y, fmin(y, ws->y + ws->height - h));
	container_floating_translate(con, round(x) - air - con->pending.x, round(y) - air - con->pending.y);
	return true;
}

// Una ventana nueva no sale justo encima de otra: un poco más abajo y a la derecha, en cascada, mientras quepa
void bc_cascade(struct sway_container *con) {
	struct sway_workspace *ws = con->pending.workspace;
	if (!ws || !con->view || (con->bc.owner && over_owner(con))) {
		return;
	}
	const int step = 24, air = bc_air(con);
	for (int i = 0; i < ws->floating->length; ++i) {
		struct sway_container *other = ws->floating->items[i];
		if (other == con || !other->view || other->pending.fullscreen_mode
				|| fabs(other->pending.x - con->pending.x) >= step / 2 || fabs(other->pending.y - con->pending.y) >= step / 2) {
			continue;
		}
		if (con->pending.x + con->pending.width - air + step > ws->x + ws->width
				|| con->pending.y + con->pending.height - air + step > ws->y + ws->height) {
			return;
		}
		container_floating_translate(con, step, step);
		i = -1;      // en el sitio nuevo puede haber otra
	}
}

// ---- Sitio útil ---------------------------------------------------------------------------------------------------

bool bc_usable_area(struct sway_container *con, struct wlr_box *box) {
	struct sway_workspace *ws = con->pending.workspace;
	if (!con->view || con->bc.own || area.width <= 0 || !ws || !ws->output) {
		return false;
	}
	struct wlr_box out;
	wlr_output_layout_get_box(root->output_layout, ws->output->wlr_output, &out);
	if (!wlr_box_contains_point(&out, area.x, area.y)) {
		return false;
	}
	*box = (struct wlr_box){ area.x + 12, area.y + 12, area.width - 24, area.height - 24 };
	return true;
}

// Aire que lleva alrededor, para su sombra, una ventana de BC: 18 px la Terminal y 32 las demás
int bc_air(struct sway_container *con) {
	if (!con->view || !con->bc.own) {
		return 0;
	}
	const char *id = view_get_app_id(con->view);
	return id && strcmp(id, "bc-terminal") == 0 ? 18 : 32;
}

double bc_below_bar(struct sway_container *con, double lx, double ly, double y) {
	struct wlr_output *wlr_output = wlr_output_layout_output_at(root->output_layout, lx, ly);
	struct sway_output *output = wlr_output ? wlr_output->data : NULL;
	if (!con->view || !output) {
		return y;
	}
	// Las de BC llevan la sombra dentro de la ventana, salvo ampliadas (como SwayControl::frameOf)
	double margin = bc_air(con);
	const struct wlr_box *free = &output->usable_area;
	if (margin == 32 && fabs(con->pending.width - free->width) <= 2 && fabs(con->pending.height - free->height) <= 2) {
		margin = 0;
	}
	return MAX(y, output->ly + free->y - margin);
}

struct cmd_results *cmd_bc_area(int argc, char **argv) {
	struct cmd_results *error = NULL;
	if ((error = checkarg(argc, "bc_area", EXPECTED_EQUAL_TO, 4))) {
		return error;
	}
	area = (struct wlr_box){ atoi(argv[0]), atoi(argv[1]), atoi(argv[2]), atoi(argv[3]) };
	return cmd_results_new(CMD_SUCCESS, NULL);
}

// ---- ⌘ como en macOS ----------------------------------------------------------------------------------------------
// «bindsym --release $mod+c exec bc-cmd c»: con el sway normal, bc-cmd fabrica un Ctrl+C con un teclado virtual al soltar la
// tecla (las apps de GTK no lo entienden: escribían la letra). Aquí es la propia tecla la que llega a la app con Ctrl en vez
// de ⌘: al pulsarla, y se repite si se mantiene.

static bool is_terminal(struct sway_seat *seat) {
	// Los mismos que bc-cmd
	static const char *known[] = { "bc-terminal", "com.mitchellh.ghostty", "Alacritty", "alacritty", "foot", "kitty",
		"org.wezfurlong.wezterm", "org.gnome.Console", "xterm", "XTerm", "URxvt" };
	struct sway_container *con = seat_get_focused_container(seat);
	struct wlr_surface *surface = seat->wlr_seat->keyboard_state.focused_surface;
	if (!con || !con->view || !surface || wlr_surface_get_root_surface(surface) != con->view->surface) {
		return false;
	}
	const char *id = view_get_app_id(con->view);
	if (!id) {
		id = view_get_class(con->view);
	}
	for (size_t i = 0; id && i < sizeof(known) / sizeof(known[0]); i++) {
		if (strcmp(id, known[i]) == 0) {
			return true;
		}
	}
	return false;
}

void bc_command_end(struct sway_keyboard *keyboard, uint32_t time_msec) {
	if (!keyboard->bc_command) {
		return;
	}
	struct wlr_seat *seat = keyboard->seat_device->sway_seat->wlr_seat;
	const uint32_t keycode = keyboard->bc_command - 1;
	keyboard->bc_command = 0;
	wlr_seat_set_keyboard(seat, keyboard->wlr);
	wlr_seat_keyboard_notify_key(seat, time_msec, keycode, WL_KEYBOARD_KEY_STATE_RELEASED);
	wlr_seat_keyboard_notify_modifiers(seat, &keyboard->wlr->modifiers);
}

bool bc_command_key(struct sway_keyboard *keyboard, struct sway_binding *binding, uint32_t time_msec, uint32_t keycode) {
	static const char prefix[] = "exec bc-cmd ";
	if (!binding || !binding->command || strncmp(binding->command, prefix, sizeof(prefix) - 1) != 0) {
		return false;
	}
	const char *key = binding->command + sizeof(prefix) - 1;
	struct sway_seat *seat = keyboard->seat_device->sway_seat;
	struct wlr_keyboard_modifiers mods = keyboard->wlr->modifiers;
	mods.depressed = (mods.depressed & ~WLR_MODIFIER_LOGO) | WLR_MODIFIER_CTRL;
	if (is_terminal(seat) && strcmp(key, "plus") != 0 && strcmp(key, "minus") != 0) {
		// En una terminal Ctrl+C interrumpe: allí van como Ctrl+Mayús, y las que no sirven de nada no se mandan
		if (strlen(key) != 1 || !strchr("cvtnfka", key[0])) {
			return true;
		}
		mods.depressed |= WLR_MODIFIER_SHIFT;
	}
	wlr_seat_set_keyboard(seat->wlr_seat, keyboard->wlr);
	wlr_seat_keyboard_notify_modifiers(seat->wlr_seat, &mods);
	wlr_seat_keyboard_notify_key(seat->wlr_seat, time_msec, keycode, WL_KEYBOARD_KEY_STATE_PRESSED);
	keyboard->bc_command = keycode + 1;
	return true;
}

// «bc_press -M ctrl -M shift -k t»: pulsa esas teclas en la app de delante, con el teclado y el idioma de verdad. Se escribe
// como en wtype, pero las apps de GTK sí lo entienden (de wtype solo les llega el texto; los atajos los pasan por alto)
static xkb_keycode_t find_key(struct wlr_keyboard *keyboard, xkb_keysym_t sym, bool *shift) {
	if (xkb_keymap_max_keycode(keyboard->keymap) < 60) {
		return XKB_KEYCODE_INVALID;      // de wtype
	}
	const xkb_layout_index_t group = keyboard->modifiers.group;
	for (xkb_level_index_t level = 0; level < 2; level++) {
		for (xkb_keycode_t k = xkb_keymap_min_keycode(keyboard->keymap); k <= xkb_keymap_max_keycode(keyboard->keymap); k++) {
			const xkb_keysym_t *syms;
			if (xkb_keymap_key_get_syms_by_level(keyboard->keymap, k, group, level, &syms) == 1 && syms[0] == sym) {
				*shift = level == 1;
				return k;
			}
		}
	}
	return XKB_KEYCODE_INVALID;
}

struct cmd_results *cmd_bc_press(int argc, char **argv) {
	struct cmd_results *error = NULL;
	if ((error = checkarg(argc, "bc_press", EXPECTED_AT_LEAST, 2))) {
		return error;
	}
	uint32_t depressed = 0;
	const char *name = NULL;
	for (int i = 0; i + 1 < argc; i += 2) {
		if (strcmp(argv[i], "-M") == 0) {
			depressed |= strcmp(argv[i + 1], "ctrl") == 0 ? WLR_MODIFIER_CTRL : strcmp(argv[i + 1], "shift") == 0 ? WLR_MODIFIER_SHIFT :
				strcmp(argv[i + 1], "alt") == 0 ? WLR_MODIFIER_ALT : strcmp(argv[i + 1], "logo") == 0 ? WLR_MODIFIER_LOGO : 0;
		} else if (strcmp(argv[i], "-k") == 0) {
			name = argv[i + 1];
		}
	}
	struct sway_seat *seat = config->handler_context.seat;
	struct wlr_seat *wlr_seat = seat ? seat->wlr_seat : NULL;
	struct wlr_keyboard *keyboard = NULL;
	bool shift = false;
	xkb_keycode_t key = XKB_KEYCODE_INVALID;
	struct sway_seat_device *device;
	const xkb_keysym_t sym = name ? xkb_keysym_from_name(name, XKB_KEYSYM_NO_FLAGS) : XKB_KEY_NoSymbol;
	if (wlr_seat && sym != XKB_KEY_NoSymbol) {
		keyboard = wlr_seat_get_keyboard(wlr_seat);
		key = keyboard && keyboard->keymap ? find_key(keyboard, sym, &shift) : XKB_KEYCODE_INVALID;
		wl_list_for_each(device, &seat->devices, link) {
			if (key != XKB_KEYCODE_INVALID) {
				break;
			}
			if (device->input_device->wlr_device->type == WLR_INPUT_DEVICE_KEYBOARD) {
				keyboard = wlr_keyboard_from_input_device(device->input_device->wlr_device);
				key = keyboard->keymap ? find_key(keyboard, sym, &shift) : XKB_KEYCODE_INVALID;
			}
		}
	}
	if (key == XKB_KEYCODE_INVALID || !wlr_seat->keyboard_state.focused_surface) {
		return cmd_results_new(CMD_FAILURE, "bc_press: esa tecla no está en el teclado, o no hay app delante");
	}
	struct wlr_keyboard_modifiers mods = keyboard->modifiers;
	mods.depressed = depressed | (shift ? WLR_MODIFIER_SHIFT : 0);
	mods.latched = 0;
	struct timespec now;
	clock_gettime(CLOCK_MONOTONIC, &now);
	const uint32_t t = now.tv_sec * 1000 + now.tv_nsec / 1000000;
	wlr_seat_set_keyboard(wlr_seat, keyboard);
	wlr_seat_keyboard_notify_modifiers(wlr_seat, &mods);
	wlr_seat_keyboard_notify_key(wlr_seat, t, key - 8, WL_KEYBOARD_KEY_STATE_PRESSED);
	wlr_seat_keyboard_notify_key(wlr_seat, t, key - 8, WL_KEYBOARD_KEY_STATE_RELEASED);
	wlr_seat_keyboard_notify_modifiers(wlr_seat, &keyboard->modifiers);
	return cmd_results_new(CMD_SUCCESS, NULL);
}
