#!/usr/bin/env python3
"""Avisa si algo se vuelve más lento. Uso: comparar.py <medida.csv> <historial.json> [commit]
Compara la medida de render-bench.sh (la mejor repetición de cada escenario, que es la menos afectada por el ruido) con la
mediana de las últimas 10 de la rama principal y añade esta al historial. No falla nunca: deja un aviso en la CI y una
tabla en su resumen. Los márgenes salen de lo que varía un mismo programa en los equipos de GitHub."""
import csv, json, os, statistics as st, sys
CAMPOS = {"cpu_ms": ("CPU", "ms", 1.30, 60), "media_ms": ("por fotograma", "ms", 1.35, 1.5), "rss_mb": ("memoria", "MB", 1.15, 12)}
medida, historial = sys.argv[1:3]; commit = (sys.argv[3] if len(sys.argv) > 3 else "")[:7]
filas = {}
for r in csv.DictReader(open(medida)):
    for c in CAMPOS: filas.setdefault(r["escenario"], {}).setdefault(c, []).append(float(r[c]))
ahora = {e: {c: min(v) for c, v in d.items()} for e, d in filas.items()}
try: antes = json.load(open(historial))
except (OSError, ValueError): antes = []
tabla = ["| Escenario | Medida | Antes | Ahora | Cambio |", "|---|---|---|---|---|"]; avisos = []
for e, d in ahora.items():
    for c, v in d.items():
        nombre, u, margen, minimo = CAMPOS[c]
        ref = [h["medidas"][e][c] for h in antes if c in h["medidas"].get(e, {})]
        if not ref: continue
        m = st.median(ref); peor = len(ref) >= 3 and v > m * margen and v - m > minimo   # con menos de 3 aún no hay referencia
        if peor: avisos.append(f"{e}: {nombre} {m:g} → {v:g} {u} (+{(v / m - 1) * 100:.0f} %)")
        tabla.append(f"| {e} | {nombre} | {m:g} {u} | {v:g} {u} | {'⚠️ ' if peor else ''}{(v / m - 1) * 100 if m else 0:+.0f} % |")
for a in avisos: print(f"::warning title=BC Shell más lento::{a}")
print("\n".join(tabla) if len(tabla) > 2 else "Primera medida: aún no hay con qué comparar")
if os.environ.get("GITHUB_STEP_SUMMARY"):
    with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as f: f.write("### Rendimiento de BC Shell\n" + "\n".join(tabla) + "\n")
# Una medida lenta no cuenta como referencia: si no, a la tercera dejaría de avisar
if not avisos: antes.append({"commit": commit, "medidas": ahora})
json.dump(antes[-10:], open(historial, "w"))
