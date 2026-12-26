import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Escritorio y Dock
Column {
    id: pageCol7
    spacing: 10
    SettingsApp.Section { visible: Theme.gg; text: qsTr("Dock") }
    SettingsApp.Group {
        Item {
            width: parent.width; height: 74
            SettingsApp.Label { x: 10; y: 10; text: qsTr("Tamaño") }
            SettingsApp.GSlider { x: 10; y: 30; width: parent.width - 20; value: (Settings.dockSize - 32) / 64; ticks: 9
                      onMoved: (v) => Settings.dockSize = Math.round(32 + 64 * v) }
            SettingsApp.Hint { x: 10; y: 54; text: qsTr("Pequeño"); font.pixelSize: 11 }
            SettingsApp.Hint { anchors.right: parent.right; anchors.rightMargin: 10; y: 54; text: qsTr("Grande"); font.pixelSize: 11 }
        }
    }
    SettingsApp.Group {
        SettingsApp.Row2 { label: qsTr("Posición en la pantalla"); value: ""
               SettingsApp.PopSel { anchors.right: parent.right; anchors.rightMargin: 13; anchors.verticalCenter: parent.verticalCenter
                         readonly property var vals: ["left", "bottom", "right"]
                         options: [qsTr("Izquierda"), qsTr("Abajo"), qsTr("Derecha")]
                         current: Math.max(0, vals.indexOf(Settings.dockPosition))
                         onPicked: (i) => Settings.dockPosition = vals[i] } }
        SettingsApp.Row2 { label: qsTr("Al minimizar, usar"); value: ""
               SettingsApp.PopSel { anchors.right: parent.right; anchors.rightMargin: 13; anchors.verticalCenter: parent.verticalCenter
                         options: [qsTr("Efecto genio"), qsTr("Efecto escala")]
                         current: Settings.minimizeEffect === "escala" ? 1 : 0
                         onPicked: (i) => Settings.minimizeEffect = i === 1 ? "escala" : "genio" } }
        SettingsApp.Row2 { label: qsTr("Arrastrar ventanas a los bordes de la pantalla para organizarlas en mosaico"); value: ""; shown: Quick.realBlur
               Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                        on: Settings.edgeTiling; onToggled: (v) => Settings.edgeTiling = v } }
        SettingsApp.Row2 { label: qsTr("Ampliación"); value: ""
               Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                        on: Settings.dockMagnify; onToggled: (v) => Settings.dockMagnify = v } }
        SettingsApp.Row2 { label: qsTr("Ocultar y mostrar el Dock automáticamente"); value: ""
               Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                        on: Settings.dockAutohide; onToggled: (v) => Settings.dockAutohide = v } }
        SettingsApp.Row2 { label: qsTr("Mostrar apps recientes en el Dock"); value: ""
               Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                        on: Settings.dockShowRecent; onToggled: (v) => Settings.dockShowRecent = v } }
        SettingsApp.Row2 { label: qsTr("Restablecer las apps del Dock"); value: ""
               SettingsApp.SmallBtn { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Restablecer"); onClicked: Settings.dockApps = [] } }
    }
    SettingsApp.Section { text: qsTr("Widgets") }
    SettingsApp.Group {
        SettingsApp.Row2 { label: qsTr("Mostrar widgets en el escritorio"); value: ""
               Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                        on: Settings.widgets; onToggled: (v) => Settings.widgets = v } }
        SettingsApp.Row2 { label: qsTr("Volver a colocar los widgets en su columna"); value: ""
               SettingsApp.SmallBtn { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Colocar")
                          onClicked: { let l = {}; try { l = JSON.parse(Settings.widgetLayout || "{}") } catch (e) {}
                                                                         for (const k of ["baterias", "app", "recordatorios", "tiempo", "calendario", "reloj", "musica", "fotos"]) delete l[k]; Settings.widgetLayout = JSON.stringify(l) } } }
    }
    SettingsApp.Hint { width: parent.width; text: qsTr("Otras apps pueden añadir su widget dejando un archivo JSON en ~/.local/share/bc/widgets/.") }
    SettingsApp.Section { text: qsTr("Esquinas activas") }
    SettingsApp.Group {
        Repeater {
            model: [qsTr("Arriba a la izquierda"), qsTr("Arriba a la derecha"), qsTr("Abajo a la izquierda"), qsTr("Abajo a la derecha")]
            SettingsApp.Row2 {
                required property string modelData
                required property int index
                readonly property var opts: [ { v: "", t: "—" }, { v: "mission", t: qsTr("Mission Control") }, { v: "desktop", t: qsTr("Escritorio") },
                                              { v: "launchpad", t: qsTr("Aplicaciones") }, { v: "notifications", t: qsTr("Notificaciones") },
                                              { v: "notes", t: qsTr("Nota rápida") }, { v: "lock", t: qsTr("Bloquear pantalla") } ]
                readonly property int cur: Math.max(0, opts.findIndex(o => o.v === (Settings.hotCorners[index] || "")))
                label: modelData; value: ""
                SettingsApp.PopSel { id: hcSel; anchors.right: parent.right; anchors.rightMargin: 13; anchors.verticalCenter: parent.verticalCenter
                         options: parent.opts.map(o => o.t); current: parent.cur
                         onPicked: (i) => { const l = Settings.hotCorners.slice(); l[parent.index] = parent.opts[i].v; Settings.hotCorners = l } }
            }
        }
    }
    SettingsApp.Section { text: qsTr("Mission Control") }
    SettingsApp.Group {
        SettingsApp.Row2 { label: qsTr("Agrupar ventanas por aplicación"); value: ""
               Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                        on: Settings.missionGroup; onToggled: (v) => Settings.missionGroup = v } }
    }
    SettingsApp.Hint { width: parent.width; text: qsTr("Ctrl+↑ o F3, o desliza tres dedos hacia arriba. Ctrl+←/→ cambia de escritorio.") }
}
