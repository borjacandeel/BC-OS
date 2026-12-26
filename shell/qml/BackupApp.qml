import QtQuick
import QtQuick.Window
import BCShell

// Copias de seguridad: la carpeta tal como estaba en cada copia, una detrás de otra hacia el fondo, y la línea del tiempo a
// la derecha. Se retrocede hasta la versión que interesa y se recupera; lo de ahora nunca se pierde (va a la papelera).
AppWindow {
    id: win
    width: 1120; height: 740
    minimumWidth: 860 + 2 * sh; minimumHeight: 600 + 2 * sh
    title: qsTr("Copias de seguridad")
    edgeFade: false
    allDark: true

    // ———— Dónde estamos: carpeta (dentro de la personal) y copia ————
    property string rel: ""
    readonly property var ids: [""].concat(Backup.copies.map(c => c.id).reverse())     // «» = ahora; después, de la última a la más antigua
    property int at: 0
    readonly property string id: ids[Math.min(at, ids.length - 1)] || ""
    property var lists: ({})                                                            // «copia|carpeta» → contenido ya leído
    property var sel: []
    property bool hidden: false
    property rect fromIcon: Qt.rect(0, 0, 0, 0)                                          // icono del que sale la vista rápida
    property real shown: ready ? 1 : 0
    Behavior on shown { NumberAnimation { duration: Theme.tSlow; easing.type: Easing.OutCubic } }
    property string toast: ""
    readonly property bool ready: Backup.present && Backup.copies.length > 0
    readonly property var now: lists[id + "|" + rel]
    function text(i) { const x = ids[i]; if (!x) return qsTr("Ahora"); const c = Backup.copies.find(v => v.id === x); return c ? c.text : "" }
    function need(i) { if (i < 0 || i >= ids.length) return; const k = ids[i] + "|" + rel; if (lists[k] === undefined) Backup.ls(ids[i], rel) }
    function look() { need(at); near.restart() }
    Timer { id: near; interval: Theme.tSlow; onTriggered: { win.need(win.at + 1); win.need(win.at - 1) } }        // las vecinas, con la animación ya hecha
    function goTo(i) { i = Math.max(0, Math.min(ids.length - 1, i)); if (i === at) return; at = i; look() }
    function enter(r) { rel = r; sel = []; look() }
    function up() { if (rel !== "") { const n = rel.split("/").pop(); enter(rel.split("/").slice(0, -1).join("/")); sel = [n] } }
    function join(n) { return rel === "" ? n : rel + "/" + n }
    function pick(n, mods) { if (mods & (Qt.ControlModifier | Qt.MetaModifier)) { const s = sel.slice(), i = s.indexOf(n); if (i >= 0) s.splice(i, 1); else s.push(n); sel = s } else sel = [n] }
    function say(t) { toast = t; toastT.restart() }
    function open(it) { if (it.dir) enter(join(it.name)); else preview.peek(it) }
    function restore() {
        if (id === "" || !sel.length || Backup.restoring) return
        const c = Backup.conflicts(id, rel, sel)
        if (c.length) { ask.names = c; ask.open = true } else Backup.restore(id, rel, sel, "omitir")
    }
    onIdsChanged: { lists = {}; if (at >= ids.length) at = ids.length - 1; look() }
    Connections {
        target: Backup
        function onListed(id, r, exists, items) { if (r !== win.rel) return; const o = Object.assign({}, win.lists); o[id + "|" + r] = { exists: exists, items: items }; win.lists = o }
        function onFound(id, ok) { if (ok) win.goTo(win.ids.indexOf(id)); else { Sounds.play("error"); win.say(win.sel.length ? qsTr("No hay otra versión distinta") : qsTr("La carpeta es igual en las demás copias")) } }
        function onRestored(n, error) {
            if (error !== "") { Sounds.play("error"); win.say(error); return }
            win.say(n === 1 ? qsTr("Recuperado") : qsTr("%1 elementos recuperados").arg(n))
            win.lists = {}; win.at = 0; win.look()                        // se vuelve al presente, con lo recuperado elegido
        }
    }
    Connections { target: AppActions; function onOpenAsked(o) { win.openThis(o) } function onActionInvoked(a) {
        if (a === "older") win.goTo(win.at + 1); else if (a === "newer") win.goTo(win.at - 1); else if (a === "now") win.goTo(0)
        else if (a === "restore") win.restore(); else if (a === "all") all.open = win.id !== ""; else if (a === "backup") Backup.start(); else if (a === "hidden") win.hidden = !win.hidden
        else if (a === "enter" && win.sel.length === 1) keys.act() } }
    // Un archivo o una carpeta de Inicio: a su sitio en las copias
    function openThis(p) {
        const home = Files.placePath("home"); if (p.indexOf(home + "/") !== 0) return
        p = p.substring(home.length + 1); if (Files.infoForPath(home + "/" + p).kind === "carpeta") enter(p); else { enter(p.split("/").slice(0, -1).join("/")); sel = [p.split("/").pop()] }
    }
    Component.onCompleted: {
        openThis(AppConfig.openArg)
        Backup.loadCopies(); look()
        if (AppConfig.demo.indexOf("copias") === 0) demoT.start()
    }
    Timer { id: demoT; interval: 900; onTriggered: { const d = AppConfig.demo.split("-"); if (d[1]) win.goTo(parseInt(d[1])); if (d[2]) win.sel = [decodeURIComponent(d[2])]; if (d[3] === "hoja") Qt.callLater(() => win.restore()) } }
    Connections { target: Backup; function onChanged() { if (Backup.present && !Backup.copies.length && !Backup.running) Backup.loadCopies() } }

    component Glassy: Rectangle {
        color: Qt.rgba(0.1, 0.11, 0.14, 0.62); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.14)
    }
    component Round: Glassy {
        id: rb
        property string icon; property string tip
        signal clicked()
        width: 38; height: 38; radius: 19; opacity: enabled ? 1 : 0.35; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        Rectangle { anchors.fill: parent; radius: parent.radius; color: "white"; opacity: rm.pressed ? 0.22 : rm.containsMouse ? 0.12 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
        Icon { anchors.centerIn: parent; name: rb.icon; size: 18; color: "white" }
        MouseArea { id: rm; anchors.fill: parent; hoverEnabled: true; onClicked: rb.clicked() }
        KeyFocus { name: rb.tip; onPress: rb.clicked() }
        Tip { text: rb.tip }
    }

    titlebarContent: [
        Text { anchors.centerIn: parent; text: win.title; color: "white"; opacity: win.awake ? 0.95 : 0.6; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold },
        Round { id: more; visible: Backup.present; anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; width: 34; height: 34; icon: "view-more-symbolic"; tip: qsTr("Más opciones")
                onClicked: { const l = Backup.sources.length > 1 ? Backup.sources.map((s, i) => ({ label: s.name, checked: i === Backup.source, cmd: "src" + i })).concat([{ sep: true }]) : []
                             menu.drop(more, l.concat([{ label: Backup.running ? qsTr("Parar la copia") : qsTr("Hacer copia ahora"), cmd: "go" }, { label: qsTr("Mostrar archivos ocultos"), checked: win.hidden, cmd: "hid" }, { sep: true },
                                       { label: qsTr("Restaurar toda la carpeta personal…"), cmd: "all", disabled: win.id === "" }, { sep: true }, { label: qsTr("Ajustes de las copias…"), cmd: "set" }]), (c) => {
                                 if (c === "go") { if (Backup.running) Backup.stop(); else Backup.start() } else if (c === "hid") win.hidden = !win.hidden; else if (c === "all") all.open = true
                                 else if (c === "set") Launcher.run("bc-shell", ["--app", "settings", "--open", "copias"]); else if (c.indexOf("src") === 0) { win.at = 0; win.rel = ""; win.sel = []; Backup.source = parseInt(c.slice(3)) } }, true) } }
    ]
    PopMenu { id: menu; edge: win.sh }

    Item {
        id: stage
        anchors.fill: parent; anchors.topMargin: -win.titlebarHeight
        // Fondo: el del escritorio, desenfocado y en penumbra
        Rectangle { anchors.fill: parent; anchors.margins: 1; radius: Theme.radiusWindow - 1; color: "#0B1020" }
        Image {
            id: back
            property size held: Qt.size(0, 0)
            function hold() { if (!win.resizing && width > 10) held = Qt.size(Math.round(width), Math.round(height)) }
            onWidthChanged: Qt.callLater(hold); onHeightChanged: Qt.callLater(hold)
            Connections { target: win; function onResizingChanged() { back.hold() } }
            anchors.fill: parent; anchors.margins: 1; asynchronous: true
            source: held.width > 0 ? "image://glass/" + [0, 0, held.width, held.height, Theme.radiusWindow - 1, held.width, held.height, 1].join("_") + "_R_N" : ""
            opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
        }
        Rectangle { anchors.fill: parent; anchors.margins: 1; radius: Theme.radiusWindow - 1
                    gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(0.01, 0.02, 0.05, 0.62) } GradientStop { position: 0.55; color: Qt.rgba(0.01, 0.02, 0.05, 0.34) } GradientStop { position: 1; color: Qt.rgba(0.01, 0.02, 0.05, 0.72) } } }

        Rectangle { opacity: 1 - win.shown; visible: opacity > 0.01; anchors.fill: parent; anchors.margins: 1; radius: Theme.radiusWindow - 1; color: Qt.rgba(0.01, 0.02, 0.05, 0.45) }

        // ———— Las ventanas, una detrás de otra ————
        Item {
            id: deck
            opacity: win.shown; visible: opacity > 0.01
            readonly property real cw: Math.min(780, stage.width - 270)
            readonly property real ch: Math.min(520, stage.height - 250)
            x: Math.round((stage.width - 110 - cw) / 2); y: Math.round(stage.height - 96 - ch); width: cw; height: ch
            property real pos: win.at
            Behavior on pos { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.d(420); easing: Theme.springSmooth } }
            readonly property int depth: Render.scaleAnimations ? 7 : 5
            Repeater {
                model: deck.depth + 2
                Item {
                    id: card
                    required property int index
                    // Cada tarjeta se queda con su copia mientras se vea: al avanzar una, solo cambia de contenido la que da la vuelta
                    readonly property int base: Math.floor(deck.pos) - 1
                    readonly property int k: { const n = deck.depth + 2; return base + (((index - base) % n) + n) % n }
                    readonly property real d: k - deck.pos
                    readonly property bool there: k >= 0 && k < win.ids.length && d < deck.depth
                    readonly property bool front: k === win.at
                    readonly property var got: win.lists[(win.ids[k] || "") + "|" + win.rel]
                    z: 100 - (k - base)
                    visible: there && opacity > 0.01
                    width: deck.cw; height: deck.ch
                    transformOrigin: Item.Top
                    y: d >= 0 ? -150 * (1 - Math.pow(0.78, d)) : -d * 90
                    scale: d >= 0 ? Math.pow(0.925, d) : 1 - d * 0.22
                    opacity: d >= 0 ? Math.min(1, (deck.depth - d) / 2.5) : Math.max(0, 1 + d * 1.6)
                    Rectangle {
                        anchors.fill: parent; radius: 14; color: Theme.windowBg
                        border.width: 1; border.color: Theme.tone(Qt.rgba(1, 1, 1, 0.16), Qt.rgba(0, 0, 0, 0.14))
                        // Barra: atrás, carpeta y fecha de esta copia
                        Rectangle { x: 1; y: 45; width: parent.width - 2; height: 1; color: Theme.hairline; visible: card.d < 1.2 }
                        ToolBtn { opacity: card.front && win.rel !== "" ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } x: 10; y: 6; height: 34; icon: "pan-start-symbolic"; onClicked: win.up() }
                        Text { x: card.front && win.rel !== "" ? 56 : 18; Behavior on x { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } } y: 0; height: 46; verticalAlignment: Text.AlignVCenter; width: parent.width * 0.5; elide: Text.ElideMiddle
                               text: win.rel === "" ? qsTr("Carpeta personal") : win.rel.split("/").pop(); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.Bold }
                        Text { anchors.right: parent.right; anchors.rightMargin: 18; height: 46; verticalAlignment: Text.AlignVCenter; text: card.there ? win.text(card.k) : ""; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13 }
                        Loader {
                            x: 1; y: 47; width: parent.width - 2; height: parent.height - 48
                            id: body
                            active: card.there && Math.abs(card.d) < 1.01 && card.got !== undefined
                            opacity: 0
                            onStatusChanged: { arrive.stop(); if (status === Loader.Ready) arrive.start(); else opacity = 0 }
                            NumberAnimation { id: arrive; target: body; property: "opacity"; to: 1; duration: Theme.tBase }
                            sourceComponent: Item {
                                readonly property var items: win.hidden ? card.got.items : card.got.items.filter(i => i.name[0] !== ".")
                                GridView {
                                    id: gv
                                    anchors.fill: parent; anchors.margins: 10; clip: true; interactive: card.front; boundsBehavior: Flickable.StopAtBounds
                                    model: parent.items; cellWidth: Math.floor(width / Math.max(1, Math.floor(width / 118))); cellHeight: 112; reuseItems: true
                                    delegate: Item {
                                        id: fi
                                        required property var modelData
                                        readonly property bool on: card.front && win.sel.indexOf(modelData.name) >= 0
                                        width: gv.cellWidth; height: gv.cellHeight; opacity: modelData.name[0] === "." ? 0.55 : 1
                                        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 2; width: 80; height: 70; radius: 9; color: Theme.tileFill; opacity: fi.on ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tPress } } }
                                        FileGlyph { anchors.horizontalCenter: parent.horizontalCenter; y: 6; width: 62; height: 62; kind: fi.modelData.kind; path: fi.modelData.path; visible: !th.shown }
                                        Image { id: th; readonly property bool shown: status === Image.Ready; anchors.horizontalCenter: parent.horizontalCenter; y: 6; width: 70; height: 62; asynchronous: true; fillMode: Image.PreserveAspectFit; sourceSize: Qt.size(70, 62)
                                                source: fi.modelData.kind === "imagen" ? Quick.mini(fi.modelData.path) : "" }
                                        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 74; width: Math.min(parent.width - 6, nm.implicitWidth + 12); height: 19; radius: 5; color: fi.on ? Theme.accent : Theme.off(Theme.accent); Behavior on color { ColorAnimation { duration: Theme.cPress } }
                                                    Text { id: nm; anchors.centerIn: parent; width: Math.min(implicitWidth, fi.width - 16); elide: Text.ElideMiddle; text: fi.modelData.name; color: fi.on ? "white" : Theme.textPrimary; Behavior on color { ColorAnimation { duration: Theme.cPress } } font.family: Theme.fontFamily; font.pixelSize: 12 } }
                                        Text { anchors.horizontalCenter: parent.horizontalCenter; y: 94; text: fi.modelData.dir ? "" : fi.modelData.size; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 10 }
                                        MouseArea { anchors.fill: parent; enabled: card.front; onPressed: (m) => { keys.forceActiveFocus(); const o = fi.mapToItem(stage, (fi.width - 62) / 2, 6); win.fromIcon = Qt.rect(o.x, o.y, 62, 62); win.pick(fi.modelData.name, m.modifiers) } onDoubleClicked: win.open(fi.modelData) }
                                    }
                                    MouseArea { z: -1; anchors.fill: parent; enabled: card.front; onPressed: win.sel = [] }
                                }
                                OverlayScroll { flick: gv }
                                EmptyState { anchors.centerIn: parent; k: 0.8; shown: !parent.items.length; icon: "folder-symbolic"; title: card.got.exists ? qsTr("Carpeta vacía") : qsTr("Esta carpeta aún no existía") }
                            }
                        }
                    }
                    // Las de detrás, un poco más apagadas; pulsarlas las trae delante
                    Rectangle { anchors.fill: parent; radius: 14; color: "#0B1020"; opacity: Math.max(0, Math.min(0.55, card.d * 0.16)); visible: opacity > 0 }
                    MouseArea { anchors.fill: parent; enabled: !card.front; onClicked: win.goTo(card.k) }
                }
            }
            WheelHandler { acceptedModifiers: Qt.ControlModifier; property real acc: 0; onWheel: (e) => { acc += e.angleDelta.y; if (Math.abs(acc) >= 110) { win.goTo(win.at + (acc > 0 ? 1 : -1)); acc = 0 } } }
        }

        // ———— Flechas: a la versión anterior o siguiente en que algo cambia ————
        Column {
            opacity: win.shown; visible: opacity > 0.01; x: deck.x + deck.width + 22; anchors.verticalCenter: deck.verticalCenter; spacing: 14
            Round { icon: "pan-up-symbolic"; tip: qsTr("Versión anterior distinta"); enabled: win.at < win.ids.length - 1; onClicked: Backup.seek(win.id, win.rel, win.sel, -1) }
            Round { icon: "pan-down-symbolic"; tip: qsTr("Versión siguiente distinta"); enabled: win.at > 0; onClicked: Backup.seek(win.id, win.rel, win.sel, 1) }
        }

        // ———— Línea del tiempo ————
        Item {
            id: line
            opacity: win.shown; visible: opacity > 0.01; anchors.right: parent.right; y: 74; width: 170; height: stage.height - 74 - 96
            readonly property int n: win.ids.length
            readonly property real step: Math.min(16, (height - 20) / Math.max(1, n - 1))
            readonly property int over: tm.containsMouse || tm.pressed ? Math.max(0, Math.min(n - 1, Math.round((height - 10 - tm.mouseY) / step))) : -1
            readonly property var months: {
                const out = [{ i: 0, t: qsTr("Ahora") }]; let last = ""
                for (let i = win.ids.length - 1; i > 0; --i) { const c = Backup.copies[win.ids.length - 1 - i]; if (!c || c.monthName === last) continue; last = c.monthName
                    if (i * step > 16 && out.every(o => o.i === 0 || Math.abs(o.i - i) * step > 16)) out.push({ i: i, t: c.monthName }) }
                return out
            }
            Repeater {
                model: line.n
                Rectangle {
                    required property int index
                    // Las cercanas al puntero crecen, como el Dock
                    readonly property real near: line.over < 0 ? 0 : Math.max(0, 1 - Math.abs(line.height - 10 - tm.mouseY - index * line.step) / 46)
                    readonly property bool here: index === win.at
                    anchors.right: parent.right; anchors.rightMargin: 18
                    y: Math.round(line.height - 10 - index * line.step); height: here ? 3 : 2; radius: 1; antialiasing: false
                    width: (index === 0 ? 26 : 16) + 18 * near + (here ? 8 : 0)
                    color: here ? Theme.red : "white"; opacity: here ? 1 : 0.45 + 0.5 * near
                    Behavior on width { NumberAnimation { duration: Theme.tFast; easing.type: Easing.OutCubic } }
                }
            }
            // Meses: junto a su primera copia, si caben sin pisarse
            Repeater {
                model: line.months
                Text { required property var modelData; anchors.right: parent.right; anchors.rightMargin: 58; y: Math.round(line.height - 10 - modelData.i * line.step - height / 2 + 1); text: modelData.t
                       color: "white"; opacity: line.over >= 0 ? 0 : 0.6; font.family: Theme.fontFamily; font.pixelSize: 11; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
            }
            // Fecha de la que señala el puntero, o de la elegida
            Glassy {
                readonly property int i: line.over >= 0 ? line.over : win.at
                anchors.right: parent.right; anchors.rightMargin: 72; height: 24; radius: 12; width: Math.ceil(tl.implicitWidth) + 20
                y: Math.max(0, Math.min(line.height - height, line.height - 10 - i * line.step - height / 2 + 1))
                opacity: line.over >= 0 ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                color: Qt.rgba(0.08, 0.09, 0.12, 0.92)
                Text { id: tl; anchors.centerIn: parent; text: win.text(parent.i); color: "white"; font.family: Theme.fontFamily; font.pixelSize: 12 }
            }
            MouseArea { id: tm; anchors.right: parent.right; width: 74; height: parent.height; hoverEnabled: true
                        onPressed: if (line.over >= 0) win.goTo(line.over); onPositionChanged: if (pressed && line.over >= 0) win.goTo(line.over) }
        }

        // ———— Fecha y botones ————
        Row {
            opacity: win.shown; visible: opacity > 0.01; anchors.horizontalCenter: deck.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 28; spacing: 18
            Pill { text: qsTr("Cancelar"); onClicked: win.closeRequested() }
            Item { width: 230; height: 34
                   Text { anchors.centerIn: parent; width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: win.text(win.at); color: "white"; font.family: Theme.fontFamily; font.pixelSize: 17; font.weight: Font.Bold } }
            Pill { text: Backup.restoring ? qsTr("Restaurando…") : qsTr("Restaurar"); primary: true; enabled: win.id !== "" && win.sel.length > 0 && !Backup.restoring; onClicked: win.restore() }
        }

        // ———— Sin disco, sin copias o sin configurar ————
        Column {
            opacity: 1 - win.shown; visible: opacity > 0.01; anchors.centerIn: parent; spacing: 10; width: 420
            Image { anchors.horizontalCenter: parent.horizontalCenter; width: 96; height: 96; sourceSize: Qt.size(96, 96); source: "qrc:/BCShell/apps/bc-backup.svg" }
            Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: "white"; font.family: Theme.fontFamily; font.pixelSize: 22; font.weight: Font.Bold
                   text: !Backup.configured ? qsTr("Guarda una copia de todo") : !Backup.present ? qsTr("Conecta «%1»").arg(Backup.diskName) : Backup.running ? qsTr("Haciendo la primera copia") : qsTr("Aún no hay copias") }
            Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: Qt.rgba(1, 1, 1, 0.75); font.family: Theme.fontFamily; font.pixelSize: 13
                   text: !Backup.configured ? qsTr("Elige un disco externo y BC OS copiará solo tus archivos y ajustes. Si borras o cambias algo sin querer, aquí podrás volver atrás.")
                       : !Backup.present ? (Backup.lastText !== "" ? qsTr("Última copia: %1").arg(Backup.lastText) : qsTr("Tus copias están en ese disco.")) : Backup.running ? Backup.summary : qsTr("La primera tarda más; después solo se copia lo que cambie.") }
            Item { width: 1; height: 6 }
            Rectangle { visible: Backup.present && Backup.running; anchors.horizontalCenter: parent.horizontalCenter; width: 280; height: 6; radius: 3; color: Qt.rgba(1, 1, 1, 0.18)
                        Rectangle { width: Math.max(6, parent.width * (Backup.state.pct || 0) / 100); height: 6; radius: 3; color: Theme.accent; Behavior on width { NumberAnimation { duration: Theme.tSlow; easing.type: Easing.OutCubic } } } }
            Pill { visible: !Backup.configured || (Backup.present && !Backup.running); anchors.horizontalCenter: parent.horizontalCenter; primary: true; text: Backup.configured ? qsTr("Hacer copia ahora") : qsTr("Elegir un disco…")
                   onClicked: { if (Backup.configured) Backup.start(); else { Launcher.run("bc-shell", ["--app", "settings", "--open", "copias"]); win.closeRequested() } } }
        }

        // Aviso breve
        Glassy {
            id: tip
            property string held: ""
            Connections { target: win; function onToastChanged() { if (win.toast !== "") tip.held = win.toast } }
            anchors.horizontalCenter: parent.horizontalCenter; y: 62; height: 32; radius: 16; width: Math.ceil(tt.implicitWidth) + 32; color: Qt.rgba(0.08, 0.09, 0.12, 0.94)
            opacity: win.toast !== "" ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
            Text { id: tt; anchors.centerIn: parent; text: tip.held; color: "white"; font.family: Theme.fontFamily; font.pixelSize: 13 }
        }
        Timer { id: toastT; interval: 3200; onTriggered: win.toast = "" }
    }
    component Pill: Rectangle {
        id: pi
        property string text
        property bool primary: false
        signal clicked()
        width: Math.max(104, pt.implicitWidth + 34); height: 34; radius: 17; opacity: enabled ? 1 : 0.4
        color: primary ? (pm.pressed ? Theme.accentSelected : Theme.accent) : pm.pressed ? Qt.rgba(1, 1, 1, 0.32) : pm.containsMouse ? Qt.rgba(1, 1, 1, 0.25) : Qt.rgba(1, 1, 1, 0.18)
        Behavior on color { ColorAnimation { duration: Theme.cFast } } Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        Text { id: pt; anchors.centerIn: parent; text: pi.text; color: "white"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: pi.primary ? Font.DemiBold : Font.Medium }
        MouseArea { id: pm; anchors.fill: parent; hoverEnabled: true; onClicked: pi.clicked() }
        KeyFocus { name: pi.text; onPress: pi.clicked() }
    }

    // ———— Vista rápida y teclado ————
    QuickLookCard {
        id: preview
        anchors.fill: parent; anchors.topMargin: -win.titlebarHeight; z: 60; visible: busy; topInset: 20
        function peek(it) { from = win.fromIcon.width > 0 ? win.fromIcon : Qt.rect(width / 2 - 24, height / 2 - 24, 48, 48); paths = [it.path]; index = 0; open = true }
        onCloseRequested: { open = false; keys.forceActiveFocus() }
    }
    Item {
        id: keys
        focus: true
        readonly property var shown: win.now ? (win.hidden ? win.now.items : win.now.items.filter(i => i.name[0] !== ".")) : []
        function cur() { return shown.findIndex(i => i.name === win.sel[win.sel.length - 1]) }
        function act() { const i = cur(); if (i >= 0) win.open(shown[i]) }
        function move(d) { if (!shown.length) return; const i = cur(); win.sel = [shown[Math.max(0, Math.min(shown.length - 1, i < 0 ? 0 : i + d))].name] }
        Keys.onPressed: (e) => {
            const ctrl = e.modifiers & (Qt.ControlModifier | Qt.MetaModifier), cols = Math.max(1, Math.floor((deck.cw - 22) / 118))
            e.accepted = true
            if (e.key === Qt.Key_Escape) { if (preview.open) preview.open = false; else win.closeRequested() }
            else if (e.key === Qt.Key_Space) { if (preview.open) preview.open = false; else { const i = cur(); if (i >= 0 && !shown[i].dir) preview.peek(shown[i]) } }
            else if (e.key === Qt.Key_PageUp || (ctrl && e.key === Qt.Key_Up)) win.goTo(win.at + 1)
            else if (e.key === Qt.Key_PageDown || (ctrl && e.key === Qt.Key_Down)) win.goTo(win.at - 1)
            else if (e.key === Qt.Key_End) win.goTo(0)
            else if (e.key === Qt.Key_Home) win.goTo(win.ids.length - 1)
            else if (e.key === Qt.Key_Backspace || (ctrl && e.key === Qt.Key_BracketLeft)) win.up()
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { if (ctrl) win.restore(); else act() }
            else if (ctrl && e.key === Qt.Key_A) win.sel = shown.map(i => i.name)
            else if (ctrl && e.key === Qt.Key_H) win.hidden = !win.hidden
            else if (e.key === Qt.Key_Left) move(-1); else if (e.key === Qt.Key_Right) move(1); else if (e.key === Qt.Key_Up) move(-cols); else if (e.key === Qt.Key_Down) move(cols)
            else e.accepted = false
        }
    }
    FileSheet {
        id: ask
        property var names: []
        anchors.fill: parent; topInset: win.titlebarHeight; z: 80; sheetW: 440
        title: names.length === 1 ? qsTr("Ahora hay otra versión de «%1»").arg(names[0]) : qsTr("Ahora hay otra versión de %1 elementos").arg(names.length)
        okText: qsTr("Sustituir"); extraText: qsTr("Conservar los dos")
        onAccepted: { open = false; Backup.restore(win.id, win.rel, win.sel, "sustituir") }
        onExtraClicked: { open = false; Backup.restore(win.id, win.rel, win.sel, "ambos") }
        onRejected: open = false
        Text { width: parent.width; wrapMode: Text.WordWrap; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13; text: qsTr("Si la sustituyes, la de ahora irá a la papelera.") }
    }
    FileSheet {
        id: all
        anchors.fill: parent; topInset: win.titlebarHeight; z: 80; sheetW: 440
        title: qsTr("¿Restaurar toda la carpeta personal?"); okText: qsTr("Restaurar todo")
        onAccepted: { open = false; Backup.restoreAll(win.id); win.say(qsTr("Restaurando… Puede tardar bastante")) }
        onRejected: open = false
        Text { width: parent.width; wrapMode: Text.WordWrap; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13
               text: qsTr("Volverá todo a como estaba: %1. Lo que hayas creado después se queda, y lo que se sustituya se guardará aparte en una carpeta.").arg(win.text(win.at)) }
    }
}
