#!/usr/bin/env bash
# Borra de la release del repositorio [bc] los paquetes viejos (GitHub limita una release a 1000 archivos).
# Uso: prune-release.sh <etiqueta> <carpeta-del-repo-nuevo> [--conservar-publicado]
# Con --conservar-publicado también se conservan los paquetes de la base de datos que hay publicada ahora
# (se ejecuta antes de subir: los equipos que actualicen mientras tanto siguen encontrando sus paquetes).
set -euo pipefail
TAG="$1"; DIR="$2"; MODE="${3:-}"
REPO="${GITHUB_REPOSITORY:?}"
keep="$(mktemp)"; trap 'rm -f "$keep"' EXIT
ls "$DIR" > "$keep"
if [ "$MODE" = --conservar-publicado ]; then
  t="$(mktemp -d)"
  if gh release download "$TAG" --repo "$REPO" --pattern bc.db.tar.gz --dir "$t" 2>/dev/null; then
    bsdtar -xOf "$t/bc.db.tar.gz" | awk '/^%FILENAME%$/{getline; print; print $0 ".sig"}' >> "$keep"
  fi
  rm -rf "$t"
fi
gh api "repos/$REPO/releases/tags/$TAG" --jq '.assets[] | "\(.id) \(.name)"' 2>/dev/null | while read -r id name; do
  case "$name" in bc.db*|bc.files*) continue ;; esac
  grep -qxF "$name" "$keep" && continue
  gh api -X DELETE "repos/$REPO/releases/assets/$id" >/dev/null && echo "borrado $name"
done
echo "Release $TAG limpia"
