import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Información (como «Acerca de este Mac»)
Column {
    spacing: 10
    Item {
        width: parent.width; height: 158
        RoundGrad { anchors.horizontalCenter: parent.horizontalCenter; y: 10; width: 96; height: 96; radius: 22; from: "#2B2F6E"; to: "#0B1033"
                    Brand { anchors.centerIn: parent; logoHeight: 26 } }
        SettingsApp.Label { anchors.horizontalCenter: parent.horizontalCenter; y: 116; text: Monitor.osName; font.pixelSize: 22; font.letterSpacing: Theme.track(22); font.weight: Font.Bold }
    }
    SettingsApp.Group {
        SettingsApp.Row2 { label: qsTr("Nombre"); value: Monitor.hostname }
        SettingsApp.Row2 { label: qsTr("Procesador"); value: qsTr("%1 · %2 hilos").arg(Monitor.cpuModel).arg(Monitor.cpuCount) }
        SettingsApp.Row2 { label: qsTr("Memoria"); value: Monitor.formatBytes(Monitor.memTotal) }
        SettingsApp.Row2 { label: qsTr("Gráficos"); value: Render.gpuSummary }
    }
    SettingsApp.Section { text: qsTr("BC OS") }
    SettingsApp.Group {
        SettingsApp.Row2 { label: qsTr("Versión"); value: Quick.systemVersion() + " (" + Monitor.arch + ")" }
        SettingsApp.Row2 { label: qsTr("Kernel"); value: "Linux " + Monitor.kernel }
    }
    SettingsApp.Section { text: qsTr("Almacenamiento") }
    SettingsApp.Group {
        SettingsApp.Row2 { label: qsTr("Disco de arranque"); value: qsTr("%1 disponibles de %2").arg(Monitor.formatBytes(Monitor.diskTotal - Monitor.diskUsed)).arg(Monitor.formatBytes(Monitor.diskTotal)) }
        SettingsApp.LinkRow { m: win.subs.find(x => x.idx === 18) }
    }
    SettingsApp.Hint { width: parent.width; text: qsTr("Creado por Borja Candel. LIGERO. POTENTE. FLUIDO.") }
}
