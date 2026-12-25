#!/usr/bin/env python3
"""Busca golpes: todo lo que cambia en la pantalla de un fotograma al siguiente, sin transición.

    tools/bench/golpes.py <guion> <carpeta de salida> [--app settings …opciones de bc-shell]

El guion es el de BC_BURST_MOUSE («<ms> <orden>», ver shell/src/burstmouse.h); las líneas «# <ms> nombre» ponen nombre a las escenas.
bc-shell dibuja a paso fijo (1/60 s exacto por fotograma, BC_PASO): la misma escena da siempre los mismos fotogramas.
Cada fotograma se divide en cuadros de 12 px. Es un golpe si una zona estaba quieta, cambia y vuelve a quedarse quieta en menos
de 3 fotogramas (50 ms), o si en una animación un solo fotograma se lleva más del 55 % del cambio («salto»).

Salida: una línea por golpe (ms, tipo, zona, escena), los avisos de QML que hayan salido por el camino y golpesN.png con antes / después / 50 ms más tarde de cada uno.
    BC=<bc-shell>    binario        SIN=x,y,w,h;…    zonas que no se miran (un reloj)
    MIN=200    píxeles que tienen que cambiar    GUARDA=0-900    guardar esos milisegundos como imágenes
    BC_BURST_SIN=Nombre|…    lo que «explora» no toca        BC_BURST_ABRE=js    volver a abrir el panel tras cada Esc"""
import fcntl, glob, os, re, signal, subprocess, sys, tempfile
from collections import Counter
import numpy as np
from PIL import Image, ImageDraw

T = 12
guion, out, extra = sys.argv[1], sys.argv[2], sys.argv[3:]
os.makedirs(out, exist_ok=True); [os.remove(q) for q in glob.glob(out + "/*.png")]
lines = [l.rstrip("\n") for l in open(guion)]
scenes = sorted((int(l[1:].split()[0]), " ".join(l[1:].split()[1:])) for l in lines if l.startswith("#") and l[1:].split()[:1] and l[1:].split()[0].isdigit())
last = max(int(l.split()[0]) for l in lines if l and l[0].isdigit()); n = int((last + float(os.environ.get("COLA", 900))) * 60 / 1000)
MIN = float(os.environ.get("MIN", 200)); SIN = [tuple(map(int, z.split(","))) for z in os.environ.get("SIN", "").split(";") if z]
d = tempfile.mkdtemp(); fifo = d + "/f"; os.mkfifo(fifo)
env = dict(os.environ, BC_PASO=fifo, BC_BURST=f"x:{n}", BC_BURST_JS=os.environ.get("JS", "0"), BC_BURST_MOUSE=os.path.abspath(guion), BC_SHOT_DELAY=os.environ.get("ESPERA", "1200"))
cap = os.environ.get("CAP")   # envoltorio con los datos de muestra (recibe la captura y los argumentos)
p = subprocess.Popen(([cap, d + "/x.png"] + extra) if cap else [os.environ.get("BC", "bc-shell"), *extra, "--screenshot", d + "/x.png"], env=env, stdout=open(out + "/log.txt", "w"), stderr=subprocess.STDOUT)
import threading
def guard():   # si el programa muere antes de abrir la tubería, no quedarse esperando
    p.wait()
    try: os.close(os.open(fifo, os.O_WRONLY | os.O_NONBLOCK))
    except OSError: pass
threading.Thread(target=guard, daemon=True).start()
signal.signal(signal.SIGTERM, lambda *a: p.terminate())   # si se corta, contar lo que haya
f = open(fifo, "rb"); h = f.read(8)
if len(h) < 8: sys.exit("no ha dibujado nada:\n" + open(out + "/log.txt").read()[-800:])
W, H = np.frombuffer(h, "<i4"); tw, th = W // T, H // T
frames, chg, near, hits, cells = {}, {}, {}, [], []; prev = None; N = 0; LAG = 9; keep = [tuple(map(int, r.split("-"))) for r in os.environ.get("GUARDA", "").split(",") if r]
zero = np.zeros((th, tw), np.float32)


def pool(a, r):   # suma en los vecinos (cuadros de 12 px a r de distancia)
    k = np.pad(a, ((r + 1, r), (r + 1, r))).cumsum(0).cumsum(1)
    return k[2 * r + 1:, 2 * r + 1:] - k[:-2 * r - 1, 2 * r + 1:] - k[2 * r + 1:, :-2 * r - 1] + k[:-2 * r - 1, :-2 * r - 1]


def look(t):
    c = chg.get(t, zero)
    if t < 2 or c.sum() < MIN / 8: return
    nr = lambda k: near.get(k, zero)
    quiet = np.maximum(nr(t - 1), nr(t - 2)) + np.maximum(nr(t + 2), nr(t + 3))
    dry = (c > 1.2) & (quiet < nr(t) * .06) & (nr(t + 1) < nr(t) * .6)
    tot = sum(nr(k) for k in range(t - 8, t + 9)); jump = (c > 4) & ~dry & (nr(t) > tot * .55) & (nr(t) > 40)
    for kind, m in (("golpe", dry), ("salto", jump)):
        left = set(zip(*np.nonzero(m)))   # agrupar cuadros vecinos (hasta 3 de distancia)
        while left:
            st = [left.pop()]; g = []
            while st:
                y, x = st.pop(); g.append((y, x))
                for q in [q for q in left if abs(q[0] - y) <= 3 and abs(q[1] - x) <= 3]: left.remove(q); st.append(q)
            ys, xs = [q[0] for q in g], [q[1] for q in g]; y0, y1, x0, x1 = min(ys), max(ys) + 1, min(xs), max(xs) + 1
            amount = sum(float(c[q]) for q in g)
            if amount < MIN / 8: continue
            # algo que se mueve deprisa por ahí cerca: la zona cambia una vez, pero al lado también antes y después
            z = slice(max(0, y0 - 8), y1 + 8), slice(max(0, x0 - 8), x1 + 8)
            if max(chg.get(t - 1, zero)[z].sum(), chg.get(t + 1, zero)[z].sum()) > amount * .45: continue
            # el último píxel de algo que se está parando: la misma imagen, un píxel más allá
            a, b = (frames[k][max(0, y0 * T - 2):y1 * T + 2, max(0, x0 * T - 2):x1 * T + 2].astype(np.int16) for k in (t - 1, t)); full = np.abs(a - b).sum()
            if min(np.abs(np.roll(a, (dy, dx), (0, 1)) - b)[2:-2, 2:-2].sum() for dy in (-1, 0, 1) for dx in (-1, 0, 1) if dy or dx) < full * .3: continue
            # un fundido suave: cada paso es tan pequeño que casi no cuenta y solo uno pasa del umbral
            r = 3 if kind == "golpe" else 8; u, v = (frames.get(k) for k in (max(t - r, min(frames)), min(t + r, max(frames)))); q = slice(y0 * T, y1 * T), slice(x0 * T, x1 * T)
            if np.abs(frames[t][q].astype(np.int16) - frames[t - 1][q]).sum() < np.abs(v[q].astype(np.int16) - u[q]).sum() * .55: continue
            box = (int(x0) * T, int(y0) * T, min(int(W), int(x1) * T), min(int(H), int(y1) * T)); hits.append((t, kind, box, amount))
            if len(cells) < int(os.environ.get("MAXI", 60)): cells.append((t, box, strip(t, box)))


def strip(t, box):   # antes / después / 50 ms más tarde
    x0, y0, x1, y1 = box; m = 24; b = (max(0, x0 - m), max(0, y0 - m), min(W, x1 + m), min(H, y1 + m)); r = []
    for k in (t - 1, t, min(max(frames), t + 3)):
        im = Image.fromarray(frames[k][:, :, ::-1]).crop(b); s = min(520 / im.width, 200 / im.height, 2); im = im.resize((max(1, int(im.width * s)), max(1, int(im.height * s))), Image.LANCZOS)
        ImageDraw.Draw(im).rectangle([v * s for v in (x0 - b[0], y0 - b[1], x1 - b[0], y1 - b[1])], outline=(255, 60, 60)); r.append(im)
    return r


def drop(t):
    for q in (frames, chg, near): q.pop(t - 10, None)


try: fcntl.fcntl(f, 1031, 1 << 20)   # F_SETPIPE_SZ: menos vueltas por fotograma
except OSError: pass
size = int(W) * int(H) * 4; raw = None
while True:
    b = f.read(size)
    if len(b) < size: break
    if b != raw:   # casi todos son iguales al anterior: no se miran
        a4 = np.frombuffer(b, np.uint8).reshape(H, W, 4)
        if SIN:
            a4 = a4.copy()
            for x, y, w, z in SIN: a4[y:y + z, x:x + w] = 0
        a = a4[:, :, :3]
        if prev is not None:
            u, v = (q.reshape(H, W * 4).view("<u4") for q in (a4, last4)); rows = np.nonzero((u != v).any(1))[0]
            if len(rows):   # solo la franja que cambia
                r0, r1 = rows[0] // T, min(th, rows[-1] // T + 1)
                if r1 > r0:
                    m, k = a[r0 * T:r1 * T, :tw * T], prev[r0 * T:r1 * T, :tw * T]; dif = (np.maximum(m, k) - np.minimum(m, k)).max(2); dif[dif < 6] = 0
                    c = zero.copy(); c[r0:r1] = np.minimum(dif, 64).reshape(r1 - r0, T, tw, T).sum((1, 3), dtype=np.float32) / 64
                    if c.any(): chg[N] = c; near[N] = pool(c, 2)
        raw, last4, prev = b, a4, a
    if any(u * .06 <= N <= v * .06 for u, v in keep): Image.fromarray(prev[:, :, ::-1]).save(f"{out}/f{N:04d}.png")
    frames[N] = prev
    if N >= LAG: look(N - LAG); drop(N - LAG)
    N += 1
for t in range(max(0, N - LAG), N): look(t)
for l in open(out + "/log.txt", errors="replace"):   # lo que va recorriendo «explora»
    q = l.split(None, 2)
    if len(q) == 3 and q[0] == "#" and q[1].isdigit(): scenes.append((int(q[1]), q[2].strip()))
scenes.sort()
def scene(t):
    s = [q for q in scenes if q[0] <= t * 1000 / 60 + 1]
    return s[-1][1] if s else ""
# Lo que se teclea entra letra a letra, como en macOS: esos cambios pequeños, justo al teclear, se cuentan aparte
keys = []
for l in open(sys.argv[1]) if os.path.exists(sys.argv[1]) else []:
    q = l.rstrip("\n").split(None, 2)
    if len(q) > 2 and q[1] == "type": keys.append((int(q[0]), int(q[0]) + 110 * len(q[2]) + 60))
    elif len(q) > 2 and q[1] == "key" and q[2] in ("Backspace", "Delete", "Return"): keys.append((int(q[0]), int(q[0]) + 60))
def letter(h): return h[2][2] - h[2][0] <= 84 and h[2][3] - h[2][1] <= 72 and any(a <= h[0] * 1000 / 60 <= b for a, b in keys)
typed = {i for i, h in enumerate(hits) if letter(h)}; letters = len(typed)
hits = [h for i, h in enumerate(hits) if i not in typed]; cells = [c for i, c in enumerate(cells) if i not in typed]
bad = Counter(re.sub(r"_\d+", "", l.strip()) for l in open(out + "/log.txt", errors="replace") if re.search(r"qrc:/|TypeError|ReferenceError|loop detected|Unable to assign", l))   # errores de QML durante el recorrido
print(f"{N} fotogramas de {W}×{H} · {len(hits)} golpes · {len(bad)} avisos" + (f" · {letters} letras" if letters else ""))
for i, (t, kind, (x0, y0, x1, y1), amount) in enumerate(hits):
    print(f"{i + 1:3d}  {t * 1000 / 60:6.0f} ms  {kind}  {x1 - x0:4d}×{y1 - y0:<4d} en {x0},{y0}  fuerza {amount:6.0f}  {scene(t)}")
for l, k in bad.most_common(): print(f"  aviso ×{k}  {l[:220]}")
for page in range(0, len(cells), 12):
    rows = cells[page:page + 12]; w = max(sum(c.width + 12 for c in r[2]) for r in rows) + 60; o = Image.new("RGB", (w, sum(r[2][0].height + 14 for r in rows)), (60, 60, 64)); y = 6; dr = ImageDraw.Draw(o)
    for i, (t, box, cs) in enumerate(rows):
        dr.text((6, y), f"{page + i + 1}\n{t * 1000 / 60:.0f}", fill=(255, 220, 0)); x = 54
        for c in cs: o.paste(c, (x, y)); x += c.width + 12
        y += cs[0].height + 14
    o.save(out + f"/golpes{page // 12 + 1}.png")
