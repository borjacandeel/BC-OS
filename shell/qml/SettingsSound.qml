import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Sonido
Column {
    spacing: 10
    SettingsApp.Section { text: qsTr("Efectos de sonido") }
    SettingsApp.Group {
        SettingsApp.SwRow { label: qsTr("Reproducir efectos de sonido de la interfaz"); on: Settings.sounds; onToggled: (v) => Settings.sounds = v }
    }
    SettingsApp.Section { text: qsTr("Salida") }
    SettingsApp.Hint { visible: !SystemStatus.audioAvailable; width: parent.width
           text: qsTr("No se detecta ningún dispositivo de audio (PipeWire).") }
    SettingsApp.Group {
        visible: SystemStatus.audioAvailable
        Keyed { id: kOut; list: Quick.audioOutputs; linger: Theme.tSlow }
        Repeater {
            model: kOut.model
            SettingsApp.Row2 { id: ao; required property string k; required property bool out; readonly property var modelData: kOut.map[k]; shown: !out; arrive: !kOut.quiet; label: ""; value: ""
                   Icon { x: 12; anchors.verticalCenter: parent.verticalCenter; name: ao.modelData.icon; size: 16; color: Theme.textPrimary }
                   SettingsApp.Label { x: 38; width: parent.width - 80; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter; text: ao.modelData.name }
                   SettingsApp.Tick { anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; on: ao.modelData.active }
                   MouseArea { anchors.fill: parent; onClicked: Quick.setAudioOutput(ao.modelData.id) } }
        }
        SettingsApp.Row2 { shown: Quick.audioOutputs.length === 0; label: qsTr("No hay salidas de audio"); value: "" }
    }
    SettingsApp.Group {
        visible: SystemStatus.audioAvailable
        SettingsApp.Row2 { label: qsTr("Volumen de salida"); value: ""
               Icon { anchors.right: volS.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; name: "audio-volume-low-symbolic"; size: 16; color: Theme.textSecondary }
               SettingsApp.GSlider { id: volS; anchors.right: parent.right; anchors.rightMargin: 38; anchors.verticalCenter: parent.verticalCenter; width: 220; enabled: !SystemStatus.muted
                         value: SystemStatus.volume; onMoved: (v) => SystemStatus.setVolume(v) }
               Icon { anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; name: "audio-volume-high-symbolic"; size: 16; color: Theme.textSecondary } }
        SettingsApp.SwRow { label: qsTr("Silenciar"); on: SystemStatus.muted; onToggled: SystemStatus.toggleMute() }
    }
    Desplegable { open: Quick.audioApps.length > 0
    SettingsApp.Section { text: qsTr("Volumen de las apps") }
    SettingsApp.Group {
        Keyed { id: kApps; list: Quick.audioApps; linger: Theme.tSlow }
        Repeater {
            model: kApps.model                   // por clave: al arrastrar no se rehace la fila
            SettingsApp.Row2 { id: sa; required property string k; required property bool out; readonly property var a: kApps.map[k]; shown: !out; arrive: !kApps.quiet
                   label: ""; value: ""
                   NotifIcon { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 22; app: sa.a.name; icon: sa.a.icon }
                   SettingsApp.Label { x: 40; width: parent.width - 340; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter; text: sa.a.name; textFormat: Text.PlainText }
                   SettingsApp.GSlider { anchors.right: parent.right; anchors.rightMargin: 38; anchors.verticalCenter: parent.verticalCenter; width: 220; value: sa.a.muted ? 0 : sa.a.volume; onMoved: (v) => Quick.setAppVolume(sa.a.id, v) }
                   IconFade { anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; size: 16; color: Theme.textSecondary
                          name: sa.a.muted ? "audio-volume-muted-symbolic" : "audio-volume-high-symbolic"
                          MouseArea { anchors.fill: parent; anchors.margins: -5; onClicked: Quick.toggleAppMute(sa.a.id) }
                          KeyFocus { name: (sa.a.muted ? qsTr("Activar el sonido de %1") : qsTr("Silenciar %1")).arg(sa.a.name); onPress: Quick.toggleAppMute(sa.a.id) } } }
        }
    } }
}
