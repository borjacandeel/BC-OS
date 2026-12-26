import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Usuarios
Column {
    spacing: 10
    Repeater {
        model: Users.users
        Rectangle {
            width: parent.width; height: 56; radius: 12; color: Theme.cardBg
            id: uRow
            readonly property bool mine: modelData.name === Sessions.currentUserName()
            Avatar { id: uAv; x: 12; anchors.verticalCenter: parent.verticalCenter; width: 36; user: modelData.name; display: modelData.display }
            Row {
                visible: uRow.mine; spacing: 8
                anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                SettingsApp.SmallBtn { visible: uAv.photo !== ""; text: qsTr("Quitar foto"); onClicked: Settings.setUserPhoto("") }
                SettingsApp.SmallBtn { text: qsTr("Cambiar foto…"); onClicked: Settings.chooseUserPhoto(qsTr("Elige tu foto")) }
            }
            SettingsApp.Label { x: 60; y: 9; text: modelData.display }
            SettingsApp.Hint { x: 60; y: 31; text: (modelData.admin ? qsTr("Administrador") : qsTr("Estándar")) + (modelData.name !== modelData.display ? " · " + modelData.name : "") }
        }
    }
    // Pista de la contraseña del usuario actual (se ve en el login con el botón «?»)
    Rectangle {
        width: parent.width; height: 56; radius: 12; color: Theme.cardBg
        SettingsApp.Label { x: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Pista de la contraseña") }
        Rectangle {
            anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
            width: Math.min(260, parent.width * 0.5); height: 28; radius: 8; color: Theme.tone(Qt.rgba(1, 1, 1, 0.08), "white")
            border.width: 1; border.color: hintIn.activeFocus ? Theme.accent : Theme.separator; Behavior on border.color { ColorAnimation { duration: Theme.cFast } }
            TextInput {
                cursorDelegate: TextCursor {}
                id: hintIn; anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; verticalAlignment: TextInput.AlignVCenter
                color: Theme.label; font.family: Theme.fontFamily; font.pixelSize: 13; clip: true; maximumLength: 120
                selectByMouse: true; selectionColor: Theme.textSelection; selectedTextColor: color
                Component.onCompleted: text = Settings.passwordHint("")
                onEditingFinished: Settings.setPasswordHint(text)
                Text { visible: !hintIn.text && !hintIn.activeFocus; anchors.verticalCenter: parent.verticalCenter
                       text: qsTr("Sin pista"); color: Theme.labelSecondary; font: hintIn.font }
            }
        }
    }
}
