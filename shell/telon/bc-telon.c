/* bc-telon — la imagen se queda en la pantalla mientras se cambia de compositor (login → escritorio y al revés).
 *
 * Al cerrarse, un compositor deja su última imagen puesta; quien la borraba era la consola de Linux, que se pone por la fuerza
 * en cuanto su terminal vuelve a «texto», mande quien mande en la pantalla. Este servicio (root, arranca solo al pedírselo por
 * /run/bc-telon.sock) pasa a un terminal propio, sin texto: el compositor queda en pausa, él coge la pantalla tal como está y
 * lo que le pase después al otro terminal ya no se ve.
 *   bc-telon sujeta [imagen]  antes de salir: en cuanto el compositor suelte la pantalla, la coge él. «imagen» es lo que se
 *                             ve, para que el siguiente empiece por ella; sin decirlo se copia de la pantalla
 *   bc-telon queda            lo mismo al apagar o reiniciar: sin límite, hasta que se corta la corriente
 *   bc-telon suelta           justo antes de arrancar el siguiente: la suelta y dice dónde está la imagen
 * Si nadie la pide en 25 s, la suelta igual: nunca deja la máquina sin consola ni impide que arranque nada.
 *
 * Imagen: «BCTELON1», cuántas (u32) y, por cada pantalla, nombre (32 bytes), ancho, alto (u32) y píxeles XRGB de 32 bits. */
#define _GNU_SOURCE
#include <drm_fourcc.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/kd.h>
#include <linux/vt.h>
#include <poll.h>
#include <signal.h>
#include <pwd.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/resource.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <time.h>
#include <unistd.h>
#include <xf86drm.h>
#include <xf86drmMode.h>

#define MAGIA "BCTELON1"
#define DIR_ "/run/bc-telon"
#define IMAGEN DIR_ "/imagen"
#define QUEDA DIR_ "/queda"        /* con él, Plymouth no sale al apagar */
#define VT_ 13                      /* terminal propio: fuera de los que se abren con Ctrl+Alt+F */
#define TOPE (400u << 20)          /* lo más que puede ocupar una imagen */
enum { NADA, ESPERA, SUJETA, SUELTA }; /* esperando a que la dejen, con ella, y ya devuelta */

struct salida {
	uint32_t crtc, visto, copia;   /* visto: lo último que se vio en ella; copia: lo mismo, pero nuestro */
	uint32_t con[8]; int ncon;
	char nombre[32];
	uint32_t w, h;
	drmModeModeInfo modo;
	uint32_t x, y;
};
struct tarjeta { int fd; bool manda; struct salida s[8]; int n; } T[4];
static int nt, estado = NADA;
static bool con_imagen, detalle, queda;
static int64_t desde;
static int tty = -1, volver;        /* nuestro terminal, y el que había */
static char otro[16];              /* el que había: su archivo. Se abre cada vez: al cerrarse la sesión, el que hubiera abierto se cuelga */
static uid_t dueno;                /* quien pidió sujetarla */

static int64_t ms(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return (int64_t)t.tv_sec * 1000 + t.tv_nsec / 1000000; }

/* El terminal es «de proceso»: se deja cambiar a otro (sin esto, el núcleo ignora los cambios desde uno en modo gráfico) */
static void modo(int m) {
	const int f = *otro ? open(otro, O_RDWR | O_NOCTTY | O_CLOEXEC) : -1;
	if (f >= 0) { ioctl(f, KDSETMODE, m); close(f); }
}
static void deja(int s) {
	(void)s; const int e = errno;
	/* En «texto», al llegar a él la consola se pone por la fuerza: se deja en modo gráfico, como lo va a querer el compositor */
	modo(KD_GRAPHICS);
	ioctl(tty, VT_RELDISP, 1); errno = e;
}
static void entra(int s) { (void)s; const int e = errno; ioctl(tty, VT_RELDISP, VT_ACKACQ); errno = e; }
static int activo(void) { struct vt_stat v; return tty >= 0 && !ioctl(tty, VT_GETSTATE, &v) ? v.v_active : 0; }
static bool cambia(int a) {
	if (ioctl(tty, VT_ACTIVATE, a)) return false;
	for (int i = 0; i < 1500 && activo() != a; i++) usleep(1000);
	return activo() == a;
}

static void aparta(void) {
	char p[16]; snprintf(p, sizeof p, "/dev/tty%d", VT_);
	const struct vt_mode m = { .mode = VT_PROCESS, .relsig = SIGUSR1, .acqsig = SIGUSR2 };
	if (tty < 0 && (tty = open(p, O_RDWR | O_NOCTTY | O_CLOEXEC)) < 0) return;
	volver = activo();
	if (volver == VT_) return;
	snprintf(otro, sizeof otro, "/dev/tty%d", volver);
	ioctl(tty, KDSKBMODE, K_OFF); ioctl(tty, KDSETMODE, KD_GRAPHICS); ioctl(tty, VT_SETMODE, &m);
	if (!cambia(VT_)) puts("no se ha podido cambiar de terminal");
}

static void devuelve(void) {
	const struct vt_mode m = { .mode = VT_AUTO };
	if (tty < 0) return;
	if (activo() == VT_ && volver && volver != VT_) cambia(volver);
	if (activo() != VT_) { ioctl(tty, VT_SETMODE, &m); ioctl(tty, KDSETMODE, KD_TEXT); ioctl(tty, KDSKBMODE, K_UNICODE); }
	close(tty); tty = -1;
}

static void cierra_gems(int fd, const drmModeFB2 *f) {
	for (int i = 0; i < 4; i++) {
		bool ya = !f->handles[i];
		for (int j = 0; j < i; j++) ya |= f->handles[j] == f->handles[i];
		if (!ya) drmCloseBufferHandle(fd, f->handles[i]);
	}
}

/* Un marco propio con el mismo contenido: si el compositor se lleva el suyo, este sigue ahí */
static uint32_t duplica(int fd, uint32_t id) {
	drmModeFB2 *f = drmModeGetFB2(fd, id);
	uint32_t out = 0;
	if (!f) return 0;
	if (f->handles[0]) {
		uint64_t m[4] = { 0 };
		for (int i = 0; i < 4; i++) if (f->handles[i]) m[i] = f->modifier;
		const bool con = f->flags & DRM_MODE_FB_MODIFIERS;
		if (drmModeAddFB2WithModifiers(fd, f->width, f->height, f->pixel_format, f->handles, f->pitches, f->offsets, con ? m : NULL, &out, con ? DRM_MODE_FB_MODIFIERS : 0)) out = 0;
		cierra_gems(fd, f);
	}
	drmModeFreeFB2(f);
	return out;
}

static void mira(struct tarjeta *t) {
	for (int i = 0; i < t->n; i++) {
		struct salida *s = &t->s[i];
		drmModeCrtc *c = drmModeGetCrtc(t->fd, s->crtc);
		if (!c) continue;
		if (c->mode_valid && c->buffer_id && c->buffer_id != s->visto) {
			const uint32_t n = duplica(t->fd, c->buffer_id);
			if (s->copia) drmModeRmFB(t->fd, s->copia);
			s->copia = n; s->visto = c->buffer_id; s->modo = c->mode; s->x = c->x; s->y = c->y; s->w = c->mode.hdisplay; s->h = c->mode.vdisplay;
		}
		drmModeFreeCrtc(c);
	}
}

/* consola: no la ha cogido nadie, así que vuelve el texto */
static void cierra(bool consola) {
	devuelve();
	if (consola) modo(KD_TEXT);
	*otro = 0;
	for (int i = 0; i < nt; i++) close(T[i].fd);
	nt = 0; estado = NADA;
}

static void abre(void) {
	cierra(false);
	for (int k = 0; k < 8 && nt < 4; k++) {
		char p[32]; snprintf(p, sizeof p, "/dev/dri/card%d", k);
		struct tarjeta *t = &T[nt];
		memset(t, 0, sizeof *t);
		if ((t->fd = open(p, O_RDWR | O_CLOEXEC)) < 0) continue;
		drmSetClientCap(t->fd, DRM_CLIENT_CAP_UNIVERSAL_PLANES, 1);
		drmModeRes *r = drmModeGetResources(t->fd);
		for (int i = 0; r && i < r->count_crtcs && t->n < 8; i++) {
			drmModeCrtc *c = drmModeGetCrtc(t->fd, r->crtcs[i]);
			if (c && c->mode_valid && c->buffer_id) t->s[t->n++].crtc = c->crtc_id;
			drmModeFreeCrtc(c);
		}
		for (int i = 0; r && i < r->count_connectors; i++) {
			drmModeConnector *c = drmModeGetConnectorCurrent(t->fd, r->connectors[i]);
			drmModeEncoder *e = c && c->encoder_id ? drmModeGetEncoder(t->fd, c->encoder_id) : NULL;
			for (int j = 0; e && j < t->n; j++) {
				struct salida *s = &t->s[j];
				if (s->crtc != e->crtc_id || s->ncon == 8) continue;
				if (!s->ncon) snprintf(s->nombre, sizeof s->nombre, "%s-%u", drmModeGetConnectorTypeName(c->connector_type) ?: "Unknown", c->connector_type_id);
				s->con[s->ncon++] = c->connector_id;
			}
			drmModeFreeEncoder(e); drmModeFreeConnector(c);
		}
		drmModeFreeResources(r);
		if (!t->n) { close(t->fd); continue; }
		t->manda = drmIsMaster(t->fd);
		nt++; mira(t);
	}
}

/* Memoria propia para una pantalla: 0 si no se ha podido */
static uint32_t lienzo(int fd, uint32_t w, uint32_t h, uint8_t **p, struct drm_mode_create_dumb *d) {
	*d = (struct drm_mode_create_dumb){ .width = w, .height = h, .bpp = 32 };
	uint32_t fb = 0;
	if (drmIoctl(fd, DRM_IOCTL_MODE_CREATE_DUMB, d)) return 0;
	struct drm_mode_map_dumb md = { .handle = d->handle };
	const uint32_t hs[4] = { d->handle }, ps[4] = { d->pitch }, os[4] = { 0 };
	if (drmIoctl(fd, DRM_IOCTL_MODE_MAP_DUMB, &md) || (*p = mmap(NULL, d->size, PROT_WRITE, MAP_SHARED, fd, md.offset)) == MAP_FAILED) *p = NULL;
	else if (drmModeAddFB2(fd, w, h, DRM_FORMAT_XRGB8888, hs, ps, os, &fb, 0)) { munmap(*p, d->size); *p = NULL; fb = 0; }
	drmCloseBufferHandle(fd, d->handle);
	return fb;
}

/* Copia de lo que se ve. Solo con marcos sencillos (los del login y el arranque, que dibujan sin gráfica). Lo que hay en pantalla
 * pasa a ser esa copia: Plymouth, al despedirse, pinta la suya de negro */
static void guarda(void) {
	uint32_t n = 0; const uint32_t cero = 0;
	int o = open(IMAGEN ".nueva", O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0644);
	if (o < 0) return;
	bool ok = write(o, MAGIA, 8) == 8 && write(o, &cero, 4) == 4;
	for (int i = 0; i < nt; i++) for (int j = 0; ok && j < T[i].n; j++) {
		struct salida *s = &T[i].s[j];
		drmModeFB2 *f = s->copia ? drmModeGetFB2(T[i].fd, s->copia) : NULL;
		if (!f) continue;
		struct drm_mode_map_dumb md = { .handle = f->handles[0] };
		const bool facil = (f->pixel_format == DRM_FORMAT_XRGB8888 || f->pixel_format == DRM_FORMAT_ARGB8888) && f->handles[0]
			&& (!(f->flags & DRM_MODE_FB_MODIFIERS) || f->modifier == DRM_FORMAT_MOD_LINEAR) && s->x + s->w <= f->width && s->y + s->h <= f->height;
		const size_t tam = (size_t)f->pitches[0] * f->height + f->offsets[0];
		if (facil && !drmIoctl(T[i].fd, DRM_IOCTL_MODE_MAP_DUMB, &md)) {
			uint8_t *p = mmap(NULL, tam, PROT_READ, MAP_SHARED, T[i].fd, md.offset);
			if (p != MAP_FAILED) {
				ok = write(o, s->nombre, 32) == 32 && write(o, &s->w, 4) == 4 && write(o, &s->h, 4) == 4;
				uint8_t *q = NULL, *fila = malloc(s->w * 4);       /* leer de la gráfica es lento: cada fila, una vez */
				struct drm_mode_create_dumb d;
				const uint32_t fb = lienzo(T[i].fd, s->w, s->h, &q, &d);
				for (uint32_t y = 0; (ok = ok && fila) && y < s->h; y++) {
					memcpy(fila, p + f->offsets[0] + (size_t)(y + s->y) * f->pitches[0] + s->x * 4, s->w * 4);
					if (q) memcpy(q + (size_t)y * d.pitch, fila, s->w * 4);
					ok = write(o, fila, s->w * 4) == (ssize_t)s->w * 4;
				}
				if (q) munmap(q, d.size);
				if (fb && ok && !drmModeSetCrtc(T[i].fd, s->crtc, fb, 0, 0, s->con, s->ncon, &s->modo)) { drmModeRmFB(T[i].fd, s->copia); s->copia = fb; s->x = s->y = 0; }
				else if (fb) drmModeRmFB(T[i].fd, fb);
				free(fila); munmap(p, tam); n++;
			}
		}
		cierra_gems(T[i].fd, f); drmModeFreeFB2(f);
	}
	ok = ok && n && pwrite(o, &n, 4, 8) == 4;
	close(o);
	if (ok && !rename(IMAGEN ".nueva", IMAGEN)) con_imagen = true; else unlink(IMAGEN ".nueva");
}

/* La imagen que manda el escritorio (con gráfica no se puede leer de la pantalla): se copia, sin fiarse del original */
static void recibe(int fd) {
	struct stat st; char b[65536]; ssize_t n = 0; off_t van = 0;
	if (fstat(fd, &st) || !S_ISREG(st.st_mode) || st.st_size < 12 || st.st_size > TOPE) return;
	int o = open(IMAGEN ".nueva", O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0644);
	if (o < 0) return;
	while (van < st.st_size && (n = pread(fd, b, sizeof b, van)) > 0 && write(o, b, n) == n) van += n;
	close(o);
	if (van == st.st_size && !rename(IMAGEN ".nueva", IMAGEN)) con_imagen = true; else unlink(IMAGEN ".nueva");
}

static void intenta(void) {
	bool todas = true;
	for (int i = 0; i < nt; i++) {
		struct tarjeta *t = &T[i];
		if (t->manda) continue;
		if (drmSetMaster(t->fd)) { mira(t); todas = false; continue; }
		t->manda = true;
		for (int j = 0; j < t->n; j++) {
			struct salida *s = &t->s[j];
			drmModeCrtc *c = drmModeGetCrtc(t->fd, s->crtc);
			const bool igual = c && c->mode_valid && c->buffer_id == s->visto;
			int r = 0;
			/* Siempre la nuestra: es la misma memoria (no se nota), y no se va cuando el compositor se lleve la suya */
			if (s->copia) r = drmModeSetCrtc(t->fd, s->crtc, s->copia, s->x, s->y, s->con, s->ncon, &s->modo);
			drmModeSetCursor(t->fd, s->crtc, 0, 0, 0);
			if (detalle) printf("%s: %s%s\n", s->nombre, !s->copia ? "sin copia" : igual ? "sigue puesta" : "vuelta a poner", r ? " (no se ha podido)" : "");
			drmModeFreeCrtc(c);
		}
	}
	if (todas) { estado = SUJETA; if (!con_imagen && !queda) guarda(); }
}

static bool relevada(void) {
	for (int i = 0; i < nt; i++) for (int j = 0; j < T[i].n; j++) {
		drmModeCrtc *c = drmModeGetCrtc(T[i].fd, T[i].s[j].crtc);
		const uint32_t b = c ? c->buffer_id : 0;
		drmModeFreeCrtc(c);
		if (b == T[i].s[j].visto || (b && b == T[i].s[j].copia)) return false;
	}
	return true;
}

/* Solo quien tiene la pantalla delante, quien la dejó sujeta, el login o root */
static uid_t quien;
static bool permitido(int c) {
	struct ucred u; socklen_t l = sizeof u; char b[256]; unsigned long activo = 0;
	if (getsockopt(c, SOL_SOCKET, SO_PEERCRED, &u, &l)) return false;
	quien = u.uid;
	if (u.uid == 0 || (estado != NADA && u.uid == dueno)) return true;
	const struct passwd *g = getpwnam("greeter");
	if (g && u.uid == g->pw_uid) return true;
	FILE *f = fopen("/run/systemd/seats/seat0", "re");
	while (f && fgets(b, sizeof b, f)) sscanf(b, "ACTIVE_UID=%lu", &activo);
	if (f) fclose(f);
	return activo && u.uid == activo;
}

static void atiende(int c) {
	char b[16] = "", cm[CMSG_SPACE(sizeof(int))]; int fd = -1;
	struct iovec io = { b, sizeof b - 1 };
	struct msghdr m = { .msg_iov = &io, .msg_iovlen = 1, .msg_control = cm, .msg_controllen = sizeof cm };
	const struct timeval espera = { 2, 0 };
	const char *r = "nada\n";
	setsockopt(c, SOL_SOCKET, SO_RCVTIMEO, &espera, sizeof espera);
	if (recvmsg(c, &m, MSG_CMSG_CLOEXEC) <= 0) return;
	const struct cmsghdr *h = CMSG_FIRSTHDR(&m);
	if (h && h->cmsg_level == SOL_SOCKET && h->cmsg_type == SCM_RIGHTS) memcpy(&fd, CMSG_DATA(h), sizeof fd);
	if (!permitido(c)) r = "no\n";
	else if (!strcmp(b, "sujeta") || !strcmp(b, "queda")) {
		con_imagen = false; unlink(IMAGEN); queda = b[0] == 'q';
		if (fd >= 0) recibe(fd);
		abre();
		if (nt) {
			estado = ESPERA; desde = ms(); dueno = quien; r = "bien\n";
			aparta();
			for (int i = 0; i < 400 && estado == ESPERA; i++) { intenta(); usleep(1000); }      /* ya en pausa, la suelta enseguida */
		}
		const int q = queda && nt ? open(QUEDA, O_WRONLY | O_CREAT | O_CLOEXEC, 0644) : -1;
		if (q >= 0) close(q); else unlink(QUEDA);
	} else if (!strcmp(b, "suelta")) {
		unlink(QUEDA);
		if (estado == ESPERA) intenta();
		if (estado == ESPERA || estado == SUJETA) {
			devuelve();
			for (int i = 0; i < nt; i++) if (T[i].manda) { drmDropMaster(T[i].fd); T[i].manda = false; }
			r = con_imagen ? IMAGEN "\n" : "bien\n"; estado = SUELTA; desde = ms();
		}
	}
	if (fd >= 0) close(fd);
	if (send(c, r, strlen(r), MSG_NOSIGNAL) < 0) perror("bc-telon");
	if (detalle) printf("%s → %s", b, r);
}

static int servicio(void) {
	const int s = 3;               /* el de systemd (bc-telon.socket) */
	if (!getenv("LISTEN_FDS")) { fputs("bc-telon: lo arranca bc-telon.socket\n", stderr); return 2; }
	mkdir(DIR_, 0755); setpriority(PRIO_PROCESS, 0, -15); setvbuf(stdout, NULL, _IOLBF, 0); detalle = true;
	signal(SIGUSR1, deja); signal(SIGUSR2, entra);
	for (int64_t libre = ms();;) {
		struct pollfd p = { s, POLLIN, 0 };
		if (poll(&p, 1, estado == ESPERA ? 1 : estado == NADA ? 1000 : 50) > 0) {
			const int c = accept4(s, NULL, NULL, SOCK_CLOEXEC);
			if (c >= 0) { atiende(c); close(c); }
			libre = ms();
		}
		if (estado == ESPERA) intenta();
		if ((estado == ESPERA || (estado == SUJETA && !queda)) && ms() - desde > (queda ? 120000 : 25000)) {
			unlink(QUEDA); puts("nadie la ha pedido: se suelta"); cierra(true); unlink(IMAGEN); }
		if (estado == SUELTA) {
			if (relevada()) cierra(false);
			else if (ms() - desde > 15000) cierra(!drmSetMaster(T[0].fd));
		}
		if (estado == NADA && ms() - libre > 20000) { unlink(IMAGEN); return 0; }
	}
}

int main(int n, char **a) {
	if (n < 2) return servicio();
	struct sockaddr_un d = { .sun_family = AF_UNIX };
	snprintf(d.sun_path, sizeof d.sun_path, "%s", getenv("BC_TELON_SOCKET") ?: "/run/bc-telon.sock");
	const int c = socket(AF_UNIX, SOCK_SEQPACKET | SOCK_CLOEXEC, 0), fd = n > 2 && *a[2] ? open(a[2], O_RDONLY | O_CLOEXEC) : -1;
	const struct timeval espera = { 3, 0 };
	char b[128], cm[CMSG_SPACE(sizeof(int))] = "";
	struct iovec io = { a[1], strlen(a[1]) };
	struct msghdr m = { .msg_iov = &io, .msg_iovlen = 1 };
	if (fd >= 0) {
		m.msg_control = cm; m.msg_controllen = sizeof cm;
		struct cmsghdr *h = CMSG_FIRSTHDR(&m);
		h->cmsg_level = SOL_SOCKET; h->cmsg_type = SCM_RIGHTS; h->cmsg_len = CMSG_LEN(sizeof fd); memcpy(CMSG_DATA(h), &fd, sizeof fd);
	}
	setsockopt(c, SOL_SOCKET, SO_RCVTIMEO, &espera, sizeof espera);
	if (c < 0 || connect(c, (struct sockaddr *)&d, sizeof d) || sendmsg(c, &m, MSG_NOSIGNAL) < 0) return 1;
	const ssize_t l = recv(c, b, sizeof b - 1, 0);
	if (l <= 0) return 1;
	b[l] = 0;
	if (strcmp(b, "nada\n") && strcmp(b, "no\n")) { fputs(b, stdout); return 0; }
	return 1;
}
