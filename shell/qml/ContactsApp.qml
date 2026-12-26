import QtQuick
import BCShell

// Contactos de macOS 27: listas y cuentas a la izquierda, la gente ordenada por letras y la ficha con su foto y sus datos.
// Se edita en la misma ficha. Los datos y su sincronización: Contacts (src/contacts.h).
AppWindow {
    id: win
    sidebarWidth: 206
    width: 1000
    height: 660
    minimumWidth: 780 + 2 * sh
    minimumHeight: 460 + 2 * sh
    titlebarHeight: 52
    edgeFade: false
    title: qsTr("Contactos")

    readonly property bool modal: qrBox.open || adder.open
    readonly property string today: Qt.formatDate(AppConfig.fixedTime !== "" ? new Date(AppConfig.fixedTime) : new Date(), "yyyy-MM-dd")

    // ---- Qué se ve -------------------------------------------------------------------------------------------
    property string view: "todos"              // todos | cumples | l:<libreta> | g:<lista>
    property string drawn: "todos"             // la dibujada (cambia a mitad del fundido)
    property string query: ""
    property string sel: ""
    property string shown: ""
    property var picked: ({})                  // con Ctrl o Mayús, varios a la vez
    readonly property var many: Object.keys(picked)
    property bool editing: false
    property bool nextEdit: false
    property var draft: null                   // contacto nuevo aún sin guardar
    readonly property var group: { if (drawn.indexOf("g:") === 0) for (const g of Contacts.groups) if ("g:" + g.id === drawn) return g; return null }
    readonly property string heading: { if (query.trim() !== "") return qsTr("Resultados"); if (drawn === "cumples") return qsTr("Cumpleaños"); if (group) return group.name; if (drawn.indexOf("l:") === 0) return bookName(drawn.slice(2)); return qsTr("Todos los contactos") }
    readonly property bool byFirst: Contacts.order === "nombre"
    readonly property var rows: {
        const q = (/^[+\d\s]+$/.test(query) ? query.replace(/\s/g, "") : Contacts.fold(query)).trim().split(/\s+/).filter(x => x !== ""), hit = r => q.every(w => r.find.indexOf(w) >= 0 || (/^[+\d]+$/.test(w) && r.find.indexOf(w.replace(/\D/g, "")) >= 0)), out = []
        if (drawn === "cumples") { const by = ({}); for (const r of Contacts.items) by[r.id] = r; for (const c of Contacts.birthdays(today, 366)) { const r = by[c.id]; if (!r || !hit(r)) continue; const m = c.date.slice(0, 7); out.push(Object.assign({}, r, { sub: cake(c), head: out.length && out[out.length - 1].month === m ? "" : monthName(c.date), month: m })) } return out }
        const uids = group ? new Set(group.uids) : null; let last = "", mine = null
        for (const r of Contacts.items) { if (uids ? !uids.has(r.uid) || r.book !== group.book : drawn.indexOf("l:") === 0 && r.book !== drawn.slice(2)) continue; if (!hit(r)) continue; if (r.mine && q.length === 0 && drawn === "todos") { mine = r; continue } out.push(Object.assign({}, r, { head: r.letter !== last ? r.letter : "" })); last = r.letter }
        if (mine) out.unshift(Object.assign({}, mine, { head: "", sub: qsTr("Mi tarjeta") })); return out
    }
    function cake(c) { const d = new Date(c.date + "T12:00:00"), t = new Date(today + "T12:00:00"), n = Math.round((d - t) / 86400000), when = n === 0 ? qsTr("Hoy") : n === 1 ? qsTr("Mañana") : d.toLocaleDateString(Qt.locale(AppConfig.language), Theme.dfmt("d MMM")); return c.age > 0 ? qsTr("%1 · cumple %2").arg(when).arg(c.age) : when }
    function monthName(s) { const t = new Date(s + "T12:00:00").toLocaleDateString(Qt.locale(AppConfig.language), "MMMM"); return t.charAt(0).toUpperCase() + t.slice(1) }
    function bookName(id) { for (const b of Contacts.books) if (b.id === id) return b.account ? accountName(b.account) : b.name; return "" }
    function accountName(id) { for (const a of Accounts.list) if (a.id === id) return a.name || ""; return "" }
    // Una sección por cuenta, con sus libretas (si tiene más de una) y sus listas
    readonly property var places: {
        const l = [], at = ({}); for (const b of Contacts.books) { const a = b.account || ""; if (at[a] === undefined) { at[a] = l.length; l.push({ id: a || "aqui", name: a ? accountName(a) : b.name, books: [] }) } l[at[a]].books.push(b) }
        for (const p of l) { const rs = []; for (const b of p.books) { rs.push({ k: "l:" + b.id, t: p.books.length > 1 ? b.name : qsTr("Todos"), i: "system-users-symbolic", book: b.id, group: "", ro: b.ro, d: 0 }); for (const g of Contacts.groups) if (g.book === b.id) rs.push({ k: "g:" + g.id, t: g.name, i: "view-list-symbolic", book: b.id, group: g.id, ro: g.ro, d: p.books.length > 1 ? 1 : 0 }) } p.rows = rs } return l
    }
    readonly property bool plain: Contacts.books.length < 2     // sin cuentas: solo las listas, sin repetir «Todos»
    function go(v) { if (find.text !== "") find.text = ""; if (v === view) return; leave(() => { view = v; listSw.run(0) }) }
    Swap { id: listSw; target: listBox; onSwap: { win.drawn = win.view; lv.toStart(); win.picked = ({}); if (!win.rows.some(r => r.id === win.sel)) win.choose(win.rows.length ? win.rows[0].id : "") } }
    // Al buscar, la ficha sigue a los resultados
    Timer { id: follow; interval: 160; onTriggered: if (!win.editing && win.rows.length && !win.rows.some(r => r.id === win.sel)) win.choose(win.rows[0].id, true) }
    onQueryChanged: { picked = ({}); lv.toStart(); follow.restart() }
    function choose(id, quiet) { picked = ({}); if (id === sel && id === shown && !draft) return; leave(() => { sel = id; if (!quiet) keys.forceActiveFocus(); if (shown === id && !draft) return; cardSw.run(0) }) }
    function tap(id, m) {
        if (m & Qt.ControlModifier) { const p = Object.assign({}, picked); if (!many.length && sel !== "") p[sel] = true; if (p[id]) delete p[id]; else p[id] = true; picked = p; if (many.length === 1) { const k = many[0]; choose(k) } return }
        if (m & Qt.ShiftModifier && sel !== "") { const a = rows.findIndex(r => r.id === sel), b = rows.findIndex(r => r.id === id); if (a >= 0 && b >= 0 && a !== b) { const p = ({}); for (let i = Math.min(a, b); i <= Math.max(a, b); ++i) p[rows[i].id] = true; picked = p; return } }
        choose(id)
    }
    function targets() { return many.length > 1 ? many : sel !== "" ? [sel] : [] }
    Swap { id: cardSw; target: card; onSwap: { win.draft = win.nextDraft; win.nextDraft = null; win.editing = win.nextEdit; win.nextEdit = false; win.shown = win.sel; body.contentY = 0; if (win.editing) edit.load(); else if (!find.activeFocus) keys.forceActiveFocus() } }
    property var nextDraft: null
    property string back: ""                   // la que estaba antes de crear uno: vuelve al cancelar
    readonly property var full: { Contacts.rev; return shown !== "" ? Contacts.get(shown) : ({}) }
    readonly property bool has: !!full.id || !!draft
    onFullChanged: if (shown !== "" && !full.id && !draft && !cardSw.running) { const i = rows.findIndex(r => r.id === shown); if (i < 0) choose("") }     // borrado en otro sitio
    function leave(f) {
        if (!editing || !edit.dirty()) { editing = false; if (draft) { draft = null; shown = "" } f(); return }
        ask.ask(qsTr("¿Guardar los cambios?"), qsTr("Has cambiado esta ficha y aún no la has guardado."), [{ k: "si", t: qsTr("Guardar") }, { k: "no", t: qsTr("Descartar"), danger: true }], (k) => { const id = k === "si" ? edit.save() : ""; editing = false; if (draft) { draft = null; shown = "" } f() })
    }
    function setEdit(on) { if (on === editing) return; if (on && (!full.id || full.ro)) return; nextEdit = on; if (!on && draft && sel === "") sel = back; cardSw.run(0) }
    function create(m) { leave(() => { picked = ({}); const b = drawn.indexOf("l:") === 0 ? drawn.slice(2) : group ? group.book : Contacts.book; nextDraft = Object.assign({ book: b }, m || {}); nextEdit = true; if (sel !== "") back = sel; sel = ""; cardSw.run(0) }) }
    function done() { const id = edit.save(); if (id === "") { setEdit(false); return } if (draft && group) Contacts.addTo(group.id, [id]); if (draft && drawn === "cumples") { view = drawn = "todos" } sel = id; setEdit(false); const i = rows.findIndex(r => r.id === id); if (i >= 0) lv.reveal(i) }
    function neighbour(ids) { const i = rows.findIndex(r => r.id === ids[0]); for (let k = i + 1; k < rows.length; ++k) if (ids.indexOf(rows[k].id) < 0) return rows[k].id; for (let k = i - 1; k >= 0; --k) if (ids.indexOf(rows[k].id) < 0) return rows[k].id; return "" }
    function remove(ids) {
        if (!ids.length) return; const name = ids.length === 1 ? Contacts.get(ids[0]).name : "", inList = !!group && !group.ro
        ask.ask(ids.length === 1 ? qsTr("¿Eliminar a %1?").arg(name) : qsTr("¿Eliminar %n contacto(s)?", "", ids.length), inList ? qsTr("También puedes quitarlo solo de la lista «%1».").arg(group.name) : "", (inList ? [{ k: "lista", t: qsTr("Quitar de la lista") }] : []).concat([{ k: "si", t: qsTr("Eliminar"), danger: true }]), (k) => {
            const n = neighbour(ids); editing = false; choose(n); if (k === "lista") Contacts.takeFrom(group.id, ids); else { Contacts.remove(ids); hud.say(qsTr("%n contacto(s) eliminado(s)", "", ids.length)) } })
    }

    // ---- Acciones con los datos -----------------------------------------------------------------------------------
    readonly property var tagNames: ({ casa: qsTr("casa"), trabajo: qsTr("trabajo"), movil: qsTr("móvil"), iphone: qsTr("iPhone"), principal: qsTr("principal"), "fax-casa": qsTr("fax de casa"), "fax-trabajo": qsTr("fax del trabajo"), buscapersonas: qsTr("buscapersonas"), web: qsTr("web"), aniversario: qsTr("aniversario"), otro: qsTr("otro"), madre: qsTr("madre"), padre: qsTr("padre"), progenitor: qsTr("madre o padre"), hermano: qsTr("hermano"), hermana: qsTr("hermana"), hijo: qsTr("hijo"), hija: qsTr("hija"), descendiente: qsTr("hijo o hija"), amistad: qsTr("amistad"), conyuge: qsTr("cónyuge"), pareja: qsTr("pareja"), asistente: qsTr("asistente"), responsable: qsTr("responsable") })
    function tag(t) { return tagNames[t] || t || "" }
    function first(k) { const l = full[k] || []; return l.length ? l[0] : null }
    function addr(n, m) { return encodeURIComponent(n === "" || n === m ? m : '"' + n.replace(/["\\]/g, "") + '" <' + m + ">") }
    function write(mail) { Launcher.launch("correo", "mailto:" + addr(full.name || "", mail)) }
    function call(n) { qrBox.show("tel:" + n.replace(/[^\d+*#]/g, ""), full.name, qsTr("Escanéalo con la cámara del móvil para llamar al %1.").arg(n)) }
    function place(a) { return [a.street, [a.zip, a.city].filter(x => x).join(" "), a.state && a.state !== a.city ? a.state : "", a.country].filter(x => x).join("\n") }
    function map(a) { Quick.open("https://www.openstreetmap.org/search?query=" + encodeURIComponent(place(a).replace(/\n/g, ", "))) }
    function copy(t, what) { Contacts.copy(t); hud.say(what || qsTr("Copiado")) }
    function dayText(d, noYear) { if (!d) return ""; const bare = d.indexOf("--") === 0, x = new Date((bare ? "2000" + d.slice(1) : d) + "T12:00:00"); return x.toLocaleDateString(Qt.locale(AppConfig.language), Theme.dfmt(bare ? "d 'de' MMMM" : "d 'de' MMMM 'de' yyyy")) }
    function age(d) { if (!d || d.indexOf("--") === 0) return -1; const t = today.split("-").map(Number), b = d.split("-").map(Number); return t[0] - b[0] - (t[1] < b[1] || (t[1] === b[1] && t[2] < b[2]) ? 1 : 0) }
    function saveAs(ids) { if (ids.length) Contacts.choose("guardar:" + (ids.length === 1 ? Contacts.get(ids[0]).name.replace(/[\/\n]/g, "-") : heading)); exporting = ids }
    property var exporting: []
    function bring(path) { const r = Contacts.bring(path); if (r.error) { ask.ask(qsTr("Ese archivo no tiene contactos"), qsTr("Tiene que ser una tarjeta de contacto (.vcf), como las que exportan iCloud, Google, el móvil o Outlook."), [{ k: "ok", t: qsTr("Aceptar") }], null); return } hud.say(r.added + r.updated === 0 ? qsTr("Ya los tenías todos") : qsTr("%n contacto(s) importado(s)", "", r.added + r.updated)); if (r.ids.length) { if (view !== "todos") { view = drawn = "todos" } choose(r.ids[0]) } }
    Connections { target: Contacts; function onChosen(token, path) { if (token === "tarjetas") win.bring(path); else if (token === "foto") edit.setPhoto(path); else if (token.indexOf("guardar:") === 0) hud.say(Contacts.take(win.exporting, path) ? qsTr("Contactos exportados") : qsTr("No se ha podido guardar")) } }
    function unify() {
        const l = Contacts.repeated(); if (!l.length) { hud.say(qsTr("No hay contactos repetidos")); return }
        const names = l.slice(0, 4).map(x => Contacts.get(x[0]).name).join(", ")
        ask.ask(qsTr("%n contacto(s) repetido(s)", "", l.length), qsTr("%1. Se junta cada uno en una sola ficha, con todos sus datos.").arg(l.length > 4 ? qsTr("%1 y otros").arg(names) : names), [{ k: "si", t: qsTr("Combinar") }], () => { leave(() => { for (const x of l) Contacts.unite(x); choose(l[0][0]); hud.say(qsTr("%n contacto(s) combinado(s)", "", l.length)) }) })
    }
    function listsOf(uid, book) { return Contacts.groups.filter(g => g.book === book && !g.ro) }
    function newList(ids) { const p = places.length > 1 ? (group ? group.book : drawn.indexOf("l:") === 0 ? drawn.slice(2) : ids && ids.length ? Contacts.get(ids[0]).book || "" : Contacts.book) : Contacts.book; namer.ask(qsTr("Lista nueva"), "", (t) => { const g = Contacts.newGroup(t, p); if (ids && ids.length) Contacts.addTo(g, ids); go("g:" + g) }) }

    // Lo que se pide desde fuera: «nuevo», «nuevo:{datos}», «cumples», una tarjeta .vcf, o una persona (ficha, correo o nombre)
    function dataOf(o) {
        try { const d = JSON.parse(o.slice(6)), w = (d.name || "").trim().split(/\s+/); if (d.email) d.emails = [{ t: "casa", v: d.email }]; if (d.name) { d.first = w[0]; d.last = w.slice(1).join(" ") } delete d.name; delete d.email; return d } catch (e) { return ({}) }
    }
    function idOf(o) { return o === "" ? "" : Contacts.get(o).id ? o : (Contacts.who(o).id || (Contacts.items.find(r => r.name === o) || {}).id || "") }
    function openThis(o) {
        if (o.indexOf("nuevo") === 0) { create(dataOf(o)); return } if (o === "cumples") { go(o); return } if (/\.v(cf|card)$/i.test(o)) { bring(o); return }
        const w = idOf(o); if (w === "") return
        if (find.text !== "" || !rows.some(r => r.id === w)) go("todos"); choose(w); seeT.restart()
    }
    Timer { id: seeT; interval: 2 * Theme.tSlow; onTriggered: { const at = win.rows.findIndex(r => r.id === win.sel); if (at >= 0) lv.reveal(at) } }
    Component.onCompleted: {
        const o = AppConfig.openArg; if (rows.length) { sel = shown = rows[0].id }
        if (o.indexOf("nuevo") === 0) { draft = Object.assign({ book: Contacts.book }, dataOf(o)); sel = shown = ""; editing = true; edit.load() }
        else if (o === "cumples") { view = drawn = "cumples"; sel = shown = rows.length ? rows[0].id : "" }
        else if (/\.v(cf|card)$/i.test(o)) bringT.start()
        else { const w = idOf(o); if (w) sel = shown = w }
        demo.start(); const at = rows.findIndex(r => r.id === sel); if (at > 0) Qt.callLater(() => lv.reveal(at, true))
    }
    Timer { id: bringT; interval: 350; onTriggered: win.bring(AppConfig.openArg) }
    // Capturas: BC_DEMO=contacto-editar | contacto-nuevo | contacto-qr
    Timer { id: demo; interval: 200; onTriggered: { const d = AppConfig.demo; if (d === "contacto-editar") win.setEdit(true); else if (d === "contacto-nuevo") win.create(); else if (d === "contacto-qr") win.act("qr") } }

    component T: Text { color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
    component TF: TextFade { align: Text.AlignLeft; font.family: Theme.fontFamily; font.pixelSize: 13 }      // cambia fundiéndose (cifras, negrita de lo elegido)

    titlebarContent: [
        Row {
            anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 8; enabled: !win.modal; opacity: win.modal ? 0.45 : 1; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
            ToolBtn { id: moreBtn; icon: "share-symbolic"; shown: !!win.full.id && !win.editing && win.many.length < 2; onClicked: ctx.drop(moreBtn, [{ label: qsTr("Mostrar código QR…"), cmd: "qr" }, { label: qsTr("Enviar por correo…"), cmd: "mail" }, { sep: true }, { label: qsTr("Exportar tarjeta…"), cmd: "export" }], (c) => win.act(c), true); Tip { text: qsTr("Compartir") } }
            ToolBtn { text: qsTr("Cancelar"); shown: win.editing; onClicked: win.setEdit(false) }
            ToolBtn { text: win.editing ? qsTr("Guardar") : qsTr("Editar"); shown: win.has && !win.full.ro && win.many.length < 2; on: win.editing; onClicked: win.editing ? win.done() : win.setEdit(true) }
        },
        ToolBtn { id: plusBtn; x: win.sidebarWidth + listCol.width - width - 10; anchors.verticalCenter: parent.verticalCenter; icon: "list-add-symbolic"; enabled: !win.modal; opacity: win.modal ? 0.45 : 1
                  onClicked: ctx.drop(plusBtn, [{ label: qsTr("Contacto nuevo"), cmd: "new" }, { label: qsTr("Lista nueva…"), cmd: "newList" }, { sep: true }, { label: qsTr("Añadir una cuenta…"), cmd: "account" }, { label: qsTr("Importar un archivo…"), cmd: "import" }], (c) => win.act(c), true); Tip { text: qsTr("Añadir") } },
        Column {
            x: win.sidebarWidth + 18; anchors.verticalCenter: parent.verticalCenter; opacity: listBox.opacity
            TF { width: listCol.width - 70; elide: Text.ElideRight; text: win.heading; font.pixelSize: 15; font.weight: Font.Bold; font.letterSpacing: Theme.track(15) }
            TF { text: win.many.length > 1 ? qsTr("%n seleccionado(s)", "", win.many.length) : qsTr("%n contacto(s)", "", win.rows.length); color: Theme.textSecondary; font.pixelSize: 11 }
        }
    ]

    // ---- Barra lateral --------------------------------------------------------------------------------------------
    Item {
        id: side
        y: -win.titlebarHeight; width: win.sidebarWidth; height: parent.height + win.titlebarHeight
        SidebarGlass { anchors.fill: parent; active: win.awake }
        Rectangle {
            x: 10; y: win.titlebarHeight + 4; width: parent.width - 20; height: 30; radius: 15; color: Theme.toolFill
            FieldInset { radius: parent.radius; focused: find.activeFocus }
            Icon { x: 9; anchors.verticalCenter: parent.verticalCenter; name: Icons.search; size: 14; color: Theme.textSecondary }
            TextInput { id: find; cursorDelegate: TextCursor {} x: 30; width: parent.width - 56; anchors.verticalCenter: parent.verticalCenter; clip: true; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; selectionColor: Theme.textSelection; selectedTextColor: Theme.textPrimary; selectByMouse: true
                        onTextChanged: win.query = text
                        Keys.onEscapePressed: { text = ""; keys.forceActiveFocus() }
                        Keys.onDownPressed: { keys.forceActiveFocus(); keys.step(1) }
                        Keys.onReturnPressed: if (win.rows.length) win.choose(win.rows[0].id)
                        FieldHint { x: 2; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Buscar"); color: Theme.textSecondary } }
            Icon { anchors.right: parent.right; anchors.rightMargin: 9; anchors.verticalCenter: parent.verticalCenter; name: "window-close-symbolic"; size: 12; color: Theme.textSecondary; opacity: find.text !== "" ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                   MouseArea { anchors.fill: parent; anchors.margins: -7; enabled: find.text !== ""; onClicked: find.text = "" } }
        }
        Flickable {
            id: tree
            y: win.titlebarHeight + 42; width: parent.width; height: parent.height - y - 40; contentHeight: treeCol.height + 8; clip: true; boundsBehavior: Flickable.StopAtBounds
            OverlayScroll { flick: tree }
            Column {
                id: treeCol
                width: parent.width
                SideRow { k: "todos"; t: qsTr("Todos los contactos"); i: "system-users-symbolic"; n: Contacts.items.length }
                SideRow { k: "cumples"; t: qsTr("Cumpleaños"); i: "gift-symbolic" }
                Repeater {
                    model: placeKeys.model
                    Column {
                        id: pl
                        required property string k
                        readonly property var p: placeKeys.map[k] || ({})
                        width: treeCol.width
                        property Keyed keyed: Keyed { id: rk; list: (pl.p.rows || []).filter(r => !(win.plain && r.group === "")); key: "k" }
                        Item {
                            width: parent.width; height: 34; visible: !win.plain || (pl.p.rows || []).length > 1
                            T { x: 18; anchors.bottom: parent.bottom; anchors.bottomMargin: 5; width: parent.width - 54; elide: Text.ElideRight; text: win.plain ? qsTr("Listas") : pl.p.name || ""; color: Theme.textSecondary; font.pixelSize: 11; font.weight: Font.Bold }
                            HoverHandler { id: hh }
                            Icon { id: addI; anchors.right: parent.right; anchors.rightMargin: 19; anchors.bottom: parent.bottom; anchors.bottomMargin: 5; name: "list-add-symbolic"; size: 14; color: Theme.textSecondary; opacity: hh.hovered ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                                   MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: namer.ask(qsTr("Lista nueva"), "", (t) => win.go("g:" + Contacts.newGroup(t, (pl.p.books[0] || {}).id || ""))) } Tip { text: qsTr("Lista nueva") } }
                        }
                        Repeater { model: rk.model
                                   SideRow { required property var model; k: model.k; readonly property var r: rk.map[k] || ({}); t: r.t || ""; i: r.i || "view-list-symbolic"; depth: r.d || 0; gid: r.group || ""; ro: !!r.ro; n: { if (gid === "") return 0; for (const g of Contacts.groups) if (g.id === gid) return g.uids.length; return 0 } } }
                    }
                }
            }
        }
        Rectangle {
            id: prefBtn
            x: 10; anchors.bottom: parent.bottom; anchors.bottomMargin: 8; width: Math.ceil(pfT.implicitWidth) + 40; height: 26; radius: 8; color: pfM.pressed ? Theme.fillPressed : pfM.containsMouse || prefs.open ? Theme.fillHover : Theme.off(Theme.fillHover)
            Behavior on color { ColorAnimation { duration: Theme.cPress } }
            Icon { x: 8; anchors.verticalCenter: parent.verticalCenter; name: "emblem-system-symbolic"; size: 14; color: Theme.textSecondary }
            T { id: pfT; x: 28; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Opciones"); color: Theme.textSecondary; font.weight: Font.Medium }
            MouseArea { id: pfM; anchors.fill: parent; hoverEnabled: true; onClicked: prefs.toggle(prefBtn) }
            KeyFocus { name: pfT.text; onPress: prefs.toggle(prefBtn) }
        }
    }
    Keyed { id: placeKeys; list: win.places; key: "id" }
    property var sideRows: []
    component SideRow: Item {
        id: sr
        property string k
        property string t
        property string i
        property int n: 0
        property int depth: 0
        property string gid: ""
        property bool ro: false
        readonly property bool on: win.view === k
        readonly property bool aimed: lift.over === k
        width: parent ? parent.width : 0; height: 30
        Rectangle { x: 10; y: 1; width: parent.width - 20; height: 28; radius: 9; color: sr.aimed ? Theme.accent : sr.on ? Theme.fillPressed : srm.pressed ? Theme.fillHover : Theme.off(Theme.fillHover); Behavior on color { ColorAnimation { duration: Theme.cFast } } }
        Icon { x: 19 + sr.depth * 14; anchors.verticalCenter: parent.verticalCenter; name: sr.i; size: 16; filled: false; color: sr.aimed ? "white" : Theme.accentText; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
        TF { x: 43 + sr.depth * 14; anchors.verticalCenter: parent.verticalCenter; width: parent.width - x - (sr.n > 0 ? num.width + 24 : 18); elide: Text.ElideRight; text: sr.t; color: sr.aimed ? "white" : Theme.textPrimary; Behavior on color { ColorAnimation { duration: Theme.cPress } } font.weight: sr.on ? Font.DemiBold : Font.Normal }
        TF { id: num; align: Text.AlignRight; anchors.right: parent.right; anchors.rightMargin: 19; anchors.verticalCenter: parent.verticalCenter; text: sr.n > 0 ? sr.n : ""; font.pixelSize: 12; color: sr.aimed ? "white" : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } Component.onCompleted: Theme.tabular(this) }
        MouseArea { id: srm; anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: (m) => { if (m.button !== Qt.RightButton) { win.go(sr.k); return } if (sr.gid === "" || sr.ro) return
                        ctx.at(sr, m.x, m.y, [{ label: qsTr("Cambiar el nombre…"), cmd: "name" }, { label: qsTr("Escribir a la lista…"), cmd: "mail", disabled: !sr.n }, { sep: true }, { label: qsTr("Eliminar la lista"), cmd: "del" }], (c) => win.listDo(sr.gid, sr.t, c)) } }
        KeyFocus { name: sr.t; onPress: win.go(sr.k) }
        Component.onCompleted: win.sideRows.push(sr)
        Component.onDestruction: { const i = win.sideRows.indexOf(sr); if (i >= 0) win.sideRows.splice(i, 1) }
    }
    function listDo(gid, name, c) {
        if (c === "name") namer.ask(qsTr("Nombre de la lista"), name, (t) => Contacts.renameGroup(gid, t))
        else if (c === "mail") { const g = Contacts.groups.find(x => x.id === gid); if (!g) return; const to = Contacts.items.filter(r => r.book === g.book && r.mail !== "" && g.uids.indexOf(r.uid) >= 0).map(r => addr(r.name, r.mail)); if (to.length) Launcher.launch("correo", "mailto:" + to.join(",")) }
        else if (c === "del") ask.ask(qsTr("¿Eliminar la lista «%1»?").arg(name), qsTr("Sus contactos no se borran."), [{ k: "si", t: qsTr("Eliminar"), danger: true }], () => { if (view === "g:" + gid) go("todos"); Contacts.remove([gid]) })
    }

    // ---- Lista ------------------------------------------------------------------------------------------------------
    Item {
        id: listCol
        x: win.sidebarWidth; width: Math.round(Math.max(240, Math.min(310, (win.width - 2 * win.sh) * 0.27))); height: parent.height
        Line { vertical: true; anchors.right: parent.right; y: -win.titlebarHeight; height: parent.height + win.titlebarHeight }
        Item {
            id: listBox
            anchors.fill: parent
            FluidList {
                id: lv
                anchors.fill: parent; topMargin: 4; bottomMargin: 10; clip: true; boundsBehavior: Flickable.StopAtBounds; cacheBuffer: 500
                key: "id"; list: win.rows; scope: () => win.drawn
                OverlayScroll { flick: lv }
                EdgeFade { flick: lv }
                delegate: Item {
                    id: li
                    required property string k
                    readonly property var r: ListView.view.map[k] || ({})
                    readonly property bool on: win.many.length > 1 ? !!win.picked[k] : win.sel === k
                    readonly property bool lit: on && win.awake
                    readonly property color ink: lit ? "white" : Theme.textPrimary
                    readonly property real gap: r.head ? 26 : 0
                    width: ListView.view.width; height: 44 + gap
                    T { x: 20; y: 7; visible: !!li.r.head; text: li.r.head || ""; color: Theme.textSecondary; font.pixelSize: 11; font.weight: Font.Bold }
                    Line { x: 20; width: parent.width - 34; y: 25; visible: !!li.r.head }
                    Rectangle { x: 8; width: parent.width - 17; height: 42; y: li.gap + 1; radius: 10; color: li.lit ? Theme.accent : li.on ? Theme.fillPressed : lm.containsMouse ? Theme.fillHover : Theme.off(Theme.fillHover); Behavior on color { ColorAnimation { duration: Theme.cFast } } }
                    Face { x: 18; y: li.gap + 6; size: 32; name: li.r.name || ""; photo: li.r.photo || "" }
                    Column {
                        x: 60; width: parent.width - 78; y: li.gap + 22 - height / 2; spacing: 0
                        T { width: parent.width; elide: Text.ElideRight; color: li.ink; textFormat: Text.StyledText; Behavior on color { ColorAnimation { duration: Theme.cFast } }
                            // En negrita, la palabra por la que se ordena
                            text: { const e = x => String(x || "").replace(/&/g, "&amp;").replace(/</g, "&lt;"), b = x => x === "" ? "" : "<b>" + e(x) + "</b>"; if (li.r.company || (!li.r.first && !li.r.last)) return b(li.r.name); return win.byFirst ? (b(li.r.first) + " " + e(li.r.last)).trim() : li.r.last ? (e(li.r.first) + " " + b(li.r.last)).trim() : b(li.r.first) } }
                        T { width: parent.width; elide: Text.ElideRight; visible: text !== ""; text: li.r.sub || ""; color: li.lit ? Qt.rgba(1, 1, 1, 0.8) : Theme.textSecondary; font.pixelSize: 12; Behavior on color { ColorAnimation { duration: Theme.cFast } } }
                    }
                    MouseArea {
                        id: lm
                        property real px: 0; property real py: 0; property bool drag: false
                        y: li.gap; width: parent.width; height: 44; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; preventStealing: drag
                        onPressed: (m) => { px = m.x; py = m.y; drag = false }
                        onPositionChanged: (m) => { if (!pressed || !(pressedButtons & Qt.LeftButton)) return; if (!drag && Math.abs(m.x - px) > 8 && Math.abs(m.x - px) > Math.abs(m.y - py)) { drag = true; if (!(win.many.length > 1 && win.picked[li.k])) win.choose(li.k); lift.start(li, m.x, m.y + li.gap) } else if (drag) lift.move(li, m.x, m.y + li.gap) }
                        onReleased: if (drag) lift.drop()
                        onCanceled: { drag = false; lift.on = false }
                        onClicked: (m) => { if (drag) { drag = false; return } if (m.button === Qt.RightButton) { if (!(win.many.length > 1 && win.picked[li.k])) win.choose(li.k); win.rowMenu(li, m.x, m.y + li.gap, li.k) } else win.tap(li.k, m.modifiers) }
                        onDoubleClicked: win.setEdit(true)
                    }
                    KeyFocus { tab: false; name: (li.r.name || "") + (li.r.sub ? ", " + li.r.sub : "") }
                }
            }
            EmptyState {
                shown: win.rows.length === 0; anchors.centerIn: parent; anchors.verticalCenterOffset: -16; k: 0.8
                icon: win.query.trim() !== "" ? Icons.search : win.drawn === "cumples" ? "gift-symbolic" : "system-users-symbolic"
                title: win.query.trim() !== "" ? qsTr("Sin resultados") : win.drawn === "cumples" ? qsTr("Ningún cumpleaños") : win.group ? qsTr("Lista vacía") : qsTr("Ningún contacto")
                note: win.query.trim() !== "" ? "" : win.drawn === "cumples" ? qsTr("Salen los de los contactos que tienen puesta la fecha.") : win.group ? qsTr("Arrastra aquí a la gente desde la lista de contactos.") : ""
            }
            Column {
                visible: win.drawn === "todos" && Contacts.items.length === 0 && win.query === ""; anchors.horizontalCenter: parent.horizontalCenter; y: parent.height / 2 + 34; spacing: 8
                PushBtn { width: 200; primary: true; text: qsTr("Añadir una cuenta…"); onClicked: win.act("account") }
                PushBtn { width: 200; text: qsTr("Importar un archivo…"); onClicked: win.act("import") }
                PushBtn { width: 200; text: qsTr("Contacto nuevo"); onClicked: win.act("new") }
            }
        }
    }

    // Arrastrar gente a una lista
    Item {
        id: lift
        property bool on: false
        property string over: ""
        property string label: ""
        property var who: ({})
        z: 900; width: 210; height: 44; visible: opacity > 0; opacity: on ? 1 : 0; scale: on ? 1 : 0.8; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } Behavior on scale { NumberAnimation { duration: Theme.tBase; easing: Theme.springSnappy } }
        function start(src, x, y) { who = src.r; label = win.many.length > 1 ? qsTr("%n contacto(s)", "", win.many.length) : src.r.name; on = true; move(src, x, y) }
        function move(src, px, py) { const p = src.mapToItem(lift.parent, px, py); lift.x = p.x + 8; lift.y = p.y + 6; let hit = ""; for (const s of win.sideRows) { if (!s.visible || s.gid === "" || s.ro) continue; const q = s.mapFromItem(lift.parent, p.x, p.y); if (q.x >= 0 && q.y >= 0 && q.x < s.width && q.y < s.height) hit = s.k } over = hit }
        function drop() { const k = over; on = false; over = ""; if (k === "") return; const ids = win.targets(), g = Contacts.groups.find(x => "g:" + x.id === k), other = ids.some(i => (Contacts.get(i).book || "") !== (g || {}).book); Contacts.addTo(k.slice(2), ids); hud.say(other ? qsTr("Esa lista es de otra cuenta") : qsTr("Añadido a «%1»").arg(g.name)) }
        Rectangle { anchors.fill: parent; radius: 11; color: Theme.tone("#3A3A3E", "white"); border.width: 1; border.color: Theme.hairline; opacity: 0.96
                    Face { x: 8; anchors.verticalCenter: parent.verticalCenter; size: 28; name: lift.who.name || ""; photo: lift.who.photo || "" }
                    T { x: 44; width: parent.width - 56; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: lift.label; font.weight: Font.Medium } }
    }

    // ---- Ficha --------------------------------------------------------------------------------------------------------
    Flickable {
        id: body
        x: listCol.x + listCol.width; y: -win.titlebarHeight; width: parent.width - x; height: parent.height + win.titlebarHeight; contentHeight: Math.max(height, card.y + card.height + 40); clip: true; boundsBehavior: Flickable.StopAtBounds; z: -1
        OverlayScroll { flick: body }
        MouseArea { width: body.width; height: body.contentHeight; onClicked: keys.forceActiveFocus() }
        // Cabecera con el color (o la foto, muy difuminada) de la persona
        Item {
            id: head
            width: body.width; height: 258; visible: win.has && win.many.length < 2; opacity: card.opacity
            Veil { anchors.fill: parent; pic: face.pict; from: face.tint[0]; to: face.tint[1]; force: pic !== "" ? 0.72 : Theme.dark ? 0.6 : 0.7 }
        }
        Item {
            id: card
            x: Math.round((body.width - width) / 2); y: win.titlebarHeight + 8; width: Math.min(540, body.width - 48); height: !win.has ? 0 : win.editing ? edit.height + 128 : view1.height + 128; visible: win.many.length < 2
            Face { id: face; live: true; anchors.horizontalCenter: parent.horizontalCenter; visible: win.has; size: 104; name: win.editing ? edit.liveName : win.full.name || ""; mail: ""; photo: win.editing ? edit.photo : win.full.photo || ""; glyph: win.full.company ? "system-users-symbolic" : ""
                   MouseArea { id: fm; anchors.fill: parent; hoverEnabled: true; enabled: win.editing; onClicked: face.photo === "" ? Contacts.choose("foto") : ctx.drop(face, [{ label: qsTr("Elegir otra foto…"), cmd: "foto" }, { label: qsTr("Quitar la foto"), cmd: "no" }], (c) => c === "foto" ? Contacts.choose("foto") : edit.photo = "")
                   }
                   Rectangle { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: -5; width: picR.width + 22; height: 24; radius: 12; color: fm.pressed ? "#58585C" : fm.containsMouse ? "#4A4A4E" : Qt.rgba(0.17, 0.17, 0.19, 0.92); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.14); opacity: win.editing ? 1 : 0; scale: 0.85 + 0.15 * opacity; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } } Behavior on color { ColorAnimation { duration: Theme.cFast } }
                               Row { id: picR; anchors.centerIn: parent; spacing: 5; Icon { anchors.verticalCenter: parent.verticalCenter; name: "camera-photo-symbolic"; size: 13; color: "white" } T { anchors.verticalCenter: parent.verticalCenter; text: face.photo === "" ? qsTr("Añadir foto") : qsTr("Cambiar"); color: "white"; font.pixelSize: 11; font.weight: Font.DemiBold } } } }
            Column {
                id: view1
                y: 116; width: parent.width; spacing: 14; visible: !!win.full.id && !win.editing
                Column {
                    width: parent.width; spacing: 2
                    Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight; text: win.full.name || ""; textFormat: Text.PlainText; color: Theme.textPrimary; font.family: Theme.displayFor(26); font.pixelSize: 26; font.letterSpacing: Theme.track(26); font.weight: Font.Bold }
                    T { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; visible: text !== ""; color: Theme.textSecondary; textFormat: Text.PlainText
                        text: { const f = win.full, l = []; if (f.nick) l.push("«" + f.nick + "»"); if (f.job) l.push(f.job); if (f.dept) l.push(f.dept); if (f.org && !f.company) l.push(f.org); return l.join(" · ") } }
                }
                Row {
                    x: Math.round((parent.width - width) / 2); spacing: 10
                    Act { icon: "mail-unread-symbolic"; text: qsTr("correo"); data1: win.first("emails"); onClicked: win.pickOne("emails", this) }
                    Act { icon: "phone-symbolic"; text: qsTr("llamar"); data1: win.first("phones"); onClicked: win.pickOne("phones", this) }
                    Act { icon: "mark-location-symbolic"; text: qsTr("mapa"); data1: win.first("addresses"); onClicked: win.pickOne("addresses", this) }
                    Act { icon: "view-grid-symbolic"; text: qsTr("código QR"); data1: win.full; onClicked: win.act("qr") }
                }
                Group { kind: "phones"; act: "call"; icon: "phone-symbolic" }
                Group { kind: "emails"; act: "mail"; icon: "mail-unread-symbolic" }
                Group { kind: "addresses"; act: "map"; icon: "mark-location-symbolic" }
                Group { kind: "urls"; act: "open"; icon: "go-next-symbolic" }
                Group { kind: "social"; act: ""; icon: "" }
                Group { kind: "fechas"; act: ""; icon: ""; list: { const f = win.full, l = []; if (f.bday) { const n = win.age(f.bday); l.push({ t: qsTr("cumpleaños"), v: win.dayText(f.bday) + (n >= 0 ? " " + qsTr("(%n año(s))", "", n) : "") }) } for (const d of f.dates || []) l.push({ t: d.t, v: win.dayText(d.v) }); return l } }
                Group { kind: "related"; act: "who"; icon: "" }
                Group { kind: "nota"; act: ""; icon: ""; list: win.full.note ? [{ t: qsTr("notas"), v: win.full.note }] : [] }
                T { width: parent.width; horizontalAlignment: Text.AlignHCenter; color: Theme.textSecondary; font.pixelSize: 11; wrapMode: Text.WordWrap
                    text: { const f = win.full; if (!f.id) return ""; const l = Contacts.groups.filter(g => g.uids.indexOf(f.uid) >= 0 && g.book === (Contacts.items.find(r => r.id === f.id) || {}).book).map(g => g.name), b = win.plain ? "" : win.bookName((Contacts.items.find(r => r.id === f.id) || {}).book || ""); return [b, l.length ? qsTr("En %1").arg(l.join(", ")) : "", f.ro ? qsTr("Solo lectura") : ""].filter(x => x).join(" · ") } }
            }
            Editor { id: edit; y: 116; width: parent.width; visible: win.editing }
        }
        EmptyState { shown: !win.has && win.many.length < 2 && card.opacity === 1 && win.rows.length > 0; parent: body; anchors.centerIn: parent; icon: "contact-symbolic"; title: qsTr("Ningún contacto seleccionado") }
        Column {
            parent: body; anchors.centerIn: parent; spacing: 12; visible: win.many.length > 1
            Row { anchors.horizontalCenter: parent.horizontalCenter; spacing: -14; Repeater { model: win.many.length > 1 ? win.many.slice(0, 6) : []; Face { required property string modelData; readonly property var r: Contacts.items.find(x => x.id === modelData) || ({}); size: 56; name: r.name || ""; photo: r.photo || ""; ring: 2 } } }
            T { anchors.horizontalCenter: parent.horizontalCenter; text: qsTr("%n contacto(s) seleccionado(s)", "", win.many.length); font.pixelSize: 17; font.weight: Font.Bold }
            Row { anchors.horizontalCenter: parent.horizontalCenter; spacing: 8; PushBtn { text: qsTr("Escribir…"); onClicked: win.act("mailMany") } PushBtn { text: qsTr("Lista nueva…"); onClicked: win.newList(win.many) } PushBtn { text: qsTr("Eliminar"); danger: true; onClicked: win.remove(win.many) } }
        }
    }
    // Al desplazar la ficha, pasa fundida por debajo de los botones
    Veil { x: body.x; y: -win.titlebarHeight; width: body.width; height: 92; from: Theme.windowBg; to: Theme.windowBg; force: 1; opacity: Math.max(0, Math.min(1, (body.contentY - 60) / 90)); visible: opacity > 0 }
    EdgeFade { flick: body; upper: false; z: 0 }
    // Mancha de color (o la foto desenfocada) que se apaga hacia abajo y respeta la esquina de la ventana (src/coverprovider.cpp, «c»)
    component Veil: Item {
        id: ve
        property string pic: ""
        property color from
        property color to
        property real force: 1
        readonly property string want: { const w = Math.round(width), hex = c => { const t = String(c).slice(1); return t.length > 6 ? t.slice(-6) : t }; return w < 2 ? "" : "image://caratula/c" + win.corner + "@" + w + "x" + Math.round(height) + "@" + hex(from) + "@" + hex(to) + "@" + force + "/" + encodeURIComponent(pic) }
        property string made: ""
        onWantChanged: if (!win.resizing || made === "") made = want
        Connections { target: win; function onResizingChanged() { if (!win.resizing) ve.made = ve.want } }
        PicFade { anchors.fill: parent; source: ve.made; time: Theme.tSlow }
    }
    // Con varios correos o teléfonos, se elige cuál
    function pickOne(kind, src) {
        const l = full[kind] || [], f = kind === "emails" ? (x) => write(x.v) : kind === "phones" ? (x) => call(x.v) : (x) => map(x); if (!l.length) return; if (l.length === 1) { f(l[0]); return }
        ctx.drop(src, l.map((x, i) => ({ label: (kind === "addresses" ? place(x).replace(/\n/g, ", ") : x.v) + "  —  " + tag(x.t), cmd: "n" + i })), (c) => f(l[Number(c.slice(1))]))
    }
    component Act: Item {
        id: ac
        property string icon
        property string text
        property var data1: null
        readonly property bool can: !!data1
        signal clicked()
        width: Math.min(74, Math.floor((card.width - 30) / 4)); height: 54; opacity: can ? 1 : 0.38; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        Rectangle { anchors.fill: parent; radius: 14; color: am.pressed ? Theme.fillPressed : am.containsMouse && ac.can ? Theme.tone(Qt.rgba(1, 1, 1, 0.16), "white") : Theme.tone(Qt.rgba(1, 1, 1, 0.1), Qt.rgba(1, 1, 1, 0.72)); Behavior on color { ColorAnimation { duration: Theme.cFast } } border.width: Theme.dark ? 0 : 1; border.color: Theme.hairline }
        Icon { anchors.horizontalCenter: parent.horizontalCenter; y: 9; name: ac.icon; size: 19; color: ac.can ? Theme.accentText : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
        T { anchors.horizontalCenter: parent.horizontalCenter; y: 33; text: ac.text; font.pixelSize: 11; color: ac.can ? Theme.accentText : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
        scale: am.pressed && can ? 0.96 : 1; Behavior on scale { NumberAnimation { duration: Theme.tPress; easing.type: Easing.OutCubic } }
        MouseArea { id: am; anchors.fill: parent; hoverEnabled: true; enabled: ac.can; onClicked: ac.clicked() }
        KeyFocus { name: ac.text; onPress: if (ac.can) ac.clicked() }
    }
    // Un bloque de datos del mismo tipo
    component Group: Rectangle {
        id: gr
        property string kind
        property string act
        property string icon
        property var list: win.full[kind] || []
        visible: list.length > 0; width: parent ? parent.width : 0; height: gc1.height; radius: 13; color: Theme.tone(Qt.rgba(1, 1, 1, 0.06), Qt.rgba(0, 0, 0, 0.035))
        Column {
            id: gc1
            width: parent.width
            Repeater {
                model: gr.list
                Item {
                    id: dt
                    required property var modelData
                    required property int index
                    readonly property string value: gr.kind === "addresses" ? win.place(modelData) : String(modelData.v || "")
                    readonly property string shownValue: gr.kind === "urls" ? value.replace(/^https?:\/\//, "").replace(/\/$/, "") : value
                    width: gc1.width; height: Math.ceil(dv.height) + 36
                    Line { visible: dt.index > 0; x: 14; width: parent.width - 28 }
                    Rectangle { anchors.fill: parent; anchors.margins: 3; radius: 10; color: dm.pressed || ctx.up && ctx.owner === dt ? Theme.fillPressed : dm.containsMouse ? Theme.fillHover : Theme.off(Theme.fillHover); Behavior on color { ColorAnimation { duration: Theme.cFast } } }
                    T { x: 14; y: 9; text: gr.kind === "social" ? String(dt.modelData.t || "").replace(/^./, c => c.toUpperCase()) : win.tag(dt.modelData.t); font.pixelSize: 11; color: Theme.textSecondary }
                    T { id: dv; x: 14; y: 25; width: parent.width - 28 - (gr.icon !== "" ? 40 : 0); wrapMode: Text.Wrap; textFormat: Text.PlainText; lineHeight: gr.kind === "nota" || gr.kind === "addresses" ? 1.15 : 1; text: dt.shownValue; color: gr.act !== "" && gr.act !== "who" ? Theme.accentText : Theme.textPrimary }
                    MouseArea { id: dm; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: (m) => { if (m.button === Qt.RightButton) { ctx.owner = dt; ctx.at(dt, m.x, m.y, win.valueItems(gr.act), (c) => win.valueDo(c, dt.modelData, dt.value)) } else win.valueDo(gr.act === "" ? "copy" : gr.act, dt.modelData, dt.value) } }
                    Rectangle { visible: gr.icon !== ""; anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; width: 28; height: 28; radius: 14; color: cm1.containsMouse ? Theme.fillPressed : Theme.off(Theme.fillPressed); opacity: dm.containsMouse || cm1.containsMouse ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } Behavior on color { ColorAnimation { duration: Theme.cFast } }
                                Icon { anchors.centerIn: parent; name: "edit-copy-symbolic"; size: 14; color: Theme.textSecondary }
                                MouseArea { id: cm1; anchors.fill: parent; hoverEnabled: true; onClicked: win.copy(dt.value) } Tip { text: qsTr("Copiar") } }
                    KeyFocus { name: win.tag(dt.modelData.t) + ": " + dt.value; onPress: win.valueDo(gr.act === "" ? "copy" : gr.act, dt.modelData, dt.value) }
                }
            }
        }
    }
    function valueItems(act) { const l = act === "call" ? [{ label: qsTr("Llamar con el móvil…"), cmd: "call" }] : act === "mail" ? [{ label: qsTr("Escribir un correo…"), cmd: "mail" }, { label: qsTr("Buscar sus mensajes"), cmd: "find" }] : act === "map" ? [{ label: qsTr("Ver en el mapa"), cmd: "map" }] : act === "open" ? [{ label: qsTr("Abrir la web"), cmd: "open" }] : []; return l.concat(l.length ? [{ sep: true }] : []).concat([{ label: qsTr("Copiar"), cmd: "copy" }, { label: qsTr("Mostrar en grande"), cmd: "big" }]) }
    function valueDo(c, m, v) { if (c === "call") call(v); else if (c === "mail") write(v); else if (c === "find") Launcher.launch("correo", "buscar:de:" + v); else if (c === "map") map(m); else if (c === "open") Quick.open(v.indexOf("://") > 0 ? v : "https://" + v); else if (c === "copy") copy(v); else if (c === "big") big.show(v); else if (c === "who") { const r = Contacts.items.find(x => Contacts.fold(x.name) === Contacts.fold(v)); if (r) choose(r.id) } }
    covered: big.open
    cover: BigText { id: big; anchors.fill: parent }

    // ---- Edición -------------------------------------------------------------------------------------------------------
    component Editor: Column {
        id: ed
        spacing: 14
        property var was: ({})
        property string photo: ""
        property bool company: false
        readonly property string liveName: company ? orgI.text : (firstI.text + " " + lastI.text).trim() || orgI.text
        function load() {
            was = win.draft || win.full; photo = was.photo || ""; company = !!was.company; firstI.text = was.first || ""; lastI.text = was.last || ""; orgI.text = was.org || ""; jobI.text = was.job || ""; nickI.text = was.nick || ""; bdI.text = dayIn(was.bday || ""); noteI.text = was.note || ""
            for (const l of [phE, maE, adE, urE, daE, reE]) l.load(was[l.kind] || []); Qt.callLater(() => (company ? orgI : firstI).input.forceActiveFocus())
        }
        function setPhoto(p) { const f = Contacts.photoFrom(p); if (f !== "") photo = f; else hud.say(qsTr("No se ha podido abrir esa imagen")) }
        function dayIn(d) { if (!d) return ""; const p = d.replace(/^--/, "0-").split("-").map(Number); return p[2] + "/" + p[1] + (p[0] ? "/" + p[0] : "") }
        // «24/12/1990», «24-12-90» o «24/12» → «1990-12-24» o «--12-24»; mal escrito, null
        function dayOut(t) { t = t.trim(); if (t === "") return ""; const m = t.match(/^(\d{1,2})[\/.\- ](\d{1,2})(?:[\/.\- ](\d{2}|\d{4}))?$/), z = n => (n < 10 ? "0" : "") + n; if (!m) return null; const d = Number(m[1]), mo = Number(m[2]); let y = m[3] ? Number(m[3]) : 0; if (m[3] && m[3].length === 2) y += y > Number(win.today.slice(2, 4)) ? 1900 : 2000; const c = new Date(y || 2000, mo - 1, d); if (c.getMonth() !== mo - 1 || c.getDate() !== d) return null; return (y ? y : "-") + "-" + z(mo) + "-" + z(d) }
        function value() { const o = { id: was.id || "", first: firstI.text.trim(), last: lastI.text.trim(), org: orgI.text.trim(), job: jobI.text.trim(), nick: nickI.text.trim(), note: noteI.text.replace(/\s+$/, ""), company: company, photo: photo }; const b = dayOut(bdI.text); o.bday = b === null ? was.bday || "" : b; for (const l of [phE, maE, adE, urE, daE, reE]) o[l.kind] = l.value(); for (const k of ["middle", "prefix", "suffix", "dept", "social", "uid"]) if (was[k] !== undefined) o[k] = was[k]; if (!was.id) o.book = was.book || ""; return o }
        function dirty() { const v = value(), a = was, e = x => x === undefined || x === null || x === false ? "" : Array.isArray(x) ? (x.length ? JSON.stringify(x.map(norm)) : "") : String(x); for (const k in v) if (k !== "id" && k !== "book" && k !== "uid" && e(v[k]) !== e(a[k])) return true; return false }
        function norm(x) { const o = []; for (const k of Object.keys(x).sort()) if (x[k] !== "" && x[k] !== undefined) o.push(k, String(x[k])); return o }
        function empty(v) { return !v.first && !v.last && !v.org && !v.nick && !v.note && !v.phones.length && !v.emails.length && !v.addresses.length && !v.urls.length }
        function save() { const v = value(); if (!was.id && empty(v)) return ""; if (was.id && !dirty()) return was.id; return Contacts.save(v) }
        Rectangle {
            width: parent.width; height: Math.ceil(nmC.height) + 24; radius: 13; color: Theme.tone(Qt.rgba(1, 1, 1, 0.06), Qt.rgba(0, 0, 0, 0.035))
            Column {
                id: nmC
                x: 14; y: 12; width: parent.width - 28; spacing: 8
                FormField { id: firstI; labelW: 110; label: qsTr("Nombre"); onAccepted: win.done(); onRejected: win.setEdit(false) }
                FormField { id: lastI; labelW: 110; label: qsTr("Apellidos"); onAccepted: win.done(); onRejected: win.setEdit(false) }
                FormField { id: orgI; labelW: 110; label: qsTr("Empresa"); onAccepted: win.done(); onRejected: win.setEdit(false) }
                FormField { id: jobI; labelW: 110; label: qsTr("Puesto"); onAccepted: win.done(); onRejected: win.setEdit(false) }
                FormField { id: nickI; labelW: 110; label: qsTr("Alias"); onAccepted: win.done(); onRejected: win.setEdit(false) }
                Item { width: parent.width; height: 24; T { x: 110; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Es una empresa"); color: Theme.textSecondary } Switch { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; on: ed.company; onToggled: (v) => ed.company = v } }
            }
        }
        Many { id: phE; kind: "phones"; hint: qsTr("Teléfono"); tags: ["movil", "casa", "trabajo", "iphone", "principal", "fax-trabajo", "otro"] }
        Many { id: maE; kind: "emails"; hint: qsTr("Correo"); tags: ["casa", "trabajo", "otro"] }
        Many { id: adE; kind: "addresses"; tags: ["casa", "trabajo", "otro"] }
        Many { id: urE; kind: "urls"; hint: "ejemplo.es"; tags: ["web", "casa", "trabajo", "otro"] }
        Rectangle {
            width: parent.width; height: 54; radius: 13; color: Theme.tone(Qt.rgba(1, 1, 1, 0.06), Qt.rgba(0, 0, 0, 0.035))
            FormField { id: bdI; x: 14; y: 12; width: parent.width - 28; labelW: 110; label: qsTr("Cumpleaños"); hint: qsTr("24/12/1990, o sin año"); onAccepted: win.done(); onRejected: win.setEdit(false)
                        extra: T { height: 24; verticalAlignment: Text.AlignVCenter; rightPadding: 8; font.pixelSize: 12; readonly property var d: ed.dayOut(bdI.text); color: d === null ? Theme.red : Theme.textSecondary; text: bdI.text.trim() === "" ? "" : d === null ? qsTr("Fecha no válida") : win.dayText(d) } }
        }
        Many { id: daE; kind: "dates"; hint: qsTr("24/12/2015"); tags: ["aniversario", "otro"]; dates: true }
        Many { id: reE; kind: "related"; hint: qsTr("Nombre"); tags: ["pareja", "conyuge", "madre", "padre", "hermana", "hermano", "hija", "hijo", "amistad", "asistente", "otro"] }
        Rectangle {
            width: parent.width; height: Math.ceil(noteI.height) + 24; radius: 13; color: Theme.tone(Qt.rgba(1, 1, 1, 0.06), Qt.rgba(0, 0, 0, 0.035))
            FormField { id: noteI; x: 14; y: 12; width: parent.width - 28; labelW: 110; label: qsTr("Notas"); area: true; onRejected: win.setEdit(false) }
        }
        PushBtn { visible: !!ed.was.id; danger: true; text: qsTr("Eliminar contacto"); onClicked: win.remove([ed.was.id]) }
    }
    // Varios valores del mismo tipo, cada uno con su etiqueta: siempre queda una fila vacía al final, como en macOS
    component Many: Rectangle {
        id: mn
        property string kind
        property string hint
        property var tags: []
        property bool dates: false
        readonly property bool addr: kind === "addresses"
        property int serial: 0
        function load(l) { rowsM.clear(); for (const x of l) push(x); push(null) }
        function free() { const used = []; for (let i = 0; i < rowsM.count; ++i) used.push(rowsM.get(i).tag); return tags.find(t => used.indexOf(t) < 0) || "otro" }     // la primera etiqueta sin usar
        function push(x) { rowsM.append({ n: ++serial, tag: x ? x.t || "otro" : free(), raw: x ? JSON.stringify(x) : "{}" }) }
        function value() { const o = []; for (let i = 0; i < rp.count; ++i) { const it = rp.itemAt(i); if (!it) continue; const v = it.value(); if (v) o.push(v) } return o }
        width: parent ? parent.width : 0; height: Math.ceil(mc.height) + 24; radius: 13; color: Theme.tone(Qt.rgba(1, 1, 1, 0.06), Qt.rgba(0, 0, 0, 0.035))
        ListModel { id: rowsM }
        Column {
            id: mc
            x: 14; y: 12; width: parent.width - 28; spacing: 8
            Repeater {
                id: rp
                model: rowsM
                Item {
                    id: mr
                    required property int index
                    required property int n
                    required property string tag
                    required property string raw
                    readonly property var src: JSON.parse(raw)
                    readonly property bool blank: mn.addr ? !(st.text || zi.text || ci.text || co.text || pr.text) : fv.text.trim() === ""
                    readonly property bool extra: index === rowsM.count - 1
                    function value() {
                        if (blank) return null; if (mn.addr) { const o = { t: tag }; const put = (k, v) => { if (v.trim() !== "") o[k] = v.trim() }; put("street", st.text); put("zip", zi.text); put("city", ci.text); put("state", pr.text); put("country", co.text); return o }
                        if (mn.dates) { const d = edit.dayOut(fv.text); return d ? { t: tag, v: d } : null } return { t: tag, v: fv.text.trim() }
                    }
                    function grow() { if (extra && !blank) mn.push(null) }
                    width: mc.width; height: mn.addr ? (blank && !open1 ? 30 : 106) : 30; clip: mn.addr && height < 106
                    property bool open1: false
                    Behavior on height { enabled: mn.addr; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
                    Rectangle {
                        id: tg
                        x: 20; width: 84; height: 24; y: 3; radius: 7; color: tgm.pressed ? Theme.fillPressed : tgm.containsMouse ? Theme.fillHover : Theme.off(Theme.fillHover); Behavior on color { ColorAnimation { duration: Theme.cFast } }
                        T { anchors.right: parent.right; anchors.rightMargin: 18; width: parent.width - 20; horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: win.tag(mr.tag); font.pixelSize: 12; color: Theme.accentText }
                        Icon { anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter; name: "pan-up-down-symbolic"; size: 11; color: Theme.textSecondary }
                        MouseArea { id: tgm; anchors.fill: parent; hoverEnabled: true
                                    onClicked: ctx.drop(tg, mn.tags.concat(mn.tags.indexOf(mr.tag) < 0 ? [mr.tag] : []).map(t => ({ label: win.tag(t), cmd: "t:" + t, checked: t === mr.tag })).concat([{ sep: true }, { label: qsTr("Otra etiqueta…"), cmd: "new" }]), (c) => { const i = mr.index; if (c === "new") namer.ask(qsTr("Etiqueta"), "", (t) => rowsM.setProperty(i, "tag", t)); else rowsM.setProperty(i, "tag", c.slice(2)) }) }
                        KeyFocus { name: win.tag(mr.tag); onPress: tgm.clicked(null) }
                    }
                    // Quitar esta fila
                    Rectangle { x: 0; y: 7; width: 16; height: 16; radius: 8; color: Theme.red; opacity: mr.extra && mr.blank ? 0 : 1; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                                Rectangle { anchors.centerIn: parent; width: 8; height: 1.6; radius: 0.8; color: "white" }
                                MouseArea { anchors.fill: parent; anchors.margins: -5; onClicked: { const i = mr.index; if (i === rowsM.count - 1) mn.push(null); rowsM.remove(i) } } }
                    FormField { id: fv; visible: !mn.addr; x: 110; width: parent.width - 110; hint: mn.hint; onEdited: mr.grow(); onAccepted: win.done(); onRejected: win.setEdit(false); Component.onCompleted: text = mn.dates ? edit.dayIn(mr.src.v || "") : mr.src.v || "" }
                    Item {
                        visible: mn.addr; x: 110; width: parent.width - 110; height: 106
                        FormField { id: st; width: parent.width; hint: mr.blank && !mr.open1 ? qsTr("Dirección") : qsTr("Calle, número y piso"); onEdited: mr.grow(); onAccepted: win.done(); onRejected: win.setEdit(false); Component.onCompleted: text = (mr.src.street || "").replace(/\n/g, ", "); input.onActiveFocusChanged: if (input.activeFocus) mr.open1 = true }
                        FormField { id: zi; y: 38; width: 96; hint: qsTr("Código postal"); onEdited: mr.grow(); onAccepted: win.done(); onRejected: win.setEdit(false); Component.onCompleted: text = mr.src.zip || "" }
                        FormField { id: ci; y: 38; x: 104; width: parent.width - 104; hint: qsTr("Población"); onEdited: mr.grow(); onAccepted: win.done(); onRejected: win.setEdit(false); Component.onCompleted: text = mr.src.city || "" }
                        FormField { id: pr; y: 76; width: (parent.width - 8) / 2; hint: qsTr("Provincia"); onEdited: mr.grow(); onAccepted: win.done(); onRejected: win.setEdit(false); Component.onCompleted: text = mr.src.state || "" }
                        FormField { id: co; y: 76; x: pr.width + 8; width: pr.width; hint: qsTr("País"); onEdited: mr.grow(); onAccepted: win.done(); onRejected: win.setEdit(false); Component.onCompleted: text = mr.src.country || "" }
                    }
                }
            }
        }
    }

    // ---- Menús, avisos y teclado -------------------------------------------------------------------------------------------
    PopMenu { id: ctx; edge: win.sh; property Item owner: null }
    AskSheet { id: ask; topInset: win.titlebarHeight }
    function rowMenu(item, x, y, id) {
        const ids = targets(), one = ids.length === 1, f = one ? Contacts.get(id) : ({}), book = (Contacts.items.find(r => r.id === id) || {}).book || "", lists = Contacts.groups.filter(g => g.book === book && !g.ro)
        const l = [{ label: qsTr("Escribir un correo…"), cmd: "mailMany" }]; if (one) l.push({ label: qsTr("Mostrar código QR…"), cmd: "qr" })
        l.push({ sep: true }, { label: qsTr("Añadir a la lista"), items: lists.map(g => ({ label: g.name, cmd: "add:" + g.id })).concat(lists.length ? [{ sep: true }] : []).concat([{ label: qsTr("Lista nueva…"), cmd: "listNew" }]) }); if (group && !group.ro) l.push({ label: qsTr("Quitar de «%1»").arg(group.name), cmd: "take" })
        if (one) l.push({ sep: true }, { label: qsTr("Editar"), cmd: "edit", disabled: !!f.ro }, { label: Contacts.me === id ? qsTr("Esta no es mi tarjeta") : qsTr("Esta es mi tarjeta"), cmd: "me" }); else if (ids.length > 1) l.push({ sep: true }, { label: qsTr("Combinar en uno"), cmd: "unite" })
        l.push({ label: one ? qsTr("Exportar tarjeta…") : qsTr("Exportar…"), cmd: "export" }, { sep: true }, { label: qsTr("Eliminar"), cmd: "trash", disabled: !!f.ro }); ctx.at(item, x, y, l, (c) => act(c))
    }
    Popover {
        id: prefs
        Column {
            width: 330; spacing: 12
            Item { width: parent.width; height: 24; T { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Ordenar por") } Pick { anchors.right: parent.right; options: [{ k: "apellido", t: qsTr("Apellidos") }, { k: "nombre", t: qsTr("Nombre") }]; current: Contacts.order; onPicked: (k) => Contacts.order = k } }
            Item { visible: !win.plain; width: parent.width; height: 24; T { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Guardar los nuevos en") } Pick { anchors.right: parent.right; options: Contacts.books.filter(b => !b.ro).map(b => ({ k: "b" + b.id, t: b.account ? win.accountName(b.account) + (Contacts.books.filter(x => x.account === b.account).length > 1 ? " · " + b.name : "") : b.name })); current: "b" + Contacts.book; onPicked: (k) => Contacts.book = k.slice(1) } }
            Line { width: parent.width }
            Row { spacing: 8; PushBtn { text: qsTr("Buscar repetidos…"); onClicked: { prefs.hide(); win.unify() } } PushBtn { text: qsTr("Importar un archivo…"); onClicked: { prefs.hide(); win.act("import") } } }
        }
    }
    Rectangle {
        id: hud
        property string text
        function say(t) { text = t; up = true; hudT.restart() }
        property bool up: false
        Timer { id: hudT; interval: 1700; onTriggered: hud.up = false }
        anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 26; z: 800; width: hudR.width + 36; height: 38; radius: 19
        color: Theme.tone("#3A3A3E", "#2C2C2E"); opacity: up ? 1 : 0; visible: opacity > 0; scale: 0.92 + 0.08 * opacity; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
        Row { id: hudR; anchors.centerIn: parent; spacing: 8; Icon { anchors.verticalCenter: parent.verticalCenter; name: "object-select-symbolic"; size: 14; color: "white" } T { anchors.verticalCenter: parent.verticalCenter; text: hud.text; color: "white"; font.weight: Font.Medium } }
    }
    QrSheet { id: qrBox; anchors.fill: parent; topInset: win.titlebarHeight }
    AccountLater { id: adder; anchors.fill: parent; topInset: win.titlebarHeight; people: true }
    NameSheet { id: namer; anchors.fill: parent; topInset: win.titlebarHeight }

    Item {
        id: keys
        focus: true
        function step(d) { const l = win.rows; if (!l.length) return; const i = l.findIndex(r => r.id === win.sel), n = i < 0 ? (d > 0 ? 0 : l.length - 1) : Math.max(0, Math.min(l.length - 1, i + d)); win.choose(l[n].id); lv.reveal(n) }
        Keys.onPressed: (e) => {
            if (win.editing && e.key === Qt.Key_Escape) win.setEdit(false); else if (e.key === Qt.Key_Down) step(1); else if (e.key === Qt.Key_Up) step(-1)
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) win.setEdit(true); else if (e.key === Qt.Key_Backspace || e.key === Qt.Key_Delete) win.act("trash")
            else if (!win.editing && e.text.length === 1 && e.text > " " && !(e.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) { find.forceActiveFocus(); find.insert(find.length, e.text) } else return
            e.accepted = true
        }
    }
    Connections { target: AppActions; function onOpenAsked(o) { win.openThis(o) } function onActionInvoked(a) { win.act(a) } }
    function act(a) {
        const ids = targets()
        if (a === "close") closeRequested(); else if (a === "new") create(); else if (a === "newList" || a === "listNew") newList(a === "listNew" ? ids : []); else if (a === "search") find.forceActiveFocus(); else if (a === "prefs") prefs.toggle(prefBtn)
        else if (a === "edit") setEdit(true); else if (a === "save") { if (editing) done() } else if (a === "trash") { if (!editing) remove(ids.filter(i => !Contacts.get(i).ro)) } else if (a === "undo") { if (Contacts.undoable) { Contacts.undo(); hud.say(qsTr("Recuperado")) } }
        else if (a === "import") Contacts.choose("tarjetas"); else if (a === "export") saveAs(ids); else if (a === "exportAll") saveAs(rows.map(r => r.id)); else if (a === "repeated") unify(); else if (a === "account") adder.create()
        else if (a === "qr") { if (full.id) qrBox.show(Contacts.card(shown), full.name, qsTr("Al escanearlo con la cámara del móvil, se añade este contacto.")) }
        else if (a === "mail") { Launcher.launch("correo", "mailto:?subject=" + encodeURIComponent(full.name) + "&body=" + encodeURIComponent([full.name].concat((full.phones || []).map(x => x.v), (full.emails || []).map(x => x.v)).join("\n"))) }
        else if (a === "mailMany") { const to = Contacts.items.filter(r => ids.indexOf(r.id) >= 0 && r.mail !== "").map(r => addr(r.name, r.mail)); if (to.length) Launcher.launch("correo", "mailto:" + to.join(",")); else hud.say(qsTr("No tiene correo")) }
        else if (a === "me") Contacts.setMe(Contacts.me === shown ? "" : shown); else if (a === "goMe") { if (Contacts.me !== "") { go("todos"); choose(Contacts.me) } } else if (a === "unite") { const l = ids; picked = ({}); choose(Contacts.unite(l)) } else if (a === "take") { const n = neighbour(ids); Contacts.takeFrom(group.id, ids); choose(n) }
        else if (a.indexOf("add:") === 0) { Contacts.addTo(a.slice(4), ids); const g = Contacts.groups.find(x => x.id === a.slice(4)); hud.say(qsTr("Añadido a «%1»").arg(g ? g.name : "")) } else if (a.indexOf("order-") === 0) Contacts.order = a.slice(6); else if (a.indexOf("view-") === 0) go(a.slice(5))
    }
    Shortcut { sequence: "Ctrl+N"; onActivated: win.act("new") }
    Shortcut { sequence: "Ctrl+Shift+N"; onActivated: win.act("newList") }
    Shortcut { sequence: "Ctrl+F"; onActivated: win.act("search") }
    Shortcut { sequence: "Ctrl+L"; onActivated: win.editing ? win.act("save") : win.act("edit") }
    Shortcut { sequence: "Ctrl+S"; onActivated: win.act("save") }
    Shortcut { sequence: "Ctrl+Z"; enabled: !win.editing && !find.activeFocus; onActivated: win.act("undo") }
    Shortcut { sequence: "Ctrl+A"; enabled: !win.editing && !find.activeFocus; onActivated: { const p = ({}); for (const r of win.rows) p[r.id] = true; win.picked = p } }
    Shortcut { sequence: "Ctrl+,"; onActivated: win.act("prefs") }
}
