#!/bin/sh
# Prueba de /usr/lib/bc/bc-es-vm con carpetas /sys de mentira. Uso: sh build/repo/prueba-vm.sh
set -eu
O="$(cd "$(dirname "$0")/.." && pwd)/overlay/usr/lib/bc/bc-es-vm"; T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
# caso «nombre» sí|no fabricante producto [vendor PCI]… [drv=controlador]
caso() {
  n="$1"; q="$2"; rm -rf "$T/s"; mkdir -p "$T/s/class/dmi/id" "$T/s/bus/pci/devices"
  [ -z "$3" ] || echo "$3" > "$T/s/class/dmi/id/sys_vendor"; [ -z "$4" ] || echo "$4" > "$T/s/class/dmi/id/product_name"; shift 4; i=0
  for v in "$@"; do i=$((i + 1)); case "$v" in
    drv=*) mkdir -p "$T/s/class/drm/card0/device"; ln -s "../../../../bus/${v#drv=}" "$T/s/class/drm/card0/device/driver" ;;
    *) mkdir -p "$T/s/bus/pci/devices/$i"; echo "$v" > "$T/s/bus/pci/devices/$i/vendor" ;; esac; done
  if BC_SYS="$T/s" sh "$O"; then r=sí; else r=no; fi
  [ "$r" = "$q" ] || { echo "FALLA: $n: dice «$r» y es «$q»"; exit 1; }
}
caso "VirtualBox en Mac ARM64, sin DMI" sí "" "" 0x80ee 0x106b
caso "VirtualBox x86_64" sí "innotek GmbH" VirtualBox 0x8086
caso "QEMU o UTM" sí QEMU "QEMU Virtual Machine" 0x1b36
caso "VMware" sí "VMware, Inc." "VMware20,1" 0x15ad
caso "Parallels" sí "Parallels International GmbH." "Parallels ARM Virtual Machine"
caso "Hyper-V" sí "Microsoft Corporation" "Virtual Machine"
caso "gráfica virtio" sí "" "" drv=virtio_gpu
caso "Surface (real)" no "Microsoft Corporation" "Surface Laptop 5" 0x8086
caso "servidor de Oracle (real)" no "Oracle Corporation" "ORACLE SERVER X8-2" 0x8086
caso "PC con NVIDIA (real)" no "HP" "HP 500-225es" 0x8086 0x10de drv=nouveau
caso "placa ARM sin nada" no "" ""
echo "bc-es-vm: bien"
