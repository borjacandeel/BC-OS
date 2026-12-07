#!/usr/bin/env python3
"""Cursor de espera propio de BC OS (sustituye «wait» y «progress» de McMojave).

Rasteriza los fotogramas SVG de icons/mcmojave/espera/ y progreso/ (diseño original, ver LEEME.md de cada carpeta)
con rsvg-convert a los tamaños nominales del tema y escribe los Xcursor animados en McMojave-cursors/cursors.
Se ejecuta en el equipo de desarrollo (necesita rsvg-convert y Pillow); el resultado se sube al repositorio, así la
construcción de la imagen no depende de esas herramientas.

Uso: python3 icons/mcmojave/cursor-espera.py
"""
import io
import os
import re
import struct
import subprocess
import sys

from PIL import Image

AQUI = os.path.dirname(os.path.abspath(__file__))
DESTINO = os.path.join(AQUI, "McMojave-cursors", "cursors")
TAMANOS = [24, 30, 36, 48, 72, 96]          # nominales: los de McMojave más los grandes de «agitar el ratón»
BASE = 32                                   # los SVG se dibujan en 32×32 = nominal 24 (imagen = nominal × 4/3, como McMojave)


def leer_leeme(carpeta):
    """Punto caliente y milisegundos por fotograma del LEEME.md (valores por defecto si no se encuentran)."""
    hot, ms = None, 40
    try:
        t = open(os.path.join(carpeta, "LEEME.md"), encoding="utf-8").read()
    except OSError:
        return hot, ms
    m = re.search(r"hotspot[^0-9]*\(?\s*(\d+(?:[.,]\d+)?)\s*[,;]\s*(\d+(?:[.,]\d+)?)", t, re.I)
    if m:
        hot = (float(m.group(1).replace(",", ".")), float(m.group(2).replace(",", ".")))
    m = re.search(r"(\d+)\s*ms", t)
    if m:
        ms = int(m.group(1))
    return hot, ms


def rasterizar(svg, px):
    png = subprocess.run(["rsvg-convert", "-w", str(px), "-h", str(px), svg], check=True, capture_output=True).stdout
    return Image.open(io.BytesIO(png)).convert("RGBA")


def argb_premultiplicado(img):
    out = bytearray()
    for r, g, b, a in (img.get_flattened_data() if hasattr(img, "get_flattened_data") else img.getdata()):
        out += struct.pack("<I", (a << 24) | ((r * a // 255) << 16) | ((g * a // 255) << 8) | (b * a // 255))
    return bytes(out)


def escribir_xcursor(ruta, imagenes):
    """imagenes: [(tamaño nominal, Image, xhot, yhot, delay)] en orden de tamaño y fotograma."""
    cab, toc = 16, 12
    pos = cab + toc * len(imagenes)
    tabla, datos = b"", b""
    for nominal, img, xh, yh, delay in imagenes:
        w, h = img.size
        trozo = struct.pack("<9I", 36, 0xFFFD0002, nominal, 1, w, h, xh, yh, delay) + argb_premultiplicado(img)
        tabla += struct.pack("<3I", 0xFFFD0002, nominal, pos + len(datos))
        datos += trozo
    with open(ruta, "wb") as f:
        f.write(struct.pack("<4sIII", b"Xcur", cab, 0x10000, len(imagenes)) + tabla + datos)


def generar(nombre, carpeta, hot_defecto):
    svgs = sorted(os.path.join(carpeta, f) for f in os.listdir(carpeta) if f.endswith(".svg"))
    if not svgs:
        sys.exit(f"sin fotogramas en {carpeta}")
    hot, ms = leer_leeme(carpeta)
    hot = hot or hot_defecto
    imagenes = []
    for nominal in TAMANOS:
        px = round(nominal * 4 / 3)
        k = px / BASE
        for svg in svgs:
            imagenes.append((nominal, rasterizar(svg, px), round(hot[0] * k), round(hot[1] * k), ms))
    ruta = os.path.join(DESTINO, nombre)
    if os.path.islink(ruta):
        os.unlink(ruta)
    escribir_xcursor(ruta, imagenes)
    print(f"{nombre}: {len(svgs)} fotogramas × {len(TAMANOS)} tamaños, punto caliente {hot}, {ms} ms")


if __name__ == "__main__":
    generar("wait", os.path.join(AQUI, "espera"), (16, 16))
    generar("progress", os.path.join(AQUI, "progreso"), (4, 4))
