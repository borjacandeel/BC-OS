#!/usr/bin/env bash
# Adapta las fuentes de Guest Additions a kernels más nuevos de lo que admite Oracle. Uso: vbox-parche.sh <fuentes>
#   7.4: los permisos por montaje (mnt_idmap) pasan a ser «const» y desaparece PageWriteback
# Se decide al compilar (versión del kernel), así que no cambia nada en los anteriores ni si Oracle ya lo arregló.
set -euo pipefail
D="$1/vboxsf"; [ -f "$D/vfsmod.h" ] || exit 0
grep -q BC_IDMAP "$D/vfsmod.h" && exit 0
grep -q 'const struct mnt_idmap' "$D/vfsmod.h" && exit 0
sed -i 's/\bstruct mnt_idmap \*idmap\b/BC_IDMAP *idmap/' "$D"/*.c "$D"/*.h
sed -i 's/!PageWriteback(pDstPage)/!BC_PageWriteback(pDstPage)/' "$D/regops.c"
# En el encabezado común, detrás de los del kernel
n="$(grep -n '^#include "the-linux-kernel.h"' "$D/vfsmod.h" | head -1 | cut -d: -f1)"; [ -n "$n" ]
cat > "$D/bc-kernel.h" <<'H'
#include <linux/version.h>
#include <linux/page-flags.h>
#if LINUX_VERSION_CODE >= KERNEL_VERSION(7, 4, 0)
# define BC_IDMAP const struct mnt_idmap
# define BC_PageWriteback(p) folio_test_writeback(page_folio(p))
#else
# define BC_IDMAP struct mnt_idmap
# define BC_PageWriteback(p) PageWriteback(p)
#endif
H
sed -i "${n}a #include \"bc-kernel.h\"" "$D/vfsmod.h"
