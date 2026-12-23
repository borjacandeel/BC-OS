import QtQuick
import BCShell

// Efecto «genio» de macOS al minimizar al Dock (y su inverso al restaurar), sin shaders: la captura de la ventana
// (grim) se corta en franjas horizontales y cada franja se estrecha y cae hacia el icono del Dock con su propio
// avance (las de abajo van primero), lo que dibuja el embudo característico.
Item {
    id: g
    anchors.fill: parent
    property string source: ""
    property rect from: Qt.rect(0, 0, 0, 0)
    property point target: Qt.point(0, 0)
    property real iconSize: 46
    property point offset: Qt.point(0, 0)   // origen de la superficie (solo ocupa la zona del efecto, no toda la pantalla)
    property real p: 0                  // 0 = ventana, 1 = dentro del Dock
    property bool reverse: false
    signal finished()

    function run(src, rect, dockPoint, icon, back) {
        source = ""; from = rect; source = src
        target = dockPoint; iconSize = icon; reverse = back
        p = back ? 1 : 0
        anim.from = back ? 1 : 0; anim.to = back ? 0 : 1
        // Por software, algo más corto (menos fotogramas que dibujar) y con curva suave
        anim.duration = Theme.d((back ? Theme.durRestore : Theme.durMinimize) * (scaleMode ? 0.75 : 1))
        anim.restart()
    }
    // Antes de empezar, la captura se muestra quieta encima de la ventana unos milisegundos (lo que tarda la capa en
    // aparecer); entonces se avisa (began) para ocultar la ventana real: así no hay parpadeo entre ventana y genio
    signal began()
    SequentialAnimation {
        id: anim
        property alias from: na.from
        property alias to: na.to
        property alias duration: na.duration
        PauseAnimation { duration: 70 }
        ScriptAction { script: g.began() }
        NumberAnimation { id: na; target: g; property: "p"; easing.type: Easing.InOutQuad }
        onFinished: { g.source = ""; g.finished() }
    }

    function clamp(x) { return Math.max(0, Math.min(1, x)) }
    function ease(x) { return x < 0.5 ? 2 * x * x : 1 - Math.pow(-2 * x + 2, 2) / 2 }

    // Genio de macOS en dos fases, como en macOS: 1) la parte de abajo de la ventana se estrecha en un embudo curvo
    // hacia el icono (la de arriba sigue ancha); 2) la ventana entera se desliza por el embudo y se comprime dentro
    // del icono. Se dibuja con franjas horizontales (sin shaders): también fluido por software.
    readonly property bool simple: false
    // Efecto «escala» (Ajustes ▸ Escritorio y Dock): la ventana encoge entera hacia el icono, como la opción de macOS
    readonly property bool scaleMode: Settings.minimizeEffect === "escala"
    readonly property real y0: from.y
    readonly property real y1: target.y - iconSize / 2               // borde superior del icono
    readonly property real dist: Math.max(1, y1 - y0)
    readonly property real bend: clamp(p / 0.42)                       // fase 1: curvatura del embudo
    readonly property real slide: Math.pow(clamp((p - 0.3) / 0.7), 1.35)  // fase 2: deslizamiento (algo solapado)
    function smooth(t) { t = clamp(t); return t * t * (3 - 2 * t) }
    // Posición de una fila (0 = arriba de la ventana) a lo largo del embudo, 0..1 (1 = dentro del icono)
    function rowT(v) { const h = from.height / dist; return Math.min(1, v * h + slide * (1 + h) * 1.0) }
    function halfW(t) { return from.width / 2 + (iconSize / 2 - from.width / 2) * bend * smooth(t) }
    function centerX(t) { const cx = from.x + from.width / 2; return cx + (target.x - cx) * bend * smooth(t) }
    // Dibujado fila a fila en C++ con bordes suavizados (GenieItem): sin escalones ni pixelado
    // Con GPU: malla deformada en la GPU (fluida a 60 fps en gráficas integradas); por software, fila a fila en C++
    Image {
        id: scaled
        visible: g.scaleMode && g.source !== ""
        sourceSize: Qt.size(g.from.width, g.from.height)
        source: g.scaleMode && g.source.indexOf("file://") === 0 ? "image://redonda/" + Theme.windowRadius + "/0/" + g.source.substring(7) : ""
        cache: false; smooth: true; mipmap: true; asynchronous: false
        // Tamaño final: el lado mayor de la ventana cabe en el icono (proporciones de la ventana intactas)
        readonly property real k1: g.iconSize / Math.max(1, Math.max(g.from.width, g.from.height))
        readonly property real k: 1 + (k1 - 1) * g.p
        width: g.from.width * k; height: g.from.height * k
        x: (g.from.x + g.from.width / 2) + (g.target.x - g.from.x - g.from.width / 2) * g.p - width / 2 - g.offset.x
        y: (g.from.y + g.from.height / 2) + (g.target.y - g.from.y - g.from.height / 2) * g.p - height / 2 - g.offset.y
        opacity: 1 - g.clamp((g.p - 0.75) / 0.25) * 0.85
    }
    GenieMesh {
        anchors.fill: parent; radius: Theme.windowRadius
        visible: g.source !== "" && !Render.software && !g.scaleMode
        source: Render.software || g.scaleMode ? "" : g.source
        from: Qt.rect(g.from.x - g.offset.x, g.from.y - g.offset.y, g.from.width, g.from.height)
        target: Qt.point(g.target.x - g.offset.x, g.target.y - g.offset.y)
        iconSize: g.iconSize
        progress: g.p
    }
    GenieItem {
        anchors.fill: parent; radius: Theme.windowRadius
        visible: g.source !== "" && Render.software && !g.scaleMode
        source: Render.software && !g.scaleMode ? g.source : ""
        from: Qt.rect(g.from.x - g.offset.x, g.from.y - g.offset.y, g.from.width, g.from.height)
        target: Qt.point(g.target.x - g.offset.x, g.target.y - g.offset.y)
        iconSize: g.iconSize
        progress: g.p
    }
}
