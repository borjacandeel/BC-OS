import QtQuick
import BCShell

// Indicador giratorio de macOS: 12 radios con opacidad decreciente que avanzan a saltos (12 por segundo).
// Solo cambia la rotación 12 veces por segundo: casi sin coste con el renderizador por software.
Item {
    id: sp
    property real size: 20
    property color color: Theme.labelSecondary
    property bool running: visible
    width: size; height: size
    property real step: 0
    NumberAnimation on step { running: sp.running && !Theme.reduced; from: 0; to: 12; duration: 1000; loops: Animation.Infinite }
    Item {
        anchors.fill: parent
        rotation: Math.floor(sp.step) * 30
        Repeater {
            model: 12
            Rectangle {
                width: Math.max(1.5, sp.size * 0.09); height: sp.size * 0.28; radius: width / 2
                x: (sp.size - width) / 2; y: 0
                color: sp.color
                opacity: 1 - index / 12 * 0.85
                transform: Rotation { origin.x: width / 2; origin.y: sp.size / 2; angle: -index * 30 }
            }
        }
    }
}
