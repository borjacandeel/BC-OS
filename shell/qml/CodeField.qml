import QtQuick
import BCShell

// Código de cuatro cifras de Tiempo de uso: cuatro huecos que se llenan al escribir. Al completarlo, filled(código); si no vale, fail().
Item {
    id: c
    property alias text: ti.text
    property color ink: Theme.textPrimary
    property bool busy: false          // sin escribir (espera tras varios fallos)
    signal filled(string code)
    signal rejected()
    function focusIt() { ti.forceActiveFocus() }
    function fail() { shake.restart(); wipe.restart() }
    function clear() { ti.text = "" }
    width: 4 * 40 + 3 * 10; height: 46; opacity: busy ? 0.45 : 1
    Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
    Timer { id: wipe; interval: 260; onTriggered: ti.text = "" }
    TextInput { id: ti; opacity: 0; width: 1; height: 1; enabled: !c.busy && !wipe.running; maximumLength: 4; inputMethodHints: Qt.ImhDigitsOnly; validator: RegularExpressionValidator { regularExpression: /[0-9]{0,4}/ }
                Accessible.name: qsTr("Código"); Accessible.passwordEdit: true
                onTextChanged: if (text.length === 4) done.restart(); Keys.onEscapePressed: c.rejected() }
    Timer { id: done; interval: 90; onTriggered: if (ti.text.length === 4) c.filled(ti.text) }        // que se vea llegar la última cifra
    Row {
        id: r; spacing: 10; property real dx: 0; transform: Translate { x: r.dx }
        Repeater {
            model: 4
            Rectangle {
                id: b
                required property int index
                readonly property bool has: ti.text.length > index
                readonly property bool cur: ti.activeFocus && ti.text.length === index
                width: 40; height: 46; radius: 10; color: Qt.rgba(c.ink.r, c.ink.g, c.ink.b, 0.07); border.width: cur ? 2 : 1; border.color: cur ? Theme.accent : Qt.rgba(c.ink.r, c.ink.g, c.ink.b, 0.14)
                Behavior on border.color { ColorAnimation { duration: Theme.cFast } }
                Rectangle { anchors.centerIn: parent; width: 12; height: 12; radius: 6; color: c.ink; scale: b.has ? 1 : 0; visible: scale > 0; Behavior on scale { NumberAnimation { duration: Theme.tBase; easing: Theme.springSnappy } } }
            }
        }
    }
    MouseArea { anchors.fill: parent; onClicked: c.focusIt() }
    SequentialAnimation { id: shake
        NumberAnimation { target: r; property: "dx"; to: -12; duration: Theme.tPress; easing.type: Easing.OutQuad }
        NumberAnimation { target: r; property: "dx"; to: 10; duration: Theme.tPress; easing.type: Easing.InOutQuad }
        NumberAnimation { target: r; property: "dx"; to: -6; duration: Theme.tPress; easing.type: Easing.InOutQuad }
        NumberAnimation { target: r; property: "dx"; to: 0; duration: Theme.tPress; easing.type: Easing.InOutQuad } }
}
