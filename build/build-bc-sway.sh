#!/usr/bin/env bash
# Compila el sway de BC OS (build/bc-sway) en el rootfs y lo deja en /opt/bc-sway: esquinas redondas, sombra y semáforo en
# cualquier ventana, y animaciones, también sin 3D. Lleva su wlroots dentro. bc-session lo usa si arranca; si no, el de Arch.
# Uso: build-bc-sway.sh <rootfs>   (BC_SWAY_DESTDIR: carpeta del rootfs donde dejarlo para el paquete)
set -euo pipefail
R="${1:?uso: $0 <rootfs>}"; HERE="$(cd "$(dirname "$0")" && pwd)"; DEST="${BC_SWAY_DESTDIR:-}"
source "$HERE/lib/chroot.sh"
bc_binfmt; bc_mount "$R"; trap 'bc_umount "$R"' EXIT
sh() { bc_chroot "$R" bash -c "$*"; }
BUILD="meson ninja pkgconf gcc wayland-protocols hwdata glslang xorgproto foot grim python-gobject gtk3"
LIBS="sway wlroots0.20 json-c pcre2 cairo pango gdk-pixbuf2 libevdev libinput libxkbcommon xorg-xwayland"
NEW="$(sh "for p in $BUILD; do pacman -Qq \$p >/dev/null 2>&1 || echo \$p; done" | tr "\n" " ")"
sh "for i in 1 2 3; do pacman -S --needed --noconfirm --disable-sandbox $BUILD $LIBS && exit 0; echo \"reintento \$i\"; sleep 20; done; exit 1"
bash "$HERE/bc-sway/arbol.sh" "$R/tmp/bc-sway"
sh "cd /tmp/bc-sway && meson setup build --prefix=/opt/bc-sway --buildtype=release -Dwerror=false -Dman-pages=disabled \
      -Dsd-bus-provider=libsystemd -Ddefault-wallpaper=false -Dbash-completions=false -Dzsh-completions=false \
      -Dfish-completions=false -Dswaybar=false -Dswaynag=false -Dtray=disabled -Dwlroots:default_library=static \
      -Dwlroots:examples=false -Dwlroots:werror=false && ninja -C build && strip build/sway/sway"
D="$R$DEST/opt/bc-sway"
install -D -m755 "$R/tmp/bc-sway/build/sway/sway" "$D/bin/sway"
install -D -m644 "$HERE/../shell/assets/window-shadow.png" "$D/share/sombra.png"       # la misma sombra que las apps de BC
install -D -m644 "$R/tmp/bc-sway/LICENSE" "$D/share/licenses/sway"
install -D -m644 "$R/tmp/bc-sway/subprojects/wlroots/LICENSE" "$D/share/licenses/wlroots"
sh "$DEST/opt/bc-sway/bin/sway --version"
# Una ventana de verdad: semáforo, cuatro esquinas, sombra y menús. Si algo de eso falla, no se publica
cp "$HERE/bc-sway/prueba.py" "$HERE/overlay/etc/bc/sway/entrada" "$R/tmp/bc-sway/"; sh "ENTRADA=/tmp/bc-sway/entrada python3 -I /tmp/bc-sway/prueba.py $DEST/opt/bc-sway/bin/sway"
rm -rf "$R/tmp/bc-sway"
[[ -n "$NEW" && -z "$DEST" ]] && sh "pacman -Rns --noconfirm --disable-sandbox $NEW || true"
echo "sway de BC en $R$DEST/opt/bc-sway"
