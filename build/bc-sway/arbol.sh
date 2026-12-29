#!/usr/bin/env bash
# arbol.sh <carpeta> — baja sway y wlroots (versiones y huellas fijas), les pone lo de BC y deja <carpeta> lista para compilar
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"; T="${1:?uso: $0 <carpeta>}"; C="${BC_SWAY_FUENTES:-$(mktemp -d)}"; mkdir -p "$C"
SWAY=1.12 WLR=0.20.3
baja() { # baja <archivo> <sha256> <url>
  [ -f "$C/$1" ] && echo "$2  $C/$1" | sha256sum -c --quiet - 2>/dev/null && return
  curl -fsSL --retry 4 --retry-delay 5 -o "$C/$1.parte" "$3"
  echo "$2  $C/$1.parte" | sha256sum -c --quiet -; mv "$C/$1.parte" "$C/$1"
}
baja "sway-$SWAY.tgz" a7b1becc217433c11c6284d36bcea0687b87b77b0ed26a384565292ec321f2b1 "https://github.com/swaywm/sway/releases/download/$SWAY/sway-$SWAY.tar.gz"
baja "wlroots-$WLR.tgz" 461111b1642392c274d09b661147ed53e71e557c096ff63c9ff1ee1831b9fb62 "https://gitlab.freedesktop.org/wlroots/wlroots/-/releases/$WLR/downloads/wlroots-$WLR.tar.gz"
rm -rf "$T"; mkdir -p "$T/subprojects/wlroots"
tar -xzf "$C/sway-$SWAY.tgz" -C "$T" --strip-components=1
tar -xzf "$C/wlroots-$WLR.tgz" -C "$T/subprojects/wlroots" --strip-components=1
# Para trabajar en él: BC_SWAY_GIT=1 marca como «base» lo que publican sway y wlroots, y «exporta.sh» saca lo cambiado
if [ -n "${BC_SWAY_GIT:-}" ]; then
  for g in "$T/subprojects/wlroots" "$T"; do
    git -C "$g" init -q; [ "$g" = "$T" ] && echo /subprojects/wlroots >> "$g/.git/info/exclude"
    git -C "$g" add -A; git -C "$g" -c user.name=bc -c user.email=bc@bc -c commit.gpgsign=false commit -qm base; git -C "$g" tag base
  done
fi
patch -s -d "$T" -p1 < "$HERE/sway.patch"
patch -s -d "$T/subprojects/wlroots" -p1 < "$HERE/wlroots.patch"
cp "$HERE/bc.c" "$HERE/bc_menu.c" "$T/sway/"; cp "$HERE/appmenu.xml" "$T/protocols/"; cp "$HERE/bc.h" "$T/include/sway/bc.h"
