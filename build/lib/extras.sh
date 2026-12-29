#!/bin/bash
# Copia de build/overlay a un destino las piezas de sistema de las funciones nuevas (impresoras, cortafuegos…).
# La usan la imagen (configure-rootfs.sh) y el paquete bc-escritorio (repo/build-repo.sh): una sola lista para los dos.
#   extras.sh <overlay> <destino>
set -euo pipefail
for f in bc-cortafuegos bc-impresion bc-llavero bc-apps-serie bc-turno bc-teclado; do install -D -m755 "$1/usr/lib/bc/$f" "$2/usr/lib/bc/$f"; done
for f in org.bcos.cortafuegos; do install -D -m644 "$1/usr/share/polkit-1/actions/$f.policy" "$2/usr/share/polkit-1/actions/$f.policy"; done
install -D -m644 "$1/usr/lib/systemd/resolved.conf.d/90-bcos-avahi.conf" "$2/usr/lib/systemd/resolved.conf.d/90-bcos-avahi.conf"
# Apps de otros autores que vienen de serie (WordCraft, GridCraft, PdfCraft, LightCraft y opencode): se instalan con internet
install -D -m644 "$1/usr/share/bc/apps-serie" "$2/usr/share/bc/apps-serie"
install -D -m644 -t "$2/usr/lib/systemd/system" "$1/usr/lib/systemd/system/bc-apps-serie.service" "$1/usr/lib/systemd/system/bc-apps-serie.timer"
install -d "$2/usr/lib/systemd/system/timers.target.wants"; ln -sf ../bc-apps-serie.timer "$2/usr/lib/systemd/system/timers.target.wants/bc-apps-serie.timer"
# El fondo sigue en pantalla del arranque al login, del login al escritorio y al revés, y al apagar (/usr/lib/bc/bc-telon)
for f in bc-telon.socket bc-telon.service plymouth-{quit,poweroff,reboot}.service.d/bc-telon.conf; do install -D -m644 "$1/usr/lib/systemd/system/$f" "$2/usr/lib/systemd/system/$f"; done
install -d "$2/usr/lib/systemd/system/sockets.target.wants"; ln -sf ../bc-telon.socket "$2/usr/lib/systemd/system/sockets.target.wants/bc-telon.socket"
install -D -m644 "$1/usr/lib/systemd/system-preset/10-bcos.preset" "$2/usr/lib/systemd/system-preset/10-bcos.preset"
install -D -m644 "$1/etc/bc/sway/entrada" "$2/etc/bc/sway/entrada"      # el compositor del inicio de sesión
