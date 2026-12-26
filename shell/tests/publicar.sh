#!/bin/bash
# publicar.sh <build/publicar.sh> — con un «gh» de mentira: una versión nunca se ve a medias
P=$1; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; mkdir "$T/bin" "$T/d"; mal=0
cat >"$T/bin/gh" <<'G'
#!/bin/bash
echo "$*" >>"$T/ordenes"
case "$1 $2" in
  api*) [ -f "$T/creada" ] || exit 0
        case "$*" in *'|.id') echo 7 ;; *) cat "$T/subidos" 2>/dev/null || true ;; esac ;;
  "release create") touch "$T/creada" ;;
  "release upload") [ "$(basename "$4")" = "$ROTO" ] && exit 1
                    s=$(sha256sum "$4" | cut -d' ' -f1); [ "$(basename "$4")" = "$OTRO" ] && s=0; echo "$(basename "$4") sha256:$s" >>"$T/subidos" ;;
esac
G
chmod +x "$T/bin/gh"; export T PATH="$T/bin:$PATH" ESPERA=0 COMMIT=abc123
prepara() { rm -rf "$T/creada" "$T/subidos" "$T/ordenes" "$T/d"; mkdir "$T/d"; for a in ARM64 x86_64; do echo "$a" >"$T/d/BC-OS-$1-$a.iso"; (cd "$T/d" && sha256sum "BC-OS-$1-$a.iso" >"SHA256SUMS-$a"); done; }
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
exit $mal
