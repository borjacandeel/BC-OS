#!/usr/bin/env bash
# montajes.sh <build/lib/chroot.sh> — preparar y soltar un sistema para compilar no puede desmontar nada del equipo que compila.
# Al soltarlo se perdía /dev/pts: la prueba del compositor no podía abrir una terminal y [bc] se quedaba sin publicar.
set -u
L=$(readlink -f "$1"); T=$(mktemp -d); trap 'rm -rf --one-file-system "$T"' EXIT; mkdir -p "$T"/{proc,sys,dev,etc}
[ "$(id -u)" = 0 ] && mountpoint -q /dev/pts && unshare -m true 2>/dev/null || { echo "hace falta ser root"; exit 77; }
export L T; unshare -m bash -c '
  mount --make-rprivate / && mount --make-rshared / || exit 77      # como un equipo con systemd, pero aislado
  source "$L"; bc_mount "$T"; mountpoint -q "$T/dev/pts" || { echo "dentro no hay terminales"; exit 1; }
  bc_umount "$T"; for d in dev sys proc; do mountpoint -q "$T/$d" && { echo "$d se queda montado"; exit 1; }; done
  mountpoint -q /dev/pts || { echo "al soltarlo se ha desmontado /dev/pts del equipo"; exit 1; }'
