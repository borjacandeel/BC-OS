import QtQuick
import BCShell

// Efecto «genio» de macOS al minimizar al Dock (y su inverso al restaurar). La forma está en src/genieshape.h: los lados
// se curvan hacia el hueco del Dock mientras el borde de abajo se estira hasta él, y después el de arriba baja por el
// embudo; el último fotograma es, exactamente, la miniatura que queda en el Dock.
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
    property int side: 0                // Dock: 0 abajo, 1 izquierda, 2 derecha
    property bool shadow: false         // la ventana llevaba la sombra de las apps de BC: se desvanece al arrancar
    property bool waiting: false        // esperando a que el primer fotograma esté en pantalla
    signal finished()
    signal began()

    function run(src, rect, dockPoint, icon, back) {
        clock.running = false
        source = ""; from = rect; target = dockPoint; iconSize = icon; reverse = back
        p = back ? 1 : 0
        source = src
        waiting = true
        late.restart()
    }
    // La captura se enseña quieta encima de la ventana y la animación no empieza hasta que ese fotograma ha salido de
    // verdad (frameShown, lo llama la superficie). Antes eran 70 ms fijos: en una gráfica lenta la capa tardaba más, la
    // ventana desaparecía sin nada encima y el genio empezaba por la mitad.
    function frameShown() { if (waiting) start(); else if (clock.running) shown += 1 }
    // Fluidez real de cada genio: fotogramas que han llegado a la pantalla (sale en el registro y en bc-diagnostico)
    property int shown: 0
    property real took: 0
    property real worst: 0
    function start() { waiting = false; shown = 0; took = 0; worst = 0; late.stop(); clock.running = true; began() }
    Timer { id: late; interval: 400; onTriggered: if (g.waiting) g.start() }
    // Avance por fotograma con un tope por paso: si el equipo se atasca un instante, la animación se alarga un poco en
    // vez de saltarse la parte del embudo. Sin recortar la duración por el nivel gráfico (se veía a la mitad de tiempo).
    FrameAnimation {
        id: clock
        running: false
        onTriggered: {
            const ms = (g.reverse ? Theme.durRestore : Theme.durMinimize) * Math.max(1, Render.animScale) * (g.scaleMode ? 0.7 : 1)
            const step = Math.min(frameTime, 0.034) * 1000 / ms
            const v = g.reverse ? g.p - step : g.p + step
            g.took += frameTime * 1000; g.worst = Math.max(g.worst, frameTime * 1000)
            g.p = Math.max(0, Math.min(1, v))
            if (g.reverse ? v <= 0 : v >= 1) {
                running = false
                console.info("genio: " + g.shown + " fotogramas en " + Math.round(g.took) + " ms (" + Math.round(g.shown * 1000 / Math.max(1, g.took)) + " fps), el peor " + Math.round(g.worst) + " ms")
                g.finished()
            }
        }
    }
    function clear() { if (!clock.running && !waiting) source = "" }

    function clamp(x) { return Math.max(0, Math.min(1, x)) }
    // Efecto «escala» (Ajustes ▸ Escritorio y Dock): la ventana encoge entera hacia el icono, como la opción de macOS
    readonly property bool scaleMode: Settings.minimizeEffect === "escala"
    readonly property real pe: p * p * (3 - 2 * p)      // avance suavizado (escala)
    // Sombra de la ventana: al arrancar se desvanece en vez de desaparecer de golpe
    BorderImage {
        visible: g.shadow && g.source !== "" && opacity > 0
        x: g.from.x - g.offset.x - 32; y: g.from.y - g.offset.y - 32
        width: g.from.width + 64; height: g.from.height + 64
        source: "qrc:/BCShell/assets/window-shadow.png"
        border { left: 64; right: 64; top: 64; bottom: 64 }
        opacity: 0.85 * g.clamp(1 - g.p / 0.12)
    }
    // Con GPU, malla deformada en la GPU; por software, fila a fila en C++
    Image {
        id: scaled
        visible: g.scaleMode && g.source !== ""
        sourceSize: Qt.size(g.from.width, g.from.height)
        source: g.scaleMode && g.source.indexOf("file://") === 0 ? "image://redonda/" + Theme.windowRadius + "/0/" + g.source.substring(7) : ""
        cache: false; smooth: true; mipmap: true; asynchronous: false
        // Tamaño final: el lado mayor de la ventana cabe en el icono (proporciones de la ventana intactas)
        readonly property real k1: g.iconSize / Math.max(1, Math.max(g.from.width, g.from.height))
        readonly property real k: 1 + (k1 - 1) * g.pe
        width: g.from.width * k; height: g.from.height * k
        x: (g.from.x + g.from.width / 2) + (g.target.x - g.from.x - g.from.width / 2) * g.pe - width / 2 - g.offset.x
        y: (g.from.y + g.from.height / 2) + (g.target.y - g.from.y - g.from.height / 2) * g.pe - height / 2 - g.offset.y
    }
    GenieMesh {
        anchors.fill: parent; radius: Theme.windowRadius
        visible: g.source !== "" && !Render.software && !g.scaleMode
        source: Render.software || g.scaleMode ? "" : g.source
        from: Qt.rect(g.from.x - g.offset.x, g.from.y - g.offset.y, g.from.width, g.from.height)
        target: Qt.point(g.target.x - g.offset.x, g.target.y - g.offset.y)
        iconSize: g.iconSize; side: g.side
        progress: g.p
    }
    GenieItem {
        anchors.fill: parent; radius: Theme.windowRadius
        visible: g.source !== "" && Render.software && !g.scaleMode
        source: Render.software && !g.scaleMode ? g.source : ""
        from: Qt.rect(g.from.x - g.offset.x, g.from.y - g.offset.y, g.from.width, g.from.height)
        target: Qt.point(g.target.x - g.offset.x, g.target.y - g.offset.y)
        iconSize: g.iconSize; side: g.side
        progress: g.p
    }
}
