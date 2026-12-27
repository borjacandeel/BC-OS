#!/bin/sh
# prueba-squash.sh — la compresión de la ISO es siempre una que el núcleo de esa imagen sabe leer (ver squash.sh)
set -eu
AQUI="$(cd "$(dirname "$0")" && pwd)"; T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
nucleo() { rm -rf "$T/r"; mkdir -p "$T/r/usr/lib/modules/9.9/kernel/fs/squashfs"; printf '%s\n' "$@" > "$T/r/usr/lib/modules/9.9/kernel/fs/squashfs/squashfs.ko"; }
es() { s="$(bash "$AQUI/squash.sh" "$T/r" "$1" 2>&1)" || s="error"; case "$s" in "$2"*) ;; *) echo "FALLA $3: «$s», se esperaba «$2»"; exit 1 ;; esac; }
nucleo zstd_decompress_stream zlib_inflate xz_dec_run
es aarch64 "-comp zstd" "ARM64 con zstd"; es x86_64 "-comp xz -Xbcj x86" "x86_64 con xz"
zstd -q --rm "$T"/r/usr/lib/modules/9.9/kernel/fs/squashfs/squashfs.ko; es aarch64 "-comp zstd" "módulo comprimido"
nucleo zlib_inflate xz_dec_run; es aarch64 "-comp gzip" "ARM64 sin zstd"          # Arch ARM desde la 7.4
nucleo xz_dec_run; es aarch64 "-comp xz" "ARM64 solo con xz"
nucleo nada; es aarch64 error "sin nada que sirva"; rm -rf "$T/r/usr"; es x86_64 error "sin módulo"
echo "Compresión de la ISO: bien"
