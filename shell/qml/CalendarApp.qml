import QtQuick
import BCShell

// Calendario de macOS 27: barra lateral con los calendarios (casilla de color) y el mini mes, vistas Día, Semana, Mes y Año,
// eventos con hora (barrita de color) o de todo el día (banda, también de varios días), búsqueda y festivos de España.
// Doble clic en un día o en una hora crea un evento. Datos en ~/.local/share/bc/calendario.json y calendarios.json.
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
    // Lo que está dibujado: al pasar de mes o de vista, primero se va lo anterior y después entra lo nuevo (turn)
    property date page: shown
    property string pageView: ""
    property var events: []            // [{id, date: "yyyy-MM-dd", days, title, time, dur, color, cal}]
    property var calendars: []         // [{id, name, color, on}]
    property string curCal: "casa"     // calendario de los eventos nuevos
    property bool festivos: true
    property string editDate: ""
    readonly property var loc: Qt.locale(AppConfig.language)
    readonly property var colors: [Theme.blue, Theme.red, Theme.green, Theme.orange, Theme.purple]
    readonly property var dowNames: [qsTr("lun"), qsTr("mar"), qsTr("mié"), qsTr("jue"), qsTr("vie"), qsTr("sáb"), qsTr("dom")]
    readonly property color lineColor: Theme.dark ? "#292929" : "#ECECEE"
    readonly property color todayRed: Theme.dark ? Theme.red : "#FF3B30"

    function two(n) { return ("0" + n).slice(-2) }
    function key(d) { return d.getFullYear() + "-" + two(d.getMonth() + 1) + "-" + two(d.getDate()) }
    function parse(k) { return new Date(k + "T12:00:00") }
    function addDays(d, n) { return new Date(d.getFullYear(), d.getMonth(), d.getDate() + n) }
    function monday(d) { return addDays(d, -((d.getDay() + 6) % 7)) }
    function cap(s) { return s.charAt(0).toUpperCase() + s.slice(1) }
    function monthTitle(d) { return cap(d.toLocaleDateString(loc, "MMMM")) + (Theme.english ? " " : " de ") + d.getFullYear() }

    // ---- Datos -------------------------------------------------------------------------------------------
    function load() {
        try { events = JSON.parse(Quick.readData("calendario") || "[]") } catch (e) { events = [] }
        let c = null
        try { c = JSON.parse(Quick.readData("calendarios") || "null") } catch (e) {}
        calendars = c && c.lista && c.lista.length ? c.lista : [
            { id: "casa", name: qsTr("Casa"), color: Theme.blue, on: true }, { id: "trabajo", name: qsTr("Trabajo"), color: "#63DA38", on: true },
            { id: "estudio", name: qsTr("Estudio"), color: Theme.orange, on: true }, { id: "familia", name: qsTr("Familia"), color: Theme.purple, on: true } ]
        festivos = !c || c.festivos !== false
        curCal = calendars[0].id
    }
    function save() { Quick.writeData("calendario", JSON.stringify(events)) }
    // Bajas sin golpe: lo que se borra (o el calendario que se apaga) se cierra antes de irse. `going`: id del evento, o «cal:» y
    // el del calendario. Las altas las ve cada día comparando con lo que enseñaba (Seen): lo nuevo se abre sitio
    property var going: ""
    property var gone: null
    function marked(m, ev) { return m !== "" && (m === ev.id || m === "cal:" + (ev.cal || "casa")) }
    component Seen: QtObject {
        property string k
        property var list: []
        property string was: "-"
        property var ids: []
        function fresh(ev) { return !Theme.reduced && was === k && ids.indexOf(ev.id) < 0 }
        function note() { ids = list.map(e => e.id); was = k }
        onListChanged: Qt.callLater(note)
        Component.onCompleted: note()
    }
    function leave(id, f) { if (goT.running) { goT.stop(); gone() } if (Theme.reduced) { f(); return } gone = f; going = id; goT.restart() }
    Timer { id: goT; interval: Theme.tFast + 30; onTriggered: { win.gone(); win.gone = null; win.going = "" } }
    function saveCals() { Quick.writeData("calendarios", JSON.stringify({ lista: calendars, festivos: festivos })) }
    function calOf(id) { return calendars.find(c => c.id === id) || calendars[0] }
    function showCal(id, on) { if (on) setCal(id, { on: true }); else leave("cal:" + id, () => setCal(id, { on: false })) }
    function showFest(on) { const f = () => { festivos = on; saveCals() }; if (on) f(); else leave("cal:festivos", f) }
    function setCal(id, changes) {
        calendars = calendars.map(c => c.id === id ? Object.assign({}, c, changes) : c); saveCals()
        if (changes.color) { events = events.map(e => e.cal === id ? Object.assign({}, e, { color: changes.color }) : e); save() }
    }
    function addCal() {
        const id = "c" + Date.now()
        calendars = calendars.concat([{ id: id, name: qsTr("Sin título"), color: colors[calendars.length % colors.length], on: true }]); saveCals(); curCal = id; return id
    }
    function removeCal(id) {
        if (calendars.length < 2) return
        calendars = calendars.filter(c => c.id !== id); events = events.filter(e => e.cal !== id); curCal = calendars[0].id; saveCals(); save()
    }
    function sorted(e) { return e.sort((a, b) => (a.date + a.time).localeCompare(b.date + b.time)) }
    function fresh() { try { const s = Quick.readData("calendario"); if (s) events = JSON.parse(s) } catch (e) {} }   // el Asistente puede haber añadido algo
    onActiveChanged: if (active) fresh()
    function add(date, title, time, dur, days, cal) {
        if (title.trim() === "") return
        fresh()
        events = sorted(events.concat([{ id: Date.now(), date: date, title: title.trim(), time: time, dur: dur, days: days, color: calOf(cal).color, cal: calOf(cal).id }])); save()
    }
    function update(id, changes) { fresh(); events = sorted(events.map(x => x.id === id ? Object.assign({}, x, changes) : x)); save() }
    function remove(id) { leave(id, () => { fresh(); events = events.filter(e => e.id !== id); save() }) }

    // Festivos nacionales de España (calculados: el Viernes Santo depende de la Pascua)
    property var festCache: ({})
    function fest(year) {
        if (festCache[year]) return festCache[year]
        const a = year % 19, b = Math.floor(year / 100), c = year % 100, d = Math.floor(b / 4), e = b % 4, f = Math.floor((b + 8) / 25), g = Math.floor((b - f + 1) / 3),
              h = (19 * a + b - d - g + 15) % 30, i = Math.floor(c / 4), k = c % 4, l = (32 + 2 * e + 2 * i - h - k) % 7, m = Math.floor((a + 11 * h + 22 * l) / 451),
              mo = Math.floor((h + l - 7 * m + 114) / 31), da = (h + l - 7 * m + 114) % 31 + 1
        const r = {}
        for (const [mm, dd, n] of [[1, 1, qsTr("Año Nuevo")], [1, 6, qsTr("Reyes")], [5, 1, qsTr("Día del Trabajador")], [8, 15, qsTr("Asunción")], [10, 12, qsTr("Fiesta Nacional")],
                                   [11, 1, qsTr("Todos los Santos")], [12, 6, qsTr("Constitución")], [12, 8, qsTr("Inmaculada")], [12, 25, qsTr("Navidad")]])
            r[year + "-" + two(mm) + "-" + two(dd)] = n
        r[key(new Date(year, mo - 1, da - 2))] = qsTr("Viernes Santo")
        festCache[year] = r
        return r
    }
    // Eventos por día, una sola pasada por lista (antes, cada una de las 42 casillas recorría todos los eventos)
    property var _ix: ({ src: null })
    function index(evs) {
        if (_ix.src === evs) return _ix
        const day = {}, multi = []
        for (const e of evs) { (day[e.date] = day[e.date] || []).push(e); if (e.days > 1) multi.push({ ev: e, date: e.date, last: key(addDays(parse(e.date), e.days - 1)) }) }
        _ix.src = evs; _ix.day = day; _ix.multi = multi
        return _ix
    }
    // Eventos visibles de un día: primero los de todo el día (los de varios días delante), luego por hora
    function dayEvents(k, evs, cals, fst) {
        const off = {}; for (const c of cals) if (!c.on) off[c.id] = true
        const ix = index(evs)
        const r = (ix.day[k] || []).concat(ix.multi.filter(e => e.date < k && e.last >= k).map(e => e.ev)).filter(e => !off[e.cal || "casa"])
        if (fst) { const n = fest(parseInt(k))[k]; if (n) r.push({ id: "f" + k, date: k, title: n, time: "", color: "#FF6961", cal: "festivos", readOnly: true }) }
        return r.sort((a, b) => (a.time ? 1 : 0) - (b.time ? 1 : 0) || (b.days || 1) - (a.days || 1) || String(a.time).localeCompare(String(b.time)))
    }

    // ---- Navegación ----------------------------------------------------------------------------------------
    function go(d) { shown = d }
    function pageKey(v, d) { return v + (v === "mes" ? monthTitle(d) : v === "semana" ? key(monday(d)) : v === "ano" ? d.getFullYear() : key(d)) }
    function draw() { page = shown; pageView = view }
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
    // Evento nuevo en un popover que apunta al día (como el evento rápido del Calendario de macOS)
    function newEvent(item, k, hour) {
        editDate = k; titleIn.text = ""; newPop.allDay = hour === undefined; newPop.hh = hour === undefined ? 10 : hour; newPop.mm = 0; newPop.days = 1; newPop.dur = 60
        newPop.cal = curCal
        newPop.show(item); titleIn.forceActiveFocus()
    }
    property var detail: null
    readonly property var openId: detPop.open && detail ? detail.id : -1
    function showEvent(item, ev) { detail = ev; detTitle.text = ev.title; detPop.show(item) }
    Component.onCompleted: {
        load()
        const m = AppConfig.openArg.match(/^(dia|semana|mes|ano)$/); if (m) view = m[1]
        draw()
    }
    // Capturas: BC_DEMO=evento-nuevo | evento (popover sobre el día de hoy o su primer evento)
    Timer {
        running: AppConfig.demo.startsWith("evento"); interval: 300
        onTriggered: {
            const c = body.item && body.item.cellFor ? body.item.cellFor(win.key(win.today)) : null
            if (!c) return
            if (AppConfig.demo === "evento-nuevo") { win.newEvent(c, c.k); titleIn.text = qsTr("Revisión de diseño"); newPop.allDay = false }
            else { const ev = win.events.find(e => e.date === c.k); if (ev) win.showEvent(c, ev); if (AppConfig.demo === "evento-color") detWell.openPicker() }
        }
    }
    Timer { interval: 60000; running: win.visible; repeat: true; onTriggered: win.today = win.now() }

    titlebarContent: [
        ToolBtn { id: addBtn; x: win.sidebarWidth + 8; anchors.verticalCenter: parent.verticalCenter; icon: "list-add-symbolic"; onClicked: win.newEvent(addBtn, win.key(win.view === "mes" || win.view === "ano" ? win.today : win.shown)) },
        Segmented {
            x: win.sidebarWidth + (parent.width - win.sidebarWidth - width) / 2; anchors.verticalCenter: parent.verticalCenter
            minSeg: 68; current: win.view; onPicked: (k) => win.open(k)
            options: [ { k: "dia", t: qsTr("Día") }, { k: "semana", t: qsTr("Semana") }, { k: "mes", t: qsTr("Mes") }, { k: "ano", t: qsTr("Año") } ]
        },
        ToolBtn { id: findBtn; anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; icon: Icons.search; on: findPop.open
                  onClicked: { findIn.text = ""; findPop.toggle(findBtn); findIn.forceActiveFocus() } }
    ]

    component T: Text { color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }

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
                opacity: mma.containsMouse && mma.ok && mma.d.toDateString() !== win.today.toDateString() ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.tPress } }
                x: (mma.col + 0.5) * mm.cw - width / 2; y: (mm.heads ? mm.rh : 0) + (mma.row + 0.5) * mm.rh - height / 2
                width: Math.min(mm.rh - 4, mm.cw - 2); height: width; radius: width / 2; color: Theme.fillHover
            }
        }
    }

    // ---- Barra lateral ---------------------------------------------------------------------------------------
    Item {
        id: side
        y: -win.titlebarHeight; width: win.sidebarWidth; height: parent.height + win.titlebarHeight
        SidebarGlass { anchors.fill: parent; active: win.active }
        Flickable {
            id: calFlick
            y: 56; width: parent.width; height: mini.y - y - 12; contentHeight: calCol.height + 8; clip: true; boundsBehavior: Flickable.StopAtBounds
            OverlayScroll { flick: calFlick }
            Column {
                id: calCol
                width: parent.width
                Item {
                    width: parent.width; height: 26
                    HoverHandler { id: headH }
                    T { x: 18; anchors.verticalCenter: parent.verticalCenter; text: qsTr("En este equipo"); color: Theme.textSecondary; font.pixelSize: 11; font.weight: Font.DemiBold }
                    Icon { anchors.right: parent.right; anchors.rightMargin: 18; anchors.verticalCenter: parent.verticalCenter; name: "list-add-symbolic"; size: 14
                           color: Theme.textSecondary; opacity: headH.hovered ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                           MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: { const id = win.addCal(); calRep.edit(id) } } }
                }
                Repeater {
                    id: calRep
                    function edit(id) { for (let i = 0; i < count; i++) if (itemAt(i).modelData.id === id) { calPop.edit(itemAt(i), id); return } }
                    model: win.calendars
                    Rectangle {
                        id: cr
                        required property var modelData
                        x: 10; width: calCol.width - 20; height: 32; radius: 8
                        color: win.curCal === modelData.id ? (Theme.dark ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(0, 0, 0, 0.08)) : crM.containsMouse ? (Theme.dark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.04)) : Theme.clear
                        Behavior on color { ColorAnimation { duration: Theme.tFast } }
                        T { x: 32; width: parent.width - 42; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: cr.modelData.name
                            font.weight: win.curCal === cr.modelData.id ? Font.DemiBold : Font.Medium }
                        MouseArea { id: crM; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onClicked: (m) => { win.curCal = cr.modelData.id; if (m.button === Qt.RightButton) calPop.edit(cr, cr.modelData.id) }
                                    onDoubleClicked: calPop.edit(cr, cr.modelData.id) }
                        Check { x: 8; anchors.verticalCenter: parent.verticalCenter; tint: cr.modelData.color; label: cr.modelData.name; on: cr.modelData.on && win.going !== "cal:" + cr.modelData.id; onToggled: win.showCal(cr.modelData.id, !on) }
                    }
                }
                T { x: 18; height: 38; verticalAlignment: Text.AlignBottom; bottomPadding: 6; text: qsTr("Otros"); color: Theme.textSecondary; font.pixelSize: 11; font.weight: Font.DemiBold }
                Item {
                    x: 10; width: calCol.width - 20; height: 32
                    Check { x: 8; anchors.verticalCenter: parent.verticalCenter; tint: "#FF6961"; label: qsTr("Festivos"); on: win.festivos && win.going !== "cal:festivos"; onToggled: win.showFest(!on) }
                    T { x: 32; width: parent.width - 42; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: qsTr("Festivos de España"); font.weight: Font.Medium }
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
    component Check: Rectangle {
        id: ck
        property color tint
        property bool on: true
        property string label
        signal toggled()
        width: 15; height: 15; radius: 4
        color: Qt.rgba(tint.r, tint.g, tint.b, on ? 1 : 0); border.width: 1.5; border.color: tint
        Behavior on color { ColorAnimation { duration: Theme.tFast } }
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
    }

    // Fondo del fin de semana; en la esquina inferior derecha sigue la curva de la ventana
    component WeekendBg: Item {
        id: wb
        property bool corner: false
        readonly property color c: Theme.dark ? "#1F1F1F" : "#F7F7F7"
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
        readonly property bool band: !ev.time
        readonly property bool last: !(ev.days > 1) || win.key(win.addDays(win.parse(ev.date), ev.days - 1)) === k
        readonly property bool firstDay: ev.date === k
        readonly property color c: ev.color
        readonly property bool on: win.openId === ev.id     // con su ventanita abierta, más vivo
        property real grow: win.marked(win.going, ev) ? 0 : 1
        Behavior on grow { NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
        NumberAnimation { id: opening; target: el; property: "grow"; from: 0; to: 1; duration: Theme.tSlow; easing: Theme.springSmooth }
        property bool fresh: false
        Component.onCompleted: if (fresh) opening.start()
        height: 17 * grow; opacity: grow
        // Banda: redondeada solo donde empieza y donde acaba (el resto se sale y se recorta)
        Item { visible: el.band; width: parent.width; height: 17; clip: !el.firstDay || !el.last
               Rectangle { x: el.firstDay ? 3 : -12; width: parent.width - x + (el.last ? -3 : 12); height: parent.height; radius: height / 2; color: Qt.tint(Theme.windowBg, Qt.rgba(el.c.r, el.c.g, el.c.b, el.on ? 0.5 : 0.27))     // opaca: las rayas de los días no la parten
                           Behavior on color { ColorAnimation { duration: Theme.tFast } } } }
        Rectangle { visible: !el.band; x: 3; width: parent.width - 6; height: 17; radius: 6; color: Qt.rgba(el.c.r, el.c.g, el.c.b, el.on ? 0.27 : 0); Behavior on color { ColorAnimation { duration: Theme.tFast } } }
        Rectangle { visible: !el.band; x: 5; y: 3; width: 4; height: 11; radius: 2; color: el.c }
        T { x: el.band ? 11 : 14; width: Math.min(implicitWidth, parent.width - x - 4); y: Math.round((17 - height) / 2); elide: Text.ElideRight; font.pixelSize: 12
            visible: el.firstDay || !el.band || el.bandStart
            text: el.ev.title; color: el.band ? (Theme.dark ? Qt.lighter(el.c, 1.15) : Qt.darker(el.c, 1.7)) : Theme.textPrimary }
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; enabled: !el.ev.readOnly
                    onClicked: (m) => m.button === Qt.RightButton ? win.remove(el.ev.id) : win.showEvent(el, el.ev) }
    }

    Component {
        id: monthView
        Item {
            function cellFor(k) { for (let i = 0; i < cells.count; i++) if (cells.itemAt(i).k === k) return cells.itemAt(i); return null }
            readonly property int first: (new Date(win.page.getFullYear(), win.page.getMonth(), 1).getDay() + 6) % 7
            id: mv
            readonly property Item part: days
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
                Item {
                    id: days
                    anchors.fill: parent
                    Repeater {
                        id: cells
                        model: 42
                        Item {
                            id: cell
                            required property int index
                            readonly property date d: new Date(win.page.getFullYear(), win.page.getMonth(), index - mv.first + 1)
                            readonly property bool inMonth: d.getMonth() === win.page.getMonth()
                            readonly property bool isToday: d.toDateString() === win.today.toDateString()
                            readonly property bool weekend: index % 7 >= 5
                            readonly property string k: win.key(d)
                            readonly property var evs: win.dayEvents(k, win.events, win.calendars, win.festivos)
                            readonly property int fit: Math.max(0, Math.floor((height - 34) / 19))    // 0: ventana muy baja, solo los números
                            Seen { id: seen; k: cell.k; list: cell.evs.slice(0, cell.shownEvs) }
                            readonly property int shownEvs: fit < 1 ? 0 : evs.length > fit ? Math.min(12, fit - 1) : Math.min(12, evs.length)
                            x: Math.floor((index % 7) * grid.width / 7); y: Math.floor(Math.floor(index / 7) * grid.height / 6)
                            width: Math.floor((index % 7 + 1) * grid.width / 7) - x; height: Math.floor((Math.floor(index / 7) + 1) * grid.height / 6) - y
                            Rectangle { visible: cell.isToday; anchors.horizontalCenter: dn.horizontalCenter; anchors.verticalCenter: dn.verticalCenter; width: 27; height: 27; radius: 13.5; color: win.todayRed }
                            T { id: dn; anchors.right: parent.right; anchors.rightMargin: 11; y: 6
                                text: cell.d.getDate() === 1 ? cell.d.toLocaleDateString(win.loc, Theme.dfmt("d MMM")).replace(".", "") : cell.d.getDate()
                                font.pixelSize: 16; font.weight: Font.DemiBold; color: cell.isToday ? "white" : cell.inMonth && !cell.weekend ? Theme.textPrimary : Theme.textSecondary; opacity: cell.inMonth ? 1 : 0.5 }
                            Column {
                                y: 32; width: parent.width; spacing: 2
                                Repeater {
                                    // Las líneas se crean una vez y al cambiar de alto solo se muestran u ocultan
                                    model: cell.evs.slice(0, 12)
                                    EventLine { required property var modelData; required property int index; visible: index < cell.shownEvs; ev: modelData; fresh: seen.fresh(modelData); k: cell.k; width: cell.width; bandStart: cell.index % 7 === 0 }
                                }
                                T { visible: cell.fit > 0 && cell.evs.length > cell.shownEvs; x: 14; text: qsTr("%1 más…").arg(cell.evs.length - cell.shownEvs); color: Theme.textSecondary; font.pixelSize: 12
                                    MouseArea { anchors.fill: parent; onClicked: win.open("dia", cell.d) } }
                            }
                            MouseArea { anchors.fill: parent; z: -1; onDoubleClicked: win.newEvent(cell, cell.k) }
                        }
                    }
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
            readonly property int n: win.pageView === "dia" ? 1 : 7
            readonly property date start: win.pageView === "dia" ? win.page : win.monday(win.page)
            readonly property real lw: 58
            readonly property real cw: (width - lw) / n
            function cx(i) { return Math.round(lw + i * cw) }       // en puntos enteros: las bandas de varios días no se parten
            readonly property real hh: 46
            readonly property int allRows: { let m = 0; for (let i = 0; i < n; i++) m = Math.max(m, win.dayEvents(win.key(win.addDays(start, i)), win.events, win.calendars, win.festivos).filter(e => !e.time).length); return Math.min(4, m) }
            property real topH: 40 + 8 + Math.max(1, allRows) * 19
            Behavior on topH { enabled: !sw.running; NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
            // Reparto en columnas de los eventos que se solapan
            function lay(evs) {
                const L = evs.filter(e => e.time).map(e => { const s = parseInt(e.time.slice(0, 2)) * 60 + parseInt(e.time.slice(3, 5)); return { ev: e, s: s, e: s + Math.max(25, e.dur || 60), col: 0, cols: 1 } })
                let grp = [], end = -1
                const close = () => { const m = grp.reduce((a, x) => Math.max(a, x.col + 1), 1); grp.forEach(x => x.cols = m); grp = [] }
                for (const x of L) {
                    if (x.s >= end) { close(); end = -1 }
                    const used = grp.filter(y => y.e > x.s).map(y => y.col); while (used.indexOf(x.col) >= 0) x.col++
                    grp.push(x); end = Math.max(end, x.e)
                }
                close(); return L
            }
            T { x: 5; width: tv.lw - 13; y: 48; horizontalAlignment: Text.AlignRight; text: qsTr("todo el día"); font.pixelSize: 10; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 9; color: Theme.textSecondary }
            Item {
                id: heads
                width: parent.width; height: tv.topH
                Repeater {
                    model: tv.n
                    Item {
                        id: head
                        required property int index
                        readonly property date d: win.addDays(tv.start, index)
                        readonly property string k: win.key(d)
                        readonly property bool isT: d.toDateString() === win.today.toDateString()
                        readonly property var evs: win.dayEvents(k, win.events, win.calendars, win.festivos).filter(e => !e.time).slice(0, 4)
                        Seen { id: hseen; k: head.k; list: head.evs }
                        x: tv.cx(index); width: tv.cx(index + 1) - x; height: tv.topH
                        Rectangle { visible: head.d.getDay() % 6 === 0; anchors.fill: parent; color: Theme.dark ? "#1F1F1F" : "#F7F7F7" }
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter; y: 7; spacing: 5
                            T { anchors.verticalCenter: parent.verticalCenter; text: win.pageView === "dia" ? win.cap(head.d.toLocaleDateString(win.loc, "dddd")) : win.dowNames[head.index]; font.pixelSize: 15; color: Theme.textSecondary }
                            Rectangle { width: Math.max(26, hd.implicitWidth); height: 26; radius: 13; color: head.isT ? win.todayRed : "transparent"
                                        T { id: hd; anchors.centerIn: parent; text: head.d.getDate(); font.pixelSize: 16; font.weight: Font.DemiBold; color: head.isT ? "white" : Theme.textPrimary } }
                        }
                        Line { y: 40; width: parent.width; color: win.lineColor }
                        Line { vertical: true; y: 40; height: parent.height - 40; color: win.lineColor }
                        Column { y: 44; width: parent.width; spacing: 2
                                 Repeater { model: head.evs
                                            EventLine { required property var modelData; ev: modelData; fresh: hseen.fresh(modelData); k: head.k; width: head.width; bandStart: head.index === 0 } } }
                        MouseArea { anchors.fill: parent; z: -1; onDoubleClicked: win.newEvent(head, head.k); onClicked: if (tv.n > 1 && mouseY < 40) win.open("dia", head.d) }
                    }
                }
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
                    Repeater {
                        model: tv.n
                        Item {
                            id: col
                            required property int index
                            readonly property string k: win.key(win.addDays(tv.start, index))
                            x: tv.cx(index); y: 6; width: tv.cx(index + 1) - x; height: 24 * tv.hh
                            readonly property var evs: win.dayEvents(k, win.events, win.calendars, win.festivos)
                            Seen { id: cseen; k: col.k; list: col.evs }
                            Item { id: anchorIt; width: parent.width; height: tv.hh }
                            MouseArea { anchors.fill: parent; onDoubleClicked: (m) => { const h = Math.floor(m.y / tv.hh); anchorIt.y = h * tv.hh; win.newEvent(anchorIt, col.k, h) } }
                            Repeater {
                                model: tv.lay(col.evs)
                                Rectangle {
                                    id: ebx
                                    required property var modelData
                                    readonly property color c: modelData.ev.color
                                    readonly property bool on: win.openId === modelData.ev.id
                                    property real grow: win.marked(win.going, modelData.ev) ? 0 : 1
                                    Behavior on grow { NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
                                    NumberAnimation { id: ebxIn; target: ebx; property: "grow"; from: 0; to: 1; duration: Theme.tBase; easing: Theme.springSmooth }
                                    Component.onCompleted: if (cseen.fresh(modelData.ev)) ebxIn.start()
                                    opacity: grow; scale: 0.94 + 0.06 * grow
                                    x: 2 + modelData.col * (tv.cw - 6) / modelData.cols; width: (tv.cw - 6) / modelData.cols - 1
                                    y: modelData.s / 60 * tv.hh + 1; height: Math.min(24 * tv.hh - y, (modelData.e - modelData.s) / 60 * tv.hh - 2); radius: 6; clip: true
                                    color: Theme.dark ? Qt.tint("#181818", Qt.rgba(c.r, c.g, c.b, on ? 0.5 : 0.30)) : Qt.tint("#FFFFFF", Qt.rgba(c.r, c.g, c.b, on ? 0.42 : 0.22))
                                    Behavior on color { ColorAnimation { duration: Theme.tFast } }
                                    Rectangle { x: 3; y: 3; width: 4; height: parent.height - 6; radius: 2; color: ebx.c }
                                    T { x: 12; y: 4; width: parent.width - 16; elide: Text.ElideRight; text: ebx.modelData.ev.title; font.pixelSize: 12; font.weight: Font.DemiBold; color: Theme.dark ? Qt.lighter(ebx.c, 1.25) : Qt.darker(ebx.c, 1.8) }
                                    T { x: 12; y: 20; visible: parent.height > 36; text: ebx.modelData.ev.time; font.pixelSize: 11; color: Theme.dark ? Qt.lighter(ebx.c, 1.25) : Qt.darker(ebx.c, 1.8); opacity: 0.8 }
                                    MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton
                                                onClicked: (m) => m.button === Qt.RightButton ? win.remove(ebx.modelData.ev.id) : win.showEvent(ebx, ebx.modelData.ev) }
                                }
                            }
                        }
                    }
                    Item {
                        id: nowLine
                        readonly property int col: Math.round((win.parse(win.key(win.today)) - win.parse(win.key(tv.start))) / 86400000)
                        readonly property bool shownNow: col >= 0 && col < tv.n
                        y: shownNow ? 6 + (win.today.getHours() + win.today.getMinutes() / 60) * tv.hh : -100; width: tv.width; visible: shownNow
                        Rectangle { x: tv.lw; width: parent.width - x; height: 1; color: win.todayRed; opacity: 0.45 }
                        Rectangle { x: tv.cx(nowLine.col); width: tv.cx(nowLine.col + 1) - x; height: 2; y: -0.5; color: win.todayRed }
                        Rectangle { x: tv.lw - width; anchors.verticalCenter: parent.top; width: nt.implicitWidth + 10; height: 17; radius: 8.5; color: win.todayRed
                                    T { id: nt; anchors.centerIn: parent; text: Settings.clock24 ? win.two(win.today.getHours()) + ":" + win.two(win.today.getMinutes()) : (win.today.getHours() % 12 || 12) + ":" + win.two(win.today.getMinutes()); font.pixelSize: 11; font.weight: Font.DemiBold; color: "white" } }
                    }
                }
            }
        }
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
        id: findPop
        Column {
            width: 280; spacing: 6
            Rectangle { width: parent.width; height: 30; radius: 15; color: Theme.toolFill
                FieldInset { radius: parent.radius; focused: findIn.activeFocus }
                Icon { x: 9; anchors.verticalCenter: parent.verticalCenter; name: Icons.search; size: 14; color: Theme.textSecondary }
                TextInput { id: findIn; cursorDelegate: TextCursor {} x: 30; width: parent.width - 42; anchors.verticalCenter: parent.verticalCenter; clip: true; color: Theme.textPrimary
                            font.family: Theme.fontFamily; font.pixelSize: 13; selectionColor: Theme.textSelection
                            onAccepted: if (findList.hits.length) findList.pick(findList.hits[0])
                            Text { x: 2; visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Buscar"); color: Theme.textSecondary; font: parent.font } } }
            Repeater {
                id: findList
                readonly property var hits: { const q = findIn.text.trim().toLowerCase(); return q === "" ? [] : win.events.filter(e => e.title.toLowerCase().indexOf(q) >= 0).slice(0, 8) }
                function pick(e) { findPop.hide(); win.go(win.parse(e.date)) }
                model: hits
                Rectangle { id: fr; required property var modelData; width: 280; height: 38; radius: 8; color: frM.containsMouse ? Theme.fillHover : Theme.clear; Behavior on color { ColorAnimation { duration: Theme.tPress } }
                            Rectangle { x: 6; y: 6; width: 4; height: 26; radius: 2; color: fr.modelData.color }
                            T { x: 18; y: 4; width: 254; elide: Text.ElideRight; text: fr.modelData.title; font.weight: Font.Medium }
                            T { x: 18; y: 20; text: win.parse(fr.modelData.date).toLocaleDateString(win.loc, Theme.dfmt("dddd, d MMM yyyy")) + (fr.modelData.time ? " · " + fr.modelData.time : ""); font.pixelSize: 11; color: Theme.textSecondary }
                            MouseArea { id: frM; anchors.fill: parent; hoverEnabled: true; onClicked: findList.pick(fr.modelData) } }
            }
            T { visible: findIn.text.trim() !== "" && findList.hits.length === 0; text: qsTr("Sin resultados"); color: Theme.textSecondary; width: 280; horizontalAlignment: Text.AlignHCenter; topPadding: 6; bottomPadding: 6 }
        }
    }

    // ---- Editar calendario (doble clic o clic derecho) ---------------------------------------------------------------
    Popover {
        id: calPop
        property string cid: ""
        function edit(item, id) { cid = id; calName.text = win.calOf(id).name; show(item); calName.forceActiveFocus(); calName.selectAll() }
        onClosed: if (calName.text.trim() !== "" && win.calOf(cid).id === cid && calName.text.trim() !== win.calOf(cid).name) win.setCal(cid, { name: calName.text.trim() })
        Column {
            width: 220; spacing: 10
            Rectangle { width: parent.width; height: 28; radius: 8; color: Theme.tileFill
                FieldInset { radius: parent.radius; focused: calName.activeFocus }
                TextInput { id: calName; cursorDelegate: TextCursor {} anchors.fill: parent; anchors.leftMargin: 9; anchors.rightMargin: 9; verticalAlignment: TextInput.AlignVCenter; clip: true
                            color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; selectionColor: Theme.textSelection; onAccepted: calPop.hide() } }
            Row { spacing: 9
                  Repeater { model: [Theme.red, Theme.orange, Theme.yellow, "#63DA38", Theme.blue, Theme.purple, "#A2845E"]
                             Rectangle { required property string modelData; width: 20; height: 20; radius: 10; color: modelData; border.width: calPop.cid !== "" && Qt.colorEqual(win.calOf(calPop.cid).color, modelData) ? 2.5 : 0; border.color: Theme.textPrimary
                                         Behavior on border.width { NumberAnimation { duration: Theme.tFast } }
                                         MouseArea { anchors.fill: parent; onClicked: win.setCal(calPop.cid, { color: parent.modelData }) } } } }
            Btn { danger: true; text: qsTr("Eliminar calendario"); enabled: win.calendars.length > 1; onClicked: { const id = calPop.cid; calName.text = ""; calPop.hide(); win.removeCal(id) } }
        }
    }

    component Btn: Rectangle {
        id: bb
        property string text
        property bool primary: false
        property bool danger: false
        signal clicked()
        width: Math.max(80, bbt.implicitWidth + 24); height: 26; radius: 13
        color: primary ? (bbm.pressed ? Theme.accentSelected : Theme.accent) : bbm.pressed ? Theme.fillPressed : bbm.containsMouse ? Theme.fillHover : (Theme.lightUi ? Qt.rgba(0, 0, 0, 0.06) : Qt.rgba(1, 1, 1, 0.12))
        opacity: enabled ? 1 : 0.45
        Behavior on color { ColorAnimation { duration: Theme.tPress } }
        Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        Text { id: bbt; anchors.centerIn: parent; text: bb.text; color: bb.primary ? "white" : bb.danger ? Theme.red : Theme.textPrimary
               font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: bb.primary ? Font.DemiBold : Font.Normal }
        MouseArea { id: bbm; anchors.fill: parent; enabled: bb.enabled; hoverEnabled: true; onClicked: bb.clicked() }
        KeyFocus { name: bb.text; onPress: bb.clicked() }
    }
    component Label: Text { color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12; width: 54; anchors.verticalCenter: parent ? parent.verticalCenter : undefined }

    // ---- Evento nuevo (popover con flecha hacia el día) ------------------------------------------------
    Popover {
        id: newPop
        property bool allDay: true
        property int hh: 10
        property int mm: 0
        property int days: 1
        property int dur: 60
        property string cal: "casa"
        function commit() { win.add(win.editDate, titleIn.text, allDay ? "" : win.two(hh) + ":" + win.two(mm), dur, allDay ? days : 1, cal); hide() }
        Column {
            width: 280; spacing: 10
            Text { text: qsTr("Evento nuevo"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold }
            Rectangle { width: parent.width; height: 30; radius: 8; color: Theme.tileFill
                FieldInset { radius: parent.radius; focused: titleIn.activeFocus }
                TextInput {
                    id: titleIn
                    cursorDelegate: TextCursor {}
                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; verticalAlignment: TextInput.AlignVCenter; clip: true
                    color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.DemiBold; selectionColor: Theme.textSelection
                    onAccepted: newPop.commit()
                    Text { x: 2; visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Título"); color: Theme.textSecondary; font: parent.font }
                } }
            Text { text: { const d = new Date(win.editDate + "T12:00:00"); return isNaN(d) ? "" : d.toLocaleDateString(win.loc, Theme.dfmt("dddd, d 'de' MMMM 'de' yyyy")) }
                   color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12 }
            Row {
                spacing: 8; height: 24
                Label { text: qsTr("Hora"); width: 62 }
                // Interruptor «Todo el día»: sin hora
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter; width: 32; height: 18; radius: 9
                    color: newPop.allDay ? Theme.fill : Theme.accent
                    Behavior on color { ColorAnimation { duration: Theme.tFast } }
                    Rectangle { x: newPop.allDay ? 2 : 16; y: 2; width: 14; height: 14; radius: 7; color: "white"
                                Behavior on x { NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } } }
                    MouseArea { anchors.fill: parent; onClicked: newPop.allDay = !newPop.allDay }
                }
                Item {
                    width: hourRow.width; height: 24
                    Row {
                        id: hourRow
                        spacing: 8; height: 24; opacity: newPop.allDay ? 0 : 1; visible: opacity > 0
                        Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                        Stepper { fieldWidth: 34; value: newPop.hh; from: 0; to: 23; wrap: true; digits: 2; onEdited: (v) => newPop.hh = v }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: ":"; color: Theme.textPrimary; font.pixelSize: 13 }
                        Stepper { fieldWidth: 34; value: newPop.mm; from: 0; to: 55; stepSize: 5; wrap: true; digits: 2; onEdited: (v) => newPop.mm = v }
                    }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Todo el día"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12
                           opacity: newPop.allDay ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                }
            }
            Row {
                spacing: 8; height: 24
                Label { text: qsTr("Duración"); width: 62 }
                Item {
                    width: 59; height: 24
                    Stepper { fieldWidth: 40; value: newPop.days; from: 1; to: 60; onEdited: (v) => newPop.days = v
                              opacity: newPop.allDay ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                    Stepper { fieldWidth: 40; value: newPop.dur; from: 15; to: 720; stepSize: 15; onEdited: (v) => newPop.dur = v
                              opacity: newPop.allDay ? 0 : 1; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                }
                Text { anchors.verticalCenter: parent.verticalCenter; text: newPop.allDay ? (newPop.days === 1 ? qsTr("día") : qsTr("días")) : qsTr("minutos"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12 }
            }
            Row {
                spacing: 8; height: 24
                Label { text: qsTr("Calendario"); width: 62 }
                Repeater {
                    model: win.calendars.slice(0, 7)
                    Rectangle { required property var modelData; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; radius: 6; color: modelData.color
                                border.width: newPop.cal === modelData.id ? 2 : 0; border.color: Theme.textPrimary
                                Behavior on border.width { NumberAnimation { duration: Theme.tFast } }
                                MouseArea { anchors.fill: parent; anchors.margins: -3; onClicked: newPop.cal = modelData.id } }
                }
                Text { anchors.verticalCenter: parent.verticalCenter; text: win.calendars.length ? win.calOf(newPop.cal).name : ""; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
            }
            Row {
                anchors.right: parent.right; spacing: 8
                Btn { text: qsTr("Cancelar"); onClicked: newPop.hide() }
                Btn { primary: true; text: qsTr("Añadir"); enabled: titleIn.text.trim() !== ""; onClicked: newPop.commit() }
            }
        }
    }

    // ---- Detalle de un evento (popover con flecha hacia la píldora) --------------------------------------
    Popover {
        id: detPop
        onClosed: if (win.detail && detTitle.text.trim() !== "" && detTitle.text.trim() !== win.detail.title) win.update(win.detail.id, { title: detTitle.text.trim() })
        Column {
            width: 260; spacing: 10
            Row {
                spacing: 8
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 4; height: 22; radius: 2; color: win.detail ? win.detail.color : "transparent" }
                TextInput {
                    id: detTitle
                    cursorDelegate: TextCursor {}
                    width: 240; anchors.verticalCenter: parent.verticalCenter; clip: true
                    color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 16; font.weight: Font.Bold; selectionColor: Theme.textSelection
                    onAccepted: detPop.hide()
                }
            }
            Text {
                text: { if (!win.detail) return ""; const d = new Date(win.detail.date + "T12:00:00")
                        return d.toLocaleDateString(win.loc, Theme.dfmt("dddd, d 'de' MMMM")) + (win.detail.time ? " · " + win.detail.time : " · " + qsTr("todo el día")) }
                color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12
            }
            Row {
                spacing: 8; height: 24
                Label { text: qsTr("Hora") }
                Stepper { fieldWidth: 34; enabled: !!win.detail && win.detail.time !== ""; opacity: enabled ? 1 : 0.4
                          value: win.detail && win.detail.time ? parseInt(win.detail.time.slice(0, 2)) : 0; from: 0; to: 23; wrap: true; digits: 2
                          onEdited: (v) => { win.update(win.detail.id, { time: win.two(v) + win.detail.time.slice(2) }); win.detail = win.events.find(e => e.id === win.detail.id) } }
                Text { anchors.verticalCenter: parent.verticalCenter; text: ":"; color: Theme.textPrimary; font.pixelSize: 13 }
                Stepper { fieldWidth: 34; enabled: !!win.detail && win.detail.time !== ""; opacity: enabled ? 1 : 0.4
                          value: win.detail && win.detail.time ? parseInt(win.detail.time.slice(3, 5)) : 0; from: 0; to: 55; stepSize: 5; wrap: true; digits: 2
                          onEdited: (v) => { win.update(win.detail.id, { time: win.detail.time.slice(0, 3) + win.two(v) }); win.detail = win.events.find(e => e.id === win.detail.id) } }
            }
            Row {
                spacing: 8; height: 24
                Label { text: qsTr("Color") }
                ColorWell { id: detWell; anchors.verticalCenter: parent.verticalCenter; value: win.detail ? win.detail.color : Theme.blue
                            onPicked: (c) => { win.update(win.detail.id, { color: c.toString() }); win.detail = win.events.find(e => e.id === win.detail.id) } }
            }
            Btn { danger: true; text: qsTr("Eliminar evento"); onClicked: { const id = win.detail.id; win.detail = null; detPop.hide(); win.remove(id) } }
        }
    }
    Item { focus: true; Keys.onLeftPressed: win.move(-1); Keys.onRightPressed: win.move(1) }
    Connections { target: AppActions; function onActionInvoked(a) { if (a === "close") win.closeRequested() } }
}
