import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · General: tarjeta y enlaces a sus subpáginas, como en macOS
Column {
    spacing: 10
    SettingsApp.HeaderCard { m: win.pages.find(x => x.idx === 0)
                 text: qsTr("Gestiona la configuración y las preferencias generales de BC OS, como las actualizaciones de software, el idioma, la fecha y hora, etc.") }
    Repeater {
        model: 3
        SettingsApp.Group {
            id: lg
            required property int index
            Repeater { model: win.subs.filter(x => x.grp === lg.index)
                       SettingsApp.LinkRow { required property var modelData; m: modelData
                                 note: modelData.idx === 17 && Quick.rebootPending() ? qsTr("Reinicio pendiente") : modelData.idx === 28 && !Backup.configured ? qsTr("Sin configurar") : "" } }
        }
    }
}
