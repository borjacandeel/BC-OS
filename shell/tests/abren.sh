#!/bin/sh
# abren.sh <bc-shell> — cada app de BC OS y cada panel de Ajustes se abre de verdad y sin errores de QML.
# Se ejecuta desde una carpeta aparte: junto a la compilación, Qt 6.12 lee el módulo de esa carpeta y no el integrado.
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; ln "$1" "$T/bc-shell" 2>/dev/null || cp "$1" "$T/bc-shell"
export HOME="$T/h" XDG_RUNTIME_DIR="$T/r" QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software BC_INSTALL_TEST=1 BC_SHOT_DELAY=400 T
mkdir -p "$HOME" "$XDG_RUNTIME_DIR"; chmod 700 "$XDG_RUNTIME_DIR"
{ for a in files notes calendar reminders music clock store monitor calculator preview installer; do echo "$a -"; done
  for p in general sonido red energia usuarios about aspecto dock fondo notificaciones wifi bluetooth pantallas teclado fecha accesibilidad barra \
           actualizacion almacenamiento idioma inicio instantaneas rendimiento huella envio; do echo "settings $p"; done; } |
xargs -P4 -L1 sh -c 'n=$0-$1; o=$1; [ "$o" = - ] && o=
  timeout 30 "$T/bc-shell" --app "$0" ${o:+--open "$o"} --lang es_ES --screenshot "$T/$n.png" >"$T/$n.log" 2>&1
  [ -s "$T/$n.png" ] && ! grep -E "is not a type|failed to load|ReferenceError|TypeError|Cannot (assign|override)|unavailable|Binding loop" "$T/$n.log" >"$T/$n.mal" && exit 0
  echo "FALLA $n"; cat "$T/$n.mal" 2>/dev/null; exit 1'
