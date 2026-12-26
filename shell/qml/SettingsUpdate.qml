import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Actualización de software
Column {
    spacing: 10
    SettingsApp.Group {
        id: upd
        property string state: ""          // "", "buscando", "al-dia", "hay", "error"
        property var list: []
        Connections { target: Quick; function onUpdatesChecked(lines, ok) { upd.list = lines; upd.state = !ok ? "error" : (lines.length ? "hay" : "al-dia") } }
        SettingsApp.Row2 { label: qsTr("BC OS"); value: qsTr("Versión %1").arg(Quick.systemVersion()) }
        // Tras actualizar: lo del arranque, controladores y servicios se aplica al reiniciar
        SettingsApp.Row2 { shown: Quick.rebootPending(); label: qsTr("Reinicia para terminar de aplicar la actualización"); value: ""
               SettingsApp.SmallBtn { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                          text: qsTr("Reiniciar"); onClicked: Launcher.run("bc-ctl", ["power", "reboot"]) } }
        SettingsApp.Row2 { label: upd.state === "buscando" ? qsTr("Buscando actualizaciones…")
                      : upd.state === "al-dia" ? qsTr("BC OS está al día")
                      : upd.state === "hay" ? qsTr("%1 actualizaciones disponibles").arg(upd.list.length)
                      : upd.state === "error" ? qsTr("No se pudo comprobar (¿sin conexión?)") : qsTr("Actualizaciones de software")
               value: ""
               SettingsApp.SmallBtn { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                          visible: opacity > 0; opacity: upd.state !== "buscando" ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                          text: upd.state === "hay" ? qsTr("Actualizar ahora") : qsTr("Buscar actualizaciones")
                          onClicked: { if (upd.state === "hay") Launcher.run("bc-terminal", ["--actualizar"]); else { upd.state = "buscando"; Quick.checkUpdates() } } } }
        // Detalle (como el panel de Actualización de software de macOS): paquete y versión nueva
        Keyed { id: kUpd; list: upd.state === "hay" ? upd.list.slice(0, 8) : []; key: ""; linger: Theme.tSlow }
        Repeater {
            model: kUpd.model
            SettingsApp.Row2 { required property string k; required property bool out; shown: !out; arrive: !kUpd.quiet
                   label: k.split(" ")[0]; value: k.split(" ").slice(1).join(" ") }
        }
        SettingsApp.Row2 { shown: upd.state === "hay" && upd.list.length > 8; label: qsTr("y %1 más").arg(upd.list.length - 8); value: "" }
        SettingsApp.Row2 { label: qsTr("Novedades de esta versión"); value: ""
               SettingsApp.SmallBtn { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                          text: qsTr("Ver…"); onClicked: Launcher.run("bc-ctl", ["whatsnew"]) } }
    }
    SettingsApp.Hint { width: parent.width; text: qsTr("Las actualizaciones llegan firmadas desde el repositorio de BC OS: escritorio, apps, ajustes y sistema. Al terminar, reinicia el ordenador para que se aplique todo.") }
}
