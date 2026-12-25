import QtQuick
import BCShell

// Detalles de un recordatorio (el botón «i»), como en macOS: notas, dirección, fecha, hora, repetición, aviso previo,
// prioridad, indicador y lista. Cada cambio se guarda al momento; los textos, al cerrar.
//   ReminderInfo { id: info }   …   info.edit(item, id)
Popover {
    id: pop
    property string rid: ""
    readonly property var r: { Reminders.items; return rid === "" ? ({}) : Reminders.get(rid) }
    readonly property var loc: Qt.locale(AppConfig.language)
    property string todayKey: ""
    function edit(item, id) { rid = id; const x = Reminders.get(id); tIn.text = x.title || ""; notes.text = x.notes || ""; url.text = x.url || ""; show(item); notes.forceActiveFocus(); notes.cursorPosition = notes.text.length }
    function put(c) { Reminders.change(rid, c) }
    onClosed: {
        const x = Reminders.get(rid); if (!x.id) return
        const c = {}; if (tIn.text.trim() !== "" && tIn.text.trim() !== x.title) c.title = tIn.text.trim()
        if (notes.text.trim() !== (x.notes || "")) c.notes = notes.text.trim(); if (url.text.trim() !== (x.url || "")) c.url = url.text.trim()
        for (const k in c) { put(c); return }
    }
    function two(n) { return ("0" + n).slice(-2) }
    readonly property var warnSet: [5, 10, 15, 30, 60, 120, 1440, 2880, 10080]
    function warnText(m) { return m < 60 ? qsTr("%n minuto(s) antes", "", m) : m < 1440 ? qsTr("%n hora(s) antes", "", Math.round(m / 60)) : m < 10080 ? qsTr("%n día(s) antes", "", Math.round(m / 1440)) : qsTr("1 semana antes") }
    readonly property int warn: { const l = (r.alarms || []).map(Number).filter(x => x > 0); return l.length ? l[0] : 0 }
    readonly property var presets: [["", qsTr("Nunca")], ["FREQ=DAILY", qsTr("Cada día")], ["FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR", qsTr("Entre semana")], ["FREQ=WEEKLY", qsTr("Cada semana")], ["FREQ=WEEKLY;INTERVAL=2", qsTr("Cada dos semanas")], ["FREQ=MONTHLY", qsTr("Cada mes")], ["FREQ=MONTHLY;INTERVAL=3", qsTr("Cada tres meses")], ["FREQ=YEARLY", qsTr("Cada año")]]
    component T: Text { color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
    component R: Item {
        id: rr
        property string label
        default property alias inside: cell.data
        width: parent.width; height: 28
        T { width: 86; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignRight; text: rr.label; color: Theme.textSecondary; font.pixelSize: 12; elide: Text.ElideRight }
        Row { id: cell; x: 94; height: parent.height; spacing: 6 }
    }
    padding: 14
    Column {
        id: page
        width: 312; spacing: 2
        TextInput { id: tIn; cursorDelegate: TextCursor {} width: parent.width; height: 26; clip: true; verticalAlignment: TextInput.AlignVCenter; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 17; font.weight: Font.Bold
                    selectionColor: Theme.textSelection; selectedTextColor: Theme.textPrimary; selectByMouse: true; onAccepted: pop.hide(); Keys.onEscapePressed: pop.hide() }
        Flickable {
            id: nf
            width: parent.width; height: Math.min(96, Math.max(24, notes.contentHeight + 6)); contentHeight: notes.contentHeight + 6; clip: contentHeight > height; boundsBehavior: Flickable.StopAtBounds
            TextEdit {
                id: notes
                y: 4; width: nf.width; wrapMode: TextEdit.Wrap; textFormat: TextEdit.PlainText; activeFocusOnTab: true; cursorDelegate: TextCursor {}
                color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; selectionColor: Theme.textSelection; selectedTextColor: Theme.textPrimary; selectByMouse: true
                Keys.onEscapePressed: pop.hide()
                Keys.onTabPressed: (e) => { url.forceActiveFocus(); e.accepted = true }
                onCursorRectangleChanged: { const r = cursorRectangle; if (r.y < nf.contentY) nf.contentY = r.y; else if (r.y + r.height + 6 > nf.contentY + nf.height) nf.contentY = r.y + r.height + 6 - nf.height }
                T { visible: notes.text === ""; text: qsTr("Añadir notas"); color: Theme.textSecondary }
            }
        }
        Item {
            width: parent.width; height: 24
            TextInput { id: url; cursorDelegate: TextCursor {} width: parent.width - 28; height: parent.height; verticalAlignment: TextInput.AlignVCenter; clip: true; activeFocusOnTab: true; color: pop.link !== "" ? Theme.accent : Theme.textPrimary; Behavior on color { ColorAnimation { duration: Theme.tPress } } font.family: Theme.fontFamily; font.pixelSize: 13
                        selectionColor: Theme.textSelection; selectByMouse: true; onAccepted: pop.hide(); Keys.onEscapePressed: pop.hide()
                        T { visible: url.text === ""; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Añadir una dirección web"); color: Theme.textSecondary } }
            Icon { visible: pop.link !== ""; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; name: "go-next-symbolic"; size: 14; color: Theme.accent
                   MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: Quick.open(pop.link) } }
        }
        Item { width: 1; height: 5 }
        Line { width: parent.width }
        Item { width: 1; height: 5 }
        R { label: qsTr("fecha")
            Switch { anchors.verticalCenter: parent.verticalCenter; scale: 0.86; transformOrigin: Item.Left; on: !!pop.r.due; onToggled: (v) => pop.put(v ? { due: pop.todayKey } : { due: "", time: "", rrule: "", alarms: [] }) }
            WhenField { visible: opacity > 0; opacity: pop.r.due ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } anchors.verticalCenter: parent.verticalCenter; value: pop.r.due || pop.todayKey; onEdited: (v) => pop.put({ due: v }) } }
        R { label: qsTr("hora")
            Switch { anchors.verticalCenter: parent.verticalCenter; scale: 0.86; transformOrigin: Item.Left; on: !!pop.r.time
                     onToggled: (v) => { if (!v) { pop.put({ time: "" }); return } const h = Math.min(23, new Date().getHours() + 1); pop.put(pop.r.due ? { time: pop.two(h) + ":00" } : { due: pop.todayKey, time: pop.two(h) + ":00" }) } }
            WhenField { visible: opacity > 0; opacity: pop.r.time ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } time: true; anchors.verticalCenter: parent.verticalCenter; value: pop.r.time || "10:00"; onEdited: (v) => pop.put({ time: v }) } }
        Desplegable {
            open: !!pop.r.due; gap: 2
            R { label: qsTr("repetir")
                Pick { anchors.verticalCenter: parent.verticalCenter; plain: true; maxWidth: 216; current: pop.r.rrule || ""; text: { for (const p of pop.presets) if (p[0] === current) return p[1]; return Agenda.ruleText(current) }
                       options: pop.presets.map(p => ({ k: p[0], t: p[1] })); onPicked: (k) => pop.put({ rrule: k }) } }
            R { label: qsTr("aviso previo")
                Pick { anchors.verticalCenter: parent.verticalCenter; plain: true; current: pop.warn ? String(pop.warn) : ""
                       options: [{ k: "", t: qsTr("Ninguno") }, { sep: true }].concat((pop.warn && pop.warnSet.indexOf(pop.warn) < 0 ? [pop.warn] : []).concat(pop.warnSet).map(m => ({ k: String(m), t: pop.warnText(m) }))); onPicked: (k) => pop.put({ alarms: k === "" ? [] : [parseInt(k)] }) } }
        }
        Item { width: 1; height: 5 }
        Line { width: parent.width }
        Item { width: 1; height: 5 }
        R { label: qsTr("indicador")
            Switch { anchors.verticalCenter: parent.verticalCenter; scale: 0.86; transformOrigin: Item.Left; on: pop.r.flag === true; onToggled: (v) => pop.put({ flag: v }) } }
        R { label: qsTr("prioridad")
            Pick { anchors.verticalCenter: parent.verticalCenter; plain: true; readonly property int p: pop.r.prio || 0; current: p === 0 ? "" : p < 5 ? "1" : p === 5 ? "5" : "9"
                   options: [{ k: "", t: qsTr("Ninguna") }, { sep: true }, { k: "9", t: qsTr("Baja") }, { k: "5", t: qsTr("Media") }, { k: "1", t: qsTr("Alta") }]; onPicked: (k) => pop.put({ prio: k === "" ? 0 : parseInt(k) }) } }
        R { label: qsTr("lista")
            Pick { anchors.verticalCenter: parent.verticalCenter; plain: true; maxWidth: 216; current: pop.r.list || ""; options: { const o = []; for (const l of Reminders.lists) o.push({ k: l.id, t: l.name, dot: l.color }); return o } onPicked: (k) => pop.put({ list: k }) } }
    }
    readonly property string link: { const u = url.text.trim(); return /^https?:\/\/\S+$/i.test(u) ? u : /^[\w-]+(\.[\w-]+)+(\/\S*)?$/.test(u) ? "https://" + u : "" }
}
