import QtQuick
import BCShell

// Botones que la app pone en su aviso («Responder», «Posponer»…): salen al pasar por encima, con la tarjeta que crece
Row {
    id: nb
    property real u: 1
    property var buttons: []
    property bool open: false
    signal picked(string key)
    function px(v) { return Math.round(v * u) }
    // Lo que ocupan: la tarjeta suma «room» a su alto
    property real t: open && buttons.length > 0 ? 1 : 0
    Behavior on t { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
    readonly property real room: Math.round(px(34) * t)
    spacing: px(8); height: px(24); opacity: Math.max(0, 1.6 * t - 0.6); visible: opacity > 0
    Repeater {
        model: nb.buttons
        Rectangle {
            id: b
            required property var modelData
            width: Math.floor((nb.width - nb.spacing * (nb.buttons.length - 1)) / nb.buttons.length); height: nb.height; radius: height / 2
            color: Theme.chip(bm.containsMouse); border.width: 1; border.color: Theme.toolRim
            Behavior on color { ColorAnimation { duration: Theme.cHover } }
            scale: bm.pressed ? 0.97 : 1; Behavior on scale { NumberAnimation { duration: Theme.d(Theme.durHover) } }
            Text { anchors.centerIn: parent; width: Math.min(implicitWidth, parent.width - nb.px(16)); text: b.modelData.label; textFormat: Text.PlainText; elide: Text.ElideRight
                   color: Theme.label; font.family: Theme.font; font.pixelSize: nb.px(12); font.weight: Font.Medium }
            MouseArea { id: bm; anchors.fill: parent; hoverEnabled: true; onClicked: nb.picked(b.modelData.key) }
            KeyFocus { name: b.modelData.label; onPress: nb.picked(b.modelData.key) }
        }
    }
}
