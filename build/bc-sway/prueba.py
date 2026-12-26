#!/usr/bin/env python3
"""prueba.py <sway de BC> — abre una app cualquiera (foot, que no dibuja marco) en una pantalla que no existe y mira que lleve
semáforo, las cuatro esquinas redondas y sombra, que sus botones respondan y que aguante un rato de ventanas que van y vienen."""
import json, os, random, shutil, socket, struct, subprocess, sys, tempfile, time

SWAY = sys.argv[1]
d = tempfile.mkdtemp(prefix="bc-sway-")
env = dict(os.environ, XDG_RUNTIME_DIR=d, WLR_BACKENDS="headless", WLR_LIBINPUT_NO_DEVICES="1", WLR_RENDERER="pixman", LANG="C.UTF-8")
for v in ("WAYLAND_DISPLAY", "SWAYSOCK", "DISPLAY"): env.pop(v, None)
cfg = d + "/cfg"
open(cfg, "w").write("xwayland disable\noutput HEADLESS-1 resolution 1280x800\ndefault_border normal\ntitlebar_padding 8 6\nfloating_modifier Mod4\n"
                     'for_window [app_id=".*"] floating enable\n')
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
def foto():
    p = subprocess.run(["grim", "-t", "ppm", "-"], env=env, capture_output=True, timeout=60).stdout
    c, tam, _, px = p.split(b"\n", 3)
    w, h = map(int, tam.split())
    return lambda x, y: tuple(px[(y * w + x) * 3:(y * w + x) * 3 + 3]) if 0 <= x < w and 0 <= y < h else (0, 0, 0)
def comprueba(ok, que):
    print(("bien   " if ok else "FALLO  ") + que)
    if not ok: fallos.append(que)
def clic(x, y):
    for o in (f"cursor set {x} {y}", "cursor press button1", "cursor release button1"): manda("seat - " + o)

class Panel:
    """Lo mínimo de Wayland para poner una superficie como los menús de BC: encima de todo y con el teclado para ella."""
    def __init__(self, nombre):
        self.s = socket.socket(socket.AF_UNIX); self.s.connect(d + "/" + env["WAYLAND_DISPLAY"]); self.s.settimeout(10)
        self.b, self.n, g = b"", 2, {}
        self.pide(1, 1, struct.pack("<I", 2)); self.pide(1, 0, struct.pack("<I", 3))      # registro y vuelta
        while True:
            o, op, c = self.lee()
            if o == 3: break
            if o == 2 and op == 0:
                k = struct.unpack_from("<I", c, 4)[0]; g[c[8:8 + k - 1].decode()] = struct.unpack_from("<I", c)[0]
        for i, (que, v) in enumerate((("wl_compositor", 4), ("wl_shm", 1), ("zwlr_layer_shell_v1", 4))):
            self.pide(2, 0, struct.pack("<I", g[que]) + self.texto(que) + struct.pack("<II", v, 4 + i))
        self.pide(4, 0, struct.pack("<I", 7))                                                        # 7: superficie
        self.pide(6, 0, struct.pack("<IIII", 8, 7, 0, 3) + self.texto(nombre))                       # 8: capa, encima de todo
        self.pide(8, 0, struct.pack("<II", 60, 40)); self.pide(8, 4, struct.pack("<I", 1)); self.pide(7, 6)
        while True:
            o, op, c = self.lee()
            if o == 8 and op == 0: break
        f = os.memfd_create("bc"); os.ftruncate(f, 9600)
        self.pide(8, 6, c[:4]); self.pide(5, 0, struct.pack("<Ii", 9, 9600), f)
        self.pide(9, 0, struct.pack("<IiiiiI", 10, 0, 60, 40, 240, 1)); self.pide(7, 1, struct.pack("<Iii", 10, 0, 0)); self.pide(7, 6)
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

sock = espera(lambda: next((d + "/" + f for f in os.listdir(d) if f.startswith("sway-ipc")), None))
if not sock: print("FALLO: el compositor no arranca"); fin(1)
env["SWAYSOCK"] = sock
espera(lambda: any(f.startswith("wayland-") for f in os.listdir(d)))
env["WAYLAND_DISPLAY"] = next(f for f in os.listdir(d) if f.startswith("wayland-") and not f.endswith(".lock"))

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
# Una terminal crece por letras enteras: si el tamaño pedido no le cuadra, la ventana se ajusta a ella y no deja hueco
for lado in ("width", "height"): manda(f'[con_id={v["id"]}] resize grow {lado} 5 px')
time.sleep(1.5)
v = ventanas()[0]
r = v["rect"]
p = foto()
comprueba(all(lejos(p(x, y), dentro) < 12 for x, y in ((r["x"] + 300, r["y"] + 1), (r["x"] + 1, r["y"] + 100), (r["x"] + r["width"] - 2, r["y"] + 100), (r["x"] + 300, r["y"] + r["height"] - 2))),
          "sin hueco entre la ventana y su contenido")
rojo = [(x, y) for y in range(r["y"] - barra, r["y"]) for x in range(r["x"], r["x"] + 40) if p(x, y)[0] > 200 and p(x, y)[1] < 130 and p(x, y)[2] < 130]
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
# Un rato de ventanas que se abren, cambian, se esconden y se cierran a la vez
random.seed(int(os.environ.get("SEMILLA", "7")))
bien = True
for i in range(120):
    w = ventanas()
    if len(w) < 3 and random.random() < 0.4: abre(); time.sleep(0.15); continue
    if not w: time.sleep(0.1); continue
    q = "[con_id=%d] " % random.choice(w)["id"]
    o = random.choice(["bc_morph, resize set %d %d" % (random.randint(200, 1200), random.randint(150, 700)), "fullscreen toggle", "bc_fade out, move scratchpad",
                       "scratchpad show, bc_fade in", "focus", "move absolute position %d %d" % (random.randint(-50, 900), random.randint(0, 600)), "kill", "floating toggle"])
    msg(q + o); msg("workspace " + random.choice("12")) if random.random() < 0.15 else None
    if srv.poll() is not None: bien = False; break
    time.sleep(random.choice([0, 0.02, 0.1]))
comprueba(bien and srv.poll() is None, "sigue en pie tras 120 órdenes al azar")
fin(1 if fallos else 0)
