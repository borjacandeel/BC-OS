// BC OS: qué menús tiene cada ventana. Las apps (GTK con appmenu-gtk-module, Firefox, Chromium, Electron, KDE) dicen por
// este protocolo en qué dirección de D-Bus los publican; se guarda y se pasa al panel con la ventana, que los enseña arriba.
#include <stdlib.h>
#include <string.h>
#include <wlr/types/wlr_compositor.h>
#include "appmenu-protocol.h"
#include "log.h"
#include "sway/bc.h"
#include "sway/ipc-server.h"
#include "sway/tree/container.h"
#include "sway/tree/view.h"

struct bc_menu {
	struct wl_list link;
	struct wl_resource *resource;
	struct wlr_surface *surface;
	struct wl_listener surface_destroy;
	char *service, *path;
};

static struct wl_list menus;

static void tell(struct wlr_surface *surface) {
	struct sway_view *view = surface ? view_from_wlr_surface(surface) : NULL;
	if (view && view->container) {
		ipc_event_window(view->container, "bc-menu");
	}
}

static void menu_drop_surface(struct bc_menu *menu) {
	if (menu->surface) {
		wl_list_remove(&menu->surface_destroy.link);
		menu->surface = NULL;
	}
}

static void menu_surface_destroy(struct wl_listener *listener, void *data) {
	struct bc_menu *menu = wl_container_of(listener, menu, surface_destroy);
	menu_drop_surface(menu);
}

static void menu_set_address(struct wl_client *client, struct wl_resource *resource,
		const char *service, const char *path) {
	struct bc_menu *menu = wl_resource_get_user_data(resource);
	free(menu->service);
	free(menu->path);
	menu->service = strdup(service);
	menu->path = strdup(path);
	tell(menu->surface);
}

static void destroy_resource(struct wl_client *client, struct wl_resource *resource) {
	wl_resource_destroy(resource);
}

static const struct org_kde_kwin_appmenu_interface menu_impl = {
	.set_address = menu_set_address,
	.release = destroy_resource,
};

static void menu_resource_destroy(struct wl_resource *resource) {
	struct bc_menu *menu = wl_resource_get_user_data(resource);
	struct wlr_surface *surface = menu->surface;
	menu_drop_surface(menu);
	wl_list_remove(&menu->link);
	free(menu->service);
	free(menu->path);
	free(menu);
	tell(surface);
}

static void manager_create(struct wl_client *client, struct wl_resource *resource, uint32_t id,
		struct wl_resource *surface) {
	struct bc_menu *menu = calloc(1, sizeof(*menu));
	struct wl_resource *r = menu ? wl_resource_create(client, &org_kde_kwin_appmenu_interface,
		wl_resource_get_version(resource), id) : NULL;
	if (!r) {
		free(menu);
		wl_client_post_no_memory(client);
		return;
	}
	menu->resource = r;
	menu->surface = wlr_surface_from_resource(surface);
	menu->surface_destroy.notify = menu_surface_destroy;
	wl_signal_add(&menu->surface->events.destroy, &menu->surface_destroy);
	wl_list_insert(&menus, &menu->link);
	wl_resource_set_implementation(r, &menu_impl, menu, menu_resource_destroy);
}

static const struct org_kde_kwin_appmenu_manager_interface manager_impl = {
	.create = manager_create,
	.release = destroy_resource,
};

static void manager_bind(struct wl_client *client, void *data, uint32_t version, uint32_t id) {
	struct wl_resource *r = wl_resource_create(client, &org_kde_kwin_appmenu_manager_interface, version, id);
	if (!r) {
		wl_client_post_no_memory(client);
		return;
	}
	wl_resource_set_implementation(r, &manager_impl, NULL, NULL);
}

void bc_menu_init(struct wl_display *display) {
	wl_list_init(&menus);
	if (!wl_global_create(display, &org_kde_kwin_appmenu_manager_interface, 2, NULL, manager_bind)) {
		sway_log(SWAY_ERROR, "BC: sin menús de las apps en la barra");
	}
}

bool bc_menu_of(struct wlr_surface *surface, const char **service, const char **path) {
	struct bc_menu *menu;
	wl_list_for_each(menu, &menus, link) { // el último que se ha dado de alta manda
		if (surface && menu->surface == surface && menu->service && menu->path && *menu->service && *menu->path) {
			*service = menu->service;
			*path = menu->path;
			return true;
		}
	}
	return false;
}
