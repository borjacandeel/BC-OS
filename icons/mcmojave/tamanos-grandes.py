#!/usr/bin/env python3
"""Añade tamaños grandes (72 y 96 px) a los cursores XCursor de McMojave, ampliando los de 48 px (bilineal sobre
ARGB premultiplicado). Los usa «agitar el ratón para localizarlo»: el puntero crece un momento y XCursor solo sabe
elegir el tamaño más cercano que haya en el archivo (sin ellos se quedaba en 48). Sin dependencias (solo Python).
Uso: tamanos-grandes.py <carpeta cursors/ del tema>"""
import os
import struct
import sys

IMG = 0xFFFD0002
NUEVOS = (72, 96)


def leer(ruta):
    d = open(ruta, "rb").read()
    if d[:4] != b"Xcur":
        return None
    ntoc = struct.unpack_from("<I", d, 12)[0]
    imgs, otros = [], []
    for i in range(ntoc):
        tipo, sub, pos = struct.unpack_from("<III", d, 16 + i * 12)
        if tipo == IMG:
            _, _, _, _, w, h, xh, yh, delay = struct.unpack_from("<9I", d, pos)
            px = struct.unpack_from("<%dI" % (w * h), d, pos + 36)
            imgs.append({"size": sub, "w": w, "h": h, "xh": xh, "yh": yh, "delay": delay, "px": px})
        else:
            hsz = struct.unpack_from("<I", d, pos)[0]
            ln = struct.unpack_from("<I", d, pos + 16)[0] if tipo == 0xFFFE0001 else 0
            otros.append((tipo, sub, d[pos:pos + hsz + ln]))
    return imgs, otros


def ampliar(im, n):
    f = n / im["size"]
    w, h = max(1, round(im["w"] * f)), max(1, round(im["h"] * f))
    sw, sh, src = im["w"], im["h"], im["px"]
    out = [0] * (w * h)
    for y in range(h):
        fy = min(max((y + 0.5) / f - 0.5, 0), sh - 1)
        y0 = int(fy); y1 = min(y0 + 1, sh - 1); ty = fy - y0
        for x in range(w):
            fx = min(max((x + 0.5) / f - 0.5, 0), sw - 1)
            x0 = int(fx); x1 = min(x0 + 1, sw - 1); tx = fx - x0
            a, b, c, e = src[y0 * sw + x0], src[y0 * sw + x1], src[y1 * sw + x0], src[y1 * sw + x1]
            v = 0
            for s in (24, 16, 8, 0):
                ca, cb, cc, ce = (a >> s) & 255, (b >> s) & 255, (c >> s) & 255, (e >> s) & 255
                top = ca + (cb - ca) * tx
                bot = cc + (ce - cc) * tx
                v |= min(255, int(round(top + (bot - top) * ty))) << s
            out[y * w + x] = v
    return {"size": n, "w": w, "h": h, "xh": min(w - 1, round(im["xh"] * f)), "yh": min(h - 1, round(im["yh"] * f)),
            "delay": im["delay"], "px": out}


def escribir(ruta, imgs, otros):
    trozos = [(t, s, b) for t, s, b in otros]
    for im in imgs:
        cab = struct.pack("<9I", 36, IMG, im["size"], 1, im["w"], im["h"], im["xh"], im["yh"], im["delay"])
        trozos.append((IMG, im["size"], cab + struct.pack("<%dI" % len(im["px"]), *im["px"])))
    pos = 16 + 12 * len(trozos)
    toc, cuerpo = b"", b""
    for t, s, b in trozos:
        toc += struct.pack("<III", t, s, pos)
        pos += len(b)
        cuerpo += b
    tmp = ruta + ".tmp"
    with open(tmp, "wb") as f:
        f.write(b"Xcur" + struct.pack("<III", 16, 0x10000, len(trozos)) + toc + cuerpo)
    os.replace(tmp, ruta)


def main(carpeta):
    hechos = 0
    for n in sorted(os.listdir(carpeta)):
        ruta = os.path.join(carpeta, n)
        if os.path.islink(ruta) or not os.path.isfile(ruta):
            continue
        r = leer(ruta)
        if not r:
            continue
        imgs, otros = r
        tams = {im["size"] for im in imgs}
        base = max(tams)
        # Los animados (espera, progreso) se quedan como están: muchos fotogramas grandes pesarían demasiado
        if all(t in tams for t in NUEVOS) or sum(1 for im in imgs if im["size"] == base) > 1:
            continue
        extra = [ampliar(im, t) for t in NUEVOS if t not in tams for im in imgs if im["size"] == base]
        escribir(ruta, imgs + extra, otros)
        hechos += 1
    print("Cursores con tamaños grandes: %d" % hechos)


if __name__ == "__main__":
    main(sys.argv[1])
