# PENDIENTE — BC OS

Leer SIEMPRE antes de cualquier acción. Actualizar SIEMPRE antes de empezar algo y al terminarlo.

## Fallos vistos por el creador en la máquina virtual (2026-12-23) — PRIMERO
- [x] V15. (creador, 2026-12-23; con Hyprland falta verlo en equipo real) El Dock no parece Liquid Glass y los widgets transparentan demasiado: hay cosas que no se leen
- [x] V16. (creador, 2026-12-23; «Abismo», por defecto en todo y para siempre) Diez fondos nuevos de estilo Liquid Glass con el logo BC, cinco oscuros y cinco claros, en alta resolución
- [x] V20. (foto del creador, 2026-12-23, primer arranque en el PC) El inicio de sesión salía en el cuarto izquierdo de la pantalla: `cage` estira la ventana por todas las salidas conectadas. Reproducido con 1024×768 + 1920×1080 y corregido (`Greeter.qml`, `bc-pantalla-login`). El registro del PC lo confirma: dos salidas, HDMI-A-1 y DVI-I-1 (falta saber si en la DVI hay un monitor)
- [x] V21. (misma foto) El cursor tapaba la primera letra de «Introduce la contraseña»; también en la autorización y el Asistente
- [x] V30. (creador, 2026-12-24) Primera parte de «más detalles como macOS, 60 fps siempre y nada pixelado»: banco `tools/bench/apps60.py` que mide todas las apps en sesión real y busca imágenes borrosas; arreglado lo que bajaba de 60 (Calendario, Aplicaciones, Mission Control, cambiar de tamaño) y toda imagen que no salía con los píxeles exactos de la pantalla; Archivos como el Finder (renombrar en su sitio, varios a la vez, ⌘Z, ⇧⌘G, ⇧⌘., carpetas con resorte), Bloq Mayús en las contraseñas y parpadeo del menú al elegir
- [x] V31. (creador, 2026-12-24) «Que se sienta como macOS, premium», segunda parte: Night Shift de verdad (curva de color, horario), volumen por app, avisos que se deslizan para quitarlos, pellizco en Vista previa, menús con teclado y pulsar-arrastrar-soltar, Esc cierra los paneles, fotos ampliadas con la esquina redonda y sombra de ventanas sin rendija
- [x] V36. (creador, 2026-12-24) «Failure writing output to destination» al actualizar en VirtualBox: disco lleno (las imágenes `.vdi` antiguas tienen 6 GB). `bc-actualizar` mira antes el sitio, libera lo que puede y, si no llega, lo dice claro; `bc-ampliar-disco` usa solo el espacio nuevo al ampliar el disco de la máquina virtual (probado en QEMU: 450 MB → 60 GB en caliente); los próximos `.vdi`, de 64 GB que crecen según se usan. Sin confirmar en el VirtualBox del creador.
- [x] V37. (creador, 2026-12-24) Los widgets ya no se apagan al pulsar una ventana: siempre igual de nítidos (0 píxeles de diferencia).
- [x] V35. (creador, 2026-12-24) Entrada al escritorio sin cortes: fuera la pantalla oscura con el logo; el fondo elegido se ve desde el primer instante y la barra, el Dock y los widgets entran deslizándose. El mismo fondo en login y escritorio (se repasa en cada inicio) y, al cambiarlo, fundido en vez de parpadeo. **Sin comprobar en equipo real**: Hyprland y el paso login → escritorio, donde queda un instante en negro (cambia la sesión gráfica)
- [x] V41. (creador, 2026-12-24) «El puntero es demasiado puntiagudo, hazlo como en macOS»: tema de punteros propio, de puntas redondeadas, en el escritorio, el inicio de sesión, las apps de terceros y los equipos ya instalados (llega con `bc-actualizar`). Con la guía de Apple que pasó el creador: guante blanco con tres costuras, barra en I con remates curvos, «puf» al soltar fuera del Dock, cámara y cruz en las capturas, y en Accesibilidad ▸ Puntero el tamaño, los colores y «agitar para localizarlo».
- [~] V42. (creador, 2026-12-24: «mete todo») Lo que macOS tiene y BC OS no, en este orden; cada parte se publica con su antes y después:
  - [x] V42.1 Ajustes ▸ Impresoras, VPN y Cortafuegos (falta probar con una impresora física y una VPN real; el creador vio feo el icono del cortafuegos: rediseñado)
  - [x] V42.2 App Fotos: biblioteca por fechas, álbumes, favoritos y edición básica (falta probar con una foto HEIC real y una cámara por USB; los iconos de las siete apps nuevas, rehechos como los de macOS: «asimílalos más»)
  - [x] V42.3 Copias de seguridad en un disco externo, y recuperar archivos antiguos (falta probar con un disco USB físico)
  - [x] V42.3b Cifrar el disco de copias (LUKS). Comprobado en QEMU (2026-12-26): preparar, copiar, desconectar sin expulsar (avisa), reconectar (se abre solo y copia lo que toque, sin preguntar nada), sin contraseña guardada (candado y aviso), contraseña mala y buena, y copia con el disco cerrado. **Arreglado por el camino:** si lo que faltaba era permiso, decía que la contraseña estaba mal
  - [x] V42.4 Calendario y Recordatorios sincronizados (CalDAV: Google, iCloud, Nextcloud), página «Cuentas de internet» y las dos apps rehechas (falta probar con cuentas reales; para el botón «Entrar con Google» hace falta registrar BC OS en Google Cloud con la cuenta del creador)
  - [x] V42.5 App Contraseñas, con códigos de verificación (falta probar en un equipo real la huella, las claves Wi-Fi y leer el QR de la pantalla)
    - [ ] V42.5b Rellenar contraseñas en Firefox: hace falta una extensión firmada con la cuenta de Mozilla del creador
  - [x] V42.6 App Cámara (falta probar una webcam de verdad)
  - [x] V42.7 Correo y Contactos (creador, 2026-12-24: «cliente de correo a lo macOS también, igualito»). Correo en tres columnas con conversaciones, redactar, adjuntos y varias cuentas; Contactos con listas y cumpleaños, que salen en Calendario (falta probar cuentas reales de iCloud, Gmail y Yahoo; Outlook necesita registrar BC OS en Microsoft)
  - [x] V42.8 Dictado sin internet: Control dos veces o Súper+F5 y se escribe en cualquier app; siete idiomas, puntuación y cifras (falta probarlo con un micrófono real y en Hyprland)
  - [x] V42.9 Tiempo de uso: actividad por semanas y horas, límites por app o categoría, inactividad, siempre permitidas, código e informe semanal; probado en una sesión sway real (falta verlo en Hyprland)
- [x] V50. (creador, 2026-12-26) **Publicar la siguiente versión ESTABLE oficial, no una beta**, cuando todo lo que está en marcha esté cerrado y verificado. «No publiques a medias»: lo que no esté listo se queda aquí, con qué falta y qué haría falta para cerrarlo
  - **Plazo (creador, 2026-12-27 a las 00:12): la 1.0.0 acabada en 5 horas como máximo, antes de las 05:10**
  - [x] V50.1 Cerrar o sacar de la versión lo que siga abierto (V43, V44, V46, V47.2, V48.4–V48.6, V42.3b)
  - [x] V50.2 Versión **1.0.0** («primera estable» en ROADMAP): sin «-beta» en todas partes (sistema, web, README, avisos de actualización, canal de `bc-actualizar`)
  - [x] V50.3 Notas: cambios y correcciones; qué se ha verificado y cómo (pruebas, capturas, VM, cada arquitectura); limitaciones conocidas sin rodeos; cómo actualizar y cómo instalar desde cero
  - [x] V50.6 `publicar.sh` no puede dejar una versión a medias: borrador hasta que están las dos arquitecturas y las sumas publicadas coinciden; sin apellido es estable y «última»; la etiqueta va al commit de las imágenes. Prueba `publicar_version_entera`
  - [x] V50.4 Imágenes ISO y VDI (`image.yml`) en x86_64 y ARM64, instaladas y arrancadas en QEMU
    - [x] V50.4a **La ISO ARM64 de la 1.0.0 no arrancaba** (encontrado al probarla en QEMU, antes de publicar): el núcleo de Arch ARM dejó de leer squashfs con zstd en la 7.4. `build/lib/squash.sh` elige una compresión que lea el núcleo que va dentro (gzip en ARM64), con prueba en CI
    - [x] V50.4b `build/prueba-iso.py`: la construcción arranca cada ISO, la instala en un disco vacío, arranca lo instalado y lo repasa; si algo falla, no se guarda
    - [x] V50.4e **No se podía instalar en ninguna máquina virtual**: el instalador se paraba al final («INITRD_SEGURO: variable sin asignar»). Corregido y con prueba
    - [x] V50.4f En mitad de la instalación se bloqueaba la pantalla (y en portátiles, el reposo). El primer arreglo miraba `/run/archiso`, que en nuestra ISO no llega a la sesión: seguía pasando (visto instalando con la ventana). Ahora mira la línea de arranque: ISO ARM64 de `1648074` 98 minutos sin tocarla y ni se bloquea ni se apaga
    - [x] V50.4q El USB de la ISO, expulsado del escritorio, podía salir como disco donde instalar (mismo motivo). Se reconoce por su nombre; y el resumen dice «Español (España)», no «es»
    - [x] V50.4r Con el equipo muy cargado, el arranque salía gris con tres puntos en vez del logotipo (Plymouth se rendía a los 8 s): espera 30. Reproducido y visto arreglado; la prueba de las ISO comprueba esto y lo del bloqueo
    - [x] V50.4s PC antiguo con BIOS (sin UEFI), en máquina virtual: arranca la ISO, se instala desde la ventana, arranca del disco y entra con «clave-ñ1»
    - [x] V50.4g El nombre completo que se escribe al instalar no llegaba a la cuenta
    - [x] V50.4h Primer arranque en x86_64: systemd activaba networkd y «Wait for Network to be Online» fallaba a los dos minutos (también se corrige en los equipos ya instalados)
    - [x] V50.4i Texto antes del logotipo de arranque: el del núcleo («TDX not supported…») ya no salía, pero sí el de systemd (visto en la 1.0.0 instalada, ya publicada). Faltaba `quiet`: puesto en el instalador y, para los equipos instalados, en `bc-actualizar` (una vez). Visto en QEMU: del menú al logotipo
    - [x] V50.4j El registro de la sesión (`bc-session.log`) salía a la vista en «Inicio» de Archivos: ahora está en `~/.local/state/bc/sesion.log` y el antiguo se borra solo. Comprobado en el x86_64 instalado: carpeta personal limpia, `is-system-running` = running, sin la espera de red.
    - [x] V50.4k Correo sin aceleración 3D: un mensaje con diseño asomaba un instante en la esquina de la ventana (y la selección, fuera de sitio). Raíz de `HtmlView` y `ShadowFrame`, ahora nodo de transformación; prueba `tst_html::enSuSitio` (Qt 6.4 y 6.12.1). Encontrado al revisar el vídeo.
    - [x] V50.4l Un 503 de GitHub al bajar el tema GTK paró la x86_64: el tema va en `build/gtk/` y las descargas se reintentan.
    - [x] V50.4p La prueba de las ISO tecleaba antes de tiempo (y el primer arreglo dejó sin escribir la contraseña): espera a la consola. `BC_GUARDA` conserva el disco para seguir a mano.
    - [x] V50.4n **El inicio de sesión usaba siempre el teclado de Estados Unidos**: con «-», «ñ» o «@» en la contraseña no se podía entrar (encontrado al entrar en la ISO instalada). Usa el de la última persona o el de la instalación; con prueba.
    - [x] V50.4m Instalación cifrada de verdad (solo estaba probada en simulación): instalar, pedir la contraseña al arrancar y entrar. Hecha: instala, arranca y entra; la petición de la contraseña no se veía en la pantalla animada; arreglado y visto en un arranque real (clave mala, avisa; clave con «ñ» y «-», entra).
    - [x] V50.4o Tras un cierre a lo bruto del escritorio quedaban dos vigilantes de inactividad y de pantalla; el nuevo despide al anterior (con prueba).
    - [x] V50.4c **Las dos imágenes salían sin el tema de iconos MacOS-Like** (discos, documentos y carpetas sin icono): su autor reescribió el historial y la descarga fallaba con un simple aviso. El tema va ya dentro del repositorio y una imagen a la que le falte algo ya no se da por buena
    - [x] V50.4d La licencia del instalador decía «Esta es una versión beta»
  - [x] V50.5 Comprobación final: artefactos, sumas, versión y notas publicadas son exactamente lo que se anuncia. Publicada el 27-12-2026 ([v1.0.0](https://github.com/borjacandeel/BC-OS/releases/tag/v1.0.0)), imágenes de `ba45a45` (ejecución 52101322466): estable, «última», etiqueta en ese commit, dos ISO y `SHA256SUMS` con la misma suma que las probadas, notas iguales. Solo ISO, sin VDI
  - [x] V50.8 Una 0.9.33 x86_64 real (la ISO publicada) actualizada con su `bc-actualizar` contra los paquetes publicados: llega a la 1.0.0, 79 s, código 0, base de datos limpia y los cinco programas de serie. Encontrado ahí: con `set -f` puesto, el arranque sin texto, la espera de Plymouth y rehacer el arranque animado no se aplicaban y no avisaba. Corregido, con prueba, y visto en ese mismo sistema
  - [ ] V50.9 Paso de systemd-boot a GRUB en equipos anteriores a la 0.9.23: no llegaba a correr nunca (mismo motivo). Queda a petición (`/etc/bc/pasar-a-grub`); probarlo antes de que se haga solo
  - [x] V50.7 **(creador, 2026-12-27: «sí, se cambian las publicadas»)** ISO nuevas sin el texto técnico al arrancar, y el disco virtual (VDI) de las dos arquitecturas, en la misma 1.0.0
    - [x] `publicar.sh` cambia los archivos de una versión a la vista sin que ningún enlace se quede sin archivo (suben con otro nombre y se cambian al final). Con prueba, también con un corte a mitad
    - [x] `prueba-iso.py` arranca y repasa también el VDI (probada con el de la 0.9.32)
    - [x] Construidas (ejecución 52116836269, código `bb5454a`). Prueba automática: las dos ISO y los dos VDI, 11 de 11. A mano: ISO ARM64 sin cifrar e ISO x86_64 cifrada, instaladas con la ventana (menú → logotipo sin texto, entrar con «clave-ñ1», escritorio, `running`), y los dos VDI hasta el escritorio
    - [x] Publicadas con `publicar.yml` (ejecución 52128744903): los cinco archivos bajados de la versión coinciden con los probados; mirando los enlaces cada 3 s durante el cambio, ninguno falló (155 de 155). Notas, README y web dicen lo mismo. La etiqueta sigue en `ba45a45`
- [x] **V55. (creador, 2026-12-29) Al guardar un archivo en WordCraft, GridCraft, PdfCraft y LightCraft no sale el diálogo del sistema.** Encontrar dónde falla y corregirlo en todo BC OS, para cualquier app
  - [x] V55.1 Causa: el portal sacaba el diálogo entero (barra lateral y carpetas, igual que Archivos), a veces detrás de la app o sin teclado. Ahora, panel pequeño como el de macOS (nombre, etiquetas, ubicación, formato; ⌄ lo abre entero), centrado sobre su ventana, siempre delante y unido a ella
  - [x] V55.2 Las apps GTK 3 (LibreOffice, GIMP, Mousepad) no pasaban por el portal: sacaban su diálogo. `esquinas/dialogos.c` lo cambia por el del sistema, con las opciones de la app dentro (contraseña, compresión, codificación)
  - [x] V55.3 Guardar justo después de actualizar, sin cerrar sesión; «Guardar como…» y «Nuevo» de la barra en las Craft
  - [x] V55.4 De paso: LibreOffice y GIMP sin semáforo, esquinas ni sombra en el sway de BC (pedían el marco con el protocolo de KDE), y la sombra que acababa en una línea
  - [x] V55.5 Probado: WordCraft, LibreOffice, GIMP y Mousepad en sesión real sin 3D y WordCraft en la VDI publicada; `barra_gtk`, `tst_portal`, `abren.sh` (guardar-*) y `prueba.py` lo vigilan. **Sin comprobar:** Hyprland con gráfica real y ARM64
  - [x] V55.7 Visto al probar la actualización en una 1.0.0 recién instalada: si BC OS estaba poniendo sus apps en segundo plano, `bc-actualizar` se rendía («no se pudo bloquear la base de datos»). Turnos comunes, `bc-turno`, para el actualizador, la Tienda, las apps de serie, los controladores y las instantáneas
  - [x] V55.6 Publicado en [bc] (x86_64 y ARM64, sumas comprobadas). Probado de principio a fin con la VDI 1.0.0 recién instalada: `bc-actualizar`, reinicio y guardar en WordCraft y GridCraft; también actualizando con otra instalación en marcha y con un bloqueo abandonado. Web al día
- [ ] V56. Actualizar más deprisa: cada `bc-escritorio` nuevo rehace el initramfs entero (lo más lento de la actualización) solo porque lleva `usr/lib/modprobe.d/bcos-vigilantes.conf`. Pasarlo a `/etc/modprobe.d` y que `bc-actualizar` lo rehaga solo si cambia algo que va dentro (tema de Plymouth, `mkinitcpio.conf.d`, `vmwgfx-arranque`, módulos de ARM64). Probar el arranque en las dos arquitecturas antes de publicar
- [~] V52. (creador, 2026-12-26: «lo de negro no me gusta») Nada de pantalla en negro entre pantallas: el fondo elegido se queda puesto todo el rato y lo demás entra y sale encima
  - [x] V52.1 Login → escritorio y escritorio → login: `bc-telon` sujeta la imagen mientras se releva un compositor por otro; el nuevo empieza con ella y se funde
  - [x] V52.2 Reiniciar y apagar: la barra, el Dock y las ventanas se van y queda el fondo con «Apagando…» hasta que se corta la corriente (sin la pantalla de Plymouth)
  - [x] V52.3 Arranque: del logo al login sin nada en medio. El arranque con el logo sobre negro (GRUB y Plymouth, como un Mac) se deja como lo eligió el creador; cambiarlo por el fondo, solo si lo pide
  - [~] V52.4 Medido imagen a imagen en la máquina virtual (entrar, cerrar sesión, reiniciar, apagar: ni una en negro) y con prueba automática. **Falta el creador:** equipo real con Hyprland y varios monitores
  - [x] V52.5 Al cerrar un menú o un panel, su ventana se ocultaba y volvía a crearse en 4 ms (parpadeo, y a veces el teclado se quedaba en ninguna parte: Esc e Intro no hacían nada en el diálogo de apagar). Pieza común `Linger`, prueba `panel-seguido` y regla en `qml-nuevo.py`
- [~] V53. (creador, 2026-12-26: «arregla estos errores ya, es al hacer update», VM ARM64 con la 0.9.32) La actualización se paraba con «ghostty: … existe en el sistema de archivos» y acababa diciendo «ya estaba al día»
  - [x] V53.1 Causa: las imágenes ARM64 llevan Ghostty suelto (compilado, sin paquete) y `bc-os` lo pedía como paquete. En ARM64 `bc-os` deja de pedirlo, así que pasan también los equipos con el actualizador viejo
  - [x] V53.2 `bc-actualizar` adopta lo que puso la imagen y no es de ningún paquete, no pisa lo que es de otro, y si no puede lo dice y acaba con error. Prueba: `build/repo/prueba-actualizar.sh` (en CI)
  - [~] V53.3 Probado con la imagen 0.9.32 ARM64 real y su actualizador original contra los paquetes ya publicados: «BC OS actualizado.», sin archivos perdidos. Falta que lo confirme el creador en su VM
  - [x] V53.4 Imágenes ARM64 nuevas: Ghostty, desde su paquete de [bc] y no compilado aparte. Hecho; se comprueba con la imagen de la 1.0.0
  - [x] V53.5 VirtualBox en Mac (ARM64) no se reconocía como máquina virtual en cuatro sitios (`systemd-detect-virt` no responde): bajaba el firmware de un equipo real y el disco no crecía al ampliarlo. Una sola comprobación, `/usr/lib/bc/bc-es-vm`, con prueba; las Surface y los servidores de Oracle ya no pasan por VM
  - [x] V53.6 Publicar [bc] no depende de que GitHub o kernel.org sirvan las fuentes de efidrm: valen los módulos ya publicados del mismo kernel
- [x] **V54 (creador, 2026-12-27): cerrar BC OS hoy.** Orden: 1) ISO terminadas y verificadas (instalación real en VM, las dos arquitecturas); 2) 1.0.0 estable publicada y documentada; 3) vídeo a nivel de Apple. No abrir frentes nuevos. Solo puede quedar pendiente lo que únicamente el creador puede probar en su equipo; lo demás, hecho y verificado, o explicado. Si algo bloquea, decirlo claro y pronto. **Cerrado el 27-12-2026**: 1.0.0 con ISO y disco virtual, publicada y comprobada; vídeo en la web. Queda solo lo que se prueba en equipos del creador (V22, V40, V42 «falta probar…», V53.3 y la ISO en un PC real).
- [x] V51. (creador, 2026-12-26) **«Y cuando acabes, regeneras el vídeo que está en la web por uno nuevo ya con todo».** Vídeo de presentación nuevo con lo de la 1.0.0 (misma voz, final «borjacandel.es/bcos»), grabado con la versión que se publica, y puesto en la web en lugar del actual **En la web desde el 27-12-2026**, comprobado: 76 s, 1920 de ancho, con subtítulos.
  - [x] V51.1 (creador, 2026-12-27) Que se vea TODO BC OS y más rápido: todo en animación, montaje de presentación de Apple «de las grandes», muy animado. Referencia: «The new 14” MacBook Pro with M6» (Apple, https://youtu.be/xWfNhWn88Bc): fondo negro, letras gigantes con imagen dentro, planos muy cerca, luz de neón, cortes rápidos al ritmo de la música. Solo ritmo y montaje; sin copiar su música ni sus imágenes. (Desde aquí solo se ven el título y cuatro fotogramas)
  - [x] V51.3 (creador, 2026-12-27) Nivel de presentación de producto de Apple. Hecho: 46 planos en 76 s cortados al compás, 10 apps en acción grabadas a su velocidad exacta, canción propia y la misma voz; revisado entero fotograma a fotograma (sin saltos fuera de compás ni parones, picos de sonido a −1,8 dB). Enviado al creador. Falta ponerlo en la web al publicar la 1.0.0.
  - [x] V51.2 (creador, 2026-12-27) Canción propia, igual de animada y cuadrada con los cortes. El conector de ElevenLabs que hay no hace música: se compone por código, salvo que el creador añada el completo
- [x] V49. (creador, 2026-12-26) **«Y que venga opencode instalado por defecto».** opencode (opencode.ai, MIT) de serie en x86_64 y ARM64, en Aplicaciones y Spotlight, abriéndose en la Terminal de BC. Comprobado en la VM **Hecho (2026-12-26):** se instala sola con internet, sale en Aplicaciones y Spotlight sin reiniciar sesión, se abre y no deja nada en marcha al cerrar; si se quita, no vuelve. De paso: la Terminal ignoraba `-e`. Falta probarlo en un ARM64 de verdad
- [~] V48. (creador, 2026-12-25) **«Que se adapte la barra de arriba a cualquier app, y en todas las apps salga semáforo y bordes redondos en cualquier app que se instale».** Barra de menús con los menús de verdad de cada app (GTK, Qt, Electron…) y, si no publica ninguno, unos que funcionen; semáforo de BC y las cuatro esquinas redondeadas en toda ventana ajena, sea del tipo que sea y se instale cuando se instale. Con prueba, y comprobado en la máquina virtual app por app.
  - [x] V48.1 Sway de BC (`build/bc-sway`): semáforo, cuatro esquinas, sombra y animaciones en toda ventana ajena, con prueba que mira los píxeles. Comprobado con 10 programas (en la VM o con el compositor sin pantalla)
  - [x] V48.2 Barra de menús con los menús de verdad (GTK, Qt, Firefox) y otros que funcionan para el resto; teclado (Esc, flechas, letras, Intro) y ventana activa mientras hay un menú abierto
  - [x] V48.3 (creador, 2026-12-26, foto) «Mousepad se ve súper feo, la barra»: 33 px, semáforo de 14 px centrado, título corto, margen en el texto y claro/oscuro en caliente. Prueba `barra_gtk`
  - [x] V48.4 Apps ajenas en la VM: pantalla completa, cambio de escritorio, menús largos y de tres niveles, mpv, diálogo de abrir, bordes y modo claro. **Arreglado por el camino:** ⌘+letra en apps GTK (escribía la letra), menús de tres niveles que no respondían, filo de dentro que no se agarraba y ventanas que se metían bajo la barra de menús. Pruebas en `prueba.py` y `menu-vivo`
  - [x] V48.6 Botón verde como en macOS: el menú de mosaico sale al dejar el puntero encima (BC, Terminal, GTK y marco del sway de BC) y se va solo; los tres símbolos a la vez en GTK. **Ampliar llega justo hasta el Dock** (pasaba por debajo y tapaba la barra de estado), también en otra pantalla, y las apps de BC ampliadas recuperan su sombra al moverlas o colocarlas. Pruebas: `prueba.py`, `barra_gtk`, `terminal_con_programa`, abren `boton-verde`, `tst_shell`. Visto en la VM con las cuatro clases de ventana
  - [x] V48.7 Diez de las 38 pruebas de `tst_shell` no se ejecutaban (el `moc` de Qt 6.4 se pierde con `\"` en una cadena en bruto): arreglado, pasan, y `se_ejecutan_todas` lo vigila
  - [x] V48.8 Avisos: pulsarlos abre su app, con sus botones; se actualizan y se retiran; el clic ya llega con el Qt de Arch (no hacía nada). Comprobado en la VM
  - [ ] V48.5 Hyprland (equipos con 3D): barra con semáforo y menús de las apps ajenas. Hoy solo esquinas y sombra
- [x] V47. (creador, 2026-12-25) **WordCraft, GridCraft, PDFCraft y LightCraft instaladas y funcionando de serie** (getartcraft.com; Rust, MIT/Apache-2.0, x86_64 y ARM64; nombre y logo solo sin modificar). Paquetes propios en [bc] con versión y suma fijadas, en castellano, en Launchpad/Spotlight, abriendo sus formatos (.docx/.xlsx/.pdf/RAW) y probadas en la máquina virtual
  - [x] V47.1 Paquetes en [bc], instalación sola con internet (`bc-apps-serie`) y formatos asociados; en la VM abren .docx, .xlsx, .csv y .pdf
  - [x] V47.2 En la VM: doble clic en una foto, ⌘S y «Guardar como» con el diálogo de BC. **Arreglado por el camino:** el diálogo salía en la barra como «Bc-chooser» y con icono propio en el Dock; ahora es de la app que lo pide
- [~] V46. (creador, 2026-12-25) **PRIORIDAD ABSOLUTA PARA TODO BC OS, desde ahora:** «que no haya nada de golpe; todo tiene que estar animado». Cada aparición, desaparición, cambio de estado, apertura, cierre, hover, selección, desplazamiento, tamaño, tema claro/oscuro, notificación, menú, ventana, panel, Dock, Launchpad, Spotlight, Mission Control, Archivos y cada app entra y sale con su animación, sin saltos, parpadeos ni cortes. Acabado premium tipo macOS en cada pantalla, en claro y oscuro (sombras, transparencias, bordes, iconos, estados vacíos, textos). **Y ningún fallo:** auditar el sistema entero, corregir de raíz y dejar una prueba por cada fallo. Nada se da por terminado sin pruebas, capturas y máquina virtual, usándolo como lo usaría el creador. Autonomía total: publicar cada bloque verificado y decir qué se ha hecho, qué se ha verificado y qué queda.
  - [x] V46.1 Cerrar V45: comparar antes (24761d4) y después con el mismo recorrido; estados menos vistos (Wi-Fi, bloqueo, apagar, bienvenida, Copias, panel en claro). **Hecho (2026-12-25):** 214 → 19 cambios secos en los mismos 50 recorridos (−99 % de fuerza; los 19, revisados uno a uno, no se ven), 251 recorridos sin avisos, `abren.sh` con el Qt de Arch y 36/36 pruebas. Falta verlo en la máquina virtual (V46.4) y en el equipo real.
    - Encontrado al auditar con el Qt de Arch (6.12), **también en la versión publicada**: Música y la hora mundial del Reloj salían **en blanco**. En ese Qt, si la duración de una animación en marcha pasa a 0, muere sin avisar y deja la página transparente. Arreglado de raíz (ninguna animación de la que dependa algo llega a 0) y con prueba: `abren.sh` detecta páginas en blanco y `build-repo.sh` la pasa con el Qt de Arch antes de publicar.
    - Mismo recorrido (50 guiones), antes y después: de 214 golpes a 19 (−99 % de fuerza). Tabla en el README y en la web.
    - Encontrado al rehacer las capturas y corregido, con prueba: la hora en 24 h en Notas, Fotos, Archivos, Vista rápida, Copias y Correo aunque el sistema fuera en 12 h; textos que se pegaban arriba al cambiar (Monitor); buscar en una nota al abrirla la desplazaba de más.
    - Al cerrar el bloque, pasar al creador la **lista completa de todo lo corregido** (pedido el 2026-12-25).
  - [x] V46.2 Cerrar V44 con lo que dejó el subagente. Hecho (2026-12-26): 126 escenas y las 34 páginas de Ajustes vistas en claro y oscuro a 100 %, y 9 defectos corregidos. A 150 y 200 % y en Correo, Contactos, Fotos, Contraseñas, Cámara y Copias con datos: 5 defectos más. Prueba nueva «MEDIO PUNTO» (ningún borde a medio píxel, 40 sitios corregidos) y regla que impide tapar los nombres de un componente (sacó la vista rápida vacía de Copias y el menú de Ayuda que no crecía)
  - [~] V46.3 Auditoría de fallos: `tools/bench/mono.py`, un «mono» que usa cada app al azar pero repetible (clics, arrastres, rueda, teclas) en una caja aislada, también con el binario de AddressSanitizer. Primera ronda (2026-12-26): 17 apps × 4 semillas, 15.000 acciones; 12 fallos de raíz corregidos, con prueba (3 cierres inesperados). Segunda ronda: panel y las 35 páginas de Ajustes, sin fallos; en apps, 4 más (Correo, Fotos, menús y copias que congelaban la ventana). En curso: copiar, mover, comprimir y vaciar en segundo plano, con progreso, tiempo restante y cancelar
  - [x] V46.4 Máquina virtual (QEMU): recorrido completo con el sistema de verdad, y discos externos en Archivos. Hecho (2026-12-26): inicio de sesión, escritorio, apps y Ajustes en oscuro, USB y disco cifrado, compositor roto a propósito (entra con el de respaldo), Hyprland sin 3D (entra con sway) y cinco arranques sin fallos en el registro
    - Hallado y arreglado (2026-12-26): la sombra de una ventana de BC (32 px; 18 en la Terminal) se tragaba los clics dirigidos a la de detrás. Con prueba `sombraDejaPulsar`
    - Hallado y arreglado (2026-12-26): Correo y Fotos nacían más altas que el sitio libre en 1280×800 y quedaban bajo el Dock; en el Monitor de Actividad todas las apps de BC salían como «bc-shell»; el cursor pisaba la primera letra del texto gris de los campos
    - Los menús de la barra actúan solo sobre la ventana de delante, con dos de Archivos abiertas
    - Montada con la ISO 0.9.33 publicada: `bc-actualizar` de verdad hasta 087b495, sin errores; arranca y pide la contraseña.
    - Hallado y arreglado (grave): sin aceleración, `bc-session` daba por hecho que la gráfica era la de VirtualBox en cualquier equipo (vmwgfx va siempre en el arranque). Con otra gráfica virtual, o en un PC sin controlador, sway no encendía la pantalla, se caía y **se volvía al inicio de sesión una y otra vez**. Ahora mira qué gráfica hay y, si no se enciende ninguna pantalla, prueba de otras dos formas. Prueba: `sesion.sh`.
    - Hallado y arreglado: al cerrar sesión (Hyprland) o si el compositor se caía, el panel se relanzaba sin fin.
  - [x] V46.5 V43 (optimizar) y V42.3b (cifrar el disco de copias)
    - Cifrado integrado en `main` (disco simulado: clave mala, buena, abrir y expulsar). Páginas de Copias revisadas en claro y oscuro: «Abrir…» no hacía nada (giraba para siempre), la tarjeta de borrar no quedaba lista para escribir ni a la vista, y se movía al avisar. Arreglado, con prueba. Falta: LUKS de verdad en QEMU.
    - Moverse con las flechas por una lista (Correo, Recordatorios, Fotos, Contactos, Contraseñas, Aplicaciones, Archivos) la desplaza deslizándose (`Glide.qml`), no de golpe.
    - Hallado y arreglado al probarlo: las unidades de la barra lateral se iban de golpe; abrir una unidad cortaba la carpeta de antes; buscar en todo Inicio sin resultados quedaba en blanco (y en Recientes no buscaba); abrir una carpeta no salía de la búsqueda.
    - [x] Resultados de búsqueda y Recientes de Archivos: seleccionar con un clic y con el teclado, vista rápida con espacio y menú contextual, como el resto de vistas
- [x] V45. (creador, 2026-12-25: «dato importante para todo el SO: no quiero que haya cosas de golpe, todo fluido, animaciones sin golpes, todo natural; mira animación por animación y pruebas varias veces») Detector de golpes (`tools/bench/golpes.py`, reloj a paso fijo): recorre solo todo lo que se puede pulsar en cada app y en el panel, y señala lo que cambia en un solo fotograma. Repetir hasta que no quede ninguno sin explicar.
- [x] V44. (creador, 2026-12-24: «lanza un subagente también que perfile todos los detalles visuales uno a uno, píxel a píxel, y animaciones; no quiero golpes secos, todo fluido») Subagente de pulido en su propia copia del código (rama local `pulido-visual`): ningún cambio de estado sin transición, alineación y bordes al píxel en todas las apps y el panel, en oscuro y claro y a 100, 150 y 200 %.
- [x] V43. (creador, 2026-12-24) «Y optimiza más»: medir arranque, memoria y fotogramas con todo lo nuevo de V41-V42 dentro, y bajar lo que haya subido y lo que se pueda; con tabla de antes y después. → Hecho (2026-12-26): −21 % de media al abrir (12 medidas), memoria +6 %, 60 fps; tabla en README ▸ «Abrir cada app» y método en ESTADO ▸ «Lo que se carga al abrir una app».
- [x] V40. (creador, 2026-12-24) «Que en el Finder salgan las unidades externas conectadas, como en macOS». Ya estaba (V14: Ubicaciones con expulsar, y en el escritorio); vuelto a comprobar con dos unidades simuladas. Ajustado: dentro de una unidad, la barra de ruta empieza en ella («FOTOS › Verano»), no en «BC OS › run › media…». **Falta verlo con un USB real.**
- [x] V39. (creador, 2026-12-24: «hazlo tú todo») Redimensionar a un cuarto de potencia (sway 1.9): Tienda 45 → 75–84 fps (peor fotograma 94 → ~22 ms), Ajustes 54 → 74, Monitor 63, Calendario ~60, Música 53–59; con el sway 1.12 de Arch, 0 fotogramas perdidos en 8 de 9 apps (Monitor, 3; antes 6). Mission Control: cerrar 52 → 57 y abrir 53 → 56; miniaturas de cada ventana entera aunque esté tapada o fuera de la pantalla (sway ≥ 1.11; probado con el sway 1.12 y el grim 1.5 reales). Archivos: ⌘Z deshace lo pegado, lo pegado queda elegido y avisa si falla; al arrastrar junto a un borde la carpeta avanza sola; arrastrar deprisa un archivo ya no desplaza la carpeta. Vista rápida: textos largos al instante. Residuo conocido: parón suelto de ~95 ms en 1 de cada 6 pruebas con sway 1.9.
- [x] V38. (visto al grabar el vídeo, 2026-12-24) Mission Control sin desenfoque (VirtualBox): cada miniatura arrastraba una franja del escritorio, tenía las esquinas cuadradas y, al abrir, las ventanas eran tarjetas negras hasta que llegaba la captura. Ahora sale solo la ventana, redondeada, y el gesto empieza con las miniaturas listas. Lo de las ventanas tapadas, en V39.
- [x] V34. (creador, 2026-12-24) Vídeo de presentación de BC OS (80 s, 2560×1440 a 60 fps) con la interfaz real, voz en castellano y música propia. Publicado en la web a 1080p.
- [x] V33. (creador, 2026-12-24) «Sigue optimizando, que vaya igual de bien que macOS». Hecho, a un cuarto de potencia: redimensionar Calendario 43 → ~57 fps y Tienda 47 → ~54; cristal de las barras laterales con un 87 % menos de trabajo (todas las apps); Vista previa abre textos largos en 0,39 s (0,61) y deja seleccionar y copiar; todas las apps abren en ~0,3 s. Lo que quedaba, en V39.
- [~] V32. (creador, 2026-12-24) Lo que queda de V31. Hecho: Spotlight ya no se para al escribir (de ~120 a ~45 ms) y pone primero lo que se llama como lo escrito. **Falta comprobar en un equipo real**: curva de color del turno de noche (aquí, contra un compositor de prueba), pellizco en el trackpad, y zona opaca en Hyprland y sway ≥ 1.10
- [~] V22. (foto, 2026-12-23) «Windows 10» en GRUB: «no such device». GRUB no ve el disco de Windows (sospecha: arranque rápido de la placa). Hecho: si no lo ve, la entrada arranca `bc-ir-a-windows` y lo abre el firmware (BootNext). Probado en QEMU con el disco visible y sin él; **falta** el PC real
- [~] V23. (foto) Minimizar: miniatura con marco azul (captura con el margen de la sombra) y sin efecto genio en la GT 710 (nivel «Eficiente»). Corregido; **falta** ver la fluidez en el PC real (`bc-diagnostico` ya da los fotogramas de cada genio)
- [x] V24. (foto) Vista rápida: esquinas cuadradas asomando; el contenido y la barra tapaban las redondas
- [x] V25. (foto) Novedades: icono de cámara en «Liquid Glass» y huecos desiguales
- [x] V27. `bc-diagnostico` dejaba ver el número de serie del disco y del monitor (visto en el PC real, 2026-12-23): ocultos
- [x] V26. Web y README al día con la ISO 0.9.33 y capturas nuevas de la Vista rápida y las novedades
- [x] V28. (creador, 2026-12-23, PC real) La animación de minimizar no se parecía a la de macOS: genio rehecho (forma, ritmo, arranque sincronizado, varios monitores, Dock lateral, aterriza en su miniatura; el icono de una app minimizada también la restaura con genio). Probado en sway con OpenGL por software; falta verlo en la GT 710
- [x] V29. (creador, 2026-12-24) El efecto genio nuevo en TODOS los equipos: también sin 3D (máquinas virtuales) y en el nivel «Mínimo». Medido a 1080p sin 3D: 56 fps con 1–2 núcleos, 50 fps con la ventana casi a pantalla completa. Solo se apaga con «Reducir movimiento». Falta verlo en VirtualBox
- [~] V18. (foto del creador, 2026-12-23, instalando la 0.9.32 en la GT 710) Icono del instalador con un cuadro blanco detrás en el Dock. No se reproduce por software ni por OpenGL (Qt 6.4 y 6.12, todos los tamaños); parece de la gráfica. En la 0.9.33 ese icono es otro y se carga ya convertido a imagen. Falta ver si pasa con algún icono en el PC ya instalado
- [x] V19. (misma foto) Filo muy blanco en las ventanas oscuras sobre fondo claro: corregido en la 0.9.33, comprobado con antes/después. También el punto de «Requisitos» del instalador, a la altura de la primera línea
- [x] V1. Ajustes: a veces se quedaba mal al abrir algo. Encontrado y corregido: un menú desplegable abierto se quedaba flotando al cambiar de página o de tamaño; la barra lateral dejaba un hueco donde va la cuenta; una página podía abrirse ya desplazada. Probadas las 24 páginas cambiando muy deprisa. Si vuelve a pasar, hace falta una foto
- [x] V2. Redimensionar ventanas: el puntero desaparecía justo en el borde (al tema le faltaban ew-resize/ns-resize) y la Terminal tapaba medio borde.
- [x] V3. Aviso de actualizaciones: al pulsarlo, abrir la Terminal con la orden de actualizar y que pida la contraseña.
- [x] V4. Máquina virtual: tras reiniciar, la pantalla de bloqueo/inicio no usa la resolución elegida por el usuario (sale otra); tiene que ser la misma
- [x] V12. En la VM, al elegir motor Hyprland y «equipo físico», devuelve al inicio de sesión: nunca debe pasar (volver solo a sway y avisar)
- [x] V13. bspwm (Dotfiles): no van los atajos con Comando (⌘/Súper). Ojo: VirtualBox en Mac usa ⌘ izquierdo como «tecla anfitrión» y se la queda
- [x] V10. (creador) TODAS las ventanas con bordes redondeados: hecho en BC, GTK 3 y Qt; con 3D, en todas. [descartado] Las X11 en sway sin 3D: sway no sabe recortarlas
- [x] V11. Menú de arranque (GRUB): estilo más profesional; sale en un recuadro de 800×600 con ondas azules en medio de una pantalla de 1920×1080 → a pantalla completa y sobrio
- [x] V14. Los USB no salen en Archivos al conectarlos ni en el escritorio: como en macOS (Ubicaciones con expulsar, unidad en el escritorio, desaparece al quitarlo)
- [x] V5. Textos cortados en Ajustes, Spotlight y en todo el sistema: que no salga nada cortado (repaso con detector automático, castellano e inglés, varios anchos)
- [x] V6. (medido por software en sway; con GPU falta equipo real) Mínimo 60 fps estables; si el monitor da más Hz, a los suyos. Medir antes y después (escritorio, abrir/mover ventanas, Dock, Spotlight), por software y con GPU
- [x] V17. (creador, 2026-12-23) Al pulsar en Ethernet o Wi-Fi, que salga la IP.
- [~] V7. (hecho; falta comprobar en VirtualBox de verdad y ajuste de ventana en Mac, que no carga vmwgfx) Guest Additions de VirtualBox funcionando en ARM64 y x86_64 (portapapeles, tamaño de la ventana, carpetas compartidas)
- [x] V8. Vista rápida como en macOS: un clic selecciona, espacio abre la previsualización (crece desde el icono y vuelve a él, flechas para cambiar de archivo, espacio/Esc cierra). En Archivos y en el escritorio. Mirar en internet cómo es
- [x] V9. Captura del creador en VirtualBox (sway, llvmpipe, «No 3D enabled»): Mousepad con esquinas rectas y sin 2 bibliotecas (gspell, libxfce4kbd); «40,1 MB disponibles» en Recientes (¿disco casi lleno o medida mala?)

## 100 mejoras de rendimiento y estética (creador, 2026-12-23: «todo»)
Orden: primero ★ (1, 2, 5, 11, 19, 41, 51, 52, 54, 72), luego el resto. Antes/después al creador en cada parte. Medir antes y después.

**Rendimiento · Abrir apps**
- [x] M1. Abrirlas desde un proceso ya cargado (hoy cada una arranca el suyo) ★
- [x] M2. Ajustes: crear cada panel al entrar, no todos al abrir ★
- [x] M3. Archivos: cargar solo la vista en uso
- [x] M4. Precargar Archivos y Ajustes en reposo
- [x] M5. Guardar las miniaturas en disco ★
- [x] M6. Reutilizar filas en las listas (hoy solo Aplicaciones)
- [x] M7. Cargar los iconos sin frenar la ventana — primer fotograma de una carpeta con 1 560 elementos: 39 → 27 ms
- [x] M8. Guardar los iconos SVG ya dibujados
- [-] M9. Reducir los recortes al dibujar — medido (2026-12-23): quitando TODOS (13-33 por ventana) el coste por fotograma no cambia (Ajustes 1,6 → 1,6 ms; Calendario 2,6 → 2,5; Archivos 1,9 → 1,9), por software; se quedan
- [x] M10. Sacar el modelo de IA del programa principal — pasa a `/usr/share/bc/modelos`

**Rendimiento · Trabajo de fondo**
- [x] M11. Botones de ventanas externas en sway por eventos, no cada 0,6 s ★
- [x] M12. Posición de ventanas por eventos, no cada 1,5 s
- [x] M13. Estado del sistema por eventos, no cada 5 s
- [x] M14. Wi-Fi por D-Bus, sin nmcli
- [x] M15. Bluetooth por D-Bus, sin bluetoothctl
- [x] M16. Volumen directo con PipeWire, sin wpctl
- [x] M17. Música por señales, no cada 3 s
- [x] M18. Brillo sin lanzar brightnessctl
- [x] M19. Spotlight con índice (hoy recorre las carpetas en cada búsqueda) ★
- [x] M20. Pausar los widgets tapados por ventanas

**Rendimiento · Compilación**
- [x] M21. Activar LTO en el escritorio — programa de 24,6 a 20,3 MB; misma velocidad
- [-] M22. Optimizarlo con perfiles de uso real (PGO) — descartado con medidas: el dibujo ya no depende del código compilado
- [-] M23. Versión para procesadores modernos, conservando la compatible — medido: ninguna mejora; se queda una sola versión
- [-] M24. Medir bc-daemon priorizando velocidad en vez de tamaño — medido (2026-12-23): arrancan en <10 ms en los dos casos; con «velocidad» ocupan un 30 % más en disco (15,3 → 19,9 MB) y un 12 % más de memoria (4,3 → 4,8 MB). Se queda «tamaño»
- [x] M25. Aviso automático en la CI si algo se vuelve más lento — `tools/bench/comparar.py` en la CI: aviso, nunca fallo, frente a la mediana de los 10 últimos commits

**Rendimiento · Gráfica**
- [-] M26. GT 710: medir y probar a subir su frecuencia (necesita el PC) ★ — preparado: `bc-diagnostico` recoge los datos
- [x] M27. GT 710: perfil propio con menos desenfoque
- [x] M28. Elegir compositor con una prueba rápida, no por modelo — `bc-prueba-gpu`; falta verla en la GT 710
- [-] M29. Ajustar los niveles de calidad con datos reales (necesita el PC) — preparado: `bc-diagnostico` recoge los datos
- [x] M30. Frecuencia variable (VRR) donde se pueda — solo a pantalla completa
- [x] M31. Vídeo y juegos a pantalla completa sin composición
- [-] M32. Comprobar el vídeo por hardware en Firefox (necesita el PC) — preparado: `bc-diagnostico` recoge los datos
- [-] M33. Medir a 120 y 144 Hz en el portátil (necesita el portátil) — preparado: `bc-diagnostico` recoge los datos

**Rendimiento · Arranque y apagado**
- [~] M34. Medir el arranque real y quitar lo más lento ★ — `bc-diagnostico` lo mide; falta el informe del PC
- [x] M35. Arranque inicial solo con los módulos del equipo — con imagen completa de respaldo en «modo seguro»; falta verlo en un equipo real
- [x] M36. SSH apagado de serie (se enciende en Ajustes ▸ General ▸ Envío cercano ▸ Acceso remoto)
- [x] M37. Bluetooth solo si hay adaptador (ya era así: comprobado en la unidad de Arch)
- [x] M38. Precargar el escritorio mientras se escribe la contraseña
- [x] M39. Medir y recortar el apagado — tope de 15 a 10 s; `bc-diagnostico` lo mide
- [-] M40. Medir la vuelta del reposo (necesita el PC) — preparado: `bc-diagnostico` recoge los datos

**Rendimiento · Disco y memoria**
- [x] M41. Adelgazar la ISO (2,04 GB → 1,93 GB en la 0.9.33; límite de GitHub 2,15 GB) ★ — quitados 127 MB de paquetes
- [x] M42. Quitar ClamAV de serie (31 MB menos; se instala desde la Tienda)
- [x] M43. bspwm como paquete opcional (metapaquete bc-dotfiles, que se puede quitar)
- [x] M44. Herramientas de compilación opcionales (96 MB menos; yay las instala la primera vez)
- [-] M45. Fondos en AVIF o JPEG XL (42 MB) — medido: ahorraría unos 25 MB (1 % de la ISO) a cambio de otra dependencia, una segunda compresión y de romper las rutas de fondos ya elegidos
- [x] M46. Instalador: copiar con todos los núcleos — copia idéntica comprobada; falta medir en un equipo real
- [~] M47. Medir la memoria tras 8 horas de uso — `bc-diagnostico` da la memoria por programa; falta el informe tras 8 h
- [x] M48. Descargas de actualizaciones en paralelo (6 a la vez)
- [x] M49. Actualizaciones que bajen solo lo cambiado — paquete `bc-fondos` aparte (48 MB) y los paquetes sin cambios se reutilizan con su versión; falta verlo en un equipo
- [x] M50. Limpiar cachés viejas automáticamente (paquetes, semanal; miniaturas y cristal, a diario)

**Estética · Escritorio**
- [x] M51. Widget Baterías: sobra un tercio vacío ★
- [x] M52. Widget Recordatorios: enseña 1 de 3 habiendo sitio ★
- [x] M53. Iconos de batería del widget más grandes
- [x] M54. Nombres de iconos legibles sobre fondos con rayas ★
- [x] M55. Más contraste en la barra de menús
- [x] M56. Dock claro menos gris y más cristal
- [x] M57. Mismo tono en todos los widgets en oscuro
- [x] M58. Elegir el tamaño de cada widget
- [x] M59. Widget de Música
- [x] M60. Widget de Fotos
- [x] M61. Guías al colocar widgets

**Estética · Ventanas**
- [x] M62. Barras laterales claras menos grises
- [x] M63. Que no se adivine el logo del fondo detrás
- [x] M64. Fundido inferior en las listas (hoy se corta la última fila)
- [x] M65. Menos tamaños de letra (unos 20) — de 24 a 18
- [x] M66. Menos radios de esquina (unos 20) — de 23 a 13 en los no circulares
- [x] M67. Pasar las 96 duraciones sueltas al tema común — cinco tiempos en Theme (`tPress`…`tSlower`)
- [x] M68. Pasar los 66 colores sueltos al tema común — colores del sistema en Theme (`blue`, `red`…)
- [x] M69. Agrandar los textos de menos de 10 px
- [x] M70. Dibujos propios en carpetas y listas vacías — `EmptyState.qml` en Archivos, Papelera, Notas, Música, Tienda, Recordatorios, Vista previa, Abrir/Guardar y portapapeles
- [x] M71. Redimensionar con más suavidad — medido: 1,3-2,6 ms por fotograma (caben 16,7) y ningún hueco de más de 41 ms; los «tirones» de 150 ms eran del propio banco (temporizadores de Qt), corregido. Falta verlo con gráfica real

**Estética · Apps**
- [x] M72. Música: álbumes con carátulas grandes ★
- [x] M73. Música: pantalla «Reproduciendo»
- [x] M74. Música: letras de canciones
- [x] M75. Archivos: carpetas que asoman su contenido — también en la vista previa
- [x] M76. Notas: título «Eliminadas recientemente» cortado
- [x] M77. Notas: selección amarilla más suave
- [x] M78. Aplicaciones: no repetir iconos en sugerencias
- [x] M79. Aplicaciones: panel ajustado a su contenido
- [x] M80. Tienda: icono propio (el actual recuerda al de Apple; icon-designer)
- [x] M81. Instalador: icono propio (icon-designer)
- [x] M82. Emoji: última fila cortada
- [x] M83. Calendario: rejilla más ligera
- [x] M84. Reloj: versión clara

**Estética · Paneles**
- [x] M85. Centro de notificaciones: título ilegible sobre rayas
- [x] M86. Centro de control: más contraste en claro
- [x] M87. Spotlight: unir resultados y vista previa
- [x] M88. Botón «Editar controles» más integrado

**Estética · Arranque y sesión**
- [x] M89. Bienvenida: quitar el escritorio fantasma de detrás
- [x] M90. Menú de arranque a la resolución de la pantalla — comprobado en QEMU a 1920×1080 y 800×600
- [x] M91. Logo en el mismo sitio de GRUB al inicio de sesión
- [x] M92. Inicio de sesión con el fondo de escritorio del usuario — nítido, como el bloqueo
- [x] M93. Foto de usuario además de la inicial — Ajustes ▸ Usuarios ▸ Cambiar foto

**Estética · Coherencia y accesibilidad**
- [x] M94. Apps Qt ajenas con el tema de BC — qt6ct con paleta, letra y controles de BC (`/usr/share/bc/qt/bc.qss`), claro y oscuro; falta verlo en un equipo
- [x] M95. Iconos de Flatpak con la misma forma — `src/iconshape.cpp`: placa con la silueta de BC para los iconos que no son del tema
- [x] M96. Iconos tintados — Ajustes ▸ Aspecto ▸ Estilo de los iconos ▸ Tintado
- [x] M97. bspwm: iconos del escritorio más grandes — 64 px a la escala de la pantalla (salían a 48)
- [x] M98. bspwm: menús con la letra del sistema — Inter
- [x] M99. Marco de selección visible al usar el teclado — `KeyFocus.qml`: Tab, Espacio e Intro en los controles compartidos
- [x] M100. Nombres en los botones para lectores de pantalla — nombre, tipo y estado en los controles compartidos; los dibujos sueltos de cada app aún no lo llevan todos

## Reglas de oro
- NO subagentes: trabajar de uno en uno y en secuencia (creador, 21:47). Prevalece sobre cualquier prompt.
- Castellano siempre.
- Skill `0-palabras` siempre.
- Todo se sube siempre a `main` (sin force-push).
- Cada cambio (nuevo o corregido) se refleja SIEMPRE en: README.md, build/RELEASE-NOTES.md (el workflow «Notas de versión» actualiza solo la página del último release) y la web https://borjacandeel.github.io/bcos/ (repo borjacandeel/borjacandeel.github.io, `bcos/index.html`; permiso del creador 2026-11-17).
- Imágenes (image.yml) solo cuando el creador lo pida. 0.9.19-beta publicada (ISO) 2026-11-19. 0.9.20-beta (BC Rendering Engine) publicada 2026-11-19; 0.9.21-beta publicada; 0.9.22-beta (nouveau, panel ligero, Ajustes) en CI.
- Releases (creador 2026-11-17): SOLO ISO (ARM64 y x86_64). build/RELEASE-NOTES.md = SOLO las novedades de esa versión, nada más (al empezar la siguiente, se vacía y se empieza de cero).
- REGLA DE ORO (creador 2026-11-18): si se está generando una imagen y hay que lanzar otra, cancelar la anterior y lanzar la nueva con todo.
- REGLA DE ORO (creador 2026-11-18): CADA cambio se documenta en README.md, build/RELEASE-NOTES.md y la web (bcos/index.html) en el mismo momento. Con capturas NUEVAS de lo nuevo (docs/escritorio/capturas y assets/projects/bcos de la web), sin dejar las viejas.
- REGLA (creador 2026-12-21): al acabar CADA parte, pasarle siempre una foto comparativa antes/después (y mandar cosas según salgan).
- ARM64 únicamente. Base Arch Linux ARM.

## LISTA REAL DE PENDIENTE (consolidada 2026-12-20; creador: «lista completa, sin bugs, todos los detalles pulidos y perfectos»)
**Descartado por el creador (2026-12-22):** lo marcado `[descartado]` (no se puede hacer o no aplica) no se vuelve a proponer ni a listar como pendiente.
Lo de las secciones «En curso» y «Pendiente (orden)» de más abajo (0.2–0.6) está hecho u obsoleto (verificado: antivirus en build-core.sh, clamav en base.txt, bc-restore con icono, splashing con seguro de 4,5 s).
### A. Pruebas que solo puede hacer el creador
- [-] 0.9.28 en VirtualBox ARM: esquinas, redimensionar desde esquinas, minimizar, «Como en un MacBook», ampliar. — **Depende del creador: hace falta su equipo; con la 0.9.31-beta**
- [-] Portátil (Hyprland, Intel HD 620): fluidez a 120/144 Hz, `bc-diagnostico-fps`, Wi-Fi, avisos. — **Depende del creador: hace falta su equipo; con la 0.9.31-beta**
- [-] Sesión real: mosaico con marco en Hyprland, Abrir/Guardar propio en Firefox/GTK, ⌘ en apps de terceros. — **Depende del creador: hace falta su equipo; con la 0.9.31-beta**
- [-] PC con GT 710 (swayfx/nouveau). — **Depende del creador: hace falta su equipo; con la 0.9.31-beta**
### B. Técnico (mío) — creador 2026-12-20: «ahora todo eso pendiente, incluso el D»
- [x] GRUB: el tema propio no funcionaba (creador 2026-12-20). Causa: `loadfont` antes de `terminal_output gfxterm` → «glyphs too large to fit on screen» y menú de texto. Arreglado en bc-grub y mkiso. Además VDI e ISO UEFI (x86_64 y ARM64) arrancan con GRUB + tema (build/lib/grub-efi.sh; systemd-boot de respaldo en la VDI) y bc-actualizar lo pone en VMs ARM64 ya instaladas sin tocar EFI/BOOT. Probado en QEMU con GRUB 2.16 y núcleos de Arch: VDI, CD, USB y BIOS (x86_64) y VDI, CD y USB (ARM64, solo framebuffer UEFI) llegan al núcleo. Falta: verlo en VirtualBox y en el portátil; construcción real en CI.
- [x] Barrido de bugs completo (2026-12-21, 112 escenas claro/oscuro revisadas). Corregido: cristal oscuro sobre fondos claros (Theme.glassAdapt), icono de apagar, avisos (cristal vacío, esquinas dentadas, icono de la app: NotifIcon), falso aviso «BC OS está al día» al entrar, cápsulas de 34 px en todas las barras, ruta de la Papelera, banner de la Tienda y vista previa de Liquid Glass (image://redonda), cursor sobre el texto de ayuda, arquitectura real en Acerca de, CI (cargo fmt y fondos en los tests). Falta: repetir barrido al acabar la referencia. — **Barrido repetido 2026-12-22: 152 escenas claro/oscuro, 0 avisos. Corregido «todo el día» cortado en Calendario**
- [x] **ORDEN DEL CREADOR (2026-12-21): hacer TODO lo pendiente de golpe, documentarlo todo y, al acabar, compilar la versión nueva (0.9.30: el creador pide saltar «a la 9.3» por ser grande; no 0.9.3, que pacman vería como anterior a la 0.9.28) con todo dentro.** Orden: Archivos → Terminal → B (coste por fotograma, coherencia, CLAUDE.md) → C (lo que se pueda) → inglés → README, notas y web con capturas nuevas → barrido completo → imagen. **Hecho: 0.9.30-beta publicada el 2026-12-22 (ISO y VDI, ARM64 y x86_64; sumas SHA256 de las ISO comprobadas tras descargarlas).**
- [x] 2026-12-22 (creador): coger optimizaciones de CachyOS (guía de fernbacher y repositorios oficiales), nativo también en ARM. Detalle en docs/escritorio/ESTADO.md. Falta notarlo en equipo real (creador).
- [x] 2026-12-22: el instalador no metía `vmwgfx` ni su guion en el arranque del equipo instalado (la imagen sí). Corregido y vigilado en la CI. Va en la 0.9.31.
- [x] 2026-12-22 (creador): «si, compila la 0.9.31 con todo». Publicada con ISO y VDI de ARM64 y x86_64 y en [bc]. Comprobado con los archivos publicados: sumas SHA256, contenido de las dos ISO y las dos VDI arrancadas en QEMU (login, entrada y bienvenida). Sin probar en equipo real ni VirtualBox.
- [x] 2026-12-23: `/etc` y `/usr` eran del usuario 1001 en las imágenes; corregido en la imagen (`build/lib/duenos.sh`) y en `bc-actualizar`. Probado con el sistema de la ISO 0.9.32, que además se actualiza a la 0.9.33 sin conflictos.
- [x] 2026-12-23 (creador): compilar la ISO 0.9.33 (ARM64 y x86_64, solo ISO) y publicarla como prerelease; medir su tamaño (M41), probarla en QEMU y actualizar README y web. Hecho: publicada, x86_64 arrancada en QEMU (UEFI) hasta el instalador; ARM64 sin arrancar. Las sumas van en el README (faltó SHA256SUMS en la versión; `publicar.sh` corregido)
- [~] 2026-12-22 (creador): primera instalación física, en un SSD del PC viejo (GT 710), con Windows 10 en OTRO disco. Asegurar: instalador y particiones perfectos, no tocar nada del otro disco, y que GRUB arranque Windows 10/11 (BIOS y UEFI). — **Hecho en la 0.9.32-beta (publicada)**: ISO de x86_64 instalada entera en QEMU en BIOS y UEFI con un disco de Windows simulado (idéntico antes y después), menú y arranque comprobados. **Falta el creador:** instalarla en el PC y abrir su Windows 10 real desde el menú.
- [ ] 2026-12-22 (creador: «así ya desde dentro optimizamos código»): cuando BC OS esté instalado en el PC de la GT 710, medir y optimizar desde ese equipo (arranque, fotogramas con la gráfica real, memoria, apagado). El creador instalará Claude Code en ese PC para hacerlo desde allí; antes de cambiar nada, medir y guardar los valores de partida. Sin tocar el disco de Windows.
- [x] Referencia real del creador (8 capturas de su macOS 27, 2026-12-21; NO subirlas). Medidas en docs/escritorio/REFERENCIA-MACOS27.md. Recrear, en este orden:
  - [x] Barras laterales de borde a borde (todas las apps), línea bajo la barra, colores medidos, controles de barra comunes (ToolBtn, Segmented). Antes/después enviado.
  - [x] Centro de control (64, separación 12, activos en blanco, ⏪ ▶ ⏩, botón de salida de audio).
  - [x] Centro de notificaciones (cabecera arriba, tarjetas de alto variable, pilas, «N notificaciones más», Tiempo y Baterías con aros).
  - [x] Aplicaciones (7 columnas, sugerencias por uso, desplazamiento continuo, lista, teclado; sin desenfoque a pantalla completa: 5,8 → 2,3 ms por fotograma por software).
  - [x] Calendario (barra lateral con calendarios editables, mini mes, Día/Semana/Mes/Año, varios días, duración, festivos de España, búsqueda). Antes/después enviado.
  - [x] Ajustes: ventana 876×625, barra de 275 con teselas oscuras, General con tarjeta y 8 subpáginas (Información, Actualización, Almacenamiento con barra por categorías, Instantáneas, Rendimiento, Fecha, Idioma, Inicio de sesión), Accesibilidad, Barra de menús (Spotlight, fuente de entrada, % de batería), Aspecto, salidas de audio, menús emergentes, buscador de ajustes sueltos, barras de desplazamiento siempre a la vista con ratón. ctest 13/13, 46 escenas sin avisos, probado con puntero.
  - [x] Traducción al inglés completa (2026-12-22): 1.157 textos, fechas, números, calculadora, etiquetas y nombres de las apps. `shell/i18n/actualizar.py` la pone al día y ctest falla si falta algo. En español siguen: el Asistente (solo entiende español) y los avisos de las órdenes `bc-*` de terminal.
  - [x] Escritorio y Dock: rejilla 124×112 con iconos de 60 y nombres de 13 en dos líneas (la segunda recortada por el medio) con sombra; «Ordenar por» (nombre, clase, fecha, tamaño), «Ajustar a la cuadrícula» y «Arreglar»; Dock proporcional que encoge si no cabe; miniatura real con insignia en las ventanas minimizadas también por software; submenús que no se salen de la pantalla. ctest 13/13, 46 escenas de panel sin avisos, probado con puntero y sway simulado.
  - [x] Archivos como el Finder (2026-12-21): barra lateral de 194 con filas de 32, menús de vista / orden y grupos / compartir / acciones, pestañas en cápsula, lista de filas de 20 con columnas que ordenan y se redimensionan, selección múltiple, fechas («hoy, 8:30 p. m.») y tamaños de macOS, franjas de ruta y estado, comprimir y descomprimir, «Obtener información», escribir para elegir. Fallos cazados: los globos de ayuda se comían el clic de sus botones; desplegar una carpeta podía cerrar la app.
  - [x] Terminal (2026-12-22): barra de 32 con semáforo de 14, título «usuario@equipo:carpeta» a la izquierda y tamaño a la derecha, fondo casi negro #10141A, radio 16. Comprobado dibujando la ventana con un terminal simulado (aquí no hay QTermWidget); el real lo compila la CI.
- [x] Coste por fotograma por software (2026-12-22, 1920×1080, 60 apps, misma máquina): media de 2,70 → 0,94 ms en aquel momento; medido de nuevo con la 0.9.30 final frente a la 0.9.28 (3 pasadas): 2,83 → 1,11 ms (2,6 veces menos), memoria +7 % y CPU al arrancar +19 %. Entonces, por paneles: Aplicaciones 8,10 → 2,12; Mission Control 5,44 → 1,54 (fondo, oscurecido y viñeta en una sola imagen).
- [descartado] Ventanas externas: animación al abrir solo con Hyprland; sway no ofrece ninguna forma de animar la apertura de ventanas ajenas. Límite del compositor, no se puede hacer.
- [x] 200. Consistencia absoluta de proporciones, sombras y materiales (auditoría final). — **HECHO 2026-12-22: medidas comunes en Theme (diálogos 24, hojas 16, tarjetas 20, menús 16, widgets 23), botones de diálogo en cápsula, filas de barra lateral de 32 con radio 8 en todas las apps, buscadores en cápsula; el resto de radios son cápsulas o anidados**
- [x] 2026-12-22 (creador): «el dock de arriba no me gusta y wallpaper tampoco» (barra de bspwm) y «reemplaza el wallpaper en todas las capturas por la nueva colección de invierno». Barra nueva de bspwm, colección Winter 2026 dentro de BC OS y todas las capturas de README y web con ella; rehacer también las siete imágenes viejas que quedaban en la web. Imagen en marcha cancelada: se relanza con esto dentro. **Hecho (commit 3b47ca5):** además, texto de la barra y del escritorio legible sobre fondos mezclados, miniaturas de Mission Control y bienvenida con el fondo del usuario, radios correctos en 2× y picom comprobado con 12.5 y 13. Sin probar en equipo real.
- [x] Documentación de la 0.9.30 (2026-12-22): README, notas y web con 50 capturas nuevas y datos inventados (usuario, archivos, eventos). La web se sube cuando la imagen esté publicada.
- [x] Fallos vistos al hacer las capturas (2026-12-22): cifras del temporizador montadas (TabularText), Wi-Fi apagado unos segundos al entrar, accesorios con icono de portátil en Baterías, Calendario y Reloj sin fecha ni hora vivas en avisos, Mission Control, Forzar salida y Organizador visual, Música sin artista (src/audiotags.*, lee MP3/FLAC/OGG/Opus/M4A fuera del hilo de la interfaz; `tst_musica`), buscador de Notas encima de la fecha y botones montados en Monitor, Notas, Calendario, Reloj, Música e Instalador al tamaño mínimo. ctest 17/17.
- [x] Ventana «Novedades» (2026-12-22): sale una vez tras actualizar y desde Ajustes ▸ General ▸ Actualización; `bc-ctl whatsnew`. La versión que ve el sistema viaja en bc-escritorio (`/usr/share/bc/version`, `build/VERSION`) y `bc-actualizar` pone al día os-release (antes se quedaba en la de la imagen instalada).
- [x] Limpiar CLAUDE.md (2026-12-22): fuera estados y versiones viejas; quedan las reglas y dónde está cada cosa.
### C. Animaciones de macOS sin hacer (de 73)
- [x] 20/21 Asistente (2026-12-22): panel propio con icono bc-assistant (Aplicaciones, Spotlight, Súper+Alt+Espacio) y resplandor de colores alrededor de la pantalla. Reglas en español dentro del equipo (sin IA ni voz): recordatorios con aviso, temporizadores, eventos, notas, cuentas, conversiones, tiempo, ajustes, música, archivos, apps y búsqueda web. 78 frases probadas (tst_asistente).
- [x] Corregido de paso: el panel descartaba captura (Súper+Mayús+5), botón de grabación y salvapantallas de bc-ctl.
- [x] 45 accesorios de barra (2026-12-22): pestañas y franja «Buscar en» de Archivos bajan y se recogen con muelle.
- [x] 67 efectos (2026-12-22): confeti al completar el último recordatorio y al felicitar al Asistente (no hay app de Mensajes).
- [x] 63 Envío cercano (2026-12-22): Archivos ▸ Compartir ▸ «Enviar a un equipo cercano…» (ondas, equipos, anillo de progreso) y tarjeta al recibir; Ajustes ▸ General ▸ Envío cercano. Cifrado TLS con huella comprobada, siempre pide permiso, solo red local. Probado entre procesos reales de esta máquina; sin probar con un iPhone o entre dos equipos físicos.
- [x] 2026-12-22 Ventana de autorización (64): agente polkit propio (PolkitAgent, AuthDialog), PAM «polkit-1» con huella y salida a contraseña, Ajustes ▸ Huella y contraseña (Fingerprints, fprintd). Probado con polkitd real (acierto, fallo, cancelar y ayudante por socket) y con un fprintd simulado; falta un lector de verdad.
- [x] 2026-12-22 Vista previa: 65 Texto en vivo, 66 elevación de sujeto, 24 borrador (no generativo) y 43 Recuerdos. ctest 13/13 y probado con puntero.
- [descartado] NO SE PUEDE: 22 Visual Intelligence y 23 escritura con IA (necesitan un modelo grande o un servicio de pago), 28 reacciones en videollamadas (las hace la app de videollamada, que es de terceros) y 29 duplicación del iPhone (protocolo cerrado de Apple).
- [descartado] 40/41/55 navegador: no aplica (Firefox).
### D. Iconos (icon-designer)
- [x] Hecho 2026-12-21 (comparativa enviada; lint 0/0): volumen, brillo, Vista previa, Ajustes, carpetas con relieve, símbolos laterales nítidos y 21 símbolos nuevos. Queda: carpetas especiales del tema MacOS-Like.
- [x] 2026-12-21 (icon-designer; lint 0/0, SPEC §3.9; falta usarlos en QML): símbolos para Centro de control y Ajustes (aspecto, volumen relleno, salida de audio, Escritorio y Dock, duplicar ventana, Organizador Visual, brillo bajo/alto, calendario) y «MAR» en vez de «Tue» en el icono de Calendario.
- [x] 2026-12-21 (icon-designer; lint 0/0, SPEC §3.10; falta usarlos en QML): seis símbolos para Ajustes ▸ General (`preferences-accessibility`, `preferences-locale`, `software-update`, `snapshots`, `login-items`, `about-computer`).
- [x] 2026-12-21 (icon-designer; lint 0/0, SPEC §3.10): `emblem-system`, `network-wireless-signal-excellent-fill` y `battery-level-100-fill` para las teselas de Ajustes.
- [x] 67 volumen 3D · 68 símbolos tipo SF (parcial) · 78 carpetas con relieve (parcial) · 79 brillo metálico · 89 multicolor en barras laterales · 96 Vista previa · 99 Ajustes.

## Pendiente del creador 2026-12-07: «todo lo pendiente, pulido, perfecto y súper optimizado; la versión de VirtualBox no va en ARM, arréglalo; TODOS los detalles visuales»
- [x] VirtualBox ARM64 (2026-12-08): sin vmwgfx en VirtualBox ARM (/usr/lib/bc/vmwgfx-arranque, «bc.vmwgfx=1» lo fuerza) + bc-efidrm sobre el framebuffer UEFI (bc-pantalla-respaldo). 0.9.25-beta publicada (ISO+VDI) y su VDI ARM64 probada en QEMU con SMBIOS de VirtualBox y solo framebuffer UEFI: login, bienvenida y escritorio OK. 0.9.24-beta sin bc-efidrm (429 de GitHub). Falta solo la prueba del creador en VirtualBox real.
- [x] Barrido visual (68 capturas claro/oscuro revisadas) de todas las apps y paneles (claro/oscuro) y arreglar todo lo que se vea mal. Hecho: tipografía Inter con tracking dinámico e Inter Display, cifras tabulares, textos sobre fondos claros, Bienvenida en 800×600.
- [x] Optimización (reposo medido: ~0,05 % de CPU): Reloj con refresco adaptativo (33 ms solo con cronómetro en marcha y visible); escritorio y papelera del Dock por inotify en vez de sondeo cada 4-5 s. Seguir revisando.

- [x] 2026-12-08 tanda «todo lo pendiente»: Launchpad desenfocado, resplandor de Spotlight, Vista rápida desde el icono, Spinner macOS, progreso fluido, deslizar para actualizar (Tienda), Vaciar Papelera en segundo plano con progreso, pila del Dock en abanico, galería, viñeta de Mission Control, menú Ayuda con búsqueda, pilas en el escritorio, velo progresivo de hojas, banner de la Tienda.
- [x] 2026-12-08 (creador: «login pulido, animaciones súper fluidas»): login y bloqueo con entrada escalonada, fondo con acercamiento solo con GPU, salida suave, sacudida amortiguada. README 41–44, notas y web al día.
- [x] 2026-12-08 (creador): vídeo 16:9 (3:01, 1080p60) de todo el SO con voz masculina en castellano (ElevenLabs). Capturas a 60 fps con BC_BURST_JS y ventanas con alfa (BC_SHOT_MATTE); montaje con ffmpeg.
- [x] 2026-12-08 (creador: «estilo demo, un ratón clickando en todo»): vídeo nuevo con puntero guionizado real (BC_BURST_MOUSE: mover, clic, rueda, teclear), voz ElevenLabs y apps compuestas. Arreglado de paso: emojis en color (Noto Color Emoji).
- [x] 2026-12-08 (creador): fondo por defecto CLARO con dunas (hecho: «Dunas» dunas-claro.jpg, generado por tools/wallpapers/dunas_claro.py; linux-zen x86_64 + scx_lavd (bc-planificador) + Hyprland con CAP_SYS_NICE; picom con vsync y animaciones) (más profesional, el actual se ve apagado); núcleo tipo CachyOS (planificador interactivo, sysctl, zram, E/S), igual o más fluido que cualquier Linux actual; bspwm igual de fluido (picom).
- [x] 2026-12-08 (hecho: tiempos comparados con macOS en README (genio 0,55 s, Dock 0,5 s, MC 0,45 s); muelles exactos de Apple en C++ en todas las animaciones, duraciones de macOS, Hyprland con muelles, tabla en README (sección «Fluidez») e imagen docs/screenshots/mejora-animaciones.png: 2,1× de media; falta: verificar en QEMU/VirtualBox con la próxima beta; coste por fotograma por software sin bajar (medida con ruido en 4 núcleos)) (creador: «optimiza al máximo, el doble de fluido; las animaciones van a golpes, no parecen macOS»): banco de fluidez (antes/después), curvas de muelle tipo macOS en todas las animaciones, menos coste por fotograma, tabla en README/web e imagen de mejora al creador. — **coste por fotograma ya bajado 2,9 veces (B); la prueba en VirtualBox está en A**
- [x] 2026-12-08 (creador) ⌘ como macOS en apps (Hyprland send_shortcut, sway/bspwm con bc-cmd; terminales con Ctrl+Mayús), menús con ⌘, IP en la polybar, iconos del escritorio de BC en bspwm (pcmanfm --desktop, bc-bspwm-desktop). Falta probarlo en equipo real (llega en la siguiente beta).
- [x] 2026-12-08 Vídeo demo con puntero real (BC-OS-demo.mp4, 3:55, ElevenLabs) entregado.
- [x] 2026-12-09 0.9.28-beta (ISO+VDI) publicada (release v0.9.28-beta + [bc]) (creador probó 0.9.27 en VirtualBox: «va muchísimo mejor»; pidió esquinas, redimensionar en esquinas, minimizar, resoluciones de MacBook y ampliar). Falta su prueba.
- [x] 2026-12-09 0.9.27-beta (ISO+VDI) PUBLICADA a petición del creador (muelles, Dunas, zen+scx_lavd, ⌘, bspwm); falta su prueba.
- [x] 2026-12-08 0.9.26-beta (ISO+VDI) PUBLICADA a petición del creador; falta su prueba en VirtualBox real (ARM) y en el portátil (Hyprland). — **la prueba del creador está en A**

## Pendiente del creador 2026-12-03: categorías 2 y 3 enteras + Ghostty, «a fondo todo»
- [x] Ghostty: ya compilaba en la imagen (0.9.23); ahora paquete en [bc] (aarch64, reutilizado de la release si es la misma versión; x86_64 de [extra]), bc-os depende de él, Terminal por defecto con Hyprland y elegible en Ajustes. CI de repo.yml OK (2026-12-07): ghostty-1.4.0-1-aarch64 publicado; la release se limpia sola (prune-release.sh, límite de 1000 archivos).
- [x] 2.1 Mosaico: encajar ventanas en los bordes con marco translúcido (Hyprland: atajos de ratón no consumidores avisan al shell de pulsar/soltar; probado con Hyprland simulado y test). Falta probarlo en Hyprland real.
- [x] 2.2 «Mostrar escritorio»: las ventanas salen hacia fuera y vuelven (Hyprland/sway con ventanas flotantes; en mosaico, minimizar).
- [x] 2.3 Carpetas en Aplicaciones (arrastre probado con puntero real en Xvfb).
- [x] 2.4 Archivos que vuelan al Dock o a una carpeta al soltarlos (Archivos: carpetas, barra lateral, ruta, Papelera; escritorio: carpetas y Papelera del Dock). Probado con Xvfb.
- [x] 2.5 Fondos animados en bloqueo y salvapantallas (Ken Burns + brillo; salvapantallas lanzado por bc-idle; ajustes en Fondo de pantalla).
- [x] 2.6 Agitar el ratón para agrandar el puntero (detección en hyprland.lua con hl.timer, setcursor por socket; cursores de 72/96 px generados al construir).
- [x] 2.7 Ajustes: genio o escala al minimizar.
- [x] 3.1 Archivos: lista con carpetas desplegables (▸), panel de vista previa con datos de la foto (EXIF), insignia (+) al copiar arrastrando.
- [x] 3.2 Diálogos propios de Abrir y Guardar: portal FileChooser (bc-shell --portal, xdg-desktop-portal + gtk, bc-portals.conf) + panel ChooserApp.qml. Probado por D-Bus (abrir, guardar, cancelar) y test tst_portal. Falta probar en sesión real (Firefox, GTK).
- [x] 3.3 Controles: Popover.qml (flecha, crece desde la punta), ColorPicker/ColorWell (rueda), FontPicker, Stepper. Usados en Calendario (evento nuevo y detalle), Notas («Aa»), Archivos (etiquetas), Ajustes (acento personalizado).
- [x] 3.4 Iconos (icon-designer): bc-calendar-base/bc-clock-base/bc-clock/bc-restore, LiveIcon.qml con las medidas del LEEME (Dock, Aplicaciones, selector, Spotlight), cursores wait/progress generados (cursor-espera.py, nominal×4/3). Arreglado infoFor con «.desktop» (icono genérico en el Dock).
- [x] 3.5 Pulido general: Theme.track(px) (métrica dinámica de Inter) en títulos y cifras grandes, Theme.displayFor(px) → Inter Display desde 20 px; revisado a 1×, 1,5× y 2× (iconos y texto nítidos, hintslight en gris ya en fonts/local.conf).
- [x] Documentado (2026-12-07): README (capturas 31–38), RELEASE-NOTES y web (Reloj, Abrir/Guardar, popovers, Dock con iconos vivos). Categorías 2, 3 y Ghostty TERMINADAS. Falta solo probar en sesión real (portal en Firefox/GTK, mosaico en Hyprland real).

## Pendiente del creador 2026-11-19 (prueba en equipo físico, 0.9.22-beta, portátil con Hyprland)
- [x] Hyprland muestra dos avisos fijos en pantalla (bienvenida y escritorio): «Hyprland was started without start-hyprland» → arrancar con `start-hyprland` desde bc-session; y «XDG_CURRENT_DESKTOP parece gestionarse externamente; su valor actual es BC» → no exportarla antes de Hyprland (o que la ponga la propia config) / silenciar el aviso.
- [x] Wi-Fi: no deja conectarse; el menú de Wi-Fi falla (bug). Revisar menú de redes de la barra y Centro de control con NetworkManager real (contraseña, WPA, red oculta).
- [x] Barra de menús: batería roja = 14 % (correcto, batería baja); Wi-Fi tachado = sin conexión (era el fallo del Wi-Fi).
- [x] Terminal con Hyprland: doble borde/halo alrededor de la ventana (marco de cristal + sombra/esquinas del compositor) → un solo borde.
- [x] Mismos atajos en los dos entornos (BC OS con Hyprland/sway y Dotfiles bspwm):
  - Súper(⌘)+W → cerrar ventana
  - Súper+Intro → Terminal
  - Súper+B → Firefox
  - Súper+1…9 → ir al escritorio N (y Súper+Mayús+N mover la ventana)
  Actualizar sxhkdrc, hyprland.lua, sway/config, la lista de atajos de Ajustes/README/web.

## Pendiente del creador 2026-11-23 (portátil instalado)
- [x] GRUB personalizado (tema bcos: fondo, logo, Inter, selección de cristal), de serie en el instalador; bc-grub instalar/configurar.
- [x] Energía: apagar pantalla y reposo por inactividad (bc-idle) con ajustes.
- [x] Capturas como macOS: ⌘⇧3 pantalla, ⌘⇧4 zona/ventana, ⌘⇧5 panel con opciones y grabación.
- [x] Auditoría completa de TODO + 60 fps en todo el SO (2026-11-23): barrido en ejecución de las 11 apps y 27 demos sin errores QML; — **completado con el barrido de 152 escenas de 2026-12-22**
      sin capas/shaders permanentes; temporizadores solo con la vista visible y relojes al minuto; recargas sin cambios evitadas
      (escritorio, papelera); cámara fuera del hilo de dibujo; Hyprland: consultas agrupadas (título máx. 2/s, eventos no se pierden);
      caché de iconos (antes ~100 accesos a disco por icono en cada tecla/fila); Spotlight sin find en paralelo; genio en GPU.
      Falta: medir en el portátil (fps reales con GPU).
- [x] Batería de la barra minimalista como macOS (contorno, relleno, rayo dibujado, % al lado).
- [x] Ventana recién abierta = activa (aunque un menú/Spotlight tuviera el teclado al abrirse).
- [x] Avisos de Hyprland arriba a la derecha: misc.disable_watchdog_warning / disable_xdg_env_checks.
- [x] bc-actualizar ya no pide reiniciar si no ha cambiado ningún paquete.
- [x] Controladores en cada equipo: bc-drivers comprueba en cada actualización e instala solo lo que falte (firmware, wireless-regdb, SOF, Bluetooth, Vulkan/VA-API, Broadcom wl).
- [x] Animaciones al ritmo del monitor: bucle de render «threaded» (salvo nouveau); bc-display pone la frecuencia máxima.
- [x] bc-hardware.service caía (226/NAMESPACE): CacheDirectory=bc.
- [-] Verificar en el portátil tras actualizar (fluidez a 120/144 Hz, Wi-Fi, avisos). — **Depende del creador (A)**
- [x] Icono de Ethernet de la barra (`network-wired-symbolic`) rediseñado como «< ··· >» (icon-designer; build y lint OK).

## Pendiente del creador 2026-11-17 (tarde)
- [x] Recordatorios: con más de 2 se salen del widget (limitar filas al alto o «y N más»).
- [x] Ajustes ▸ General: «Buscar actualizaciones» → minimenú con versión actual, novedades y botón Actualizar.
- [x] Escritorio: clic derecho en iconos → Obtener información, Renombrar, Copiar, Pegar (como Finder).
- [x] Arrastrar archivos (escritorio/Archivos) a la Papelera del Dock.
- [x] Menú de la Papelera (Vaciar…): aspecto raro y esquinas poco redondeadas → rehacer menús contextuales.
- [x] Iconos que se ven mal al 200 % → SVG/sourceSize según devicePixelRatio en todos los iconos.
- [x] Animaciones de cerrar y agrandar como macOS.
- [x] Doble clic en la barra de título → ocupar la pantalla; otra vez → tamaño original (ahora va a pantalla completa).
- [x] Log: «for_window [shell=xdg_shell] … doesn't support client side decorations» → excluir bc-* de la regla CSD.
- [x] Dock: arrastrar iconos como macOS, «Quitar del Dock», minimizadas con miniatura; fish con colores; bc-actualizar sin conflictos.

## Tirones en el portátil (Intel HD 620, Hyprland) — 2026-11-23/24
- Medido por el creador: 40 fps con caídas a 20; sin desenfoque igual; sin sombras algo mejor; con debug:damage_blink TODA la pantalla parpadea en reposo; con bc-shell congelado (SIGSTOP) solo parpadea lo que toca → el panel redibuja una capa de pantalla completa.
- [x] Frecuencia mínima de GPU Intel (bc-gpu-freq.service), sombras 14 px, new_render_scheduling=false.
- [x] Panel sin procesos en el hilo de dibujo (Hyprland por socket, SystemStatus y QuickTools en hilos), baterías Bluetooth asíncronas, ajustes/recordatorios sin recargas falsas.
- [x] (2026-11-24) Redibujado en reposo: reproducido en sway ARM con layer-shell — sin filtro TODAS las superficies ~2 fotogramas/s en reposo (expose repetidos del compositor, Qt redibuja entero en cada applyConfigure); con el filtro de RenderEngine, 0. Activado por defecto (BC_EXPOSE_ALL=1 lo quita). Spotlight/Centro de control verificados con capturas. Antes: no se reproduce en Xvfb ni en sway sin pantalla. Pedir al creador `bc-diagnostico-fps`. Candidato: «expose» repetidos de Qt Wayland tras cada configure de Hyprland → filtro en pruebas (BC_EXPOSE_FILTER=1), verificar en banco sway ARM (bcwork/tf3.sh).

- [x] (2026-11-24) Animaciones del panel verificadas fotograma a fotograma, apertura y cierre (BC_FRAMES, BC_BURST_CLOSE=1): Spotlight, Centro de control, Centro de notificaciones (cruzaba media pantalla → arreglado), lanzador, Mission Control, portapapeles (aparecía de golpe → arreglado), capturas ⌘⇧5 (cruzaba la pantalla → arreglado), emoji, forzar salida, galería de widgets.
- [x] (2026-12-02) Web con capturas de la versión actual en todas partes (shoot.sh + compose.py en scratch; 2×, 9:41, carpeta de muestra). Pulido visto en ellas: Mission Control con ventanas en miniatura en cada escritorio, icono de app bajo cada ventana y widgets fundidos; fecha de polybar en castellano; hora fija en widgets/NC/Calendario; próximo evento en widget de fecha y NC; Recordatorios solo pendientes; Notas «Ayer»; icono genérico si falta.
- [x] Iconos (icon-designer, solo si el creador lo pide): bc-calendar.svg pone «Tue 1» fijo (en inglés; macOS muestra el día real); bc-restore (Instantáneas) no tiene icono y sale el genérico.
- [-] Esperando del creador: `bc-diagnostico-fps` y fps de Hyprland (debug:overlay) en el portátil tras `bc-actualizar` + reinicio. — **Depende del creador (A)**

## En curso 2026-11-23 noche (creador): categorías 2 (animaciones) y 3 (detalles visuales), todo a 60 fps mínimo, revisando cada apartado. Por tandas, con fotogramas y capturas antes/ahora.

## Animaciones de macOS a replicar (lista del creador, 73). Estado: [x] hecho · [~] parcial · [ ] falta
### Principales y de navegación
- [x] 1 Genio (minimizar en curva al Dock)
- [x] 2 Efecto escala (minimizar lineal) — existía; hoy el genio es el único efecto (falta elegir en Ajustes)
- [x] 3 Abrir y cerrar ventanas (zoom y desvanecimiento) — BC sí; externas solo con Hyprland — hecho con Hyprland (por defecto con GPU); por software sway no anima ventanas ajenas
- [x] 4 Transición a pantalla completa (Hyprland: la ventana crece con windowsMove y muelle; la barra y el Dock quedan debajo)
- [x] 5 Organizador Visual / Stage Manager (Hyprland; Centro de control ▸ Editar controles ▸ Organizador visual)
- [x] 6 Ajuste en mosaico con marco translúcido al encajar en bordes
- [x] 7 Mostrar escritorio / Exposé (ventanas hacia fuera)
- [x] 8 Liquid Glass interactivo (brillos especulares y refracción dinámica) — lente fija; falta dinámico — brillo especular que sigue al puntero (Glint) en Dock y Centro de control
- [x] 9 Rebote al abrir apps en el Dock
- [x] 10 Rebote de notificación (app que requiere atención) — Dock rebota 3 veces con «urgent» (Hyprland y sway)
- [x] 11 Ampliación del Dock
- [x] 12 Ocultación automática del Dock (aparece tras 180 ms en el borde y se va 350 ms después de salir, como macOS)
- [x] 13 Abrir/cerrar Launchpad (zoom + escritorio desenfocado)
- [x] 14 Paginación en Launchpad (páginas con puntos; rueda/panel táctil de una en una)
- [x] 15 Abrir Centro de Control
- [x] 16 Mission Control (apertura y cierre verificados fotograma a fotograma; falta agrupación por app) — agrupación por app (Ajustes ▸ Escritorio y Dock ▸ Agrupar ventanas por aplicación)
- [x] 17 Exposé de aplicación (Dock ▸ Mostrar todas las ventanas)
- [x] 18 Cambio de escritorios (deslizamiento; fluido solo con Hyprland) — con Hyprland (por defecto con GPU)
- [x] 19 Selector de apps (Alt+Tab)
- [x] 20 Spotlight (expansión + resplandor al abrir) / app Siri → Asistente
- [x] 21 Resplandor perimetral de Siri → Asistente
- [descartado] 22 Visual Intelligence: no se puede (modelo de IA)
- [descartado] 23 Herramientas de escritura con IA: no se puede (modelo de IA)
- [x] 24 Borrador en fotos (Vista previa; rellena con trozos parecidos de la propia foto, NO es IA generativa)
- [x] 25 Fondos animados Golden Gate (bloqueo/login)
- [x] 26 Salvapantallas aéreos
- [x] 27 Notificaciones y widgets deslizándose
- [descartado] 28 Reacciones en videollamadas: no se puede (apps de terceros)
- [descartado] 29 Duplicación del iPhone: no se puede (protocolo cerrado)
- [x] 30 Captura de pantalla → miniatura flotante abajo a la derecha
- [x] 31 Hojas de diálogo (Sheets)
- [x] 32 Vista rápida (zoom de expansión desde el icono)
- [x] 33 Desplazamiento en columnas del Finder (todas las carpetas de la ruta, deslizamiento suave)
- [x] 34 Galería en Archivos (tira que centra la selección, miniatura ampliada con anillo, vista previa con fundido y desplazamiento)
- [x] 35 Vuelo de archivos al Dock o carpetas
- [x] 36 Carpetas en Launchpad
- [x] 37 Pilas del Dock: abanico automático (≤ 9 elementos, Dock abajo) y cuadrícula centrada en su icono
- [x] 38 Nube de humo «poof» al sacar un icono del Dock
- [x] 39 Smart Zoom con doble toque (Vista previa: doble clic acerca donde se pulsa y vuelve a ajustar)
- [descartado] 40 Deslizar historial (navegador): lo hace Firefox
- [descartado] 41 Vista general de pestañas (navegador): lo hace Firefox
- [x] 42 Transición lateral entre paneles de Ajustes
- [x] 43 Recuerdos animados (Vista previa ▸ Recuerdos: por mes, por día y «Tal día como hoy»; pase con acercamiento lento)
### Microtransiciones y efectos de interfaz
- [x] 44 Semáforo (símbolos con fundido al pasar, se oscurece al pulsar; apps BC y ventanas externas)
- [x] 45 Accesorios de barra de título
- [x] 46 Iconos ocultos en la barra de menús (flecha)
- [x] 47 Deslizar para actualizar (listas de la Tienda, con indicador giratorio)
- [x] 48 Rebote elástico al desplazar (rubberbanding)
- [x] 49 HUD de volumen y brillo
- [x] 50 Menús contextuales (aparición/desvanecimiento verificados fotograma a fotograma)
- [x] 51 Popovers con flecha
- [x] 52 Temblor de iconos en Launchpad (mantener pulsado; ✕ en apps Flatpak con confirmación)
- [x] 53 Agitar el ratón para agrandar el cursor
- [x] 54 Cursor de texto con parpadeo suave (TextCursor.qml, color de acento)
- [descartado] 55 Barra de pestañas compacta (navegador): lo hace Firefox
- [x] 56 Interruptores con movimiento
- [x] 57 Barras de progreso y anillos fluidos
- [x] 58 Indicadores giratorios (Spinner de 12 radios: Tienda, inicio de sesión)
- [x] 59 Cursor de espera (beachball propio)
- [x] 60 Sacudida al fallar la contraseña
- [x] 61 Lupa del selector de color (cuentagotas: EyeDropper.qml)
- [x] 62 Lupa/definición (diccionario) — Notas: Ctrl+Súper+D
- [x] 63 AirDrop (ondas y progreso): «Envío cercano», compatible con LocalSend (iPhone, Android, Windows, macOS)
- [x] 64 Ventana tipo Touch ID (agente polkit propio: huella o contraseña; registro de huellas en Ajustes)
- [x] 65 Texto en vivo (Vista previa: seleccionar, copiar, abrir enlaces y buscar; Tesseract en el equipo)
- [x] 66 Elevación de sujeto (Vista previa: red U²-Netp ejecutada con código propio, 0,8 s; copiar o guardar PNG)
- [x] 67 Efectos de mensajes → confeti
- [x] 68 Vaciar Papelera (en segundo plano, ventana de progreso fluida + sonido)
- [x] 69 Microtransiciones de controles (selector segmentado que se desliza, tirador del interruptor que se estira al pulsar, botones que se hunden)
- [x] 70 Texto y selección (brillo amarillo al buscar en Notas con pulso; tiradores solo táctiles)
- [x] 71 Barras de desplazamiento overlay (aparecer, ensanchar, desvanecer)
- [x] 72 Detalles de apps (reloj del Dock con manecillas, calendario con fecha)
- [x] 73 Cursor dinámico (mano, texto, redimensionar en bordes) — mano abierta/cerrada al desplazar imágenes, redimensionar Dock arrastrando el separador, bordes de ventana

## Detalles visuales de macOS (lista del creador, 200). Estado estimado: [x] hecho · [~] parcial · [ ] falta
- [x] 1. Efecto Liquid Glass con refracción de luz en los bordes
- [x] 2. Desenfoque dinámico de fondo (Vibrancy y acrílico)
- [x] 3. Tinte ambiental que absorbe el color del fondo de pantalla
- [x] 4. Brillos especulares dinámicos en los bordes de ventanas — canto superior de las ventanas con brillo central; vidrio con brillo que sigue al puntero
- [x] 5. Sombras paralelas de múltiples capas según profundidad — vidrio con dos capas, ventanas con sombra según actividad, hoja de papel con contacto + difusa
- [x] 6. Sombra más intensa y amplia en la ventana activa frente a las inactivas
- [x] 7. Barra de menús global translúcida y fusionada con el escritorio
- [x] 8. Contraste automático del texto de la barra superior según la luz del fondo
- [x] 9. Modo Oscuro con grises profundos en lugar de negro puro
- [x] 10. Bordes interiores luminosos de 1 píxel (inner glow) en paneles oscuros — ventanas oscuras y vidrio
- [x] 11. Transparencia adaptativa en barras laterales del Finder y paneles
- [x] 12. Efecto cristal esmerilado en el Centro de Control y notificaciones
- [x] 13. Difuminado progresivo detrás de ventanas modales y alertas (SheetScrim: degradado)
- [x] 14. Efecto de vidrio líquido en botones flotantes y cápsulas de acción — Glint en cápsulas del Centro de control y Dock
- [x] 15. Atenuación suave del brillo de la ventana madre al abrir una hoja de diálogo
- [x] 16. Reflexión difusa de elementos brillantes detrás de menús contextuales — el vidrio de los menús recoge desenfocado lo que hay detrás
- [x] 17. Gradientes sutiles en barras de herramientas para simular volumen físico — degradado de luz en la barra de herramientas
- [x] 18. Transición suave de luz y color al cambiar entre Modo Claro y Modo Oscuro
- [x] 19. Desenfoque gaussiano en tiempo real detrás del Dock
- [x] 20. Borde exterior fino y semitransparente que separa ventanas superpuestas en modo oscuro
- [x] 21. Efecto de profundidad atmosférica en Mission Control al oscurecer el escritorio (viñeta)
- [x] 22. Capa translúcida con desenfoque de fondo al abrir Launchpad
- [x] 23. Iluminación sutil en botones al pasar el cursor por encima (hover) — Glint y fundido de hover en cápsulas
- [x] 24. Sombras internas suaves dentro de campos de texto y barras de búsqueda (FieldInset)
- [x] 25. Contraste elevado automático en bordes cuando se activa Aumentar Contraste
- [x] 26. Reducción de transparencia limpia que convierte el cristal en tonos sólidos mate
- [x] 27. Degradado imperceptible en el fondo de las barras laterales activas
- [x] 28. Efecto de capa de papel iluminado en vistas de lectura y documentos — documentos de texto en Vista previa
- [x] 29. Sombras de contacto bajo los iconos del escritorio
- [x] 30. Brillo especular en el borde superior de las tarjetas del Centro de Notificaciones (Glass: reflejo superior)
- [x] 31. Esquinas redondeadas continuas (Squircles) en todas las ventanas y paneles
- [x] 32. Botones semáforo (rojo, amarillo y verde) en la esquina superior izquierda
- [x] 33. Símbolos internos de los botones semáforo ocultos hasta acercar el cursor
- [x] 34. Botones semáforo que se vuelven grises cuando la ventana pierde el foco
- [x] 35. Barra de título unificada con la barra de herramientas
- [x] 36. Ausencia de bordes laterales e inferiores gruesos en las ventanas
- [x] 37. Hojas de diálogo (Sheets) que emergen desde debajo de la barra de título
- [x] 38. Ventanas emergentes (Popovers) con flecha triangular apuntando al botón origen (Popover.qml)
- [x] 39. Redimensionado de ventanas desde cualquier borde sin tiradores visibles
- [x] 40. Guías visuales translúcidas al acoplar ventanas en mosaico (Window Tiling) — SnapFrame con Hyprland
- [x] 41. Vista en perspectiva de las apps en la tira del Organizador visual
- [x] 42. Jerarquía visual limpia basada en espacios en blanco y alineación estricta — revisado en capturas
- [x] 43. Separadores sutiles de 1 píxel con baja opacidad entre secciones
- [x] 44. Contenedores agrupados con esquinas redondeadas dentro de Ajustes del Sistema
- [x] 45. Cabeceras de sección flotantes y translúcidas al hacer scroll en listas largas (Emoji y símbolos: desplazamiento continuo, cabecera fija empujada por la siguiente, pestañas siguen el scroll)
- [x] 46. Márgenes interiores generosos y simétricos en todos los cuadros de diálogo — hojas de 20 px en todos los lados, botones píldora
- [x] 47. Alineación vertical perfecta entre el título de la ventana y los botones semáforo (comprobado en capturas de Ajustes/Archivos)
- [x] 48. Espaciado uniforme entre botones de acción dentro de la barra de herramientas — cápsulas de 34 px separadas 10 px (Archivos, Vista previa)
- [x] 49. Redondeo proporcional de esquinas internas respecto al radio de la ventana exterior — barras laterales concéntricas (radio ventana − margen)
- [x] 50. Ventanas de inspección flotantes (HUD) con barra de título ultradelgada — inspector HUD de Vista previa (Ctrl+I), arrastrable
- [x] 51. Paneles divididos (Split Views) con línea divisoria interactiva de 1 píxel (borde de la barra lateral de Archivos)
- [x] 52. Barras laterales de ancho ajustable con colapso fluido (arrastrar el borde; se pliega por debajo de 110 y se desliza al ocultar)
- [x] 53. Encabezados de tabla limpios con flechas minimalistas de ordenación
- [x] 54. Filas alternas con coloración sutil en listas de datos y tablas del sistema
- [x] 55. Cuadros de alerta centrados con icono de la aplicación a la izquierda o arriba
- [x] 56. Botón de acción principal destacado en color de énfasis en cuadros de diálogo
- [x] 57. Espaciado estándar (rejilla de 8 puntos) en toda la interfaz
- [x] 58. Pestañas segmentadas (Segmented Controls) con indicador deslizante redondeado
- [x] 59. Ventanas sin barra de título visible donde el contenido llega hasta el borde superior — Calculadora y pantalla completa
- [x] 60. Controles de ventana flotantes superpuestos directamente sobre contenido multimedia — en pantalla completa la barra baja sobre la imagen
- [x] 61. Proporción y equilibrio visual en la distribución de paneles de Ajustes — revisado en capturas
- [x] 62. Ocultación automática de la barra de herramientas en modo pantalla completa (apps BC: se esconde, el contenido sube y baja deslizándose al llevar el puntero arriba)
- [descartado] 63. Transición limpia al separar una pestaña para convertirla en ventana independiente (no aplica: navegador de terceros)
- [x] 64. Barra de pestañas nativa con botón de añadir (+) alineado a la derecha
- [x] 65. Efecto de apilamiento ordenado de ventanas en cascada (Hyprland: la ventana nueva que caería encima de otra se desplaza 26 px abajo-derecha)
- [x] 66. Iconos de apps en cuadrados con esquinas continuas uniformes (Squircle)
- [x] 67. Volumen 3D, sombras suaves y texturas realistas dentro de los iconos de apps — **Comprobado 2026-12-22 en la hoja de iconos**
- [x] 68. Iconos vectoriales simbólicos alineados al peso del texto (estilo SF Symbols, propios) — **trazo 1,5 en todo el pack, lint 0/0**
- [x] 69. Tipografía del sistema con ajuste óptico automático (Inter) — Inter Display desde 20 px (Theme.displayFor)
- [x] 70. Espaciado dinámico entre letras (tracking) según el tamaño de la fuente (Theme.track)
- [x] 71. Números tabulares monoespaciados en relojes, contadores y tablas (TabularText en Reloj; tnum de Inter en Calculadora y Monitor con Qt 6.6+)
- [x] 72. Icono de Archivos con la cara sonriente bicolor (propio, sin copiar el de Apple)
- [x] 73. Icono de Papelera que cambia visualmente entre vacía y llena
- [x] 74. Iconos monocromáticos minimalistas en la barra de menús superior
- [x] 75. Badges (globos rojos) de notificación en esquinas de iconos
- [x] 76. Etiquetas de colores circulares (Tags) para organizar archivos
- [x] 77. Miniaturas de vista previa en tiempo real del contenido de documentos e imágenes
- [x] 78. Iconos de carpetas en azul degradado con relieve sutil del tipo de contenido — **carpetas azules con relieve de cada tipo**
- [x] 79. Efecto de brillo metálico o reflejo en iconos de utilidades del sistema — **Comprobado 2026-12-22 en la hoja de iconos**
- [x] 80. Iconos de discos externos diferenciados (USB, red, imagen de disco)
- [x] 81. Icono de carpeta de usuario con silueta personalizada en azul
- [x] 82. Iconos de documentos genéricos con esquina superior derecha doblada
- [x] 83. Insignia de extensión de archivo impresa con nitidez en los iconos de documentos
- [x] 84. Icono de alias con flecha curvada en la esquina inferior izquierda
- [x] 85. Icono de candado en archivos protegidos
- [x] 86. Renderizado y suavizado de fuentes optimizado para pantallas HiDPI — fontconfig sin hinting en texto grande; escala fraccionaria exacta
- [x] 87. Jerarquía tipográfica clara entre títulos, subtítulos y texto secundario gris
- [x] 88. Truncado de nombres largos de archivo con puntos suspensivos en el medio
- [x] 89. Iconos multicolor o jerárquicos en barras laterales — **color por app en las barras; en color de énfasis en Archivos y con teselas en Ajustes, como macOS 27**
- [x] 90. Símbolos de teclas modificadoras (⌘, ⌥, ⇧, ⌃) en orden de macOS en los menús
- [x] 91. Icono de batería en la barra de menús con relleno dinámico y rayo de carga
- [x] 92. Icono de Wi-Fi con arcos que reflejan la intensidad real de señal — barra de menús y Centro de control
- [x] 93. Icono de sonido con ondas según el volumen — barra de menús, OSD y Centro de control
- [x] 94. Iconos de dispositivos Bluetooth específicos (auriculares, ratón, teclado, mando)
- [x] 95. Icono de instantáneas (copias) con reloj y flecha circular
- [x] 96. Icono de Vista previa con lupa sobre fotografías — **Comprobado 2026-12-22 en la hoja de iconos**
- [x] 97. Icono de Terminal con recuadro negro y prompt (>_)
- [x] 98. Icono de Monitor de Actividad con gráfica de pulso verde
- [x] 99. Icono de Ajustes con engranajes en relieve — **Comprobado 2026-12-22 en la hoja de iconos**
- [x] 100. Consistencia de grosor de trazo entre todos los iconos del sistema
- [x] 101. Dock flotante separado del borde inferior de la pantalla
- [x] 102. Línea divisoria vertical en el Dock entre apps fijas, recientes y carpetas
- [x] 103. Aumento en onda (Magnification) al pasar el puntero por el Dock
- [x] 104. Punto indicador debajo de cada aplicación abierta en el Dock
- [x] 105. Miniaturas en vivo de ventanas minimizadas en la parte derecha del Dock
- [x] 106. Pilas (Stacks) que se despliegan en abanico o cuadrícula
- [x] 107. Botón de agrupación para ocultar iconos sobrantes en la barra de menús
- [x] 108. Menús desplegables redondeados y separados de la barra superior
- [x] 109. Atajos de teclado alineados a la derecha en gris tenue en cada menú
- [x] 110. Resaltado en color de énfasis redondeado al navegar por menús
- [x] 111. Barra de búsqueda flotante centrada de Spotlight muy redondeada
- [x] 112. Panel lateral derecho deslizante para el Centro de Notificaciones y Widgets
- [x] 113. Widgets de escritorio que se vuelven monocromos/translúcidos al perder el foco (se apagan al 60 % con una ventana activa; color al volver al escritorio)
- [x] 114. Escritorio limpio por defecto con iconos alineados a la derecha
- [x] 115. Pilas automáticas en el escritorio que agrupan archivos por tipo (menú del escritorio ▸ Usar pilas; clic abre la pila en su sitio)
- [x] 116. Fondos dinámicos que cambian de luz según la hora del día
- [x] 117. Salvapantallas en movimiento lento que se congelan al iniciar sesión (AnimatedWallpaper se congela al desbloquear)
- [x] 118. Menú BC fijo en la esquina superior izquierda
- [x] 119. Nombre de la aplicación activa en negrita junto al menú BC
- [x] 120. Flechas de submenú alineadas a la derecha en los menús
- [x] 121. Marcas de verificación a la izquierda de opciones activas en menús
- [x] 122. Separadores horizontales limpios en menús largos
- [x] 123. Búsqueda dentro del menú Ayuda que señala la opción en los menús (campo en Ayuda que busca en todos los menús de la app; Intro abre el primero)
- [x] 124. Previsualización enriquecida en el panel derecho de Spotlight — panel de vista previa a la derecha (imagen, texto, app, datos)
- [x] 125. Dock a la izquierda o derecha manteniendo su estética (Ajustes ▸ Escritorio y Dock ▸ Posición; colocación verificada en sway con layer-shell y ampliación con puntero real en X)
- [x] 126. Nube de humo (Poof) al sacar un icono del Dock
- [x] 127. Progreso de descarga sobre el icono en el Dock
- [x] 128. Marco de selección translúcido al arrastrar en el escritorio
- [x] 129. Nombres de archivo del escritorio con sombra para legibilidad
- [x] 130. Resaltado ovalado azul del nombre de un archivo seleccionado en el escritorio
- [x] 131. Espacio superior reservado para que las ventanas maximizadas no tapen la barra
- [x] 132. Escritorios numerados con miniaturas arriba en Mission Control
- [x] 133. Fondo desenfocado detrás de cada escritorio en Mission Control
- [x] 134. Etiquetas con el nombre de cada ventana al pasar el cursor en Mission Control
- [x] 135. Arrastrar una ventana al borde superior en Mission Control crea un escritorio
- [x] 136. Puntero negro con borde blanco nítido y sombra sutil
- [x] 137. Aumento temporal del puntero al agitarlo (Hyprland: bc-agitar)
- [x] 138. Barras de desplazamiento ocultas que aparecen al desplazar
- [x] 139. Ensanchamiento de la barra de desplazamiento al acercar el cursor
- [x] 140. Interruptores ovalados con sombra interior y deslizamiento elástico
- [x] 141. Radio buttons y casillas con brillo al activarse
- [x] 142. Deslizadores de volumen y brillo con iconos dinámicos en el Centro de Control
- [x] 143. Anillos de progreso y barras de carga con relleno fluido
- [x] 144. Indicador giratorio de doce trazos (spinner) (Spinner.qml)
- [x] 145. Cursor de espera giratorio multicolor (propio) (ya existía; verificado 2026-12-08)
- [x] 146. Colores de énfasis personalizables (azul, púrpura, rosa, rojo, naranja, amarillo, verde, grafito)
- [x] 147. Color de resaltado de texto independiente del color de énfasis
- [x] 148. Lupa circular con cuadrícula de píxeles en el selector de color (EyeDropper.qml)
- [x] 149. Ventana flotante de definición (diccionario) — Notas: Ctrl+Súper+D / Edición ▸ Consultar (Wikcionario)
- [x] 150. HUD translúcidos centrados para volumen y brillo
- [x] 151. Miniatura flotante abajo a la derecha tras una captura
- [x] 152. Selección de captura con zona iluminada y resto oscurecido
- [x] 153. Anillo de enfoque alrededor de campos activos (buscadores de las apps)
- [x] 154. Animación del anillo de enfoque (entra encogiéndose hasta su sitio)
- [x] 155. Cursor de texto fino con parpadeo suave
- [descartado] 156. Tiradores de selección de texto precisos (no aplica: solo pantallas táctiles)
- [x] 157. Botones píldora para acciones secundarias y filtros — hojas y diálogos
- [x] 158. Steppers con flechas junto a campos numéricos (ya existía; verificado 2026-12-08)
- [x] 159. Deslizadores con marcas de graduación
- [x] 160. Barras de progreso indeterminadas con franjas animadas
- [x] 161. Tooltips con retraso suave al aparecer (Tip.qml: 0,7 s, fundido; barra de Archivos)
- [x] 162. Cursores contextuales (mano, mano cerrada, cruz, redimensionado)
- [x] 163. Rebote elástico (rubberbanding) al llegar al límite de un scroll
- [x] 164. Resaltado amarillo con salto al buscar texto (Ctrl+F)
- [x] 165. Menú contextual con bordes redondeados y sombra profunda
- [x] 166. Selector de colores nativo (rueda, deslizadores, lápices) (ColorPicker.qml + cuentagotas)
- [x] 167. Selector de tipografías con previsualización — FontPicker con cada familia en su letra
- [x] 168. Selector de emojis y símbolos con categorías
- [x] 169. Indicador de micrófono o cámara activa (punto naranja o verde) en la barra
- [x] 170. Botón de borrar (x circular gris) en todos los campos de búsqueda
- [x] 171. Atenuación de elementos deshabilitados — controles de Ajustes, menús, botones
- [x] 172. Cambio de tema sincronizado al instante en todas las ventanas
- [x] 173. Microvibración visual de botones al pulsar (ya existía; verificado 2026-12-08)
- [x] 174. Insignia verde (+) al arrastrar para copiar archivos (ya existía; verificado 2026-12-08)
- [x] 175. Vista previa semitransparente de lo que se arrastra (ya existía; verificado 2026-12-08)
- [x] 176. Reloj de bloqueo grande, fino y ligeramente translúcido
- [x] 177. Avatar circular del usuario con sombra suave en el login
- [x] 178. Campo de contraseña tipo píldora translúcida con botón de pista (?)
- [x] 179. Sacudida horizontal del campo de contraseña al fallar
- [descartado] 180. Indicador de huella pulsante (si hay lector) (no aplica: sin lector fprintd en el sistema base)
- [x] 181. Vista de galería en Archivos con miniaturas grandes y metadatos
- [x] 182. Vista de columnas en Archivos con navegación jerárquica
- [x] 183. Vista de lista con carpetas desplegables (triángulos) (ya existía; verificado 2026-12-08)
- [x] 184. Vista de iconos con cuadrícula ajustable
- [x] 185. Barra de ruta en la parte inferior de Archivos con iconos
- [x] 186. Barra de estado con espacio disponible y elementos seleccionados
- [x] 187. Vista rápida con marco flotante oscuro o claro
- [x] 188. Panel de vista previa lateral con metadatos EXIF y acciones rápidas (ya existía; verificado 2026-12-08)
- [x] 189. Diálogos de Abrir y Guardar con columnas y barra lateral (ya existía; verificado 2026-12-08)
- [x] 190. Varias etiquetas de color como puntos superpuestos junto al nombre
- [descartado] 191. Vista general de pestañas en cuadrícula (no aplica: navegador de terceros)
- [x] 192. Abrir y cerrar carpetas con zoom desde su icono (zoom de acercamiento al entrar, alejamiento al volver)
- [x] 193. Selector de apps centrado y translúcido (Alt+Tab)
- [x] 194. Diálogo de apagado/reinicio centrado con cuenta atrás
- [x] 195. Ventana de Forzar salida compacta con la lista de procesos
- [x] 196. Arranque minimalista con el logo blanco sobre negro
- [x] 197. Barra de progreso fina bajo el logo al arrancar
- [x] 198. Fundido suave entre el arranque y la pantalla de inicio de sesión — velo negro que se aclara al aparecer el login
- [x] 199. Night Shift (temperatura de color) con transición imperceptible
- [x] 200. Consistencia absoluta de proporciones, sombras y materiales en todo el sistema — **ver B, 2026-12-22**

## En curso
- [x] 2026-11-19 (creador: «todos los iconos que faltan», icon-designer): emblemas `emblem-symbolic-link`/`emblem-readonly`/`emblem-locked` (categoría `emblems`), `application-x-generic` (etiqueta de extensión), `application-x-cd-image`, `media-optical`, `network-server`, `input-gaming`, `audio-speakers`, `user-home` con silueta, app `bc-restore` + `document-revert-symbolic`; trazo symbolic revisado (todo 1.5; `view-app-grid` puntos 1.3). Lint 0/0. Falta: que el shell use los emblemas y `bc-restore` (Icon= en un .desktop de bc-restaurar) y rotular la extensión real sobre `application-x-generic`.
- [x] 2026-11-17 (creador): 10 fondos «Bosques», arranque Plymouth animado, resolución en la bienvenida (VM), Ajustes General/Pantallas rehechos, CaskaydiaCove Nerd Font solo en terminales, login solo BC OS + Dotfiles. Pendiente: hypr-genie (plugin Hyprland) a valorar; verificar Plymouth en QEMU.
- [x] 2026-11-17 Firefox con semáforo (bc-firefox.css por autoconfig) y esquinas 12 px; todas las apps Wayland con CSD (sway border csd, Qt adwaita); resolución recordada (bc-display); aviso de actualizaciones al arrancar → clic abre Terminal con sudo bc-actualizar (pacman -Syy + -Su); genio de macOS en dos fases también por software; barra lateral de Archivos desplazable.
- [x] 2026-11-16 PC del padre (HP, GT 710, USB 2.0): esquinas en Firefox y apps externas → swayfx por GPU de serie si hay GPU real (nouveau incluida), Firefox con barra propia (CSD, pestañas en la barra); entrada de arranque «cargar en RAM» (copytoram). RGT1352 = monitor VGA secundario (HDMI principal) → pantalla principal digital (QML + bc-display). Foco solo al hacer clic (sway focus_follows_mouse no, Hyprland follow_mouse 2). Barra/Dock duplicados en la principal: Qt reasignaba la pantalla por posición (0,0) → x/y = virtualX/Y (verificado sway headless 2 salidas ARM). Con GPU real, Qt por OpenGL (CPU libre). Cristal de barras laterales fluido al arrastrar (IPC sway persistente a 60 Hz + fondo desplazado). Falta: probar en el PC real.
- [x] 2026-11-16 noche — probado 0.9.6 en VirtualBox ARM por el creador. HACER YA: — **Cerrado 2026-12-22: publicado hace versiones; la prueba en equipos reales está en A**
  - [x] Clave GPG del repo [bc] (actualizaciones firmadas): guiar al creador, secreto BC_REPO_GPG_KEY, clave pública en la imagen, SigLevel Required.
  - [x] Bienvenida: selección de fondos y temas se ve mal (carrusel cortado, tarjetas); rehacer como macOS.
  - [x] Bienvenida lo primero al arrancar (antes que nada) para personalizar el SO.
  - [x] Minimizar (genio) va a tirones: hacerlo fluido como macOS.
  - [x] Dock: al salir el ratón vuelve al tamaño normal de golpe (o se queda ampliado): transición suave.
  - [x] Dock: menú de clic derecho sale lejos del puntero: colocarlo junto al icono.
  - [x] Modo claro: Ajustes (barra lateral con iconos grises, sin color), revisar todo.
  - [x] Widgets desaparecen al cambiar tema o fondo.
  - [x] Animaciones a la frecuencia del monitor (60/100/120/144 Hz).
  - [x] Temas bonitos para fish.
- [x] 2026-11-16 tarde (creador: «va súper lag, no está optimizado», «no deja cambiar modo claro en mil cosas»): 0.9.4-beta (rendimiento: sway pixman en VMs aunque haya 3D virtual, esquinas por software opcionales, animaciones sin escalado por software) y **0.9.5-beta** (modo claro en Bienvenida, Control Center, Centro de notificaciones, «Automático» real, Terminal claro/oscuro) PUBLICADAS. Falta: prueba del creador.
- [x] 2026-11-16 (creador): animaciones (avisos, abrir, minimizar, cerrar, expandir), esquinas en todo, imagen nueva, README entero y **instalador tipo macOS**. HECHO: avisos con salida animada y deslizar para descartar, expandir/restaurar animado, esquinas de Calculadora/Monitor/Vista previa/hojas, app «Instalar BC OS» (InstallerApp.qml + src/installer.*; bc-install --auto --gui vía pkexec; overlay-live solo en la ISO), README con capturas nuevas. 0.9.3-beta PUBLICADA (ARM64 y x86_64, VDI e ISO). Falta: prueba del creador y probar la ISO con el instalador en QEMU/VirtualBox. — **Cerrado 2026-12-22: publicado hace versiones; la prueba en equipos reales está en A**
- [x] 2026-11-16 (creador, /goal): esquinas, pulido, bugs, animaciones Liquid Glass y 20 fondos 4K. HECHO: bug de la esquina de la barra lateral (Glass leftOnly recortado; fundido de la barra de herramientas solo sobre el contenido, `AppWindow.sidebarWidth`), Spotlight con alto máximo y desplazamiento, widget de Recordatorios mediano, emergentes que brotan con escala y muelle (SlideIn), Calculadora adaptable, Tienda con símbolo por categoría, Ajustes ▸ Fondo con rejilla adaptable y desplazamiento en todas las páginas, 20 fondos «Formas» 4K (`assets/wallpapers/generar-formas.py`) en Ajustes, Bienvenida y README. Límite conocido: ventanas de terceros sin esquinas redondeadas con sway por software (solo Hyprland con 3D las redondea).
- [x] 2026-11-16 (creador, /goal): «clona mismos iconos de todo macOS en todo BC OS». No se copian los de Apple (copyright y regla del proyecto): se usa en TODO el tema MacOS-Like (GPL-3.0, estilo macOS). HECHO: Terminal «>_» (utilities-terminal), Recordatorios blanco con anillos, papelera llena coherente, carpetas especiales azules (Descargas, Documentos, Imágenes, Música, Vídeos, Escritorio, Inicio) y tipos de archivo (PDF, ZIP, MP3, MP4, HTML, PY, SH, JSON…) en Archivos, escritorio y pila; `Quick.iconPath` busca también places/mimes/devices. Terminal como la de macOS: 80×24, título «usuario — fish — 80×24», «Último inicio de sesión». Ajustes del Sistema en tarjetas agrupadas y glifos de barra lateral como macOS; apps Qt de terceros con el mismo tema (QT_QPA_PLATFORMTHEME=gtk3); popover del botón verde. Pendiente: barra de título tipo Terminal de macOS en ventanas externas (Hyprland: plugin hyprbars sin probar).
- [x] 2026-11-15 noche (creador: «pulir bordes, animaciones y demás a saco sin parar», tras probar 0.9.1): banco de pruebas sway headless ARM con el shell nuevo (bcwork/root) + capturas; pulir bordes de ventanas, animaciones y fluidez. — **Cerrado 2026-12-22: publicado hace versiones; la prueba en equipos reales está en A**
- [x] 2026-11-15 noche HECHO en código (sin probar con GPU) (creador: «animaciones súper fluidas como Hyprland», decidió **Hyprland por defecto** con GPU/3D y sway por software si no): backend Hyprland en SwayControl (hyprctl + socket2), /etc/bc/hypr/hyprland.conf con animaciones tipo macOS, bc-session elige Hyprland si hay GPU no-llvmpipe, Alacritty con marco (decorations=Full). Luego imagen.
- [x] 2026-11-15 Bucle de login en 0.8.0-beta (VirtualBox detectado como equipo físico → sway con GPU virtual moría): ARREGLADO en bc-session; construyendo **0.8.1-beta**. (antes) Al volver: revisar la ejecución de image.yml 43731470790 (0.8.0-beta ARM64 + x86_64 + ISO; arreglos: bases de pacman en imagen e ISO). Si la ISO falla, arreglar mkiso.sh y relanzar. Luego avisar al creador para probar en VirtualBox (EFI activado). Pendiente del creador: clave GPG (recordatorio programado). — **Cerrado 2026-12-22: publicado hace versiones; la prueba en equipos reales está en A**
- [x] 2026-11-15 (creador): imagen ARM y x86_64 (Arch normal) + ISO live → 0.8.0-beta en CI. HECHO en código: bloqueo a prueba de fallos (swaylock), instalador x86_64/GRUB/Secure Boot (sbctl), ISO live UEFI, instantáneas + bc-restaurar, Tienda con polkit, box64, bc-rendimiento, Ghostty activado. Bug del primer inicio: no se reprodujo en 0.6.0 (seguro de 4,5 s). PENDIENTE del creador: clave GPG (recordatorio a las 18:17 UTC). — **Cerrado 2026-12-22: publicado hace versiones; la prueba en equipos reales está en A**
- [x] 2026-11-15 HECHO (falta probar el repo en CI y en la imagen) (creador): Golden Gate restante sin trackpad (Mission Control/widgets multipantalla, animación de abrir ventanas externas); GPU solo en equipos físicos; **primer arranque: elegir Máquina virtual o Equipo físico** y adaptar; **repositorio propio de paquetes en GitHub** y que el sistema se base en él.
- [x] 2026-11-15 tarde (creador): HECHO animaciones, materiales, iconos de barra, Control Center editable, Recientes, multimonitor (cristal). EN CURSO Ghostty (strace en `ghostty.yml`). Luego → 0.8.0-beta. — **Cerrado 2026-12-22: publicado hace versiones; la prueba en equipos reales está en A**
- [x] 2026-11-15 **0.7.0-beta** (prerelease): iconos MacOS-Like restaurados (petición del creador), animación de cierre de ventanas externas, README con capturas 1–14. CI lanzado; falta prueba del creador en VirtualBox. — **Cerrado 2026-12-22: publicado hace versiones; la prueba en equipos reales está en A**
- [x] 2026-11-15 **Iconos Golden Gate (icon-designer)** HECHO: apps propias con capas de vidrio (Archivos, Ajustes, Monitor, Tienda `gnome-software`, Terminal, Aplicaciones `view-app-grid`, Papelera vacía/llena) + `folder-download-stack` (color) + symbolic de barra de menús (`control-center` rehecho, `network-wireless-offline` mejorado, `focus-moon[-fill]`, `system-search`, `menubar-overflow`, `media-now-playing`). SPEC 0.2.0 (§3.6, §7.5, §7.7, familia «niebla»); lint 0/0; ctest 11/11. Copiados a `shell/assets/apps` y `shell/assets/icons` sin tocar QML. (Revertidos después a MacOS-Like por petición del creador; hoja borrada.) Añadidos después Calculadora (índigo, operadores `#EB5B1E`), Notas (bloc de espiral) y Vista previa (cian, foto + lupa) con @32/@16, copiados a `shell/assets/apps` y `shell/assets/icons`. Luego Calendario `x-office-calendar` (rojo, cabecera y «17» rojos; copia `bc-calendar`) y Recordatorios `bc-reminders` (naranja, anillos de color) en `shell/assets/apps`. Música `multimedia-audio-player` (magenta, semicorcheas de dos barras horizontales + disco de vidrio; distinta de Apple Music; copia `bc-music`). Pendiente: que el QML use `focus-moon-fill-symbolic`, `system-search-symbolic`, `menubar-overflow-symbolic` y `media-now-playing-symbolic` (hoy usa la luna del tiempo y `edit-find`); variantes oscura/tintada propuestas en `icons/REVIEW.md` (Propuesta 0.3).
- [x] 2026-11-15 **Misión Golden Gate** (encargo del creador: réplica fiel de macOS 27 Golden Gate en BC OS, sin pararse entre etapas). Componentes 1–20 implementados y compilados (ver `docs/escritorio/ESTADO.md`); construyendo 0.6.0-beta en CI; falta prueba del creador en VirtualBox. Al acabar: enviar 5 capturas (lo pidió). — **Cerrado 2026-12-22: publicado hace versiones; la prueba en equipos reales está en A**
- [x] 2026-11-14 noche — **Nuevo aspecto por defecto** (referencia del creador: «0ss macshell» de r/unixporn): decisiones del creador: (1) fondo **propio** estilo ondas oscuras azul-violeta con el logo BC minimal en el centro (no usar fondos de Apple); (2) **imitar** en sway el look «Sumac Molten Glass» (barras de título de cristal oscuro, semáforo a la izquierda), iconos **MacOS-Like** (Scrimas, comprobar licencia), cursor **McMojave** (vinceliuice, GPL-3.0); (3) **Ghostty** compilado como terminal por defecto (Alacritty de respaldo). — **Cerrado 2026-12-22: publicado hace versiones; la prueba en equipos reales está en A**
- [x] Lista de pulido del creador tras probar 0.5.0-beta en VirtualBox (arrancó bien): Ctrl+Q no cierra en Dotfiles ni bien en BC; **Ctrl+1…9 cambia de escritorio** (con Mayús, mover ventana) en los dos entornos; elegir solo **2 entornos**: BC (estilo macOS o Windows) o bspwm (quitar «Minimal»); **fuente por defecto CaskaydiaCove Nerd Font** en todo el SO; polybar **casi transparente** con menús minimalistas de Wi-Fi, batería, Bluetooth y volumen; **animaciones de macOS** (minimizar tipo «escala/genio», abrir, cerrar). — **Cerrado 2026-12-22: publicado hace versiones; la prueba en equipos reales está en A**
- [x] Bug visto en QEMU con Qt 6.12: tras el primer inicio de sesión la barra y el Dock no aparecen y luego pantalla negra; al relanzar el panel funciona. Hipótesis: `splashing` no vuelve a false. Arreglo defensivo + probar. — **Cerrado 2026-12-22: seguro de 4,5 s en `splashing`; no ha vuelto a salir**
- [x] 2026-11-14 0.4.1-beta PUBLICADA. **Entorno «Dotfiles (bspwm)»** integrado y verificado en QEMU (Xorg+bspwm+polybar+rofi); 0.5.0-beta en publicación; pendiente probar en VirtualBox. (antes:) (a partir de `borjacandeel/dotfiles-2026`, que el creador pidió dejar al día): preparado en `build/overlay-dotfiles/` (ver su LEEME.md) pero SIN integrar en la imagen; el selector de sesión del login/Configuración y la tarjeta de bienvenida ya están en el shell. Falta integrarlo, construir y probar Xorg en QEMU/VirtualBox. Fondo «Montañas» en `assets/wallpapers/` (generador en `tools/wallpapers/montanas.py`).
- [x] Publicar 0.4.1-beta (arreglos: cierre de ventanas, aviso rojo de sway, resolución adaptable `bc-display`, Qogir, paleta, animaciones, portapapeles, ajustes tipo Zen) tras verificar la imagen local `img12` en QEMU. — **Cerrado 2026-12-22: publicado hace versiones; la prueba en equipos reales está en A**
- [x] 2026-11-14 **0.4.0 beta (prerelease)** — objetivo del creador: versión estable y fluida en VirtualBox (VMSVGA; «súper optimizada, con esquinas redondeadas y fluido»). Hecho: revisión de código (C++ y QML/scripts) y correcciones; build candidato en curso → verificar en QEMU (fish, flatpak, clamav, bienvenida, bloqueo, estilos, efectos) → publicar con image.yml (0.4.0-beta). Esquinas redondeadas en ventanas de terceros: solo con swayfx + GPU (entrada «efectos»); con render por software no es posible. El creador decide después de probar en VirtualBox. — **Cerrado 2026-12-22: publicado hace versiones; la prueba en equipos reales está en A**
- [x] 2026-11-14 Shell por defecto **fish** (sugerencias automáticas, colores BC, abreviaturas, zoxide, fzf, eza, bat) + capturas (`bc-screenshot`), sysctl, sudo pwfeedback, fastfetch BC. Mantener SIEMPRE colores y tema de BC OS (no adoptar los de Quantum). **Tienda de Quantum: todavía NO** (el creador lo pidió así); la Tienda actual (pacman + Flathub) se mantiene.
- [x] 2026-11-14 Informe 01 (shell y apps de Quantum, solo lectura) escrito en `docs/design/referencia-quantum/01-shell-y-apps.md`; faltan los demás informes (repositorio, instalador, imagen) de este análisis.
- [x] Análisis de Quantum Linux en `docs/design/referencia-quantum/` (subagente) → priorizar recreación: repositorio propio `[bc]` firmado + actualizaciones OTA, Centro BC, Ayuda, instantáneas, ISO live, etc. — **Cerrado 2026-12-22: repositorio firmado, actualizaciones, instantáneas, ISO live y ayuda ya hechos**
- [x] 2026-11-14 **Asistente de bienvenida / Configuración inicial** (el creador pasó un vídeo de referencia: pantalla completa, tarjetas con vista previa, puntos de página, «Saltar»/«Atrás»/«Continuar»): paso 1 «Elige cómo se ve tu escritorio» (Windows · BC [recomendado] · macOS · Minimal, con previsualización); paso 2 «Elige tus colores y tu fondo» (Oscuro/Claro, miniaturas de fondos, «colores de tu fondo» + puntos de acento); paso 3 «Elige tu BC Shell» (variantes del shell: flotante/mosaico, widgets, Modos). Se muestra en el primer inicio de sesión y se reabre desde Configuración. Requiere: acento dinámico en `Theme`, varios fondos, tema claro. Se retoma el lunes 16:30 (o antes si hay tiempo). — **Cerrado 2026-12-22: Bienvenida hecha**
- [x] 2026-11-14 **Paridad con Quantum Linux** (el creador quiere el SO entero «como Quantum, pero BC OS»; decisiones: solo ARM64; estilo **elegible macOS/Windows** en Configuración). Fases: (1) estilo Windows: barra de tareas + menú Inicio + selector en Configuración; (2) Modos (Relajación/Concentración/Noche) + widgets de escritorio; (3) Tienda con Flathub (flatpak) y AUR; (4) antivirus (ClamAV) + «Centro BC»; (5) copias antes de actualizar (Btrfs+Snapper o equivalente) y GRUB/arranque seguro en el instalador; (6) Android con Waydroid (si el kernel lo permite); (7) juegos x86 vía FEX/box64 experimental; (8) idiomas (es/en/pt-BR); (9) bienvenida en 5 pasos, ventana de novedades tras actualizar. Nada de copiar sus recursos (logos, capturas, CSS): todo propio de BC OS. — **Cerrado 2026-12-22: estilos, Modos, widgets, Flathub/AUR, antivirus, instantáneas, GRUB, box64 e inglés hechos; «Novedades» tras actualizar añadida hoy. No se hacen: Waydroid (experimental en la ADR 0005; depende del kernel y aquí no se puede probar) y portugués (el creador pide español e inglés)**
- [x] 2026-11-14 **0.3.1** HECHO y verificado en QEMU (publicando): terminal por defecto alacritty; transparencias (sway opacity, sin picom: es X11); arreglar parpadeo de fondo al arrancar/alternar mosaico (quitar swaybg `output bg`); cursor tipo macOS por defecto; ocultar CMake/Qt Assistant del lanzador; Dock con minimizadas.
- [x] 2026-11-14 **0.3.0-alpha (sway)** HECHO y verificado en QEMU (Ctrl+Intro, Ctrl+B, mosaico/flotante, lanzador por D-Bus, menús). Publicación lanzada. Pendiente: ocultar CMake/Qt Assistant del lanzador, Dock con minimizadas, probar en VirtualBox. Detalle original: compositor sway (mosaico+flotante, botón en barra, Ctrl+Intro=terminal, Ctrl+B=Firefox), BC Shell dividido en panel layer-shell + apps (`--app`), menús globales tipo macOS por app enfocada, Dock vía IPC de sway. ADR 0004. Hecho: SwayControl, LayerHelper, ShellControl, UiState, AppMenus, TopBar, MenuPopup, AppWindow/FilesApp. Falta: Panel.qml, main.cpp por modos, Launcher, CMake, tests, config de sway + `bc-wm-mode`, rootfs, verificación chroot/QEMU, docs, release.
- [x] 2026-11-14 (sesión única, sin subagentes): **0.2.0-alpha** — login greetd + bloqueo PAM + apagado, Centro de control/barra con estado real, notificaciones D-Bus, Archivos (nueva carpeta/renombrar/Papelera), Monitor, Configuración, Tienda (pacman), lanzador .desktop, iconos BC integrados, BC Core de usuario, SSH, red (NM; networkd desactivado), reducción de tamaño. Verificado en QEMU: login bueno/malo, escritorio, bloqueo bueno/malo, cerrar sesión→login, respaldo de autologin, 6 servicios BC Core activos, RAM ~240 MB, root 2,6 GB. ctest 11/11 y CI ARM64 verde. Build de publicación lanzado (image.yml, publicar=true).
- [x] El creador debe PROBAR 0.2.0-alpha en VirtualBox ARM64 (no verificada ahí). Si el login gráfico fallara: 3 intentos y autologin automático; modo seguro en el menú de arranque. — **Cerrado 2026-12-22: publicado hace versiones; la prueba en equipos reales está en A**
- [x] Pendiente conocido: ventanas externas en el Dock (`wlrctl` no está en ALARM: compilarlo o usar protocolo foreign-toplevel); `ext-session-lock` para un bloqueo seguro; tema claro; Música; selector de fondos; `bc-install` debe generar las dos entradas de arranque y el hook plymouth; ISO live; benchmarks rigurosos; instalar/eliminar con polkit en vez de sudo -S; foot/Firefox con configuración propia; la tarea programada de las 03:00 falló (sin acceso al repo en sesiones nuevas) y está desactivada. — **Cerrado 2026-12-22: todo hecho; el bloqueo es del panel con swaylock (ext-session-lock) de respaldo si se cae**

- [x] Siguiente: bloqueo seguro `ext-session-lock`; tema claro; selector de fondos; ISO live; polkit en Tienda; benchmarks; Música (el creador pidió dejarla para más adelante). — **Cerrado 2026-12-22: hecho (ver línea anterior)**

- [x] 2026-11-14 0.3.2: animación minimizar + swayfx experimental (verificado: lento con llvmpipe; pendiente probar con GPU real/VirtualBox 3D). Lunes 16:30 se retoma (tarea programada en esta conversación).

- [x] 2026-11-14 Fase 4 (antivirus): crate `core/crates/bc-antivirus-service` (org.bcos.Antivirus, ClamAV) HECHO en core/ (tests 46/46, clippy limpio, release OK, probado por D-Bus con clamscan falso). Falta fuera de core/: añadir `bc-antivirus-service` a la lista `for b in …` de build/build-core.sh e instalar `clamav` en el rootfs. — **Cerrado 2026-12-22: en build-core.sh y clamav en base.txt**

## Pendiente (orden)
### Fase 0 — Viabilidad
- [x] Inspeccionar repo (solo README, rama `main` + `claude/bc-os-kcjzgc`).
- [x] Inspeccionar entorno de build: contenedor cloud x86_64 Ubuntu 24.04, 4 CPU, 15 GiB RAM. Emulación aarch64 vía qemu-user + binfmt.
- [x] Logos BC analizados (azul noche `#04111F`, blanco `#F5F5F7`, plata degradado, midnight radial).
- [-] Host real del creador (Mac Apple Silicon + VirtualBox ARM64): no accesible desde la nube. Script de diagnóstico `tools/host-check.sh` para que lo ejecute el creador. — **Depende del creador: `tools/host-check.sh` está listo**
- [x] ADRs: estrategia de imagen, compositor, arranque. — **docs/adr 0001–0005**

### Fase 1 — Base
- [x] Script reproducible `build/mkimage.sh`: rootfs ALARM → imagen GPT (ESP + ext4) → VDI/VMDK/raw.
- [x] systemd-boot + initramfs con virtio/ahci/nvme.
- [x] Locale `es_ES.UTF-8`, teclado `es`, zona `Europe/Madrid`, zram, NetworkManager.
- [x] Arranque verificado en qemu-system-aarch64 + UEFI (AAVMF).
- [x] Workflow CI en runner `ubuntu-24.04-arm`.

### Fase 2 — BC Shell
- [x] Sesión Wayland (labwc) + BC Top Bar + BC Dock + Launcher (Qt6/QML, layer-shell).
- [x] i18n: es_ES por defecto, en secundario.

### Fase 6 (adelantada) — Reducir tamaño de imagen
- [x] rootfs ocupa ~4,1 GB: linux-firmware 1,0 GB (innecesario en VM; dejar solo lo mínimo), módulos 205 MB, LLVM 164 MB (mesa), locales 150 MB (dejar es/en), gcc 136 MB (restos de build-deps), /boot 250 MB. Objetivo ≈2,5 GB; luego imagen de 4 GiB. El "6 GiB" es solo capacidad del disco virtual; la descarga (.zip) pesa ~1,2 GB. — **firmware recortado, locales es/en, paquetes de compilación fuera de la imagen**

### Fase 3+
- [x] Design system `docs/design/BC-DESIGN-SYSTEM.md` + tokens.
- [x] Apps: Archivos, Configuración, Monitor, Terminal, Store.
- [x] BC Core (Rust, D-Bus).
- [x] Benchmarks, instalador, releases.

## Hecho
- HITO 2: BC Shell corre sobre labwc en la imagen ARM64 (QEMU UEFI + virtio-gpu, render por software). Captura verificada.
- Fase 1 HITO 1: imagen raw GPT ARM64 (`build/mkimage.sh`) arranca en QEMU UEFI hasta `bcos login:` (systemd 7.3.4 ALARM, es_ES, zram, nftables, NetworkManager). Usuario `bc`/`bcos` ; root bloqueado; /home/bc y /root con carpetas en español.
- Docs completas, design system y tokens (subagente docs) en main.
- BC Shell prototipo QML con ctest 3/3 (subagente shell) en main.
- Rootfs ALARM aarch64 descargado, verificado (md5) y actualizado con pacman -Syu en chroot (`/home/user/bcwork/root`).
- Imagen de referencia subida a main.
- README.md con todo el contexto del proyecto.
- Logos oficiales en `assets/branding/`.
- Toolchain instalado en el contenedor: qemu-system-arm, qemu-user-static, AAVMF, Qt 6.4 (host), mtools, dosfstools.
