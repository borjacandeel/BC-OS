import QtQuick
import QtQuick.Window
import BCShell

// Menú desplegable (barra, menús de app y contextuales) con material Liquid Glass.
// Golden Gate: pocos iconos, columna de marca (✓) a la izquierda, atajos con símbolos a la derecha
// y submenús que se abren al pasar el puntero.
Item {
    id: card
    property var items: []
    property bool sub: false
    property bool solid: false          // dentro de la ventana de una app: fondo casi opaco (el cristal enseñaría el escritorio)
    signal activated(string cmd)
    signal subShown(int top)            // se abre un submenú que rellena la app
    // Dentro de una app va al tamaño de la app, no al de la barra (en pantallas pequeñas salía con la letra a 9 px junto a textos
    // de 13), y solo se encoge si no cabe en la ventana
    readonly property real s: !solid ? Theme.s : Math.max(0.7, Math.min(1, room / natural))
    readonly property real room: Window.window ? Window.window.height - 2 * (Window.window.sh || 0) - (solid ? 12 : Math.round(20 * Theme.s)) : 800
    readonly property real natural: { let h = 2 * Theme.menuPad; for (const m of all) h += m.sep ? 11 : m.search ? 34 : Theme.menuItemH; return h }
    readonly property int itemH: Math.round(Theme.menuItemH * s)
    readonly property int pad: Math.round(Theme.menuPad * s)
    property int openSub: -1
    // Búsqueda del menú Ayuda: menús donde buscar ([{title, items}]) y texto escrito. Con texto, debajo del campo
    // salen las órdenes que coinciden con su ruta («Archivo ▸ Nueva carpeta»), como en macOS.
    property var searchMenus: []
    property string query: ""
    // Una app avisa de cambios con el menú abierto (rellena un submenú, enciende una opción): si las órdenes son las mismas, las
    // filas se quedan y solo se pone al día lo que cambia. Rehacerlas borraba lo resaltado y cerraba y abría el submenú
    function outline(list) { return (list || []).map(m => (m.sep ? "-" : m.search ? "?" : m.arrow !== undefined ? "^" + m.arrow : m.items !== undefined ? "›" + m.label : "=" + (m.label || "")).replace(/\n/g, " ")).join("\n") }
    property string known: ""
    onItemsChanged: { const o = outline(items); if (o === known && visible) return; known = o; query = ""; current = -1; openSub = -1; first = 0; roll.d = 0; quiet = true; glass.hurry(); if (glide && visible && opacity > 0.3) swapIn.restart() }
    // Barra de menús: al pasar al de al lado, el cuadro se desliza y cambia de tamaño y las órdenes nuevas aparecen encima
    property bool glide: false
    readonly property bool morph: glide && visible && opacity > 0.3
    Behavior on width { enabled: card.morph; NumberAnimation { id: aw; duration: Theme.tFast; easing: Theme.springSmooth } }
    Behavior on height { enabled: card.morph; NumberAnimation { id: ah; duration: Theme.tFast; easing: Theme.springSmooth } }
    NumberAnimation { id: swapIn; target: col; property: "opacity"; from: 0.4; to: 1; duration: Theme.tFast; easing.type: Easing.OutQuad }
    onVisibleChanged: { quiet = true; if (!visible) { current = -1; openSub = -1 } }
    // Una sola fila resaltada, venga del puntero o del teclado (cada fila miraba al puntero por su cuenta y a veces
    // quedaban dos azules al abrirse el menú)
    property int current: -1
    property Item subItem: null         // submenú abierto
    signal side(int d)                  // ← → sin submenú: la barra pasa al menú de al lado
    function usable(i) { const m = shown[i]; return !!m && !m.sep && !m.search && !m.arrow && !m.disabled }
    function pick(i) {
        aim.stop()
        if (!usable(i)) { current = -1; return }
        current = i; openSub = shown[i].items !== undefined ? i : -1
    }
    function rowAt(y) { const r = col.childAt(col.width / 2, y); return r && r.index !== undefined ? r.index : -1 }
    function trigger(i) { const r = rows.itemAt(i); if (r && usable(i)) r.go() }
    function step(from, d) { const n = shown.length; for (let k = 1, i = from; k <= n; k++) { i = (i + d + n) % n; if (usable(i)) return i } return -1 }
    // Teclado como en macOS: flechas, Inicio/Fin, Intro o espacio, → abre el submenú, ← lo cierra, y las letras saltan
    function press(e) {
        if (subItem && subItem.current >= 0) {
            if (e.key === Qt.Key_Left) { subItem.current = -1; return true }
            return subItem.press(e)
        }
        const from = current
        if (e.key === Qt.Key_Down) current = step(from < 0 ? shown.length - 1 : from, 1)
        else if (e.key === Qt.Key_Up) current = step(from < 0 ? 0 : from, -1)
        else if (e.key === Qt.Key_Home || e.key === Qt.Key_PageUp) current = step(shown.length - 1, 1)
        else if (e.key === Qt.Key_End || e.key === Qt.Key_PageDown) current = step(0, -1)
        else if (e.key === Qt.Key_Right && from >= 0 && shown[from].items !== undefined) { openSub = from; if (subItem) subItem.current = subItem.step(subItem.shown.length - 1, 1); return true }
        else if ((e.key === Qt.Key_Left || e.key === Qt.Key_Right) && !sub) { side(e.key === Qt.Key_Left ? -1 : 1); return true }
        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) {
            if (from < 0) return true
            if (shown[from].items !== undefined) { openSub = from; if (subItem) subItem.current = subItem.step(subItem.shown.length - 1, 1) } else trigger(from)
            return true
        }
        else if (/^[^\s\x00-\x1f]$/.test(e.text) && !(e.modifiers & (Qt.ControlModifier | Qt.MetaModifier | Qt.AltModifier))) {
            const n = shown.length, c = _norm(e.text)
            for (let k = 1; k <= n; k++) { const i = (Math.max(from, from < 0 ? -1 : from) + k + n) % n; if (usable(i) && _norm(shown[i].label).indexOf(c) === 0) { current = i; break } }
        }
        else return false
        if (openSub !== current) openSub = -1
        return true
    }
    Keys.onPressed: (e) => { if (press(e)) e.accepted = true }
    // Camino al submenú: yendo en diagonal hacia él se cruzan otras filas; un momento de margen para que no se cierre
    property point last: Qt.point(0, 0)
    property int over: -1               // fila que tiene el puntero encima
    // Al abrirse, el puntero quieto no cuenta: manda lo ya elegido hasta que se mueva de verdad
    property bool quiet: true
    property point still: Qt.point(-1, -1)
    function moved(s) {
        if (!quiet) return true
        if (still.x < 0) { still = Qt.point(s.x, s.y); return false }
        if (Math.abs(s.x - still.x) + Math.abs(s.y - still.y) < 2) return false
        quiet = false; return true
    }
    onQuietChanged: if (quiet) still = Qt.point(-1, -1)
    function hover(p) {
        const i = rowAt(p.y), dx = p.x - last.x, dy = p.y - last.y
        last = Qt.point(p.x, p.y)
        const toward = subItem ? (subItem.parent.shift.x < 0 ? -dx : dx) : 0
        if (openSub >= 0 && i !== openSub && toward > Math.abs(dy) * 0.4) { aim.restart(); return }
        if (openSub >= 0 && aim.running && toward >= 0) return
        if (openSub >= 0 && !usable(i)) return
        pick(i)
    }
    Timer { id: aim; interval: 260; onTriggered: if (card.over >= 0) card.pick(card.over) }
    function _norm(x) { const t = (x || "").toLowerCase(); try { return t.normalize("NFD").replace(/[\u0300-\u036f]/g, "") } catch (e) { return t } }
    readonly property var hits: {
        const q = _norm(query.trim()), out = []
        if (q === "") return out
        const walk = (list, path) => {
            for (const it of list || []) {
                if (!it || it.sep || it.search) continue
                if (it.items) walk(it.items, path + it.label + " ▸ ")
                else if (it.cmd && !it.disabled && _norm(it.label).indexOf(q) >= 0 && out.length < 10) out.push({ label: path + it.label, cmd: it.cmd, key: it.key })
            }
        }
        for (const m of searchMenus) if (m && m.title !== qsTr("Ayuda")) walk(m.items, m.title + " ▸ ")
        return out
    }
    readonly property int hotIndex: query.trim() !== "" && hits.length ? 2 : -1     // Intro abre el primer resultado: se resalta
    // Si no caben todas (menús largos de una app), flechas arriba y abajo que lo desplazan al ponerse encima, como en macOS
    property int first: 0
    readonly property int fit: { if (solid) return all.length; let h = 2 * pad, n = 0; for (const m of all) { h += m.sep ? Math.round(11 * s) : itemH; if (h > room) break; ++n } return n >= all.length ? n : Math.max(3, n - 2) }
    readonly property bool tall: fit < all.length
    onTallChanged: if (!tall) first = 0
    function scroll(d) { const f = Math.max(0, Math.min(all.length - fit, first + d)); if (f === first) { roll.d = 0; return } first = f; current = -1; openSub = -1 }
    readonly property var shown: !tall ? all : [{ arrow: -1, disabled: first === 0 }].concat(all.slice(first, first + fit), [{ arrow: 1, disabled: first + fit >= all.length }])
    function cut(o) { return o === "" ? [] : o.split("\n") }
    readonly property string shape: outline(shown)
    readonly property var lines: cut(shape)
    Timer { id: roll; property int d: 0; interval: 55; repeat: true; running: d !== 0; onTriggered: card.scroll(d) }
    WheelHandler { enabled: card.tall; onWheel: (e) => card.scroll(e.angleDelta.y > 0 ? -2 : 2) }
    readonly property var all: query.trim() === "" ? items
        : items.slice(0, 1).concat(hits.length ? [{ sep: true }].concat(hits) : [{ label: qsTr("Sin resultados"), disabled: true }])
    width: Math.max(Math.round(230 * s), Math.ceil(measure.width))
    height: col.height + pad * 2
    transformOrigin: Item.TopLeft

    // Atajos como en macOS: Ctrl→⌃, Mayús→⇧, Alt→⌥, Súper→⌘
    function glyphs(k) {
        if (!k) return ""
        // Orden de macOS: ⌃ ⌥ ⇧ ⌘ y la tecla
        const parts = k.split("+"), key = parts.pop()
        let mods = parts.join("+")
        // ⌘ como en macOS: Súper+letra llega a la app como Ctrl+letra (el compositor lo traduce), así que los atajos de
        // las apps («Ctrl+C») se muestran y se pulsan con ⌘. Ctrl con flechas o cifras sigue siendo ⌃ (escritorios).
        if (mods.indexOf("Súper") < 0 && /^Ctrl/.test(mods) && /^([A-Za-zÑñ]|,|\.|\+|-|=)$/.test(key))
            mods = mods.replace("Ctrl", "Súper")
        const order = [["Ctrl", "⌃"], ["Alt", "⌥"], ["Mayús", "⇧"], ["Súper", "⌘"]]
        let out = ""
        for (const m of order) if (mods.indexOf(m[0]) >= 0) out += m[1]
        return out + key.replace("Espacio", "␣").replace("Intro", "↩").replace("Supr", "⌦").replace("Tab", "⇥").replace("Retroceso", "⌫").replace("Esc", "⎋")
    }
    // Ancho según el elemento más largo
    Row {
        id: measure; visible: false
        Repeater { model: card.cut(card.outline(card.all))       // todas, también las que asoman al desplazarlo: así no cambia de ancho
                   Text { required property int index; readonly property var it: card.all[index] || ({})
                          text: (it.dot ? "      " : "") + (it.label || "") + "        " + card.glyphs(it.key); font.family: Theme.font; font.pixelSize: Math.round(13 * card.s) } }
        width: { let w = 0; for (let i = 0; i < children.length; ++i) w = Math.max(w, children[i].implicitWidth || 0); return w + Math.round(56 * card.s) }
    }

    Glass { id: glass; visible: !card.solid; anchors.fill: parent; radius: Math.round(Theme.menuRadius * card.s); tintBoost: 0.55 }
    Rectangle { visible: card.solid; x: -5; y: 2; width: parent.width + 10; height: parent.height + 8; radius: 19; color: Qt.rgba(0, 0, 0, Theme.mix(0.16, 0.05)) }
    Rectangle { visible: card.solid; x: -1; y: 1; width: parent.width + 2; height: parent.height + 3; radius: 16; color: Qt.rgba(0, 0, 0, Theme.mix(0.28, 0.09)) }
    Rectangle { visible: card.solid; anchors.fill: parent; radius: 15; color: Theme.tone("#2A2A2D", "#FAFAFB"); border.width: 1; border.color: Theme.tone(Qt.rgba(1, 1, 1, 0.16), Qt.rgba(0, 0, 0, 0.12)) }

    Item {
      x: card.pad; y: card.pad; width: card.width - card.pad * 2; height: card.height - card.pad
      clip: aw.running || ah.running        // solo mientras cambia de tamaño (los submenús salen del cuadro)
      Column {
        id: col
        width: parent.width
        Repeater {
            id: rows
            model: card.lines
            Item {
                id: row
                required property int index
                readonly property var modelData: card.shown[index] || ({})
                readonly property bool hasSub: modelData.items !== undefined
                function go() { if (hasSub) card.openSub = index; else if (modelData.cmd && !blinkA.running) { if (Theme.reduced) card.activated(modelData.cmd); else blinkA.start() } }
                width: col.width
                height: modelData.sep ? Math.round(11 * card.s) : modelData.search ? Math.round(34 * card.s) : card.itemH
                // Campo de búsqueda (menú Ayuda)
                Rectangle {
                    visible: row.modelData.search === true
                    anchors.fill: parent; anchors.margins: Math.round(3 * card.s)
                    radius: height / 2
                    color: Theme.tone(Qt.rgba(1, 1, 1, 0.10), Qt.rgba(0, 0, 0, 0.06))
                    border.width: hf.activeFocus ? 2 : 0; border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.6)
                    Icon { x: Math.round(9 * card.s); anchors.verticalCenter: parent.verticalCenter; name: Icons.search; size: Math.round(14 * card.s); color: Theme.labelSecondary }
                    TextInput {
                        id: hf
                        cursorDelegate: TextCursor {}
                        x: Math.round(30 * card.s); width: parent.width - x - Math.round(10 * card.s); anchors.verticalCenter: parent.verticalCenter
                        color: Theme.label; selectionColor: Theme.selection; selectedTextColor: color; clip: true
                        font.family: Theme.font; font.pixelSize: Math.round(13 * card.s)
                        enabled: row.modelData.search === true
                        text: card.query
                        onTextEdited: card.query = text
                        Component.onCompleted: if (row.modelData.search) forceActiveFocus()
                        Keys.onEscapePressed: UiState.closePopups()
                        Keys.onReturnPressed: if (card.current >= 0) card.trigger(card.current); else if (card.hits.length) card.activated(card.hits[0].cmd)
                        Keys.onLeftPressed: (e) => { if (text === "") card.side(-1); else e.accepted = false }
                        Keys.onRightPressed: (e) => { if (text === "") card.side(1); else e.accepted = false }
                        FieldHint { x: 2; text: qsTr("Buscar"); color: Theme.hint; font: parent.font }
                    }
                }
                Line {
                    visible: row.modelData.sep === true
                    anchors.verticalCenter: parent.verticalCenter
                    x: Math.round(12 * card.s); width: parent.width - Math.round(24 * card.s); color: Theme.separator
                }
                Item {
                    visible: row.modelData.arrow !== undefined
                    anchors.fill: parent
                    opacity: row.modelData.disabled ? 0.25 : 0.8
                    Icon { anchors.centerIn: parent; name: row.modelData.arrow < 0 ? "pan-up-symbolic" : "pan-down-symbolic"; size: Math.round(14 * card.s); color: Theme.label }
                    MouseArea { anchors.fill: parent; enabled: parent.visible; hoverEnabled: true
                                onContainsMouseChanged: roll.d = containsMouse && !row.modelData.disabled ? row.modelData.arrow : 0
                                onClicked: card.scroll(row.modelData.arrow * card.fit) }
                }
                Rectangle {
                    visible: !row.modelData.sep && !row.modelData.search && row.modelData.arrow === undefined
                    anchors.fill: parent
                    radius: Math.round(8 * card.s)
                    readonly property bool hot: (card.current === row.index || card.openSub === row.index || card.hotIndex === row.index || blinkA.running) && !(blinkA.running && blinkA.off) && !row.modelData.disabled
                    color: hot ? Theme.selection : Theme.off(Theme.selection); Behavior on color { ColorAnimation { duration: Theme.cMenu } }
                    readonly property color ink: hot ? "#FFFFFF" : Theme.label
                    opacity: row.modelData.disabled ? 0.38 : 1
                    Text { x: Math.round(7 * card.s); anchors.verticalCenter: parent.verticalCenter; text: row.modelData.checked ? "✓" : ""
                           color: parent.ink; font.family: Theme.font; font.pixelSize: Math.round(12 * card.s); font.weight: Font.DemiBold }
                    Loader { active: !!row.modelData.dot; x: Math.round(23 * card.s); anchors.verticalCenter: parent.verticalCenter       // color de la opción (calendarios, listas)
                             sourceComponent: Rectangle { width: Math.round(11 * card.s); height: width; radius: width / 2; color: row.modelData.dot } }
                    Text { x: Math.round((row.modelData.dot ? 41 : 22) * card.s); anchors.verticalCenter: parent.verticalCenter; text: row.modelData.label || ""
                           color: parent.ink; font.family: Theme.font; font.pixelSize: Math.round(13 * card.s); font.letterSpacing: Theme.letterSpacing }
                    Text { anchors.right: parent.right; anchors.rightMargin: Math.round(9 * card.s); anchors.verticalCenter: parent.verticalCenter
                           text: row.hasSub ? "›" : card.glyphs(row.modelData.key)
                           color: row.hasSub ? parent.ink : Qt.rgba(parent.ink.r, parent.ink.g, parent.ink.b, parent.hot ? 0.8 : 0.5)
                           font.family: Theme.font; font.pixelSize: Math.round((row.hasSub ? 16 : 13) * card.s) }
                    MouseArea {
                        id: ia
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: !row.modelData.disabled
                        function follow() {
                            card.over = row.index
                            if (card.moved(mapToItem(null, mouseX, mouseY))) card.hover(mapToItem(col, mouseX, mouseY))
                        }
                        onPositionChanged: follow()
                        onContainsMouseChanged: if (containsMouse) follow(); else {
                            if (card.over === row.index) card.over = -1
                            if (!card.quiet && card.openSub < 0 && card.current === row.index) card.current = -1
                        }
                        onClicked: row.go()
                    }
                    // Lo elegido parpadea una vez antes de cerrarse el menú, como en macOS
                    SequentialAnimation {
                        id: blinkA
                        property bool off: false
                        PropertyAction { target: blinkA; property: "off"; value: true } PauseAnimation { duration: 55 }
                        PropertyAction { target: blinkA; property: "off"; value: false } PauseAnimation { duration: 65 }
                        onFinished: card.activated(row.modelData.cmd)
                    }
                }
                Loader {
                    id: subL
                    // Entra y sale con un fundido; mientras se apaga ya no responde
                    // A mano y no con un enlace: al abrirse puede pedir cerrarse (el puntero ya va por otra fila), y un enlace que se
                    // cambia mientras se calcula se queda con el valor viejo, con el submenú abierto
                    property bool on: false
                    function sync() { on = row.hasSub && card.openSub === row.index; if (on) active = true; else tidy.restart() }
                    Timer { id: tidy; interval: 0; onTriggered: if (!subL.on && subL.opacity === 0) subL.active = false }
                    Component.onCompleted: sync()
                    Connections { target: card; function onOpenSubChanged() { subL.sync() } }
                    Connections { target: row; function onIndexChanged() { subL.sync() } function onHasSubChanged() { subL.sync() } }
                    active: false; onOpacityChanged: if (!on && opacity === 0) tidy.restart()
                    enabled: on
                    opacity: on && status === Loader.Ready ? 1 : 0
                    Behavior on opacity { id: bh1; NumberAnimation { duration: Theme.d(bh1.targetValue === 1 ? Theme.durMenuOpen : Theme.durMenuClose); easing.type: Easing.OutQuad } }
                    onOnChanged: { if (on) { if (item) { item.current = -1; card.subItem = item } } else if (card.subItem === item) card.subItem = null }
                    // A la derecha y a la altura de su fila; si no cabe en la pantalla, a la izquierda y más arriba (como macOS)
                    property point shift: Qt.point(0, 0)
                    x: row.width + card.pad - Math.round(2 * card.s) + shift.x; y: -card.pad + shift.y
                    readonly property real itemH: item ? item.height : 0       // el alto final llega después de cargar las filas
                    readonly property real itemW: item ? item.width : 0
                    onItemHChanged: fit()
                    onItemWChanged: fit()
                    function fit() {
                        const w = Window.window; if (!item || !w) return
                        const p = row.mapToItem(null, row.width + card.pad, -card.pad)
                        shift = Qt.point(p.x + item.width > w.width - 4 ? -(row.width + 2 * card.pad + item.width - Math.round(4 * card.s)) : 0,
                                         Math.min(0, w.height - Math.round(8 * card.s) - p.y - item.height))
                    }
                    z: 10
                    source: "MenuPopup.qml"     // submenú (Loader por URL: un componente no puede instanciarse a sí mismo)
                    onLoaded: { if (on) card.subItem = item; item.sub = true; item.solid = card.solid; item.items = Qt.binding(() => row.modelData.items || []); item.activated.connect((c) => card.activated(c)); item.subShown.connect((t) => card.subShown(t))
                                 if (on && row.modelData.top !== undefined) card.subShown(row.modelData.top) }
                }
            }
        }
      }
    }
}
