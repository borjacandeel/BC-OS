import QtQuick
import BCShell

// Aplicaciones (segundo icono del Dock / F4) con las medidas de macOS 27 (docs/escritorio/REFERENCIA-MACOS27.md):
// flota sobre el escritorio, que sigue nítido detrás. Buscador en cápsula de 520×86 y, a 11, panel de 843×519 con las
// categorías, una fila de sugerencias, la línea y todas las apps en 7 columnas (iconos de 60) con desplazamiento
// vertical continuo. «···»: cuadrícula o lista, y mostrar sugerencias.
Item {
    id: lp
    anchors.fill: parent
    // Escala de la interfaz, reducida si la pantalla es pequeña (que el panel quepa entero sin tapar el Dock)
    readonly property real s: Math.min(Theme.s, (width - 40) / 843, (height - 170) / 616)
    function px(v) { return Math.round(v * s) }
    property var all: []
    property string cat: ""
    readonly property var apps: cat === "" ? all : all.filter(a => a.category === cat)
    // Categoría, lista o cuadrícula, sugerencias y pasar a buscar: lo pedido (pick, Ajustes, el buscador) cambia al momento;
    // lo que se ve (cat, list, sug, q), a mitad de un fundido. Mientras se escribe, cada icono va a su nuevo sitio
    property string pick: ""
    property bool list: false
    property bool sug: true
    property string q: ""
    property bool applying: false             // todo a la vez: la cuadrícula cambia una sola vez
    function apply() { applying = true; cat = pick; list = Settings.appsAsList; sug = Settings.appsSuggestions; q = field.text; all = Apps.search(q); applying = false; grid.home() }
    function change() { if (visible) gridSw.run(0); else apply() }
    function settle() { if (gridSw.leaving) { gridSw.end(); apply() } }        // Intro o flechas a mitad: ya
    Swap { id: gridSw; target: grid; onSwap: lp.apply() }
    Keyed { id: kg; list: lp.items; key: "key"; view: grid; hold: lp.applying; scope: () => lp.cat + "|" + lp.list + "|" + lp.flat }
    readonly property int cols: list ? 1 : 7
    property var suggested: []
    readonly property bool showSuggested: !flat && sug && suggested.length > 0
                                          && items.length > cols * 4      // con todas a la vista, la fila solo repetiría iconos
    property int selected: -1             // elegida con el teclado (o la primera, al buscar)
    function openItem(it, origin) {
        if (!it) return
        if (it.kind === "folder") openFolderAt(it.index, origin)
        else launch(it.app.id, it.app.name)
    }
    function move(d) {
        settle()
        if (!items.length) return
        selected = selected < 0 ? 0 : Math.max(0, Math.min(items.length - 1, selected + d))
        if (selected < cols) grid.home(); else { grid.fresh = false; grid.positionViewAtIndex(selected, GridView.Contain) }
    }
    // ---- Carpetas (como el Launchpad de macOS) ----------------------------------------------------------------
    // Arrastrar una app sobre otra crea una carpeta; sobre una carpeta, la añade; fuera de la carpeta abierta, la saca.
    // Se guardan en Ajustes (carpetasApps). Con búsqueda o categoría, la lista es plana.
    readonly property var cats: [ { k: "utilidades", t: qsTr("Utilidades") }, { k: "productividad", t: qsTr("Productividad y finanzas") },
                                  { k: "desarrollo", t: qsTr("Herramientas para desarrolladores") }, { k: "social", t: qsTr("Social") },
                                  { k: "entretenimiento", t: qsTr("Entretenimiento") }, { k: "informacion", t: qsTr("Información y lectura") },
                                  { k: "creatividad", t: qsTr("Creatividad") }, { k: "juegos", t: qsTr("Juegos") } ]
    function catName(k) { const c = cats.find(c => c.k === k); return c ? c.t : "" }
    readonly property var folders: { try { const f = JSON.parse(Settings.launchpadFolders || "[]"); return Array.isArray(f) ? f : [] } catch (e) { return [] } }
    readonly property bool flat: q !== "" || cat !== ""
    readonly property var byId: { const m = {}; for (const a of all) m[a.id] = a; return m }
    readonly property var items: {
        if (flat) return apps.map(a => ({ kind: "app", key: a.id, app: a, name: a.name }))
        const inF = {}, out = []
        folders.forEach((f, i) => {
            const fa = (f.apps || []).map(id => byId[id]).filter(a => a !== undefined)
            for (const a of fa) inF[a.id] = true
            if (fa.length) out.push({ kind: "folder", key: "carpeta:" + fa[0].id, index: i, name: f.name || qsTr("Carpeta"), apps: fa })
        })
        for (const a of all) if (!inF[a.id]) out.push({ kind: "app", key: a.id, app: a, name: a.name })
        return out.sort((x, y) => x.name.localeCompare(y.name))
    }
    // Una carpeta con una sola app desaparece (la app vuelve a la cuadrícula), como en macOS
    function saveFolders(list) { grid.swapping = true; Settings.launchpadFolders = JSON.stringify(list.filter(f => (f.apps || []).length > 1)) }
    function withoutApp(list, id) { return list.map(f => ({ name: f.name, apps: (f.apps || []).filter(x => x !== id) })) }
    // Arrastre
    property var dragApp: null            // app que se arrastra
    property point dragPos: Qt.point(0, 0)
    property var hoverTarget: null        // elemento (app o carpeta) bajo el puntero
    property int dragFromFolder: -1
    function startDrag(app, fromFolder) { dragApp = app; dragFromFolder = fromFolder; hoverTarget = null; keepEditing = editing; editing = true }
    property bool keepEditing: false      // arrastrar sin estar en modo edición no lo deja puesto al soltar
    function endDrag() {
        const app = dragApp, t = hoverTarget
        dragApp = null; hoverTarget = null; editing = keepEditing
        if (!app) return
        let list = folders.map(f => ({ name: f.name, apps: (f.apps || []).slice() }))
        if (t && t.kind === "folder") {
            list = withoutApp(list, app.id); list[t.index].apps.push(app.id)
        } else if (t && t.kind === "app" && t.app.id !== app.id) {
            list = withoutApp(list, app.id)
            list.push({ name: catName(t.app.category) || qsTr("Carpeta"), apps: [t.app.id, app.id] })
        } else if (dragFromFolder >= 0 && !folderPanel.containsPoint(dragPos)) {
            list = withoutApp(list, app.id)          // soltada fuera de la carpeta abierta: sale de ella
        } else return
        saveFolders(list)
        if (openFolder >= 0 && !(list[openFolder] && list[openFolder].apps.length > 1)) closeFolder()
    }
    // Carpeta abierta (índice en «folders»), con zoom desde su icono
    property int openFolder: -1
    property point folderOrigin: Qt.point(0, 0)
    readonly property var openFolderApps: openFolder >= 0 && folders[openFolder] ? (folders[openFolder].apps || []).map(id => byId[id]).filter(a => a !== undefined) : []
    function openFolderAt(i, origin) { folderOrigin = origin; openFolder = i; folderAnim.from = 0; folderAnim.to = 1; folderAnim.restart() }
    function closeFolder() { if (openFolder < 0) return; folderAnim.from = folderT; folderAnim.to = 0; folderAnim.restart() }
    property real folderT: 0
    NumberAnimation { id: folderAnim; target: lp; property: "folderT"; duration: Theme.tSlow; easing: Theme.springSmooth
                      onFinished: if (lp.folderT === 0) lp.openFolder = -1 }
    function renameFolder(i, name) {
        const list = folders.map(f => ({ name: f.name, apps: (f.apps || []).slice() }))
        if (!list[i]) return
        list[i].name = name.trim() || list[i].name; saveFolders(list)
    }
    function demoSearch(t) { field.text = t }     // capturas
    signal launch(string id, string name)
    signal done()
    function reset() { editing = false; removing = null; openFolder = -1; folderT = 0; dragApp = null; gridSw.end(); q = ""; field.text = ""; cat = pick = ""; list = Settings.appsAsList; sug = Settings.appsSuggestions; more = false; selected = -1; all = Apps.search(""); suggested = Apps.suggestions(7); grid.home(); chipsFlick.contentX = 0; field.forceActiveFocus() }
    property bool more: false              // menú «···»
    // Mantener pulsado un icono: los iconos tiemblan y las apps Flatpak muestran ✕ para borrarlas (como las de la App
    // Store en macOS). Clic fuera o Esc: termina.
    property bool editing: false
    property var removing: null
    Keys.onEscapePressed: { if (more) more = false; else if (removing) removing = null; else if (openFolder >= 0) closeFolder(); else if (editing) editing = false; else done() }
    function removeApp(a) {
        removing = null
        const id = a.id.replace(/\.desktop$/, "")
        Launcher.run("flatpak", ["uninstall", "-y", "--noninteractive", id])
        grid.swapping = true
        all = all.filter(x => x.id !== a.id)
        reloadSoon.restart()
    }
    Timer { id: reloadSoon; interval: 6000; onTriggered: { Apps.reload(); lp.all = Apps.search(field.text) } }

    // Clic fuera: se cierra (el escritorio se ve detrás, nítido); en modo edición, solo termina la edición
    MouseArea { anchors.fill: parent; onClicked: { if (lp.editing) { lp.editing = false; lp.removing = null } else lp.done() } }

    property real zoom: 1
    // Por software no se escala (repintar todo reescalado cada fotograma va a golpes): solo el fundido
    onVisibleChanged: if (visible) { zoomOut.stop(); if (Render.software) zoom = 1; else { zoom = 0.94; zoomIn.restart() } }
    NumberAnimation { id: zoomIn; target: lp; property: "zoom"; to: 1; duration: Theme.d(Theme.durLaunchpad); easing: Theme.springSmooth }
    function leave() { more = false; zoomIn.stop(); if (!Render.software) zoomOut.restart() }
    NumberAnimation { id: zoomOut; target: lp; property: "zoom"; to: 0.96; duration: Theme.tBase; easing: Theme.springSmooth }

    // Una app (o carpeta) de la cuadrícula: icono de 60 y nombre; en lista, icono de 28, nombre y categoría
    component AppCell: Item {
        id: cell
        property var entry: null
        property int pos: 0
        property bool suggestion: false
        readonly property bool row: lp.list && !suggestion
        readonly property bool isFolder: entry !== null && entry.kind === "folder"
        readonly property var app: entry !== null && !isFolder ? entry.app : null
        readonly property bool current: !suggestion && pos >= 0 && lp.selected === pos
        readonly property bool shaking: lp.editing && !Theme.reduced && !dropHere && !suggestion && !row
        // Destino del arrastre: el puntero está sobre el icono (no sobre el hueco)
        readonly property bool dropHere: lp.dragApp !== null && !suggestion && entry !== null && !(app !== null && app.id === lp.dragApp.id)
                                         && lp.openFolder < 0 && ic.contains(ic.mapFromItem(lp, lp.dragPos.x, lp.dragPos.y))
        onDropHereChanged: { if (dropHere) lp.hoverTarget = entry; else if (lp.hoverTarget === entry) lp.hoverTarget = null }
        // Temblor de macOS: giro leve alterno, desfasado entre iconos vecinos
        SequentialAnimation on rotation {
            running: cell.shaking; loops: Animation.Infinite
            NumberAnimation { to: cell.pos % 2 ? 1.6 : -1.6; duration: 110; easing.type: Easing.InOutSine }
            NumberAnimation { to: cell.pos % 2 ? -1.6 : 1.6; duration: 110; easing.type: Easing.InOutSine }
        }
        onShakingChanged: if (!shaking) calm.restart(); else calm.stop()
        NumberAnimation { id: calm; target: cell; property: "rotation"; to: 0; duration: Theme.tPress }
        // Elegida con el teclado
        Rectangle {
            opacity: cell.current ? 1 : 0; visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Theme.tPress } }
            x: cell.row ? 0 : Math.round((cell.width - width) / 2); y: cell.row ? 0 : -px(5)
            width: cell.row ? cell.width : px(100); height: cell.row ? cell.height : px(97); radius: px(cell.row ? 8 : 16)
            color: Theme.tone(Qt.rgba(1, 1, 1, 0.16), Qt.rgba(0, 0, 0, 0.09))
        }
        // Al pasar una app por encima, aparece el fondo de carpeta (como macOS). Lo que casi nunca se ve (este fondo, la
        // cuadrícula de carpeta, ✕, icono vivo) solo se crea si hace falta: abrir con 35 apps lo creaba todo 35 veces
        Loader { active: lp.dragApp !== null; anchors.centerIn: ic; sourceComponent: Rectangle {
            visible: opacity > 0
            width: ic.width + px(12); height: width; radius: px(18)
            color: Theme.tone(Qt.rgba(1, 1, 1, 0.22), Qt.rgba(0, 0, 0, 0.10))
            opacity: cell.dropHere && !cell.isFolder ? 1 : 0; scale: cell.dropHere ? 1.12 : 0.9
            Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
            Behavior on scale { NumberAnimation { duration: Theme.tBase; easing: Theme.springSnappy } }
        } }
        Item {
            id: ic
            x: cell.row ? px(10) : Math.round((cell.width - width) / 2); y: cell.row ? Math.round((cell.height - height) / 2) : px(1)
            width: px(cell.row ? 28 : 60); height: width
            opacity: lp.dragApp !== null && cell.app !== null && cell.app.id === lp.dragApp.id ? 0.25 : (am.pressed && !lp.editing ? 0.6 : 1)
            scale: cell.dropHere ? (cell.isFolder ? 1.14 : 0.86) : 1
            Behavior on scale { NumberAnimation { duration: Theme.d(Theme.durHover); easing: Theme.springSmooth } }
            Behavior on opacity { NumberAnimation { duration: Theme.tPress } }
            // Al tamaño exacto en pantalla: sin reescalar en cada fotograma del desplazamiento
            Image {
                visible: !cell.isFolder && !live.active; anchors.centerIn: parent; asynchronous: true
                // Los iconos traen su margen dentro: algo más grande para que el dibujo mida los 60
                width: px(cell.row ? 32 : 68); height: width
                sourceSize: Qt.size(width, height)
                source: cell.app === null ? "" : (cell.app.iconPath ? Theme.app(cell.app.iconPath)
                        : (Theme.app(":/BCShell/apps/application-default.svg")))
            }
            Loader { id: live; anchors.centerIn: parent; width: px(cell.row ? 32 : 68); height: width
                     active: cell.app !== null && !cell.isFolder && /^bc-(calendar|clock)(\.desktop)?$/.test(cell.app.id)
                     sourceComponent: LiveIcon { appId: cell.app !== null ? cell.app.id : "" } }
            // Carpeta: cuadro translúcido con hasta 9 iconos en miniatura (3×3)
            Loader { active: cell.isFolder; anchors.fill: parent; sourceComponent: Rectangle {
                radius: Math.round(width * 0.24)
                color: Theme.tone(Qt.rgba(1, 1, 1, 0.24), Qt.rgba(1, 1, 1, 0.6))
                border.width: 1; border.color: Theme.tone(Qt.rgba(1, 1, 1, 0.14), Qt.rgba(0, 0, 0, 0.06))
                Grid {
                    x: px(cell.row ? 3 : 6); y: x; columns: 3; spacing: px(cell.row ? 1 : 2)
                    Repeater {
                        model: cell.isFolder ? cell.entry.apps.slice(0, 9) : []
                        Image { required property var modelData; width: Math.floor((ic.width - 2 * px(cell.row ? 3 : 6) - 2 * px(cell.row ? 1 : 2)) / 3); height: width; asynchronous: true
                                sourceSize: Qt.size(width, height); source: modelData.iconPath ? Theme.app(modelData.iconPath) : "" }
                    }
                }
            } }
        }
        Text { x: cell.row ? px(50) : px(3); y: cell.row ? Math.round((cell.height - height) / 2) : px(69)
               width: cell.row ? Math.round(cell.width * 0.6) : cell.width - px(6)
               horizontalAlignment: cell.row ? Text.AlignLeft : Text.AlignHCenter; elide: Text.ElideRight
               wrapMode: Text.Wrap; maximumLineCount: cell.row ? 1 : 2; lineHeight: 0.9   // los nombres largos, en dos líneas
               text: cell.entry !== null ? cell.entry.name : ""; color: Theme.label
               font.family: Theme.font; font.pixelSize: px(13); font.letterSpacing: Theme.letterSpacing }
        Loader { active: cell.row; anchors.right: parent.right; anchors.rightMargin: px(12); y: Math.round((cell.height - height) / 2); sourceComponent: Text {
               text: cell.app !== null ? lp.catName(cell.app.category) : cell.isFolder ? qsTr("Carpeta · %1 apps").arg(cell.entry.apps.length) : ""
               color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: px(12) } }
        MouseArea {
            id: am; anchors.fill: parent; preventStealing: lp.dragApp !== null
            property point p0
            onPressed: (m) => p0 = Qt.point(m.x, m.y)
            onPositionChanged: (m) => {
                if (!pressed || cell.isFolder || cell.suggestion || cell.row) return
                if (cell.pos >= 0) grid.fresh = false
                // Con la pantalla táctil o el ratón, arrastrar en vertical desplaza; en horizontal o en edición, coge la app
                if (lp.dragApp === null && (lp.editing ? Math.hypot(m.x - p0.x, m.y - p0.y) > 8 : Math.abs(m.x - p0.x) > 10)) { preventStealing = true; lp.startDrag(cell.app, -1) }
                if (lp.dragApp !== null) lp.dragPos = mapToItem(lp, m.x, m.y)
            }
            onReleased: if (lp.dragApp !== null) lp.endDrag()
            onCanceled: if (lp.dragApp !== null) lp.endDrag()
            onClicked: { if (lp.editing && !cell.isFolder) return; lp.openItem(cell.entry, ic.mapToItem(lp, ic.width / 2, ic.height / 2)) }
            onPressAndHold: if (lp.dragApp === null && !cell.suggestion && !cell.row) lp.editing = true
        }
        // ✕ para borrar (solo apps Flatpak)
        Loader { id: cross; readonly property bool on: lp.editing && !cell.suggestion && cell.app !== null && cell.app.flatpak === true
                 property real t: on && status === Loader.Ready ? 1 : 0
                 Behavior on t { id: bh1; NumberAnimation { duration: Theme.tBase; easing: bh1.targetValue === 1 ? Theme.springSnappy : Theme.springSmooth } }
                 active: on || t > 0; enabled: on; opacity: Math.min(1, t); scale: 0.4 + 0.6 * t; x: ic.x - px(6); y: ic.y - px(6); sourceComponent: Rectangle {
            width: px(22); height: width; radius: width / 2
            color: Theme.tone("#5A5A5E", Theme.gray); border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.25)
            Text { anchors.centerIn: parent; text: "✕"; color: "white"; font.pixelSize: px(11); font.weight: Font.Bold }
            MouseArea { anchors.fill: parent; anchors.margins: -px(4); onClicked: lp.removing = cell.app }
        } }
    }

    Item {
        id: box
        width: px(843); height: px(86) + px(11) + px(519)      // el hueco es fijo (el buscador no se mueve); el panel mide lo que ocupan las apps
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(Math.max(px(20), Math.min(parent.height * 0.172, parent.height - height - px(90))))
        scale: lp.zoom
        // Con una carpeta abierta, el resto se atenúa (como macOS)
        opacity: 1 - 0.6 * lp.folderT
        MouseArea { anchors.fill: panel }   // no cerrar al pulsar dentro

        // Buscador
        Item {
            id: search
            x: Math.round((parent.width - width) / 2)
            width: px(520); height: px(86)
            Glass { anchors.fill: parent; radius: height / 2; tintBoost: Theme.dark ? 0.2 : 0.55; shade: Theme.dark ? 0.9 : 0 }
            MouseArea { anchors.fill: parent; onClicked: field.forceActiveFocus() }
            Icon { x: px(32); anchors.verticalCenter: parent.verticalCenter; name: "view-app-grid-symbolic"; size: px(26); color: Theme.labelSecondary }
            TextInput {
                cursorDelegate: TextCursor { glow: true }
                id: field; x: px(73); width: parent.width - px(150); anchors.verticalCenter: parent.verticalCenter; clip: false
                color: Theme.label; font.family: Theme.font; font.pixelSize: px(22); font.letterSpacing: Theme.track(px(22)); focus: true; selectionColor: Theme.selection; selectedTextColor: color
                onTextChanged: { lp.selected = text !== "" ? 0 : -1
                                 if ((text !== "") !== (lp.q !== "")) lp.change(); else if (!gridSw.leaving) { lp.q = text; lp.all = Apps.search(text) }
                                 grid.home() }
                Keys.onEscapePressed: { if (lp.more) lp.more = false; else if (lp.openFolder >= 0) lp.closeFolder(); else if (lp.removing) lp.removing = null; else if (lp.editing) lp.editing = false; else if (text !== "") text = ""; else lp.done() }
                Keys.onReturnPressed: { lp.settle(); const i = Math.max(0, lp.selected); if (lp.items.length && (lp.selected >= 0 || lp.flat)) lp.openItem(lp.items[i], Qt.point(lp.width / 2, lp.height / 2)) }
                Keys.onDownPressed: lp.move(lp.selected < 0 ? 0 : lp.cols)
                Keys.onUpPressed: lp.move(-lp.cols)
                // ← → mueven la elección solo cuando ya se está en la cuadrícula (si no, el cursor del texto)
                Keys.onLeftPressed: (e) => { if (lp.selected >= 0 && !lp.list && text === "") lp.move(-1); else e.accepted = false }
                Keys.onRightPressed: (e) => { if (lp.selected >= 0 && !lp.list && text === "") lp.move(1); else e.accepted = false }
                Text { x: 2; visible: !parent.text; text: lp.cat !== "" ? lp.catName(lp.cat) : qsTr("Aplicaciones"); color: Theme.labelSecondary; font: parent.font }
            }
            // «···»
            Item {
                id: dots
                x: px(456); width: px(32); height: px(32); anchors.verticalCenter: parent.verticalCenter
                Rectangle { anchors.fill: parent; radius: width / 2; opacity: dm.containsMouse || lp.more ? 1 : 0; color: Theme.fill; Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durHover) } } }
                Row { anchors.centerIn: parent; spacing: px(4)
                      Repeater { model: 3; Rectangle { width: px(4); height: width; radius: width / 2; color: Theme.labelSecondary } } }
                MouseArea { id: dm; anchors.fill: parent; hoverEnabled: true; onClicked: lp.more = !lp.more }
                Tip { text: qsTr("Opciones de visualización") }
            }
        }

        // Panel con categorías y todas las apps
        Item {
            id: panel
            readonly property real need: grid.startY + (lp.showSuggested ? px(130) : px(12)) + Math.ceil(lp.items.length / (lp.list ? 1 : lp.cols)) * grid.cellHeight + px(14)
            y: search.height + px(11); width: parent.width; height: Math.max(px(200), Math.min(px(519), need))
            Behavior on height { enabled: lp.visible; NumberAnimation { id: panelH; duration: Theme.tBase; easing: Theme.springSmooth } }
            Glass { anchors.fill: parent; radius: px(34); tintBoost: 0.2 }
            GridView {
                id: grid
                readonly property int startY: px(57)
                x: px(19); y: startY; width: parent.width - px(38); height: parent.height - startY - 1
                clip: true; boundsBehavior: Flickable.StopAtBounds
                cellWidth: lp.list ? width - px(10) : Math.floor(px(787.5) / 7); cellHeight: px(lp.list ? 40 : 102)
                cacheBuffer: Math.max(0, px(320)); reuseItems: !lp.flat && !swapping
                // Con reutilización Qt no anima (ni quita de la vista) lo que se va: fuera al buscar, agrupar o borrar
                property bool swapping: false
                // Al abrir, siempre arriba del todo (la cabecera cambia de alto cuando llegan las sugerencias)
                property bool fresh: true
                function home() { fresh = true; contentY = originY; Qt.callLater(() => { if (fresh) contentY = originY }) }
                onOriginYChanged: if (fresh) contentY = originY
                onHeightChanged: if (fresh) contentY = originY
                onMovementStarted: { fresh = false; swapping = false }
                interactive: lp.dragApp === null
                model: kg.model
                add: Transition { enabled: !kg.quiet; NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.tSlow; easing.type: Easing.OutQuad } }
                remove: Transition { enabled: !kg.quiet; NumberAnimation { property: "opacity"; to: 0; duration: Theme.tPress } }
                move: Transition { enabled: !kg.quiet; NumberAnimation { properties: "x,y"; duration: Theme.tSlow; easing: Theme.springSmooth } NumberAnimation { property: "opacity"; to: 1; duration: Theme.tFast } }
                displaced: Transition { enabled: !kg.quiet; NumberAnimation { properties: "x,y"; duration: Theme.tSlow; easing: Theme.springSmooth } NumberAnimation { property: "opacity"; to: 1; duration: Theme.tFast } }
                header: Item {
                    width: grid.width; height: lp.showSuggested ? px(130) : px(12)
                    Row {
                        visible: lp.showSuggested; y: px(12)
                        Repeater { model: lp.showSuggested ? lp.suggested : []
                                   AppCell { required property var modelData; required property int index
                                             width: Math.floor(px(787.5) / 7); height: px(102); suggestion: true; pos: index; entry: ({ kind: "app", app: modelData, name: modelData.name }) } }
                    }
                    Line { visible: lp.showSuggested; x: px(1); y: px(111); width: px(787); color: Theme.tone(Qt.rgba(1, 1, 1, 0.22), Qt.rgba(0, 0, 0, 0.14)) }
                }
                footer: Item { width: 1; height: px(14) }
                delegate: AppCell { required property string k; required property int index
                                    GridView.onReused: opacity = 1
                                    width: grid.cellWidth; height: grid.cellHeight; pos: index; entry: kg.map[k] || null }
                // Al arrastrar una app hacia un borde, la cuadrícula se desplaza sola
                Timer {
                    interval: 16; repeat: true; running: lp.dragApp !== null && lp.openFolder < 0
                    onTriggered: {
                        const y = grid.mapFromItem(lp, lp.dragPos.x, lp.dragPos.y).y, m = px(44)
                        const v = y < m ? (y - m) / m : y > grid.height - m ? (y - grid.height + m) / m : 0
                        if (v) grid.contentY = Math.max(grid.originY, Math.min(grid.originY + grid.contentHeight - grid.height, grid.contentY + Math.max(-1, Math.min(1, v)) * px(14)))
                    }
                }
            }
            OverlayScroll { flick: grid; always: !panelH.running; insetTop: px(44); insetBottom: px(47); edge: -px(17) }
            // Categorías: pulsar filtra; volver a pulsar, las muestra todas
            Flickable {
                id: chipsFlick
                x: px(20); y: px(20); width: parent.width - px(22); height: px(27)
                contentWidth: chips.width + px(20); clip: true; boundsBehavior: Flickable.StopAtBounds; flickableDirection: Flickable.HorizontalFlick
                Row {
                    id: chips
                    Repeater {
                        model: lp.cats
                        Item {
                          required property var modelData
                          // Al buscar, las categorías sin resultados se pliegan
                          property real t: chip.on || lp.all.some(a => a.category === modelData.k) ? 1 : 0
                          Behavior on t { enabled: lp.visible; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
                          visible: t > 0; opacity: Math.max(0, 2 * t - 1); width: Math.round((chip.width + px(8)) * t); height: px(27)
                          Rectangle {
                            id: chip
                            readonly property var modelData: parent.modelData
                            readonly property bool on: lp.pick === modelData.k
                            width: ct.implicitWidth + px(20); height: px(26); radius: px(9)
                            // La que asoma por el borde se desvanece (como macOS)
                            readonly property real over: parent.x + width - chipsFlick.contentX - chipsFlick.width + px(8)
                            opacity: over > 0 ? Math.max(0.25, 1 - over / Math.max(1, width)) : 1
                            color: on ? Theme.tone(Qt.rgba(1, 1, 1, 0.30), Qt.rgba(0, 0, 0, 0.16))
                                      : Theme.tone(Qt.rgba(1, 1, 1, cm.containsMouse ? 0.17 : 0.09), Qt.rgba(0, 0, 0, cm.containsMouse ? 0.09 : 0.05))
                            Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } }
                            Text { id: ct; anchors.centerIn: parent; text: chip.modelData.t; color: Theme.label; opacity: chip.on ? 1 : 0.82; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                                   font.family: Theme.font; font.pixelSize: px(14); font.weight: Font.Medium; font.letterSpacing: Theme.letterSpacing }
                            MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true
                                        onClicked: { lp.pick = chip.on ? "" : chip.modelData.k; lp.selected = -1; lp.change(); field.forceActiveFocus() } }
                          }
                        }
                    }
                }
                // Rueda vertical sobre las categorías: las desplaza en horizontal
                WheelHandler {
                    onWheel: (ev) => { const d = ev.angleDelta.x || ev.angleDelta.y
                                       chipsFlick.contentX = Math.max(0, Math.min(Math.max(0, chipsFlick.contentWidth - chipsFlick.width), chipsFlick.contentX - d / 2)) }
                }
            }
            Text { opacity: lp.items.length === 0 ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
                   anchors.centerIn: grid; text: lp.q !== "" ? qsTr("Ningún resultado para «%1»").arg(lp.q) : qsTr("Sin resultados")
                   color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: px(15) }
        }
        // Menú de «···»
        MouseArea { anchors.fill: parent; visible: lp.more; onClicked: lp.more = false }
        MenuPopup {
            id: moreMenu
            visible: opacity > 0; opacity: lp.more ? 1 : 0
            Behavior on opacity { id: bh2; NumberAnimation { duration: Theme.d(bh2.targetValue === 1 ? Theme.durMenuOpen : Theme.durMenuClose) } }
            x: search.x + dots.x + dots.width - px(24); y: search.y + dots.y + dots.height + px(4)
            items: [ { label: qsTr("Cuadrícula"), cmd: "cuadricula", checked: !lp.list }, { label: qsTr("Lista"), cmd: "lista", checked: lp.list }, { sep: true },
                     { label: qsTr("Mostrar sugerencias"), cmd: "sugerencias", checked: Settings.appsSuggestions } ]
            onActivated: (c) => { lp.more = false
                                  if (c === "sugerencias") Settings.appsSuggestions = !Settings.appsSuggestions; else Settings.appsAsList = c === "lista"
                                  lp.change(); field.forceActiveFocus() }
        }
    }

    // ---- Carpeta abierta: panel de vidrio que crece desde el icono de la carpeta, con su nombre editable ----------
    MouseArea { anchors.fill: parent; visible: lp.openFolder >= 0; onClicked: lp.closeFolder() }
    Item {
        id: folderPanel
        visible: lp.openFolder >= 0
        readonly property int fcols: Math.min(5, Math.max(3, lp.openFolderApps.length))   // ancho mínimo de 3 iconos (que quepa el nombre)
        width: px(118) * fcols + px(40)
        height: px(76) + Math.max(1, Math.ceil(lp.openFolderApps.length / fcols)) * px(112) + px(16)
        anchors.centerIn: parent
        function containsPoint(p) { const q = mapFromItem(lp, p.x, p.y); return q.x >= 0 && q.y >= 0 && q.x <= width && q.y <= height }
        opacity: Math.min(1, lp.folderT * 1.6)
        // Crece desde la carpeta pulsada hasta el centro
        transform: [
            Scale { origin.x: folderPanel.width / 2; origin.y: folderPanel.height / 2
                    xScale: 0.25 + 0.75 * lp.folderT; yScale: 0.25 + 0.75 * lp.folderT },
            Translate { x: (lp.folderOrigin.x - (folderPanel.x + folderPanel.width / 2)) * (1 - lp.folderT)
                        y: (lp.folderOrigin.y - (folderPanel.y + folderPanel.height / 2)) * (1 - lp.folderT) }
        ]
        MouseArea { anchors.fill: parent }
        Glass { anchors.fill: parent; radius: px(34); tintBoost: 0.5 }
        TextInput {
            id: fname
            anchors.horizontalCenter: parent.horizontalCenter; y: px(22); width: parent.width - px(80)
            horizontalAlignment: TextInput.AlignHCenter; color: Theme.label; selectionColor: Theme.selection; selectedTextColor: color
            font.family: Theme.font; font.pixelSize: px(22); font.letterSpacing: Theme.track(px(22)); font.weight: Font.Bold
            cursorDelegate: TextCursor {}
            text: lp.openFolder >= 0 && lp.folders[lp.openFolder] ? lp.folders[lp.openFolder].name : ""
            onEditingFinished: if (lp.openFolder >= 0) lp.renameFolder(lp.openFolder, text)
            Keys.onEscapePressed: { focus = false; lp.closeFolder() }
        }
        Grid {
            anchors.horizontalCenter: parent.horizontalCenter; y: px(76); columns: Math.max(1, Math.min(folderPanel.fcols, lp.openFolderApps.length))
            Repeater {
                model: lp.openFolderApps
                Item {
                    id: fc
                    required property var modelData
                    required property int index
                    width: px(118); height: px(112)
                    SequentialAnimation on rotation {
                        running: lp.editing && !Theme.reduced; loops: Animation.Infinite
                        NumberAnimation { to: fc.index % 2 ? 1.6 : -1.6; duration: 110; easing.type: Easing.InOutSine }
                        NumberAnimation { to: fc.index % 2 ? -1.6 : 1.6; duration: 110; easing.type: Easing.InOutSine }
                    }
                    Connections { target: lp; function onEditingChanged() { if (!lp.editing) fc.rotation = 0 } }
                    Image {
                        id: fic; anchors.horizontalCenter: parent.horizontalCenter; y: px(6); width: px(62); height: width
                        sourceSize: Qt.size(width, height); asynchronous: true
                        source: fc.modelData.iconPath ? Theme.app(fc.modelData.iconPath) : Quick.mini(":/BCShell/apps/application-default.svg")
                        opacity: lp.dragApp !== null && lp.dragApp.id === fc.modelData.id ? 0.25 : 1; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                        scale: fma.pressed ? 0.9 : (fma.containsMouse ? 1.04 : 1)
                        Behavior on scale { NumberAnimation { duration: Theme.d(Theme.durHover); easing.type: Easing.OutCubic } }
                    }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; anchors.top: fic.bottom; anchors.topMargin: px(8); width: parent.width - px(8)
                           horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; wrapMode: Text.Wrap; maximumLineCount: 2; lineHeight: 0.9; text: fc.modelData.name; color: Theme.label
                           font.family: Theme.font; font.pixelSize: px(13) }
                    MouseArea {
                        id: fma; anchors.fill: parent; hoverEnabled: true
                        property point p0
                        onPressed: (m) => p0 = Qt.point(m.x, m.y)
                        onPositionChanged: (m) => {
                            if (!pressed) return
                            if (lp.dragApp === null && Math.hypot(m.x - p0.x, m.y - p0.y) > 8) { preventStealing = true; lp.startDrag(fc.modelData, lp.openFolder) }
                            if (lp.dragApp !== null) lp.dragPos = mapToItem(lp, m.x, m.y)
                        }
                        onReleased: if (lp.dragApp !== null) lp.endDrag()
                        onClicked: if (!lp.editing) lp.launch(fc.modelData.id, fc.modelData.name)
                        onPressAndHold: if (lp.dragApp === null) lp.editing = true
                    }
                }
            }
        }
    }

    // Icono que sigue al puntero mientras se arrastra
    Image {
        id: ghost
        readonly property bool on: lp.dragApp !== null
        opacity: on ? 0.92 : 0; visible: opacity > 0; scale: on ? 1 : 0.75
        Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        Behavior on scale { NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
        width: px(68); height: width; x: lp.dragPos.x - width / 2; y: lp.dragPos.y - height / 2
        sourceSize: Qt.size(128, 128); smooth: true; mipmap: true
        Binding on source { when: ghost.on; value: lp.dragApp && lp.dragApp.iconPath ? Theme.app(lp.dragApp.iconPath) : ""; restoreMode: Binding.RestoreNone }
    }

    // Confirmación al borrar (como macOS)
    Rectangle {
        id: ask
        readonly property bool on: lp.removing !== null
        property string app
        Binding on app { when: ask.on; value: lp.removing ? lp.removing.name : ""; restoreMode: Binding.RestoreNone }
        opacity: on ? 1 : 0; visible: opacity > 0; scale: on ? 1 : 0.95
        Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        Behavior on scale { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
        anchors.centerIn: parent
        width: px(300); height: dcol.height + px(32); radius: px(18)
        color: Theme.popupFill; border.width: 1; border.color: Theme.hairline
        MouseArea { anchors.fill: parent }
        Column {
            id: dcol; x: px(16); y: px(16); width: parent.width - px(32); spacing: px(12)
            Text { width: parent.width; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter; color: Theme.label
                   font.family: Theme.font; font.pixelSize: px(14); font.weight: Font.Bold
                   text: qsTr("¿Eliminar «%1»?").arg(ask.app) }
            Text { width: parent.width; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter; color: Theme.labelSecondary
                   font.family: Theme.font; font.pixelSize: px(12); text: qsTr("Se borrará la app y sus datos.") }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter; spacing: px(10)
                PushBtn { width: 120; text: qsTr("Cancelar"); onClicked: lp.removing = null }
                PushBtn { width: 120; danger: true; text: qsTr("Eliminar"); onClicked: lp.removeApp(lp.removing) }
            }
        }
    }
}
