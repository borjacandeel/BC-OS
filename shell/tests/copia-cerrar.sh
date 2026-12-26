#!/bin/sh
# copia-cerrar.sh <bc-shell> — cerrar Archivos con una copia a medias: la ventana se va, la copia acaba entera y el proceso termina
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; ln "$1" "$T/bc-shell" 2>/dev/null || cp "$1" "$T/bc-shell"
export HOME="$T/h" XDG_RUNTIME_DIR="$T/r" QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software
mkdir -p "$HOME/a" "$HOME/b" "$T/r" "$T/bin"; chmod 700 "$T/r"; head -c 3000000 /dev/urandom >"$HOME/a/largo.bin"
real=$(command -v cp); printf '#!/bin/sh\nsleep 2\nexec %s "$@"\n' "$real" >"$T/bin/cp"; chmod +x "$T/bin/cp"
PATH="$T/bin:$PATH" BC_SHOT_DELAY=1000 BC_BURST=x:200 BC_BURST_MS=60 BC_BURST_JS="Files.bring(['$HOME/a/largo.bin'],'$HOME/b',true);win.closeRequested()" timeout 20 "$T/bc-shell" --app files --lang es_ES --screenshot "$T/x.png" >"$T/log" 2>&1
c=$?; n=$(ls "$T" | grep -c "^x-")      # 200 capturas: ha seguido vivo hasta el final
[ $c = 0 ] && [ "$n" -lt 200 ] || { echo "no termina por sí solo: $c, $n"; tail -5 "$T/log"; exit 1; }
cmp "$HOME/a/largo.bin" "$HOME/b/largo.bin" || { echo "la copia no ha acabado"; exit 1; }
[ -z "$(ls -A "$HOME/b" | grep bc-copia)" ] || { echo "quedan restos"; exit 1; }
