#!/usr/bin/env bash
# Paquetes de otros autores que van en [bc] sin modificar (externos.txt: versión y suma SHA-256 fijadas a mano).
#   externos.sh <arquitectura> <carpeta de salida> [carpeta con los ya publicados]   deja ahí los paquetes comprobados
#   externos.sh --nueva <nombre> <versión>                                           cambia la versión en externos.txt
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"; L="${BC_EXTERNOS:-$HERE/externos.txt}"
if [ "${1:-}" = --nueva ]; then
  n="${2:?nombre}"; v="${3:?versión}"
  case "$n$v" in *[!A-Za-z0-9.-]*) echo "nombre o versión no válidos" >&2; exit 1 ;; esac
  base="$(awk -v n="$n" '$1 == n { sub(/\/releases\/.*/, "", $5); print $5; exit }' "$L")"; [ -n "$base" ] || { echo "$n no está en externos.txt" >&2; exit 1; }
  sumas="$(curl -fsSL -m 60 "$base/releases/download/v$v/SHA256SUMS.txt")"; t="$(mktemp)"
  while read -r a b m s u; do
    if [ "$a" = "$n" ]; then
      f="$n-$v-linux-$m.pkg.tar.zst"; s="$(printf '%s\n' "$sumas" | awk -v f="$f" '{ g = $2; sub(/^\*/, "", g); if (g == f) print $1 }')"
      [ ${#s} = 64 ] || { echo "no hay suma de $f" >&2; rm -f "$t"; exit 1; }
      echo "$n $v $m $s $base/releases/download/v$v/$f"
    else echo "$a${b:+ $b}${m:+ $m}${s:+ $s}${u:+ $u}"; fi
  done < "$L" > "$t"
  cat "$t" > "$L"; rm -f "$t"; echo "$n $v"; exit 0
fi
A="${1:?arquitectura}"; OUT="${2:?salida}"; CACHE="${3:-/nonexistent}"; mkdir -p "$OUT"
bien() { [ -f "$1" ] && [ "$(sha256sum "$1" | cut -c1-64)" = "$2" ]; }
while read -r n v m s u; do
  case "$n" in ''|'#'*) continue ;; esac
  [ "$m" = "$A" ] || continue
  f="${u##*/}"
  if bien "$CACHE/$f" "$s"; then cp "$CACHE/$f" "$OUT/$f"; echo "= $n $v ya publicado"; continue; fi
  if curl -fsSL --retry 4 --retry-delay 5 -m 900 -o "$OUT/$f.part" "$u" && bien "$OUT/$f.part" "$s"; then mv "$OUT/$f.part" "$OUT/$f"; echo "+ $n $v"; continue; fi
  rm -f "$OUT/$f.part"
  # Sin conexión con el autor (o la suma no cuadra): se queda la versión que ya había en [bc], firmada y comprobada
  p="$(ls "$CACHE/$n"-[0-9]*-linux-"$A".pkg.tar.zst 2>/dev/null | sort -V | tail -1 || true)"
  if [ -n "$p" ]; then cp "$p" "$OUT/"; echo "::warning::$n $v no se ha podido bajar o su suma no cuadra: sigue ${p##*/}"
  else echo "::warning::$n $v no se ha podido bajar o su suma no cuadra: [bc] sale sin él"; fi
done < "$L"
