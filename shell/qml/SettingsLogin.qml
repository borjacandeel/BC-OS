import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Inicio de sesión
Column {
    spacing: 10
    SettingsApp.Group {
        Repeater {
            model: Sessions.sessions
            delegate: SettingsApp.Row2 {
                required property var modelData
                label: modelData.name; value: ""
                SettingsApp.Tick { anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
                       on: Sessions.runningId === modelData.id || envNote.chosen === modelData.id }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: if (Sessions.remember(Sessions.currentUserName(), modelData.id)) { envNote.chosen = modelData.id
                                envNote.text = qsTr("Se usará «%1» la próxima vez que inicies sesión.").arg(modelData.name) } }
            }
        }
    }
    SettingsApp.Hint { id: envNote; property string chosen: ""; width: parent.width
           text: qsTr("BC OS o tus Dotfiles (bspwm). También se elige en la pantalla de inicio de sesión.") }
    SettingsApp.Group {
        SettingsApp.Row2 { label: qsTr("Asistente de bienvenida"); value: ""
               SettingsApp.SmallBtn { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                          text: qsTr("Abrir…"); onClicked: Launcher.run("bc-ctl", ["welcome"]) } }
    }
}
