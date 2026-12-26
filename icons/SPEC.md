# SPEC — Pack de iconos BC OS (macOS minimal)

Fuente de verdad del pack. Versión 0.13.0 (añade `bc-opencode` a §7.14 y el fondo carbón a §7.4; 0.12.0: §3.14, cuentas y recordatorios; 0.11.0: §7.14, siete apps nuevas, y §3.13; 0.10.0: §3.12, seguridad, fotos, correo y cámara; 0.9.0: §7.13, BC-cursors; 0.8.0: §7.12, Tienda, Instalador y carpeta con contenido; 0.7.0: §3.11, símbolos de imagen, envío y asistente, y §7.11, app Asistente; 0.6.0: §3.10, Ajustes ▸ General; 0.5.0: §3.9, Centro de control y Ajustes; 0.4.0: §3.7, símbolos de barra lateral a 16 px, §3.8, Tiempo y Baterías, y §7.10, volumen común del Dock; 0.3.0: §7.8, iconos propios del Dock MacOS-Like, y §7.9, cursor de espera; 0.2.0: §7.7, capas de vidrio «Golden Gate»). La parte ejecutable vive en `icons/scripts/lib/spec.mjs` (constantes) y `icons/scripts/lint.mjs` (reglas): si algo de aquí cambia, cambia también allí. Todo icono nuevo debe pasar `npm run lint` sin errores ni avisos.

Originalidad: se capta la sensación de macOS (proporciones, suavidad, luz) sin copiar glifos de SF Symbols ni iconos de apps de Apple. Cada path es propio. Sin logo ni nombres de Apple.

## 1. Tipos de icono (`kind`) y estructura de carpetas

```
icons/src/<kind>/<categoría>/<nombre>.svg
```

| kind | Uso | viewBox | Color | Tamaños PNG |
|---|---|---|---|---|
| `symbolic` | UI: barra de menús, sidebar, toolbars, diálogos pequeños | `0 0 24 24` | `currentColor` | 16, 20, 24, 32, 48 |
| `color` | Diálogos grandes, carpetas, MIME, dispositivos | `0 0 48 48` | paleta fija (§6) | 16, 24, 32, 48, 64, 128, 256 |
| `app` | Dock, Launchpad, apps | `0 0 1024 1024` | paleta fija (§6, §7) | 16, 32, 64, 128, 256, 512, 1024 |

Categorías (`src/<kind>/<categoría>`), contexto Freedesktop y lote:

| categoría | contexto | etiqueta | lote |
|---|---|---|---|
| `navigation` | Actions | Navegación | A |
| `actions` | Actions | Acciones | A |
| `status` | Status | Barra de menús y estado | A |
| `dialogs` | Status | Diálogos | A (symbolic y color) |
| `apps` | Apps | Apps del sistema | B |
| `places` | Places | Lugares y carpetas | C |
| `mimetypes` | MimeTypes | Archivos y MIME | C |
| `devices` | Devices | Dispositivos | C |
| `emblems` | Emblems | Emblemas | C (symbolic y color) |

Una categoría puede existir en varios `kind` (p.ej. `places` en `color` y en `symbolic`). Una categoría nueva se añade en `spec.mjs` (`CATEGORIES`) y en esta tabla.

## 2. Naming (Freedesktop Icon Naming Specification)

- Regex: `^[a-z][a-z0-9]*(-[a-z0-9]+)*$`. Minúsculas, dígitos y guiones. Sin mayúsculas, espacios ni guiones bajos.
- Se usan los nombres estándar siempre que existan (`go-home`, `edit-copy`, `folder-documents`, `utilities-terminal`...). Si no existe el estándar, se elige un nombre descriptivo con el mismo patrón `contexto-objeto-estado`.
- `symbolic`: el archivo termina en `-symbolic.svg` (`go-home-symbolic.svg`). Los demás `kind` no llevan sufijo.
- Variante rellena (estado activo): `<nombre>-fill-symbolic.svg` (`go-home-fill-symbolic.svg`). Solo en symbolic y solo si existe la regular.
- Variante simplificada para 16 o 32 px: `<stem>@16.svg` / `<stem>@32.svg` (stem completo, junto al icono base). El build la usa solo para ese tamaño PNG. No se publican como SVG propio ni en el sprite.
- Estados numéricos: `battery-level-<0|20|40|60|80|100>[-charging]`, `network-wireless-signal-<none|weak|ok|excellent>` (0, 1, 2, 3 barras), `network-wireless-offline`, `audio-volume-<muted|low|medium|high>`.
- Cada icono base lleva entrada en `icons/meta.json` (§9).
- Texto visible en castellano (`es` en meta.json), nombres de archivo en inglés.

## 3. Iconos symbolic (UI)

### 3.1 Lienzo y rejilla
- Lienzo 24x24. Área viva 20x20 (de 2 a 22 en ambos ejes). Geometría (centro del trazo) dentro de `[2, 22]`; el lint tolera 0.5 por optical balance en arcos y diagonales. Por defecto el trazo queda dentro de `[1.25, 22.75]`.
- Keylines: círculo de Ø20 (centro 12,12, r=10), cuadrado 18x18 (3..21), horizontal 20x16 (2..22 x 4..20), vertical 16x20 (4..20 x 2..22). Un círculo de contenedor usa r=8.5 a 9; un cuadrado, 14 a 17 de lado; los cuadrados pequeños (tiles de grid), 6.
- Coordenadas en múltiplos de 0.5 (0.25 solo en radios internos). Los trazos horizontales y verticales principales caen en enteros o medios.

### 3.2 Trazo
- Raíz: `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">`. Sin `width`/`height`.
- Grosor único 1.5 (peso regular). El lint falla con cualquier otro valor salvo `stroke-width="1"` en detalles interiores diminutos (p.ej. el rayo dentro de la batería).
- Terminaciones y uniones redondeadas siempre. Ángulos agudos de punta (flechas, chevrons) a 45°; chevron: 6 de ancho x 12 de alto (brazos a 45°). Cabezas de flecha: brazos de 6.5 a 45°.
- Separación mínima entre trazos paralelos: 3 (centro a centro) para que a 16 px no se fundan; puntos: radio 0.9 a 1.3 (`<circle fill="currentColor" stroke="none">`); nunca trazos de longitud cero.
- Radios de esquina: rect de 14 a 17 de lado rx=2.5 a 3; rect pequeño rx=1.5 a 2; pills rx=altura/2. Esquinas continuas, no usar rx<1.
- Optical balance: círculos 0.25 más grandes que cuadrados equivalentes; los diagonales se acortan 0.5 respecto al eje; wifi y volumen se construyen con arcos concéntricos: wifi centro (12,19), radios 4/8/12, arco de ±45°; volumen centro de ondas (10.5,12), radios 3.5/6.5/9.5, arco de ±42°.
- Opacidad secundaria: 0.3 para partes "apagadas" (barras de wifi sin señal), 0.4 para relleno del nivel de batería cargando. El lint solo admite opacidad en 0.3 a 1.

### 3.3 Variante `fill`
- Misma silueta, el contorno principal con `fill="currentColor"` (el trazo se mantiene y redondea la silueta). Detalles interiores que no se pueden vaciar se omiten (monocromo: no hay "recortes"). Se usa en estados activos de sidebar (home, favoritos, bloqueo...) y control del estado activo.
- Para añadir una fracción rellena sobre un contorno (barra lateral activa) se superpone un path relleno.

### 3.4 Prohibido (lint)
`transform`, `style`, `class`, `id` (en symbolic), `data-*`, metadatos de editor (`sodipodi`, `inkscape`, `<metadata>`), `<style>`, `<filter>`, `<mask>`, `<use>`, `<image>`, `<text>`, `<title>`, colores fijos (`#hex`, `rgb()`), `fill`/`stroke` distintos de `currentColor`/`none`.

### 3.5 Hinting 16 / 32
Todos los symbolic deben verse nítidos a 16. Llevan `@16` obligatorio (el lint avisa si falta): `battery-level-*` (con y sin carga), `audio-volume-low|medium|high`, `network-wireless-signal-*`, `edit-find`, `weather-clear[-fill]`. Si a 16 un icono se empasta (separaciones < 3, más de 3 barras...), se añade `<stem>@16.svg` con la silueta simplificada. Ejemplos candidatos: baterías cargando, wifi. Los `@32` se reservan para iconos `color` y `app`.

### 3.6 Barra de menús (0.2.0)
Iconos de estado a la derecha de la barra, pensados para 16–18 px lógicos:
- `control-center`: interruptor encendido (pastilla llena 18×7, mando hueco r 1.75 por `evenodd`) sobre interruptor apagado (pastilla de contorno 16.5×5.5, mando lleno r 1.25). Separación vertical de 2 entre siluetas.
- `focus-moon[-fill]`: creciente = círculo (12,12) r 8.5 menos círculo (16.5,7.5) r 6.5. Más llena que `weather-clear-night` (dos radios 8) para no confundirse.
- `system-search`: lupa de lente r 7 en (10.5,10.5), mango de 45° hasta (20.5,20.5). `edit-find` sigue siendo la búsqueda dentro de una ventana.
- `menubar-overflow`: doble chevron a la izquierda (dos chevrons de §3.2 separados 5 en X).
- `media-now-playing`: forma de onda de cinco barras verticales separadas 4 (alturas 3, 10, 16, 7, 4).
- `network-wireless-offline`: arcos y punto a .3 y barra diagonal (4.5,4.5)→(19.5,19.5) a plena opacidad. Llevan `@16`: `control-center`, `system-search`, `network-wireless-offline`.

### 3.7 Símbolos de barra lateral y de vista (0.4.0)
Se pintan a 16 px, cada uno con su color, junto a texto de 13 px. A ese tamaño 1.5 unidades son 1 px, así que los trazos horizontales y verticales se centran en `0.75 + 1.5·k` (2.25, 3.75, 5.25, 6.75, 8.25, 9.75, 11.25, 12.75, 14.25, 15.75, 17.25, 18.75, 20.25, 21.75) y salen de 1 px exacto, sin medios tonos (excepción a los múltiplos de 0.5 de §3.1).
- Se aplica a: `user-home`, `user-desktop`, `folder`, `folder-*`, `user-trash`, `document-open`, `computer`, `laptop`, `drive-*`, `system-users`, `view-grid|list|sidebar|gallery`, `audio-note` y sus `-fill`.
- Alto común de 13.5 (5.25 a 18.75) para lo apaisado y 16.5 (3.75 a 20.25) para lo vertical. Ancho 19.5 (carpeta, escritorio, vídeo, disco) o 16.5 (casa, imagen, papelera).
- Un trazo vertical único no puede ir en x=12 (cae entre dos píxeles): va en 11.25 y el símbolo entero se centra ahí (`folder-download`).
- Nada de contornos menores de 3 px: el triángulo de `folder-videos` va relleno.

### 3.8 Tiempo y Baterías (0.4.0)
- `weather-*` son rellenos, para pintar en blanco sobre degradado a 16–28 px; hacen familia con `weather-clear-fill` y `weather-clear-night-fill`. Sin sufijo `-fill` porque no tienen variante de contorno. Nube baja (base en y=20) si asoma un astro detrás; nube alta (base en y=13.5) si cae algo. Entre astro y nube, hueco real de 1.4. `weather-windy` es de trazo.
- `laptop-fill`, `input-mouse-fill`, `input-keyboard-fill`, `audio-headphones-fill`, `phone-fill`, `input-gaming-fill`: siluetas macizas para el aro de batería (22 px). Los detalles son huecos reales (`evenodd`) de 1.5 a 2 de ancho; en esos casos la silueta va sin trazo y ampliada 0.75.

### 3.9 Centro de control y Ajustes (0.5.0)
Se pintan de 15 a 26 px, teñidos, sobre vidrio o sobre un círculo blanco.
- `audio-volume-<muted|low|medium|high>-fill`: el mismo altavoz macizo en los cuatro (`M3 9.5v5h3.2l4.3 3.8V5.7L6.2 9.5z`), para que no salte al cambiar de nivel. Ondas de §3.2 con centro en (11,12), 0.5 más a la derecha que en la variante regular, para separarlas de la masa. Los cuatro llevan `@16`, también con altavoz común.
- `audio-output`: sector macizo de ±32° con vértice en (12,12.75) y base concéntrica (r 8.75), dentro de dos anillos abiertos por abajo (r 4.75 hasta ±112°, r 8.75 hasta ±128°).
- `appearance`: círculo r 8.75, mitad derecha llena y disco central r 4.5 invertido.
- `brightness-low` y `brightness-high`: núcleo macizo r 2.75 con rayos de 1 (6 a 7), y r 3.75 con rayos de 2.5 (7.25 a 9.75). `display-brightness` sigue siendo el símbolo general.
- `desktop-dock`: pantalla de §3.7 con bandeja maciza 12×3.75; se distingue de `user-desktop`, que lleva una línea.
- `window-duplicate`: dos ventanas (trasera 15×10.5, delantera 13.5×10.5) con hueco de 3 entre trazos. `stage-manager`: ventana 13.5×13.5 con barra de título y tres miniaturas macizas 4.5×3.
- `sidebar-calendar`: hoja 16.5×16.5 con cabecera maciza y 3×2 puntos r 1.1.

### 3.10 Ajustes ▸ General (0.6.0)
Se pintan a 13–14 px en blanco sobre una loseta de color y a 30 px en la cabecera. Los detalles finos van macizos y los recortes sobre masa miden 1.7 o más de ancho.
- `preferences-accessibility`: círculo r 9.25 y figura de brazos abiertos en un solo arco, cabeza maciza r 1.6.
- `preferences-locale`: círculo r 9.25, un meridiano (elipse 4.25×9.25) y dos paralelos en y=8.75 y 15.25. `folder-remote` (red) lleva solo el ecuador.
- `software-update`: engranaje macizo de 8 dientes (raíz 7.9, punta 10.25) con flecha hacia arriba en hueco real (`evenodd`, asta de 2.8).
- `snapshots`: esfera maciza r 6.5 en (15,14.25) con manecillas en hueco y, aparte, un arco antihorario r 10 con punta de brazos 2.25. La flecha no forma la esfera ni la rodea entera (misma cautela que `bc-restore`, §7.8); la masa la distingue de `document-open-recent`.
- `login-items`: dos filas (y=7.5 y 16.5), la primera marcada y la segunda con aro r 2.75: lo que se abre y lo que no.
- `about-computer`: pantalla 16.5×12 rx 2.5 con «i» maciza (punto r 1.3, asta de 2.2) sobre la base de `laptop`, bajada 1.5.

Teselas de 20 px de la barra lateral de Ajustes (símbolo a 15–16 px):
- `emblem-system`: corona de 10 dientes (raíz 8.5, punta 10.5, hueco r 6.75), aro interior r 2.25 y cinco radios, uno vertical. `software-update` es el engranaje macizo; este, el calado.
- `network-wireless-signal-excellent-fill`: centro (12,18.75), tres arcos macizos de 2.4 de grueso (radios 5/9.25/13.5, ±43°) y punto r 1.9. `@16`: radios 5.25/9.75/14.25, ±39.5°.
- `battery-level-100-fill`: cuerpo macizo 18×11 rx 4 desde x=1.5 y polo de 1.5×5.5 separado 1.5 (llega a 22.5). `@16`: cuerpo de 12 de alto y polo de 6.

### 3.11 Imagen, envío y asistente (0.7.0)
Barras de herramientas, menús y ventanas emergentes, de 16 a 32 px. Trazos principales en la rejilla de §3.7; con una sola línea vertical, el símbolo se centra en x=11.25.
- `view-group`: dos grupos iguales; título de 7.5 de largo (y=3.75 y 14.25) y, debajo, tres teselas macizas 4.5×4.5 rx 1 separadas 3.
- `pan-up-down`: dos chevrons de 9×4.5 a 45° con vértices en y=4.5 y 19.5 y separación de 6. Más pequeños que `pan-up` y `pan-down` (12×6).
- `share`: caja en U de 15×10.5 (esquinas 3), sin labios arriba, y flecha de brazos 3.75 que sale por la abertura. `emblem-shared` conserva los labios; `document-send` es una bandeja baja.
- `nearby-share`: emisor macizo r 2.25 abajo a la izquierda, dos ondas concéntricas (r 6.5 y 11) y receptor en aro r 2.25 arriba a la derecha. El aro cuenta que alguien recibe; las ondas nunca rodean al emisor ni llevan triángulo.
- `live-text`: cuatro esquinas de visor (cuadrado de 18, radio 2.5) y tres líneas a 4.5 de separación, la última más corta.
- `subject-lift`: busto macizo (cabeza r 2.6, hombros de 9 de ancho) y contorno discontinuo de cinco tramos separado unos 3 de la silueta.
- `memories`: foto delantera de 16.5×12 con triángulo macizo y otra detrás girada 12°, de la que solo asoman el borde superior y el derecho. Sin flecha circular.
- `fingerprint`: tres arcos concéntricos (r 2.25, 5.25 y 8.25, centro (12,12)) con seis colas de distinto largo, algo curvadas. `@16`: dos arcos (r 4.5 y 9) y una línea central.
- `assistant`: núcleo macizo r 3.25, órbita r 8.5 abierta arriba a la derecha (de 82° a 368°) y destello de cuatro puntas r 4 en la abertura. Es la versión de trazo de `bc-assistant` (§7.11).
- `waveform`: cinco barras separadas 4.5, de alturas 4.5, 13.5, 7.5, 18 y 6 (dos picos, como dos sílabas). `media-now-playing` tiene un solo pico central.

### 3.12 Seguridad, fotos, correo y cámara (0.10.0)
Trazos principales en la rejilla de §3.7. Con una sola línea vertical, el símbolo se centra en x=11.25.
- **Escudo** (`security-ok`, `security-warning`, `firewall`): el mismo en los tres, 15×19 centrado en 11.25, con pico suave arriba. Solo cambia el signo.
- `network-vpn`: globo r 7.5 en (9.75, 9.75) abierto abajo a la derecha y candado macizo de 7.5×6.
- `firewall`: el escudo común con una llama maciza de 8.5×12 y una sola lengua a la izquierda. `@16`: llama de 7.5×10.5, con la punta en un píxel entero y al menos 1 px de aire hasta el escudo. Sin ladrillos.
- `hourglass`: tapas de 13.5, cuello de 2.5 y arena maciza abajo. `verification-code`: aro r 9 con el cuarto ya gastado al .3 y tres puntos r 1.3 (las cifras).
- **Sobre** (`mail-unread`, `mail-spam`): 19.5×13.5 rx 3 y solapa curva. En `mail-spam` se abre abajo a la derecha para un aspa de 6.
- **Flechas de correo:** asta en y=9.75 que baja con radio 6.75 hasta y=18.75, sin volver (así no se confunden con `edit-undo` y `edit-redo`). `mail-reply-all` añade un chevron a 5.25. `mail-forward` es el espejo.
- `mail-inbox`: bandeja con hueco y una hoja que entra. `mail-drafts`: hoja de `document-new` con lápiz. `mail-sent`: avión de papel simétrico respecto a la diagonal. `mail-archive`: caja con tapa. `mail-attachment`: clip vertical de cuatro líneas separadas 3 y 4.5.
- `compose`: cuadro de 15 abierto arriba a la derecha y lápiz de 3.4 de ancho; `document-edit` es el lápiz solo. En `@16`, el lápiz de `compose` y `mail-drafts` va macizo.
- `heart` y `flag`, con `-fill` de la misma silueta.
- `photo-adjust`: tres deslizadores verticales de tirador macizo r 2.75; `preferences-system` tiene dos, horizontales y de aro. `photo-filters`: tres círculos r 6; en `@16`, r 5.25 y solo se tocan.
- `crop`: dos escuadras de 15. `rotate-left`: foto vertical y arco antihorario. `flip-horizontal`: triángulos en espejo, el reflejado macizo, y eje discontinuo.
- `photo-album`: dos fotos rectas, sin girar (`memories` va girada y lleva triángulo). `camera-video`: cuerpo de 13.5×10.5 y objetivo en cuña. `camera-photo-fill`: la silueta de `camera-photo` con la lente en hueco (§3.8).
- `camera-timer`: cronómetro r 7.5 con corona. `record`: disco r 5.25 dentro de un aro r 9.
- No hay `time-machine`: el reloj con flecha hacia atrás es `document-revert`, y las copias, `snapshots`. Tampoco se usan nombres de Apple.

### 3.13 Copias, llave, QR, correo leído, varita y captura (0.11.0)
En la rejilla de §3.7.
- `backup`: disco de 12×13.5 rx 3 con visto y dos ecos en ángulo, separados 4.5 y 3 (una copia y sus versiones). Sin flecha ni reloj, que son `document-revert`, `snapshots` y la app `bc-backup`.
- `camera-switch`: cuerpo de cámara de 18×16.5 y, en lugar de la lente, dos flechas rectas opuestas de media punta.
- `qr-code`: tres localizadores de 6 con centro de 1.5 y módulos macizos en múltiplos de 1.5, sin redondear. Dibujo decorativo: no se puede escanear.
- `key`: llave horizontal, ojo r 5.25 y dos dientes desiguales hacia abajo.
- `mail-read`: el sobre de `mail-unread` abierto, con el mismo ancho y la misma solapa.
- `photo-enhance`: varita maciza de 3 en diagonal, que sube hacia la izquierda, y tres destellos de cuatro puntas (r 5.25, 3 y 2.75) con la forma del destello de `assistant`.
- `screenshot`: marco de selección de 15 discontinuo, con guiones y huecos en píxeles enteros a 16 px, y cruz de 6 en la esquina inferior derecha. Los guiones centrales y la cruz lo separan de `view-fullscreen`, `view-restore` y `crop`.
- Ya cubiertos, no duplicar: tiempo de uso es `hourglass`; correo no deseado, `mail-spam`; dictado, `audio-input-microphone` (botón) o `waveform` (escuchando).

### 3.14 Cuentas y Recordatorios (0.12.0)
Se pintan de 12 a 16 px, casi siempre en blanco sobre un círculo de color, y a 21 px en las teselas de cuentas. En la rejilla de §3.7. A 12 px solo se leen las masas y los huecos de 2 o más, así que cada símbolo lleva una parte maciza grande o un contorno con pocos trazos. Los glifos para listas van en `emblems`.
- **Hoja con anillas** (`calendar-today`, `calendar-schedule`): la misma en los dos, 16.5×15 con cabecera maciza y dos anillas de 2.25. `calendar-today`: un solo día macizo de 6×6, centrado. `calendar-schedule`: 3×2 puntos r 1.45 separados 4.5 (excepción al máximo de 1.3 de §3.2). `sidebar-calendar` no lleva anillas.
- `inbox-tray`: bandeja maciza de boca honda y dos líneas apiladas encima. `mail-inbox` va en contorno y con una hoja.
- `media-playlist-repeat`: dos tramos con esquina de 4.5 y puntas macizas de 4.5×6. `priority`: exclamación maciza de 3.8 que se estrecha hasta 2.5, punto r 1.95.
- `at-symbol`: anillo r 9 abierto abajo a la derecha y letra r 3.75. `mark-location`: gota de contorno con punto r 2.4.
- **Tapa maciza:** `gift` (tapa de 3.75 de alto), `briefcase` (solapa curva con cierre de 3), `education` (tablero en rombo; base y borla de trazo) y `pill` (mitad inferior).
- **Macizos enteros:** `pet`, `tools` (llave fija a 45°, simétrica respecto a x+y=24, boca de 3) y `fitness` (cuatro discos y barra de 1.5 que sobresale, centrados en y=11.25). En `restaurant` solo la hoja del cuchillo.
- **De contorno:** `book` (abierto, sin renglones), `cart` y `car` (de perfil, con ruedas macizas; de frente recuerda a otros sistemas).

## 4. Iconos color (48x48): diálogos, lugares, MIME, dispositivos

- Lienzo 48x48, área viva 3 a 45. Cuerpo principal centrado en (24,24), caben en 38x38 (silueta circular R=19, cuadrada hasta 36x36).
- Fondo: degradado lineal vertical (`gradientUnits="userSpaceOnUse"`, y1=4 arriba, y2=44 abajo) de la paleta §6 (tono claro arriba, tono oscuro abajo). Un solo `<linearGradient id>` por icono (ids permitidos en color y app).
- Sombra de contacto: `<ellipse cx="24" cy="42.6" rx="14" ry="2.2" fill="#000000" opacity=".16"/>` (solo si el icono "apoya" en una superficie: diálogos, dispositivos; las carpetas la llevan más ancha rx=17).
- Borde de luz: mismo path del cuerpo con `fill="none" stroke="#FFFFFF" stroke-opacity=".28" stroke-width="1"`.
- Glifo: blanco `#FFFFFF`, trazo 4.4 a 4.6, terminaciones redondeadas (equivale a 1.5 de UI x 3). Puntos r=2.4 a 2.5.
- Formas: info = círculo; aviso = triángulo con vértices redondeados (radio de esquina 5.5); error = octógono redondeado (radio 5); correcto = círculo; pregunta = círculo. Se distinguen por forma y color.
- Documentos MIME (lote C): hoja 30x38 con esquina doblada de 9 (radio 3), etiqueta de tipo (texto convertido en path, nunca `<text>`) o glifo blanco 4.4.
- Carpetas (lote C): silueta original en azul del sistema, degradado `#7CC0FF`→`#3B9BFF`→`#1E7BF0` (pestaña y delantera con tonos distintos), con el símbolo grabado en relieve (0.4.0): tres capas del mismo dibujo, filo de luz blanco .55 desplazado +0.8 en Y, hueco `#1565D0` de trazo 2.4 y fondo `#1E7BF0` de trazo 1.9 desplazado +0.45. Arista de luz en pestaña y cara delantera, penumbra abajo y sombra de contacto doble. Se escriben con `node scripts/authoring/folder-relief.mjs`; las `@16` conservan el símbolo blanco plano, que a ese tamaño se lee mejor.
- Colores solo de la paleta §6. MIME: el color del glifo identifica el tipo y no usa colores de estado: audio verde, código azul, vídeo violeta, paquete grafito; PDF conserva el rojo por convención universal.
- Octógono de error: lados rectos, esquinas redondeadas con `Q` de radio nominal 6 (color) o 2.2 (symbolic).
- Emblemas (`emblems`, color): insignia redonda que el gestor de archivos superpone en una esquina del icono. Halo `#000000` .12 r 19.5, aro blanco r 19 y disco r 16 con degradado de §6; glifo blanco 4.4. `emblem-symbolic-link` (alias): disco info `#6AA8FF`→`#1F63D6`, flecha que sube desde abajo a la izquierda y gira a la derecha (radio 6, punta de brazos 5 a 45°). `emblem-readonly` y `emblem-locked` (mismo dibujo): disco noche `#3A4660`→`#0B1220`, candado blanco (cuerpo 15×11.5 rx 3, arco 9 de ancho) con bocallave `#1B2742`. `@16`: sin halo, disco r 16.5, glifo 5–5.5 y sin bocallave. En symbolic, la misma metáfora a 1.5 (el candado añade un punto de bocallave r 1.1 para distinguirse de `system-lock-screen`).
- Documento genérico con extensión (`application-x-generic`): etiqueta grafito `#5E6A80` en la misma caja que la de PDF (13,27 22×10 rx 2.5) con «.» (r 1.3) y un trazo blanco 2.4 que representa la extensión; el shell puede rotular encima la extensión real. Imagen de disco (`application-x-cd-image`): documento con disco grafito (r 9, agujero real por `evenodd`) y un brillo blanco .8.
- Colores solo de la paleta §6. Se permiten `opacity`, `fill-opacity`, `stroke-opacity`, degradados lineales y radiales.

## 5. Resumen de reglas de formato (todos los kinds)

- SVG limpio, un solo `<svg>` raíz con `xmlns` y `viewBox`. Comentarios solo si llevan `lint-allow`.
- Sin `transform` (se calculan las coordenadas finales), sin `id` salvo gradientes (color/app) y sin metadatos.
- Elementos permitidos: `svg, defs, g, path, circle, ellipse, rect, line, polyline, polygon, linearGradient, radialGradient, stop`.
- Compatibilidad QtSvg (Qt 6.4): nada de filtros, máscaras, `<use>`, `<style>`, `mix-blend-mode`. Sombras = capas con opacidad.
- Excepciones de zona viva: `<!-- lint-allow: bounds <motivo> -->` en el SVG (queda justificado en el propio archivo).

## 6. Paleta (hex)

Tokens base de `docs/design/tokens.json`. Todo color en SVG color/app debe estar en esta lista (`PALETTE` en `spec.mjs`).

Neutros: `#FFFFFF` blanco, `#000000` solo para sombras, `#04111F` azul noche (marca), `#F5F5F7` blanco BC, `#0B1220` texto claro/negro azulado, `#1B2742`.

Semánticos (arriba / token / abajo):

| Rol | Claro | Token | Oscuro |
|---|---|---|---|
| info | `#6AA8FF` | `#2F7BFF` | `#1F63D6` |
| éxito | `#62E487` | `#30D158` | `#1FA84F` |
| aviso | `#FFCB72` | `#FFB340` | `#F29A1F` |
| peligro | `#FF8D85` | `#FF5F57` | `#E8453C` |
| pregunta | `#9BA6FF` | `#6B77F0` | `#4F5BDB` |
| carpeta | `#7CC0FF` | `#3B9BFF` | `#1E7BF0` (más `#1565D0` para sombras internas) |

Los iconos symbolic no llevan color: heredan `currentColor` del tema (`textPrimary`: oscuro `#F5F5F7`, claro `#0B1220`) y el acento del sistema en estados activos (`#2F7BFF` oscuro, `#0A64F0` claro) lo decide el shell.

## 7. Iconos de app (1024x1024)

### 7.1 Lienzo y forma
- Lienzo 1024x1024. Cuerpo 824x824 centrado: de (100,100) a (924,924). Margen 100 por lado (sombra y respiración).
- Forma: squircle de esquinas continuas, no un rect redondeado. Radio aparente 185, suavizado 0.6 (curva continua que arranca a 296 del vértice). Se genera con `node scripts/lib/geom.mjs squircle 824 185 0.6 100 100` (misma función `squircle()` de `scripts/lib/geom.mjs`). Variar tamaño o radio está prohibido; sin tocar los nodos a mano.
- El lint exige que el path con `fill="url(#bg)"` ocupe exactamente 100,100 a 924,924.

### 7.2 Capas (orden de dibujo, de abajo arriba). Plantilla: `icons/templates/app-template.svg`
1. Sombra difusa: squircle desplazado +28 en Y (`squircle(824,185,0.6,100,128)`), `fill #000000 fill-opacity .07` y `stroke #000000 stroke-opacity .05 stroke-width 36 stroke-linejoin round`.
2. Sombra de contacto: squircle desplazado +12 en Y (`...,100,112`), `fill #000000 fill-opacity .26`.
3. Cuerpo: squircle `fill="url(#bg)"`, degradado lineal vertical `userSpaceOnUse` de (512,100) a (512,924), color superior/inferior según §7.4.
4. Luz superior (una sola fuente): mismo path con `fill="url(#hl)"`, degradado blanco `stop-opacity .22` en y=100 a `0` en y=560.
5. Borde de luz: mismo path `fill="none" stroke="#FFFFFF" stroke-opacity=".14" stroke-width="3"`.
6. Glifo (§7.3).

Nada de texturas, ruido, reflejos duros ni skeuomorfismo. Nunca más de un highlight.

### 7.3 Glifo
- Zona segura: cuadrado de 520x520 centrado (252 a 772). Glifos anchos hasta 560. Todo el glifo en blanco `#FFFFFF` (o `#0B1220`/color de marca sobre fondos "papel").
- Trazos: grosor mínimo 56 en 1024 y 80 en `@16` (lo comprueba el lint; una excepción necesita `<!-- lint-allow: stroke motivo -->`). Grosor general 56 a 64 (equivale al 1.5 de UI x ~37), `stroke-linecap/linejoin="round"`. Secundario: mismo blanco con opacidad .7 (nunca menos de .55). Rellenos: formas llenas con esquinas redondeadas ≥ 24.
- Metáfora clara y única por app, sin texto (los textos, como los números del Calendario, se convierten a path).
- Hinting: a 16 y 32 px se publica `<stem>@16.svg`/`<stem>@32.svg` con el glifo simplificado (menos elementos, trazo mínimo 80 para @16, sin degradados sutiles).

### 7.4 Color de fondo por app (arriba → abajo)
Familia común de saturación/luminosidad: tono claro arriba (L≈72%), oscuro abajo (L≈45%), saturación media-alta. Solo estos pares:

| Color | Arriba | Abajo | Apps |
|---|---|---|---|
| azul | `#5CB0FF` | `#1B6FF0` | Archivos (`system-file-manager`), Instalador (`bc-installer`), Correo (`bc-mail`) |
| cian | `#67D3FF` | `#1A8CF2` | Navegador (`web-browser`), Vista previa (`multimedia-photo-viewer`) |
| teal | `#5BE0C8` | `#16A085` | Tienda (`gnome-software`), Instalar software (`system-software-install`) |
| grafito | `#B4BDCC` | `#5E6A80` | Configuración (`preferences-system`), Lanzador (`bc-launcher`), Contraseñas (`bc-passwords`) |
| verde | `#6BE591` | `#1FA84F` | Monitor de actividad (`utilities-system-monitor`) |
| noche | `#3A4660` | `#0B1220` | Terminal (`utilities-terminal`), Asistente (`bc-assistant`) |
| rojo | `#FF8F87` | `#E8453C` | Reloj (`preferences-system-time`), Calendario (`x-office-calendar`, copia `bc-calendar`) |
| naranja | `#FFA66B` | `#EB5B1E` | Recordatorios (`bc-reminders`); `#EB5B1E` es también el color de los operadores de la Calculadora |
| ámbar | `#FFD27D` | `#F29A1F` | Notas (`accessories-notes`) |
| violeta | `#B49CFF` | `#6B4FE0` | Restaurar instantáneas (`bc-restore`, para `bc-restaurar`), Tiempo de uso (`bc-screentime`) |
| índigo | `#8E9BFF` | `#3A45C4` | Editor (`accessories-text-editor`), Calculadora (`accessories-calculator`) |
| magenta | `#FF8FC2` | `#D6336C` | Mission Control (`bc-mission-control`), Música (`multimedia-audio-player`, copia `bc-music`) |
| papel | `#F5F5F7` | `#E4E9F2` | Calendario (`office-calendar`), Fotos (`bc-photos`) |
| plata | `#F5F5F7` | `#C3CCDB` | Papelera (`user-trash`, `user-trash-full`), Cámara (`bc-camera`) |
| niebla | `#E6EBF5` | `#A7B3CC` | Aplicaciones (`view-app-grid`, fondo claro) |
| turquesa | `#4FD8D8` | `#0B8A94` | Copias de seguridad (`bc-backup`); más azul que "teal" para no confundirse con la Tienda |
| arena | `#FFF1D6` | `#F2CF96` | Contactos (`bc-contacts`), fondo claro |
| carbón | `#2B2D34` | `#07080A` | opencode (`bc-opencode`); casi negro y sin brillo metálico, para no confundirse con Terminal |

Regla (lint, `MAX_FAMILIA`): como máximo tres apps por familia de color. Eran dos hasta la 0.11.0; se sube a tres porque quien viene de otro escritorio busca Correo en azul, Cámara en plata y Contraseñas en gris, y es peor cambiarles el color que repetirlo. A cambio, las apps que comparten familia deben distinguirse solo por la silueta del símbolo a 32 px. Un color nuevo se añade aquí y en `PALETTE` (`spec.mjs`).

**Fondos claros (papel, plata, niebla y arena).** El borde de luz blanco no se ve sobre ventanas claras, así que en estos fondos se sustituye por un borde oscuro `#000000` con `stroke-opacity .10` y `stroke-width 6` (en los demás colores sigue siendo `#FFFFFF` .14 / 3). El extremo claro del degradado baja a `#F5F5F7`.

Sobre "papel", "plata" y "niebla" el glifo usa `#0B1220`, `#1F63D6`, `#E8453C` o colores de la paleta semántica.

### 7.5 Papelera del Dock
`user-trash` y `user-trash-full` son excepción: cubo abierto (sin tapa) de vidrio sobre el squircle "plata". Borde (elipse cx 512, cy 336, rx 208, ry 60) y costados en `#1B2742` opaco con trazo 56 (equivale a `#0B1220` a .8 pero sin oscurecer los solapes de las terminaciones); cuerpo `#0B1220` .08 y boca `#0B1220` .16; tres costillas verticales `#0B1220` .55. `-full` dibuja dos papeles (`#1F63D6` y `#6AA8FF`, rectángulos girados -12° y 9°, esquinas 28) entre el arco trasero y el delantero del borde, de modo que se ven a través del vidrio. Es el mismo archivo para Dock y Lugares (el lote C no lo duplica).

### 7.6 Salidas
`dist/png/<tamaño>/<stem>.png`, `dist/icns/<stem>.icns` (tipos `icp4 icp5 icp6 ic07 ic08 ic09 ic10 ic11 ic12 ic13 ic14`, PNG embebido), tema Freedesktop `scalable/apps` + `<N>x<N>/apps`.

### 7.7 Glifo por capas de vidrio («Golden Gate», v0.2)
Opcional para cualquier app y obligatorio en las apps del Dock rediseñadas desde la 0.2.0 (`system-file-manager`, `preferences-system`, `utilities-system-monitor`, `utilities-terminal`, `view-app-grid`, papeleras, `accessories-calculator`, `accessories-notes`, `multimedia-photo-viewer`, `x-office-calendar`, `bc-reminders`, `multimedia-audio-player`, `bc-restore`). Mantiene §7.1–7.4: mismo squircle, mismas sombras del cuerpo, una sola luz cenital. El glifo se compone, de abajo arriba, con como mucho estas capas:

1. **Placa de vidrio** (opcional, una): forma secundaria detrás del objeto. `fill="#FFFFFF" fill-opacity=".3"` (.16 sobre fondo "noche", .35 en piezas pequeñas) y borde de vidrio `stroke="#FFFFFF" stroke-opacity=".5" stroke-width="4"` (única excepción al trazo mínimo de §7.3; el lint la reconoce por ancho 4 y opacidad ≤ .6).
2. **Sombra del objeto**: la silueta del objeto principal desplazada **+16 en Y**, `fill="#000000" fill-opacity=".16"` (.3 sobre "noche"). Un solo path (nunca piezas solapadas, que duplicarían la opacidad).
3. **Objeto principal**: blanco con el degradado `gl` (vertical `userSpaceOnUse` de y=252 `#FFFFFF` a y=772 `#E4E9F2`), que da volumen con la misma luz cenital. No es un segundo highlight.
4. **Detalle recortado** (opcional): sobre el objeto blanco, en el color inferior del propio fondo (p.ej. `#1B6FF0`, `#16A085`), como si fuera un hueco. Trazo ≥ 56 o relleno con esquinas ≥ 24. Huecos reales con `fill-rule="evenodd"` (engranajes).
5. **Acentos de color**: solo piezas pequeñas (≤ 5 % del glifo) con colores semánticos de §6 (p.ej. los tres puntos de ventana de Terminal). Excepciones: `bc-reminders`, con tres anillos de lista en `#2F7BFF`, `#30D158` y `#FF5F57` (el primero relleno = hecho); `accessories-calculator`, cuyas teclas de operador (columna derecha, círculo + píldora de «=») van en `#EB5B1E`; y `view-app-grid`, cuya metáfora son 9 teselas de color (152×152, rx 44, separación 32) con un degradado propio `tl` (`objectBoundingBox`, blanco .32 → 0 a .55) que hace de vidrio de cada tesela.

`@32` conserva las capas 1, 3 y 4 sin borde de vidrio ni sombra del objeto (trazos 64); `@16` deja solo el objeto principal (trazo ≥ 80, sin degradados de glifo ni detalles). Autoría reproducible: `node scripts/authoring/golden-gate.mjs` (coordenadas del glifo escritas a mano; squircle de `geom.mjs`).

Variantes oscura y tintada: aún no forman parte del formato (ver propuesta en `REVIEW.md`, «Propuesta 0.3»).

### 7.8 Iconos propios del Dock «MacOS-Like» (v0.3)
El Dock usa el tema MacOS-Like (terceros, GPL) en `shell/assets/apps/`. Los iconos que BC añade a ese conjunto siguen este formato, no el de §7.1–7.7, para no desentonar. Viven solo en `shell/assets/apps/` (no en `src/`, no entran en el tema `BC`) y se escriben con `node scripts/authoring/dock-dynamic.mjs`, `dock-relief.mjs` y `dock-install.mjs` (este último escribe también las fuentes de `src/`, §7.12). Lista en `DOCK_OWN` (`spec.mjs`): `bc-calendar-base`, `bc-clock-base`, `bc-clock`, `bc-restore`, `bc-assistant`, `preferences-system`, `multimedia-photo-viewer`, `gnome-software`, `bc-installer`. El lint los comprueba (viewBox, sin raster/texto/filtros/`transform`, colores, loseta).
- Lienzo `0 0 1024 1024`, sin `width`/`height`. Vectorial puro: sin `<image>`, `<filter>` ni `<text>` (QtSvg).
- Loseta: `squircle(896, 232, 0.4, 64, 64)` (de 64 a 960; misma silueta medida que la del tema). Degradado vertical `bg` de y 64 a 960: `#414144` (0) → `#232326` (.55) → `#1C1C1E` (1). Estos tres grises solo se admiten aquí (`DOCK_COLORS`).
- Sombra sin filtros: 6 losetas crecientes `e` = 3, 9, 16, 24, 32, 40, bajadas `2 + 0.55·e`, `#000000` con opacidad .08, .05, .04, .03, .02, .012 (≈ .20 en el borde, se apaga a 40–60 px; más larga abajo). Nada sale del lienzo.
- Luz, penumbra y aristas: las comunes de §7.10 (sustituyen al borde diagonal de la 0.3.0).
- Glifo: colores de §6 y §7.4. Sombra del objeto +8 a +22 en Y con `#000000` .14–.34. Grosores libres (el Dock nunca baja de 64 px reales).
- Iconos dinámicos (`-base`): la loseta y lo fijo; el escritorio dibuja encima lo que cambia. Medidas en `shell/assets/apps/LEEME-dinamicos.md`: Calendario (día de la semana `#FF5F57` Inter SemiBold y número `#F5F5F7` Inter Light) y Reloj (esfera clara `#FFFFFF`→`#E4E9F2` r 340 en (512,512), 12 marcas `#0B1220`, la de las 12 en `#2F7BFF`, segundero `#2F7BFF`; sin números ni aro blanco).
- `bc-restore` (Instantáneas): tres capas isométricas (dos de vidrio blanco .12/.2 y la actual en violeta `#B49CFF`→`#6B4FE0` con canto `#4F5BDB`) y una insignia blanca con flecha antihoraria y manecillas. Sin flecha que rodee un reloj (no recordar a apps de Apple).

- `preferences-system` (Ajustes): loseta gris del tema (`#A9A9AF`→`#616065`), corona de 24 dientes (raíz 318, punta 368, hueco 240) y, dentro de un rebaje oscuro, rueda de 14 dientes (raíz 164, punta 200) con seis ventanas. Cada pieza en relieve: sombra, canto de 10–13, cara con degradado vertical y bisel claro arriba y oscuro abajo.
- `application-default` (app sin icono propio): sale en Dock, Aplicaciones, Spotlight, selector y Mission Control cuando el programa no trae icono. Lo escribe `icons/scripts/authoring/app-default.mjs`.
- `multimedia-photo-viewer` (Vista previa): loseta azul del tema (`#ACCFFF`→`#457AFF`), tres fotografías apiladas (13°, -15° y -5°) y lupa de mango a 45° (cristal r 170, aro hasta r 206). El paisaje se ve ampliado dentro del cristal con paths cerrados por su propio arco (sin `clipPath`).

### 7.9 Cursor de espera (v0.3)
Propio de BC y animado; sustituye `wait`/`watch` y `progress`/`left_ptr_watch` de McMojave. Fotogramas SVG de 32×32 (tamaño nominal Xcursor 24) en `icons/mcmojave/espera/espera-NN.svg` y `icons/mcmojave/progreso/progreso-NN.svg`, escritos por `node scripts/authoring/cursor-espera.mjs`. Medidas, punto caliente y tiempos en `icons/mcmojave/espera/LEEME.md`.
- Anillo (no disco ni pétalos de colores): contorno `#04111F` (r 12.75 a 5.75, hueco transparente), pista `#E4E9F2` (r 12 a 6.5) y cometa de 210° (14 arcos superpuestos `#67D3FF`/`#2F7BFF` a .16, cabeza de 30° `#1F63D6` con terminación redonda). 24 fotogramas de 15°, sentido horario.
- Progreso: la flecha de McMojave redibujada en vector en la misma posición (negro `#151515`, contorno `#FDFDFD` 1 px, sombra suave) y el anillo a escala .55 centrado en (23,23).
- Sin `transform`, `width`/`height`, filtros ni texto; colores de §6 más `#151515` y `#FDFDFD` (`CURSOR_COLORS`).

### 7.10 Volumen común del Dock (v0.4)
Una sola luz, cenital, igual en todas las losetas de `shell/assets/apps`. Código en `scripts/lib/dock.mjs`; lista y tono de cada icono en `DOCK_VOLUME` (`spec.mjs`). En los iconos del tema MacOS-Like (GPL-3.0) lo aplica `node scripts/authoring/dock-volume.mjs`, que conserva dibujo, silueta y colores, sustituye sus propias capas (`id="bc-vol-*"`) y se puede repetir.
- Capas: `under` (sombra de contacto: loseta bajada 4, 9 y 15 con negro .13, .09 y .06), `over` (luz superior y penumbra inferior, bajo el glifo) y `rim` (anillos `evenodd`: arista superior de 7, halo de 20, línea oscura inferior de 7 y rebote de 6).
- Tonos (luz / penumbra / arista / rebote): oscuro .07 / .2 / .44 / .15; color .12 / .1 / .62 / .24; papel 0 / .05 / .9 / 0 con línea inferior .14.
- Metal (solo utilidades: Terminal, Monitor de Actividad, Calculadora, Instantáneas y Ajustes): banda diagonal blanca de .095 como máximo, reflejo secundario de .045 y bisel de 15.
- Sin `<filter>`, `mix-blend-mode`, máscaras ni recortes (lo comprueba el lint): Qt 6.4 ignora los filtros y Qt ≥ 6.7 los pinta con dientes de sierra en piezas giradas. Los desenfoques se imitan con capas de opacidad.
- Papelera (vacía y llena): brillo en los costados, sombra interior y sombra de contacto. `folder.svg`: relieve sobre la silueta y los azules del tema, para que case con las carpetas especiales, que vienen del tema externo.

### 7.11 Asistente (`bc-assistant`, 0.7.0)
Orbe propio de BC: un núcleo, una órbita abierta y un destello en la abertura. Un solo dibujo (`scripts/lib/orb.mjs`) para el tema BC (`src/app/apps`, fondo noche, R 256 en (492,532)) y para el Dock (`shell/assets/apps`, loseta oscura de §7.8, R 296 en (490,534)). Medidas en proporción al radio exterior R de la órbita:
- Núcleo: r .58 R, degradado radial `#67D3FF`→`#2F7BFF`→`#3A45C4`→`#1B2742` con el foco arriba a la izquierda, luz blanca difusa arriba y rebote `#5BE0C8` abajo.
- Órbita: de 84° a 366°, grosor de .05 R junto al destello a .15 R en el lado opuesto, `#6B77F0`→`#6AA8FF`→`#67D3FF`.
- Destello: blanco (`#FFFFFF`→`#E4E9F2`), cuatro puntas romas, radio .46 R, centro a .76 R en X y en Y.
- Halo: radial `#2F7BFF` de .42 a 0, radio 1.12 R. Sombras de §7.7 y §7.8.
- `@32`: órbita más gruesa y más abierta, sin halo ni sombras. `@16`: disco `#6AA8FF` r 240 y destello, sin órbita.
- Solo azules fríos y blanco. Prohibido: ondas o cintas de color dentro del orbe, arcoíris y mordiscos en el disco (recuerdan a marcas ajenas).

### 7.12 Tienda, Instalador y carpeta con contenido (0.8.0)
Tienda e Instalador se escriben con `node scripts/authoring/dock-install.mjs`: un solo dibujo para el Dock (`shell/assets/apps`, loseta de 896, tono `color` de §7.10) y para el tema BC (`src/app/apps`, el mismo glifo a 824/896). El dibujo completo admite trazos finos (`lint-allow`); `@32` y `@16` cumplen el mínimo de §7.3.
- `gnome-software` (Tienda), teal `#5BE0C8`→`#16A085`: bolsa de papel blanca, más ancha en la base (boca 444, base 508, y 396–824), borde trasero visible, cordón de 34 por ojales de r 27 y flecha hacia abajo hundida (trazo 58, pared `#16A085` oscurecida, fondo aclarado y filo blanco +6). Prohibido: letra «A», palos o útiles cruzados y cuatro cuadros en la bolsa (marcas ajenas). Para que no parezca un candado: base más ancha que la boca y ojales siempre; `@16` sin flecha y asa a .7.
- `bc-installer` (Instalador), azul `#5CB0FF`→`#1B6FF0`: disco interno plateado abierto, visto desde arriba (tapa y 508–730, frente hasta 838, piloto `#30D158`), con plato metálico de dos surcos, brazo lector en cuña y flecha blanca de bloque (y 172–618) cuya punta entra en el plato. `@32`: caja, hueco `#1B2742` y flecha. `@16`: frente, ranura y flecha.
- `folder-full` (solo Dock y escritorio, `shell/assets/apps`): sale de la misma función que `folder.svg` en `scripts/authoring/dock-volume.mjs`, así que respaldo, frontal y sombras son idénticos. Entre el respaldo y el frontal van dos hojas de esquinas .45: la trasera a 5° (`#EDF3F8`→`#C9D6E2`) y la delantera a -4° (`#FFFFFF`→`#D5E0EA`), con un filo `#0B3A5C` de .08 al .34 que las separa de fondos blancos. Sobresalen como mucho 1.1 unidades por encima de la pestaña. Si cambia `folder.svg`, cambian las dos a la vez.

### 7.13 Punteros propios: BC-cursors (0.9.0)
Tema completo de BC, dibujado desde cero; sustituye a McMojave. Lo escribe `node scripts/authoring/cursores.mjs` en `icons/cursores/` (40 punteros, 24 fotogramas de `progreso/` y `puntos.json`). Constantes en `CURSORES` (`spec.mjs`). Prohibido calcar o convertir punteros de Apple o de otros temas.
- Lienzo 32×32 = nominal Xcursor 24. Medidas en unidades del lienzo. Sin `transform`, filtros, texto, `<use>` ni ids. Nada (tampoco la sombra) sale del lienzo.
- **Todo redondo:** ninguna esquina saliente viva. Radio del negro 1.2 (alas de las dobles flechas .85); el blanco es ese mismo contorno crecido, así que su radio sale a 2.6. Uniones y extremos de trazo, `round`.
- **Flecha:** punta de 45° con el borde izquierdo vertical (x 4), el derecho a 45° y la base del ala horizontal (y 16). Cola de 3.5 de ancho, corta, con final redondo y axilas de radio 1.68. Con contorno, 13.6 × 20. La punta visible cae en (4.2, 4). La misma pieza sirve para `right_ptr` (espejo), `center_ptr` (girada 22.5°), todas las que llevan insignia y `progreso`.
- **Contorno:** 1.4 uniforme; 1.1 en los de línea fina (`text`, `vertical-text`, `crosshair`, `captura`).
- **Sombra:** cuatro siluetas `#04111F`, bajadas .5, .8, 1.1 y 1.5, crecidas 0, .2, .5 y .9, con opacidad .12, .09, .07 y .05. Igual en toda la familia.
- **Colores separables** (para recolorear el tema con una sustitución): `#000000` es solo el relleno y `#FFFFFF` solo el contorno; en las manos, al revés. Nunca con opacidad. La sombra es `#04111F`; el halo de las manos y los glifos de insignia, `#F5F5F7`. Es la única excepción a «`#000000` solo para sombras» de §6.
- **Insignias:** disco de r 4.7 en (22, 22), con el contorno de 1.4, junto a la cola y sin tapar la flecha. Centro en (22.5, 22.5) si el glifo es de 1 px (menú e interrogación), para que caiga en el píxel a 32. Verde `#1FA84F` (`copy`), azul `#2F7BFF` (`help`), gris `#5E6A80` (`context-menu`, y el filo del humo de `desaparecer`), rojo `#E8453C` (prohibido: aro y barra a 45° sobre disco claro; en `dnd-no-drop`, centrado en (23, 23)).
- **Manos** (`pointer`, `openhand`, `dnd-move`): guante blanco, contorno negro de 1.3, halo claro de .6 al .85 y tres costuras verticales de 1.1 en x 15.5, 18.5 y 21.5. Palma, muñeca (más estrecha) y costuras son las mismas y están en el mismo sitio en las tres: solo cambian los dedos y el pulgar, así que al pulsar no salta.
- **Redimensionar:** cabezas de 90° y asta de 2. `size_*`: 21.2 de largo en los cuatro sentidos. `col-resize` y `row-resize`: barra de 2 × 16 y flecha a cada lado; `w-only`, `e-only`, `n-only` y `s-only`: la misma barra en el mismo sitio y una sola flecha.
- **Texto:** barra en I de 1.2 con cuatro remates curvos hacia fuera y una raya corta 3 por debajo del centro. **Alias:** flecha curva sola que apunta arriba a la derecha.
- **Nitidez a 32 px:** astas de 2 centradas en entero (16); líneas de 1–1.2 centradas en medio píxel (16.5); bordes rectos del negro en entero.
- **Punto caliente:** a menos de .7 de la punta visible, o en el centro de la figura. Se anota en `puntos.json`.
- El lint comprueba la lista completa, los colores, que nada se corte (con su trazo), las uniones redondas, las cuatro sombras y `puntos.json`.

### 7.14 Fotos, Correo, Cámara, Contactos, Contraseñas, Copias, Tiempo de uso (0.11.0) y opencode (0.13.0)
Las escribe `scripts/authoring/dock-apps.mjs` con las piezas de `scripts/lib/appkit.mjs` (compartidas con §7.12): un dibujo por app para la loseta del Dock (896) y el cuerpo del tema (824), más `@32` y `@16` propios. Medidas en unidades de la loseta del Dock. **Es el modelo para las apps nuevas.**

**Reglas del estilo**
- **Un solo símbolo**, centrado, que ocupa del 60 al 73 % de la loseta. Nada de texto, renglones, sellos, cables ni segundos objetos.
- **Formas gruesas y redondeadas:** lo más fino mide 60 (salvo cantos). Uniones y puntas con radio de 22 o más.
- **De una a tres capas de vidrio.** Receta, tomada de cómo se ve Música: blanco opaco arriba que baja a .6 abajo y deja pasar el color del fondo; canto blanco de 6 (.75 a .95); sombra corta y nítida, 22 hacia abajo y 8 a la derecha, `#000000` .12, con otra de .04 a 32. La capa de atrás va entre .2 y .45.
- **Fondo de un solo color** con degradado vertical (§7.4). Sobre fondos claros, el símbolo va en color u oscuro.

| App | Símbolo | Claves | `@16` |
|---|---|---|---|
| `bc-photos` | Diafragma de seis láminas de color | Aro de radio 312 con hueco de 84. Cada lámina sale tangente al hueco, con la esquina exterior redondeada (120), y asoma translúcida 26° bajo la siguiente. Sin pétalos | Láminas planas |
| `bc-mail` | Sobre cerrado | 640×436 rx 92; cuerpo translúcido y solapa opaca en uve hasta el 67 % del alto, con punta de radio 104 | Sobre y uve de 88 |
| `bc-camera` | Cámara oscura | Cuerpo de 652×506 y objetivo de radio 184 (73 % del alto del cuerpo). Sin botón, flash ni piloto | Cuerpo y hueco blanco |
| `bc-contacts` | Persona y tres pestañas de agenda | Cabeza de radio 146, translúcida, sobre hombros de 564; pestañas de 96×120 en el canto derecho, en tonos de la misma familia | La persona sola |
| `bc-passwords` | Una llave | A 45°, cabeza de radio 168, asta de 96 y dos dientes. Una sola: con dos se ensucia a 48 px, y nunca de varios colores | La llave con un diente |
| `bc-backup` | Reloj con flecha hacia atrás | Aro abierto de radio 256 y grosor 84 con punta de 224; esfera translúcida de 190; agujas de 60 a las cuatro. `bc-restore` conserva sus capas sobre loseta oscura | Aro y agujas en píxel entero |
| `bc-screentime` | Reloj de arena | El de `hourglass-symbolic`: tapas de 440×84, ampolla translúcida y arena maciza arriba y abajo | Silueta maciza |
| `bc-opencode` | Llaves con un cursor encendido | Llaves de 634×560 y grosor 86, nariz de 64; sombra .3 por ir sobre carbón. Cursor de 132×288 rx 38, `#FFD27D`→`#FFB340`→`#EB5B1E`, único color: su halo (r 340) tiñe la loseta y el canto interior de las llaves. Nunca un marco rectangular con un bloque dentro ni `>_` (marca ajena y Terminal) | Llaves de 1 px y cursor de 2×4 px, en píxel entero (`@32`: 2 px y 4×8 px) |

## 8. Proceso de diseño de un icono

1. Elegir la metáfora más reconocible (una sola).
2. Dibujar a mano con el mínimo de nodos, simetría exacta, coordenadas limpias (0.5 para symbolic).
3. Colocar el archivo en `src/<kind>/<categoría>/`, añadir entrada a `meta.json`.
4. `npm run lint` y `npm run build`; abrir `preview/index.html` (claro/oscuro, slider a 16 px, overlay de rejilla).
5. Si recuerda a un icono de Apple, rediseñarlo.

## 9. Formato de `icons/meta.json`

```json
{
  "go-home": { "es": "Inicio", "tags": ["casa", "home"], "category": "navigation" }
}
```
La clave es el nombre base (sin `-symbolic` ni `-fill`). Si el mismo nombre existe en dos categorías (p.ej. `preferences-system`: symbolic en `actions` y app en `apps`), `category` es la principal y `also` lista las demás. `es` es la etiqueta visible en castellano (es_ES); `tags` mezcla castellano e inglés para el buscador; `category` debe coincidir con la carpeta.

## 10. Formato de `icons/manifest.json` (generado por `build`)

```json
{
  "name": "BC", "version": "0.1.0", "stroke": 1.5,
  "kinds": { "symbolic": { "viewBox": "0 0 24 24", "sizes": [16,20,24,32,48] }, "color": {}, "app": {} },
  "categories": [ { "id": "navigation", "label": "Navegación", "context": "Actions", "lote": "A", "count": 21 } ],
  "icons": [
    {
      "name": "go-home", "label": "Inicio", "category": "navigation", "context": "Actions",
      "kind": "symbolic", "viewBox": "0 0 24 24",
      "variants": { "regular": "go-home-symbolic", "fill": "go-home-fill-symbolic" },
      "tags": ["casa", "home"], "sizes": [16,20,24,32,48],
      "hints": [16], "file": "dist/svg/go-home-symbolic.svg"
    }
  ]
}
```
`variants` apunta a stems (nombre de archivo sin `.svg`) y `hints` solo aparece si hay `@16`/`@32`. Una entrada por `(kind, categoría, nombre)`; por eso `dialog-warning` aparece dos veces (symbolic y color).

## 11. Pipeline de build (`npm run build`, ver README)

1. SVGO 3 (multipass, `viewBox` conservado, `currentColor` conservado, formas sin convertir a path).
2. `dist/svg/<stem>.svg` optimizados.
3. `dist/png/<px>/<stem>.png` con resvg (`@resvg/resvg-js`). Symbolic en negro puro con alfa.
4. `dist/tinted/on-dark|on-light/<stem>.svg` (symbolic con `currentColor` sustituido por `#F5F5F7` / `#0B1220`) para QtSvg.
5. `dist/sprite.svg` (`<symbol id="<stem>">`, gradientes con ids únicos por símbolo).
6. `dist/theme/BC/` con `index.theme` (`Inherits=hicolor`), `symbolic/<ctx>/`, `scalable/<ctx>/`, `<N>x<N>/<ctx>/`.
7. `dist/icns/` para apps.
8. `manifest.json`, `preview/data.js`.

## 12. Uso desde el shell Qt/QML (para la integración)

- Symbolic: usar `dist/tinted/on-dark` o `on-light` según tema (o `Image` + colorización). `sourceSize` = tamaño lógico x devicePixelRatio. Tamaños: 16, 20, 24, 32.
- Color y app: `dist/svg/<stem>.svg` con `sourceSize` o PNG `dist/png/<px>/`. El Dock (70 px) usa 128 o 256.
- Aplicaciones externas: instalar `dist/theme/BC` en `/usr/share/icons/BC` y fijar `gtk-icon-theme-name=BC` / `QT_QPA_PLATFORMTHEME` con `iconTheme=BC`.
