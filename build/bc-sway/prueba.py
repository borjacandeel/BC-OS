#!/usr/bin/env python3
"""prueba.py <sway de BC> — abre una app cualquiera (foot, que no dibuja marco) en una pantalla que no existe y mira que lleve
semáforo, las cuatro esquinas redondas y sombra, que sus botones respondan y que aguante un rato de ventanas que van y vienen."""
import ctypes, json, mmap, os, random, shutil, socket, struct, subprocess, sys, tempfile, time

SWAY = sys.argv[1]
d = tempfile.mkdtemp(prefix="bc-sway-")
env = dict(os.environ, XDG_RUNTIME_DIR=d, WLR_BACKENDS="headless", WLR_LIBINPUT_NO_DEVICES="1", WLR_RENDERER="pixman", LANG="C.UTF-8", BC_TELON=d + "/telon")
for v in ("WAYLAND_DISPLAY", "SWAYSOCK", "DISPLAY"): env.pop(v, None)
# En el paquete, la sombra está junto al ejecutable y no aún en /opt: sin ella no hay sombra ni filo que agarrar por fuera
if os.path.exists(f := os.path.dirname(os.path.dirname(SWAY)) + "/share/sombra.png"): env.setdefault("BC_SHADOW", f)
# Lo que deja en pantalla el inicio de sesión (la mitad de grande: se estira). La segunda, a medias: no pasa nada
open(d + "/telon", "wb").write(b"BCTELON1" + struct.pack("<I32sII", 2, b"HEADLESS-1", 640, 400) + bytes([40, 200, 40, 0]) * 64000 + bytes([40, 40, 200, 0]) * 192000
                               + struct.pack("<32sII", b"OTRA", 640, 400) + b"abc")
cfg = d + "/cfg"
open(cfg, "w").write("xwayland disable\noutput HEADLESS-1 resolution 1280x800\ndefault_border normal\ntitlebar_padding 8 6\nfloating_modifier Mod4\n"
                     'for_window [app_id=".*"] floating enable\n'
                     "bindsym --release Mod4+a exec bc-cmd a\nbindsym --release Mod4+Shift+z exec bc-cmd z shift\nbindsym --release Mod4+s exec bc-cmd s\n")
log = open(d + "/log", "w")
srv = subprocess.Popen([SWAY, "-c", cfg], env=env, stdout=log, stderr=log)
apps = []
fallos = []

def fin(code):
    for a in apps: a.kill()
    srv.terminate()
    try: srv.wait(5)
    except subprocess.TimeoutExpired: srv.kill()
    if code: print(open(d + "/log").read()[-int(os.environ.get("REGISTRO", "3000")):])
    shutil.rmtree(d, ignore_errors=True)
    sys.exit(code)

def espera(que, seg=20):
    t = time.time()
    while time.time() - t < seg:
        r = que()
        if r: return r
        if srv.poll() is not None: print("FALLO: el compositor se ha cerrado con", srv.returncode); fin(1)
        time.sleep(0.1)
    return None

def msg(*a):
    r = subprocess.run(["swaymsg", "-r", *a], env=env, capture_output=True, text=True, timeout=30)
    try: return json.loads(r.stdout)
    except ValueError: return None
def manda(orden):
    r = msg(orden)
    return bool(r) and all(x.get("success") for x in r)
def ventanas():
    out = []
    def f(n):
        if n.get("app_id"): out.append(n)
        for c in n.get("nodes", []) + n.get("floating_nodes", []): f(c)
    f(msg("-t", "get_tree") or {})
    return out
def abre(): apps.append(subprocess.Popen(["foot", "-o", "colors-dark.background=203040", "sleep", "600"], env=env, stdout=log, stderr=log))
def foto(e=None):
    p = subprocess.run(["grim", "-t", "ppm", "-"], env=e or env, capture_output=True, timeout=60).stdout
    if not p: espera(lambda: False, 1); print("FALLO: no se puede fotografiar la pantalla"); fin(1)
    c, tam, _, px = p.split(b"\n", 3)
    w, h = map(int, tam.split())
    return lambda x, y: tuple(px[(y * w + x) * 3:(y * w + x) * 3 + 3]) if 0 <= x < w and 0 <= y < h else (0, 0, 0)
def comprueba(ok, que):
    print(("bien   " if ok else "FALLO  ") + que)
    if not ok: fallos.append(que)
def clic(x, y):
    for o in (f"cursor set {x} {y}", "cursor press button1", "cursor release button1"): manda("seat - " + o)

class Wayland:
    """Lo mínimo de Wayland: conecta y se queda con los globales que se le piden (ids 4, 5…)."""
    def __init__(self, *globales, e=None):
        e = e or env; self.s = socket.socket(socket.AF_UNIX); self.s.connect(e["XDG_RUNTIME_DIR"] + "/" + e["WAYLAND_DISPLAY"]); self.s.settimeout(10)
        self.b, self.n, g = b"", 2, {}
        self.pide(1, 1, struct.pack("<I", 2)); self.pide(1, 0, struct.pack("<I", 3))      # registro y vuelta
        while True:
            o, op, c = self.lee()
            if o == 3: break
            if o == 2 and op == 0:
                k = struct.unpack_from("<I", c, 4)[0]; g[c[8:8 + k - 1].decode()] = struct.unpack_from("<I", c)[0]
        for i, (que, v) in enumerate(globales):
            self.pide(2, 0, struct.pack("<I", g[que]) + self.texto(que) + struct.pack("<II", v, 4 + i))
    def texto(self, t):
        t = t.encode() + b"\0"
        return struct.pack("<I", len(t)) + t + b"\0" * (-len(t) % 4)
    def pide(self, o, op, c=b"", f=None):
        self.s.sendmsg([struct.pack("<II", o, (8 + len(c)) << 16 | op) + c], [(socket.SOL_SOCKET, socket.SCM_RIGHTS, struct.pack("i", f))] if f is not None else [])
    def lee(self):
        while len(self.b) < 8 or len(self.b) < struct.unpack_from("<I", self.b, 4)[0] >> 16:
            x = self.s.recv(65536)
            if not x: raise OSError("el compositor ha cortado")
            self.b += x
        o, m = struct.unpack_from("<II", self.b); c = self.b[8:m >> 16]; self.b = self.b[m >> 16:]
        if o == 1 and m & 0xffff == 0: raise OSError("error de protocolo: " + repr(c))
        return o, m & 0xffff, c

class Panel(Wayland):
    """Una superficie como los menús de BC: encima de todo y con el teclado para ella."""
    def __init__(self, nombre, zona=0, capa=3):
        super().__init__(("wl_compositor", 4), ("wl_shm", 1), ("zwlr_layer_shell_v1", 4))
        self.pide(4, 0, struct.pack("<I", 7))                                                        # 7: superficie
        self.pide(6, 0, struct.pack("<IIII", 8, 7, 0, capa) + self.texto(nombre))                    # 8: capa (3: encima de todo; 0: el fondo)
        self.pide(8, 0, struct.pack("<II", 60, 40)); self.pide(8, 4, struct.pack("<I", 0 if zona else 1))
        if zona: self.pide(8, 1, struct.pack("<I", 1)); self.pide(8, 2, struct.pack("<i", zona))      # pegada arriba y con su sitio reservado
        self.pide(7, 6)
        while True:
            o, op, c = self.lee()
            if o == 8 and op == 0: break
        f = os.memfd_create("bc"); os.write(f, (b"\0" * 4 if capa else b"\xc0\xa0\x60\xff") * 2400)
        self.pide(8, 6, c[:4]); self.pide(5, 0, struct.pack("<Ii", 9, 9600), f)
        self.pide(9, 0, struct.pack("<IiiiiI", 10, 0, 60, 40, 240, 1)); self.pide(7, 1, struct.pack("<Iii", 10, 0, 0)); self.pide(7, 6)
class Lenta(Wayland):
    """Una ventana que sale pequeña y tarda en tomar la medida que le pide el compositor."""
    def __init__(self, e):
        super().__init__(("wl_compositor", 4), ("wl_shm", 1), ("xdg_wm_base", 1), e=e); self.serie = None
        self.pide(4, 0, struct.pack("<I", 7)); self.pide(6, 2, struct.pack("<II", 8, 7)); self.pide(8, 1, struct.pack("<I", 9))   # 7: superficie, 8 y 9: ventana
        self.pide(9, 3, self.texto("lenta")); self.pide(7, 6); self.pinta(60, 40, 10)
    def pinta(self, w, h, n):
        self.serie = None if n == 10 else self.serie
        try:
            while True:
                o, op, c = self.lee()
                if o == 8 and op == 0:
                    self.serie = c[:4]
                    if n == 10: break
                    self.s.settimeout(0.3)
        except TimeoutError: pass
        f = os.memfd_create("bc"); os.write(f, b"\x40\x30\x20\xff" * w * h)
        self.pide(8, 4, self.serie); self.pide(5, 0, struct.pack("<Ii", n, w * h * 4), f)
        self.pide(n, 0, struct.pack("<IiiiiI", n + 1, 0, w, h, w * 4, 1)); self.pide(7, 1, struct.pack("<Iii", n + 1, 0, 0)); self.pide(7, 6)
class Gtk3(Wayland):
    """Una ventana de GTK 3, que dice por el protocolo de KDE quién le pone el marco: 1, ella (o nadie); 2, el compositor."""
    def __init__(self, modo):
        super().__init__(("wl_compositor", 4), ("wl_shm", 1), ("xdg_wm_base", 1), ("org_kde_kwin_server_decoration_manager", 1))
        self.pide(4, 0, struct.pack("<I", 8)); self.pide(7, 0, struct.pack("<II", 9, 8)); self.pide(9, 1, struct.pack("<I", modo))        # 8: superficie, 9: marco
        self.pide(6, 2, struct.pack("<II", 10, 8)); self.pide(10, 1, struct.pack("<I", 11)); self.pide(11, 3, self.texto("gtk3-%d" % modo)); self.pide(8, 6)
        while True:
            o, op, c = self.lee()
            if o == 10 and op == 0: break
        f = os.memfd_create("bc"); os.write(f, b"\x40\x30\x20\xff" * 120000); self.pide(10, 4, c[:4]); self.pide(5, 0, struct.pack("<Ii", 12, 480000), f)
        self.pide(12, 0, struct.pack("<IiiiiI", 13, 0, 400, 300, 1600, 1)); self.pide(8, 1, struct.pack("<Iii", 13, 0, 0)); self.pide(8, 6)
class Raton(Wayland):
    """Un ratón: las órdenes «cursor» de sway no sirven para arrastrar, no generan movimiento."""
    def __init__(self):
        super().__init__(("zwlr_virtual_pointer_manager_v1", 1)); self.pide(4, 0, struct.pack("<II", 0, 5))
    def va(self, x, y): self.pide(5, 1, struct.pack("<IIIII", 0, x, y, 1280, 800)); self.pide(5, 4); time.sleep(0.05)
    def boton(self, abajo): self.pide(5, 2, struct.pack("<III", 0, 0x110, abajo)); self.pide(5, 4); time.sleep(0.05)
    def arrastra(self, x, y, dx, dy):
        self.va(x - 1, y); self.va(x, y); self.boton(1)
        for i in range(1, 6): self.va(x + dx * i // 5, y + dy * i // 5)
        self.boton(0); time.sleep(0.8); return ventanas()[0]["rect"]

class Teclado(Wayland):
    """Un teclado estadounidense de verdad, con sus modificadores."""
    def __init__(self):
        super().__init__(("wl_seat", 1), ("zwp_virtual_keyboard_manager_v1", 1)); self.pide(5, 0, struct.pack("<II", 4, 6))
        x = ctypes.CDLL("libxkbcommon.so.0"); x.xkb_context_new.restype = x.xkb_keymap_new_from_names.restype = ctypes.c_void_p; x.xkb_keymap_get_as_string.restype = ctypes.c_char_p
        x.xkb_keymap_new_from_names.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_int]; x.xkb_keymap_get_as_string.argtypes = [ctypes.c_void_p, ctypes.c_int]
        t = x.xkb_keymap_get_as_string(x.xkb_keymap_new_from_names(x.xkb_context_new(0), None, 0), 1) + b"\0"
        f = os.memfd_create("teclas"); os.write(f, t); self.pide(6, 0, struct.pack("<II", 1, len(t)), f); self.mods = 0
    def tecla(self, k, abajo, mod=0):
        self.pide(6, 1, struct.pack("<III", 0, k, abajo))
        if mod: self.mods = self.mods | mod if abajo else self.mods & ~mod; self.pide(6, 2, struct.pack("<IIII", self.mods, 0, 0, 0))
        time.sleep(0.05)

sock = espera(lambda: next((d + "/" + f for f in os.listdir(d) if f.startswith("sway-ipc")), None))
if not sock: print("FALLO: el compositor no arranca"); fin(1)
env["SWAYSOCK"] = sock
espera(lambda: any(f.startswith("wayland-") for f in os.listdir(d)))
env["WAYLAND_DISPLAY"] = next(f for f in os.listdir(d) if f.startswith("wayland-") and not f.endswith(".lock"))

# Al entrar en la sesión, sin ninguna ventana todavía, sigue la imagen que había hasta que está el fondo de pantalla; entonces se funde con él
time.sleep(1); p = foto(); antes = p(640, 400)
comprueba(p(640, 100) == (40, 200, 40) and antes == (200, 40, 40), f"empieza por la imagen que había en pantalla ({p(640, 100)}, {antes})")
fondo = Panel("fondo", capa=0); tonos = []; t = time.time()
while time.time() - t < 1.5: tonos.append(foto()(640, 400))
comprueba(tonos[-1] == (96, 160, 192), f"y se va cuando hay fondo ({tonos[-1]})")
comprueba(any(100 < x[0] < 196 and 44 < x[1] < 156 for x in tonos), f"fundiéndose con él ({len(set(tonos))} tonos)")
abre()
v = espera(ventanas)
if not v: print("FALLO: la app no se ha abierto"); fin(1)
v = v[0]
manda(f'[con_id={v["id"]}] resize set 700 400, move absolute position 200 150')
time.sleep(1.5)
v = ventanas()[0]
r, barra = v["rect"], v["deco_rect"]["height"]
x0, y0, x1, y1 = r["x"], r["y"] - barra, r["x"] + r["width"] - 1, r["y"] + r["height"] - 1
p = foto()
rojo = [(x, y) for y in range(y0, y0 + barra) for x in range(x0, x0 + 40) if p(x, y)[0] > 200 and p(x, y)[1] < 130 and p(x, y)[2] < 130]
verde = [1 for y in range(y0, y0 + barra) for x in range(x0 + 40, x0 + 90) if p(x, y)[1] > 150 and p(x, y)[0] < 100]
comprueba(barra >= 24, f"barra de título ({barra} px)")
comprueba(len(rojo) > 60 and len(verde) > 60, "semáforo")
arriba, dentro = p(x0 + 200, y0 + 4), p(x0 + 300, y0 + 250)
lejos = lambda a, b: max(abs(i - j) for i, j in zip(a, b))
comprueba(all(lejos(p(x, y), c) > 12 for x, y, c in ((x0 + 1, y0 + 1, arriba), (x1 - 1, y0 + 1, arriba), (x0 + 1, y1 - 1, dentro), (x1 - 1, y1 - 1, dentro))), "las cuatro esquinas, redondas")
comprueba(lejos(p(x0 + 8, y1 - 8), dentro) < 12, "y sin comerse el contenido")
comprueba("sin la imagen de la sombra" not in open(d + "/log").read(), "con su sombra")
# Una terminal crece por letras enteras: si el tamaño pedido no le cuadra, la ventana se ajusta a ella y no deja hueco
for lado in ("width", "height"): manda(f'[con_id={v["id"]}] resize grow {lado} 5 px')
time.sleep(1.5)
v = ventanas()[0]
r = v["rect"]
p = foto()
comprueba(all(lejos(p(x, y), dentro) < 12 for x, y in ((r["x"] + 300, r["y"] + 1), (r["x"] + 1, r["y"] + 100), (r["x"] + r["width"] - 2, r["y"] + 100), (r["x"] + 300, r["y"] + r["height"] - 2))),
          "sin hueco entre la ventana y su contenido")
rojo = [(x, y) for y in range(r["y"] - barra, r["y"]) for x in range(r["x"], r["x"] + 40) if p(x, y)[0] > 200 and p(x, y)[1] < 130 and p(x, y)[2] < 130]
# El filo se agarra por fuera y también por dentro (3 px); más adentro es de la app
raton = Raton()
r = v["rect"]
n = raton.arrastra(r["x"] + r["width"] - 2, r["y"] + 120, 60, 0)
comprueba(abs(n["width"] - r["width"] - 60) < 12, f"el filo derecho, por dentro ({r['width']} → {n['width']})")
m = raton.arrastra(n["x"] + 200, n["y"] + n["height"] - 1, 0, 60)
comprueba(abs(m["height"] - n["height"] - 60) < 24, f"y el de abajo ({n['height']} → {m['height']})")
f = raton.arrastra(m["x"] - 2, m["y"] + 120, -60, 0)
comprueba(abs(f["width"] - m["width"] - 60) < 12, f"el izquierdo, por fuera ({m['width']} → {f['width']})")
m = f
q = raton.arrastra(m["x"] + m["width"] - 8, m["y"] + 120, 60, 0)
comprueba(q["width"] == m["width"], "más adentro es de la app")
# Al arrastrarla hacia arriba no se mete bajo la barra de menús (22 px)
b = Panel("barra", 22); n = ventanas()[0]["rect"]
g = raton.arrastra(n["x"] + 300, n["y"] - 14, 0, 16 - n["y"]); comprueba(g["y"] == 22 + barra, f"arrastrada arriba se queda bajo la barra de menús ({g['y'] - barra})")
b.s.close(); time.sleep(0.5)
manda(f'[con_id={v["id"]}] resize set {r["width"]} {r["height"] + barra}, move absolute position {r["x"]} {r["y"] - barra}'); time.sleep(1)
manda("seat - cursor set 5 5")
# Con un menú de BC abierto (tiene el teclado) la ventana sigue activa y con su semáforo en color
activa = lambda: ventanas()[0]["focused"] and lejos(foto()(*rojo[len(rojo) // 2]), p(*rojo[len(rojo) // 2])) < 12
menu = Panel("bc-popups"); time.sleep(1)
comprueba(rojo and activa(), "con un menú de BC abierto, la ventana sigue activa")
menu.s.close(); time.sleep(0.5)
comprueba(rojo and activa(), "y al cerrarlo")
# El puntero quieto en el verde ofrece el menú para organizar la ventana y, al apartarlo, lo retira. De paso o tras pulsarlo, no
def avisos(hace):
    o = socket.socket(socket.AF_UNIX); o.connect(env["SWAYSOCK"]); o.settimeout(0.3)
    q = b'["window"]'; o.sendall(b"i3-ipc" + struct.pack("<II", len(q), 2) + q); time.sleep(0.2); hace(); t = b""
    try:
        while True:
            b = o.recv(65536)
            if not b: break
            t += b
    except TimeoutError: pass
    o.close(); q = t.replace(b" ", b"").split(b'"change":"bc-')[1:]
    return [x.split(b'"')[0].decode() for x in q]
def pone(x, y, seg): manda(f"seat - cursor set {x} {y}"); time.sleep(seg)
if rojo:
    vx, vy = sum(a for a, _ in rojo) // len(rojo) + 46, sum(b for _, b in rojo) // len(rojo)
    comprueba(avisos(lambda: (pone(vx, vy, 1.1), pone(vx + 200, vy + 200, 0.2))) == ["tile-near", "tile-out"], "el verde ofrece su menú al parar el puntero en él")
    comprueba(avisos(lambda: (pone(vx, vy, 0.3), pone(vx + 200, vy + 200, 0.9))) == [], "y no si solo pasa por encima")
    comprueba(avisos(lambda: (clic(vx, vy), time.sleep(1.1), pone(vx + 200, vy + 200, 0.2))) == ["zoom"], "ni después de pulsarlo")
if rojo:
    cx, cy = sum(a for a, _ in rojo) // len(rojo), sum(b for _, b in rojo) // len(rojo)
    clic(cx, cy)
    comprueba(espera(lambda: not ventanas(), 6) is not None, "el rojo cierra la ventana")
# Una app que se dibuja su propio marco y su sombra (GTK; Firefox igual) también se agarra por el filo de dentro
GTK = """import gi; gi.require_version("Gtk", "3.0")
from gi.repository import Gtk
w = Gtk.Window(); w.connect("key-press-event", lambda w, e: print(e.hardware_keycode - 8, int(e.state) & 77, flush=True)); b = Gtk.HeaderBar(show_close_button=True, title="Prueba"); w.set_titlebar(b); w.add(Gtk.TextView()); w.set_default_size(600, 400); w.show_all(); Gtk.main()"""
if subprocess.run([sys.executable, "-c", GTK.split("\n")[0]], capture_output=True).returncode == 0:
    apps.append(subprocess.Popen([sys.executable, "-c", GTK], env=dict(env, GDK_BACKEND="wayland"), stdout=open(d + "/teclas", "w"), stderr=log))
    comprueba(espera(ventanas), "se abre una app de GTK")
    if ventanas():
        time.sleep(1.5); w = ventanas()[0]; r = w["rect"]; n = raton.arrastra(r["x"] + r["width"] - 2, r["y"] + 120, 60, 0)
        comprueba(w["border"] == "csd" and abs(n["width"] - r["width"] - 60) < 12, f"con marco propio, por dentro ({w['border']}, {r['width']} → {n['width']})")
        n = raton.arrastra(n["x"] + 200, n["y"] + 200, 60, 0); comprueba(n["width"] - r["width"] < 72, "y más adentro es de la app")
        # ⌘ como en macOS: la app recibe Ctrl+letra con la propia tecla, al pulsarla, y la ve suelta aunque ⌘ se suelte antes
        clic(n["x"] + 200, n["y"] + 200); t = Teclado(); A, Z, S, MAYUS, META = 30, 44, 31, 42, 125
        def pasan(*orden):
            open(d + "/teclas", "r+").truncate(0); [t.tecla(*o) for o in orden]; time.sleep(0.4); return pasan.lee()
        pasan.lee = lambda: [tuple(map(int, l.split())) for l in open(d + "/teclas").read().replace("\0", "").splitlines()]
        g = pasan((META, 1, 64), (A, 1)); comprueba((A, 4) in g and (A, 64) not in g, f"⌘A llega a la app como Ctrl+A, al pulsar ({g})")
        time.sleep(0.8); g = pasan(); comprueba((A, 4) in g and not [x for x in g if x != (A, 4)], f"y se repite si se mantiene ({len(g)})")
        g = pasan((META, 0, 64)); time.sleep(0.8); g = pasan((A, 0)); comprueba(not g, f"al soltar ⌘ antes que la letra, no la escribe ({g})")
        g = pasan((META, 1, 64), (MAYUS, 1, 1), (Z, 1), (Z, 0), (MAYUS, 0, 1), (META, 0, 64)); comprueba((Z, 5) in g, f"⇧⌘Z como Ctrl+Mayús+Z ({g})")
        g = pasan((META, 1, 64), (A, 1), (S, 1), (S, 0), (A, 0), (META, 0, 64), (S, 1), (S, 0)); comprueba([x for x in g if x[0] in (A, S)] == [(A, 4), (S, 4), (S, 0)], f"dos seguidas, y después la letra sola ({g})")
        pasan(); manda("bc_press -M ctrl -M shift -k s"); time.sleep(0.4); g = pasan.lee(); comprueba(g == [(S, 5)], f"los atajos de la barra de menús también ({g})")
        clic(5, 5); manda(f'[con_id={w["id"]}] kill'); espera(lambda: not ventanas(), 6)
    # Al cerrarse una ventana, la de debajo recibe el puntero (si no, se quedaba con la forma de antes hasta moverlo)
    def ventana(nombre, ancho, x):
        apps.append(subprocess.Popen([sys.executable, "-c", """import gi, sys; gi.require_version("Gtk", "3.0")
from gi.repository import Gtk
w = Gtk.Window(title=sys.argv[1]); w.set_default_size(int(sys.argv[2]), 300); w.add(Gtk.TextView()); w.show_all(); Gtk.main()""", nombre, str(ancho)],
            env=dict(env, GDK_BACKEND="wayland", WAYLAND_DEBUG="1"), stdout=open(d + "/" + nombre, "w"), stderr=subprocess.STDOUT))
        w = espera(lambda: [w for w in ventanas() if w.get("name") == nombre]); time.sleep(1); w = w[0]["id"] if w else 0
        manda(f"[con_id={w}] move absolute position {x} 150"); time.sleep(0.5); return w
    for que, x in (("dentro", 60), ("en su filo", 1)):
        ventana("abajo", 700, 100); w = ventana("arriba", 400, 250); raton.va(250 + x, 250); raton.va(250 + x, 251); time.sleep(0.4)
        entra = lambda: len([l for l in open(d + "/abajo", errors="replace") if "wl_pointer#" in l and ".enter(" in l])
        n = entra(); manda(f"[con_id={w}] kill"); espera(lambda: len(ventanas()) < 2, 5); time.sleep(0.4)
        comprueba(entra() == n + 1, f"al cerrarse una con el puntero {que}, la de debajo lo recibe")
        manda('[app_id=".*"] kill'); espera(lambda: not ventanas(), 6)
# Dos ventanas iguales no salen una justo encima de la otra
abre(); espera(lambda: len(ventanas()) == 1); abre(); espera(lambda: len(ventanas()) == 2); time.sleep(0.8); a, b = (w["rect"] for w in ventanas()[:2]) if len(ventanas()) == 2 else ({"x": 0, "y": 0},) * 2
comprueba((abs(b["x"] - a["x"]), abs(b["y"] - a["y"])) == (24, 24), f"la segunda ventana sale en cascada ({b['x'] - a['x']}, {b['y'] - a['y']})")
# Una de BC lleva dentro el aire de su sombra (32 px): cuenta su marco. Si este cabe entre la barra y el Dock, ahí se centra
manda('[app_id=".*"] kill'); espera(lambda: not ventanas(), 6)
barra = Panel("prueba-barra", 90); time.sleep(0.5)
apps.append(subprocess.Popen(["foot", "--app-id=bc-prueba", "-o", "colors-dark.background=203040", "--window-size-pixels=900x750", "sleep", "600"], env=env, stdout=log, stderr=log))
espera(lambda: ventanas()); time.sleep(0.8); r = (ventanas() or [{"rect": {}}])[0]["rect"]
comprueba(r and abs(r["y"] + r["height"] / 2 - (90 + 800) / 2) <= 1, f"una ventana de BC alta se centra en el sitio libre, no en la pantalla ({r})")
manda('[app_id=".*"] kill'); espera(lambda: not ventanas(), 6); barra.s.close()
# Que cambie el sitio libre (la barra o el Dock se van y vuelven, como al bloquear) no mueve ninguna ventana; solo baja la que quedaría debajo
abre(); espera(lambda: ventanas()); time.sleep(0.8); manda('[app_id=".*"] move absolute position 301 203'); time.sleep(0.3); antes = ventanas()[0]["rect"]
for i in range(3): barra = Panel("prueba-barra", 23 + i); time.sleep(0.3); barra.s.close(); time.sleep(0.3)
r = ventanas()[0]["rect"]; comprueba(r == antes, f"las ventanas no se mueven si la barra se va y vuelve ({antes['x']}, {antes['y']} → {r['x']}, {r['y']})")
manda('[app_id=".*"] move absolute position 301 5'); time.sleep(0.3); barra = Panel("prueba-barra", 90); time.sleep(0.5); r = ventanas()[0]["rect"]
comprueba(r["x"] == 301 and r["y"] >= 90, f"y la que quedaría debajo de la barra baja ({r['x']}, {r['y']})")
barra.s.close(); manda('[app_id=".*"] kill'); espera(lambda: not ventanas(), 6)
# El panel de Abrir y Guardar cuelga de la ventana que lo pide: centrado sobre ella, con el teclado, y por encima aunque se toque
# la de debajo o esté a pantalla completa (salía detrás y parecía que «Guardar» no hacía nada)
def panel(): apps.append(subprocess.Popen(["foot", "--app-id=bc-chooser", "-o", "colors-dark.background=a02020", "--window-size-pixels=500x300", "sleep", "600"], env=env, stdout=log, stderr=log))
def una(i): return next((w for w in ventanas() if w["app_id"] == i), None)
abre(); espera(ventanas); time.sleep(0.6); manda('[app_id="foot"] resize set 800 600, move absolute position 400 60'); time.sleep(0.6)
panel(); espera(lambda: una("bc-chooser")); time.sleep(0.8); g, a = una("bc-chooser"), una("foot")
if g and a:
    medio = lambda w: (w["rect"]["x"] + w["rect"]["width"] / 2, w["rect"]["y"] - w["deco_rect"]["height"] + (w["rect"]["height"] + w["deco_rect"]["height"]) / 2)
    (x, y), (u, v) = medio(g), medio(a)
    comprueba(abs(x - u) <= 1 and abs(y - v) <= 1 and g["focused"], f"el panel de Guardar sale centrado sobre su app y con el teclado ({x}, {y} · {u}, {v})")
    rojiza = lambda: (lambda q: q[0] > 130 and q[1] < 70)(foto()(int(x), int(y)))
    clic(a["rect"]["x"] + 20, a["rect"]["y"] + 500); time.sleep(0.5); comprueba(una("bc-chooser")["focused"] and rojiza(), "un clic en la app no lo deja debajo ni le quita el teclado")
    manda('[app_id="foot"] focus'); time.sleep(0.5); comprueba(una("bc-chooser")["focused"] and rojiza(), "ni traerla desde el Dock")
    manda('[app_id="bc-chooser"] kill'); espera(lambda: not una("bc-chooser"), 6); time.sleep(0.5); comprueba(una("foot")["focused"], "al cerrarse, el teclado vuelve a la app")
    manda('[app_id="foot"] fullscreen enable'); time.sleep(0.8); panel(); espera(lambda: una("bc-chooser")); time.sleep(0.8); g = una("bc-chooser"); x, y = medio(g)
    comprueba(g["focused"] and rojiza() and una("foot")["fullscreen_mode"] == 1, "con la app a pantalla completa sale encima, con el teclado, y ella sigue igual")
else: comprueba(False, "se abre el panel de Guardar")
manda('[app_id=".*"] kill'); espera(lambda: not ventanas(), 6)
# GTK 3 (se la reconoce por su biblioteca): la que pide marco lo lleva (LibreOffice salía sin semáforo ni esquinas); una pantalla de bienvenida, no
open(d + "/libgtk-3.so", "wb").write(b"\0" * 4096)
with open(d + "/libgtk-3.so", "rb") as f: gtk = mmap.mmap(f.fileno(), 4096, prot=mmap.PROT_READ)
for modo, marco in ((2, "normal"), (1, "csd")):
    g = Gtk3(modo); espera(lambda: (una("gtk3-%d" % modo) or {}).get("border") == marco, 5); w = una("gtk3-%d" % modo)
    comprueba(w and w["border"] == marco, f"una ventana de GTK 3 {'que pide marco lo lleva' if modo == 2 else 'que no quiere marco sale sin él'} ({w and w['border']})")
    g.s.close(); espera(lambda: not una("gtk3-%d" % modo), 5)
gtk.close()
# Un rato de ventanas que se abren, cambian, se esconden y se cierran a la vez
random.seed(int(os.environ.get("SEMILLA", "7")))
bien = True
for i in range(120):
    w = ventanas()
    if len(w) < 3 and random.random() < 0.4: random.choice([abre, abre, panel])(); time.sleep(0.15); continue
    if not w: time.sleep(0.1); continue
    q = "[con_id=%d] " % random.choice(w)["id"]
    o = random.choice(["bc_morph, resize set %d %d" % (random.randint(200, 1200), random.randint(150, 700)), "fullscreen toggle", "bc_fade out, move scratchpad",
                       "scratchpad show, bc_fade in", "focus", "move absolute position %d %d" % (random.randint(-50, 900), random.randint(0, 600)), "kill", "floating toggle"])
    msg(q + o); msg("workspace " + random.choice("12")) if random.random() < 0.15 else None
    if srv.poll() is not None: bien = False; break
    time.sleep(random.choice([0, 0.02, 0.1]))
comprueba(bien and srv.poll() is None, "sigue en pie tras 120 órdenes al azar")
# El inicio de sesión: bajo la imagen, la ventana puede tardar en estar entera. No se levanta hasta entonces: ni un bajón de luz
os.mkdir(d + "/2", 0o700); e = dict(env, XDG_RUNTIME_DIR=d + "/2"); e.pop("WAYLAND_DISPLAY")
open(d + "/cfg2", "w").write("xwayland disable\noutput HEADLESS-1 resolution 1280x800\n" + open(os.environ.get("ENTRADA", os.path.dirname(os.path.realpath(__file__)) + "/../overlay/etc/bc/sway/entrada")).read().split("\nexec ")[0]
                             + "\n")
otro = subprocess.Popen([SWAY, "-c", d + "/cfg2"], env=e, stdout=log, stderr=log); apps.append(otro)
espera(lambda: os.path.exists(d + "/2/wayland-1")); e["WAYLAND_DISPLAY"] = "wayland-1"; time.sleep(1); v = Lenta(e); luz = []; t = time.time()
while time.time() - t < 1: luz.append(sum(foto(e)(100, 100)))
v.pinta(1280, 800, 12); t = time.time()
while time.time() - t < 4 and luz[-1] != 144: luz.append(sum(foto(e)(100, 100)))
comprueba(luz[0] == 280 and luz[-1] == 144 and min(luz) >= 143, f"la ventana del login sale de la imagen sin pasar por negro, aunque tarde (de {luz[0]} a {luz[-1]}, mínimo {min(luz)})")
fin(1 if fallos else 0)
