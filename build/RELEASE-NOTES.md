## BC OS @VERSION@ · Primera versión estable

BC OS es un sistema de escritorio completo sobre Arch Linux, en castellano, para PC (x86_64) y para ARM64 (también en máquinas virtuales de un Mac con Apple Silicon). Con la @VERSION@ deja de ser una beta.

**Lo más destacado**
- **Nada de golpe**: menús, paneles, ventanas y cambios de tema entran y salen con su animación, y no hay pantallas en negro entre el inicio de sesión y el escritorio.
- **Ventanas de cualquier app** con semáforo, esquinas redondas y sombra, y una barra de menús que enseña los de la app que tienes delante.
- **Ocho apps propias nuevas o rehechas**: Correo, Contactos, Calendario, Recordatorios, Fotos, Cámara, Contraseñas y Copias de seguridad. Y de serie, WordCraft, GridCraft, PdfCraft, LightCraft y opencode.
- **Copiar sin esperar**: progreso, tiempo restante y cancelar, sin medios archivos.
- **Dictado, Tiempo de uso, impresoras, VPN y cuentas de internet**, en Ajustes.

## Descargas

| Archivo | Para qué |
|---|---|
| [BC-OS-@VERSION@-x86_64.iso](https://github.com/borjacandeel/BC-OS/releases/download/v@VERSION@/BC-OS-@VERSION@-x86_64.iso) | PC con Intel o AMD: probar desde un USB e instalar |
| [BC-OS-@VERSION@-ARM64.iso](https://github.com/borjacandeel/BC-OS/releases/download/v@VERSION@/BC-OS-@VERSION@-ARM64.iso) | Mac con Apple Silicon (en máquina virtual) y equipos ARM64 con UEFI |
| [BC-OS-@VERSION@-x86_64.vdi.zip](https://github.com/borjacandeel/BC-OS/releases/download/v@VERSION@/BC-OS-@VERSION@-x86_64.vdi.zip) | Disco de VirtualBox ya instalado, para PC |
| [BC-OS-@VERSION@-ARM64.vdi.zip](https://github.com/borjacandeel/BC-OS/releases/download/v@VERSION@/BC-OS-@VERSION@-ARM64.vdi.zip) | Disco de VirtualBox ya instalado, para Mac con Apple Silicon |

Sumas SHA-256 (también en [SHA256SUMS](https://github.com/borjacandeel/BC-OS/releases/download/v@VERSION@/SHA256SUMS)):

```text
@SUMAS@
```

- **Imágenes renovadas el 27-12-2026.** Las primeras de la @VERSION@ dejaban ver un instante texto técnico al arrancar el equipo recién instalado; estas no, y se añade el disco virtual. Si ya instalaste con las de antes, `sudo bc-actualizar` lo corrige igual.
- Salen del código [`@COMMIT7@`](https://github.com/borjacandeel/BC-OS/commit/@COMMIT@). La etiqueta `v@VERSION@` sigue donde estaba, en la primera publicación.

## Actualizar desde una versión anterior

1. Abre la Terminal y ejecuta `sudo bc-actualizar` (o Tienda ▸ Actualizaciones). Baja solo lo que cambia.
2. Reinicia cuando lo pida.

- Tus archivos, cuentas y ajustes no se tocan. Antes de cambiar nada se guarda una instantánea de los paquetes (Ajustes ▸ General ▸ Instantáneas).
- **Si vienes de la 0.9.33 o anterior en ARM64** y se paraba con «ghostty: … existe en el sistema de archivos», repite la orden: ya está corregido, no hay que borrar nada.
- La primera vez con internet se instalan WordCraft, GridCraft, PdfCraft, LightCraft y opencode. Se pueden quitar en Aplicaciones o en la Tienda.
- No hace falta descargar la ISO para actualizar.

## Instalar desde cero

1. **Descarga la ISO de tu equipo**: `BC-OS-@VERSION@-x86_64.iso` (PC con Intel o AMD) o `BC-OS-@VERSION@-ARM64.iso` (máquina virtual en un Mac con Apple Silicon y equipos ARM64 con UEFI).
2. **Compruébala**: `sha256sum -c SHA256SUMS --ignore-missing`, en la carpeta de la descarga.
3. **Grábala en un USB** de 4 GB o más (balenaEtcher, Rufus en modo «DD» o `dd`), o elígela como CD en VirtualBox, UTM o QEMU.
4. **Arranca desde ella** (UEFI con Secure Boot apagado; en x86_64, también BIOS). Puedes probar BC OS sin instalar nada.
5. **Abre «Instalar BC OS»**, elige el disco y sigue los pasos: idioma, tu usuario y, si quieres, cifrado. El instalador enseña qué va a borrar antes de hacerlo y no toca los demás discos.
6. Reinicia, quita el USB y entra con tu usuario.

### Probarlo ya instalado (disco virtual)

1. Descarga el `.vdi.zip` de tu equipo, compruébalo y descomprímelo. El disco es de 64 GB, pero solo ocupa lo que se usa.
2. En VirtualBox, crea una máquina Linux / Arch Linux (**ARM 64-bit** en un Mac con Apple Silicon, **64-bit** en un PC) con 4 GB de memoria o más y **EFI activado**, y elige ese disco.
3. Entra con el usuario **`bc`** y la contraseña **`bcos`**. Es pública: cámbiala con `passwd` en la Terminal.

### Requisitos

- **Hace falta**: procesador de 64 bits, 4 GB de memoria (mejor 8) y 20 GB libres de disco (mejor 40 o más).
- **Junto a Windows**: mejor en otro disco. Windows sale en el menú de arranque.
- **VirtualBox en un Mac**: máquina ARM 64 (Arch Linux), UEFI, 4 GB o más y 64 GB de disco.

## Novedades

### Apps nuevas
- **Correo**: un cliente como el Mail de macOS. Añade iCloud, Gmail, Yahoo, el trabajo o tu propio dominio con tu dirección y tu contraseña (los servidores los busca BC OS; muchos proveedores piden una «contraseña de aplicación»). Tres columnas, conversaciones, buzones de cada cuenta y juntos, VIP, banderas de colores, no leídos, deslizar con dos dedos, arrastrar a un buzón, búsqueda (también en el servidor), firma, texto con formato, adjuntos con Vista rápida, deshacer el envío durante diez segundos, enviar más tarde y darse de baja de boletines. Los mensajes con formato se ven como los mandaron, sin ejecutar nada, y las imágenes de internet no se cargan hasta que lo digas. El Dock enseña cuántos hay sin leer y avisa de los nuevos: al momento con la app abierta y cada quince minutos con ella cerrada. Outlook y Hotmail aún no: ya no dejan entrar con contraseña.
- **Contactos**: la gente de tu iPhone, de Google o de Nextcloud, sincronizada en los dos sentidos. Fichas con foto, teléfonos, correos, direcciones y fechas; listas a las que se arrastra a la gente, cumpleaños (salen también en Calendario), repetidos que se juntan en uno, importar y exportar `.vcf` y un código QR para pasar una ficha al móvil o llamar. En Correo salen sus fotos y se escriben sus direcciones solas.
- **Calendario nuevo**: eventos que se repiten (cambia uno, los siguientes o todos), avisos, lugar, invitados, notas y dirección web; se mueven y se alargan arrastrando, se dibujan en la semana, se copian los archivos `.ics` y ⌘Z deshace.
- **Recordatorios nueva**: Hoy, Programados, Todos, Con indicador y Completados; listas con color y símbolo, subtareas, notas, prioridad, repetición y aviso previo. Escribe «mañana a las 18:30» y te ofrece la fecha. Se ordenan y se cambian de lista arrastrando.
- **Fotos**, app nueva: tu biblioteca por años, meses y días, con favoritas, álbumes, vídeos, capturas y Recuerdos. Importa de la cámara, el móvil o una tarjeta sin repetir lo que ya tienes, y edita: luz, color, 9 filtros, recortar, enderezar y «Mejorar» de un clic. El original siempre se puede recuperar. Lee también las fotos HEIC del iPhone.
- **Cámara**: haz fotos, tiras de cuatro y vídeos con sonido, con 16 efectos que se ven en directo, temporizador, ampliación, espejo y cuadrícula. También lee códigos QR: se conecta a la Wi-Fi, abre la web o guarda el código de verificación en Contraseñas. Las fotos van a Imágenes ▸ Cámara y los vídeos a Vídeos ▸ Cámara. La cámara se apaga al minimizar la ventana o bloquear la pantalla. No admite aún las cámaras de cinta (MIPI) de algunas placas ARM.
- **Contraseñas**: guarda claves y códigos de verificación (los de seis cifras que cambian cada 30 segundos), cifrados en el llavero. Se abre con la huella o con tu contraseña y se cierra sola al dejarla quieta o al bloquear la pantalla. Crea contraseñas seguras, avisa de las fáciles de adivinar, repetidas o filtradas, enseña las de tus redes Wi-Fi con su código QR, trae las de Firefox y archivos CSV, y lee los códigos QR de la pantalla. Lo eliminado se conserva 30 días. No rellena aún los formularios de las webs.
- **Copias de seguridad** en un disco externo (Ajustes ▸ General): se hacen solas cada hora y solo guardan lo que cambia. En la app nueva vuelves atrás en el tiempo, carpeta a carpeta, y recuperas archivos borrados o versiones antiguas; lo que se sustituye va a la papelera. También en Archivos, con el botón derecho ▸ «Versiones anteriores…», y en la barra de menús.
- **Copias de seguridad cifradas**: al preparar el disco se puede proteger con contraseña (LUKS). Al conectarlo la pide una vez y, si quieres, la recuerda en el llavero.
- **WordCraft, GridCraft, PdfCraft y LightCraft de serie**: documentos, hojas de cálculo, PDF y fotos RAW, en castellano y abriendo sus archivos con doble clic. Se instalan solas con el primer internet (418 MB; 1,25 GB en disco). Son de otros autores y están en versión preliminar: guarda copia de lo importante.
- **opencode de serie**: un ayudante de programación con inteligencia artificial que trabaja en la Terminal. Está en Aplicaciones, o escribe `opencode` dentro de la carpeta de tu proyecto. Sin cuenta usa un modelo gratuito de sus autores, en internet: lo que le enseñes sale del equipo. Con `/connect` se elige otro. Se puede quitar.

### Escritorio y ventanas
- **La barra de menús se adapta a cualquier app**: Firefox y los programas GTK y Qt enseñan arriba sus propios menús, con sus atajos. Los que no los publican (Chromium, Electron) tienen unos que funcionan. Se manejan con flechas, letras, Intro y Esc.
- **Semáforo, esquinas redondas y sombra en las ventanas de cualquier programa**, instales el que instales, con las mismas animaciones que las de BC. Es el modo sin Hyprland (máquinas virtuales y gráficas antiguas); en Hyprland, por ahora, solo las esquinas y la sombra.
- **Botón verde como en macOS**: deja el puntero encima y sale el menú para colocar la ventana, en cualquier app; se va solo al apartarlo. Un clic amplía la ventana hasta el Dock (antes pasaba por debajo y tapaba la barra de estado), también en una segunda pantalla.
- **⌘ funciona en todas las apps**: ⌘C, ⌘V, ⌘A, ⌘S… llegan a la app al pulsarlos y se repiten si los mantienes. En los programas GTK (Mousepad y otros) escribían la letra. Es el modo sin Hyprland; en Hyprland ya era así.
- **Nada de negro entre pantallas**: tu fondo se queda puesto al entrar, al cerrar sesión, al reiniciar y al apagar, y lo demás aparece y se va encima. Antes la pantalla se quedaba en negro unos segundos. (Con Hyprland, al entrar, puede verse un instante un fondo azul oscuro.)
- **Entrada al escritorio**: tu fondo desde el primer instante, sin la pantalla oscura con el logo; la barra baja y el Dock sube.
- **Cerrar sesión, reiniciar y apagar, como en macOS**: primero se cierran las apps y, si una tiene algo sin guardar, pregunta y se espera a tu respuesta. El botón de encendido del equipo saca el mismo diálogo.
- **Todo entra y sale con su transición**: textos que cambian, fotos, listas, botones, buscadores, paneles, menús, fichas y el paso de claro a oscuro. Cada app, cada página de Ajustes y cada panel se ha recorrido fotograma a fotograma, con ratón y teclado, buscando lo que cambiaba en un solo fotograma.
- **Efecto genio rehecho**: la ventana se curva, se estira hasta el Dock y acaba siendo su miniatura, con bordes suaves. Va en todos los equipos, también en máquinas virtuales sin 3D; ya no se corta en gráficas lentas (GT 710 y similares), sale en el monitor de la ventana y funciona con el Dock a un lado. Al pulsar el icono de una app minimizada, vuelve con el mismo efecto.
- **Menú del Dock como el de macOS**: las ventanas de la app, «Ventana nueva», «Opciones» (mantener en el Dock, mostrar en Archivos), «Mostrar todas las ventanas», «Ocultar» y «Salir».
- **Menús como los de macOS**: se manejan con flechas, letras, Intro y Esc; en Ajustes se puede pulsar, arrastrar hasta la opción y soltar; y al ir en diagonal hacia un submenú ya no se cierra.
- **Los avisos llevan a su app**: al pulsarlo se abre (o se trae) quien lo mandó y el globo rojo del Dock baja. Salen los botones que pone cada app («Responder», «Posponer»…), una descarga actualiza su aviso en vez de repetirlo, la app puede retirarlo, y con el puntero encima no se va.
- **Los avisos se quitan deslizándolos** a la derecha, con el ratón o con dos dedos, y los demás suben a ocupar su sitio.
- **Punteros nuevos**, dibujados desde cero: flecha de puntas redondeadas, guante blanco, flechas de cambiar tamaño, «puf» al soltar un icono fuera del Dock… Tamaño y colores en Ajustes ▸ Accesibilidad ▸ Puntero.
- **Las ventanas nacen a la medida de tu pantalla**: ninguna sale más alta que el sitio entre la barra de menús y el Dock (en un portátil, Correo y Fotos quedaban por debajo).
- **La ventana de delante sigue en color con un menú o Spotlight abiertos**, también en las apps de BC y en la Terminal. Y una ventana nueva sale en cascada, no justo encima de la anterior.
- **«Abrir» y «Guardar como» son de su app**: la barra de menús sigue con ella y el Dock no enseña un icono de más. Solo se pueden cerrar, como en macOS.
- **Mission Control enseña cada ventana de verdad**: en un equipo lento, una miniatura podía salir con el propio Mission Control dentro. Y arriba, la miniatura de cada escritorio enseña sus ventanas, no un icono.
- **Mission Control más limpio** en equipos sin aceleración y máquinas virtuales: cada miniatura es solo la ventana, con sus esquinas redondas, y ya no salen tarjetas negras al abrirlo. Las que están tapadas por otras o se salen de la pantalla se ven enteras.
- **Cambiar de fondo**: el nuevo entra con un fundido (con aceleración gráfica).
- **Buscar es fluido**: en Spotlight, Correo, Calendario, Monitor de Actividad, Archivos y Emoji, lo que no coincide se apaga y lo demás se desliza a su sitio, en vez de rehacerse la lista con cada letra.
- **Globos** (calendario nuevo, información…): van pegados a lo que señalan aunque se esté moviendo.
- **Iconos y miniaturas** que tardan un instante en cargar aparecen con un fundido.
- **Los textos grises de los campos** («Buscar», «Contraseña»…) se apagan al escribir y vuelven fundidos; al vaciar un campo con Esc, lo escrito también se apaga.
- **Preguntas de los programas GTK** («¿Guardar los cambios?») con el aspecto de los avisos de macOS.
- Las apps sin icono propio salen con una baldosa del mismo estilo que las demás.

### Archivos
- **Guardar, como en macOS** (actualización del 29-12-2026, `sudo bc-actualizar`): al guardar en WordCraft, GridCraft, PdfCraft, LightCraft o cualquier otra app salía una ventana que parecía el gestor de archivos. Ahora sale un panel pequeño centrado sobre la app, con el nombre ya seleccionado, etiquetas de color, ubicación y formato. La flecha ⌄ lo abre entero, con las carpetas y la búsqueda, y se acuerda de cómo lo dejaste.
- **Copiar y mover, en segundo plano**: llevar algo grande a un USB o a otro disco ya no deja parada la ventana (ni el escritorio). Se ve cuánto va, cuánto queda y se puede cancelar, y nunca deja medio archivo. Si no cabe, o si el disco no admite archivos tan grandes, lo dice antes de empezar. Igual al comprimir, descomprimir, eliminar y vaciar la Papelera; y si cierras Archivos, la copia acaba y avisa.
- **Archivos, más Finder**: Intro cambia el nombre en su sitio (⌘O o ⌘↓ abren), varios archivos se renombran a la vez con un ejemplo a la vista, ⌘Z deshace (mover, copiar, renombrar, papelera), ⇧⌘G «Ir a la carpeta», ⇧⌘. enseña los ocultos, y al mantener un archivo sobre una carpeta esta se abre para soltarlo dentro.
- **Archivos**: ⌘Z deshace también lo pegado; al llevar algo junto al borde de una carpeta, esta avanza sola; arrastrar deprisa un archivo ya no mueve la carpeta; y dentro de un USB la ruta empieza en la unidad.
- **Archivos**: el nombre se edita en una caja que crece con lo que escribes, y lo que sueltas en una carpeta se desvanece en ella.
- **Obtener información** de una carpeta sale al momento y cuenta todo lo que hay dentro (antes se paraba en 20.000 archivos).
- **Mover un archivo a otro disco** conserva su fecha y sus etiquetas.
- **Textos largos en Vista rápida**: se abren al instante.
- **Textos largos en Vista previa**: se abren al instante, y ya se puede seleccionar (arrastrar, doble y triple clic, ⌘A) y copiar.
- **Vista previa**: pellizca para ampliar justo donde están los dedos (o Ctrl y la rueda).
- **Vista previa**: la barra lateral baja sola hasta la foto que abres (en carpetas grandes se quedaba en la primera).

### Sistema y Ajustes
- **Dictado sin internet**: escribe con la voz en cualquier app. Se activa en Ajustes ▸ Teclado ▸ Dictado (descarga el idioma una vez, unos 40 MB) y se empieza pulsando **Control dos veces**, con Súper+F5, en Edición ▸ Empezar a dictar o con el micrófono del Asistente. La voz se reconoce en tu equipo: no se envía ni se guarda. Puntuación automática, cifras, horas, teléfonos y fechas bien escritos, signos hablados y siete idiomas: español, catalán, inglés, francés, italiano, portugués y alemán. Se para solo si dejas de hablar.
- **Tiempo de uso**: Ajustes ▸ Tiempo de uso enseña cuánto usas cada app, por semanas y por horas, los avisos que recibes y las veces que vuelves al equipo. Pon límites diarios a una app o a una categoría entera (distintos cada día, si quieres), un tiempo de inactividad por la noche y las apps que funcionan siempre. Cinco minutos antes llega un aviso; al acabarse el tiempo, la ventana se tapa y puedes pedir un minuto, quince o el resto del día. Con un código de cuatro cifras, solo quien lo sepa puede saltárselo. Los lunes, un resumen de la semana. Viene apagado y nada sale del equipo.
- **Cuentas de internet** (Ajustes): añade iCloud, Google, Nextcloud o cualquier servidor CalDAV y su correo, sus contactos y sus calendarios salen en sus apps, en los widgets y en los avisos, sincronizados en los dos sentidos. Sin conexión se trabaja igual y los cambios suben después. La contraseña se guarda cifrada en el llavero, que se abre solo al entrar. Los recordatorios se sincronizan con Nextcloud y CalDAV; Apple y Google no los abren a otros equipos.
- **Impresoras** (Ajustes ▸ Impresoras): encuentra las de tu red y las USB, y se añaden con un clic, sin controladores en casi todas. **Ctrl+P** en Archivos, Vista previa y Notas abre la hoja de imprimir: vista previa, copias, páginas, blanco y negro, doble cara, papel y «Guardar como PDF».
- **VPN** (Ajustes ▸ VPN): se añade con el archivo del trabajo o del proveedor, de WireGuard (`.conf`) u OpenVPN (`.ovpn`), y se conecta también desde la barra de menús.
- **Cortafuegos** (Ajustes ▸ Red ▸ Cortafuegos): ya venía activo; ahora se ve y se elige qué puede entrar: envío cercano, acceso remoto, puertos, bloquear todo o modo oculto. Si escribiste tus propias reglas, no se tocan.
- **Turno de noche**: la pantalla pasa a tonos cálidos del atardecer al amanecer o a las horas que elijas, con la temperatura a tu gusto (Ajustes ▸ Pantallas). Los negros siguen siendo negros y no gasta gráfica. En máquinas virtuales, donde no se puede cambiar el color de la pantalla, sigue siendo un velo ámbar.
- **Volumen de cada app** en el Centro de control ▸ Sonido y en Ajustes ▸ Sonido; un clic en su icono la silencia.
- **Spotlight** no se para al escribir y pone primero lo que se llama como lo que buscas («aj» → Ajustes del Sistema).
- **Spotlight** ofrece siempre «Buscar en internet» con lo que has escrito; sin resultados se quedaba mudo. Ya no enseña utilidades técnicas («lstopo»).
- **Actualizar con el disco casi lleno**: `bc-actualizar` libera sitio antes de empezar y, si no llega, lo dice claro en vez de fallar a medias («Failure writing output to destination»).
- **Máquinas virtuales**: al ampliar el disco en VirtualBox, BC OS usa solo el espacio nuevo al arrancar. En equipos reales no se toca ninguna partición.
- **Bloq Mayús** se avisa en los campos de contraseña, y lo que eliges en un menú parpadea antes de cerrarse.

### Más rápido y más nítido
- **Las apps se abren un 21 % antes de media** que en la 0.9.33 (Calculadora −33 %, Vista previa −30 %, Ajustes −26 %) y el escritorio entra un 23 % antes. Cada una carga solo lo que enseña y el resto llega al usarlo.
- **Ventanas más fluidas al cambiar de tamaño**, y Calendario, Aplicaciones y Mission Control sin tirones: con un cuarto de un núcleo, la vista de año pasa de 125 a 18 ms y abrir Aplicaciones de 118 a 16 ms.
- **Cambiar el tamaño de las ventanas** es más fluido en todas las apps y ya no da tirones en Tienda ni en Ajustes.
- Ninguna app vuelve a leer el fondo de pantalla entero para saber su color: se guarda una miniatura.
- **El login sale antes al arrancar**: la animación de arranque se caía al despedirse y su volcado lo retrasaba.
- **Todo con los píxeles exactos de la pantalla** (125 %, 150 % y Retina): cristal, iconos, miniaturas, carátulas y fondos. Los iconos de terceros ya no salen con dientes de sierra.
- **Líneas y bordes nítidos en todas las pantallas**: ninguno cae ya a medio píxel.

## Correcciones
- **Guardar en cualquier app** (actualización del 29-12-2026): el panel podía quedarse detrás de la app o sin teclado, y seguir abierto al cerrarla. Ahora va siempre delante de su ventana, también a pantalla completa, y se cierra con ella.
- **LibreOffice, GIMP, Mousepad y otras apps GTK 3** abrían su propio diálogo, distinto al del sistema; ahora usan el de BC OS, con las opciones que añade cada una (guardar con contraseña, compresión, codificación).
- **LibreOffice y GIMP** salían sin semáforo, sin esquinas redondas y sin sombra en el escritorio sin 3D (el de VirtualBox). Ya los llevan, como las demás ventanas.
- **La sombra de las ventanas** acababa por abajo en una línea visible sobre fondos claros; ahora se funde.
- **Guardar justo después de actualizar** ya no falla: antes el servicio seguía buscando el programa anterior hasta cerrar la sesión.
- **Actualizar mientras BC OS instala algo** (las apps de serie en un equipo recién estrenado, la Tienda): `bc-actualizar` se rendía con «no se pudo bloquear la base de datos». Ahora espera su turno y sigue solo; igual la Tienda. Si un corte de luz dejó una instalación a medias, también lo arregla.
- **Archivo ▸ Guardar como… y Nuevo**, en la barra de menús, funcionan en WordCraft y GridCraft; LightCraft enseña los suyos: Nuevo álbum… e Importar fotos….
- **Al agrandar una ventana** ya no quedan franjas de la imagen anterior.
- **Actualizar en ARM64** (Mac con VirtualBox): la actualización se paraba con «ghostty: … existe en el sistema de archivos» y acababa diciendo «BC OS ya estaba al día». Ahora pasa, también desde versiones anteriores, y si algún día no se puede actualizar lo dice claro.
- **Más firme**: un probador automático ha usado cada app miles de veces. Correo ya no se cierra al escribir a quién va un mensaje, ni Fotos al recortar o cambiar de sección; un segundo Intro en una hoja que se cierra ya no repite la acción (borrar, instalar, restaurar), y ninguna app se queda viva sin ventana al cerrarla.
- **Al cerrar un menú o un panel ya no hay un parpadeo**, y Esc e Intro responden siempre en el diálogo de apagar.
- **Instalar**: la sesión de prueba ya no se bloquea ni se duerme mientras el instalador trabaja (a los diez minutos salía la pantalla de bloqueo), y tu nombre completo llega a tu cuenta: salía el de usuario. Un disco externo enchufado ya no se monta solo y se puede elegir para instalar. Si algo falla, el registro dice qué orden fue.
- **Del menú de arranque al logotipo**, sin texto técnico entre medias. También en los equipos ya instalados, al actualizar.
- **`bc-actualizar`** aplicaba a medias lo nuevo del arranque, sin avisar: ya lo hace todo.
- **Equipos muy lentos**: al arrancar sale siempre el logotipo de BC OS; podía salir un fondo gris con tres puntos.
- **Arranca antes**: algunos equipos esperaban dos minutos, sin decir nada, a una red que ya estaba lista. Y ya no asoma texto del núcleo antes del logotipo.
- **Tu carpeta personal, limpia**: el registro de la sesión (`bc-session.log`) ya no sale en Inicio; está en `~/.local/state/bc/`.
- **La pantalla de inicio de sesión escribe con tu teclado**: usaba siempre el de Estados Unidos, así que una contraseña con «-», «ñ» o «@» no entraba aunque estuviera bien escrita. Ahora usa el que elegiste al instalar o en Ajustes ▸ Teclado.
- **Disco cifrado**: al arrancar, la pantalla no decía que esperaba la contraseña (se quedaba el logotipo, quieto). Ahora hay un campo como el del inicio de sesión, y avisa si no es correcta.
- **Correo sin parpadeo**: en equipos sin aceleración 3D (máquinas virtuales), al abrir un mensaje con diseño asomaba un instante en la esquina de la ventana, y lo seleccionado o encontrado podía salir fuera de su sitio.
- **Copias de seguridad**: la vista rápida (barra espaciadora) enseña el archivo guardado; salía vacía.
- **Buscar en Ayuda**: el menú crece con lo que encuentra; un resultado largo se salía por el lado.
- **Fotos**: lo que borras desaparece al momento y con su imagen, sin huecos grises al cambiar el tamaño de la cuadrícula; «Mejorar» funciona aunque la foto aún se esté abriendo.
- **Menús de Correo y Fotos**: si llega un mensaje o cambia la biblioteca con un menú abierto, lo que eliges se hace igual (no hacía nada).
- **VirtualBox en Mac (ARM64)**: BC OS lo reconoce como máquina virtual en todas partes. Ya no baja controladores de un equipo real en cada actualización, y al ampliar el disco usa el espacio nuevo.
- **Detalles**: los iconos de documento se distinguen sobre las filas del tema claro; «Editar widgets» ya no cae encima del Dock; la muestra de color del puntero y las marcas de selección de Ajustes se ven bien; en un sobremesa, la página de «Batería» se llama «Energía»; al buscar en Archivos, «Todo Inicio» o la carpeta en la que estás.
- **Centro de notificaciones**: el título se lee también con una ventana debajo.
- **Monitor de Actividad**: cada columna ordena por lo suyo («Tiempo de CPU» y «Usuario» ordenaban por CPU), otro clic le da la vuelta y los decimales llevan coma.
- **Centro de control**: sin Wi-Fi o Bluetooth en el equipo pone «No disponible», no «Activado».
- **Archivos**: duplicar algo con «%» en el nombre ya no cambia el nombre.
- **Monitor de Actividad** llama a cada app de BC por su nombre; antes salían todas como «bc-shell».
- **La sombra de una ventana deja pasar los clics**: la de detrás se puede pulsar aunque asome solo unos píxeles (antes, a menos de 32 px, el clic se perdía).
- **Ventanas ajenas**: se agarran también por dentro del borde para cambiarlas de tamaño, y al arrastrarlas hacia arriba no se meten bajo la barra de menús. Los menús con varios niveles ya no se quedan sin responder.
- **El puntero** cambia de forma en cuanto se cierra la ventana que tenía debajo; antes había que moverlo. En Vista previa, la miniatura elegida ya no empieza como un punto azul.
- **Los programas de terminal** (htop, opencode) y «Ayuda ▸ Atajos de teclado» se abren de verdad: salía una Terminal vacía.
- **Los widgets se quedan siempre igual de nítidos**, también con una ventana activa: ya no se apagan al pulsar en otra app.
- **Esquina de las fotos a escala 200 %** sin aceleración gráfica: ya no pierden una franja al repintarse la ventana (Vista previa y Fotos).
- Bordes limpios: las fotos ampliadas respetan la esquina redonda de la ventana, y se ha ido la raya de un píxel sin sombra a la derecha y debajo de todas las ventanas.
- Esc cierra el Centro de control y el de notificaciones, que no hacían caso.
- Si una carpeta cambia mientras la miras, se quedan lo elegido y las carpetas desplegadas.
- **Ajustes**: los menús desplegables se cierran al cambiar de página o de tamaño (se quedaban flotando) y la barra lateral ya no deja un hueco donde va tu cuenta.
- **Barra de título de Mousepad**: era una tira de 17 píxeles con los botones pegados al borde. Ahora mide y se ve como las demás, y el texto deja su margen.
- Los programas GTK abiertos cambian a claro u oscuro al momento, sin cerrarlos.
- «Copiar» en el menú de una terminal ya no corta el programa en marcha, «Zoom» ya no pone pantalla completa y «Ocultar» (⌘H) trae después todas las ventanas de la app.
- Mientras un menú de la barra está abierto, la ventana de delante sigue viéndose activa.
- **«Mostrar en la carpeta»** desde Firefox y otros programas abre esa carpeta con el archivo elegido (abría Inicio). También desde Fotos y el escritorio.
- **Vista previa, Calendario, Contactos, Correo y Contraseñas** se abren siempre desde Aplicaciones; sin el proceso preparado (equipos con poca memoria) no hacían nada.
- **Una gráfica virtual que no fuera la de VirtualBox devolvía una y otra vez al inicio de sesión.** Ahora BC OS prueba otras formas de encender la pantalla.
- **Notas**: la primera línea ya se ve como título desde la primera letra, y al pulsar Intro sigue con letra normal.
- **Fotos**: al pasar de una a otra, borrar o girar, se funden. **Vista previa**: girar una foto ya no da un salto al empezar.
- **La hora mundial del Reloj salía en blanco** con la última actualización, y Música podía hacerlo: ya se ven siempre.
- **Ajustes ▸ Accesibilidad**: con el puntero grande, las muestras ya no se salen de su tarjeta. **Vista previa**: el aviso de abajo se ensancha en vez de cambiar de tamaño de golpe.
- **La hora es la misma en todas partes**: Notas, Fotos, Archivos, Vista rápida, Copias de seguridad, Correo, el Reloj, el turno de noche y los avisos del Calendario siguen tu formato de 12 o 24 horas.
- **Mission Control** espera a tener el fondo desenfocado: en un equipo cargado abría con un color liso y el fondo salía de golpe.
- **Sin aceleración gráfica** (VirtualBox), los paneles de vidrio ya no encogen unos píxeles cuando el sistema baja la calidad para ir más fluido.
- Buscar en Ajustes nada más abrirlo, o abrir Música directamente en Canciones, podía dejar la ventana vacía.
- Vista previa, Correo, Fotos y Copias de seguridad ya no dejan errores en el registro.
- **La hora del bloqueo y del inicio de sesión** sigue tu formato de 12 o 24 horas (salía siempre en 24), y al cambiar de minuto se funde.

## Qué se ha verificado y cómo
**En cada cambio, solo y sin nadie delante**
- 47 grupos de pruebas, con la versión de Qt más antigua que admite BC OS (6.4) y con la que lleva (6.12). Abren todas las apps y paneles y fallan con cualquier aviso.
- El código del escritorio y de BC Core se compila además en un equipo ARM64 real (GitHub).
- Todos los textos están en castellano y en inglés: si falta uno, la prueba falla.

**Buscando fallos a propósito**
- Miles de clics, teclas y arrastres al azar en quince apps y el panel, con un vigilante de memoria: los fallos encontrados están corregidos y los mismos recorridos ya salen limpios.
- Un detector de «golpes» graba cada animación fotograma a fotograma y avisa de los saltos.
- Capturas de las apps, los paneles y las páginas de Ajustes, en claro y en oscuro.

**Actualizar**
- Una 0.9.32 ARM64 real (la imagen publicada, con su actualizador) actualizada contra los paquetes publicados: termina en «BC OS actualizado», sin archivos perdidos y con la base de datos limpia.

**Las dos ISO y los dos discos virtuales**, los mismos archivos que se descargan
- **Cada ISO se ha instalado sola en un disco vacío**, en una máquina virtual de su arquitectura (x86_64 y ARM64), y el sistema instalado pasa once comprobaciones: servicios, inicio de sesión y su teclado, arranque animado, versión, nombre completo, dependencias, dueños de los archivos, iconos, programas y ningún resto de la sesión de prueba. Cada disco virtual ha arrancado tal cual y pasa las mismas, con el uso de sus 64 GB en lugar del nombre completo.
- **Y a mano, con la ventana del instalador, las dos ISO**: arrancar, elegir disco, crear la cuenta, instalar, reiniciar, entrar con una contraseña con «ñ» y «-» y llegar al escritorio. La x86_64, con UEFI y el disco cifrado; la ARM64, con UEFI y sin cifrar. Arranque fotografiado cada segundo: del menú al logotipo, sin texto.
- **Los dos discos virtuales, en máquinas parecidas a las de VirtualBox** (disco SATA en x86_64; disco SCSI y pantalla de la UEFI, sin controlador, en ARM64): arrancar, entrar con `bc` y llegar al escritorio. No se han abierto en VirtualBox mismo, que aquí no se puede ejecutar.
- **Con construcciones anteriores del mismo día**, iguales salvo pequeños arreglos: x86_64 en un equipo antiguo sin UEFI (BIOS), ARM64 con el disco cifrado y la sesión de prueba 98 minutos sin tocarla, que ni se bloquea ni apaga la pantalla.
- Todo en máquinas virtuales: **la ISO de la @VERSION@ aún no se ha instalado en un PC real**.

**En equipos reales**
- La 0.9.33 está en uso en un PC (Intel, NVIDIA GT 710, Windows 10 en otro disco) y BC OS en VirtualBox sobre un Mac con Apple Silicon.

## Limitaciones conocidas
**Sin probar en equipos reales** (sí en máquina virtual o con pruebas automáticas):
- El relevo sin negro entre el inicio de sesión y el escritorio con varios monitores, y con Hyprland: ahí puede verse un instante un fondo azul oscuro.
- Cuentas reales de iCloud, Google, Yahoo y Nextcloud: Correo, Calendario y Contactos se han probado con servidores propios. Correo aún no admite Outlook ni Hotmail, que no dejan entrar con contraseña.
- Impresoras, VPN, cámara, huella y micrófono con aparatos de verdad.
- Copiar a memorias USB lentas y copias de seguridad en un disco USB físico: se han probado con discos USB virtuales.
- WordCraft, GridCraft, PdfCraft, LightCraft y opencode en un equipo ARM64 real (solo emulado).

**Con Hyprland** (el modo por defecto con gráfica de verdad):
- Las ventanas de otros programas llevan esquinas y sombra, pero no el semáforo ni sus menús en la barra. En el modo sin Hyprland, sí.

**De otros programas**
- Chromium, Electron y las apps Craft no publican sus menús: la barra enseña unos generales que funcionan.
- WordCraft, GridCraft, PdfCraft y LightCraft están en versión preliminar de sus autores y no admiten arrastrar archivos a su ventana. Ocupan 1,25 GB y por tamaño no van en la ISO: se instalan solas con internet.
- opencode está en inglés. Sin cuenta usa un modelo gratuito en internet: lo que le enseñes sale de tu equipo (`/connect` lo cambia).

**Por ahora no hay**
- Secure Boot: la ISO no va firmada y hay que apagarlo para arrancarla.
- Relleno automático de contraseñas en las webs.
- Papelera propia en cada USB: lo que tiras desde uno pasa a la papelera de tu equipo.
- Turno de noche por color real en máquinas virtuales: es un velo ámbar.
- Cámaras de cinta (MIPI) de algunas placas ARM.

## Versiones anteriores

<details>
<summary>Cambios de la 0.9.33</summary>

Abre las apps mucho antes, enseña los discos USB y arregla lo que fallaba en máquinas virtuales.

**Nuevo**
- **Fondo de serie nuevo: «Abismo»**, con el logo BC tallado en cristal, y otros nueve de la colección «Liquid Glass» (cinco oscuros y cinco claros, 4K). Quien no eligió fondo lo recibe al actualizar; quien eligió uno lo conserva.
- **Discos USB, tarjetas y CD**: se montan solos y salen en el escritorio y en Archivos ▸ Ubicaciones, con botón de expulsar. También las carpetas compartidas de la máquina virtual. Con la pantalla bloqueada no se monta nada, y los discos internos (el de Windows, por ejemplo) no se tocan.
- **Vista rápida como la de macOS**: un clic elige el archivo y Espacio lo enseña por encima de todas las ventanas, creciendo desde su icono. Flechas para pasar de uno a otro, ⌥Espacio a pantalla completa, y varios a la vez con su índice. Enseña imágenes, PDF, vídeo, audio, texto, código y carpetas, también en el escritorio.
- **El escritorio se maneja con el teclado**: flechas, Intro para renombrar, ⌘⌫ a la papelera y ⌘O para abrir.
- Avisa si se quita una unidad sin expulsarla, o si no se puede expulsar porque algo la está usando.
- **Aviso de disco casi lleno**, que abre Ajustes ▸ Almacenamiento; allí se vacía la Papelera y se borran los paquetes descargados viejos. La sesión de prueba de la ISO tiene más sitio (antes, 256 MB).
- **La dirección IP, a un clic**: al pulsar en Ethernet o Wi-Fi (barra de menús o Centro de control) salen la IP, la máscara, el router, el DNS y la dirección física; un clic en un dato lo copia. También en Ajustes ▸ Red.
- **Música con carátulas**: álbumes con portada grande (la del archivo o `cover.jpg`), página de cada disco con su orden de pistas, vista «Reproduciendo» a ventana completa y letra que avanza con la canción (archivo `.lrc` o la que lleve dentro).
- Arrastrar archivos entre unidades distintas los copia, como en macOS.

- **Inicio de sesión con tu fondo**, nítido como en la pantalla de bloqueo, y **con tu foto**: se elige en Ajustes ▸ Usuarios y sale también en el bloqueo y en Ajustes.
- **Iconos propios para Tienda y para el instalador**, y las carpetas con algo dentro asoman sus papeles.
- **Iconos tintados** con tu color de énfasis (Ajustes ▸ Aspecto ▸ Estilo de los iconos), y las apps de Flatpak y de terceros salen con la misma forma que las demás.
- **Las apps Qt ajenas** (VLC, qBittorrent, KeePassXC…) toman los colores, la letra y los controles de BC, en claro y en oscuro.
- **Todo con el teclado**: Tab recorre los botones e interruptores con un marco bien visible, y Espacio o Intro los pulsan. Los lectores de pantalla ya dicen sus nombres.
- **Carpetas y listas vacías** con su dibujo y qué hacer, en vez de una línea de texto.
- **`bc-diagnostico`**: un informe de arranque, apagado, gráfica, pantallas, vídeo y memoria, sin datos personales, para ver qué frena a un equipo.

**Más rápido**
- **Las actualizaciones bajan solo lo que cambia**: los fondos (48 MB) van en su propio paquete y lo que no cambia no se vuelve a descargar.
- **Archivos abre las carpetas grandes un 30 % antes** (1 560 elementos: de 39 a 27 ms el primer fotograma) y todas las listas largas reutilizan sus filas.
- **El escritorio ocupa menos** (de 24,6 a 20,3 MB) y se va leyendo del disco mientras escribes la contraseña.
- **El compositor se elige midiendo la gráfica** (0,4 s, una sola vez), no por su modelo.
- **Juegos y vídeos a pantalla completa** van directos a la pantalla, con frecuencia variable (FreeSync / G-Sync) si el monitor la tiene.
- **Instalaciones nuevas**: la copia usa todos los núcleos y el arranque lleva solo los controladores del equipo; «modo seguro» conserva la imagen completa.
- El microcódigo del procesador ya se aplica al arrancar (se descargaba, pero no se cargaba).
- **Las apps se abren entre 2 y 6 veces antes** (Archivos 111 → 38 ms, Ajustes 158 → 31, Calculadora 69 → 11).
- **Spotlight encuentra archivos al momento**: busca en un índice (de 1 a 9 ms con 104 000 archivos; antes recorría las carpetas en cada búsqueda y esperaba 220 ms), sin importar acentos ni mayúsculas y hasta 8 niveles de carpetas.
- **SSH apagado de serie** en instalaciones nuevas; se enciende en Ajustes ▸ General ▸ Envío cercano ▸ Acceso remoto, con contraseña. En los equipos ya instalados no cambia.
- **Imagen más ligera**: el antivirus y las herramientas de compilar (127 MB comprimidos) ya no vienen de serie; `yay` instala estas últimas la primera vez que hacen falta.
- **Dotfiles (bspwm)** es ahora un paquete aparte, `bc-dotfiles`, que se puede quitar.
- Actualizaciones con 6 descargas a la vez y limpieza automática de cachés viejas.
- **Spotlight en una sola tarjeta**: resultados y vista previa juntos, con la miniatura de cada foto en la lista.
- **Cristal más limpio**: las barras laterales y los paneles con texto difuminan mucho más lo de detrás (ya no se adivina el logo del fondo) y son menos grises en claro; el Dock claro deja ver más color y los widgets oscuros comparten el mismo tono.
- Centro de control con más contraste en claro y «Editar controles» del mismo cristal; Calendario con la rejilla más ligera; Bienvenida con fondo propio, sin el escritorio detrás.
- Las miniaturas se guardan en disco: de 51 a 0,24 ms cada una.
- Con una app abierta sin usar ya no se lanzan programas de fondo (33 → 0 en 45 s).
- Los botones de las ventanas de otros programas siguen a su ventana 25 veces antes.

**Arreglos**
- **Windows en otro disco**: si la placa no activa ese disco al arrancar (arranque rápido) y GRUB no lo ve, la entrada «Windows» ya no da error: BC OS le pide al firmware que lo abra y reinicia. También a mano: `sudo bc-ir-a-windows --reiniciar`.
- **Minimizar**: efecto genio también en gráficas lentas (GT 710 y similares) y miniaturas del Dock sin borde del fondo, con las esquinas redondas.
- **Vista rápida**: esquinas redondas limpias y un solo fondo para la barra y el contenido.
- **Inicio de sesión con varias pantallas**: la hora y la contraseña salían en el centro del conjunto, a un lado de la principal. Ahora van en la principal, y un clic en otra las lleva a ella.
- **Seguridad**: en las imágenes anteriores, parte de `/etc` y `/usr` no era de root, y una segunda cuenta del equipo habría podido cambiar el sistema. Corregido en la imagen; `sudo bc-actualizar` lo corrige en los equipos ya instalados.
- **Esquinas redondeadas también en los programas de otros** (Mousepad y demás apps GTK 3), también sin aceleración 3D.
- **Nada cortado**: las listas se desvanecen al llegar al borde en lugar de partir el texto; Spotlight se aparta si la vista previa no cabe; los nombres largos de Aplicaciones y las opciones de Ajustes pasan a dos líneas.
- **Menú de arranque nuevo**: negro, sobrio y a pantalla completa, en lugar del recuadro azul de 800×600. El logo queda a la misma altura en el menú, la animación de arranque y la entrada al escritorio.
- **Widgets nuevos y a tu tamaño**: Música (carátula, anterior, pausa y siguiente) y Fotos (de tu carpeta Imágenes). Clic derecho ▸ Pequeño, Mediano o Grande. Al arrastrarlos salen guías, encajan alineados y nunca quedan uno encima de otro.
- **Música se anuncia al sistema (MPRIS)**: el Centro de control, el widget, las teclas multimedia y los auriculares ya controlan la Música de BC, con su carátula.
- **Widgets**: Baterías mide lo que ocupan tus aparatos (sobraba un tercio), Recordatorios enseña tres en vez de uno y los que quedan tapados por una ventana dejan de trabajar.
- **Nombres del escritorio y barra de menús legibles** sobre fondos con rayas o muy claros: el velo se calcula para cada fondo.
- **Aplicaciones y Emoji a su medida**: el panel mide lo que ocupan las apps, no repite iconos si ya se ven todos y ninguna fila sale a medias. En Notas, la elegida lleva un amarillo más suave.
- La lista de Wi-Fi se busca también al abrirla desde la barra de menús (salía vacía).
- Las listas ya no tapan la esquina redondeada de la ventana.
- **Borde de las ventanas**: ya no deja ver el escritorio a través.
- **Redimensionar**: el puntero ya no desaparece justo en el borde, y la Terminal se puede coger desde todos sus bordes.
- **Liquid Glass más fiel y legible**: el cristal oscurece (o aclara) solo donde el fondo estorba al texto y conserva su color; el filo tiene luz direccional. Los widgets ya no se vuelven transparentes al abrir una ventana.
- **Apps Qt de otros** (VLC, KeePassXC…): marco de BC con semáforo y las cuatro esquinas redondeadas, sin necesitar 3D.
- **Minimizar y ampliar** ya funcionan en las apps que no son de BC (Mousepad, apps Qt) sin aceleración 3D.
- **Mousepad en oscuro**: el texto salía claro sobre blanco; ya se lee.
- **Animaciones a los Hz del monitor**: sin aceleración 3D iban siempre a 60 aunque la pantalla diera 75, 120 o 144. Mission Control dibuja hasta un 60 % menos por fotograma en pantallas grandes.
- **Los avisos responden al clic**: el gesto de deslizar se lo quedaba y no pasaba nada.
- **Aviso de actualizaciones**: al pulsarlo se abre la Terminal, pide la contraseña y actualiza.
- **Máquinas virtuales**: tras reiniciar, la pantalla de inicio usa la resolución que elegiste.
- **VirtualBox en Mac (ARM64): el kernel nuevo ya no deja el equipo sin pantalla.** Su pantalla depende de un módulo de BC OS que solo venía para el kernel de la imagen; ahora llega con cada actualización y, si para un kernel aún no lo hay, ese kernel espera.
- **VirtualBox**: portapapeles compartido, carpetas compartidas accesibles para tu usuario y ajuste al tamaño de la ventana, en ARM64 y x86_64 y en los tres escritorios.
- **Hyprland sin aceleración 3D** ya no devuelve al inicio de sesión: entra con sway y lo avisa.
- **bspwm**: iconos del escritorio más grandes, menús con la letra del sistema y, en pantallas con escala, las apps GTK y Firefox ya no salen con la letra diminuta.
- **bspwm**: los atajos vuelven solos si su programa se cierra. En VirtualBox para Mac, un aviso explica que el ⌘ izquierdo se lo queda VirtualBox.
- Mousepad ya no se queja de bibliotecas que faltan.

**Sin probar todavía en equipos reales**
- La elección de compositor por medida, el arranque solo con los controladores del equipo, la copia con todos los núcleos y la frecuencia variable.
- Los USB se han probado con un servicio de discos simulado; Hyprland, con fallos simulados; el portapapeles y las carpetas de VirtualBox, sin una máquina de VirtualBox.

</details>

<details>
<summary>Cambios de la 0.9.32</summary>

Pensada para instalar BC OS en un PC de verdad, junto a Windows. El instalador viene en la ISO; la entrada de Windows en el menú de arranque llega también al actualizar.

**Instalar junto a Windows**
- **Los demás discos no se tocan**: mientras se instala quedan en solo lectura y nada puede escribir en ellos.
- **Se ve qué disco es cuál**: «Contiene Windows», «Con datos» o «Vacío». Borrar un disco con Windows pide una confirmación aparte.
- **Windows 10 y 11 en el menú de arranque**, en equipos BIOS y UEFI. Se detectan sin montar sus discos.
- Avisa si Windows y BC OS arrancan en modos distintos (BIOS y UEFI): entonces no pueden compartir menú.
- El reloj ya no se descuadra al pasar de un sistema a otro.

**PCs antiguos y SSD**
- En equipos con BIOS, el disco usa tabla MBR con partición activa: algunas placas no arrancan discos GPT.
- TRIM semanal activado para los SSD.
- Menú de arranque: en equipos BIOS con 800×600 o menos se colgaba al abrir la consola, editar una entrada o arrancar otro sistema. Corregido, con las letras del tema que tocaban y las filas alineadas.
- El menú de arranque en BIOS ya no enseña «Arranque alternativo», que ahí no funcionaba.
- Si la instalación falla, se puede volver a intentar sin escribir otra vez la contraseña.

**Sin probar todavía en equipos reales**
- Comprobado en QEMU, en BIOS y en UEFI, con dos discos: BC OS se instala en uno y arranca sin servicios con fallo, y el disco de Windows queda idéntico byte a byte.
- Ese Windows era simulado: falta abrir uno de verdad desde el menú y probarlo en un PC real.

</details>

<details>
<summary>Cambios de la 0.9.31</summary>

El sistema por dentro, con lo que le conviene de [CachyOS](https://github.com/CachyOS/CachyOS-Settings), en ARM64 y x86_64.

**Más fluido**
- **Sonido con prioridad en tiempo real**: PipeWire no la tenía porque Arch ya no instala `rtkit` por su cuenta. Con corriente, la tarjeta de sonido Intel HDA no se apaga entre sonidos.
- **Memoria**: hasta 8 GB comprimidos (antes 4) y sin comprimir dos veces lo mismo.
- **Discos**: las copias grandes se escriben en tandas menores, y un USB guarda como mucho 16 MB pendientes, así que se expulsa enseguida.
- **Apagar y reiniciar**: un servicio que no responde se cierra a los 15 s, no a los 90.
- **Wi-Fi**: usa los canales y la potencia permitidos en tu país, según la zona horaria.
- **x86_64**: el planificador de CPU `scx_lavd` también se activa al actualizar (antes solo en imágenes nuevas), y los programas de Windows ya no sufren el freno de «split lock». En ARM64 no se puede: el núcleo de Arch ARM no trae `sched_ext`.

**Arreglos**
- Los ajustes de memoria y disco llegan con las actualizaciones; antes solo iban en la ISO. Si los has cambiado en `/etc`, se respetan.
- Instalador: el sistema instalado arranca con el mismo controlador gráfico de VirtualBox que la imagen.
- Mientras se instalan actualizaciones no se puede apagar ni suspender por accidente.

**Sin probar todavía en equipos reales**
- Comprobado en QEMU con un Arch limpio de cada arquitectura: los ajustes se aplican y no falla ningún servicio. Falta medir la mejora en equipos reales.

</details>

<details>
<summary>Cambios de la 0.9.30</summary>

El mayor cambio hasta ahora: casi todo el escritorio se ha rehecho con las medidas de macOS 27.

**Nuevo**
- **Asistente** (Súper+Alt+Espacio): pide recordatorios, avisos a una hora, temporizadores, cuentas, ajustes, apps y archivos. Todo se resuelve en el propio equipo, sin internet. De momento solo entiende español.
- **Envío cercano**: manda archivos a otros equipos de tu red desde Archivos ▸ Compartir, cifrados y sin pasar por internet. Usa el protocolo abierto de [LocalSend](https://localsend.org), así que también sirve con iPhone, Android, Windows y macOS (con su app gratuita). Recibir viene desactivado: Ajustes ▸ General ▸ Envío cercano.
- **Vista previa**: copiar el texto de una imagen (Texto en vivo), copiar o guardar al sujeto sin fondo, borrador de objetos y Recuerdos (pase con música). Todo en el equipo.
- **Huella y autorización**: ventana propia para instalar programas y cambiar el sistema, con el dedo (si hay lector compatible) o la contraseña. Las huellas se añaden en Ajustes ▸ Huella y contraseña.
- **Fondos «Invierno 2026»**: 20 fondos 4K nuevos de hielo, seda y luz, con el logo BC (Ajustes ▸ Fondo de pantalla).
- **Barra nueva en bspwm**: una sola barra flotante, redondeada y translúcida, con los escritorios a la izquierda, la fecha en el centro y el estado a la derecha.
- **Inglés completo**: textos, fechas, números y nombres de apps (Ajustes ▸ General ▸ Idioma y región). El español sigue siendo el idioma por defecto. El Asistente y los mensajes de las órdenes `bc-*` en la Terminal siguen solo en español.
- **«Novedades»**: tras actualizar se enseña una vez qué hay nuevo. Confeti al completar el último recordatorio.

**Rehecho como macOS 27**
- **Archivos**: barra de herramientas, vistas, agrupar, compartir, etiquetas, barra de ruta y de estado; barras laterales de borde a borde en todas las apps.
- **Calendario**: día, semana, mes y año, calendarios por colores, festivos de España, eventos de varios días y minicalendario.
- **Ajustes del Sistema**: barra lateral, General con subpáginas, Almacenamiento, Accesibilidad, Barra de menús, Aspecto y Pantallas.
- **Centro de control y Centro de notificaciones**: medidas nuevas y widgets de Tiempo y Baterías.
- **Aplicaciones**: sugerencias, categorías, lista o cuadrícula y desplazamiento continuo, con el escritorio nítido detrás.
- **Escritorio y Dock**: rejilla, orden y etiquetas; el Dock encoge si no cabe y enseña miniaturas de las ventanas minimizadas.
- **Terminal**: ventana, colores y pestañas como la de macOS.
- Mismos radios, filas y botones en todo el sistema.

**Más ligero**
- Cada fotograma cuesta 2,6 veces menos de media que en la 0.9.28 (2,83 → 1,11 ms): Aplicaciones 3,2 veces menos y Mission Control 2,5. Medido dibujando por software a 1920×1080.
- A cambio de las funciones nuevas, el escritorio usa 11 MB más de memoria (+7 %) y un 19 % más de CPU al arrancar.
- El cristal se dibuja en una sola capa.

**Arranque**
- El tema propio de GRUB ya se ve (antes caía al menú de texto) y llega también a la VDI, la ISO UEFI y las máquinas virtuales ARM64. systemd-boot queda en el menú como «Arranque alternativo».

**Arreglos**
- Reloj: las cifras del temporizador ya no se montan unas sobre otras.
- Música: lee título, artista y álbum del propio archivo (MP3, FLAC, OGG, Opus y M4A).
- Al entrar, el Wi-Fi ya no sale apagado unos segundos.
- Los auriculares, ratones y teclados salen con su icono en el widget de baterías.
- Calendario y Reloj enseñan el día y la hora de verdad también en avisos, Mission Control, Forzar salida y Organizador visual.
- La barra de menús y los nombres de los iconos se leen sobre fondos que mezclan claros y oscuros.
- Mission Control y la bienvenida enseñan tu fondo en las miniaturas, no siempre las dunas.
- En pantallas de doble densidad, los botones y avatares con degradado ya tienen el radio correcto.
- bspwm: si el compositor (picom) se cierra al empezar, se repite en el modo compatible; los iconos del escritorio ya no quedan debajo de la barra y el volumen ya no marca 0 % en español.
- Monitor, Notas, Calendario, Reloj y Música ya no montan botones en ventanas pequeñas.
- La versión de «Acerca de» es la correcta después de actualizar con `bc-actualizar`.

**Sin probar todavía en equipos reales**
- Lector de huellas, envío a un iPhone y todo lo nuevo sobre Hyprland con GPU real: se ha comprobado con pruebas automáticas y capturas, no en hardware.

</details>

<details>
<summary>Cambios de la 0.9.26 a la 0.9.28</summary>

**Ventanas y pantalla (pedido tras probar la 0.9.27)**
- Esquinas de las ventanas limpias: ya no asoma un brillo cuadrado por fuera del canto redondeado.
- Redimensionar desde las esquinas como en macOS: se coge aunque el puntero quede un poco fuera de la ventana.
- Botón verde (ampliar): la ventana ocupa la pantalla entera bajo la barra de menús, sin hueco a la derecha.
- Minimizar sin aceleración 3D (VirtualBox): la ventana se encoge y cae hacia el Dock en vez de desaparecer de golpe.
- «Como en un MacBook» usa la resolución Retina real y la escala de macOS (Air 13″: 2560 × 1664 que parece 1470 × 956): se ve del mismo tamaño que en el MacBook.

**Animaciones como macOS, el doble de suaves**
- Todas las animaciones usan los muelles de Apple (arrancan desde 0 y frenan suave) con las duraciones de macOS: se acabaron los «golpes» al abrir Mission Control, Launchpad, Spotlight, el Centro de control, menús, hojas, ventanas y notificaciones. Mayor salto entre fotogramas 2,1× menor de media; el primer fotograma, 5–8× más suave.
- Hyprland con los mismos muelles en ventanas, fundidos, capas y escritorios; bspwm (picom) con vsync y animaciones al abrir, cerrar y mover.
- El Dock rebota con gravedad (sube frenando, cae acelerando) como en macOS.

**Fondo nuevo por defecto: Dunas**
- Desierto claro de día, más profesional; la barra de menús usa texto oscuro sobre él.

**Núcleo tipo CachyOS (x86_64)**
- linux-zen y planificador scx_lavd (baja latencia con la CPU cargada; vuelve solo al normal si falla). Hyprland con prioridad de tiempo real.

**⌘ como en macOS**
- La tecla Comando (Súper) hace en todas las apps lo mismo que en macOS: ⌘C copiar, ⌘V pegar, ⌘X cortar, ⌘Z deshacer (⇧⌘Z rehacer), ⌘A todo, ⌘S guardar, ⌘F buscar, ⌘T pestaña, ⌘N ventana, ⌘O abrir, ⌘P imprimir, ⌘R recargar, ⌘L dirección, ⌘B/⌘I/⌘U negrita, cursiva y subrayado, ⌘+ y ⌘- zoom. Funciona en Firefox, apps GTK/Qt, Flatpak y las apps de BC OS, con Hyprland, sway y bspwm.
- En las terminales ⌘C/⌘V copian y pegan (como Terminal de macOS) sin interrumpir el programa.
- Los menús muestran ⌘ en vez de ⌃. Cambian de sitio: pantalla completa ⌃⌘F, Centro de control ⇧⌘C, notificaciones ⇧⌘N, historial del portapapeles ⇧⌘V; Aplicaciones con F4.

**Entorno bspwm**
- El escritorio de bspwm muestra los mismos iconos que BC OS (~/Escritorio) sobre el mismo fondo: doble clic abre, clic derecho da el menú y se pueden arrastrar.
- La barra (polybar) muestra la IP local junto al icono de la red (Wi-Fi o cable).
- Atajos de bspwm reordenados para dejar sitio a ⌘ (lista con Súper+F1).

**Fluidez (tirones en gráficas Intel)**
- La gráfica Intel ya no baja a ~300 MHz entre fotogramas: su frecuencia mínima sube a 500 MHz (servicio `bc-gpu-freq`). Es el arreglo que recomienda la wiki de Hyprland para los tirones y las caídas a 20–40 fps en gráficas Intel integradas.
- Sombras de las ventanas más ligeras en gráficas integradas (14 px en vez de 26), que era lo que más costaba. Con gráfica dedicada siguen grandes.
- Hyprland sin triple búfer automático: iba más fluido en la Intel HD 620.
- Sin animaciones dobles: Hyprland ya no funde los menús, Spotlight, Mission Control, avisos y demás capas que el escritorio anima por su cuenta.
- **Causa principal de los tirones, corregida:** en reposo, el escritorio a pantalla completa, la barra y el Dock se redibujaban enteros varias veces por segundo. Cada aviso del compositor, aunque no cambiara nada, hacía que Qt redibujara toda la superficie. Ahora esos avisos repetidos se descartan.
  - Medido en un compositor Wayland real: de ~2 redibujados por segundo por superficie a ninguno.
  - Spotlight, el Centro de control y los menús se siguen dibujando igual.
- El panel ya no reenvía a Hyprland la configuración entera de sus capas al abrir un menú. Cada envío hacía que se redibujaran el escritorio, la barra y el Dock.
- Sway (máquinas virtuales): consultas al compositor por su socket, sin lanzar `swaymsg`.
- El panel ya no lanza procesos desde el hilo que dibuja:
  - consulta a Hyprland por su socket;
  - volumen, red, Bluetooth, brillo y música, en un hilo aparte;
  - el widget de baterías ya no bloquea la interfaz hasta 1,5 s cada minuto.
- Los ajustes y los recordatorios solo se recargan si cambian de verdad.
- Nueva orden `bc-diagnostico-fps`: muestra cuántas veces por segundo dibuja cada parte del escritorio y si es el compositor quien lo provoca.

**Ghostty**
- Ghostty llega también a los equipos ya instalados con `sudo bc-actualizar`. En ARM64 se compila para BC OS y se publica en el repositorio [bc]; en x86_64 viene de Arch.
- Es la Terminal por defecto en equipos con gráfica de verdad (Hyprland), porque dibuja por GPU. Sin GPU sigue la Terminal de BC, más ligera.
- Ajustes ▸ General ▸ Terminal: Automática, Ghostty o Terminal de BC.

**Detalles de macOS**
- **Pila de Descargas en abanico**: con pocos archivos y el Dock abajo, la pila se abre en abanico curvado sobre su icono (como «Automático» en macOS); con muchos, en cuadrícula, ahora centrada sobre el icono.
- **Pilas en el escritorio**: menú del escritorio ▸ «Usar pilas» agrupa los archivos por tipo (Imágenes, PDF, Documentos, Otros). Un clic abre la pila en su sitio y los demás iconos se apartan.
- **Búsqueda en el menú Ayuda**: escribe y salen las órdenes de todos los menús de la app («Archivo ▸ Nueva carpeta»); Intro abre la primera.
- **Aplicaciones** con el escritorio desenfocado detrás.
- **Spotlight** se enciende con un resplandor suave del color de resalte al abrirse.
- **Vista rápida** se expande desde el icono del archivo y vuelve a él al cerrarse.
- **Galería de Archivos**: la miniatura seleccionada se centra deslizándose y crece; la vista previa entra con un fundido.
- **Mission Control** con viñeta: bordes más oscuros, como la profundidad de macOS.
- **Archivos**: barra de estado con elementos, selección y espacio libre; al entrar en una carpeta la vista se acerca con un zoom suave; la barra lateral se ensancha o se pliega arrastrando su borde; consejos (tooltips) al dejar el puntero en los botones.
- **Cuentagotas** en el selector de color: lupa con los píxeles ampliados y el código del color bajo el puntero.
- **Emoji y símbolos**: desplazamiento continuo por todas las categorías con la cabecera de cada una flotando arriba, translúcida; las pestañas siguen al desplazamiento.
- **Pantalla completa**: la barra de herramientas de las apps BC se oculta y baja deslizándose al llevar el puntero arriba.
- **Ventanas en cascada** (Hyprland): una ventana nueva que caería justo encima de otra se abre un poco más abajo y a la derecha.
- **Mission Control agrupado por app**, como macOS: las ventanas de una misma app quedan juntas.
- **Liquid Glass** con un brillo que sigue al puntero; materiales de ventana más fieles; hojas con el mismo aspecto en todas las apps.
- **Spotlight con vista previa** del resultado elegido; **HUD** de zoom en Vista previa; **diccionario** en Notas (consultar palabra).
- **Smart Zoom** (doble toque o doble clic) en Vista previa; **Dock redimensionable** arrastrando su separador; cursores de macOS.
- **Emojis en color** en todo el sistema (antes salían como contornos en blanco y negro).
- Los widgets del escritorio se atenúan cuando hay una ventana activa delante; el fondo animado se congela con una app a pantalla completa (ahorra CPU).
- Cifras tabulares en Calculadora y Monitor de Actividad: las columnas no «bailan».
- **Vaciar la Papelera** ya no congela el escritorio: se hace en segundo plano con una ventana de progreso de vidrio.
- Indicador giratorio de macOS (12 radios) en la Tienda y en el inicio de sesión; la barra de progreso de Música avanza sin saltos.
- **Inicio de sesión y bloqueo** más fluidos: la hora baja a su sitio y, un instante después, sube el usuario con la contraseña; con GPU, el fondo se asienta con un leve acercamiento. Al entrar, la hora sube, el panel baja y todo se funde. La sacudida de contraseña incorrecta es amortiguada, como en macOS.
- **Hojas y alertas**: el velo de detrás se aclara progresivamente hacia abajo.
- **Tienda**: deslizar hacia abajo una lista la recarga; el banner destacado ya no tapa el texto con el logotipo y su botón «Obtener» es blanco y legible.
- **Aplicaciones con páginas**, como el Launchpad: puntos abajo y una página por gesto de rueda o panel táctil.
- **Borrar apps desde Aplicaciones**: al mantener pulsado un icono, los iconos tiemblan y las apps Flatpak muestran ✕ (pide confirmación).
- **Exposé de app**: en el menú del Dock, «Mostrar todas las ventanas» abre Mission Control solo con las ventanas de esa app.
- **Organizador visual (Stage Manager)** con Hyprland: la app activa queda sola en el centro y las demás pasan a una tira a la izquierda, con su miniatura en perspectiva. Se activa en el Centro de control ▸ Editar controles.
- **Dock a la izquierda, abajo o a la derecha**: Ajustes ▸ Escritorio y Dock ▸ Posición en la pantalla. Los iconos quedan derechos y los widgets se apartan.
- El Dock rebota el icono de una app que pide atención (mensaje nuevo, descarga terminada…).
- Cursor de texto del color de acento con parpadeo suave en todos los campos.
- Ajustes del Sistema: la página nueva entra con un leve deslizamiento.
- Menús con los atajos en el orden de macOS (⌃⌥⇧⌘) y ⎋ para Esc.
- Buscadores de las apps con relieve hundido y anillo de foco del color de acento.
- Archivos ▸ Columnas como el Finder: todas las carpetas de la ruta y desplazamiento suave a la columna nueva.
- Sombra suave bajo los iconos del escritorio.
- Widget de fecha y Centro de notificaciones: muestran el próximo evento de hoy de Calendario (antes ponía siempre «Sin eventos hoy»).
- Widget de Recordatorios: solo los pendientes, como macOS (contaba también los hechos: «y 2 más» con uno solo), y caben dos filas.
- Notas: «Ayer» y el día de la semana en la lista, como macOS.
- Spotlight, Mission Control y el Organizador visual muestran un icono genérico si una app no trae el suyo (antes, un hueco).
- **Mostrar escritorio** como macOS (F11 o esquina activa): cada ventana se aparta deslizándose hacia el borde más cercano y deja asomar un filo; con F11 otra vez, o al pulsar una ventana o abrir otra, vuelven a su sitio.
- **Carpetas en Aplicaciones** como el Launchpad de macOS:
  - arrastra una app sobre otra para crear una carpeta con el nombre de su categoría, o sobre una carpeta para añadirla;
  - la carpeta se abre creciendo desde su icono, con el resto atenuado; pulsa su nombre para cambiarlo;
  - arrastra una app fuera de la carpeta abierta para sacarla. Con una sola app, la carpeta desaparece.
- **Mosaico al arrastrar** (Hyprland), como macOS: lleva una ventana al borde izquierdo o derecho para ocupar media pantalla, a una esquina para un cuarto o arriba para llenarla. Un marco translúcido muestra la zona y se desliza entre zonas; al soltar, la ventana se coloca. Al volver a arrastrarla recupera su tamaño. Se desactiva en Ajustes ▸ Escritorio y Dock.
- **Salvapantallas y fondo en movimiento**, como los fondos aéreos de macOS: tras unos minutos sin usar el equipo aparece tu fondo de pantalla acercándose y desplazándose muy despacio, con la hora; se quita al mover el ratón o pulsar una tecla. La pantalla de bloqueo también se mueve. Ajustes ▸ Fondo de pantalla ▸ Salvapantallas (tiempo, o «Nunca», y fondo en movimiento). Necesita aceleración gráfica.
- **Agita el ratón para localizar el puntero** (Hyprland), como macOS: unos vaivenes rápidos lo agrandan un momento y vuelve a su tamaño al parar. Se desactiva en Ajustes ▸ Aspecto.
- **Archivos**, más como el Finder:
  - vista Lista con triángulos ▸: despliega una carpeta para ver su contenido debajo, sangrado, sin entrar en ella (y las de dentro, igual);
  - panel de vista previa a la derecha en Iconos y Lista (Visualización ▸ Mostrar vista previa, Ctrl+Mayús+P) con la sección Información: dimensiones y, en las fotos de cámara, cámara, objetivo, exposición y fecha de la foto (EXIF). También en Columnas y Galería.
- **Arrastrar archivos** como en el Finder:
  - en Archivos (Iconos y Lista), arrastra un elemento a una carpeta, a un lugar de la barra lateral, a la barra de ruta o a la Papelera; el destino se resalta;
  - al soltar, el icono vuela encogiendo hasta el destino y este rebota; si no hay destino, vuelve a su sitio;
  - con ⌥ (Alt) o Ctrl se copia y el icono lleva la insignia verde «+»;
  - en el escritorio, suelta un icono sobre una carpeta para meterlo dentro, o sobre la Papelera del Dock: vuela hasta ella.
- **Diálogos Abrir y Guardar propios**, como los de macOS, en todas las apps (Firefox, apps GTK, Chromium y Electron, Flatpak):
  - barra lateral con Favoritos, ‹ ›, menú de la carpeta actual con las que la contienen, vistas Iconos y Lista y búsqueda;
  - lo que no se puede abrir sale atenuado; menú «Formato» con los tipos de archivo de la app;
  - al guardar: «Guardar como» con el nombre ya elegido sin la extensión, «Nueva carpeta», extensión añadida si falta y aviso «¿Quieres reemplazarlo?» si ya existe;
  - Intro acepta, Esc cancela; con varios archivos, Ctrl+clic.
- **Controles de macOS** nuevos:
  - popovers con flecha que apuntan al control, crecen desde la punta y se cierran al pulsar fuera o con Esc;
  - selector de color con rueda, brillo, colores rápidos y código hexadecimal;
  - selector de tipografías con búsqueda, cada familia escrita con su propia letra y vista previa;
  - campos numéricos con flechas ▲▼ (clic, mantener pulsado, teclado o rueda).
- **Calendario**: doble clic en un día abre «Evento nuevo» en un popover que apunta al día (título, hora con flechas o «todo el día», color). Al pulsar un evento se ven sus datos y se cambian la hora, el color o el título, o se elimina.
- **Notas**: botón «Aa» (Ctrl+T) para elegir el tipo de letra y el tamaño de las notas.
- **Archivos**: el botón de etiquetas abre un popover con los colores y «Quitar etiquetas».
- **App Reloj** nueva: Hora mundial con esferas analógicas (día o noche, diferencia horaria, + para añadir ciudades), Cronómetro con vueltas (la más rápida en verde y la más lenta en rojo) y Temporizador con anillo, flechas ▲▼, tiempos rápidos y aviso con sonido al terminar.
- **Iconos vivos**: en el Dock, Aplicaciones, el selector de apps y Spotlight, el Calendario muestra el día de hoy y el Reloj la hora con las manecillas en marcha (segundero en los iconos grandes).
- **Cursor de espera propio**: rueda azul animada (24 fotogramas) para «ocupado» y flecha con rueda pequeña para «cargando».
- **Instantáneas** tiene icono nuevo.
- **Tipografía como la de macOS**: el espacio entre letras cambia con el tamaño (letra pequeña más abierta, títulos más juntos) y los títulos grandes usan Inter Display, como SF Pro Display.
- **Color personalizado**: Ajustes ▸ Aspecto ▸ Color tiene una muestra multicolor que abre la rueda de color para elegir cualquier color de acento.
- **Efecto escala al minimizar**: Ajustes ▸ Escritorio y Dock ▸ «Al minimizar, usar»: efecto genio o efecto escala.
- Mission Control: los escritorios de arriba muestran sus ventanas en miniatura, cada ventana lleva el icono de su app debajo y los widgets e iconos del escritorio se funden al entrar.

**Arreglos**
- **VirtualBox en Mac (ARM64)**: si la gráfica virtual no carga, BC OS usa una pantalla de respaldo sobre el framebuffer de la UEFI (bc-efidrm) y el login y el escritorio arrancan igual. La gráfica de VirtualBox se carga antes y el login la espera hasta 20 s. Los mensajes de arranque salen en la pantalla.
  - Probado en QEMU ARM64 sin gráfica virtio (solo el framebuffer de la UEFI): el login aparece.
- Centro de control y Centro de notificaciones: los iconos del escritorio se funden debajo (sin desenfoque real asomaban entre los módulos).
- Ajustes ▸ Fondo de pantalla: las miniaturas cargan al instante (antes se leían los 46 fondos a tamaño completo), con esquinas redondeadas y anillo de selección como macOS.
- Ajustes: los iconos negros (Aspecto, Escritorio y Dock) llevan un filo claro en modo oscuro.
- El asistente de bienvenida cabe en pantallas pequeñas (800 × 600 de la UEFI): todo se reduce sin pisar los botones.
- **Menos trabajo en reposo**:
  - el escritorio, la papelera del Dock y Archivos vigilan las carpetas con inotify; antes se releían cada 4–5 s, y ahora Archivos se actualiza en vivo;
  - volumen y micrófono llegan por eventos de PipeWire (`pactl subscribe`); antes se lanzaban dos procesos cada 5 s;
  - el Reloj solo refresca rápido con el cronómetro en marcha y a la vista; las cifras ya no bailan (ancho fijo).
- Las apps fijadas en el Dock por su archivo «.desktop» (Calendario, Instantáneas…) ya no salen con el icono genérico.
- Animaciones revisadas fotograma a fotograma:
  - el Centro de notificaciones ya no cruza media pantalla al abrirse: entra desde la derecha;
  - la barra de capturas (⌘⇧5) tampoco cruza la pantalla;
  - el portapapeles y el lanzador ya no aparecen de golpe;
  - las animaciones de entrada siguen el nivel gráfico del equipo.
- El portapapeles tiene cristal como el resto de paneles.
- Con Hyprland, el menú del Dock (ir a una ventana, Ocultar, Salir) y «Escritorio siguiente» funcionan: antes no hacían nada.
- El aviso emergente ya no queda encimado al Centro de control.
- El widget de música del Centro de control vuelve a mostrar lo que suena.
- Al actualizar, los equipos con systemd-boot pasan una vez al GRUB de BC OS con su tema (UEFI x86_64 sin Secure Boot). Para evitarlo: `sudo touch /etc/bc/sin-grub`.
- `bc-actualizar` aplica sus novedades en la misma actualización, no en la siguiente.
- bspwm (Dotfiles): la fecha de la barra sale en castellano («mié 2 dic»), no en inglés.
- Los widgets del escritorio, el Centro de notificaciones y Calendario respetan la hora de las capturas de prueba.

</details>
