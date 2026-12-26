import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Wi-Fi
Column {
    spacing: 10
    onVisibleChanged: if (visible) Quick.scanWifi()
    Component.onCompleted: Quick.scanWifi()
    SettingsApp.Group {
        SettingsApp.Row2 { label: qsTr("Wi-Fi"); value: ""
               Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                        enabled: SystemStatus.hasWifi; on: SystemStatus.wifiEnabled; onToggled: (v) => { SystemStatus.setWifi(v); if (v) Quick.scanWifi() } } }
    }
    SettingsApp.Hint { visible: !SystemStatus.hasWifi; text: qsTr("Este equipo no tiene adaptador Wi-Fi.") }
    SettingsApp.Section { visible: SystemStatus.hasWifi; text: qsTr("Redes conocidas y cercanas") }
    Desplegable { open: SystemStatus.hasWifi && SystemStatus.wifiEnabled
    Rectangle {
        width: parent.width; height: Math.max(44, wl.height + 8); radius: 12; color: Theme.cardBg
        Column {
            id: wl; x: 4; y: 4; width: parent.width - 8
            Keyed { id: kWifi; list: Quick.networks; key: "ssid"; linger: Theme.tSlow }
            Repeater {
                model: kWifi.model
                Desplegable { id: wd; required property string k; required property bool out; open: !out; arrive: !kWifi.quiet
                Rectangle {
                    readonly property var modelData: kWifi.map[wd.k]
                    width: wl.width; height: 36; radius: 8; color: wm.containsMouse ? Theme.fillHover : Theme.clear
                    Behavior on color { ColorAnimation { duration: Theme.cFast } }
                    Icon { x: 10; anchors.verticalCenter: parent.verticalCenter; size: 16; color: Theme.textPrimary
                           name: Icons.networkIcon(true, false, SystemStatus.signalBars(modelData.signal)) }
                    TextFade { x: 36; align: Text.AlignLeft; anchors.verticalCenter: parent.verticalCenter; text: modelData.ssid; font.family: Theme.fontFamily; font.pixelSize: Theme.gg ? 13 : 15; font.weight: modelData.active ? Font.DemiBold : Font.Normal }
                    SettingsApp.Hint { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                           text: modelData.active ? qsTr("Conectado") : "" }
                    Icon { visible: modelData.secure && !modelData.active; anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; name: Icons.lock; size: 14; color: Theme.textSecondary }
                    MouseArea { id: wm; anchors.fill: parent; hoverEnabled: true
                                onClicked: if (!modelData.active) { if (modelData.secure) { wpw.ssid = modelData.ssid; wpw.open = true; wpwIn.forceActiveFocus() } else Quick.connectWifi(modelData.ssid) } }
                } }
            }
            Desplegable { open: Quick.networks.length === 0; SettingsApp.Hint { padding: 10; text: Quick.busy ? qsTr("Buscando redes…") : qsTr("No se encontraron redes") } }
        }
    } }
    Desplegable { id: wpw; open: false; property string ssid
    Rectangle {
        width: parent.width; height: 40; radius: 12; color: Theme.cardBg; border.width: 2; border.color: Theme.accent
        TextInput {
            cursorDelegate: TextCursor {}
            id: wpwIn; anchors.fill: parent; anchors.leftMargin: 12; verticalAlignment: TextInput.AlignVCenter; echoMode: TextInput.Password
                    color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13
                    onAccepted: { Quick.connectWifi(wpw.ssid, text); text = ""; wpw.open = false }
                    FieldHint { x: 2; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Contraseña de «%1»").arg(wpw.ssid); color: Theme.textSecondary; font: parent.font } }
    } }
}
