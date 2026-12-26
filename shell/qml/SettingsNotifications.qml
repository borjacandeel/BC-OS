import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Notificaciones
Column {
    spacing: 10
    SettingsApp.Group {
        SettingsApp.Row2 { label: qsTr("No molestar"); value: ""
               Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                        on: Settings.mode === "focus"; onToggled: (v) => Settings.mode = v ? "focus" : "" } }
    }
    SettingsApp.Hint { width: parent.width; text: qsTr("Con «No molestar» las notificaciones se guardan en el Centro de notificaciones sin mostrarse. Ábrelo pulsando la fecha y la hora.") }
}
