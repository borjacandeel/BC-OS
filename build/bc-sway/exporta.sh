#!/usr/bin/env bash
# exporta.sh <árbol de sway con wlroots dentro> — recoge aquí lo cambiado al trabajar en él (el árbol lo deja listo «arbol.sh»)
set -euo pipefail
cd "$(dirname "$0")"; T="$(realpath "${1:?uso: $0 <árbol>}")"
cp "$T/sway/bc.c" bc.c; cp "$T/sway/bc_menu.c" bc_menu.c; cp "$T/include/sway/bc.h" bc.h; cp "$T/protocols/appmenu.xml" appmenu.xml
git -C "$T" diff base -- . ':!sway/bc.c' ':!sway/bc_menu.c' ':!protocols/appmenu.xml' ':!include/sway/bc.h' ':!subprojects' > sway.patch
git -C "$T/subprojects/wlroots" diff base > wlroots.patch
wc -l bc.c bc_menu.c bc.h sway.patch wlroots.patch
