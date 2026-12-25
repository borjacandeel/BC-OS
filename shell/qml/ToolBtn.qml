import QtQuick
import BCShell

// Botón de la barra de herramientas de macOS 27: redondo (o cápsula si lleva texto), de vidrio, con respuesta al pasar y al pulsar.
Rectangle {
    id: b
    property string icon: ""
    property string text: ""
    property int iconSize: 16
    property bool on: false            // desplegado / activado
    property bool dark: Theme.dark     // sobre un fondo oscuro aunque el aspecto sea claro
    property color ink: dark ? "white" : Theme.textPrimary
    readonly property bool odd: dark !== Theme.dark
    signal clicked()
    width: text !== "" ? lbl.implicitWidth + 28 : height; height: Theme.toolH; radius: height / 2
    color: odd ? Qt.rgba(1, 1, 1, ma.pressed ? 0.24 : ma.containsMouse || on ? 0.16 : 0.08) : ma.pressed ? Theme.fillPressed : ma.containsMouse || on ? Theme.fillHover : Theme.toolFill
    border.width: 1; border.color: odd ? Qt.rgba(1, 1, 1, 0.10) : Theme.toolRim
    opacity: enabled ? 1 : 0.4
    Behavior on color { ColorAnimation { duration: Theme.tFast } }
    Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
    Icon { id: ico; visible: b.icon !== ""; anchors.centerIn: parent; name: b.icon; size: b.iconSize; color: b.ink
           // Cambia de dibujo (reproducir ↔ pausa): el nuevo entra con un fundido
           property bool ready: false
           Component.onCompleted: ready = true
           onNameChanged: if (ready) come.restart()
           NumberAnimation on opacity { id: come; running: false; from: 0.15; to: 1; duration: Theme.tFast; easing.type: Easing.OutQuad } }
    Text { id: lbl; visible: b.text !== ""; anchors.centerIn: parent; text: b.text; color: b.ink; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: b.clicked() }
    KeyFocus { name: b.text; icon: b.icon; onPress: b.clicked() }
}
