# Escritorio «Golden Gate» de BC OS — estado y decisiones

Encargo del creador (2026-11-15): que el escritorio por defecto de BC OS se vea y se comporte como macOS 27
Golden Gate, sobre la misma base (Arch Linux ARM aarch64, sway, BC Shell Qt6/QML, greetd), con la sesión anterior
disponible en el login como **«BC clásico»**.

## Arquitectura
- **Fondo de serie (creador, 2026-12-23, para siempre): `liquid-abismo.jpg`**, en BC OS, web, README y todas las capturas. Lo dibuja `tools/wallpapers/liquid_glass.py` (función `abismo`, semilla 11: no cambiarla). No tiene pareja clara/oscura a propósito. Con el cristal claro pintado por software el tinte blanco baja al 55 % porque `legible` ya aclara: así coge el color del fondo.
- **Cristal legible (V15):** `GlassProvider::legible` comprime el brillo de lo de detrás por píxel (tope 0,34 en oscuro, 0,74 en claro) antes del tinte; `bare` (Dock, sin texto) lo omite. `rimLight` pinta el filo con luz de arriba a la izquierda. Con el desenfoque de Hyprland no se ve lo de detrás: `Quick.glassFloor` calcula el tinte mínimo con el fondo de pantalla de esa zona. Los widgets se apagan solo en su contenido (0,78), nunca el cristal.
- **IP (V17):** `QuickTools::netInfo` lee interfaces, `/proc/net/route` y `resolv.conf` (sin nmcli); `NetInfo.qml` la refresca cada 2 s solo con el panel o Ajustes ▸ Red a la vista. `BC_RED_PRUEBA` (JSON) la sustituye en pruebas.
- **Música (M72–M74):** `image://caratula/…` (`coverprovider`) saca la portada del archivo o de `cover.*`; 1×1 transparente = no hay. `f<radio>@<an>x<al>` da el fondo desenfocado de «Reproduciendo» ya con las esquinas de la ventana. La cola guarda rutas, no índices: aguanta que se vuelva a leer la biblioteca. `AppWindow.cover`/`covered`: vista a ventana completa bajo el semáforo.
- **Widgets tapados (M20):** `DesktopWidgets.tapado(id)` compara con `Sway.windows`; Monitor y Tiempo se paran si una ventana cubre el widget entero. **Velo de la barra (M55):** `Quick.wallpaperBarVeil` da el mínimo para 4,5:1 con el 95 % de lo de detrás.
- **Índice de archivos (M19):** `FileIndex` guarda nombres por carpeta con su fecha; al día = un `stat` por carpeta (11 ms con 4 000). Solo en memoria, sin inotify, en un hilo propio con `nice` 10. Responde primero con lo que sabe y luego corrige. No sigue enlaces ni entra en discos de red.
- **Paquetes (M41–M44):** `build/packages/base.txt` (metapaquete `bc-os`) y `dotfiles.txt` (`bc-dotfiles`). `base-devel` y `clamav` fuera; `/usr/bin/yay` es un lanzador de `/usr/lib/bc/yay`. La sesión lleva `TryExec=bspwm`: sin el paquete no aparece en el login. bluetoothd ya solo arranca con adaptador (`ConditionPathIsDirectory=/sys/class/bluetooth`).
- **`EdgeFade`** se aparta de las esquinas de la ventana y no se pinta si su lista está oculta.
- **Marco de las apps Qt (`shell/esquinas/bc-decoracion.cpp`):** complemento de decoración de Qt Wayland. El contenido es un rectángulo de la app, así que la curva de abajo cabe en una franja de 11 px del color de la ventana. API privada: `bc-session` lo activa solo con la misma versión menor de Qt (`/usr/lib/bc/qt-decoracion`). sway no atiende `set_minimized`/`set_maximized`: el semáforo de las apps Qt y GTK 3 llama a `bc-ctl minimize|zoom`. `Sway.fresh(cb)` pide la posición real de las ventanas antes de usarla (sway no avisa al arrastrarlas).
- **`build/vbox-parche.sh`:** adapta `vboxsf` de Oracle al kernel 7.4 (`mnt_idmap` «const», sin `PageWriteback`). Comprobado compilando en cruzado contra `linux-aarch64-headers` 7.4-3.
- **Fluidez por software (V6):** `ScreenClock` (`renderengine.cpp`) es el reloj de animaciones de Qt cuando dibuja la CPU: sigue los Hz del monitor y baja a la mitad (nunca de 60) si el equipo no llega. El fondo de Mission Control es una imagen sin transparencia y su fundido acaba a la mitad del gesto. Los `MouseArea` de una tarjeta con `DragHandler` van los primeros, nunca con `z: -1`: el gesto se queda el clic.
- **Compositor** (al principio; ahora, ver «Ventanas y menús de cualquier programa»): sway. swayfx opcional con GPU (`bc.gpu=1`): radio 20, desenfoque real de capas.
- **BC Shell** (`shell/`): un proceso «panel» con superficies wlr-layer-shell y apps BC (`bc-shell --app …`).
  - Fondo (capa background): `Wallpaper` (solo pruebas), `DesktopIcons`, `DesktopWidgets`.
  - Barra de menús (`MenuBar.qml`), Dock (`DockGG.qml`), semáforos de ventanas externas (`WindowChrome.qml`).
  - Capa emergente: menús (`MenuPopup.qml`), Control Center (`ControlCenterGG.qml`), Centro de notificaciones
    (`NotificationCenter.qml`), Spotlight (`Spotlight.qml`), Aplicaciones (`Launchpad.qml`), pila de Descargas,
    menús contextuales.
  - Superposiciones: Mission Control (`MissionControl.qml`), selector de apps (`AppSwitcher.qml`), efecto genio
    (`Genie.qml`), bloqueo/bienvenida/carga.
  - Material: `Glass.qml` + `GlassProvider` (C++).
  - Datos: `Batteries`, `Reminders`, `WidgetHost`, `QuickTools` (Wi-Fi, Bluetooth, reproducción, búsqueda de
    archivos, calculadora, capturas grim), `SoundPlayer` (`src/desktopdata.*`).
  - **Tokens únicos**: `shell/qml/Theme.qml`, bloque «Tokens de diseño Golden Gate» (medidas de la captura,
    colores claro/oscuro, cristal, tipografía, duraciones y curvas). Para afinar tras la prueba: tocar solo ahí.
- **Sesión**: `bc-session` (con `--classic` → `BC_CLASSIC=1`), `bc-appearance` (claro/oscuro en caliente),
  atajos en `build/overlay/etc/bc/sway/config`, acciones D-Bus `bc-ctl spotlight|mission|switcher|…`.

## Decisiones
1. **No se cambia compositor, toolkit ni gestor de sesión.** sway + Qt ya dan capas, IPC y rendimiento en ARM sin GPU;
   cambiar a KWin/Hyprland rompería el arranque probado y exige GPU (VirtualBox no la tiene).
2. **Liquid Glass sin shaders**: con el renderizador por software de Qt no hay `ShaderEffect`. El fondo se desenfoca
   una vez en C++ (reducción a mitades + ampliación suave ≈ gaussiano, sin ruido) y cada superficie pide su recorte
   redondeado (`image://glass/…`); encima tinte (deslizador), reflejo especular, borde luminoso y sombra.
3. **Tokens en `Theme.qml`** (no en un `Tokens.qml` aparte): Qt 6.4 detecta un ciclo entre dos singletons que importan
   el módulo.
4. **Tipografía**: Inter (OFL) en la interfaz por métricas cercanas a SF Pro (interletrado −0,15);
   CaskaydiaCove Nerd Font queda para terminal y monoespaciada.
5. **Atajos como en macOS**: Ctrl+←/→ cambia de escritorio y Ctrl+↑ abre Mission Control (antes Ctrl+flechas movía el
   foco; ahora el foco va con Súper+flechas). Spotlight Ctrl/Súper+Espacio, Aplicaciones F4, selector Alt/Súper+Tab.
6. **Reloj de la barra en 12 h** («Dom 15 nov 12:19 a.m.») porque así sale en la captura.
7. **Menús globales**: las apps BC tienen menús reales; en apps externas Edición envía las pulsaciones reales con
   `wtype` (no hay protocolo de menú global en Wayland que sway exponga).
8. **Efecto genio:** malla de 144×20 en la GPU, sin shader; la forma está en `shell/src/genieshape.h` (común a GPU y software).
   - Los lados se curvan (0–40 %) mientras el borde de abajo se estira hasta el Dock (0–52 %); el de arriba baja después (24–100 %). El último fotograma es la miniatura exacta.
   - Arranca cuando el primer fotograma ha salido en pantalla (`frameSwapped`), no a los 70 ms: en gráficas lentas la ventana desaparecía antes y el efecto empezaba por la mitad. Cada paso tiene un tope de 34 ms: un atasco alarga la animación, no la corta.
   - La duración (600 ms; restaurar, 520) no se recorta por el nivel gráfico. Apple no publica la suya: es estimada.
   - Varios monitores: va en la pantalla de la ventana y hacia el Dock de esa pantalla. Con el Dock a un lado, el embudo es horizontal.
   - `bc-ctl restore` restaura la última minimizada. También sin GPU (`GenieItem`, fila a fila en C++): 50–56 fps a 1080p con 1–2 núcleos. Cada genio anota sus fotogramas en el registro («genio: N fotogramas…») y `bc-diagnostico` los recoge.

## Estado por componente
| # | Componente | Estado |
|---|---|---|
| 1 | Escritorio: fondo, iconos (~/Escritorio), selección con rectángulo, arrastre con posición guardada, menús contextuales | hecho, compilado; capturas en anfitrión |
| 2 | Widgets: baterías (sysfs + BlueZ), app de terceros (JSON), recordatorios (JSON), arrastrables | hecho; verificado en captura (sin baterías reales en el anfitrión) |
| 3 | Barra de menús: logo BC, app activa en negrita, menús, estado (mosaico, concentración, ES, batería con %, red, Control Center), reloj | hecho; superpuesta a la captura |
| 4 | Menús: menú BC, menú de app, Archivo/Edición/Visualización/Ventana/Ayuda, atajos con símbolos, submenús, marcas | hecho |
| 5 | Dock: ampliación coseno, punto de abierta, rebote, reordenar arrastrando, Mantener/Quitar, apps abiertas no fijadas, minimizadas, pila Descargas, Papelera (vacía/llena), ocultación automática | hecho, compilado; pendiente de prueba real |
| 6 | Menús contextuales: escritorio, iconos, widgets, Dock, Archivos, botón verde | hecho |
| 7 | Ventanas: semáforo con símbolos al pasar, gris en inactivas, pantalla completa, mosaico (mitades/rellenar/centrar), ventanas BC radio 20 | hecho |
| 8 | Mission Control (Spaces, «+», arrastrar ventana a escritorio), escritorios, selector de apps | hecho, compilado; pendiente de prueba real |
| 9 | Gestos de trackpad | **parcial**: `bindgesture` de sway (3/4 dedos) es discreto: se dispara al terminar, **no sigue el dedo** |
| 10 | Multimonitor: barra, Dock, cristal y Mission Control por pantalla, conexión en caliente | hecho (widgets en la principal) |
| 11 | Archivos (Finder): barra lateral (Favoritos/Ubicaciones/Etiquetas), iconos/lista/columnas/galería, ruta, Vista rápida, etiquetas xattr, pestañas, búsqueda | hecho; captura en anfitrión |
| 12 | Spotlight: apps, archivos (find en ~), cálculos (evaluador propio), acciones | hecho |
| 13 | Aplicaciones (rejilla por páginas, búsqueda) desde el 2.º icono del Dock | hecho |
| 14 | Control Center (Wi-Fi, Bluetooth, red, Concentración, mosaico, aspecto, captura, bloqueo, portapapeles, brillo, sonido, reproducción) y Centro de notificaciones (historial real, calendario) | hecho |
| 15 | Ajustes del Sistema: Aspecto (claro/oscuro/auto, Liquid Glass, resalte, movimiento, sonidos), Escritorio y Dock, Fondo, Notificaciones + paneles existentes | hecho (paneles existentes con su lógica real) |
| 16 | Bloqueo e inicio de sesión estilo Golden Gate | hecho |
| 17 | Liquid Glass + deslizador | hecho (refleja el fondo; ver limitaciones) |
| 18 | Sombras, bordes, radios, tipografía, colores | hecho (tokens) |
| 19 | Claro/oscuro en caliente (shell, apps BC, GTK, sway) | hecho; apps Qt ajenas siguen su propio tema |
| 20 | Sonidos originales (aviso, papelera, bloqueo, volumen, captura, error) | hecho |
| — | Animaciones centralizadas en tokens | hecho; duraciones «sin confirmar» |

## Pulido posterior (objetivo del creador: «exacto como un Mac»)
- Interletrado de la barra medido sobre la captura (app en negrita 127 px, reloj 142 px).
- Modo claro revisado en todas las apps (textos y controles adaptativos), interruptores estilo macOS.
- OSD de volumen/brillo como píldora de vidrio arriba a la derecha (desde Tahoe).
- Tema GTK **MacTahoe** (vinceliuice, MIT) claro/oscuro para apps externas; Inter como fuente del sistema; azul de sistema #0A84FF.
- Spotlight con accesos (Aplicaciones, Archivos, Acciones, Portapapeles); avisos que entran desde la derecha.
- Apps de BC con `.desktop` (aparecen en Aplicaciones y Spotlight); una sola «Terminal».
- Con GPU (swayfx): sombras de ventana y desenfoque real detrás del Dock, menús y avisos.
- Verificado en sway real (headless, aarch64): `rect` empieza bajo la barra de título; semáforos y genio usan `rect.y − alto`.

## Segunda ronda (2026-11-15, «réplica exacta»)
- Fuentes: apple.com/es/os/macos (Liquid Glass «de cristalino a completamente tintado», barras de herramientas unificadas,
  barras laterales de borde a borde, iconos de menú rediseñados, app Siri) y prensa (menús casi sin iconos, flecha nativa
  para iconos ocultos de la barra, barras laterales con iconos en color, radio de ventana único).
- Iconos: el creador prefiere los MacOS-Like anteriores; se restauraron (los de icon-designer quedan en el historial de git).
- Apps nuevas o rehechas: Monitor de Actividad (procesos reales), Tienda (App Store), Calculadora, Notas, Vista previa,
  Calendario, Recordatorios, Música (mpv), Ajustes (Wi-Fi, Bluetooth, Pantallas, Teclado, Fecha y hora, cuenta).
- Vibrancy: barras laterales de vidrio en todas las apps (la app sigue su posición con sway).
- Widgets editables (galería), Calendario y Reloj; Spotlight por secciones; vista Aplicaciones con categorías;
  flecha de iconos ocultos; Terminal con aspecto del de macOS; Archivos ▸ Recientes.
- Ghostty desactivado (fallo de Zig en CI): Terminal = Alacritty.

## Tercera ronda (2026-11-15 tarde)
- Animaciones de salida: la capa emergente se mantiene 260 ms al cerrar para que menús, Spotlight, Aplicaciones (se agranda
  y desvanece), pila y galería se desvanezcan; cerrar ventanas externas con captura que se encoge y desvanece.
- Control Center editable («Editar controles…»: quitar con «−», añadir Turno de noche, Calculadora, Nota rápida, Ajustes;
  se guarda en `centroControles`).
- Archivos ▸ Recientes: agrupado por Hoy/Ayer/7 días/30 días, miniaturas reales, xbel + archivos modificados en 30 días.
- Multimonitor: cada superficie recorta el cristal del fondo de su pantalla (caché por tamaño).
- Cristal claro con suelo de tinte 0,55 (texto oscuro legible sobre fondos oscuros); barras de herramientas sin línea con
  fundido del contenido («scroll edge effect»).

## Cuarta ronda
- Primer arranque (bienvenida, paso 1): «Máquina virtual» (render por software) o «Equipo físico» (GPU: swayfx con
  esquinas, sombras y desenfoque real detrás de ventanas). Se detecta con `systemd-detect-virt`/DMI y se guarda en
  `~/.config/bc/equipo`; `bc-session` lo lee (bc.gpu=0/1 en el kernel lo fuerza). Cambiable en Ajustes ▸ General.
- Repositorio propio `[bc]` (GitHub Releases, etiqueta `repo`): ver `build/repo/LEEME.md`.
- Ventanas externas: fundido de opacidad al aparecer (sway no escala ventanas). Mission Control en cada pantalla.

## Quinta ronda: Hyprland
- Con aceleración 3D, `bc-session` arranca **Hyprland 0.57** (configuración Lua en `/etc/bc/hypr/hyprland.lua`): ventanas
  flotantes centradas, radio 16 medido en las capturas del creador (`rounding_power 2`, el mismo arco que dibujan las apps), sombra difusa, desenfoque real de capas `bc-*`,
  curvas `mac` (0.25,1 · 0.5,1) y muelle al abrir, `popin` al cerrar, Spaces que se deslizan, gestos de 3 dedos.
  Sin 3D (renderizador llvmpipe) o si Hyprland cae en <15 s: sway por software.
- BC Shell detecta Hyprland (`HYPRLAND_INSTANCE_SIGNATURE`): lee `hyprctl -j clients/workspaces/monitors/devices`, escucha
  `.socket2.sock` y traduce sus órdenes de sway a `hyprctl eval "hl.dispatch(hl.dsp.…)"` (`SwayControl::translateToHyprland`).
- El cristal no pinta el fondo precalculado con Hyprland (`Quick.realBlur`): el compositor desenfoca lo de detrás.
- En sway: órdenes por el socket IPC (sin procesos), bordes de 1 px como el filo de macOS, texto con hinting nativo,
  escala 2 automática en pantallas Retina.

## Sin confirmar frente a Golden Gate
- Todas las duraciones y curvas (Apple no las publica): menús 120 ms, Control Center 240 ms, genio 500 ms,
  Mission Control 330 ms, cambio de escritorio 420 ms, Dock 90 ms, rebote 180+520 ms ×2.
- Radio de ventana 20 (fuentes secundarias: «≈20 pt, menos que Tahoe»), radio de menú 12, semáforo 12 px.
- Barra de título unificada de 52 px en apps BC; colores exactos de barra lateral activa/inactiva.
- Ampliación del Dock al 75 % y alcance de 150 px.

## Limitaciones técnicas
- El cristal muestra el **fondo** desenfocado, no las ventanas de detrás (solo el compositor puede: swayfx + GPU).
- Cerrar ventanas externas se anima con una captura grim que se encoge y se desvanece; al abrirlas, fundido de opacidad.
- Gestos discretos (ver 9). Selector de apps: se confirma al soltar Alt si la tecla llega, o tras 1,1 s.
- Iconos de app: tema MacOS-Like (GPL-3.0), squircle, sin capas de vidrio dinámicas ni modo tintado.

## Recursos de terceros
- Iconos MacOS-Like (Scrimas, GPL-3.0), sobre MacTahoe (vinceliuice, GPL-3.0). Punteros propios BC-cursors (`icons/cursores/`, `construir.py`); se generan de SVG y se pueden recolorear.
- Inter (OFL-1.1). CaskaydiaCove Nerd Font (OFL-1.1). Fondo «Ondas» y sonidos: propios (`assets/`).

## Volver a la sesión anterior
En la pantalla de inicio de sesión, elegir **«BC clásico»** (misma sesión sway con `BC_CLASSIC=1`).
También se puede fijar en Ajustes ▸ General ▸ «Entorno al iniciar sesión».

## 2026-11-16 — Iconos tipo macOS en todo el sistema
- Fuente única: tema MacOS-Like-Dark (Scrimas, GPL-3.0, sobre MacTahoe). Apps BC, Dock, Aplicaciones, Spotlight, notificaciones, Archivos (carpetas especiales y tipos de archivo) y escritorio.
- `QuickTools::iconPath`: apps → places → mimes → devices (variable `BC_ICON_THEME_DIR` para pruebas). `FileGlyph` elige el icono por extensión.
- Terminal: 80×24, título «usuario — proceso — columnas×filas» (`fish_title`), saludo «Último inicio de sesión: … en pts/N» (`fish_greeting`).

## Texto sobre el fondo, cristal en 2× y bspwm (2026-12-22)
- **Franja superior del fondo** (`QuickTools::wallpaperTopKind`): 0 oscura, 1 clara, 2 mezclada. Con más de un 2 % de zonas oscuras ya no cuenta como clara; si es mezclada, texto blanco, velo suave en `Panel.qml` y sombra más marcada en `DeskLabel`.
- **`image://redonda/<radio>@<ancho>/…`**: Qt multiplica `sourceSize` por la escala de la pantalla en los proveedores de imágenes, así que el radio se da para un ancho de diseño. Antes salía a la mitad en pantallas 2×.
- **bspwm**: una sola barra flotante con las esquinas a cargo de polybar. `bc-x11-area` publica `_NET_WORKAREA` (bspwm no lo hace y GTK solo la mira si está en `_NET_SUPPORTED`). picom: configuración comprobada con las versiones 12.5 y 13; si se cierra en menos de 10 s, se repite con `xrender`; registro en `~/.cache/picom.log`. El radio de rofi tiene que ser igual que `corner-radius` de picom.

## Ajustes de sistema tomados de CachyOS (2026-12-22)
Fuentes: `CachyOS/CachyOS-Settings` (323f895) y la guía `fernbacher/cachyos-optimization`.
- **Una sola lista:** `build/lib/ajustes.sh` copia los ajustes a la imagen y al paquete `bc-escritorio`, siempre en `/usr/lib` (`/etc` queda para el usuario). Antes sysctl, E/S y zram solo iban en la imagen: los equipos instalados nunca recibían cambios. `bc-actualizar` borra la copia vieja de `/etc` solo si coincide con la de fábrica (md5).
- **zram:** se queda `zstd`. Medido con páginas reales (navegador / BC Shell): lz4 comprime 4,8× / 3,4× y lee en 1,2 / 1,6 µs; zstd 7,2× / 5,2× y 3,7 / 4,8 µs. El núcleo de Arch ARM solo trae `lzo-rle` y zram-generator cae a él solo.
- **Topes de escritura por disco:** 128 MB y no los 256 de CachyOS: el núcleo rechaza un tope mayor que el límite general (EINVAL con 2 GB de RAM).
- **scx_lavd:** `--autopower` sin `power-profiles-daemon` escribe un aviso por segundo; sin él se usa `--autopilot`. En ARM no se puede: `linux-aarch64` no trae `CONFIG_SCHED_CLASS_EXT`.
- **bc-actualizar** instala bajo `systemd-inhibit`: con el tope de apagado de 15 s, apagar a mitad podía cortar pacman.
- **Descartado:** `mitigations=off`, gobernador fijo en máximo y sin estados C (seguridad y batería); ADIOS y BORE (solo en el núcleo de CachyOS); systemd-oomd (las apps comparten grupo con el escritorio y lo cerraría entero); cuanto de PipeWire a 128 (cortes en máquinas virtuales); ntsync (ya lo activa el paquete de Wine).
- **Probado:** QEMU, Arch limpio con linux-zen 7.3.9 y Arch ARM con linux-aarch64 7.4: valores aplicados, sin unidades con fallo. Sin probar en equipo real: Wi-Fi, sonido y tiempos.

## Instalar junto a Windows (2026-12-22)
- **Detección (`bc-windows`)**: lee las particiones con `grub-fstest`, sin montar. No le afectan NTFS sucio, el inicio rápido ni la hibernación, y lo que lee él también lo lee GRUB. UEFI: `EFI/Microsoft/Boot/bootmgfw.efi`. BIOS: solo la partición **activa** de un disco MBR con `bootmgr` (las de recuperación también suelen llevarlo). La versión sale de `ntoskrnl.exe` (compilación 22000 o más = Windows 11); con BitLocker o Compact OS, del nombre guardado en el BCD.
- **Entrada de GRUB**: UEFI, `chainloader` a `bootmgfw.efi`; BIOS, `drivemap -s` y `chainloader +1`, como `os-prober`. Un Windows del otro modo no se ofrece: no arrancaría. No se usa `os-prober` porque monta las particiones.
- **Garantía de no tocar otros discos**: `blockdev --setro` a todos menos el elegido y el live, no solo «no escribir en ellos». Se deshace al acabar y también si falla.
- **MBR en BIOS**: hay placas antiguas que no arrancan GPT en modo Legacy o exigen una partición activa. Tipo `ef` para que el mismo disco arranque también en UEFI.
- **Reloj**: con Windows en el equipo, `/etc/adjtime` en `LOCAL`. La placa solo se corrige durante la instalación si la hora está sincronizada.
- **BitLocker**: abrir Windows desde otro cargador puede pedir la clave de recuperación; el instalador lo avisa.
- **GRUB se colgaba al salir del menú (BIOS, 800x600 o menos)**: `theme.txt` pedía «Inter Regular 16» y el nombre real dentro del `.pf2` es «Inter Regular 16 Regular 16». Sin coincidencia, GRUB usa para todo la última letra cargada (22 px) y, con la consola del tema en una ventana pequeña, se cuelga al pasar a ella. Ahora los nombres coinciden (lo vigila `test/dry-run.sh`), la consola ocupa toda la pantalla y usa JetBrains Mono de 14 px, cargada la última. Probado a 640x480, 800x600 y 1024x768.
- **Probado**: instalación completa con la ISO en QEMU (SATA, BIOS y UEFI) con un disco de Windows simulado; sha256 de ese disco igual antes y después; entrada de Windows ejecutada en los dos modos. Sin probar: `bootmgr` de un Windows real y placa real.

## Fallos de la máquina virtual y discos externos (2026-12-23)
- **Discos externos (`src/volumes.*`)**: UDisks2 por avisos, sin sondeo, más `/proc/self/mountinfo` (POLLPRI) para las carpetas compartidas. Solo el panel monta; en la ISO live y con la pantalla bloqueada, no. Se descartan los discos internos, la partición EFI y todo el disco que contiene `/`, `/boot` o `/home` (BC OS instalado en un USB). Expulsar desmonta todas las particiones del disco y después lo apaga (`PowerOff`), o lo expulsa si es CD.
- **Esquinas en apps GTK 3 (`shell/esquinas/bc-esquinas.c`)**: sway sin 3D no redondea ventanas, así que un módulo de GTK borra las cuatro esquinas tras dibujar y repone la sombra. En Hyprland no actúa. Pendiente: apps Qt de terceros (esquinas inferiores) y ventanas X11.
- **Hyprland que no arranca (`bc-session`)**: el escritorio deja una marca a los 5 s; si falta, o la sesión muere antes de 15 s, se entra con sway y se guarda el fallo en `~/.config/bc/hyprland-fallo` (se borra al volver a elegirlo o al actualizar Hyprland).
- **Resolución de la pantalla de inicio**: `fs.protected_symlinks` impedía a greeter leer el enlace; ahora hay una copia en `/var/lib/bc-greeter` y `bc-pantalla-login` la aplica con `wlr-randr`.
- **⌘ en VirtualBox para Mac**: el izquierdo es su tecla anfitrión y nunca llega al sistema; `bc-tecla-comando` lo avisa una vez.
- **Cursores de redimensión**: al tema le faltaban `ew-resize`, `ns-resize` y las diagonales; con Qt 6.4 y sin ellos el puntero desaparecía en el borde.
- **Vista rápida (`QuickLookCard.qml`, `src/peek.*`)**: la dibuja el panel en una capa «overlay» que solo recibe el ratón en su tarjeta; el teclado se queda en Archivos, que manda la ruta y el icono de origen por D-Bus (`QuickLook`). Sin panel, dentro de la ventana. Los datos se leen en otro hilo; PDF con poppler y vídeo con ffmpeg, sin intérprete de órdenes y con tope de tiempo. Pendiente: reproducir el vídeo dentro de la propia vista (hoy lo abre el reproductor).
- **Textos cortados**: comprobado con Qt 6.12.1 y Inter 4.1, los mismos de Arch (aquí se compila con 6.4), en castellano e inglés y de 800×600 a 1470×956. `EdgeFade.qml` funde las listas de fondo liso con su borde y `Theme.edge()` apaga fila a fila las barras laterales de cristal. En Calendario los nombres largos de un día siguen con puntos suspensivos cuando la ventana es estrecha.
- **Qt 6.12**: el relleno de un `Rectangle` ya no llega bajo su borde; uno translúcido deja ver lo de detrás. En el marco de las ventanas se mezcla antes con `Qt.tint`. Además, `top` es propiedad reservada, y un binario ejecutado junto a su carpeta de compilación no carga el módulo integrado.
- **Prueba `apps_abren`**: abre de verdad las 11 apps y los 25 paneles de Ajustes y falla con cualquier error de QML; antes una app rota pasaba todas las pruebas.
- **Menú de arranque**: `bc-grub` elige el modo de vídeo (el de la pantalla en equipos reales; en máquinas virtuales, el mayor estándar que quepa). Probado en QEMU (BIOS y UEFI), no en VirtualBox.
- **Módulos del kernel en ARM64 (`bc-modulos`)**: el kernel de Arch Linux ARM no trae simpledrm, efidrm ni vboxguest. Los compila `repo.yml` para la versión del día y viajan en `bc-escritorio` (`/usr/lib/bc/modulos/<kernel>`); un gancho de pacman los coloca y otro detiene un kernel sin ellos si el equipo usa la pantalla de respaldo. `repo.yml` mira cada 6 h si hay kernel nuevo.
- **VirtualBox (`bc-vbox.service`, `bc-vbox-sesion`)**: se reconoce por su PCI (80ee), no por DMI. En ARM64 el portapapeles no tenía permiso sobre `/dev/vboxuser`; en los dos, nadie estaba en el grupo `vboxsf` y las carpetas no se podían abrir. El ajuste al tamaño de la ventana necesita `vmwgfx`, que en Mac no se carga porque deja la pantalla negra: allí se elige la resolución en Ajustes.
- **Pruebas con el panel real**: `layer-shell-qt` 5.27.11 compila con Qt 6.4; con él, panel y apps corren en un sway sin pantalla con ratón y teclado virtuales.
- **Widgets (`DesktopWidgets.qml`)**: `Settings.widgetLayout` guarda posición, `_activos` y `_tam` (`p`, `m`, `g`). `snap()` busca el hueco alineado (bordes y separación de los demás) y, si se suelta encima de otro, el libre más cercano. El clic y el arrastre los atiende el propio widget (`tapped`): un `MouseArea` encima impediría moverlo.
- **MPRIS (`src/mpris.*`)**: Música aparece en el bus al sonar la primera canción, no antes. La carátula incrustada se copia a `$XDG_RUNTIME_DIR` (una sola a la vez). Prueba: `musica_en_el_bus`.
- **Cristal «suave»**: `Glass.soft` (con `tintBoost` ≥ 0,4) difumina seis veces más, para que no se adivine el fondo tras los textos; los widgets del escritorio no lo usan.

## Arranque, gráfica e inicio de sesión (2026-12-23)
- **LTO** (`-DBC_LTO=ON`, solo en lo que se publica): 24,6 → 20,3 MB, misma velocidad. `-march=x86-64-v3`: sin diferencia en `tools/bench/render-bench.sh`, así que no hay versión aparte; PGO, descartado por lo mismo.
- **`bc-prueba-gpu`** (`shell/gpu/prueba.c`): EGL sin pantalla, cuatro capas de 1920×1080 y dos desenfoques. `bc-session` guarda el resultado en `gpu-medida` (clave: kernel y renderizador). Hyprland hasta 14 ms por fotograma; con nouveau, hasta 4 ms, porque la GPU no sube de frecuencia. Sin medida, decide el modelo, como antes.
- **swayfx «ligero»**: `bc-render-apply` ya no vuelve a encender desenfoque y sombras.
- **initramfs**: en un equipo real el instalador pone `keyboard autodetect` y un preset con `-fallback` (sin autodetect), que usa «modo seguro». En máquinas virtuales y en la imagen no cambia. `bc-drivers` añade el gancho `microcode`.
- **Copia del instalador**: primero `/usr` en trozos con `xargs -P` (hasta 6; 2 en disco giratorio) y luego la pasada completa de `rsync`, que es la que decide si vale.
- **Inicio de sesión**: `image://fondo/…` lee la copia de `/var/lib/bc-greeter` a la medida de la pantalla. `bc-greeter-session` precarga el escritorio con prioridad mínima si hay más de 1,5 GB libres.
- **Foto de usuario**: `/var/lib/bc-greeter/foto-<momento>-<usuario>.png`, ya recortada en círculo (`Settings.setUserPhoto`, `Avatar.qml`).
- **Logo al 38 % de la altura** en GRUB, Plymouth, entrada (`Splash.qml`) y salida del login. Las filas de GRUB miden 30 px: con 24 se cortaban las letras con rabo.
- **bspwm y la escala**: GTK 3 y Firefox no leen `Xft.dpi` de `xrdb`, solo XSETTINGS: `bc-xdisplay` lanza `xsettingsd` con `Xft/DPI`. El tamaño de los iconos de pcmanfm se lee de `libfm.conf`, no de `pcmanfm.conf`; los nombres tienen siempre 100 px de ancho.

## Tema común, teclado, iconos y actualizaciones (2026-12-23)
- **Tema**: tiempos sueltos → `Theme.tPress/tFast/tBase/tSlow/tSlower` (90/140/210/280/420 ms, ya con «Reducir movimiento» y el
  nivel gráfico); colores del sistema → `Theme.blue`, `red`… (cadenas, porque el calendario y las etiquetas los guardan tal cual).
- **`KeyFocus.qml`**: se pone dentro de cualquier control dibujado a mano; da foco con Tab, pulsa con Espacio o Intro, dibuja el
  marco solo si se está usando el teclado (`AppConfig.keyboardNav`; un clic lo apaga) y pone nombre, tipo y estado accesibles.
- **`EmptyState.qml`**: el aviso único de lista o carpeta vacía.
- **Iconos** (`src/iconshape.cpp`, en caché como los demás): los que no son del tema van en la silueta de BC (superelipse de
  448/512, exponente 4,8, medida en los propios iconos); si ya traen placa cuadrada, se recorta. Tintado: el color de cada punto
  depende de lo que se separa del fondo de su fila, así vale para placas claras, oscuras y en degradado. `Theme.app(ruta)`
  devuelve el icono de una app con el estilo elegido; `Quick.mini(ruta)`, el original.
- **Apps Qt ajenas**: `qt6ct` (paquete base). `bc-appearance` escribe su paleta, letra y hoja de estilo; si alguien tiene su
  propio `qt6ct.conf`, no se toca. BC Shell y la Terminal lo ignoran.
- **Repositorio [bc]**: `bc-fondos` aparte y `contenido.txt` con la huella de cada paquete; ver `build/repo/LEEME.md`.
- **CI**: `tools/bench/comparar.py` avisa si algo gasta más CPU, tiempo por fotograma o memoria que en los últimos commits.

## Dueños de los archivos de la imagen (2026-12-23)
`cp -a` del repositorio conservaba el usuario del servidor que compila (1001): `/etc`, `/usr`, los iconos Qogir y, con 1000, el
tema MacTahoe quedaban a su nombre. En un equipo instalado, 1001 es la segunda cuenta. `build/lib/duenos.sh` lo pasa todo a root
antes de hacer la ISO o el disco y corta la compilación si queda algo; `bc-actualizar` repara los equipos ya instalados.

## Inicio de sesión con varias pantallas (2026-12-23)
`cage` estira la ventana por todas las salidas conectadas (y «-m last» podría elegir una apagada o fantasma). `Greeter.qml` lee la
posición de cada pantalla y dibuja la hora, la contraseña y los botones en una sola, con la regla de `bc-display` (digital antes
que VGA y, si no, la más grande); las demás llevan el fondo. `bc-pantalla-login` aplica la resolución guardada a esa misma y la
pone en 0,0. Prueba: sway sin pantalla real con dos salidas y la ventana a pantalla completa global (cage 0.1.5 no admite cambiar
el modo de una salida virtual).

## Windows que GRUB no ve, y capturas de ventanas (2026-12-23)
- Con arranque rápido la placa solo conecta el disco del que arranca: `search --fs-uuid` falla en GRUB aunque Linux sí lea el disco. GRUB
  no puede escribir BootNext, así que la entrada lleva un `else` que arranca BC OS con `systemd.unit=bc-ir-a-windows.target`: busca la
  entrada de Windows del firmware por PARTUUID (o la crea con `efibootmgr -C`, sin tocar el orden), pone BootNext y reinicia. Si falla,
  `OnFailure=graphical.target`. Si BC OS está cifrado, pide antes su contraseña.
- `Sway.frameOf()` quita el margen transparente de las ventanas de BC (32 px; 18 la Terminal) antes de llamar a grim; las esquinas se
  recortan con alfa en `GenieMesh::rounded` y en `image://redonda/encaja/…` (Dock).
- El genio está activo en todos los niveles y también sin GPU; solo lo apaga «Reducir movimiento».

## Nitidez, 60 fps en las apps y Archivos como el Finder (2026-12-24)
- **Qt y la escala**: multiplica `sourceSize` por la escala en `image://` y en `.svg`, pero no en `data:` (símbolos de `IconCache`) ni en
  PNG/JPG de `file://`; ahí se multiplica a mano por `Screen.devicePixelRatio`. `Glass` pide el borde y las esquinas en píxeles reales
  (`<escala>x_…`) y el desenfoque en lógicos.
- **Redimensionar**: un dibujo por paso; lo caro (carátulas, degradados, banderolas) se queda como estaba hasta soltar (`AppWindow.resizing`).
- **Zona opaca**: `Layer.setOpaque()` declara al compositor qué parte de la ventana no deja ver lo de debajo. Solo si la versión menor de Qt
  coincide con la de compilar; `BC_NO_OPAQUE=1` lo apaga. Con sway 1.9 apenas ahorra; en Hyprland y sway ≥ 1.10 está sin medir.
- **Archivos**: deshacer (`FileBrowser::undo`) es común a todas las vistas del proceso, 50 pasos; lo creado o copiado va a la papelera, nunca
  se borra. Renombrar varios pasa por nombres provisionales: o todos o ninguno. `RenameField` es una sola caja por ventana.
- **Carpetas con resorte**: 0,62 s y dos parpadeos. Al abrirse, el elemento arrastrado deja de existir: `DragTracker` sigue el puntero con un
  filtro de eventos de la ventana. Sin destino, se vuelve a la carpeta de partida.
- **Bloq Mayús** (`capslock.h`): se lee la luz del teclado en `/sys/class/leds`; sin luz, no hay aviso.
- Probado con ratón y teclado virtuales en sway (iconos, lista, subcarpetas y columnas) y con `archivosDeshacer` en `tst_shell`.

## Turno de noche, volumen por app, menús y bordes (2026-12-24)
- **Turno de noche** (`nightlight.*`, solo en el panel): conexión propia a Wayland y `wlr-gamma-control` (sway y Hyprland), con el protocolo
  escrito a mano en `gammaproto.h`. Una curva por pantalla; al apagarlo se suelta y el compositor repone la suya. Si la pantalla lo rechaza
  (máquinas virtuales) o falta el protocolo, `veil` pone el velo ámbar. El amanecer sale de la ciudad del Tiempo; sin ella, de la zona
  horaria. Ajustes `nocheHorario` («», «sol» o «22:00-07:00») y `nocheTemperatura`. `turno_de_noche` lo prueba contra un compositor de mentira;
  **sin comprobar en un monitor real**.
- **Volumen por app**: `PulseLive::apps()` junta los flujos de cada programa. En QML el `Repeater` lleva el número de apps, no la lista: con la
  lista, cada cambio rehacía la fila y se perdía el arrastre.
- **Avisos**: `SwipeAway` sirve a la tarjeta emergente y al Centro de notificaciones (arrastre o rueda horizontal).
- **Menús**: `MenuPopup.current` es la única fila resaltada, venga del puntero o del teclado. El puntero quieto al abrir no cuenta (`quiet`).
- **Foco**: `Loader` es un ámbito de foco; sin `focus: true` en `popLoader`, Esc no llegaba a los paneles.
- **`RoundView`**: recorta una imagen con la curva de la ventana usando nodos de imagen y opacidad por píxel de borde; vale con y sin gráfica.
- **`window-shadow.png`**: la sombra sigue 5 px por debajo del marco; antes el hueco era 1 px más grande que la ventana. Lo vigila `bordes_limpios`.
- **Spotlight**: las filas viven en un `ListModel` y solo cambian de contenido (con una lista de JS, cada tecla las rehacía); se crean cuatro y luego
  dos por fotograma. Los iconos ajenos se dibujan en segundo plano: la primera vez cuestan 10–30 ms cada uno en un equipo lento.
- **Entrada al escritorio** (`Splash.qml`): `UiState.arrive` va de 0 a 1 y mueve barra, Dock y widgets; nada tapa el fondo. `arrive` nace en 0:
  si naciera en 1, los widgets salían un fotograma antes de tiempo. `UiState` no puede importar `BCShell` (dependencia circular con `Theme`).
- **`Settings.syncWallpaper`**: rehace `~/.config/bc/wallpaper` y la copia del login si no coinciden con el fondo elegido.
- **Cristal al redimensionar**: `GlassProvider` guarda la columna de la barra lateral ya tratada (`m_column`); cada paso solo copia su trozo.
  `cristal_columna` comprueba que sale idéntica.
- **`LongText`**: lista de renglones con selección propia; un `TextEdit` con todo el texto se compone entero al abrir y en cada cambio de ancho.
- **Textos que caben**: `width: Math.min(implicitWidth, hueco)` evita recomponerlos en cada paso al cambiar el ancho.
- **`redonda/<radio>~<color>~<color>~<opacidad>~<zoom>`**: foto y degradado en una imagen (`|` no vale: Qt lo codifica en la dirección).
- **`Quick.copyText`** manda el texto por la entrada estándar de `wl-copy`: como argumento no caben más de 128 KB.
- **Cabeceras privadas de Qt**: Ubuntu define `Qt6::GuiPrivate` sin ellas; CMake prueba a compilar antes de usarlas.

## Disco de las máquinas virtuales y widgets (2026-12-24)

- **Disco lleno al actualizar (V36):** los `.vdi` publicados tenían 6 GB y pacman fallaba al escribir. `bc-actualizar` exige 1500 MB libres en `/var` (`BC_LIBRE_MIN`): si no los hay, borra descargas a medias, paquetes viejos (deja 1 versión), registros por encima de 30 MB y todas las instantáneas menos 2; si aún no llega, también los paquetes descargados; si ni así, para con un mensaje y no toca nada más.
- **Capturas de Mission Control:** la de la pantalla solo vale si llega antes de empezar el gesto (0,4 s); después saldría él mismo, así que cada ventana se captura por su identificador (`grim -T`). Las de otros escritorios, siempre así, ya empezado el gesto.
- **Decimales:** `Theme.dec(v, n)` en QML y `bcLocale()` en C++; `qml-nuevo.py` no deja usar `toFixed` en textos. Encadenar `.arg(nombre).arg(n)` falla si el nombre lleva «%2»: concatenar o `.arg(a, b)`.
- **Registro limpio** (repasado en la VM): el inicio de sesión (`greeter`) no abre llavero, y sin Bluetooth no se pregunta a BlueZ cada minuto.
- **Tamaño al nacer** (`AppWindow.fitDesk`, `QuickTools::room`): se pregunta al compositor el sitio útil del monitor con el foco (`GET_WORKSPACES` en sway, `j/monitors` en Hyprland; ~1 ms) y la ventana no pasa de ahí menos 12 px por lado. El sway de BC la centra contando su marco, no su sombra (`bc_air`).
- **Nombre de cada proceso** (`Processes::nameSelf`, `prctl(PR_SET_NAME)`): `bc-files`, `bc-mail`…, también en la app que se abrió desde la que esperaba preparada; así la autorización de administrador sabe quién la pide.
- **Nombres de `AppWindow`:** `qml-nuevo.py` no deja que una app llame a algo suyo como algo de la ventana base (lo taparía sin avisar).
- **Zona que recibe el puntero** (`QuickTools::hitRegion`, `AppWindow.touchArea`, `hits` en la Terminal): el marco, 6 px alrededor para cambiar de tamaño y las cuatro esquinas; la sombra (32 px, 18 en la Terminal) queda fuera con `QWindow::setMask`, que en Wayland es la zona de entrada de la superficie y no recorta el dibujo.
- **`bc-ampliar-disco`** (servicio al arrancar, solo en máquinas virtuales): si la raíz es ext4 y la última partición de un disco GPT con 128 MiB o más sin usar detrás, la extiende con `sfdisk`, `partx` y `resize2fs`, en caliente. Nunca actúa en equipos reales (ese sitio puede ser de otro sistema), ni con LVM o cifrado. Probado en QEMU: 450 MB → 60 GB.
- **Imágenes `.vdi`:** disco virtual de 64 GB que solo ocupa lo que se usa.
- **Widgets (V37):** fuera el apagado con una ventana activa (macOS lo hace; el creador no lo quiere).

## Miniaturas de Mission Control (2026-12-24)

- Se recortan con `Sway.frameOf` (sin los 32 px de sombra que dibujan las apps de BC cuando no la hace el compositor) y `image://redonda/trozo/<radio>/<x>_<y>_<ancho>_<alto>/<captura>`, que devuelve la ventana a su tamaño con las esquinas redondas; lo que queda fuera de la pantalla es transparente.
- La animación espera a que estén cargadas todas las miniaturas (400 ms como mucho). Antes salía en el acto y durante la captura se veían rectángulos negros.
- Las ventanas tapadas o que se salen de la pantalla se capturan aparte: `grim -T <foreign_toplevel_identifier>` (sway ≥ 1.11, grim ≥ 1.5; ~6 ms por ventana). La captura incluye los 32 px de sombra de las apps de BC. Si falla o no hay identificador, se usa el recorte de la pantalla. Al cerrar se borran.

## Cambiar el tamaño de las ventanas, y Archivos (2026-12-24)

- `ShadowFrame` (`src/shadowframe`) pinta la sombra de la ventana sin su centro transparente. Con `BorderImage` se componía ~1 millón de píxeles invisibles por fotograma (≈40 % del coste). El resultado es igual al de antes (diferencia máxima de 2 sobre 255).
- Sway espera hasta 200 ms a que la app responda con el número exacto de cada `configure`. Por eso cada cambio de tamaño se dibuja en el acto y, si Qt pide otro dibujo en los 9 ms siguientes, se junta con el próximo (`renderengine.cpp`). Limitar los dibujos por tiempo provocaba parones de 100–140 ms.
- Monitor reutiliza las filas de la lista en vez de rehacerla cada 2 s; ya no pierde el desplazamiento.
- Pegar: `QuickTools::copyInto` copia uno tras otro con `cp -a` sin dueño (acaba aunque se cierre la ventana) y avisa con `pasted`; `FileBrowser::pasted` lo apunta para deshacer.
- Arrastrar junto a un borde (40 px, tras 220 ms) desplaza la vista. El icono de origen puede desaparecer al reciclarse, así que `DragTracker` pasa a seguir el puntero.
- Con ratón, un archivo arrastrado deprisa se lo quedaba la vista y se desplazaba: `preventStealing` salvo con el dedo.
- Vista rápida usa `LongText`: solo compone los renglones visibles.
- Comprobado con el sway 1.12 y el grim 1.5 de Arch; Hyprland y un equipo real, no.

## Punteros propios (2026-12-24)

- `icons/cursores/*.svg` (dibujos), `puntos.json` (punto activo) y `construir.py` → `icons/cursores/BC-cursors/`: 42 punteros, 138 nombres, de 24 a 96 px. Sustituyen a McMojave en sway, Hyprland, inicio de sesión, bspwm, GTK y los equipos ya instalados.
- `Pointer` (`src/pointer`): tamaño y colores. Con colores propios recolorea los SVG y crea un tema en `~/.local/share/icons/BC-puntero-…` (<1 s). `~/.config/bc/puntero` guarda «tema tamaño» para la sesión siguiente. En apps de terceros abiertas, el cambio llega al reabrirlas.
- Comprobado con el sway 1.12 de Arch y un ratón virtual; Hyprland, no.

## Impresoras, VPN y cortafuegos (2026-12-24)

- **Órdenes externas:** `src/proc.h` (`Proc::run`): asíncronas, con tiempo límite y siempre en inglés (`LC_ALL`) para leer su salida.
- **Impresoras:** estado y cola por IPP directo al zócalo de CUPS (`src/ipp`), sin enlazar con libcups; el resto con `lpinfo`, `lpadmin`, `lp`. Se añade como «everywhere» (sin controlador) y, si la impresora no lo entiende, con el mejor de `lpinfo -m`. A4 va en una segunda orden: CUPS lo ignora mientras crea la impresora.
- **Nombres `.local`:** hacen falta `nss-mdns` y `mdns_minimal` en `/etc/nsswitch.conf`; sin eso CUPS ve la impresora y no conecta. Lo deja listo `bc-impresion` (imagen y `bc-actualizar`). Avahi lleva mDNS y systemd-resolved lo tiene apagado, para no pisarse.
- **VPN:** `nmcli`. La contraseña entra por la entrada estándar (`nmcli connection edit`), nunca como argumento. Para saber si hay una conectada se mira el espejo de NetworkManager que ya había; `nmcli` solo se lanza si cambia algo de las VPN.
- **Cortafuegos:** `bc-cortafuegos` (pkexec) escribe `/etc/nftables.conf` desde `/etc/bc/cortafuegos.conf`, solo en su propia tabla; si las reglas no son de BC OS no las toca.
- `build/lib/extras.sh`: lista única de estas piezas para la imagen y el paquete.
- Comprobado: impresora IPP simulada (buscar, añadir, imprimir, pausar, cancelar y quitar), NetworkManager real aislado (importar WireGuard y OpenVPN, contraseña, fallo de conexión) y reglas en una red aislada. Sin comprobar: impresora física y túnel VPN conectado a un servidor de verdad.

## Tiempo de uso (2026-12-25)

- **Motor** (`src/usage`): el panel apunta la app de delante, segundo a segundo, con un reloj monótono (ni el reposo ni un cambio de hora cuentan) y solo se despierta cuando algo cambia o una vez por minuto. Apagado, no hace nada. `tst_uso` lo prueba con un reloj de mentira.
- **Datos:** un archivo por día en `~/.local/share/bc/uso/` (cinco semanas) que solo escribe el panel; ajustes y límites en `~/.config/bc/tiempo-uso.json`, que solo escribe Ajustes. Cada uno vigila lo del otro.
- **Qué no cuenta:** pantalla bloqueada, salvapantallas o tres minutos sin nadie (`bc-idle` → `bc-ctl away`/`back`). Lo que impide el reposo, como un vídeo a pantalla completa, sí cuenta.
- **Límites:** por app o por categoría (`AppIndex::categoryFor`), con minutos por día de la semana. La ventana de delante se tapa con una capa (`UsageShield.qml`) y el icono se apaga en el Dock. Ajustes nunca se tapa: nadie puede quedarse fuera de su equipo.
- **Código:** cuatro cifras, guardado con PBKDF2; cinco fallos, un minuto de espera. Es una ayuda, no un control parental infranqueable: quien administra el equipo puede borrar el archivo.
- **Gráfica** (`UsageChart.qml`): tres categorías en color y el resto en gris, con colores comprobados para daltonismo en claro y en oscuro.

## Dictado sin internet (2026-12-25)

- **Motor:** Vosk (`vosk-api`, Apache 2.0; existe en Arch x86_64 y ARM64) en un proceso aparte, `bc-dictado` (`src/dictado_main.cpp`), que carga `libvosk` y `libpulse-simple` con `dlopen` y solo vive mientras se dicta: el panel no gasta nada el resto del tiempo. Si falta la biblioteca, Dictado lo dice y no aparece en los menús.
- **Idiomas:** `src/dictation` los baja de alphacephei.com a `~/.local/share/bc/dictado/<idioma>`, con el tamaño y el SHA-256 fijados en el código; si no coinciden, no se instala nada.
- **De palabras a texto** (`src/speechtext`): signos por las pausas (0,3 s coma, 0,75 s punto), interrogaciones, cifras, horas, fechas, teléfonos, euros y porcentajes, y signos hablados por idioma. `tst_dictado`.
- **Escribir:** `wtype` en Wayland y `xdotool` en X11, una frase cada vez y en orden. La cápsula (`DictationPill.qml`) es una capa que no toma el teclado: el cursor sigue en la app.
- **Control dos veces:** sway y Hyprland avisan al panel cuando se pulsa y se suelta Control solo (`nop bc-control` / evento `bc-control`); dos avisos en menos de 0,4 s empiezan o acaban. Con Control+C no salta.
- **Privacidad:** la voz no se guarda ni sale del equipo, y al bloquear la pantalla se corta.
- Comprobado: grabación real de 20 s en español de principio a fin en una sesión sway (listo en 0,25 s; 58 s de voz se reconocen en menos de 4 s; 137 MB solo mientras se dicta). Sin comprobar: un micrófono físico y Hyprland con teclado real.

## Correo y Contactos (2026-12-25)

- **Piezas:** la app (`MailApp.qml`, `src/mail`) lee y escribe solo en la base local; `bc-cuentas correo` (`src/mailsync`, un hilo por cuenta) habla con los servidores. Sin la app abierta, `bc-cuentas.timer` lo lanza cada quince minutos (`correo una-vez`).
- **Base:** SQLite (`src/mailstore`, `~/.local/share/bc/correo/correo.db`) cargada con `dlopen`, sin enlazar. Buzones, mensajes, conversaciones, búsqueda y lo pendiente de hacer en el servidor: sin conexión se trabaja igual y sube después.
- **Protocolos propios** (`src/imap`, `src/mime`): IMAP con IDLE, CONDSTORE, MOVE y SPECIAL-USE cuando el servidor los tiene; SMTP; MIME con todos los juegos de caracteres de Qt. Siempre cifrado. Los servidores se buscan en la lista de proveedores conocidos, los registros SRV y `autoconfig` del dominio.
- **Mensajes con formato** (`src/html`, `bc-html.so`): litehtml, en un módulo aparte que solo se carga al abrir el primero. No ejecuta guiones, formularios ni marcos; lo de internet se pide y por defecto no se trae. Se dibuja en franjas para que un boletín largo no gaste memoria. Sin el módulo, el formato básico de Qt.
- **Envío:** diez segundos para deshacer; después pasa a la bandeja de salida, de donde sale aunque falle la conexión. La copia va a Enviados del servidor.
- **Aviso y globo del Dock** (`src/mailwatch.h`): el panel solo mira `estado.json`; no abre la base.
- **Contactos** (`src/contacts`, `src/contactsync`, `src/vcard`): `contactos.json` con lo que se ve y la tarjeta original de cada uno en `contactos/tarjetas/`, para no perder al guardar lo que BC OS no entiende. vCard 2.1, 3.0 y 4.0, con las etiquetas de Apple. CardDAV con las mismas piezas que el calendario (`src/syncutil.h`); si se cambió en los dos sitios, se juntan los campos.
- **Cumpleaños:** `Agenda` los calcula de `contactos.json`; no se copian como eventos.
- **Cabecera de la ficha:** la dibuja `CoverProvider` (modo «c») una vez, con la esquina de la ventana ya redonda.
- **Microsoft:** Outlook y Hotmail exigen OAuth con una app registrada; se explica al intentar añadirlos.
- Comprobado: Dovecot real (alta de cuenta, 19 conversaciones, mover, marcar, enviar y copia en Enviados), SMTP simulado, Radicale real para los contactos, `tst_correo`, `tst_html` y `tst_contactos`. Sin comprobar: cuentas reales de iCloud, Gmail y Yahoo.

## Cámara (2026-12-25)

- **Captura** (`src/camera`): V4L2 directo (`mmap`, 4 búferes) en un hilo propio, sin dependencias nuevas ni Qt Multimedia. Entiende MJPEG, YUYV, UYVY, NV12 y gris; elige la mayor resolución hasta 1080p que vaya a 30 por segundo y, a igualdad, la que no hay que descomprimir. Antiparpadeo a 50 o 60 Hz según el país.
- **Vista previa:** cada fotograma se reduce ya al descomprimir y solo se prepara si el anterior se pintó, así que nunca acumula retraso. Las esquinas se recortan en la propia imagen (en 6.4 no hay otro modo sin capas).
- **Efectos** (`src/camfx`): los de color, con una tabla 3D sacada de los filtros de Fotos; los de forma, con mapas de coordenadas. Entre uno y otro hay un fundido de 240 ms. A 720p: 0,5 ms los de color y 1,4 ms los de forma (4 núcleos).
- **Foto:** a resolución completa, JPEG con EXIF (fecha, zona y cámara).
- **Vídeo:** `ffmpeg` (ya venía con `mpv`) recibe los fotogramas tal como salen de la cámara, metidos en Matroska con su hora real; H.264 + AAC en MP4. Solo pasan por la app si hay efecto o ampliación (hasta 720p). El micrófono es el predeterminado de PipeWire; si lo predeterminado es «lo que suena», se graba sin sonido, y si el micrófono falla, también.
- **Se apaga** al minimizar, tapar o bloquear (a los 2 s), salvo si graba. Vuelve sola al enchufarla.
- **Códigos QR:** `zbar`, cuatro veces por segundo y solo en ese modo.
- **Capturas y pruebas:** `BC_CAMARA_DEMO=<imagen>` hace de cámara; `BC_CAMARA_QUIETA=1` la deja quieta.
- **No hace:** cámaras MIPI con ISP (libcamera), propias de algunas placas ARM.
- Comprobado: `tst_camara`, con una cámara simulada que contesta como el núcleo (fotogramas dañados, filas con relleno, desenchufar, ocupada, sin permiso), vídeos reales leídos con `ffprobe` y sonido real sincronizado (25 ms). Sin comprobar: una webcam de verdad.

## Contraseñas (2026-12-24)

- **Datos** (`src/passwords`, `src/keychain`): cada ficha es un elemento del llavero (`application=bc-os`, `what=contrasena`); web, usuario, clave, notas y código van juntos en el JSON cifrado, y los atributos solo llevan el identificador. En claro no queda nada.
- **Abrir:** PAM (servicio `bc-lock`) o `fprintd`. Se cierra a los 5 minutos sin tocarla (1, 5, 15, 60 o nunca) y al bloquear la pantalla.
- **Códigos** (`src/otp`): RFC 6238 con SHA-1, 256 y 512, 6 a 8 cifras y cualquier periodo. Entran con la clave, con un enlace `otpauth:` (lo abre la app), con una imagen o con el código QR de la pantalla (`grim` + `zbar`; si la ventana lo tapa, se aparta y se repite).
- **Códigos QR** (`src/qrcode`): generador propio; `zbar` los lee todos.
- **Portapapeles:** `wl-copy --sensitive` (no entra en el historial) y se borra a los 90 segundos.
- **Filtradas:** haveibeenpwned, apagado de serie; solo salen del equipo las cinco primeras letras del SHA-1.
- **Firefox** (`src/firefoxdata`): se lee `logins.json` con la propia NSS de Firefox, también con contraseña principal; los iconos de las webs, de su `favicons.sqlite`. Sin red.
- **Wi-Fi:** NetworkManager; la clave se pide solo al ir a verla.
- **Capturas y pruebas:** `BC_CLAVES_DEMO=<json>` usa ese archivo en vez del llavero.
- **No hace:** rellenar formularios en Firefox (hace falta una extensión firmada por Mozilla con la cuenta del creador) ni llaves de acceso (passkeys).
- Comprobado: 12 pruebas en `tst_claves` (vectores del RFC, QR leídos por `zbar`, CSV de cuatro gestores, perfil real de NSS con y sin contraseña principal) y recorrido completo con un usuario, PAM y llavero reales. Sin comprobar: lector de huella, claves Wi-Fi de un equipo real y lectura del QR en la sesión.

## Cuentas de internet, Calendario y Recordatorios (2026-12-24)

- **Datos** (`src/agenda`, en `~/.local/share/bc`): `calendario.json`, `calendarios.json`, `recordatorios.json` y `listas.json`, los mismos de antes y con migración sola. Los leen a la vez las apps, los widgets, el Centro de notificaciones y el Asistente; cada escritura es atómica, con cerrojo, y los demás la ven al momento.
- **Repeticiones** (`src/ical`): RRULE completo, con excepciones y cambios en un solo día. 3000 reglas al azar dan lo mismo que `dateutil`.
- **Sincronización** (`src/calsync`, programa `/usr/lib/bc/bc-cuentas`): CalDAV; la marca del calendario (`getctag` o `sync-token`) dice si hay algo nuevo y el ETag de cada evento, cuál. Al cambiar algo, al abrir las apps y cada quince minutos (`bc-cuentas.timer`, solo si hay cuentas). Si un evento cambia en dos sitios, se juntan: se parte de lo que hay en el servidor y se ponen encima solo los campos tocados aquí. Si allí se borró y aquí se cambió, vuelve. Lo que BC OS no entiende de un evento se conserva tal cual.
- **Contraseñas:** en el llavero (`gnome-keyring`, Secret Service), nunca en los archivos ni en la orden. `bc-llavero` añade a PAM las líneas (opcionales) que lo abren al entrar y al desbloquear. En segundo plano no pregunta nada (`BC_SIN_PREGUNTAR`).
- **Servicios:** iCloud, con contraseña de app y solo calendarios (Apple no ofrece los recordatorios por CalDAV). Google, tres vías: su inicio de sesión si hay un cliente registrado en `/usr/share/bc/google.json`, contraseña de aplicación o la dirección secreta `.ics`; las tareas de Google no van por CalDAV. Nextcloud, desde el navegador (Login Flow v2).
- **Avisos:** los calcula el motor y los enseña el panel; lo ya avisado se guarda, así que al encender salen los de las últimas 12 horas una sola vez.
- **Recordatorios** (`RemindersApp.qml`, `ReminderInfo.qml`): las filas viven en `FluidList`, que solo mueve lo que cambia. Las fechas escritas las entiende `asistente.js`, el mismo del Asistente.
- Comprobado: 15 pruebas en `tst_cuentas` (dos equipos contra un servidor simulado, conflictos, sin conexión), servidores reales Radicale y sabre/dav (la base de Nextcloud), llavero real abierto por PAM sin preguntar, aviso en vivo en el panel y recorridos con guion en las dos apps. Sin comprobar: una cuenta de verdad de iCloud, Google o Nextcloud, y el temporizador en una sesión instalada.

## Nada de golpe (2026-12-25)

- **Regla:** todo lo que aparece, desaparece o cambia lleva su transición; ningún cambio de una pantalla entera cabe en un fotograma. Para comprobarlo no vale la vista: `tools/bench/golpes.py`.
- **Cómo mide:** `bc-shell` dibuja a paso fijo (`BC_PASO`, 1/60 s exacto por fotograma, `src/pasofijo.h`), así que la misma escena da siempre los mismos fotogramas en cualquier equipo. Un guion (`src/burstmouse.h`) mueve, pulsa, teclea y arrastra, o recorre solo todo lo pulsable (`explora`). Es un golpe si una zona estaba quieta, cambia y se queda quieta en menos de 50 ms, o si un solo fotograma se lleva más del 55 % de una animación. Las letras que se teclean se cuentan aparte. Hay que recorrer con el Qt de Arch: el 6.4 da golpes falsos en los textos.
- **Piezas:** `Swap` (página por página), `Keyed`/`FluidList` (listas que conservan sus filas), `TextFade`, `CountText`, `IconFade`, `PicFade` (una imagen por otra), `FadeImage` (la que llega tarde), `FieldHint` (el texto gris de los campos), `Desplegable`. Para colores, `Theme.tone/mix/blend`, que siguen el fundido entre claro y oscuro; nunca `Theme.dark ? a : b`.
- **Trampas de Qt:** un `Behavior` lee su duración y su `enabled` antes de que cambie el estado del que dependen (usar `targetValue`). En Qt 6.12, una animación en marcha cuya duración pasa a 0 muere sin avisar (ni `onFinished` ni `running`): por eso `Theme.d()` devuelve como mínimo 1 ms. Los colores son el caso contrario: al pasar de claro a oscuro ya los funde el tema, y una animación encima (aunque sea de 1 ms) vuelve a empezar en cada fotograma y no avanza hasta el final; sus `ColorAnimation` usan `Theme.cPress`, `cFast`, `cBase`, `cSlow` o `cHover`, que valen 0 mientras dura el cambio (0 desde el principio es seguro: el color se pone directo). `scale: 0` deja un punto de un píxel sin gráfica: hay que ocultarlo.
- **Vidrio sin gráfica:** cada recorte de `Glass` lleva la medida con la que se pidió; si la calidad baja sola y se quitan las sombras, el viejo ya no se estira al tamaño del nuevo mientras llega (prueba `calidad` de `abren.sh`).
- **Mission Control** no empieza hasta tener las miniaturas y el fondo desenfocado (`primed`; como mucho espera 0,4 s, y entonces entra fundido: `Glass.late`).
- **La hora:** `bcHour()` en C++ (`src/bclocale.h`) y `Theme.hour()` en QML; ninguna app la formatea por su cuenta y `qml_qt_nuevo` lo vigila.
- **Medida (2026-12-25, 50 guiones):** de 214 golpes a 19, y un 99 % menos de fuerza; los que quedan son datos en vivo, el cursor, tonos del vidrio o cambios de menos de 10 niveles sobre 255 (comprobado con los fotogramas exactos en la barra lateral de Archivos). Tabla en el README.
- **Pruebas:** `qml_qt_nuevo` caza esas trampas en el código; `apps_abren` abre 120 pantallas (apps, páginas de Ajustes, paneles y estados) y falla con cualquier error de QML o si una queda en blanco; `build-repo.sh` la repite con el Qt de Arch antes de publicar.

## Ventanas y menús de cualquier programa (2026-12-26)

- **Compositor propio** (`build/bc-sway`, se instala en `/opt/bc-sway`): sway 1.12 con su wlroots 0.20 dentro y dos parches (`sway.patch`, `wlroots.patch`; `exporta.sh` los rehace). Pone a toda ventana que no traiga barra una de 33 px con semáforo, y a todas las cuatro esquinas redondas y la sombra; anima abrir, cerrar, ampliar, encajar, ocultar y cambiar de escritorio. Sin gráfica usa pixman; con ella, OpenGL ES.
- **Botón verde**: a los 0,7 s con el puntero encima sale el menú de mosaico (`UiState.tilePop`, `near: true`) y se va 0,35 s después de apartarlo. Lo piden el sway de BC (avisos `bc-tile-near` y `bc-tile-out`), `bc-esquinas` en GTK, y las apps de BC y la Terminal, con `bc-ctl green …`. Mientras está, el panel solo coge el puntero dentro del menú (`popWin.inputRect`), y nada mientras cualquier emergente se desvanece.
- **Ampliar y colocar**: el sitio es el del escritorio de sway, que ya viene sin las zonas de la barra y el Dock (`shell/src/usablearea.h`; en Hyprland, `reserved` de cada monitor). Las apps de BC llevan su sombra dentro de la ventana (32 px; 18 la Terminal): se coloca el marco (`placeFrame`). Ampliadas van sin ese margen y lo recuperan al moverlas, estirarlas o ponerlas en mosaico (`zoomSettle`).
- **`se_ejecutan_todas`** (ctest): compara las pruebas escritas con las que corre cada ejecutable. El `moc` de Qt 6.4 se pierde con `\"` dentro de una cadena en bruto y descarta sin avisar el resto del archivo: diez pruebas de `tst_shell` llevaban un tiempo sin ejecutarse.
- **⌘+letra** (`bc_command_key` en `bc.c`): el compositor reconoce los `bindsym --release $mod+c exec bc-cmd c` y, en vez de ejecutarlos, manda a la app la propia tecla con Ctrl (Ctrl+Mayús en las terminales): al pulsar, con repetición y sin fabricar un teclado. Con `wtype`, GTK recibe el atajo pero no lo atiende y a veces escribía la letra. Los menús de la barra usan `bc-tecla`, que lo pide al sway de BC (`bc_press`), a Hyprland (`send_shortcut`) o, si no hay otra, a `wtype`.
- **Bordes y barra de menús**: el filo de una ventana ajena se agarra también 3 px por dentro (`bc_rim`), y al arrastrar, la barra de título no sube de la de menús (`bc_below_bar`). En Hyprland no hay equivalente para esto último.
- **Avisos** (`src/notifications.*`): cada uno tiene su número; `post()` con el de otro que sigue ahí lo actualiza. Pulsar = orden propia → `ActionInvoked(default)` → traer o abrir su app (`Panel.onOpened`: `desktop-entry`, nombre o proceso que lo mandó) y sale de la lista. Que se vaya solo el globo **no** emite `NotificationClosed`: sigue en el Centro (`persistence`). Pistas propias de `notify-send`: `x-bc-abrir` (orden conocida) y `x-bc-archivo` (un archivo que existe); nunca una orden.
- **Gestos y clics** (`qml/SwipeAway.qml`): con el Qt de Arch, un `DragHandler` encima de una `MouseArea` se queda con el clic (con Qt 6.4, no). Quien desliza también atiende el toque (`TapHandler` en el mismo elemento) y va el primero, debajo de los botones. Lo comprueba `aviso-clic` en `abren.sh`, con un clic de verdad.
- **Ventana de delante con el teclado en el panel** (`src/frontheld.h`): Qt da por inactiva a la que pierde el teclado, aunque el compositor la tenga por activa. El panel apunta antes el proceso en `$XDG_RUNTIME_DIR/bc-delante` y la app lo mira al perderlo: `AppWindow.awake` (usar esto, no `active`, para lo que se ve) y la Terminal.
- **Cascada** (`bc_cascade`): una ventana nueva se corre 24 px mientras haya otra en su sitio y quepa. Solo en el sway de BC.
- **Diálogos de Abrir y Guardar** (`bc-chooser`, otro proceso): `SwayControl::adoptDialogs` les pone `dialog` y el `owner` (la app que estaba delante al salir). El Dock, ⌘Tab, Forzar salida y el organizador los saltan, y la barra sigue con los menús de su app. `AppWindow.dialog` deja en gris el amarillo y el verde.
- **Panel de guardar (V55)**. Tres sitios:
  - *Dibujo* (`ChooserApp.qml`): al guardar empieza pequeño (`big` falso: nombre, etiquetas, ubicación, formato) y ⌄ lo abre entero (`expand()`); se recuerda en `Settings.savePanelFull` (`guardarEntero`). Las etiquetas vuelven por la salida como `tags:<colores>` y las pone el portal cuando la app ha escrito el archivo (`tagLater`).
  - *Quién lo pide*: las Craft (`rfd`), Firefox, Chromium y GTK 4 van por el portal (`bc-shell --portal`). Las GTK 3 que usan `GtkFileChooserDialog` (Mousepad, GIMP, LibreOffice) no pasan por ahí aunque esté `GTK_USE_PORTAL`: `shell/esquinas/dialogos.c` cambia ese diálogo por un `GtkFileChooserNative` al enseñarlo y contesta a la app con su propia respuesta. Los filtros sin patrones (los de LibreOffice) se sacan de su nombre, «(.odt)»; sin eso el portal los rechaza y la app se queda esperando.
  - *Opciones de la app*: por el portal llegan en `choices` (`a(ssa(ss)s)`) y se devuelven igual; `ChooserApp` las pinta (`Extra`: casilla o lista) y contesta `choice:<id>\t<valor>`. En GTK 3, `opciones()` traduce el widget añadido (casillas y listas a la vista y activas) y `devolver()` las pone en el de la app. Si hay algo que no sabe traducir (un campo de texto, botones de opción) se deja el diálogo de la app: mejor eso que perder una opción.
  - *Dónde sale* (sway de BC): `bc_deco.owner` une el panel (`app_id` `bc-chooser`) a su ventana. Sale centrado en ella, siempre delante (`bc_in_front`), un clic en la app lleva el foco al panel, y se va si se cierra la app. El portal responde a `Close()` y, si muere, el panel también (`PR_SET_PDEATHSIG`).
  - *Entorno*: `bc-session --entorno` pasa a D-Bus y systemd las variables de la sesión y para los portales que quedaran de la anterior: con ellos, el diálogo salía en otro sitio o con otro aspecto. `portals.conf` genérico para los escritorios que no son «BC».
  - Tras `bc-actualizar`, `/proc/self/exe` acaba en « (deleted)»: el programa se busca con `Pick::program()`.
- **Marco de las ventanas GTK 3** (`gtk_wants_frame` en `bc.c`): GTK 3 no usa `xdg-decoration`; pide el marco con el protocolo de KDE (`org_kde_kwin_server_decoration`, modo servidor). LibreOffice y la ventana principal de GIMP lo hacen y se quedaban sin nada. Como GTK pide lo mismo en las ventanas que no quieren ninguno (bienvenidas), `al_salir` de `bc-esquinas.c` las anuncia como «con marco propio».
- **Trabajar en el sway de BC**: `BC_SWAY_GIT=1 build/bc-sway/arbol.sh <carpeta>` deja como «base» lo que publica sway; `exporta.sh <carpeta>` saca los parches de ahí (se niega si la base ya lleva lo de BC).
- **Puntero tras cerrar una ventana**: sway lo ponía al día antes de quitarla de la escena y la de debajo no recibía el `enter`. En `transaction.c` se hace después. Prueba en `prueba.py`.
- **Menús que la app cambia estando abiertos** (`MenuPopup.qml`, `outline`): si las órdenes son las mismas, las filas se quedan y solo se pone al día lo de dentro. Prueba `menu-vivo` de `abren.sh`.
- **El mono** (`tools/bench/mono.py`; orden `mono SEMILLA` de `burstmouse.h`): pulsa, arrastra, gira la rueda y teclea al azar en cada app (o `panel`), con la misma semilla siempre igual, dentro de una caja (`unshare`: sistema de solo lectura, sin red, carpeta de inicio desechable), y apunta avisos de QML, caídas y procesos que no terminan. Con un binario compilado con `-fsanitize=address` (en `BC=`) salen también los fallos de memoria que aún no se notan. `-g`: la pila de la caída.
- **Lo que viene de QML a otro hilo** pasa antes por `plain()` (`src/plain.h`): los mapas y listas llevan `QJSValue` dentro, que solo se pueden leer en el hilo de la ventana. Sin eso, Fotos se cerraba al recortar deprisa.
- **Texturas ajenas** (`RoundView`): la textura es del `Image`; cuando cambia, Qt la borra en ese mismo fotograma. Quien la dibuje se conecta a `QSGTextureProvider::textureChanged` (directo) y rehace sus nodos ahí. Las propias van en un nodo que las suelta (`GenieMesh`: cada ventana minimizada dejaba la suya en la gráfica).
- **Programas de fuera** (`src/proc.h`, `Proc::wait`): al cerrar la app se dejan de esperar (antes el proceso seguía vivo y sin ventana hasta un minuto). **Elegir archivo** (`src/pick.h`): un solo panel a la vez en todas las apps.
- **Hojas que se cierran** (`SheetGuard.qml`): desde que `open` es falso no oyen teclado ni clics; un segundo Intro repetía la acción (borrar, instalar, restaurar…).
- **Listas escritas en `model:`** no llevan estado dentro (lo comprueba `qml-nuevo.py`): se rehacían enteras y sus botones y barras saltaban en vez de moverse.
- **Turnos de pacman** (`/usr/lib/bc/bc-turno`): pacman no admite dos a la vez. Todo lo de BC que instale algo lo llama antes de cada orden: espera mientras alguien tenga abierto `db.lck` (pacman lo mantiene abierto mientras trabaja) y lo borra si no es de nadie. Pruebas en `build/repo/prueba-actualizar.sh`. La imagen 1.0.0 lleva el actualizador anterior: en ella, el primer `bc-actualizar` puede toparse aún con las apps de serie; se repite al acabar.
- **Archivos sueltos de la imagen** (compilados y copiados, sin paquete): si un día llegan en un paquete, pacman se para. `bc-actualizar` adopta los que no son de nadie (`instalar()`), pero quien ya está instalado lleva el actualizador de su versión: un paquete nuevo de [bc] con archivos que alguna imagen puso a mano no puede ser dependencia de `bc-os` (Ghostty en ARM64 lo fue y nadie podía actualizar). Prueba: `build/repo/prueba-actualizar.sh`; de verdad, con el `airootfs.sfs` de la ISO montado con overlay y su propio `bc-actualizar`.
- **Operaciones largas con archivos** (`src/filework.*`, `FileWork`): todo lo que no sea renombrar dentro del mismo disco va a una cola, en otro hilo y de una en una. Copia con `cp -a` a `.bc-copia-<proceso>-<n>` al lado del destino y solo al acabar ocupa su nombre (`renameat2` sin pisar); un corte no deja nada a medias y los restos de un proceso muerto se limpian en la siguiente copia. El progreso sale de `/proc/<pid>/io` (`rchar`), que vale igual para un archivo, una carpeta o `bsdtar`. En una unidad externa termina con `syncfs`: «acabado» es escrito de verdad. `FileBrowser::bring()` y `trash()` llevan varios a la vez y se deshacen juntos; al terminar, `landed(carpeta, rutas)`. No usar `QFile::rename` entre discos: copia en el hilo de la ventana y pierde fecha y etiquetas.
- **Tarjeta de progreso** (`WorkProgress.qml`): en Archivos, abajo; en el escritorio, bajo la barra. `AppWindow.bye()` espera a la cola con la ventana ya cerrada (`tests/copia-cerrar.sh`).
- **Estados que se cambian mientras se calculan** (`MenuPopup`, submenús): a mano y con `Connections`, no con un enlace. Un enlace que se dispara dentro de sí mismo se queda con el valor viejo («Binding loop») y el submenú seguía abierto.
- **Orden de `bc-session`** en el modo sway: BC sway con OpenGL (si hay gráfica de verdad), swayfx, BC sway por software y, al final, el sway de Arch. En Hyprland no hay barra propia todavía: solo esquinas y sombra.
- **Menús** (`src/globalmenu`): GTK 3 los manda con `appmenu-gtk-module` y los atajos con `bc-esquinas`; Qt, por `com.canonical.AppMenu.Registrar`; GTK 4, por `org.gtk.Actions`; Firefox, por sí solo. Chromium, Electron y las apps de ArtCraft no los publican en Wayland: salen los nuestros, que mandan órdenes de ventana y teclas de verdad.
- **Teclado en los menús:** con un menú abierto la capa pide el teclado en exclusiva; el compositor no apaga entretanto la ventana de delante (capa `bc-popups`). Lo que un menú manda a la app espera a que la app recupere el teclado (`UiState.whenBack`); si no, las teclas acababan en el panel.
- **GTK 3** (`shell/esquinas/bc-esquinas.c`): las ventanas con barra propia (Mousepad) llevan la misma que pone el compositor: 33 px, círculos de 14 px cada 23 y los mismos colores. Sigue el cambio entre claro y oscuro en caliente. La prueba `barra_gtk` la mide.
- **Pruebas:** `build/bc-sway/prueba.py` abre una ventana de verdad y mira los píxeles (barra, semáforo, esquinas, hueco al redimensionar, foco con un menú abierto) y le da órdenes al azar; si falla, el paquete no se publica. En el panel, `barra-teclas` de `abren.sh`; en la sesión, `sesion.sh`.
- **Comprobado** sin aceleración (QEMU o el compositor sin pantalla): foot, Mousepad, Firefox, Chromium, Electron, Calculadora de GNOME y las cuatro de ArtCraft. **Sin comprobar:** gráfica real y ARM64.

## Repaso visual de todas las pantallas (2026-12-26)

126 escenas con datos (apps, estados vacíos, panel, instalador, login) y las 34 páginas de Ajustes, en claro y en oscuro. Lo corregido:

- **Iconos de documento** (`IconShape::edge`): los casi blancos llevan un filo gris de un punto, pintado una vez y guardado en la caché; los de color se quedan igual. Prueba `filoDeLosDocumentos`.
- **Listas con `currentIndex` ligado y un modelo de JavaScript que pasa de vacío a lleno:** Qt vuelve solo a la primera fila y la ligadura no se entera. En Vista previa se pone a mano (`thumbs.here()`). Caso `vista-lateral`.
- **Centro de notificaciones** (`overDock`): si el Dock llega hasta su columna, acaba encima de él. Caso `notificaciones-dock`.
- **`Theme.edge(…, k)`**: las filas altas se desvanecen más despacio al salir de la lista; si no, dejan un hueco.
- **Bordes en puntos enteros:** un marco o una línea en medio punto sale borroso o con un lado más grueso. Posiciones proporcionales, `Math.round`; cajas a la medida de un texto, `Math.ceil(x.implicitWidth)`. Lo vigila `tests/medio.js`, que `abren.sh` mete en todos los casos («MEDIO PUNTO»). El Dock solo redondea quieto: al ampliarse daría saltitos.
- **Nombres tapados:** si al usar un componente se declara una propiedad o función con un nombre que ya es suyo, lo tapa sin avisar y deja de hacer lo suyo. Pasó tres veces: `show` en la vista rápida de Copias (salía vacía), `all` en el menú de Ayuda (no crecía con los resultados) y `last` en un widget. Lo impide `qml-nuevo.py`.
- **`AppWindow.allDark`:** ventana oscura entera también en tema claro (Cámara, Copias): su marco no lleva el filo blanco.
- **Base de Arch al compilar** (`bc_base`): prueba varios servidores y comprueba la suma en cada uno; un mirror caído dejó una vez sin paquetes ARM. Prueba `base_de_otro_servidor`.

## Sin negro entre pantallas (2026-12-26)

- **`bc-telon`** (`shell/telon`, C, libdrm; `bc-telon.socket`) sujeta lo que se ve mientras se cambia de compositor (arranque → login → escritorio → login) o se apaga. Al cerrarse un compositor, logind devuelve la consola a texto y el núcleo pone su pantalla negra por la fuerza; por eso se cambia antes a un terminal propio (el 13), como GDM, y desde ahí manda en la gráfica y vuelve a poner la misma memoria. Al llegar el siguiente, deja su terminal en modo gráfico y suelta.
- **Plymouth se caía en cada arranque** (26.134, `quit --retain-splash`: libera la animación con el reloj de los fotogramas en marcha; 18 de 23 arranques en la máquina virtual). No se veía, pero el volcado retrasaba el login un segundo. Con la pantalla ya sujeta sale con `quit` a secas. Al despedirse pinta su imagen de negro: por eso el telón pasa a tener en pantalla una copia en memoria propia (`lienzo`), no la misma compartida. `hide-splash` no vale: enseña el detalle y vuelve a su terminal.
- **`sujeta`** (relevo; se suelta sola a los 25 s), **`queda`** (apagar o reiniciar; sin límite, y Plymouth no sale) y **`suelta`** (devuelve la ruta de la imagen). Solo le hacen caso root, el login y quien tiene la sesión delante. Con gráfica 3D la pantalla no se puede leer: el escritorio y el login le mandan su fondo a la medida (`src/telon`).
- **Apagar:** primero se pide a logind, con un permiso de espera (`systemd-inhibit --mode=delay`), y luego se sujeta: con otro terminal delante la sesión deja de estar activa y ya no podría apagar.
- **El sway de BC** empieza por esa imagen (`BC_TELON`) y la funde (420 ms) cuando hay fondo, o cuando la primera ventana ya tiene su medida; mientras, sin puntero. A los 10 s se quita de todas formas.
- **El login** va en el sway de BC (`/etc/bc/sway/entrada`); `cage` queda para el tercer intento.
- **Salir en orden:** el panel cierra las apps, espera a la que pregunte, funde a solo el fondo y entonces actúa. Si el sistema no apaga, el escritorio vuelve a los 15 s.
- **`Linger`** (QML): «abierto, y lo que dure el fundido de salida». `abierto || temporizador.running` da falso un instante si Qt avisa antes al enlace que al temporizador: la ventana de los menús se destruía y se volvía a crear en cada cierre (solo con Qt 6.12), y a veces se quedaba sin teclado.
- Medido en QEMU, imagen a imagen: entrar, cerrar sesión, reiniciar y apagar, sin negro. Pruebas: `prueba.py` (telón), `sesion.sh` (login), `salir` y `panel-seguido` en `abren.sh`. **Sin comprobar:** una gráfica real, Hyprland (al entrar se ve su color de fondo hasta que sale el fondo de pantalla) y varios monitores.

## Lo que se carga al abrir una app (2026-12-26)

- **Medido** con `callgrind` y con el primer fotograma (dos núcleos, por software): casi la mitad del arranque era Qt preparando componentes que esa ventana no iba a enseñar. Ajustes traía sus 35 páginas; Archivos, la hoja de imprimir y la vista rápida; el panel, la bienvenida y el escritorio clásico.
- **Regla:** lo que no sale en la primera pantalla va en un `Loader` con `source: "X.qml"`. Con `sourceComponent: X {}` Qt carga el tipo igualmente, aunque no lo cree. Piezas hechas para eso: `PrintLater`, `AccountLater` y `PopMenu`, que conservan los nombres de la pieza de verdad (`files()`, `create()`, `drop()`).
- **Ajustes:** una página, un archivo (`SettingsWifi.qml`, `SettingsSound.qml`…). Los controles comunes siguen en `SettingsApp.qml` y se usan como `SettingsApp.Row2`. Las páginas ven `win`, la ventana, porque el `Loader` les da su contexto.
- **Panel:** `root.later` es la lista de lo que se prepara en segundo plano cuatro segundos después de entrar, así que abrirlo la primera vez no espera.
- **Color y brillo del fondo:** salen de una miniatura de 256 px guardada en `~/.cache/bc/glass` (`wallThumb`). Antes cada app leía el fondo entero hasta cuatro veces.
- `QQmlFileSelector` se quita al arrancar: buscaba variantes por idioma de cada archivo y no hay ninguna.
- `abren.sh` abre cada una de esas piezas y falla si alguna no carga (`archivos-hojas`, `correo-cuenta`, `precarga`…).

## Apps de serie de otros autores (2026-12-26)

- WordCraft, GridCraft, PdfCraft y LightCraft (MIT o Apache-2.0) son los paquetes de su autor sin tocar un byte: su licencia de marca lo pide. Versión y suma, en `build/repo/externos.txt`; para subir de versión, `externos.sh --nueva`.
- No caben en la ISO de x86_64 (GitHub limita cada archivo a 2 GiB): `bc-apps-serie` las instala desde [bc] con el primer internet, y también `bc-actualizar`. Quien quite una no la vuelve a recibir.
- `GRIDCRAFT_SYSTEM_TITLEBAR=1` evita que GridCraft dibuje unos botones propios además de los nuestros.
- Comprobado en QEMU: abrir `.docx`, `.xlsx`, `.csv` y `.pdf` desde el escritorio. Limitación suya: en Wayland no aceptan archivos arrastrados a la ventana.
- **opencode** (MIT): el paquete de Arch (`extra`) y el de Arch Linux ARM; BC OS añade el lanzador `bc-opencode.desktop` (con `TryExec`: si se quita opencode, desaparece solo) y el icono. Se abre con `--standalone`: sin eso deja un servicio de 322 MB en marcha al cerrarlo. En ARM64 (2.1.4) necesita ICU; si al equipo le faltan bibliotecas por no estar al día, `bc-apps-serie` lo quita y lo vuelve a poner tras actualizar. Probado en QEMU x86_64; en ARM64, solo que el programa arranca (emulado). Mismo mecanismo: `/usr/share/bc/apps-serie`.
- **`org.freedesktop.FileManager1`** lo atiende el panel (`FolderService`): «Mostrar en la carpeta» de Firefox, Chromium y los portales. Archivos entiende `--open mostrar:<ruta>` (varias, una por línea) e `info:<ruta>`; si ya hay una ventana con esa carpeta, es ella la que elige el archivo.
- **`--open` sin valor** no es un error: es lo que queda de `--open %f` cuando no hay archivo.
- **Montajes al compilar** (`build/lib/chroot.sh`): `--rbind` con `--make-rslave`; sin él, desmontar el sistema que se construye se llevaba `/dev/pts` del equipo que compila. Prueba `montajes_al_compilar`.

## Qt nuevo de Arch (2026-12-24)

Aquí y en la CI se compila con Qt 6.4–6.8; los paquetes, con el de Arch (6.11 o 6.12), que es más estricto. Dos fallos de ese tipo dejaron sin publicar [bc] desde c3d6097: un `id: gc` (tapa un global de JavaScript) y un `append({…})` ambiguo. La prueba `qml_qt_nuevo` caza los primeros; antes de subir algo grande, compilar también con Qt 6.12. En la carpeta de compilación de 6.12 el panel no carga (el `qt.conf` que escribe CMake pone dos veces el módulo): hay que probar lo instalado.

## Copias de seguridad (2026-12-24)

- **Motor:** `bc-copias` (rsync + jq). Cada copia es una carpeta normal, `Copias de BC OS/<equipo>/<usuario>/<fecha>/Carpeta personal`, y lo que no cambia se enlaza (`--link-dest`): no ocupa otra vez y se puede leer en cualquier Linux sin BC OS. Mientras se hace se llama `….parcial`, y si se corta sigue por donde iba.
- **Cuándo:** `bc-copias.timer` (usuario, cada hora) y al conectar el disco; el motor decide si toca (hora, día, semana o a mano) y si hay corriente. Prioridad mínima de procesador y disco.
- **Cuántas:** todas las del último día, una al día del último mes y una por semana de lo anterior. Disco lleno: se quita la más antigua, nunca la última.
- **No se copia:** cachés, papelera, Flatpak (se guarda la lista de apps instaladas) ni las carpetas que elija el usuario.
- **Disco:** ext4, btrfs, xfs o f2fs tal como estén; los demás hay que borrarlos (udisks, con aviso en rojo, nombre y tamaño). Solo se ofrecen discos externos.
- **Recuperar** (`src/backup`): primero se copia entero al lado y después se cambia; lo de ahora va a la papelera, o se conservan los dos.
- **App:** nueve tarjetas que se reciclan (cada una se queda con su copia mientras se ve), con las vecinas ya leídas; por eso no hay saltos al avanzar.
- Comprobado: ext4 real de 60 MB (lleno, sin sitio, limpieza por antigüedad) y de 1,5 GB (progreso, parar, seguir y batería), 8 pruebas en `tst_copias` y borrado de disco contra un udisks simulado. Sin comprobar: un disco USB físico.
- **Cifrado (2026-12-26):** opcional al preparar el disco: LUKS2 hecho por udisks. `copias.conf` guarda el UUID del volumen (`DISCO`) y el del cifrado (`CIFRADO`). La contraseña va al llavero, y con ella se abre solo al conectarlo; sin ella, sale en Archivos con un candado. Comprobado en QEMU con un USB emulado: preparar y copiar. También comprobado allí: desconectar sin expulsar, reconectar (se abre solo y copia lo que toque), sin contraseña en el llavero, con la mala y con la buena, y copiar con el disco cerrado. Si udisks responde `NotAuthorized…`, lo que falta es permiso (`Volumes::denied`), no la contraseña; al conectarlo se prueba siempre sin interacción.

## Fotos (2026-12-24)

- `src/photos`: la biblioteca son los archivos de Imágenes y Vídeos; no se copian ni se mueven. Índice en `~/.cache/bc/fotos.idx` (fecha EXIF, medidas, duración) y solo se vuelve a leer lo que cambia. Favoritas y álbumes, en `~/.local/share/bc/fotos/biblioteca.json`.
- **Importar:** copia a `Imágenes/<año-mes>/` y salta lo que ya está (mismo nombre y tamaño).
- **Edición** (`src/photoedit`): ajustes por tabla y matriz en un hilo aparte sobre una vista de 1500 px (8 ms; 19 ms con nitidez y viñeta) y, al guardar, sobre el tamaño real. El original se guarda antes de escribir. Lo que Qt no sabe escribir (HEIC, AVIF) queda en JPEG con el mismo nombre.
- **HEIC y AVIF:** `kimageformats`, `libheif` y `libavif` (están en Arch y en Arch Linux ARM). La fecha se busca en el bloque EXIF, que puede estar en cualquier sitio del archivo.
- **Sin gráfica, a 200 %:** Qt no repinta un nodo opaco cuando cambia lo de debajo, y lo de debajo sí se pinta donde el nodo no llena el punto entero; las filas de medio punto de `RoundView` desaparecían. Van con opacidad 0,9985, que no se nota y obliga a repintarlas (prueba `repintado`).
- Comprobado: recorrido completo con guion (selección, álbumes, buscar, editar, recortar, guardar, volver al original, papelera, importar), 8 pruebas en `tst_fotos`, apertura 182 ms y 85 MB (2 núcleos, sin gráfica). Sin comprobar: una foto HEIC real (la del iPhone) y una cámara conectada por USB.
- Fotos de ejemplo de las capturas: Unsplash (vía picsum.photos), con licencia de uso libre; no van en el sistema.

## Versión 1.0.0 (2026-12-27)

- **Publicar sin medias tintas:** la versión se prepara en la rama de trabajo; `image.yml` construye las dos ISO desde ella sin publicarlas, se arrancan y se instalan en QEMU y solo entonces `publicar.yml` las publica con las notas de esa rama. La etiqueta queda en el código del que salieron.
- **Cada ISO se instala sola antes de publicarse:** `build/prueba-iso.py` arranca la ISO en QEMU con UEFI, instala con `bc-install` en un disco vacío, arranca desde él y repasa servicios, inicio de sesión, versión, nombre completo, dependencias, dueños, iconos y programas. Es un paso de `image.yml`: si no pasa, no hay imagen. Nació de tres fallos que solo se veían haciéndolo: la ISO ARM64 no arrancaba (squashfs en zstd y su núcleo no lo lee: va en gzip, `build/lib/squash.sh`), instalar en cualquier máquina virtual se paraba al 70 % (`INITRD_SEGURO` sin valor) y las imágenes salían sin el tema de iconos.
- **Nada de avisos al construir:** `build-all.sh` acaba en error si `configure-rootfs.sh` deja una línea «AVISO:» (`BC_TOLERAR=1` para saltárselo). El tema de iconos va dentro del repositorio (`build/iconos/`), porque su autor reescribió el historial y la descarga desaparecía. El tema GTK (MacTahoe, MIT), también (`build/gtk/`): un 503 de GitHub paró la imagen. Lo demás que se baja con `curl` se reintenta solo.
- **La sesión de prueba no se bloquea ni se duerme** (`bc-idle` sale): bloqueaba a los diez minutos, a mitad de una instalación. **La sesión live se reconoce por `archisolabel=` en `/proc/cmdline`** (`shell/src/live.h`), nunca por `/run/archiso`: esa carpeta se queda en el initramfs y las comprobaciones que la miraban no hacían nada.
- **systemd-networkd, apagado por preset:** en el primer arranque systemd aplica sus presets y volvía a encenderlo; su «wait-online» esperaba dos minutos. `10-bcos.preset` lo evita y `bc-actualizar` lo apaga en los equipos que ya lo tienen (solo si manda NetworkManager y no hay ningún `.network`).
- **Teclado del inicio de sesión:** el compositor del greeter no lee la sesión de nadie; `bc-greeter-session` exporta `XKB_DEFAULT_LAYOUT` con lo que dice `bc-teclado` (última persona que entró, por `bc-display login`; si no, `/etc/bc/sway/keyboard.conf`). Hyprland y Ajustes también caen al de la instalación. Prueba: `build/repo/prueba-teclado.sh`.
- **Cambiar los archivos de una versión ya publicada** (hecho una vez, el 27-12-2026, por decisión del creador): `publicar.yml` con el número de la ejecución nueva. `publicar.sh` sube cada archivo como `nuevo-…`, comprueba las sumas y entonces cambia los nombres; el viejo se borra cuando el nuevo ya está en su sitio. Si algo falla antes, lo publicado no se ha tocado; si falla en medio, se repite. La etiqueta no se mueve: las notas dicen de qué código salen las imágenes (`@COMMIT@`) y sus sumas (`@SUMAS@`). Una sesión de Claude no puede editar versiones con `gh api` (403): solo con ese flujo.
- **Disco virtual (VDI):** entrada `vdi` de `image.yml`. `prueba-iso.py` también lo arranca y repasa, en una capa encima (el archivo no cambia); en ella el menú de arranque pide además una consola por el puerto serie, que es lo único que no lleva el publicado.
- **`quiet` en la entrada de arranque:** sin él, systemd escribe sus mensajes entre el menú y Plymouth. Lo ponen `bc-install`, la entrada de la imagen y `bc-actualizar` (una vez; marca `/var/lib/bc/arranque-limpio`).
- **`bc-actualizar` lleva `set -f` mientras instala** (patrones de `--overwrite`) y `set +f` justo después: con él puesto, `sed -i … bcos*.conf`, la huella del tema de arranque y el paso de systemd-boot a GRUB no hacían nada, sin avisar. El paso a GRUB queda a petición (`/etc/bc/pasar-a-grub`): no llegó a correr nunca.
- **`DeviceTimeout=30` en `/etc/plymouth/plymouthd.conf`:** a los 8 s de serie, si udev aún no ha presentado la pantalla (equipo muy cargado), Plymouth pasa al modo texto (gris `#2e3436`, tres puntos) y no vuelve. Lo ponen `configure-rootfs.sh` y `bc-actualizar`; reproducido en la ISO parando udev.
- **Contraseña del disco cifrado (`build/plymouth/bcos/bcos.script`):** Plymouth llama a `normal_cb` al empezar; el texto se quedaba con opacidad 0 y nadie la devolvía. El campo entra y sale con `ask_f`, y una segunda petición significa «incorrecta». Los textos son imágenes (`txt-*.png`): en el initramfs no hay idioma y `Image.Text` pinta «ñ» y «á» como cuadros; solo se ve en un arranque real. Se prueba en caliente: `plymouthd --kernel-command-line="splash quiet plymouth.ignore-serial-consoles"`, `plymouth show-splash` y `plymouth ask-for-password`.
- **Elementos propios que dibujan nodos (`updatePaintNode`): la raíz, siempre `QSGTransformNode`.** Con un `QSGNode` a secas, sin gráfica, lo que se cuelga después sale un instante en la esquina de la ventana y opaco (fallo de Qt hasta la 6.12.1; corregido en su rama 6.12). Lo tenían `HtmlView` y `ShadowFrame`; prueba `tst_html::enSuSitio`. Se encontró buscando en las tomas del vídeo fotogramas que no se parecen ni al anterior ni al siguiente.
- **Registro de la sesión:** `~/.local/state/bc/sesion.log` (antes `~/bc-session.log`, a la vista en Inicio).
- **¿Es una máquina virtual?** Una sola respuesta para todo el sistema: `/usr/lib/bc/bc-es-vm` (systemd-detect-virt, fabricantes PCI, controladores de gráfica y DMI). La usan `bc-session`, `bc-grub`, `bc-drivers`, `bc-ampliar-disco` y `bc-actualizar`; Ajustes mira las mismas señales. VirtualBox en un Mac ARM64 no se anuncia por DMI: se reconoce por el fabricante PCI 80ee. Prueba `build/repo/prueba-vm.sh`.
- **Ghostty y los equipos ARM64 hasta la 0.9.33:** sus imágenes lo llevan suelto, sin paquete, y ellos actualizan con el `bc-actualizar` que ya tienen. Por eso un paquete con archivos que alguna imagen puso a mano no puede ser dependencia de `bc-os`: primero entra el actualizador nuevo y él lo adopta. Desde la 1.0.0 la imagen lo instala desde [bc].
- **Paquetes mientras alguien actualiza:** en la release de [bc] conviven los de la última publicación y los de la anterior; se borran en la siguiente.
