#!/bin/sh
# prueba-inactividad.sh — en la sesión de la ISO no se bloquea ni se duerme el equipo (se puede estar instalando); en un
# sistema instalado, sí se bloquea al apagar la pantalla. Con un swayidle de mentira: no toca el equipo.
set -eu
AQUI="$(cd "$(dirname "$0")/../overlay/usr/bin" && pwd)"; T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT; mkdir -p "$T/bin" "$T/c"
printf '#!/bin/sh\nprintf "%%s\\n" "$@" > "%s/sale"\nexec sleep 5\n' "$T" > "$T/bin/swayidle"; chmod +x "$T/bin/swayidle"
va() { rm -f "$T/sale"; env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE PATH="$T/bin:$PATH" XDG_CONFIG_HOME="$T/c" BC_CMDLINE="$1" timeout 2 sh "$AQUI/bc-idle" >/dev/null 2>&1 || true; }
# Las líneas de arranque, las de verdad: la de build/mkiso.sh y la que escribe el instalador
sed -n 's/^OPTS="\(.*\)"$/\1/p' "$AQUI/../../../mkiso.sh" > "$T/iso"; [ -s "$T/iso" ] || { echo "FALLA: no encuentro la línea de arranque de la ISO"; exit 1; }
echo "root=UUID=1234 rw quiet splash loglevel=3" > "$T/disco"
va "$T/iso"; [ ! -e "$T/sale" ] || { echo "FALLA: en la ISO se vigila la inactividad"; exit 1; }
va "$T/disco"; grep -q 'bc-ctl lock' "$T/sale" || { echo "FALLA: instalado, no se bloquea al apagar la pantalla"; exit 1; }
# Uno que quedó de una sesión cerrada a lo bruto se va cuando entra el nuevo
corre() { env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE PATH="$T/bin:$PATH" XDG_CONFIG_HOME="$T/c" BC_CMDLINE="$T/disco" "$AQUI/bc-idle" >/dev/null 2>&1 & }
corre; v=$!; sleep 1; corre; n=$!; sleep 1; kill -0 "$n" || { echo "FALLA: el nuevo no sigue"; exit 1; }
i=0; while kill -0 "$v" 2>/dev/null; do i=$((i + 1)); [ $i -lt 25 ] || { kill "$n"; echo "FALLA: el de antes sigue vigilando"; exit 1; }; sleep 1; done; kill "$n"
echo "Inactividad: bien"
