#!/usr/bin/env bash
# prueba-arranque.sh <iso> <x86_64|aarch64> [minutos] — arranca la ISO en una máquina virtual y espera a que el sistema pida
# usuario por el puerto serie. Lo que no arranca no se guarda ni se publica (la 1.0.0 de ARM64 se paraba en el arranque:
# el núcleo no leía la compresión de la ISO, y solo se veía arrancándola).
set -euo pipefail
ISO="$(readlink -f "$1")"; ARCH="$2"; MIN="${3:-14}"; T="$(mktemp -d)"; Q=
trap '[ -z "$Q" ] || kill "$Q" 2>/dev/null || true; rm -rf "$T"' EXIT
hay() { local f; for f in "$@"; do [ -f "$f" ] && { echo "$f"; return; }; done; echo "falta el firmware UEFI: $*" >&2; exit 1; }
KVM=(-accel "tcg,thread=multi,tb-size=1024"); CPU=max
[ -r /dev/kvm ] && [ -w /dev/kvm ] && [ "$(uname -m)" = "$ARCH" ] && { KVM=(-accel kvm); CPU=host; }
if [ "$ARCH" = x86_64 ]; then
  C="$(hay /usr/share/OVMF/OVMF_CODE_4M.fd /usr/share/edk2/x64/OVMF_CODE.4m.fd)"; cp "$(hay /usr/share/OVMF/OVMF_VARS_4M.fd /usr/share/edk2/x64/OVMF_VARS.4m.fd)" "$T/vars.fd"
  M=(qemu-system-x86_64 -machine q35 -vga none -device VGA)
else
  C="$(hay /usr/share/AAVMF/AAVMF_CODE.no-secboot.fd /usr/share/AAVMF/AAVMF_CODE.fd)"; cp "$(hay /usr/share/AAVMF/AAVMF_VARS.fd)" "$T/vars.fd"
  [ "$CPU" = host ] || CPU=cortex-a76
  M=(qemu-system-aarch64 -machine virt -device virtio-gpu-pci)
fi
"${M[@]}" "${KVM[@]}" -cpu "$CPU" -smp "$(nproc)" -m 4096 -display none -serial "file:$T/serie" -monitor "unix:$T/mon,server=on,wait=off" \
  -drive "if=pflash,format=raw,readonly=on,file=$C" -drive "if=pflash,format=raw,file=$T/vars.fd" \
  -device qemu-xhci -drive "file=$ISO,if=none,id=cd,format=raw,readonly=on" -device usb-storage,drive=cd,removable=on & Q=$!
fin=$((SECONDS + MIN * 60)); r=1
while [ $SECONDS -lt $fin ] && kill -0 "$Q" 2>/dev/null; do
  sleep 3; if grep -a -q 'login: *$' "$T/serie" 2>/dev/null; then r=0; break; fi
done
if [ $r = 0 ]; then echo "La ISO $ARCH arranca: el sistema responde a los $SECONDS s (${KVM[1]%%,*})"; exit 0; fi
echo "LA ISO $ARCH NO ARRANCA en $MIN min. Lo último que dijo:"; tr -d '\r' < "$T/serie" 2>/dev/null | sed 's/\x1b\[[0-9;?]*[a-zA-Z]//g' | tail -n 40; exit 1
