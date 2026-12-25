import QtQuick
import BCShell

// «Ir a la carpeta» (⇧⌘G): se escribe la ruta (vale ~) y salen las carpetas que encajan; Tab completa, ↑ ↓ eligen.
FileSheet {
    id: s
    property var found: []
    property int at: -1
    property bool wrong: false
    title: qsTr("Ir a la carpeta")
    okText: qsTr("Ir")
    sheetW: 480
    okEnabled: at >= 0 || f.text.trim() !== ""
    function begin() { f.text = ""; found = []; at = -1; wrong = false; open = true; f.input.forceActiveFocus() }
    function scan() { wrong = false; at = -1; found = f.text.trim() === "" ? [] : Files.complete(f.text) }
    function take(p) { f.text = p + "/"; f.input.cursorPosition = f.text.length; scan() }
    onAccepted: { if (!okEnabled) return; if (Files.goTo(at >= 0 ? found[at] : f.text)) rejected(); else wrong = true }
    SheetField {
        id: f
        hint: qsTr("Ruta, por ejemplo ~/Documentos")
        onEdited: s.scan(); onAccepted: s.accepted(); onRejected: s.rejected()
        Keys.onPressed: (e) => {
            if (e.key === Qt.Key_Tab && s.found.length) { s.take(s.found[Math.max(0, s.at)]); e.accepted = true }
            else if (e.key === Qt.Key_Down) { s.at = Math.min(s.found.length - 1, s.at + 1); e.accepted = true }
            else if (e.key === Qt.Key_Up) { s.at = Math.max(-1, s.at - 1); e.accepted = true }
        }
    }
    Text { visible: s.wrong; text: qsTr("No se encuentra la carpeta"); color: Theme.red; font.family: Theme.fontFamily; font.pixelSize: 12 }
    Column {
        width: parent.width; visible: s.found.length > 0
        Repeater {
            model: s.found
            Rectangle {
                id: fr
                required property string modelData
                required property int index
                readonly property bool on: s.at === index
                width: parent.width; height: 26; radius: 6; color: on ? Theme.accent : Theme.off(Theme.accent); Behavior on color { ColorAnimation { duration: Theme.tPress } }
                Icon { x: 8; anchors.verticalCenter: parent.verticalCenter; name: Icons.document; size: 15; color: fr.on ? "white" : Theme.accentText; Behavior on color { ColorAnimation { duration: Theme.tPress } } }
                Text { x: 31; width: parent.width - 39; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideMiddle; text: fr.modelData; textFormat: Text.PlainText; color: fr.on ? "white" : Theme.textPrimary; Behavior on color { ColorAnimation { duration: Theme.tPress } } font.family: Theme.fontFamily; font.pixelSize: 13 }
                MouseArea { anchors.fill: parent; hoverEnabled: true; onEntered: s.at = fr.index; onClicked: { s.at = fr.index; s.accepted() } }
            }
        }
    }
}
