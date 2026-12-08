#!/usr/bin/env python3
"""Imagen «antes / ahora» de la suavidad de las animaciones (curvas.py). Uso: grafica_mejora.py salida.png"""
import sys, os
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib import font_manager
sys.path.insert(0, os.path.dirname(__file__))
from curvas import ANIMS, metrics, out_cubic, SMOOTH

for f in font_manager.findSystemFonts():
    if "Inter" in f: font_manager.fontManager.addfont(f)
plt.rcParams.update({"font.family": "Inter", "font.size": 11, "axes.edgecolor": "#d0d0d0", "axes.labelcolor": "#666666",
                     "xtick.color": "#666666", "ytick.color": "#666666", "axes.spines.top": False, "axes.spines.right": False})
ANTES, AHORA, TXT, TXT2 = "#f47230", "#257de0", "#191919", "#666666"

fig = plt.figure(figsize=(14, 7.6), dpi=150, facecolor="white")
fig.text(0.04, 0.94, "BC OS · animaciones antes y ahora", fontsize=20, weight="bold", color=TXT)
fig.text(0.04, 0.905, "Curvas cúbicas (arrancan a velocidad máxima: «golpe») → muelles de Apple (arrancan desde 0 y frenan suave). 60 Hz.",
         fontsize=11.5, color=TXT2)

# 1) Recorrido de Mission Control en el tiempo
ax = fig.add_axes([0.05, 0.12, 0.40, 0.68])
import numpy as np
t = np.linspace(0, 560, 600)
ax.plot(t, [out_cubic(min(1, x / 250)) * 100 for x in t], color=ANTES, lw=2)
ax.plot(t, [SMOOTH(min(1, x / 450)) * 100 for x in t], color=AHORA, lw=2)
fr = np.arange(0, 251, 1000 / 60)
ax.scatter(fr, [out_cubic(min(1, x / 250)) * 100 for x in fr], s=14, color=ANTES, edgecolors="white", linewidths=1, zorder=3)
fr2 = np.arange(0, 451, 1000 / 60)
ax.scatter(fr2, [SMOOTH(min(1, x / 450)) * 100 for x in fr2], s=14, color=AHORA, edgecolors="white", linewidths=1, zorder=3)
ax.plot([300, 330], [44, 44], color=ANTES, lw=2); ax.text(340, 44, "Antes: OutCubic 250 ms\n19 % en el 1.er fotograma", color=TXT, fontsize=10.5, va="center")
ax.plot([300, 330], [28, 28], color=AHORA, lw=2); ax.text(340, 28, "Ahora: muelle .smooth 450 ms\n2 % en el 1.er fotograma", color=TXT, fontsize=10.5, va="center")
ax.set_title("Mission Control: recorrido por fotograma", loc="left", fontsize=13, color=TXT, pad=10)
ax.set_xlabel("ms"); ax.set_ylabel("% del recorrido")
ax.grid(axis="y", color="#eeeeee"); ax.set_ylim(0, 105); ax.set_xlim(0, 560)

# 2) Salto máximo entre fotogramas por animación
bx = fig.add_axes([0.62, 0.12, 0.34, 0.68]); bx.set_axisbelow(True)
names = [a[0] for a in ANIMS][::-1]
a = [metrics(x[1], x[2])[1] for x in ANIMS][::-1]
b = [metrics(x[3], x[4])[1] for x in ANIMS][::-1]
y = np.arange(len(names)); h = 0.36
bx.barh(y + h / 2 + 0.01, a, height=h, color=ANTES, label="Antes")
bx.barh(y - h / 2 - 0.01, b, height=h, color=AHORA, label="Ahora")
for i in range(len(names)):
    bx.text(a[i] + 0.6, y[i] + h / 2, f"{a[i]:.0f} %", va="center", fontsize=9, color=TXT2)
    bx.text(b[i] + 0.6, y[i] - h / 2, f"{b[i]:.0f} %  ({a[i] / b[i]:.1f}× más suave)", va="center", fontsize=9, color=TXT)
bx.set_yticks(y, names); bx.set_xlim(0, 45)
bx.set_title("Mayor salto entre dos fotogramas (menos = más fluido)", loc="left", fontsize=13, color=TXT, pad=10)
bx.legend(loc="lower right", frameon=False)
bx.grid(axis="x", color="#eeeeee"); bx.tick_params(axis="y", length=0)
media = sum(x / z for x, z in zip(a, b)) / len(a)
fig.text(0.04, 0.03, f"Media: {media:.1f}× más suave · salto inicial 5–8× menor · Hyprland con muelles · picom con animaciones · linux-zen + scx_lavd (x86_64)",
         fontsize=11.5, color=TXT, weight="medium")
fig.savefig(sys.argv[1] if len(sys.argv) > 1 else "mejora.png", facecolor="white")
