#!/usr/bin/env bash
# Pantalla de respaldo para máquinas virtuales ARM64 (VirtualBox en Mac, UTM, QEMU…): el kernel de Arch Linux ARM no
# trae simpledrm ni efidrm, así que si el controlador de la gráfica virtual (vmwgfx, virtio-gpu…) no llega a cargar solo
# queda el framebuffer EFI sin DRM, y sin DRM ni el login (cage) ni el escritorio (sway/Hyprland) pueden arrancar.
# Se compila efidrm (DRM sobre el framebuffer de la UEFI, kernel ≥ 6.16) como módulo externo «bc-efidrm» con los
# fuentes de la misma versión del kernel. Lo activa bc-pantalla-respaldo.service solo cuando no aparece ninguna gráfica.
# Uso: build-efidrm.sh <rootfs>
set -euo pipefail
R="$(realpath "${1:?uso: $0 <rootfs>}")"; HERE="$(cd "$(dirname "$0")" && pwd)"
[ "${BC_ARCH:-aarch64}" = aarch64 ] || exit 0
source "$HERE/lib/chroot.sh"
KV="$(ls "$R/usr/lib/modules" | grep -v extramodules | head -n1)"
# Si el kernel ya trae un DRM genérico (simpledrm/efidrm, integrado o módulo), no hace falta
if grep -qE '/(simpledrm|efidrm)\.ko' "$R/usr/lib/modules/$KV/modules.builtin" "$R/usr/lib/modules/$KV/modules.order" 2>/dev/null; then
  echo "El kernel $KV ya trae simpledrm/efidrm"; exit 0
fi
T="$(mktemp -d)"; trap 'bc_umount "$R" 2>/dev/null || true; rm -rf "$T"' EXIT
# Rama del kernel (7.3.8-1-aarch64-ARCH → v7.3)
TAG="v$(echo "$KV" | sed -E 's/^([0-9]+)\.([0-9]+).*/\1.\2/')"
# Fuentes exactas de la versión (estable de gregkh / kernel.org) y, si no, de la rama; con reintentos
FULL="v$(echo "$KV" | sed -E 's/^([0-9]+\.[0-9]+(\.[0-9]+)?).*/\1/')"
for f in efidrm.c drm_sysfb_helper.h drm_sysfb.c drm_sysfb_modeset.c drm_sysfb_screen_info.c; do
  ok=0
  for u in "https://raw.githubusercontent.com/gregkh/linux/$FULL/drivers/gpu/drm/sysfb/$f" \
           "https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git/plain/drivers/gpu/drm/sysfb/$f?h=$FULL" \
           "https://raw.githubusercontent.com/torvalds/linux/$TAG/drivers/gpu/drm/sysfb/$f" \
           "https://git.kernel.org/pub/scm/linux/kernel/git/torvalds/linux.git/plain/drivers/gpu/drm/sysfb/$f?h=$TAG"; do
    curl -fsSL --retry 2 --retry-delay 2 -m 60 -o "$T/$f" "$u" && { ok=1; break; }   # un 404 (la x.y.0 no tiene etiqueta) no se repite
    echo "  (falló $u)"
  done
  [ $ok = 1 ] || { echo "AVISO: sin fuentes de efidrm para $FULL (se omite la pantalla de respaldo)"; exit 0; }
done
# El nombre «efi-framebuffer» ya lo tiene efifb (integrado): el driver se registra como «bc-efidrm» y
# bc-pantalla-respaldo lo ata al dispositivo efi-framebuffer.0 con driver_override.
sed -i 's/\.name = "efi-framebuffer"/.name = "bc-efidrm"/' "$T/efidrm.c"
grep -q '"bc-efidrm"' "$T/efidrm.c" || { echo "AVISO: efidrm.c de $TAG distinto al esperado (se omite)"; exit 0; }
printf 'obj-m += bc-efidrm.o\nbc-efidrm-y := efidrm.o drm_sysfb.o drm_sysfb_modeset.o drm_sysfb_screen_info.o\n' > "$T/Kbuild"
bc_binfmt; bc_mount "$R"
rm -rf "$R/tmp/efidrm"; cp -a "$T" "$R/tmp/efidrm"
BUILD="linux-aarch64-headers gcc make"
NEW="$(bc_chroot "$R" bash -c "for p in $BUILD; do pacman -Qq \$p >/dev/null 2>&1 || echo \$p; done" | tr '\n' ' ')"
bc_chroot "$R" bash -c "pacman -S --needed --noconfirm --disable-sandbox $BUILD" || true
bc_chroot "$R" bash -c "make -C /usr/lib/modules/$KV/build M=/tmp/efidrm modules -j\$(nproc) && install -Dm644 /tmp/efidrm/bc-efidrm.ko /usr/lib/modules/$KV/extra/bc-efidrm.ko && depmod $KV" \
  && echo "bc-efidrm compilado para $KV" \
  || echo "AVISO: no se pudo compilar bc-efidrm para $KV (sin pantalla de respaldo)"
rm -rf "$R/tmp/efidrm"
[ -n "${NEW// /}" ] && bc_chroot "$R" bash -c "pacman -Rns --noconfirm --disable-sandbox $NEW" || true
