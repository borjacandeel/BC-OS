#!/usr/bin/env bash
# Rootfs base de Arch para BC OS según la arquitectura de destino (BC_ARCH):
#   aarch64 → Arch Linux ARM (os.archlinuxarm.org)   ·   x86_64 → Arch Linux (archlinux-bootstrap)
# Uso: source build/lib/rootfs.sh; bc_rootfs <carpeta> [arch]   (deja pacman listo: claves y mirrors)
# Descarga y comprueba la base: prueba cada servidor de la lista hasta que uno da el archivo entero y con su suma
# (el redirector de Arch Linux ARM mandó una vez a un mirror caído y tumbó los paquetes ARM)
bc_base() {   # bc_base <carpeta> <archivo> <archivo de sumas> <md5sum|sha256sum> <servidor>…
  local t="$1" f="$2" sums="$3" tool="$4" u want; shift 4
  for u in "$@"; do
    rm -f "$t/base" "$t/sums"
    curl -fsSL --connect-timeout 15 --max-time 60 --retry 2 -o "$t/sums" "$u/$sums" &&
    curl -fSL --connect-timeout 15 --speed-limit 50000 --speed-time 30 --retry 2 -o "$t/base" "$u/$f" &&
    want="$(awk -v f="$f" '$2 == f || $2 == "*" f { print $1; exit }' "$t/sums")" && [ -n "$want" ] &&
    [ "$("$tool" < "$t/base" | cut -d' ' -f1)" = "$want" ] && return 0
    echo "La base no se ha podido bajar bien de $u; se prueba con el siguiente servidor" >&2
  done
  return 1
}
bc_rootfs() {
  local r="$1" a="${2:-${BC_ARCH:-aarch64}}" t; t="$(mktemp -d)"
  mkdir -p "$r"
  if [ "$a" = aarch64 ]; then
    local m=archlinuxarm.org/os
    bc_base "$t" ArchLinuxARM-aarch64-latest.tar.gz ArchLinuxARM-aarch64-latest.tar.gz.md5 md5sum \
      http://os.$m http://fl.us.mirror.$m http://ca.us.mirror.$m https://de3.mirror.$m http://de.mirror.$m http://os.$m || return 1
    bsdtar -xpf "$t/base" -C "$r"
    # Varios mirrors: si el redirector (mirror.archlinuxarm.org) se cuelga, pacman pasa al siguiente
    # (en CI una descarga «Operation too slow» tumbaba la imagen ARM entera)
    printf '%s\n' 'Server = http://mirror.archlinuxarm.org/$arch/$repo' 'Server = http://de.mirror.archlinuxarm.org/$arch/$repo' \
      'Server = http://de3.mirror.archlinuxarm.org/$arch/$repo' 'Server = http://eu.mirror.archlinuxarm.org/$arch/$repo' \
      'Server = http://fl.us.mirror.archlinuxarm.org/$arch/$repo' 'Server = http://ca.us.mirror.archlinuxarm.org/$arch/$repo' > "$r/etc/pacman.d/mirrorlist"
  else
    bc_base "$t" archlinux-bootstrap-x86_64.tar.zst sha256sums.txt sha256sum \
      https://geo.mirror.pkgbuild.com/iso/latest https://mirror.rackspace.com/archlinux/iso/latest https://geo.mirror.pkgbuild.com/iso/latest || return 1
    bsdtar -xpf "$t/base" -C "$r" --strip-components 1
    printf 'Server = https://geo.mirror.pkgbuild.com/$repo/os/$arch\nServer = https://mirror.rackspace.com/archlinux/$repo/os/$arch\n' > "$r/etc/pacman.d/mirrorlist"
  fi
  rm -rf "$t"
  sed -i 's/^CheckSpace/#CheckSpace/' "$r/etc/pacman.conf"
}
# Claves de pacman (dentro del chroot ya montado)
bc_rootfs_keys() {
  local r="$1" a="${2:-${BC_ARCH:-aarch64}}"
  if [ "$a" = aarch64 ]; then bc_chroot "$r" bash -c "pacman-key --init && pacman-key --populate archlinuxarm"
  else bc_chroot "$r" bash -c "pacman-key --init && pacman-key --populate archlinux"; fi
}
# Entorno Dotfiles (bspwm): paquetes de bc-dotfiles, que se puede quitar
bc_packages_dotfiles() { grep -v '^#' "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/packages/dotfiles.txt" | grep -v '^$' | tr '\n' ' '; }
# Lista de paquetes de la imagen adaptada a la arquitectura
# (sin herramientas de compilar ni antivirus: 127 MB menos. yay instala las primeras la primera vez que hacen falta)
bc_packages() {
  local a="${1:-${BC_ARCH:-aarch64}}" here; here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
  local pk; pk="$(grep -v '^#' "$here/packages/base.txt" | grep -v '^$' | tr '\n' ' ')"
  if [ "$a" = x86_64 ]; then pk="${pk//linux-aarch64/linux-zen} scx-scheds virtualbox-guest-utils linux-firmware vulkan-intel vulkan-radeon vulkan-nouveau intel-media-driver libva-utils vulkan-tools intel-ucode amd-ucode sof-firmware"; fi
  echo "$pk"
}
