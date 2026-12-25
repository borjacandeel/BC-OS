import QtQuick
import BCShell

// Regulador de la edición de Fotos, como el de macOS: la barra es el propio control, con el nombre dentro, el valor a la
// derecha y el relleno desde el centro (o desde la izquierda si va de 0 a 1). Doble clic: vuelve a cero.
Item {
    id: s
    property string label: ""
    property real value: 0
    property real from: -1
    property real to: 1
    property string shown: Math.round(value * 100) + ""
    signal moved(real v)
    signal released()
    width: parent ? parent.width : 220; height: 30
    readonly property real zero: from < 0 ? -from / (to - from) : 0
    property real at: Math.max(0, Math.min(1, (value - from) / (to - from)))
    Behavior on at { enabled: !m.moving; NumberAnimation { duration: Theme.tFast; easing.type: Easing.OutQuad } }
    function put(v) { v = Math.max(from, Math.min(to, v)); const step = (to - from) / 200; v = Math.abs(v) < step * 2.4 ? 0 : v; if (v !== value) moved(v) }     // imán en el cero
    Rectangle {
        id: track
        anchors.fill: parent; radius: 8; color: Qt.rgba(1, 1, 1, m.containsMouse || m.pressed ? 0.12 : 0.08); clip: true
        Behavior on color { ColorAnimation { duration: Theme.cFast } }
        Rectangle { x: Math.min(s.zero, s.at) * parent.width; width: Math.abs(s.at - s.zero) * parent.width; height: parent.height; color: Qt.rgba(1, 1, 1, 0.13); radius: s.zero === 0 ? 8 : 0 }
        Rectangle { visible: s.zero > 0; x: Math.round(s.zero * parent.width); width: 1; y: 6; height: parent.height - 12; color: Qt.rgba(1, 1, 1, 0.22) }
        Rectangle { x: Math.max(1, Math.min(parent.width - 3, s.at * parent.width - 1)); width: 2; height: parent.height; radius: 1; color: s.value !== 0 ? Theme.accent : Qt.rgba(1, 1, 1, 0.55); Behavior on color { ColorAnimation { duration: Theme.cPress } } }
        Text { x: 10; anchors.verticalCenter: parent.verticalCenter; text: s.label; color: "white"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium }
        Text { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: s.shown; color: Qt.rgba(1, 1, 1, s.value !== 0 ? 0.95 : 0.5); Behavior on color { ColorAnimation { duration: Theme.cPress } }
               font.family: Theme.fontFamily; font.pixelSize: 12 }
    }
    KeyFocus { name: s.label; onPress: {}
               Keys.onLeftPressed: { s.put(s.value - (s.to - s.from) / 100); s.released() }
               Keys.onRightPressed: { s.put(s.value + (s.to - s.from) / 100); s.released() } }
    MouseArea {
        id: m
        anchors.fill: parent; hoverEnabled: true; preventStealing: true; cursorShape: Qt.SizeHorCursor
        property real x0: 0; property real v0: 0; property bool moving: false
        onPressed: (e) => { x0 = e.x; v0 = s.value; moving = false }
        onPositionChanged: (e) => { if (!pressed) return; if (!moving && Math.abs(e.x - x0) < 2) return; moving = true; s.put(v0 + (e.x - x0) / width * (s.to - s.from)) }
        onCanceled: moving = false
        onReleased: (e) => { const drag = moving; moving = false; if (!drag) s.put(s.from + e.x / width * (s.to - s.from)); s.released() }
        onDoubleClicked: { s.moved(0); s.released() }
        onWheel: (w) => { w.accepted = false }
    }
}
