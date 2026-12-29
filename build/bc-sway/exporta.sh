#!/usr/bin/env bash
# exporta.sh <árbol de sway con wlroots dentro> — recoge aquí lo cambiado al trabajar en él (el árbol lo deja listo «BC_SWAY_GIT=1 arbol.sh»)
set -euo pipefail
T="$(realpath "${1:?uso: $0 <árbol>}")"; cd "$(dirname "$0")"
# La base tiene que ser la de sway, no la de BC: si no, el parche saldría solo con lo último y se perdería el resto
if git -C "$T" grep -q "'bc.c'" base -- sway/meson.build; then echo "la base de $T ya lleva lo de BC: prepáralo con BC_SWAY_GIT=1 arbol.sh" >&2; exit 1; fi
cp "$T/sway/bc.c" bc.c; cp "$T/sway/bc_menu.c" bc_menu.c; cp "$T/include/sway/bc.h" bc.h; cp "$T/protocols/appmenu.xml" appmenu.xml
git -C "$T" diff base -- . ':!sway/bc.c' ':!sway/bc_menu.c' ':!protocols/appmenu.xml' ':!include/sway/bc.h' ':!subprojects' > sway.patch
git -C "$T/subprojects/wlroots" diff base > wlroots.patch
wc -l bc.c bc_menu.c bc.h sway.patch wlroots.patch
