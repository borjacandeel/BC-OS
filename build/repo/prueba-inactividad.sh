#!/bin/sh
# prueba-inactividad.sh — en la sesión de la ISO no se bloquea ni se duerme el equipo (se puede estar instalando); en un
# sistema instalado, sí se bloquea al apagar la pantalla. Con un swayidle de mentira: no toca el equipo.
set -eu
AQUI="$(cd "$(dirname "$0")/../overlay/usr/bin" && pwd)"; T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT; mkdir -p "$T/bin" "$T/iso" "$T/c"
printf '#!/bin/sh\nprintf "%%s\\n" "$@" > "%s/sale"\nexec sleep 5\n' "$T" > "$T/bin/swayidle"; chmod +x "$T/bin/swayidle"
va() { rm -f "$T/sale"; env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE PATH="$T/bin:$PATH" XDG_CONFIG_HOME="$T/c" BC_LIVE="$1" timeout 2 sh "$AQUI/bc-idle" >/dev/null 2>&1 || true; }
va "$T/iso"; [ ! -e "$T/sale" ] || { echo "FALLA: en la ISO se vigila la inactividad"; exit 1; }
va "$T/no-hay"; grep -q 'bc-ctl lock' "$T/sale" || { echo "FALLA: instalado, no se bloquea al apagar la pantalla"; exit 1; }
echo "Inactividad: bien"
