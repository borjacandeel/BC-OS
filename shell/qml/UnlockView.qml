import QtQuick
import BCShell

// Contraseñas cerrada: se abre con la huella o con la contraseña del usuario
Item {
    id: u
    property bool small: false              // la de la barra de menús
    readonly property bool busy: Passwords.state === "abriendo"
    function focusField() { pw.forceActiveFocus() }
    function send() { if (pw.text !== "" && !busy) Passwords.unlock(pw.text) }
    property bool armed: visible && Passwords.state === "cerrada" && Window.active
    onArmedChanged: { if (armed) { Fingerprints.refresh(); pw.forceActiveFocus() } else Fingerprints.stopVerify() }
    readonly property bool finger: Fingerprints.available && Fingerprints.fingers.length > 0
    readonly property bool scan: armed && finger
    onScanChanged: if (scan) Fingerprints.verify()
    Connections { target: Fingerprints; enabled: u.scan; function onVerified(ok) { if (ok) Passwords.opened(); else shake.restart() } }
    Connections { target: Passwords; function onStateChanged() { if (Passwords.state === "cerrada" && Passwords.error === "clave") { shake.restart(); pw.selectAll(); pw.forceActiveFocus() } else if (Passwords.state === "abierta") pw.text = "" } }
    Column {
        anchors.centerIn: parent; anchors.verticalCenterOffset: u.small ? 0 : -18; width: Math.min(360, parent.width - 40); spacing: u.small ? 8 : 10
        AppIcon { anchors.horizontalCenter: parent.horizontalCenter; kind: "contrasenas"; size: u.small ? 48 : 84 }
        Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; topPadding: u.small ? 0 : 6; text: qsTr("Contraseñas está cerrada"); color: Theme.textPrimary; font.family: Theme.displayFor(u.small ? 15 : 22); font.pixelSize: u.small ? 15 : 22; font.letterSpacing: Theme.track(u.small ? 15 : 22); font.weight: Font.Bold }
        Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; bottomPadding: 6; color: Passwords.error !== "" && Passwords.error !== "clave" ? Theme.red : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.tPress } } font.family: Theme.fontFamily; font.pixelSize: u.small ? 12 : 13
               text: Passwords.error === "sin-llavero" ? qsTr("No se encuentra el llavero de este equipo. Cierra la sesión y vuelve a entrar.") : Passwords.error === "llavero-cerrado" ? qsTr("El llavero sigue cerrado. Vuelve a intentarlo y escribe su contraseña cuando la pida.")
                     : u.finger ? qsTr("Pon el dedo en el lector o escribe la contraseña con la que entras en el equipo.") : qsTr("Escribe la contraseña con la que entras en el equipo.") }
        Rectangle {
            id: box
            anchors.horizontalCenter: parent.horizontalCenter; width: 230; height: 32; radius: 16; color: Theme.toolFill
            property real dx: 0
            transform: Translate { x: box.dx }
            SequentialAnimation { id: shake
                NumberAnimation { target: box; property: "dx"; to: -9; duration: Theme.d(55); easing.type: Easing.OutQuad }
                NumberAnimation { target: box; property: "dx"; to: 8; duration: Theme.d(80); easing.type: Easing.InOutQuad }
                NumberAnimation { target: box; property: "dx"; to: -6; duration: Theme.d(80); easing.type: Easing.InOutQuad }
                NumberAnimation { target: box; property: "dx"; to: 4; duration: Theme.d(80); easing.type: Easing.InOutQuad }
                NumberAnimation { target: box; property: "dx"; to: 0; duration: Theme.d(80); easing.type: Easing.OutQuad } }
            FieldInset { radius: parent.radius; focused: pw.activeFocus }
            TextInput { id: pw; cursorDelegate: TextCursor {} anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 34; verticalAlignment: TextInput.AlignVCenter; clip: true; echoMode: TextInput.Password; passwordCharacter: "●"; enabled: !u.busy
                        color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; selectionColor: Theme.textSelection; onAccepted: u.send(); inputMethodHints: Qt.ImhSensitiveData
                        Text { visible: !pw.text; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Contraseña"); color: Theme.textSecondary; font: pw.font } }
            Rectangle { anchors.right: parent.right; anchors.rightMargin: 5; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; radius: 11; color: goM.pressed ? Theme.accentSelected : Theme.accent; Behavior on color { ColorAnimation { duration: Theme.tPress } } opacity: pw.text !== "" && !u.busy ? 1 : 0; visible: opacity > 0; scale: 0.7 + 0.3 * opacity
                        Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                        Icon { anchors.centerIn: parent; name: "go-next-symbolic"; size: 13; color: "white" }
                        MouseArea { id: goM; anchors.fill: parent; onClicked: u.send() } }
            Spinner { anchors.right: parent.right; anchors.rightMargin: 9; anchors.verticalCenter: parent.verticalCenter; size: 14; running: u.busy; opacity: u.busy ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
        }
        Icon { visible: u.finger; anchors.horizontalCenter: parent.horizontalCenter; name: "fingerprint-symbolic"; size: u.small ? 24 : 32; color: Theme.red }
    }
}
