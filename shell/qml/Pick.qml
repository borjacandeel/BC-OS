import QtQuick
import BCShell

// Botón desplegable de macOS para ventanas y popovers: enseña lo elegido y abre el menú con las opciones.
//   Pick { options: [{ k, t, dot, sep }]; current: k; onPicked: (k) => … }
Rectangle {
    id: pk
    property var options: []
    property string current: ""
    property string text: { for (const o of options) if (o.k === current) return o.t; return "" }
    property color dot: { for (const o of options) if (o.k === current && o.dot) return o.dot; return "transparent" }
    property bool plain: false          // sin fondo hasta pasar por encima
    property bool small: false          // solo el color y la flecha
    property real maxWidth: 200
    signal picked(string k)
    function drop() { menu.active = true; menu.item.drop(pk, options.map(o => o.sep ? { sep: true } : { label: o.t, dot: o.dot, checked: o.k === current, cmd: "=" + o.k, disabled: !!o.disabled }), (c) => pk.picked(c.slice(1))) }
    readonly property bool dotted: dot.a > 0
    width: Math.min(maxWidth, (small ? 0 : lb.implicitWidth) + (dotted ? 17 : 0) + 34); height: 24; radius: 7
    readonly property color face: Theme.lightUi ? Qt.rgba(0, 0, 0, 0.055) : Qt.rgba(1, 1, 1, 0.10)
    color: !enabled ? Theme.clear : ma.pressed || menu.up ? Theme.fillPressed : ma.containsMouse ? Theme.fillHover : plain ? Theme.clear : face
    Behavior on color { ColorAnimation { duration: Theme.tPress } }
    Rectangle { visible: pk.dotted; x: 9; anchors.verticalCenter: parent.verticalCenter; width: 11; height: 11; radius: 5.5; color: pk.dot }
    Text { id: lb; visible: !pk.small; x: pk.dotted ? 26 : 9; width: Math.min(implicitWidth, pk.width - x - 21); anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: pk.text; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
    Icon { visible: pk.enabled; anchors.right: parent.right; anchors.rightMargin: 5; anchors.verticalCenter: parent.verticalCenter; name: "pan-up-down-symbolic"; size: 13; color: Theme.textSecondary }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; enabled: pk.enabled; onPressed: pk.drop() }
    KeyFocus { name: pk.text; onPress: pk.drop() }
    Loader { id: menu; active: false; readonly property bool up: item ? item.up : false; sourceComponent: PopMenu { z: 1200 } }
}
