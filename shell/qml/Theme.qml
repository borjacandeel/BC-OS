pragma Singleton
import QtQuick
import BCShell

QtObject {
    // Fundido de colores al cambiar de aspecto (desactivado con «Reducir movimiento»)
    readonly property bool colorFade: !(AppConfig.reducedMotion || Settings.reducedMotion)
    id: t
    // Paleta de marca (assets/branding)
    property color midnight: "#04111F"
    property color white: "#F5F5F7"
    property color silverLight: "#F6F8FC"
    property color silverMid: "#D5DCE8"
    property color silverDark: "#A1ADC0"

    // Acento y semánticos
    property color accent: AppConfig.accent
    property color accentSelected: Qt.darker(AppConfig.accent, 1.18)
    property color close: "#FF5F57"
    property color minimize: "#FEBC2E"
    property color zoom: "#28C840"

    // Superficies (cristal ligero, sin desenfoque por CPU)
    // «Medianoche refinado»: azul noche más apagado y sobrio, con un solo acento
    property color panelFill: lightUi ? Qt.rgba(0.97, 0.97, 0.98, 0.92) : Qt.rgba(0.06, 0.09, 0.16, 0.86)
    property color panelFillSoft: lightUi ? Qt.rgba(1, 1, 1, 0.6) : Qt.rgba(0.09, 0.12, 0.20, 0.55)
    property color sidebarFill: gg ? sidebarBg : Qt.rgba(0.02, 0.04, 0.09, 0.45)
    property color barFill: Qt.rgba(0.03, 0.05, 0.10, 0.72)
    property color popupFill: gg ? (dark ? Qt.rgba(0.13, 0.13, 0.15, 0.98) : Qt.rgba(0.97, 0.97, 0.98, 0.98)) : Qt.rgba(0.06, 0.09, 0.16, 0.97)    // menús, lanzador, Centro de control
    property color windowFill: gg ? windowBg : Qt.rgba(0.05, 0.08, 0.14, 0.92)   // marco de las apps de BC
    property color widgetFill: Qt.rgba(0.04, 0.07, 0.13, 0.62)
    property color scrim: Qt.rgba(0.01, 0.03, 0.07, 0.55)        // velo bajo los diálogos
    property color tileFill: lightUi ? Qt.rgba(0, 0, 0, 0.05) : Qt.rgba(1, 1, 1, 0.06)
    property color hairline: lightUi ? Qt.rgba(0, 0, 0, 0.10) : Qt.rgba(1, 1, 1, 0.10)
    property color textPrimary: lightUi ? "#1D1D1F" : white
    property color textSecondary: lightUi ? Qt.rgba(0, 0, 0, 0.55) : Qt.rgba(1, 1, 1, 0.60)

    // Radios
    readonly property int radiusWindow: gg ? windowRadius : 22
    readonly property int radiusPanel: 26
    readonly property int radiusTile: 18
    readonly property int radiusControl: 10

    // Tipografía
    readonly property string fontFamily: gg ? font : "CaskaydiaCove Nerd Font"
    readonly property string fontMono: "CaskaydiaCove Nerd Font Mono"
    readonly property int sizeBody: 16
    readonly property int sizeSmall: 14

    // Movimiento
    readonly property bool reducedMotion: AppConfig.reducedMotion || Settings.reducedMotion
    function dur(ms) { return d(ms) }
    readonly property int easing: Easing.OutCubic

// ============================================================================================
    //  Tokens de diseño de BC OS «Golden Gate» — ÚNICO sitio para afinar medidas, colores,
    //  cristal, tipografía, duraciones y curvas. Los componentes no llevan números mágicos.
    //
    //  Medidas «captura»: tomadas de la captura de referencia (1920×1080, modo oscuro) del creador.
    //  Lo marcado «sin confirmar» es la aproximación más probable sin fuente pública verificable.
    //  Todas las medidas están en píxeles a 1920×1080 y se escalan con `s` (alto de pantalla / 1080).
    // ============================================================================================
    // Como macOS: tamaños en puntos fijos (la nitidez la da la escala HiDPI de la pantalla); solo se reduce en pantallas bajas
    readonly property real s: Math.max(0.7, Math.min(1.0, UiState.sh / 800))
    function px(v) { return Math.round(v * s) }

    // ---- Aspecto -------------------------------------------------------------------------
    // Fechas: los formatos se escriben en español; en inglés cambia el orden («21 de diciembre de 2026» → «December 21, 2026»)
    readonly property bool english: AppConfig.language.indexOf("en") === 0
    // Un número con decimales, como se escribe en el idioma del sistema (3,5 y no 3.5)
    function dec(v, n) { return Number(v).toLocaleString(Qt.locale(AppConfig.language), 'f', n) }
    // «17:30» como se lee: 17:30 o 5:30 p. m., según el formato de hora elegido
    function hour(t) { if (!t) return ""; if (Settings.clock24) return t.replace(/^0(?=\d)/, ""); const h = parseInt(t); return (h % 12 || 12) + t.slice(2) + (Theme.english ? (h < 12 ? " AM" : " PM") : h < 12 ? "\u202fa.\u202fm." : "\u202fp.\u202fm.") }
    // Días de la semana, empezando en lunes: «L» y «lunes»
    function dayLetter(i) { return Qt.locale(AppConfig.language).dayName((i + 1) % 7, Locale.NarrowFormat).toUpperCase() }
    function dayName(i) { return Qt.locale(AppConfig.language).dayName((i + 1) % 7, Locale.LongFormat) }
    function dfmt(f) {
        return !english ? f : f.replace("d 'de' MMMM 'de' yyyy", "MMMM d, yyyy").replace("d 'de' MMMM", "MMMM d").replace("MMMM 'de' yyyy", "MMMM yyyy")
            .replace("dddd MMMM", "dddd, MMMM").replace("d MMM yyyy", "MMM d, yyyy").replace(/\bd MMM\b/, "MMM d")
    }
    // Iniciales de lunes a domingo para los minicalendarios
    readonly property var weekInitials: english ? ["M", "T", "W", "T", "F", "S", "S"] : ["L", "M", "X", "J", "V", "S", "D"]
    readonly property bool gg: !AppConfig.classic                  // escritorio Golden Gate (no «BC clásico»)
    readonly property bool lightUi: gg && !dark
    readonly property bool dark: Settings.darkNow   // «Automático» según la hora (antes quedaba siempre oscuro)
    // Deslizador de Liquid Glass (Ajustes ▸ Aspecto): 0 = ultratransparente · 1 = totalmente tintado
    readonly property real tint: Settings.glassTint

    // ---- Barra de menús (captura) --------------------------------------------------------
    readonly property int barH: 30                 // captura: textos centrados en y≈14–15
    readonly property int barLogoX: 20             // captura: logo de 20 a 34 px
    readonly property int barLogoH: 13
    readonly property int barAppX: 53              // captura: «Ajustes del Sistema» empieza en x=53
    readonly property int barItemGap: 20           // captura: separación entre menús ≈20 px
    readonly property int barTextPx: 13            // captura: alto de mayúscula ≈9 px → 13 px
    readonly property int barRightMargin: 21       // captura: la hora termina a 21 px del borde
    readonly property int barStatusGap: 18         // captura: centros de iconos cada ≈38 px (icono 20 + 18)
    readonly property int barIconPx: 17
    readonly property int barClockGap: 26          // captura: último icono (1727) → hora (1757)
    readonly property int barHoverRadius: 12       // cápsula completa (medida: 46×24)
    readonly property real barFillGG: 0.0           // captura: barra totalmente transparente sobre el fondo

    // ---- Widgets de escritorio (captura) -------------------------------------------------
    readonly property int widgetX: 16              // captura: 16 → 360
    readonly property int widgetY: 46              // macOS 27 (512pixels, 2x): primer widget en y=46
    readonly property int widgetW: 344
    readonly property int widgetSmall: 164         // macOS 27: widget pequeño 164×164
    readonly property int widgetGap: 16            // macOS 27: 16 pt entre widgets
    readonly property int widgetLargeH: 344        // macOS 27: grande 344×344
    readonly property int widgetMediumH: 164       // macOS 27: mediano 344×164, pequeño 164×164
    readonly property int widgetRadius: 23         // macOS 27: radio ≈23 pt
    readonly property int widgetPad: 18            // captura: textos a 34 px del borde de la pantalla
    readonly property int batteryRowH: 57          // captura: filas en y 75, 132, 189, 247
    readonly property int batteryIconX: 25         // captura: icono centrado en x=41 (16+25)
    readonly property int batteryTextX: 50         // captura: nombre en x=66 (16+50)
    readonly property int widgetTitlePx: 15
    readonly property int widgetBodyPx: 12
    readonly property int widgetSmallPx: 11
    readonly property int reminderCountPx: 29      // captura: «3» grande
    readonly property int reminderRowH: 34         // captura: filas en y 694, 728, 762
    readonly property int reminderCircle: 20

    // ---- Dock (captura) ------------------------------------------------------------------
    readonly property int dockIcon: Settings.dockSize   // captura: iconos de ≈46 px; por defecto 48 (ajustable)
    readonly property int dockPitch: Math.round(dockIcon * 1.18)   // macOS 27: iconos de 49 cada 58 pt (squircle visible de 43)
    // Medido en macOS 27 con dos tamaños (iconos de 34 → placa de 51, radio 15; de 49 → 73, radio 22): todo es proporcional (radio = 0,3 × placa)
    readonly property int dockPadX: Math.max(7, Math.round(dockIcon * 0.25))
    readonly property int dockPadY: Math.max(7, Math.round(dockIcon * 0.25))
    readonly property int dockBottom: Math.max(4, Math.min(6, Math.round(dockIcon * 0.14)))
    readonly property int dockDot: 4                    // captura: punto pequeño bajo la app abierta
    readonly property int dockDotY: 3                   // macOS 27: punto a 3-4 pt del borde de la placa
    readonly property int dockSeparatorW: 1
    readonly property int dockSeparatorGap: Math.max(7, Math.round(dockIcon * 0.21))
    readonly property real dockMagnify: Settings.dockMagnify ? 0.75 : 0.0   // sin confirmar (ajuste de macOS «Ampliación» a mitad)
    readonly property int dockMagnifyRange: 150         // sin confirmar: alcance de la ampliación en px

    // ---- Ventanas ------------------------------------------------------------------------
    readonly property int windowRadius: 16         // medido en macOS 27 (capturas del creador, 2026-12-21)
    readonly property int titlebarH: 52            // barra de herramientas unificada (sin confirmar)
    readonly property int trafficSize: 14          // macOS 27 (captura 2x): botones de 14 pt cada 23.5
    readonly property int trafficGap: 9
    readonly property int trafficLeft: 18           // macOS 27: primer botón a 18 pt del borde
    readonly property int sidebarW: 220            // barra lateral de borde a borde (Golden Gate)
    readonly property int dialogRadius: 24         // diálogos sueltos (apagar, autorizar, forzar salida, envío, novedades)
    readonly property int sheetRadius: 16          // hojas y avisos dentro de una ventana: como la ventana
    readonly property int cardRadius: 20           // tarjetas que flotan (avisos, progreso, portapapeles)
    readonly property int menuRadius: 16           // Golden Gate: menús más redondeados (≈16 pt)
    readonly property int menuItemH: 28
    readonly property int menuPad: 7

    // ---- Tipografía ----------------------------------------------------------------------
    // Inter: fuente abierta (OFL) de métricas próximas a SF Pro. Interletrado ajustado para igualar la captura.
    readonly property string font: "Inter"
    readonly property string emojiFont: "Noto Color Emoji"   // si no, fontconfig cae en DejaVu/Unifont (emojis en blanco y negro)
    readonly property real letterSpacing: -0.15
    // Como SF Pro Text/Display: desde 20 px, la variante «Display» (trazo más fino y apretado) si está instalada.
    readonly property bool hasDisplay: Qt.fontFamilies().indexOf("Inter Display") >= 0
    function displayFor(px) { return gg && hasDisplay && px >= 20 ? "Inter Display" : fontFamily }
    // Interletrado según tamaño (métrica dinámica de Inter, rsms.me/inter/dynmetrics): +0,05 px a 11 px, 0 a 13–14,
    // −0,5 px a 24 y −0,8 a 36. Es lo que hace macOS con SF Pro: letra pequeña más abierta, títulos más juntos.
    function track(px) { return gg ? px * (-0.0223 + 0.185 * Math.exp(-0.1745 * px)) : 0 }

    // ---- Colores -------------------------------------------------------------------------
    property color label: dark ? "#FFFFFF" : "#1D1D1F"
    property color labelSecondary: dark ? Qt.rgba(1, 1, 1, 0.62) : Qt.rgba(0, 0, 0, 0.55)
    property color labelTertiary: dark ? Qt.rgba(1, 1, 1, 0.38) : Qt.rgba(0, 0, 0, 0.32)
    property color separator: dark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.10)
    property color fill: dark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.06)
    readonly property color fillPressed: tone(Qt.rgba(1, 1, 1, 0.24), Qt.rgba(0, 0, 0, 0.16))
    property color fillHover: dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.10)
    // «transparent» es negro sin opacidad: un fundido de color desde él pasa por gris. Para fundir, el mismo color sin opacidad
    readonly property color clear: tone(Qt.rgba(1, 1, 1, 0), Qt.rgba(0, 0, 0, 0))
    function off(c) { return Qt.rgba(c.r, c.g, c.b, 0) }
    property color selection: AppConfig.accent
    // Selección de texto: color propio, más claro que el de énfasis (como macOS), con el texto legible encima
    readonly property color _hl: typeof Settings !== "undefined" && Settings.highlight ? Settings.highlight : AppConfig.accent
    readonly property color textSelection: Qt.rgba(_hl.r, _hl.g, _hl.b, mix(0.45, 0.32))
    property color barText: "#FFFFFF"    // la barra transparente va sobre el fondo oscuro: texto blanco
    property color windowBg: dark ? "#181818" : "#FFFFFF"      // medido en macOS 27: grises neutros
    property color windowBgInactive: windowBgInactiveTo
    readonly property color windowBgInactiveTo: dark ? "#1C1C1C" : "#F7F7F7"
    property color sidebarBg: sidebarBgTo
    readonly property color sidebarBgTo: dark ? "#242424" : "#ECECEC"
    property color sidebarBgActive: dark ? "#242424" : "#ECECEC"
    // Tarjetas agrupadas de Ajustes, instalador… sobre el fondo de la ventana (macOS 27: #1F1F1F / #F7F7F7)
    readonly property color cardBg: tone("#1F1F1F", "#F7F7F7")
    property color controlBg: dark ? Qt.rgba(1, 1, 1, 0.08) : "#FFFFFF"
    property color trafficInactive: dark ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0, 0, 0, 0.18)

    // Colores del sistema (los de macOS en oscuro, que también se usan sobre teselas negras). Texto y no «color»: los
    // eventos del calendario y las etiquetas los guardan tal cual y los comparan
    readonly property string blue: "#0A84FF"
    readonly property string violet: "#7D7AFF"
    readonly property string green: "#30D158"
    readonly property string orange: "#FF9F0A"
    readonly property string red: "#FF453A"
    readonly property string yellow: "#FFD60A"
    readonly property string gray: "#8E8E93"
    readonly property string purple: "#BF5AF2"
    readonly property string pink: "#FF375F"
    readonly property string cyan: "#64D2FF"
    readonly property string ink: "#1D1D1F"       // texto sobre superficies claras
    readonly property string paper: "#F5F5F7"     // texto sobre superficies oscuras

    // ---- Liquid Glass --------------------------------------------------------------------
    // Material = fondo desenfocado (capa precalculada del fondo) + tinte + reflejo de borde + sombra.
    readonly property real glassBlur: 48                       // radio de desenfoque del fondo (px a 1080p)
    // Tinte ambiental: el cristal toma un poco del color del fondo de pantalla (como macOS)
    property color ambient: typeof Quick !== "undefined" ? Quick.wallpaperAverage(Settings.wallpaper) : "#808080"   // el login no tiene Quick
    // Fondos claros con el aspecto oscuro: el cristal se tinta más (como macOS), si no quedaba gris medio y el texto y los
    // colores (rojo del día, azul de los títulos) no se leían. Sobre fondos oscuros no cambia nada.
    readonly property real wallLuma: typeof Quick !== "undefined" ? Quick.wallpaperLuma(Settings.wallpaper) : 0.3
    readonly property real glassAdapt: dark ? Math.max(0, wallLuma - 0.35) * 0.62 : 0
    // Botones sueltos sobre el fondo de pantalla («Editar widgets», «Editar controles», ×): oscuros en aspecto oscuro
    // Botones y buscadores sueltos de las barras de herramientas: cápsula de cristal de 34 px en todas las apps
    readonly property int toolH: 36
    readonly property color toolFill: tone(Qt.rgba(1, 1, 1, 0.08), Qt.rgba(0, 0, 0, 0.05))
    readonly property color toolRim: tone(Qt.rgba(1, 1, 1, 0.10), Qt.rgba(0, 0, 0, 0.08))
    function chip(hover) { return tone(Qt.rgba(0.14, 0.14, 0.19, hover ? 0.86 : 0.72), Qt.rgba(1, 1, 1, hover ? 0.95 : 0.80)) }
    readonly property color systemRed: tone("#FF5147", "#FF3B30")      // rojo del sistema sobre cristal
    readonly property color hint: tone(Qt.rgba(1, 1, 1, 0.42), Qt.rgba(0, 0, 0, 0.44))          // texto de ayuda dentro de un campo vacío, sobre cristal
    readonly property color redText: tone("#FF5147", "#D9201A")        // el mismo, para letra pequeña (en claro, el de arriba no contrasta)
    // Acento para TEXTO e iconos finos sobre superficies oscuras: un punto más claro que el de los botones
    readonly property color accentText: tone(Qt.lighter(AppConfig.accent, 1.22), AppConfig.accent)
    property color glassTintColor: glassTintTo
    // Destino del cambio de aspecto: el cristal pintado en imagen se hace una vez y se funde sobre el de antes (Glass)
    readonly property color glassTintTo: widgetStyle === "tintado"
                                   ? Qt.tint(dark ? Qt.rgba(0.115, 0.115, 0.12, 1) : Qt.rgba(0.97, 0.97, 0.99, 1), Qt.rgba(AppConfig.accent.r, AppConfig.accent.g, AppConfig.accent.b, 0.32))
                                   : dark ? Qt.tint(Qt.rgba(0.115, 0.115, 0.12, 1), Qt.rgba(ambient.r, ambient.g, ambient.b, 0.10))
                                          : Qt.tint(Qt.rgba(0.97, 0.97, 0.99, 1), Qt.rgba(ambient.r, ambient.g, ambient.b, 0.07))
    readonly property real glassTintMin: dark ? 0.10 : 0.25    // ultratransparente (claro: suelo más alto para que el texto oscuro se lea sobre fondos oscuros)
    readonly property real glassTintMax: dark ? 0.86 : 0.94    // totalmente tintado
    // Icono de una app: con el estilo elegido en Ajustes ▸ Aspecto (tintado = con el color de énfasis)
    readonly property bool iconTinted: typeof Settings !== "undefined" && Settings.iconStyle === "tintado"
    readonly property color iconInk: Qt.hsla(Math.max(0, AppConfig.accent ? Qt.color(AppConfig.accent).hslHue : 0), Qt.color(AppConfig.accent).hslSaturation, Math.max(0.58, Math.min(0.74, Qt.color(AppConfig.accent).hslLightness * 1.12)), 1)
    function app(path) { return !path ? "" : iconTinted ? Quick.mini(path, "" + AppConfig.accent) : Quick.mini(path) }
    readonly property string widgetStyle: typeof Settings !== "undefined" && Settings.widgetStyle !== undefined ? Settings.widgetStyle : ""
    readonly property real glassOpacity: (glassTintMin + (glassTintMax - glassTintMin) * tint) * (widgetStyle === "traslucido" ? 0.45 : 1) + (widgetStyle === "oscuro" && dark ? 0.2 : 0) + glassAdapt
    property color glassRim: glassRimTo
    property color glassRimLow: glassRimLowTo
    readonly property color glassRimTo: dark ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(1, 1, 1, 0.75)       // borde fino luminoso (captura)
    readonly property color glassRimLowTo: dark ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(1, 1, 1, 0.30)
    readonly property real glassSpecular: mix(0.04, 0.18)
    readonly property real glassSpecularTo: dark ? 0.04 : 0.18   // reflejo superior (refracción uniforme Golden Gate)
    property color shadow: shadowTo
    readonly property color shadowTo: Qt.rgba(0, 0, 0, dark ? 0.45 : 0.18)

    // ---- Movimiento: duraciones (ms) y curvas ---------------------------------------------
    // Duraciones cortas como macOS: casi instantáneas pero animadas (el creador las veía muy lentas en un equipo real).
    // Ninguna duración de Golden Gate está publicada: todas «sin confirmar», medidas a ojo sobre vídeos.
    readonly property bool reduced: AppConfig.reducedMotion || Settings.reducedMotion
    // Cifras tabulares (tnum de Inter) donde Qt lo permite (6.6+): columnas y contadores sin «bailar»
    function tabular(t) { if (t && t.font && t.font.features !== undefined) t.font.features = { "tnum": 1 } }
    // BC Adaptive Renderer: duraciones según el nivel. Ojo: en Qt 6.12, si una duración pasa a 0 con la animación en marcha, esta
    // muere sin avisar (ni onFinished ni running) y lo que esperaba a que acabase se queda a medias: que ninguna dependa de «turning»
    function d(ms) { return reduced ? 0 : Math.max(1, Math.round(ms * Render.animScale)) }
    // Cinco tiempos para todo lo que no tiene uno propio más abajo: pulsar, rápido, normal, lento y muy lento
    readonly property int tPress: d(90)
    readonly property int tFast: d(140)
    // Los mismos, solo para ColorAnimation: al cambiar de claro a oscuro el tema ya funde cada color, y una animación encima (aunque
    // sea de 1 ms) vuelve a empezar en cada fotograma y no avanza hasta el final. Con 0, el color va con el tema
    readonly property int cPress: turning ? 0 : tPress
    readonly property int cMenu: turning ? 0 : d(50)          // la fila de un menú bajo el puntero
    readonly property int cFast: turning ? 0 : tFast
    readonly property int cBase: turning ? 0 : tBase
    readonly property int cSlow: turning ? 0 : tSlow
    readonly property int cHover: turning ? 0 : d(durHover)
    readonly property int tBase: d(210)
    readonly property int tSlow: d(280)
    readonly property int tSlower: d(420)
    readonly property int durMenuOpen: 100
    readonly property int durMenuClose: 150
    readonly property int durPopover: 300
    readonly property int durSheet: 400
    readonly property int durWindowOpen: 320
    readonly property int durWindowClose: 220
    readonly property int durMinimize: 600         // efecto «genio» hacia el Dock
    readonly property int durRestore: 520
    readonly property int durFullscreen: 550
    readonly property int durDockMagnify: 90
    readonly property int durDockHide: 300
    readonly property int durDockBounceUp: 300
    readonly property int durDockBounceDown: 500
    readonly property int dockBounces: 2
    readonly property int durMissionControl: 450
    readonly property int durSpaceSwitch: 480
    readonly property int durSwitcher: 100
    readonly property int durSpotlight: 280
    readonly property int durLaunchpad: 400
    // Opacidad de una fila al salir por el borde de su lista: se apaga antes de verse partida (y y alto en el contenido;
    // k: cuánto corre; las altas, como las miniaturas, más despacio: si no, dejan un hueco)
    function edge(f, y, h, k = 1.7) { return f ? Math.max(0, Math.min(1, 1 + k * Math.min(f.contentY + f.height - y - h, y - f.contentY) / Math.max(1, h))) : 1 }
    readonly property int durQuickLook: 300
    readonly property int durControlCenter: 340
    readonly property int durNotifyIn: 500
    readonly property int durNotifyOut: 300
    readonly property int durLock: 320
    readonly property int durUnlock: 280
    readonly property int durAppearance: 260
    readonly property int durHover: 120

    // Curvas (Easing de Qt). Springs de AppKit aproximados con OutBack/OutCubic.
    readonly property int easeStandard: Easing.OutCubic
    readonly property int easeEmphasized: Easing.OutQuint
    readonly property int easeIn: Easing.InCubic
    readonly property int easeInOut: Easing.InOutCubic
    readonly property int easeSpring: Easing.OutBack
    readonly property real springOvershoot: 0.9

    // Muelles de Apple (WWDC23 «Animate with springs»: duración perceptual + rebote). macOS no usa curvas cúbicas:
    // todo arranca con velocidad 0, acelera suave y frena con una cola larga (con OutCubic se arrancaba a velocidad
    // máxima y se notaba un «golpe seco» al empezar). La curva exacta del muelle se convierte aquí, una vez, en una
    // spline de Bézier (Easing.BezierSpline) con 14 tramos Hermite; la duración de la animación es la perceptual.
    //   springSmooth: rebote 0 (.smooth, el de por defecto de Apple) · springSnappy: 0,15 · springBouncy: 0,3
    // Muelles de Apple (curva física exacta en C++, RenderEngine): smooth = rebote 0, snappy = 0.15, bouncy = 0.3
    readonly property var springSmooth: Render.springSmooth
    readonly property var springSnappy: Render.springSnappy
    readonly property var springBouncy: Render.springBouncy

    // Cambio claro ↔ oscuro suave (como macOS): los colores del tema se funden en lugar de saltar
    // (windowFill y sidebarFill no llevan el suyo: copian a windowBg y sidebarBg, que ya se funden)
    // Mientras dura, lo que además funde su propio color (fondo de la ventana, botones, textos) lo sigue sin sumar su tiempo:
    // si no, volvía a empezar en cada fotograma y se quedaba atrás (letras claras sobre claro). Se marca tras el propio cambio,
    // para que lo que se mueva por el clic conserve su duración.
    // Color suelto con versión oscura y clara: tone(oscuro, claro) también pasa de uno a otro
    property real firm: Settings.increaseContrast ? 1 : 0        // «Aumentar contraste», que también llega con un fundido
    Behavior on firm { enabled: colorFade; NumberAnimation { duration: tSlow; easing.type: Easing.InOutQuad } }
    function blend(a, b, k) { if (typeof a === "string") a = Qt.color(a); if (typeof b === "string") b = Qt.color(b); return Qt.rgba(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k, a.a + (b.a - a.a) * k) }
    property real night: dark ? 1 : 0
    Behavior on night { enabled: colorFade; NumberAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    function tone(d, l) {
        if (night >= 1) return d
        if (night <= 0) return l
        const a = Qt.color("" + d), b = Qt.color("" + l), m = (x, y) => y + (x - y) * night
        return Qt.rgba(m(a.r, b.r), m(a.g, b.g), m(a.b, b.b), m(a.a, b.a))
    }
    function mix(d, l) { return l + (d - l) * night }       // lo mismo con un número (una opacidad)
    property bool turning: false
    property bool born: false; Component.onCompleted: born = true        // el primer valor no es un cambio
    function turn() { if (colorFade) { turning = true; turned.restart() } }
    onDarkChanged: if (born) Qt.callLater(turn)
    readonly property PauseAnimation turned: PauseAnimation { duration: t.tSlower + 40; onFinished: t.turning = false }
    Behavior on midnight { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on white { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on silverLight { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on silverMid { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on silverDark { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on accentSelected { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on close { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on minimize { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on zoom { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on panelFill { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on panelFillSoft { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on barFill { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on popupFill { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on widgetFill { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on scrim { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on tileFill { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on hairline { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on textPrimary { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on textSecondary { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on label { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on labelSecondary { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on labelTertiary { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on separator { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on fill { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on fillHover { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on selection { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on barText { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on windowBg { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on windowBgInactive { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on sidebarBg { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on sidebarBgActive { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on controlBg { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on trafficInactive { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on glassTintColor { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on glassRim { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on glassRimLow { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
    Behavior on shadow { enabled: colorFade; ColorAnimation { duration: tSlower; easing.type: Easing.InOutQuad } }
}
