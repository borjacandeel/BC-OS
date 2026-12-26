import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Tiempo de uso: resumen de la semana, límites y código
Column {
    id: usP
    spacing: 10
    property bool sure: false
    readonly property var rep: { Usage.rev; return Usage.report("uso", new Date(), true) }
    Component.onCompleted: if (AppConfig.demo === "uso-codigo") Qt.callLater(() => win.useSheet.newCode())
    SettingsApp.HeaderCard { m: win.pages.find((x) => x.idx === 30); text: qsTr("Mira cuánto usas cada app y ponte límites. Todo se queda en este equipo: nada sale a internet.") }
    Desplegable { open: !Usage.on
        Item { width: parent.width; height: 44; PushBtn { anchors.centerIn: parent; primary: true; text: qsTr("Activar Tiempo de uso"); onClicked: Usage.on = true } } }
    Desplegable { open: Usage.on
        SettingsApp.Group {
            Item {
                width: parent.width; height: 214
                SettingsApp.Label { x: 14; y: 12; text: qsTr("Media diaria"); color: Theme.textSecondary; font.pixelSize: 12 }
                Row { x: 14; y: 28; spacing: 12
                      Text { id: usV; text: Usage.span(usP.rep.average); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 24; font.letterSpacing: Theme.track(24); font.weight: Font.DemiBold }
                      SettingsApp.UseTrend { anchors.verticalCenter: parent.verticalCenter; rep: usP.rep; room: usP.width - 28 - usV.width - 12 } }
                UsageChart { x: 14; y: 74; width: parent.width - 24; height: 128; rep: usP.rep; small: true }
                MouseArea { anchors.fill: parent; onClicked: win.page = 31 }
            }
            SettingsApp.LinkRow { m: win.subs.find((x) => x.idx === 31); note: usP.rep.today >= 0 && usP.rep.bars ? qsTr("Hoy: %1").arg(Usage.span(usP.rep.bars[usP.rep.today].total)) : "" }
        }
        SettingsApp.Group {
            SettingsApp.LinkRow { m: win.subs.find((x) => x.idx === 33); note: Usage.downtime.on ? Theme.hour(Usage.downtime.from) + " – " + Theme.hour(Usage.downtime.to) : qsTr("Desactivado") }
            SettingsApp.LinkRow { m: win.subs.find((x) => x.idx === 32); note: Usage.limits.length ? qsTr("%n límite(s)", "", Usage.limits.length) : qsTr("Ninguno") }
            SettingsApp.LinkRow { m: win.subs.find((x) => x.idx === 34); note: Usage.allowed.length ? qsTr("%n app(s)", "", Usage.allowed.length) : "" }
        }
        SettingsApp.Group {
            SettingsApp.SwRow { label: qsTr("Informe semanal"); on: Usage.weekly; onToggled: (v) => Usage.weekly = v }
            SettingsApp.Row2 { height: 46; label: qsTr("Código de Tiempo de uso")
                   Row { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                         SettingsApp.SmallBtn { visible: Usage.hasCode; text: qsTr("Quitar"); onClicked: win.useSheet.guard(() => { Usage.setCode(win.useSheet.key, ""); win.useSheet.key = "" }) }
                         SettingsApp.SmallBtn { text: Usage.hasCode ? qsTr("Cambiar…") : qsTr("Poner un código…"); onClicked: win.useSheet.guard(() => win.useSheet.newCode()) } } }
        }
        SettingsApp.Hint { width: parent.width; text: qsTr("Los lunes llega un aviso con la media de la semana anterior. El código evita saltarse los límites o cambiarlos sin querer.") }
        Item { width: parent.width; height: 26
               TextFade { align: Text.AlignLeft; x: 10; anchors.verticalCenter: parent.verticalCenter; text: usP.sure ? qsTr("¿Borrar todo lo apuntado?") : ""; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
               Row { anchors.right: parent.right; spacing: 8
                     SettingsApp.SmallBtn { visible: usP.sure; text: qsTr("Cancelar"); onClicked: usP.sure = false }
                     SettingsApp.SmallBtn { text: usP.sure ? qsTr("Borrar") : qsTr("Borrar el historial…"); onClicked: if (usP.sure) { Usage.clear(); usP.sure = false } else usP.sure = true }
                     SettingsApp.SmallBtn { visible: !usP.sure; text: qsTr("Desactivar Tiempo de uso"); onClicked: win.useSheet.guard(() => { Usage.on = false }) } } }
    }
}
