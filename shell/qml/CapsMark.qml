import QtQuick
import BCShell

// Marca de Bloq Mayús dentro de los campos de contraseña, como en macOS: flecha con base en una tecla redondeada.
// Uso: CapsMark { input: elCampo; color: … }  — ocupa sitio solo cuando está puesto.
Item {
    id: m
    property Item input: null
    property color color: Theme.textSecondary
    readonly property bool on: caps.on
    width: on ? 20 : 0; height: 18
    Behavior on width { NumberAnimation { duration: Theme.tFast; easing.type: Easing.OutCubic } }
    opacity: on ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
    Accessible.role: Accessible.StaticText
    Accessible.name: qsTr("Bloq Mayús activado")
    CapsLock { id: caps; watching: m.input !== null && m.input.activeFocus }
    Rectangle { anchors.fill: parent; radius: 5; color: "transparent"; border.width: 1.3; border.color: m.color }
    // Flecha: cabeza girada 45°, recortada por la mitad, tallo y base
    Item { x: 5; y: 3; width: 10; height: 5; clip: true
           Rectangle { x: 1.5; y: 1.2; width: 7; height: 7; rotation: 45; color: m.color; antialiasing: true } }
    Rectangle { x: 8; y: 8; width: 4; height: 3; color: m.color }
    Rectangle { x: 8; y: 12.4; width: 4; height: 1.8; color: m.color }
}
