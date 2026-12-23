import QtQuick
import QtQuick.Window
import BCShell

// Borde de desplazamiento suave (como en macOS): el contenido se funde con el fondo al salir por arriba o por abajo, en
// lugar de quedar el texto partido. Para fondos lisos; en barras de cristal, cada fila usa Theme.edge().
Item {
    id: e
    property Flickable flick
    property color color: Window.active ? Theme.windowBg : Theme.windowBgInactive
    property real size: 26
    property bool upper: true
    x: flick ? flick.x : 0; y: flick ? flick.y : 0; width: flick ? flick.width : 0; height: flick ? flick.height : 0; z: 40
    Component.onCompleted: if (flick && parent !== flick.parent) parent = flick.parent
    readonly property color none: Qt.rgba(color.r, color.g, color.b, 0)
    readonly property real above: flick ? flick.contentY - flick.originY : 0
    readonly property real below: flick ? flick.contentHeight + flick.originY - flick.contentY - flick.height : 0
    Rectangle { visible: e.upper && e.above > 1; width: parent.width; height: e.size; opacity: Math.min(1, e.above / e.size)
                gradient: Gradient { GradientStop { position: 0; color: e.color } GradientStop { position: 0.25; color: Qt.rgba(e.color.r, e.color.g, e.color.b, 0.9) } GradientStop { position: 1; color: e.none } } }
    Rectangle { visible: e.below > 1; anchors.bottom: parent.bottom; width: parent.width; height: e.size; opacity: Math.min(1, e.below / e.size)
                gradient: Gradient { GradientStop { position: 0; color: e.none } GradientStop { position: 0.75; color: Qt.rgba(e.color.r, e.color.g, e.color.b, 0.9) } GradientStop { position: 1; color: e.color } } }
}
