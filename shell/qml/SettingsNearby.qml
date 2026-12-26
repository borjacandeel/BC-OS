import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Envío cercano
Column {
    spacing: 10
    Component.onCompleted: Quick.refreshRemoteLogin()
    SettingsApp.HeaderCard { m: win.subs.find((x) => x.idx === 24); text: qsTr("Manda archivos a equipos de tu misma red, cifrados y sin pasar por internet.") }
    SettingsApp.Group {
        SettingsApp.SwRow { label: qsTr("Recibir de equipos de la red local"); on: Settings.nearbyShare; onToggled: (v) => Settings.nearbyShare = v }
        SettingsApp.Row2 { label: qsTr("Nombre de este equipo"); value: ""
               TextInput { id: nName; anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; width: 240; horizontalAlignment: TextInput.AlignRight; clip: true; selectByMouse: true
                           text: Settings.nearbyName; color: Theme.textPrimary; selectionColor: Theme.accent; font.family: Theme.fontFamily; font.pixelSize: 13; maximumLength: 60
                           onEditingFinished: Settings.nearbyName = text
                           FieldHint { anchors.right: parent.right; when: !parent.activeFocus; text: qsTr("El del sistema"); color: Theme.textSecondary; font: parent.font } } }
    }
    SettingsApp.Hint { width: parent.width; text: qsTr("Siempre se pregunta antes de recibir y los archivos van a Descargas. Para enviar: en Archivos, Compartir ▸ Enviar a un equipo cercano. Con iPhone, Android, Windows y macOS funciona mediante la app gratuita LocalSend, abierta en los dos lados.") }
    SettingsApp.Section { text: qsTr("Acceso remoto") }
    SettingsApp.Group {
        SettingsApp.SwRow { label: qsTr("Inicio de sesión remoto (SSH)"); on: Quick.remoteLogin; onToggled: (v) => Quick.setRemoteLogin(v) }
        SettingsApp.Row2 { readonly property string ip: Quick.remoteLogin ? ((Quick.netInfo()[0] || {}).ip || "") : ""; shown: ip !== ""; label: qsTr("Para entrar desde otro equipo"); value: "ssh " + Sessions.currentUserName() + "@" + ip }
    }
    SettingsApp.Hint { width: parent.width; text: qsTr("Permite entrar en este equipo con un terminal desde otro. Usa una contraseña segura antes de activarlo.") }
}
