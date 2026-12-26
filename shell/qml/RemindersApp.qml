import QtQuick
import BCShell
import "asistente.js" as Entiende

// Recordatorios de macOS 27: buscador, listas inteligentes en mosaico (Hoy, Programados, Todos, Con indicador y Completados) y
// las listas propias y de cada cuenta; a la derecha, el título grande en su color y las tareas con notas, fecha, prioridad,
// indicador, repetición y subtareas. Se arrastran para ordenarlas, para meterlas dentro de otra o para llevarlas a otra lista.
// Datos y sincronización: Reminders (src/agenda.h); los comparten el widget, el centro de notificaciones y el Asistente.
AppWindow {
    id: win
    sidebarWidth: 250
    width: 980
    height: 640
    minimumHeight: 420 + 2 * sh
    titlebarHeight: 52
    edgeFade: false
    title: qsTr("Recordatorios")
    function now() { return AppConfig.fixedTime !== "" ? new Date(AppConfig.fixedTime) : new Date() }
    readonly property var loc: Qt.locale(AppConfig.language)
    property string today: key(now())
    Timer { interval: 30000; running: win.visible; repeat: true; onTriggered: { win.today = win.key(win.now()); win.clock = win.hm(win.now()) } }
    property string clock: hm(now())
    function two(n) { return ("0" + n).slice(-2) }
    function key(d) { return d.getFullYear() + "-" + two(d.getMonth() + 1) + "-" + two(d.getDate()) }
    function hm(d) { return two(d.getHours()) + ":" + two(d.getMinutes()) }
    function day(k) { return new Date(k + "T12:00:00") }
    function plus(k, n) { const d = day(k); return key(new Date(d.getFullYear(), d.getMonth(), d.getDate() + n)) }
    function cap(s) { return s.charAt(0).toUpperCase() + s.slice(1) }
    function time(t) { return Theme.hour(t) }

    // ---- Qué se ve -------------------------------------------------------------------------------------------
    property string view: "hoy"        // hoy | prog | todos | flag | hecho | l:<lista>
    property string drawn: "hoy"       // lo que está pintado mientras se pasa de una a otra
    property string query: ""
    readonly property string scope: query.trim() !== "" ? "?" : drawn
    property var ui: ({})              // lo que se recuerda de una vez para otra: { view, done: {lista: true}, sort: {lista: …} }
    function saveUi(c) { ui = Object.assign({}, ui, c); Quick.writeData("recordatorios-vista", JSON.stringify(ui)) }
    readonly property var lists: { const o = []; for (const l of Reminders.lists) o.push(l); return o }
    readonly property var listOf: { const o = {}; for (const l of lists) o[l.id] = l; return o }
    readonly property string listId: drawn.indexOf("l:") === 0 ? drawn.slice(2) : ""
    readonly property var cur: listOf[listId] || null
    readonly property var smart: [
        { k: "hoy", t: qsTr("Hoy"), c: "#1D85FF", i: "calendar-today-symbolic" }, { k: "prog", t: qsTr("Programados"), c: "#FF453A", i: "calendar-schedule-symbolic" },
        { k: "todos", t: qsTr("Todos"), c: "#6E6E73", i: "inbox-tray-symbolic" }, { k: "flag", t: qsTr("Con indicador"), c: "#FF9F0A", i: "flag-fill-symbolic" },
        { k: "hecho", t: qsTr("Completados"), c: "#8E8E93", i: "object-select-symbolic" } ]
    readonly property color tint: scope === "?" ? Theme.textPrimary : cur ? cur.color : drawn === "todos" ? Theme.textPrimary : (smart.find(s => s.k === drawn) || smart[0]).c
    readonly property string heading: scope === "?" ? qsTr("Resultados") : cur ? cur.name : (smart.find(s => s.k === drawn) || smart[0]).t
    onListsChanged: if (view.indexOf("l:") === 0 && !listOf[view.slice(2)]) go("hoy")
    function go(v) { finish(); if (v === view) { if (query !== "") find.text = ""; return } view = v; saveUi({ view: v }); if (query !== "") find.text = ""; sw.run(0) }
    Swap { id: sw; target: paper; onSwap: { win.drawn = win.view; win.sel = ""; lv.contentY = 0 } }

    // Al marcar uno se queda un momento con su círculo lleno antes de irse (como en macOS); si era el último, confeti
    property var held: ({})
    Timer { id: letGo; interval: 1300; onTriggered: win.held = ({}) }
    function tick(r) {
        if (edit === r.id) finish()
        const last = !r.done && scope !== "?" && scope !== "hecho" && rows.filter(x => x.id && !x.done && x.id !== r.id && x.parent !== r.uid).length === 0
        const h = Object.assign({}, held); if (h[r.id] && r.done) delete h[r.id]; else { h[r.id] = true; for (const x of rows) if (x.parent && x.parent === r.uid) h[x.id] = true } held = h; letGo.restart()
        Reminders.toggle(r.id); if (last) party.fire()
    }
    readonly property var all: { const o = []; for (const r of Reminders.items) o.push(r); return o }
    readonly property var counts: {
        const c = { hoy: 0, prog: 0, todos: 0, flag: 0 }
        for (const r of all) { if (r.done) continue; c.todos++; c["l:" + r.list] = (c["l:" + r.list] || 0) + 1; if (r.flag) c.flag++; if (r.due) { c.prog++; if (r.due <= today) c.hoy++ } }
        return c
    }
    readonly property int doneHere: cur ? all.filter(r => r.done && r.list === listId).length : drawn === "hecho" ? all.filter(r => r.done).length : 0
    readonly property bool showDone: !!(cur && ui.done && ui.done[listId])
    readonly property string sort: cur && ui.sort && ui.sort[listId] || ""
    function late(r) { return !r.done && !!r.due && (r.due < today || (r.due === today && !!r.time && r.time < clock)) }
    function dayText(k) { return k === today ? qsTr("Hoy") : k === plus(today, 1) ? qsTr("Mañana") : k === plus(today, -1) ? qsTr("Ayer") : cap(day(k).toLocaleDateString(loc, Theme.dfmt(k.slice(0, 4) === today.slice(0, 4) ? "ddd d MMM" : "d MMM yyyy")).replace(/\./g, "")) }
    function order(l) {
        if (sort === "fecha") return l.slice().sort((a, b) => ((a.due || "9999") + (a.time || "24")).localeCompare((b.due || "9999") + (b.time || "24")))
        if (sort === "prio") return l.slice().sort((a, b) => (a.prio || 10) - (b.prio || 10))
        if (sort === "titulo") return l.slice().sort((a, b) => a.title.localeCompare(b.title))
        return l
    }
    // Las filas: cabeceras y recordatorios (cada uno con los que lleva dentro) y, si se está escribiendo uno nuevo, su hueco
    readonly property var rows: {
        const o = [], s = scope, q = query.trim().toLowerCase(), live = r => !r.done || held[r.id]
        const head = (t, c, extra) => o.push(Object.assign({ k: "h:" + t, head: true, t: t, c: c || "" }, extra))
        const row = (r, lv, kids) => o.push(Object.assign({ k: r.id, lv: lv, kids: kids || 0, c: (listOf[r.list] || {}).color || "#1D85FF" }, r))
        const tree = l => {
            const up = {}, inside = {}; for (const r of l) up[r.uid] = true
            for (const r of l) if (r.parent && up[r.parent]) (inside[r.parent] = inside[r.parent] || []).push(r)
            for (const r of order(l.filter(r => !(r.parent && up[r.parent])))) { const kids = inside[r.uid] || []; row(r, 0, kids.length); for (const x of kids) row(x, 1) }
        }
        const byTime = l => l.sort((a, b) => (a.due + (a.time || "")).localeCompare(b.due + (b.time || "")))
        if (s === "?") {
            const l = all.filter(r => r.title.toLowerCase().indexOf(q) >= 0 || (r.notes || "").toLowerCase().indexOf(q) >= 0)
            for (const li of lists) { const x = l.filter(r => r.list === li.id); if (x.length) { head(li.name, li.color); for (const r of x.filter(r => !r.done).concat(x.filter(r => r.done))) row(r, 0) } }
        } else if (s === "hoy") {
            const l = byTime(all.filter(r => live(r) && r.due && r.due <= today)), old = l.filter(r => r.due < today), rest = l.filter(r => r.due === today), at = (a, b) => rest.filter(r => r.time && r.time >= a && r.time < b)
            const put = (t, x) => { if (!x.length) return; if (t) head(t, ""); for (const r of x) row(r, 0) }
            put(old.length ? qsTr("Atrasados") : "", old); put(old.length ? qsTr("Durante el día") : "", rest.filter(r => !r.time)); put(qsTr("Mañana|parte del día").split("|")[0], at("00:00", "12:00")); put(qsTr("Tarde"), at("12:00", "20:00")); put(qsTr("Noche"), at("20:00", "99"))
        } else if (s === "prog") {
            const l = byTime(all.filter(r => live(r) && r.due)); let was = ""
            for (const r of l) { const t = r.due < today ? qsTr("Atrasados") : dayText(r.due); if (t !== was) { was = t; head(t, "", { day: r.due < today ? "" : r.due }) } row(r, 0) }
        } else if (s === "todos") {
            for (const li of lists) { head(li.name, li.color, { list: li.id }); tree(all.filter(r => r.list === li.id && live(r))) }
        } else if (s === "flag") { for (const r of all) if (r.flag && live(r)) row(r, 0) }
        else if (s === "hecho") {
            const l = all.filter(r => r.done || held[r.id]).sort((a, b) => (b.doneAt || "").localeCompare(a.doneAt || "")); let was = ""
            for (const r of l) {
                const k = r.doneAt ? key(new Date(r.doneAt)) : "", t = k === "" ? qsTr("Antes") : k >= today ? qsTr("Hoy") : k >= plus(today, -7) ? qsTr("Últimos 7 días") : k >= plus(today, -30) ? qsTr("Últimos 30 días") : cap(day(k).toLocaleDateString(loc, Theme.dfmt("MMMM 'de' yyyy")))
                if (t !== was) { was = t; head(t, "") } row(r, 0)
            }
        } else tree(all.filter(r => r.list === listId && (showDone || live(r))))
        if (draft) {
            let at = o.length
            if (draft.after) { const i = o.findIndex(r => r.k === draft.after); if (i >= 0) { at = i + 1; if (!draft.parent) while (at < o.length && o[at].lv === 1) at++ } }
            else if (s === "todos") { const i = o.findIndex(r => r.head && r.list === draft.list); if (i >= 0) { at = i + 1; while (at < o.length && !o[at].head) at++ } }
            o.splice(at, 0, { k: "nuevo", id: "", lv: draft.parent ? 1 : 0, title: "", c: (listOf[draft.list] || {}).color || "#1D85FF", due: draft.due || "", time: draft.time || "", flag: !!draft.flag, prio: draft.prio || 0, list: draft.list })
        }
        return o
    }

    // ---- Escribir --------------------------------------------------------------------------------------------
    property string sel: ""            // fila elegida
    property string edit: ""           // fila cuyo título se está escribiendo («nuevo»: la que aún no existe)
    property var draft: null
    signal commit()                    // el campo abierto guarda lo escrito
    function finish() { if (edit !== "") commit(); edit = ""; draft = null }
    function begin(after) {
        finish()
        if (scope === "?" || scope === "hecho") { go(lists[0] ? "l:" + lists[0].id : "todos"); Qt.callLater(begin, ""); return }
        const r = after ? all.find(x => x.id === after) : null
        draft = { after: after || "", parent: r && r.parent || "", list: r ? r.list : cur ? listId : lists[0].id, due: drawn === "hoy" || drawn === "prog" ? today : "", flag: drawn === "flag", prio: 0, time: "" }
        edit = sel = "nuevo"; Qt.callLater(show, "nuevo")
    }
    function show(k) { const i = rows.findIndex(r => r.k === k); glide.row(lv, i) }
    Glide { id: glide }
    function write(k, text, again) {
        const t = text.trim()
        if (k !== "nuevo") { const r = all.find(x => x.id === k); if (r && t !== "" && t !== r.title) Reminders.change(k, { title: t }); else if (r && t === "") Reminders.remove(k); return k }
        if (t === "" || !draft) return ""
        const o = { title: t, list: draft.list, due: draft.due, time: draft.time, prio: draft.prio, flag: draft.flag, parent: draft.parent }; if (draft.after) o.after = draft.after
        const id = Reminders.create(o); if (again) draft = Object.assign({}, draft, { after: id, time: "", flag: drawn === "flag", prio: 0, due: drawn === "hoy" || drawn === "prog" ? today : "" }); return id
    }
    function set(r, c) { if (r.k === "nuevo") draft = Object.assign({}, draft, c); else Reminders.change(r.id, c) }
    // Dentro del anterior (⇥) o fuera (⇧⇥)
    function indent(k, on) {
        const i = rows.findIndex(r => r.k === k), r = rows[i]; if (!r || r.head || (on && r.kids)) return
        let p = ""; if (on) { let j = i - 1; while (j >= 0 && rows[j].lv === 1) j--; if (j < 0 || rows[j].head || !rows[j].uid || rows[j].list !== r.list) return; p = rows[j].uid }
        set(r, { parent: p })
    }
    function remove(r) { if (edit === r.id) { edit = ""; draft = null } Reminders.remove(r.id); if (sel === r.id) sel = "" }
    function setSort(k) { const o = Object.assign({}, ui.sort || {}); o[listId] = k; saveUi({ sort: o }) }
    function toggleDone() { const o = Object.assign({}, ui.done || {}); o[listId] = !showDone; saveUi({ done: o }) }
    function weekend() { const w = day(today).getDay(); return plus(today, w === 6 ? 7 : 6 - w) }
    function nextMonday() { const w = day(today).getDay(); return plus(today, (8 - w) % 7 || 7) }
    readonly property var dates: [{ label: qsTr("Hoy"), cmd: "due:" + today }, { label: qsTr("Mañana"), cmd: "due:" + plus(today, 1) }, { label: qsTr("Este fin de semana"), cmd: "due:" + weekend() }, { label: qsTr("El lunes que viene"), cmd: "due:" + nextMonday() }]
    function menuFor(item, x, y, r) {
        sel = r.k
        const p = r.prio || 0, pr = (n, t) => ({ label: t, cmd: "prio:" + n, checked: n === 0 ? p === 0 : n === 1 ? p > 0 && p < 5 : n === 5 ? p === 5 : p > 5 })
        ctx.at(item, x, y, [{ label: r.done ? qsTr("Marcar como pendiente") : qsTr("Marcar como completado"), cmd: "tick" }, { label: qsTr("Ver detalles"), key: "Ctrl+I", cmd: "info" }, sepr,
            { label: qsTr("Fecha"), items: dates.concat(r.due ? [sepr, { label: qsTr("Sin fecha"), cmd: "due:" }] : []) }, { label: qsTr("Prioridad"), items: [pr(0, qsTr("Ninguna")), pr(9, qsTr("Baja")), pr(5, qsTr("Media")), pr(1, qsTr("Alta"))] },
            { label: qsTr("Con indicador"), checked: r.flag === true, cmd: "flag" }, { label: qsTr("Mover a"), items: lists.map(l => ({ label: l.name, dot: l.color, checked: l.id === r.list, cmd: "list:" + l.id })) }, sepr,
            { label: qsTr("Añadir subtarea"), cmd: "sub", disabled: !!r.parent || !cur && scope !== "todos" }, { label: qsTr("Eliminar"), key: "Retroceso", cmd: "del" }], (c) => {
            if (c === "tick") tick(r); else if (c === "info") info.edit(item, r.id); else if (c === "flag") set(r, { flag: !r.flag }); else if (c === "del") remove(r)
            else if (c === "sub") { begin(r.id); draft = Object.assign({}, draft, { parent: r.uid }) }
            else if (c.indexOf("due:") === 0) set(r, c === "due:" ? { due: "", time: "", rrule: "" } : { due: c.slice(4) }); else if (c.indexOf("prio:") === 0) set(r, { prio: parseInt(c.slice(5)) }); else if (c.indexOf("list:") === 0) set(r, { list: c.slice(5) })
        })
    }
    readonly property var sepr: ({ sep: true })
    PopMenu { id: ctx; edge: win.sh }
    AskSheet { id: ask; topInset: win.titlebarHeight }
    // La ficha de detalles se carga la primera vez que se abre
    Loader { id: info; active: false; source: "ReminderInfo.qml"; readonly property bool open: !!item && item.open; readonly property string rid: item ? item.rid : ""
             onLoaded: item.todayKey = Qt.binding(() => win.today); function edit(it, id) { active = true; item.edit(it, id) } }

    Component.onCompleted: {
        try { ui = JSON.parse(Quick.readData("recordatorios-vista") || "{}") || {} } catch (e) { ui = {} }
        if (AppConfig.openArg.indexOf("r:") === 0) { const r = Reminders.get(AppConfig.openArg.slice(2)); if (r.id) { view = drawn = "l:" + r.list; sel = r.id; syncT.start(); return } }   // desde un aviso
        const a = AppConfig.openArg, v = a !== "" ? (listOf[a] ? "l:" + a : smart.some(s => s.k === a) ? a : "") : ui.view || "hoy"
        view = drawn = v !== "" && (v.indexOf("l:") !== 0 || listOf[v.slice(2)]) ? v : "hoy"
        syncT.start()
    }
    Timer { id: syncT; interval: 900; onTriggered: Accounts.refresh() }
    Timer { id: seeT; interval: 2 * Theme.tSlow; onTriggered: win.show(win.sel) }
    // Capturas: BC_DEMO=recordatorio-nuevo | recordatorio-info | lista-nueva
    Timer { running: AppConfig.demo.indexOf("recordatorio-") === 0 || AppConfig.demo === "lista-nueva"; interval: 350
            onTriggered: if (AppConfig.demo === "lista-nueva") listPop.create(addList, ""); else if (AppConfig.demo === "recordatorio-nuevo") win.begin(""); else { const r = win.rows.find(x => x.id && x.time); if (r) { win.sel = r.k; const i = lv.itemAtIndex(win.rows.indexOf(r)); if (i) info.edit(i.infoBtn, r.id) } } }

    titlebarContent: [
        Row {
            anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; spacing: 6
            ToolBtn { id: moreBtn; icon: "view-more-symbolic"; shown: win.cur !== null || win.drawn === "hecho"; on: ctx.up && ctx.cb === win.more
                      onClicked: ctx.drop(moreBtn, win.cur ? [{ label: qsTr("Ver completados"), checked: win.showDone, cmd: "done" }, { label: qsTr("Ordenar por"), items: [["", qsTr("Manualmente")], ["fecha", qsTr("Fecha")], ["prio", qsTr("Prioridad")], ["titulo", qsTr("Título")]].map(x => ({ label: x[1], checked: win.sort === x[0], cmd: "sort:" + x[0] })) }, win.sepr,
                                                                      { label: qsTr("Editar la lista…"), cmd: "edit" }, { label: qsTr("Borrar los completados…"), cmd: "clear", disabled: win.doneHere === 0 }]
                                                                   : [{ label: qsTr("Borrar los completados…"), cmd: "clear", disabled: win.doneHere === 0 }], win.more, true) }
            ToolBtn { icon: "list-add-symbolic"; onClicked: win.begin("") }
        }
    ]
    function more(c) { if (c === "done") toggleDone(); else if (c.indexOf("sort:") === 0) setSort(c.slice(5)); else if (c === "edit") listPop.edit(moreBtn, listId); else if (c === "clear") clearDone() }
    function clearDone() { const n = doneHere, l = listId; ask.ask(qsTr("¿Borrar los recordatorios completados?"), qsTr("Se borrarán %n recordatorio(s).", "", n), [{ k: "si", t: qsTr("Borrar"), danger: true }], () => Reminders.clearDone(l)) }

    component T: Text { color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
    component TF: TextFade { align: Text.AlignLeft; font.family: Theme.fontFamily; font.pixelSize: 13 }      // cambia fundiéndose (cifras, negrita de lo elegido)

    // ---- Barra lateral ------------------------------------------------------------------------------------------
    Item {
        id: side
        y: -win.titlebarHeight; width: win.sidebarWidth; height: parent.height + win.titlebarHeight
        SidebarGlass { anchors.fill: parent; active: win.awake }
        Rectangle {
            x: 10; y: win.titlebarHeight + 4; width: parent.width - 20; height: 30; radius: 15; color: Theme.toolFill
            FieldInset { radius: parent.radius; focused: find.activeFocus }
            Icon { x: 9; anchors.verticalCenter: parent.verticalCenter; name: Icons.search; size: 14; color: Theme.textSecondary }
            TextInput { id: find; cursorDelegate: TextCursor {} x: 30; width: parent.width - 56; anchors.verticalCenter: parent.verticalCenter; clip: true; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; selectionColor: Theme.textSelection
                        onTextChanged: { if ((text.trim() === "") !== (win.query.trim() === "")) findSw.run(0); else win.query = text }
                        onActiveFocusChanged: if (activeFocus) win.finish()
                        Keys.onEscapePressed: { text = ""; keys.forceActiveFocus() }
                        FieldHint { x: 2; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Buscar"); color: Theme.textSecondary } }
            Swap { id: findSw; target: paper; onSwap: win.query = find.text }
            Icon { anchors.right: parent.right; anchors.rightMargin: 9; anchors.verticalCenter: parent.verticalCenter; name: "window-close-symbolic"; size: 12; color: Theme.textSecondary; opacity: find.text !== "" ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                   MouseArea { anchors.fill: parent; anchors.margins: -7; enabled: find.text !== ""; onClicked: find.text = "" } }
        }
        Flickable {
            id: sf
            y: win.titlebarHeight + 44; width: parent.width; height: parent.height - y - 40; contentHeight: sideCol.height + 8; clip: true; boundsBehavior: Flickable.StopAtBounds
            OverlayScroll { flick: sf }
            Column {
                id: sideCol
                width: parent.width
                Grid {
                    x: 10; columns: 2; spacing: 8; bottomPadding: 4
                    Repeater {
                        model: win.smart
                        Rectangle {
                            id: tile
                            required property var modelData
                            readonly property bool on: win.view === modelData.k && win.query === ""
                            width: (win.sidebarWidth - 28) / 2; height: 66; radius: 12; opacity: Theme.edge(sf, y, height)
                            color: on ? modelData.c : tm.containsMouse ? Theme.tone(Qt.rgba(1, 1, 1, 0.13), "white") : Theme.tone(Qt.rgba(1, 1, 1, 0.09), Qt.rgba(1, 1, 1, 0.8))
                            Behavior on color { ColorAnimation { duration: Theme.cFast } }
                            scale: tm.pressed ? 0.97 : 1; Behavior on scale { NumberAnimation { duration: Theme.tPress; easing.type: Easing.OutCubic } }
                            Rectangle { x: 9; y: 9; width: 28; height: 28; radius: 14; color: tile.on ? "white" : tile.modelData.k === "todos" ? Theme.tone("#6E6E73", "#3A3A3C") : tile.modelData.c; Behavior on color { ColorAnimation { duration: Theme.cFast } }
                                        Icon { anchors.centerIn: parent; name: tile.modelData.i; size: 16; color: tile.on ? tile.modelData.c : "white"; Behavior on color { ColorAnimation { duration: Theme.cPress } } } }
                            TextFade { visible: tile.modelData.k !== "hecho"; anchors.right: parent.right; anchors.rightMargin: 11; y: 7; align: Text.AlignRight; text: win.counts[tile.modelData.k] || 0; color: tile.on ? "white" : Theme.textPrimary; Behavior on color { ColorAnimation { duration: Theme.cPress } } font.family: Theme.displayFor(22); font.pixelSize: 22; font.letterSpacing: Theme.track(22); font.weight: Font.Bold }
                            T { x: 11; y: 43; width: parent.width - 20; elide: Text.ElideRight; text: tile.modelData.t; color: tile.on ? "white" : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } font.weight: Font.DemiBold }
                            MouseArea { id: tm; anchors.fill: parent; hoverEnabled: true; onClicked: win.go(tile.modelData.k) }
                            KeyFocus { name: tile.modelData.t; onPress: win.go(tile.modelData.k) }
                        }
                    }
                }
                Repeater {
                    id: sideRep
                    model: win.sideRows.length
                    Item {
                        id: sr
                        required property int index
                        readonly property var r: win.sideRows[index] || ({})
                        readonly property bool head: !!r.head
                        readonly property bool on: !head && win.view === "l:" + r.id && win.query === ""
                        readonly property bool hot: !!win.drag && win.dropList === r.id && !head
                        width: sideCol.width; height: head ? 32 : 34; opacity: Theme.edge(sf, y, height)
                        HoverHandler { id: srH }
                        T { visible: sr.head; x: 18; width: parent.width - 60; elide: Text.ElideRight; anchors.bottom: parent.bottom; anchors.bottomMargin: 6; text: sr.r.t || ""; color: Theme.textSecondary; font.pixelSize: 11; font.weight: Font.DemiBold }
                        Loader {
                            active: sr.head && !!sr.r.acc; anchors.right: parent.right; anchors.rightMargin: 20; anchors.bottom: parent.bottom; anchors.bottomMargin: 6; width: 14; height: 14
                            sourceComponent: Item {
                                Spinner { anchors.centerIn: parent; size: 12; running: Accounts.syncing; opacity: running ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                                Icon { visible: !!sr.r.error; anchors.centerIn: parent; name: "dialog-warning-symbolic"; size: 14; color: Theme.orange
                                       MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: win.accounts() }
                                       Tip { text: Accounts.errorText(sr.r.error || "") } } } }
                        Rectangle {
                            visible: !sr.head; x: 10; width: parent.width - 20; height: 34; radius: 9
                            color: sr.hot ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35) : sr.on ? Theme.tone(Qt.rgba(1, 1, 1, 0.13), Qt.rgba(0, 0, 0, 0.08)) : srM.containsMouse ? Theme.tone(Qt.rgba(1, 1, 1, 0.06), Qt.rgba(0, 0, 0, 0.04)) : Theme.clear
                            Behavior on color { ColorAnimation { duration: Theme.cFast } }
                            Rectangle { x: 7; anchors.verticalCenter: parent.verticalCenter; width: 24; height: 24; radius: 12; color: sr.r.color || "gray"; Behavior on color { ColorAnimation { duration: Theme.cFast } }
                                        Icon { anchors.centerIn: parent; name: sr.r.icon || "view-list-symbolic"; size: 14; color: "white" } }
                            TF { x: 39; width: parent.width - 84; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: sr.r.name || ""; font.weight: sr.on ? Font.DemiBold : Font.Medium }
                            TF { align: Text.AlignRight; anchors.right: parent.right; anchors.rightMargin: 11; anchors.verticalCenter: parent.verticalCenter; text: win.counts["l:" + sr.r.id] || 0; color: Theme.textSecondary }
                            MouseArea { id: srM; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton
                                        onClicked: (m) => { if (m.button === Qt.LeftButton) { win.go("l:" + sr.r.id); return }
                                                            ctx.at(sr, m.x, m.y, [{ label: qsTr("Editar la lista…"), cmd: "edit" }, win.sepr, { label: qsTr("Eliminar la lista…"), cmd: "del", disabled: win.lists.length < 2 }], (c) => { if (c === "edit") listPop.edit(sr, sr.r.id); else win.removeList(sr.r.id) }) }
                                        onDoubleClicked: listPop.edit(sr, sr.r.id) }
                            KeyFocus { name: sr.r.name || ""; onPress: win.go("l:" + sr.r.id) }
                        }
                    }
                }
            }
        }
        Rectangle {
            id: addList
            x: 10; anchors.bottom: parent.bottom; anchors.bottomMargin: 8; width: Math.ceil(alT.implicitWidth) + 40; height: 26; radius: 8; color: alM.pressed ? Theme.fillPressed : alM.containsMouse ? Theme.fillHover : Theme.off(Theme.fillHover)
            Behavior on color { ColorAnimation { duration: Theme.cPress } }
            Icon { x: 8; anchors.verticalCenter: parent.verticalCenter; name: "list-add-symbolic"; size: 14; color: Theme.textSecondary }
            T { id: alT; x: 28; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Añadir lista"); color: Theme.textSecondary; font.weight: Font.Medium }
            MouseArea { id: alM; anchors.fill: parent; hoverEnabled: true; onClicked: win.newList() }
            KeyFocus { name: alT.text; onPress: win.newList() }
        }
    }
    readonly property var sideRows: {
        const o = [{ head: true, t: qsTr("Mis listas"), acc: "" }]
        for (const l of lists) if (!l.account) o.push(l)
        for (const a of Accounts.list) { if (!a.reminders) continue; o.push({ head: true, t: a.name, acc: a.id, error: a.error }); for (const l of lists) if (l.account === a.id) o.push(l) }
        return o
    }
    function accounts() { Launcher.launch("ajustes", "cuentas") }
    function newList() {
        const acc = Accounts.list.filter(a => a.reminders); if (!acc.length) { listPop.create(addList, ""); return }
        ctx.at(addList, 0, -8 - 26 * (acc.length + 1), [{ label: qsTr("En este equipo"), cmd: "=" }].concat(acc.map(a => ({ label: a.name, cmd: "=" + a.id }))), (c) => listPop.create(addList, c.slice(1)))
    }
    function removeList(id) {
        const l = listOf[id], n = all.filter(r => r.list === id).length, a = l.account ? Accounts.get(l.account) : null, f = () => { if (view === "l:" + id) go("hoy"); Reminders.removeList(id) }
        if (!n && !a) { f(); return }
        ask.ask(qsTr("¿Eliminar la lista «%1»?").arg(l.name), a ? qsTr("Se borrarán sus recordatorios, también en %1 y en tus demás equipos.").arg(a.name) : qsTr("Se borrarán sus recordatorios."), [{ k: "si", t: qsTr("Eliminar"), danger: true }], f)
    }
    // Lista nueva o cambiar la que hay: nombre, color y símbolo
    Popover {
        id: listPop
        property string lid: ""
        property string acc: ""
        property bool fresh: false
        property string color: "#1D85FF"
        property string icon: "view-list-symbolic"
        property bool drop: false
        function create(item, account) { fresh = true; drop = false; lid = ""; acc = account; name.text = ""; color = "#1D85FF"; icon = "view-list-symbolic"; show(item); name.forceActiveFocus() }
        function edit(item, id) { const l = win.listOf[id]; if (!l) return; fresh = false; drop = false; lid = id; name.text = l.name; color = l.color; icon = l.icon || "view-list-symbolic"; show(item); name.forceActiveFocus(); name.selectAll() }
        onClosed: {
            const t = name.text.trim(); if (drop || t === "") return
            if (fresh) { win.go("l:" + Reminders.addList(t, color, icon, acc)); return }
            const l = win.listOf[lid] || {}, c = {}; if (t !== l.name) c.name = t; if (!Qt.colorEqual(color, l.color)) c.color = color; if (icon !== (l.icon || "view-list-symbolic")) c.icon = icon
            for (const k in c) { Reminders.setList(lid, c); return }
        }
        Column {
            width: 246; spacing: 12
            Row {
                spacing: 10
                Rectangle { width: 34; height: 34; radius: 17; color: listPop.color; Behavior on color { ColorAnimation { duration: Theme.cFast } }
                            Icon { anchors.centerIn: parent; name: listPop.icon; size: 20; color: "white" } }
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 202; height: 30; radius: 8; color: Theme.tileFill
                    FieldInset { radius: parent.radius; focused: name.activeFocus }
                    TextInput { id: name; cursorDelegate: TextCursor {} anchors.fill: parent; anchors.leftMargin: 9; anchors.rightMargin: 9; verticalAlignment: TextInput.AlignVCenter; clip: true; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 14; font.weight: Font.DemiBold; selectionColor: Theme.textSelection
                                onAccepted: listPop.hide(); Keys.onEscapePressed: { listPop.drop = true; listPop.hide() }
                                FieldHint { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Nombre de la lista"); color: Theme.textSecondary } } }
            }
            Grid {
                columns: 9; columnSpacing: 7; rowSpacing: 8
                Repeater { model: ["#FF453A", "#FF9F0A", "#FFD60A", "#32D74B", "#5AC8FA", "#1D85FF", "#5E5CE6", "#BF5AF2", "#FF375F", "#FF8A80", "#A2845E", "#8E8E93", "#00C7BE", "#0A5C8A", "#2E7D32", "#B26A00", "#7E57C2"]
                           Rectangle { required property string modelData; width: 21; height: 21; radius: 10.5; color: modelData; border.width: Qt.colorEqual(listPop.color, modelData) ? 2.5 : 0; border.color: Theme.textPrimary; Behavior on border.width { NumberAnimation { duration: Theme.tFast } }
                                       MouseArea { anchors.fill: parent; anchors.margins: -3; onClicked: listPop.color = parent.modelData } } }
                ColorWell { width: 21; height: 21; radius: 6; value: listPop.color; onPicked: (v) => listPop.color = String(v)
                            Tip { text: qsTr("Otro color…") } }
            }
            Line { width: parent.width }
            Grid {
                columns: 8; columnSpacing: 6; rowSpacing: 6
                Repeater { model: ["view-list", "cart", "go-home-fill", "briefcase", "gift", "restaurant", "book", "education", "pill", "fitness", "car", "airplane-mode", "pet", "tools", "heart-fill", "starred-fill", "camera-photo-fill", "folder-music-fill", "input-gaming-fill", "laptop-fill", "phone-fill", "key", "tag", "calendar-today"]
                           Rectangle { required property string modelData; width: 25; height: 25; radius: 12.5; readonly property bool on: listPop.icon === modelData + "-symbolic"; color: on ? listPop.color : ilM.containsMouse ? Theme.fillHover : Theme.fill; Behavior on color { ColorAnimation { duration: Theme.cFast } }
                                       Icon { anchors.centerIn: parent; name: parent.modelData + "-symbolic"; size: 14; color: parent.on ? "white" : Theme.textPrimary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                                       MouseArea { id: ilM; anchors.fill: parent; hoverEnabled: true; onClicked: listPop.icon = parent.modelData + "-symbolic" } } }
            }
        }
    }

    // ---- Contenido ------------------------------------------------------------------------------------------------
    Item {
        id: paper
        x: win.sidebarWidth; width: parent.width - x; height: parent.height
        MouseArea { anchors.fill: parent; onClicked: { if (win.edit !== "" || win.sel !== "") { win.finish(); win.sel = ""; keys.forceActiveFocus() } else if (mouseY > top.height) win.begin("") } }
        Item {
            id: top
            width: parent.width; height: 46 + (doneRow.height > 0 ? doneRow.height + 6 : 6)
            T { x: 24; y: 2; width: parent.width - 130; elide: Text.ElideRight; text: win.heading; color: win.tint; font.family: Theme.displayFor(30); font.pixelSize: 30; font.letterSpacing: Theme.track(30); font.weight: Font.Bold }
            TF { visible: win.scope !== "?" && win.drawn !== "hecho"; align: Text.AlignRight; anchors.right: parent.right; anchors.rightMargin: 24; y: 2; text: win.counts[win.drawn] || 0; color: win.tint; font.family: Theme.displayFor(30); font.pixelSize: 30; font.letterSpacing: Theme.track(30); font.weight: Font.Bold }
            Item {
                id: doneRow
                x: 24; y: 46; width: parent.width - 48; height: win.doneHere > 0 && win.scope !== "?" ? 20 : 0; clip: true; opacity: height / 20
                Behavior on height { enabled: !sw.running; NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
                T { text: qsTr("%n completado(s)", "", win.doneHere) + "  ·"; color: Theme.textSecondary }
                T { x: parent.children[0].implicitWidth + 7; text: qsTr("Borrar"); color: Theme.accent; MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: win.clearDone() } KeyFocus { name: parent.text; onPress: win.clearDone() } }
                TF { visible: win.cur !== null; align: Text.AlignRight; anchors.right: parent.right; text: win.showDone ? qsTr("Ocultar") : qsTr("Mostrar"); color: Theme.accent; MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: win.toggleDone() } KeyFocus { name: parent.text; onPress: win.toggleDone() } }
            }
        }
        FluidList {
            id: lv
            y: top.height; width: parent.width; height: parent.height - y; clip: true; boundsBehavior: Flickable.StopAtBounds; interactive: !win.drag; cacheBuffer: 400
            OverlayScroll { flick: lv }
            EdgeFade { flick: lv; upper: false }
            key: "k"; list: win.rows; scope: () => win.scope; bottomMargin: 30
            delegate: Item {
                id: row
                required property string k
                required property int index
                readonly property var r: ListView.view.map[k] || ({})
                readonly property bool head: !!r.head
                readonly property bool editing: win.edit === k
                readonly property bool on: win.sel === k
                readonly property bool late: win.late(r)
                property real inset: r.lv === 1 ? 30 : 0
                property alias infoBtn: iBtn
                Behavior on inset { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
                width: ListView.view.width; height: head ? (index ? 46 : 34) : Math.max(38, body.height + 16)
                opacity: win.drag && win.drag.r.k === k ? 0.35 : 1; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                T { visible: row.head; x: 24; width: parent.width - 48; elide: Text.ElideRight; anchors.bottom: parent.bottom; anchors.bottomMargin: 7; text: row.r.t || ""; color: row.r.c || Theme.textPrimary; font.pixelSize: 17; font.letterSpacing: Theme.track(17); font.weight: Font.Bold }
                Rectangle { visible: !row.head; x: 12; y: 1; width: parent.width - 24; height: parent.height - 2; radius: 9; color: row.on ? Theme.tone(Qt.rgba(1, 1, 1, 0.07), Qt.rgba(0, 0, 0, 0.045)) : Theme.clear; Behavior on color { ColorAnimation { duration: Theme.cFast } } }
                Line { visible: !row.head; x: 50 + row.inset; width: parent.width - x - 24; anchors.bottom: parent.bottom; opacity: row.on ? 0 : 1; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                MouseArea {
                    id: rowM
                    anchors.fill: parent; enabled: !row.head; hoverEnabled: true; preventStealing: true; acceptedButtons: Qt.LeftButton | Qt.RightButton
                    property point down
                    onPressed: (m) => { down = Qt.point(m.x, m.y); if (!row.editing) { win.finish(); win.sel = row.k; keys.forceActiveFocus() } }
                    onClicked: (m) => { if (m.button === Qt.RightButton) { if (row.k !== "nuevo") win.menuFor(row, m.x, m.y, row.r) } else if (m.x > 46 && m.x < row.width - 70 && m.y < body.y + tt.height + 4) win.edit = row.k }
                    onPositionChanged: (m) => { if (!(m.buttons & Qt.LeftButton) || row.k === "nuevo" || row.r.done) return
                                                if (!win.drag && Math.abs(m.x - down.x) + Math.abs(m.y - down.y) > 7) { win.finish(); win.drag = { r: row.r, dx: down.x, dy: down.y } }
                                                if (win.drag) { const p = mapToItem(win.contentItem2, m.x, m.y); win.dragTo(p.x, p.y) } }
                    onReleased: if (win.drag) win.dropped()
                    onCanceled: win.drag = null
                }
                // Círculo: vacío, y lleno del color de la lista al completarlo
                Rectangle {
                    id: circle
                    visible: !row.head; x: 22 + row.inset; y: 9; width: 20; height: 20; radius: 10; color: Theme.clear; border.width: 1.5; border.color: row.r.done ? row.r.c : cM.containsMouse ? Theme.textSecondary : Theme.tone("#6E6E73", "#C4C4C8")
                    Behavior on border.color { ColorAnimation { duration: Theme.cFast } }
                    Rectangle { anchors.centerIn: parent; width: 14; height: 14; radius: 7; color: row.r.c || "gray"; scale: row.r.done ? 1 : 0; visible: scale > 0; Behavior on scale { NumberAnimation { duration: Theme.tBase; easing: Theme.springSnappy } } }
                    MouseArea { id: cM; anchors.fill: parent; anchors.margins: -7; hoverEnabled: true; enabled: row.k !== "nuevo"; onClicked: win.tick(row.r) }
                    KeyFocus { role: Accessible.CheckBox; on: !!row.r.done; tab: !row.head; name: row.r.title || ""; onPress: win.tick(row.r) }
                }
                Column {
                    id: body
                    visible: !row.head; x: 54 + row.inset; y: 10; width: parent.width - x - (right.width + 34); spacing: 2
                    Item {
                        id: tt
                        width: parent.width; height: Math.max(18, row.editing ? (field.item ? field.item.contentHeight : 18) : title.height)
                        T { id: title; visible: !row.editing; width: parent.width; wrapMode: Text.Wrap; font.pixelSize: 14; textFormat: Text.PlainText; color: row.r.done ? Theme.textSecondary : Theme.textPrimary; Behavior on color { ColorAnimation { duration: Theme.cFast } }
                            text: (row.bang ? row.bang + " " : "") + (row.r.title || "")
                            T { visible: row.bang !== ""; text: row.bang; font: title.font; color: row.r.c || Theme.textPrimary } }
                        Loader {
                            id: field
                            active: row.editing; width: parent.width
                            sourceComponent: TextEdit {
                                id: te
                                property bool saved: false
                                width: field.width; wrapMode: TextEdit.Wrap; textFormat: TextEdit.PlainText; cursorDelegate: TextCursor {}
                                color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 14; selectionColor: Theme.textSelection; selectedTextColor: Theme.textPrimary; selectByMouse: true
                                Component.onCompleted: { text = row.r.title || ""; forceActiveFocus(); cursorPosition = text.length }
                                readonly property var said: { const w = text.length > 4 ? Entiende.cuando(text, win.now()) : null; return w && (w.dia || w.hora) && w.resto.trim() !== "" && !(row.r.due && row.r.due === win.key(w.fecha) && (!w.hora || row.r.time === win.hm(w.fecha))) ? w : null }
                                function save(again) { if (saved) return ""; const id = win.write(row.k, text, again); if (!again) saved = true; return id }
                                Connections { target: win; function onCommit() { te.save(false) } }
                                Keys.onPressed: (e) => {
                                    if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
                                        if (row.k === "nuevo") { if (text.trim() === "") win.finish(); else { save(true); text = ""; Qt.callLater(win.show, "nuevo") } }
                                        else { const id = row.k; if (e.modifiers & Qt.ShiftModifier || win.scope === "?" || win.drawn === "hecho") { win.finish(); keys.forceActiveFocus() } else win.begin(id) }
                                    } else if (e.key === Qt.Key_Escape) { saved = true; win.edit = ""; win.draft = null; keys.forceActiveFocus() }
                                    else if (e.key === Qt.Key_Tab) win.indent(row.k, true); else if (e.key === Qt.Key_Backtab) win.indent(row.k, false)
                                    else if (e.key === Qt.Key_Backspace && text === "" && row.k === "nuevo") { win.finish(); keys.forceActiveFocus() }
                                    else return
                                    e.accepted = true
                                }
                                FieldHint { text: qsTr("Recordatorio nuevo") }
                            }
                        }
                    }
                    T { visible: !!row.r.notes && row.k !== "nuevo"; width: parent.width; text: row.r.notes || ""; wrapMode: Text.Wrap; maximumLineCount: row.on ? 8 : 2; elide: Text.ElideRight; textFormat: Text.PlainText; color: Theme.textSecondary; font.pixelSize: 12 }
                    Row {
                        id: meta
                        visible: !row.editing && (whenT.text !== "" || !!row.r.url || !!row.r.rrule); spacing: 6; height: 17
                        T { id: whenT; anchors.verticalCenter: parent.verticalCenter; visible: text !== ""; font.pixelSize: 12; color: row.late ? Theme.red : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } }
                            text: !row.r.due ? "" : (win.drawn === "hoy" && win.scope !== "?" && row.r.due === win.today) || (win.drawn === "prog" && row.r.due >= win.today) ? win.time(row.r.time) : win.dayText(row.r.due) + (row.r.time ? ", " + win.time(row.r.time) : "") }
                        Icon { visible: !!row.r.rrule; anchors.verticalCenter: parent.verticalCenter; name: "media-playlist-repeat-symbolic"; size: 13; color: Theme.textSecondary }
                        T { visible: !!row.r.rrule; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 12; color: Theme.textSecondary; text: row.r.rrule ? Agenda.ruleText(row.r.rrule) : "" }
                        T { visible: !!row.r.url; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 12; color: Theme.accent; text: (row.r.url || "").replace(/^https?:\/\/(www\.)?/, "").split("/")[0]
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Quick.open(/^https?:/i.test(row.r.url) ? row.r.url : "https://" + row.r.url) } }
                        T { visible: win.drawn !== "todos" && win.cur === null && win.scope !== "?" && !!win.listOf[row.r.list] && win.lists.length > 1; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 12; color: Theme.textSecondary; text: (whenT.visible || row.r.rrule ? "·  " : "") + (win.listOf[row.r.list] || {}).name }
                    }
                    // Mientras se escribe: fecha, indicador y prioridad a un clic
                    Item {
                        width: parent.width; height: row.editing ? 28 : 0; clip: true; opacity: height / 28
                        Behavior on height { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
                        Row {
                            y: 4; spacing: 6
                            Chip { visible: !!(field.item && field.item.said); hot: true; icon: "calendar-today-symbolic"
                                   text: field.item && field.item.said ? win.dayText(win.key(field.item.said.fecha)) + (field.item.said.hora ? ", " + win.time(win.hm(field.item.said.fecha)) : "") : ""
                                   onClicked: { const w = field.item.said; win.set(row.r, w.hora ? { due: win.key(w.fecha), time: win.hm(w.fecha) } : { due: win.key(w.fecha) }); field.item.text = w.resto; field.item.cursorPosition = field.item.text.length; field.item.forceActiveFocus() } }
                            Chip { id: dateChip; icon: "calendar-schedule-symbolic"; on: !!row.r.due; text: row.r.due ? win.dayText(row.r.due) + (row.r.time ? ", " + win.time(row.r.time) : "") : qsTr("Añadir fecha")
                                   onClicked: ctx.drop(dateChip, win.dates.concat(row.r.due ? [win.sepr, { label: qsTr("Sin fecha"), cmd: "due:" }] : []), (c) => { win.set(row.r, c === "due:" ? { due: "", time: "" } : { due: c.slice(4) }); if (field.item) field.item.forceActiveFocus() }) }
                            Chip { icon: row.r.flag ? "flag-fill-symbolic" : "flag-symbolic"; on: !!row.r.flag; tone: Theme.orange; tip: qsTr("Con indicador"); onClicked: { win.set(row.r, { flag: !row.r.flag }); field.item.forceActiveFocus() } }
                            Chip { icon: "priority-symbolic"; on: !!row.r.prio; text: row.r.prio ? (row.r.prio < 5 ? qsTr("Alta") : row.r.prio === 5 ? qsTr("Media") : qsTr("Baja")) : ""; tip: qsTr("Prioridad"); onClicked: { const p = row.r.prio || 0; win.set(row.r, { prio: p === 0 ? 9 : p > 5 ? 5 : p === 5 ? 1 : 0 }); field.item.forceActiveFocus() } }
                        }
                    }
                }
                readonly property string bang: !r.prio || row.head ? "" : r.prio < 5 ? "!!!" : r.prio === 5 ? "!!" : "!"
                Row {
                    id: right
                    visible: !row.head; anchors.right: parent.right; anchors.rightMargin: 24; y: 9; spacing: 8; height: 20
                    Rectangle {
                        id: iBtn
                        width: 20; height: 20; radius: 10; color: Theme.clear; border.width: 1.5; border.color: iM.containsMouse ? Theme.accent : Theme.textSecondary; Behavior on border.color { ColorAnimation { duration: Theme.cFast } } anchors.verticalCenter: parent.verticalCenter
                        opacity: row.k !== "nuevo" && (rowM.containsMouse || cM.containsMouse || iM.containsMouse || row.on || (info.open && info.rid === row.k)) ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                        T { anchors.centerIn: parent; text: "i"; font.pixelSize: 12; font.weight: Font.Bold; color: parent.border.color }
                        MouseArea { id: iM; anchors.fill: parent; anchors.margins: -5; hoverEnabled: true; enabled: row.k !== "nuevo"; onClicked: { win.finish(); win.sel = row.k; info.edit(iBtn, row.k) } }
                        KeyFocus { tab: !row.head; name: qsTr("Ver detalles"); onPress: info.edit(iBtn, row.k) }
                    }
                    Icon { visible: !!row.r.flag; anchors.verticalCenter: parent.verticalCenter; name: "flag-fill-symbolic"; size: 15; color: Theme.orange }
                }
            }
        }
        // Dónde caería lo que se arrastra
        Item {
            visible: opacity > 0; opacity: win.drag && win.dropAt >= 0 ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tPress } }
            x: 50 + (win.dropIn ? 30 : 0); width: parent.width - x - 24; y: lv.y + win.dropY - 1; height: 2
            Behavior on y { NumberAnimation { duration: Theme.tPress; easing.type: Easing.OutCubic } } Behavior on x { NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
            Rectangle { x: 3; width: parent.width - 3; height: 2; radius: 1; color: Theme.accent }
            Rectangle { x: -4; y: -3; width: 8; height: 8; radius: 4; color: Theme.clear; border.width: 2; border.color: Theme.accent }
        }
        EmptyState { shown: win.rows.filter(r => !r.head).length === 0 && !sw.running; anchors.centerIn: parent; icon: win.scope === "?" ? Icons.search : win.cur ? win.cur.icon || "view-list-symbolic" : (win.smart.find(s => s.k === win.drawn) || win.smart[0]).i
                     title: win.scope === "?" ? qsTr("Sin resultados") : win.drawn === "hecho" ? qsTr("Sin recordatorios completados") : win.drawn === "hoy" ? qsTr("Nada para hoy") : qsTr("Sin recordatorios") }
    }
    component Chip: Rectangle {
        id: ch
        property string icon
        property string text
        property string tip: ""
        property bool on: false
        property bool hot: false
        property color tone: Theme.accent
        signal clicked()
        readonly property color ink: hot ? "white" : on ? tone : Theme.textSecondary
        width: 24 + (text !== "" ? chT.implicitWidth + 9 : 0); height: 22; radius: 11; color: hot ? Theme.accent : chM.pressed ? Theme.fillPressed : chM.containsMouse ? Theme.fillHover : Theme.toolFill
        Behavior on color { ColorAnimation { duration: Theme.cPress } }
        Icon { x: 5; anchors.verticalCenter: parent.verticalCenter; name: ch.icon; size: 14; color: ch.ink }
        T { id: chT; x: 23; anchors.verticalCenter: parent.verticalCenter; text: ch.text; font.pixelSize: 12; color: ch.ink }
        MouseArea { id: chM; anchors.fill: parent; hoverEnabled: true; onClicked: ch.clicked() }
        KeyFocus { tab: false; name: ch.text || ch.tip }
        Tip { text: ch.tip }
    }

    // ---- Arrastrar -------------------------------------------------------------------------------------------------
    readonly property Item contentItem2: paper.parent
    property var drag: null
    property int dropAt: -1             // fila delante de la que cae (rows.length: al final)
    property real dropY: 0
    property bool dropIn: false         // dentro de la de encima
    property string dropList: ""        // sobre una lista de la barra lateral
    function dragTo(x, y) {
        pill.x = x - 24; pill.y = y - 14; dropAt = -1; dropList = ""
        if (x < sidebarWidth) { for (let i = 0; i < sideRep.count; i++) { const it = sideRep.itemAt(i), p = it.mapFromItem(contentItem2, x, y); if (!it.head && p.y >= 0 && p.y < it.height && p.x >= 0) { dropList = it.r.id; return } } return }
        if ((!cur && drawn !== "todos") || sort !== "" || query.trim() !== "") return
        const cy = y - lv.y + lv.contentY; let i = lv.indexAt(lv.width / 2, cy); if (i < 0) i = rows.length - 1
        const it = lv.itemAtIndex(i); if (!it) return
        let at = cy > it.y + it.height / 2 ? i + 1 : i; if (at === 0 && rows[0] && rows[0].head) at = 1
        const up = rows[at - 1], dn = rows[at], me = drag.r
        dropIn = !me.kids && !!up && !up.head && up.id !== me.id && ((!!dn && dn.lv === 1) || x - sidebarWidth - drag.dx > 24)
        const b = at < rows.length ? lv.itemAtIndex(at) : null; dropY = (b ? b.y : it.y + it.height) - lv.contentY; dropAt = at
    }
    function dropped() {
        const r = drag.r, at = dropAt, inn = dropIn, li = dropList; drag = null; dropAt = -1; dropList = ""
        if (li !== "") { if (li !== r.list) Reminders.change(r.id, { list: li }); return }
        if (at < 0) return
        const up = rows[at - 1], dn = rows[at]; let j = at - 1; while (j >= 0 && !rows[j].head) j--
        const list = drawn === "todos" ? (j >= 0 ? rows[j].list : r.list) : listId, parent = inn && up ? up.parent && up.lv === 1 ? up.parent : up.uid : ""
        let next = at; while (next < rows.length && (rows[next].id === r.id || (parent === "" && rows[next].lv === 1))) next++
        const before = next < rows.length && !rows[next].head ? rows[next].id : ""
        const c = {}; if (list !== r.list) c.list = list; if (parent !== (r.parent || "")) c.parent = parent
        for (const k in c) { Reminders.change(r.id, c); break }
        if ((dn && dn.id === r.id) || (up && up.id === r.id && !inn)) return
        Reminders.move(r.id, before)
    }
    Rectangle {
        id: pill
        z: 60; width: Math.min(300, pillT.implicitWidth + 48); height: 32; radius: 10; color: Theme.tone("#3A3A3D", "white"); border.width: 1; border.color: Theme.hairline
        visible: opacity > 0; opacity: win.drag ? 0.96 : 0; scale: win.drag ? 1 : 0.9; Behavior on opacity { NumberAnimation { duration: Theme.tPress } } Behavior on scale { NumberAnimation { duration: Theme.tFast; easing: Theme.springSnappy } }
        Rectangle { z: -1; x: 1; y: 4; width: parent.width - 2; height: parent.height; radius: 11; color: Qt.rgba(0, 0, 0, 0.22) }
        Rectangle { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; radius: 8; color: Theme.clear; border.width: 1.5; border.color: Theme.textSecondary }
        T { id: pillT; x: 34; width: Math.min(implicitWidth, 252); elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter; text: win.drag ? win.drag.r.title : pillT.text }
    }

    // ---- Teclado y menús -----------------------------------------------------------------------------------------------
    Item {
        id: keys
        focus: true
        function step(d) { const l = win.rows.filter(r => !r.head); if (!l.length) return; const i = l.findIndex(r => r.k === win.sel); win.sel = l[i < 0 ? (d > 0 ? 0 : l.length - 1) : Math.max(0, Math.min(l.length - 1, i + d))].k; win.show(win.sel) }
        Keys.onPressed: (e) => {
            const r = win.rows.find(x => x.k === win.sel)
            if (e.key === Qt.Key_Down) step(1); else if (e.key === Qt.Key_Up) step(-1)
            else if (!r) return
            else if (e.key === Qt.Key_Space) win.tick(r); else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) win.edit = r.k
            else if (e.key === Qt.Key_Backspace || e.key === Qt.Key_Delete) win.remove(r); else if (e.key === Qt.Key_Tab) win.indent(r.k, true); else if (e.key === Qt.Key_Backtab) win.indent(r.k, false)
            else if (e.key === Qt.Key_Escape) win.sel = ""; else return
            e.accepted = true
        }
    }
    function act(a) {
        const r = rows.find(x => x.k === sel)
        if (a === "close") closeRequested(); else if (a === "new") begin(""); else if (a === "newList") newList(); else if (a === "undo") { if (Reminders.canUndo) Reminders.undo() } else if (a === "search") find.forceActiveFocus()
        else if (a === "info") { if (r && r.id) { const i = lv.itemAtIndex(rows.indexOf(r)); if (i) info.edit(i.infoBtn, r.id) } } else if (a === "flag") { if (r) set(r, { flag: !r.flag }) } else if (a === "tick") { if (r && r.id) tick(r) }
        else if (a === "refresh") Accounts.sync(); else if (a === "accounts") accounts(); else if (a.indexOf("view-") === 0) go(a.slice(5)); else if (a === "done") { if (cur) toggleDone() }
    }
    Shortcut { sequence: "Ctrl+N"; onActivated: win.act("new") }
    Shortcut { sequence: "Ctrl+Shift+N"; onActivated: win.act("newList") }
    Shortcut { sequence: "Ctrl+Z"; enabled: win.edit === ""; onActivated: win.act("undo") }
    Shortcut { sequence: "Ctrl+F"; onActivated: win.act("search") }
    Shortcut { sequence: "Ctrl+I"; onActivated: win.act("info") }
    Shortcut { sequence: "Ctrl+Shift+F"; onActivated: win.act("flag") }
    Shortcut { sequence: "Ctrl+Shift+C"; onActivated: win.act("tick") }
    Shortcut { sequence: "Ctrl+Shift+H"; onActivated: win.act("done") }
    Shortcut { sequence: "Ctrl+R"; onActivated: win.act("refresh") }
    Repeater { model: win.smart; Item { required property var modelData; required property int index; Shortcut { sequence: "Ctrl+" + (index + 1); onActivated: win.go(modelData.k) } } }
    onClosing: finish()
    Confetti { id: party; anchors.fill: parent; z: 70 }
    Connections { target: AppActions
        // Desde un aviso, con la app ya abierta: a su lista y con él elegido
        function onOpenAsked(o) {
            if (o.indexOf("r:") !== 0) { if (win.listOf[o]) win.go("l:" + o); else if (win.smart.some(s => s.k === o)) win.go(o); return }
            const r = Reminders.get(o.slice(2)); if (r.id) { win.go("l:" + r.list); win.sel = r.id; seeT.restart() }
        }
        function onActionInvoked(a) { win.act(a) } }
}
