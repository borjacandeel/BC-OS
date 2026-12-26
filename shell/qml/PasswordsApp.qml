import QtQuick
import BCShell

// Contraseñas de macOS 27: cerrada hasta que se pone la huella o la contraseña del usuario. Mosaico (Todas, Códigos, Wi-Fi, Seguridad y
// Eliminadas), lista y ficha con usuario, contraseña (se ve al pasar por encima), código de verificación con su aro, web y notas.
// Todo se guarda cifrado en el llavero de la sesión: Passwords (src/passwords.h). Capturas: BC_CLAVES_DEMO=<json>.
AppWindow {
    id: win
    sidebarWidth: 226
    width: 1010
    height: 640
    minimumWidth: 780 + 2 * sh
    minimumHeight: 440 + 2 * sh
    titlebarHeight: 52
    edgeFade: false
    title: qsTr("Contraseñas")

    readonly property bool free: Passwords.state === "abierta"
    readonly property bool modal: adder.open || coder.open || brought.open || qrBox.open
    covered: big.open
    cover: BigText { id: big; anchors.fill: parent }
    property var ui: { try { return JSON.parse(Quick.readData("contrasenas-vista") || "{}") } catch (e) { return ({}) } }
    function saveUi(c) { ui = Object.assign({}, ui, c); Quick.writeData("contrasenas-vista", JSON.stringify(ui)) }
    readonly property string sort: ui.sort || "titulo"
    Binding { target: Passwords; property: "minutes"; value: win.ui.minutes === undefined ? 5 : win.ui.minutes }

    // ---- Qué se ve -------------------------------------------------------------------------------------------
    property string view: "todas"
    property string drawn: "todas"             // la que está dibujada (cambia a mitad del fundido)
    property string query: ""
    property string sel: ""                    // elegida en la lista
    property string shown: ""                  // la de la ficha
    property bool editing: false
    readonly property var smart: [ { k: "todas", t: qsTr("Todas"), i: "dialog-password-symbolic", c: Theme.blue }, { k: "codigos", t: qsTr("Códigos"), i: "verification-code-symbolic", c: "#F5B400" },
                                   { k: "wifi", t: qsTr("Wi-Fi"), i: "network-wireless-signal-excellent-symbolic", c: "#32ADE6" }, { k: "seguridad", t: qsTr("Seguridad"), i: counts.seguridad ? "security-warning-symbolic" : "security-ok-symbolic", c: counts.seguridad ? Theme.red : Theme.green },
                                   { k: "eliminadas", t: qsTr("Eliminadas"), i: "user-trash-symbolic", c: Theme.orange } ]
    readonly property var counts: { const l = Passwords.items, live = l.filter(r => !r.deleted); return { todas: live.length, codigos: live.filter(r => r.hasCode).length, wifi: Passwords.wifi.length, seguridad: live.filter(r => r.issues.length).length, eliminadas: l.length - live.length } }
    readonly property bool wifi: drawn === "wifi"
    readonly property var rows: {
        const q = query.trim().toLowerCase(), collate = (a, b) => a.title.localeCompare(b.title)
        const l = drawn === "wifi" ? Passwords.wifi.slice() : Passwords.items.filter(r => drawn === "eliminadas" ? r.deleted : !r.deleted && (drawn === "codigos" ? r.hasCode : drawn === "seguridad" ? r.issues.length : true))
        const hit = q === "" ? l : l.filter(r => (r.title + " " + (r.host || "") + " " + (r.user || "")).toLowerCase().indexOf(q) >= 0)
        if (drawn === "wifi") return hit.sort((a, b) => b.used - a.used || collate(a, b))
        if (drawn === "seguridad") return hit.sort((a, b) => weight(b) - weight(a) || collate(a, b))
        if (drawn === "eliminadas") return hit.sort((a, b) => b.deleted - a.deleted)
        return hit.sort(sort === "web" ? (a, b) => (a.host || "~").localeCompare(b.host || "~") || collate(a, b) : sort === "cambio" ? (a, b) => b.modified - a.modified : sort === "alta" ? (a, b) => b.created - a.created : collate)
    }
    readonly property string heading: { for (const s of smart) if (s.k === drawn) return s.t; return "" }
    function weight(r) { const l = r && r.issues || []; return (l.indexOf("filtrada") >= 0 ? 4 : 0) + (l.some(i => i !== "filtrada" && i !== "repetida") ? 2 : 0) + (l.indexOf("repetida") >= 0 ? 1 : 0) }
    function issue(r) { const i = r && r.issues || []; return i.indexOf("filtrada") >= 0 ? qsTr("Filtrada") : i.some(x => x !== "repetida") ? qsTr("Fácil de adivinar") : i.length ? qsTr("Repetida") : "" }
    function go(v) { if (find.text !== "") find.text = ""; if (v === view) return; leave(() => { view = v; listSw.run(0); if (v === "wifi") Passwords.loadWifi() }) }
    Swap { id: listSw; target: listBox; onSwap: { win.drawn = win.view; if (!win.rows.some(r => r.id === win.sel)) win.choose("") } }
    function choose(id) { if (id === sel && id === shown) return; leave(() => { sel = id; keys.forceActiveFocus(); if (shown === id) return; if (shown === "" && id === "") return; cardSw.run(0) }) }
    Swap { id: cardSw; target: card; onSwap: { win.editing = win.nextEdit; win.nextEdit = false; win.shown = win.sel; body.contentY = 0; if (win.editing) edit.load(); else if (!find.activeFocus) keys.forceActiveFocus() } }
    property bool nextEdit: false
    // La ficha manda por lo que enseña, no por la lista en la que se está: si no, al pasar a otra lista se quedaba vacía de golpe
    readonly property bool ofNet: shown !== "" && Passwords.wifi.some(r => r.id === shown)
    readonly property var row: { for (const r of (ofNet ? Passwords.wifi : Passwords.items)) if (r.id === shown) return r; return null }
    readonly property var full: { Passwords.rev; return shown !== "" && !ofNet && free ? Passwords.get(shown) : ({}) }

    // Si se está editando y hay cambios, se pregunta antes de irse
    function leave(f) {
        if (!editing || !edit.dirty()) { if (editing) { editing = false } f(); return }
        ask.ask(qsTr("¿Guardar los cambios?"), qsTr("Has cambiado esta contraseña y aún no la has guardado."), [{ k: "si", t: qsTr("Guardar") }, { k: "no", t: qsTr("Descartar"), danger: true }], (k) => { if (k === "si") edit.save(); editing = false; f() })
    }
    function setEdit(on) { if (on === editing) return; if (on && (!row || ofNet || row.deleted)) return; nextEdit = on; cardSw.run(0) }
    function copy(text, secret, what) { Passwords.copy(text, secret); hud.say(what) }
    function openSite() { const s = (full.sites || [])[0]; if (s) Quick.open(s.indexOf("://") > 0 ? s : "https://" + s) }
    function remove(ids) {
        if (!ids.length) return
        const next = ids.indexOf(sel) >= 0
        if (drawn !== "eliminadas") { if (next) { editing = false; choose(neighbour(ids[0])) } Passwords.trash(ids); return }
        ask.ask(qsTr("¿Eliminar esta contraseña para siempre?"), qsTr("No se podrá recuperar."), [{ k: "si", t: qsTr("Eliminar"), danger: true }], () => { if (next) choose(neighbour(ids[0])); Passwords.erase(ids) })
    }
    function neighbour(id) { const i = rows.findIndex(r => r.id === id); return i < 0 ? "" : ((rows[i + 1] || rows[i - 1] || {}).id || "") }
    function restore(id) { choose(neighbour(id)); Passwords.trash([id], false) }

    // ---- Reloj de los códigos: solo si hay alguno a la vista ---------------------------------------------------
    property int beat: 0
    readonly property bool ticking: free && win.visibility !== Window.Minimized && (drawn === "codigos" || !!(row && row.hasCode))
    Timer { interval: 1000; repeat: true; running: win.ticking && AppConfig.fixedTime === ""; triggeredOnStart: true; onTriggered: win.beat++ }
    function codeOf(id) { win.beat; Passwords.rev; return Passwords.code(id, AppConfig.fixedTime !== "" ? new Date(AppConfig.fixedTime).getTime() : 0) }
    function spaced(c) { return !c ? "" : c.slice(0, Math.floor(c.length / 2)) + " " + c.slice(Math.floor(c.length / 2)) }

    Connections {
        target: Passwords
        function onStateChanged() { if (Passwords.state === "cerrada") { win.editing = false; win.sel = win.shown = ""; big.open = false; qrBox.open = false; adder.open = false; coder.open = false; brought.open = false } else if (Passwords.state === "abierta") win.arrive() }
        function onFailed(reason) { ask.ask(qsTr("No se ha podido guardar"), qsTr("El llavero no ha respondido. Los cambios se ven aquí, pero se perderán al cerrar: inténtalo otra vez."), [{ k: "si", t: qsTr("Aceptar") }], null) }
        function onImported(added, total, error) { brought.result(added, total, error) }
        function onExported(ok) { hud.say(ok ? qsTr("Contraseñas exportadas") : qsTr("No se ha podido exportar")) }
    }
    property bool asked: false                 // lo que se pidió al abrir, solo la primera vez
    property string later: ""                  // lo que se pide con la app cerrada con llave: al abrirla
    function openThis(o) {
        if (!free) { later = o; return }
        if (o.indexOf("otpauth:") === 0) { coder.attach(o); return }
        if (smart.some(s => s.k === o)) { go(o); return }
        const r = Passwords.items.find(x => x.id === o || x.title === o); if (r) { if (!rows.some(x => x.id === r.id)) go("todas"); choose(r.id) }
    }
    function arrive() {
        Passwords.loadWifi(); if (ui.leaks) Passwords.checkLeaks()
        const o = asked ? later : AppConfig.openArg; asked = true; later = ""
        if (o.indexOf("otpauth:") === 0) { coder.attach(o); return }
        if (smart.some(s => s.k === o)) { view = drawn = o } else if (o !== "") { const r = Passwords.items.find(x => x.id === o || x.title === o); if (r) { sel = shown = r.id } }
        demo.start()
    }
    Component.onCompleted: if (free) arrive()
    // Capturas: BC_DEMO=contrasena-nueva | contrasena-editar | contrasena-codigo | contrasena-grande | contrasena-qr
    Timer { id: demo; interval: 250; onTriggered: { const d = AppConfig.demo; if (d === "contrasena-nueva") adder.create(); else if (d === "contrasena-editar") win.setEdit(true); else if (d === "contrasena-codigo") coder.setup(win.shown)
                                                    else if (d === "contrasena-grande") big.show(win.full.password); else if (d === "contrasena-qr" && Passwords.wifi.length) { win.sel = win.shown = Passwords.wifi[0].id; Passwords.revealWifi(win.shown) } else if (d === "contrasena-traer") brought.ask() } }

    component T: Text { color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
    component TF: TextFade { align: Text.AlignLeft; font.family: Theme.fontFamily; font.pixelSize: 13 }      // cambia fundiéndose (cifras, negrita de lo elegido)

    titlebarContent: [
        Row {
            anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 8; enabled: !win.modal; opacity: !win.free ? 0 : win.modal ? 0.45 : 1; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
            ToolBtn { text: qsTr("Cancelar"); shown: win.editing; onClicked: win.setEdit(false) }
            ToolBtn { text: win.editing ? qsTr("Guardar") : qsTr("Editar"); shown: !!win.row && !win.ofNet && !win.row.deleted; on: win.editing; onClicked: { if (win.editing) { edit.save(); win.setEdit(false) } else win.setEdit(true) } }
        },
        Row {
            x: win.sidebarWidth + listCol.width - width - 10; anchors.verticalCenter: parent.verticalCenter; spacing: 6; enabled: !win.modal; opacity: !win.free ? 0 : win.modal ? 0.45 : 1; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
            ToolBtn { id: sortBtn; icon: "view-sort-ascending-symbolic"; shown: win.view === "todas" || win.view === "codigos"; onClicked: ctx.drop(sortBtn, [["titulo", qsTr("Título")], ["web", qsTr("Sitio web")], ["cambio", qsTr("Fecha de cambio")], ["alta", qsTr("Fecha de creación")]].map(o => ({ label: o[1], cmd: o[0], checked: win.sort === o[0] })), (c) => { win.saveUi({ sort: c }) }, true)
                      Tip { text: qsTr("Ordenar") } }
            ToolBtn { icon: "list-add-symbolic"; onClicked: win.act("new"); Tip { text: qsTr("Contraseña nueva") } }
        },
        Column {
            x: win.sidebarWidth + 18; anchors.verticalCenter: parent.verticalCenter; opacity: win.free ? listBox.opacity : 0
            TF { text: win.query.trim() !== "" ? qsTr("Resultados") : win.heading; font.pixelSize: 15; font.weight: Font.Bold; font.letterSpacing: Theme.track(15) }
            TF { text: qsTr("%n elemento(s)", "", win.rows.length); color: Theme.textSecondary; font.pixelSize: 11 }
        }
    ]

    Item {
        id: all
        width: parent.width; height: parent.height; enabled: win.free; opacity: win.free ? 1 : 0; visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.tSlow; easing.type: Easing.OutQuad } }

        // ---- Barra lateral -------------------------------------------------------------------------------------
        Item {
            id: side
            y: -win.titlebarHeight; width: win.sidebarWidth; height: parent.height + win.titlebarHeight
            SidebarGlass { anchors.fill: parent; active: win.awake }
            Rectangle {
                x: 10; y: win.titlebarHeight + 4; width: parent.width - 20; height: 30; radius: 15; color: Theme.toolFill
                FieldInset { radius: parent.radius; focused: find.activeFocus }
                Icon { x: 9; anchors.verticalCenter: parent.verticalCenter; name: Icons.search; size: 14; color: Theme.textSecondary }
                TextInput { id: find; cursorDelegate: TextCursor {} x: 30; width: parent.width - 56; anchors.verticalCenter: parent.verticalCenter; clip: true; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; selectionColor: Theme.textSelection
                            onTextChanged: win.query = text
                            Keys.onEscapePressed: { text = ""; keys.forceActiveFocus() }
                            Keys.onDownPressed: { keys.step(1); keys.forceActiveFocus() }
                            FieldHint { x: 2; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Buscar"); color: Theme.textSecondary } }
                Icon { anchors.right: parent.right; anchors.rightMargin: 9; anchors.verticalCenter: parent.verticalCenter; name: "window-close-symbolic"; size: 12; color: Theme.textSecondary; opacity: find.text !== "" ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                       MouseArea { anchors.fill: parent; anchors.margins: -7; enabled: find.text !== ""; onClicked: find.text = "" } }
            }
            Grid {
                x: 10; y: win.titlebarHeight + 44; columns: 2; spacing: 8
                Repeater {
                    model: 5
                    Rectangle {
                        id: tile
                        required property int index
                        readonly property var md: win.smart[index]
                        readonly property bool on: win.view === md.k
                        width: (win.sidebarWidth - 28) / 2; height: 66; radius: 12
                        color: on ? md.c : tm.containsMouse ? Theme.tone(Qt.rgba(1, 1, 1, 0.13), "white") : Theme.tone(Qt.rgba(1, 1, 1, 0.09), Qt.rgba(1, 1, 1, 0.8))
                        Behavior on color { ColorAnimation { duration: Theme.cFast } }
                        scale: tm.pressed ? 0.97 : 1; Behavior on scale { NumberAnimation { duration: Theme.tPress; easing.type: Easing.OutCubic } }
                        Rectangle { x: 9; y: 9; width: 28; height: 28; radius: 14; color: tile.on ? "white" : tile.md.c; Behavior on color { ColorAnimation { duration: Theme.cFast } }
                                    IconFade { anchors.centerIn: parent; name: tile.md.i; size: 16; color: tile.on ? tile.md.c : "white"; Behavior on color { ColorAnimation { duration: Theme.cPress } } } }
                        Text { anchors.right: parent.right; anchors.rightMargin: 11; y: 7; text: win.counts[tile.md.k] || 0; color: tile.on ? "white" : Theme.textPrimary; Behavior on color { ColorAnimation { duration: Theme.cPress } } font.family: Theme.displayFor(22); font.pixelSize: 22; font.letterSpacing: Theme.track(22); font.weight: Font.Bold }
                        T { x: 11; y: 43; width: parent.width - 20; elide: Text.ElideRight; text: tile.md.t; color: tile.on ? "white" : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } font.weight: Font.DemiBold }
                        MouseArea { id: tm; anchors.fill: parent; hoverEnabled: true; onClicked: win.go(tile.md.k) }
                        KeyFocus { name: tile.md.t; onPress: win.go(tile.md.k) }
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

        // ---- Lista ------------------------------------------------------------------------------------------------
        Item {
            id: listCol
            x: win.sidebarWidth; width: Math.round(Math.max(248, Math.min(320, (win.width - 2 * win.sh) * 0.29))); height: parent.height
            Line { vertical: true; anchors.right: parent.right; y: -win.titlebarHeight; height: parent.height + win.titlebarHeight }
            Item {
                id: listBox
                anchors.fill: parent
                FluidList {
                    id: lv
                    anchors.fill: parent; topMargin: 6; bottomMargin: 10; clip: true; boundsBehavior: Flickable.StopAtBounds; cacheBuffer: 400
                    key: "id"; list: win.rows; scope: () => win.drawn
                    OverlayScroll { flick: lv }
                    EdgeFade { flick: lv }
                    delegate: Item {
                        id: li
                        required property string k
                        readonly property var r: ListView.view.map[k] || ({})
                        readonly property bool on: win.sel === k
                        readonly property bool lit: on && win.awake
                        readonly property color ink: lit ? "white" : Theme.textPrimary
                        readonly property color ink2: lit ? Qt.rgba(1, 1, 1, 0.8) : Theme.textSecondary
                        readonly property bool coded: win.drawn === "codigos"
                        readonly property var c: coded ? win.codeOf(k) : ({})
                        width: ListView.view.width; height: 52
                        Rectangle { x: 8; width: parent.width - 17; height: parent.height - 2; y: 1; radius: 10; color: li.lit ? Theme.accent : li.on ? Theme.fillPressed : lm.containsMouse ? Theme.fillHover : Theme.off(Theme.fillHover); Behavior on color { ColorAnimation { duration: Theme.cFast } } }
                        SiteTile { x: 18; anchors.verticalCenter: parent.verticalCenter; row: li.r; size: 32; glyph: win.wifi ? "network-wireless-signal-excellent-symbolic" : "" }
                        Column {
                            x: 60; width: parent.width - 60 - (li.coded ? 104 : badge.visible ? 40 : 20); anchors.verticalCenter: parent.verticalCenter; spacing: 1
                            T { width: parent.width; elide: Text.ElideRight; text: li.r.title || ""; color: li.ink; font.weight: Font.DemiBold; Behavior on color { ColorAnimation { duration: Theme.cFast } } }
                            T { width: parent.width; elide: Text.ElideRight; font.pixelSize: 12; color: li.ink2; visible: text !== ""; Behavior on color { ColorAnimation { duration: Theme.cFast } }
                                text: win.wifi ? (li.r.security || qsTr("Sin contraseña")) : win.drawn === "seguridad" ? win.issue(li.r) : win.drawn === "eliminadas" ? qsTr("Quedan %n día(s)", "", Math.max(1, 30 - Math.floor((Date.now() - (li.r.deleted || 0)) / 86400000))) : li.r.user || "" }
                        }
                        Icon { id: badge; visible: !win.wifi && !li.coded && win.drawn !== "eliminadas" && !!(li.r.issues && li.r.issues.length); anchors.right: parent.right; anchors.rightMargin: 20; anchors.verticalCenter: parent.verticalCenter; name: "dialog-warning-symbolic"; size: 15; color: li.lit ? "white" : win.weight(li.r) >= 4 ? Theme.red : Theme.orange; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                        Row {
                            visible: li.coded; anchors.right: parent.right; anchors.rightMargin: 20; anchors.verticalCenter: parent.verticalCenter; spacing: 7
                            T { text: win.spaced(li.c.code); color: li.ink; font.pixelSize: 15; font.weight: Font.DemiBold; Component.onCompleted: Theme.tabular(this) }
                            CodeRing { anchors.verticalCenter: parent.verticalCenter; size: 16; remain: li.c.left || 0; period: li.c.period || 30; color: li.lit ? "white" : (li.c.left || 0) <= 5.5 ? Theme.red : Theme.accent; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                        }
                        MouseArea { id: lm; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onClicked: (m) => { win.choose(li.k); if (m.button === Qt.RightButton) win.rowMenu(li, m.x, m.y, li.r) }
                                    onDoubleClicked: if (li.coded) win.copy(li.c.code, true, qsTr("Código copiado")) }
                        KeyFocus { tab: false; name: (li.r.title || "") + ", " + (li.r.user || "") }
                    }
                }
                EmptyState {
                    shown: win.free && win.rows.length === 0; anchors.centerIn: parent; anchors.verticalCenterOffset: -16; k: 0.8
                    icon: win.query.trim() !== "" ? Icons.search : win.drawn === "seguridad" ? "security-ok-symbolic" : win.drawn === "wifi" ? "network-wireless-signal-none-symbolic" : win.drawn === "codigos" ? "verification-code-symbolic" : win.drawn === "eliminadas" ? "user-trash-symbolic" : "dialog-password-symbolic"
                    title: win.query.trim() !== "" ? qsTr("Sin resultados") : win.drawn === "seguridad" ? qsTr("Todo en orden") : win.drawn === "wifi" ? qsTr("Ninguna red guardada") : win.drawn === "codigos" ? qsTr("Ningún código") : win.drawn === "eliminadas" ? qsTr("Nada eliminado") : qsTr("Aún no hay contraseñas")
                    note: win.query.trim() !== "" ? "" : win.drawn === "seguridad" ? qsTr("Ninguna contraseña es fácil de adivinar ni está repetida.") : win.drawn === "wifi" ? qsTr("Aquí salen las redes a las que te has conectado.") : win.drawn === "codigos" ? qsTr("Abre una contraseña y pulsa «Configurar código…».") : win.drawn === "eliminadas" ? qsTr("Lo que elimines se guarda aquí 30 días.") : ""
                }
                Column {
                    visible: win.free && win.drawn === "todas" && Passwords.items.length === 0; anchors.horizontalCenter: parent.horizontalCenter; y: parent.height / 2 + 50; spacing: 8
                    PushBtn { width: 190; primary: true; text: Passwords.hasFirefox() ? qsTr("Traer las de Firefox") : qsTr("Añadir contraseña"); onClicked: Passwords.hasFirefox() ? brought.firefox() : adder.create() }
                    PushBtn { width: 190; text: qsTr("Importar un archivo…"); onClicked: win.act("import") }
                }
            }
        }

        // ---- Ficha ------------------------------------------------------------------------------------------------
        Flickable {
            id: body
            x: listCol.x + listCol.width; width: parent.width - x; height: parent.height; contentHeight: Math.max(height, card.height + 40); clip: true; boundsBehavior: Flickable.StopAtBounds
            OverlayScroll { flick: body }
            MouseArea { width: body.width; height: body.contentHeight; onClicked: keys.forceActiveFocus() }
            Item {
                id: card
                x: Math.round((body.width - width) / 2); y: 14; width: Math.min(560, body.width - 48); height: win.row ? (win.editing ? edit.y + edit.height : view1.y + view1.height) : 0
                Column {
                    id: view1
                    width: parent.width; spacing: 16; visible: !!win.row && !win.editing
                    Row {
                        spacing: 14; x: 4
                        SiteTile { row: win.row || ({}); size: 56; glyph: win.ofNet ? "network-wireless-signal-excellent-symbolic" : "" }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter; width: card.width - 78; spacing: 2
                            Text { width: parent.width; elide: Text.ElideRight; text: win.row ? win.row.title : ""; color: Theme.textPrimary; font.family: Theme.displayFor(24); font.pixelSize: 24; font.letterSpacing: Theme.track(24); font.weight: Font.Bold }
                            T { width: parent.width; elide: Text.ElideRight; color: Theme.textSecondary; font.pixelSize: 12
                                text: !win.row ? "" : win.ofNet ? (win.row.used > 0 ? qsTr("Última conexión: %1").arg(win.date(win.row.used)) : qsTr("Red guardada")) : win.row.deleted ? qsTr("Eliminada el %1").arg(win.date(win.row.deleted)) : qsTr("Cambiada el %1").arg(win.date(win.row.modified)) }
                        }
                    }
                    // Aviso de seguridad
                    Desplegable {
                        id: alertBox
                        readonly property var found: win.row && !win.row.deleted && win.row.issues || []
                        property var seen: []
                        onFoundChanged: if (found.length) seen = found
                        open: found.length > 0; still: cardSw.running
                    Rectangle {
                        id: alert
                        readonly property var is: alertBox.seen
                        readonly property bool bad: is.indexOf("filtrada") >= 0
                        width: parent.width; height: Math.ceil(alC.height) + 26; radius: 12; color: Theme.tone(Qt.rgba(1, 1, 1, 0.06), Qt.rgba(0, 0, 0, 0.035))
                        Icon { x: 14; y: 13; name: "dialog-warning-symbolic"; size: 20; color: alert.bad ? Theme.red : Theme.orange; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                        Column {
                            id: alC
                            x: 46; y: 13; width: parent.width - 60; spacing: 5
                            Repeater { model: alert.is
                                       Column { required property string modelData; width: alC.width; spacing: 1; bottomPadding: 3
                                                T { width: parent.width; wrapMode: Text.WordWrap; font.weight: Font.DemiBold; text: win.issueTitle(modelData) } T { width: parent.width; wrapMode: Text.WordWrap; color: Theme.textSecondary; font.pixelSize: 12; lineHeight: 1.1; text: win.issueText(modelData) } } }
                            Row { spacing: 8; topPadding: 2
                                  PushBtn { visible: !!(win.row && win.row.host); text: qsTr("Cambiarla en la web"); onClicked: win.openSite() } PushBtn { text: qsTr("Editar"); visible: !(win.row && win.row.host); onClicked: win.setEdit(true) }
                                  PushBtn { text: qsTr("No avisar más"); onClicked: Passwords.save({ id: win.shown, ignore: true }) } }
                        }
                    }
                    }
                    Rectangle {
                        width: parent.width; height: fields.height; radius: 12; color: Theme.tone(Qt.rgba(1, 1, 1, 0.06), Qt.rgba(0, 0, 0, 0.035))
                        Column {
                            id: fields
                            width: parent.width
                            Field { visible: !win.ofNet && !!win.full.user; label: qsTr("Nombre de usuario"); value: win.full.user || ""
                                    actions: [{ label: qsTr("Copiar el usuario"), cmd: "copy" }, { label: qsTr("Mostrar en grande"), cmd: "big" }]; onAct: (c) => c === "copy" ? win.copy(value, false, qsTr("Usuario copiado")) : big.show(value) }
                            Field { visible: !win.ofNet && !!win.full.password; first: !win.full.user; secret: true; label: qsTr("Contraseña"); value: win.full.password || ""
                                    actions: [{ label: qsTr("Copiar la contraseña"), cmd: "copy" }, { label: qsTr("Mostrar en grande"), cmd: "big" }]; onAct: (c) => c === "copy" ? win.copy(value, true, qsTr("Contraseña copiada")) : big.show(value) }
                            Field { id: codeF; readonly property var c: win.row && win.row.hasCode && !win.ofNet ? win.codeOf(win.shown) : ({})
                                    visible: !!c.code; first: !win.full.user && !win.full.password; label: qsTr("Código de verificación"); value: win.spaced(c.code); code: c; hint: c.left <= 8 && c.next ? qsTr("Después: %1").arg(win.spaced(c.next)) : ""
                                    actions: [{ label: qsTr("Copiar el código"), cmd: "copy" }, { label: qsTr("Mostrar en grande"), cmd: "big" }, { label: qsTr("Código QR para otro equipo…"), cmd: "qr" }]
                                    onAct: (k) => k === "copy" ? win.copy(c.code, true, qsTr("Código copiado")) : k === "big" ? big.show(c.code) : qrBox.show(Passwords.readCode(win.full.otp).url, win.row.title, qsTr("Escanéalo con la app de códigos del otro equipo. Quien tenga este código QR podrá crear los tuyos.")) }
                            Repeater { model: win.ofNet ? 0 : (win.full.sites || []).length
                                       Field { required property int index; readonly property string site: (win.full.sites || [])[index] || ""; first: index === 0 && !win.full.user && !win.full.password; label: index ? "" : qsTr("Sitio web"); value: site.replace(/^https?:\/\//, "").replace(/\/$/, ""); link: true
                                               actions: [{ label: qsTr("Abrir la web"), cmd: "open" }, { label: qsTr("Copiar la dirección"), cmd: "copy" }]; onAct: (c) => c === "copy" ? win.copy(site, false, qsTr("Dirección copiada")) : Quick.open(site.indexOf("://") > 0 ? site : "https://" + site) } }
                            Field { visible: !win.ofNet && !!win.full.notes; label: qsTr("Notas"); value: win.full.notes || ""; tall: true; actions: [{ label: qsTr("Copiar las notas"), cmd: "copy" }]; onAct: win.copy(value, true, qsTr("Notas copiadas")) }
                            // Wi-Fi: la contraseña se pide al sistema al ir a verla
                            Field { visible: win.ofNet; first: true; label: qsTr("Red"); value: win.row && win.ofNet ? win.row.title : ""; actions: [{ label: qsTr("Copiar el nombre"), cmd: "copy" }]; onAct: win.copy(value, false, qsTr("Nombre copiado")) }
                            Field { visible: win.ofNet; label: qsTr("Seguridad"); value: win.row && win.ofNet ? (win.row.security || qsTr("Sin contraseña")) : "" }
                            Field { visible: win.ofNet && !!(win.row && win.row.security); secret: true; label: qsTr("Contraseña"); value: win.net.id === win.shown ? win.net.password : ""; stars: true; onPeek: if (win.net.id !== win.shown) win.askNet("ver")
                                    actions: [{ label: qsTr("Copiar la contraseña"), cmd: "copy" }, { label: qsTr("Mostrar en grande"), cmd: "big" }]; onAct: (c) => win.askNet(c) }
                        }
                    }
                    Row {
                        spacing: 10
                        PushBtn { visible: win.ofNet && !!(win.row && win.row.security !== "802.1X"); text: qsTr("Mostrar código QR"); onClicked: win.askNet("qr") }
                        PushBtn { visible: !win.ofNet && !!win.row && !win.row.hasCode && !win.row.deleted; text: qsTr("Configurar código…"); onClicked: coder.setup(win.shown) }
                        PushBtn { visible: !win.ofNet && !!win.row && win.row.deleted > 0; primary: true; text: qsTr("Recuperar"); onClicked: win.restore(win.shown) }
                        PushBtn { visible: !win.ofNet && !!win.row && win.row.deleted > 0; danger: true; text: qsTr("Eliminar"); onClicked: win.remove([win.shown]) }
                    }
                }
                Editor { id: edit; width: parent.width; visible: !!win.row && win.editing }
            }
            EmptyState { shown: win.free && !win.row && cardSw.target.opacity === 1 && win.rows.length > 0; parent: body; anchors.centerIn: parent; anchors.verticalCenterOffset: -20; icon: win.ofNet ? "network-wireless-signal-excellent-symbolic" : "dialog-password-symbolic"; title: qsTr("Nada seleccionado"); note: win.ofNet ? qsTr("Elige una red para ver su contraseña.") : qsTr("Elige una contraseña para verla.") }
        }
    }
    UnlockView { anchors.fill: parent; anchors.topMargin: -win.titlebarHeight; z: 5; opacity: win.free ? 0 : 1; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } } }

    function date(ms) { return new Date(ms).toLocaleDateString(Qt.locale(AppConfig.language), Theme.dfmt("d MMM yyyy")) }
    function issueTitle(i) { return i === "filtrada" ? qsTr("Esta contraseña se ha filtrado") : i === "repetida" ? qsTr("Usas la misma en otros sitios") : qsTr("Esta contraseña es fácil de adivinar") }
    function issueText(i) {
        if (i === "filtrada") return qsTr("Ha salido en alguna filtración de datos, así que otros la conocen. Cámbiala cuanto antes.")
        if (i === "repetida") { const l = Passwords.twins(shown); return qsTr("También la llevas en %1. Si una de esas webs tiene un problema, caen todas.").arg(l.length > 3 ? qsTr("%1 y %2 más").arg(l.slice(0, 3).join(", ")).arg(l.length - 3) : l.join(", ")) }
        return i === "comun" ? qsTr("Está entre las que más se usan y es de las primeras que se prueban.") : i === "corta" ? qsTr("Tiene menos de ocho caracteres.") : i === "patron" ? qsTr("Sigue un orden muy fácil de seguir.") : qsTr("Es corta o usa pocos tipos de caracteres.")
    }

    // ---- Contraseña de una red Wi-Fi ---------------------------------------------------------------------------
    property var net: ({ id: "", password: "" })
    property string netFor: ""
    function askNet(what) { if (net.id === shown) { useNet(what); return } netFor = what; Passwords.revealWifi(shown) }
    function useNet(what) {
        if (what === "copy") copy(net.password, true, qsTr("Contraseña copiada")); else if (what === "big") big.show(net.password)
        else if (what === "qr") qrBox.show(Passwords.wifiQr(row.title, net.password, row.security, !!row.hidden), row.title, qsTr("Apunta con la cámara del teléfono para entrar en esta red."))
    }
    Connections { target: Passwords; function onWifiSecret(path, password, ok) { if (path !== win.shown) return; if (!ok) { hud.say(qsTr("No hay permiso para ver esta contraseña")); return } win.net = { id: path, password: password }; if (AppConfig.demo === "contrasena-qr") win.netFor = "qr"; win.useNet(win.netFor); win.netFor = "" } }
    onShownChanged: { net = { id: "", password: "" }; netFor = "" }

    // Un dato de la ficha: al pasar por encima, las secretas se ven; al pulsar, qué hacer con él
    component Field: Item {
        id: f
        property string label
        property string value
        property bool secret: false
        property bool stars: false             // tapada aunque aún no se sepa
        property bool link: false
        property bool tall: false
        property bool first: false
        property string hint: ""
        property var code: null
        property var actions: []
        signal act(string c)
        signal peek()
        readonly property bool seen: !secret || (value !== "" && (peekT.on || AppConfig.demo === "contrasena-vista"))
        width: parent ? parent.width : 0; height: visible ? Math.max(42, tx.height + 24) : 0
        Line { visible: !f.first; x: 14; width: parent.width - 28 }
        Rectangle { anchors.fill: parent; anchors.margins: 3; radius: 9; color: fm.pressed || ctx.up && ctx.owner === f ? Theme.fillPressed : fm.containsMouse && f.actions.length ? Theme.fillHover : Theme.off(Theme.fillHover); Behavior on color { ColorAnimation { duration: Theme.cFast } } }
        T { x: 14; y: 13; text: f.label; font.weight: Font.Medium }
        Item {
            id: tx
            anchors.right: parent.right; anchors.rightMargin: f.code ? 42 : 14; y: 12; width: parent.width - (f.tall ? 110 : 190) - (f.code ? 28 : 0); height: Math.max(18, real.height)
            T { id: real; width: parent.width; horizontalAlignment: f.tall ? Text.AlignLeft : Text.AlignRight; elide: f.tall ? Text.ElideNone : Text.ElideMiddle; wrapMode: f.tall ? Text.Wrap : Text.NoWrap; textFormat: Text.PlainText
                text: f.value; opacity: f.seen ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                color: f.link ? Theme.accent : f.secret || f.code ? Theme.textPrimary : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } font.family: f.secret ? Theme.fontMono : Theme.fontFamily; font.pixelSize: f.code ? 15 : 13; font.weight: f.code ? Font.DemiBold : Font.Normal; Component.onCompleted: if (f.code) Theme.tabular(this) }
            T { visible: f.secret; anchors.right: parent.right; text: "••••••••••••"; font.letterSpacing: 1.5; opacity: f.seen ? 0 : 1; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
            T { visible: f.hint !== ""; anchors.right: real.right; anchors.rightMargin: real.implicitWidth + 12; anchors.baseline: real.baseline; text: f.hint; color: Theme.textSecondary; font.pixelSize: 11 }
        }
        CodeRing { visible: !!f.code; anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; remain: f.code && f.code.left || 0; period: f.code && f.code.period || 30 }
        Timer { id: peekT; property bool on: false; interval: 120; onTriggered: on = true }
        MouseArea { id: fm; anchors.fill: parent; hoverEnabled: true; enabled: f.actions.length > 0 || f.secret
                    onContainsMouseChanged: { if (containsMouse) { if (f.secret) { f.peek(); peekT.start() } } else { peekT.stop(); peekT.on = false } }
                    onClicked: f.menu(mouseX) }
        function menu(x) { if (!actions.length) return; ctx.owner = f; ctx.at(f, Math.max(20, x === undefined ? width - 240 : x - 20), height - 4, actions, (c) => f.act(c)) }
        KeyFocus { name: f.label + (f.secret ? "" : ": " + f.value); tab: f.actions.length > 0; onPress: f.menu() }
    }

    // Editar en el sitio, con la misma forma
    component Editor: Column {
        id: ed
        spacing: 16
        property var was: ({})
        property int sites: 1
        function load() { was = win.full; tI.text = was.title || ""; uI.text = was.user || ""; pI.text = was.password || ""; nI.text = was.notes || ""; dropCode = false; siteList = (was.sites && was.sites.length ? was.sites.slice() : [""]); loads++; Qt.callLater(() => uI.input.forceActiveFocus()) }
        property var siteList: [""]
        property int loads: 0
        property bool dropCode: false
        function value() { const s = siteList.map(x => x.trim()).filter(x => x !== ""), o = { id: was.id, title: tI.text.trim(), user: uI.text.trim(), password: pI.text, notes: nI.text, sites: s }; if (dropCode) o.otp = ""; return o }
        function dirty() { const v = value(), a = was; return v.title !== (a.title || "") || v.user !== (a.user || "") || v.password !== (a.password || "") || v.notes !== (a.notes || "") || dropCode || JSON.stringify(v.sites) !== JSON.stringify(a.sites || []) }
        function save() { if (dirty()) Passwords.save(value()) }
        Row { spacing: 14; x: 4
              SiteTile { row: win.row || ({}); size: 56 }
              FormField { id: tI; anchors.verticalCenter: parent.verticalCenter; width: card.width - 78; hint: Passwords.host(ed.siteList[0] || "") || qsTr("Título"); onAccepted: win.act("save"); onRejected: win.setEdit(false) } }
        Rectangle {
            width: parent.width; height: Math.ceil(eCol.height) + 24; radius: 12; color: Theme.tone(Qt.rgba(1, 1, 1, 0.06), Qt.rgba(0, 0, 0, 0.035))
            Column {
                id: eCol
                x: 14; y: 12; width: parent.width - 28; spacing: 10
                FormField { id: uI; labelW: 140; label: qsTr("Nombre de usuario"); onAccepted: win.act("save"); onRejected: win.setEdit(false) }
                FormField { id: pI; labelW: 140; label: qsTr("Contraseña"); mono: true; onAccepted: win.act("save"); onRejected: win.setEdit(false)
                             extra: Pick { plain: true; small: true; options: win.makers; onPicked: (k) => pI.text = Passwords.generate(k); Tip { text: qsTr("Crear una contraseña segura") } } }
                Strength { x: 140; text: pI.text }
                Repeater { model: ed.siteList.length
                           FormField { required property int index; labelW: 140; label: index ? "" : qsTr("Sitio web"); hint: "ejemplo.es"; readonly property int turn: ed.loads; onTurnChanged: text = ed.siteList[index] || ""; Component.onCompleted: text = ed.siteList[index] || ""; onEdited: { ed.siteList[index] = text; ed.siteListChanged() } onAccepted: win.act("save"); onRejected: win.setEdit(false) } }
                T { x: 140; text: qsTr("Añadir otra web"); color: Theme.accent; font.pixelSize: 12; MouseArea { anchors.fill: parent; anchors.margins: -5; onClicked: ed.siteList = ed.siteList.concat([""]) } KeyFocus { name: parent.text; onPress: ed.siteList = ed.siteList.concat([""]) } }
                FormField { id: nI; labelW: 140; label: qsTr("Notas"); area: true; onRejected: win.setEdit(false) }
                Item { visible: !!ed.was.otp; width: parent.width; height: 26
                       T { width: 132; horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Código") }
                       T { x: 149; anchors.verticalCenter: parent.verticalCenter; color: Theme.textSecondary; text: ed.dropCode ? qsTr("Se quitará al guardar") : qsTr("Configurado") }
                       T { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: ed.dropCode ? qsTr("Deshacer") : qsTr("Quitar código"); color: ed.dropCode ? Theme.accent : Theme.red; Behavior on color { ColorAnimation { duration: Theme.cPress } } MouseArea { anchors.fill: parent; anchors.margins: -5; onClicked: ed.dropCode = !ed.dropCode } KeyFocus { name: parent.text; onPress: ed.dropCode = !ed.dropCode } } }
            }
        }
        PushBtn { danger: true; text: qsTr("Eliminar contraseña"); onClicked: { win.editing = false; win.remove([win.shown]) } }
    }
    readonly property var makers: [{ k: "segura", t: qsTr("Contraseña segura") }, { k: "facil", t: qsTr("Fácil de leer y dictar") }, { k: "simple", t: qsTr("Solo letras y números") }]

    // Cómo de buena es la que se escribe
    component Strength: Row {
        id: sg
        property string text
        readonly property string w: Passwords.weakness(text)
        visible: text !== ""; spacing: 6; height: 16
        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 8; height: 8; radius: 4; color: sg.w === "" ? Theme.green : sg.w === "sencilla" ? Theme.orange : Theme.red; Behavior on color { ColorAnimation { duration: Theme.cBase } } }
        T { anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 11; color: Theme.textSecondary; text: sg.w === "" ? qsTr("Segura") : sg.w === "comun" ? qsTr("De las más usadas") : sg.w === "corta" ? qsTr("Demasiado corta") : sg.w === "patron" ? qsTr("Sigue un orden fácil") : qsTr("Mejorable") }
    }

    // ---- Menús, hojas y avisos -----------------------------------------------------------------------------------
    PopMenu { id: ctx; edge: win.sh; property Item owner: null }
    AskSheet { id: ask; topInset: win.titlebarHeight }
    function rowMenu(item, x, y, r) {
        if (wifi) { ctx.at(item, x, y, [{ label: qsTr("Copiar la contraseña"), cmd: "copy", disabled: !r.security }, { label: qsTr("Mostrar código QR"), cmd: "qr", disabled: r.security === "802.1X" }], (c) => netLater.go(c)); return }
        const f = Passwords.get(r.id), c = codeOf(r.id)
        if (r.deleted) { ctx.at(item, x, y, [{ label: qsTr("Recuperar"), cmd: "back" }, { sep: true }, { label: qsTr("Eliminar"), cmd: "del" }], (k) => k === "back" ? restore(r.id) : remove([r.id])); return }
        ctx.at(item, x, y, [{ label: qsTr("Copiar el usuario"), cmd: "user", disabled: !f.user }, { label: qsTr("Copiar la contraseña"), cmd: "pass", disabled: !f.password }, { label: qsTr("Copiar el código"), cmd: "code", disabled: !c.code }, { sep: true },
                            { label: qsTr("Abrir la web"), cmd: "open", disabled: !r.host }, { label: qsTr("Editar"), cmd: "edit" }, { sep: true }, { label: qsTr("Eliminar"), cmd: "del" }],
               (k) => { if (k === "user") copy(f.user, false, qsTr("Usuario copiado")); else if (k === "pass") copy(f.password, true, qsTr("Contraseña copiada")); else if (k === "code") copy(codeOf(r.id).code, true, qsTr("Código copiado")); else if (k === "open") Quick.open(f.sites[0].indexOf("://") > 0 ? f.sites[0] : "https://" + f.sites[0]); else if (k === "edit") editLater.start(); else remove([r.id]) })
    }
    Timer { id: editLater; interval: 30; onTriggered: { if (cardSw.running) restart(); else win.setEdit(true) } }
    Timer { id: netLater; property string c; interval: 30; function go(x) { c = x; start() } onTriggered: { if (cardSw.running) restart(); else win.askNet(c) } }

    // Opciones
    Popover {
        id: prefs
        Column {
            width: 320; spacing: 12
            Item { width: parent.width; height: 24
                   T { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Cerrar con llave tras") }
                   Pick { anchors.right: parent.right; options: [{ k: "1", t: qsTr("1 minuto") }, { k: "5", t: qsTr("5 minutos") }, { k: "15", t: qsTr("15 minutos") }, { k: "60", t: qsTr("1 hora") }, { k: "0", t: qsTr("Nunca") }]; current: String(Passwords.minutes); onPicked: (k) => win.saveUi({ minutes: parseInt(k) }) } }
            Line { width: parent.width }
            Item { width: parent.width; height: lkT.height
                   Column { id: lkT; width: parent.width - 56; spacing: 2
                            T { width: parent.width; wrapMode: Text.WordWrap; text: qsTr("Buscar contraseñas filtradas") }
                            T { width: parent.width; wrapMode: Text.WordWrap; font.pixelSize: 11; color: Theme.textSecondary; text: qsTr("Pregunta a haveibeenpwned.com enviando solo cinco letras de una huella de cada contraseña: nadie puede saber cuál es.") } }
                   Switch { anchors.right: parent.right; on: !!win.ui.leaks; onToggled: (v) => { win.saveUi({ leaks: v }); if (v) Passwords.checkLeaks() } } }
        }
    }

    // Copiado, exportado…
    Rectangle {
        id: hud
        property string text
        function say(t) { text = t; up = true; hudT.restart() }
        property bool up: false
        Timer { id: hudT; interval: 1500; onTriggered: hud.up = false }
        anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 26; z: 800; width: hudR.width + 36; height: 38; radius: 19
        color: Theme.tone("#3A3A3E", "#2C2C2E"); opacity: up ? 1 : 0; visible: opacity > 0; scale: 0.92 + 0.08 * opacity; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
        Row { id: hudR; anchors.centerIn: parent; spacing: 8; Icon { anchors.verticalCenter: parent.verticalCenter; name: "object-select-symbolic"; size: 14; color: "white" } T { anchors.verticalCenter: parent.verticalCenter; text: hud.text; color: "white"; font.weight: Font.Medium } }
    }
    PasswordSheet { id: adder; anchors.fill: parent; topInset: win.titlebarHeight; makers: win.makers; onAdded: (id) => { if (win.view !== "todas") win.go("todas"); find.text = ""; win.choose(id) } }
    CodeSheet { id: coder; anchors.fill: parent; topInset: win.titlebarHeight; onAdded: (id) => { if (id !== win.shown) { if (win.view !== "todas" && win.view !== "codigos") win.go("todas"); win.choose(id) } } }
    BringSheet { id: brought; anchors.fill: parent; topInset: win.titlebarHeight }
    QrSheet { id: qrBox; anchors.fill: parent; topInset: win.titlebarHeight }

    // ---- Teclado y menús -----------------------------------------------------------------------------------------
    Item {
        id: keys
        focus: true
        function step(d) { const l = win.rows; if (!l.length) return; const i = l.findIndex(r => r.id === win.sel), n = i < 0 ? (d > 0 ? 0 : l.length - 1) : Math.max(0, Math.min(l.length - 1, i + d)); win.choose(l[n].id); lv.reveal(n) }
        Keys.onPressed: (e) => {
            if (!win.free) return
            if (win.editing && e.key === Qt.Key_Escape) win.setEdit(false); else if (e.key === Qt.Key_Down) step(1); else if (e.key === Qt.Key_Up) step(-1)
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) win.act("edit"); else if (e.key === Qt.Key_Backspace || e.key === Qt.Key_Delete) win.act("trash")
            else if (!win.editing && e.text.length === 1 && e.text > " " && !(e.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) { find.forceActiveFocus(); find.insert(find.length, e.text) } else return
            e.accepted = true
        }
    }
    function act(a) {
        if (a === "close") { closeRequested(); return }
        if (!free) return
        if (a === "lock") Passwords.lock(); else if (a === "new") leave(() => adder.create()); else if (a === "search") find.forceActiveFocus(); else if (a === "prefs") prefs.toggle(prefBtn)
        else if (a === "edit") setEdit(true); else if (a === "save") { if (editing) { edit.save(); setEdit(false) } } else if (a === "trash") { if (row && !ofNet) remove([row.id]) }
        else if (a === "copyUser") { if (full.user) copy(full.user, false, qsTr("Usuario copiado")) } else if (a === "copyPass") { if (ofNet) { if (row) askNet("copy") } else if (full.password) copy(full.password, true, qsTr("Contraseña copiada")) }
        else if (a === "copyCode") { const c = row && !ofNet ? codeOf(row.id).code : ""; if (c) copy(c, true, qsTr("Código copiado")) } else if (a === "site") openSite()
        else if (a === "firefox") brought.firefox(); else if (a === "import") Passwords.chooseImport(qsTr("Elige el archivo con las contraseñas"))
        else if (a === "export") ask.ask(qsTr("¿Exportar todas las contraseñas?"), qsTr("El archivo no va cifrado: cualquiera que lo abra podrá leerlas. Bórralo en cuanto lo hayas usado."), [{ k: "si", t: qsTr("Exportar…"), danger: true }], () => Passwords.chooseExport(qsTr("Exportar contraseñas"), qsTr("Contraseñas") + ".csv"))
        else if (a.indexOf("view-") === 0) go(a.slice(5))
    }
    Shortcut { sequence: "Ctrl+N"; onActivated: win.act("new") }
    Shortcut { sequence: "Ctrl+F"; onActivated: win.act("search") }
    Shortcut { sequence: "Ctrl+,"; onActivated: win.act("prefs") }
    Shortcut { sequence: "Ctrl+L"; onActivated: win.act("lock") }
    Shortcut { sequence: "Ctrl+S"; onActivated: win.act("save") }
    Shortcut { sequence: "Ctrl+Shift+C"; onActivated: win.act("copyPass") }
    Shortcut { sequence: "Ctrl+Alt+C"; onActivated: win.act("copyCode") }
    Repeater { model: 5; Item { required property int index; Shortcut { sequence: "Ctrl+" + (index + 1); enabled: win.free; onActivated: win.go(win.smart[index].k) } } }
    Connections { target: AppActions; function onOpenAsked(o) { win.openThis(o) } function onActionInvoked(a) { win.act(a) } }
}
