import QtQuick
import QtQuick.Window
import BCShell

// Borde de desplazamiento suave (como en macOS): el contenido se funde con el fondo al salir por arriba o por abajo, en
// lugar de quedar el texto partido. Para fondos lisos; en barras de cristal, cada fila usa Theme.edge().
Item {
    id: e
    property Flickable flick
    property color color: (Window.window && Window.window.awake !== undefined ? Window.window.awake : Window.active) ? Theme.windowBg : Theme.windowBgInactive
    property real size: 26
    property bool upper: true
    x: flick ? flick.x : 0; y: flick ? flick.y : 0; width: flick ? flick.width : 0; height: flick ? flick.height : 0; z: 40
    Component.onCompleted: if (flick && parent !== flick.parent) parent = flick.parent
    visible: flick !== null && flick.visible
    // Si la lista llega a una esquina de la ventana, el fundido se aparta de ella: es rectangular y taparía la redondez
    property int moved: 0        // se suma 1 cuando la lista cambia de sitio en la ventana (un panel que entra de lado)
    readonly property var gap: {
        const w = Window.window; if (moved < 0 || !flick || !w || w.sh === undefined || width <= 0 || !visible) return [0, 0, 0]
        const sh = w.sh, a = flick.mapToItem(null, 0, 0), r = Theme.radiusWindow, H = w.height - sh
        if (sh <= 0 || a.y + height < H - r + 2 || x + y + w.width < 0) return [0, 0, 0]
        return [Math.max(0, r - (a.x - sh)), Math.max(0, r - (w.width - sh - a.x - width)), a.y + height > H - 1 ? 1 : 0]
    }
    readonly property color none: Qt.rgba(color.r, color.g, color.b, 0)
    readonly property real above: flick ? flick.contentY - flick.originY : 0
    readonly property real below: flick ? flick.contentHeight + flick.originY - flick.contentY - flick.height : 0
    Rectangle { visible: e.upper && e.above > 1; width: parent.width; height: e.size; opacity: Math.min(1, e.above / 10)
                gradient: Gradient { GradientStop { position: 0; color: e.color } GradientStop { position: 0.25; color: Qt.rgba(e.color.r, e.color.g, e.color.b, 0.9) } GradientStop { position: 1; color: e.none } } }
    Rectangle { visible: e.below > 1; anchors.bottom: parent.bottom; anchors.bottomMargin: e.gap[2]; x: e.gap[0]; width: parent.width - e.gap[0] - e.gap[1]; height: e.size; opacity: Math.min(1, e.below / 10)
                gradient: Gradient { GradientStop { position: 0; color: e.none } GradientStop { position: 0.75; color: Qt.rgba(e.color.r, e.color.g, e.color.b, 0.9) } GradientStop { position: 1; color: e.color } } }
    // El último píxel es el filo de la ventana: sin esto, lo que pasa por debajo lo teñía
    Line { visible: e.gap[2] > 0 && e.below > 1; y: parent.height - t; x: e.gap[0]; width: parent.width - e.gap[0] - e.gap[1]
                opacity: Math.min(0.9985, e.below / 10); color: Window.window && Window.window.rim !== undefined ? Window.window.rim : e.color }
}
