import QtQuick
import BCShell

// «Mostrar en grande» de macOS: cada carácter en su casilla, con su número, para leerlo de lejos o teclearlo en otro aparato
Item {
    id: b
    property bool open: false
    property string text: ""
    function show(t) { text = t; open = true; forceActiveFocus() }
    z: 960; visible: opacity > 0; opacity: open ? 1 : 0; enabled: open
    Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
    Keys.onPressed: (e) => { open = false; e.accepted = true }
    Rectangle { anchors.fill: parent; radius: Theme.windowRadius; color: Qt.rgba(0, 0, 0, 0.9) }
    MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: b.open = false; onWheel: (w) => w.accepted = true }
    readonly property int cell: text.length <= 12 ? 62 : text.length <= 24 ? 50 : 40
    Flow {
        anchors.centerIn: parent; spacing: 5; width: Math.min(b.width - 60, per * (b.cell + 5) - 5); scale: b.open ? 1 : 0.94; Behavior on scale { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
        readonly property int per: Math.max(1, Math.min(b.text.length, Math.floor((b.width - 55) / (b.cell + 5)), b.text.length === 20 || b.text.length > 24 ? 10 : 99))
        Repeater {
            model: b.text.length
            Rectangle {
                required property int index
                readonly property string c: b.text[index]
                width: b.cell; height: b.cell * 1.3; radius: 9; color: index % 2 ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.17)
                Text { anchors.horizontalCenter: parent.horizontalCenter; y: b.cell * 0.12; text: parent.c === " " ? "␣" : parent.c; color: /[0-9]/.test(parent.c) ? "#64D2FF" : /[A-Za-zÀ-ÿ]/.test(parent.c) ? "white" : "#FFB340"; font.family: Theme.fontMono; font.pixelSize: b.cell * 0.62; font.weight: Font.Medium }
                Text { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 4; text: parent.index + 1; color: Qt.rgba(1, 1, 1, 0.5); font.family: Theme.fontFamily; font.pixelSize: 10 }
            }
        }
    }
}
