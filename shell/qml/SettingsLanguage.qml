import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Idioma y región
Column {
    spacing: 10
    SettingsApp.Group {
        SettingsApp.Row2 { label: qsTr("Idioma"); value: ""
               SettingsApp.PopSel { anchors.right: parent.right; anchors.rightMargin: 13; anchors.verticalCenter: parent.verticalCenter
                        options: ["Español", "English"]; current: Settings.language.indexOf("en") === 0 ? 1 : 0
                        onPicked: (i) => Settings.language = i === 1 ? "en" : "es_ES" } }
        SettingsApp.Row2 { label: qsTr("Primer día de la semana"); value: Qt.locale(Settings.language).standaloneDayName(1).replace(/^./, (c) => c.toUpperCase()) }
        SettingsApp.Row2 { label: qsTr("Formato de fecha"); value: new Date().toLocaleDateString(Qt.locale(Settings.language), Locale.ShortFormat) }
        SettingsApp.Row2 { label: qsTr("Formato de número"); value: { const l = Qt.locale(Settings.language); return ["1", "234", "567"].join(l.groupSeparator) + l.decimalPoint + "89" } }
    }
    SettingsApp.Hint { width: parent.width; text: qsTr("El idioma se aplica al volver a iniciar sesión.") }
}
