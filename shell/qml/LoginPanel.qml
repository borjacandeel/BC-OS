import QtQuick
import BCShell

// Avatar, nombre y campo de contraseña estilo macOS. Compartido por el login y el bloqueo.
Item {
    id: root
    property string userName
    property string displayName
    property bool busy: false
    property string message: ""
    property string placeholder: qsTr("Introduce la contraseña")
    // Pista de la contraseña (Ajustes ▸ Usuarios): botón «?» junto al campo, como macOS
    readonly property string passwordHint: Settings.passwordHint(userName)
    property bool showHint: false
    onUserNameChanged: showHint = false
    signal submitted(string password)
    width: 320
    height: avatar.height + 18 + nameText.height + 18 + field.height + 36 + hint.height

    function focusField() { pw.forceActiveFocus() }
    function fail(text) {
        message = text
        pw.text = ""
        busy = false
        shake.restart()
        pw.forceActiveFocus()
    }
    function clear() { pw.text = ""; message = "" }

    Column {
        id: col
        width: parent.width
        spacing: Theme.gg ? 10 : 18
        property real shiftX: 0
        transform: Translate { x: col.shiftX }

        RoundGrad {
            id: avatar
            width: Theme.gg ? 84 : 108; height: width; radius: width / 2
            anchors.horizontalCenter: parent.horizontalCenter
            from: "#6E86B8"; to: "#2C3E66"
            Rectangle { anchors.fill: parent; radius: width / 2; color: "transparent"; border.width: Theme.gg ? 3 : 2; border.color: Qt.rgba(1, 1, 1, Theme.gg ? 0.28 : 0.35) }
            Text {
                anchors.centerIn: parent
                text: root.displayName.length > 0 ? root.displayName.charAt(0).toUpperCase() : "?"
                color: Theme.white
                font.family: Theme.fontFamily
                font.pixelSize: Theme.gg ? 36 : 46
                font.weight: Font.DemiBold
            }
        }

        Text {
            id: nameText
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.displayName
            color: Theme.white
            font.family: Theme.fontFamily
            font.pixelSize: Theme.gg ? 15 : 22
            font.weight: Font.DemiBold
        }

        Rectangle {
            id: field
            // «?» a la derecha del campo (fuera de él), como en macOS
            Rectangle {
                visible: root.passwordHint !== ""
                anchors.left: parent.right; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
                width: 22; height: 22; radius: 11
                color: Qt.rgba(1, 1, 1, qa.containsMouse || root.showHint ? 0.32 : 0.18)
                Text { anchors.centerIn: parent; text: "?"; color: Theme.white; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold }
                MouseArea { id: qa; anchors.fill: parent; hoverEnabled: true; onClicked: { root.showHint = !root.showHint; pw.forceActiveFocus() } }
            }
            width: Theme.gg ? 240 : 280; height: Theme.gg ? 36 : 42; radius: height / 2
            anchors.horizontalCenter: parent.horizontalCenter
            // Base oscura bajo el cristal: el texto se lee aunque el fondo tenga dibujo justo detrás
            Rectangle { anchors.fill: parent; radius: parent.radius; color: Qt.rgba(0.10, 0.13, 0.20, 0.62) }
            color: Qt.rgba(1, 1, 1, pw.activeFocus ? 0.20 : 0.14)
            border.width: 1
            border.color: root.message !== "" ? "#FF6B63" : (pw.activeFocus ? Qt.rgba(1, 1, 1, 0.45) : Qt.rgba(1, 1, 1, 0.2))
            Behavior on color { ColorAnimation { duration: Theme.dur(160) } }
            Behavior on border.color { ColorAnimation { duration: Theme.dur(200) } }

            TextInput {
                cursorDelegate: TextCursor {}
                id: pw
                anchors.left: parent.left
                anchors.right: go.left
                anchors.leftMargin: 18
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                echoMode: TextInput.Password
                passwordCharacter: "•"
                color: Theme.white
                selectionColor: Theme.accent
                font.family: Theme.fontFamily
                font.pixelSize: Theme.gg ? 14 : 17
                clip: true
                enabled: !root.busy
                focus: true
                onTextChanged: if (text.length > 0) root.message = ""
                onAccepted: if (text.length > 0) { root.busy = true; root.submitted(text) }
                Text {
                    visible: pw.text.length === 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.placeholder
                    color: Qt.rgba(1, 1, 1, 0.55)
                    font: pw.font
                }
            }

            Rectangle {
                id: go
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                width: 30; height: 30; radius: 15
                color: pw.text.length > 0 ? Qt.rgba(1, 1, 1, 0.9) : Qt.rgba(1, 1, 1, 0.18)
                scale: goMa.pressed ? 0.9 : 1
                Behavior on scale { NumberAnimation { duration: Theme.dur(90) } }
                Behavior on color { ColorAnimation { duration: Theme.dur(140) } }
                Icon {
                    id: goIcon
                    anchors.centerIn: parent
                    visible: !root.busy
                    name: Icons.next
                    size: 18
                    color: pw.text.length > 0 ? Theme.midnight : Qt.rgba(1, 1, 1, 0.7)
                }
                Spinner { anchors.centerIn: parent; visible: root.busy; size: 18; color: pw.text.length > 0 ? Theme.midnight : Qt.rgba(1, 1, 1, 0.8) }
                MouseArea {
                    id: goMa
                    anchors.fill: parent
                    onClicked: pw.accepted()
                }
            }
        }

        Text {
            id: hint
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            height: 20
            text: root.message !== "" ? root.message : (root.showHint ? qsTr("Pista: %1").arg(root.passwordHint) : "")
            color: root.message !== "" ? "#FF8D86" : Qt.rgba(1, 1, 1, 0.8)
            font.family: Theme.fontFamily
            font.pixelSize: 14
            opacity: root.message !== "" || root.showHint ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.dur(140) } }
        }
    }

    // Sacudida de contraseña incorrecta como la de macOS: tres vaivenes amortiguados
    SequentialAnimation {
        id: shake
        NumberAnimation { target: col; property: "shiftX"; to: -16; duration: Theme.dur(55); easing: Theme.springSmooth }
        NumberAnimation { target: col; property: "shiftX"; to: 14; duration: Theme.dur(90); easing.type: Easing.InOutQuad }
        NumberAnimation { target: col; property: "shiftX"; to: -10; duration: Theme.dur(85); easing.type: Easing.InOutQuad }
        NumberAnimation { target: col; property: "shiftX"; to: 6; duration: Theme.dur(75); easing.type: Easing.InOutQuad }
        NumberAnimation { target: col; property: "shiftX"; to: -3; duration: Theme.dur(65); easing.type: Easing.InOutQuad }
        NumberAnimation { target: col; property: "shiftX"; to: 0; duration: Theme.dur(60); easing: Theme.springSmooth }
    }
}
