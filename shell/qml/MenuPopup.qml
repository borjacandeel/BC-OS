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
    readonly property real s: Theme.s
    readonly property int itemH: Math.round(Theme.menuItemH * s)
    readonly property int pad: Math.round(Theme.menuPad * s)
    property int openSub: -1
    // Búsqueda del menú Ayuda: menús donde buscar ([{title, items}]) y texto escrito. Con texto, debajo del campo
    // salen las órdenes que coinciden con su ruta («Archivo ▸ Nueva carpeta»), como en macOS.
    property var searchMenus: []
    property string query: ""
    onItemsChanged: query = ""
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
    readonly property var shown: query.trim() === "" ? items
        : items.slice(0, 1).concat(hits.length ? [{ sep: true }].concat(hits) : [{ label: qsTr("Sin resultados"), disabled: true }])
    width: Math.max(Math.round(230 * s), measure.width)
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
        Repeater { model: card.shown
                   Text { text: (modelData.label || "") + "        " + card.glyphs(modelData.key); font.family: Theme.font; font.pixelSize: Math.round(13 * card.s) } }
        width: { let w = 0; for (let i = 0; i < children.length; ++i) w = Math.max(w, children[i].implicitWidth || 0); return w + Math.round(56 * card.s) }
    }

    Glass { visible: !card.solid; anchors.fill: parent; radius: Math.round(Theme.menuRadius * card.s); tintBoost: 0.55 }
    Rectangle { visible: card.solid; x: -5; y: 2; width: parent.width + 10; height: parent.height + 8; radius: 19; color: Qt.rgba(0, 0, 0, Theme.dark ? 0.16 : 0.05) }
    Rectangle { visible: card.solid; x: -1; y: 1; width: parent.width + 2; height: parent.height + 3; radius: 16; color: Qt.rgba(0, 0, 0, Theme.dark ? 0.28 : 0.09) }
    Rectangle { visible: card.solid; anchors.fill: parent; radius: 15; color: Theme.dark ? "#2A2A2D" : "#FAFAFB"; border.width: 1; border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.12) }

    Column {
        id: col
        x: card.pad; y: card.pad
        width: parent.width - card.pad * 2
        Repeater {
            model: card.shown
            Item {
                id: row
                required property var modelData
                required property int index
                readonly property bool hasSub: modelData.items !== undefined
                width: col.width
                height: modelData.sep ? Math.round(11 * card.s) : modelData.search ? Math.round(34 * card.s) : card.itemH
                // Campo de búsqueda (menú Ayuda)
                Rectangle {
                    visible: row.modelData.search === true
                    anchors.fill: parent; anchors.margins: Math.round(3 * card.s)
                    radius: height / 2
                    color: Theme.dark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.06)
                    border.width: hf.activeFocus ? 2 : 0; border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.6)
                    Icon { x: Math.round(9 * card.s); anchors.verticalCenter: parent.verticalCenter; name: Icons.search; size: Math.round(14 * card.s); color: Theme.labelSecondary }
                    TextInput {
                        id: hf
                        cursorDelegate: TextCursor {}
                        x: Math.round(30 * card.s); width: parent.width - x - Math.round(10 * card.s); anchors.verticalCenter: parent.verticalCenter
                        color: Theme.label; selectionColor: Theme.selection; clip: true
                        font.family: Theme.font; font.pixelSize: Math.round(13 * card.s)
                        enabled: row.modelData.search === true
                        text: card.query
                        onTextEdited: card.query = text
                        Component.onCompleted: if (row.modelData.search) forceActiveFocus()
                        Keys.onEscapePressed: UiState.closePopups()
                        Keys.onReturnPressed: if (card.hits.length) card.activated(card.hits[0].cmd)
                        Text { x: 2; visible: !parent.text; text: qsTr("Buscar"); color: Theme.labelTertiary; font: parent.font }
                    }
                }
                Rectangle {
                    visible: row.modelData.sep === true
                    anchors.verticalCenter: parent.verticalCenter
                    x: Math.round(12 * card.s); width: parent.width - Math.round(24 * card.s); height: 1; color: Theme.separator
                }
                Rectangle {
                    visible: !row.modelData.sep && !row.modelData.search
                    anchors.fill: parent
                    radius: Math.round(8 * card.s)
                    readonly property bool hot: (ia.containsMouse || card.openSub === row.index || card.hotIndex === row.index || blinkA.running) && !(blinkA.running && blinkA.off) && !row.modelData.disabled
                    color: hot ? Theme.selection : "transparent"
                    readonly property color ink: hot ? "#FFFFFF" : Theme.label
                    opacity: row.modelData.disabled ? 0.38 : 1
                    Text { x: Math.round(7 * card.s); anchors.verticalCenter: parent.verticalCenter; text: row.modelData.checked ? "✓" : ""
                           color: parent.ink; font.family: Theme.font; font.pixelSize: Math.round(12 * card.s); font.weight: Font.DemiBold }
                    Text { x: Math.round(22 * card.s); anchors.verticalCenter: parent.verticalCenter; text: row.modelData.label || ""
                           color: parent.ink; font.family: Theme.font; font.pixelSize: Math.round(13 * card.s); font.letterSpacing: Theme.letterSpacing }
                    Text { anchors.right: parent.right; anchors.rightMargin: Math.round(9 * card.s); anchors.verticalCenter: parent.verticalCenter
                           text: row.hasSub ? "›" : card.glyphs(row.modelData.key)
                           color: row.hasSub ? parent.ink : Qt.rgba(parent.ink.r, parent.ink.g, parent.ink.b, 0.5)
                           font.family: Theme.font; font.pixelSize: Math.round((row.hasSub ? 16 : 13) * card.s) }
                    MouseArea {
                        id: ia
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: !row.modelData.disabled
                        onContainsMouseChanged: if (containsMouse) card.openSub = row.hasSub ? row.index : -1
                        onClicked: { if (row.hasSub) card.openSub = row.index; else if (row.modelData.cmd && !blinkA.running) { if (Theme.reduced) card.activated(row.modelData.cmd); else blinkA.start() } }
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
                    active: row.hasSub && card.openSub === row.index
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
                    onLoaded: { item.sub = true; item.items = row.modelData.items; item.activated.connect((c) => card.activated(c)) }
                }
            }
        }
    }
}
