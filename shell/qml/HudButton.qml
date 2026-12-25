import QtQuick
import BCShell

// Botón de las barras flotantes oscuras (Vista previa): icono y/o texto sobre vidrio negro
Rectangle {
    id: b
    property string icon: ""
    property string text: ""
    property bool primary: false
    property bool on: false
    signal clicked()
    implicitWidth: r.width + (text !== "" ? 24 : 14); implicitHeight: 28; radius: 14
    opacity: enabled ? 1 : 0.4; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
    color: primary ? (m.pressed ? Qt.darker(Theme.accent, 1.15) : Theme.accent) : on ? Qt.rgba(1, 1, 1, 0.24) : m.pressed ? Qt.rgba(1, 1, 1, 0.22) : m.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Theme.clear
    Behavior on color { ColorAnimation { duration: Theme.dur(Theme.durHover) } }
    Row {
        id: r; anchors.centerIn: parent; spacing: 6
        Icon { visible: b.icon !== ""; anchors.verticalCenter: parent.verticalCenter; name: b.icon; size: 15; color: "white" }
        Text { visible: b.text !== ""; anchors.verticalCenter: parent.verticalCenter; text: b.text; color: "white"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium }
    }
    MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; onClicked: b.clicked() }
    KeyFocus { name: b.text; icon: b.icon; onPress: b.clicked() }
}
