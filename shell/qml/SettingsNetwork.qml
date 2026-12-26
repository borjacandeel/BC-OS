import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Red
Column {
    spacing: 10
    SettingsApp.Group {
        SettingsApp.Row2 { label: qsTr("Estado"); value: SystemStatus.online ? qsTr("Conectado") : qsTr("Sin conexión") }
        SettingsApp.Row2 { label: qsTr("Conexión"); value: SystemStatus.connection !== "" ? SystemStatus.connection : "—" }
        SettingsApp.Row2 { label: qsTr("Tipo"); value: SystemStatus.wired ? qsTr("Ethernet") : (SystemStatus.hasWifi ? qsTr("Wi-Fi") : "—") }
        SettingsApp.Row2 { shown: SystemStatus.hasWifi; label: qsTr("Intensidad de señal"); value: SystemStatus.signal >= 0 ? SystemStatus.signal + " %" : "—" }
    }
    NetInfo { id: netInfo; active: win.visible && win.page === 2 }
    Keyed { id: kNet; list: netInfo.list; key: "device"; linger: Theme.tSlow }
    Repeater {
        model: kNet.model
        delegate: Desplegable {
            id: ng
            required property string k; required property bool out
            readonly property var modelData: kNet.map[k]
            open: !out; arrive: !kNet.quiet
            Keyed { id: kRows; list: netInfo.rows(ng.modelData); key: "k"; linger: Theme.tSlow }
            SettingsApp.Section { text: ng.modelData.wired ? qsTr("Ethernet") : qsTr("Wi-Fi") }
            SettingsApp.Group { Repeater { model: kRows.model
                               SettingsApp.Row2 { id: nrow; required property string k; required property bool out; readonly property var modelData: kRows.map[k]; shown: !out; arrive: !kRows.quiet; label: modelData.k; value: nc.running ? qsTr("Copiado") : modelData.v
                                      Timer { id: nc; interval: 1200 }
                                      MouseArea { anchors.fill: parent; onClicked: { Quick.copyText(nrow.modelData.v); nc.restart() } } } } }
        }
    }
    SettingsApp.Group { visible: SystemStatus.hasWifi; SettingsApp.SwRow { label: qsTr("Wi-Fi"); on: SystemStatus.wifiEnabled; onToggled: (v) => SystemStatus.setWifi(v) } }
    Item { width: 1; height: 8 }
    SettingsApp.Group {
        SettingsApp.LinkRow { m: win.pages.find((x) => x.idx === 25); note: { const a = Vpn.list.find((v) => v.active); return a ? a.name : Vpn.list.length ? qsTr("Sin conexión") : "" } }
        SettingsApp.LinkRow { visible: Firewall.available; m: win.subs.find((x) => x.idx === 26); note: Firewall.on ? qsTr("Activado") : qsTr("Desactivado") }
    }
}
