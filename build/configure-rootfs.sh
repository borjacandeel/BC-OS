#!/usr/bin/env bash
# Configura un rootfs Arch Linux ARM como BC OS: español, usuarios, /home, /root, servicios.
# Uso: configure-rootfs.sh <rootfs>
set -euo pipefail
R="${1:?uso: $0 <rootfs>}"
HERE="$(cd "$(dirname "$0")" && pwd)"
source "$HERE/lib/chroot.sh"
bc_binfmt; bc_mount "$R"; trap 'bc_umount "$R"' EXIT
sh() { bc_chroot "$R" bash -c "$*"; }

# Identidad
install -m644 "$HERE/overlay/etc/os-release" "$R/etc/os-release"
install -D -m644 /dev/stdin "$R/usr/share/bc/version" <<<"$(. "$HERE/overlay/etc/os-release"; echo "$VERSION_ID")"
install -m644 "$HERE/overlay/etc/issue" "$R/etc/issue"
echo "bcos" > "$R/etc/hostname"
printf '127.0.0.1 localhost\n::1 localhost\n127.0.1.1 bcos\n' > "$R/etc/hosts"

# Idioma, teclado, zona horaria (español de España)
sed -i 's/^#\(es_ES.UTF-8\)/\1/; s/^#\(en_US.UTF-8\)/\1/' "$R/etc/locale.gen"
sh locale-gen
printf 'LANG=es_ES.UTF-8\nLC_MESSAGES=es_ES.UTF-8\nLANGUAGE=es_ES:en_US\n' > "$R/etc/locale.conf"
printf 'KEYMAP=es\n' > "$R/etc/vconsole.conf"
ln -sf /usr/share/zoneinfo/Europe/Madrid "$R/etc/localtime"

# Directorios de usuario en español (plantilla para todos los usuarios nuevos)
S="$R/etc/skel"
mkdir -p "$S/Escritorio" "$S/Documentos" "$S/Descargas" "$S/Imágenes" "$S/Música" "$S/Vídeos" "$S/Público" "$S/Plantillas" "$S/.config"
cat > "$S/.config/user-dirs.dirs" <<'E'
XDG_DESKTOP_DIR="$HOME/Escritorio"
XDG_DOCUMENTS_DIR="$HOME/Documentos"
XDG_DOWNLOAD_DIR="$HOME/Descargas"
XDG_MUSIC_DIR="$HOME/Música"
XDG_PICTURES_DIR="$HOME/Imágenes"
XDG_PUBLICSHARE_DIR="$HOME/Público"
XDG_TEMPLATES_DIR="$HOME/Plantillas"
XDG_VIDEOS_DIR="$HOME/Vídeos"
E
echo "es_ES" > "$S/.config/user-dirs.locale"
install -m644 "$HERE/overlay/etc/skel/.bashrc" "$S/.bashrc"
mkdir -p "$S/.config/fish"; install -m644 "$HERE/overlay/etc/skel/.config/fish/config.fish" "$S/.config/fish/config.fish"
install -D -m644 "$HERE/overlay/etc/fish/conf.d/bcos.fish" "$R/etc/fish/conf.d/bcos.fish"
mkdir -p "$R/usr/share/fish/tools/web_config/themes"; install -m644 "$HERE"/overlay/usr/share/fish/tools/web_config/themes/BC-*.theme "$R/usr/share/fish/tools/web_config/themes/"
for fn in fish_prompt fish_greeting fish_title bc-tema; do install -D -m644 "$HERE/overlay/etc/fish/functions/$fn.fish" "$R/etc/fish/functions/$fn.fish"; done
sed -i '/# BC OS: iniciar la sesión gráfica/,$d' "$S/.bash_profile"
cat "$HERE/overlay/etc/skel/.bash_profile" >> "$S/.bash_profile"
install -m755 "$HERE/overlay/usr/bin/bc-session" "$HERE/overlay/usr/bin/bc-wm-mode" "$HERE/overlay/usr/bin/bc-ctl" "$HERE/overlay/usr/bin/bc-terminal" "$HERE/overlay/usr/bin/bc-screenshot" "$HERE/overlay/usr/bin/bc-display" "$HERE/overlay/usr/bin/bc-appearance" "$R/usr/bin/"
# TODAS las órdenes bc-* del sistema (antes una lista a mano: bc-render-apply, bc-idle y bc-grub no llegaban a la ISO)
install -m755 "$HERE"/overlay/usr/bin/bc-* "$R/usr/bin/"
# Tema de GRUB de BC OS (instalador, ISO BIOS y bc-grub)
install -d "$R/usr/share/grub/themes"; cp -a "$HERE/overlay/usr/share/grub/themes/bcos" "$R/usr/share/grub/themes/"
install -D -m644 "$HERE/overlay/etc/bc/sway/efectos.conf" "$R/etc/bc/sway/efectos.conf"
# Hyprland (con aceleración 3D): animaciones fluidas tipo macOS
install -D -m644 "$HERE/overlay/etc/bc/hypr/hyprland.lua" "$R/etc/bc/hypr/hyprland.lua"
install -D -m644 "$HERE/overlay/etc/bc/sway/claro.conf" "$R/etc/bc/sway/claro.conf"
for f in alacritty alacritty-oscuro alacritty-claro; do install -D -m644 "$HERE/overlay/etc/bc/$f.toml" "$R/etc/bc/$f.toml"; done
install -D -m644 "$HERE/overlay/etc/bc/ghostty.conf" "$R/etc/bc/ghostty.conf"
# Apps de BC en el lanzador, Spotlight y el Dock (Archivos, Ajustes del Sistema, Monitor de Actividad, Tienda, Terminal)
install -m644 "$HERE"/overlay/usr/share/applications/bc-*.desktop "$R/usr/share/applications/"
# Repositorio propio de BC OS ([bc], publicado en GitHub Releases por .github/workflows/repo.yml) antes de [core],
# para que los paquetes de BC tengan prioridad. bc-actualizar actualiza desde ahí (y la Tienda lo usa).
install -m755 "$HERE/repo/bc-actualizar" "$R/usr/bin/bc-actualizar"
# Instantáneas antes de cada cambio de paquetes (gancho de pacman) y bc-restaurar; la caché guarda 3 versiones
install -D -m755 "$HERE/overlay/usr/lib/bc/bc-actualizar-ventana" "$R/usr/lib/bc/bc-actualizar-ventana"
install -D -m755 "$HERE/overlay/usr/lib/bc/bc-pantalla-login" "$R/usr/lib/bc/bc-pantalla-login"
install -D -m755 "$HERE/overlay/usr/lib/bc/bc-instantanea" "$R/usr/lib/bc/bc-instantanea"
# Máquinas virtuales: al ampliar el disco, BC OS usa solo el espacio nuevo
install -D -m755 "$HERE/overlay/usr/lib/bc/bc-ampliar-disco" "$R/usr/lib/bc/bc-ampliar-disco"
install -D -m755 "$HERE/overlay/usr/lib/bc/bc-es-vm" "$R/usr/lib/bc/bc-es-vm"
install -D -m644 "$HERE/overlay/usr/lib/systemd/system/bc-ampliar-disco.service" "$R/usr/lib/systemd/system/bc-ampliar-disco.service"
sh "systemctl enable bc-ampliar-disco.service" || true
install -D -m644 -t "$R/usr/share/libalpm/hooks" "$HERE"/overlay/usr/share/libalpm/hooks/*.hook
install -m755 "$HERE/overlay/usr/bin/bc-restaurar" "$HERE/overlay/usr/bin/bc-rendimiento" "$R/usr/bin/"
sh "systemctl enable paccache.timer 2>/dev/null || true"
# Descargas en paralelo
sh "sed -i 's/^#*ParallelDownloads.*/ParallelDownloads = 6/' /etc/pacman.conf; grep -q ^ParallelDownloads /etc/pacman.conf || sed -i 's/^\[options\]/[options]\nParallelDownloads = 6/' /etc/pacman.conf"
# Diálogos Abrir/Guardar de BC para todas las apps (backend de xdg-desktop-portal: bc-shell --portal)
install -D -m644 "$HERE/overlay/usr/share/dbus-1/services/org.freedesktop.impl.portal.desktop.bc.service" "$R/usr/share/dbus-1/services/org.freedesktop.impl.portal.desktop.bc.service"
install -D -m644 "$HERE/overlay/usr/share/xdg-desktop-portal/portals/bc.portal" "$R/usr/share/xdg-desktop-portal/portals/bc.portal"
install -D -m644 "$HERE/overlay/usr/share/xdg-desktop-portal/bc-portals.conf" "$R/usr/share/xdg-desktop-portal/bc-portals.conf"
install -D -m644 "$HERE/overlay/usr/share/xdg-desktop-portal/portals.conf" "$R/usr/share/xdg-desktop-portal/portals.conf"
# Tienda sin contraseña para administradores con sesión activa (polkit + ayudante restringido)
install -D -m755 "$HERE/overlay/usr/lib/bc/bc-paquetes" "$R/usr/lib/bc/bc-paquetes"
install -D -m755 "$HERE/overlay/usr/lib/bc/sin-huella" "$R/usr/lib/bc/sin-huella"
install -D -m644 "$HERE/overlay/usr/lib/tmpfiles.d/bc-huella.conf" "$R/usr/lib/tmpfiles.d/bc-huella.conf"
install -D -m644 "$HERE/overlay/usr/share/polkit-1/actions/org.bcos.paquetes.policy" "$R/usr/share/polkit-1/actions/org.bcos.paquetes.policy"
install -D -m644 "$HERE/overlay/etc/polkit-1/rules.d/50-bcos-paquetes.rules" "$R/etc/polkit-1/rules.d/50-bcos-paquetes.rules"
# Firma del repositorio [bc]: si está la clave pública del creador (build/repo/bcos-repo.asc), pacman la confía y
# exige paquetes firmados; si no, el repositorio se acepta sin firma (como hasta ahora).
BC_SIG="Optional TrustAll"
if [ -f "$HERE/repo/bcos-repo.asc" ]; then
  cp "$HERE/repo/bcos-repo.asc" "$R/tmp/bcos-repo.asc"
  FPR="$(gpg --with-colons --show-keys "$HERE/repo/bcos-repo.asc" 2>/dev/null | awk -F: '/^fpr/{print $10; exit}')"
  sh "pacman-key --init >/dev/null 2>&1 || true; pacman-key --add /tmp/bcos-repo.asc && pacman-key --lsign-key $FPR" && BC_SIG="Required"
  rm -f "$R/tmp/bcos-repo.asc"
fi
if ! grep -q '^\[bc\]' "$R/etc/pacman.conf"; then
  sed -i '0,/^\[core\]/s//# Repositorio propio de BC OS (GitHub). Firmado cuando el creador añada la clave (ver build\/repo\/LEEME.md)\n[bc]\nSigLevel = '"$BC_SIG"'\nServer = https:\/\/github.com\/borjacandeel\/BC-OS\/releases\/download\/repo-$arch\n\n[core]/' "$R/etc/pacman.conf"
fi
# Iconos propios de las apps de BC (estilo Golden Gate, icons/src/app) como bc-<app> en hicolor
HI="$R/usr/share/icons/hicolor/scalable/apps"; mkdir -p "$HI"
for pair in bc-files:system-file-manager bc-settings:preferences-system bc-monitor:utilities-system-monitor bc-store:gnome-software bc-installer:bc-installer \
            bc-terminal:utilities-terminal bc-calculator:accessories-calculator bc-notes:accessories-notes bc-preview:multimedia-photo-viewer \
            bc-calendar:bc-calendar bc-reminders:bc-reminders bc-music:multimedia-audio-player bc-photos:bc-photos bc-backup:bc-backup bc-passwords:bc-passwords bc-camera:bc-camera bc-mail:bc-mail bc-contacts:bc-contacts \
            bc-clock:bc-clock bc-assistant:bc-assistant bc-restore:bc-restore bc-opencode:bc-opencode; do
  src="$HERE/../shell/assets/apps/${pair#*:}.svg"; [ -f "$src" ] || src="$HERE/../shell/assets/icons/${pair#*:}.svg"
  [ -f "$src" ] && install -m644 "$src" "$HI/${pair%%:*}.svg"
done
sh "gtk-update-icon-cache -q -f /usr/share/icons/hicolor" 2>/dev/null || true
# Con qué se abre cada archivo (también en el escritorio Dotfiles, que no se llama «BC»)
install -m644 "$HERE/overlay/usr/share/applications/bc-mimeapps.list" "$R/usr/share/applications/"
install -D -m644 "$HERE/overlay/usr/share/applications/bc-mimeapps.list" "$R/etc/xdg/mimeapps.list"
install -D -m644 "$HERE/overlay/etc/xdg/foot/foot.ini" "$R/etc/xdg/foot/foot.ini"
install -D -m644 -t "$R/usr/share/glib-2.0/schemas" "$HERE"/overlay/usr/share/glib-2.0/schemas/*.gschema.override
sh "glib-compile-schemas /usr/share/glib-2.0/schemas" 2>/dev/null || true
install -D -m644 "$HERE/../shell/assets/wallpaper-default.png" "$R/usr/share/bc/wallpaper-default.png"
mkdir -p "$R/usr/share/bc/wallpapers"; install -m644 "$HERE"/../assets/wallpapers/*.jpg "$R/usr/share/bc/wallpapers/"
install -Dm644 -t "$R/usr/share/bc/wallpapers/mini" "$HERE"/../assets/wallpapers/mini/*.jpg   # miniaturas para Ajustes y Bienvenida
install -Dm644 -t "$R/usr/share/bc/qt" "$HERE"/overlay/usr/share/bc/qt/*   # controles de BC para apps Qt ajenas (qt6ct)
# Sonidos originales de la interfaz (Golden Gate)
mkdir -p "$R/usr/share/sounds/bc"; install -m644 "$HERE"/../assets/sounds/*.wav "$R/usr/share/sounds/bc/"
install -D -m644 "$HERE/overlay/etc/bc/sway/config" "$R/etc/bc/sway/config"
install -m644 "$HERE/overlay/etc/bc/sway/keyboard.conf" "$R/etc/bc/sway/keyboard.conf"
install -m644 "$HERE/overlay/etc/bc/atajos.txt" "$R/etc/bc/atajos.txt"
install -m644 "$HERE/overlay/etc/bc/fastfetch.jsonc" "$HERE/overlay/etc/bc/fastfetch-logo.txt" "$R/etc/bc/"
# Entorno «Dotfiles (bspwm)» (X11), elegible en el login y en Configuración (ver build/overlay-dotfiles/LEEME.md)
DF="$HERE/overlay-dotfiles"
mkdir -p "$R/usr/share/bc/sessions" "$R/usr/share/bc/dotfiles"
cp -a "$DF/usr/share/bc/sessions/." "$R/usr/share/bc/sessions/"
cp -a "$DF/usr/share/bc/dotfiles/." "$R/usr/share/bc/dotfiles/"
for f in "$DF"/usr/bin/*; do install -m755 "$f" "$R/usr/bin/$(basename "$f")"; done
install -m644 "$DF/etc/bc/atajos-dotfiles.txt" "$R/etc/bc/atajos-dotfiles.txt"
install -D -m644 "$DF/etc/X11/xorg.conf.d/10-bcos-input.conf" "$R/etc/X11/xorg.conf.d/10-bcos-input.conf"
install -D -m644 /dev/stdin "$R/etc/X11/Xwrapper.config" <<'XW'
allowed_users=anybody
needs_root_rights=auto
XW
install -d -m1777 "$R/var/lib/bc-greeter"      # elección de entorno por usuario (la escribe cada usuario; la lee el login)
install -D -m644 "$HERE/overlay/usr/lib/firefox/distribution/policies.json" "$R/usr/lib/firefox/distribution/policies.json"
# Firefox como macOS: semáforo y esquinas (autoconfig carga bc-firefox.css en la interfaz)
install -D -m644 "$HERE/overlay/usr/lib/firefox/defaults/pref/bc-autoconfig.js" "$R/usr/lib/firefox/defaults/pref/bc-autoconfig.js"
install -m644 "$HERE/overlay/usr/lib/firefox/bc.cfg" "$HERE/overlay/usr/lib/firefox/bc-firefox.css" "$R/usr/lib/firefox/"   # Firefox usa la barra de título del sistema (semáforo a la izquierda)
install -D -m644 "$HERE/overlay/etc/fonts/local.conf" "$R/etc/fonts/local.conf"
bash "$HERE/lib/ajustes.sh" "$HERE/overlay" "$R"   # memoria, disco, apagado y registro (los mismos que lleva [bc])
install -D -m440 "$HERE/overlay/etc/sudoers.d/10-bcos-pwfeedback" "$R/etc/sudoers.d/10-bcos-pwfeedback"
install -D -m644 "$HERE/overlay/etc/systemd/system/getty@tty1.service.d/autologin.conf" "$R/etc/systemd/system/getty@tty1.service.d/autologin.conf"

# /root para root (0700), /home para usuarios (0755)
chmod 755 "$R/home"; chmod 700 "$R/root"
cp -a "$S/." "$R/root/" 2>/dev/null || true; chmod 700 "$R/root"

# Usuarios: se elimina el usuario por defecto 'alarm'; se bloquea root; usuario 'bc' con cambio de contraseña obligatorio
sh "userdel -r alarm 2>/dev/null || true"
sh "passwd -l root"
sh "userdel -r bc 2>/dev/null || true"
sh "useradd -m -G wheel,audio,video,input -s /usr/bin/fish -c 'BC' bc"
sh "echo 'bc:bcos' | chpasswd"
install -m440 "$HERE/overlay/etc/sudoers.d/10-wheel" "$R/etc/sudoers.d/10-wheel"

# Tema de iconos BC (Freedesktop) como tema por defecto
mkdir -p "$R/usr/share/icons"; rm -rf "$R/usr/share/icons/BC"
cp -a "$HERE/../icons/dist/theme/BC" "$R/usr/share/icons/BC"
# Qogir (vinceliuice, GPL-3.0): iconos de aplicaciones y archivos; la interfaz del shell usa el pack BC
rm -rf "$R/usr/share/icons/Qogir"; cp -a "$HERE/../icons/qogir/Qogir" "$R/usr/share/icons/Qogir"
mkdir -p "$R/usr/share/licenses/qogir-icon-theme"; cp "$HERE/../icons/qogir/COPYING" "$HERE/../icons/qogir/AUTHORS" "$R/usr/share/licenses/qogir-icon-theme/"
# Iconos por defecto: MacOS-Like-Dark (GPL-3.0; ya hecho, en build/iconos)
bash "$HERE/build-icons-maclike.sh" "$R"
# Punteros propios de BC OS (redondeados, como los de macOS 27; icons/cursores)
rm -rf "$R/usr/share/icons/BC-cursors"; cp -a "$HERE/../icons/cursores/BC-cursors" "$R/usr/share/icons/BC-cursors"
ICONS=MacOS-Like-Dark; [ -d "$R/usr/share/icons/MacOS-Like-Dark" ] || ICONS=Qogir
mkdir -p "$R/etc/gtk-3.0" "$R/etc/gtk-4.0"
# Tema GTK estilo macOS para las apps externas: MacTahoe (vinceliuice, MIT), ya compilado; copia de la carpeta «release» de su
# repositorio (1e45e19f510e), aquí dentro: un 503 al bajarlo dejaba la imagen sin él
GTKTHEME=Adwaita-dark
mkdir -p "$R/usr/share/themes"
for t in MacTahoe-Dark MacTahoe-Light; do tar -xJf "$HERE/gtk/$t.tar.xz" -C "$R/usr/share/themes" || echo "AVISO: sin el tema GTK $t"; done
[ -d "$R/usr/share/themes/MacTahoe-Dark" ] && GTKTHEME=MacTahoe-Dark && install -m644 "$HERE/gtk/COPYING" "$R/usr/share/themes/MacTahoe-Dark/COPYING"
# Interfaz con Inter (métricas próximas a SF Pro, como el escritorio Golden Gate); monoespaciada: CaskaydiaCove
printf '[Settings]\ngtk-theme-name=%s\ngtk-icon-theme-name=%s\ngtk-cursor-theme-name=BC-cursors\ngtk-cursor-theme-size=24\ngtk-font-name=Inter 10\ngtk-application-prefer-dark-theme=1\ngtk-decoration-layout=close,minimize,maximize:\n' "$GTKTHEME" "$ICONS" | tee "$R/etc/gtk-3.0/settings.ini" > "$R/etc/gtk-4.0/settings.ini"
# Botones de ventana a la izquierda como en macOS también en apps GTK4/libadwaita (Ghostty en Hyprland, etc.)
install -d "$R/etc/dconf/db/local.d" "$R/etc/dconf/profile"
printf "[org/gnome/desktop/wm/preferences]\nbutton-layout='close,minimize,maximize:'\n\n[org/gnome/desktop/interface]\nfont-name='Inter 10'\nmonospace-font-name='DejaVu Sans Mono 11'\ncolor-scheme='prefer-dark'\ncursor-theme='BC-cursors'\ncursor-size=24\n" > "$R/etc/dconf/db/local.d/00-bcos"
printf 'user-db:user\nsystem-db:local\n' > "$R/etc/dconf/profile/user"
sh "command -v dconf >/dev/null && dconf update" || true

install -D -m644 /dev/stdin "$R/usr/share/icons/default/index.theme" <<'CUR'
[Icon Theme]
Inherits=BC-cursors
CUR

# Reducción de tamaño solo en ARM64 (máquinas virtuales; BC_KEEP_FIRMWARE=1 conserva todo el firmware): se quitan los
# firmware de GPU/CPU x86 y se mantienen los de Wi-Fi/Bluetooth. En x86_64 se instala en PCs reales: sin el firmware
# de amdgpu/radeon/nvidia/intel la GPU no acelera (AMD ni siquiera da imagen) y todo va lento y con fallos.
# x86_64: se quita el firmware de servidores y SoC (Mellanox, Netronome, QLogic, LiquidIO, Qualcomm SoC y «other»):
# con todo, la ISO pasaba de 2 GiB, el máximo de un archivo en GitHub Releases
if [[ "${BC_KEEP_FIRMWARE:-0}" != "1" && "${BC_ARCH:-aarch64}" = x86_64 ]]; then
  FW="$(sh "pacman -Qq | grep -E '^linux-firmware-(mellanox|nfp|qlogic|liquidio|qcom|other)$' | tr '\n' ' '")"
  [[ -n "$FW" ]] && sh "pacman -Rdd --noconfirm --disable-sandbox $FW" || true
fi
if [[ "${BC_KEEP_FIRMWARE:-0}" != "1" && "${BC_ARCH:-aarch64}" != x86_64 ]]; then
  FW="$(sh "pacman -Qq | grep -E '^linux-firmware-(amd|amdgpu|intel|nvidia|radeon|cirrus|ti|other)$' | tr '\n' ' '")"
  [[ -n "$FW" ]] && sh "pacman -Rdd --noconfirm --disable-sandbox $FW" || true
fi
sh "pacman -Q labwc >/dev/null 2>&1 && pacman -Rns --noconfirm --disable-sandbox labwc || true"
source "$HERE/lib/rootfs.sh"
PKS="$(bc_packages "${BC_ARCH:-aarch64}") $(bc_packages_dotfiles)"
# yay: instalar del AUR como en Arch (pide las herramientas de compilar la primera vez)
source "$HERE/lib/yay.sh"; bc_yay "$R" "${BC_ARCH:-aarch64}" || echo "AVISO: no se pudo instalar yay"
sh "pacman -S --needed --noconfirm --disable-sandbox $PKS" || for p in $PKS; do sh "pacman -S --needed --noconfirm --disable-sandbox $p" || echo "AVISO: falta $p"; done
# x86_64: firmware GSP de NVIDIA Turing y posteriores (cientos de MB, solo para nouveau en esas tarjetas, que suelen
# usar el controlador propietario): fuera para que la ISO no pase de 2 GiB. Kepler, Maxwell y Pascal (p. ej. GT 710)
# se quedan con el suyo. Una actualización del paquete los vuelve a poner en el sistema instalado.
if [[ "${BC_KEEP_FIRMWARE:-0}" != "1" && "${BC_ARCH:-aarch64}" = x86_64 ]]; then
  rm -rf "$R"/usr/lib/firmware/nvidia/{tu1*,ga1*,ad1*,gh1*,gb1*,gb2*}
  du -sh "$R/usr/lib/firmware" || true
fi
find "$R/usr/share/locale" -mindepth 1 -maxdepth 1 ! -name 'es*' ! -name 'en*' ! -name 'locale.alias' -exec rm -rf {} + 2>/dev/null || true
rm -rf "$R/usr/share/doc" "$R/usr/share/man" "$R/usr/share/info" "$R/usr/share/gtk-doc" "$R/usr/share/help" 2>/dev/null || true

# Instalador (bc-install) disponible en el sistema
mkdir -p "$R/usr/lib/bc-install"
cp -a "$HERE/installer/bc-install" "$HERE/installer/lang" "$R/usr/lib/bc-install/"
chmod 755 "$R/usr/lib/bc-install/bc-install"; ln -sf ../lib/bc-install/bc-install "$R/usr/bin/bc-install"

# Login gráfico con greetd (greeter propio) y respaldo de autologin
install -D -m644 "$HERE/overlay/etc/greetd/config.toml" "$R/etc/greetd/config.toml"
install -m755 "$HERE/overlay/usr/bin/bc-greeter-session" "$R/usr/bin/bc-greeter-session"
install -D -m644 "$HERE/overlay/usr/lib/tmpfiles.d/bc-greeter.conf" "$R/usr/lib/tmpfiles.d/bc-greeter.conf"
install -m644 "$HERE/overlay/etc/pam.d/bc-lock" "$HERE/overlay/etc/pam.d/polkit-1" "$R/etc/pam.d/"
bash "$HERE/overlay/usr/lib/bc/bc-llavero" "$R"      # el llavero se abre al entrar con la contraseña
install -m644 "$HERE/overlay/etc/systemd/system/bc-login-fallback.path" "$HERE/overlay/etc/systemd/system/bc-login-fallback.service" "$R/etc/systemd/system/"
install -m755 "$HERE/overlay/usr/bin/bc-drivers" "$R/usr/bin/bc-drivers"
install -m644 "$HERE/overlay/etc/systemd/system/bc-drivers.service" "$R/etc/systemd/system/bc-drivers.service"
install -m644 "$HERE/overlay/etc/systemd/system/bc-autoactualizar.service" "$HERE/overlay/etc/systemd/system/bc-autoactualizar.timer" "$R/etc/systemd/system/"
sh "systemctl enable bc-autoactualizar.timer" || true
install -m644 "$HERE/overlay/etc/systemd/system/bc-gpu-freq.service" "$R/etc/systemd/system/"
sh "systemctl enable bc-gpu-freq.service" || true   # gráfica Intel sin bajar a 300 MHz entre fotogramas (tirones)
install -m644 "$HERE/overlay/etc/systemd/system/bc-planificador.service" "$R/etc/systemd/system/"
sh "systemctl enable bc-planificador.service" || true   # scx_lavd (x86_64 con linux-zen): latencia baja con carga, como CachyOS
# Hyprland con CAP_SYS_NICE sube su hilo de render a tiempo real: ningún fotograma perdido aunque la CPU vaya llena
install -D -m644 "$HERE/overlay/etc/pacman.d/hooks/bc-hyprland-tiempo-real.hook" "$R/etc/pacman.d/hooks/bc-hyprland-tiempo-real.hook"
sh "command -v setcap >/dev/null && [ -x /usr/bin/Hyprland ] && setcap cap_sys_nice+ep /usr/bin/Hyprland" || true
install -m644 "$HERE/overlay/etc/systemd/system/bc-pantalla-respaldo.service" "$R/etc/systemd/system/"
sh "systemctl enable bc-pantalla-respaldo.service" || true   # VMs ARM sin controlador gráfico: DRM sobre el framebuffer UEFI
sh "systemctl enable greetd.service bc-login-fallback.path && systemctl set-default graphical.target"
sh "systemctl --global enable pipewire.socket pipewire-pulse.socket wireplumber.service"

# Servicios mínimos
sh "systemctl disable systemd-networkd systemd-networkd.socket systemd-networkd-wait-online 2>/dev/null || true"
rm -f "$R"/etc/systemd/network/*.network
sh "getent group games >/dev/null && chgrp games /var/games" || true      # el paquete lo trae de un grupo que no existe
sh "systemctl enable NetworkManager NetworkManager-dispatcher systemd-timesyncd systemd-resolved nftables bluetooth"
# SSH apagado de serie: se enciende en Ajustes ▸ Acceso remoto. bluetoothd solo arranca si hay adaptador (udev y su propia condición)
sh "systemctl disable sshd 2>/dev/null || true"
install -D -m644 "$HERE/overlay/etc/ssh/sshd_config.d/10-bcos.conf" "$R/etc/ssh/sshd_config.d/10-bcos.conf"
install -D -m644 "$HERE/overlay/etc/nftables.conf" "$R/etc/nftables.conf"
# Impresoras, VPN y cortafuegos
bash "$HERE/lib/extras.sh" "$HERE/overlay" "$R"
sh "/usr/lib/bc/bc-impresion" || true

# Bases de datos de todos los repositorios (también [bc]): sin ellas «pacman -S» y la Tienda fallan en el sistema
sh "pacman -Sy --noconfirm --disable-sandbox" || echo "AVISO: no se pudieron descargar las bases de pacman (¿[bc] publicado?)"
if [ "${BC_ARCH:-aarch64}" = aarch64 ] && [ "${BC_GHOSTTY:-1}" != 0 ]; then
  sh "pacman -S --needed --noconfirm --disable-sandbox ghostty" || echo "AVISO: sin Ghostty en la imagen (la Terminal de BC no lo necesita)"
fi
sh "pacman -Scc --noconfirm"
install -D -m644 "$HERE/overlay/etc/mkinitcpio.conf.d/bcos.conf" "$R/etc/mkinitcpio.conf.d/bcos.conf"
# VirtualBox con Mac (ARM64): sin vmwgfx, que deja la pantalla negra; la pantalla la pone bc-efidrm (bc-pantalla-respaldo)
install -D -m755 "$HERE/overlay/usr/lib/bc/vmwgfx-arranque" "$R/usr/lib/bc/vmwgfx-arranque"
install -D -m644 "$HERE/overlay/etc/modprobe.d/bc-vmwgfx.conf" "$R/etc/modprobe.d/bc-vmwgfx.conf"
# Arranque animado: tema Plymouth bcos (debe ser el tema por defecto ANTES de generar el initramfs)
if [[ -d "$R/usr/share/plymouth" ]]; then
  install -d "$R/usr/share/plymouth/themes/bcos"
  install -m644 "$HERE"/plymouth/bcos/* "$R/usr/share/plymouth/themes/bcos/"
  sh "plymouth-set-default-theme bcos"
  # Un equipo lento tarda más de 8 s en presentar la pantalla: Plymouth se rendía y salía un fondo gris con tres puntos
  sh "sed -i '/^DeviceTimeout=/d; /^Theme=/a DeviceTimeout=30' /etc/plymouth/plymouthd.conf"
fi
sh "mkinitcpio -P"
printf 'LABEL=bc-root / ext4 rw,noatime 0 1\nLABEL=BC-ESP /boot vfat rw,noatime,umask=0077 0 2\n' > "$R/etc/fstab"

bc_umount "$R"; trap - EXIT
rm -f "$R/etc/resolv.conf"; ln -s ../run/systemd/resolve/stub-resolv.conf "$R/etc/resolv.conf"
echo "Rootfs configurado: $R"
