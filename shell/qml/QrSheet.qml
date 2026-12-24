import QtQuick
import BCShell

// Un código QR para pasar algo a otro aparato (una red Wi-Fi, un código de verificación)
SheetCard {
    id: s
    property string code: ""
    property string title: ""
    property string note: ""
    sheetWidth: 320
    function show(c, t, n) { code = c; title = t; note = n; open = true; forceActiveFocus() }
    Column {
        width: s.inner; spacing: 12
        Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: s.title; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 17; font.letterSpacing: Theme.track(17); font.weight: Font.Bold }
        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: 232; height: 232; radius: 16; color: "white"; border.width: 0.5; border.color: Qt.rgba(0, 0, 0, 0.12); QrCode { anchors.centerIn: parent; width: 200; height: 200; text: s.code } }
        Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; lineHeight: 1.1; text: s.note; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
        PushBtn { anchors.horizontalCenter: parent.horizontalCenter; primary: true; text: qsTr("Aceptar"); onClicked: s.open = false }
    }
}
