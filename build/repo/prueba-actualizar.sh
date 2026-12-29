#!/bin/sh
# Prueba de bc-actualizar con un pacman de mentira: sin red, sin root y sin tocar el equipo.
#   1. Un archivo que puso la imagen sin paquete y ahora llega en uno (Ghostty en ARM64) se adopta y la actualización sigue.
#   2. Un archivo que es de otro paquete no se pisa nunca.
#   3. Si no se puede actualizar, se dice y acaba con error (nunca «BC OS ya estaba al día»).
#   4. Si hay otra instalación en marcha, espera a que acabe (bc-turno) en vez de rendirse; un bloqueo sin dueño se quita.
# Uso: sh build/repo/prueba-actualizar.sh
set -eu
AQUI="$(cd "$(dirname "$0")" && pwd)"; T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT; mkdir "$T/bin"
fallo() { echo "FALLA: $1"; sed 's/^/    /' "$T/sale.txt" 2>/dev/null; exit 1; }
# Solo la parte que instala; lo de después toca el equipo de verdad (servicios, GRUB…). Rutas del sistema, a la carpeta de prueba
sed -n '1,/^systemd-tmpfiles --create/p' "$AQUI/bc-actualizar" | sed '$d' \
  | sed -e '/^\[ "\$(id -u)" = 0 \]/d' -e "s#/etc/pacman.conf#$T/pacman.conf#g; s#/var/cache/pacman#$T/cache#g; s#/usr/bin/ghostty#$T/ghostty#g; s#/var/lib/pacman/db.lck#$T/db.lck#g; s#/usr/lib/bc/bc-turno#$T/turno#g" > "$T/act"
grep -q '^instalar()' "$T/act" || fallo "no se encuentra la parte que instala"
echo 'echo "BC OS ya estaba al día"' >> "$T/act"; echo '[bc]' > "$T/pacman.conf"; mkdir -p "$T/cache/pkg"
cat > "$T/bin/pacman" <<'P'
#!/bin/sh
# HAY=archivos que ya existen (uno por línea, «ruta» o «ruta|dueño»); PAQ=lo que se instala
echo "$*" >> "$T/orden.txt"
case "$1" in
  -Q|-Syy|-Fy|-Si) exit 0 ;;
  -Qq) [ -n "${TIENE_BCOS:-}" ] ;  exit ;;
  -Qqo) exit 1 ;;
  -Flq) echo usr/bin/bc-shell; exit 0 ;;
  -S|-Su) ;;
  *) exit 0 ;;
esac
[ ! -e "$T/db.lck" ] || { echo "error: no se pudo bloquear la base de datos: El fichero ya existe" >&2; exit 1; }
[ -z "${ROTO:-}" ] || { echo "error: no se pudo realizar la operación (conexión)" >&2; exit 1; }
n=0; r=0; set -f
IFS='
'
for h in ${HAY:-}; do
  ruta="${h%%|*}"; de="${h#"$ruta"}"; de="${de#|}"; ok=0; q=0
  for a in "$@"; do
    if [ "$q" = 1 ]; then case "$ruta" in $a) ok=1 ;; esac; q=0; elif [ "$a" = --overwrite ]; then q=1; fi
  done
  [ "$ok" = 1 ] && continue; r=1
  if [ "${LC_ALL:-}" = C ]; then echo "ghostty: $ruta exists in filesystem${de:+ (owned by $de)}"
  else echo "ghostty: $ruta existe en el sistema de archivos${de:+ (es parte de $de)}"; fi
done
[ $r = 0 ] && echo "instalado: $*" | cut -c1-60; exit $r
P
for c in systemd-inhibit systemctl journalctl paccache bc-modulos; do printf '#!/bin/sh\nexit 1\n' > "$T/bin/$c"; done
printf '#!/bin/sh\nprintf "x x x x\\nx x x 9000000\\n"\n' > "$T/bin/df"; chmod +x "$T/bin"/*
corre() { : > "$T/orden.txt"; env T="$T" PATH="$T/bin:$PATH" "$@" sh "$T/act" > "$T/sale.txt" 2>&1; }

printf '#!/bin/sh\nBC_TURNO="%s" exec sh "%s"\n' "$T/db.lck" "$AQUI/../overlay/usr/lib/bc/bc-turno" > "$T/turno"; chmod +x "$T/turno"
ocupa() { ( exec 8>"$T/db.lck"; sleep "$1"; exec 8>&-; rm -f "$T/db.lck" ) & i=0; while [ ! -e "$T/db.lck" ] && [ $i -lt 50 ]; do sleep 0.1; i=$((i + 1)); done; }
SUELTOS='/usr/bin/ghostty
/usr/share/ghostty/themes/3024 Day
/opt/x/[raro]*.conf'
corre HAY="$SUELTOS" || fallo "un archivo suelto de la imagen para la actualización"
grep -q "se adoptan" "$T/sale.txt" || fallo "no dice que los adopta"
corre TIENE_BCOS=1 HAY="$SUELTOS" || fallo "lo mismo con bc-os ya instalado"
corre HAY="$SUELTOS
/usr/share/terminfo/g/ghostty|ncurses" && fallo "pisa un archivo de otro paquete"
grep -q "No se ha podido actualizar" "$T/sale.txt" || fallo "no avisa de que no ha podido"
grep -q "al día" "$T/sale.txt" && fallo "dice que está al día sin haber actualizado"
grep -q -- "--overwrite /usr/share/terminfo/g/ghostty" "$T/orden.txt" && fallo "pide pisar un archivo de ncurses"
corre HAY="/etc/passwd" && fallo "adopta archivos de /etc"
corre ROTO=1 && fallo "sin red acaba como si hubiera ido bien"
grep -q "al día" "$T/sale.txt" && fallo "sin red dice que está al día"
corre TIENE_BCOS=1 ROTO=1 && fallo "sin red y con bc-os, acaba como si hubiera ido bien"
corre || fallo "una actualización normal"
grep -q "segundo plano" "$T/sale.txt" && fallo "dice que espera sin tener a quién"
ocupa 3; corre || fallo "con otra instalación en marcha se rinde en vez de esperar"
[ "$(grep -c "segundo plano" "$T/sale.txt")" = 1 ] || fallo "no dice (una vez) que está esperando"
: > "$T/db.lck"; corre || fallo "un bloqueo que dejó un corte de luz para la actualización"
[ ! -e "$T/db.lck" ] && grep -q "a medias" "$T/sale.txt" || fallo "no quita el bloqueo sin dueño"
ocupa 4; BC_TURNO_MAX=2 corre && fallo "si no llega su turno, acaba como si hubiera ido bien"
grep -q "al día" "$T/sale.txt" && fallo "si no llega su turno, dice que está al día"; wait
: > "$T/ghostty"; chmod +x "$T/ghostty"
corre TIENE_BCOS=1 HAY="$SUELTOS" || fallo "adoptar Ghostty"
grep -q -- "^-S --noconfirm --needed ghostty" "$T/orden.txt" || fallo "Ghostty suelto no pasa a su paquete"
# En ARM64, bc-os no puede pedir ghostty: los actualizadores ya instalados (0.9.33 y anteriores) no saben adoptarlo
grep -q "\[ \"\$A\" = aarch64 \] || echo \"'ghostty'\"" "$AQUI/build-repo.sh" || fallo "bc-os vuelve a pedir ghostty en ARM64"
# El arranque sin texto llega a los equipos ya instalados: se añade una vez y no toca el modo seguro ni lo que ya está bien
E="$T/boot/loader/entries"; mkdir -p "$E"; sin="options root=UUID=1 rw madvise splash plymouth.ignore-serial-consoles lang=es_ES"
con="options root=UUID=1 rw madvise quiet splash loglevel=3 plymouth.ignore-serial-consoles lang=es_ES"
echo "$sin" > "$E/bcos.conf"; echo "$sin" | sed 's/ splash/ splash loglevel=3/' > "$E/bcos-2.conf"; echo "$con" > "$E/bcos-3.conf"; cp "$AQUI/../overlay/boot/loader/entries/bcos-seguro.conf" "$E/"
{ echo 'set -f'; sed -n '/^systemd-tmpfiles --create/,/^if \[ "\$(tema)/p' "$AQUI/bc-actualizar" | grep '^set ' || true; sed -n '/arranque-limpio ]; then/,/^fi/p' "$AQUI/bc-actualizar"; } | sed "s#/boot/#$T/boot/#g; s#/var/lib/bc#$T/bc#g" > "$T/texto"; grep -q "sed -i" "$T/texto" || fallo "no se encuentra lo del arranque sin texto"
sh "$T/texto"
for f in bcos bcos-2 bcos-3; do [ "$(cat "$E/$f.conf")" = "$con" ] || fallo "arranque con texto: $f: $(cat "$E/$f.conf")"; done
cmp -s "$E/bcos-seguro.conf" "$AQUI/../overlay/boot/loader/entries/bcos-seguro.conf" || fallo "toca el modo seguro"
echo "$sin" > "$E/bcos.conf"; sh "$T/texto"; [ "$(cat "$E/bcos.conf")" = "$sin" ] || fallo "lo vuelve a poner a quien lo quitó"
echo "bc-actualizar: bien"
