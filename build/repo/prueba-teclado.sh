#!/usr/bin/env bash
# La pantalla de inicio de sesión escribe con el teclado de verdad: el de la última persona que entró o el de la instalación.
# Era siempre el de Estados Unidos y una contraseña con «-», «ñ» o «@» no entraba.
set -u
A="$(cd "$(dirname "$0")/../overlay" && pwd)"; T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT; n=0
es() { local r; r="$(BC_LOGIN_DIR="$T/l" BC_TECLADO="$T/keyboard.conf" sh "$A/usr/lib/bc/bc-teclado")"; [ "$r" = "$2" ] || { echo "FALLA: $1: «$r», y no «$2»"; n=1; }; }
mkdir "$T/l"; es "sin nada" es
printf 'input type:keyboard {\n    xkb_layout gb\n}\n' >"$T/keyboard.conf"; es "el de la instalación" gb
printf 'resolucion=1920x1080\nteclado=\n' >"$T/l/pantalla-ana"; es "nadie ha elegido otro" gb
printf 'resolucion=\nteclado=latam\n' >"$T/l/pantalla-ana"; es "el que eligió Ana" latam
printf 'teclado=de\n' >"$T/l/pantalla-luis"; touch -d '2 hours ago' "$T/l/pantalla-luis"; es "entró Ana la última" latam
touch -d '1 hour' "$T/l/pantalla-luis"; es "entró Luis el último" de
printf 'teclado=$(reboot)\n' >"$T/l/pantalla-luis"; touch -d '1 hour' "$T/l/pantalla-luis"; es "algo raro no pasa" gb
grep -q 'export XKB_DEFAULT_LAYOUT="$(/usr/lib/bc/bc-teclado)"' "$A/usr/bin/bc-greeter-session" || { echo "FALLA: bc-greeter-session no lo usa"; n=1; }
grep -q 'echo "teclado=' "$A/usr/bin/bc-display" || { echo "FALLA: bc-display no lo deja dicho"; n=1; }
[ $n = 0 ] && echo "Teclado del inicio de sesión: bien"; exit $n
