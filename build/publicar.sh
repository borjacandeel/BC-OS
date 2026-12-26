#!/usr/bin/env bash
# Publica las imágenes en GitHub Releases: publicar.sh <versión> <carpeta con .iso, .zip y SHA256SUMS-*>
# Todo se sube a un borrador que nadie ve. Solo cuando están las dos arquitecturas y cada archivo publicado tiene la misma suma
# que aquí se hace visible: nunca hay una versión a medias. Sube solo lo que falta o ha cambiado y reintenta (un error suelto de
# GitHub no estropea nada); se puede repetir las veces que haga falta.
# «1.0.0» es una versión estable y pasa a ser la última; con apellido («1.1.0-beta»), una de prueba (prerelease).
# COMMIT: el código del que salen las imágenes (ahí se pone la etiqueta).
set -euo pipefail
shopt -s nullglob      # «solo ISO»: sin .zip, el patrón se quedaba tal cual y la publicación acababa en fallo
V="$1"; D="$2"; TAG="v$V"; R="${GITHUB_REPOSITORY:-borjacandeel/BC-OS}"; ESPERA="${ESPERA:-20}"; COMMIT="${COMMIT:-${GITHUB_SHA:-main}}"
AQUI="$(cd "$(dirname "$0")" && pwd)"
case "$V" in *-*) TIPO=(--prerelease --latest=false) ;; *) TIPO=(--prerelease=false --latest) ;; esac
no() { echo "::error::$*"; exit 1; }
for a in ARM64 x86_64; do [ -s "$D/BC-OS-$V-$a.iso" ] || no "falta BC-OS-$V-$a.iso: no se publica a medias"; done
(cd "$D" && cat SHA256SUMS-* >SHA256SUMS && sha256sum --quiet --check SHA256SUMS) || no "las sumas no cuadran con los archivos"
NOTAS="$(mktemp)"; trap 'rm -f "$NOTAS"' EXIT
sed "s/@VERSION@/$V/g" "$AQUI/RELEASE-NOTES.md" >"$NOTAS"
reintentar() { local i; for i in 1 2 3 4 5 6; do "$@" && return 0; echo "::warning::intento $i fallido: ${*:1:3}"; sleep $((i * ESPERA)); done; return 1; }
# Por la lista: los borradores no salen buscando por etiqueta
version() { gh api "repos/$R/releases?per_page=100" -q ".[]|select(.tag_name==\"$TAG\")|$1"; }
publicados() { version '.assets[]|select(.state=="uploaded")|.name+" "+.digest'; }
subir() { # se vuelve a mirar en cada intento: a veces GitHub da error pero el archivo sí ha llegado
  local f="$1" n s lista; n="$(basename "$f")"; s="$(sha256sum "$f" | cut -d' ' -f1)"
  lista="$(publicados)" || return 1
  if grep -qxF "$n sha256:$s" <<<"$lista"; then echo "ya está: $n"; return 0; fi
  gh release upload "$TAG" "$f" --clobber -R "$R" && echo "subido: $n"
}
crear() {
  local id; id="$(version .id)" || return 1
  [ -n "$id" ] || gh release create "$TAG" -R "$R" --draft --target "$COMMIT" --title "BC OS $V (ARM64 y x86_64)" --notes-file "$NOTAS"
}
reintentar crear || no "no se ha podido crear la versión"
archivos=("$D"/*.iso "$D"/*.zip "$D/SHA256SUMS")
for f in "${archivos[@]}"; do reintentar subir "$f" || no "no se ha podido subir $(basename "$f"); la versión sigue en borrador"; done
lista="$(publicados)"; echo "$lista"
for f in "${archivos[@]}"; do grep -qxF "$(basename "$f") sha256:$(sha256sum "$f" | cut -d' ' -f1)" <<<"$lista" || no "$(basename "$f") no está o no es el mismo; la versión sigue en borrador"; done
reintentar gh release edit "$TAG" -R "$R" --draft=false "${TIPO[@]}" --title "BC OS $V (ARM64 y x86_64)" --notes-file "$NOTAS" || no "todo está subido, pero no se ha podido hacer visible"
echo "publicada: $TAG"
