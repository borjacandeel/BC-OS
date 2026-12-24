#!/bin/bash
# Copia los ajustes de rendimiento de BC OS (memoria, disco, sonido, Wi-Fi, apagado y registro) de build/overlay a un destino.
# La usan la imagen (configure-rootfs.sh) y el paquete bc-escritorio (repo/build-repo.sh): una sola lista para los dos.
#   ajustes.sh <overlay> <destino>
set -euo pipefail
for f in sysctl.d/90-bcos.conf modprobe.d/bcos-vigilantes.conf udev/rules.d/6{0-bcos-ioscheduler,1-bcos-escritura,2-bcos-zram,3-bcos-sonido,4-bcos-wifi}.rules \
         systemd/zram-generator.conf systemd/system.conf.d/10-bcos.conf systemd/user.conf.d/10-bcos.conf \
         systemd/journald.conf.d/10-bcos.conf systemd/system/bc-wifi-pais.service systemd/system/bc-wifi-pais.path systemd/system/bc-vbox.service \
         systemd/system/bc-ir-a-windows.service systemd/system/bc-ir-a-windows.target; do
  install -D -m644 "$1/usr/lib/$f" "$2/usr/lib/$f"
done
install -D -m755 -t "$2/usr/lib/bc" "$1/usr/lib/bc/bc-sonido-energia" "$1/usr/lib/bc/bc-wifi-pais" "$1/usr/lib/bc/vbox-invitado"
install -d "$2/usr/lib/systemd/system/multi-user.target.wants"
ln -sf ../bc-wifi-pais.path "$2/usr/lib/systemd/system/multi-user.target.wants/bc-wifi-pais.path"
ln -sf ../bc-vbox.service "$2/usr/lib/systemd/system/multi-user.target.wants/bc-vbox.service"
# Limpieza de cachés de cada usuario (una vez al día)
install -D -m644 "$1/usr/share/user-tmpfiles.d/bc-cache.conf" "$2/usr/share/user-tmpfiles.d/bc-cache.conf"
install -d "$2/usr/lib/systemd/user/timers.target.wants"
ln -sf ../systemd-tmpfiles-clean.timer "$2/usr/lib/systemd/user/timers.target.wants/systemd-tmpfiles-clean.timer"
# Copias de seguridad: cada hora mira si toca (sin disco elegido, la condición lo deja en nada)
install -D -m644 -t "$2/usr/lib/systemd/user" "$1/usr/lib/systemd/user/bc-copias.service" "$1/usr/lib/systemd/user/bc-copias.timer"
ln -sf ../bc-copias.timer "$2/usr/lib/systemd/user/timers.target.wants/bc-copias.timer"
# Cuentas de internet: calendarios y recordatorios al día cada quince minutos (sin cuentas, la condición lo deja en nada)
install -D -m644 -t "$2/usr/lib/systemd/user" "$1/usr/lib/systemd/user/bc-cuentas.service" "$1/usr/lib/systemd/user/bc-cuentas.timer"
ln -sf ../bc-cuentas.timer "$2/usr/lib/systemd/user/timers.target.wants/bc-cuentas.timer"
