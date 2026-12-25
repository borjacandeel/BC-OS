import QtQuick
import BCShell

// Ficha de un evento, nuevo o existente (popover con flecha hacia él), como la del Calendario de macOS: título y calendario,
// lugar, fechas, repetición, avisos, dirección web, notas e invitados. Lo cambiado se guarda al cerrarla (Esc lo descarta).
//   EventEditor { id: ed; onSave: (ev, changes) => … }   …   ed.create(item, { date, time, dur, days, cal })   ed.edit(item, ev)
Popover {
    id: ed
    property bool fresh: true           // evento nuevo
    property var ev: ({})               // el evento tal y como estaba
    readonly property bool ro: !fresh && !!ev.readOnly
    property string cal: ""
    property bool allDay: false
    property string d1: ""; property string t1: "10:00"
    property string d2: ""; property string t2: "11:00"
    property var rule: ({})             // partes de la repetición
    property bool custom: false
    property var warn: []               // avisos: minutos antes (negativos: después de medianoche, en los de todo el día)
    property bool drop: false
    property alias titleText: tIn.text
    readonly property int days: Math.max(1, Math.round((day(d2) - day(d1)) / 86400000) + 1)
    readonly property int minutes: Math.max(0, Math.round((day(d2) - day(d1)) / 86400000) * 1440 + mins(t2) - mins(t1))
    readonly property color tint: calOf(cal).color || Theme.blue
    signal save(var ev, var changes)
    signal erase(var ev)
    readonly property var loc: Qt.locale(AppConfig.language)
    function two(n) { return ("0" + n).slice(-2) }
    function mins(t) { return parseInt(t.slice(0, 2)) * 60 + parseInt(t.slice(3, 5)) }
    function hm(m) { m = (m % 1440 + 1440) % 1440; return two(Math.floor(m / 60)) + ":" + two(m % 60) }
    function day(k) { return new Date(k + "T12:00:00") }
    function plus(k, n) { const d = day(k); const e = new Date(d.getFullYear(), d.getMonth(), d.getDate() + n); return e.getFullYear() + "-" + two(e.getMonth() + 1) + "-" + two(e.getDate()) }
    function calOf(id) { return Agenda.calendar(id) }

    // ---- Repetición: «FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,WE» ↔ partes
    function parts(r) { const o = {}; for (const x of (r || "").split(";")) { const i = x.indexOf("="); if (i > 0) o[x.slice(0, i)] = x.slice(i + 1) } return o }
    function ruleOf(o) { const k = ["FREQ", "UNTIL", "COUNT", "INTERVAL"], r = []; for (const x of k) if (o[x] && !(x === "INTERVAL" && o[x] === "1")) r.push(x + "=" + o[x]); for (const x in o) if (k.indexOf(x) < 0 && o[x]) r.push(x + "=" + o[x]); return r.join(";") }
    readonly property string base: { const o = Object.assign({}, rule); delete o.UNTIL; delete o.COUNT; return ruleOf(o) }
    readonly property var dows: ["MO", "TU", "WE", "TH", "FR", "SA", "SU"]
    readonly property var presets: [["", qsTr("Nunca")], ["FREQ=DAILY", qsTr("Cada día")], ["FREQ=WEEKLY", qsTr("Cada semana")], ["FREQ=WEEKLY;INTERVAL=2", qsTr("Cada dos semanas")], ["FREQ=MONTHLY", qsTr("Cada mes")], ["FREQ=YEARLY", qsTr("Cada año")]]
    readonly property string presetText: { for (const p of presets) if (p[0] === base) return p[1]; return "" }
    readonly property bool plain: { for (const p of presets) if (p[0] === base) return true; return false }
    function setRule(o) { rule = o }
    function part(k, v) { const o = Object.assign({}, rule); if (v === "" || v === undefined) delete o[k]; else o[k] = String(v); rule = o }
    function untilDay() { const u = rule.UNTIL || ""; if (u.length < 8) return ""; if (u.indexOf("T") < 0) return u.slice(0, 4) + "-" + u.slice(4, 6) + "-" + u.slice(6, 8)
                          const d = new Date(Date.UTC(+u.slice(0, 4), +u.slice(4, 6) - 1, +u.slice(6, 8), +u.slice(9, 11), +u.slice(11, 13), +u.slice(13, 15))); return d.getFullYear() + "-" + two(d.getMonth() + 1) + "-" + two(d.getDate()) }
    function untilText(k) { return allDay ? k.replace(/-/g, "") : new Date(k + "T23:59:59").toISOString().replace(/[-:]/g, "").replace(/\.\d+/, "") }
    readonly property string endKind: rule.UNTIL ? "dia" : rule.COUNT ? "veces" : ""

    function warnText(m) {
        if (allDay) return m === -540 ? qsTr("El mismo día (9:00)") : m === 900 ? qsTr("1 día antes (9:00)") : m === 2340 ? qsTr("2 días antes (9:00)") : m === 9540 ? qsTr("1 semana antes (9:00)") : qsTr("%n día(s) antes", "", Math.max(1, Math.ceil(m / 1440)))
        return m <= 0 ? qsTr("A la hora del evento") : m < 60 ? qsTr("%n minuto(s) antes", "", m) : m < 1440 ? qsTr("%n hora(s) antes", "", Math.round(m / 60)) : qsTr("%n día(s) antes", "", Math.round(m / 1440))
    }
    readonly property var warnSet: allDay ? [-540, 900, 2340, 9540] : [0, 5, 10, 15, 30, 60, 120, 1440, 2880]
    function warnOpts(m) { const l = warnSet.slice(); if (m !== "" && l.indexOf(m) < 0) l.push(m); return [{ k: "", t: qsTr("Ninguno") }, { sep: true }].concat(l.map(x => ({ k: String(x), t: warnText(x) }))) }
    function setWarn(i, k) { const l = warn.slice(); if (k === "") l.splice(i, 1); else l[i] = parseInt(k); warn = l.filter((x, j) => l.indexOf(x) === j) }

    function fill(o) {
        drop = false; cal = o.cal || ""; tIn.text = o.title || ""; place.text = o.place || ""; url.text = o.url || ""; notes.text = o.notes || ""
        allDay = !o.time; d1 = o.date; t1 = o.time || "10:00"
        if (allDay) { d2 = plus(d1, (o.days || 1) - 1); t2 = "11:00" } else { const e = mins(t1) + (o.dur === undefined ? 60 : o.dur); d2 = plus(d1, Math.floor(e / 1440)); t2 = hm(e) }
        rule = parts(o.rrule); custom = !plain; warn = (o.alarms || []).map(Number)
    }
    function create(item, o) { fresh = true; ev = o; fill(o); show(item); tIn.input.forceActiveFocus() }
    function edit(item, e) { fresh = false; ev = e; fill(e); show(item); if (!ro) { tIn.input.forceActiveFocus(); tIn.input.cursorPosition = tIn.text.length } }
    function setAll(on) { allDay = on; warn = []; if (!on && d1 === d2 && mins(t2) <= mins(t1)) t2 = hm(mins(t1) + 60); if (rule.UNTIL) { const u = untilDay(); part("UNTIL", untilText(u)) } }
    function setStart(d, t) { const len = minutes, n = days; if (allDay) { d1 = d; d2 = plus(d, n - 1); return } d1 = d; t1 = t; const e = mins(t) + len; d2 = plus(d, Math.floor(e / 1440)); t2 = hm(e) }
    function setEnd(d, t) { if (d < d1) d = d1; d2 = d; t2 = t; if (!allDay && d1 === d2 && mins(t2) < mins(t1)) d2 = plus(d2, 1) }
    // Solo lo que ha cambiado
    function changes() {
        const n = { title: tIn.text.trim(), place: place.text.trim(), url: url.text.trim(), notes: notes.text.trim(), date: d1, time: allDay ? "" : t1, rrule: ruleOf(rule) }
        const o = { title: ev.title || "", place: ev.place || "", url: ev.url || "", notes: (ev.notes || "").trim(), date: ev.date, time: ev.time || "", rrule: ruleOf(parts(ev.rrule)) }, c = {}
        for (const k in n) if (fresh || n[k] !== o[k]) c[k] = n[k]
        if (allDay) { if (fresh || days !== (ev.days || 1) || ev.time) c.days = days } else if (fresh || minutes !== (ev.dur === undefined ? 60 : ev.dur) || !ev.time) c.dur = minutes
        if (fresh || cal !== ev.cal) c.cal = cal
        if (fresh ? warn.length : JSON.stringify(warn) !== JSON.stringify((ev.alarms || []).map(Number))) c.alarms = warn
        return c
    }
    onClosed: { if (drop || ro || tIn.text.trim() === "") return; const c = changes(); for (const k in c) { save(ev, c); return } }

    component T: Text { color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
    component Field: Item {
        id: fd
        property alias text: fi.text
        property string hint
        property alias input: fi
        width: parent.width; height: 24; opacity: 1
        TextInput { id: fi; cursorDelegate: TextCursor {} anchors.fill: parent; verticalAlignment: TextInput.AlignVCenter; clip: true; readOnly: ed.ro; activeFocusOnTab: true
                    color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; selectionColor: Theme.textSelection; selectedTextColor: Theme.textPrimary; selectByMouse: true
                    onAccepted: ed.hide(); Keys.onEscapePressed: { ed.drop = true; ed.hide() } }
        T { visible: fi.text === ""; anchors.verticalCenter: parent.verticalCenter; text: fd.hint; color: Theme.textSecondary; font: fi.font }
    }
    component R: Item {
        id: rr
        property string label
        default property alias inside: cell.data
        width: parent.width; height: 27
        T { width: 76; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignRight; text: rr.label; color: Theme.textSecondary; font.pixelSize: 12; elide: Text.ElideRight }
        Row { id: cell; x: 84; height: parent.height; spacing: 4 }
    }
    component Small: Rectangle {
        id: sm
        property string text
        property bool on: false
        signal clicked()
        width: 24; height: 24; radius: 12; color: on ? Theme.accent : smM.containsMouse ? Theme.fillHover : Theme.off(Theme.fillHover)
        Behavior on color { ColorAnimation { duration: Theme.tFast } }
        T { anchors.centerIn: parent; text: sm.text; font.pixelSize: 11; font.weight: Font.DemiBold; color: sm.on ? "white" : Theme.textPrimary; Behavior on color { ColorAnimation { duration: Theme.tPress } } }
        MouseArea { id: smM; anchors.fill: parent; hoverEnabled: true; onClicked: sm.clicked() }
        KeyFocus { role: Accessible.CheckBox; on: sm.on; name: sm.text; onPress: sm.clicked() }
    }
    padding: 14
    Column {
        id: page
        width: 312; spacing: 2
        Keys.onEscapePressed: { ed.drop = true; ed.hide() }
        Item {
            width: parent.width; height: 28
            Field { id: tIn; width: parent.width - 48; height: 28; hint: qsTr("Evento nuevo"); input.font.pixelSize: 17; input.font.weight: Font.Bold }
            Pick { anchors.right: parent.right; anchors.rightMargin: -4; anchors.verticalCenter: parent.verticalCenter; small: true; plain: true; enabled: !ed.ro; current: ed.cal; dot: ed.tint
                   options: { const o = Agenda.calendars.filter(c => !c.ro).map(c => ({ k: c.id, t: c.name, dot: c.color })); return o }
                   onPicked: (k) => ed.cal = k }
        }
        Field { id: place; visible: !ed.ro || text !== ""; hint: qsTr("Añadir lugar") }
        Item { width: 1; height: 5 }
        Line { width: parent.width }
        Item { width: 1; height: 5 }
        R { label: qsTr("todo el día"); visible: !ed.ro || ed.allDay; enabled: !ed.ro
            Switch { anchors.verticalCenter: parent.verticalCenter; scale: 0.86; transformOrigin: Item.Left; on: ed.allDay; onToggled: (v) => ed.setAll(v) } }
        R { label: qsTr("empieza")
            WhenField { anchors.verticalCenter: parent.verticalCenter; enabled: !ed.ro; value: ed.d1; onEdited: (v) => ed.setStart(v, ed.t1) }
            WhenField { anchors.verticalCenter: parent.verticalCenter; visible: opacity > 0; opacity: ed.allDay ? 0 : ed.ro ? 0.5 : 1; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                        enabled: !ed.ro && !ed.allDay; time: true; value: ed.t1; onEdited: (v) => ed.setStart(ed.d1, v) } }
        R { label: qsTr("acaba")
            WhenField { anchors.verticalCenter: parent.verticalCenter; enabled: !ed.ro; value: ed.d2; from: ed.d1; onEdited: (v) => ed.setEnd(v, ed.t2) }
            WhenField { anchors.verticalCenter: parent.verticalCenter; visible: opacity > 0; opacity: ed.allDay ? 0 : ed.ro ? 0.5 : 1; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                        enabled: !ed.ro && !ed.allDay; time: true; value: ed.t2; onEdited: (v) => ed.setEnd(ed.d2, v) } }
        R { label: qsTr("repetir"); visible: !ed.ro || ed.base !== ""; enabled: !ed.ro
            Pick { anchors.verticalCenter: parent.verticalCenter; plain: true; maxWidth: 226; current: ed.custom ? "*" : ed.base; text: ed.custom && ed.base !== "" ? Agenda.ruleText(ed.base) : ed.custom ? qsTr("Personalizada") : ed.presetText
                   options: ed.presets.slice(0, 1).concat([null], ed.presets.slice(1), [null]).map(p => p ? { k: p[0], t: p[1] } : { sep: true }).concat([{ k: "*", t: qsTr("Personalizar…") }])
                   onPicked: (k) => { if (k === "*") { ed.custom = true; if (ed.base === "") ed.setRule({ FREQ: "WEEKLY", BYDAY: ed.dows[(ed.day(ed.d1).getDay() + 6) % 7] }); return }
                                      const o = ed.parts(k); if (k !== "") { if (ed.rule.UNTIL) o.UNTIL = ed.rule.UNTIL; if (ed.rule.COUNT) o.COUNT = ed.rule.COUNT } ed.custom = false; ed.setRule(o) } } }
        // Repetición a medida
        R { label: ""; visible: ed.custom && !ed.ro; height: 30
            T { anchors.verticalCenter: parent.verticalCenter; text: qsTr("cada"); rightPadding: 2 }
            Stepper { anchors.verticalCenter: parent.verticalCenter; fieldWidth: 34; from: 1; to: 99; value: parseInt(ed.rule.INTERVAL || "1"); onEdited: (v) => ed.part("INTERVAL", v > 1 ? v : "") }
            Pick { anchors.verticalCenter: parent.verticalCenter; plain: true; current: ed.rule.FREQ || ""
                   options: [{ k: "DAILY", t: qsTr("días") }, { k: "WEEKLY", t: qsTr("semanas") }, { k: "MONTHLY", t: qsTr("meses") }, { k: "YEARLY", t: qsTr("años") }]
                   onPicked: (k) => { const o = { FREQ: k }; for (const x of ["INTERVAL", "UNTIL", "COUNT"]) if (ed.rule[x]) o[x] = ed.rule[x]; ed.setRule(o) } } }
        Row {
            visible: ed.custom && !ed.ro && ed.rule.FREQ === "WEEKLY"; x: 84; height: 30; spacing: 5
            Repeater { model: 7
                       Small { required property int index; anchors.verticalCenter: parent.verticalCenter
                               readonly property string k: ed.dows[index]
                               readonly property var set: (ed.rule.BYDAY || "").split(",").filter(x => x)
                               text: Theme.weekInitials[index]
                               on: set.length ? set.indexOf(k) >= 0 : (ed.day(ed.d1).getDay() + 6) % 7 === index
                               onClicked: { let l = set.length ? set.slice() : [ed.dows[(ed.day(ed.d1).getDay() + 6) % 7]]; if (l.indexOf(k) < 0) l.push(k); else if (l.length > 1) l = l.filter(x => x !== k); ed.part("BYDAY", ed.dows.filter(x => l.indexOf(x) >= 0).join(",")) } } }
        }
        R { label: ""; visible: ed.custom && !ed.ro && ed.rule.FREQ === "MONTHLY"; height: 30
            Pick { anchors.verticalCenter: parent.verticalCenter; plain: true; maxWidth: 224
                   readonly property var d: ed.d1 === "" ? new Date() : ed.day(ed.d1)
                   readonly property int nth: Math.ceil(d.getDate() / 7)
                   current: ed.rule.BYDAY ? "dow" : "day"
                   options: [{ k: "day", t: qsTr("el día %1").arg(d.getDate()) }, { k: "dow", t: [qsTr("el primer %1"), qsTr("el segundo %1"), qsTr("el tercer %1"), qsTr("el cuarto %1"), qsTr("el último %1")][nth - 1].arg(d.toLocaleDateString(ed.loc, "dddd")) }]
                   onPicked: (k) => ed.part("BYDAY", k === "dow" ? (nth > 4 ? -1 : nth) + ed.dows[(d.getDay() + 6) % 7] : "") } }
        R { label: qsTr("finalizar"); visible: ed.base !== "" && (!ed.ro || ed.endKind !== ""); enabled: !ed.ro
            Pick { anchors.verticalCenter: parent.verticalCenter; plain: true; current: ed.endKind; options: [{ k: "", t: qsTr("Nunca") }, { k: "dia", t: qsTr("El día") }, { k: "veces", t: qsTr("Tras") }]
                   onPicked: (k) => { const o = Object.assign({}, ed.rule); delete o.UNTIL; delete o.COUNT; if (k === "dia") o.UNTIL = ed.untilText(ed.plus(ed.d1, ed.rule.FREQ === "DAILY" ? 7 : ed.rule.FREQ === "WEEKLY" ? 56 : 365)); if (k === "veces") o.COUNT = "10"; ed.setRule(o) } }
            WhenField { visible: ed.endKind === "dia"; anchors.verticalCenter: parent.verticalCenter; value: ed.untilDay(); from: ed.d1; onEdited: (v) => ed.part("UNTIL", ed.untilText(v)) }
            Stepper { visible: ed.endKind === "veces"; anchors.verticalCenter: parent.verticalCenter; fieldWidth: 38; from: 1; to: 999; value: parseInt(ed.rule.COUNT || "1"); onEdited: (v) => ed.part("COUNT", v) }
            T { visible: ed.endKind === "veces"; anchors.verticalCenter: parent.verticalCenter; text: qsTr("veces"); leftPadding: 2 } }
        Repeater {
            model: Math.max(ed.ro ? 0 : 1, ed.warn.length)
            R { id: wr; required property int index; label: index === 0 ? qsTr("aviso") : ""; enabled: !ed.ro
                readonly property var m: index < ed.warn.length ? ed.warn[index] : ""
                Pick { anchors.verticalCenter: parent.verticalCenter; plain: true; current: String(wr.m); options: ed.warnOpts(wr.m); onPicked: (k) => ed.setWarn(wr.index, k) }
                Small { visible: !ed.ro && wr.index === ed.warn.length - 1 && ed.warn.length < 3; anchors.verticalCenter: parent.verticalCenter; text: ""
                        Icon { anchors.centerIn: parent; name: "list-add-symbolic"; size: 13; color: Theme.textSecondary }
                        onClicked: ed.warn = ed.warn.concat([ed.warnSet.find(x => ed.warn.indexOf(x) < 0)]) } } }
        Item { width: 1; height: 5 }
        Line { width: parent.width }
        Item { width: 1; height: 5 }
        Item {
            visible: !ed.ro || url.text !== ""; width: parent.width; height: 24
            Field { id: url; width: parent.width - 28; hint: qsTr("Añadir una dirección web"); input.color: ed.link !== "" ? Theme.accent : Theme.textPrimary }
            Icon { visible: ed.link !== ""; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; name: "go-next-symbolic"; size: 14; color: Theme.accent
                   MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: Quick.open(ed.link) } }
        }
        Flickable {
            id: nf
            visible: !ed.ro || notes.text !== ""; width: parent.width; height: Math.min(96, Math.max(24, notes.contentHeight + 6)); contentHeight: notes.contentHeight + 6; clip: contentHeight > height; boundsBehavior: Flickable.StopAtBounds
            TextEdit {
                id: notes
                y: 4; width: nf.width; wrapMode: TextEdit.Wrap; textFormat: TextEdit.PlainText; readOnly: ed.ro; activeFocusOnTab: true; cursorDelegate: TextCursor {}
                color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; selectionColor: Theme.textSelection; selectedTextColor: Theme.textPrimary; selectByMouse: true
                Keys.onEscapePressed: { ed.drop = true; ed.hide() }
                Keys.onTabPressed: (e) => { nextItemInFocusChain().forceActiveFocus(); e.accepted = true }
                onCursorRectangleChanged: { const r = cursorRectangle; if (r.y < nf.contentY) nf.contentY = r.y; else if (r.y + r.height + 6 > nf.contentY + nf.height) nf.contentY = r.y + r.height + 6 - nf.height }
                T { visible: notes.text === ""; text: qsTr("Añadir notas"); color: Theme.textSecondary }
            }
        }
        // Invitados: quién va y quién no
        Column {
            visible: (ed.ev.guests || []).length > 0; width: parent.width; topPadding: 6
            T { text: qsTr("Invitados"); color: Theme.textSecondary; font.pixelSize: 11; font.weight: Font.DemiBold; bottomPadding: 3 }
            Repeater { model: (ed.ev.guests || []).slice(0, 6)
                       Item { id: gu; required property var modelData; width: page.width; height: 21
                              readonly property string st: modelData.status || ""
                              Rectangle { x: 1; anchors.verticalCenter: parent.verticalCenter; width: 13; height: 13; radius: 6.5; color: gu.st === "accepted" ? Theme.green : gu.st === "declined" ? Theme.red : gu.st === "tentative" ? Theme.orange : Theme.fillPressed
                                          Icon { visible: gu.st === "accepted" || gu.st === "declined"; anchors.centerIn: parent; name: gu.st === "accepted" ? "object-select-symbolic" : "window-close-symbolic"; size: 9; color: "white" } }
                              T { x: 21; width: parent.width - 21; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: gu.modelData.name || gu.modelData.mail; font.pixelSize: 12 } } }
            T { visible: (ed.ev.guests || []).length > 6; text: qsTr("%1 más…").arg((ed.ev.guests || []).length - 6); color: Theme.textSecondary; font.pixelSize: 12; topPadding: 2 }
        }
        T { visible: ed.ro; topPadding: 6; width: parent.width; wrapMode: Text.WordWrap; text: qsTr("Calendario de solo lectura"); color: Theme.textSecondary; font.pixelSize: 11 }
        Item {
            visible: !ed.ro; width: parent.width; height: 34
            Row {
                anchors.right: parent.right; anchors.bottom: parent.bottom; spacing: 8
                Rectangle {
                    visible: !ed.fresh; width: 26; height: 26; radius: 13; color: trM.pressed ? Theme.fillPressed : trM.containsMouse ? Theme.fillHover : Theme.toolFill
                    Behavior on color { ColorAnimation { duration: Theme.tPress } }
                    Icon { anchors.centerIn: parent; name: "user-trash-symbolic"; size: 14; color: Theme.red }
                    MouseArea { id: trM; anchors.fill: parent; hoverEnabled: true; onClicked: { ed.drop = true; const e = ed.ev; ed.hide(); ed.erase(e) } }
                    KeyFocus { name: qsTr("Eliminar evento"); onPress: trM.clicked(null) }
                    Tip { text: qsTr("Eliminar evento") }
                }
                Rectangle {
                    width: Math.max(72, okT.implicitWidth + 26); height: 26; radius: 13; color: tIn.text.trim() === "" ? Theme.fillPressed : okM.pressed ? Theme.accentSelected : Theme.accent
                    Behavior on color { ColorAnimation { duration: Theme.tFast } }
                    T { id: okT; anchors.centerIn: parent; text: ed.fresh ? qsTr("Añadir") : qsTr("Listo"); color: "white"; font.weight: Font.DemiBold }
                    MouseArea { id: okM; anchors.fill: parent; enabled: tIn.text.trim() !== ""; onClicked: ed.hide() }
                    KeyFocus { name: okT.text; onPress: if (okM.enabled) ed.hide() }
                }
            }
        }
    }
    readonly property string link: { const u = url.text.trim(); return /^https?:\/\/\S+$/i.test(u) ? u : /^[\w-]+(\.[\w-]+)+(\/\S*)?$/.test(u) ? "https://" + u : "" }
}
