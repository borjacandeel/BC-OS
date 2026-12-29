<p align="center">
  <img src="assets/branding/BC-icono-midnight-512.png" width="140" alt="BC OS">
</p>

<h1 align="center">BC OS</h1>

<p align="center"><b>LIGERO. POTENTE. FLUIDO.</b><br>
Sistema operativo Linux (ARM64 y x86_64) creado por <b>Borja Candel</b>, en español por defecto.</p>

<p align="center">
  <img alt="Versión" src="https://img.shields.io/badge/versi%C3%B3n-1.0.0%20(estable)-2F7BFF">
  <img alt="Arquitectura" src="https://img.shields.io/badge/arquitectura-ARM64%20%7C%20x86__64-04111F">
  <img alt="Base" src="https://img.shields.io/badge/base-Arch%20Linux%20%2F%20ARM-1793D1">
  <img alt="Idioma" src="https://img.shields.io/badge/idioma-espa%C3%B1ol%20(es__ES)-C60B1E">
  <img alt="Estado" src="https://img.shields.io/badge/estado-estable-34C759">
</p>

BC OS es un Linux ligero y en español para **ARM64** (sobre **Arch Linux ARM**) y **x86_64** (sobre **Arch Linux**), con compositor **Hyprland** (con aceleración 3D) o **sway** (sin ella) y un escritorio propio, **BC Shell** (Qt 6 / QML). Desde la serie 0.6 su escritorio por defecto es **«Golden Gate»**: una réplica del aspecto y del comportamiento de macOS 27 Golden Gate, hecha con código y recursos propios o libres (no usa recursos de Apple). Se prueba en máquinas virtuales (VirtualBox en Mac Apple Silicon o PC, QEMU) y se adapta a equipos físicos con GPU.

<p align="center">
  <img src="docs/escritorio/capturas/1-escritorio.jpg" alt="Escritorio Golden Gate de BC OS: barra de menús transparente, widgets de vidrio a la izquierda, fondo «Abismo» con el logo BC y Dock de vidrio" width="880">
  <br><sub>Escritorio Golden Gate: barra de menús, widgets de vidrio, iconos en el escritorio, aviso y Dock. Captura del shell en el anfitrión de desarrollo, con datos de ejemplo.</sub>
</p>

<p align="center"><a href="https://borjacandel.es/bcos/#video"><b>▶ Ver la presentación (80 s)</b></a></p>

> **Estado:** la **1.0.0** es la primera versión estable, para ARM64 y x86_64 (ISO live UEFI y BIOS), con **Hyprland** si hay una gráfica de verdad y el compositor propio de BC OS si no. Está en uso en un PC real (UEFI, NVIDIA GT 710, con Windows 10 en otro disco) y en VirtualBox sobre un Mac. Lo que aún no se ha podido probar en equipos reales está en sus [limitaciones conocidas](build/RELEASE-NOTES.md#limitaciones-conocidas). Ver también [estado y pendientes](#estado-honesto-de-golden-gate).

---

## Escritorio Golden Gate

Qué incluye (detalle técnico y decisiones en [`docs/escritorio/ESTADO.md`](docs/escritorio/ESTADO.md)):

- **Asistente** (`Súper+Alt+Espacio`): recordatorios, avisos, temporizadores, cuentas, ajustes, apps y archivos, resuelto en el propio equipo (solo español).
- **Envío cercano**: archivos entre equipos de la misma red, cifrados y sin internet, compatible con [LocalSend](https://localsend.org) (iPhone, Android, Windows, macOS).
- **Vista previa inteligente**: Texto en vivo, copiar al sujeto sin fondo, borrador de objetos y Recuerdos, sin salir del equipo.
- **Huella y autorización** propias para instalar y cambiar ajustes del sistema (lector de huellas o contraseña).
- **Español e inglés completos**: textos, fechas, números y nombres de apps.
- **Barra de menús transparente**: logo BC, app activa en negrita, menús globales (Archivo, Edición, Visualización, Ventana, Ayuda), iconos de estado y reloj.
- **Los menús de cada app, en la barra**: Firefox y los programas GTK y Qt enseñan ahí los suyos, con sus atajos. Los que no los publican (Chromium, Electron) tienen unos que funcionan. Con flechas, letras, Intro y Esc.
- **Widgets de vidrio**: baterías, uso del equipo, recordatorios, tiempo, calendario, reloj, notas, Música y Fotos, en dos tamaños; se arrastran con guías que los alinean.
- **Dock de vidrio**: ampliación, punto de app abierta, rebote, apps **recientes**, **pila** de Descargas, **Papelera** (vacía/llena), minimizadas y ocultación automática.
- **Liquid Glass** con **deslizador** de intensidad (sin shaders; ver limitaciones).
- Modo **claro / oscuro** en caliente (shell, apps BC, GTK y sway).
- **Spotlight**: apps, archivos, cálculos y acciones.
- **Aplicaciones**: sugerencias, categorías, cuadrícula o lista con desplazamiento continuo y búsqueda.
- **Mission Control** con escritorios («+», arrastrar ventanas entre escritorios) y **selector de apps**.
- Minimizar al Dock con **efecto genio**, en todos los equipos (también sin 3D).
- **Control Center** (Wi-Fi, Bluetooth, red, Concentración, mosaico, aspecto, captura, bloqueo, portapapeles, brillo, sonido, reproducción) y **Centro de notificaciones** (historial, tiempo, baterías y calendario). Un aviso lleva a la app que lo mandó, con los botones que ella ponga.
- **Archivos** como el Finder: barra lateral de borde a borde, vistas de iconos/lista/columnas/galería, agrupar, compartir, Vista rápida, etiquetas, pestañas, barra de ruta y búsqueda; renombrar en su sitio o varios a la vez, deshacer con ⌘Z (también lo pegado), «Ir a la carpeta» (⇧⌘G), ocultos (⇧⌘.) y carpetas que se abren al mantener algo encima.
- **Calendario** con día, semana, mes y año, eventos que se repiten, avisos, invitados, arrastrar para mover o alargar, archivos `.ics` y festivos de España.
- **Recordatorios** con listas inteligentes (Hoy, Programados, Con indicador…), listas con color y símbolo, subtareas, prioridades y fechas que se entienden al escribirlas («mañana a las 18:30»).
- **Cuentas de internet**: correo, contactos y calendarios de iCloud, Google, Nextcloud y cualquier servidor compatible (IMAP, CardDAV y CalDAV), sincronizados en los dos sentidos, y calendarios por suscripción. Los recordatorios, con Nextcloud y CalDAV (Apple y Google no los abren).
- **Correo** como el Mail de macOS: buzones, lista y conversación en tres columnas, con iCloud, Gmail, Yahoo, el trabajo o tu propio dominio (IMAP). Deslizar para eliminar o marcar, banderas de colores, VIP, búsqueda, varios mensajes a la vez, texto con formato, adjuntos, deshacer el envío, enviar más tarde y darse de baja de boletines. Las imágenes de internet no se cargan sin permiso y todo se lee también sin conexión.
- **Contactos**: la gente de iCloud, Google y Nextcloud, sincronizada en los dos sentidos (CardDAV), con fotos, listas, cumpleaños (también en Calendario), repetidos que se juntan y un código QR para pasar la ficha al móvil. Sus fotos salen en Correo.
- **Dictado**: pulsa Control dos veces y habla; el texto aparece donde tengas el cursor, en cualquier app. Funciona **sin internet**: tu voz no sale del equipo ni se guarda. Pone solo los puntos, las comas y las cifras («a las ocho y media» → «a las 8:30»), entiende signos hablados («coma», «nueva línea») y viene en siete idiomas (unos 40 MB cada uno, se descargan una vez).
- **Tiempo de uso**: cuánto usas cada app, por días y por horas, con avisos recibidos y veces que vuelves al equipo. Límites diarios por app o por categoría, tiempo de inactividad, apps siempre permitidas y un código opcional. Al llegar al límite la ventana se tapa y puedes pedir un poco más. Todo se queda en tu equipo.
- **Cámara**: fotos, tira de cuatro y vídeo con sonido, con 16 efectos en directo, temporizador, ampliación, espejo y cuadrícula; lee códigos QR (se conecta a la Wi-Fi, abre la web o guarda el código de verificación). Funciona con cualquier cámara USB o integrada compatible con Linux, en x86 y ARM, y se apaga sola al minimizar o bloquear.
- **Contraseñas**: claves y códigos de verificación cifrados en el llavero, contraseñas de las Wi-Fi guardadas con su código QR, avisos de las fáciles, repetidas o filtradas, e importación de Firefox y de archivos CSV. Se abre con la huella o tu contraseña y se cierra sola.
- **Ajustes del Sistema** como macOS 27: General con subpáginas, Almacenamiento, Accesibilidad, Barra de menús, Aspecto, Escritorio y Dock, Pantallas…
- **«Novedades»** tras cada actualización y confeti al completar el último recordatorio.
- **Bloqueo e inicio de sesión** estilo Golden Gate, con tu fondo nítido y tu foto (Ajustes ▸ Usuarios).
- **Sin pantallas en negro**: tu fondo sigue puesto al entrar, al cerrar sesión, al reiniciar y al apagar. Antes de irse, las apps se cierran en orden y preguntan si hay algo sin guardar.
- **Discos USB, tarjetas y CD** en el escritorio y en Archivos, con expulsar; **Vista rápida** con Espacio, como la de macOS.
- **Música** con carátulas, vista «Reproduciendo» y letra que avanza con la canción.
- **La IP a un clic** en Ethernet o Wi-Fi (barra de menús, Centro de control y Ajustes ▸ Red).
- **Fotos**: biblioteca por años, meses y días, favoritas, álbumes, Recuerdos y vídeos; importa de la cámara o el móvil y edita sin perder el original (luz, color, filtros, recorte).
- **Impresoras**: las de la red y las USB se añaden con un clic y sin controladores; hoja de imprimir con vista previa (Ctrl+P en Archivos, Vista previa y Notas) y «Guardar como PDF».
- **VPN** (WireGuard y OpenVPN) y **cortafuegos** en Ajustes ▸ Red, con la VPN a un clic en la barra de menús.
- **Punteros propios** de puntas redondeadas, con tamaño y colores a tu gusto (Ajustes ▸ Accesibilidad ▸ Puntero).
- **Iconos tintados** con el color de énfasis, y las apps de Flatpak con la misma forma que las demás.
- **Todo con el teclado**: Tab recorre los controles con un marco visible; nombres para lectores de pantalla.
- **Apps Qt ajenas** (VLC, qBittorrent, KeePassXC…) con los colores, la letra y los controles de BC.
- **Sonidos propios** (aviso, papelera, bloqueo, volumen, captura, error).
- **Semáforo, esquinas redondas y sombra en las ventanas de cualquier programa**, también sin 3D: los pone el compositor de BC (sway con los arreglos de `build/bc-sway`), con sus animaciones. En Hyprland, por ahora, solo las esquinas y la sombra.
- **Documentos, hojas de cálculo, PDF y fotos RAW de serie**: [WordCraft, GridCraft, PdfCraft y LightCraft](https://getartcraft.com), libres y en castellano. Se instalan solas con el primer internet (418 MB) y abren sus formatos con doble clic.
- **[opencode](https://opencode.ai) de serie**: programar con ayuda de la inteligencia artificial, en la Terminal de BC (libre, MIT; otros 103 MB, 76 en ARM64).
- **Iconos tipo macOS en todo el sistema** (tema MacOS-Like): apps, carpetas especiales azules, tipos de archivo, y también en apps Qt y GTK de terceros.
- **Botón verde**: su menú («Mover y redimensionar», «Rellenar y organizar») sale al dejar el puntero encima, en cualquier app, y se va al apartarlo; un clic amplía la ventana justo hasta el Dock; emergentes que brotan con un leve muelle (Liquid Glass).
- **⌘ en todas las apps**: ⌘C, ⌘V, ⌘Z… valen también en Firefox, GTK, Qt y las terminales (allí ⌘C no interrumpe el programa).
- **Instalador gráfico «Instalar BC OS»** al estilo de macOS en la ISO live: introducción, licencia, disco (con cifrado opcional y aviso de cuál tiene Windows), cuenta, región, resumen y barra de progreso real.
- **Animaciones**: ventanas que se abren con muelle, se cierran encogiéndose, se minimizan con efecto genio y crecen al expandir; avisos que entran y salen deslizándose (se descartan deslizando); emergentes Liquid Glass que brotan desde su origen.
- **Terminal como la de macOS**: 80×24, título «usuario — fish — 80×24» y «Último inicio de sesión».
- **Diálogos Abrir y Guardar propios** para todas las apps (Firefox, GTK, Chromium, Flatpak, LibreOffice, GIMP, Mousepad y las Craft) mediante un portal de escritorio. Al guardar sale un **panel pequeño** centrado sobre su ventana: nombre, etiquetas, ubicación y formato; la flecha lo abre entero, con carpetas y búsqueda, y se acuerda de cómo lo dejaste. Si la app añade sus propias opciones (contraseña en LibreOffice, compresión en GIMP, codificación en Mousepad), salen ahí mismo.
- **Controles de macOS**: popovers con flecha, selector de color de rueda, selector de tipografías y campos con flechas ▲▼.
- **Reloj**: hora mundial, cronómetro con vueltas y temporizador; **iconos vivos** de Calendario (día) y Reloj (hora) en el Dock, Aplicaciones y Spotlight.
- **Tipografía como la de macOS**: interletrado según el tamaño e Inter Display en los títulos grandes; cursor de espera propio.
- Además: tema GTK MacTahoe para apps externas, fuente Inter, punteros propios redondeados como los de macOS 27, terminal **Ghostty** por GPU en equipos con gráfica (la Terminal de BC sin ella; se elige en Ajustes ▸ General ▸ Terminal), también en los equipos ya instalados con `bc-actualizar` y arranque con barra blanca.

### Capturas

<table>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/1-escritorio.jpg" alt="Escritorio con widgets de vidrio, iconos y Dock"><br><sub><b>Escritorio</b>: widgets de vidrio, iconos del escritorio, aviso y Dock.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/2-control-center.jpg" alt="Control Center abierto arriba a la derecha"><br><sub><b>Control Center</b>: Wi-Fi, Bluetooth, red, Concentración, mosaico, accesos rápidos, pantalla, sonido y reproducción.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/3-aplicaciones.jpg" alt="Panel de Aplicaciones con buscador, categorías y sugerencias"><br><sub><b>Aplicaciones</b> (F4): sugerencias, categorías y búsqueda, con el escritorio nítido detrás.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/4-ventanas.jpg" alt="Ventanas de Archivos y Ajustes del Sistema con semáforos"><br><sub><b>Ventanas</b>: Archivos y Ajustes del Sistema (Aspecto).</sub></td>
  </tr>
  <tr>
    <td colspan="2" align="center"><img src="docs/escritorio/capturas/5-bloqueo.jpg" alt="Pantalla de bloqueo con fecha, hora grande y campo de contraseña" width="50%"><br><sub><b>Bloqueo</b> (Ctrl+Súper+Q): fecha, hora y contraseña sobre el fondo.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/6-monitor.jpg" alt="Monitor de Actividad"><br><sub><b>Monitor de Actividad</b>: procesos reales, CPU y memoria.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/7-tienda.jpg" alt="Tienda"><br><sub><b>Tienda</b>: instalar apps con estilo App Store.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/8-apps-nuevas.jpg" alt="Calculadora, Notas y Vista previa"><br><sub><b>Calculadora, Notas y Vista previa</b>: apps BC nuevas.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/9-ajustes-aspecto.jpg" alt="Ajustes ▸ Aspecto"><br><sub><b>Ajustes ▸ Aspecto</b>: Liquid Glass ajustable, color de énfasis y de resaltado del texto, y estilo de los widgets, como macOS.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/10-calendario-recordatorios.jpg" alt="Calendario y Recordatorios"><br><sub><b>Calendario y Recordatorios</b>: vista de semana y listas.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/11-barras-laterales.jpg" alt="Archivos y Ajustes en modo oscuro"><br><sub><b>Barras laterales</b> de vidrio, de borde a borde, como macOS 27.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/12-widgets.jpg" alt="Widgets"><br><sub><b>Widgets</b>: galería para añadir y quitar (baterías, uso del equipo, recordatorios, calendario, reloj y tiempo).</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/13-musica.jpg" alt="Música"><br><sub><b>Música</b>: biblioteca local con título, artista y álbum de cada archivo.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/14-spotlight.jpg" alt="Spotlight"><br><sub><b>Spotlight</b>: resultados por secciones y vista previa.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/18-modo-oscuro.jpg" alt="Modo oscuro"><br><sub><b>Modo oscuro</b>: se cambia en caliente en todo el sistema.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/15-control-center-editable.jpg" alt="Control Center editable"><br><sub><b>Control Center editable</b>: «Editar controles…», quitar con «−» y añadir Turno de noche, Calculadora, Nota rápida, Ajustes.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/16-recientes.jpg" alt="Archivos Recientes"><br><sub><b>Archivos ▸ Recientes</b>: agrupado por fecha, con miniaturas reales.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/19-boton-verde.jpg" alt="Botón verde"><br><sub><b>Botón verde</b>: «Mover y redimensionar» y «Rellenar y organizar», como macOS 27.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/20-centro-notificaciones.jpg" alt="Centro de notificaciones"><br><sub><b>Centro de notificaciones</b>: avisos y widgets de tiempo, baterías y calendario.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/21-fondos.jpg" alt="Ajustes ▸ Fondo de pantalla"><br><sub><b>Fondos</b>: 67 fondos propios en Ajustes ▸ Fondo de pantalla.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/22-menu.jpg" alt="Menú BC"><br><sub><b>Menú BC</b>: Acerca de, Ajustes, Tienda, forzar salida, reposo, bloqueo y sesión.</sub></td>
  </tr>
  <tr>
    <td colspan="2" align="center"><img src="docs/escritorio/capturas/23-instalador.jpg" alt="Instalar BC OS" width="80%"><br><sub><b>Instalar BC OS</b>: instalador gráfico al estilo de macOS (disco, cifrado, cuenta, región y progreso real); se abre solo en la ISO live.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/24-forzar-salida.jpg" alt="Forzar salida"><br><sub><b>Forzar salida</b> (Ctrl+Alt+Esc): las apps abiertas, como macOS.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/25-emoji.jpg" alt="Emoji y símbolos"><br><sub><b>Emoji y símbolos</b> (Ctrl+Súper+Espacio): categorías y búsqueda en español.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/26-notas-buscar.jpg" alt="Buscar en Notas"><br><sub><b>Notas ▸ Buscar</b> (Ctrl+F): resaltado amarillo con salto.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/27-archivos.jpg" alt="Archivos"><br><sub><b>Archivos</b>: barra de herramientas, barra de ruta y de estado como el Finder.</sub></td>
  </tr>
  <tr>
    <td width="60%" align="center"><img src="docs/escritorio/capturas/28-bspwm-polybar.jpg" alt="bspwm con polybar"><br><sub><b>Dotfiles (bspwm)</b>: barra flotante redondeada (polybar con picom) y menús propios de Wi-Fi, sonido, Bluetooth, batería y calendario; terminal Alacritty.</sub></td>
    <td width="40%" align="center"><img src="docs/escritorio/capturas/29-polybar-volumen.jpg" alt="Menú de volumen de polybar" width="70%"><br><sub><b>Volumen</b>: nivel exacto de 10 en 10, silencio, salida y mezclador.</sub></td>
  </tr>
  <tr>
    <td colspan="2" align="center"><img src="docs/escritorio/capturas/30-ajustes-general.jpg" alt="Ajustes ▸ General" width="70%"><br><sub><b>Ajustes ▸ General</b>: información, actualización, almacenamiento, envío cercano, instantáneas, rendimiento, fecha e idioma.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/31-abrir.jpg" alt="Diálogo Abrir"><br><sub><b>Abrir</b>: diálogo propio para todas las apps (portal), con barra lateral, vistas y búsqueda.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/32-guardar.jpg" alt="Panel de guardar sobre WordCraft"><br><sub><b>Guardar</b>: un panel pequeño sobre la app, con nombre, etiquetas, ubicación y formato; la flecha lo abre entero.</sub></td>
  </tr>
  <tr>
    <td colspan="2" align="center"><img src="docs/escritorio/capturas/90-guardar-libreoffice.jpg" alt="Panel de guardar sobre LibreOffice Writer" width="70%"><br><sub><b>El mismo panel en LibreOffice</b>, con las opciones que añade la app, y su ventana con semáforo, esquinas y sombra.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/33-calendario-popover.jpg" alt="Popover de Calendario"><br><sub><b>Popovers</b>: el color de un calendario, con selector de rueda.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/34-notas-letra.jpg" alt="Notas ▸ Aa"><br><sub><b>Notas ▸ Aa</b>: tipografía y tamaño de las notas.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/35-reloj.jpg" alt="Reloj"><br><sub><b>Reloj</b>: hora mundial con esferas de día y de noche.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/36-reloj-temporizador.jpg" alt="Temporizador"><br><sub><b>Reloj ▸ Temporizador</b>: anillo, flechas y tiempos rápidos.</sub></td>
  </tr>
  <tr>
    <td colspan="2" align="center"><img src="docs/escritorio/capturas/37-dock-iconos-vivos.jpg" alt="Dock con iconos vivos"><br><sub><b>Iconos vivos</b>: el Calendario marca el día y el Reloj la hora; icono nuevo de Instantáneas.</sub></td>
  </tr>
  <tr>
    <td colspan="2" align="center"><img src="docs/escritorio/capturas/38-cursor-espera.jpg" alt="Cursor de espera"><br><sub><b>Cursor de espera propio</b>: rueda animada y flecha con rueda al cargar.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/39-vbox-arm-respaldo.jpg" alt="Login a 800 × 600"><br><sub><b>VirtualBox en Mac (ARM64)</b>: cuando la gráfica virtual no carga, el login sale sobre el framebuffer de la UEFI (bc-efidrm) y se adapta a 800 × 600.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/40-ajustes-fondos.jpg" alt="Ajustes, Fondo de pantalla"><br><sub><b>Fondo de pantalla</b>: miniaturas al instante, esquinas redondeadas y anillo de selección.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/41-pila-abanico.jpg" alt="Pila de Descargas en abanico"><br><sub><b>Pila en abanico</b>: con pocos archivos, la pila de Descargas se abre en abanico sobre su icono del Dock.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/42-escritorio-pilas.jpg" alt="Pilas en el escritorio"><br><sub><b>Pilas en el escritorio</b>: agrupa por tipo; un clic abre la pila en su sitio.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/43-menu-ayuda.jpg" alt="Búsqueda en el menú Ayuda"><br><sub><b>Ayuda</b>: busca en todos los menús de la app; Intro abre el primer resultado.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/44-archivos-galeria.jpg" alt="Galería de Archivos"><br><sub><b>Galería</b>: la miniatura seleccionada se centra y crece; la vista previa entra con un fundido.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/45-mission-control.jpg" alt="Mission Control"><br><sub><b>Mission Control</b>: cada ventana entera, aunque otra la tape, y los escritorios arriba.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/54-calendario-semana.jpg" alt="Calendario, semana"><br><sub><b>Calendario</b>: semana con eventos a la vez, todo el día y la hora actual.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/46-asistente.jpg" alt="Asistente"><br><sub><b>Asistente</b> (Súper+Alt+Espacio): responde y actúa en el propio equipo.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/47-confeti.jpg" alt="Confeti"><br><sub><b>Confeti</b>: al felicitar al Asistente o completar el último recordatorio.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/48-envio-cercano.jpg" alt="Envío cercano"><br><sub><b>Envío cercano</b>: archivos a equipos de la misma red, cifrados (protocolo de LocalSend).</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/49-autorizacion.jpg" alt="Autorización con huella"><br><sub><b>Autorización</b>: huella o contraseña para instalar y cambiar el sistema.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/50-texto-en-vivo.jpg" alt="Texto en vivo"><br><sub><b>Vista previa ▸ Texto en vivo</b>: selecciona y copia el texto de una imagen.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/51-copiar-sujeto.jpg" alt="Copiar al sujeto"><br><sub><b>Vista previa ▸ Sujeto</b>: lo separa del fondo para copiarlo o guardarlo.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/52-novedades.jpg" alt="Novedades"><br><sub><b>Novedades</b>: qué trae la versión, una vez tras actualizar.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/53-ingles.jpg" alt="BC OS en inglés"><br><sub><b>En inglés</b>: todo el escritorio y sus apps.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/55-widgets.jpg" alt="Widgets en el escritorio"><br><sub><b>Widgets</b>: Música, Fotos, calendario, baterías y uso del equipo, en dos tamaños.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/56-iconos-tintados.jpg" alt="Iconos tintados"><br><sub><b>Iconos tintados</b>: con el color de énfasis (Ajustes ▸ Aspecto).</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/57-red-ip.jpg" alt="Panel de red con la IP"><br><sub><b>Red</b>: la IP a un clic; pulsar un dato lo copia.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/58-reproduciendo.jpg" alt="Música, Reproduciendo"><br><sub><b>Música ▸ Reproduciendo</b>: carátula y letra que avanza con la canción.</sub></td>
  </tr>
  <tr>
    <td colspan="2" align="center"><img src="docs/escritorio/capturas/17-bienvenida-equipo.jpg" alt="Bienvenida: máquina virtual o equipo físico" width="70%"><br><sub><b>Primer arranque</b>: máquina virtual (ligero) o equipo físico (GPU, desenfoque real); se detecta solo.</sub></td>
  </tr>
<tr>
    <td width="50%"><img src="docs/escritorio/capturas/59-vista-rapida-texto.jpg" alt="Vista rápida de un texto"><br><sub><b>Vista rápida</b>: Espacio sobre un archivo y se lee sin abrir ninguna app.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/60-genio.jpg" alt="Efecto genio al minimizar"><br><sub><b>Efecto genio</b>: la ventana se curva, se estira hasta el Dock y acaba siendo su miniatura.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/61-renombrar-varios.jpg" alt="Renombrar varios archivos a la vez"><br><sub><b>Renombrar varios</b>: reemplazar, añadir texto o numerar, con el resultado a la vista.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/62-noche-volumen-apps.jpg" alt="Turno de noche y volumen por app"><br><sub><b>Turno de noche y volumen por app</b>: colores cálidos al anochecer, y cada app con su volumen.</sub></td>
  </tr>
  <tr>
    <td colspan="2" align="center"><img src="docs/escritorio/capturas/63-unidades-externas.jpg" alt="Unidades externas en el escritorio" width="70%"><br><sub><b>Unidades externas</b>: al conectar un USB sale en el escritorio y en Archivos ▸ Ubicaciones, con su botón de expulsar.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/64-imprimir.jpg" alt="Hoja de imprimir y Ajustes de impresoras"><br><sub><b>Imprimir</b>: vista previa, copias, páginas, doble cara y papel; o guardar como PDF.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/65-vpn-cortafuegos.jpg" alt="VPN y cortafuegos"><br><sub><b>VPN y cortafuegos</b>: la VPN a un clic en la barra de menús; qué puede entrar en el equipo, en Ajustes.</sub></td>
  </tr>
  <tr>
    <td colspan="2" align="center"><img src="docs/escritorio/capturas/66-puntero.jpg" alt="Punteros propios en Ajustes, Accesibilidad" width="70%"><br><sub><b>Puntero</b>: dibujado desde cero, más redondeado; tamaño y colores en Ajustes ▸ Accesibilidad.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/67-fotos.jpg" alt="Fotos: la biblioteca"><br><sub><b>Fotos</b>: años, meses o todas; favoritas, álbumes, vídeos y Recuerdos.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/68-fotos-editar.jpg" alt="Fotos: editar una foto"><br><sub><b>Editar</b>: luz, color, filtros y recorte, con el original siempre a salvo.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/69-copias.jpg" alt="Copias de seguridad: volver a una versión anterior"><br><sub><b>Copias de seguridad</b>: vuelve atrás en el tiempo y recupera lo que borraste.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/70-copias-ajustes.jpg" alt="Ajustes de las copias de seguridad"><br><sub><b>Automáticas</b>: cada hora, en un disco externo, y solo lo que cambia.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/71-calendario.jpg" alt="Calendario con las cuentas de iCloud y Nextcloud"><br><sub><b>Calendario</b>: el de iCloud, Google, Nextcloud y el de tu equipo, juntos y sincronizados.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/72-recordatorios.jpg" alt="Recordatorios: Hoy y los detalles de uno"><br><sub><b>Recordatorios</b>: Hoy, Programados, listas con color, subtareas, avisos y repeticiones.</sub></td>
  </tr>
  <tr>
    <td colspan="2" align="center"><img src="docs/escritorio/capturas/73-cuentas.jpg" alt="Ajustes, Cuentas de internet" width="70%"><br><sub><b>Cuentas de internet</b>: se añaden una vez en Ajustes y las usan todas las apps; la contraseña, cifrada en el llavero.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/74-contrasenas.jpg" alt="Contraseñas: una ficha con su código de verificación"><br><sub><b>Contraseñas</b>: claves y códigos de verificación, cifrados en el llavero.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/75-contrasenas-seguridad.jpg" alt="Avisos de seguridad y código QR de una red Wi-Fi"><br><sub><b>Seguridad y Wi-Fi</b>: avisa de las débiles o repetidas y comparte tu red con un código QR.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/78-correo.jpg" alt="Correo: tres columnas y una respuesta"><br><sub><b>Correo</b>: buzones, conversaciones y respuestas, con iCloud, Gmail o tu dominio.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/79-correo-boletin.jpg" alt="Correo en modo claro con un boletín con formato"><br><sub><b>Mensajes con formato</b>: tal como los mandaron, sin cargar nada de internet sin permiso.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/80-contactos.jpg" alt="Contactos y los cumpleaños en Calendario"><br><sub><b>Contactos</b>: fichas con foto, listas y cumpleaños, que salen también en Calendario.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/81-dictado.jpg" alt="Dictado escribiendo en Notas lo que se dice"><br><sub><b>Dictado</b>: Control dos veces y habla. Sin internet y en cualquier app.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/82-tiempo-de-uso.jpg" alt="Tiempo de uso: gráfica de la semana y apps más usadas"><br><sub><b>Tiempo de uso</b>: la semana, por categorías, y las apps más usadas.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/83-limite-de-uso.jpg" alt="Una ventana tapada al acabarse el tiempo de su app"><br><sub><b>Límites</b>: al acabarse el tiempo, la app se tapa y su icono se apaga en el Dock.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/76-camara.jpg" alt="Cámara con la bandeja de efectos en directo"><br><sub><b>Cámara</b>: fotos, tiras de cuatro y vídeo, con efectos en directo.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/77-camara-video-y-qr.jpg" alt="Cámara grabando un vídeo y leyendo un código QR"><br><sub><b>Vídeo y códigos QR</b>: graba con sonido y se conecta a una Wi-Fi con solo enseñarle el código.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/84-menus-de-cualquier-app.jpg" alt="Mousepad con sus propios menús en la barra de arriba"><br><sub><b>Cualquier programa</b>: sus menús en la barra, y su ventana con semáforo y esquinas de BC.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/85-apps-de-oficina.jpg" alt="LightCraft, GridCraft, PdfCraft y WordCraft abiertas a la vez"><br><sub><b>De serie</b>: LightCraft, GridCraft, PdfCraft y WordCraft. Captura de la máquina virtual.</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/capturas/86-copias-cifradas.jpg" alt="Preparar un disco de copias con contraseña y abrir uno cifrado"><br><sub><b>Copias cifradas</b>: con contraseña, para que nadie más pueda leer el disco.</sub></td>
    <td width="50%"><img src="docs/escritorio/capturas/87-opencode.jpg" alt="opencode abierto en la Terminal de BC"><br><sub><b>opencode</b> de serie, en la Terminal de BC. Captura de la máquina virtual.</sub></td>
  </tr>
  <tr>
    <td colspan="2"><img src="docs/escritorio/capturas/88-copiar-con-progreso.jpg" alt="Archivos copiando un vídeo a un USB, con la barra de progreso"><br><sub><b>Copiar sin esperar</b>: cuánto va, cuánto queda y un botón para cancelar. Archivos sigue libre mientras tanto, y nunca queda medio archivo.</sub></td>
  </tr>
  <tr>
    <td colspan="2" align="center"><img src="docs/escritorio/capturas/89-disco-cifrado.jpg" alt="Arranque de BC OS pidiendo la contraseña del disco" width="70%"><br><sub><b>Disco cifrado</b>: se elige al instalar y la contraseña se pide al arrancar.</sub></td>
  </tr>
</table>

<sub>Capturas del shell real dibujado en el anfitrión de desarrollo, con usuario, archivos y eventos inventados. Las de varias ventanas se componen pegando cada ventana sobre el escritorio. Las fotos de ejemplo son de dominio público (<a href="https://scikit-image.org/docs/stable/api/skimage.data.html">scikit-image</a>); las de Cámara, de <a href="https://unsplash.com/photos/U5rMrSI7Pn4">Matthew Wiebe</a> y <a href="https://unsplash.com/photos/sseiVD2XsOk">Samuel Scrimshaw</a> (Unsplash).</sub>

### Fondos de pantalla

Fondo por defecto (desde la 0.9.33): **Abismo**, de la colección «Liquid Glass». Sale en el escritorio, el bloqueo, el inicio de sesión, bspwm y todas las capturas de este documento.

<img src="docs/escritorio/fondos/liquid-abismo.jpg" alt="Fondo por defecto Abismo" width="100%">

Colección «Liquid Glass» (nueva en 0.9.33): 10 fondos, cinco oscuros y cinco claros, con el logo BC tallado en cristal que refracta lo de detrás.
Van en 4K; `tools/wallpapers/liquid_glass.py` los dibuja a cualquier tamaño (6016×3384 por defecto). Los que forman pareja cambian solos con el aspecto claro u oscuro; «Abismo» no cambia.

<table>
  <tr>
    <td width="33%"><img src="docs/escritorio/fondos/liquid-marea.jpg" alt="Fondo Marea"><br><sub><b>Marea</b> · claro</sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/liquid-obsidiana.jpg" alt="Fondo Obsidiana"><br><sub><b>Obsidiana</b> · oscuro</sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/liquid-alba.jpg" alt="Fondo Alba"><br><sub><b>Alba</b> · claro</sub></td>
  </tr>
  <tr>
    <td width="33%"><img src="docs/escritorio/fondos/liquid-brasa.jpg" alt="Fondo Brasa"><br><sub><b>Brasa</b> · oscuro</sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/liquid-escarcha.jpg" alt="Fondo Escarcha"><br><sub><b>Escarcha</b> · claro</sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/liquid-aurora.jpg" alt="Fondo Aurora de cristal"><br><sub><b>Aurora de cristal</b> · oscuro</sub></td>
  </tr>
  <tr>
    <td width="33%"><img src="docs/escritorio/fondos/liquid-rocio.jpg" alt="Fondo Rocío"><br><sub><b>Rocío</b> · claro</sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/liquid-eclipse.jpg" alt="Fondo Eclipse de cristal"><br><sub><b>Eclipse de cristal</b> · oscuro</sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/liquid-duna.jpg" alt="Fondo Duna"><br><sub><b>Duna</b> · claro</sub></td>
  </tr>
</table>

Colección «Invierno 2026» (nueva en 0.9.30): 20 fondos de hielo, seda y luz en 4K, con el logo BC hecho del mismo material.
Se eligen en **Ajustes ▸ Fondo de pantalla ▸ Invierno 2026**.

<table>
  <tr>
    <td width="33%"><img src="docs/escritorio/fondos/invierno-carambanos.jpg" alt="Fondo Carámbanos"><br><sub><b>Carámbanos</b></sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/invierno-monumental.jpg" alt="Fondo Monumental"><br><sub><b>Monumental</b></sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/invierno-aurora.jpg" alt="Fondo Aurora de invierno"><br><sub><b>Aurora de invierno</b></sub></td>
  </tr>
  <tr>
    <td width="33%"><img src="docs/escritorio/fondos/invierno-copo.jpg" alt="Fondo Copo"><br><sub><b>Copo</b></sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/invierno-ventisca.jpg" alt="Fondo Ventisca"><br><sub><b>Ventisca</b></sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/invierno-solsticio.jpg" alt="Fondo Solsticio"><br><sub><b>Solsticio</b></sub></td>
  </tr>
  <tr>
    <td width="33%"><img src="docs/escritorio/fondos/invierno-cordillera.jpg" alt="Fondo Cordillera"><br><sub><b>Cordillera</b></sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/invierno-pinar.jpg" alt="Fondo Pinar nevado"><br><sub><b>Pinar nevado</b></sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/invierno-hielo-negro.jpg" alt="Fondo Hielo negro"><br><sub><b>Hielo negro</b></sub></td>
  </tr>
  <tr>
    <td width="33%"><img src="docs/escritorio/fondos/invierno-cascada-helada.jpg" alt="Fondo Cascada helada"><br><sub><b>Cascada helada</b></sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/invierno-orbita-polar.jpg" alt="Fondo Órbita polar"><br><sub><b>Órbita polar</b></sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/invierno-portal.jpg" alt="Fondo Portal"><br><sub><b>Portal</b></sub></td>
  </tr>
  <tr>
    <td width="33%"><img src="docs/escritorio/fondos/invierno-tejido.jpg" alt="Fondo Tejido"><br><sub><b>Tejido</b></sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/invierno-veintiseis.jpg" alt="Fondo Veintiséis"><br><sub><b>Veintiséis</b></sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/invierno-espejo.jpg" alt="Fondo Espejo"><br><sub><b>Espejo</b></sub></td>
  </tr>
  <tr>
    <td width="33%"><img src="docs/escritorio/fondos/invierno-prisma.jpg" alt="Fondo Prisma"><br><sub><b>Prisma</b></sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/invierno-cinta.jpg" alt="Fondo Cinta de hielo"><br><sub><b>Cinta de hielo</b></sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/invierno-nevada.jpg" alt="Fondo Nevada"><br><sub><b>Nevada</b></sub></td>
  </tr>
  <tr>
    <td width="33%"><img src="docs/escritorio/fondos/invierno-fuego-y-hielo.jpg" alt="Fondo Fuego y hielo"><br><sub><b>Fuego y hielo</b></sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/invierno-medianoche.jpg" alt="Fondo Medianoche polar"><br><sub><b>Medianoche polar</b></sub></td>
  </tr>
</table>

Colección «Bosques» (nueva en 0.9.9): 10 fondos 4K minimalistas al estilo macOS, 5 claros y 5 oscuros, con pinos en
capas, niebla, lagos con reflejo, luna y aurora (generados con `assets/wallpapers/generar-bosques.py`).

<table>
  <tr>
    <td width="50%"><img src="docs/escritorio/fondos/bosque-niebla.jpg" alt="Fondo Bosque en la niebla"><br><sub><b>Bosque en la niebla</b> · claro</sub></td>
    <td width="50%"><img src="docs/escritorio/fondos/pinar-alba.jpg" alt="Fondo Pinar al alba"><br><sub><b>Pinar al alba</b> · claro</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/fondos/lago-claro.jpg" alt="Fondo Lago"><br><sub><b>Lago</b> · claro</sub></td>
    <td width="50%"><img src="docs/escritorio/fondos/nieve.jpg" alt="Fondo Nieve"><br><sub><b>Nieve</b> · claro</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/fondos/salvia.jpg" alt="Fondo Salvia"><br><sub><b>Salvia</b> · claro</sub></td>
    <td width="50%"><img src="docs/escritorio/fondos/bosque-noche.jpg" alt="Fondo Bosque de noche"><br><sub><b>Bosque de noche</b> · oscuro</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/fondos/aurora-boreal.jpg" alt="Fondo Aurora boreal"><br><sub><b>Aurora boreal</b> · oscuro</sub></td>
    <td width="50%"><img src="docs/escritorio/fondos/lago-noche.jpg" alt="Fondo Lago de noche"><br><sub><b>Lago de noche</b> · oscuro</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/escritorio/fondos/bruma-verde.jpg" alt="Fondo Bruma verde"><br><sub><b>Bruma verde</b> · oscuro</sub></td>
    <td width="50%"><img src="docs/escritorio/fondos/luna.jpg" alt="Fondo Luna"><br><sub><b>Luna</b> · oscuro</sub></td>
  </tr>
</table>


Colección propia «Ondas» con el logo BC en el centro, en tonos oscuros, claros y minimalistas (4K, generados con
`assets/wallpapers/generar-fondos.py`). Se eligen en **Ajustes ▸ Fondo de pantalla** o en la bienvenida.

<table>
  <tr>
    <td width="33%"><img src="docs/escritorio/fondos/ondas.jpg" alt="Fondo Ondas"><br><sub><b>Ondas</b> · oscuro</sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/aurora.jpg" alt="Fondo Aurora"><br><sub><b>Aurora</b> · oscuro</sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/atardecer.jpg" alt="Fondo Atardecer"><br><sub><b>Atardecer</b> · oscuro</sub></td>
  </tr>
  <tr>
    <td width="33%"><img src="docs/escritorio/fondos/rubi.jpg" alt="Fondo Rubí"><br><sub><b>Rubí</b> · oscuro</sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/bosque.jpg" alt="Fondo Bosque"><br><sub><b>Bosque</b> · oscuro</sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/carbon.jpg" alt="Fondo Carbón"><br><sub><b>Carbón</b> · oscuro</sub></td>
  </tr>
  <tr>
    <td width="33%"><img src="docs/escritorio/fondos/noche.jpg" alt="Fondo Noche"><br><sub><b>Noche</b> · minimal oscuro</sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/amanecer.jpg" alt="Fondo Amanecer"><br><sub><b>Amanecer</b> · claro</sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/lavanda.jpg" alt="Fondo Lavanda"><br><sub><b>Lavanda</b> · claro</sub></td>
  </tr>
  <tr>
    <td width="33%"><img src="docs/escritorio/fondos/menta.jpg" alt="Fondo Menta"><br><sub><b>Menta</b> · claro</sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/niebla.jpg" alt="Fondo Niebla"><br><sub><b>Niebla</b> · minimal claro</sub></td>
  </tr>
</table>

Colección «Formas» (20 fondos 4K de formas minimalistas al estilo macOS, con el logo BC en distintos sitios; generados con
`assets/wallpapers/generar-formas.py`):

<table>
  <tr>
    <td width="33%"><img src="docs/escritorio/fondos/dunas.jpg" alt="Fondo Dunas"><br><sub><b>Dunas</b> · claro</sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/dunas-noche.jpg" alt="Fondo Dunas de noche"><br><sub><b>Dunas de noche</b> · oscuro</sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/esferas.jpg" alt="Fondo Esferas"><br><sub><b>Esferas</b> · oscuro</sub></td>
  </tr>
  <tr>
    <td width="33%"><img src="docs/escritorio/fondos/esferas-luz.jpg" alt="Fondo Esferas"><br><sub><b>Esferas</b> · claro</sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/anillos.jpg" alt="Fondo Anillos"><br><sub><b>Anillos</b> · oscuro</sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/cristal.jpg" alt="Fondo Cristal líquido"><br><sub><b>Cristal líquido</b> · oscuro</sub></td>
  </tr>
  <tr>
    <td width="33%"><img src="docs/escritorio/fondos/seda.jpg" alt="Fondo Seda"><br><sub><b>Seda</b> · claro</sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/pliegues.jpg" alt="Fondo Pliegues"><br><sub><b>Pliegues</b> · claro</sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/bruma.jpg" alt="Fondo Bruma"><br><sub><b>Bruma</b> · claro</sub></td>
  </tr>
  <tr>
    <td width="33%"><img src="docs/escritorio/fondos/nebulosa.jpg" alt="Fondo Nebulosa"><br><sub><b>Nebulosa</b> · oscuro</sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/horizonte.jpg" alt="Fondo Horizonte"><br><sub><b>Horizonte</b> · claro</sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/colinas.jpg" alt="Fondo Colinas"><br><sub><b>Colinas</b> · claro</sub></td>
  </tr>
  <tr>
    <td width="33%"><img src="docs/escritorio/fondos/arcos.jpg" alt="Fondo Arcos"><br><sub><b>Arcos</b> · oscuro</sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/cuarzo.jpg" alt="Fondo Cuarzo"><br><sub><b>Cuarzo</b> · oscuro</sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/orbita.jpg" alt="Fondo Órbita"><br><sub><b>Órbita</b> · oscuro</sub></td>
  </tr>
  <tr>
    <td width="33%"><img src="docs/escritorio/fondos/topografia.jpg" alt="Fondo Topografía"><br><sub><b>Topografía</b> · oscuro</sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/petalos.jpg" alt="Fondo Pétalos"><br><sub><b>Pétalos</b> · oscuro</sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/burbujas.jpg" alt="Fondo Burbujas"><br><sub><b>Burbujas</b> · oscuro</sub></td>
  </tr>
  <tr>
    <td width="33%"><img src="docs/escritorio/fondos/cinta.jpg" alt="Fondo Cinta"><br><sub><b>Cinta</b> · claro</sub></td>
    <td width="33%"><img src="docs/escritorio/fondos/eclipse.jpg" alt="Fondo Eclipse"><br><sub><b>Eclipse</b> · oscuro</sub></td>
  </tr>
</table>

### Atajos principales

| Atajo | Acción |
|---|---|
| `Súper+C` · `V` · `X` · `Z` · `A` · `S` · `F` · `T` · `N`… | ⌘ como en macOS: copiar, pegar, cortar, deshacer, todo, guardar, buscar, pestaña, ventana… en todas las apps (Súper+letra llega como Ctrl+letra; igual en bspwm) |
| `Ctrl+Espacio` / `Súper+Espacio` | Spotlight |
| `Súper+Alt+Espacio` | Asistente |
| `F4` | Aplicaciones |
| `Ctrl+↑` / `F3` | Mission Control |
| `Ctrl+←` / `Ctrl+→` | Escritorio anterior / siguiente |
| `Alt+Tab` (o `Súper+Tab`) | Selector de apps (con Mayús, hacia atrás) |
| `Súper+M` | Minimizar al Dock (`Súper+Mayús+M`: restaurar) |
| `Ctrl+Súper+Q` | Bloquear pantalla |
| `Ctrl+Intro` · `Súper+E` | Terminal · Archivos |
| `Ctrl+Súper+F` | Pantalla completa (⌃⌘F) |
| `Súper+Mayús+C` · `N` · `V` | Centro de control · notificaciones · historial del portapapeles |
| `Súper+W` / `Súper+Q` · `Súper+Intro` | Cerrar ventana · Terminal (iguales en BC OS y Dotfiles/bspwm) |
| `Súper+1…9` / `Súper+Alt+1…9` | Ir al escritorio N / llevar la ventana (iguales en todos los entornos) |
| `Súper+Mayús+3` · `4` · `5` | Captura de pantalla · de zona o ventana · panel de capturas y grabación, como macOS (con `Ctrl`: al portapapeles) |
| `Súper+F1` | Lista completa de atajos |

Lista completa: [`build/overlay/etc/bc/atajos.txt`](build/overlay/etc/bc/atajos.txt) (en el sistema, `/etc/bc/atajos.txt`). Personalización en `~/.config/bc/sway-user.conf`.

### Sesiones en el login

| Sesión | Qué es |
|---|---|
| **BC OS** | El escritorio **Golden Gate** (por defecto). |
| **Dotfiles (bspwm)** | Entorno de mosaico X11 (bspwm, sxhkd, polybar, picom, rofi, dunst) basado en `borjacandeel/dotfiles-2026`. |

En el login solo aparecen **BC OS** y **Dotfiles**. La sesión por defecto también se fija en **Ajustes ▸ General ▸ «Al iniciar sesión»**.

## Estado honesto de Golden Gate

**Verificado:**
- 0.6.0-beta arrancada en **QEMU aarch64**: login y escritorio correctos.
- Componentes compilados y revisados en el anfitrión con capturas (las de arriba). Comprobado en sway real (headless, aarch64) el posicionamiento de semáforos y del genio.

**Hecho en 0.8.0-beta** (compilado y visto en capturas; **pendiente de prueba en VirtualBox**):
- Animaciones de macOS (abrir/cerrar ventanas, genio, menús, Spotlight, Aplicaciones, Control Center, Mission Control).
- Materiales de vidrio en claro y oscuro, Control Center editable, Archivos ▸ Recientes, multimonitor, 10 fondos nuevos.
- Imagen **x86_64** (Arch Linux) además de ARM64, **ISO live UEFI**, instalador con GRUB y arranque seguro opcionales.
- Repositorio propio `[bc]`, instantáneas antes de actualizar (`bc-restaurar`), Tienda sin contraseña (polkit),
  bloqueo a prueba de fallos, **Ghostty**, box64 (programas x86_64 en ARM) y `bc-rendimiento`.

**Hecho en 0.9.3-beta** (compilado, capturas en el anfitrión; sesión sin 3D probada en QEMU con GPU 2D):
- Esquinas redondeadas en todas las ventanas también sin 3D (compositor de BC; si falla, sway sin retoques).
- Iconos tipo macOS en todo el sistema, Ajustes en tarjetas, botón verde, 20 fondos 4K, Terminal como macOS.
- Arreglos de esquinas (barras laterales, Calculadora, Monitor, Vista previa, hojas), Spotlight con alto máximo.
- **Instalador gráfico** tipo macOS (probado con un instalador simulado; la instalación real usa `bc-install`, ya probado en QEMU).
- Animaciones de avisos (entrada y salida) y de expandir ventanas; medidas a ritmo real con `BC_BURST` (ver ESTADO.md).

**Hecho en 0.9.4 – 0.9.9** (compilado, capturas en el anfitrión; ISO x86_64 arrancada en un PC real con BIOS y NVIDIA):
- Repositorio `[bc]` **firmado con GPG** (SigLevel Required); ISO que arranca en **BIOS** y UEFI; arranque «cargar en RAM».
- **Hyprland con cualquier GPU real** (también NVIDIA con nouveau); multimonitor con barra y Dock por pantalla (verificado
  con sway headless de dos salidas); foco al hacer clic como macOS.
- **Semáforo y esquinas en todas las apps** (CSD; Firefox con `bc-firefox.css`, comprobado), genio de macOS en dos fases.
- Resolución recordada (y elegible en la bienvenida en VM), aviso de actualizaciones que actualiza al pulsar.
- Arranque Plymouth animado, 10 fondos «Bosques», Ajustes ▸ General/Pantallas rehechos, CaskaydiaCove en la Terminal.

**Hecho en 0.9.30** (pruebas automáticas y capturas de todas las ventanas en claro, oscuro e inglés; **sin probar en hardware**):
- Asistente, Envío cercano (probado entre dos procesos en el mismo equipo), Vista previa inteligente, huella (probada con un lector simulado) y autorización.
- Archivos, Calendario, Ajustes, Aplicaciones, Centros de control y de notificaciones, Dock y Terminal rehechos; inglés completo.
- Dibujo 2,6 veces más barato por fotograma de media (ver [Fluidez](#rendimiento-0930)); a cambio, 11 MB más de memoria (+7 %) y un 19 % más de CPU al arrancar.

**Pendiente:** Android, probar Hyprland en el PC real y el arranque animado en hardware.

**Limitaciones conocidas:**
- Cristal (Liquid Glass): con Hyprland desenfoca de verdad lo que hay detrás; con sway por software refleja el **fondo** desenfocado.
- Gestos: con Hyprland el cambio de escritorio sigue al dedo; con sway son discretos (se disparan al terminar).
- Ventanas de apps externas: con Hyprland, animaciones del compositor; con sway, cierre con captura que se encoge y apertura con fundido.
- Multimonitor: barra, Dock, cristal y Mission Control por pantalla; los widgets, en la principal.
- Iconos: tema MacOS-Like (elegido por el creador), que imita el estilo de macOS; los de Apple no se copian (copyright).
- Sin GPU, las ventanas de terceros dibujan sus propias esquinas (CSD); las esquinas del compositor por software son opcionales en Ajustes ▸ General.
- Duraciones, curvas y algunas medidas son estimaciones (Apple no las publica); ver «Sin confirmar» en [`ESTADO.md`](docs/escritorio/ESTADO.md).
- Generales: el bloqueo de BC es una capa del panel (si el panel cae, entra swaylock con `ext-session-lock`); contraseña por defecto pública (cámbiala; SSH viene apagado).

---

## Descargar y probar

Imágenes publicadas: [**Releases**](https://github.com/borjacandeel/BC-OS/releases/latest). Cada versión trae las **ISO live** (`BC-OS-<versión>-x86_64.iso` y `-ARM64.iso`, para grabar en USB o usar en una máquina virtual), el **disco de VirtualBox ya instalado** (`.vdi.zip`, también para las dos) y `SHA256SUMS`. Última: **1.0.0**. Sus sumas SHA-256:

```text
36a669535aa8152dc7ba934d21b21f15948dd13e412828fa13a03bb7be689268  BC-OS-1.0.0-ARM64.iso
5d85402b086999fd5ab927ec93303d535a9a7bce075b651fb0b7446f7385bf7a  BC-OS-1.0.0-ARM64.vdi.zip
fcac28cabdd8cc9065e76f7de0d4d3ee71c1c6382b295b1bc5643bc814b2e1ab  BC-OS-1.0.0-x86_64.iso
9d2de84136412a8f1d8f78c701b4ecc27f3279476d661825cb12486fa501cbb2  BC-OS-1.0.0-x86_64.vdi.zip
```

**Instalar en un disco (como macOS):** arranca la **ISO live** → se abre **Instalar BC OS** → elige el disco, tu cuenta y la
región → **Instalar** → **Reiniciar**. También desde Terminal: `sudo bc-install`.

**Con Windows en otro disco:**
- El instalador marca qué disco «Contiene Windows», cuál tiene datos y cuál está vacío. Para borrar el de Windows hay que confirmarlo aparte.
- Mientras instala, **todos los discos menos el elegido quedan en solo lectura**: no se puede escribir en ellos ni por error.
- El menú de arranque enseña **Windows 10** o **Windows 11** detrás de BC OS y espera 10 s. Se busca con `bc-windows`, que lee sin montar nada. Si cambias de discos: `sudo bc-grub configurar`.
- BC OS y Windows tienen que arrancar en el **mismo modo** (los dos BIOS o los dos UEFI); si no coinciden, el instalador lo avisa y se elige cada uno en el menú de la placa.
- El reloj de la placa queda en hora local, como lo usa Windows, para que no se cambien la hora entre ellos.

**Probarlo ya instalado en VirtualBox (sin instalar nada):**
1. Descarga el `.vdi.zip` de tu equipo, comprueba `shasum -a 256` y descomprímelo. El disco es de 64 GB, pero solo ocupa lo que se usa.
2. VirtualBox → **Nueva**: Linux / Arch Linux (**ARM 64-bit** en Mac Apple Silicon o **64-bit** en PC), ≥ 4 GB RAM, 2-4 CPU.
3. **Sistema → Habilitar EFI**. Disco: usar el `.vdi` existente. Gráficos: VMSVGA.
4. Opcional: Red → Avanzado → Reenvío de puertos TCP 2222 → 22 para SSH (`ssh -p 2222 bc@127.0.0.1`); antes, enciéndelo en Ajustes ▸ General ▸ Envío cercano ▸ Acceso remoto.
5. Arranca: menú de 5 s (arranque normal o modo seguro) → **panel de login**. Usuario **`bc`**, contraseña **`bcos`**. Es pública: cámbiala con `passwd`.

También se prueba sin VirtualBox con QEMU (`qemu-system-aarch64 -M virt` + UEFI AAVMF); ver [`docs/development/BUILD.md`](docs/development/BUILD.md). También hay **ISO live** (arranca en RAM, con el instalador `sudo bc-install`). En la bienvenida elige **Máquina virtual**.

### Requisitos

| | Mínimos | Recomendados |
|---|---|---|
| Procesador | 64 bits, x86_64 o ARM64, 2 núcleos | 4 núcleos o más |
| Memoria | 4 GB de RAM | 8 GB de RAM |
| Disco | 20 GB libres | SSD con 40 GB libres |
| Gráfica | Cualquiera: sin aceleración 3D funciona con el escritorio por software (sin desenfoque real) | Con aceleración 3D (Intel HD 620 o superior, AMD o NVIDIA): Hyprland con desenfoque real y animaciones al ritmo del monitor |
| Pantalla | 1280×800 | 1920×1080 a 60 Hz o más |
| Arranque | UEFI (en x86_64 también BIOS) | UEFI |
| Internet | — | Para las actualizaciones automáticas |

## Versiones

| Versión | Estado | Qué trae |
|---|---|---|
| `0.1.0` – `0.1.3-alpha` | publicadas | Primeras imágenes ARM64. **0.1.2 y 0.1.3 arrancan en VirtualBox ARM64** (render por software); 0.1.3 trae Dock y Archivos reales, iconos y fondo BC, `bc-install` y animación de arranque. |
| `0.2.0-alpha` | publicada | Escritorio funcional: login (greetd), bloqueo, apagado, Centro de control, notificaciones, Archivos + Papelera, Monitor, Configuración, Tienda, BC Core y SSH. Verificada en QEMU. |
| `0.3.x-alpha` | publicadas | **sway** (mosaico/flotante), menús globales por app, Dock con ventanas reales, Alacritty, animación de minimizar y swayfx experimental. |
| `0.4.0-beta` / `0.4.1-beta` | publicadas (prerrelease) | Asistente de bienvenida, estilos, widgets, Modos, Flathub, fish, servicio de antivirus; resolución adaptable (`bc-display`), iconos Qogir, portapapeles (Súper+V). |
| `0.5.0-beta` | prerrelease, en pruebas | Entorno **Dotfiles (bspwm)** elegible en el login. Verificado en QEMU; sin probar en VirtualBox. |
| Actualización (`bc-actualizar`) | sin ISO nueva | Dock a la izquierda, abajo o a la derecha; Organizador visual (Stage Manager); Archivos en columnas como el Finder. Corregida la causa principal de los tirones (el escritorio se redibujaba entero en reposo); sin tirones en gráficas Intel (frecuencia mínima de la GPU, sombras ligeras, panel sin procesos en el hilo de dibujo), rebote del Dock al pedir atención, cursor de texto con parpadeo suave, transición en Ajustes, GRUB de BC OS al actualizar, `bc-diagnostico-fps`. |
| Actualización del 29-12-2026 (`sudo bc-actualizar`) | sin ISO nueva | **Guardar en cualquier app**: panel pequeño como el de macOS en vez de una ventana que parecía el gestor de archivos, centrado sobre su app y siempre delante de ella; también en LibreOffice, GIMP y Mousepad, que sacaban otro diálogo o se quedaban parados. Las opciones de cada app (contraseña, compresión, codificación) van en el mismo panel. «Guardar como…» y «Nuevo» de la barra, en las apps Craft. LibreOffice y GIMP, con semáforo, esquinas y sombra. |
| `1.0.0` | **estable** (ISO y VDI) y `sudo bc-actualizar` · **última imagen** | Todo entra y sale con su animación, sin pantallas en negro; semáforo, esquinas y menús en cualquier app; Correo, Contactos, Calendario, Recordatorios, Fotos, Cámara, Contraseñas y Copias de seguridad; copiar y mover con progreso; dictado sin internet, tiempo de uso, impresoras, VPN y cuentas de internet; WordCraft, GridCraft, PdfCraft, LightCraft y opencode de serie. Notas completas: [`build/RELEASE-NOTES.md`](build/RELEASE-NOTES.md) |
| `0.9.33-beta` | prerelease (ISO) y `sudo bc-actualizar` | **Liquid Glass** más fiel y legible y diez fondos de cristal («Abismo», de serie); apps que abren entre 2 y 6 veces antes; animaciones a los Hz del monitor; discos USB en el escritorio; Vista rápida; esquinas y botones de ventana en Mousepad y apps Qt; menú de arranque nuevo; VirtualBox con portapapeles y carpetas compartidas. Con lo visto en el primer PC real: inicio de sesión en la pantalla principal si hay varias, efecto genio y miniaturas limpias en gráficas lentas, y Windows abierto por el firmware si GRUB no ve su disco (esto último, probado solo en QEMU) |
| `0.9.32-beta` | prerelease (ISO y VDI) | **Instalar junto a Windows**: los demás discos quedan bloqueados en solo lectura, el instalador avisa de cuál tiene Windows y GRUB arranca Windows 10 y 11 (BIOS y UEFI). En PCs antiguos con BIOS, tabla MBR con partición activa. TRIM semanal en SSD y reloj compatible con Windows. |
| `0.9.31-beta` | prerelease (ISO y VDI) | Ajustes del sistema al estilo CachyOS en ARM64 y x86_64: sonido en tiempo real, país del Wi-Fi, más memoria comprimida, copias y USB sin esperas, apagado más rápido; llegan también a equipos ya instalados. Instalador: arranque igual que la imagen en VirtualBox. |
| `0.9.30-beta` | prerelease (ISO y VDI) | **Asistente**, **Envío cercano** (LocalSend), Vista previa con Texto en vivo, copiar al sujeto, borrador y Recuerdos, huella y autorización propias, **inglés completo**, ventana «Novedades»; Archivos, Calendario, Ajustes, Aplicaciones, Centros de control y de notificaciones, Dock y Terminal rehechos como macOS 27; dibujo 2,6 veces más barato por fotograma; el tema de GRUB ya se ve; música con etiquetas y muchos arreglos. |
| `0.9.28-beta` | prerelease (ISO y VDI) | Esquinas de ventana limpias, redimensionar desde las esquinas, ampliar a pantalla completa sin hueco, minimizar animado sin 3D y «Como en un MacBook» con resolución Retina real y escala de macOS. |
| `0.9.27-beta` | prerelease (ISO y VDI) | Animaciones con los muelles de Apple y tiempos de macOS (2,1× más suaves), Hyprland con muelles, picom con animaciones en bspwm, fondo «Dunas» claro por defecto, ⌘ como en macOS, IP en polybar, linux-zen + scx_lavd (x86_64). |
| `0.9.26-beta` | prerelease (ISO y VDI) | Mission Control agrupado por app, Liquid Glass con brillo que sigue al puntero, Spotlight con vista previa, Smart Zoom y HUD en Vista previa, diccionario en Notas, Dock redimensionable, emojis en color, pilas en el escritorio, Ayuda con búsqueda, inicio de sesión más fluido y microanimaciones de macOS. |
| `0.9.25-beta` | prerelease (ISO y VDI) | **VirtualBox en Mac (ARM64) arreglado**: sin vmwgfx (dejaba la pantalla negra) y con pantalla de respaldo bc-efidrm sobre el framebuffer de la UEFI; probado con la VDI publicada (login y escritorio). Reloj, iconos vivos, tipografía como macOS (Inter Display y espaciado según el tamaño), cifras de ancho fijo, carpetas vigiladas con inotify, volumen por eventos, miniaturas de fondos al instante, bienvenida en 800 × 600 y muchos detalles visuales. |
| `0.9.24-beta` | prerelease (ISO y VDI) | Igual que la 0.9.25 salvo la pantalla de respaldo de VirtualBox ARM (no se compiló por un límite de descargas de GitHub): usar la 0.9.25. |
| `0.9.23-beta` | prerelease (ISO y VDI) | Genio en la GPU, Hyprland fluido en gráficas integradas, animaciones casi instantáneas, ventanas pegadas al ratón, iconos y búsquedas sin esperas de disco, capturas como macOS (⌘⇧3/4/5 y grabación), GRUB personalizado, energía (apagar pantalla y reposo), actualización automática diaria, barra lateral flotante, batería y Ethernet nuevos, atajos iguales en todos los entornos y muchos arreglos (foco, iconos de apps externas, Wi-Fi, controladores, servicios). |
| `0.9.22-beta` | prerelease (solo ISO) | Más fluido con NVIDIA nouveau (nivel Eficiente; como mucho Equilibrado), panel con un solo contexto de dibujo en GPU lentas (menos hilos y memoria), Ajustes ▸ Aspecto sin solapes (color de resaltado con muestras, miniatura «Automático» entera). |
| `0.9.21-beta` | prerelease (solo ISO) | Spotlight y todos los paneles emergentes abren al instante (cada uno se crea al abrirse: 3 ms en vez de 12–19 ms), −10 % de memoria y −14–20 % de CPU al arrancar, Dock sin fotogramas perdidos, Spotlight más fluido al escribir. |
| `0.9.20-beta` | prerelease (solo ISO) | **BC Rendering Engine**: calidad gráfica automática para todo el sistema (BC Core detecta GPU, VM, batería y temperatura y elige Ultra/Alto/Equilibrado/Eficiente/Mínimo), baja sola si se pierden fotogramas, Ajustes ▸ Pantallas ▸ Calidad gráfica, efectos de Hyprland/swayfx según el nivel, desenfoque guardado en disco y fondo decodificado a tamaño de pantalla. |
| `0.9.19-beta` | prerelease (solo ISO) | Genio más ligero (capa del tamaño justo), Forzar salida (Ctrl+Alt+Esc), pista de la contraseña en el login, buscar en Notas con resaltado amarillo, controles más fieles (marcas, brillo, selección), selector de emoji, pestañas con «+» en Archivos, barra de franjas en la Tienda, bspwm arreglado (Alacritty, menús de Wi-Fi, sonido, Bluetooth, batería y calendario en la barra; Wi-Fi con nombre, volumen siempre visible y con nivel exacto, calendario con meses; misma resolución que BC OS), controladores al instalar, elegir motor gráfico, iconos nuevos (alias, candado, discos, Bluetooth, carpeta de usuario, Instantáneas), cristal como macOS (muy difuminado, tinte oscuro, filo fino, en tiempo real con Hyprland; cristal ajustable, color de resaltado y estilo de widgets en Ajustes ▸ Aspecto).; al actualizar se aplica todo y pide reiniciar.; de serie modo oscuro y fondo Dunas de noche.; selector de usuarios del login sin solaparse. |
| `0.9.18-beta` | prerelease (solo ISO) | Sin microcortes en VirtualBox (cortes cada 2 s, cristal que se recalculaba con cualquier ajuste, sin lente ni genio sin GPU), Terminal que maximiza, más fluido en máquinas virtuales (sway ligero, genio 4× más barato), firmware de gráficas en PCs reales, cristal con tinte del fondo, fondos de día y noche, claro/oscuro con fundido, globos y progreso en el Dock, punto de micrófono/cámara, Reducir transparencia y Aumentar contraste, Mission Control crea escritorios. |
| `0.9.17-beta` | prerelease | Liquid Glass nuevo (liquid-glass-react), esquinas siempre, Dock reordenable, miniaturas de minimizadas, fish con colores, Tienda que instala, NVIDIA/nouveau con sway, resolución nativa con Hyprland, yay, zoom, menús del escritorio, nube «poof», miniatura de captura, barras de desplazamiento y rebote como macOS, Firefox con amarillo y verde en sway, Hyprland con varias pantallas. |
| `0.9.14-beta` | prerelease | Login como macOS (fondo desenfocado, apagar abajo) con la resolución del usuario, esquinas suavizadas en todo el cristal, genio sin escalones. |
| `0.9.13-beta` | prerelease | Genio de minimizar sin escalones (franjas de 3 px) y ventanas que se «levantan» al moverlas. |
| `0.9.12-beta` | prerelease | Minimizar y cerrar sin parpadeo, cristal en segundo plano (más fluido), esquinas al mover ventanas, tamaño de la interfaz (auto por ppp o elegido), barras adaptables. |
| `0.9.11-beta` | prerelease | Resoluciones de MacBook (13″, 14″, 15″, 16″), frecuencia (Hz) elegible, «Aplicaciones» ajustada a pantallas pequeñas, htop. |
| `0.9.10-beta` | prerelease | Pantalla completa en VM que se adapta sola, resalte de la barra de menús en modo claro, fondo «Nieve» corregido. |
| `0.9.9-beta` | prerelease | Arranque animado, 10 fondos «Bosques», semáforo y esquinas en todas las apps (Firefox incluido), **Hyprland con cualquier GPU**, genio en dos fases, resolución recordada, aviso de actualizaciones que actualiza al pulsar, Ajustes rehechos, login solo BC OS y Dotfiles. |
| `0.9.8-beta` | prerelease | Multimonitor (barra y Dock por pantalla), foco al hacer clic, cristal fluido al mover ventanas, arranque «cargar en RAM». |
| `0.9.4` – `0.9.7-beta` | prerelease | Fluidez en VM, modo claro en todo, Terminal de BC, ISO con **BIOS**, actualizaciones **firmadas** con GPG. |
| `0.9.3-beta` | prerelease | **Instalador gráfico tipo macOS**, animaciones de avisos y ventanas, esquinas redondeadas en todas las ventanas (también sin 3D), iconos tipo macOS en todo el sistema, Ajustes como macOS 27, botón verde, 20 fondos 4K, Terminal como macOS y muchos arreglos de esquinas y detalles. |
| `0.9.0-beta` | prerelease | **Hyprland** por defecto con 3D (animaciones fluidas tipo macOS, desenfoque real), sway por software si no; arreglo del bucle de login en VirtualBox; Alacritty con marco. |
| `0.8.0-beta` | prerelease | **x86_64** + ISO live, primer arranque VM/equipo físico, repositorio `[bc]`, instantáneas, Tienda sin contraseña, Ghostty, box64, instalador con GRUB/Secure Boot, Control Center editable, Recientes, 10 fondos, animaciones. |
| `0.7.0-beta` | prerelease | Apps nuevas (Monitor, Tienda, Calculadora, Notas, Vista previa, Calendario, Recordatorios, Música), vibrancy, widgets editables, animaciones de cerrar/minimizar. |
| `0.6.0-beta` | prerelease | Escritorio **Golden Gate** por defecto; «BC clásico» en el login. Arranca en QEMU con login y escritorio correctos. |

Detalle de cada versión en [`build/RELEASE-NOTES.md`](build/RELEASE-NOTES.md) y en las [notas de cada release](https://github.com/borjacandeel/BC-OS/releases). Capturas de versiones anteriores (BC clásico, login antiguo, Tienda, arranque) en [`docs/screenshots/`](docs/screenshots/).

## Actualizaciones: repositorio propio `[bc]`

BC OS se actualiza desde su propio repositorio pacman, publicado en GitHub Releases
([`repo-aarch64`](https://github.com/borjacandeel/BC-OS/releases/tag/repo-aarch64) y [`repo-x86_64`](https://github.com/borjacandeel/BC-OS/releases/tag/repo-x86_64)) por `.github/workflows/repo.yml` en cada cambio:
`bc-shell`, `bc-core`, `bc-escritorio`, `bc-fondos` y el metapaquete `bc-os`. En el sistema: **Tienda ▸ Actualizaciones** o
`sudo bc-actualizar`. Detalles en [`build/repo/LEEME.md`](build/repo/LEEME.md). Necesita 1,5 GB libres: si faltan, libera lo que puede y, si no llega, avisa. En una máquina virtual basta con ampliar su disco: BC OS usa solo el espacio nuevo al arrancar.

## Descargas: ARM64 y x86_64, disco o ISO live

Cada versión trae, para **ARM64** (Mac Apple Silicon, Raspberry Pi…) y **x86_64** (PC; Arch Linux normal):
`BC-OS-<versión>-<arq>.iso` (live UEFI y BIOS, con el instalador) y `BC-OS-<versión>-<arq>.vdi.zip` (disco de VirtualBox ya instalado; no lo llevan de la 0.9.17 a la 0.9.22 ni la 0.9.33).
En VirtualBox hay que **activar EFI**. Instalar: `sudo bc-install` (opciones `--bootloader grub` y `--secure-boot`).

## Sistema

- **Instantáneas**: antes de cada instalación o actualización se guarda el estado de los paquetes y `/etc`;
  `bc-restaurar` (o Ajustes ▸ General) vuelve atrás.
- **Tienda sin contraseña** para administradores con sesión activa (polkit, ayudante restringido `bc-paquetes`).
- **Bloqueo a prueba de fallos**: si el panel se cae con la pantalla bloqueada, swaylock la protege al instante.
- **Programas x86_64 en ARM** con box64 (se abren solos). **`bc-rendimiento`**: informe de arranque, memoria y CPU.

## BC Rendering Engine: calidad gráfica adaptable

*Adaptive. Native. Efficient.* BC Core (`bc-hardware-service`) detecta:

- la CPU y sus extensiones SIMD;
- la memoria;
- la GPU y su controlador, y si hay nodo de render;
- si es una máquina virtual;
- la batería, la temperatura y el perfil de energía.

Con eso elige **un nivel para todo el sistema**: **Ultra**, **Alto**, **Equilibrado**, **Eficiente** o **Mínimo**. El panel, las apps, el login y el compositor lo aplican:

- lente y aberración del cristal;
- radio del desenfoque;
- sombras;
- duración de las animaciones;
- genio;
- desenfoque y animaciones de Hyprland/swayfx.

Cuándo cambia de nivel:

- Baja un nivel con batería baja o calor, y también si se pierden fotogramas de forma continuada.
- Vuelve al nivel anterior cuando todo se normaliza, sin oscilar.
- Sin aceleración 3D nunca pasa de «Eficiente».

Se elige en **Ajustes ▸ Pantallas ▸ Calidad gráfica** («Automática» o un nivel fijo), o con `BC_RENDER_TIER` / `BC_RENDER_BACKEND`. Detalles: [`docs/rendering-engine/ARCHITECTURE.md`](docs/rendering-engine/ARCHITECTURE.md) y medidas en [`BENCHMARKS.md`](docs/rendering-engine/BENCHMARKS.md).

<p align="center"><img src="docs/escritorio/capturas/calidad-grafica.png" width="520" alt="Ajustes ▸ Pantallas ▸ Calidad gráfica"></p>

## Animaciones fluidas: Hyprland

Con GPU real (Intel, AMD o NVIDIA con su controlador; con nouveau, sway con esquinas por GPU; en VM, solo si se pide: **UTM** con
`virtio-gpu-gl-pci` o QEMU con virgl) BC OS arranca **Hyprland** con animaciones tipo macOS: apertura con muelle, cierre
que encoge y desvanece, Spaces que se deslizan, menús con zoom, esquinas continuas, sombras y **desenfoque real**
detrás del vidrio. Gestos de 3 dedos que siguen al dedo. Sin 3D (p. ej. VirtualBox en Mac ARM) entra **sway** por
software automáticamente; si Hyprland fallara, también. Configuración: `/etc/bc/hypr/hyprland.lua` (personalizable en
`~/.config/bc/hypr-user.lua`); forzar uno u otro: `~/.config/bc/compositor` (`hyprland` o `sway`).

## Fluidez: animaciones como macOS (antes y ahora)

Las animaciones de BC Shell usaban curvas cúbicas (OutCubic/OutBack): arrancan a velocidad máxima y el primer
fotograma ya recorre un 20–35 % del camino; eso se ve como un «golpe seco». Ahora usan los **muelles de Apple**
(WWDC23 «Animate with springs»: duración perceptual + rebote; `.smooth` = rebote 0, `.snappy` = 0,15), calculados
como curva física exacta en C++ (`Render.springSmooth/Snappy/Bouncy`), con duraciones de macOS. Hyprland usa los mismos
muelles en ventanas, fundidos, capas y escritorios; picom (bspwm) anima abrir, cerrar y mover con vsync.

<img src="docs/screenshots/mejora-animaciones.png" alt="Antes y ahora: suavidad de las animaciones" width="100%">

| Animación | Antes | Ahora | Salto inicial (antes → ahora) | Mayor salto por fotograma | Mejora |
|---|---|---|---|---|---|
| Mission Control | OutCubic 250 ms | muelle .smooth 450 ms | 18,7 % → 2,4 % | 18,7 % → 8,7 % | **2,2×** |
| Launchpad | OutCubic 220 ms | muelle .smooth 400 ms | 19,9 % → 2,9 % | 19,9 % → 9,7 % | **2,1×** |
| Spotlight | OutCubic 150 ms | muelle .smooth 280 ms | 29,8 % → 5,4 % | 29,8 % → 13,7 % | **2,2×** |
| Centro de control | OutCubic 180 ms | muelle .smooth 340 ms | 24,9 % → 3,7 % | 24,9 % → 11,1 % | **2,2×** |
| Popover / menú contextual | OutBack 160 ms | muelle .snappy 300 ms | 34,4 % → 5,0 % | 34,4 % → 13,9 % | **2,5×** |
| Hoja (sheet) | OutCubic 220 ms | muelle .smooth 400 ms | 19,9 % → 2,9 % | 19,9 % → 9,7 % | **2,1×** |
| Abrir ventana | OutCubic 180 ms | muelle .smooth 320 ms | 24,9 % → 4,1 % | 24,9 % → 11,6 % | **2,1×** |
| Notificación | OutCubic 300 ms | muelle .smooth 500 ms | 15,8 % → 1,9 % | 15,8 % → 7,8 % | **2,0×** |
| Cambiar de escritorio | OutCubic 300 ms | muelle .smooth 480 ms | 15,8 % → 2,1 % | 15,8 % → 8,1 % | **2,0×** |
| **Media** | | | **5–8× menor** | | **2,1×** |

Comparación con los tiempos de macOS (fuentes públicas):

| Animación | macOS | BC OS |
|---|---|---|
| Curva | muelles (SwiftUI `.smooth` por defecto, 0,5 s; `.spring` respuesta 0,55) | los mismos muelles, calculados exactos |
| Mission Control (`expose-animation-duration`) | 0,2–0,5 s | 0,45 s |
| Minimizar con genio / restaurar | ≈ 0,55 s / ≈ 0,48 s | 0,60 s / 0,52 s |
| Retardo al mostrar el Dock oculto (`autohide-delay`) | 0,5 s | 0,5 s |

60 Hz; se reproduce con `python3 tools/bench/curvas.py`. Banco de fotogramas reales del shell:
`BC_PERF=tools/bench/fluidez.guion bc-shell` + `tools/bench/fluidez.py` (latencia, huecos y coste por fotograma).

### Abrir cada app

Cada app carga solo lo que enseña; lo demás (hojas, fichas, editores, páginas de Ajustes) llega al usarlo. Hasta el primer fotograma, con dos
núcleos, sin gráfica 3D y sin la precarga del panel (mediana de cinco aperturas):

| App | 0.9.33-beta | Ahora | Cambio | Memoria propia |
|---|---|---|---|---|
| Archivos | 127 ms | 101 ms | **−21 %** | 27 → 28 MB |
| Ajustes | 120 ms | 89 ms | **−26 %** | 27 → 27 MB |
| Tienda | 103 ms | 83 ms | **−20 %** | 25 → 25 MB |
| Notas | 107 ms | 85 ms | **−21 %** | 25 → 27 MB |
| Música | 96 ms | 74 ms | **−23 %** | 26 → 26 MB |
| Calculadora | 81 ms | 54 ms | **−33 %** | 12 → 14 MB |
| Reloj | 104 ms | 84 ms | **−19 %** | 18 → 21 MB |
| Calendario | 131 ms | 110 ms | **−16 %** | 29 → 28 MB |
| Recordatorios | 89 ms | 85 ms | **−5 %** | 18 → 25 MB |
| Monitor de Actividad | 102 ms | 90 ms | **−12 %** | 16 → 22 MB |
| Vista previa | 99 ms | 70 ms | **−30 %** | 22 → 22 MB |
| Escritorio completo | 359 ms | 276 ms | **−23 %** | 93 → 94 MB |

La memoria sube un 6 % en conjunto: es lo que ocupan las funciones nuevas. Los desplazamientos, los cambios de vista y el cambio de tamaño siguen a 60 fps.

### Nada de golpe

Un mismo recorrido por todo el sistema (50 guiones: ratón, teclado y menús en cada app y en el panel) dibujado a paso fijo, fotograma a
fotograma, busca lo que cambia en uno solo (`tools/bench/golpes.py`). Cuenta los cambios secos y su fuerza (cuánto cambia la pantalla de golpe):

| Dónde | Antes | Ahora |
|---|---|---|
| Archivos | 30 | 3 |
| Calendario | 24 | 0 |
| Notas y Recordatorios | 24 | 0 |
| Fotos y Vista previa | 17 | 0 |
| Correo y Contactos | 14 | 0 |
| Música, Reloj, Calculadora y Contraseñas | 19 | 0 |
| Monitor de Actividad | 20 | 4 (la gráfica, con datos nuevos) |
| Aplicaciones (Launchpad) | 31 | 1 |
| Spotlight | 9 | 7 (el cursor y tonos del vidrio) |
| Centro de control, bloqueo, avisos y escritorio | 26 | 4 |
| **Total** | **214** | **19** |
| **Fuerza total** | 671 090 | 7 422 (**−99 %**) |

Lo que queda no se distingue a simple vista. No se cuenta el indicador de espera, que gira a pasos como en macOS.

### Apps a 60 fps

Peor parón de cada acción en una sesión real a 1920×1080, sin tarjeta gráfica y **con un cuarto de la potencia** de un núcleo doble
(se mide con `tools/bench/apps60.py`, que además busca imágenes que no salgan con los píxeles exactos de la pantalla):

| Qué | Antes | Ahora |
|---|---|---|
| Calendario ▸ Año | 125 ms | 18 ms (63 fps) |
| Calendario ▸ Mes | 113 ms | 23 ms |
| Abrir Aplicaciones | 118 ms | 16 ms (60 fps) |
| Escribir en Spotlight | 139 ms | 45–84 ms |
| Desplazar una carpeta de fotos | 54,6 fps | 58 fps |
| Abrir Mission Control | 54 fps | 57 fps |

Falta medirlo en la GT 710.

### Rendimiento 0.9.30

Coste de dibujar cada fotograma, 0.9.28 → 0.9.30 (mediana de 3 pasadas alternas en la misma máquina, por software, 1920×1080, 60 apps):

| Qué | 0.9.28 | 0.9.30 | Cambio |
|---|---|---|---|
| **Media de todo** | 2,83 ms | 1,11 ms | **−61 %** |
| Fotogramas lentos (p95) | 8,76 ms | 2,70 ms | **−69 %** |
| Aplicaciones | 7,55 ms | 2,35 ms | −69 % |
| Mission Control | 4,41 ms | 1,74 ms | −60 % |
| Centro de control | 1,18 ms | 0,68 ms | −43 % |
| Centro de notificaciones | 1,22 ms | 0,75 ms | −38 % |
| Spotlight | 0,53 ms | 0,46 ms | −14 % |
| Memoria del escritorio | 160 MB | 171 MB | +7 % (peor) |
| CPU al arrancar (5 s) | 495 ms | 590 ms | +19 % (peor) |

Núcleo tipo CachyOS: x86_64 con **linux-zen** y el planificador **scx_lavd** (`bc-planificador.service`, vuelve solo a
EEVDF si falla), Hyprland con prioridad de tiempo real (CAP_SYS_NICE), zram, sysctl de baja latencia y planificador de
E/S por tipo de disco. En ARM (Arch Linux ARM no tiene zen) se mantiene linux-aarch64 con el mismo ajuste de sysctl.

**Ajustes del sistema al estilo CachyOS** (desde la 0.9.31):
se ha revisado [CachyOS-Settings](https://github.com/CachyOS/CachyOS-Settings) y se ha llevado a BC OS lo que le conviene.

| Ajuste | Qué se nota | ARM64 | x86_64 |
|---|---|---|---|
| `rtkit`: sonido en tiempo real | sin cortes de audio con el equipo cargado | sí | sí |
| País del Wi-Fi según la zona horaria (`iw`) | todos los canales y la potencia permitidos en tu país | sí | sí |
| `zram` de hasta 8 GB y `zswap` apagado | más margen antes de quedarse sin memoria, sin comprimir dos veces | sí (lzo-rle) | sí (zstd) |
| Escrituras antes y en tandas menores; tope de 16 MB en USB y 128 MB en discos lentos | menos tirones al copiar; expulsar un USB no se queda esperando | sí | sí |
| Tope de 10 s por servicio al apagar (antes 90) | apagar y reiniciar sin esperas largas | sí | sí |
| Sonido Intel HDA sin ahorro con corriente | sin chasquidos ni principios cortados | sí | sí |
| `split_lock_mitigate=0` | juegos y programas de Windows sin frenazos | no aplica | sí |
| `scx_lavd` también al actualizar | antes solo se activaba en las imágenes nuevas | no: el núcleo de Arch ARM no trae `sched_ext` | sí |

Comprobado arrancando en QEMU un Arch limpio de cada arquitectura con estos ajustes; **sin medir en equipos reales**. No se ha
copiado lo que quita seguridad (`mitigations=off`), gasta batería (CPU siempre al máximo, sin reposo) o es solo para juegos.
Los valores están en `/usr/lib`; para cambiar uno, crea el mismo archivo en `/etc` y mandará el tuyo.

## Primer arranque: máquina virtual o equipo físico

La bienvenida pregunta dónde se ejecuta BC OS (y lo detecta solo). **Máquina virtual** (VirtualBox, UTM, QEMU):
dibujo por software, ligero, y pregunta la **resolución** (se recuerda en cada inicio). **Equipo físico**: GPU con
Hyprland, esquinas, sombras y desenfoque real detrás de las ventanas.

## Arquitectura

| Pieza | Elección |
|---|---|
| Base | Arch Linux ARM (aarch64), kernel Linux estándar, systemd, pacman |
| Gráficos | Wayland · **Hyprland** con aceleración 3D · **sway de BC** (`build/bc-sway`: semáforo, esquinas, sombras y animaciones en toda ventana) sin ella · swayfx y sway de respaldo |
| Shell | **BC Shell**: Qt 6 / QML; proceso «panel» con superficies `layer-shell` (barra, Dock, widgets, Spotlight, Mission Control…) + apps BC (`bc-shell --app …`) |
| Login | greetd + pantalla propia; sesiones BC OS y Dotfiles (bspwm) |
| Control | D-Bus `org.bcos.Shell` · `bc-ctl` (`spotlight`, `mission`, `switcher`…) · `bc-session` · `bc-appearance` |
| Aspecto | Tokens únicos en `shell/qml/Theme.qml` · Inter · MacTahoe (GTK) · MacOS-Like (iconos) · BC-cursors (punteros propios) |
| Servicios | **BC Core**: Rust + D-Bus (`bc-daemon`, settings, update, security, hardware, performance) |
| Sistema | PipeWire · NetworkManager · zram · nftables · arranque UEFI con systemd-boot |
| Imagen | GPT: ESP FAT32 + ext4, construida en CI ARM64 nativo |

Decisiones y motivos: [`ARCHITECTURE.md`](ARCHITECTURE.md), [`docs/adr/`](docs/adr/) y [`docs/escritorio/ESTADO.md`](docs/escritorio/ESTADO.md).

## Estructura del repositorio

```
assets/             logos BC, fondos y sonidos propios
build/              pipeline de imagen (build-all, mkimage, rootfs, overlay)
core/               BC Core (Rust)
shell/              BC Shell (Qt 6 / QML)
icons/              pack de iconos BC y temas de terceros
docs/               escritorio Golden Gate, diseño, desarrollo, ADRs, capturas
tools/              diagnóstico de host, utilidades
.github/workflows/  CI en runners ARM64 (ci.yml, image.yml)
```

## Construir

```bash
sudo build/build-all.sh 0.6.0-beta      # rootfs + shell + core + configuración (host ARM64 o x86_64 con qemu-user)
```

En GitHub: **Actions → Imagen ARM64 → Run workflow** (opción *publicar* crea un prerelease). Guía completa: [`docs/development/BUILD.md`](docs/development/BUILD.md), pruebas: [`TESTING.md`](docs/development/TESTING.md), ARM64/VirtualBox: [`ARM64.md`](docs/development/ARM64.md). Trabajo vivo: [`PENDIENTE.md`](PENDIENTE.md).

## Créditos y licencias de terceros

BC OS **no copia recursos de Apple** (iconos, fondos, sonidos, fuentes ni código): el fondo «Ondas», los sonidos, los logos y el pack de iconos BC son propios, y lo demás procede de proyectos libres:

- **Liquid Glass**: el método de refracción (mapa de desplazamiento por SDF, aberración cromática R/G/B, saturación y anillo especular) está portado a C++ de [liquid-glass-react](https://github.com/rdev/liquid-glass-react) (rdev, MIT).

| Recurso | Autor | Licencia |
|---|---|---|
| Iconos **MacOS-Like** (tema por defecto, sobre MacTahoe) | Scrimas | GPL-3.0 |
| Punteros **BC-cursors** | BC OS | GPL-3.0 |
| Tema GTK **MacTahoe** (claro/oscuro) | vinceliuice | MIT |
| Fuente **Inter** (interfaz) | Proyecto Inter | OFL-1.1 |
| Fuente **JetBrains Mono** (consola de GRUB) | JetBrains | OFL-1.1 |
| **CaskaydiaCove Nerd Font** (terminal y monoespaciada) | Nerd Fonts | OFL-1.1 |
| Iconos **Qogir** (respaldo) | vinceliuice | GPL-3.0 |
| **sway / wlroots**, **swayfx** | sus autores | MIT |
| Red U²-Netp («Elevar al sujeto» en Vista previa; `shell/assets/modelos/u2netp.bin`, convertida con `tools/modelos/onnx2bcnn.py`) | Xuebin Qin y otros (U²-Net); versión ONNX de BritishWerewolf | Apache-2.0 |
| Tesseract OCR («Texto en vivo»; paquete de Arch, sin modificar) | Proyecto Tesseract | Apache-2.0 |
| Datos del tiempo | [Open-Meteo.com](https://open-meteo.com/) | CC BY 4.0 |

**Quantum Linux** (GPL-3.0-or-later) sirvió como referencia de ideas para funciones de la serie 0.4; no se reutilizan sus recursos. El resto de paquetes del sistema conserva sus licencias, instaladas con él.

## Principios

Español primero · ARM64 y x86_64 · nada de afirmar lo no probado · seguridad intacta · optimizar midiendo · builds reproducibles · sin credenciales en el repo. Normas en [`CONTRIBUTING.md`](CONTRIBUTING.md) y [`SECURITY.md`](SECURITY.md). Reglas para agentes: [`CLAUDE.md`](CLAUDE.md).

---

<p align="center">© Borja Candel · Licencia GPL-3.0-or-later con marca y logos reservados (ver <a href="LICENSE"><code>LICENSE</code></a>)</p>
