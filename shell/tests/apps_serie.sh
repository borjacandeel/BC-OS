#!/usr/bin/env bash
# apps_serie.sh <bc-apps-serie> — las apps que BC OS trae de serie, con un pacman de mentira:
#   · se instala lo que falta; si se desinstala una, no vuelve; con poco disco se deja para otro día sin dar error.
set -u
S=$(readlink -f "$1"); T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; mal=0
mkdir -p "$T/bin" "$T/puestas" "$T/cache"
cat > "$T/bin/pacman" <<'P'
#!/bin/sh
case "$1" in
  -Qq) [ -e "$T/puestas/$2" ] ;;
  -Sy) : > "$T/lista"; echo sy >> "$T/orden" ;;
  -Si) [ -e "$T/lista" ] || exit 1; printf 'Name            : %s\nDownload Size   : 118.46 MiB\nInstalled Size  : 377.99 MiB\n' "$2" ;;
  -Sp) for p; do :; done; echo "${p#a.}-1.0-linux.pkg.tar.zst" ;;
  -S) for p; do :; done; [ -e "$T/falla-$p" ] && exit 1; : > "$T/puestas/$p"; : > "$T/cache/${p#a.}-1.0-linux.pkg.tar.zst"; echo "$p" >> "$T/orden" ;;
esac
P
printf '#!/bin/sh\necho "S 1K-blocks Used Available"; echo "d 1 1 $(cat $T/kb)"\n' > "$T/bin/df"; chmod +x "$T/bin/"*
printf '# comentario\na.uno Uno\na.dos Dos\n' > "$T/lista-serie"; echo 9000000 > "$T/kb"; export T
va() { : > "$T/orden"; PATH="$T/bin:$PATH" BC_APPS_PRUEBA=1 BC_APPS_LISTA="$T/lista-serie" BC_APPS_ESTADO="$T/e/serie" BC_APPS_CACHE="$T/cache" sh "$S" > "$T/sale" 2>&1; echo "$? $(paste -sd' ' "$T/orden")"; }
es() { [ "$2" = "$3" ] || { echo "$1: esperado «$3», sale «$2»"; mal=1; }; }
echo 1000000 > "$T/kb"; es "sin sitio no instala y no falla" "$(va)" "0 sy"; grep -q "poco sitio" "$T/sale" || { echo "no dice que falta sitio"; mal=1; }
echo 9000000 > "$T/kb"; : > "$T/falla-a.dos"; es "instala lo que puede" "$(va)" "0 a.uno"; [ -e "$T/e/serie.listas" ] && { echo "da por acabado lo que ha fallado"; mal=1; }
rm "$T/falla-a.dos"; es "y otro día lo que falta" "$(va)" "0 a.dos"; [ -e "$T/e/serie.listas" ] || { echo "no da por acabado"; mal=1; }
es "su descarga no se queda guardada" "$(ls "$T/cache" | wc -l)" 0
rm "$T/puestas/a.uno"; es "desinstalada: no vuelve" "$(va)" "0 "
echo 'a.tres Tres' >> "$T/lista-serie"; es "una nueva en la lista sí llega" "$(va)" "0 a.tres"
exit $mal
