#!/usr/bin/env bash
# Tema de iconos MacOS-Like-Dark (Scrimas/MacOS-Like, GPL-3.0, sobre MacTahoe de vinceliuice): solo las carpetas escalables.
# Va ya hecho en build/iconos/MacOS-Like-Dark.tar.xz (son SVG: el archivo es su propio código fuente, con COPYING y AUTHORS):
# antes se descargaba al construir, su autor reescribió el historial y las imágenes salían sin estos iconos.
#   build-icons-maclike.sh <rootfs>       lo pone en la imagen
#   build-icons-maclike.sh --rehacer      vuelve a hacer el archivo desde COMMIT (git, python3 con Pillow y rsvg-convert)
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"; TAR="$HERE/iconos/MacOS-Like-Dark.tar.xz"
COMMIT="838dfd392b24d2e5886b6618bee63f84328baa52"
if [ "${1:?uso: $0 <rootfs> | --rehacer}" != --rehacer ]; then
  R="$1"; mkdir -p "$R/usr/share/icons"; rm -rf "$R/usr/share/icons/MacOS-Like-Dark"
  tar -xJf "$TAR" --no-same-owner -C "$R/usr/share/icons"
  for f in index.theme devices/scalable/drive-harddisk.svg places/scalable/folder.svg mimes/scalable/text-x-generic.svg; do
    [ -s "$R/usr/share/icons/MacOS-Like-Dark/$f" ] || { echo "Falta $f en el tema de iconos"; exit 1; }; done
  echo "MacOS-Like-Dark instalado ($(du -sh "$R/usr/share/icons/MacOS-Like-Dark" | cut -f1))"; exit
fi
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
# (por su identificador y no por rama: vale aunque ya no esté en el historial)
git init -q "$W/src"; git -C "$W/src" fetch -q --depth 1 https://github.com/Scrimas/MacOS-Like "$COMMIT"
git -C "$W/src" checkout -q FETCH_HEAD
( cd "$W/src" && XDG_DATA_HOME="$W/out" XDG_CONFIG_HOME="$W/cfg" ./setup.sh --inherits-dark Qogir,hicolor --inherits-light Qogir,hicolor >"$W/setup.log" 2>&1 ) || { tail -20 "$W/setup.log"; exit 1; }
SRC="$W/out/icons/MacOS-Like-Dark"; DST="$W/MacOS-Like-Dark"; mkdir -p "$DST"
DIRS="apps/scalable apps/symbolic places/scalable places/symbolic mimes/scalable devices/scalable status/symbolic actions/symbolic categories/symbolic"
for d in $DIRS; do [ -d "$SRC/$d" ] && { mkdir -p "$DST/$d"; cp -a "$SRC/$d/." "$DST/$d/"; }; done
cp "$SRC/COPYING" "$SRC/AUTHORS" "$DST/"
{
  printf '[Icon Theme]\nName=MacOS-Like-Dark\nComment=MacOS-Like (Scrimas) sobre MacTahoe (vinceliuice), GPL-3.0 — subconjunto escalable de BC OS\nInherits=Qogir,hicolor\nExample=folder\n\nDirectories='
  first=1; for d in $DIRS; do [ -d "$DST/$d" ] || continue; [ $first = 1 ] || printf ','; printf '%s' "$d"; first=0; done; printf '\n'
  for d in $DIRS; do [ -d "$DST/$d" ] || continue
    printf '\n[%s]\nSize=%s\nMinSize=8\nMaxSize=512\nType=Scalable\n' "$d" "$( [ "${d#*/}" = symbolic ] && echo 16 || echo 48 )"; done
} > "$DST/index.theme"
mkdir -p "$HERE/iconos"; tar --sort=name --owner=0 --group=0 --numeric-owner --mtime='2026-11-03 00:00Z' -C "$W" -cf - MacOS-Like-Dark | xz -9e -T0 > "$TAR"
echo "Hecho: $TAR ($(du -h "$TAR" | cut -f1))"
