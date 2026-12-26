import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Cortafuegos
Column {
    id: fwP
    spacing: 10
    SettingsApp.HeaderCard { m: win.subs.find((x) => x.idx === 26); text: qsTr("Decide qué puede entrar en este equipo desde la red. Lo que tú abres (webs, descargas, juegos) funciona siempre.") }
    SettingsApp.Group { SettingsApp.SwRow { enabled: !Firewall.busy && !Firewall.custom; label: qsTr("Cortafuegos"); on: Firewall.on; onToggled: (v) => Firewall.set("on", v) } }
    SettingsApp.Hint { visible: Firewall.custom; width: parent.width; text: qsTr("Este equipo tiene reglas propias en /etc/nftables.conf: BC OS no las cambia.") }
    Desplegable { open: Firewall.on && !Firewall.custom
    SettingsApp.Group {
        SettingsApp.SwRow { enabled: !Firewall.busy; label: qsTr("Bloquear todas las conexiones entrantes"); on: Firewall.blockAll; onToggled: (v) => Firewall.set("blockAll", v) }
        SettingsApp.SwRow { enabled: !Firewall.busy; label: qsTr("Modo oculto (no responde a quien busque equipos en la red)"); on: Firewall.stealth; onToggled: (v) => Firewall.set("stealth", v) }
    } }
    Desplegable { open: Firewall.on && !Firewall.custom && !Firewall.blockAll
    SettingsApp.Section { text: qsTr("Permitir conexiones a") }
    SettingsApp.Group {
        Repeater {
            model: [["envio", qsTr("Envío cercano"), qsTr("solo desde tu red")], ["ssh", qsTr("Inicio de sesión remoto (SSH)"), ""], ["red", qsTr("Impresoras y equipos de la red local"), ""]]
            SettingsApp.SwRow { required property var modelData; enabled: !Firewall.busy; label: modelData[1] + (modelData[2] ? " (" + modelData[2] + ")" : ""); on: Firewall.services.indexOf(modelData[0]) >= 0; onToggled: (v) => Firewall.setService(modelData[0], v) }
        }
    }
    SettingsApp.Section { text: qsTr("Puertos permitidos") }
    SettingsApp.Group {
        Keyed { id: kPort; list: Firewall.ports; key: ""; linger: Theme.tSlow }
        Repeater {
            model: kPort.model
            SettingsApp.Row2 { id: pr; required property string k; required property bool out; readonly property string modelData: k; shown: !out; arrive: !kPort.quiet; label: modelData.split("/")[0] + "  ·  " + modelData.split("/")[1].toUpperCase()
                   SettingsApp.SmallBtn { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Quitar"); onClicked: Firewall.removePort(pr.modelData) } }
        }
        SettingsApp.Row2 { rowH: 46; label: qsTr("Añadir puerto")
               Row { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                     SheetField { id: pField; width: 120; hint: "8080"; onAccepted: pAdd.clicked() }
                     SettingsApp.PopSel { id: pKind; anchors.verticalCenter: parent.verticalCenter; options: ["TCP", "UDP"]; current: 0; onPicked: (i) => current = i }
                     SettingsApp.SmallBtn { id: pAdd; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Añadir"); onClicked: if (Firewall.addPort(pField.text, pKind.current ? "udp" : "tcp")) pField.text = "" } } }
    } }
    SettingsApp.Hint { width: parent.width; text: qsTr("Los cambios piden la contraseña de administrador. Un rango se escribe con guion: 5000-5010.") }
}
