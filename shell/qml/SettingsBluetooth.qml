import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Bluetooth
Column {
    spacing: 10
    onVisibleChanged: if (visible && SystemStatus.bluetoothOn) Quick.scanBluetooth()
    Component.onCompleted: if (SystemStatus.bluetoothOn) Quick.scanBluetooth()
    SettingsApp.Group {
        SettingsApp.Row2 { label: qsTr("Bluetooth"); value: ""
               Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                        enabled: SystemStatus.bluetoothAvailable; on: SystemStatus.bluetoothOn; onToggled: (v) => { SystemStatus.setBluetooth(v); if (v) Quick.scanBluetooth() } } }
    }
    SettingsApp.Hint { visible: !SystemStatus.bluetoothAvailable; text: qsTr("Este equipo no tiene adaptador Bluetooth.") }
    Desplegable { open: SystemStatus.bluetoothOn
    SettingsApp.Section { text: qsTr("Dispositivos") }
    Rectangle {
        width: parent.width; height: Math.max(44, bl.height + 8); radius: 12; color: Theme.cardBg
        Column {
            id: bl; x: 4; y: 4; width: parent.width - 8
            Keyed { id: kBt; list: Quick.btDevices; key: "mac"; linger: Theme.tSlow }
            Repeater {
                model: kBt.model
                Desplegable { id: bd; required property string k; required property bool out; open: !out; arrive: !kBt.quiet
                Rectangle {
                    readonly property var modelData: kBt.map[bd.k]
                    width: bl.width; height: 36; radius: 8; color: bm2.containsMouse ? Theme.fillHover : Theme.clear
                    Behavior on color { ColorAnimation { duration: Theme.cFast } }
                    Icon { x: 10; anchors.verticalCenter: parent.verticalCenter; name: "bluetooth-active-symbolic"; size: 16; color: modelData.connected ? Theme.accent : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                    SettingsApp.Label { x: 36; anchors.verticalCenter: parent.verticalCenter; text: modelData.name }
                    SettingsApp.SmallBtn { anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                               text: modelData.connected ? qsTr("Desconectar") : qsTr("Conectar"); onClicked: Quick.toggleBluetoothDevice(modelData.mac, !modelData.connected) }
                    MouseArea { id: bm2; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }
                } }
            }
            Desplegable { open: Quick.btDevices.length === 0; SettingsApp.Hint { padding: 10; text: Quick.busy ? qsTr("Buscando dispositivos…") : qsTr("No hay dispositivos") } }
        }
    } }
}
