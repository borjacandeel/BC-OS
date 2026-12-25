import QtQuick
import QtQuick.Shapes
import QtQuick.Window
import BCShell

// Popover de macOS: burbuja con flecha que apunta al control que la abre (debajo si cabe; si no, encima).
// Aparece creciendo desde la punta de la flecha y se cierra al pulsar fuera o con Esc.
//   Popover { id: p; Text { … } }   …   p.show(boton)
// Se coloca sobre toda la ventana (padre = contentItem de la ventana).
Item {
    id: pop
    default property alias content: inner.data
    property Item source: null
    property bool open: false
    property real padding: 14
    property real arrowW: 20
    property real arrowH: 9
    property real radius: 12
    property real margin: 8 + (Window.window && Window.window.sh || 0)      // sin salirse del marco: alrededor va la sombra
    // Tamaño del contenido: el implícito del primer hijo, salvo que se fije
    property real contentWidth: inner.children.length ? inner.children[0].implicitWidth || inner.children[0].width : 0
    property real contentHeight: inner.children.length ? inner.children[0].implicitHeight || inner.children[0].height : 0
    // Si no cabe en la ventana, la burbuja llega hasta el margen y lo de dentro se desplaza
    readonly property real shownH: height > 0 ? Math.min(contentHeight, Math.max(80, height - 2 * margin - 2 * padding)) : contentHeight
    signal closed()
    function show(src) { if (src) source = src; place(); open = true }
    function hide() { if (open) { open = false; closed() } }
    function toggle(src) { if (open) hide(); else show(src) }

    parent: Window.window ? Window.window.contentItem : null
    anchors.fill: parent
    z: 1000
    visible: open || bubble.opacity > 0.01

    // Rectángulo del control en coordenadas del popover
    property rect src: Qt.rect(0, 0, 0, 0)
    property bool below: true
    property bool pinned: true          // la flecha toca el control; si no cabe ni arriba ni abajo, sin flecha y dentro de la ventana
    readonly property real ah: pinned ? arrowH : 0
    function place() {
        if (!source || !parent) return
        const p = source.mapToItem(pop, 0, 0)
        src = Qt.rect(p.x, p.y, source.width, source.height)
        const h = contentHeight + 2 * padding + arrowH
        const roomBelow = pop.height - (src.y + src.height) - margin, roomAbove = src.y - margin
        below = h <= roomBelow || (h > roomAbove && roomBelow >= roomAbove)
        pinned = h <= (below ? roomBelow : roomAbove)
    }
    property bool settled: false        // abierta y quieta
    property bool glide: true           // que la burbuja anime su tamaño; no, si lo de dentro ya se despliega solo
    onOpenChanged: if (!open) settled = false; else { place(); settle.restart(); inner.forceActiveFocus() }
    // Si el control aún se está moviendo (una fila que entra, una lista que se desplaza), la burbuja va pegada a él hasta que se para
    Timer { id: settle; interval: 16; repeat: true; property int n: 0; onRunningChanged: if (running) n = 0
            onTriggered: { if (++n >= 20) { stop(); pop.place(); pop.settled = pop.open; return }
                           if (pop.source && pop.parent) { const p = pop.source.mapToItem(pop, 0, 0); pop.src = Qt.rect(p.x, p.y, pop.source.width, pop.source.height) } } }

    MouseArea { anchors.fill: parent; enabled: pop.open; onClicked: pop.hide(); onWheel: (w) => w.accepted = true }

    Item {
        id: bubble
        width: pop.contentWidth + 2 * pop.padding
        height: pop.shownH + 2 * pop.padding + pop.ah
        // Si lo de dentro crece o encoge ya abierto (resultados, opciones), la burbuja le sigue sin saltos
        Behavior on width { enabled: pop.settled; NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
        Behavior on height { enabled: pop.settled && pop.glide; NumberAnimation { id: tall; duration: Theme.tBase; easing: Theme.springSmooth } }
        x: Math.max(pop.margin, Math.min(pop.width - width - pop.margin, pop.src.x + pop.src.width / 2 - width / 2))
        y: Math.max(pop.margin, Math.min(pop.height - height - pop.margin, pop.below ? pop.src.y + pop.src.height : pop.src.y - height))
        readonly property real tipX: Math.max(pop.radius + pop.arrowW / 2, Math.min(width - pop.radius - pop.arrowW / 2, pop.src.x + pop.src.width / 2 - x))
        opacity: pop.open ? 1 : 0
        Behavior on opacity { id: bh1; NumberAnimation { duration: Theme.dur(bh1.targetValue === 1 ? 140 : 180); easing: Theme.springSmooth } }
        transform: Scale {
            origin.x: bubble.tipX; origin.y: pop.below ? 0 : bubble.height
            xScale: pop.open ? 1 : 0.86; yScale: xScale
            Behavior on xScale { id: bh2; NumberAnimation { duration: Theme.dur(bh2.targetValue === 1 ? 260 : 180); easing: bh2.targetValue === 1 ? Theme.springSnappy : Theme.springSmooth } }
        }
        MouseArea { anchors.fill: parent; onWheel: (w) => w.accepted = true }   // los clics dentro no lo cierran

        // Sombra suave (dos capas, sin shaders)
        Rectangle { x: -2; y: (pop.below ? pop.ah : 0) + 4; width: parent.width + 4; height: parent.height - pop.ah; radius: pop.radius + 2; color: Qt.rgba(0, 0, 0, Theme.mix(0.30, 0.10)) }
        Rectangle { x: -6; y: (pop.below ? pop.ah : 0) + 8; width: parent.width + 12; height: parent.height - pop.ah; radius: pop.radius + 6; color: Qt.rgba(0, 0, 0, Theme.mix(0.16, 0.05)) }

        Shape {
            anchors.fill: parent
            layer.enabled: GraphicsInfo.api !== GraphicsInfo.Software; layer.samples: 4   // bordes suaves con GPU
            ShapePath {
                id: sp
                readonly property real w: bubble.width
                readonly property real t: pop.below ? pop.ah : 0                       // borde superior de la caja
                readonly property real b: pop.below ? bubble.height : bubble.height - pop.ah
                readonly property real r: pop.radius
                readonly property real ax: bubble.tipX
                readonly property real aw: pop.arrowW / 2
                fillColor: Theme.tone(Qt.rgba(0.16, 0.16, 0.18, 1), Qt.rgba(0.98, 0.98, 0.99, 1))
                strokeColor: Theme.tone(Qt.rgba(1, 1, 1, 0.16), Qt.rgba(0, 0, 0, 0.13))
                strokeWidth: 1
                startX: sp.r; startY: sp.t
                // Arriba (con la flecha si va debajo del control); la punta es curva, como en macOS
                PathLine { x: pop.below ? sp.ax - sp.aw : sp.w - sp.r; y: sp.t }
                PathQuad { x: pop.below ? sp.ax : sp.w - sp.r; y: pop.below ? 0 : sp.t; controlX: pop.below ? sp.ax - 2 : sp.w - sp.r; controlY: pop.below ? 0.5 : sp.t }
                PathQuad { x: pop.below ? sp.ax + sp.aw : sp.w - sp.r; y: sp.t; controlX: pop.below ? sp.ax + 2 : sp.w - sp.r; controlY: pop.below ? 0.5 : sp.t }
                PathLine { x: sp.w - sp.r; y: sp.t }
                PathArc { x: sp.w; y: sp.t + sp.r; radiusX: sp.r; radiusY: sp.r }
                PathLine { x: sp.w; y: sp.b - sp.r }
                PathArc { x: sp.w - sp.r; y: sp.b; radiusX: sp.r; radiusY: sp.r }
                // Abajo (con la flecha si va encima del control)
                PathLine { x: !pop.below ? sp.ax + sp.aw : sp.r; y: sp.b }
                PathQuad { x: !pop.below ? sp.ax : sp.r; y: !pop.below ? bubble.height : sp.b; controlX: !pop.below ? sp.ax + 2 : sp.r; controlY: !pop.below ? bubble.height - 0.5 : sp.b }
                PathQuad { x: !pop.below ? sp.ax - sp.aw : sp.r; y: sp.b; controlX: !pop.below ? sp.ax - 2 : sp.r; controlY: !pop.below ? bubble.height - 0.5 : sp.b }
                PathLine { x: sp.r; y: sp.b }
                PathArc { x: 0; y: sp.b - sp.r; radiusX: sp.r; radiusY: sp.r }
                PathLine { x: 0; y: sp.t + sp.r }
                PathArc { x: sp.r; y: sp.t; radiusX: sp.r; radiusY: sp.r }
            }
        }
        Flickable {
            contentHeight: pop.contentHeight + 2 * pop.padding - 8; interactive: pop.contentHeight > pop.shownH + 1; boundsBehavior: Flickable.StopAtBounds
            // Recorta solo mientras cambia de alto (con aire alrededor, para el anillo de foco de los campos)
            x: 4; y: (pop.below ? pop.ah : 0) + 4; width: bubble.width - 8; height: bubble.height - pop.ah - 8; clip: tall.running || interactive
            FocusScope {
                id: inner
                x: pop.padding - 4; y: x
                width: pop.contentWidth; height: pop.contentHeight
                Keys.onEscapePressed: pop.hide()
            }
        }
    }
}
