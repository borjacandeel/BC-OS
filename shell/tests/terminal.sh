#!/bin/sh
# terminal.sh <bc-terminal-app> — «-e programa argumentos» ejecuta ese programa con sus argumentos tal cual y cierra al acabar.
# Se ignoraba: opencode, htop y «Atajos de teclado» abrían una Terminal vacía.
A=$1; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; export HOME="$T" QT_QPA_PLATFORM=offscreen SHELL=/bin/sh
timeout 30 "$A" -e sh -c 'printf "%s|" "$@" > "$HOME/fin"' x "dos palabras" --working-directory "$T" -e; r=$?
[ $r = 0 ] || { echo "no se ha cerrado al acabar el programa ($r)"; exit 1; }
[ "$(cat "$T/fin" 2>/dev/null)" = "dos palabras|--working-directory|$T|-e|" ] || { echo "argumentos: $(cat "$T/fin" 2>/dev/null)"; exit 1; }
printf '#!/bin/sh\necho shell > "$HOME/queda"\n' > "$T/sh"; chmod +x "$T/sh"          # sin el programa: se dice y queda la shell
SHELL="$T/sh" timeout 30 "$A" -e no-existe-este-programa; [ -f "$T/queda" ] || { echo "sin el programa no queda la shell"; exit 1; }
# El puntero llega de un salto al semáforo (sin moverse dentro): los símbolos salen igual
BC_TERMINAL_SHOT="$T/a.png" timeout 30 "$A" -e sleep 9; BC_TERMINAL_OVER=1 BC_TERMINAL_SHOT="$T/b.png" timeout 30 "$A" -e sleep 9
[ -s "$T/a.png" ] && ! cmp -s "$T/a.png" "$T/b.png" || { echo "el semáforo no se enciende al llegar el puntero"; exit 1; }
