#!/usr/bin/env bash
# Prueba en seco de bc-install (no toca ningún disco): comprueba que el instalador genera las dos
# entradas de arranque, loader.conf y los hooks del initramfs coherentes con la imagen oficial (build/overlay).
# Uso: test/dry-run.sh
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
OV="$HERE/../overlay"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
fallos=0
ok()  { printf 'OK    %s\n' "$1"; }
mal() { printf 'FALLO %s\n' "$1"; fallos=$((fallos + 1)); }
tiene()    { if grep -qF -- "$2" "$1"; then ok "$3"; else mal "$3 (falta: $2)"; fi; }
no_tiene() { if grep -qF -- "$2" "$1"; then mal "$3 (sobra: $2)"; else ok "$3"; fi; }

# Origen ficticio mínimo (solo lo que valida el instalador)
S="$T/src"; mkdir -p "$S/boot" "$S/usr/lib/systemd/boot/efi" "$S/usr/share/zoneinfo/Europe"
: >"$S/boot/Image"; : >"$S/usr/lib/systemd/boot/efi/systemd-bootaa64.efi"; : >"$S/usr/share/zoneinfo/Europe/Madrid"
printf 'clave-usuario-secreta\n' >"$T/pw"; printf 'clave-luks-secreta\n' >"$T/luks"

instalar() { # instalar <salida> [opciones…]
  local out="$1"; shift
  BC_VIRT="${VIRT-none}" bash "$HERE/bc-install" --auto --dry-run --disk /dev/bc-prueba-inexistente --user borja \
    --password-file "$T/pw" --source "$S" --log "$T/log" "$@" >"$out" 2>&1
}
# Contenido que el instalador escribiría en <ruta> (líneas «    | » tras «+ escribir <ruta>»)
fichero() { awk -v r="$2" '$1=="+" && $2=="escribir" {on = ($3 ~ r"$")} on && /^    \| / {sub(/^    \| /, ""); print}' "$1"; }
# Línea options de la imagen con la raíz y el idioma neutralizados
norm() { sed -n 's/^options //p' | sed -E 's/(^| )rd\.luks\.name=[^ ]+//; s/root=[^ ]+/root=X/; s/^ +//'; }

# En un equipo real el instalador añade «autodetect» (con el teclado antes) y una imagen completa de respaldo
HOOKS_IMG="$(sed -n 's/^HOOKS=(\(.*\))$/\1/p' "$OV/etc/mkinitcpio.conf.d/bcos.conf")"

HOOKS_VM="$HOOKS_IMG"
HOOKS_IMG="${HOOKS_IMG/modconf kms keyboard/modconf keyboard autodetect kms}"

# En una máquina virtual: la misma imagen, sin «autodetect» ni respaldo (la 1.0.0 llegó a pararse aquí, con el disco ya copiado)
echo "== máquina virtual"
VIRT=kvm instalar "$T/nombre.out" --full-name $'Ana: Prueba, y más\n' && grep -qF -- 'useradd -m -c Ana Prueba y más -G' "$T/nombre.out" && ok "nombre completo de la cuenta" || mal "nombre completo de la cuenta: $(grep useradd "$T/nombre.out")"
O="$T/vm.out"
if VIRT=kvm instalar "$O"; then ok "máquina virtual: llega al final"; else mal "máquina virtual: se para: $(tail -n 1 "$O")"; fi
fichero "$O" "/etc/mkinitcpio.conf.d/bcos.conf" >"$T/vm.mk"
[[ "$(sed -n 's/^HOOKS=(\(.*\))$/\1/p' "$T/vm.mk")" == "$HOOKS_VM" ]] && ok "máquina virtual: HOOKS iguales a la imagen" || mal "máquina virtual: HOOKS distintos"
fichero "$O" "/boot/loader/entries/bcos-seguro.conf" >"$T/vm.seguro"
tiene "$T/vm.seguro" "initrd  /initramfs-linux.img" "máquina virtual: el modo seguro usa la misma imagen"
no_tiene "$O" "-fallback.img" "máquina virtual: sin imagen de respaldo"

for caso in plano cifrado; do
  echo "== $caso"
  O="$T/$caso.out"
  if [[ $caso == cifrado ]]; then instalar "$O" --encrypt --luks-passphrase-file "$T/luks"; else instalar "$O"; fi

  for e in bcos bcos-seguro; do
    fichero "$O" "/boot/loader/entries/$e.conf" >"$T/$e.conf"
    [[ -s "$T/$e.conf" ]] && ok "se escribe $e.conf" || mal "se escribe $e.conf"
    if [[ "$(norm <"$T/$e.conf")" == "$(norm <"$OV/boot/loader/entries/$e.conf")" ]]; then ok "$e.conf: parámetros iguales a la imagen"
    else mal "$e.conf: parámetros distintos de la imagen: $(norm <"$T/$e.conf")"; fi
    if diff <(grep -v '^options' "$T/$e.conf" | sed 's/-fallback//') <(grep -v '^options' "$OV/boot/loader/entries/$e.conf") >/dev/null; then ok "$e.conf: título/kernel/initrd iguales a la imagen"
    else mal "$e.conf: título/kernel/initrd distintos de la imagen"; fi
    if [[ $caso == cifrado ]]; then
      tiene "$T/$e.conf" "rd.luks.name=<UUID-LUKS>=bc-root root=/dev/mapper/bc-root " "$e.conf: parámetros LUKS"
    else
      tiene "$T/$e.conf" "options root=UUID=<UUID-RAIZ> " "$e.conf: raíz por UUID"
      no_tiene "$T/$e.conf" "rd.luks" "$e.conf: sin parámetros LUKS"
    fi
    tiene "$T/$e.conf" "fsck.mode=skip" "$e.conf: fsck.mode=skip"
  done
  tiene "$T/bcos.conf" " quiet splash loglevel=3 " "bcos.conf: del menú al logotipo, sin texto"
  no_tiene "$T/bcos.conf" "plymouth.enable=0" "bcos.conf: Plymouth activo"
  tiene "$T/bcos-seguro.conf" "plymouth.enable=0" "bcos-seguro.conf: plymouth.enable=0"
  no_tiene "$T/bcos-seguro.conf" "splash" "bcos-seguro.conf: sin splash"

  fichero "$O" "/boot/loader/loader.conf" >"$T/loader.conf"
  for k in default timeout console-mode; do
    if [[ "$(grep "^$k " "$T/loader.conf")" == "$(grep "^$k " "$OV/boot/loader/loader.conf")" ]]; then ok "loader.conf: $k igual a la imagen"
    else mal "loader.conf: $k distinto de la imagen"; fi
  done

  fichero "$O" "/etc/mkinitcpio.conf.d/bcos.conf" >"$T/mk.conf"
  hooks="$(sed -n 's/^HOOKS=(\(.*\))$/\1/p' "$T/mk.conf")"
  if [[ "$(grep '^MODULES=' "$T/mk.conf")" == "$(grep '^MODULES=' "$OV/etc/mkinitcpio.conf.d/bcos.conf")" ]]; then ok "MODULES iguales a la imagen"; else mal "MODULES distintos de la imagen"; fi
  if [[ "$(grep '^FILES=' "$T/mk.conf")" == "$(grep '^FILES=' "$OV/etc/mkinitcpio.conf.d/bcos.conf")" ]]; then ok "FILES iguales a la imagen"; else mal "FILES distintos de la imagen"; fi
  if [[ $caso == cifrado ]]; then
    [[ "${hooks/ sd-encrypt/}" == "$HOOKS_IMG" ]] && ok "HOOKS = imagen + sd-encrypt" || mal "HOOKS inesperados: $hooks"
    [[ "$hooks" =~ systemd\ plymouth\ .*\ block\ sd-encrypt\ filesystems ]] && ok "orden: systemd → plymouth → block → sd-encrypt → filesystems" || mal "orden de hooks: $hooks"
  else
    [[ "$hooks" == "$HOOKS_IMG" ]] && ok "HOOKS iguales a la imagen" || mal "HOOKS distintos de la imagen: $hooks"
  fi

  tiene "$T/bcos-seguro.conf" "initrd  /initramfs-linux-fallback.img" "bcos-seguro.conf: initramfs completo"
  no_tiene "$T/bcos.conf" "fallback" "bcos.conf: initramfs del equipo"
  tiene "$O" "fallback_options='-S autodetect'" "preset con imagen de respaldo"
  tema="$(grep -n 'plymouth-set-default-theme bcos' "$O" | head -n1 | cut -d: -f1)"
  mk="$(grep -n '(chroot) mkinitcpio -P' "$O" | head -n1 | cut -d: -f1)"
  [[ -n "$tema" && -n "$mk" && "$tema" -lt "$mk" ]] && ok "tema Plymouth bcos antes de mkinitcpio -P" || mal "tema Plymouth bcos antes de mkinitcpio -P"

  tiene "$O" "(chroot) useradd -m -c  -G wheel,audio,video,input -s /usr/bin/fish borja" "usuario con grupos de la imagen"
  tiene "$O" "(chroot) systemctl enable greetd.service bc-login-fallback.path" "greetd activado"
  tiene "$O" "(chroot) systemctl set-default graphical.target" "destino gráfico"
  fichero "$O" "/etc/bc/sway/keyboard.conf" >"$T/kb.conf"
  tiene "$T/kb.conf" "xkb_layout es" "teclado de sway"
  no_tiene "$O" "secreta" "sin contraseñas en la salida"
  if [[ -e "$T/log" ]]; then no_tiene "$T/log" "secreta" "sin contraseñas en el registro"; fi
done

echo "== general"
if grep -qi labwc "$HERE/bc-install" "$HERE"/lang/*.sh; then mal "sin referencias a labwc"; else ok "sin referencias a labwc"; fi
if diff <(grep -o '^[A-Z_0-9]*=' "$HERE/lang/es_ES.sh" | sort) <(grep -o '^[A-Z_0-9]*=' "$HERE/lang/en.sh" | sort) >/dev/null; then ok "lang/es_ES.sh y lang/en.sh con las mismas claves"; else mal "lang/es_ES.sh y lang/en.sh con las mismas claves"; fi
usadas="$(grep -o '\$[SP]_[A-Z0-9_]*' "$HERE/bc-install" | tr -d '$' | sort -u)"
for v in $usadas; do grep -q "^$v=" "$HERE/lang/es_ES.sh" || mal "cadena $v sin definir en lang/es_ES.sh"; done
instalar "$T/en.out" --lang en --locale en_US.UTF-8
tiene "$T/en.out" "title   BC OS (safe mode, no animation)" "título del modo seguro en inglés con --lang en"
tiene "$T/en.out" "lang=en_US" "lang= según el idioma elegido"

echo "== Windows en otro disco"
tiene "$HERE/bc-install" 'lock_other_disks' "los demás discos en solo lectura durante la instalación"
G="$OV/usr/bin/bc-grub"
menu() { # menu <uefi 0|1> <salida de bc-windows> → grub.cfg por stdout
  rm -rf "$T/boot"; mkdir -p "$T/boot/loader/entries" "$T/boot/EFI/systemd"; : >"$T/boot/EFI/systemd/systemd-bootx64.efi"
  cp "$OV"/boot/loader/entries/bcos*.conf "$T/boot/loader/entries/"
  BC_BOOT="$T/boot" BC_GRUB_TEMA="$OV/usr/share/grub/themes/bcos" BC_GRUB_UEFI="$1" BC_GRUB_WINDOWS="$2" sh "$G" configurar >/dev/null 2>&1 && cat "$T/boot/grub/grub.cfg"
}
WB="$(printf 'bios\t1234ABCD\tWindows 10\t/dev/sda1\t/dev/sda')"; WU="$(printf 'uefi\tAB12-CD34\tWindows 11\t/dev/sda1\t/dev/sda')"
menu 0 "$WB" >"$T/g"; tiene "$T/g" 'menuentry "Windows 10"' "BIOS: Windows 10 en el menú"; tiene "$T/g" "--set=root 1234ABCD" "BIOS: por UUID"
tiene "$T/g" "chainloader +1" "BIOS: sector de arranque"; no_tiene "$T/g" "systemd-boot" "BIOS: sin systemd-boot (solo UEFI)"
[[ "$(grep -c '^menuentry' "$T/g")" == 3 && "$(grep '^menuentry' "$T/g" | sed -n 2p)" == *Windows* ]] && ok "BC OS primero, Windows segundo" || mal "orden del menú"
menu 1 "$WU" >"$T/g"; tiene "$T/g" 'menuentry "Windows 11"' "UEFI: Windows 11 en el menú"; tiene "$T/g" "chainloader /EFI/Microsoft/Boot/bootmgfw.efi" "UEFI: bootmgfw.efi"
tiene "$T/g" "systemd.unit=bc-ir-a-windows.target" "UEFI: si GRUB no ve el disco de Windows, lo abre el firmware"
[[ "$(grep -c "bc-ir-a-windows" "$T/g")" == 1 ]] && ok "solo la entrada de Windows lleva ese desvío" || mal "solo la entrada de Windows lleva ese desvío"
command -v grub-script-check >/dev/null && { grub-script-check "$T/g" && ok "grub.cfg válido (UEFI)" || mal "grub.cfg válido (UEFI)"; }
# bc-ir-a-windows con órdenes de mentira: usa la entrada de ESA partición; si falta, la crea sin tocar el orden
mkdir -p "$T/fb"; printf '#!/bin/sh\nprintf "uefi\\tAB12-CD34\\tWindows 10\\t/dev/sdz1\\t/dev/sdz\\n"\n' >"$T/fb/bc-windows"
printf '#!/bin/sh\ncase "$*" in *PART_ENTRY_UUID*) echo aaaa-bbbb;; *PART_ENTRY_NUMBER*) echo 1;; esac\n' >"$T/fb/blkid"; printf '#!/bin/sh\necho sdz\n' >"$T/fb/lsblk"
printf '#!/bin/sh\necho "$*" >>"%s/efi.log"\n[ "$1" = -v ] && cat "%s/efi"\nexit 0\n' "$T" "$T" >"$T/fb/efibootmgr"; chmod +x "$T"/fb/*
irw() { : >"$T/efi.log"; BC_PRUEBA=1 BC_ESPERA=0 PATH="$T/fb:$PATH" sh "$OV/usr/bin/bc-ir-a-windows" >/dev/null 2>&1; }
printf 'Boot0001* Windows Boot Manager\tHD(1,GPT,cccc)/\\EFI\\Microsoft\\Boot\\bootmgfw.efi\nBoot000A* Windows Boot Manager\tHD(1,GPT,AAAA-BBBB)/\\EFI\\Microsoft\\Boot\\bootmgfw.efi\n' >"$T/efi"
irw && tiene "$T/efi.log" "-n 000A" "bc-ir-a-windows elige la entrada de su partición"; no_tiene "$T/efi.log" "-C" "sin crear otra si ya existe"
printf 'Boot0002* BC OS\n' >"$T/efi"; irw && mal "sin Windows en el firmware tiene que avisar" || ok "sin Windows en el firmware avisa y no reinicia"; tiene "$T/efi.log" "-C -d /dev/sdz -p 1" "si falta la entrada, la crea sin cambiar el orden"
menu 1 "$WB" >"$T/g"; no_tiene "$T/g" "Windows" "UEFI: no se ofrece un Windows de BIOS (no arrancaría)"
menu 1 "" >"$T/g"; no_tiene "$T/g" "Windows" "sin Windows, sin entrada"; tiene "$T/g" "set timeout=5" "sin Windows, 5 s"
# Letras del tema: cada nombre de theme.txt tiene que existir dentro de un .pf2 (si no, GRUB se cuelga en pantallas bajas)
TEMA="$OV/usr/share/grub/themes/bcos"
grep -oE 'font *= *"[^"]+"|terminal-font: *"[^"]+"' "$TEMA/theme.txt" | sed 's/.*"\(.*\)"/\1/' | sort -u >"$T/letras"
while read -r l; do grep -aqF "$l" "$TEMA"/*.pf2 && ok "letra «$l»" || mal "letra «$l» (no está en ningún .pf2)"; done <"$T/letras"
[[ "$(grep loadfont "$T/g" | tail -n1)" == *mono-14* ]] && ok "la letra de ancho fijo se carga la última" || mal "la letra de ancho fijo se carga la última"
command -v grub-script-check >/dev/null && { menu 0 "$WB" >"$T/g"; grub-script-check "$T/g" && ok "grub.cfg válido" || mal "grub.cfg válido"; }
# Detección de verdad sobre una partición EFI de mentira, leída sin montar
if command -v grub-fstest >/dev/null && command -v mcopy >/dev/null && command -v mkfs.vfat >/dev/null; then
  truncate -s 40M "$T/esp"; mkfs.vfat "$T/esp" >/dev/null; mmd -i "$T/esp" ::/EFI ::/EFI/Microsoft ::/EFI/Microsoft/Boot
  echo x >"$T/f"; printf 'Windows 10' | sed 's/./&\x00/g' >"$T/bcd"
  mcopy -i "$T/esp" "$T/f" ::/EFI/Microsoft/Boot/bootmgfw.efi; mcopy -i "$T/esp" "$T/bcd" ::/EFI/Microsoft/Boot/BCD
  antes="$(sha256sum "$T/esp")"; BC_WINDOWS_PARTES="$T/esp" sh "$OV/usr/bin/bc-windows" >"$T/w"
  tiene "$T/w" "Windows 10" "bc-windows reconoce Windows 10"; [[ "$(cut -f1 "$T/w")" == uefi ]] && ok "bc-windows: modo UEFI" || mal "bc-windows: modo UEFI"
  [[ "$antes" == "$(sha256sum "$T/esp")" ]] && ok "bc-windows no escribe nada" || mal "bc-windows no escribe nada"
else echo "(sin grub-fstest o mtools: detección no probada)"; fi

echo
if ((fallos)); then echo "RESULTADO: $fallos fallo(s)"; [[ -n "${BC_TEST_VERBOSE:-}" ]] && cat "$T"/*.out; exit 1; fi
echo "RESULTADO: todo correcto"
