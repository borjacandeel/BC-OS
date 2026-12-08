#!/usr/bin/env python3
"""Resume el CSV de BC_PERF: por escena (entre marcas «#»), fotogramas dibujados en los 400 ms siguientes, mayor hueco
entre fotogramas, latencia hasta el primer fotograma y coste medio/p95 por fotograma (µs). Uso: fluidez.py perf.csv"""
import csv, sys, statistics as st
rows = list(csv.reader(open(sys.argv[1])))[1:]
marks = [(float(r[0]), r[2]) for r in rows if r[1] == "#"]
frames = [(float(r[0]), r[1], int(r[2])) for r in rows if r[1] != "#"]
def p95(v): v = sorted(v); return v[int(0.95 * (len(v) - 1))] if v else 0
print(f"{'escena':40s} {'fot':>4s} {'lat':>6s} {'hueco':>6s} {'media':>7s} {'p95':>7s}")
tot = []
for i, (t, name) in enumerate(marks):
    end = t + 400
    fs = sorted(f for f in frames if t <= f[0] < end)
    if not fs: print(f"{name[:40]:40s}    0"); continue
    ts = [f[0] for f in fs]; cost = [f[2] for f in fs]
    gaps = [b - a for a, b in zip([t] + ts, ts)]
    tot += cost
    print(f"{name[:40]:40s} {len(fs):4d} {ts[0]-t:6.1f} {max(gaps):6.1f} {st.mean(cost)/1000:7.2f} {p95(cost)/1000:7.2f}")
if tot: print(f"{'TOTAL':40s} {'':4s} {'':6s} {'':6s} {st.mean(tot)/1000:7.2f} {p95(tot)/1000:7.2f}")
