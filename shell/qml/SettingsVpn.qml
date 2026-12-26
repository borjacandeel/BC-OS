import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · VPN: WireGuard y OpenVPN con el archivo del proveedor
Column {
    id: vpnP
    spacing: 10
    Component.onCompleted: Vpn.refresh()
    property var ask: null                    // {uuid, name}: pide usuario y contraseña
    property string gone: ""                  // VPN que se pide confirmar para borrar
    property var asked: null                  // la última por la que se preguntó: su nombre sigue mientras se pliega
    property string goneName: ""
    onAskChanged: if (ask) asked = ask
    onGoneChanged: if (gone !== "") goneName = (Vpn.list.find((v) => v.uuid === gone) || {}).name || ""
    Keyed { id: kVpn; list: Vpn.list; key: "uuid"; linger: Theme.tSlow }
    Connections { target: Vpn; function onNeedCredentials(uuid, name, user) { vpnP.ask = { uuid: uuid, name: name }; vUser.text = user; vPass.text = ""; (user === "" ? vUser : vPass).input.forceActiveFocus() } }
    SettingsApp.HeaderCard { m: win.pages.find((x) => x.idx === 25); text: qsTr("Conéctate a la red del trabajo o navega con un proveedor de VPN. Solo hace falta el archivo que te den: .conf (WireGuard) u .ovpn (OpenVPN).") }
    Desplegable { open: Vpn.list.length > 0
    SettingsApp.Group {
        Repeater {
            model: kVpn.model
            SettingsApp.Row2 {
                id: vr
                required property string k; required property bool out
                readonly property var modelData: kVpn.map[k]
                shown: !out; arrive: !kVpn.quiet; rowH: 52; label: ""
                Rectangle { x: 12; anchors.verticalCenter: parent.verticalCenter; width: 9; height: 9; radius: 4.5; color: vr.modelData.active ? Theme.green : Theme.fillPressed; Behavior on color { ColorAnimation { duration: Theme.cBase } } }
                Column { x: 32; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 210
                         SettingsApp.Label { text: vr.modelData.name; width: parent.width; elide: Text.ElideRight }
                         Text { text: vr.modelData.kind + " · " + (vr.modelData.busy ? qsTr("Conectando…") : vr.modelData.active ? qsTr("Conectado") : qsTr("Sin conexión")); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 } }
                Row { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 12
                      Spinner { size: 16; visible: vr.modelData.busy === true; anchors.verticalCenter: parent.verticalCenter }
                      SettingsApp.SmallBtn { id: vMore; text: "⋯"; anchors.verticalCenter: parent.verticalCenter
                                 onClicked: popMenu.show(vMore, [vr.modelData.auto ? qsTr("No conectar al iniciar sesión") : qsTr("Conectar al iniciar sesión")].concat(vr.modelData.kind === "OpenVPN" ? [qsTr("Usuario y contraseña…")] : [], [qsTr("Eliminar…")]), -1, (i) => {
                                     const last = vr.modelData.kind === "OpenVPN" ? 2 : 1
                                     if (i === 0) Vpn.setAuto(vr.modelData.uuid, !vr.modelData.auto)
                                     else if (i === last) vpnP.gone = vr.modelData.uuid
                                     else { vpnP.ask = vr.modelData; vUser.text = ""; vPass.text = ""; vUser.input.forceActiveFocus() } }) }
                      Switch { anchors.verticalCenter: parent.verticalCenter; readonly property string label: vr.modelData.name; on: vr.modelData.active; onToggled: (v) => Vpn.toggle(vr.modelData.uuid, v) } }
            }
        }
    } }
    // Borrar pide confirmación en la misma página
    Desplegable { open: vpnP.gone !== ""
    SettingsApp.Group { SettingsApp.Row2 { rowH: 44; label: qsTr("¿Eliminar «%1»?").arg(vpnP.goneName)
                   Row { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                         SettingsApp.SmallBtn { text: qsTr("Cancelar"); onClicked: vpnP.gone = "" }
                         SettingsApp.SmallBtn { text: qsTr("Eliminar"); onClicked: { Vpn.remove(vpnP.gone); vpnP.gone = "" } } } } } }
    Desplegable { open: vpnP.ask !== null
    SettingsApp.Section { text: qsTr("Entrar en «%1»").arg(vpnP.asked ? vpnP.asked.name : "") }
    Rectangle {
        width: parent.width; height: Math.ceil(vAsk.height) + 24; radius: 12; color: Theme.cardBg
        Column { id: vAsk; x: 12; y: 12; width: parent.width - 24; spacing: 8
                 SheetField { id: vUser; labelW: 110; label: qsTr("Usuario"); onAccepted: vPass.input.forceActiveFocus(); onRejected: vpnP.ask = null }
                 SheetField { id: vPass; labelW: 110; label: qsTr("Contraseña"); input.echoMode: TextInput.Password; onAccepted: vGo.clicked(); onRejected: vpnP.ask = null }
                 Row { anchors.right: parent.right; spacing: 8
                       SettingsApp.SmallBtn { text: qsTr("Cancelar"); onClicked: vpnP.ask = null }
                       SettingsApp.SmallBtn { id: vGo; text: qsTr("Conectar"); onClicked: if (vUser.text !== "" && vpnP.ask) { Vpn.setCredentials(vpnP.ask.uuid, vUser.text, vPass.text); vPass.text = ""; vpnP.ask = null } } } }
    } }
    SettingsApp.Fault { text: Vpn.error }
    Row { anchors.right: parent.right; spacing: 8; SettingsApp.SmallBtn { text: qsTr("Añadir con un archivo…"); onClicked: Vpn.chooseFile(qsTr("Archivo de la VPN")) } }
    SettingsApp.Hint { width: parent.width; text: qsTr("Mientras está conectada, aparece un símbolo en la barra de menús. Las contraseñas se guardan en el equipo y solo las lee el sistema.") }
}
