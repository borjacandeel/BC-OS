#!/bin/sh
# Fuentes del tema de GRUB de BC OS (Inter, SIL OFL 1.1) → build/overlay/usr/share/grub/themes/bcos/*.pf2
# Solo latín + flechas/puntos del pie (pequeñas: GRUB las carga más rápido). Requiere grub-mkfont e Inter (fonts-inter).
set -eu
F="${INTER_DIR:-/usr/share/fonts/opentype/inter}"
T="$(dirname "$0")/../../build/overlay/usr/share/grub/themes/bcos"
R="-r 0x20-0x7E -r 0xA0-0x17F -r 0x2013-0x2026 -r 0x2190-0x2193 -r 0x21B5-0x21B5"
grub-mkfont -s 16 $R -n "Inter Regular 16" -o "$T/inter-16.pf2" "$F/Inter-Regular.otf" 2>/dev/null
grub-mkfont -s 22 $R -n "Inter Regular 22" -o "$T/inter-22.pf2" "$F/Inter-Regular.otf" 2>/dev/null
grub-mkfont -s 22 $R -n "Inter Semibold Regular 22" -o "$T/inter-sb-22.pf2" "$F/Inter-SemiBold.otf" 2>/dev/null
echo "Fuentes de GRUB generadas en $T"
