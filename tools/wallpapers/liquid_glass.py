#!/usr/bin/env python3
"""Fondos «Liquid Glass» de BC OS: diez composiciones originales (cinco oscuras y cinco claras) con el logo de BC.

Uso: liquid_glass.py <carpeta> [ancho alto] [nombre…]     (por defecto 6016×3384, como las pantallas 6K)
Necesita numpy, opencv-python-headless y rsvg-convert.

Cómo se pinta: sobre un fondo de luz y color desenfocado se apilan piezas de cristal. Cada pieza es una forma con
distancia al borde; en el bisel el fondo se refracta (más cuanto más cerca del filo, y distinto en rojo, verde y azul),
el interior desenfoca y tiñe, y el filo recoge la luz que viene de arriba a la izquierda.
"""
import os, subprocess, sys, tempfile
import cv2, numpy as np

RAIZ = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
F = np.float32


def hexa(c):
    c = c.lstrip('#'); return np.array([int(c[i:i + 2], 16) / 255 for i in (0, 2, 4)], F) ** 2.2   # luz lineal


class Lienzo:
    def __init__(s, w, h, semilla):
        s.w, s.h, s.k = w, h, h / 2.0                       # unidades: alto = 2, centro en (0, 0), y hacia abajo
        s.r = np.random.default_rng(semilla)
        x = (np.arange(w, dtype=F) - w / 2 + .5) / s.k; y = (np.arange(h, dtype=F) - h / 2 + .5) / s.k
        s.x, s.y = np.meshgrid(x, y); s.px, s.py = np.meshgrid(np.arange(w, dtype=F), np.arange(h, dtype=F))
        s.im = np.zeros((h, w, 3), F)

    # --- Ingredientes ---
    def ruido(s, fx, fy, octavas=3):                        # suave, en −1…1; estirado según fx, fy
        out = np.zeros((s.h, s.w), F); a = 1.0; t = 0.0
        for _ in range(octavas):
            g = s.r.uniform(-1, 1, (max(4, int(fy * 2) + 3), max(4, int(fx * 3.6) + 3))).astype(F)
            out += a * cv2.resize(g, (s.w, s.h), interpolation=cv2.INTER_CUBIC); t += a; a *= .5; fx *= 2; fy *= 2
        return out / t

    def degradado(s, t, paradas):                           # t en 0…1; paradas [(pos, '#color')]
        pos = [p for p, _ in paradas]; col = np.stack([hexa(c) for _, c in paradas])
        lut = np.stack([np.interp(np.linspace(0, 1, 4096), pos, col[:, i]) for i in range(3)], 1).astype(F)
        lut = cv2.GaussianBlur(lut.reshape(1, -1, 3), (0, 0), 90, borderType=cv2.BORDER_REPLICATE)[0]     # sin aristas entre colores
        return lut[(np.clip(t, 0, 1) * 4095).astype(np.int32)]

    def desenfoca(s, im, u):                                # u en unidades
        sg = u * s.k
        if sg < .4: return im
        f = max(1, int(sg / 4))
        if f == 1: return cv2.GaussianBlur(im, (0, 0), sg, borderType=cv2.BORDER_REFLECT)
        p = cv2.resize(im, (max(8, s.w // f), max(8, s.h // f)), interpolation=cv2.INTER_AREA)
        return cv2.resize(cv2.GaussianBlur(p, (0, 0), sg / f, borderType=cv2.BORDER_REFLECT), (s.w, s.h), interpolation=cv2.INTER_CUBIC)

    def luz(s, x, y, rx, ry, color, fuerza, giro=0.0):      # mancha de luz
        c, d = np.cos(giro), np.sin(giro); X, Y = s.x - x, s.y - y
        g = np.exp(-(((X * c + Y * d) / rx) ** 2 + ((-X * d + Y * c) / ry) ** 2)) * fuerza
        s.im += g[..., None] * hexa(color)

    def mezcla(s, m, color): s.im += m[..., None] * ((hexa(color) if isinstance(color, str) else color) - s.im)

    # --- Formas: distancia al borde en unidades (positiva dentro) ---
    def bajo(s, f):                                         # todo lo que queda por debajo de la curva y = f(x)
        x = s.x[0]; y = f(x).astype(F); d = np.gradient(y, x)
        return (s.y - y[None]) / np.sqrt(1 + d * d)[None]

    def cinta(s, f, g):                                     # entre las curvas f (arriba) y g (abajo)
        a, b = s.bajo(f), -s.bajo(g); return np.minimum(a, b)

    def disco(s, x, y, r): return r - np.hypot(s.x - x, s.y - y)

    def placa(s, x, y, a, b, r, giro=0.0):
        c, d = np.cos(giro), np.sin(giro); X, Y = s.x - x, s.y - y
        qx, qy = np.abs(X * c + Y * d) - a + r, np.abs(-X * d + Y * c) - b + r
        return r - np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) - np.minimum(np.maximum(qx, qy), 0)

    def logo(s, ancho, x, y):
        w = int(ancho * s.k); h = round(w * 855.62 / 2103.11)
        with tempfile.NamedTemporaryFile(suffix='.png') as t:
            subprocess.run(['rsvg-convert', '-w', str(w), '-h', str(h), RAIZ + '/assets/branding/svg/BC-logo-blanco.svg', '-o', t.name], check=True)
            a = cv2.imread(t.name, cv2.IMREAD_UNCHANGED)[..., 3]
        x0, y0 = int(s.w / 2 + x * s.k - w / 2), int(s.h / 2 + y * s.k - h / 2)
        m = np.zeros((s.h, s.w), np.uint8); m[y0:y0 + h, x0:x0 + w] = a
        m = cv2.GaussianBlur(m, (0, 0), .0042 * s.k)       # contorno liso: quita los escalones del trazado
        m = np.clip((m.astype(F) - 127.5) * .0042 * s.k * .9 + 127.5, 0, 255).astype(np.uint8)
        d = cv2.distanceTransform((m > 127).astype(np.uint8), cv2.DIST_L2, 5) - cv2.distanceTransform((m <= 127).astype(np.uint8), cv2.DIST_L2, 5)
        s.mlogo = m.astype(F) / 255
        return cv2.GaussianBlur(d.astype(F), (0, 0), max(.8, .0022 * s.k)) / s.k

    # --- Cristal ---
    def cristal(s, d, bisel=.12, fuerza=.10, tinte=None, opaco=0.0, niebla=.0, filo=.9, grosor=.0022, brillo=.35, sombra=.35,
                lejos=.05, disp=.10, estrias=0.0, mascara=None, luzdir=(-.6, -.8), claro='#FFFFFF', hondo=0.0, liso=True):
        """bisel: ancho de la curva · fuerza: cuánto refracta · tinte/opaco: color del cristal · niebla: desenfoque interior
        filo: brillo de la línea del borde · brillo: reflejo del bisel · hondo: oscurecido hacia el borde opuesto a la luz"""
        k = s.k; d = d.astype(F)
        m = np.clip(d * k + .5, 0, 1) if mascara is None else mascara
        if sombra:                                          # sombra fuera, caída hacia abajo a la derecha
            M = np.float32([[1, 0, lejos * k * .35], [0, 1, lejos * k]])
            so = s.desenfoca(cv2.warpAffine(m, M, (s.w, s.h), borderMode=cv2.BORDER_REPLICATE), lejos * .9)
            s.im *= (1 - sombra * so * (1 - m))[..., None]
        ds = cv2.GaussianBlur(d, (0, 0), max(.8, .0012 * k))
        ny, nx = np.gradient(ds * k); n = np.hypot(nx, ny) + 1e-5; nx /= n; ny /= n         # hacia dentro
        t = np.clip(d / bisel, 0, 1); q = 1 - t
        pend = q / np.sqrt(np.maximum(1 - q * q, .06)) * q                                  # perfil circular, suave al llegar al plano
        amp = pend * fuerza * k
        if estrias:                                         # vetas: el cristal no es del todo liso
            v = s.ruido(1.2, 1.0, 2); vv = np.sin(d * 95 + v * 5) * np.exp(-d / (bisel * 1.3)) + .6 * np.sin(d * 41 + v * 7) * np.exp(-d / (bisel * 2.4))
            amp = amp + vv * estrias * k
        base = s.desenfoca(s.im, niebla) if niebla else s.im
        out = np.empty_like(s.im)
        for i, e in enumerate((1 + disp, 1.0, 1 - disp)):
            out[..., i] = cv2.remap(base[..., i], (s.px + nx * amp * e).astype(F), (s.py + ny * amp * e).astype(F), cv2.INTER_CUBIC, borderMode=cv2.BORDER_REFLECT)
        np.maximum(out, 0, out=out)
        if tinte is not None:
            c = hexa(tinte) if isinstance(tinte, str) else tinte
            out += np.float32(opaco) * (c - out)
        cara = -(nx * luzdir[0] + ny * luzdir[1])                                           # (nx, ny) apunta adentro: 1 = filo que mira a la luz
        hi, lo = np.clip(cara, 0, 1), np.clip(-cara, 0, 1)
        C = hexa(claro); fin = q * q if liso else np.float32(1)
        if hondo: out *= (1 - hondo * np.exp(-d / (bisel * .9)) * fin * lo)[..., None]
        suave = np.exp(-np.clip(d, 0, None) / (bisel * .33)) * fin      # a cero en el centro: sin arista donde se juntan los dos lados
        out += (brillo * suave * (.18 + .82 * hi ** 2))[..., None] * C
        out += (brillo * .45 * np.exp(-np.clip(d, 0, None) / (bisel * .16)) * fin * lo ** 3)[..., None] * C
        linea = np.exp(-((d - grosor * 1.1) / grosor) ** 2) * (.16 + .84 * np.maximum(hi ** 1.5, .7 * lo ** 3))
        out += (filo * linea)[..., None] * C
        s.im += m[..., None] * (out - s.im)

    def marca(s, y=.0, ancho=1.18, x=0.0, claro=False, tinte='#FFFFFF', opaco=.10, **e):
        d = s.logo(ancho, x, y)
        if claro:                                           # sobre claro, cristal teñido: se lee sin dejar de ser cristal
            a = dict(bisel=.027, fuerza=.070, niebla=.010, filo=1.9, grosor=.0022, brillo=.46, sombra=.42, lejos=.030, disp=.16, hondo=.30, tinte=tinte, opaco=opaco)
        else:
            a = dict(bisel=.027, fuerza=.085, niebla=.006, filo=2.2, grosor=.0022, brillo=.42, sombra=.65, lejos=.035, disp=.18, hondo=.25, tinte=tinte, opaco=opaco)
        a.update(e); s.cristal(d, mascara=s.mlogo, **a)

    def salida(s, vineta=.0, sat=1.0, gana=1.0):
        im = s.im * gana
        if sat != 1: l = im @ np.array([.2126, .7152, .0722], F); im = l[..., None] + (im - l[..., None]) * sat
        if vineta: im = im * (1 - vineta * np.clip((s.x / (s.w / s.h)) ** 2 * .6 + s.y ** 2 * .5, 0, 1))[..., None]
        im = np.maximum(im, 0); al = np.maximum(im - .72, 0); im = np.where(im > .72, .72 + .28 * (1 - np.exp(-al / .28)), im)       # luces que no se queman
        im = im ** (1 / 2.2) * 255
        im += (s.r.random(im.shape, F) + s.r.random(im.shape, F) - 1) * .9                    # grano mínimo: degradados sin bandas
        return np.clip(im + .5, 0, 255).astype(np.uint8)


# ---------------------------------------------------------------- Composiciones
def corriente(L, cols, fy=1.6, q=.42, incl=.0, onda_=.30, fr=1.5, fase=0.0, giro=0.0, lento=.22):
    """Fondo líquido: capas de color que corren siguiendo una misma ola, sin manchas sueltas."""
    n = L.ruido(.22, fy, 2)                                # casi constante a lo largo de la corriente
    ola = onda_ * np.sin(fr * L.x + fase) + .35 * onda_ * np.sin(2.3 * fr * L.x + 1.7 * fase + 1) + giro * L.x + .10 * L.ruido(.5, .5, 1)
    n = cv2.remap(n, L.px, (L.py + ola * L.k).astype(F), cv2.INTER_LINEAR, borderMode=cv2.BORDER_REFLECT)
    return L.degradado(.5 + 1.25 * q * n + lento * (L.y + ola) + incl * L.x, cols)


def onda(a, f, p, y, pend=0.0, a2=0.0, f2=0.0, p2=0.0): return lambda x: y + pend * x + a * np.sin(f * x + p) + a2 * np.sin(f2 * x + p2)


def abismo(L):                                             # fondo por defecto de BC OS (elegido por el creador, 2026-12-23): no cambiar
    t = .5 + .30 * L.ruido(.7, .8, 2); t = t + .34 * L.ruido(.7, 2.0, 3) - .03 * L.x
    L.im[:] = L.degradado(t, [(0, '#01030F'), (.35, '#04124A'), (.55, '#0B3FD6'), (.72, '#1FA2FF'), (.88, '#0A2A9C'), (1, '#020620')])
    L.im = L.desenfoca(L.im, .05); L.im *= (.25 + .75 * np.exp(-((L.y - .15 - .25 * np.sin(L.x)) / .75) ** 2))[..., None]
    L.luz(1.15, -.25, .55, .35, '#57E1FF', .75, -.5); L.luz(-1.2, .55, .7, .3, '#2A5BFF', .6, -.4)
    L.cristal(L.bajo(onda(.42, 1.55, 2.5, -.12, -.08, .06, 3.6, .5)), .42, .30, '#0A37C8', .16, .012, 1.1, .0024, .20, .5, .10, .07, .0025, hondo=.4, liso=False)
    L.cristal(L.bajo(onda(.38, 1.7, 4.6, .42, .10, .05, 4.1, 1.)), .36, .26, '#02104A', .34, .02, 1.0, .0022, .16, .55, .10, .07, .002, hondo=.4, liso=False)
    L.marca(-.02, 1.06, opaco=.10, bisel=.040, fuerza=.060, niebla=.012, filo=1.5, grosor=.0020, brillo=.5, sombra=.55, disp=.16, hondo=.35, liso=False)
    return L.salida(.35, 1.08)


def obsidiana(L):
    L.im[:] = corriente(L, [(0, '#050506'), (.42, '#141519'), (.6, '#3B3F49'), (.72, '#A9B0BF'), (.8, '#2A2C33'), (1, '#060607')], 1.6, .55, 0, .10, 1.2, 0, .55, .10)
    L.im = L.desenfoca(L.im, .035); L.im *= .55
    L.luz(1.05, .1, .10, .9, '#FFB25E', 1.1, .55); L.luz(-1.1, -.35, .08, .8, '#FF7A2F', .8, .55); L.luz(.1, -.7, .9, .2, '#8FA3C8', .22)
    for k, (cx, an) in enumerate(((-1.45, .62), (-.55, .55), (.45, .60), (1.4, .56))):
        L.cristal(L.placa(cx, .0, .40, 1.7, .40, an), .30, .24, '#0B0C10', .22, .010, .9, .0022, .16, .6, .08, .10, .004, hondo=.35)
    L.marca(opaco=.055); return L.salida(.4)


def brasa(L):
    L.im[:] = corriente(L, [(0, '#120208'), (.35, '#5A0A22'), (.52, '#E2362B'), (.66, '#FF9A3D'), (.8, '#B0125C'), (1, '#1A0320')], 1.4, .50, .04, .30, 1.7, .6, .12)
    L.im = L.desenfoca(L.im, .06); L.im *= (.20 + .85 * np.exp(-((L.y - .1 + .3 * L.x * .5) / .62) ** 2))[..., None]
    L.luz(-1.0, .35, .55, .25, '#FFC46B', .8, -.4); L.luz(1.3, -.45, .5, .3, '#FF4F8B', .5, -.5)
    f = onda(.36, 1.9, .4, -.18, -.18, .05, 4.4, 0); g = onda(.30, 1.9, .9, .34, -.18, .04, 3.8, 1)
    L.cristal(L.cinta(f, g), .26, .24, '#FF6A3A', .10, .010, 1.15, .0024, .22, .6, .12, .09, .0025, hondo=.4)
    L.cristal(L.bajo(onda(.30, 1.5, 2.2, .72, .12, .04, 3.6, .4)), .32, .24, '#3A0520', .34, .016, 1.0, .0022, .16, .5, .1, .07, .002, hondo=.35)
    L.marca(opaco=.055); return L.salida(.4, 1.05)


def aurora(L):
    L.im[:] = corriente(L, [(0, '#010B0D'), (.34, '#02343A'), (.52, '#0FA58A'), (.66, '#8CF0A8'), (.8, '#3E55E0'), (1, '#100634')], 1.1, .50, .05, .34, 1.4, 4.2, -.2)
    L.im = L.desenfoca(L.im, .06); L.im *= (.22 + .8 * np.exp(-((L.y + .12) / .62) ** 2))[..., None]
    L.luz(-.9, -.4, .35, .6, '#5CFFC9', .5, .3); L.luz(1.25, .15, .4, .5, '#8E5BFF', .6, .4)
    for x, y, r in ((-1.18, .28, .62), (1.22, -.22, .74), (.22, 1.02, .56), (-.38, -1.0, .42)):
        L.cristal(L.disco(x, y, r), r * .62, r * .55, '#04201F', .10, .006, 1.1, .0024, .24, .6, .10, .10, .004, hondo=.45)
    L.marca(opaco=.055); return L.salida(.4, 1.05)


def eclipse(L):
    L.im[:] = corriente(L, [(0, '#05020F'), (.4, '#1B0B4A'), (.56, '#6A2BE8'), (.68, '#FF6FCF'), (.8, '#2B1692'), (1, '#04010C')], 1.3, .50, 0, .26, 1.3, 1.2, .25)
    L.im = L.desenfoca(L.im, .06); L.im *= .42
    r = np.hypot(L.x, L.y + .02)
    L.im += (np.exp(-((r - .80) / .10) ** 2) * (.35 + .65 * np.clip(-L.y * .7 - L.x * .5 + .4, 0, 1)))[..., None] * hexa('#B48CFF') * .9
    L.im += (np.exp(-np.maximum(r - .8, 0) / .22) * (r > .8))[..., None] * hexa('#5B2BE0') * .55
    L.cristal(np.minimum(L.disco(0, -.02, 1.06), -L.disco(0, -.02, .72)), .165, .20, '#1A0B52', .10, .008, 1.2, .0026, .30, .6, .10, .14, .006, hondo=.35)
    L.cristal(L.disco(-1.52, .52, .30), .20, .2, '#2A1380', .1, .004, 1.1, .0022, .3, .6, .08, .12, hondo=.4)
    L.cristal(L.disco(1.50, -.55, .22), .16, .16, '#2A1380', .1, .004, 1.1, .0022, .3, .6, .08, .12, hondo=.4)
    L.marca(ancho=1.0, opaco=.055); return L.salida(.35, 1.05)


def marea(L):
    t = L.y * .5 + .5 + .05 * L.ruido(.6, .6, 2)
    L.im[:] = L.degradado(t, [(0, '#5AA9F2'), (.3, '#A9D3F7'), (.5, '#F3E3D3'), (.62, '#FFD9B0'), (1, '#8FC7F0')])
    c = corriente(L, [(0, '#0B4FD8'), (.4, '#2F8BFF'), (.6, '#66D0F5'), (.8, '#BDF1EE'), (1, '#1C63E6')], 1.7, .50, 0, .22, 1.5, .4)
    m = np.clip((L.y - .10 - .16 * np.sin(1.6 * L.x + 1.2)) / .22, 0, 1); L.mezcla(L.desenfoca(m, .05), L.desenfoca(c, .03))
    L.cristal(L.bajo(onda(.24, 1.45, .2, -.10, .04, .05, 3.4, 1.2)), .42, .32, '#D9F2FF', .14, .010, 1.0, .0026, .22, .20, .10, .06, .0025)
    L.cristal(L.bajo(onda(.27, 1.8, 2.6, .60, -.08, .05, 3.9, 0)), .40, .13, '#7FC2FF', .18, .014, 1.0, .0024, .22, .22, .10, .06, .0025)
    L.marca(claro=True, tinte='#0A3FB8', opaco=0.62); return L.salida(0, 1.08)


def alba(L):
    L.im[:] = corriente(L, [(0, '#FFE9D6'), (.3, '#FFC7B0'), (.5, '#FF9FB0'), (.66, '#C9A7F5'), (.82, '#9CC4FF'), (1, '#FFF3E6')], 1.2, .48, .05, .34, 1.5, 3.4, -.12)
    L.im = L.desenfoca(L.im, .07); L.luz(-.9, -.6, .8, .5, '#FFF4DE', .5)
    f = onda(.34, 1.7, 3.6, -.30, .16, .05, 4.0, .3); g = onda(.30, 1.7, 4.1, .30, .16, .04, 3.7, .8)
    L.cristal(L.cinta(f, g), .28, .28, '#FFFFFF', .14, .008, 1.0, .0026, .26, .22, .12, .09, .0025)
    L.cristal(L.bajo(onda(.26, 1.6, 1.0, .70, -.14, .04, 3.6, 0)), .32, .26, '#FFD8E4', .20, .014, 1.0, .0024, .24, .22, .10, .06, .0025)
    L.marca(claro=True, tinte='#A8327A', opaco=0.5); return L.salida(0, 1.10)


def escarcha(L):
    L.im[:] = corriente(L, [(0, '#FFFFFF'), (.35, '#E3EBF5'), (.52, '#B4C6DE'), (.64, '#7F9CC6'), (.78, '#D6E4F4'), (1, '#FFFFFF')], 1.5, .52, 0, .14, 1.1, .5, .5, .06)
    L.im = L.desenfoca(L.im, .03)
    for x, c in ((-1.25, '#7FD6FF'), (-.35, '#C6A6FF'), (.62, '#FFB4C8'), (1.35, '#9BF0DA')): L.luz(x, .1, .10, .9, c, .35, .5); L.mezcla(.35 * np.exp(-(((L.x - x) * np.cos(.5) + L.y * np.sin(.5)) / .12) ** 2), c)
    for cx, an in ((-1.55, .5), (-.78, .5), (0, .5), (.78, .5), (1.55, .5)):
        L.cristal(L.placa(cx, 0, .36, 1.9, .36, an), .26, .26, '#FFFFFF', .10, .006, 1.0, .0024, .24, .22, .07, .16, .004)
    L.marca(claro=True, tinte='#2B4C86', opaco=0.6); return L.salida(0, 1.12)


def rocio(L):
    L.im[:] = corriente(L, [(0, '#EFFFF6'), (.3, '#B5F2D8'), (.5, '#5FD6C4'), (.66, '#54B9F0'), (.82, '#D8F58F'), (1, '#F6FFEF')], 1.2, .48, .04, .32, 1.4, 1.8, .2)
    L.im = L.desenfoca(L.im, .06)
    for x, y, r in ((-1.20, -.28, .66), (1.18, .30, .72), (-.30, 1.02, .50), (.42, -1.0, .46), (-1.62, .66, .20), (1.62, -.62, .24), (.52, .62, .13), (-.56, -.62, .11)):
        L.cristal(L.disco(x, y, r), r * .62, r * .55, '#FFFFFF', .07, .004, 1.1, .0024, .26, .24, .08, .10, .003)
    L.marca(claro=True, tinte='#046A72', opaco=0.6); return L.salida(0, 1.10)


def duna(L):
    t = L.y * .5 + .5
    L.im[:] = L.degradado(t + .06 * L.ruido(.6, .6, 2), [(0, '#F9E7CF'), (.35, '#FBD3A6'), (.55, '#F5A97C'), (.75, '#E9806A'), (1, '#F6C9A0')])
    c = corriente(L, [(0, '#FFF1DC'), (.4, '#F7B98A'), (.6, '#E8735F'), (.8, '#FFD9A8'), (1, '#C9566B')], 1.6, .50, 0, .24, 1.35, 3.2)
    m = np.clip((L.y + .05 + .2 * np.sin(1.4 * L.x)) / .3, 0, 1); L.mezcla(L.desenfoca(m, .06), L.desenfoca(c, .03))
    L.luz(1.2, -.55, .4, .4, '#FFF6E0', .5)
    L.cristal(L.bajo(onda(.24, 1.35, 3.3, -.20, -.08, .05, 3.2, .7)), .42, .22, '#FFF0DC', .14, .010, 1.0, .0026, .24, .20, .10, .06, .0025)
    L.cristal(L.bajo(onda(.27, 1.6, .7, .62, .12, .05, 3.6, 2)), .40, .13, '#FFC9A0', .16, .014, 1.0, .0024, .22, .22, .10, .06, .0025)
    L.marca(claro=True, tinte='#A83A32', opaco=0.58); return L.salida(0, 1.08)


FONDOS = {'abismo': (abismo, 11), 'obsidiana': (obsidiana, 22), 'brasa': (brasa, 33), 'aurora': (aurora, 44), 'eclipse': (eclipse, 55),
          'marea': (marea, 201), 'alba': (alba, 77), 'escarcha': (escarcha, 88), 'rocio': (rocio, 99), 'duna': (duna, 200)}

if __name__ == '__main__':
    sal = sys.argv[1]; r = sys.argv[2:]; w, h = 6016, 3384
    if len(r) >= 2 and r[0].isdigit(): w, h = int(r[0]), int(r[1]); r = r[2:]
    os.makedirs(sal, exist_ok=True)
    for n in r or FONDOS:
        f, sem = FONDOS[n]; im = f(Lienzo(w, h, sem))
        cv2.imwrite(f'{sal}/{n}.png', im[..., ::-1]); print(n, im.mean().round(1), flush=True)
