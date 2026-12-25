import QtQuick
import BCShell

// Hoja que pide un nombre (de un buzón, de una lista de contactos, de una etiqueta): ask(qué es, el de ahora, función)
SheetCard {
    id: s
    property string what
    property var cb: null
    function ask(t, was, f) { what = t; cb = f; f1.text = was; open = true; focusT.restart() }
    sheetWidth: 340
    Timer { id: focusT; interval: 60; onTriggered: { f1.input.forceActiveFocus(); f1.input.selectAll() } }
    Column {
        width: s.inner; spacing: 14
        Text { text: s.what; width: parent.width; elide: Text.ElideRight; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold }
        SheetField { id: f1; width: parent.width; hint: qsTr("Nombre"); onAccepted: ok.clicked(); onRejected: s.open = false }
        Row { anchors.right: parent.right; spacing: 8; PushBtn { text: qsTr("Cancelar"); onClicked: s.open = false } PushBtn { id: ok; primary: true; enabled: f1.text.trim() !== ""; text: qsTr("Aceptar"); onClicked: { if (!enabled) return; s.open = false; s.cb(f1.text.trim()) } } }
    }
}
