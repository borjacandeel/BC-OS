#!/usr/bin/env python3
"""Construye BC-cursors, el tema de punteros propio de BC OS (redondeado, como el de macOS 27), desde los SVG de esta carpeta.

Cada SVG (32×32 = nominal 24) se rasteriza con rsvg-convert a los tamaños nominales de TAMANOS y se escribe como Xcursor en
BC-cursors/cursors, con todos los nombres que piden las apps (CSS, X11 y los «hash» antiguos). En BC-cursors/svg van los
dibujos: con ellos el escritorio hace el puntero de otro color (Ajustes ▸ Accesibilidad ▸ Puntero). El resultado se sube al
repositorio, así la imagen y los paquetes no dependen de estas herramientas.

Uso: python3 icons/cursores/construir.py
"""
import importlib.util
import json
import os
import shutil
from concurrent.futures import ThreadPoolExecutor

AQUI = os.path.dirname(os.path.abspath(__file__))
_s = importlib.util.spec_from_file_location("espera", os.path.join(AQUI, "..", "mcmojave", "cursor-espera.py"))
X = importlib.util.module_from_spec(_s)
_s.loader.exec_module(X)
DESTINO = os.path.join(AQUI, "BC-cursors")

# dibujo: nombres que lo usan
NOMBRES = {
    "default": "arrow left_ptr top_left_arrow wayland-cursor x-cursor X_cursor",
    "right_ptr": "draft_large draft_small", "center_ptr": "", "context-menu": "dnd-ask",
    "alias": "link dnd-link 3085a0e285430894940527032f8b26df 640fb0e74195791501fd1ed57b41487f a2a266d0498c3104214a47bd64ab0fc8",
    "copy": "dnd-copy 1081e37283d90000800003c07f3ef6bf 6407b0e94181790501fd1e167b474872 b66166c04f8c3109214a4fbd64a50fc8",
    "help": "left_ptr_help question_arrow whats_this 5c6cd98b3f3ebcb1f9c7f1c204630408 d9ce0ab605698f320427677b458ad60b",
    "no-drop": "forbidden", "not-allowed": "circle crossed_circle pirate 03b6e0fcb3499374a867c041f52298f0",
    "pointer": "hand1 hand2 pointing_hand 9d800788f1b08800ae810202380a0822 e29285e634086352946a0e7090d73106",
    "openhand": "grab", "dnd-no-drop": "",
    "dnd-move": "closedhand grabbing move dnd-none 4498f0e0c1937ffe01fd06f973665830 9081237383d90e509aa00f00170e968f fcf21c00b30f7e3f83fe0dfd12e71cff",
    "text": "ibeam xterm", "vertical-text": "", "crosshair": "cross tcross", "cell": "plus", "pencil": "draft", "color-picker": "",
    "size_hor": "ew-resize e-resize w-resize h_double_arrow sb_h_double_arrow left_side right_side 028006030e0e7ebffc7f7070c0600140",
    "size_ver": "ns-resize n-resize s-resize v_double_arrow sb_v_double_arrow double_arrow top_side bottom_side 00008160000006810000408080010102",
    "size_bdiag": "nesw-resize ne-resize sw-resize bottom_left_corner top_right_corner ll_angle ur_angle fd_double_arrow",
    "size_fdiag": "nwse-resize nw-resize se-resize bottom_right_corner top_left_corner lr_angle ul_angle bd_double_arrow",
    "col-resize": "split_h 14fef782d02440884392942c11205230", "row-resize": "split_v 2870a09082c103050810ffdffffe0204",
    "fleur": "size_all all-resize", "all-scroll": "", "zoom-in": "", "zoom-out": "",
    "up-arrow": "sb_up_arrow", "down-arrow": "sb_down_arrow", "left-arrow": "sb_left_arrow", "right-arrow": "sb_right_arrow",
    # De BC OS, como los de macOS: al sacar algo del Dock, al capturar la pantalla o una ventana, y al llegar al tope
    "desaparecer": "", "captura": "", "camara": "", "w-only": "", "e-only": "", "n-only": "", "s-only": "",
}
PROGRESO = "half-busy left_ptr_watch 00000000000000020006000e7e9ffc3f 08e8e1c95fe2fc01f976f1e063a24ccd 3ecb610c1bf2410f44200f48c40d3599"


def cuadros(svgs, hot, ms):
    out = []
    for nominal in X.TAMANOS:
        px = round(nominal * 4 / 3)
        k = px / X.BASE
        out += [(nominal, X.rasterizar(s, px), round(hot[0] * k), round(hot[1] * k), ms) for s in svgs]
    return out


def main():
    puntos = json.load(open(os.path.join(AQUI, "puntos.json"), encoding="utf-8"))
    shutil.rmtree(DESTINO, ignore_errors=True)
    cur, svg = os.path.join(DESTINO, "cursors"), os.path.join(DESTINO, "svg")
    os.makedirs(cur), os.makedirs(svg)
    dibujos = sorted(f[:-4] for f in os.listdir(AQUI) if f.endswith(".svg"))
    assert set(dibujos) == set(NOMBRES), set(dibujos) ^ set(NOMBRES)

    def uno(n):
        X.escribir_xcursor(os.path.join(cur, n), cuadros([os.path.join(AQUI, n + ".svg")], puntos[n], 0))
        shutil.copy(os.path.join(AQUI, n + ".svg"), svg)

    with ThreadPoolExecutor(4) as ex:
        list(ex.map(uno, dibujos))
    pg = os.path.join(AQUI, "progreso")
    pasos = sorted(os.path.join(pg, f) for f in os.listdir(pg) if f.endswith(".svg"))
    X.escribir_xcursor(os.path.join(cur, "progress"), cuadros(pasos, puntos["progreso"], 40))
    for f in pasos:
        shutil.copy(f, svg)
    json.dump(puntos, open(os.path.join(svg, "puntos.json"), "w", encoding="utf-8"), separators=(",", ":"))
    shutil.copy(os.path.join(X.DESTINO, "wait"), os.path.join(cur, "wait"))       # la rueda de espera: diseño propio, el mismo
    enlaces = dict(NOMBRES, progress=PROGRESO, wait="watch")
    for dibujo, nombres in enlaces.items():
        for n in nombres.split():
            assert not os.path.lexists(os.path.join(cur, n)), n
            os.symlink(dibujo, os.path.join(cur, n))
    with open(os.path.join(DESTINO, "index.theme"), "w", encoding="utf-8") as f:
        f.write("[Icon Theme]\nName=BC OS\nComment=Punteros de BC OS\nInherits=Adwaita\n")
    antes = os.listdir(X.DESTINO)
    faltan = [n for n in antes if not os.path.lexists(os.path.join(cur, n))]
    print(f"{len(dibujos) + 2} punteros, {len(os.listdir(cur))} nombres; del tema anterior faltan: {faltan or 'ninguno'}")


if __name__ == "__main__":
    main()
