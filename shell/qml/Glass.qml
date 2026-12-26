import QtQuick
import QtQuick.Window
import BCShell

// Material Liquid Glass de BC OS (Golden Gate): fondo desenfocado precalculado (GlassProvider), tinte
// según el deslizador de Ajustes ▸ Aspecto, reflejo especular arriba, borde fino luminoso y sombra.
// Sin shaders: funciona igual con el renderizador por software de Qt (VirtualBox) y con GPU.
//   originX/originY: posición de la superficie (ventana layer-shell) en la pantalla.
Item {
    id: g
    property real radius: Theme.widgetRadius
    readonly property var win: Window.window
    property real originX: win && win.originX !== undefined ? win.originX : 0
    property real originY: win && win.originY !== undefined ? win.originY : 0
    property real tintBoost: 0          // los menús y paneles emergentes van algo más tintados que los widgets
    property bool shadow: true
    property bool rim: true
    // Pintado en imagen se pide una sola vez, con los colores a los que se llega al cambiar de aspecto, y se funde sobre el de
    // antes (se repintaba cinco o seis veces y llegaba tarde). Con el compositor los colores ya van fundiéndose
    property color tintColor: Quick.realBlur ? Theme.glassTintColor : Theme.glassTintTo
    property real mix: 1; property int mixMs: 210
    // El de antes sigue debajo mientras entra el nuevo. Si lo de fuera está atenuado (Aplicaciones con una carpeta abierta), los dos
    // sumarían y al acabar daría un salto: el de debajo se va lo justo para que entre ambos tapen siempre lo mismo
    property real thru: 1
    readonly property real under: mix >= 1 || thru >= 1 ? 1 : (1 - mix) / (1 - mix * thru)
    onMixChanged: { let p = 1; if (mix < 1) for (let i = g; i; i = i.parent) p *= i.opacity; thru = p }
    NumberAnimation { id: mixGo; target: g; property: "mix"; from: 0; to: 1; duration: g.mixMs; easing.type: Easing.InOutQuad
                      onFinished: if (g.want !== "" && g.want !== g.asked) g.request(g.want) }
    property bool rewall: false      // recorte de otro fondo de pantalla: también entra fundido
    // Otro material con la misma forma (reducir la transparencia, más contraste, Liquid Glass): también fundido
    property string shownMaterial: ""
    function flip(n) {
        if (front === n) return
        const m = material; if (Theme.turning || rewall || (late && shownMaterial === "") || (shownMaterial !== "" && shownMaterial !== m && !moving && !resizing && !fresh)) { mixMs = Math.max(1, Theme.turning || rewall ? Theme.tSlower - 60 : Theme.tBase); mixGo.restart() }
        rewall = false; shownMaterial = m; front = n
    }
    property bool late: false           // ya se está viendo: si el primer recorte llega ahora, entra fundido
    property bool leftOnly: false
    property bool glint: false          // brillo que sigue al puntero (botones y cápsulas de vidrio, Dock)
    readonly property real scrW: win && win.scrW !== undefined ? win.scrW : UiState.sw
    readonly property real scrH: win && win.scrH !== undefined ? win.scrH : UiState.sh        // redondear solo las esquinas izquierdas (barras laterales)

    // Posición global para recortar el fondo desenfocado correcto
    property point gp: Qt.point(0, 0)
    function sync() { const p = g.mapToItem(null, 0, 0); gp = Qt.point(Math.round(p.x + originX), Math.round(p.y + originY)) }
    onXChanged: sync(); onYChanged: sync()
    // Sin GPU (máquinas virtuales) nunca se calcula la lente: cuesta CPU que el compositor necesita para dibujar
    // Cambiando de tamaño (Dock que se amplía, paneles que crecen): recortes rápidos sin lente mientras dura; la lente
    // solo al asentarse. Así la animación no satura la CPU recalculando la refracción cada 70 ms (iba a golpes en VM)
    property bool resizing: false
    onWidthChanged: { sync(); resizing = true; still.restart() }
    onHeightChanged: { sync(); resizing = true; still.restart() }
    // Lo que aún no se ha visto (los nombres del Dock, un aviso que no ha salido) no pide su cristal: al arrancar se
    // calculaban decenas para nada. Al aparecer se hace en el momento, para que no salga el texto sin su cristal
    // (los muy grandes, que tardarían, se preparan antes como siempre)
    property bool seen: false
    Component.onCompleted: { seen = visible; sync(); bufA.asynchronous = false; put(bufA, want); asked = want; bufA.asynchronous = true; hurry() }
    // Recién aparecido (o con otro contenido, como un menú): el recorte se hace en el momento. En segundo plano, durante los
    // primeros fotogramas se veía el de antes estirado, o solo media tarjeta
    property bool fresh: false
    function hurry() { if (width * height > 420000) return; fresh = true; freshT.restart(); Qt.callLater(loadNow) }
    Timer { id: freshT; interval: 90; onTriggered: g.fresh = false }
    function loadNow() {
        if (gone) return
        const f = front === 0 ? bufA : bufB
        if (want === "" || !visible || (f.source == want && f.status === Image.Ready)) return
        mixGo.complete()
        const back = front === 0 ? bufB : bufA
        asked = want
        if (back.source == want) { if (back.status === Image.Ready) { flip(1 - front); return } back.source = "" }
        back.asynchronous = false; put(back, want); back.asynchronous = true
    }
    // Los padres pueden moverse o escalarse (animaciones de entrada): se vuelve a calcular al aparecer y al asentarse
    onVisibleChanged: if (visible) { const first = !seen; if (first) { fresh = true; seen = true } sync(); if (first && width * height <= 420000) loadNow(); settle.restart(); hurry() }
    Timer { id: settle; interval: 450; onTriggered: g.sync() }
    // Escala de la pantalla (125 %, 150 %, Retina…): el borde, las esquinas y la sombra, en píxeles reales (menos las
    // barras laterales mientras se arrastra la ventana, que se regeneran en cada fotograma)
    readonly property string scale2: Screen.devicePixelRatio > 1 && !(g.leftOnly && (g.moving || g.resizing)) ? Screen.devicePixelRatio.toFixed(3) + "x_" : ""
    property int version: 0
    // Solo al cambiar el fondo de pantalla (antes con cualquier ajuste: recalculaba todo el cristal y daba tirones)
    readonly property string wallpaperNow: Settings.wallpaper
    onWallpaperNowChanged: { g.rewall = painted; g.version++ }

    // Sin desenfoque real, el material entero (tinte, reflejo, bordes y sombra) va ya pintado en la imagen del recorte:
    // una sola capa por fotograma en vez de siete (por software, la diferencia entre ir fluido o a golpes)
    property bool vignette: false       // Mission Control: oscurecido y viñeta dentro de la misma imagen
    property bool bare: false           // sin texto encima (Dock): cristal más limpio, sin la compresión de brillo para leer
    property bool soft: tintBoost >= 0.4 // paneles con texto: desenfoque mayor, sin formas reconocibles detrás
    property real shade: 0              // campo de búsqueda: oscurecido por arriba (macOS 27 en modo oscuro)
    readonly property real tintAlpha: Settings.reduceTransparency ? 0.97 : Math.max(0, Math.min(0.97,
        // Con el desenfoque del compositor, el tinte que haga falta para leer encima de lo que hay ahí
        Quick.realBlur ? Math.max(Theme.dark ? 0.40 : 0.5, g.floor, 0.75 * (Theme.glassOpacity + g.tintBoost)) 
        // Pintado aquí: el cristal claro ya aclara lo de detrás por píxel; con menos blanco encima conserva su color
        : (Theme.dark || g.bare ? 1 : 0.55) * Theme.glassOpacity + g.tintBoost))
    readonly property real floor: Quick.realBlur && !g.bare && typeof Quick.glassFloor === "function" && g.width > 2 && g.height > 2
        ? Quick.glassFloor(g.wallpaperNow, g.gp.x, g.gp.y, g.width, g.height, g.scrW, g.scrH, Theme.dark) : 0
    readonly property int shadowLayers: g.shadow && !g.leftOnly ? Math.min(2, Render.shadows) : 0
    readonly property int rimWidth: !g.rim ? 0 : Settings.increaseContrast ? 2 : 1
    readonly property color rimColor: Settings.increaseContrast ? Theme.tone(Qt.rgba(1, 1, 1, 0.6), Qt.rgba(0, 0, 0, 0.55)) : Quick.realBlur ? Theme.glassRim : Theme.glassRimTo
    function hex(c, k) { const v = (x) => Math.round(Math.max(0, Math.min(1, x)) * 255).toString(16).padStart(2, "0"); return v(c.a * k) + v(c.r) + v(c.g) + v(c.b) }
    readonly property string material: "_" + [hex(g.tintColor, g.tintAlpha), Math.round(Theme.glassSpecularTo * 1000), Math.round(g.shade * 1000),
                                              hex(g.rimColor, 1), hex(Theme.glassRimLowTo, 1), g.rimWidth, hex(Theme.shadowTo, 1), g.shadowLayers].join("_") + (g.vignette ? "_V" : g.bare ? "_D" : "")
    readonly property int mSide: shadowLayers > 0 ? 7 : 0      // GlassProvider::ShadowSide / ShadowBottom
    readonly property int mBottom: shadowLayers > 0 ? 14 : 0
    // En movimiento (arrastrar la ventana): recortes rápidos sin lente (con sus esquinas redondeadas) cada fotograma
    // posible; al detenerse, el recorte completo con lente y luz en el borde.
    property bool moving: false
    function _moved() { sync(); if (win && win.titlebarHeight !== undefined) { moving = true; still.restart() } }
    onOriginXChanged: _moved()
    onOriginYChanged: _moved()
    Timer { id: still; interval: 180; onTriggered: { g.moving = false; g.resizing = false } }
    // Fondo desenfocado recortado (GlassProvider). Doble búfer con carga en segundo plano: el recorte nuevo se
    // calcula en otro hilo y solo se muestra cuando está listo, así las animaciones (paneles que aparecen, Dock que se
    // amplía, ventanas que se mueven) no se frenan esperando al recorte. Como mucho uno cada 70 ms (16 ms moviendo).
    readonly property string want: (g.seen || g.width * g.height > 420000) && !Quick.realBlur && g.width > 2 && g.height > 2
        ? "image://glass/" + g.scale2 + [g.gp.x, g.gp.y, Math.round(g.width), Math.round(g.height), Math.round(g.radius), Math.round(g.scrW), Math.round(g.scrH), g.version].join("_") + (g.leftOnly ? "_L" : g.soft ? "_P" : "_R") + (g.moving || g.resizing || !Render.lens ? "_M" : "_N") + g.material
        : ""
    property int front: 0
    readonly property bool painted: !Quick.realBlur && (front === 0 ? bufA : bufB).status === Image.Ready
    property string asked: ""
    // Cada recorte lleva la medida con la que se pidió: si cambian las sombras (calidad automática), el que se ve no encoge
    // antes de que llegue el nuevo
    function put(b, u) { b.side = mSide; b.foot = mBottom; b.source = u }
    function request(u) {
        if (u === asked) return
        if (mixGo.running) { if (!moving && !resizing) return; mixGo.complete() }      // el de antes aún se ve debajo
        asked = u
        const back = front === 0 ? bufB : bufA
        if (back.source == u && back.status === Image.Ready) { flip(1 - front); return }
        put(back, u)
    }
    onWantChanged: { if (fresh) Qt.callLater(loadNow); else if (!throttle.running) Qt.callLater(ask); else throttle.pending = true }
    property bool gone: false; Component.onDestruction: gone = true      // un submenú que se cierra nada más abrirse
    function ask() { if (gone) return; request(want); throttle.restart() }       // con todo lo que cambia a la vez ya puesto (posición, tamaño, colores)
    Timer { id: throttle; interval: g.moving ? 16 : 70; property bool pending: false
            onTriggered: if (pending) { pending = false; g.request(g.want); restart() } }
    Image {
        id: bufA
        visible: !Quick.realBlur && (g.front === 0 || mixGo.running); opacity: g.front === 0 ? g.mix : g.under
        property int side: 0; property int foot: 0
        x: -side; width: g.width + 2 * side; height: g.height + foot
        cache: false; asynchronous: true; smooth: true   // suavizado: sin bloques al escalar (HiDPI, paneles que se escalan al abrir)
        onStatusChanged: if (status === Image.Ready && source == g.asked) g.flip(0)
    }
    Image {
        id: bufB
        z: g.front === 1 ? 0 : -1
        visible: !Quick.realBlur && (g.front === 1 || mixGo.running); opacity: g.front === 1 ? g.mix : g.under
        property int side: 0; property int foot: 0
        x: -side; width: g.width + 2 * side; height: g.height + foot
        cache: false; asynchronous: true; smooth: true   // suavizado: sin bloques al escalar (HiDPI, paneles que se escalan al abrir)
        onStatusChanged: if (status === Image.Ready && source == g.asked) g.flip(1)
    }
    // Con desenfoque real (Hyprland, con GPU): las mismas capas, dibujadas encima de lo que desenfoca el compositor
    Loader {
        anchors.fill: parent; active: Quick.realBlur
        sourceComponent: Item {
            // Sombra difusa: capas cada vez más anchas y tenues, en lugar de un desenfoque costoso (las mismas que GlassProvider)
            Repeater {
                id: soft
                model: g.shadowLayers > 1 ? 5 : g.shadowLayers * 2
                Rectangle {
                    required property int index
                    readonly property real f: (index + 1) * (soft.count > 2 ? 1.4 : 1.5)
                    x: -f; y: 3 - f / 7; width: g.width + 2 * f; height: g.height - y + 2 * f; radius: g.radius + f
                    color: Theme.shadow; opacity: 0.94 * (soft.count - index) / (soft.count * (soft.count + 1))
                }
            }
            // Tinte (deslizador ultratransparente ↔ tintado); barras laterales (leftOnly): esquinas derechas rectas
            // recortando un rectángulo más ancho
            Item {
                anchors.fill: parent; clip: g.leftOnly
                Rectangle { width: parent.width + (g.leftOnly ? g.radius : 0); height: parent.height; radius: g.radius; color: g.tintColor; opacity: g.tintAlpha
                            Behavior on opacity { NumberAnimation { duration: Theme.tSlow; easing.type: Easing.InOutQuad } } }
                Rectangle {
                    visible: g.shade > 0; width: parent.width; height: parent.height; radius: g.radius
                    gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(0, 0, 0, g.shade) } GradientStop { position: 1; color: "transparent" } }
                }
                // Reflejo superior: refracción uniforme de Golden Gate
                Rectangle {
                    width: parent.width + (g.leftOnly ? g.radius : 0); height: parent.height; radius: g.radius
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, Theme.glassSpecular) }
                        GradientStop { position: 0.35; color: Qt.rgba(1, 1, 1, 0) }
                        GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, Theme.glassSpecular * 0.35) }
                    }
                }
            }
            // Filo con la luz desde arriba a la izquierda (GlassProvider::rimLight, el mismo que por software)
            Image { visible: g.rimWidth > 0; anchors.fill: parent; asynchronous: true
                    source: g.width > 2 && g.height > 2 ? "image://glass/" + g.scale2 + "filo_" + [Math.round(g.width), Math.round(g.height), Math.round(g.radius), g.hex(g.rimColor, 1), g.hex(Theme.glassRimLow, 1), Math.max(1, g.rimWidth), g.leftOnly ? "L" : "R"].join("_") : "" }
        }
    }
    Loader { anchors.fill: parent; active: g.glint; sourceComponent: Glint { radius: g.radius } }
}
