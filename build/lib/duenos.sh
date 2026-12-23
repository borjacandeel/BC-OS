#!/usr/bin/env bash
# Dueños de la imagen: duenos.sh <rootfs>. Lo que se copia del repositorio conserva el usuario del equipo que compila
# (1001 en GitHub), y en el sistema instalado ese número sería el de la segunda cuenta: podría cambiar /etc y /usr.
# Fuera de /home, los usuarios normales (1000-60000) no son dueños de nada.
set -euo pipefail
R="$(realpath "${1:?uso: $0 <rootfs>}")"; [ "$R" != / ] && [ -d "$R/etc" ] || { echo "rootfs no válido: $R" >&2; exit 1; }
ajenos() { find "$R" -xdev \( -path "$R/home" -o -path "$R/var/spool/mail" -o -path "$R/var/mail" \) -prune -o \
  \( \( -uid +999 -a -uid -60001 \) -o \( -gid +999 -a -gid -60001 \) \) "$@"; }
n="$(ajenos -print | wc -l)"
[ "$n" = 0 ] || ajenos -exec chown -h root:root {} +
q="$(ajenos -print | head -5)"; [ -z "$q" ] || { echo "ERROR: siguen sin ser de root: $q" >&2; exit 1; }
[ "$(stat -c %u:%g "$R")" = 0:0 ] || chown root:root "$R"
echo "Dueños: $n archivos pasados a root"
