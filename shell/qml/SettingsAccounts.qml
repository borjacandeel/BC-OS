import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Cuentas de internet: calendarios y recordatorios de iCloud, Google, Nextcloud… (AccountSheet: entrar y elegir)
Column {
    id: acP
    spacing: 10
    function services(a) { const o = []; if (a.calendars) o.push(qsTr("Calendarios")); if (a.reminders) o.push(qsTr("Recordatorios")); if (a.contacts) o.push(qsTr("Contactos")); if (a.mail) o.push(qsTr("Correo")); return o.length ? o.join(", ") : qsTr("Inactiva") }
    function ago(iso) { const m = Math.floor((Date.now() - new Date(iso).getTime()) / 60000); return m < 1 ? qsTr("ahora mismo") : m < 60 ? qsTr("hace %1 min").arg(m) : m < 1440 ? qsTr("hace %1 h").arg(Math.floor(m / 60)) : new Date(iso).toLocaleDateString(Qt.locale(AppConfig.language), Locale.ShortFormat) }
    Component.onCompleted: { Accounts.refresh(); if (AppConfig.demo.indexOf("cuenta-") === 0) demoA.start() }
    Timer { id: demoA; interval: 300; onTriggered: if (AppConfig.demo === "cuenta-uso") { if (Accounts.list.length) accSheet.show(Accounts.list[0].id) } else { accSheet.create(); if (AppConfig.demo === "cuenta-datos") accSheet.choose("icloud") } }
    SettingsApp.HeaderCard { m: win.pages.find((x) => x.idx === 29); text: qsTr("Tus calendarios, recordatorios, contactos y correo de iCloud, Google, Nextcloud y otros servicios, siempre al día en sus apps. Las contraseñas se guardan cifradas en el llavero.") }
    SettingsApp.Group {
        visible: Accounts.list.length > 0
        Repeater {
            model: Accounts.list
            SettingsApp.Row2 {
                id: ar
                required property var modelData
                readonly property var m: modelData
                height: 58; label: ""
                AccountTile { x: 13; anchors.verticalCenter: parent.verticalCenter; type: ar.m.type }
                Column { x: 58; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 96; spacing: 2
                         SettingsApp.Label { text: ar.m.name + (ar.m.user ? "  ·  " + ar.m.user : ""); width: parent.width; elide: Text.ElideRight; font.weight: Font.Medium }
                         Text { width: parent.width; elide: Text.ElideRight; font.family: Theme.fontFamily; font.pixelSize: 11; color: ar.m.error ? Theme.orange : Theme.textSecondary
                                text: ar.m.error ? Accounts.errorText(ar.m.error) : acP.services(ar.m) + (ar.m.last ? "  ·  " + acP.ago(ar.m.last) : "") } }
                Icon { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; name: "pan-end-symbolic"; size: 15; color: Theme.textSecondary }
                MouseArea { anchors.fill: parent; onClicked: accSheet.show(ar.m.id) }
                KeyFocus { name: ar.m.name; onPress: accSheet.show(ar.m.id) }
            }
        }
    }
    Item { width: parent.width; height: 26
           Spinner { anchors.right: acS.left; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; size: 16; opacity: Accounts.syncing ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
           SettingsApp.SmallBtn { id: acS; visible: Accounts.list.length > 0; anchors.right: acA.left; anchors.rightMargin: 8; text: qsTr("Sincronizar ahora"); onClicked: Accounts.sync() }
           SettingsApp.SmallBtn { id: acA; anchors.right: parent.right; text: qsTr("Añadir cuenta…"); onClicked: accSheet.create() } }
    SettingsApp.Hint { width: parent.width; text: qsTr("Se sincroniza al cambiar algo, al abrir las apps y cada quince minutos. Sin internet se sigue trabajando igual: los cambios suben cuando vuelve la conexión.") }
}
