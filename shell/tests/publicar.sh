#!/bin/bash
# publicar.sh <build/publicar.sh> — con un «gh» de mentira: una versión nunca se ve a medias
P=$1; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; mkdir "$T/bin" "$T/d"; mal=0
cat >"$T/bin/gh" <<'G'
#!/bin/bash
echo "$*" >>"$T/ordenes"
case "$1 $2" in
  api*) [ -f "$T/creada" ] || exit 0
        id="${4##*/}"; [ -z "${CORTA:-}" ] || [ "$(grep -c PATCH "$T/ordenes")" -lt "$CORTA" ] || [ "$3" != PATCH ] || exit 1   # se corta la red a mitad del cambio
        [ "$3" != PATCH ] || [ "$(grep -c PATCH "$T/ordenes")" != "${UNA:-}" ] || exit 1                                              # o falla una sola vez
        case "$*" in   # (cada archivo: nombre, suma y número, que es el nombre con el que subió y no cambia)
          *'-X PATCH'*) grep -q "^${6#name=} " "$T/subidos" && exit 1; sed -i "s|^[^ ]* \(.* $id\)\$|${6#name=} \1|" "$T/subidos" ;;
          *'-X DELETE'*) sed -i "/ $id\$/d" "$T/subidos" ;;
          *'|.draft') [ -f "$T/visible" ] && echo false || echo true ;;
          *'.assets[]|select(.name=='*) n="$*"; n="${n##*name==\"}"; n="${n%%\"*}"; sed -n "s/^$n .* //p" "$T/subidos" ;;
          *'|.id') echo 7 ;; *) cut -d' ' -f1,2 "$T/subidos" 2>/dev/null || true ;;
        esac ;;
  "release create") touch "$T/creada" ;;
  "release upload") [ "$(basename "$4")" = "$ROTO" ] && exit 1
                    s=$(sha256sum "$4" | cut -d' ' -f1); [ "$(basename "$4")" = "$OTRO" ] && s=0; n="$(basename "$4")"; echo "$n sha256:$s $n" >>"$T/subidos" ;;
esac
G
chmod +x "$T/bin/gh"; export T PATH="$T/bin:$PATH" ESPERA=0 COMMIT=abc123
prepara() { rm -rf "$T/visible" "$T/creada" "$T/subidos" "$T/ordenes" "$T/d"; mkdir "$T/d"; for a in ARM64 x86_64; do echo "$a" >"$T/d/BC-OS-$1-$a.iso"; (cd "$T/d" && sha256sum "BC-OS-$1-$a.iso" >"SHA256SUMS-$a"); done; }
es() { [ "$1" = "$2" ] || { echo "FALLO: $3"; mal=1; }; }
visible() { grep -c -- '--draft=false' "$T/ordenes" 2>/dev/null; }
prepara 1.0.0; bash "$P" 1.0.0 "$T/d" >"$T/log" 2>&1; es $? 0 "publicar una estable"
es "$(visible)" 1 "la estable se hace visible"; grep -q -- '--prerelease=false --latest ' "$T/ordenes"; es $? 0 "estable: última versión, no de prueba"
grep -q 'create v1.0.0 .*--draft --target abc123' "$T/ordenes"; es $? 0 "nace como borrador y en el código de las imágenes"
es "$(tail -1 "$T/ordenes" | cut -d' ' -f1,2)" "release edit" "se hace visible lo último"
prepara 1.1.0-beta; bash "$P" 1.1.0-beta "$T/d" >/dev/null 2>&1; grep -q -- '--prerelease --latest=false' "$T/ordenes"; es $? 0 "una beta sigue siendo de prueba"
prepara 1.0.0; rm "$T/d/BC-OS-1.0.0-ARM64.iso"; bash "$P" 1.0.0 "$T/d" >/dev/null 2>&1; es "$?$(cat "$T/ordenes" 2>/dev/null)" 1 "sin una arquitectura no se toca nada"
prepara 1.0.0; echo cambiada >"$T/d/BC-OS-1.0.0-x86_64.iso"; bash "$P" 1.0.0 "$T/d" >/dev/null 2>&1; es "$?$(cat "$T/ordenes" 2>/dev/null)" 1 "con una suma mala no se toca nada"
prepara 1.0.0; ROTO=BC-OS-1.0.0-x86_64.iso bash "$P" 1.0.0 "$T/d" >/dev/null 2>&1; es "$?$(visible)" 10 "si no sube un archivo, sigue en borrador"
prepara 1.0.0; OTRO=BC-OS-1.0.0-ARM64.iso bash "$P" 1.0.0 "$T/d" >/dev/null 2>&1; es "$?$(visible)" 10 "si lo publicado no es lo mismo, sigue en borrador"
# Cambiar los archivos de una versión que ya está a la vista: los mismos nombres, ninguno se borra antes de tener el nuevo y nada queda a medias
publicada() { prepara 1.0.0; touch "$T/creada" "$T/visible"; for f in BC-OS-1.0.0-ARM64.iso BC-OS-1.0.0-x86_64.iso SHA256SUMS; do echo "$f sha256:vieja $f"; done >"$T/subidos"; echo vdi >"$T/d/BC-OS-1.0.0-ARM64.vdi.zip"; (cd "$T/d" && sha256sum *.zip >>SHA256SUMS-ARM64); }
bien() { es "$(cut -d' ' -f1,2 "$T/subidos" | sort)" "$(cd "$T/d" && sha256sum *.iso *.zip SHA256SUMS | sed 's/^\([^ ]*\)  \(.*\)/\2 sha256:\1/' | sort)" "$1: están los nuevos y solo ellos"; }
publicada; bash "$P" 1.0.0 "$T/d" >"$T/log" 2>&1; es $? 0 "cambiar los archivos de una versión publicada"; bien "cambio"
[ "$(grep -n 'DELETE\|PATCH' "$T/ordenes" | head -n 1 | cut -d: -f1)" -gt "$(grep -n 'release upload' "$T/ordenes" | tail -n 1 | cut -d: -f1)" ]; es $? 0 "no se toca nada hasta que han subido todos"
grep -q 'release create\|release delete' "$T/ordenes" && { echo "FALLO: borra o crea la versión"; mal=1; }
publicada; ROTO=nuevo-BC-OS-1.0.0-x86_64.iso bash "$P" 1.0.0 "$T/d" >/dev/null 2>&1; es $? 1 "si uno no sube, falla"; es "$(grep -c 'sha256:vieja' "$T/subidos")$(grep -c 'PATCH\|DELETE' "$T/ordenes")" 30 "y lo publicado sigue igual"
publicada; UNA=2 bash "$P" 1.0.0 "$T/d" >/dev/null 2>&1; es $? 0 "si un cambio falla una vez, se repite"; bien "tras el fallo suelto"
grep -A1 'assets/nuevo-BC-OS-1.0.0-ARM64.iso -f name=BC-OS-1.0.0-ARM64.iso' "$T/ordenes" | grep -q 'assets/BC-OS-1.0.0-ARM64.iso -f name=BC-OS-1.0.0-ARM64.iso'; es $? 0 "y mientras tanto el viejo vuelve a su enlace"
publicada; CORTA=3 bash "$P" 1.0.0 "$T/d" >/dev/null 2>&1; es $? 1 "un corte a mitad del cambio se dice"; bash "$P" 1.0.0 "$T/d" >/dev/null 2>&1; es $? 0 "y repitiendo se arregla"; bien "tras el corte"
exit $mal
