import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Energía
Column {
    spacing: 10
    SettingsApp.Group {
        SettingsApp.Row2 { label: qsTr("Fuente de alimentación"); value: SystemStatus.hasBattery ? qsTr("Batería") : qsTr("Corriente eléctrica") }
        SettingsApp.Row2 { shown: SystemStatus.hasBattery; label: qsTr("Carga"); value: SystemStatus.batteryPercent + " %" }
        SettingsApp.Row2 { shown: SystemStatus.hasBattery; label: qsTr("Estado"); value: SystemStatus.batteryCharging ? qsTr("Cargando") : qsTr("Descargando") }
        SettingsApp.Row2 { shown: SystemStatus.hasBacklight; label: qsTr("Brillo de pantalla"); value: Math.round(SystemStatus.brightness * 100) + " %" }
    }
    SettingsApp.Section { visible: SystemStatus.hasBattery; text: qsTr("Con batería") }
    SettingsApp.Group {
        visible: SystemStatus.hasBattery
        SettingsApp.EnergyRow { label: qsTr("Apagar la pantalla"); key: "pantalla_bat"; def: 3; mins: [1, 2, 3, 5, 10, 0] }
        SettingsApp.EnergyRow { label: qsTr("Reposo"); key: "reposo_bat"; def: 15; mins: [5, 10, 15, 30, 60, 0] }
    }
    SettingsApp.Section { text: SystemStatus.hasBattery ? qsTr("Con el cargador conectado") : qsTr("Inactividad") }
    SettingsApp.Group {
        SettingsApp.EnergyRow { label: qsTr("Apagar la pantalla"); key: "pantalla_ac"; def: 10; mins: [2, 5, 10, 15, 30, 0] }
        SettingsApp.EnergyRow { label: qsTr("Reposo"); key: "reposo_ac"; def: 0; mins: [15, 30, 60, 120, 0] }
    }
    SettingsApp.Hint { width: parent.width; text: qsTr("Al apagarse la pantalla, el equipo se bloquea. Los vídeos a pantalla completa y las llamadas evitan que se apague. Al cerrar la tapa del portátil entra en reposo.") }
}
