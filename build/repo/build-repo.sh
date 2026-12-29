#!/usr/bin/env bash
# Construye el repositorio de paquetes propio de BC OS ([bc]) a partir de este árbol:
#   bc-shell      — BC Shell y bc-greeter (Qt 6)
#   bc-core       — servicios de BC Core (Rust) y sus unidades de usuario
#   bc-escritorio — sesión, scripts bc-*, configuración de sway, .desktop, iconos de apps
#   bc-fondos     — fondos de pantalla y sonidos (lo que más ocupa y casi nunca cambia)
#   bc-sway       — el sway de BC: esquinas, sombra, semáforo y animaciones en las ventanas de cualquier app (build/bc-sway)
#   ghostty       — (solo aarch64) Ghostty compilado: Arch Linux ARM no lo trae; en x86_64 viene de [extra]. bc-os no lo pide
#                   en aarch64: las imágenes hasta la 0.9.33 lo llevan suelto, sin paquete, y pacman se paraba al ver sus
#                   archivos. Lo adopta bc-actualizar, una vez puesto al día.
#                   Tarda ~10 min, así que se reutiliza el de la release si es de la misma versión (BC_GHOSTTY_CACHE).
#   bc-os         — metapaquete: depende de los tres y de los paquetes base de la imagen (build/packages/base.txt)
# Solo se baja lo cambiado: cada paquete lleva la huella de su contenido (contenido.txt, en la release) y, si es la misma
# que la del publicado (BC_REPO_CACHE), se reutiliza ese archivo con su versión: pacman no lo vuelve a descargar.
# El repositorio se publica en GitHub Releases (etiqueta «repo») y el sistema se actualiza desde ahí (bc-actualizar).
# Uso (root, rootfs de Arch de la arquitectura BC_ARCH con red): build-repo.sh <rootfs> <carpeta_salida> [versión]
set -euo pipefail
R="$(realpath "${1:?uso: $0 <rootfs> <salida> [versión]}")"; OUT="$(realpath -m "${2:?falta la salida}")"
HERE="$(cd "$(dirname "$0")/.." && pwd)"; TOP="$HERE/.."
VER="${3:-$(date -u +%Y%m%d.%H%M)}"; VER="${VER//-/_}"
source "$HERE/lib/chroot.sh"
bc_binfmt; bc_mount "$R"; trap 'bc_umount "$R"' EXIT
sh() { bc_chroot "$R" bash -c "$*"; }
W="$R/tmp/bcrepo"; rm -rf "$W"; mkdir -p "$W/stage" "$W/pkg" "$OUT"
ST="$W/stage"

# --- bc-shell ---------------------------------------------------------------------------------
DEPS="$(grep -v '^#' "$HERE/packages/build-deps.txt" | tr '\n' ' ')"
sh "pacman -S --needed --noconfirm --disable-sandbox $DEPS fakeroot qt6-base qt6-declarative qt6-wayland qt6-svg layer-shell-qt qtermwidget libpulse gtk3 libdrm"
cp -a "$TOP/shell" "$W/src-shell"
sh "cd /tmp/bcrepo/src-shell && rm -rf build && cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DBC_LTO=ON -DCMAKE_INSTALL_PREFIX=/usr \
    && cmake --build build && DESTDIR=/tmp/bcrepo/stage/bc-shell cmake --install build && test -x /tmp/bcrepo/stage/bc-shell/usr/lib/bc/bc-telon"
# Todo se abre, sin avisos y sin páginas en blanco, con el Qt de Arch (ci.yml solo prueba con el 6.4): si no, no se publica
install -D -m644 -t "$W/assets/wallpapers" "$TOP/assets/wallpapers/liquid-abismo.jpg"
sh "cd /tmp/bcrepo/src-shell && sh tests/abren.sh build/bc-shell"

# --- bc-core ----------------------------------------------------------------------------------
CO="$TOP/core/target/release"; [ -x "$CO/bc-daemon" ] || CO="$TOP/core/target/aarch64-unknown-linux-gnu/release"
for b in bc-daemon bc-settings-service bc-update-service bc-security-service bc-hardware-service bc-performance-service bc-antivirus-service; do
  install -D -m755 "$CO/$b" "$ST/bc-core/usr/bin/$b"
done
install -d "$ST/bc-core/usr/lib/systemd/user" "$ST/bc-core/etc/systemd/user/default.target.wants"
install -m644 "$TOP"/core/dist/systemd/*.service "$ST/bc-core/usr/lib/systemd/user/"
for u in "$TOP"/core/dist/systemd/*.service; do ln -sf "/usr/lib/systemd/user/$(basename "$u")" "$ST/bc-core/etc/systemd/user/default.target.wants/$(basename "$u")"; done

# --- bc-escritorio ----------------------------------------------------------------------------
E2="$ST/bc-escritorio"; O="$HERE/overlay"
install -d "$E2/usr/bin" "$E2/etc/bc/sway" "$E2/usr/share/applications" \
           "$E2/usr/share/icons/hicolor/scalable/apps"
install -m755 "$O"/usr/bin/bc-* "$E2/usr/bin/"
install -D -m644 "$HERE/VERSION" "$E2/usr/share/bc/version"      # versión de BC OS que se ve en Ajustes y en «Novedades»
install -m755 "$HERE/repo/bc-actualizar" "$E2/usr/bin/bc-actualizar"
install -D -m644 -t "$E2/usr/share/bc/qt" "$O"/usr/share/bc/qt/*       # controles de BC para apps Qt ajenas
install -D -m755 "$O/usr/lib/bc/bc-paquetes" "$E2/usr/lib/bc/bc-paquetes"
install -D -m755 "$O/usr/lib/bc/bc-actualizar-ventana" "$E2/usr/lib/bc/bc-actualizar-ventana"
install -D -m755 "$O/usr/lib/bc/bc-pantalla-login" "$E2/usr/lib/bc/bc-pantalla-login"
install -D -m755 "$O/usr/lib/bc/bc-instantanea" "$E2/usr/lib/bc/bc-instantanea"
install -D -m755 "$O/usr/lib/bc/bc-ampliar-disco" "$E2/usr/lib/bc/bc-ampliar-disco"
install -D -m755 "$O/usr/lib/bc/bc-es-vm" "$E2/usr/lib/bc/bc-es-vm"
install -D -m644 "$O/usr/lib/systemd/system/bc-ampliar-disco.service" "$E2/usr/lib/systemd/system/bc-ampliar-disco.service"
install -D -m644 -t "$E2/usr/share/libalpm/hooks" "$O"/usr/share/libalpm/hooks/*.hook
install -D -m644 -t "$E2/usr/share/glib-2.0/schemas" "$O"/usr/share/glib-2.0/schemas/*.gschema.override      # pacman los compila al instalar
install -D -m755 "$O/usr/lib/bc/sin-huella" "$E2/usr/lib/bc/sin-huella"
install -D -m644 "$O/usr/lib/tmpfiles.d/bc-huella.conf" "$E2/usr/lib/tmpfiles.d/bc-huella.conf"
install -D -m644 "$O/etc/pam.d/polkit-1" "$E2/etc/pam.d/polkit-1"
install -D -m644 "$O/usr/share/polkit-1/actions/org.bcos.paquetes.policy" "$E2/usr/share/polkit-1/actions/org.bcos.paquetes.policy"
install -D -m644 "$O/etc/polkit-1/rules.d/50-bcos-paquetes.rules" "$E2/etc/polkit-1/rules.d/50-bcos-paquetes.rules"
cp -a "$O/etc/bc/." "$E2/etc/bc/"
# Diálogos Abrir/Guardar de BC (portal FileChooser de bc-shell)
install -D -m644 "$O/usr/share/dbus-1/services/org.freedesktop.impl.portal.desktop.bc.service" "$E2/usr/share/dbus-1/services/org.freedesktop.impl.portal.desktop.bc.service"
install -D -m644 "$O/usr/share/xdg-desktop-portal/portals/bc.portal" "$E2/usr/share/xdg-desktop-portal/portals/bc.portal"
install -D -m644 "$O/usr/share/xdg-desktop-portal/bc-portals.conf" "$E2/usr/share/xdg-desktop-portal/bc-portals.conf"
install -D -m644 "$O/usr/share/xdg-desktop-portal/portals.conf" "$E2/usr/share/xdg-desktop-portal/portals.conf"
install -D -m644 "$O/usr/lib/firefox/distribution/policies.json" "$E2/usr/lib/firefox/distribution/policies.json"
install -D -m644 "$O/usr/lib/firefox/defaults/pref/bc-autoconfig.js" "$E2/usr/lib/firefox/defaults/pref/bc-autoconfig.js"
install -m644 "$O/usr/lib/firefox/bc.cfg" "$O/usr/lib/firefox/bc-firefox.css" "$E2/usr/lib/firefox/"
install -m644 "$O"/usr/share/applications/bc-*.desktop "$O/usr/share/applications/bc-mimeapps.list" "$E2/usr/share/applications/"
install -Dm644 -t "$ST/bc-fondos/usr/share/bc/wallpapers" "$TOP"/assets/wallpapers/*.jpg
install -Dm644 -t "$ST/bc-fondos/usr/share/bc/wallpapers/mini" "$TOP"/assets/wallpapers/mini/*.jpg
install -Dm644 -t "$ST/bc-fondos/usr/share/sounds/bc" "$TOP"/assets/sounds/*.wav
# También llegan con las actualizaciones: el arranque animado (Plymouth), las sesiones del login y su carpeta compartida
install -d "$E2/usr/share/plymouth/themes/bcos" "$E2/usr/share/bc/sessions"
# Tema de GRUB de BC OS (bc-grub lo copia a /boot/grub/themes)
install -d "$E2/usr/share/grub/themes"; cp -a "$O/usr/share/grub/themes/bcos" "$E2/usr/share/grub/themes/bcos"
install -m644 "$HERE"/plymouth/bcos/* "$E2/usr/share/plymouth/themes/bcos/"
install -m644 "$HERE"/overlay-dotfiles/usr/share/bc/sessions/*.desktop "$E2/usr/share/bc/sessions/"
# Entorno Dotfiles (bspwm): scripts, menús de la barra y configuración de referencia (bc-dotfiles-setup la aplica)
install -m755 "$HERE"/overlay-dotfiles/usr/bin/* "$E2/usr/bin/"
install -d "$E2/usr/share/bc/dotfiles"; cp -a "$HERE/overlay-dotfiles/usr/share/bc/dotfiles/." "$E2/usr/share/bc/dotfiles/"
[ -d "$HERE/overlay-dotfiles/etc/bc" ] && cp -a "$HERE/overlay-dotfiles/etc/bc/." "$E2/etc/bc/"
# Servicio de controladores del equipo (primer arranque / tras actualizar en equipos reales)
install -D -m644 "$O/etc/systemd/system/bc-drivers.service" "$E2/usr/lib/systemd/system/bc-drivers.service"
install -D -m644 "$O/etc/systemd/system/bc-autoactualizar.service" "$E2/usr/lib/systemd/system/bc-autoactualizar.service"
install -D -m644 "$O/etc/systemd/system/bc-autoactualizar.timer" "$E2/usr/lib/systemd/system/bc-autoactualizar.timer"
install -D -m644 "$O/etc/systemd/system/bc-gpu-freq.service" "$E2/usr/lib/systemd/system/bc-gpu-freq.service"
install -D -m644 "$O/etc/systemd/system/bc-planificador.service" "$E2/usr/lib/systemd/system/bc-planificador.service"
# Ajustes de memoria, disco, apagado y registro: antes solo iban en la imagen y los equipos ya instalados no los recibían
bash "$HERE/lib/ajustes.sh" "$O" "$E2"
bash "$HERE/lib/extras.sh" "$O" "$E2"      # impresoras, cortafuegos…
install -D -m644 "$O/etc/pacman.d/hooks/bc-hyprland-tiempo-real.hook" "$E2/usr/share/libalpm/hooks/bc-hyprland-tiempo-real.hook"
# Punteros propios de BC OS (redondeados, como los de macOS 27)
install -d "$E2/usr/share/icons"; cp -a "$TOP/icons/cursores/BC-cursors" "$E2/usr/share/icons/BC-cursors"
# Tema de iconos propio de BC OS (emblemas, dispositivos, apps)
[ -d "$TOP/icons/dist/theme/BC" ] && { install -d "$E2/usr/share/icons"; cp -a "$TOP/icons/dist/theme/BC" "$E2/usr/share/icons/BC"; }
install -D -m644 "$O/usr/lib/tmpfiles.d/bc-greeter.conf" "$E2/usr/lib/tmpfiles.d/bc-greeter.conf"
# fish: prompt con colores, saludo, temas (bc-tema) y abreviaturas de BC OS
install -d "$E2/etc/fish/functions" "$E2/etc/fish/conf.d" "$E2/usr/share/fish/tools/web_config/themes"
install -m644 "$O"/etc/fish/functions/*.fish "$E2/etc/fish/functions/"
install -m644 "$O/etc/fish/conf.d/bcos.fish" "$E2/etc/fish/conf.d/bcos.fish"
install -m644 "$O"/usr/share/fish/tools/web_config/themes/BC-*.theme "$E2/usr/share/fish/tools/web_config/themes/"
for pair in bc-files:system-file-manager bc-settings:preferences-system bc-monitor:utilities-system-monitor bc-store:gnome-software bc-installer:bc-installer \
            bc-terminal:utilities-terminal bc-calculator:accessories-calculator bc-notes:accessories-notes bc-preview:multimedia-photo-viewer \
            bc-calendar:bc-calendar bc-reminders:bc-reminders bc-music:multimedia-audio-player bc-photos:bc-photos bc-backup:bc-backup bc-passwords:bc-passwords bc-camera:bc-camera bc-mail:bc-mail bc-contacts:bc-contacts bc-clock:bc-clock bc-assistant:bc-assistant bc-restore:bc-restore bc-opencode:bc-opencode; do
  src="$TOP/shell/assets/apps/${pair#*:}.svg"; [ -f "$src" ] || src="$TOP/shell/assets/icons/${pair#*:}.svg"
  [ -f "$src" ] && install -m644 "$src" "$E2/usr/share/icons/hicolor/scalable/apps/${pair%%:*}.svg"
done

# --- yay (asistente del AUR, binario oficial) ---------------------------------------------------
source "$HERE/lib/yay.sh"; bc_yay "$ST/yay" "${BC_ARCH:-aarch64}" || true

# --- bc-sway: si no compila, no se publica nada (los equipos siguen con lo que tienen) ------------
bc_umount "$R"; trap - EXIT
BC_SWAY_DESTDIR=/tmp/bcrepo/stage/bc-sway bash "$HERE/build-bc-sway.sh" "$R"
bc_mount "$R"; trap 'bc_umount "$R"' EXIT

# --- ghostty (aarch64) ---------------------------------------------------------------------------
GHOSTTY_TAG="${GHOSTTY_TAG:-v1.4.0}"; GV="${GHOSTTY_TAG#v}"; GPKG=""
if [ "${BC_ARCH:-aarch64}" = aarch64 ]; then
  GREL=2; GPKG="$(ls "${BC_GHOSTTY_CACHE:-/nonexistent}"/ghostty-"$GV-$GREL"-aarch64.pkg.tar.zst 2>/dev/null | head -1 || true)"
  GOLD="$(ls "${BC_GHOSTTY_CACHE:-/nonexistent}"/ghostty-"$GV"-*-aarch64.pkg.tar.zst 2>/dev/null | head -1 || true)"
  if [ -z "$GPKG" ] && [ -n "$GOLD" ]; then      # misma versión, otra receta: se aprovecha lo ya compilado (y firmado por BC OS)
    mkdir -p "$ST/ghostty"; bsdtar -xpf "$GOLD" -C "$ST/ghostty" --exclude '.PKGINFO' --exclude '.MTREE' --exclude '.BUILDINFO'
  elif [ -z "$GPKG" ]; then
    # Se compila aparte (desmonta el rootfs al terminar) y se vuelve a montar
    bc_umount "$R"; trap - EXIT
    GHOSTTY_TAG="$GHOSTTY_TAG" BC_GHOSTTY_DESTDIR=/tmp/bcrepo/stage/ghostty bash "$HERE/build-ghostty.sh" "$R" || echo "AVISO: Ghostty no compiló; [bc] sigue sin él"
    bc_mount "$R"; trap 'bc_umount "$R"' EXIT
  fi
fi

# --- Módulos para el kernel de Arch Linux ARM (aarch64) --------------------------------------------
# bc-efidrm (la pantalla de VirtualBox en Mac) y los de VirtualBox, para la versión que hay hoy en Arch Linux ARM: sin
# ellos, al actualizar el kernel el equipo se quedaba sin escritorio. Los coloca bc-modulos. Si la pantalla no compila,
# no se publica nada: los equipos siguen con su kernel hasta que haya módulos.
if [ "${BC_ARCH:-aarch64}" = aarch64 ]; then
  # A veces pilla a Arch Linux ARM a medio subir un kernel (404 en las cabeceras): se vuelve a mirar en unos minutos
  for i in 1 2 3 4; do
    sh "pacman -Syu --needed --noconfirm --disable-sandbox linux-aarch64 linux-aarch64-headers" && break
    [ "$i" = 4 ] || { echo "Los espejos de Arch Linux ARM se están actualizando; nuevo intento en 3 minutos"; sleep 180; }
  done
  KV="$(ls "$R/usr/lib/modules" | grep aarch64-ARCH | sort -V | tail -1)"
  bc_umount "$R"; trap - EXIT
  bash "$HERE/build-efidrm.sh" "$R"
  bash "$HERE/build-vbox-guest.sh" "$R" || echo "AVISO: Guest Additions de VirtualBox sin compilar para $KV"
  bc_mount "$R"; trap 'bc_umount "$R"' EXIT
  M="$R/usr/lib/modules/$KV/extra"
  # Sin las fuentes del kernel (sus servidores a veces no responden): valen los ya publicados para este mismo kernel,
  # firmados por BC OS. Un corte ajeno no puede dejar a los equipos sin una corrección
  if [ ! -f "$M/bc-efidrm.ko" ]; then
    for p in "${BC_REPO_CACHE:-/nonexistent}"/bc-escritorio-*.pkg.tar.zst; do
      [ -f "$p" ] || continue
      mkdir -p "$W/mod" "$M"; bsdtar -xf "$p" -C "$W/mod" "usr/lib/bc/modulos/$KV" 2>/dev/null || continue
      for k in "$W/mod/usr/lib/bc/modulos/$KV"/*.ko; do [ -f "$M/${k##*/}" ] || cp "$k" "$M/"; done
      [ ! -f "$M/bc-efidrm.ko" ] || { echo "::warning::bc-efidrm para $KV: se aprovecha el ya publicado (${p##*/})"; break; }
    done
  fi
  [ -f "$M/bc-efidrm.ko" ] || { echo "ERROR: falta bc-efidrm para $KV" >&2; exit 1; }
  install -D -m644 -t "$E2/usr/lib/bc/modulos/$KV" "$M"/*.ko
  for b in VBoxService VBoxClient VBoxDRMClient VBoxControl; do
    if [ -f "$R/usr/bin/$b" ]; then install -D -m755 "$R/usr/bin/$b" "$E2/usr/lib/bc/vbox/$b"; fi
  done
  ls -R "$E2/usr/lib/bc/modulos"
fi

# --- PKGBUILDs --------------------------------------------------------------------------------
source "$HERE/lib/rootfs.sh"
BASE="$(bc_packages "${BC_ARCH:-aarch64}" | tr ' ' '\n' | grep -v '^$' | sed "s/.*/'&'/" | tr '\n' ' ')"
mk() {   # nombre arch descripción depends backup
  local n="$1" a="$2" d="$3" deps="$4" bk="${5:-}"
  mkdir -p "$W/pkg/$n"
  cat > "$W/pkg/$n/PKGBUILD" <<P
pkgname=$n
pkgver=$VER
pkgrel=1
pkgdesc="$d"
arch=('$a')
url='https://github.com/borjacandeel/BC-OS'
license=('custom')
depends=($deps)
backup=($bk)
options=(!strip !debug !lto)
package() { [ -d /tmp/bcrepo/stage/$n ] && cp -a /tmp/bcrepo/stage/$n/. "\$pkgdir/" || true; }
P
}
A="${BC_ARCH:-aarch64}"
mk bc-shell "$A" "BC Shell: escritorio Golden Gate y apps de BC OS" "'qt6-declarative' 'layer-shell-qt' 'qtermwidget' 'libpulse' 'gtk3' 'libdrm'"
mk bc-core "$A" "BC Core: servicios del sistema de BC OS" ""
mk bc-fondos any "Fondos de pantalla y sonidos de BC OS" ""
mk bc-escritorio any "Sesión y configuración de BC OS" "'bc-shell' 'bc-fondos' 'sway' 'bc-sway' 'wlr-randr' 'jq' 'grim' 'slurp' 'wl-clipboard' 'wf-recorder' 'xdg-desktop-portal' 'xdg-desktop-portal-gtk'"
mk bc-sway "$A" "Compositor de BC OS: sway con el marco de ventanas de macOS para cualquier app" "'sway' 'wlroots0.20'"
mk yay "$A" "yay: asistente del AUR (binario oficial de Jguer/yay, GPL-3.0)" "'pacman' 'git'"
# Ghostty: la terminal por defecto en equipos con GPU (bc-terminal); en aarch64 desde [bc], en x86_64 desde [extra]
DOTF="$(bc_packages_dotfiles | tr ' ' '\n' | grep -v '^$' | sed "s/.*/'&'/" | tr '\n' ' ')"
mk bc-dotfiles any "Entorno Dotfiles de BC OS (bspwm, polybar, picom y rofi). Se puede quitar" "'bc-escritorio' $DOTF"
mk bc-os any "BC OS: metapaquete del sistema completo" "'bc-shell' 'bc-core' 'bc-escritorio' 'yay' $([ "$A" = aarch64 ] || echo "'ghostty'") $BASE"
PKGS="bc-shell bc-core bc-fondos bc-sway bc-escritorio yay bc-dotfiles bc-os"
if [ -d "$ST/ghostty/usr/bin" ]; then
  rm -f "$ST/ghostty/usr/share/terminfo/g/ghostty"      # es de ncurses
  mk ghostty "$A" "Ghostty: terminal rápida por GPU (compilada para BC OS)" "'gtk4' 'libadwaita' 'gtk4-layer-shell'"
  sed -i "s/^pkgver=.*/pkgver=$GV/; s/^pkgrel=.*/pkgrel=$GREL/; s/^options=.*/options=(!debug !lto)/" "$W/pkg/ghostty/PKGBUILD"
  PKGS="$PKGS ghostty"
fi
sh "id builder >/dev/null 2>&1 || useradd -m builder; chown -R builder /tmp/bcrepo/pkg"
huella() {   # contenido del paquete (rutas, permisos, enlaces y datos) y su receta, sin la versión
  { [ -d "$ST/$1" ] && ( cd "$ST/$1"; find . -printf '%p %y %m %l\n' | LC_ALL=C sort; find . -type f -print0 | LC_ALL=C sort -z | xargs -0r sha256sum )
    grep -v '^pkgver=' "$W/pkg/$1/PKGBUILD"; } | sha256sum | cut -c1-64
}
for n in $PKGS; do
  h="$(huella "$n")"; f="$(awk -v n="$n" -v h="$h" '$1 == n && $2 == h { print $3 }' "${BC_REPO_CACHE:-/nonexistent}/contenido.txt" 2>/dev/null | tail -1 || true)"
  if [ -n "$f" ] && [ "$f" = "${f##*/}" ] && [ -f "$BC_REPO_CACHE/$f" ]; then
    cp "$BC_REPO_CACHE/$f" "$OUT/"; echo "$n $h $f" >> "$OUT/contenido.txt"; echo "= $n sin cambios: se queda $f"; continue
  fi
  sh "cd /tmp/bcrepo/pkg/$n && su builder -c 'PKGEXT=.pkg.tar.zst makepkg -f --nodeps --noconfirm'"
  echo "$n $h $(basename "$(ls "$W/pkg/$n"/*.pkg.tar.zst | head -1)")" >> "$OUT/contenido.txt"
done
find "$W/pkg" -name '*.pkg.tar.zst' -exec cp -t "$OUT/" {} +
[ -z "$GPKG" ] || cp "$GPKG" "$OUT/"
# WordCraft, GridCraft, PdfCraft y LightCraft: los paquetes de su autor, sin tocar (externos.txt)
bash "$HERE/repo/externos.sh" "$A" "$OUT" "${BC_REPO_CACHE:-/nonexistent}"
# ¿Arrancan con las bibliotecas de hoy de Arch? (en ARM64 el runner es ARM64: se prueba de verdad)
while read -r n _ m _ u; do
  [ "$m" = "$A" ] && [ -f "$OUT/${u##*/}" ] || continue
  mkdir -p "$W/prueba"; bsdtar -xf "$OUT/${u##*/}" -C "$W/prueba" "usr/bin/$n"
  sh "HOME=/tmp timeout 60 /tmp/bcrepo/prueba/usr/bin/$n --version" || echo "::warning::$n no arranca en $A"
  rm -rf "$W/prueba"
done < "$HERE/repo/externos.txt"
# Base de datos del repositorio (bc.db/bc.files como archivos normales: GitHub Releases no admite enlaces)
cp -a "$OUT" "$W/out"
sh "cd /tmp/bcrepo/out && rm -f bc.db* bc.files* && repo-add -q bc.db.tar.gz \$(ls -t *.pkg.tar.zst)"
cp "$W/out/bc.db.tar.gz" "$OUT/bc.db"; cp "$W/out/bc.files.tar.gz" "$OUT/bc.files"
cp "$W/out/bc.db.tar.gz" "$W/out/bc.files.tar.gz" "$OUT/"
rm -rf "$W"
ls -la "$OUT"
