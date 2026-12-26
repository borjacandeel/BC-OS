import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Barra de menús
Column {
    spacing: 10
    SettingsApp.Group {
        SettingsApp.SwRow { label: qsTr("Mostrar Spotlight"); on: Settings.barSpotlight; onToggled: (v) => Settings.barSpotlight = v }
        SettingsApp.SwRow { label: qsTr("Mostrar la fuente de entrada"); on: Settings.barLayout; onToggled: (v) => Settings.barLayout = v }
        SettingsApp.SwRow { shown: SystemStatus.hasBattery; label: qsTr("Mostrar el porcentaje de la batería"); on: Settings.barPercent; onToggled: (v) => Settings.barPercent = v }
    }
    SettingsApp.Section { text: qsTr("Reloj") }
    SettingsApp.Group {
        SettingsApp.SwRow { label: qsTr("Formato de 24 horas"); on: Settings.clock24; onToggled: (v) => Settings.clock24 = v }
    }
    SettingsApp.Hint { width: parent.width; text: qsTr("Los módulos del Centro de control se eligen dentro de él, con «Editar controles».") }
}
