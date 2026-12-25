import QtQuick

// Punto de inserción como macOS: barra fina del color de acento que parpadea con fundido suave (no a golpes) y se
// queda fija mientras se escribe o se mueve el cursor. Sin animación continua: un temporizador cada 530 ms y solo
// 140 ms de fundido, así no mantiene el dibujo a 60 fps mientras un campo tiene el foco.
// Uso: TextInput { cursorDelegate: TextCursor {} }
Rectangle {
    id: c
    width: 2
    radius: 1
    color: glow ? Theme.tone("#FFFFFF", Theme.accent) : Theme.accent
    property bool glow: false     // Spotlight y Aplicaciones: cursor blanco con halo azul y ámbar (macOS 27)
    Image {
        visible: c.glow && opacity > 0; opacity: Theme.night; anchors.centerIn: parent; width: Math.round(c.height * 0.95); height: Math.round(c.height * 1.9)
        source: visible && height > 0 ? "image://redonda/brillo" : ""; sourceSize: Qt.size(width, height)
    }
    antialiasing: true
    property bool on: true
    // Sin el foco no hay cursor (ni temporizador): Qt no esconde el de los delegados y salían dos a la vez
    readonly property bool shown: !parent || parent.cursorVisible !== false
    opacity: on && shown ? 1 : 0
    Behavior on opacity { enabled: !Theme.reduced; NumberAnimation { duration: Theme.tFast; easing.type: Easing.InOutQuad } }
    function wake() { on = true; blink.restart() }
    Timer {
        id: blink
        interval: 530; repeat: true
        running: c.visible && c.shown && Qt.application.state === Qt.ApplicationActive
        onRunningChanged: c.on = true
        onTriggered: c.on = !c.on
    }
    // Escribir o mover el cursor lo deja encendido (como macOS)
    Connections {
        target: c.parent
        ignoreUnknownSignals: true
        function onCursorPositionChanged() { c.wake() }
        function onTextChanged() { c.wake() }
    }
}
