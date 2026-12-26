#!/usr/bin/env bash
# sesion.sh <bc-session> — entrar en el escritorio sin acabar otra vez en el login, con un sway de mentira:
#   · la forma de hablar con la gráfica sale de la gráfica que hay, no de los módulos cargados;
#   · si no se enciende ninguna pantalla (y hay monitor), se prueba de otra manera, y al final con lo de fábrica;
#   · sin monitor no se cierra nada; el panel deja de relanzarse cuando el compositor ya no está.
set -u
S=$(readlink -f "$1"); T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; mal=0
mkdir -p "$T/bin" "$T/run"
pon() { printf '#!/bin/sh\n%s\n' "$2" > "$T/bin/$1"; chmod +x "$T/bin/$1"; }
pon systemd-detect-virt 'exit 0'; pon bc-wm-mode ':'; pon eglinfo ':'; pon notify-send ':'
pon lsmod 'echo "vmwgfx 1 0"'
pon sway 'echo "${WLR_DRM_NO_ATOMIC:-0} ${WLR_NO_HARDWARE_CURSORS:-0} $2" >> $T/veces; sh "$S" --pantalla; [ -e $T/run/bc-sin-pantalla ] && exit 0; [ -e $T/muere ] && exit 139; exit 0'
# Pantalla encendida solo si se habla como «$T/vale» dice (atómico = 0, clásico = 1)
pon swaymsg '[ -e $T/muerto ] && exit 1; case "$*" in *get_outputs*) if [ "${WLR_DRM_NO_ATOMIC:-0}" = "$(cat $T/vale)" ]; then echo "\"active\": true"; else echo "\"active\": false"; fi ;; esac'
pon sleep ':'; pon bc-shell 'echo x >> $T/paneles; : > $T/muerto'
export S T
entra() { # entra <controlador> <monitor> <vale>  → veces que ha arrancado sway y cómo
  rm -rf "$T/sys" "$T/veces" "$T/run/"*; mkdir -p "$T/sys/class/drm/card0/device" "$T/sys/class/drm/card0-Virtual-1" "$T/sys/drv/$1"
  ln -s "$T/sys/drv/$1" "$T/sys/class/drm/card0/device/driver"; echo "$2" > "$T/sys/class/drm/card0-Virtual-1/status"; echo "$3" > "$T/vale"
  env -i PATH="$T/bin:/usr/bin:/bin" HOME="$T" XDG_RUNTIME_DIR="$T/run" BC_SYS="$T/sys" BC_SWAY_BIN="${BCS:-/no}" S="$S" T="$T" sh "$S" --greetd >/dev/null 2>&1; paste -sd'|' "$T/veces"
}
es() { [ "$2" = "$3" ] || { echo "$1: esperado «$3», sale «$2»"; mal=1; }; }
P=$T/run/bc-sway.conf F=/etc/bc/sway/config
es "PC o QEMU con vmwgfx cargado pero sin usarlo" "$(entra bochs-drm connected 0)" "0 0 $P"
es "VirtualBox (vmwgfx de verdad)" "$(entra vmwgfx connected 1)" "1 0 $P"
es "la primera forma no enciende la pantalla" "$(entra vmwgfx connected 0)" "1 0 $P|0 1 $P"
es "ninguna la enciende: acaba con la de fábrica" "$(entra bochs-drm connected 7)" "0 0 $P|1 1 $P|0 1 $F"
es "sin monitor no se cierra nada" "$(entra bochs-drm disconnected 7)" "0 0 $P"
: > "$T/muere"; es "sway se cae nada más enseñar el escritorio" "$(entra bochs-drm connected 0)" "0 0 $P|1 1 $P|0 1 $F"; rm "$T/muere"
# El sway de BC: se usa si está y funciona en este sistema; si no enseña el escritorio, el de Arch
pon bc-sway '[ "$1" = --version ] && { [ ! -e $T/roto ]; exit; }; echo "BC${BC_SWAY:-0} ${BC_RADIO:-16}" >> $T/veces; [ -e $T/bcmuere ] && exit 139; sh "$S" --pantalla; [ -e $T/run/bc-sin-pantalla ] && exit 0; exit 0'
export BCS="$T/bin/bc-sway"
es "con el sway de BC" "$(entra bochs-drm connected 0)" "BC1 16"
: > "$T/roto"; es "el sway de BC no arranca en este sistema (falta una biblioteca)" "$(entra bochs-drm connected 0)" "0 0 $P"; rm "$T/roto"
: > "$T/bcmuere"; es "el sway de BC se cae: el de Arch" "$(entra bochs-drm connected 0)" "BC1 16|0 0 $P"; rm "$T/bcmuere"
mkdir -p "$T/.config/bc"; echo no > "$T/.config/bc/esquinas"; es "sin esquinas redondas (Ajustes ▸ General)" "$(entra bochs-drm connected 0)" "BC1 0"; rm "$T/.config/bc/esquinas"
# Antes de arrancar el compositor la pantalla está en negro: ahí no se pregunta por la gráfica si no hace falta, ni se reaplica el tema
pon eglinfo 'echo eglinfo >> $T/lentos'; pon bc-appearance 'echo bc-appearance >> $T/lentos'; rm "$T/bin/sleep"
rm -f "$T/lentos"; es "en negro no se espera a nada que no haga falta" "$(entra bochs-drm connected 0)$(cat "$T/lentos" 2>/dev/null)" "BC1 16"; pon sleep ':'
PATH="$T/bin:$PATH" XDG_RUNTIME_DIR="$T/run" timeout 10 sh "$S" --panel; es "el panel, sin compositor, acaba" "$? $(wc -l < "$T/paneles")" "0 1"
# La pantalla de inicio de sesión: empieza por lo que ya se veía (bc-telon) y, si el sway de BC falla dos veces, cage
pon telon 'cat $T/deja 2>/dev/null'; pon gsway 'echo "BC $BC_TELON $2" >> $T/veces'; pon cage 'echo "cage" >> $T/veces'; pon nice ':'; pon ldd ':'; mkdir -p "$T/g"; : > "$T/card0"; : > "$T/entrada"; : > "$T/imagen"
sed "s#/run/bc-greeter#$T/g#; s#/usr/lib/bc/bc-telon#$T/bin/telon#; s#/opt/bc-sway/bin/sway#$T/bin/gsway#g; s#/etc/bc/sway/entrada#$T/entrada#g; s#/dev/dri/card#$T/card#" "$(dirname "$S")/bc-greeter-session" > "$T/greeter"
login() { rm -f "$T/veces"; env -i PATH="$T/bin:/usr/bin:/bin" T="$T" sh "$T/greeter" >/dev/null 2>&1; paste -sd'|' "$T/veces"; }
echo "$T/imagen" > "$T/deja"; es "el login empieza por la imagen que había" "$(login)" "BC $T/imagen $T/entrada"
rm "$T/deja"; es "el login sin imagen" "$(login)" "BC negro $T/entrada"; es "el login a la tercera, con cage" "$(login)" "cage"
# El ayudante se usa varias veces seguidas (entrar, salir, entrar): systemd no puede darlo por roto
es "bc-telon sin límite de arranques" "$(cat "$(dirname "$S")/../lib/systemd/system/"bc-telon.{service,socket} | grep -c "LimitIntervalSec=0")" 2
exit $mal
