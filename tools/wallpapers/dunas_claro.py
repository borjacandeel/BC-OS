#!/usr/bin/env python3
"""Genera «Dunas claro» (fondo por defecto de BC OS): desierto de día renderizado como un terreno 3D.
Crestas asimétricas (barlovento suave, sotavento abrupto), sol bajo lateral, bruma por distancia y cielo pálido.
Uso: dunas_claro.py salida.jpg [ancho alto]"""
import sys
import numpy as np
from PIL import Image, ImageFilter

out = sys.argv[1] if len(sys.argv) > 1 else "dunas-claro.jpg"
W = int(sys.argv[2]) if len(sys.argv) > 3 else 3840
H = int(sys.argv[3]) if len(sys.argv) > 3 else 2160
SS = 2                                            # supermuestreo vertical (bordes de cresta limpios)
Hs = H * SS
rng = np.random.default_rng(27)


def height(x, z):
    """Altura del terreno: dunas transversales con crestas sinuosas en diagonal."""
    ph = (z * 0.075 + x * 0.05 + 0.75 * np.sin(x * 0.07 + z * 0.035) + 0.3 * np.sin(x * 0.19 - z * 0.08 + 1.3))
    u = ph - np.floor(ph)
    # barlovento largo y suave (0 → 0.78), sotavento corto y abrupto: cresta afilada
    up = np.clip(u / 0.78, 0, 1)
    dn = np.clip((1 - u) / 0.22, 0, 1)
    prof = np.where(u < 0.78, 0.5 - 0.5 * np.cos(np.pi * up), dn ** 1.6)
    amp = 2.6 + 0.8 * np.sin(z * 0.04 + 0.7) + 0.5 * np.sin(x * 0.025)
    return prof * amp + 0.6 * np.sin(x * 0.02 + z * 0.03)


# Cámara
cam_h, horizon, f = 5.2, Hs * 0.44, Hs * 1.1
zs = np.geomspace(3.0, 220, 4000)
sx = np.arange(W) - W / 2
X = sx[None, :] * zs[:, None] / f
Z = np.repeat(zs[:, None], W, axis=1)
h = height(X, Z)
e = 0.02
dhx = (height(X + e, Z) - height(X - e, Z)) / (2 * e)
dhz = (height(X, Z + e) - height(X, Z - e)) / (2 * e)
n = np.stack([-dhx, np.ones_like(h), -dhz], -1)
n /= np.linalg.norm(n, axis=-1, keepdims=True)
sun = np.array([0.55, 0.5, -0.6]); sun /= np.linalg.norm(sun)
lam = np.clip((n * sun).sum(-1), 0, 1)
ys = horizon + f * (cam_h - h) / Z                           # fila de pantalla de cada muestra

lit = np.array([250, 220, 178], np.float32)
mid = np.array([228, 178, 128], np.float32)
shade = np.array([166, 118, 106], np.float32)                # sombras templadas por el cielo (malva)
t = np.clip(lam * 1.25, 0, 1)[..., None]
col = np.where(t > 0.5, mid + (lit - mid) * (t - 0.5) * 2, shade + (mid - shade) * t * 2)
col *= (0.94 + 0.06 * n[..., 1:2])
haze = np.array([242, 226, 210], np.float32)
fog = (1 - np.exp(-Z / 90.0))[..., None] ** 1.2
col = col * (1 - fog) + haze * fog

# Raster por columnas (voxel space): la muestra visible en cada fila es la más cercana que la alcanza
m = np.minimum.accumulate(ys, axis=0)                     # de cerca a lejos
img = np.zeros((Hs, W, 3), np.float32)
rows = np.arange(Hs, dtype=np.float32)

# Cielo: azul muy pálido arriba → crema en el horizonte, con resplandor del sol
yy = rows / Hs
sky_top, sky_mid, sky_hor = np.array([182, 207, 233.]), np.array([222, 230, 236.]), np.array([246, 234, 220.])
k = np.clip(yy / 0.44, 0, 1)[:, None]
sky = np.where(k < 0.6, sky_top + (sky_mid - sky_top) * (k / 0.6), sky_mid + (sky_hor - sky_mid) * ((k - 0.6) / 0.4))
img[:] = sky[:, None, :]
gx, gy = np.meshgrid(np.arange(W), rows)
d = np.sqrt(((gx - W * 0.86) / (W * 0.5)) ** 2 + ((gy - Hs * 0.40) / (Hs * 0.42)) ** 2)
glow = (np.clip(1 - d, 0, 1) ** 2)[..., None]
img = img * (1 - glow * 0.55) + np.array([255, 244, 224.]) * glow * 0.55

for c in range(W):
    mc = m[:, c]
    neg = -mc                                               # creciente
    idx = np.searchsorted(neg, -rows, side="left")          # primer z con m[z] <= fila
    ok = idx < len(zs)
    img[ok, c] = col[idx[ok], c]

# Bruma del horizonte (suaviza la unión cielo-tierra) y luz cálida
band = np.exp(-((rows - horizon) / (Hs * 0.035)) ** 2)[:, None, None]
img = img * (1 - band * 0.35) + haze * band * 0.35
im = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8)).resize((W, H), Image.LANCZOS)
im = im.filter(ImageFilter.GaussianBlur(0.6))
a = np.asarray(im).astype(np.float32)
a += rng.normal(0, 1.6, a.shape[:2])[..., None]            # grano fino (evita bandas en degradados)
Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).save(out, quality=92, optimize=True)
print(out, W, H)
