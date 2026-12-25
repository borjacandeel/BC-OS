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
    readonly property bool odd: dark !== Theme.dark
    property real oddK: odd ? 1 : 0; Behavior on oddK { enabled: b.ready && Theme.colorFade; NumberAnimation { duration: Theme.tBase; easing.type: Easing.InOutQuad } }
    property color ink: Theme.blend(Theme.textPrimary, Qt.rgba(1, 1, 1, 1), oddK)      // cambia con el tema, no antes
    property bool shown: true          // sale y entra con un fundido (visible lo haría de golpe)
    property bool ready: false
    Component.onCompleted: ready = true
    signal clicked()
    width: text !== "" ? lbl.implicitWidth + 28 : height; height: Theme.toolH; radius: height / 2
    color: odd ? Qt.rgba(1, 1, 1, ma.pressed ? 0.24 : ma.containsMouse || on ? 0.16 : 0.08) : ma.pressed ? Theme.fillPressed : ma.containsMouse || on ? Theme.fillHover : Theme.toolFill
    border.width: 1; border.color: Theme.blend(Theme.toolRim, Qt.rgba(1, 1, 1, 0.10), oddK)
    opacity: !shown ? 0 : enabled ? 1 : 0.4; visible: opacity > 0
    Behavior on width { enabled: b.ready && b.text !== ""; NumberAnimation { duration: Theme.tBase; easing.type: Easing.OutCubic } }
    Behavior on color { ColorAnimation { duration: Theme.cFast } }
    Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
    IconFade { visible: b.icon !== ""; anchors.centerIn: parent; name: b.icon; size: b.iconSize; color: b.ink }
    TextFade { id: lbl; visible: b.text !== ""; anchors.centerIn: parent; text: b.text; color: b.ink; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; enabled: b.shown; onClicked: b.clicked() }
    KeyFocus { name: b.text; icon: b.icon; onPress: b.clicked() }
}
