#!/bin/bash
# Copia de build/overlay a un destino las piezas de sistema de las funciones nuevas (impresoras, cortafuegos…).
# La usan la imagen (configure-rootfs.sh) y el paquete bc-escritorio (repo/build-repo.sh): una sola lista para los dos.
#   extras.sh <overlay> <destino>
set -euo pipefail
for f in bc-cortafuegos bc-impresion bc-llavero; do install -D -m755 "$1/usr/lib/bc/$f" "$2/usr/lib/bc/$f"; done
for f in org.bcos.cortafuegos; do install -D -m644 "$1/usr/share/polkit-1/actions/$f.policy" "$2/usr/share/polkit-1/actions/$f.policy"; done
install -D -m644 "$1/usr/lib/systemd/resolved.conf.d/90-bcos-avahi.conf" "$2/usr/lib/systemd/resolved.conf.d/90-bcos-avahi.conf"
