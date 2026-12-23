import QtQuick
import BCShell

// Botón de la barra de herramientas de macOS 27: redondo (o cápsula si lleva texto), de vidrio, con respuesta al pasar y al pulsar.
Rectangle {
    id: b
    property string icon: ""
    property string text: ""
    property int iconSize: 16
    property bool on: false            // desplegado / activado
    property color ink: Theme.textPrimary
    signal clicked()
    width: text !== "" ? lbl.implicitWidth + 28 : height; height: Theme.toolH; radius: height / 2
    color: ma.pressed ? Theme.fillPressed : ma.containsMouse || on ? Theme.fillHover : Theme.toolFill
    border.width: 1; border.color: Theme.toolRim
    opacity: enabled ? 1 : 0.4
    Behavior on color { ColorAnimation { duration: Theme.tFast } }
    Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
    Icon { visible: b.icon !== ""; anchors.centerIn: parent; name: b.icon; size: b.iconSize; color: b.ink }
    Text { id: lbl; visible: b.text !== ""; anchors.centerIn: parent; text: b.text; color: b.ink; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: b.clicked() }
    KeyFocus { name: b.text; icon: b.icon; onPress: b.clicked() }
}
