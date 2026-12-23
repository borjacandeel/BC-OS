#!/bin/bash
# Copia los ajustes de rendimiento de BC OS (memoria, disco, sonido, Wi-Fi, apagado y registro) de build/overlay a un destino.
# La usan la imagen (configure-rootfs.sh) y el paquete bc-escritorio (repo/build-repo.sh): una sola lista para los dos.
#   ajustes.sh <overlay> <destino>
set -euo pipefail
for f in sysctl.d/90-bcos.conf modprobe.d/bcos-vigilantes.conf udev/rules.d/6{0-bcos-ioscheduler,1-bcos-escritura,2-bcos-zram,3-bcos-sonido,4-bcos-wifi}.rules \
         systemd/zram-generator.conf systemd/system.conf.d/10-bcos.conf systemd/user.conf.d/10-bcos.conf \
         systemd/journald.conf.d/10-bcos.conf systemd/system/bc-wifi-pais.service systemd/system/bc-wifi-pais.path systemd/system/bc-vbox.service; do
  install -D -m644 "$1/usr/lib/$f" "$2/usr/lib/$f"
done
install -D -m755 -t "$2/usr/lib/bc" "$1/usr/lib/bc/bc-sonido-energia" "$1/usr/lib/bc/bc-wifi-pais" "$1/usr/lib/bc/vbox-invitado"
install -d "$2/usr/lib/systemd/system/multi-user.target.wants"
ln -sf ../bc-wifi-pais.path "$2/usr/lib/systemd/system/multi-user.target.wants/bc-wifi-pais.path"
ln -sf ../bc-vbox.service "$2/usr/lib/systemd/system/multi-user.target.wants/bc-vbox.service"
