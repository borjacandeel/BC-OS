import QtQuick
import BCShell

// Contraseña de un disco cifrado, como la del Finder: se puede recordar en el llavero para que la próxima vez se abra solo.
FileSheet {
    id: s
    property string disk: ""             // unidad que espera la contraseña
    property bool wrong: false
    property bool barred: false          // ha faltado el permiso, no la contraseña del disco
    property bool busy: false
    function ask(id, name, bad) {
        if (bad && open && id === disk) { busy = false; barred = false; wrong = true; shake.restart(); f.input.selectAll(); f.input.forceActiveFocus(); return }
        disk = id; title = qsTr("«%1» está cifrado").arg(name); f.text = ""; wrong = false; busy = false; open = true; f.input.forceActiveFocus()
    }
    function denied(id) { if (id !== disk || !open) return; busy = false; barred = true; wrong = true; f.input.forceActiveFocus() }
    function done(id) { if (id === disk && open) { f.text = ""; rejected() } }
    okText: qsTr("Abrir"); okEnabled: f.text !== "" && !busy
    onAccepted: { if (!okEnabled) return; busy = true; wrong = false; Volumes.unlock(disk, f.text, keep.on) }
    Text { width: parent.width; wrapMode: Text.Wrap; text: qsTr("Escribe la contraseña del disco para ver lo que lleva dentro."); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
    SheetField {
        id: f
        hint: qsTr("Contraseña"); caps: true; input.echoMode: TextInput.Password; input.passwordCharacter: "•"; input.readOnly: s.busy
        onEdited: s.wrong = false; onAccepted: s.accepted(); onRejected: s.rejected()
        transform: Translate { id: mv }
        SequentialAnimation { id: shake
            NumberAnimation { target: mv; property: "x"; to: -10; duration: Theme.tPress; easing.type: Easing.OutQuad }
            NumberAnimation { target: mv; property: "x"; to: 8; duration: Theme.tPress; easing.type: Easing.InOutQuad }
            NumberAnimation { target: mv; property: "x"; to: -5; duration: Theme.tPress; easing.type: Easing.InOutQuad }
            NumberAnimation { target: mv; property: "x"; to: 0; duration: Theme.tPress; easing.type: Easing.InOutQuad } }
    }
    // Lo que pasa, siempre en la misma línea: la hoja no cambia de alto
    Item { width: parent.width; height: 24
        Text { anchors.verticalCenter: parent.verticalCenter; opacity: s.wrong ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
               text: s.barred ? qsTr("Sin permiso para abrirlo.") : qsTr("No es esa. Prueba otra vez."); color: Theme.red; font.family: Theme.fontFamily; font.pixelSize: 12 }
        Row { anchors.verticalCenter: parent.verticalCenter; spacing: 7; opacity: s.busy ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
              Spinner { size: 14; anchors.verticalCenter: parent.verticalCenter }
              Text { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Abriendo…"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 } }
        Row { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 8
              Text { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Recordar en el llavero"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12 }
              Switch { id: keep; anchors.verticalCenter: parent.verticalCenter; scale: 0.86; transformOrigin: Item.Right; on: true; onToggled: (v) => on = v; Accessible.name: qsTr("Recordar en el llavero") } }
    }
}
