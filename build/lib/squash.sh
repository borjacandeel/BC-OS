#!/usr/bin/env bash
# squash.sh <rootfs> <arch> — opciones de mksquashfs que el núcleo de ESA imagen sabe leer. El de Arch ARM dejó de leer
# zstd en la 7.4 y la ISO no pasaba del arranque: se mira el módulo squashfs que va dentro y no se da por hecho.
# x86_64: xz con su filtro (la más pequeña: GitHub no admite más de 2 GiB). ARM64: zstd y, si no, gzip (xz lee mucho más
# despacio, y ese núcleo descomprime con un solo hilo).
set -euo pipefail
R="$1"; ARCH="$2"; m=$(find "$R"/usr/lib/modules/*/kernel/fs/squashfs -name 'squashfs.ko*' 2>/dev/null | head -1)
lee() { case "$m" in *.zst) zstd -dcq "$m" ;; *.xz) xz -dc "$m" ;; *.gz) gzip -dc "$m" ;; *) cat "$m" ;; esac; }
sabe() { [ -n "$m" ] && [ "$(lee | grep -a -c "$1")" != 0 ]; }
[ "$ARCH" = x86_64 ] && orden="xz zstd gzip" || orden="zstd gzip xz"
for c in $orden; do
  case $c in
    zstd) sabe zstd_decompress_stream && { echo "-comp zstd -Xcompression-level 15"; exit; } ;;
    gzip) sabe zlib_inflate && { echo "-comp gzip"; exit; } ;;
    xz)   sabe xz_dec_run && { [ "$ARCH" = x86_64 ] && echo "-comp xz -Xbcj x86" || echo "-comp xz"; exit; } ;;
  esac
done
echo "El núcleo de la imagen no sabe leer squashfs (${m:-sin módulo squashfs})" >&2; exit 1
