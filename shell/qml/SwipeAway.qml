import QtQuick
import BCShell

// Deslizar hacia la derecha para quitar algo (avisos), como en macOS: arrastrando o con dos dedos en el trackpad. La
// tarjeta sigue al dedo y se desvanece; si no llega (o no se lanza con fuerza), vuelve a su sitio.
// Uso, como último hijo de la tarjeta: SwipeAway { card: tarjeta; onGone: … }
Item {
    id: sw
    property Item card: parent
    property real reach: 0.3            // parte del ancho que hay que pasar
    signal gone()
    anchors.fill: parent
    function leave() { back.stop(); out.restart() }
    function settle(v) { if (card.x > card.width * reach || (v > 700 && card.x > 12)) leave(); else back.restart() }
    function follow(x) { back.stop(); card.x = Math.max(0, x) }
    Binding { target: sw.card; property: "opacity"; value: 1 - 0.75 * Math.min(1, sw.card.x / Math.max(1, sw.card.width)); when: sw.card.x > 0 && !out.running; restoreMode: Binding.RestoreBindingOrValue }
    DragHandler {
        id: drag; target: null; yAxis.enabled: false; dragThreshold: 6
        property real from: 0
        onActiveChanged: if (active) { back.stop(); from = sw.card.x } else sw.settle(centroid.velocity.x)
        onActiveTranslationChanged: if (active) sw.follow(from + activeTranslation.x)
    }
    // Dos dedos: solo el movimiento horizontal, para no estorbar al desplazamiento de la lista
    WheelHandler {
        orientation: Qt.Horizontal; target: null; acceptedDevices: PointerDevice.TouchPad | PointerDevice.Mouse
        enabled: !out.running
        onWheel: (e) => { const d = e.pixelDelta.x || e.angleDelta.x / 4
                          if (Math.abs(e.angleDelta.y) >= Math.abs(e.angleDelta.x)) { e.accepted = false; return }
                          sw.follow(sw.card.x + d); rest.restart() }
    }
    Timer { id: rest; interval: 140; onTriggered: sw.settle(0) }
    NumberAnimation { id: back; target: sw.card; property: "x"; to: 0; duration: Theme.tBase; easing: Theme.springSmooth }
    ParallelAnimation {
        id: out
        NumberAnimation { target: sw.card; property: "x"; to: sw.card.width + 30; duration: Theme.reducedMotion ? 0 : 200; easing.type: Easing.OutCubic }
        NumberAnimation { target: sw.card; property: "opacity"; to: 0; duration: Theme.reducedMotion ? 0 : 180 }
        onFinished: sw.gone()
    }
}
