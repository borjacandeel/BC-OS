#!/usr/bin/env bash
# Publica las imágenes en GitHub Releases: publicar.sh <versión> <carpeta con .iso, .zip y SHA256SUMS-*>
# Sube solo lo que falta o ha cambiado (compara el sha256 que da GitHub) y reintenta: un error suelto de sus servidores
# ya no deja la versión a medias ni borra lo que ya estaba bien. Se puede repetir las veces que haga falta.
set -euo pipefail
shopt -s nullglob      # «solo ISO»: sin .zip, el patrón se quedaba tal cual y la publicación acababa en fallo
V="$1"; D="$2"; TAG="v$V"; R="${GITHUB_REPOSITORY:-borjacandeel/BC-OS}"; ESPERA="${ESPERA:-20}"
AQUI="$(cd "$(dirname "$0")" && pwd)"
NOTAS="$(mktemp)"; trap 'rm -f "$NOTAS"' EXIT
sed "s/@VERSION@/$V/g" "$AQUI/RELEASE-NOTES.md" >"$NOTAS"
cat "$D"/SHA256SUMS-* >"$D/SHA256SUMS"
reintentar() { local i; for i in 1 2 3 4 5 6; do "$@" && return 0; echo "::warning::intento $i fallido: ${*:1:3}"; sleep $((i * ESPERA)); done; return 1; }
publicados() { gh api "repos/$R/releases/tags/$TAG" -q '.assets[]|select(.state=="uploaded")|.name+" "+.digest'; }
subir() { # se vuelve a mirar en cada intento: a veces GitHub da error pero el archivo sí ha llegado
  local f="$1" n s lista; n="$(basename "$f")"; s="$(sha256sum "$f" | cut -d' ' -f1)"
  lista="$(publicados)" || return 1
  if grep -qxF "$n sha256:$s" <<<"$lista"; then echo "ya está: $n"; return 0; fi
  gh release upload "$TAG" "$f" --clobber -R "$R" && echo "subido: $n"
}
crear() {
  if gh release view "$TAG" -R "$R" >/dev/null 2>&1; then
    gh release edit "$TAG" -R "$R" --prerelease --title "BC OS $V (ARM64 y x86_64)" --notes-file "$NOTAS"
  else
    gh release create "$TAG" -R "$R" --prerelease --target "${GITHUB_SHA:-main}" --title "BC OS $V (ARM64 y x86_64)" --notes-file "$NOTAS"
  fi
}
reintentar crear
imagenes=("$D"/*.iso "$D"/*.zip); ((${#imagenes[@]})) || { echo "::error::no hay imágenes en $D"; exit 1; }
for f in "${imagenes[@]}" "$D/SHA256SUMS"; do reintentar subir "$f"; done
lista="$(publicados)"; echo "$lista"
for f in "${imagenes[@]}"; do grep -qF "$(basename "$f") sha256:" <<<"$lista" || { echo "::error::falta $(basename "$f")"; exit 1; }; done
