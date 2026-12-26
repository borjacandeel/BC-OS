import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Siempre permitidas
Column {
    spacing: 10
    SettingsApp.HeaderCard { m: win.subs.find((x) => x.idx === 34); text: qsTr("Estas apps funcionan siempre: ni el tiempo de inactividad ni los límites las paran. Ajustes también se puede abrir siempre.") }
    Keyed { id: peK; list: Usage.allowed; key: ""; linger: Theme.tSlow }
    Desplegable { open: Usage.allowed.length > 0
        SettingsApp.Group {
            Repeater {
                model: peK.model
                SettingsApp.Row2 { id: pr; required property string k; required property bool out; arrive: !peK.quiet; shown: !out; rowH: 42; label: ""
                       UsageIcon { x: 12; anchors.verticalCenter: parent.verticalCenter; app: pr.k; size: 24 }
                       SettingsApp.Label { x: 46; anchors.verticalCenter: parent.verticalCenter; text: Apps.infoFor(pr.k).name || pr.k }
                       SettingsApp.SmallBtn { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Quitar"); onClicked: win.useSheet.guard(() => Usage.setAllowed(Usage.allowed.filter((a) => a !== pr.k))) } }
            }
        }
    }
    Item { width: parent.width; height: 26; SettingsApp.SmallBtn { anchors.right: parent.right; text: qsTr("Elegir apps…"); onClicked: win.useSheet.guard(() => win.useSheet.pick()) } }
}
