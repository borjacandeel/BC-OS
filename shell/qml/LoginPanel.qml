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
    onUserNameChanged: { showHint = false; turn() }
    onDisplayNameChanged: turn()
    property string said: ""                 // el último aviso: se apaga con su texto
    // Otro usuario: su foto y su nombre se funden con los de antes
    property string drawnUser
    property string drawnName
    property bool live: false
    function turn() { if (live && visible && opacity > 0.5) whoSw.run(0); else { drawnUser = userName; drawnName = displayName } }
    Component.onCompleted: { turn(); live = true }
    Swap { id: whoSw; target: who; onSwap: { root.drawnUser = root.userName; root.drawnName = root.displayName } }
    signal submitted(string password)
    width: 320
    height: avatar.height + 18 + nameText.height + 18 + field.height + 36 + hint.height

    function focusField() { pw.forceActiveFocus() }
    function fail(text) {
        said = message = text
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

        Column { id: who; width: parent.width; spacing: parent.spacing
        Avatar {
            id: avatar
            width: Theme.gg ? 84 : 108
            anchors.horizontalCenter: parent.horizontalCenter
            user: root.drawnUser; display: root.drawnName
            from: "#6E86B8"; to: "#2C3E66"; ink: Theme.white
            rim: Theme.gg ? 3 : 2; rimColor: Qt.rgba(1, 1, 1, Theme.gg ? 0.28 : 0.35)
        }

        Text {
            id: nameText
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.drawnName
            color: Theme.white
            font.family: Theme.fontFamily
            font.pixelSize: Theme.gg ? 15 : 22
            font.weight: Font.DemiBold
        }
        }

        Rectangle {
            id: field
            // «?» a la derecha del campo (fuera de él), como en macOS
            Rectangle {
                visible: root.passwordHint !== ""
                anchors.left: parent.right; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
                width: 22; height: 22; radius: 11
                color: Qt.rgba(1, 1, 1, qa.pressed ? 0.42 : qa.containsMouse || root.showHint ? 0.32 : 0.18)
                Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } }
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
            Behavior on color { ColorAnimation { duration: Theme.tFast } }
            Behavior on border.color { ColorAnimation { duration: Theme.tBase } }

            TextInput {
                cursorDelegate: TextCursor {}
                id: pw
                anchors.left: parent.left
                anchors.right: capsM.left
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
                    visible: pw.text.length === 0; x: 3   // sin que el cursor tape la primera letra
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.placeholder
                    color: Qt.rgba(1, 1, 1, 0.55)
                    font: pw.font
                }
            }

            CapsMark { id: capsM; input: pw; color: Qt.rgba(1, 1, 1, 0.85); anchors.right: go.left; anchors.rightMargin: on ? 4 : 0; anchors.verticalCenter: parent.verticalCenter }
            Rectangle {
                id: go
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                width: 30; height: 30; radius: 15
                color: pw.text.length > 0 ? Qt.rgba(1, 1, 1, 0.9) : goMa.containsMouse ? Qt.rgba(1, 1, 1, 0.28) : Qt.rgba(1, 1, 1, 0.18)
                scale: goMa.pressed ? 0.9 : 1
                Behavior on scale { NumberAnimation { duration: Theme.tPress; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: Theme.tFast } }
                // La flecha en claro y en oscuro, una encima de la otra: se funden a la vez que el botón
                Item {
                    anchors.fill: parent; opacity: root.busy ? 0 : 1; visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                    Icon { id: icoA; anchors.centerIn: parent; name: Icons.next; size: 18; color: Theme.midnight; opacity: pw.text.length > 0 ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                    Icon { anchors.centerIn: parent; name: Icons.next; size: 18; color: Qt.rgba(1, 1, 1, 0.7); opacity: 1 - icoA.opacity; visible: opacity > 0 }
                }
                Spinner { anchors.centerIn: parent; opacity: root.busy ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                          size: 18; color: pw.text.length > 0 ? Theme.midnight : Qt.rgba(1, 1, 1, 0.8); Behavior on color { ColorAnimation { duration: Theme.tPress } } }
                MouseArea {
                    id: goMa
                    anchors.fill: parent; hoverEnabled: true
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
            // Al quitarse se apaga con lo que decía
            property bool err: false
            readonly property string tip: qsTr("Pista: %1").arg(root.passwordHint)
            Binding on err { when: root.message !== "" || root.showHint; value: root.message !== ""; restoreMode: Binding.RestoreNone }
            text: err ? root.said : tip
            color: err ? "#FF8D86" : Qt.rgba(1, 1, 1, 0.8); Behavior on color { ColorAnimation { duration: Theme.tPress } }
            font.family: Theme.fontFamily
            font.pixelSize: 14
            opacity: root.message !== "" || root.showHint ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        }
    }

    // Sacudida de contraseña incorrecta como la de macOS: tres vaivenes amortiguados
    SequentialAnimation {
        id: shake
        NumberAnimation { target: col; property: "shiftX"; to: -16; duration: Theme.tPress; easing: Theme.springSmooth }
        NumberAnimation { target: col; property: "shiftX"; to: 14; duration: Theme.tPress; easing.type: Easing.InOutQuad }
        NumberAnimation { target: col; property: "shiftX"; to: -10; duration: Theme.tPress; easing.type: Easing.InOutQuad }
        NumberAnimation { target: col; property: "shiftX"; to: 6; duration: Theme.tPress; easing.type: Easing.InOutQuad }
        NumberAnimation { target: col; property: "shiftX"; to: -3; duration: Theme.tPress; easing.type: Easing.InOutQuad }
        NumberAnimation { target: col; property: "shiftX"; to: 0; duration: Theme.tPress; easing: Theme.springSmooth }
    }
}
