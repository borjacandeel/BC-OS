import QtQuick

// Sigue a «on», pero al apagarse aguanta «interval» ms: lo que dura un fundido de salida.
// No vale «abierto || temporizador.running»: según el orden en que Qt avise, el enlace se recalcula antes de que el temporizador
// arranque, da falso un instante y la ventana se destruye y se vuelve a crear (un parpadeo, y el teclado se pierde).
Timer {
    property bool on: false
    property bool held: false
    readonly property bool up: on || held
    onOnChanged: if (on) { stop(); held = true } else restart()
    onTriggered: held = false
    Component.onCompleted: if (on) held = true
}
