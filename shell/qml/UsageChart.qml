import QtQuick
import BCShell

// Gráfica de Tiempo de uso, como la de macOS: barras apiladas por días o por horas, con las tres categorías que más pesan en
// color y el resto en gris. Las barras crecen y cambian con muelle; al pasar por encima, el detalle. Un clic en un día lo abre.
Item {
    id: c
    property var rep: ({})             // Usage.report(…)
    property bool week: true
    property bool time: true           // segundos; si no, veces
    property bool small: false         // tarjeta de resumen: sin detalle ni clic
    signal picked(int i)
    readonly property var inks: [Theme.tone("#0A84FF", "#007AFF"), Theme.tone("#1FAFC8", "#00A3B8"), Theme.tone("#E47A16", "#F08200"), Theme.tone("#5E5E63", "#B9B9BF")]
    readonly property int n: week ? 7 : 24
    readonly property var bars: rep.bars || []
    // Tope de la escala: un número redondo por encima de la barra más alta
    readonly property real peak: { const m = rep.max || 0; if (time && !week) return 3600
        const steps = time ? [3600, 7200, 14400, 21600, 28800, 43200, 57600, 86400] : [4, 10, 20, 40, 60, 100, 200, 400, 1000, 2000, 10000]
        for (const s of steps) if (m <= s) return s; return m }
    property real scale_: peak; Behavior on scale_ { enabled: c.visible && c.live; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
    property bool live: false
    Component.onCompleted: Qt.callLater(() => { live = true })
    function tick(v) { return !time ? String(v) : v === 0 ? "0" : v < 3600 ? qsTr("%1 min").arg(v / 60) : qsTr("%1 h").arg(v / 3600) }
    readonly property real plotW: Math.max(0, width - 46)
    readonly property real plotH: height - 22
    implicitHeight: 170

    // Rejilla y escala, a la derecha
    Repeater { model: 3
        Item { required property int index; y: Math.round(c.plotH * index / 2); width: c.width
               Rectangle { width: c.plotW; height: 1; color: Theme.separator }
               TextFade { x: c.plotW + 8; y: index === 2 ? -height + 3 : -6; width: implicitWidth; height: implicitHeight; align: Text.AlignLeft; text: c.tick(c.peak * (2 - index) / 2); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 } } }
    Repeater { model: c.week ? 0 : 4
        Item { required property int index; x: Math.round(c.plotW * index / 4)
               Rectangle { width: 1; height: c.plotH + 16; color: Theme.separator }
               Text { x: 5; y: c.plotH + 5; text: String(index * 6).padStart(2, "0"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 } } }
    Repeater {
        id: rp
        model: c.n
        Item {
            id: b
            required property int index
            readonly property var raw: c.bars[index] || ({ total: 0, parts: [0, 0, 0, 0] })
            readonly property var d: c.time ? raw : ({ total: raw.total, parts: [raw.total, 0, 0, 0] })      // avisos y consultas: un solo color
            readonly property bool now: c.rep.today === index
            // El tramo más alto con algo: el que lleva las esquinas redondas
            readonly property int last: { for (let i = 3; i >= 0; i--) if (d.parts[i] > 0) return i; return -1 }
            x: c.plotW * index / c.n; width: c.plotW / c.n; height: c.plotH
            readonly property real bw: Math.min(24, Math.round(width * 0.62))
            Repeater {
                model: 4
                Item {
                    id: sg
                    required property int index
                    readonly property real under: { let u = 0; for (let i = 0; i < index; i++) u += b.d.parts[i]; return u }
                    readonly property real v: b.d.parts[index] || 0
                    property real a: under; property real h: v
                    Behavior on a { enabled: c.live && c.visible; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
                    Behavior on h { enabled: c.live && c.visible; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
                    readonly property real y0: Math.round(c.plotH * (1 - Math.max(0, a) / c.scale_)); readonly property real y1: Math.round(c.plotH * (1 - Math.max(0, a + h) / c.scale_))
                    // Dos píxeles de aire entre tramos
                    readonly property real cut: a > 0.5 ? 2 : 0
                    x: Math.round((b.width - b.bw) / 2); y: y1; width: b.bw; height: Math.max(0, y0 - y1 - cut); clip: true; visible: height > 0
                    opacity: c.hot === -1 || c.hot === b.index ? 1 : 0.45; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                    Rectangle { width: parent.width; height: parent.height + (sg.index === b.last ? radius : 0); radius: sg.index === b.last ? Math.min(4, b.bw / 3) : 0
                                color: c.inks[sg.index] }
                }
            }
            Text { visible: c.week; anchors.horizontalCenter: parent.horizontalCenter; y: c.plotH + 5; color: b.now ? Theme.textPrimary : Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: b.now ? Font.Bold : Font.Normal
                   text: { if (!c.rep.from) return ""; const t = new Date(c.rep.from); t.setDate(t.getDate() + b.index); return Qt.locale(AppConfig.language).dayName(t.getDay(), Locale.NarrowFormat).toUpperCase() } }
        }
    }
    // Media de la semana
    Item {
        id: avg
        property real at: c.rep.average || 0; Behavior on at { enabled: c.live && c.visible; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
        y: Math.round(c.plotH * (1 - at / c.scale_)); width: c.width; opacity: c.week && at > 0 ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        Row { clip: true; width: c.plotW; spacing: 4; Repeater { model: c.week ? Math.max(0, Math.ceil(c.plotW / 10)) : 0; Rectangle { width: 6; height: 1.5; color: avT.color } } }
        Rectangle { x: c.plotW + 4; y: -8; width: Math.ceil(avT.implicitWidth) + 8; height: 16; color: Theme.cardBg
                    Text { id: avT; x: 4; anchors.verticalCenter: parent.verticalCenter; text: qsTr("media"); color: Theme.tone(Theme.green, "#248A3D"); font.family: Theme.fontFamily; font.pixelSize: 11 } }
    }
    // Detalle de la barra que hay bajo el puntero
    property int hot: -1
    MouseArea {
        width: c.plotW; height: c.plotH + 20; enabled: !c.small; hoverEnabled: true
        function at(x) { const i = Math.floor(x / (c.plotW / c.n)); return i >= 0 && i < c.n && c.bars[i] && c.bars[i].total > 0 ? i : -1 }
        onPositionChanged: (m) => c.hot = at(m.x); onExited: c.hot = -1
        onClicked: (m) => { const i = at(m.x); if (i >= 0 && c.week) { c.hot = -1; c.picked(i) } }
    }
    Rectangle {
        id: tip
        property int i: 0
        Connections { target: c; function onHotChanged() { if (c.hot >= 0) tip.i = c.hot } }
        readonly property var d: c.bars[i] || ({ total: 0, parts: [0, 0, 0, 0] })
        z: 5; width: tc.width + 24; height: Math.ceil(tc.height) + 18; radius: 10; color: Theme.tone("#2C2C2E", "white"); border.width: 1; border.color: Theme.hairline
        x: Math.max(0, Math.min(c.width - width, c.plotW * (i + 0.5) / c.n - width / 2)); y: Math.max(-14, c.plotH * (1 - d.total / c.scale_) - height - 8)
        opacity: c.hot >= 0 ? 1 : 0; visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        Behavior on x { enabled: tip.opacity > 0.5; NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
        Behavior on y { enabled: tip.opacity > 0.5; NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
        Column {
            id: tc
            x: 12; y: 9; spacing: 3
            Text { color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11
                   text: { if (!c.week) return Theme.hour(String(tip.i).padStart(2, "0") + ":00") + " – " + Theme.hour(String((tip.i + 1) % 24).padStart(2, "0") + ":00"); if (!c.rep.from) return ""; const t = new Date(c.rep.from); t.setDate(t.getDate() + tip.i); return t.toLocaleDateString(Qt.locale(AppConfig.language), Theme.dfmt("dddd, d 'de' MMMM")) } }
            Text { text: c.time ? Usage.span(tip.d.total) : String(tip.d.total); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.DemiBold }
            Repeater { model: c.time ? 4 : 0
                Row { id: tr; required property int index; visible: (tip.d.parts[index] || 0) >= 60; spacing: 6
                      Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 8; height: 8; radius: 2.5; color: c.inks[tr.index] }
                      Text { text: tr.index === 3 ? qsTr("Otras") : c.rep.top && c.rep.top[tr.index] ? Usage.catName(c.rep.top[tr.index]) : ""; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11 }
                      Text { text: Usage.span(tip.d.parts[tr.index] || 0); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 } } }
        }
    }
}
