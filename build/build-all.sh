#!/usr/bin/env bash
# Construcción completa de BC OS desde cero (BC_ARCH=aarch64 por defecto, o x86_64). Requiere root. Uso: build-all.sh [versión] [directorio_trabajo]
# En host aarch64 corre nativo; en x86_64 usa qemu-user (qemu-user-static + binfmt).
set -euo pipefail
VER="${1:-0.1.0-alpha}"; W="${2:-$PWD/build/work}"
HERE="$(cd "$(dirname "$0")" && pwd)"; OUT="$HERE/out"
source "$HERE/lib/chroot.sh"
R="$W/root"; mkdir -p "$W" "$OUT"
exec > >(tee "$W/registro.txt") 2>&1      # al final se repasa: nada que falte pasa de largo

# Un corte o un 503 al bajar algo se reintenta (1, 2, 4… hasta 32 s) en cualquier curl de la construcción; un 404, no
export CURL_HOME="$W"; printf 'retry = 6\nretry-connrefused\nconnect-timeout = 20\n' >"$W/.curlrc"

ARCH="${BC_ARCH:-aarch64}"; export BC_ARCH="$ARCH"
SUF="$([ "$ARCH" = aarch64 ] && echo ARM64 || echo x86_64)"
source "$HERE/lib/rootfs.sh"
[[ -d "$R/etc" ]] || bc_rootfs "$R" "$ARCH"

bc_binfmt; bc_mount "$R"; trap 'bc_umount "$R"' EXIT
sed -i 's/^CheckSpace/#CheckSpace/' "$R/etc/pacman.conf"
bc_rootfs_keys "$R" "$ARCH"
bc_chroot "$R" pacman -Syu --noconfirm --disable-sandbox
PK="$(bc_packages "$ARCH") $(bc_packages_dotfiles)"
# Si falta algún paquete en esta arquitectura, se instala el resto uno a uno (y se avisa)
bc_chroot "$R" bash -c "pacman -S --needed --noconfirm --disable-sandbox $PK" || \
  for p in $PK; do bc_chroot "$R" pacman -S --needed --noconfirm --disable-sandbox "$p" || echo "AVISO: no se pudo instalar $p ($ARCH)"; done
[ "$ARCH" = x86_64 ] && bc_chroot "$R" bash -c "systemctl enable vboxservice 2>/dev/null || true"
bc_umount "$R"; trap - EXIT

bash "$HERE/build-shell.sh" "$R"
bash "$HERE/build-core.sh" "$R"
bash "$HERE/build-swayfx.sh" "$R"
bash "$HERE/build-bc-sway.sh" "$R" || echo "AVISO: no se pudo compilar el sway de BC; se usa el de Arch"
# Programas y juegos x86_64 en ARM64 (box64); si falla la compilación, la imagen sigue sin él
[ "$ARCH" = aarch64 ] && { bash "$HERE/build-box64.sh" "$R" || echo "AVISO: no se pudo compilar box64"; }
# Guest Additions de VirtualBox en ARM64 (en x86_64 vienen con virtualbox-guest-utils)
[ "$ARCH" = aarch64 ] && { bash "$HERE/build-vbox-guest.sh" "$R" || echo "AVISO: no se pudieron instalar las Guest Additions de VirtualBox"; }
# Pantalla de respaldo en VMs ARM64 sin controlador gráfico (DRM sobre el framebuffer de la UEFI)
[ "$ARCH" = aarch64 ] && { bash "$HERE/build-efidrm.sh" "$R" || echo "AVISO: no se pudo compilar la pantalla de respaldo (bc-efidrm)"; }
# En ARM64, Ghostty se instala desde su paquete de [bc] (configure-rootfs.sh): suelto, sin paquete, paraba las actualizaciones
[ "$ARCH" = aarch64 ] || [ "${BC_GHOSTTY:-1}" = 0 ] || bash "$HERE/build-ghostty.sh" "$R" || echo "AVISO: no se pudo compilar Ghostty; la terminal será Alacritty"
sed -i "s/^PRETTY_NAME=.*/PRETTY_NAME=\"BC OS $VER\"/; s/^VERSION=.*/VERSION=\"$VER\"/; s/^VERSION_ID=.*/VERSION_ID=\"$VER\"/" "$HERE/overlay/etc/os-release"
bash "$HERE/configure-rootfs.sh" "$R"

# Una imagen a la que le falta algo no se da por buena: la 1.0.0 llegó a construirse sin el tema de iconos, con solo una línea
# en mitad del registro. (BC_TOLERAR=1 para construir igualmente en pruebas)
sleep 2
if grep -a -q '^AVISO:' "$W/registro.txt"; then
  echo "A la imagen le falta algo:"; grep -a '^AVISO:' "$W/registro.txt" | sed 's/^/  · /'
  [ "${BC_TOLERAR:-0}" = 1 ] || { echo "::error::la imagen saldría incompleta ($(grep -a -c '^AVISO:' "$W/registro.txt"))"; exit 1; }
fi

# Solo ISO (BC_SOLO_ISO=1, por defecto en CI desde 0.9.17): sin disco VDI; si la ISO falla, la construcción falla
if [ "${BC_SOLO_ISO:-0}" = 1 ]; then
  bash "$HERE/mkiso.sh" "$R" "$OUT/BC-OS-$VER-$SUF.iso"
  if grep -q " $(realpath "$R")/" /proc/self/mountinfo; then echo "Aviso: quedan montajes en $R; no se borra"; else rm -rf --one-file-system "$R"; fi
  (cd "$OUT" && sha256sum "BC-OS-$VER-$SUF.iso" > "SHA256SUMS-$SUF" && cat "SHA256SUMS-$SUF")
  exit 0
fi
IMG="$OUT/BC-OS-$VER-$SUF.img"
bash "$HERE/mkimage.sh" "$R" "$IMG" 6144
# ISO live (BC_ISO=1): mismo sistema, arranca desde squashfs con el instalador; si falla, solo se avisa
# (la ISO es lo principal: si falla, la construcción falla también con VDI)
if [ "${BC_ISO:-0}" = 1 ]; then bash "$HERE/mkiso.sh" "$R" "$OUT/BC-OS-$VER-$SUF.iso"; fi
if grep -q " $(realpath "$R")/" /proc/self/mountinfo; then echo "Aviso: quedan montajes en $R; no se borra"; else rm -rf --one-file-system "$R"; fi
# Disco virtual de 64 GB que solo ocupa en el equipo lo que se use (con 6 GB se llenaba a la segunda actualización y
# pacman fallaba con «Failure writing output»). En el primer arranque, bc-ampliar-disco extiende la raíz
truncate -s 64G "$IMG"; sfdisk -q --relocate gpt-bak-std "$IMG"
qemu-img convert -f raw -O vdi "$IMG" "$OUT/BC-OS-$VER-$SUF.vdi"
rm -f "$IMG" "$IMG.sha256"
(cd "$OUT" && zip -q -9 "BC-OS-$VER-$SUF.vdi.zip" "BC-OS-$VER-$SUF.vdi" && rm -f "BC-OS-$VER-$SUF.vdi")
# GitHub Releases no admite archivos de más de 2 GiB: un VDI más grande no se publica (la ISO sí)
if [ "$(stat -c %s "$OUT/BC-OS-$VER-$SUF.vdi.zip")" -ge 2147483000 ]; then
  echo "AVISO: el VDI comprimido pasa de 2 GiB; no se publica (usa la ISO para instalar en VirtualBox)"; rm -f "$OUT/BC-OS-$VER-$SUF.vdi.zip"
fi
(cd "$OUT" && sha256sum $(ls "BC-OS-$VER-$SUF.vdi.zip" "BC-OS-$VER-$SUF.iso" 2>/dev/null) > "SHA256SUMS-$SUF" && cat "SHA256SUMS-$SUF")
