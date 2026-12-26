import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Fecha y hora
Column {
    spacing: 10
    SettingsApp.Group {
        SettingsApp.Row2 { label: qsTr("Formato de 24 horas"); value: ""
               Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                        on: Settings.clock24; onToggled: (v) => Settings.clock24 = v } }
        SettingsApp.Row2 { label: qsTr("Hora y fecha automáticas"); value: qsTr("Activado (systemd-timesyncd)") }
    }
    SettingsApp.Hint { width: parent.width; text: qsTr("La barra de menús muestra la fecha y la hora como en macOS («Dom 15 nov 12:19 a.m.»); con 24 horas, «Dom 15 nov 0:19».") }
}
