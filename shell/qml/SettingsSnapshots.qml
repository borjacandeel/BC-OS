import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Instantáneas del sistema
Column {
    spacing: 10
    SettingsApp.Group {
        id: snapGroup
        property var list: win.drawn === 21 ? Quick.snapshots() : []
        SettingsApp.Row2 { shown: snapGroup.list.length === 0; label: qsTr("Todavía no hay instantáneas"); value: "" }
        Repeater {
            model: snapGroup.list.slice(0, 5)
            delegate: SettingsApp.Row2 {
                required property var modelData
                label: modelData.fecha; value: ""
                Text { anchors.right: rb.left; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                       text: qsTr("%1 paquetes").arg(modelData.paquetes); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                SettingsApp.SmallBtn { id: rb; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                           text: qsTr("Restaurar"); onClicked: Launcher.run("pkexec", ["/usr/lib/bc/bc-paquetes", "restaurar", modelData.id]) }
            }
        }
    }
    SettingsApp.Hint { width: parent.width; text: qsTr("Se guarda una antes de cada actualización o instalación. Restaurar vuelve a las versiones de entonces.") }
}
