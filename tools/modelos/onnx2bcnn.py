#!/usr/bin/env python3
"""Convierte U²-Netp (ONNX) al formato mínimo que ejecuta shell/src/tinynet.cpp.

Uso: onnx2bcnn.py u2netp.onnx u2netp.bin   (necesita: pip install onnx numpy)
Origen: https://huggingface.co/BritishWerewolf/U-2-Netp (onnx/model.onnx), licencia Apache 2.0.
Solo se conservan las operaciones que llevan a la primera salida; pesos en coma flotante de 16 bits.

Formato (little endian): «BCNN1\\0\\0\\0», nº de operaciones, nº de tensores y tensor de salida (u32); por operación, 12 u32:
  tipo, destino, a, b, canales de entrada, canales de salida, kernel, dilatación, alto, ancho, desplazamiento de pesos, nº de fuentes
  y, si es Concat, sus fuentes detrás. Tipos: 1 Conv · 2 Relu · 3 MaxPool · 4 Resize · 5 Concat · 6 Add · 7 Sigmoid.
Al final, los pesos (kernel y luego sesgo de cada Conv).
"""
import struct, sys
import numpy as np, onnx
from onnx import numpy_helper, shape_inference

m = shape_inference.infer_shapes(onnx.load(sys.argv[1]), data_prop=True)
g = m.graph
init = {i.name: numpy_helper.to_array(i) for i in g.initializer}
made = {o: n for n in g.node for o in n.output}
dims = {v.name: [d.dim_value for d in v.type.tensor_type.shape.dim] for v in list(g.value_info) + list(g.input) + list(g.output)}
KIND = {"Conv": 1, "Relu": 2, "MaxPool": 3, "Resize": 4, "Concat": 5, "Add": 6, "Sigmoid": 7}
order, seen = [], set()
def srcs(n): return [n.input[0]] if n.op_type in ("Conv", "Relu", "MaxPool", "Resize", "Sigmoid") else list(n.input)
stack = [(g.output[0].name, False)]
while stack:
    t, done = stack.pop()
    if t == g.input[0].name or t not in made: continue
    n = made[t]
    if done: order.append(n); continue
    if t in seen: continue
    seen.add(t); stack.append((t, True))
    for s in reversed(srcs(n)): stack.append((s, False))
ids = {g.input[0].name: 0}
# Tamaños calculados aquí (los Resize toman el de la capa con la que se unen después)
size, ch = {g.input[0].name: (320, 320)}, {g.input[0].name: 3}
target = {}
for n in g.node:
    if n.op_type == "Resize":      # Concat(1ª mitad del tamaño, alto y ancho de otro tensor) ← … ← Shape(otro)
        q, found = [n.input[3]], None
        while q and not found:
            x = made.get(q.pop())
            if x is None: continue
            if x.op_type == "Shape" and x.input[0] != n.input[0]: found = x.input[0]
            q += list(x.input)
        target[n.output[0]] = found
ops, blob = [], b""
for n in order:
    o = n.output[0]; s = srcs(n); k = KIND[n.op_type]; a = s[0]
    at = {x.name: onnx.helper.get_attribute_value(x) for x in n.attribute}
    ker = dil = off = 0
    if k == 1:
        w, b = init[n.input[1]], init[n.input[2]]
        ker, dil, off = w.shape[2], at["dilations"][0], len(blob) // 2
        blob += w.astype("<f2").tobytes() + b.astype("<f2").tobytes()
        assert w.shape[1] == ch[a]; ch[o] = w.shape[0]; size[o] = size[a]
    elif k == 3: ch[o] = ch[a]; size[o] = tuple((v + 1) // 2 for v in size[a])
    elif k == 4:
        t = target[o]; ch[o] = ch[a]; size[o] = size[t] if t in size else tuple(dims[o][2:]) if t else (320, 320)
    elif k == 5: ch[o] = sum(ch[x] for x in s); size[o] = size[a]; assert all(size[x] == size[a] for x in s), (o, [size[x] for x in s])
    else: ch[o] = ch[a]; size[o] = size[a]
    ids[o] = len(ids)
    ops.append(struct.pack("<12I", k, ids[o], ids[a], ids[s[1]] if k == 6 else 0, ch[a], ch[o], ker, dil, *size[o], off, len(s)) + (struct.pack(f"<{len(s)}I", *[ids[x] for x in s]) if k == 5 else b""))
open(sys.argv[2], "wb").write(b"BCNN1\0\0\0" + struct.pack("<3I", len(ops), len(ids), ids[g.output[0].name]) + b"".join(ops) + blob)
print(len(ops), "operaciones,", len(blob) // 2, "pesos, salida", ch[g.output[0].name], size[g.output[0].name])
