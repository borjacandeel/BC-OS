import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Actividad: horas de uso, avisos y consultas, por semanas y por días
Column {
    id: acT
    spacing: 10
    property string what: AppConfig.demo === "uso-avisos" ? "avisos" : "uso"
    property bool week: AppConfig.demo !== "uso-dia"
    property date day: new Date()
    property bool all: false
    readonly property var rep: { Usage.rev; return Usage.report(what, day, week) }
    readonly property date first: Usage.weekStart(Usage.oldest())
    readonly property bool back: week ? rep.from > first : day > Usage.oldest()
    readonly property bool ahead: { const n = new Date(day); n.setDate(n.getDate() + (week ? 7 : 1)); return (week ? Usage.weekStart(n) : n) <= new Date() }
    function go(n) { const d = new Date(day); d.setDate(d.getDate() + n * (week ? 7 : 1)); const now = new Date(); day = d > now ? now : d; acSw.run(n) }
    function text(v) { return what === "uso" ? Usage.span(v) : String(v) }
    readonly property string title: { const n = new Date(), L = Qt.locale(AppConfig.language), d0 = Usage.weekStart(n), w = rep.from
        if (!week) { const k = Math.round((new Date(n.getFullYear(), n.getMonth(), n.getDate()) - new Date(day.getFullYear(), day.getMonth(), day.getDate())) / 864e5)
                     return k === 0 ? qsTr("Hoy") : k === 1 ? qsTr("Ayer") : day.toLocaleDateString(L, Theme.dfmt("dddd, d 'de' MMMM")).replace(/^./, (c) => c.toUpperCase()) }
        if (w.getTime() === d0.getTime()) return qsTr("Esta semana")
        const e = new Date(w); e.setDate(e.getDate() + 6); return w.toLocaleDateString(L, Theme.dfmt("d MMM")) + " – " + e.toLocaleDateString(L, Theme.dfmt("d MMM")) }
    // Lo que enseñan la leyenda y la lista: al cambiar de día o de dato se funde; con datos nuevos del mismo día, se actualiza al momento
    property var shown: rep
    property string kind: what
    property bool weekly: week
    onRepChanged: if (!acSw.leaving) { shown = rep; kind = what; weekly = week }
    Swap { id: acSw; target: acD; shift: 18; onSwap: { acT.shown = acT.rep; acT.kind = acT.what; acT.weekly = acT.week; acT.all = false } }
    Item { id: acH; readonly property bool tight: width < acA.width + acB.width + 12
           width: parent.width; height: tight ? Theme.toolH * 2 + 8 : Theme.toolH
           Segmented { id: acA; options: [{ k: "uso", t: qsTr("Uso") }, { k: "avisos", t: qsTr("Notificaciones") }, { k: "consultas", t: qsTr("Consultas") }]; current: acT.what; onPicked: (k) => { if (k !== acT.what) { acT.what = k; acSw.run(0) } } }
           Segmented { id: acB; x: acH.tight ? 0 : parent.width - width - 1; y: acH.tight ? Theme.toolH + 8 : 0; options: [{ k: true, t: qsTr("Semana") }, { k: false, t: qsTr("Día") }]; current: acT.week; onPicked: (k) => { if (k !== acT.week) { acT.week = k; acSw.run(0) } } } }
    Rectangle {
        width: parent.width; height: 262; radius: 12; color: Theme.cardBg
        Row { anchors.right: parent.right; anchors.rightMargin: 10; y: 12; spacing: 6
              ToolBtn { height: 26; iconSize: 15; icon: "pan-start-symbolic"; enabled: acT.back; onClicked: acT.go(-1) }
              ToolBtn { height: 26; iconSize: 15; icon: "pan-end-symbolic"; enabled: acT.ahead; onClicked: acT.go(1) } }
        TextFade { align: Text.AlignLeft; x: 14; y: 13; text: acT.title; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
        Row { id: acN; x: 14; y: 30; spacing: 12
              TextFade { id: acV; text: acT.text(acT.week ? acT.rep.average : acT.rep.total); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 24; font.letterSpacing: Theme.track(24); font.weight: Font.DemiBold }
              SettingsApp.Label { id: acU; visible: acT.weekly; anchors.verticalCenter: parent.verticalCenter; text: qsTr("al día"); color: Theme.textSecondary }
              SettingsApp.UseTrend { visible: acT.week && !!acT.rep.known && !!acT.rep.percent; anchors.verticalCenter: parent.verticalCenter; rep: acT.rep; room: acH.width - 28 - acV.width - acU.width - 24 } }
        UsageChart { x: 14; y: 80; width: parent.width - 24; height: 170; rep: acT.rep; week: acT.week; time: acT.what === "uso"
                     onPicked: (i) => { const d = new Date(acT.rep.from); d.setDate(d.getDate() + i); acT.day = d; acT.week = false; acSw.run(1) } }
    }
    Item {
        width: parent.width; height: acD.height; clip: hAn.running
        Behavior on height { NumberAnimation { id: hAn; duration: Theme.tSlow; easing: Theme.springSmooth } }
        Column {
            id: acD
            width: parent.width; spacing: 10
            // Leyenda: las tres categorías con más tiempo y el resto
            Flow { visible: acT.kind === "uso" && acT.shown.total > 0; x: 10; width: parent.width - 20; spacing: 16; topPadding: 2; bottomPadding: 2
                  Repeater { model: { const c = acT.shown.cats || [], t = acT.shown.top || [], o = []; let rest = 0
                                      for (const x of c) { const i = t.indexOf(x.id); if (i < 0) rest += x.v; else if (x.v >= 60) o.push({ i: i, n: Usage.catName(x.id), v: x.v }) }
                                      if (rest >= 60) o.push({ i: 3, n: qsTr("Otras"), v: rest }); return o.sort((a, b) => a.i - b.i) }
                      Row { required property var modelData; spacing: 7
                            Rectangle { y: 4; width: 9; height: 9; radius: 3; color: inkOf.inks[modelData.i] }
                            Column { spacing: 1; SettingsApp.Label { text: modelData.n; font.pixelSize: 12 } SettingsApp.Label { text: Usage.span(modelData.v); font.pixelSize: 12; color: Theme.textSecondary } } } }
                  UsageChart { id: inkOf; visible: false; width: 0; height: 0 } }
            SettingsApp.Section { visible: acT.shown.total > 0; text: acT.kind === "uso" ? qsTr("Apps más usadas") : acT.kind === "avisos" ? qsTr("Apps que más avisan") : qsTr("Lo primero que abres al volver al equipo") }
            SettingsApp.Group {
                visible: acT.shown.total > 0
                Repeater {
                    model: (acT.shown.apps || []).slice(0, acT.all ? 60 : 8)
                    Rectangle {
                        id: ar
                        required property var modelData
                        required property int index
                        readonly property var lim: { Usage.limits; return Usage.limitFor(modelData.id) }
                        width: parent.width; height: 44; radius: 12; color: Theme.clear
                        Line { visible: ar.index > 0; x: 48; width: parent.width - 58 }
                        UsageIcon { x: 12; anchors.verticalCenter: parent.verticalCenter; app: ar.modelData.id; size: 26 }
                        SettingsApp.Label { x: 48; y: 7; width: parent.width - 220; elide: Text.ElideRight; text: ar.modelData.name || ar.modelData.id }
                        Rectangle { x: 48; y: 28; width: parent.width - 220; height: 5; radius: 2.5; color: Theme.tileFill
                                    Rectangle { width: Math.max(5, parent.width * ar.modelData.v / Math.max(1, acT.shown.apps[0].v)); height: 5; radius: 2.5; color: acT.kind === "uso" ? inkOf.inks[Math.max(0, (acT.shown.top || []).indexOf(ar.modelData.cat)) + ((acT.shown.top || []).indexOf(ar.modelData.cat) < 0 ? 3 : 0)] : inkOf.inks[0] } }
                        SettingsApp.Label { anchors.right: parent.right; anchors.rightMargin: hg.visible ? 48 : 14; anchors.verticalCenter: parent.verticalCenter; text: acT.kind === "uso" ? Usage.span(ar.modelData.v) : ar.modelData.v; color: Theme.textSecondary }
                        Rectangle { id: hg; visible: acT.kind === "uso"; readonly property bool has: !!ar.lim.id; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; width: 26; height: 26; radius: 13; color: hgM.pressed ? Theme.fillPressed : hgM.containsMouse ? Theme.fillHover : Theme.off(Theme.fillHover); Behavior on color { ColorAnimation { duration: Theme.cFast } }
                                    Icon { anchors.centerIn: parent; name: "hourglass-symbolic"; size: 16; color: hg.has ? Theme.accent : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                                    MouseArea { id: hgM; anchors.fill: parent; hoverEnabled: true; onClicked: win.useSheet.guard(() => win.useSheet.limit(hg.has ? ar.lim : { apps: [ar.modelData.id], cats: [], min: [60] })) }
                                    Tip { text: hg.has ? qsTr("Cambiar su límite") : qsTr("Ponerle un límite") }
                                    KeyFocus { radius: 13; name: hg.has ? qsTr("Cambiar su límite") : qsTr("Ponerle un límite"); onPress: hgM.clicked(null) } }
                    }
                }
            }
            SettingsApp.SmallBtn { visible: (acT.shown.apps || []).length > 8; anchors.horizontalCenter: parent.horizontalCenter; text: acT.all ? qsTr("Ver menos") : qsTr("Ver todas"); onClicked: acT.all = !acT.all }
            EmptyState { shown: !(acT.shown.total > 0); width: parent.width; height: 170; icon: "hourglass-symbolic"; title: Usage.on ? qsTr("Todavía no hay nada") : qsTr("Tiempo de uso está desactivado"); note: Usage.on ? qsTr("Aquí aparecerá lo que uses en este equipo.") : "" }
        }
    }
}
