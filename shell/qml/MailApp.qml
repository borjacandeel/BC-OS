import QtQuick
import BCShell

// Correo de macOS 27: buzones, lista de conversaciones y lectura, todo en una ventana; escribir, en la suya. Lo que se ve sale de
// la base local (Mail, src/mail.h), así que abrir, buscar y cambiar de buzón es inmediato y funciona sin conexión.
AppWindow {
    id: win
    sidebarWidth: 226
    width: 1180 + 2 * sh; height: 740 + 2 * sh
    minimumWidth: 890 + 2 * sh; minimumHeight: 460 + 2 * sh
    titlebarHeight: 52; edgeFade: false
    title: qsTr("Correo")
    visible: mine
    property bool mine: false
    quits: writers === 0
    front: lastFront === null
    property int writers: 0
    property var lastFront: null                 // la última ventana de escribir que estuvo activa
    onActiveChanged: if (active) lastFront = null
    onGone: if (writers === 0) Qt.quit()

    property var ui: { try { return JSON.parse(Quick.readData("correo-vista") || "{}") } catch (e) { return ({}) } }
    function saveUi(c) { ui = Object.assign({}, ui, c); Quick.writeData("correo-vista", JSON.stringify(ui)) }
    readonly property bool faces: ui.faces !== false
    readonly property bool newestTop: ui.newestTop !== false
    readonly property real zoom: ui.zoom || 1
    readonly property bool none: Mail.accounts.length === 0
    property real lit: none ? 0 : 1         // al quitar la última cuenta o poner la primera, un estado se funde con el otro
    Behavior on lit { enabled: win.mine; NumberAnimation { duration: Theme.tSlow; easing.type: Easing.OutQuad } }

    // ---- Qué se ve -------------------------------------------------------------------------------------------
    property string box: "entrada"
    property var sel: ({})                       // elegidas en la lista: {clave: true}
    property double cur: -1                      // la que manda (la última pulsada)
    property double anchorKey: -1
    readonly property int many: Object.keys(sel).length
    property double shown: -1                    // conversación dibujada
    property var ids: []                         // sus mensajes
    property var head: ({})
    property var folded: ({})
    property bool images: ui.images === true
    readonly property bool modal: accs.open || ask.open || nameBox.open || signs.open
    function go(b) { if (find.text !== "") { find.text = ""; Mail.search("") } if (b === box) return; box = b; listSw.run(0) }
    Swap { id: listSw; target: listBox; onSwap: { lv.quiet = true; Mail.open(win.box); lv.positionViewAtBeginning(); win.pickNone(); lv.quiet = false } }
    function pickNone() { sel = ({}); cur = -1; anchorKey = -1; open(-1) }
    function pick(k, mods) {
        if (mods & Qt.ControlModifier) { const s = Object.assign({}, sel); if (s[k]) delete s[k]; else s[k] = true; sel = s; cur = anchorKey = k }
        else if ((mods & Qt.ShiftModifier) && anchorKey >= 0) { const a = Mail.list.indexOf(anchorKey), b = Mail.list.indexOf(k), s = {}; for (let i = Math.min(a, b); i <= Math.max(a, b); ++i) { const r = Mail.list.at(i); if (r.key !== undefined) s[r.key] = true } sel = s; cur = k }
        else { const s = {}; s[k] = true; sel = s; cur = anchorKey = k }
        open(many === 1 ? Number(Object.keys(sel)[0]) : -1); keys.forceActiveFocus()
    }
    function step(d, shift) { const n = Mail.list.count; if (!n) return; const i = cur < 0 ? (d > 0 ? -1 : n) : Mail.list.indexOf(cur), j = Math.max(0, Math.min(n - 1, i + d)), r = Mail.list.at(j); if (r.key === undefined) return; pick(r.key, shift ? Qt.ShiftModifier : 0); showRow(j) }
    // Deja la fila entera a la vista, sin que la tape el fundido de los bordes
    Timer { id: rowLater; property int row; interval: 30; onTriggered: win.showRow(row) }
    Glide { id: rowGlide }
    function showRow(i) {
        if (lv.height < 80) { rowLater.row = i; rowLater.start(); return }      // recién abierta: la lista aún no tiene tamaño
        rowGlide.row(lv, i)
    }
    property double wanted: -1
    function open(k) { if (k === wanted) return; wanted = k; seenT.stop(); if (k === shown && !cardSw.running) return; settled = false; cardSw.run(0) }
    property bool settled: true
    Swap { id: cardSw; target: thread; busy: win.shown >= 0 && !win.settled; onSwap: { win.folded = ({}); win.shown = win.wanted; win.refresh(true); reader.contentY = 0; if (win.shown < 0) win.settled = true; else settleMax.restart(); if (win.shown >= 0) seenT.restart() } }
    Timer { id: settleMax; interval: 320; onTriggered: win.settled = true }      // si tarda en componerse, entra igual
    function refresh(first) {
        const r = shown < 0 ? {} : Mail.list.at(Mail.list.indexOf(shown)), id = r.id || (head.id || 0)
        if (shown < 0) { ids = []; head = ({}); return }
        const l = Mail.conversation(r.thread || head.thread || shown, id); if (r.id !== undefined) head = r
        if (!l.length) { ids = []; return } const o = newestTop ? l.slice().reverse() : l
        if (JSON.stringify(o) !== JSON.stringify(ids)) { ids = o; if (first && o.length > 6) { const f = {}; o.forEach((x, i) => { const m = Mail.message(x), last = newestTop ? i < 3 : i >= o.length - 3; if (!last && !m.unread) f[x] = true }); folded = f } }
    }
    Connections {
        target: Mail
        function onConversationChanged() { if (win.shown >= 0) win.refresh(false) }
        function onAsked(arg) { win.handle(arg); win.raiseUp() }
        function onSent(ok, error, said) { if (!ok) ask.ask(qsTr("No se ha podido enviar"), win.sendError(error, said), [{ k: "si", t: qsTr("Ver la bandeja de salida") }], () => win.go("salida")); else { hud.say(qsTr("Enviado")); Sounds.play("sent") } }
        function onRefused(said) { ask.ask(qsTr("El servidor no ha dejado hacer ese cambio"), said, [{ k: "si", t: qsTr("Aceptar") }], null) }
        function onUnsubscribed(ok) { if (ok) hud.say(qsTr("Baja solicitada")); else ask.ask(qsTr("No se ha podido pedir la baja"), qsTr("Busca en el mensaje el enlace para darte de baja."), [{ k: "si", t: qsTr("Aceptar") }], null) }
        function onFileReady(id, s, path, ok) { win.arrived(id, s, path, ok) }
        function onBoxesChanged() { if (win.none) return; if (win.box.indexOf("b:") === 0 && Mail.title(win.box) === "") win.go("entrada") }
    }
    Timer { id: seenT; interval: 450; onTriggered: { if (win.shown < 0 || win.active === false && AppConfig.demo === "" ) return; const l = win.ids.filter(i => Mail.message(i).unread); if (l.length) Mail.setSeen(l, true) } }
    function sendError(e, said) { return e === "clave" ? qsTr("El servidor no acepta la contraseña de la cuenta.") : e === "destinatario" ? qsTr("El servidor no acepta a alguno de los destinatarios.") + (said ? "\n" + said : "") : e === "tamano" ? qsTr("El mensaje pesa más de lo que permite el servidor.") : said ? said : qsTr("Sigue en la bandeja de salida y se volverá a intentar.") }

    // Sobre qué se actúa: lo elegido en la lista o, sin nada, lo que se está leyendo
    function targets() { const k = Object.keys(sel).map(Number); return k.length ? Mail.members(k) : ids }
    function after() {                                          // al archivar o eliminar, se pasa al siguiente
        const k = Object.keys(sel).map(Number); if (!k.length) return -1; const l = k.map(x => Mail.list.indexOf(x)).filter(i => i >= 0).sort((a, b) => a - b); if (!l.length) return -1
        for (let i = l[l.length - 1] + 1; i < Mail.list.count; ++i) return Mail.list.at(i).key; return l[0] > 0 ? Mail.list.at(l[0] - 1).key : -1
    }
    function away(f, keysOnly) { const t = keysOnly ? Mail.members(keysOnly) : targets(); if (!t.length) return; const next = keysOnly && !(sel[keysOnly[0]]) ? null : after(); f(t); if (next === null) return; if (next >= 0) { const s = {}; s[next] = true; sel = s; cur = anchorKey = next; open(next) } else pickNone() }
    readonly property var cur1: many === 1 || ids.length ? head : ({})
    readonly property bool has: many > 0 || ids.length > 0
    readonly property bool trashView: Mail.title(box) === qsTr("Papelera") || box === "papelera"
    readonly property bool local: box === "borradores" || box === "salida" || (box.indexOf("b:") === 0 && Mail.title(box) === qsTr("Borradores"))
    function toTrash(only) {
        const t = only ? Mail.members(only) : targets(); if (!t.length) return
        if (trashView) { ask.ask(t.length > 1 ? qsTr("¿Eliminar estos mensajes para siempre?") : qsTr("¿Eliminar este mensaje para siempre?"), qsTr("No se podrán recuperar."), [{ k: "si", t: qsTr("Eliminar"), danger: true }], () => away(x => Mail.erase(x), only)); return }
        away(x => Mail.trash(x), only)
    }
    function lead() { return ids.length ? (newestTop ? ids[0] : ids[ids.length - 1]) : many === 1 ? Mail.list.at(Mail.list.indexOf(cur)).id || 0 : 0 }     // a qué mensaje se responde

    // ---- Escribir -------------------------------------------------------------------------------------------
    property var composers: []
    function write(m) { if (!composer) composer = Qt.createComponent("MailCompose.qml"); const w = composer.createObject(null, {}); if (!w) return; w.front = Qt.binding(() => win.lastFront === w); w.activeChanged.connect(() => { if (w.active) win.lastFront = w }); writers++; composers = composers.concat([w]); w.set(m || {}); w.gone.connect(() => { writers--; composers = composers.filter(x => x !== w); if (lastFront === w) lastFront = null; w.destroy(400); if (writers === 0 && !win.visible) Qt.quit() }) }
    property var composer: null          // se carga con el primer mensaje que se escribe
    function answer(how, id) { const i = id || lead(); if (!i) return; const m = Mail.message(i); if (!m.ready) { hud.say(qsTr("Aún se está descargando el mensaje")); Mail.want(i); return } write(Mail.reply(i, how)) }
    function openRow(k) { const r = Mail.list.at(Mail.list.indexOf(k)); if (r.id === undefined) return; if (local && box !== "salida") answer("editar", r.id) }

    // Lo que se pide al abrir o desde fuera: mailto:…, «escribir», «mensaje:123» (un aviso)
    function handle(o) {
        if (o.indexOf("mailto:") === 0) { write(Mail.mailto(o)); return } if (o === "escribir") { write({}); return }
        if (o.indexOf("mensaje:") === 0) { const m = Mail.message(Number(o.slice(8))); if (m.id === undefined) return; if (box !== "entrada") { box = "entrada"; Mail.open("entrada") } let i = Mail.list.indexOf(m.thread); if (i < 0) i = Mail.list.indexOf(m.id); if (i >= 0) { pick(Mail.list.at(i).key, 0); Qt.callLater(showRow, i) } return }
        if (o.indexOf("buscar:") === 0) { everywhere = true; find.text = o.slice(7); return }
        if (o.indexOf("cuenta") === 0) accs.create(); else if (o !== "" && Mail.title(o) !== "") go(o)
    }
    function raiseUp() { win.visible = true; win.raise(); win.requestActivate(); Launcher.run("bc-ctl", ["focus", "bc-mail"]) }
    Component.onCompleted: {
        if (!Mail.claim(AppConfig.openArg)) { Qt.quit(); return }
        mine = true; box = Mail.box; Mail.start(); if (ui.unread) Mail.onlyUnread = true
        if (AppConfig.openArg !== "") handle(AppConfig.openArg); demo.start()
    }
    // Capturas: BC_DEMO=correo-leer | correo-escribir | correo-responder | correo-buscar
    Timer { id: demo; interval: 120; onTriggered: { const d = AppConfig.demo; if (d.indexOf("correo-") !== 0) return; const n = 0; if (d === "correo-escribir") win.write({ to: [], subject: "" }); else if (d === "correo-buscar") find.text = "factura"; else { const r = Mail.list.at(n); if (r.key !== undefined) win.pick(r.key, 0); if (d === "correo-responder") reply2.start() } } }
    Timer { id: reply2; interval: 500; onTriggered: win.answer("responder") }

    Keyed { id: accKeys; list: Mail.accounts; key: "id"; linger: Theme.tSlow }
    Keyed { id: cardKeys; list: win.ids.map(i => ({ id: "" + i })); key: "id"; scope: () => "" + win.shown }
    component T: Text { color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
    component TF: TextFade { align: Text.AlignLeft; font.family: Theme.fontFamily; font.pixelSize: 13 }      // cambia fundiéndose (cifras, negrita de lo elegido)

    // ---- Barra de herramientas -------------------------------------------------------------------------------
    component Group: Rectangle {
        id: g
        property var model: []
        property bool live: true
        signal act(string c, Item src)
        width: gr.width + 6; height: Theme.toolH; radius: height / 2; color: Theme.toolFill; border.width: 1; border.color: Theme.toolRim
        Row {
            id: gr
            x: 3; height: parent.height
            Repeater {
                model: g.model.length      // por número: al cambiar uno (la bandera, «deseado») se funde su icono, no se rehacen todos
                Item {
                    id: gi
                    required property int index
                    readonly property var modelData: g.model[index] || ({})
                    readonly property bool ok: g.live && !gi.modelData.off
                    width: gi.modelData.w || 38; height: parent.height; opacity: ok ? 1 : 0.35; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                    Rectangle { anchors.fill: parent; anchors.topMargin: 3; anchors.bottomMargin: 3; radius: height / 2; color: gm.pressed ? Theme.fillPressed : gm.containsMouse && gi.ok ? Theme.fillHover : Theme.off(Theme.fillHover); Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                    IconFade { anchors.centerIn: parent; name: gi.modelData.i || ""; size: 16; color: gi.modelData.c || Theme.textPrimary }
                    MouseArea { id: gm; anchors.fill: parent; hoverEnabled: true; enabled: gi.ok; onClicked: g.act(gi.modelData.k, gi) }
                    KeyFocus { name: gi.modelData.t || ""; onPress: if (gi.ok) g.act(gi.modelData.k, gi) }
                    Tip { text: gi.modelData.t || "" }
                }
            }
        }
    }
    readonly property bool tight: win.width - 2 * win.sh < 1080
    titlebarContent: [
        Item {
            id: bar
            x: win.sidebarWidth + listCol.width; width: parent.width - x; height: parent.height; enabled: !win.modal && !win.none; opacity: win.none ? 0 : win.modal ? 0.45 : 1; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
            // En una ventana estrecha, la búsqueda se queda en un botón redondo; al usarla, ocupa el sitio de los demás
            readonly property bool narrow: width - tools.width - 34 < 130
            readonly property bool seeking: find.activeFocus || find.text !== ""
            Row {
                id: tools
                x: 14; anchors.verticalCenter: parent.verticalCenter; spacing: 8; enabled: opacity === 1; opacity: bar.narrow && bar.seeking ? 0 : 1; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                Group { live: win.has && win.box !== "salida"; model: [{ k: "archive", i: "mail-archive-symbolic", t: qsTr("Archivar"), off: win.local }, { k: "trash", i: "user-trash-symbolic", t: qsTr("Eliminar") }].concat(win.tight ? [] : [{ k: "junk", i: "mail-spam-symbolic", t: win.junkView ? qsTr("Es correo deseado") : qsTr("No deseado"), off: win.local }]); onAct: (c) => win.act(c) }
                Group { live: win.lead() > 0 && win.many < 2; model: win.local ? [{ k: "edit", i: "document-edit-symbolic", t: qsTr("Seguir escribiendo") }] : [{ k: "reply", i: "mail-reply-symbolic", t: qsTr("Responder") }, { k: "replyAll", i: "mail-reply-all-symbolic", t: qsTr("Responder a todos") }, { k: "forward", i: "mail-forward-symbolic", t: qsTr("Reenviar") }]; onAct: (c) => win.act(c) }
                Group { live: win.has && !win.local; model: [{ k: "flag", i: win.cur1.flag >= 0 ? "flag-fill-symbolic" : "flag-symbolic", t: qsTr("Marcar"), c: win.cur1.flag >= 0 ? win.flags[win.cur1.flag].c : undefined }, { k: "move", i: "folder-symbolic", t: qsTr("Mover a…") }]
                        onAct: (c, src) => { if (c === "flag") menu.drop(src, win.flagItems(), (x) => win.act(x)); else menu.drop(src, win.moveItems(win.targets()), (x) => win.act(x)) } }
            }
            Rectangle {
                id: sf
                anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; height: Theme.toolH; radius: height / 2; color: Theme.toolFill
                width: !bar.narrow ? Math.min(240, bar.width - tools.width - 34) : bar.seeking ? bar.width - 26 : height; clip: true
                Behavior on width { enabled: bar.narrow && !win.resizing; NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
                FieldInset { radius: parent.radius; focused: find.activeFocus }
                Icon { x: 10; anchors.verticalCenter: parent.verticalCenter; name: Icons.search; size: 14; color: Theme.textSecondary }
                MouseArea { anchors.fill: parent; z: 1; visible: bar.narrow && !bar.seeking; onClicked: find.forceActiveFocus() }
                TextInput { id: find; cursorDelegate: TextCursor {} x: 31; width: parent.width - 58; anchors.verticalCenter: parent.verticalCenter; clip: true; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; selectionColor: Theme.textSelection; selectedTextColor: Theme.textPrimary; selectByMouse: true
                            onTextChanged: seek.restart()
                            Keys.onEscapePressed: { text = ""; keys.forceActiveFocus() }
                            Keys.onReturnPressed: { seek.stop(); win.seekNow(); win.step(1) } Keys.onDownPressed: { win.step(1); keys.forceActiveFocus() }
                            FieldHint { x: 2; when: sf.width > 80; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Buscar"); color: Theme.textSecondary } }
                Icon { anchors.right: parent.right; anchors.rightMargin: 9; anchors.verticalCenter: parent.verticalCenter; name: "window-close-symbolic"; size: 12; color: Theme.textSecondary; opacity: find.text !== "" ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                       MouseArea { anchors.fill: parent; anchors.margins: -7; enabled: find.text !== ""; onClicked: find.text = "" } }
                Timer { id: seek; interval: 180; onTriggered: win.seekNow() }
            }
        },
        Row {
            x: win.sidebarWidth + listCol.width - width - 12; anchors.verticalCenter: parent.verticalCenter; spacing: 6; enabled: !win.modal && !win.none; opacity: win.none ? 0 : win.modal ? 0.45 : 1; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
            ToolBtn { icon: "view-filter-symbolic"; on: Mail.onlyUnread; onClicked: win.act("unread"); Tip { text: qsTr("Solo los no leídos") } }
            ToolBtn { icon: "compose-symbolic"; onClicked: win.act("new"); Tip { text: qsTr("Mensaje nuevo") } }
        },
        Column {
            x: win.sidebarWidth + 18; anchors.verticalCenter: parent.verticalCenter; opacity: win.lit * listBox.opacity; width: listCol.width - 118
            TF { width: parent.width; elide: Text.ElideRight; text: Mail.query !== "" ? qsTr("Resultados") : Mail.title(Mail.box); font.pixelSize: 15; font.weight: Font.Bold; font.letterSpacing: Theme.track(15) }
            TF { width: parent.width; elide: Text.ElideRight; color: Theme.textSecondary; font.pixelSize: 11; text: Mail.query !== "" ? (Mail.searching ? qsTr("Buscando también en el servidor…") : qsTr("%n mensaje(s)", "", Mail.list.count)) : Mail.onlyUnread ? qsTr("Filtrado por: no leídos") : win.countText() }
        }
    ]
    function countText() { const n = Mail.list.count, u = unseenOf(Mail.box); return (Mail.threaded ? qsTr("%n conversación(es)", "", n) : qsTr("%n mensaje(s)", "", n)) + (u > 0 ? ", " + qsTr("%n sin leer", "", u) : "") }
    function unseenOf(k) { if (k === "entrada") return Mail.unread; for (const a of Mail.accounts) for (const b of a.boxes) if (b.key === k) return b.unseen; return 0 }
    property bool everywhere: false
    function seekNow() { const q = find.text.trim(); if (q === Mail.query) return; const was = Mail.query !== ""; Mail.search(q, everywhere); lv.positionViewAtBeginning(); if (!was || q === "") pickNone() }
    readonly property bool junkView: box === "noDeseado" || Mail.title(box) === qsTr("No deseado")
    readonly property var flags: [{ t: qsTr("Rojo"), c: Theme.red }, { t: qsTr("Naranja"), c: Theme.orange }, { t: qsTr("Amarillo"), c: "#F5C400" }, { t: qsTr("Verde"), c: Theme.green }, { t: qsTr("Azul"), c: Theme.blue }, { t: qsTr("Morado"), c: Theme.purple }, { t: qsTr("Gris"), c: "#8E8E93" }]
    function flagItems() { const f = cur1.flag; return flags.map((x, i) => ({ label: x.t, dot: "" + x.c, cmd: "flag-" + i, checked: f === i })).concat(f >= 0 ? [{ sep: true }, { label: qsTr("Quitar la marca"), cmd: "flag--1" }] : []) }
    function moveItems(t) { const l = Mail.targets(t); return l.length ? l.filter(b => b.pick !== false && b.use !== "drafts" && b.use !== "sent").map(b => ({ label: "    ".repeat(b.depth) + b.name, cmd: "move-" + b.id })) : [{ label: qsTr("Los mensajes son de cuentas distintas"), disabled: true }] }

    // ---- Barra lateral ---------------------------------------------------------------------------------------
    Item {
        id: side
        y: -win.titlebarHeight; width: win.sidebarWidth; height: parent.height + win.titlebarHeight
        SidebarGlass { anchors.fill: parent; active: win.awake }
        Flickable {
            id: sfk
            y: win.titlebarHeight; width: parent.width; height: parent.height - y - foot.height; contentHeight: tree.height + 12; clip: true; boundsBehavior: Flickable.StopAtBounds
            OverlayScroll { flick: sfk }
            Column {
                id: tree
                y: 2; width: parent.width
                Heading { t: qsTr("Favoritos"); k: "fav" }
                Fold { shut: win.shutOf("fav")
                    SideRow { k: "entrada"; t: Mail.accounts.length > 1 ? qsTr("Todos los buzones") : qsTr("Entrada"); i: "mail-inbox-symbolic"; n: Mail.unread; use: "inbox" }
                    SideRow { k: "vip"; t: qsTr("VIP"); i: "starred-symbolic"; n: Mail.totals.vip || 0 }
                    SideRow { k: "marcados"; t: qsTr("Marcados"); i: "flag-symbolic"; n: Mail.totals.marcados || 0; soft: true }
                    SideRow { k: "sinleer"; t: qsTr("No leídos"); i: "mail-unread-symbolic"; n: 0 }
                    SideRow { k: "hoy"; t: qsTr("Hoy"); i: "sidebar-calendar-symbolic"; n: 0 }
                    SideRow { k: "borradores"; t: qsTr("Borradores"); i: "mail-drafts-symbolic"; n: Mail.totals.borradores || 0; soft: true; use: "drafts" }
                    SideRow { k: "enviados"; t: qsTr("Enviados"); i: "mail-sent-symbolic"; n: 0; use: "sent" }
                    SideRow { shown: (Mail.totals.salida || 0) > 0 || win.box === "salida"; k: "salida"; t: qsTr("Bandeja de salida"); i: "document-send-symbolic"; n: Mail.totals.salida || 0 }
                }
                Repeater {
                    model: accKeys.model
                    Desplegable {
                        id: ac
                        required property string k
                        required property bool out
                        open: !out; arrive: !accKeys.quiet; spacing: 0
                        readonly property var kept: ({ a: { boxes: [] } })          // al quitarla, sigue diciendo lo mismo mientras se pliega
                        readonly property var a: { for (const x of Mail.accounts) if (x.id === k) return kept.a = x; return kept.a }
                        width: tree.width
                        property Keyed keyed: Keyed { id: bk; list: ac.a.boxes || []; key: "key" }
                        Heading { t: ac.a.name || ""; k: ac.k; warn: !!ac.a.error; onMenuAsked: (src, x, y) => menu.at(src, x, y, win.accountItems(ac.a), (c) => win.accountDo(ac.a, c)); onWarned: accs.show(ac.k) }
                        Fold { shut: win.shutOf(ac.k)
                            Repeater { model: bk.model
                                       SideRow { required property var model; k: model.k; readonly property var b: { for (const x of ac.a.boxes || []) if (x.key === k) return x; return ({}) }
                                                 bid: b.id || 0; t: b.name || ""; i: win.boxIcon(b.use); n: b.use === "trash" || b.use === "sent" ? 0 : b.use === "drafts" ? 0 : b.unseen || 0; depth: b.depth || 0; use: b.use || ""; account: ac.k; own: !b.use } }
                        }
                    }
                }
            }
        }
        // Lo que está haciendo: descargando, enviando, sin conexión
        Item {
            id: foot
            anchors.bottom: parent.bottom; width: parent.width; height: 40
            readonly property var out: Mail.outgoing
            readonly property bool sending: out.id !== undefined && !out.later
            readonly property string say: out.id !== undefined && out.state === "saliendo" && !out.later ? qsTr("Enviando…") : Mail.progress !== "" ? Mail.progress : Mail.busy ? qsTr("Buscando mensajes…") : win.trouble
            Row {
                x: 16; anchors.verticalCenter: parent.verticalCenter; spacing: 7; opacity: foot.say !== "" && !undoBar.on ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
                Spinner { anchors.verticalCenter: parent.verticalCenter; size: 13; running: parent.opacity > 0 && (Mail.busy || foot.sending); visible: Mail.busy || foot.sending }
                T { id: sayT; anchors.verticalCenter: parent.verticalCenter; property string last; width: side.width - 56; text: foot.say !== "" ? foot.say : last; onTextChanged: last = sayT.text; color: Theme.textSecondary; font.pixelSize: 11; elide: Text.ElideRight }
            }
        }
    }
    readonly property string trouble: { let n = 0, e = ""; for (const a of Mail.accounts) if (a.error) { n++; e = a.error } return !n ? "" : e === "clave" ? qsTr("Hay que volver a entrar en una cuenta") : e === "sin-conexion" || e === "red" ? qsTr("Sin conexión") : qsTr("Hay un problema con una cuenta") }
    function boxIcon(u) { return ({ inbox: "mail-inbox-symbolic", drafts: "mail-drafts-symbolic", sent: "mail-sent-symbolic", junk: "mail-spam-symbolic", trash: "user-trash-symbolic", archive: "mail-archive-symbolic", all: "mail-archive-symbolic" })[u] || "folder-symbolic" }
    property var shuts: ui.shut || ({})
    function shutOf(k) { return shuts[k] === true }
    function flip(k) { const s = Object.assign({}, shuts); s[k] = !s[k]; shuts = s; saveUi({ shut: s }) }
    function accountItems(a) { return [{ label: qsTr("Buzón nuevo…"), cmd: "box" }, { label: qsTr("Firma…"), cmd: "sign" }, { sep: true }, { label: qsTr("Información de la cuenta…"), cmd: "info" }, { label: qsTr("Buscar mensajes nuevos"), cmd: "check" }] }
    function accountDo(a, c) { if (c === "box") nameBox.ask(qsTr("Buzón nuevo en %1").arg(a.name), "", (t) => Mail.createBox(a.id, t)); else if (c === "sign") signs.show(a.id); else if (c === "info") accs.show(a.id); else Mail.check() }
    function boxItems(r) {
        const l = []; if (r.use === "trash") l.push({ label: qsTr("Vaciar la papelera…"), cmd: "empty-papelera" }); if (r.use === "junk") l.push({ label: qsTr("Vaciar el correo no deseado…"), cmd: "empty-noDeseado" })
        if (r.own) l.push({ label: qsTr("Cambiar el nombre…"), cmd: "rename" }, { label: qsTr("Eliminar el buzón…"), cmd: "remove" }); if (r.n > 0) l.unshift({ label: qsTr("Marcar todo como leído"), cmd: "seen" }); if (r.account) l.push({ label: qsTr("Buzón nuevo…"), cmd: "new" }); return l
    }
    function boxDo(r, c) {
        if (c.indexOf("empty-") === 0) emptyAsk(c.slice(6)); else if (c === "rename") nameBox.ask(qsTr("Nombre del buzón"), r.t, (t) => Mail.renameBox(r.bid, t)); else if (c === "new") nameBox.ask(qsTr("Buzón nuevo"), "", (t) => Mail.createBox(r.account, t))
        else if (c === "remove") ask.ask(qsTr("¿Eliminar el buzón «%1»?").arg(r.t), qsTr("Se eliminará también del servidor, con todos sus mensajes."), [{ k: "si", t: qsTr("Eliminar"), danger: true }], () => Mail.removeBox(r.bid)); else if (c === "seen") Mail.seenAll(r.k)
    }
    function emptyAsk(u) { ask.ask(u === "papelera" ? qsTr("¿Vaciar la papelera?") : qsTr("¿Vaciar el correo no deseado?"), qsTr("Los mensajes se eliminarán para siempre, también del servidor."), [{ k: "si", t: qsTr("Vaciar"), danger: true }], () => { pickNone(); Mail.emptyBox(u) }) }

    component Heading: Item {
        id: hd
        property string t
        property string k
        property bool warn: false
        signal menuAsked(Item src, real x, real y)
        signal warned()
        width: parent ? parent.width : 0; height: 30
        T { x: 18; anchors.bottom: parent.bottom; anchors.bottomMargin: 5; width: parent.width - 60; elide: Text.ElideRight; text: hd.t; color: Theme.textSecondary; font.pixelSize: 11; font.weight: Font.Bold }
        HoverHandler { id: hh }
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: (m) => { if (m.button === Qt.RightButton) hd.menuAsked(hd, m.x, m.y); else win.flip(hd.k) } }
        Icon { anchors.right: parent.right; anchors.rightMargin: 16; anchors.bottom: parent.bottom; anchors.bottomMargin: 6; name: "pan-end-symbolic"; size: 11; color: Theme.textSecondary; rotation: win.shutOf(hd.k) ? 0 : 90; opacity: hd.warn ? 0 : hh.hovered || win.shutOf(hd.k) ? 1 : 0
               Behavior on rotation { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } } Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
        Icon { visible: hd.warn; anchors.right: parent.right; anchors.rightMargin: 14; anchors.bottom: parent.bottom; anchors.bottomMargin: 4; name: "dialog-warning-symbolic"; size: 14; color: Theme.orange; MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: hd.warned() } }
    }
    component Fold: Item {
        id: fo
        property bool shut: false
        default property alias content: fc.data
        width: parent ? parent.width : 0; height: shut ? 0 : fc.height; opacity: shut ? 0 : 1; clip: fa.running; visible: height > 0
        Behavior on height { enabled: win.mine; NumberAnimation { id: fa; duration: Theme.tSlow; easing: Theme.springSmooth } } Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
        Column { id: fc; width: parent.width }
    }
    component SideRow: Item {
        id: sr
        property string k
        property string t
        property string i
        property int n: 0
        property int depth: 0
        property bool soft: false                // el número no es de «sin leer»
        property bool shown: true
        property bool own: false
        property double bid: 0
        property string use
        property string account
        readonly property bool on: win.box === k
        readonly property bool aimed: win.lift.over === k
        width: parent ? parent.width : 0; height: shown ? 30 : 0; visible: height > 0; opacity: shown ? 1 : 0; clip: height < 30
        Behavior on height { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } } Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
        Rectangle { x: 10; y: 1; width: parent.width - 20; height: 28; radius: 9; color: sr.aimed ? Theme.accent : sr.on ? Theme.fillPressed : srm.pressed ? Theme.fillHover : Theme.off(Theme.fillHover); Behavior on color { ColorAnimation { duration: Theme.cFast } } }
        Icon { x: 19 + sr.depth * 14; anchors.verticalCenter: parent.verticalCenter; name: sr.i; size: 16; filled: false; color: sr.aimed ? "white" : Theme.accentText; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
        TF { x: 43 + sr.depth * 14; anchors.verticalCenter: parent.verticalCenter; width: parent.width - x - (sr.n > 0 ? num.width + 24 : 18); elide: Text.ElideRight; text: sr.t; color: sr.aimed ? "white" : Theme.textPrimary; Behavior on color { ColorAnimation { duration: Theme.cPress } } font.weight: sr.on ? Font.DemiBold : Font.Normal }
        TF { id: num; align: Text.AlignRight; anchors.right: parent.right; anchors.rightMargin: 19; anchors.verticalCenter: parent.verticalCenter; text: sr.n > 0 ? sr.n : ""; font.pixelSize: 12; color: sr.aimed ? "white" : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } Component.onCompleted: Theme.tabular(this) }
        MouseArea { id: srm; anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: (m) => { if (m.button === Qt.RightButton) { const l = win.boxItems(sr); if (l.length) menu.at(sr, m.x, m.y, l, (c) => win.boxDo(sr, c)) } else win.go(sr.k) } }
        KeyFocus { name: sr.t; onPress: win.go(sr.k) }
        Component.onCompleted: win.sideRows.push(sr)
        Component.onDestruction: { const i = win.sideRows.indexOf(sr); if (i >= 0) win.sideRows.splice(i, 1) }
    }
    property var sideRows: []

    // ---- Lista -----------------------------------------------------------------------------------------------
    Item {
        id: listCol
        x: win.sidebarWidth; width: Math.round(Math.max(290, Math.min(380, (win.width - 2 * win.sh) * 0.28))); height: parent.height; opacity: win.lit; visible: win.lit > 0; enabled: !win.none
        Line { vertical: true; anchors.right: parent.right; y: -win.titlebarHeight; height: parent.height + win.titlebarHeight }
        Item {
            id: scope
            width: parent.width; height: Mail.query !== "" ? 38 : 0; opacity: Mail.query !== "" ? 1 : 0; visible: height > 0; clip: true
            Behavior on height { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } } Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
            Segmented { x: 12; y: 3; minSeg: 60; current: win.everywhere ? "todo" : "aqui"; options: [{ k: "aqui", t: Mail.title(Mail.box).length > 16 ? qsTr("Este buzón") : Mail.title(Mail.box) }, { k: "todo", t: qsTr("Todos los buzones") }]; onPicked: (k) => { win.everywhere = k === "todo"; win.pickNone(); Mail.search(Mail.query, win.everywhere) } }
        }
        Item {
            id: listBox
            y: scope.height; width: parent.width; height: parent.height - y
            ListView {
                id: lv
                property bool quiet: true
                anchors.fill: parent; topMargin: 4; bottomMargin: 10; clip: true; boundsBehavior: Flickable.StopAtBounds; cacheBuffer: 500; reuseItems: true; model: Mail.list; currentIndex: -1
                Component.onCompleted: quietOff.start()
                Timer { id: quietOff; interval: 900; onTriggered: lv.quiet = false }
                add: Transition { enabled: !lv.quiet; NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.tSlow; easing.type: Easing.OutQuad } }
                remove: Transition { enabled: !lv.quiet; NumberAnimation { property: "opacity"; to: 0; duration: Theme.tPress } }
                move: Transition { enabled: !lv.quiet; NumberAnimation { properties: "x,y"; duration: Theme.tSlow; easing: Theme.springSmooth } NumberAnimation { property: "opacity"; to: 1; duration: Theme.tFast } }
                displaced: Transition { enabled: !lv.quiet; NumberAnimation { properties: "x,y"; duration: Theme.tSlow; easing: Theme.springSmooth } NumberAnimation { property: "opacity"; to: 1; duration: Theme.tFast } }
                onAtYEndChanged: if (atYEnd && count > 30) Mail.more()
                delegate: MailRow {
                    id: row
                    required property double key
                    required property int index
                    on: win.sel[key] === true; lit: on && win.awake && !win.modal; faces: win.faces; can: !win.local; showBox: Mail.query !== "" && win.everywhere || ["vip", "marcados", "hoy", "sinleer"].indexOf(Mail.box) >= 0 && Mail.accounts.length > 1
                    onClicked: (m) => { if (m.button === Qt.RightButton) { if (!on) win.pick(key, 0); win.rowMenu(row, m.x, m.y, r) } else win.pick(key, m.modifiers) }
                    onDoubled: win.openRow(key)
                    onRead: Mail.setSeen(Mail.members([key]), !!r.unread); onTrashed: win.toTrash([key]); onArchived: win.away(x => Mail.archive(x), [key])
                    onLifted: (x, y) => { if (!on) win.pick(key, 0); win.lift.start(row, x, y) } onDragged: (x, y) => win.lift.move(row, x, y); onDropped: win.lift.drop()
                }
            }
            OverlayScroll { flick: lv }
            EdgeFade { flick: lv }
            EmptyState {
                shown: Mail.list.count === 0 && listSw.target.opacity === 1 && !win.none; anchors.centerIn: parent; anchors.verticalCenterOffset: -20; k: 0.8
                icon: Mail.query !== "" ? Icons.search : win.trashView ? "user-trash-symbolic" : Mail.box === "marcados" ? "flag-symbolic" : Mail.box === "vip" ? "starred-symbolic" : "mail-inbox-symbolic"
                title: Mail.query !== "" ? (Mail.searching ? qsTr("Buscando…") : qsTr("Sin resultados")) : Mail.busy && Mail.box === "entrada" ? qsTr("Descargando tu correo…") : Mail.onlyUnread || Mail.box === "sinleer" ? qsTr("Todo leído") : Mail.box === "vip" ? qsTr("Nadie en VIP") : qsTr("Ningún mensaje")
                note: Mail.box === "vip" && Mail.query === "" ? qsTr("Pulsa el nombre de alguien en un mensaje y añádelo: sus mensajes saldrán aquí.") : ""
            }
        }
    }
    // La respuesta es de la ventana, no de la fila: si llega correo con el menú abierto, la fila puede haberse ido
    function rowMenu(src, x, y, r) { menu.at(src, x, y, rowItems(r), (c) => act(c)) }
    function rowItems(r) {
        const l = [], n = many
        if (box === "salida") return [{ label: qsTr("Reintentar"), cmd: "retry" }, { label: qsTr("Eliminar"), cmd: "trash" }]
        if (local) return [{ label: qsTr("Seguir escribiendo"), cmd: "edit" }, { label: qsTr("Eliminar"), key: "Supr", cmd: "trash" }]
        if (n < 2) l.push({ label: qsTr("Responder"), key: "Ctrl+R", cmd: "reply" }, { label: qsTr("Responder a todos"), key: "Ctrl+Mayús+R", cmd: "replyAll" }, { label: qsTr("Reenviar"), key: "Ctrl+Mayús+F", cmd: "forward" }, { sep: true })
        l.push({ label: r.unread ? qsTr("Marcar como leído") : qsTr("Marcar como no leído"), key: "Ctrl+Mayús+U", cmd: "seen" }, { label: qsTr("Marcar"), items: flagItems() }, { sep: true }, { label: qsTr("Mover a"), items: moveItems(targets()) }, { label: qsTr("Archivar"), key: "Ctrl+E", cmd: "archive" }, { label: junkView ? qsTr("Es correo deseado") : qsTr("Pasar a no deseado"), key: "Ctrl+Mayús+J", cmd: "junk" }, { label: trashView ? qsTr("Eliminar para siempre…") : qsTr("Eliminar"), key: "Supr", cmd: "trash" })
        return l
    }

    // Arrastrar mensajes a un buzón
    readonly property alias lift: liftBox
    Item {
        id: liftBox
        property bool on: false
        property string over: ""
        z: 900; width: 210; height: 44; visible: opacity > 0; opacity: on ? 1 : 0; scale: on ? 1 : 0.8; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } Behavior on scale { NumberAnimation { duration: Theme.tBase; easing: Theme.springSnappy } }
        property string label: ""
        function start(src, x, y) { label = win.many > 1 ? qsTr("%n mensaje(s)", "", win.many) : src.r.subject || src.r.who; on = true; move(src, x, y) }
        function move(src, px, py) {
            const p = src.mapToItem(liftBox.parent, px, py); liftBox.x = p.x + 8; liftBox.y = p.y + 6; let hit = ""
            for (const s of win.sideRows) { if (!s.visible) continue; const q = s.mapFromItem(liftBox.parent, p.x, p.y); if (q.x >= 0 && q.y >= 0 && q.x < s.width && q.y < s.height && ((s.bid > 0 && s.use !== "drafts" && s.use !== "sent") || s.k === "marcados")) hit = s.k } over = hit
        }
        function drop() { const k = over; on = false; over = ""; if (k === "") return; if (k === "marcados") { win.act("flag-1"); return } const t = win.targets(), b = Number(k.slice(2)); win.away(x => Mail.move(x, b)) }
        Rectangle { anchors.fill: parent; radius: 11; color: Theme.tone("#3A3A3E", "white"); border.width: 1; border.color: Theme.hairline; opacity: 0.96
                    Icon { x: 12; anchors.verticalCenter: parent.verticalCenter; name: "mail-unread-symbolic"; size: 17; color: Theme.accentText }
                    T { x: 38; width: parent.width - 50; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: liftBox.label; font.weight: Font.Medium } }
    }

    // ---- Lectura ---------------------------------------------------------------------------------------------
    Flickable {
        id: reader
        x: listCol.x + listCol.width; width: parent.width - x; height: parent.height; opacity: win.lit; visible: win.lit > 0; enabled: !win.none; contentHeight: Math.max(height, thread.height + 30); clip: true; boundsBehavior: Flickable.StopAtBounds
        OverlayScroll { flick: reader }
        MouseArea { width: reader.width; height: reader.contentHeight; onClicked: keys.forceActiveFocus() }
        Item {
            id: thread
            x: win.ids.length > 1 ? 14 : 22; y: 12; width: reader.width - 2 * x; height: threadCol.height
            Column {
                id: threadCol
                width: parent.width; spacing: 10
                T { visible: win.ids.length > 1; x: 4; width: parent.width - 8; wrapMode: Text.Wrap; text: win.head.subject || qsTr("(sin asunto)"); font.family: Theme.displayFor(20); font.pixelSize: 20; font.letterSpacing: Theme.track(20); font.weight: Font.Bold; bottomPadding: win.ids.length > 1 ? 4 : 2 }
                Repeater {
                    id: cards
                    model: cardKeys.model
                    MailCard {
                        required property string k
                        required property int index
                        mid: Number(k); alone: win.ids.length === 1; wide: win.folded[k] !== true; flick: reader; images: win.images; zoom: win.zoom
                        onShownChanged: if (shown && index === 0) win.settled = true
                        Component.onCompleted: if (shown && index === 0) win.settled = true
                        onAct: (c) => win.cardAct(mid, m, c); onPerson: (src, n, mail) => win.personMenu(src, n, mail); onLink: (u) => win.follow(u); onToggled: { const f = Object.assign({}, win.folded); if (f[k]) delete f[k]; else f[k] = true; win.folded = f }
                        onContext: (x, y, u) => win.webMenu(web, x, y, u, m); onFilePressed: (src, f, b) => win.fileMenu(src, m, f, b)
                    }
                }
            }
        }
        EmptyState { shown: win.ids.length === 0 && win.many < 2 && thread.opacity === 1 && !win.none && !cardSw.running; parent: reader; anchors.centerIn: parent; anchors.verticalCenterOffset: -20; icon: "mail-unread-symbolic"; title: qsTr("Ningún mensaje seleccionado") }
        // Varias elegidas: un montoncito, como en macOS
        Item {
            parent: reader; anchors.centerIn: parent; anchors.verticalCenterOffset: -20; width: 300; height: 230; visible: opacity > 0; opacity: win.many > 1 ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
            Repeater { model: Math.min(3, win.many)
                       Rectangle { required property int index; anchors.horizontalCenter: parent.horizontalCenter; y: 24 - index * 9; z: -index; width: 190 - index * 16; height: 118; radius: 14; color: Theme.tone("#2E2E31", "white"); border.width: 1; border.color: Theme.hairline
                                   Column { visible: parent.index === 0; x: 18; y: 20; spacing: 9; Repeater { model: [90, 150, 150, 110]; Rectangle { required property int modelData; required property int index; width: modelData; height: index ? 7 : 9; radius: 4; color: index ? Theme.toolFill : Theme.fillPressed } } } } }
            T { anchors.horizontalCenter: parent.horizontalCenter; y: 166; text: Mail.threaded ? qsTr("%n conversación(es) seleccionada(s)", "", win.many) : qsTr("%n mensaje(s) seleccionado(s)", "", win.many); font.pixelSize: 17; font.weight: Font.Bold }
        }
    }

    // ---- Sin cuentas ------------------------------------------------------------------------------------------
    Column {
        opacity: win.mine ? 1 - win.lit : 0; visible: opacity > 0; enabled: win.none; anchors.horizontalCenter: parent.horizontalCenter; anchors.horizontalCenterOffset: win.sidebarWidth / 2; y: Math.max(20, (parent.height - height) / 2 - 30); width: 380; spacing: 18
        Image { anchors.horizontalCenter: parent.horizontalCenter; width: 92; height: 92; sourceSize: Qt.size(92, 92); source: "qrc:/BCShell/apps/bc-mail.svg"; smooth: true }
        Column { width: parent.width; spacing: 6
                 T { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: qsTr("Tu correo, en un solo sitio"); font.family: Theme.displayFor(24); font.pixelSize: 24; font.letterSpacing: Theme.track(24); font.weight: Font.Bold }
                 T { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; color: Theme.textSecondary; text: qsTr("iCloud, Gmail, Yahoo, tu trabajo o tu propio dominio. Los mensajes se guardan en este equipo y se leen también sin conexión.") } }
        PushBtn { anchors.horizontalCenter: parent.horizontalCenter; primary: true; width: 200; text: qsTr("Añadir una cuenta…"); onClicked: accs.create() }
    }

    // ---- Acciones --------------------------------------------------------------------------------------------
    function cardAct(id, m, c) {
        if (c === "reply") answer("responder", id); else if (c === "replyAll") answer("todos", id); else if (c === "forward") answer("reenviar", id); else if (c === "trash") { if (ids.length < 2) toTrash(); else Mail.trash([id]) }
        else if (c === "images") { win.images = true; saveUi({ images: true }) } else if (c === "notJunk") away(x => Mail.junk(x, false)); else if (c === "retry") Mail.retry(id); else if (c === "saveAll") saveFiles(m)
        else if (c === "unsubscribe") ask.ask(qsTr("¿Darse de baja de esta lista?"), qsTr("Se pedirá a «%1» que no te escriba más.").arg(m.who), [{ k: "si", t: qsTr("Darse de baja") }], () => Mail.unsubscribe(id))
    }
    // Enlaces: solo web y correo, y si el texto dice una web y lleva a otra, se avisa
    function follow(u) { if (u.indexOf("mailto:") === 0) { write(Mail.mailto(u)); return } if (/^https?:/i.test(u)) Quick.open(u); else ask.ask(qsTr("Este enlace no se abre desde Correo"), u.slice(0, 200), [{ k: "si", t: qsTr("Aceptar") }], null) }
    function personMenu(src, name, mail) {
        if (!mail) return; const vip = Mail.isVip(mail), known = Contacts.who(mail)
        menu.drop(src, [{ label: mail, disabled: true }, { sep: true }, { label: qsTr("Mensaje nuevo para %1").arg(name && name !== mail ? name : mail), cmd: "write" }, { label: qsTr("Copiar la dirección"), cmd: "copy" }, { label: qsTr("Buscar sus mensajes"), cmd: "find" }, { sep: true }, { label: vip ? qsTr("Quitar de VIP") : qsTr("Añadir a VIP"), cmd: "vip" }, { label: known.id ? qsTr("Ver en Contactos") : qsTr("Añadir a Contactos"), cmd: "contact" }], (c) => {
            if (c === "write") write({ to: [{ n: name === mail ? "" : name, m: mail }] }); else if (c === "copy") { Mail.copy(mail); hud.say(qsTr("Dirección copiada")) } else if (c === "find") { everywhere = true; find.text = "de:" + mail } else if (c === "vip") Mail.setVip(mail, !vip); else if (c === "contact") Launcher.launch("contactos", known.id ? known.id : "nuevo:" + JSON.stringify({ name: name === mail ? "" : name, email: mail })) })
    }
    function webMenu(web, x, y, u, m) {
        const p = keys.mapFromItem(null, x, y), l = u !== "" ? [{ label: qsTr("Abrir el enlace"), cmd: "open" }, { label: qsTr("Copiar el enlace"), cmd: "url" }, { sep: true }] : []
        l.push({ label: qsTr("Copiar"), key: "Ctrl+C", cmd: "copy", disabled: !web.selected }, { label: qsTr("Seleccionar todo"), key: "Ctrl+A", cmd: "all" }, { sep: true }, { label: qsTr("Responder"), cmd: "reply" }, { label: qsTr("Reenviar"), cmd: "forward" }, { sep: true }, { label: qsTr("Ver el mensaje original"), cmd: "source" })
        menu.at(keys, p.x, p.y, l, (c) => { if (c === "open") follow(u); else if (c === "url") Mail.copy(u); else if (c === "copy") web.copy(); else if (c === "all") web.selectAll(); else if (c === "source") { pendingFile = { id: m.id, s: "", go: "source" }; Mail.source(m.id) } else cardAct(m.id, m, c) })
    }
    property var pendingFile: null
    property var saving: []
    property int saved: 0
    function fileMenu(src, m, f, b) {
        if (b === Qt.RightButton) menu.drop(src, [{ label: qsTr("Abrir"), cmd: "open" }, { label: qsTr("Guardar en Descargas"), cmd: "save" }], (c) => fetch(m, f, c)); else fetch(m, f, "open")
    }
    function fetch(m, f, go) { const p = Mail.file(m.id, f.s, f.name); if (p !== "") { useFile(p, go); return } pendingFile = { id: m.id, s: f.s, go: go } }
    function useFile(p, go) { if (go === "open") Quick.open(p); else if (go === "source") Launcher.run("bc-shell", ["--app", "preview", "--open", p]); else if (Mail.saveFile(p, "")) hud.say(qsTr("Guardado en Descargas")) }
    function saveFiles(m) { saving = m.files.map(f => f.s); saved = 0; for (const f of m.files) { const p = Mail.file(m.id, f.s, f.name); if (p !== "") savedOne(f.s, p) } }
    function savedOne(s, p) { if (p !== "" && Mail.saveFile(p, "")) ++saved; saving = saving.filter(x => x !== s); if (!saving.length) hud.say(saved ? qsTr("%n archivo(s) en Descargas", "", saved) : qsTr("No se ha podido guardar")) }
    function arrived(id, s, path, ok) {
        if (saving.indexOf(s) >= 0) { savedOne(s, ok ? path : ""); return } const f = pendingFile; if (!f || f.id !== id || f.s !== s) return; pendingFile = null
        if (ok) useFile(path, f.go); else hud.say(qsTr("No se ha podido descargar"))
    }

    // ---- Avisos y hojas -------------------------------------------------------------------------------------
    // «Mensaje enviado · Deshacer»: durante diez segundos aún no ha salido
    Rectangle {
        id: undoBar
        readonly property bool on: Mail.outgoing.state === "espera" && !Mail.outgoing.later
        x: 12; anchors.bottom: parent.bottom; anchors.bottomMargin: 10; z: 700; width: win.sidebarWidth - 24; height: 36; radius: 18; color: Theme.tone("#3A3A3E", "white"); border.width: 1; border.color: Theme.hairline
        opacity: on ? 1 : 0; visible: opacity > 0; transform: Translate { y: undoBar.on ? 0 : 16; Behavior on y { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } } } Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
        T { x: 14; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Enviando…"); font.weight: Font.Medium; font.pixelSize: 12 }
        T { anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Deshacer"); color: Theme.accentText; font.weight: Font.DemiBold; font.pixelSize: 12; opacity: ubM.pressed ? 0.6 : 1; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
            MouseArea { id: ubM; anchors.fill: parent; anchors.margins: -9; onClicked: win.act("undoSend") } }
    }
    Rectangle { id: hud; property bool up: false; function say(t) { hudT.text = t; up = true; hudO.restart() } Timer { id: hudO; interval: 1900; onTriggered: hud.up = false }
                anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 26; z: 800; width: Math.ceil(hudT.implicitWidth) + 36; height: 38; radius: 19; color: Theme.tone("#3A3A3E", "#2C2C2E"); opacity: up ? 1 : 0; visible: opacity > 0; scale: 0.92 + 0.08 * opacity; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
                T { id: hudT; anchors.centerIn: parent; color: "white"; font.weight: Font.Medium } }
    PopMenu { id: menu; edge: win.sh }
    AskSheet { id: ask; anchors.fill: parent; topInset: win.titlebarHeight }
    AccountLater { id: accs; anchors.fill: parent; topInset: win.titlebarHeight; mail: true }
    NameSheet { id: nameBox; anchors.fill: parent; topInset: win.titlebarHeight }
    SheetCard {
        id: signs
        property string aid
        function show(id) { aid = id; for (const a of Mail.accounts) if (a.id === id) { sgN.text = a.sender || ""; sgT.text = a.signature || "" } open = true; sgF.restart() }
        anchors.fill: parent; topInset: win.titlebarHeight; sheetWidth: 440
        Timer { id: sgF; interval: 60; onTriggered: sgT.input.forceActiveFocus() }
        Column { width: signs.inner; spacing: 12
                 T { text: qsTr("Nombre y firma"); font.weight: Font.Bold; font.pixelSize: 15 }
                 FormField { id: sgN; width: parent.width; labelW: 70; label: qsTr("Nombre:"); hint: qsTr("Como lo verá quien reciba tus mensajes") }
                 FormField { id: sgT; width: parent.width; labelW: 70; label: qsTr("Firma:"); area: true; hint: qsTr("Se pone al final de los mensajes nuevos") }
                 Row { anchors.right: parent.right; spacing: 8; PushBtn { text: qsTr("Cancelar"); onClicked: signs.open = false } PushBtn { primary: true; text: qsTr("Guardar"); onClicked: { signs.open = false; Mail.saveAccount(signs.aid, { sender: sgN.text.trim(), signature: sgT.text }) } } } }
    }

    // ---- Teclado y menús ------------------------------------------------------------------------------------
    Item {
        id: keys
        focus: true; anchors.fill: parent; z: -1
        Keys.onPressed: (e) => {
            if (win.modal) return; const sh = e.modifiers & Qt.ShiftModifier
            if (e.modifiers & (Qt.ControlModifier | Qt.MetaModifier | Qt.AltModifier)) return
            if (e.key === Qt.Key_Down) win.step(1, sh); else if (e.key === Qt.Key_Up) win.step(-1, sh); else if (e.key === Qt.Key_Delete || e.key === Qt.Key_Backspace) win.act("trash")
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) win.openRow(win.cur); else if (e.key === Qt.Key_Escape) { if (find.text !== "") find.text = ""; else win.pickNone() }
            else if (e.key === Qt.Key_Space) { const page = reader.height * 0.88, end = reader.contentHeight - reader.height; if (sh) glide.go(Math.max(0, reader.contentY - page)); else if (reader.contentY >= end - 2) win.step(1); else glide.go(Math.min(end, reader.contentY + page)) }
            else if (e.key === Qt.Key_Home) { lv.positionViewAtBeginning() } else if (e.key === Qt.Key_End) lv.positionViewAtEnd(); else return
            e.accepted = true
        }
        NumberAnimation { id: glide; target: reader; property: "contentY"; duration: Theme.tSlow; easing: Theme.springSmooth; function go(y) { to = y; restart() } }
    }
    function act(a) {
        if (a === "close") return; if (lastFront && lastFront.act && lastFront.act(a)) return; if (modal && a !== "prefs") return
        if (a === "new") { if (none) accs.create(); else write({}) } else if (a === "reply") answer("responder"); else if (a === "replyAll") answer("todos"); else if (a === "forward") answer("reenviar"); else if (a === "edit") answer("editar")
        else if (a === "trash") toTrash(); else if (a === "archive") { if (!local) away(x => Mail.archive(x)) } else if (a === "junk") away(x => Mail.junk(x, !junkView)); else if (a === "retry") { for (const i of targets()) Mail.retry(i) }
        else if (a === "seen") { const t = targets(); Mail.setSeen(t, t.some(i => Mail.message(i).unread)); seenT.stop() } else if (a === "flag") { Mail.flag(targets(), cur1.flag >= 0 ? -1 : 1) } else if (a.indexOf("flag-") === 0) Mail.flag(targets(), Number(a.slice(5)))
        else if (a.indexOf("move-") === 0) { const b = Number(a.slice(5)); away(x => Mail.move(x, b)) } else if (a === "undo") { if (Mail.outgoing.state === "espera" && !Mail.outgoing.later) act("undoSend"); else if (Mail.undoable !== "") { const u = Mail.undoable; Mail.undo(); hud.say(qsTr("Deshecho: %1").arg(u)) } }
        else if (a === "undoSend") { const m = Mail.undoSend(); if (m.to !== undefined) write(m) } else if (a === "search") find.forceActiveFocus(); else if (a === "check") Mail.check(); else if (a === "unread") Mail.onlyUnread = !Mail.onlyUnread
        else if (a === "threads") { pickNone(); Mail.threaded = !Mail.threaded } else if (a === "faces") saveUi({ faces: !faces }) ; else if (a === "newest") { saveUi({ newestTop: !newestTop }); refresh(false) } else if (a === "images") { win.images = !win.images; saveUi({ images: win.images }) }
        else if (a === "bigger") saveUi({ zoom: Math.min(2, zoom + 0.1) }); else if (a === "smaller") saveUi({ zoom: Math.max(0.7, zoom - 0.1) }); else if (a === "actual") saveUi({ zoom: 1 }); else if (a === "selectAll") { const s = {}; for (let i = 0; i < Mail.list.count; ++i) s[Mail.list.at(i).key] = true; sel = s; open(-1) }
        else if (a === "empty") emptyAsk("papelera"); else if (a === "prefs" || a === "account") { if (none || a === "account") accs.create(); else signs.show(Mail.accounts[0].id) } else if (a === "newBox") { const x = Mail.accounts[0]; if (x) accountDo(x, "box") } else if (a.indexOf("view-") === 0) go(a.slice(5))
    }
    Shortcut { sequence: "Ctrl+N"; onActivated: win.act("new") }
    Shortcut { sequence: "Ctrl+R"; onActivated: win.act("reply") }
    Shortcut { sequence: "Ctrl+Shift+R"; onActivated: win.act("replyAll") }
    Shortcut { sequence: "Ctrl+Shift+F"; onActivated: win.act("forward") }
    Shortcut { sequence: "Ctrl+Shift+N"; onActivated: win.act("check") }
    Shortcut { sequence: "Ctrl+Shift+U"; onActivated: win.act("seen") }
    Shortcut { sequence: "Ctrl+Shift+L"; onActivated: win.act("flag") }
    Shortcut { sequence: "Ctrl+Shift+J"; onActivated: win.act("junk") }
    Shortcut { sequence: "Ctrl+E"; onActivated: win.act("archive") }
    Shortcut { sequence: "Ctrl+Z"; enabled: !find.activeFocus; onActivated: win.act("undo") }
    Shortcut { sequence: "Ctrl+F"; onActivated: win.act("search") }
    Shortcut { sequence: "Ctrl+L"; onActivated: win.act("unread") }
    Shortcut { sequence: "Ctrl+A"; enabled: !find.activeFocus; onActivated: win.act("selectAll") }
    Shortcut { sequence: "Ctrl++"; onActivated: win.act("bigger") }
    Shortcut { sequence: "Ctrl+="; onActivated: win.act("bigger") }
    Shortcut { sequence: "Ctrl+-"; onActivated: win.act("smaller") }
    Shortcut { sequence: "Ctrl+0"; onActivated: win.act("actual") }
    Shortcut { sequence: "Ctrl+C"; enabled: !find.activeFocus; onActivated: { for (let i = 0; i < cards.count; ++i) { const c = cards.itemAt(i); if (c && c.web.selected) { c.web.copy(); return } } } }
    Repeater { model: ["entrada", "vip", "marcados", "sinleer", "hoy", "borradores", "enviados"]; Item { required property string modelData; required property int index; Shortcut { sequence: "Ctrl+" + (index + 1); onActivated: win.go(modelData) } } }
    Connections { target: AppActions; function onActionInvoked(a) { win.act(a) } }
}
