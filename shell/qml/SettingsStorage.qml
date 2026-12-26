import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Almacenamiento: barra por categorías con datos reales del disco
Column {
    id: disk
    spacing: 10
    property var sizes: null
    function rescan() { reT.n = 0; reT.restart() }
    Timer { id: reT; property int n: 0; interval: 1500; repeat: true; onTriggered: { Quick.scanStorage(); if (++n >= 4) stop() } }
    Connections { target: Quick; function onStorageScanned(m) { disk.sizes = m } }
    readonly property var cats: [ { k: "documentos", t: qsTr("Documentos"), c: Theme.orange, i: "folder-documents-symbolic", p: "Documentos" }, { k: "descargas", t: qsTr("Descargas"), c: Theme.blue, i: "folder-download-symbolic" },
                                  { k: "imagenes", t: qsTr("Imágenes"), c: Theme.yellow, i: "folder-pictures-symbolic" }, { k: "musica", t: qsTr("Música"), c: Theme.pink, i: "folder-music-symbolic" },
                                  { k: "videos", t: qsTr("Vídeos"), c: Theme.purple, i: "folder-videos-symbolic" }, { k: "papelera", t: qsTr("Papelera"), c: Theme.green, i: "user-trash-symbolic" },
                                  { k: "paquetes", t: qsTr("Paquetes descargados"), c: Theme.cyan, i: "browser-download-symbolic" }, { k: "sistema", t: qsTr("BC OS, apps y otros datos"), c: Theme.gray, i: "emblem-system-symbolic" } ]
    // Lo que no es de ninguna carpeta (sistema, apps y otros datos) es el resto de lo usado
    readonly property var list: { const s = sizes || {}; let sum = 0; for (const k in s) sum += s[k]
        return cats.map(c => ({ k: c.k, t: c.t, c: c.c, i: c.i, b: c.k === "sistema" ? Math.max(0, Monitor.diskUsed - sum) : (s[c.k] || 0) })).filter(c => c.b > 0).sort((a, b) => b.b - a.b) }
    SettingsApp.Group {
        Item {
            width: parent.width; height: 86
            SettingsApp.Label { x: 10; y: 12; text: qsTr("Disco de arranque"); font.weight: Font.Bold }
            SettingsApp.LabelF { align: Text.AlignRight; anchors.right: parent.right; anchors.rightMargin: 10; y: 12; color: Theme.textSecondary
                    text: qsTr("%1 usados de %2").arg(Monitor.formatBytes(Monitor.diskUsed)).arg(Monitor.formatBytes(Monitor.diskTotal)) }
            Rectangle {
                x: 10; y: 38; width: parent.width - 20; height: 22; radius: 6; color: Theme.tone(Qt.rgba(1, 1, 1, 0.10), Qt.rgba(0, 0, 0, 0.08))
                Keyed { id: kDisk; list: disk.list; key: "k" }
                Row { x: 2; y: 2; spacing: 1
                      move: Transition { NumberAnimation { property: "x"; duration: Theme.tSlower; easing: Theme.springSmooth } }
                      Repeater { model: kDisk.model
                                 Rectangle { id: seg; required property string k; readonly property var modelData: kDisk.map[k]
                                             property bool born: false; Component.onCompleted: born = true      // cada tramo crece hasta su sitio
                                             property real w: born && Monitor.diskTotal > 0 ? modelData.b / Monitor.diskTotal * (disk.width - 24 - 8) : 0
                                             Behavior on w { enabled: !win.resizing; NumberAnimation { duration: Theme.tSlower; easing: Theme.springSmooth } }
                                             width: Math.max(2, w); height: 18; radius: Math.min(4, width / 2); color: modelData.c } } }
            }
            SettingsApp.LabelF { x: 10; y: 64; font.pixelSize: 11; color: Theme.textSecondary; text: disk.sizes === null ? qsTr("Calculando…") : qsTr("%1 disponibles").arg(Monitor.formatBytes(Monitor.diskTotal - Monitor.diskUsed)) }
        }
    }
    Desplegable { open: disk.sizes !== null
    SettingsApp.Group {
        Repeater {
            model: kDisk.model
            SettingsApp.Row2 { id: dr; required property string k; readonly property var modelData: kDisk.map[k]; label: ""; value: Monitor.formatBytes(modelData.b); rowH: 42; arrive: !kDisk.quiet
                   // Lo que se puede liberar de una vez, a la izquierda de su tamaño; pide confirmarlo con otro clic
                   SettingsApp.SmallBtn { id: lib; visible: modelData.k === "papelera" || modelData.k === "paquetes"
                              property bool seguro: false
                              x: parent.width - 100 - width; anchors.verticalCenter: parent.verticalCenter
                              text: seguro ? qsTr("¿Seguro?") : modelData.k === "papelera" ? qsTr("Vaciar") : qsTr("Limpiar")
                              onClicked: { if (!seguro) { seguro = true; libOff.restart(); return }
                                  seguro = false
                                  if (modelData.k === "papelera") Files.emptyTrash(); else Launcher.run("pkexec", ["/usr/lib/bc/bc-paquetes", "limpiar"])
                                  disk.rescan() }
                              Timer { id: libOff; interval: 4000; onTriggered: lib.seguro = false } }
                   SettingsApp.SymTile { x: 13; anchors.verticalCenter: parent.verticalCenter; size: 22; m: ({ icon: dr.modelData.i, c: dr.modelData.c }) }
                   SettingsApp.Label { x: 48; anchors.verticalCenter: parent.verticalCenter; text: dr.modelData.t } }
        }
    } }
}
