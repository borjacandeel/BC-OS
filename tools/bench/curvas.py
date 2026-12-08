#!/usr/bin/env python3
"""Suavidad de las animaciones de BC Shell antes y después de los muelles tipo Apple (60 Hz).
«Salto inicial»: % del recorrido en el primer fotograma (el «golpe seco» si es grande).
«Salto máximo»: el mayor avance entre dos fotogramas seguidos (más pequeño = más fluido)."""
import math

FPS = 60.0


def out_cubic(t): return 1 - (1 - t) ** 3
def out_quad(t): return 1 - (1 - t) ** 2
def out_back(t, s=0.9): t -= 1; return t * t * ((s + 1) * t + s) + 1


def spring(bounce):
    W, z = 2 * math.pi, 1 - bounce
    def y(t):
        if z >= 1: return 1 - (1 + W * t) * math.exp(-W * t)
        wd = W * math.sqrt(1 - z * z)
        return 1 - math.exp(-z * W * t) * (math.cos(wd * t) + z * W / wd * math.sin(wd * t))
    end = y(1)
    return lambda t: 1.0 if t >= 1 else y(t) / end


SMOOTH, SNAPPY = spring(0), spring(0.15)

# (animación, curva antes, ms antes, curva ahora, ms ahora)
ANIMS = [
    ("Mission Control", out_cubic, 250, SMOOTH, 450),
    ("Launchpad", out_cubic, 220, SMOOTH, 400),
    ("Spotlight", out_cubic, 150, SMOOTH, 280),
    ("Centro de control", out_cubic, 180, SMOOTH, 340),
    ("Popover / menú contextual", out_back, 160, SNAPPY, 300),
    ("Hoja (sheet)", out_cubic, 220, SMOOTH, 400),
    ("Abrir ventana", out_cubic, 180, SMOOTH, 320),
    ("Notificación (entrada)", out_cubic, 300, SMOOTH, 500),
    ("Cambiar de escritorio", out_cubic, 300, SMOOTH, 480),
]


def metrics(f, ms):
    n = max(1, math.ceil(ms / 1000 * FPS))
    pts = [f(min(1.0, i / n)) for i in range(n + 1)]
    steps = [abs(pts[i + 1] - pts[i]) for i in range(n)]
    return steps[0] * 100, max(steps) * 100, n


if __name__ == "__main__":
    print(f"{'animación':28} {'inicial antes':>14} {'ahora':>7} {'máx antes':>10} {'ahora':>7} {'mejora':>7}")
    tot = []
    for name, fa, ma, fb, mb in ANIMS:
        a0, am, _ = metrics(fa, ma)
        b0, bm, _ = metrics(fb, mb)
        tot.append(am / bm)
        print(f"{name:28} {a0:13.1f}% {b0:6.1f}% {am:9.1f}% {bm:6.1f}% {am / bm:6.1f}×")
    print(f"{'media':28} {'':>14} {'':>7} {'':>10} {'':>7} {sum(tot) / len(tot):6.1f}×")
