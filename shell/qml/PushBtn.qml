import QtQuick
import BCShell

// Botón de las hojas y avisos, el mismo en todas las apps: cápsula de 28 pt que cambia de tono sin saltos.
Rectangle {
    id: b
    property string text
    property bool primary: false
    property bool danger: false
    readonly property alias pressed: bm.pressed
    readonly property bool lit: primary && enabled
    signal clicked()
    width: Math.max(92, bt.implicitWidth + 30); height: 28; radius: height / 2
    color: lit ? (bm.pressed ? Theme.accentSelected : Theme.accent) : bm.pressed ? Theme.fillPressed : bm.containsMouse ? Theme.fillHover : Theme.toolFill
    opacity: enabled ? 1 : 0.45
    Behavior on color { ColorAnimation { duration: Theme.tPress } }
    Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
    Text { id: bt; anchors.centerIn: parent; text: b.text; color: b.lit ? "white" : b.danger ? Theme.red : Theme.textPrimary; Behavior on color { ColorAnimation { duration: Theme.tPress } }
           font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: b.primary ? Font.DemiBold : Font.Normal }
    MouseArea { id: bm; anchors.fill: parent; enabled: b.enabled; hoverEnabled: true; onClicked: b.clicked() }
    KeyFocus { name: b.text; onPress: b.clicked() }
}
