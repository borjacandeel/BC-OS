import QtQuick
import BCShell

// Campo de fecha o de hora como los de macOS: cada parte se elige con un clic y se escribe, o se cambia con ↑ ↓; ← → pasa
// de una a otra. En las fechas, además, se abre un calendario pequeño.
//   WhenField { value: "2026-12-24"; onEdited: (v) => … }      WhenField { time: true; value: "09:30" }
FocusScope {
    id: w
    property bool time: false
    property string value: ""
    property string from: ""            // fecha más pronta que se puede elegir
    property int step: 5                // minutos por cada ↑ ↓
    property string typed: ""
    property int at: 0
    signal edited(string v)
    readonly property var loc: Qt.locale(AppConfig.language)
    readonly property bool h24: Settings.clock24
    readonly property var parts: time ? (h24 ? ["h", "m"] : ["h", "m", "a"]) : /^\W*M/.test(loc.dateFormat(Locale.ShortFormat)) ? ["M", "d", "y"] : ["d", "M", "y"]
    readonly property var num: time ? { h: parseInt(value.slice(0, 2)) || 0, m: parseInt(value.slice(3, 5)) || 0 } : { y: parseInt(value.slice(0, 4)) || 2026, M: parseInt(value.slice(5, 7)) || 1, d: parseInt(value.slice(8, 10)) || 1 }
    function two(n) { return ("0" + n).slice(-2) }
    function show(p) {
        if (typed !== "" && parts[at] === p) return typed
        if (p === "a") return Theme.english ? (num.h < 12 ? "AM" : "PM") : num.h < 12 ? "a. m." : "p. m."
        if (p === "h" && !h24) return String(num.h % 12 || 12)
        return p === "y" ? String(num.y) : two(num[p])
    }
    function put(o) {
        let v
        if (time) v = two(o.h) + ":" + two(o.m)
        else { const last = new Date(o.y, o.M, 0).getDate(); v = ("000" + o.y).slice(-4) + "-" + two(o.M) + "-" + two(Math.max(1, Math.min(last, o.d))); if (from !== "" && v < from) v = from }
        if (v !== value) { value = v; edited(v) }
    }
    function bump(n) {
        flush(); const p = parts[at], o = Object.assign({}, num)
        if (p === "h") o.h = (o.h + n + 24) % 24
        else if (p === "a") o.h = (o.h + 12) % 24
        else if (p === "m") { const t = o.h * 60 + (n > 0 ? Math.floor(o.m / step) * step + step : Math.ceil(o.m / step) * step - step), k = (t + 1440) % 1440; o.h = Math.floor(k / 60); o.m = k % 60 }
        else if (p === "y") o.y = Math.max(1900, Math.min(2200, o.y + n))
        else if (p === "M") { o.M += n; if (o.M < 1) { o.M = 12; o.y-- } else if (o.M > 12) { o.M = 1; o.y++ } }
        else { const d = new Date(o.y, o.M - 1, o.d + n); o.y = d.getFullYear(); o.M = d.getMonth() + 1; o.d = d.getDate() }
        put(o)
    }
    function digit(c) {
        const p = parts[at]; if (p === "a") return
        const max = p === "h" ? (h24 ? 23 : 12) : p === "m" ? 59 : p === "d" ? 31 : p === "M" ? 12 : 2200
        let t = typed + c; if (parseInt(t) > max) t = c
        typed = t
        if (t.length >= (p === "y" ? 4 : 2) || (p !== "y" && parseInt(t) * 10 > max)) { flush(); if (at < parts.length - 1) at++ }
    }
    function flush() {
        if (typed === "") return
        const p = parts[at], o = Object.assign({}, num); let n = parseInt(typed); typed = ""
        if (p === "y") { if (n < 100) n += 2000; if (n < 1900) return }
        else if (p === "h" && !h24) n = n % 12 + (o.h >= 12 ? 12 : 0)
        else if ((p === "d" || p === "M") && n < 1) return
        o[p] = n; put(o)
    }
    function pick(i) { flush(); at = i; forceActiveFocus() }
    onActiveFocusChanged: if (!activeFocus) flush(); else if (!ma.pressed && !(cal.item && cal.item.open)) at = 0
    activeFocusOnTab: true
    Keys.onPressed: (e) => {
        if (e.key === Qt.Key_Up) bump(1); else if (e.key === Qt.Key_Down) bump(-1)
        else if (e.key === Qt.Key_Left && at > 0) pick(at - 1); else if (e.key === Qt.Key_Right && at < parts.length - 1) pick(at + 1)
        else if (/^[0-9]$/.test(e.text)) digit(e.text)
        else if (/^[:.,\/ -]$/.test(e.text) && at < parts.length - 1) pick(at + 1)
        else if (parts[at] === "a" && /^[aApP]$/.test(e.text)) { const o = Object.assign({}, num); o.h = o.h % 12 + (/p/i.test(e.text) ? 12 : 0); put(o) }
        else if (e.key === Qt.Key_Backspace) typed = typed.slice(0, -1)
        else { if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) flush(); return }
        e.accepted = true
    }
    Accessible.role: Accessible.SpinBox
    Accessible.name: value
    implicitWidth: row.width + 12; implicitHeight: 24
    opacity: enabled ? 1 : 0.5; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
    Rectangle {
        anchors.fill: parent; radius: 7; color: ma.containsMouse || w.activeFocus ? Theme.fillHover : Theme.off(Theme.fillHover)
        Behavior on color { ColorAnimation { duration: Theme.cPress } }
    }
    Row {
        id: row
        x: 6; height: parent.height
        Repeater {
            model: w.parts
            Row {
                id: pt
                required property string modelData
                required property int index
                height: row.height
                Rectangle {
                    readonly property bool on: w.activeFocus && w.at === pt.index
                    anchors.verticalCenter: parent.verticalCenter; width: Math.ceil(tx.implicitWidth) + 4; height: 18; radius: 4; color: on ? Theme.accent : Theme.off(Theme.accent)
                    Behavior on color { ColorAnimation { duration: Theme.cPress } }
                    TabularText { id: tx; anchors.centerIn: parent; text: w.show(pt.modelData); color: parent.on ? "white" : Theme.textPrimary; Behavior on color { ColorAnimation { duration: Theme.cPress } } font.family: Theme.fontFamily; font.pixelSize: 13 }
                }
                Text { visible: pt.index < w.parts.length - 1; anchors.verticalCenter: parent.verticalCenter; text: w.time ? (w.parts[pt.index + 1] === "a" ? " " : ":") : "/"; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13 }
            }
        }
    }
    MouseArea {
        id: ma
        anchors.fill: parent; hoverEnabled: true
        onPressed: (m) => {
            let best = 0
            for (let i = 0; i < row.children.length; i++) { const c = row.children[i]; if (c.modelData !== undefined && m.x - row.x >= c.x) best = c.index }
            w.pick(best)
        }
        onClicked: if (!w.time) { cal.active = true; cal.item.month = new Date(w.num.y, w.num.M - 1, 1); cal.item.show(w); w.forceActiveFocus() }
    }
    WheelHandler { enabled: w.activeFocus; onWheel: (e) => w.bump(e.angleDelta.y > 0 ? 1 : -1) }
    Loader {
        id: cal
        active: false
        sourceComponent: Popover {
            id: pop
            property date month: new Date()
            z: 1150; padding: 12
            Item {
                width: 196; height: 26 + mm.height
                Text { x: 2; y: 1; text: { const t = pop.month.toLocaleDateString(w.loc, Theme.dfmt("MMMM 'de' yyyy")); return t.charAt(0).toUpperCase() + t.slice(1) } color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold }
                Repeater { model: [-1, 1]
                           Icon { required property int modelData; x: modelData < 0 ? 158 : 180; y: 2; size: 14; name: modelData < 0 ? "pan-start-symbolic" : "pan-end-symbolic"; color: Theme.textSecondary
                                  MouseArea { anchors.fill: parent; anchors.margins: -5; onClicked: { pop.month = new Date(pop.month.getFullYear(), pop.month.getMonth() + parent.modelData, 1); w.forceActiveFocus() } } } }
                MiniMonthItem {
                    id: mm
                    y: 26; width: parent.width; height: 7 * rowHeight; rowHeight: 24
                    readonly property int first: (new Date(pop.month.getFullYear(), pop.month.getMonth(), 1).getDay() + 6) % 7
                    year: pop.month.getFullYear(); month: pop.month.getMonth(); today: w.num.y * 10000 + w.num.M * 100 + w.num.d
                    names: [qsTr("lun"), qsTr("mar"), qsTr("mié"), qsTr("jue"), qsTr("vie"), qsTr("sáb"), qsTr("dom")].map(x => x.charAt(0).toUpperCase())
                    font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium
                    primary: Theme.textPrimary; secondary: Theme.textSecondary; accent: Theme.accent
                    MouseArea { anchors.fill: parent
                                onClicked: (m) => { const r = Math.floor(m.y / 24) - 1, c = Math.floor(m.x * 7 / width); if (r < 0) return
                                                    const d = new Date(mm.year, mm.month, r * 7 + c - mm.first + 1); w.put({ y: d.getFullYear(), M: d.getMonth() + 1, d: d.getDate() }); pop.hide(); w.forceActiveFocus() } }
                }
            }
        }
    }
}
