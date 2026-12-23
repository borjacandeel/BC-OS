#!/usr/bin/env bash
# GRUB UEFI de BC OS (con su tema) para imágenes: VDI (mkimage.sh) e ISO (mkiso.sh).
#   bc_grub_efi <rootfs> <dir> <patrón>
# <dir> es la raíz de la ESP en preparación y debe tener ya loader/entries/<patrón>*.conf con las rutas del núcleo
# relativas a esa ESP. Deja en <dir>:
#   EFI/BOOT/BOOT{X64,AA64}.EFI  → GRUB (lee /grub del mismo dispositivo del que se carga)
#   EFI/systemd/systemd-boot*.efi → systemd-boot de respaldo («Arranque alternativo» en el menú; no en la ISO)
#   grub/{grub.cfg,themes/bcos,<objetivo>/*.mod}
# Probado en QEMU: OVMF (x86_64) y AAVMF con solo framebuffer UEFI (ARM64, como VirtualBox ARM).
bc_grub_efi() {
  local r="$1" d="$2" patron="$3" here t efin sd
  here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
  if [ "${BC_ARCH:-aarch64}" = x86_64 ]; then t=x86_64-efi efin=BOOTX64.EFI sd=systemd-bootx64.efi
  else t=arm64-efi efin=BOOTAA64.EFI sd=systemd-bootaa64.efi; fi
  [ -d "$r/usr/lib/grub/$t" ] || { echo "AVISO: sin GRUB ($t) en el rootfs; se arranca con systemd-boot" >&2; return 1; }
  mkdir -p "$d/EFI/BOOT" "$d/EFI/systemd" "$d/grub/$t"
  # (se llama dentro de un «if»/«||», donde «set -e» no actúa: cada paso importante corta por su cuenta)
  cp "$r/usr/lib/systemd/boot/efi/$sd" "$d/EFI/systemd/$sd" || return 1
  rm -rf "$r/tmp/bc-grub.efi" "$r/tmp/bc-grub-md"; mkdir -p "$r/tmp/bc-grub-md"
  # Arrancada como CD (El Torito), GRUB ve el CD y no la imagen FAT de la que se cargó: entonces abre esa misma imagen
  # (/EFI/efiboot.img dentro de la ISO) con loopback. En disco/USB/VDI /grub está en ese mismo dispositivo.
  # (La configuración incrustada (-c) usa el intérprete mínimo, sin «if»: por eso la lógica va en un memdisk con «source».)
  cat > "$r/tmp/bc-grub-md/bc-early.cfg" <<'C'
# (con memdisk, GRUB deja prefix y root en «(memdisk)»: se rehacen con el dispositivo del que se cargó, cmdpath)
regexp --set=1:bc_dev '^\(([^)]*)\)' "$cmdpath"
set root=$bc_dev
set prefix=($bc_dev)/grub
if [ ! -e "$prefix/grub.cfg" ]; then
  if search --no-floppy --file --set=bc_iso /EFI/efiboot.img; then
    loopback bc_efi ($bc_iso)/EFI/efiboot.img
    set root=bc_efi
    set prefix=(bc_efi)/grub
  fi
fi
C
  printf 'source (memdisk)/bc-early.cfg\n' > "$r/tmp/bc-grub-md/early.cfg"
  tar -C "$r/tmp/bc-grub-md" -cf "$r/tmp/bc-grub-md/md.tar" bc-early.cfg
  # Módulos dentro del núcleo de GRUB: lo justo para leer la ESP/ISO y mostrar el tema; el resto se carga de grub/<t>
  bc_chroot "$r" grub-mkimage -d "/usr/lib/grub/$t" -O "$t" -p /grub -c /tmp/bc-grub-md/early.cfg \
    -m /tmp/bc-grub-md/md.tar -o /tmp/bc-grub.efi \
    memdisk tar part_gpt part_msdos fat iso9660 loopback normal configfile test regexp search search_label search_fs_file \
    search_fs_uuid echo ls all_video efi_gop gfxterm gfxmenu png font linux chain smbios || return 1
  mv "$r/tmp/bc-grub.efi" "$d/EFI/BOOT/$efin.nuevo" || return 1; rm -rf "$r/tmp/bc-grub-md"
  cp "$r/usr/lib/grub/$t/"*.mod "$r/usr/lib/grub/$t/"*.lst "$d/grub/$t/" || return 1
  # En la ISO no hay respaldo: systemd-boot no arranca desde loopback (como CD, falla con «Assertion 'dp' failed»)
  [ "$patron" = live ] && rm -rf "$d/EFI/systemd"
  BC_BOOT="$d" BC_GRUB_TEMA="$r/usr/share/grub/themes/bcos" BC_GRUB_UEFI=1 BC_GRUB_PATRON="$patron" \
    BC_GRUB_TIMEOUT="${BC_GRUB_TIMEOUT:-5}" sh "$here/overlay/usr/bin/bc-grub" configurar || return 1
  mv "$d/EFI/BOOT/$efin.nuevo" "$d/EFI/BOOT/$efin"
}
