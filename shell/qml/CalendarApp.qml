import QtQuick
import BCShell

// Calendario de macOS 27: barra lateral con los calendarios (casilla de color) y el mini mes, vistas Día, Semana, Mes y Año,
// eventos con hora (barrita de color) o de todo el día (banda, también de varios días), búsqueda y festivos de España.
// Un clic elige un evento y dos lo abren; se arrastra a otro día u hora y, por abajo, cambia de duración. Doble clic en un hueco (o
// arrastrar en las horas) crea uno. Repeticiones, avisos, invitados y cuentas de internet: Agenda (src/agenda.h).
AppWindow {
    id: win
    width: 1138
    height: 674
    minimumHeight: 440 + 2 * sh
    edgeFade: false
    titlebarHeight: 52
    title: qsTr("Calendario")
    sidebarWidth: 228
    // Hora fija (--fixed-time, capturas y pruebas) o la actual
    function now() { return AppConfig.fixedTime !== "" ? new Date(AppConfig.fixedTime) : new Date() }
    property date shown: now()
    property date today: now()
    property string view: "mes"        // dia | semana | mes | ano
    // Lo que está dibujado, ya repartido por días: al pasar de mes o de vista, primero se va lo anterior y después entra lo nuevo (turn)
    property var model: ({ view: "", page: shown, cells: [], rows: 0 })
    readonly property date page: model.page
    readonly property string pageView: model.view
    readonly property var none: ({ k: "", d: new Date(0), s: "", l: [], ts: "", t: [], color: "gray", title: "" })
    property string curCal: ""         // calendario de los eventos nuevos
    property string sel: ""            // evento elegido
    readonly property var loc: Qt.locale(AppConfig.language)
    readonly property var colors: [Theme.blue, Theme.red, Theme.green, Theme.orange, Theme.purple]
    readonly property var dowNames: [qsTr("lun"), qsTr("mar"), qsTr("mié"), qsTr("jue"), qsTr("vie"), qsTr("sáb"), qsTr("dom")]
    readonly property color lineColor: Theme.tone("#292929", "#ECECEE")
    readonly property color todayRed: Theme.tone(Theme.red, "#FF3B30")

    function two(n) { return ("0" + n).slice(-2) }
    function key(d) { return d.getFullYear() + "-" + two(d.getMonth() + 1) + "-" + two(d.getDate()) }
    function parse(k) { return new Date(k + "T12:00:00") }
    function addDays(d, n) { return new Date(d.getFullYear(), d.getMonth(), d.getDate() + n) }
    function monday(d) { return addDays(d, -((d.getDay() + 6) % 7)) }
    function cap(s) { return s.charAt(0).toUpperCase() + s.slice(1) }
    function monthTitle(d) { return cap(d.toLocaleDateString(loc, "MMMM")) + (Theme.english ? " " : " de ") + d.getFullYear() }

    // ---- Datos -------------------------------------------------------------------------------------------
    // Bajas sin golpe: lo que se borra (o el calendario que se apaga) se cierra antes de irse. `going`: clave del evento, o «cal:» y
    // el del calendario. Las altas las ve cada día comparando con lo que enseñaba (Seen): lo nuevo se abre sitio
    property var going: ""
    property var afterGo: null
    property bool still: false          // lo que cambia ahora ya estaba a la vista (arrastrado, recién escrito): sin entrada
    function marked(m, ev) { return m !== "" && (m === ev.k || m === "cal:" + ev.cal) }
    component Seen: QtObject {
        property string k
        property var list: []
        property string was: "-"
        property var ids: []
        function fresh(ev) { return !Theme.reduced && !win.still && !ev.gap && was === k && ids.indexOf(ev.k) < 0 }
        function note() { ids = list.map(e => (e.ev || e).k); was = k }
        onListChanged: Qt.callLater(note)
        Component.onCompleted: note()
    }
    function leave(id, f) { if (goT.running) { goT.stop(); afterGo() } if (Theme.reduced) { f(); return } afterGo = f; going = id; goT.restart() }
    Timer { id: goT; interval: Theme.tFast + 30; onTriggered: { win.afterGo(); win.afterGo = null; win.going = "" } }
    function quietly(f) { still = true; f(); Qt.callLater(() => { win.still = false }) }

    // Barra lateral: los de este equipo, los de cada cuenta y, al final, las suscripciones y los festivos
    readonly property var calendars: { Agenda.rev; const o = []; for (const c of Agenda.calendars) o.push(c); return o }
    readonly property var rows: {
        const o = [], acc = Accounts.list, mine = calendars.filter(c => !c.account), other = []
        o.push({ head: true, t: qsTr("En este equipo"), acc: "", add: true }); for (const c of mine) o.push(c)
        for (const a of acc) {
            const l = calendars.filter(c => c.account === a.id)
            if (a.type === "ics") { other.push.apply(other, l.map(c => Object.assign({}, c, { error: a.error }))); continue }
            if (a.calendars === false) continue
            o.push({ head: true, t: a.name, acc: a.id, add: a.type !== "google", error: a.error }); for (const c of l) o.push(c)
        }
        o.push({ head: true, t: qsTr("Otros"), acc: "", add: false }); for (const c of other) o.push(c)
        o.push({ id: "festivos", name: qsTr("Festivos de España"), color: "#FF6961", on: Agenda.festivos, fest: true })
        if (Agenda.hasCumples) o.push({ id: "cumples", name: qsTr("Cumpleaños"), color: "#64A9F5", on: Agenda.cumples, fest: true })
        return o
    }
    onCalendarsChanged: { const c = calendars.find(x => x.id === curCal && !x.ro); if (!c) { const f = calendars.find(x => !x.ro); curCal = f ? f.id : "" } }
    function showCal(id, on) { const f = () => { if (id === "festivos") Agenda.festivos = on; else if (id === "cumples") Agenda.cumples = on; else Agenda.setCalendar(id, { on: on }) }; if (on) f(); else leave("cal:" + id, f) }
    function addCal(account) {
        const id = Agenda.addCalendar(qsTr("Sin título"), String(colors[calendars.length % colors.length]), account || ""); if (id) curCal = id; return id
    }
    function removeCal(id) {
        const c = Agenda.calendar(id), acc = c.account ? Accounts.get(c.account) : null
        if (acc && acc.type === "ics") { leave("cal:" + id, () => Accounts.remove(c.account)); return }
        const f = () => leave("cal:" + id, () => Agenda.removeCalendar(id))
        ask.ask(qsTr("¿Eliminar el calendario «%1»?").arg(c.name), acc ? qsTr("Se borrarán todos sus eventos, también en %1 y en tus demás equipos.").arg(acc.name) : qsTr("Se borrarán todos sus eventos."), [{ k: "si", t: qsTr("Eliminar"), danger: true }], f)
    }
    // ---- Eventos -----------------------------------------------------------------------------------------
    // Si se repite, pregunta a cuáles afecta
    function scoped(ev, kill, f, no) {
        if (!ev.repeats) { f(""); return }
        ask.ask(kill ? qsTr("¿Eliminar solo este evento o también los demás?") : qsTr("Este evento se repite"), kill ? "" : qsTr("¿Qué quieres cambiar?"),
                [{ k: "este", t: qsTr("Solo este evento"), danger: kill }, { k: "futuros", t: qsTr("Todos los eventos futuros"), danger: kill }, { k: "todos", t: qsTr("Todos los eventos"), danger: kill }], f, no)
    }
    function change(ev, c, quiet) { scoped(ev, false, (sc) => { if (quiet) quietly(() => Agenda.change(ev.id, ev.occ, c, sc)); else Agenda.change(ev.id, ev.occ, c, sc) }) }
    function remove(ev) { if (ev.readOnly) return; scoped(ev, true, (sc) => leave(ev.k, () => Agenda.remove(ev.id, ev.occ, sc))) }
    function duplicate(ev) { const o = Object.assign({}, ev); for (const k of ["id", "occ", "k", "uid", "rrule", "guests", "organizer"]) delete o[k]; Agenda.add(o) }
    function band(e) { return !e.time || e.dur >= 1440 }
    function menuFor(item, x, y, ev) {
        sel = ev.k
        if (ev.cal === "festivos") return
        if (ev.cal === "cumples") { ctx.at(item, x, y, [{ label: qsTr("Ver en Contactos"), cmd: "abrir" }], () => Launcher.launch("contactos", ev.who)); return }
        const cals = calendars.filter(c => !c.ro).map(c => ({ label: c.name, dot: c.color, checked: c.id === ev.cal, cmd: "cal:" + c.id }))
        ctx.at(item, x, y, [{ label: qsTr("Ver detalles"), cmd: "abrir" }, { sep: true }, { label: qsTr("Duplicar"), cmd: "duplicar", disabled: ev.readOnly }, { label: qsTr("Calendario"), items: cals, disabled: ev.readOnly }, { sep: true },
                            { label: qsTr("Eliminar"), key: "Retroceso", cmd: "borrar", disabled: ev.readOnly }], (c) => {
            if (c === "abrir") showEvent(item, ev); else if (c === "duplicar") duplicate(ev); else if (c === "borrar") remove(ev)
            else if (c.indexOf("cal:") === 0 && c.slice(4) !== ev.cal) Agenda.change(ev.id, ev.occ, { cal: c.slice(4) }, "todos")
        })
    }
    PopMenu { id: ctx; edge: win.sh }
    AskSheet { id: ask; topInset: win.titlebarHeight }

    // Reparto por días de lo que se va a dibujar. Las bandas (todo el día o de más de 24 horas) guardan su renglón toda la
    // semana, para que no se partan, y los eventos con hora llenan los huecos. Una sola consulta por página
    function build(d, v) {
        const n = v === "mes" ? 42 : v === "semana" ? 7 : v === "dia" ? 1 : 0, m = { view: v, page: d, cells: [], rows: 0 }
        if (!n) return m
        const first = v === "mes" ? monday(new Date(d.getFullYear(), d.getMonth(), 1)) : v === "semana" ? monday(d) : new Date(d.getFullYear(), d.getMonth(), d.getDate()), idx = {}
        for (let i = 0; i < n; i++) { const x = addDays(first, i), k = key(x); idx[k] = i; m.cells.push({ k: k, d: x, l: [], t: [] }) }
        const bands = [], raw = Agenda.range(m.cells[0].k, m.cells[n - 1].k)
        for (const e of raw) {
            e.k = e.id + "|" + e.occ
            const i0 = idx[e.date] === undefined ? Math.round((parse(e.date) - parse(m.cells[0].k)) / 86400000) : idx[e.date]
            if (band(e)) { bands.push({ e: e, a: i0, b: i0 + Math.max(1, e.days) - 1 }); continue }
            const st = parseInt(e.time.slice(0, 2)) * 60 + parseInt(e.time.slice(3, 5))
            if (v === "mes") { if (i0 >= 0 && i0 < n) m.cells[i0].t.push(e); continue }
            for (let j = 0; j < Math.max(1, e.days); j++) if (i0 + j >= 0 && i0 + j < n) {
                const a = j ? 0 : st, b = Math.min(1440, st + e.dur - j * 1440); if (j && b <= 0) continue
                m.cells[i0 + j].t.push({ ev: e, s: a, e: Math.max(a + 25, b), col: 0, cols: 1, cut: j > 0, more: st + e.dur - j * 1440 > 1440 })
            }
        }
        bands.sort((x, y) => x.a - y.a || y.b - x.b)
        for (let w = 0; w < n; w += 7) {
            const last = Math.min(n, w + 7) - 1, busy = []
            for (const x of bands) {
                if (x.b < w || x.a > last) continue
                const a = Math.max(w, x.a), b = Math.min(last, x.b); let r = 0
                while (busy[r] !== undefined && busy[r] >= a) r++
                busy[r] = b; for (let i = a; i <= b; i++) m.cells[i].l[r] = x.e
            }
        }
        for (const c of m.cells) {
            if (v === "mes") { let r = 0; for (const e of c.t) { while (c.l[r] !== undefined) r++; c.l[r] = e } c.t = [] } else lay(c.t)
            for (let r = 0; r < c.l.length; r++) if (c.l[r] === undefined) c.l[r] = { gap: true, k: "", color: "transparent", time: "", days: 1 }
            const sig = e => e.gap ? "-" : e.k + e.title + e.color + e.date + e.time + e.dur + e.days + (e.place || "")
            c.s = c.l.map(sig).join("\n"); c.ts = c.t.map(x => sig(x.ev) + x.col + x.cols).join("\n")
            m.rows = Math.max(m.rows, c.l.length)
        }
        return m
    }
    // Reparto en columnas de los eventos que se solapan
    function lay(L) {
        L.sort((a, b) => a.s - b.s || b.e - a.e)
        let grp = [], end = -1
        const close = () => { const m = grp.reduce((a, x) => Math.max(a, x.col + 1), 1); grp.forEach(x => x.cols = m); grp = [] }
        for (const x of L) {
            if (x.s >= end) { close(); end = -1 }
            const used = grp.filter(y => y.e > x.s).map(y => y.col); while (used.indexOf(x.col) >= 0) x.col++
            grp.push(x); end = Math.max(end, x.e)
        }
        close()
    }
    Connections { target: Agenda; function onChanged() { if (win.pageView !== "") win.model = win.build(win.page, win.pageView) } }

    // ---- Navegación ----------------------------------------------------------------------------------------
    function go(d) { shown = d }
    function pageKey(v, d) { return v + (v === "mes" ? monthTitle(d) : v === "semana" ? key(monday(d)) : v === "ano" ? d.getFullYear() : key(d)) }
    function draw() { model = build(shown, view); if (view !== "mes" && view !== "ano") sel = "" }
    function turn() {
        if (pageView === "") return                       // aún se está abriendo
        const other = view !== pageView
        if (other) partSw.end()
        if (other || sw.running) sw.run(0)
        else if (pageKey(view, shown) !== pageKey(view, page) || partSw.running) partSw.run(shown < page ? -1 : 1)
        else draw()
    }
    onShownChanged: turn()
    onViewChanged: turn()
    function move(n) {
        go(view === "dia" ? addDays(shown, n) : view === "semana" ? addDays(shown, 7 * n)
           : view === "ano" ? new Date(shown.getFullYear() + n, shown.getMonth(), 1) : new Date(shown.getFullYear(), shown.getMonth() + n, 1))
    }
    function open(v, d) { if (v !== view) { view = v } if (d) shown = d }
    // Evento nuevo: se ve ya en su sitio (ghost) mientras se escribe en la ficha, que apunta hacia él
    QtObject { id: ghost; property bool on: false; property string date: ""; property string time: ""; property int dur: 60; property int days: 1; readonly property string title: ed.titleText.trim() || qsTr("Evento nuevo"); readonly property color color: ed.tint }
    Binding { target: ghost; property: "date"; value: ed.d1; when: ghost.on && ed.fresh && ed.open }
    Binding { target: ghost; property: "time"; value: ed.allDay ? "" : ed.t1; when: ghost.on && ed.fresh && ed.open }
    Binding { target: ghost; property: "dur"; value: ed.minutes; when: ghost.on && ed.fresh && ed.open }
    function newEvent(k, time, dur) {
        if (curCal === "") return
        const t = time === undefined ? "" : time
        ghost.date = k; ghost.time = t; ghost.dur = dur || 60; ghost.on = true; sel = ""
        const it = body.item && body.item.ghostItem && body.item.ghostItem.visible ? body.item.ghostItem : addBtn
        sheet().create(it, { date: k, time: t, dur: dur || 60, days: 1, cal: curCal, title: "" })
    }
    readonly property string openId: ed.open && !ed.fresh ? ed.ev.k || "" : sel
    function showEvent(item, ev) { if (ev.cal === "festivos") return; sel = ev.k; if (ev.cal === "cumples") { Launcher.launch("contactos", ev.who); return } sheet().edit(item, ev) }
    function find(k) { for (const c of model.cells) { for (const e of c.l) if (e.k === k) return e; for (const x of c.t) if (x.ev && x.ev.k === k) return x.ev } return null }
    function open1() { const e = find(sel); if (!e) return; const it = body.item && body.item.itemFor ? body.item.itemFor(e) : null; showEvent(it || addBtn, e) }
    // La ficha se carga la primera vez que se abre; hasta entonces, sus valores en vacío
    QtObject { id: edNone; readonly property bool open: false; readonly property bool fresh: false; readonly property bool allDay: false; readonly property int minutes: 0
               readonly property string d1: ""; readonly property string t1: ""; property string titleText: ""; readonly property var ev: ({}); readonly property color tint: Theme.blue }
    readonly property var ed: edL.item || edNone
    function sheet() { edL.active = true; return edL.item }
    Loader { id: edL; active: false; source: "EventEditor.qml" }
    Connections {
        target: edL.item
        function onSave(e, c) { if (ed.fresh) { win.quietly(() => { ghost.on = false; Agenda.add(c) }); if (c.cal) win.curCal = c.cal; if (c.date) win.go(win.parse(c.date)) }
                            else if (Object.keys(c).length === 1 && c.cal !== undefined) Agenda.change(e.id, e.occ, c, "todos")
                            else win.change(e, c, false) }
        function onErase(e) { win.remove(e) }
        function onOpenChanged() { if (!ed.open) Qt.callLater(() => { ghost.on = false }) }
    }
    Component.onCompleted: {
        if (/\.ics$/i.test(AppConfig.openArg)) importer.start(); else openThis(AppConfig.openArg)
        draw(); syncT.start()
    }
    // Una vista, un día o un archivo .ics; también con la app ya abierta
    function openThis(a) {
        const m = a.match(/^(dia|semana|mes|ano)$/), dd = a.match(/^(\d{4}-\d\d-\d\d)$/)
        if (m) view = m[1]; else if (dd) go(parse(dd[1])); else if (/\.ics$/i.test(a)) importIcs(a)
    }
    Timer { id: syncT; interval: 900; onTriggered: Accounts.refresh() }
    // Archivos .ics: a qué calendario van
    property string icsPath: ""
    Timer { id: importer; interval: 350; onTriggered: win.importIcs(AppConfig.openArg) }
    function importIcs(path) { icsPath = path.replace(/^file:\/\//, ""); icsSheet.cal = curCal; icsSheet.open = true; icsSheet.forceActiveFocus() }
    FileSheet {
        id: icsSheet
        property string cal: ""
        anchors.fill: parent; z: 940; topInset: win.titlebarHeight; sheetW: 340; title: qsTr("Añadir eventos"); okText: qsTr("Añadir"); okEnabled: cal !== ""
        onRejected: open = false
        onAccepted: { open = false; const n = Agenda.importFile(win.icsPath, cal); ask.ask(n > 0 ? qsTr("%n evento(s) añadido(s)", "", n) : qsTr("No se ha añadido nada"), n > 0 ? "" : qsTr("El archivo no tiene eventos o ya estaban todos."), [{ k: "ok", t: qsTr("Aceptar") }], null) }
        T { width: parent.width; wrapMode: Text.WordWrap; color: Theme.textSecondary; font.pixelSize: 12; text: qsTr("Los eventos de «%1» se añadirán a este calendario:").arg(win.icsPath.split("/").pop()) }
        Pick { maxWidth: 300; current: icsSheet.cal; options: win.calendars.filter(c => !c.ro).map(c => ({ k: c.id, t: c.name, dot: c.color })); onPicked: (k) => icsSheet.cal = k }
    }
    // Capturas: BC_DEMO=evento-nuevo | evento | evento-arrastra | calendario-editar
    Timer {
        running: AppConfig.demo.startsWith("evento") || AppConfig.demo === "calendario-editar"; interval: 300
        onTriggered: {
            if (AppConfig.demo === "evento-nuevo") { win.newEvent(win.key(win.today), "16:00", 60); ed.titleText = qsTr("Revisión de diseño") }
            else if (AppConfig.demo === "calendario-editar") { calRep.edit(win.calendars[2].id); Qt.callLater(calWell.openPicker) }
            else for (const c of win.model.cells) if (c.k === win.key(win.today)) { const e = c.l.find(x => x.time && x.place) || (c.t.find(x => x.ev.place) || {}).ev; if (e) { win.sel = e.k; win.open1() } }
        }
    }
    Timer { interval: 60000; running: win.visible; repeat: true; onTriggered: win.today = win.now() }

    titlebarContent: [
        ToolBtn { id: addBtn; x: win.sidebarWidth + 8; anchors.verticalCenter: parent.verticalCenter; icon: "list-add-symbolic"; onClicked: win.newNow() },
        Segmented {
            x: Math.round(win.sidebarWidth + (parent.width - win.sidebarWidth - width) / 2); anchors.verticalCenter: parent.verticalCenter
            minSeg: 68; current: win.view; onPicked: (k) => win.open(k)
            options: [ { k: "dia", t: qsTr("Día") }, { k: "semana", t: qsTr("Semana") }, { k: "mes", t: qsTr("Mes") }, { k: "ano", t: qsTr("Año") } ]
        },
        ToolBtn { id: findBtn; anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; icon: Icons.search; on: findPop.open
                  onClicked: { findIn.text = ""; findPop.toggle(findBtn); findIn.forceActiveFocus() } }
    ]

    // «+» y ⌘N: hoy (o el día a la vista) a la próxima hora en punto
    function newNow() {
        const inMonth = shown.getFullYear() === today.getFullYear() && shown.getMonth() === today.getMonth(), t = now()
        const d = view === "dia" || (view === "mes" && !inMonth) ? shown : view === "semana" && key(monday(shown)) !== key(monday(today)) ? monday(shown) : today
        newEvent(key(d), two(Math.min(23, t.getHours() + 1)) + ":00", 60)
    }

    component T: Text { color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
    component TF: TextFade { align: Text.AlignLeft; font.family: Theme.fontFamily; font.pixelSize: 13 }      // cambia fundiéndose (cifras, negrita de lo elegido)

    // Mini mes (barra lateral y vista Año)
    component MiniMonth: Item {
        id: mm
        property date month: win.shown
        property real cw: width / 7
        property real rh: 23.6
        property real px: 11
        property bool heads: true
        signal picked(date d)
        readonly property int first: (new Date(month.getFullYear(), month.getMonth(), 1).getDay() + 6) % 7
        height: (heads ? rh : 0) + 6 * rh
        MiniMonthItem {
            anchors.fill: parent
            year: mm.month.getFullYear(); month: mm.month.getMonth(); today: win.today.getFullYear() * 10000 + (win.today.getMonth() + 1) * 100 + win.today.getDate(); rowHeight: mm.rh
            names: mm.heads ? win.dowNames : []
            font.family: Theme.fontFamily; font.pixelSize: mm.px; font.weight: Font.DemiBold
            primary: Theme.textPrimary; secondary: Theme.textSecondary; accent: win.todayRed
        }
        MouseArea {
            id: mma
            readonly property int row: Math.floor((mouseY - (mm.heads ? mm.rh : 0)) / mm.rh)
            readonly property int col: Math.floor(mouseX / mm.cw)
            readonly property bool ok: row >= 0 && row < 6 && col >= 0 && col < 7
            readonly property date d: new Date(mm.month.getFullYear(), mm.month.getMonth(), row * 7 + col - mm.first + 1)
            anchors.fill: parent; hoverEnabled: true; onClicked: if (ok) mm.picked(d)
            Rectangle {
                id: spot
                readonly property bool lit: mma.containsMouse && mma.ok && mma.d.toDateString() !== win.today.toDateString()
                property point at: Qt.point(0, 0)           // donde estaba: al salir se apaga ahí, y de un día a otro se desliza
                readonly property int cell: lit ? mma.row * 7 + mma.col : -1
                onCellChanged: if (cell >= 0) at = Qt.point((mma.col + 0.5) * mm.cw - width / 2, (mm.heads ? mm.rh : 0) + (mma.row + 0.5) * mm.rh - height / 2)
                opacity: lit ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                x: at.x; y: at.y
                Behavior on x { enabled: spot.opacity > 0; NumberAnimation { duration: Theme.tPress; easing.type: Easing.OutCubic } }
                Behavior on y { enabled: spot.opacity > 0; NumberAnimation { duration: Theme.tPress; easing.type: Easing.OutCubic } }
                width: Math.min(mm.rh - 4, mm.cw - 2); height: width; radius: width / 2; color: Theme.fillHover
            }
        }
    }

    // ---- Barra lateral ---------------------------------------------------------------------------------------
    Item {
        id: side
        y: -win.titlebarHeight; width: win.sidebarWidth; height: parent.height + win.titlebarHeight
        SidebarGlass { anchors.fill: parent; active: win.awake }
        Flickable {
            id: calFlick
            y: 56; width: parent.width; height: mini.y - y - 12; contentHeight: calCol.height + 8; clip: true; boundsBehavior: Flickable.StopAtBounds
            OverlayScroll { flick: calFlick }
            Column {
                id: calCol
                width: parent.width
                // Por número y no por lista: al encender o apagar un calendario las filas siguen siendo las mismas y se animan
                Repeater {
                    id: calRep
                    function edit(id) { for (let i = 0; i < count; i++) if (itemAt(i).r.id === id) { calPop.edit(itemAt(i), id); return } }
                    model: win.rows.length
                    Item {
                        id: cr
                        required property int index
                        readonly property var r: win.rows[index] || ({})
                        readonly property bool head: !!r.head
                        width: calCol.width; height: head ? (index ? 34 : 26) : 32; opacity: Theme.edge(calFlick, y, height)
                        HoverHandler { id: rowH }
                        T { visible: cr.head; x: 18; width: parent.width - 60; elide: Text.ElideRight; anchors.bottom: parent.bottom; anchors.bottomMargin: 6; text: cr.r.t || ""; color: Theme.textSecondary; font.pixelSize: 11; font.weight: Font.DemiBold }
                        Loader {
                            active: cr.head; anchors.right: parent.right; anchors.rightMargin: 18; anchors.bottom: parent.bottom; anchors.bottomMargin: 6; width: 14; height: 14
                            sourceComponent: Item {
                                Icon { anchors.centerIn: parent; name: "list-add-symbolic"; size: 14; color: Theme.textSecondary; visible: !!cr.r.add && !cr.r.error; opacity: rowH.hovered && !spin.running ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                                       MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: { const id = win.addCal(cr.r.acc); if (id) Qt.callLater(calRep.edit, id) } } }
                                Spinner { id: spin; anchors.centerIn: parent; size: 12; running: Accounts.syncing && cr.r.acc !== "" && cr.r.acc !== undefined; opacity: running && !rowH.hovered ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                                Icon { visible: !!cr.r.error; anchors.centerIn: parent; name: "dialog-warning-symbolic"; size: 14; color: Theme.orange
                                       MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: win.accounts() }
                                       Tip { text: Accounts.errorText(cr.r.error || "") } }
                            }
                        }
                        Rectangle {
                            visible: !cr.head; x: 10; width: parent.width - 20; height: 32; radius: 8
                            readonly property bool on: win.curCal === cr.r.id
                            color: on ? Theme.tone(Qt.rgba(1, 1, 1, 0.13), Qt.rgba(0, 0, 0, 0.08)) : crM.containsMouse ? Theme.tone(Qt.rgba(1, 1, 1, 0.06), Qt.rgba(0, 0, 0, 0.04)) : Theme.clear
                            Behavior on color { ColorAnimation { duration: Theme.cFast } }
                            TF { x: 32; width: parent.width - 42; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: cr.r.name || ""; font.weight: parent.on ? Font.DemiBold : Font.Medium }
                            MouseArea { id: crM; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton
                                        onClicked: (m) => { if (cr.r.fest) return; if (!cr.r.ro) win.curCal = cr.r.id; if (m.button === Qt.RightButton) calPop.edit(cr, cr.r.id) }
                                        onDoubleClicked: if (!cr.r.fest) calPop.edit(cr, cr.r.id) }
                            Check { visible: !cr.head; x: 8; anchors.verticalCenter: parent.verticalCenter; tint: cr.r.color || "gray"; label: cr.r.name || ""; on: cr.r.on !== false && win.going !== "cal:" + cr.r.id; onToggled: win.showCal(cr.r.id, !on) }
                        }
                    }
                }
            }
        }
        Line { x: 18; width: parent.width - 36; y: mini.y - 6 }
        Item {
            id: mini
            property date month: new Date(win.shown.getFullYear(), win.shown.getMonth(), 1)
            property date drawn: month
            Component.onCompleted: drawn = month          // desde aquí la lleva el cambio con fundido
            Connections { target: win; function onShownChanged() { const m = new Date(win.shown.getFullYear(), win.shown.getMonth(), 1); if (m.getTime() !== mini.month.getTime()) mini.month = m } }
            onMonthChanged: if (win.pageView !== "") miniSw.run(month < drawn ? -1 : 1); else drawn = month
            Swap { id: miniSw; target: miniIn; shift: 10; onSwap: mini.drawn = mini.month }
            x: 13; width: 203; height: 36 + mg.height; anchors.bottom: parent.bottom; anchors.bottomMargin: 6
            Repeater {
                model: [ { i: "pan-start-symbolic", n: -1 }, { i: "pan-end-symbolic", n: 1 } ]
                Icon { required property var modelData; x: modelData.n < 0 ? 7 : mini.width - 7 - size; y: 11; size: 14; name: modelData.i; color: Theme.textSecondary
                       MouseArea { anchors.fill: parent; anchors.margins: -7; onClicked: mini.month = new Date(mini.month.getFullYear(), mini.month.getMonth() + parent.modelData.n, 1) } }
            }
            Item {
                id: miniIn
                anchors.fill: parent
                T { anchors.horizontalCenter: parent.horizontalCenter; y: 10; text: mini.drawn.toLocaleDateString(win.loc, Theme.dfmt("MMMM 'de' yyyy")); color: Theme.textSecondary; font.weight: Font.DemiBold }
                MiniMonth { id: mg; y: 36; width: parent.width; month: mini.drawn; onPicked: (d) => win.go(d) }
            }
        }
    }
    function accounts() { Launcher.launch("ajustes", "cuentas") }
    component Check: Rectangle {
        id: ck
        property color tint
        property bool on: true
        property string label
        signal toggled()
        width: 15; height: 15; radius: 4
        color: Qt.rgba(tint.r, tint.g, tint.b, on ? 1 : 0); border.width: 1.5; border.color: tint
        Behavior on color { ColorAnimation { duration: Theme.cFast } }
        Icon { anchors.centerIn: parent; name: "object-select-symbolic"; size: 11; color: Qt.rgba(0, 0, 0, 0.75); opacity: ck.on ? 1 : 0; scale: ck.on ? 1 : 0.5
               Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
               Behavior on scale { NumberAnimation { duration: Theme.tBase; easing: Theme.springSnappy } } }
        MouseArea { anchors.fill: parent; anchors.margins: -5; onClicked: ck.toggled() }
        KeyFocus { role: Accessible.CheckBox; on: ck.on; name: ck.label; onPress: ck.toggled() }
    }

    // ---- Contenido ---------------------------------------------------------------------------------------------
    Item {
        id: main
        x: win.sidebarWidth; width: parent.width - x; height: parent.height; clip: partSw.running   // recortar siempre obliga a repasar todo el mes en cada paso al cambiar el tamaño
        T {
            x: 15; y: 6
            text: win.pageView === "ano" ? win.page.getFullYear() : win.pageView === "dia" ? win.page.toLocaleDateString(win.loc, Theme.dfmt("d 'de' MMMM 'de' yyyy")) : win.monthTitle(win.pageView === "semana" ? win.monday(win.page) : win.page)
            opacity: body.opacity * (partSw.target ? partSw.target.opacity : 1)
            font.family: Theme.displayFor(32); font.pixelSize: 32; font.letterSpacing: Theme.track(32); font.weight: Font.Bold
        }
        Row {
            anchors.right: parent.right; anchors.rightMargin: 13; y: 14; spacing: 5
            ToolBtn { height: 26; icon: "pan-start-symbolic"; iconSize: 14; onClicked: win.move(-1) }
            ToolBtn { height: 26; text: qsTr("Hoy"); onClicked: win.go(win.now()) }
            ToolBtn { height: 26; icon: "pan-end-symbolic"; iconSize: 14; onClicked: win.move(1) }
        }
        Loader {
            id: body
            y: 52; width: parent.width; height: parent.height - 52
            sourceComponent: win.pageView === "mes" ? monthView : win.pageView === "ano" ? yearView : win.pageView === "" ? null : timeView
            // La primera vista, al momento; las demás se crean por partes entre fotogramas (de golpe eran hasta 110 ms parada
            // en un equipo lento) y entran cuando están enteras
            asynchronous: ready
            property bool ready: false
            onLoaded: ready = true
        }
        // Al cambiar de vista, fundido de todo; al pasar de mes, semana… las rayas se quedan quietas y solo cambia lo escrito
        // (`part` de cada vista): lo anterior se apaga hacia un lado y lo nuevo entra por el otro
        Swap { id: sw; target: body; busy: body.status === Loader.Loading; onSwap: win.draw() }
        Swap { id: partSw; target: body.item ? body.item.part : null; shift: 26; onSwap: win.draw() }
        // Rueda o panel táctil: pasar de mes (arriba y abajo) o de semana y día (a los lados)
        WheelHandler {
            property real acc: 0
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            target: null; orientation: win.pageView === "mes" ? Qt.Vertical : Qt.Horizontal
            enabled: win.pageView !== "ano" && !ed.open && !ask.open
            onWheel: (e) => { const d = win.pageView === "mes" ? e.angleDelta.y : e.angleDelta.x; if (wheelT.running || !d) return
                              if (acc * d < 0) acc = 0; acc += d; if (Math.abs(acc) >= 120) { win.move(acc > 0 ? -1 : 1); acc = 0; wheelT.restart() } }
        }
        Timer { id: wheelT; interval: 260 }
    }

    // Fondo del fin de semana; en la esquina inferior derecha sigue la curva de la ventana
    component WeekendBg: Item {
        id: wb
        property bool corner: false
        readonly property color c: Theme.tone("#1F1F1F", "#F7F7F7")
        Rectangle { anchors.fill: parent; anchors.rightMargin: wb.corner ? 1 : 0; anchors.bottomMargin: anchors.rightMargin; radius: wb.corner ? Theme.radiusWindow - 1 : 0; color: wb.c }
        Rectangle { visible: wb.corner; width: parent.width - 1; height: parent.height - 20; color: wb.c }
        Rectangle { visible: wb.corner; width: parent.width - 20; height: parent.height - 1; color: wb.c }
    }

    // Una línea de evento: banda (todo el día) o barrita + título (con hora)
    component EventLine: Item {
        id: el
        property var ev
        property string k
        property bool bandStart: true
        property Item area                  // donde se puede arrastrar
        readonly property bool gap: !!ev.gap
        readonly property bool band: gap || win.band(ev)
        readonly property bool last: !(ev.days > 1) || win.key(win.addDays(win.parse(ev.date), ev.days - 1)) === k
        readonly property bool firstDay: ev.date === k
        readonly property color c: ev.color
        readonly property bool on: win.openId !== "" && win.openId === ev.k     // elegido o con su ficha abierta, más vivo
        property real grow: win.marked(win.going, ev) ? 0 : 1
        Behavior on grow { NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
        NumberAnimation { id: opening; target: el; property: "grow"; from: 0; to: 1; duration: Theme.tSlow; easing: Theme.springSmooth }
        property bool fresh: false
        Component.onCompleted: if (fresh) opening.start()
        height: 17 * grow; opacity: win.drag && win.drag.ev.k === ev.k && !gap ? 0.35 : grow
        // Banda: redondeada solo donde empieza y donde acaba (el resto se sale y se recorta)
        Item { visible: el.band && !el.gap; width: parent.width; height: 17; clip: !el.firstDay || !el.last
               Rectangle { x: el.firstDay ? 3 : -12; width: parent.width - x + (el.last ? -3 : 12); height: parent.height; radius: height / 2; color: Qt.tint(Theme.windowBg, Qt.rgba(el.c.r, el.c.g, el.c.b, el.on ? 0.5 : 0.27))     // opaca: las rayas de los días no la parten
                           Behavior on color { ColorAnimation { duration: Theme.cFast } } } }
        Rectangle { visible: !el.band; x: 3; width: parent.width - 6; height: 17; radius: 6; color: Qt.rgba(el.c.r, el.c.g, el.c.b, el.on ? 0.27 : 0); Behavior on color { ColorAnimation { duration: Theme.cFast } } }
        Rectangle { visible: !el.band; x: 5; y: 3; width: 4; height: 11; radius: 2; color: el.c }
        // Cumpleaños: un regalo y el nombre (la frase entera no cabe en un día)
        Loader { active: !!el.ev.who; x: 9; y: 2; sourceComponent: Icon { name: "gift-symbolic"; size: 13; color: el.ink } }
        readonly property color ink: el.band ? Theme.tone(Qt.lighter(el.c, 1.15), Qt.darker(el.c, 1.7)) : Theme.textPrimary
        T { x: el.ev.who ? 26 : el.band ? 11 : 14; width: Math.min(implicitWidth, parent.width - x - (el.ev.who ? 9 : 4)); y: Math.round((17 - height) / 2); elide: Text.ElideRight; font.pixelSize: 12
            visible: !el.gap && (el.firstDay || !el.band || el.bandStart)
            text: el.ev.name || el.ev.title || ""; color: el.ink }
        MouseArea { id: elM; anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; enabled: !el.gap && el.ev.cal !== "festivos"; preventStealing: true
                    property point down
                    onPressed: (m) => { win.sel = el.ev.k; down = Qt.point(m.x, m.y); keys.forceActiveFocus() }
                    onClicked: (m) => { if (m.button === Qt.RightButton) win.menuFor(el, m.x, m.y, el.ev) }
                    onDoubleClicked: (m) => { if (m.button === Qt.LeftButton) win.showEvent(el, el.ev) }
                    onPositionChanged: (m) => { if (!(m.buttons & Qt.LeftButton) || el.ev.readOnly || !el.area) return
                                                if (!win.drag && Math.abs(m.x - down.x) + Math.abs(m.y - down.y) > 6) win.drag = { ev: el.ev, k: el.k, w: el.width, ox: down.x, oy: down.y }
                                                if (win.drag) { const p = mapToItem(el.area, m.x, m.y); el.area.dragTo(p.x, p.y) } }
                    onReleased: if (win.drag) el.area.dropped()          // lo último: al soltarlo, esta línea deja de existir
                    onCanceled: win.drag = null }
    }
    property var drag: null             // evento que se está arrastrando
    // Lo arrastrado, bajo el puntero, y el día donde caería
    component DragPill: Item {
        id: dp
        property real px: 0
        property real py: 0
        visible: !!win.drag; x: px - (win.drag ? win.drag.ox : 0); y: py - (win.drag ? win.drag.oy : 0); width: win.drag ? win.drag.w : 0; height: 17; z: 20; scale: win.drag ? 1.03 : 1
        Behavior on scale { NumberAnimation { duration: Theme.tFast; easing.type: Easing.OutCubic } }
        readonly property color c: win.drag ? win.drag.ev.color : "transparent"
        Rectangle { x: 1; y: 3; width: parent.width - 2; height: 18; radius: 9; color: Qt.rgba(0, 0, 0, 0.22) }
        Rectangle { x: 3; width: parent.width - 6; height: 17; radius: 8.5; color: Qt.tint(Theme.windowBg, Qt.rgba(dp.c.r, dp.c.g, dp.c.b, 0.6)) }
        T { x: 11; width: parent.width - 20; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; font.pixelSize: 12; text: win.drag ? win.drag.ev.title : "" }
    }

    Component {
        id: monthView
        Item {
            id: mv
            readonly property Item part: days
            readonly property Item ghostItem: mghost
            function itemFor(e) { for (let i = 0; i < cells.count; i++) { const c = cells.itemAt(i); if (c.k === e.date) return c.lineOf(e.k) || c } return null }
            Repeater {
                model: 7
                T { required property int index; x: Math.floor((index + 1) * mv.width / 7) - width - 11; y: 5; text: win.dowNames[index]; font.pixelSize: 16; color: index < 5 ? Theme.textPrimary : Theme.textSecondary }
            }
            Item {
                id: grid
                y: 31; width: parent.width; height: parent.height - y
                // Fondo del fin de semana y rayas de una pieza (no por celda): al cambiar el tamaño se mueven 13 piezas y no 130
                WeekendBg { x: Math.floor(5 * grid.width / 7); width: grid.width - x; height: grid.height; corner: !win.zoomed }
                Repeater { model: 6; Line { required property int index; vertical: true; x: Math.floor((index + 1) * grid.width / 7) - 1; height: grid.height; color: win.lineColor } }
                Repeater { model: 6; Line { required property int index; y: Math.floor(index * grid.height / 6); width: grid.width; color: win.lineColor } }
                // Día donde caería lo que se arrastra
                Rectangle {
                    readonly property Item c: days.hot >= 0 ? cells.itemAt(days.hot) : null
                    x: c ? c.x + 2 : 0; y: c ? c.y + 2 : 0; width: c ? c.width - 5 : 0; height: c ? c.height - 4 : 0; radius: 8; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
                    opacity: win.drag && c ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                }
                Item {
                    id: days
                    width: parent.width; height: parent.height
                    property int hot: -1
                    function at(x, y) { const c = Math.floor(x * 7 / width), r = Math.floor(y * 6 / height); return c < 0 || c > 6 || r < 0 || r > 5 ? -1 : r * 7 + c }
                    function dragTo(x, y) { pill.px = x; pill.py = y; hot = at(x, y) }
                    function dropped() {
                        const e = win.drag.ev, from = win.model.cells.findIndex(c => c.k === win.drag.k), to = hot; win.drag = null
                        if (to >= 0 && to !== from) win.change(e, { date: win.key(win.addDays(win.parse(e.date), to - from)) }, true)
                    }
                    Repeater {
                        id: cells
                        model: 42
                        Item {
                            id: cell
                            required property int index
                            readonly property var c: win.model.cells[index] || win.none
                            readonly property date d: c.d
                            readonly property bool inMonth: d.getMonth() === win.page.getMonth()
                            readonly property bool isToday: d.toDateString() === win.today.toDateString()
                            readonly property bool weekend: index % 7 >= 5
                            readonly property string k: c.k
                            // Solo se rehace si de verdad ha cambiado algo de ese día
                            property var evs: []
                            property string s: ""
                            function take() { if (c.s !== s) { s = c.s; evs = c.l } }
                            onCChanged: take()
                            Component.onCompleted: take()
                            function lineOf(id) { for (let i = 0; i < lines.count; i++) { const l = lines.itemAt(i); if (l && l.ev.k === id && l.visible) return l } return null }
                            readonly property int fit: Math.max(0, Math.floor((height - 34) / 19))    // 0: ventana muy baja, solo los números
                            Seen { id: seen; k: cell.k; list: cell.evs.slice(0, cell.shownEvs) }
                            readonly property int shownEvs: fit < 1 ? 0 : evs.length > fit ? Math.min(12, fit - 1) : Math.min(12, evs.length)
                            readonly property int hidden: { let n = 0; for (let i = shownEvs; i < evs.length; i++) if (!evs[i].gap) n++; return n }
                            x: Math.floor((index % 7) * grid.width / 7); y: Math.floor(Math.floor(index / 7) * grid.height / 6)
                            width: Math.floor((index % 7 + 1) * grid.width / 7) - x; height: Math.floor((Math.floor(index / 7) + 1) * grid.height / 6) - y
                            Rectangle { visible: cell.isToday; anchors.horizontalCenter: dn.horizontalCenter; anchors.verticalCenter: dn.verticalCenter; width: 27; height: 27; radius: 13.5; color: win.todayRed }
                            T { id: dn; anchors.right: parent.right; anchors.rightMargin: 11; y: 6
                                text: cell.d.getDate() === 1 ? cell.d.toLocaleDateString(win.loc, Theme.dfmt("d MMM")).replace(".", "") : cell.d.getDate()
                                font.pixelSize: 16; font.weight: Font.DemiBold; color: cell.isToday ? "white" : cell.inMonth && !cell.weekend ? Theme.textPrimary : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } opacity: cell.inMonth ? 1 : 0.5 }
                            Column {
                                y: 32; width: parent.width; spacing: 2
                                Repeater {
                                    // Las líneas se crean una vez y al cambiar de alto solo se muestran u ocultan
                                    id: lines
                                    model: cell.evs.slice(0, 12)
                                    EventLine { required property var modelData; required property int index; visible: index < cell.shownEvs; ev: modelData; fresh: seen.fresh(modelData); k: cell.k; width: cell.width; bandStart: cell.index % 7 === 0; area: days }
                                }
                                T { visible: cell.fit > 0 && cell.hidden > 0; x: 14; text: qsTr("%1 más…").arg(cell.hidden); color: Theme.textSecondary; font.pixelSize: 12
                                    MouseArea { anchors.fill: parent; onClicked: win.open("dia", cell.d) } }
                            }
                            MouseArea { anchors.fill: parent; z: -1; onPressed: { win.sel = ""; keys.forceActiveFocus() } onDoubleClicked: win.newEvent(cell.k) }
                        }
                    }
                    // El evento que se está escribiendo, ya en su día
                    EventLine {
                        id: mghost
                        readonly property int i: { if (!ghost.on) return -1; for (let j = 0; j < 42; j++) if ((win.model.cells[j] || win.none).k === ghost.date) return j; return -1 }
                        readonly property Item c: i >= 0 ? cells.itemAt(i) : null
                        visible: c !== null; k: ghost.date; ev: ({ k: "+", title: ghost.title, color: ghost.color, date: ghost.date, time: ghost.time, dur: ghost.dur, days: 1, cal: "" })
                        x: c ? c.x : 0; width: c ? c.width : 0; y: c ? c.y + 32 + 19 * Math.min(c.evs.length, Math.max(0, c.fit - 1)) : 0
                        Rectangle { z: -1; x: 1; y: -1; width: parent.width - 3; height: 19; radius: 9; color: Theme.windowBg }
                    }
                    DragPill { id: pill }
                }
            }
        }
    }

    // Día y Semana: horas en vertical, banda de «todo el día» arriba y línea roja en la hora actual
    Component {
        id: timeView
        Item {
            id: tv
            readonly property Item part: heads
            readonly property Item ghostItem: ghost.time === "" ? hghost : tghost
            readonly property int n: win.pageView === "dia" ? 1 : 7
            readonly property date start: win.pageView === "dia" ? win.page : win.monday(win.page)
            readonly property int ghostCol: { if (!ghost.on) return -1; for (let i = 0; i < n; i++) if ((win.model.cells[i] || win.none).k === ghost.date) return i; return -1 }
            function itemFor(e) { for (let i = 0; i < cols.count; i++) { const b = cols.itemAt(i).boxOf(e.k); if (b) return b } for (let i = 0; i < hds.count; i++) { const l = hds.itemAt(i).lineOf(e.k); if (l) return l } return null }
            readonly property real lw: 58
            readonly property real cw: (width - lw) / n
            function cx(i) { return Math.round(lw + i * cw) }       // en puntos enteros: las bandas de varios días no se parten
            readonly property real hh: 46
            readonly property int allRows: Math.min(4, Math.max(win.model.rows, ghostCol >= 0 && ghost.time === "" ? (win.model.cells[ghostCol] || win.none).l.length + 1 : 0))
            property real topH: 40 + 8 + Math.max(1, allRows) * 19
            Behavior on topH { enabled: !sw.running; NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
            T { x: 5; width: tv.lw - 13; y: 48; horizontalAlignment: Text.AlignRight; text: qsTr("todo el día"); font.pixelSize: 10; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 9; color: Theme.textSecondary }
            Item {
                id: heads
                width: parent.width; height: tv.topH
                property int hot: -1
                function dragTo(x, y) { hpill.px = x; hpill.py = y; hot = x < tv.lw ? -1 : Math.min(tv.n - 1, Math.floor((x - tv.lw) / tv.cw)) }
                function dropped() { const e = win.drag.ev, from = win.model.cells.findIndex(c => c.k === win.drag.k); win.drag = null; if (hot >= 0 && hot !== from) win.change(e, { date: win.key(win.addDays(win.parse(e.date), hot - from)) }, true) }
                Repeater {
                    id: hds
                    model: tv.n
                    Item {
                        id: head
                        required property int index
                        readonly property var c: win.model.cells[index] || win.none
                        readonly property date d: c.d
                        readonly property string k: c.k
                        readonly property bool isT: d.toDateString() === win.today.toDateString()
                        property var evs: []
                        property string s: ""
                        function take() { if (c.s !== s) { s = c.s; evs = c.l.slice(0, 4) } }
                        onCChanged: take()
                        Component.onCompleted: take()
                        function lineOf(id) { for (let i = 0; i < hl.count; i++) if (hl.itemAt(i).ev.k === id) return hl.itemAt(i); return null }
                        Seen { id: hseen; k: head.k; list: head.evs }
                        x: tv.cx(index); width: tv.cx(index + 1) - x; height: tv.topH
                        Rectangle { visible: head.d.getDay() % 6 === 0; anchors.fill: parent; color: Theme.tone("#1F1F1F", "#F7F7F7") }
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter; y: 7; spacing: 5
                            T { anchors.verticalCenter: parent.verticalCenter; text: win.pageView === "dia" ? win.cap(head.d.toLocaleDateString(win.loc, "dddd")) : win.dowNames[head.index]; font.pixelSize: 15; color: Theme.textSecondary }
                            Rectangle { width: Math.max(26, hd.implicitWidth); height: 26; radius: 13; color: head.isT ? win.todayRed : "transparent"
                                        T { id: hd; anchors.centerIn: parent; text: head.d.getDate(); font.pixelSize: 16; font.weight: Font.DemiBold; color: head.isT ? "white" : Theme.textPrimary } }
                        }
                        Line { y: 40; width: parent.width; color: win.lineColor }
                        Line { vertical: true; y: 40; height: parent.height - 40; color: win.lineColor }
                        Column { y: 44; width: parent.width; spacing: 2
                                 Repeater { id: hl; model: head.evs
                                            EventLine { required property var modelData; ev: modelData; fresh: hseen.fresh(modelData); k: head.k; width: head.width; bandStart: head.index === 0; area: heads } } }
                        Rectangle { y: 41; x: 2; width: parent.width - 3; height: parent.height - 43; radius: 8; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16); opacity: win.drag && !win.drag.box && heads.hot === head.index ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                        MouseArea { anchors.fill: parent; z: -1; onPressed: { win.sel = ""; keys.forceActiveFocus() } onDoubleClicked: if (mouseY > 40) win.newEvent(head.k); onClicked: if (tv.n > 1 && mouseY < 40) win.open("dia", head.d) }
                    }
                }
                EventLine { id: hghost; visible: tv.ghostCol >= 0 && ghost.time === ""; k: ghost.date; ev: ({ k: "+", title: ghost.title, color: ghost.color, date: ghost.date, time: "", days: 1, cal: "" })
                            x: tv.cx(Math.max(0, tv.ghostCol)); width: tv.cw; y: 44 + 19 * Math.min(3, (win.model.cells[Math.max(0, tv.ghostCol)] || win.none).l.length) }
                DragPill { id: hpill; visible: !!win.drag && !win.drag.box }
            }
            Line { y: tv.topH - 1; width: parent.width; color: win.lineColor }
            Repeater {
                model: tv.n
                WeekendBg { required property int index; visible: win.addDays(tv.start, index).getDay() % 6 === 0; corner: index === tv.n - 1 && !win.zoomed
                            x: tv.cx(index); y: tv.topH; width: tv.cx(index + 1) - x; height: tv.height - y }
            }
            Flickable {
                id: tf
                y: tv.topH; width: parent.width; height: parent.height - y; contentHeight: 24 * tv.hh + 12; clip: true; boundsBehavior: Flickable.StopAtBounds
                OverlayScroll { flick: tf }
                Component.onCompleted: contentY = Math.max(0, Math.min(contentHeight - (win.height - 52 - 52 - tv.topH), (win.today.getHours() - 3) * tv.hh))
                NumberAnimation { id: roll; target: tf; property: "contentY"; duration: Theme.tSlow; easing: Theme.springSmooth }
                // Que se vea entero lo que se acaba de crear
                function reveal(a, b) { const top = Math.max(0, a - 24), t = Math.min(contentHeight - height, b + 24 - height); const to = contentY > top ? top : contentY < t ? t : contentY; if (to !== contentY) { roll.to = to; roll.restart() } }
                Repeater {
                    model: tv.n
                    Line { required property int index; vertical: true; x: tv.cx(index); height: tf.contentHeight; color: win.lineColor }
                }
                Repeater {
                    model: 24
                    Item { required property int index; y: 6 + index * tv.hh; width: tv.width; height: 1
                           Line { x: tv.lw; width: parent.width - x; color: win.lineColor }
                           T { x: 0; width: tv.lw - 8; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignRight; visible: parent.index > 0 && Math.abs(parent.y - nowLine.y) > 9
                               text: Settings.clock24 ? win.two(parent.index) + ":00" : (parent.index % 12 || 12) + (Theme.english ? (parent.index < 12 ? " AM" : " PM") : parent.index < 12 ? " a. m." : " p. m."); font.pixelSize: 11; color: Theme.textSecondary } }
                }
                // Los eventos y la hora actual se van y entran con las cabeceras de arriba
                Item {
                    width: parent.width; height: tf.contentHeight; opacity: heads.opacity
                    transform: Translate { x: partSw.offset }
                    id: hoursIt
                    // Arrastrar: a otra hora u otro día (de cuarto en cuarto de hora) o, por abajo, cambiar cuánto dura
                    property var mv: null           // { ev, col, s, dur, size, grab }
                    function minuteAt(y) { return (y - 6) / tv.hh * 60 }
                    function snap(m) { return Math.round(m / 15) * 15 }
                    function dragBox(x, y) {
                        const o = Object.assign({}, mv), m = minuteAt(y)
                        if (o.size) o.dur = Math.max(15, snap(m) - o.s)
                        else { o.s = Math.max(0, Math.min(1425, snap(m - o.grab))); o.col = Math.max(0, Math.min(tv.n - 1, Math.floor((x - tv.lw) / tv.cw))) }
                        if (o.s !== mv.s || o.dur !== mv.dur || o.col !== mv.col) mv = o
                        edge.dir = y < tf.contentY + 18 ? -1 : y > tf.contentY + tf.height - 18 ? 1 : 0; edge.px = x; edge.py = y
                    }
                    function dropBox() {
                        const o = mv, e = o.ev, c = {}; edge.dir = 0; mv = null
                        if (o.size) { if (o.dur !== e.dur) c.dur = o.dur }
                        else { const k = win.model.cells[o.col].k, d = win.key(win.addDays(win.parse(k), -o.part)); if (d !== e.date) c.date = d; const t = win.two(Math.floor(o.s / 60)) + ":" + win.two(o.s % 60); if (!o.part && t !== e.time) c.time = t }
                        for (const x in c) { win.change(e, c, true); return }
                    }
                    Timer { id: edge; property int dir: 0; property real px; property real py; interval: 16; repeat: true; running: dir !== 0 && !!hoursIt.mv
                            onTriggered: { const y = Math.max(0, Math.min(tf.contentHeight - tf.height, tf.contentY + dir * 7)); if (y === tf.contentY) return; const d = y - tf.contentY; tf.contentY = y; hoursIt.dragBox(px, py + d) } }
                    Repeater {
                        id: cols
                        model: tv.n
                        Item {
                            id: col
                            required property int index
                            readonly property var c: win.model.cells[index] || win.none
                            readonly property string k: c.k
                            x: tv.cx(index); y: 6; width: tv.cx(index + 1) - x; height: 24 * tv.hh
                            property var evs: []
                            property string s: ""
                            function take() { if (c.ts !== s) { s = c.ts; evs = c.t } }
                            onCChanged: take()
                            Component.onCompleted: take()
                            function boxOf(id) { for (let i = 0; i < boxes.count; i++) if (boxes.itemAt(i).ev.k === id) return boxes.itemAt(i); return null }
                            Seen { id: cseen; k: col.k; list: col.evs }
                            // Doble clic: una hora. Arrastrar en un hueco: lo que se abarque
                            MouseArea {
                                anchors.fill: parent; preventStealing: true
                                property real y0: 0
                                property bool drawing: false
                                function hm(m) { return win.two(Math.floor(m / 60)) + ":" + win.two(m % 60) }
                                function span(y) { const a = Math.floor(Math.min(y0, y) / tv.hh * 4) * 15, b = Math.ceil(Math.max(y0, y) / tv.hh * 4) * 15; return [Math.max(0, Math.min(1425, a)), Math.min(1440, Math.max(a + 15, b))] }
                                onPressed: (m) => { win.sel = ""; keys.forceActiveFocus(); y0 = m.y; drawing = false }
                                onPositionChanged: (m) => { if (!drawing && Math.abs(m.y - y0) < 8) return; drawing = true; const r = span(m.y); ghost.date = col.k; ghost.time = hm(r[0]); ghost.dur = r[1] - r[0]; ghost.on = true }
                                onReleased: (m) => { if (!drawing) return; drawing = false; const r = span(m.y); win.newEvent(col.k, hm(r[0]), r[1] - r[0]) }
                                onCanceled: { drawing = false; ghost.on = false }
                                onDoubleClicked: (m) => win.newEvent(col.k, hm(Math.min(23, Math.floor(m.y / tv.hh)) * 60), 60)
                            }
                            Repeater {
                                id: boxes
                                model: col.evs
                                HourBox {
                                    id: ebx
                                    required property var modelData
                                    ev: modelData.ev
                                    property real grow: win.marked(win.going, ev) ? 0 : 1
                                    Behavior on grow { NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
                                    NumberAnimation { id: ebxIn; target: ebx; property: "grow"; from: 0; to: 1; duration: Theme.tBase; easing: Theme.springSmooth }
                                    Component.onCompleted: if (cseen.fresh(ev)) ebxIn.start()
                                    opacity: hoursIt.mv && hoursIt.mv.ev.k === ev.k ? 0.35 : grow; scale: 0.94 + 0.06 * grow
                                    x: 2 + modelData.col * (tv.cw - 6) / modelData.cols; width: (tv.cw - 6) / modelData.cols - 1
                                    y: modelData.s / 60 * tv.hh + 1; height: Math.min(24 * tv.hh - y, (modelData.e - modelData.s) / 60 * tv.hh - 2)
                                    label: modelData.cut ? "" : win.clock(ev.time)
                                    MouseArea {
                                        id: ebM
                                        anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; preventStealing: true; hoverEnabled: true
                                        property point down
                                        readonly property bool foot: !ebx.ev.readOnly && !ebx.modelData.more && mouseY > height - 7
                                        property bool sizing: false
                                        cursorShape: foot || sizing ? Qt.SizeVerCursor : Qt.ArrowCursor
                                        onPressed: (m) => { win.sel = ebx.ev.k; down = Qt.point(m.x, m.y); sizing = foot; keys.forceActiveFocus() }
                                        onClicked: (m) => { if (m.button === Qt.RightButton) win.menuFor(ebx, m.x, m.y, ebx.ev) }
                                        onDoubleClicked: (m) => { if (m.button === Qt.LeftButton) win.showEvent(ebx, ebx.ev) }
                                        onPositionChanged: (m) => {
                                            if (!(m.buttons & Qt.LeftButton) || ebx.ev.readOnly) return
                                            if (!hoursIt.mv && Math.abs(m.x - down.x) + Math.abs(m.y - down.y) > 5) {
                                                const d = ebx.modelData, day = Math.round((win.parse(col.k) - win.parse(ebx.ev.date)) / 86400000), st = parseInt(ebx.ev.time.slice(0, 2)) * 60 + parseInt(ebx.ev.time.slice(3, 5))
                                                hoursIt.mv = { ev: ebx.ev, col: col.index, part: day, s: sizing && day ? -1440 * day + st : d.s, dur: sizing ? ebx.ev.dur : d.e - d.s, size: sizing, grab: down.y / tv.hh * 60 }
                                            }
                                            if (hoursIt.mv) { const p = mapToItem(hoursIt, m.x, m.y); hoursIt.dragBox(p.x, p.y) }
                                        }
                                        onReleased: { sizing = false; if (hoursIt.mv) hoursIt.dropBox() }       // lo último, igual que arriba
                                        onCanceled: { sizing = false; hoursIt.mv = null; edge.dir = 0 }
                                    }
                                }
                            }
                        }
                    }
                    // Lo que se arrastra, donde va a caer
                    HourBox {
                        readonly property var o: hoursIt.mv
                        visible: !!o; z: 5; live: true; ev: o ? o.ev : win.none
                        readonly property int from: o ? Math.max(0, o.s) : 0
                        x: o ? tv.cx(o.col) + 2 : 0; width: tv.cw - 7; y: 6 + from / 60 * tv.hh + 1; height: o ? Math.max(18, Math.min(1440 - from, o.dur - (from - o.s)) / 60 * tv.hh - 2) : 0
                        label: o ? win.hm(o.s) + " – " + win.hm(o.s + o.dur) : ""
                        Behavior on y { enabled: !!hoursIt.mv && !hoursIt.mv.size; NumberAnimation { duration: Theme.tPress; easing.type: Easing.OutCubic } }
                        Behavior on x { enabled: !!hoursIt.mv; NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
                    }
                    // El que se está escribiendo
                    HourBox {
                        id: tghost
                        visible: tv.ghostCol >= 0 && ghost.time !== ""; z: 4; live: true; ev: ({ k: "+", title: ghost.title, color: ghost.color })
                        readonly property int st: ghost.time === "" ? 0 : parseInt(ghost.time.slice(0, 2)) * 60 + parseInt(ghost.time.slice(3, 5))
                        x: tv.cx(Math.max(0, tv.ghostCol)) + 2; width: tv.cw - 7; y: 6 + st / 60 * tv.hh + 1; height: Math.max(18, Math.min(1440 - st, ghost.dur) / 60 * tv.hh - 2)
                        label: win.hm(st) + " – " + win.hm(st + ghost.dur)
                        onVisibleChanged: if (visible) tf.reveal(y, y + height)
                    }
                    Item {
                        id: nowLine
                        readonly property int col: Math.round((win.parse(win.key(win.today)) - win.parse(win.key(tv.start))) / 86400000)
                        readonly property bool shownNow: col >= 0 && col < tv.n
                        y: shownNow ? 6 + (win.today.getHours() + win.today.getMinutes() / 60) * tv.hh : -100; width: tv.width; visible: shownNow
                        Rectangle { x: tv.lw; width: parent.width - x; height: 1; color: win.todayRed; opacity: 0.45 }
                        Rectangle { x: tv.cx(nowLine.col); width: tv.cx(nowLine.col + 1) - x; height: 2; y: -0.5; color: win.todayRed }
                        Rectangle { x: tv.lw - width; anchors.verticalCenter: parent.top; width: Math.ceil(nt.implicitWidth) + 10; height: 17; radius: 8.5; color: win.todayRed
                                    T { id: nt; anchors.centerIn: parent; text: Settings.clock24 ? win.two(win.today.getHours()) + ":" + win.two(win.today.getMinutes()) : (win.today.getHours() % 12 || 12) + ":" + win.two(win.today.getMinutes()); font.pixelSize: 11; font.weight: Font.DemiBold; color: "white" } }
                    }
                }
            }
        }
    }

    function clock(t) { return Theme.hour(t) }
    function hm(m) { m = (m % 1440 + 1440) % 1440; return clock(two(Math.floor(m / 60)) + ":" + two(m % 60)) }
    // Un evento en las horas de Día y Semana
    component HourBox: Rectangle {
        id: hb
        property var ev
        property string label: ""
        property bool live: false               // se está moviendo o escribiendo
        readonly property color c: ev.color || Theme.blue
        readonly property bool on: live || (win.openId !== "" && win.openId === ev.k)
        readonly property color ink: Theme.tone(Qt.lighter(c, 1.25), Qt.darker(c, 1.8))
        radius: 6; clip: true
        color: Theme.tone(Qt.tint("#181818", Qt.rgba(c.r, c.g, c.b, on ? 0.5 : 0.30)), Qt.tint("#FFFFFF", Qt.rgba(c.r, c.g, c.b, on ? 0.42 : 0.22)))
        Behavior on color { enabled: !hb.live; ColorAnimation { duration: Theme.cFast } }
        Rectangle { x: 3; y: 3; width: 4; height: parent.height - 6; radius: 2; color: hb.c }
        T { x: 12; y: hb.height < 24 ? Math.round((hb.height - height) / 2) : 4; width: parent.width - 16; elide: Text.ElideRight; text: hb.ev.title || ""; font.pixelSize: 12; font.weight: Font.DemiBold; color: hb.ink }
        T { id: hbT; x: 12; y: 20; visible: parent.height > 36; width: parent.width - 16; elide: Text.ElideRight; text: hb.label; font.pixelSize: 11; color: hb.ink; opacity: 0.8 }
        T { x: 12; y: hb.label === "" ? 20 : 35; visible: parent.height > 52 && text !== ""; width: parent.width - 16; elide: Text.ElideRight; text: hb.ev.place || ""; font.pixelSize: 11; color: hb.ink; opacity: 0.8 }
    }

    Component {
        id: yearView
        Flickable {
            id: yv
            readonly property Item part: yg
            contentHeight: yg.height + 24; clip: true; boundsBehavior: Flickable.StopAtBounds
            OverlayScroll { flick: yv }
            readonly property int cols: width > 820 ? 4 : 3
            Grid {
                id: yg
                x: 16; y: 8; width: parent.width - 32; columns: yv.cols; columnSpacing: 26; rowSpacing: 14
                Repeater {
                    model: 12
                    Item {
                        id: ym
                        required property int index
                        readonly property bool cur: index === win.today.getMonth() && win.page.getFullYear() === win.today.getFullYear()
                        width: (yg.width - (yv.cols - 1) * 26) / yv.cols; height: 28 + ymm.height
                        T { x: 6; text: win.cap(new Date(2026, ym.index, 1).toLocaleDateString(win.loc, "MMMM")); font.pixelSize: 16; font.weight: Font.Bold; color: ym.cur ? win.todayRed : Theme.textPrimary
                            MouseArea { anchors.fill: parent; onClicked: win.open("mes", new Date(win.page.getFullYear(), ym.index, 1)) } }
                        MiniMonth { id: ymm; y: 26; width: parent.width; rh: Math.max(15, Math.min(24, ((yv.height - 44) / Math.ceil(12 / yv.cols) - 28) / 7)); month: new Date(win.page.getFullYear(), ym.index, 1); onPicked: (d) => win.open("dia", d) }
                    }
                }
            }
        }
    }

    // ---- Buscar --------------------------------------------------------------------------------------------------
    Popover {
        id: findPop; glide: false
        Column {
            width: 280; spacing: 6
            Rectangle { width: parent.width; height: 30; radius: 15; color: Theme.toolFill
                FieldInset { radius: parent.radius; focused: findIn.activeFocus }
                Icon { x: 9; anchors.verticalCenter: parent.verticalCenter; name: Icons.search; size: 14; color: Theme.textSecondary }
                TextInput { id: findIn; cursorDelegate: TextCursor {} x: 30; width: parent.width - 42; anchors.verticalCenter: parent.verticalCenter; clip: true; color: Theme.textPrimary
                            font.family: Theme.fontFamily; font.pixelSize: 13; selectionColor: Theme.textSelection
                            onAccepted: if (findList.hits.length) findList.pick(findList.hits[0])
                            FieldHint { x: 2; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Buscar"); color: Theme.textSecondary; font: parent.font } } }
            Column {
                id: findList
                readonly property var hits: { Agenda.rev; const q = findIn.text.trim(), o = []; if (q !== "") for (const e of Agenda.search(q, win.key(win.today), 8)) o.push(Object.assign({ hit: e.id + "|" + e.occ }, e)); return o }
                function pick(e) { findPop.hide(); win.go(win.parse(e.date)); win.sel = e.id + "|" + e.occ }
                Keyed { id: findK; list: findList.hits; key: "hit"; linger: Theme.tSlow }
                Repeater {
                    model: findK.model
                    Desplegable { id: fr; required property string k; required property bool out; readonly property var modelData: findK.map[k]; width: 280; open: !out; arrive: true
                        Item { width: 280; height: 44
                            Rectangle { width: 280; height: 38; radius: 8; color: frM.containsMouse ? Theme.fillHover : Theme.clear; Behavior on color { ColorAnimation { duration: Theme.cPress } }
                                Rectangle { x: 6; y: 6; width: 4; height: 26; radius: 2; color: fr.modelData.color }
                                T { x: 18; y: 4; width: 254; elide: Text.ElideRight; text: fr.modelData.title; font.weight: Font.Medium }
                                T { x: 18; y: 20; width: 254; elide: Text.ElideRight; text: win.parse(fr.modelData.date).toLocaleDateString(win.loc, Theme.dfmt("dddd, d MMM yyyy")) + (fr.modelData.time ? " · " + win.clock(fr.modelData.time) : "") + (fr.modelData.place ? " · " + fr.modelData.place : ""); font.pixelSize: 11; color: Theme.textSecondary }
                                MouseArea { id: frM; anchors.fill: parent; hoverEnabled: true; onClicked: findList.pick(fr.modelData) } } }
                    }
                }
                Desplegable { width: 280; open: findIn.text.trim() !== "" && findList.hits.length === 0
                              T { text: qsTr("Sin resultados"); color: Theme.textSecondary; width: 280; horizontalAlignment: Text.AlignHCenter; topPadding: 6; bottomPadding: 6 } }
            }
        }
    }

    // ---- Editar calendario (doble clic o clic derecho) ---------------------------------------------------------------
    Popover {
        id: calPop
        property string cid: ""
        property string pick: ""         // color que se está eligiendo en la rueda: se guarda al parar
        Timer { id: calLater; interval: 260; onTriggered: if (calPop.pick !== "") { Agenda.setCalendar(calPop.cid, { color: calPop.pick }); calPop.pick = "" } }
        readonly property var c: { Agenda.rev; return cid === "" ? ({}) : Agenda.calendar(cid) }
        readonly property var acc: c.account ? Accounts.get(c.account) : ({})
        function edit(item, id) { cid = id; calName.text = Agenda.calendar(id).name || ""; show(item); calName.forceActiveFocus(); calName.selectAll() }
        onClosed: { calLater.triggered(); if (calName.text.trim() !== "" && c.id === cid && calName.text.trim() !== c.name) Agenda.setCalendar(cid, { name: calName.text.trim() }) }
        Column {
            width: 236; spacing: 10
            Rectangle { width: parent.width; height: 28; radius: 8; color: Theme.tileFill
                FieldInset { radius: parent.radius; focused: calName.activeFocus }
                TextInput { id: calName; cursorDelegate: TextCursor {} anchors.fill: parent; anchors.leftMargin: 9; anchors.rightMargin: 9; verticalAlignment: TextInput.AlignVCenter; clip: true
                            color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; selectionColor: Theme.textSelection; onAccepted: calPop.hide() } }
            Row { spacing: 9
                  Repeater { model: [Theme.red, Theme.orange, Theme.yellow, "#63DA38", Theme.blue, Theme.purple, "#A2845E"]
                             Rectangle { required property string modelData; width: 20; height: 20; radius: 10; color: modelData; border.width: calPop.c.color && Qt.colorEqual(calPop.c.color, modelData) ? 2.5 : 0; border.color: Theme.textPrimary
                                         Behavior on border.width { NumberAnimation { duration: Theme.tFast } }
                                         MouseArea { anchors.fill: parent; onClicked: Agenda.setCalendar(calPop.cid, { color: String(parent.modelData) }) } } }
                  ColorWell { id: calWell; width: 32; height: 20; value: calPop.pick || calPop.c.color || "gray"; onPicked: (v) => { calPop.pick = String(v); calLater.restart() }
                              Tip { text: qsTr("Otro color…") } } }
            T { visible: !!calPop.c.ro; width: parent.width; wrapMode: Text.WordWrap; text: qsTr("Calendario de solo lectura"); color: Theme.textSecondary; font.pixelSize: 11 }
            Btn { danger: true; text: calPop.acc.type === "ics" ? qsTr("Cancelar la suscripción") : qsTr("Eliminar calendario"); visible: calPop.acc.type === "ics" || !calPop.c.ro; enabled: win.calendars.length > 1; onClicked: { const id = calPop.cid; calName.text = ""; calPop.hide(); win.removeCal(id) } }
        }
    }

    component Btn: Rectangle {
        id: bb
        property string text
        property bool primary: false
        property bool danger: false
        signal clicked()
        width: Math.max(80, bbt.implicitWidth + 24); height: 26; radius: 13
        color: primary ? (bbm.pressed ? Theme.accentSelected : Theme.accent) : bbm.pressed ? Theme.fillPressed : bbm.containsMouse ? Theme.fillHover : Theme.tone(Qt.rgba(1, 1, 1, 0.12), Qt.rgba(0, 0, 0, 0.06))
        opacity: enabled ? 1 : 0.45
        Behavior on color { ColorAnimation { duration: Theme.cPress } }
        Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        Text { id: bbt; anchors.centerIn: parent; text: bb.text; color: bb.primary ? "white" : bb.danger ? Theme.red : Theme.textPrimary
               font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: bb.primary ? Font.DemiBold : Font.Normal }
        MouseArea { id: bbm; anchors.fill: parent; enabled: bb.enabled; hoverEnabled: true; onClicked: bb.clicked() }
        KeyFocus { name: bb.text; onPress: bb.clicked() }
    }
    // ---- Teclado y menús ---------------------------------------------------------------------------------------------
    Item {
        id: keys
        focus: true
        Keys.onLeftPressed: win.move(-1); Keys.onRightPressed: win.move(1)
        Keys.onPressed: (e) => {
            if ((e.key === Qt.Key_Backspace || e.key === Qt.Key_Delete) && win.sel !== "") { const x = win.find(win.sel); if (x && !x.readOnly) win.remove(x); e.accepted = true }
            else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && win.sel !== "") { win.open1(); e.accepted = true }
            else if (e.key === Qt.Key_Escape) win.sel = ""
        }
    }
    function act(a) {
        if (a === "close") win.closeRequested(); else if (a === "newEvent") newNow(); else if (a === "newCalendar") { const id = addCal(""); if (id) Qt.callLater(calRep.edit, id) }
        else if (a === "undo") { if (Agenda.canUndo) Agenda.undo() } else if (a === "today") go(now()); else if (a.indexOf("view-") === 0) open(a.slice(5))
        else if (a === "prev") move(-1); else if (a === "next") move(1); else if (a === "refresh") Accounts.sync(); else if (a === "accounts") accounts(); else if (a === "search") { findIn.text = ""; findPop.show(findBtn); findIn.forceActiveFocus() }
        else if (a === "subscribe") subL.start()
    }
    // Suscribirse sin salir de la app
    AccountLater { id: subL; anchors.fill: parent; z: 945; topInset: win.titlebarHeight; function start() { choose("ics") } }
    Shortcut { sequence: "Ctrl+N"; onActivated: win.act("newEvent") }
    Shortcut { sequence: "Ctrl+Z"; onActivated: win.act("undo") }
    Shortcut { sequence: "Ctrl+T"; onActivated: win.act("today") }
    Shortcut { sequence: "Ctrl+R"; onActivated: win.act("refresh") }
    Shortcut { sequence: "Ctrl+F"; onActivated: win.act("search") }
    Shortcut { sequence: "Ctrl+1"; onActivated: win.act("view-dia") }
    Shortcut { sequence: "Ctrl+2"; onActivated: win.act("view-semana") }
    Shortcut { sequence: "Ctrl+3"; onActivated: win.act("view-mes") }
    Shortcut { sequence: "Ctrl+4"; onActivated: win.act("view-ano") }
    Connections { target: AppActions; function onOpenAsked(o) { win.openThis(o) } function onActionInvoked(a) { win.act(a) } }
}
